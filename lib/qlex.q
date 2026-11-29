/ lib/qlex.q - Unified q source lexical scanner
/ ============================================================================
/ Single source of truth for lexical scanning of q source files across resQ:
/   - lib/loader.q          (test preprocessing, DSL masking, statement grouping)
/   - lib/static_analysis.q (source masking, symbol tokenization, exploreFile)
/   - lib/load_graph.q      (watch-mode / mutation load graph lexing)
/   - lib/deps.q            (dependency directive scanning)
/   - lib/coverage.q        (namespace tracking, definition spans, masking)
/   - lib/test_finder.q     (via static_analysis.q)
/ .
/ Mirrors q's own `\l` script lexer:
/   1. Whole-line structure is decided first: optional line-0 `#!` shebang,
/      nested `/ ... \` block comments (lone "/" opens, lone "\" closes,
/      trailing spaces/tabs/CR ignored), lone "\" script terminator at depth 0,
/      column-1 `\cmd` system commands with their indented continuations, and
/      `k)` statements with their continuations.
/   2. Character-level scanning runs a vectorized 4-state index scan over the
/      joined executable text:
/        states:  0 code, 1 string, 2 string-after-backslash, 3 line comment
/        classes: 0 quote, 1 backslash, 2 comment slash (after start/ws/nl),
/                 3 newline, 4 other
/   3. Symbol-body masking blanks symbol literal bodies (`:a/b`, `foo`) using
/      q's exact colon/slash rule while keeping the leading backtick.
/ ============================================================================

.tst.qlex.identChars: .Q.a, .Q.A, .Q.n, "._";
.tst.qlex.symbolBodyChars: .Q.an, ".:/";

/ 4x5 character transition table (rows: state 0..3, cols: class 0..4).
.tst.qlex.transitions: (1 0 3 0 0; 0 2 1 1 1; 1 1 1 1 1; 3 3 3 0 3);

/ Keep masks per (state, class) flattened for direct indexing by (5*st)+cls.
/ WithQuotes keeps both opening and closing quotes of strings (loader, load_graph).
/ NoQuotes blanks quotes as well (static_analysis, deps, coverage).
.tst.qlex.keepWithQuotes: (11011b; 10000b; 00000b; 00010b);
.tst.qlex.keepWithQuotesFlat: raze .tst.qlex.keepWithQuotes;
.tst.qlex.keepNoQuotes: (01011b; 00000b; 00000b; 00010b);
.tst.qlex.keepNoQuotesFlat: raze .tst.qlex.keepNoQuotes;

/ Safe line-to-text conversion. Unlike pathToString, preserves leading colons
/ ("::" stays "::", ":x" stays ":x").
.tst.qlex.sourceText:{[x] $[-11h = type x; string x; x] };

/ Strip trailing spaces, tabs and carriage returns (CRLF-safe).
.tst.qlex.rstrip:{[s]
    s: $[10h = type s; s; (), .tst.qlex.sourceText s];
    keep: where not s in " \t\r";
    $[0 = count keep; ""; (1 + last keep) # s]
 };

/ Strip leading spaces and tabs.
.tst.qlex.lstrip:{[s]
    s: $[10h = type s; s; (), .tst.qlex.sourceText s];
    keep: where not s in " \t";
    $[0 = count keep; ""; (first keep) _ s]
 };

/ Normalize raw source input (string, char atom, symbol, symbol list, or list
/ of lines) into a general list of char-vector lines (0h, each element 10h).
.tst.qlex.toLines:{[input]
    t: type input;
    $[10h = t; "\n" vs input;
      -10h = t; enlist enlist input;
      -11h = t; enlist string input;
      11h = t; string each input;
      0h = t; $[0 = count input; (); {(), .tst.qlex.sourceText x} each input];
      enlist (), .tst.qlex.sourceText input]
 };

/ True when `token` occurs at `at` in `txt` bounded by non-identifier chars.
.tst.qlex.wholeIdentAt:{[txt;at;token]
    n: count token;
    if[(at < 0) or (at + n) > count txt; :0b];
    if[not token ~ n # at _ txt; :0b];
    if[at > 0; if[txt[at - 1] in .tst.qlex.identChars; :0b]];
    finish: at + n;
    if[finish < count txt; if[txt[finish] in .tst.qlex.identChars; :0b]];
    1b
 };

/ Line state step for nested block comments and script terminator:
/   class: 0 lone "/", 1 lone "\", 2 anything else
/   state: >=0 open block-comment depth (0 = live), -1 = terminated by lone "\"
.tst.qlex.lineStep:{[state;cls]
    $[state < 0; state;
      cls = 0; state + 1;
      cls = 1; $[state = 0; -1; state - 1];
      state]
 };

/ Lines continuing a system command at index i, as q's loader joins them:
/ leading-whitespace lines with blank and comment lines skipped between them.
/ A lone "/" (block comment) or lone "\" (terminator) stops continuation.
.tst.qlex.commandContinuation:{[lines;i]
    more: `long$();
    j: i + 1;
    while[j < count lines;
        ln: (), .tst.qlex.sourceText lines j;
        t: .tst.qlex.rstrip ln;
        $[0 = count t; j +: 1;
          (t ~ enlist "/") or t ~ enlist "\\"; :more;
          "/" = first ln; j +: 1;
          (first ln) in " \t"; [more,: j; j +: 1];
          :more]];
    more
 };

/ 1b for each line belonging to a k) statement (the k) line and any indented
/ continuation lines up to the next line that begins a new statement).
.tst.qlex.kStatements:{[lines;live;sys]
    kStart: live and lines like "k)*";
    if[not any kStart; :kStart];
    first1: {$[count x; first x; " "]} each lines;
    starter: (live and not first1 in " \t/") or sys;
    {[inK;row] row[0] or inK and not row 1}\[0b; flip (kStart; starter)]
 };

/ Whole-line structural pass matching q's `\l` script reader.
/ Returns a dictionary with:
/   lines     normalized list of strings (original text untouched)
/   live      1b outside block comments, before script terminator, not shebang
/   sys       1b on live column-1 `\cmd` lines (excludes lone "\" terminator)
/   sysCont   1b on continuation lines owned by a `\cmd` line
/   inK       1b on `k)` statement lines and their continuations
/   codeLine  1b on executable q lines (live and not sys/sysCont/inK)
/   shebang   1b when line 0 is a `#!` shebang
.tst.qlex.lineStructure:{[input]
    lines: .tst.qlex.toLines input;
    n: count lines;
    if[0 = n;
        :`lines`live`sys`sysCont`inK`codeLine`shebang!(
            (); `boolean$(); `boolean$(); `boolean$(); `boolean$(); `boolean$(); 0b)];
    hasShebang: "#!" ~ 2 sublist first lines;
    heads: {$[count x; first x; " "]} each lines;
    marked: where heads in "/\\";
    live: n # 1b;
    sys: n # 0b;
    sysCont: n # 0b;
    if[count marked;
        stripped: .tst.qlex.rstrip each lines marked;
        cls: n # 2;
        cls[marked]: ?[stripped ~\: enlist "/"; 0; ?[stripped ~\: enlist "\\"; 1; 2]];
        after: .tst.qlex.lineStep\[0; cls];
        live: (0 = 0, -1 _ after) and cls = 2;
        sys: live and heads = "\\";
        sysIdx: where sys;
        if[count sysIdx;
            taken: raze .tst.qlex.commandContinuation[lines;] each sysIdx;
            if[count taken; sysCont[taken]: 1b]]];
    if[hasShebang; live[0]: 0b; sys[0]: 0b];
    inK: $[any heads = "k"; .tst.qlex.kStatements[lines; live; sys]; n # 0b];
    codeLine: live and (not sys) and (not sysCont) and not inK;
    `lines`live`sys`sysCont`inK`codeLine`shebang!(
        lines; live; sys; sysCont; inK; codeLine; hasShebang)
 };

/ Vectorized 4-state scan over a non-empty string.
/ Returns (state-before-each-char; char-class-of-each-char).
.tst.qlex.scanStates:{[txt]
    txt: (), txt;
    if[0 = count txt; :(`long$(); `long$())];
    cls: "\"\\/\n" ? txt;
    slashOk: 1b, (-1 _ txt) in " \t\n";
    cls[where (cls = 2) and not slashOk]: 4;
    (0, -1 _ .tst.qlex.transitions\[0; cls]; cls)
 };

/ Blank the body of every symbol literal, keeping its leading backtick, in text
/ whose strings and comments have already been blanked. Follows q's exact rule:
/ after `` ` `` come alnum, "_", ".", ":"; "/" continues the symbol only once
/ ":" has appeared in it (`:a/b is one symbol; `a/b is `a followed by adverb /).
.tst.qlex.maskSymbolBodies:{[txt]
    if[not "`" in txt; :txt];
    ok: txt in .tst.qlex.symbolBodyChars;
    first1: ok and not 0b, -1 _ ok;
    starts: where first1;
    anchored: "`" = txt starts - 1;
    if[not any anchored; :txt];
    run: -1 + sums first1;
    inSymbol: ok and anchored run;
    colons: sums txt = ":";
    seenColon: colons > ((0, colons) starts) run;
    breaking: inSymbol and (txt = "/") and not seenColon;
    breaks: sums breaking;
    body: inSymbol and breaks = ((0, breaks) starts) run;
    ?[body; " "; txt]
 };

/ Mask strings and comments in a single string or joined text.
/ keepQuotes: 1b keeps `"` delimiters; 0b replaces them with spaces.
/ maskSymbols: 1b blanks symbol literal bodies after `` ` ``.
.tst.qlex.maskText:{[txt;keepQuotes;maskSymbols]
    txt: (), txt;
    if[0 = count txt; :""];
    lex: .tst.qlex.scanStates txt;
    flat: $[keepQuotes; .tst.qlex.keepWithQuotesFlat; .tst.qlex.keepNoQuotesFlat];
    keep: flat (5 * lex 0) + lex 1;
    out: ?[keep; txt; count[txt] # " "];
    $[maskSymbols; .tst.qlex.maskSymbolBodies out; out]
 };

/ Fast single-line mask matching loader's .tst.maskQLine contract (keeps quotes,
/ masks symbol bodies).
.tst.qlex.maskQLine:{[line]
    .tst.qlex.maskText[line; 1b; 1b]
 };

/ Replace non-code lines (block comments, after script terminator, shebang,
/ system commands and their continuations, k) statements) with same-length
/ spaces so character offsets and line numbers stay aligned with raw lines.
.tst.qlex.lexableLines:{[input]
    ls: .tst.qlex.lineStructure input;
    lines: ls`lines;
    if[0 = count lines; :()];
    if[all ls`codeLine; :lines];
    blankIdx: where not ls`codeLine;
    @[lines; blankIdx; {count[x] # " "}]
 };

/ Slice a joined masked string back into exact per-line strings.
.tst.qlex.sliceLines:{[masked;starts;lens]
    {[m;s;l] x: l sublist s _ m; x, (l - count x) # " "}[masked]'[starts; lens]
 };

/ Blank only a trailing inline comment (" /...") on a single system-command line,
/ preserving line length and never letting a quote on the command line open a
/ q string.
.tst.qlex.maskSysLine:{[line]
    txt: (), line;
    n: count txt;
    if[0 = n; :""];
    slashOk: 1b, (-1 _ txt) in " \t";
    commentAt: first (where (txt = "/") and slashOk), n;
    $[commentAt < n; (commentAt # txt), (n - commentAt) # " "; txt]
 };

/ Complete length-preserving lex of source lines in a single vectorized pass.
.tst.qlex.lexLines:{[input]
    ls: .tst.qlex.lineStructure input;
    lines: ls`lines;
    n: count lines;
    if[0 = n;
        :ls, `lexable`lens`starts`txt`states`cls`allOpens`opens`closes`lead`startsInString!(
            (); `long$(); `long$(); ""; `long$(); `long$(); `long$(); `long$(); `long$(); `boolean$(); `boolean$())];
    lexable: $[all ls`codeLine; lines; @[lines; where not ls`codeLine; {count[x] # " "}]];
    lens: "j"$count each lines;
    starts: 0, -1 _ sums 1 + lens;
    txt: "\n" sv lexable;
    if[0 = count txt;
        :ls, `lexable`lens`starts`txt`states`cls`allOpens`opens`closes`lead`startsInString!(
            lexable; lens; starts; ""; `long$(); `long$(); `long$(); `long$(); `long$(); `boolean$(); n # 0b)];
    sc: .tst.qlex.scanStates txt;
    st: sc 0;
    cls: sc 1;
    allOpens: where (st = 0) and cls = 0;
    closes: where (st = 1) and cls = 0;
    opens: (count closes) # allOpens;
    lead: (st = 1) and cls = 1;
    startsInString: (0 ^ st starts) in 1 2;
    ls, `lexable`lens`starts`txt`states`cls`allOpens`opens`closes`lead`startsInString!(
        lexable; lens; starts; txt; st; cls; allOpens; opens; closes; lead; startsInString)
 };

/ Mask every line of source as part of the whole file, preserving line count
/ and every line's length.
/   keepQuotes:  1b keep `"` delimiters; 0b blank them
/   maskSymbols: 1b blank symbol bodies after `` ` ``
/   keepSys:     1b preserve live `\cmd` lines (comment-stripped) for callers
/                that inspect `\l`/`\d` on masked lines; 0b blank them
.tst.qlex.maskLines:{[input;keepQuotes;maskSymbols;keepSys]
    lx: .tst.qlex.lexLines input;
    lines: lx`lines;
    if[0 = count lines; :()];
    txt: lx`txt;
    out: $[0 = count txt;
        {count[x] # " "} each lines;
        [flat: $[keepQuotes; .tst.qlex.keepWithQuotesFlat; .tst.qlex.keepNoQuotesFlat];
         keep: flat (5 * lx`states) + lx`cls;
         masked: ?[keep; txt; count[txt] # " "];
         if[maskSymbols; masked: .tst.qlex.maskSymbolBodies masked];
         .tst.qlex.sliceLines[masked; lx`starts; lx`lens]]];
    if[keepSys;
        sysIdx: where lx`sys;
        if[count sysIdx;
            out[sysIdx]: .tst.qlex.maskSysLine each lines sysIdx]];
    out
 };

/ Whether each line begins inside a string opened on an earlier line.
.tst.qlex.lineStartsInString:{[input]
    lines: .tst.qlex.toLines input;
    if[0 = count lines; :`boolean$()];
    if[not "\"" in raze lines; :(count lines) # 0b];
    src: .tst.qlex.lexableLines lines;
    txt: "\n" sv src;
    if[0 = count txt; :(count src) # 0b];
    states: first .tst.qlex.scanStates txt;
    starts: 0, -1 _ sums 1 + count each src;
    (0 ^ states starts) in 1 2
 };

/ Length of the leading string prefix on a line that begins inside a string
/ (up to and including its closing quote, or the entire line if unclosed).
.tst.qlex.stringPrefixLength:{[line]
    txt: (), .tst.qlex.sourceText line;
    if[0 = count txt; :0];
    after: .tst.qlex.transitions\[1; "\"\\/\n" ? txt];
    closeAt: first where after = 0;
    $[null closeAt; count txt; 1 + closeAt]
 };

/ Net bracket delta ({([ minus })]) per line across the whole file, counting
/ executable code characters only.
.tst.qlex.lineBracketCounts:{[input]
    src: .tst.qlex.lexableLines input;
    if[0 = count src; :`long$()];
    lens: count each src;
    txt: "\n" sv src;
    if[0 = count txt; :(count src) # 0j];
    code: 0 = first .tst.qlex.scanStates txt;
    cum: 0, sums "j"$(code and txt in "{([") - code and txt in "})]";
    starts: 0, -1 _ sums 1 + lens;
    (cum starts + lens) - cum starts
 };

/ Single-line net bracket delta ({([ minus })]) in code only.
.tst.qlex.bracketDelta:{[line]
    ln: (), .tst.qlex.sourceText line;
    if[0 = count ln; :0];
    code: 0 = first .tst.qlex.scanStates ln;
    "j"$(sum code and ln in "{([") - sum code and ln in "})]"
 };

/ Unescape string literal text between openAt and closeAt using `lead` mask.
.tst.qlex.unescapeString:{[txt;openAt;closeAt;lead]
    idx: (openAt + 1) + til -1 + closeAt - openAt;
    txt[idx] where not lead idx
 };

/ Path argument of a `\l <path>` command: strips a trailing inline comment
/ (`\l dep.q / note`) while preserving spaces inside paths that do not start a
/ comment (`\l my dir/dep.q`).
.tst.qlex.loadCommandPath:{[arg]
    arg: trim (), .tst.qlex.sourceText arg;
    cut1: (arg in " \t") ? 1b;
    rest: trim cut1 _ arg;
    $[(0 < count rest) and "/" = first rest; cut1 # arg; arg]
 };

/ Parse a namespace target after `\d ` or `system "d `.
/ Returns (1b; ns) where ns is "" for root or ".foo", or (0b; "") if empty/comment.
.tst.qlex.parseNamespaceArg:{[rawArg]
    arg: trim (), .tst.qlex.sourceText rawArg;
    if[0 = count arg; :(0b; "")];
    cut1: (arg in " \t") ? 1b;
    ns: (), cut1 # arg;
    if[(0 = count ns) or "/" = first ns; :(0b; "")];
    if["`" = first ns; ns: (), 1 _ ns];
    if[0 = count ns; :(0b; "")];
    (1b; $[ns ~ enlist "."; ""; ns])
 };

/ True when the keyword `system` appears shortly before offset `p` in masked code.
.tst.qlex.afterSystem:{[code;p]
    lo: 0 | p - 30;
    seg: code lo + til p - lo;
    hits: "j"$seg ss "system";
    if[0 = count hits; :0b];
    any .tst.qlex.wholeIdentAt[seg;; "system"] each hits
 };

/ Extract all top-level namespace switches (`\d <ns>` and top-level
/ `system "d <ns>"`) from lexed source (or raw lines).
/ Returns `pos`line`name!(offsets; 0-based line indexes; namespace strings).
.tst.qlex.namespaceChangesFromLex:{[lx;code;rawTxt;starts]
    lines: lx`lines;
    pos: `long$();
    lnIdx: `long$();
    names: ();
    / 1. `\d <ns>` system commands (only at top-level brace depth 0).
    brace: $[count code; sums "j"$(code = "{") - code = "}"; `long$()];
    braceBefore: $[count brace; 0j, -1 _ brace; `long$()];
    sysIdx: where lx`sys;
    if[count sysIdx;
        isD: (lines sysIdx) like "\\d *";
        dIdx: sysIdx where isD;
        if[count dIdx;
            / Keep only `\d` lines where brace depth entering the line is 0.
            dDepth: $[count braceBefore; braceBefore starts dIdx; (count dIdx) # 0j];
            dIdx: dIdx where 0 >= dDepth;
            if[count dIdx;
                parsed: .tst.qlex.parseNamespaceArg each 3 _/: lines dIdx;
                ok: where first each parsed;
                if[count ok;
                    lnIdx,: dIdx ok;
                    pos,: starts dIdx ok;
                    names,: last each parsed ok]]]];
    / 2. Top-level `system "d <ns>"` calls.
    opens: lx`opens;
    if[(count opens) and count rawTxt;
        cand: where ("d" = rawTxt opens + 1) and " " = rawTxt opens + 2;
        if[count cand;
            cand: cand where (0 = brace opens cand) and
                .tst.qlex.afterSystem[code;] each opens cand;
            if[count cand;
                lits: {[t;o;c;ld;i] .tst.qlex.unescapeString[t; o i; c i; ld]}[
                    rawTxt; opens; lx`closes; lx`lead;] each cand;
                parsed: .tst.qlex.parseNamespaceArg each 2 _/: lits;
                ok: where first each parsed;
                if[count ok;
                    cPos: opens cand ok;
                    pos,: cPos;
                    lnIdx,: starts bin cPos;
                    names,: last each parsed ok]]]];
    if[0 = count pos; :`pos`line`name!(`long$(); `long$(); ())];
    ord: iasc pos;
    `pos`line`name!(pos ord; lnIdx ord; names ord)
 };

/ Active namespace string ("" for root, ".ns" for namespace) at each line
/ (0-based list of length `count lines`). Reflects all top-level `\d <ns>` and
/ `system "d <ns>"` directives on or before that line.
.tst.qlex.namespacesByLine:{[input]
    lx: .tst.qlex.lexLines input;
    n: count lx`lines;
    if[0 = n; :()];
    txt: lx`txt;
    code: $[count txt;
        ?[(.tst.qlex.keepWithQuotesFlat (5 * lx`states) + lx`cls); txt; count[txt] # " "];
        ""];
    ch: .tst.qlex.namespaceChangesFromLex[lx; code; txt; lx`starts];
    if[0 = count ch`line; :n # enlist ""];
    / Map each 0-based line to the last namespace change at or before that line.
    chLines: ch`line;
    chNames: ch`name;
    idx: chLines bin til n;
    {[names;k] $[k < 0; ""; names k]}[chNames;] each idx
 };

/ Return distinct executable q identifier tokens (including dotted names like
/ `.app.run`) with strings, comments, block comments, system commands, and text
/ after a script terminator masked out.
.tst.qlex.symbolTokens:{[input]
    masked: .tst.qlex.maskLines[input; 0b; 0b; 0b];
    if[0 = count masked; :()];
    s: "\n" sv masked;
    s: @[s; where not s in .tst.qlex.identChars; :; " "];
    tokens: " " vs s;
    distinct tokens where 0 < count each tokens
 };
