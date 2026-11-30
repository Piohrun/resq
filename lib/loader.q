.resq.require .resq.PKGLOADING,"/qlex.q"

/ Strip trailing spaces, tabs and CR (delegated to unified qlex scanner).
.tst.rstrip: .tst.qlex.rstrip;

/ Preprocess a test file (a list of source lines, as read by read0) into a list
/ of lines safe for `value "\n" sv ...`. q's `value` cannot execute lines that
/ start with a backslash system command (\l, \d, \t, ...) - they fail with 'nyi.
/ This rewrites them to the equivalent `system "..."` call, which q treats
/ identically (e.g. system "l x" == \l x, CWD-relative resolution included),
/ and honours the `\` script terminator. Block comments are tracked so a
/ system-command-looking line inside one is never executed.
/ Rules (aligned EXACTLY with q's own `\l` lexer):
/   * A line that rstrips to exactly "/" ALWAYS opens a block comment (trailing
/     whitespace ignored, preceding line irrelevant - real q opens a block here
/     regardless of what came before). The block is terminated by a line that
/     rstrips to exactly "\"; if no such line exists, the block runs to EOF and
/     the rest of the file is comment (matching real q). Blocks NEST: a lone
/     "/" inside a block opens another level, and each lone "\" closes one, so
/     a commented-out region that itself contains a block comment stays
/     commented out. The whole block (the
/     "/", its interior, and the closing "\") is DROPPED: q's own `value` cannot
/     parse block comments, so emitting them verbatim would break loading.
/     Dropping is comment-equivalent and guarantees nothing inside the block -
/     including a fake \l - is executed.
/   * Outside a block comment, a column-1 "\" line:
/       - rstrips to exactly "\"  -> end of script: drop this and all following
/                                    lines.
/       - otherwise                -> rewrite "\cmd rest" to system "cmd rest"
/                                     (backslashes and quotes escaped).
/   * "/"-prefixed line comments ("/ text") and ordinary lines pass through.
/ Check order matters: inside a block we ONLY look for the closing "\".
/ Otherwise we test block-open (lone "/") BEFORE the terminator / system-command
/ rewrite - a lone "/" is never a system command, and a lone "\" outside a block
/ is the terminator, never a block close.
/ A line of source as text. Not .resq.util.pathToString, which takes a
/ leading ":" for a file handle's and drops it: "::" became ":" and ":x"
/ became "x".
.tst.sourceText: .tst.qlex.sourceText;

/ Canonical absolute+normalized form of a path. Absolutizes against the current
/ working directory when relative, then resolves "." / ".." segments. Two
/ different spellings of the same file (./x.q vs x.q vs an absolute path) all
/ collapse to one string here, so it is the right key for de-duplication and for
/ deriving a stable sandbox name.
.tst.canonicalPath:{[p]
    s: .resq.util.pathToString p;
    absPath: $["/" = first s; s; (system "cd"), "/", s];
    .resq.util.normalizePath absPath
 };

/ Load a q script the way `\l <path>` does, then (when coverage is enabled)
/ instrument the functions it just defined. preprocessScript rewrites a test
/ file's `\l <path>` to a call to this wrapper so that source-under-test loaded
/ with `\l` becomes visible to coverage (a bare `system "l ..."` is not). The
/ load runs FIRST - the definitions must exist before they can be wrapped - and
/ instrumentation is best-effort: a wrapping failure must never break the load
/ of correct user code. `path` is whatever followed "\l " (relative or
/ absolute); both `system "l"` and instrumentFile resolve it against the CWD the
/ same way, so it is passed through unchanged.
.tst.sysl:{[path]
    .resq.util.loadQFile path;
    if[1b ~ @[get; `.tst.coverageEnabled; 0b];
        if[`instrumentFile in key `.tst;
            @[.tst.instrumentFile; path; {[p;e]
                -1 "Coverage: could not instrument ", p, ": ", .tst.toString e
            }[path]];
        ];
    ];
 };

/ Rewrite an expectation constructor at the start of a source line to its
/ line-aware wrapper. q lambdas evaluated through `value` do not retain source
/ locations, so this lightweight load-time annotation is the only reliable way
/ to give CI reporters the declaration line. Strings/comments and ordinary q
/ expressions are untouched.
/ A desc body is one q lambda and q caps a lambda at ~237 distinct constants.
/ qspec spends two per declaration (description and body). A distinct line
/ number per Entry call made that three, so a desc stopped loading near 78
/ tests instead of qspec's ~118. For the high-volume constructors whose first
/ argument is a string literal, the line rides inside that literal as a
/ "\001<line>\001" prefix (stripped by the Entry wrapper) and the Entry
/ argument is the shared constant 0N. Other constructors keep the integer.
.tst.lineTaggedVerbs:("should";"it");

/ Constructor offsets come from native `ss` over the raw line, then keep only
/ offsets the lexer places in code before the first comment (scanning stops at
/ a comment, so later text is never annotated). The previous per-character
/ walk tested every verb at every offset. Verbs are identifiers followed by
/ "[", so two matches can never overlap and at most one verb fits an offset.
/ True when txt[openAt] opens a string literal that ends immediately before
/ optional whitespace and `]` or `;` (so it is the entire first argument, not
/ the left operand of an expression like `" " sv (...)`).
.tst.isStandaloneStringArg:{[txt;openAt]
    if[(openAt >= count txt) or not "\"" = txt openAt; :0b];
    i: openAt + 1;
    esc: 0b;
    while[i < count txt;
        c: txt i;
        $[esc; esc: 0b;
          c = "\\"; esc: 1b;
          c = "\"";
            [j: i + 1;
             while[(j < count txt) and txt[j] in " \t"; j+: 1];
             :(j < count txt) and txt[j] in "];"];
          ::];
        i+: 1];
    0b
 };

.tst.annotateExpectationLineWith:{[lineNo;line;shadowed]
    verbs: ("should";"it";"shouldEach";"holds";"perf";"skip";"pending";"skipIf";"retry";"testOnly");
    txt: (),line;
    if[0 = count txt; :""];
    lex: .tst.qLexStates txt;
    commentAt: first (where (0 = lex 0) and 2 = lex 1), count txt;
    code: (0 = lex 0) and (til count txt) < commentAt;
    found: raze {[txt;code;shadowed;verb]
        / "[[]" is a literal "[" in ss pattern syntax.
        ps: "j"$txt ss verb,"[[]";
        ps: ps where code ps;
        qualified: {[txt;at] (5 <= at) and ".tst." ~ 5 # (at - 5) _ txt}[txt] each ps;
        boundary: qualified or {[txt;at] (at = 0) or not txt[at - 1] in .Q.a,.Q.A,.Q.n,"_."}[txt] each ps;
        keep: boundary and not {[ctx;name;at] .tst.dslNameShadowed[ctx;name;at]}[shadowed;`$verb] each ps;
        {[verb;at;q] (at;verb;q)}[verb]'[ps where keep; qualified where keep]
      }[txt;code;shadowed] each verbs;
    if[0 = count found; :txt];
    found: found iasc found[;0];
    out: "";
    at: 0;
    k: 0;
    while[k < count found;
        hit: found k;
        verb: hit 1;
        out,: ((hit 0) - at) # at _ txt;
        / Enter through a unary guard before consuming the constructor
        / arguments. If the source supplies too few arguments q returns a
        / projection and silently discards it at the end of desc[]; the
        / entry/finish pair lets desc detect that lost declaration. For an
        / explicit .tst.holds[...] call, `.tst.` is already in the output;
        / preserve it and replace only the constructor name.
        after: (hit 0) + 1 + count verb;
        tagged: (verb in .tst.lineTaggedVerbs) and .tst.isStandaloneStringArg[txt; after];
        out,: $[hit 2; verb; ".tst.",verb],$[tagged;
            "Entry[0N][\"\\001",string[lineNo],"\\001";
            "Entry[",string[lineNo],"]["];
        at: after + tagged;
        k+: 1];
    out, at _ txt
 };

.tst.annotateExpectationLine:{[lineNo;line]
    .tst.annotateExpectationLineWith[lineNo;line;()]
 };

/ Lexical masking, symbol-body masking, whole-file line structure, string
/ continuation and bracket counting are delegated to the unified lib/qlex.q
/ scanner so loader, static analysis, load graph, deps and coverage obey one
/ set of q lexical rules.
.tst.maskTransitions: .tst.qlex.transitions;
.tst.maskKeeps: .tst.qlex.keepWithQuotes;
.tst.qLexStates: .tst.qlex.scanStates;
.tst.maskQLine: .tst.qlex.maskQLine;
.tst.symbolBodyChars: .tst.qlex.symbolBodyChars;
.tst.maskSymbolBodies: .tst.qlex.maskSymbolBodies;
.tst.lexableLines: .tst.qlex.lexableLines;
.tst.maskQLines:{[lines] .tst.qlex.maskLines[lines; 1b; 1b; 0b] };
.tst.lineStartsInString: .tst.qlex.lineStartsInString;
.tst.stringPrefixLength: .tst.qlex.stringPrefixLength;
.tst.lineBracketCounts: .tst.qlex.lineBracketCounts;

/ Apply f to the code of a line that may begin inside a string: the string
/ part is kept as it is.
.tst.outsideString:{[f;inString;line]
    txt:(),line;
    p:$[inString; .tst.stringPrefixLength txt; 0];
    $[p=0; f txt; p<count txt; (p#txt), f p _ txt; txt]
 };

.tst.bareTokenAt:{[txt;at;name]
    n: count name;
    if[not name ~ n # at _ txt; :0b];
    leftOk: (0 = at) or not txt[at - 1] in .Q.a,.Q.A,.Q.n,"_.`";
    rightAt: at + n;
    rightOk: (rightAt = count txt) or not txt[rightAt] in .Q.a,.Q.A,.Q.n,"_";
    leftOk and rightOk
 };

/ A DSL-shaped identifier declared as a bare assignment or explicit lambda
/ parameter is user code, not framework syntax.
.tst.dslDeclarationPositions:{[masked;name]
    positions: masked ss name;
    if[0 = count positions; :`long$()];
    "j"$positions where {[txt;token;p]
        if[not .tst.bareTokenAt[txt;p;token]; :0b];
        after: p + count token;
        while[(after < count txt) and txt[after] in " \t"; after+: 1];
        if[(after < count txt) and ":" = txt after; :1b];
        if[(after + 1 < count txt) and txt[after] in "+-*%&|<>=~,^#_!?@." and ":" = txt[after + 1]; :1b];
        opens: (0 # 0j), where "{" = txt;
        opens: opens where opens < -1 + count txt;
        opens: opens where "[" = txt[1 + opens];
        relevant: opens where opens < p;
        if[0 = count relevant; :0b];
        openAt: last relevant;
        closes: (0 # 0j), where "]" = txt;
        closes: closes where closes > openAt;
        if[0 = count closes; :0b];
        p < first closes
    }[masked;name;] each positions
 };

.tst.dslLineDeclares:{[masked;name]
    0 < count .tst.dslDeclarationPositions[masked;name]
 };

/ Cheap compatibility scan used to keep the common loader path fast. Only files
/ that actually declare a DSL-shaped name pay for nested lexical scope ranges.
.tst.dslPotentialShadowedNames:{[lines]
    names:string key .tst.dslExports;
    maskedLines:.tst.maskQLines lines;
    `$names where {[masked;name]
        any .tst.dslLineDeclares[;name] each masked
      }[maskedLines;] each names
 };

/ Mask strings, comments, block comments, system commands and text after a
/ script terminator, preserving every remaining character offset for lexical
/ scope analysis.
.tst.dslMaskedSource:{[lines]
    src: .tst.lexableLines lines;
    if[0 = count src; :""];
    .tst.maskQLine "\n" sv src
 };

/ Return nested lambda ranges. Root scope 0 covers the complete statement/file;
/ every `{...}` owns a child range. Strings/comments were masked beforehand.
.tst.dslScopes:{[masked]
    starts:enlist 0j;
    ends:enlist "j"$count masked;
    parents:enlist -1j;
    stack:enlist 0j;
    i:0;
    while[i<count masked;
        c:masked i;
        if[c="{";
            scopeId:"j"$count starts;
            starts,:i;
            ends,:"j"$count masked;
            parents,:last stack;
            stack,:scopeId];
        if[(c="}") and 1<count stack;
            closeId:last stack;
            ends[closeId]:i+1;
            stack:-1 _ stack];
        i+:1];
    flip `scope`start`end`parent!("j"$til count starts;starts;ends;parents)
 };

.tst.dslScopeAt:{[scopes;position]
    active:where (scopes[`start]<=position) and position<scopes`end;
    $[count active;"j"$last scopes[`scope] active;0j]
 };

/ Map each fixed DSL identifier declaration to the innermost lambda that owns
/ it. q determines locals for the whole lambda, so the complete range is marked
/ even when the assignment appears after an earlier use in that same lambda.
.tst.dslScopeRanges:{[masked;scopes]
    names:string key .tst.dslExports;
    rows:();
    i:0;
    while[i<count names;
        positions:.tst.dslDeclarationPositions[masked;names i];
        j:0;
        while[j<count positions;
            scopeId:.tst.dslScopeAt[scopes;positions j];
            rows,:enlist `name`scope`start`end!(
                `$names i;scopeId;scopes[scopeId;`start];scopes[scopeId;`end]);
            j+:1];
        i+:1];
    $[count rows;flip flip rows;
      ([] name:`symbol$();scope:`long$();start:`long$();end:`long$())]
 };

.tst.dslScopeArgument:{[lines]
    masked:.tst.dslMaskedSource lines;
    scopes:.tst.dslScopes masked;
    ranges:.tst.dslScopeRanges[masked;scopes];
    globals:distinct ranges[`name] where ranges[`scope]=0j;
    `ranges`base`globals!(ranges;0j;globals)
 };

.tst.dslNameShadowed:{[shadowed;name;at]
    nm:$[10h=type name;`$name;name];
    if[11h=type shadowed;:nm in shadowed];
    if[-11h=type shadowed;:nm~shadowed];
    if[not 99h=type shadowed;:0b];
    globals:$[`globals in key shadowed;(`symbol$()),shadowed`globals;`symbol$()];
    if[nm in globals;:1b];
    ranges:$[`ranges in key shadowed;shadowed`ranges;
        ([] name:`symbol$();scope:`long$();start:`long$();end:`long$())];
    if[not 98h=type ranges;:0b];
    position:"j"$at+$[`base in key shadowed;"j"$shadowed`base;0j];
    any 0b,(ranges[`name]=nm) and (ranges[`start]<=position) and position<ranges`end
 };

.tst.dslLineOffsets:{[lines]
    if[0=count lines;:`long$()];
    widths:1j+"j"$count each lines;
    0j,-1 _ sums widths
 };

.tst.dslShadowedNames:{[lines]
    ranges:.tst.dslScopeArgument[lines]`ranges;
    distinct ranges`name
 };

.tst.dslScopeWithGlobals:{[text;globals]
    ctx:.tst.dslScopeArgument "\n" vs text;
    ctx[`globals]:distinct (`symbol$()),ctx`globals,(`symbol$()),globals;
    ctx
 };

/ Enrich the otherwise bare q lookup error produced by source whose binding is
/ too dynamic for the lexical pass. Unrelated load failures retain their text.
.tst.dslLoadErrorHint:{[err;lines]
    message:.tst.toString err;
    bare:$[(count message) and first[message]="'";1 _ message;message];
    names:string key .tst.dslExports;
    matched:where bare~/:names;
    if[0=count matched;:message];
    name:`$names first matched;
    if[not name in .tst.dslShadowedNames lines;:message];
    message," -- local '",string[name],"' shadows a resQ DSL name; qualify the framework call as .tst.",string[name],"[...]"
 };

/ q reports only 'limit when a single lambda exceeds its internal expression
/ capacity. A desc body is one lambda, so make the otherwise opaque compiler
/ boundary actionable. Kept as a pure helper so the message contract is cheap
/ to verify on every run; nightly CI separately exercises the real q boundary.
.tst.limitLoadErrorHint:{[err]
    message:.tst.toString err;
    if[not message like "limit*";:message];
    message," -- a desc block is a single q lambda and this one exceeds q's",
        " per-lambda capacity (roughly 110-120 should blocks).",
        " Split it into several desc blocks, or group with alt{}."
 };

/ Return the source bounds of the expression containing `at`. Semicolons and
/ the nearest unmatched opener/closer delimit q expressions; strings/comments
/ are already blanked in `masked`. The end is exclusive.
.tst.dslExpressionBounds:{[masked;at]
    start: 0;
    depth: 0;
    i: at - 1;
    done: 0b;
    while[(i >= 0) and not done;
        c: masked i;
        $[c in "])}"; depth+: 1;
          c in "[({";
            $[depth > 0; depth-: 1; [start: i + 1; done: 1b]];
          (c = ";") and 0 = depth; [start: i + 1; done: 1b];
          ::];
        i-: 1;
    ];
    finish: count masked;
    depth: 0;
    i: at;
    done: 0b;
    while[(i < count masked) and not done;
        c: masked i;
        $[c in "[({"; depth+: 1;
          c in "])}";
            $[depth > 0; depth-: 1; [finish: i; done: 1b]];
          (c = ";") and 0 = depth; [finish: i; done: 1b];
          ::];
        i+: 1;
    ];
    start,finish
 };

/ Find the argument on the left of a temporary primitive marker in a q parse
/ tree. q is right-to-left and has no precedence hierarchy, so asking q's own
/ parser is materially safer than guessing whether `x+1 musteq y` means
/ `(x+1) musteq y` (it does not: the assertion's left argument is `1`).
.tst.dslMarkerLeft:{[tree;marker]
    if[(0h = type tree) and (3 <= count tree) and marker ~ first tree;
        :(1b;tree 1)];
    if[not 0h = type tree; :(0b;::)];
    found: .tst.dslMarkerLeft[;marker] each tree;
    hits: where first each found;
    $[count hits; found first hits; (0b;::)]
 };

.tst.dslParsedAs:{[source;target]
    parsed: @[{[s](1b;parse s)};source;{[e](0b;::)}];
    (first parsed) and target ~ last parsed
 };

/ Locate the exact source span q binds as the assertion's left argument. The
/ selected marker is a real dyadic primitive, so it has the same parse binding
/ as qspec's .q-hosted assertion functions. Candidate suffixes are then parsed
/ until one reproduces the marker node's left subtree.
.tst.dslAssertionLeftStart:{[txt;masked;at;width;adverb]
    bounds: .tst.dslExpressionBounds[masked;at];
    exprStart: first bounds;
    markers: ("xexp";"binr";"wavg";"wsum");
    available: markers where not {[source;word] any .tst.bareTokenAt[source;;word] each "j"$source ss word}[masked;] each markers;
    if[0 = count available; :0N];
    markerName: first available;
    markerText: markerName,adverb;
    marker: $[count adverb; first parse markerText,"[0;0]"; value markerName];
    / Only the completed source to the LEFT is needed. A constant dummy right
    / operand lets this work when the real operand opens a lambda that continues
    / on later physical lines (a common qspec mock idiom).
    marked: ((at - exprStart) # exprStart _ txt), markerText," 0";
    parsed: @[{[s](1b;parse s)};marked;{[e](0b;::)}];
    if[not first parsed; :0N];
    located: .tst.dslMarkerLeft[last parsed;marker];
    if[not first located; :0N];
    target: last located;
    leftText: .tst.rstrip at # txt;
    leftEnd: count leftText;
    / Widest candidate first; the first that reproduces the subtree wins, so
    / stop there instead of parsing every suffix of the expression.
    start: exprStart;
    while[start < leftEnd;
        if[.tst.dslParsedAs[(leftEnd - start) # start _ txt;target];
            / The widest match can begin with the whitespace that separates the
            / operand from a preceding word (`f each xs musteq ys`), or with
            / comment lines above the operand. Leave both outside the rewrite:
            / the generated call otherwise fuses with the word into one
            / identifier (each.tst.dsl.musteq), and a comment pulled inside
            / the brackets stops being one. The mask blanks comments, so
            / skipping its blanks skips them too.
            while[(start < leftEnd) and masked[start] in " \t\n"; start+: 1];
            :start];
        start+: 1];
    0N
 };

/ Find the rightmost unqualified infix assertion before `limit`. Prefix calls
/ (`musteq[a;b]`) are handled by the ordinary qualifier and are not rewritten.
.tst.rightmostInfixAssertion:{[masked;shadowed;limit]
    names: string key[.tst.asserts],`mock;
    / A name that is not a substring of the line cannot match in either form;
    / drop those before the interpreted per-name loop below.
    names: names where 0 < count each masked ss/: names;
    names: names iasc neg count each names;
    / Search only actual token occurrences. The old implementation walked every
    / character and tested every assertion name at each position. Since this
    / function is called again after each rewrite, one ordinary desc containing
    / dozens of assertions became cubic-looking work and could spend minutes in
    / loadTests. `ss` performs the same substring discovery in native code; the
    / exact boundary, shadow, adverb and RHS checks below preserve classification.
    best:(-1;"";0;"";0b);
    ni:0;
    while[ni<count names;
        name:names ni;
        qualifiedToken:".tst.",name;
        forms:(name;qualifiedToken);
        qualifiedFlags:01b;
        fi:0;
        while[fi<2;
            token:forms fi;
            qualified:qualifiedFlags fi;
            positions:(masked ss token);
            positions:positions where positions<limit;
            pi:0;
            while[pi<count positions;
                at:"j"$positions pi;
                width:count token;
                valid:$[qualified;
                    [rightAt:at+width;
                     leftOk:(0=at) or not masked[at-1] in .Q.a,.Q.A,.Q.n,"_`";
                     rightOk:(rightAt=count masked) or
                         not masked[rightAt] in .Q.a,.Q.A,.Q.n,"_";
                     leftOk and rightOk];
                    .tst.bareTokenAt[masked;at;name] and
                        not .tst.dslNameShadowed[shadowed;`$name;at]];
                if[valid;
                    after:at+width;
                    / An adjacent adverb travels with the name: qspec suites
                    / write `xs musteq' ys` and `x mustin\: y` (each-left).
                    next2:2 sublist after _ masked;
                    adverb:$[any ("\\:";"/:";"':")~\:next2; next2;
                        "'"~first next2; enlist "'"; ""];
                    after+:count adverb;
                    while[(after<count masked) and masked[after] in " \t\n";
                        after+:1];
                    / A qualified helper can also be an ordinary RHS value.
                    if[(after<count masked) and not masked[after] in "[;])}";
                        if[at>first best;
                            best:(at;name;width;adverb;qualified)]]];
                pi+:1];
            fi+:1];
        ni+:1];
    best
 };

/ Fully-qualified q functions cannot be used in infix syntax. Rewrite each
/ assertion as a left-bound projection (`lhs musteq rhs` ->
/ `.tst.musteq[lhs;] rhs`). This leaves the complete right-hand expression in
/ q's hands, works across physical lines, and preserves right-to-left binding.
.tst.rewriteInfixAssertions:{[shadowed;line]
    txt: (),line;
    limit: count txt;
    noScopedNames:shadowed~`resqNoDslShadows;
    globals:$[noScopedNames;`symbol$();99h=type shadowed;
        $[`globals in key shadowed;shadowed`globals;`symbol$()];
        (`symbol$()),shadowed];
    scopeArg:$[noScopedNames;`symbol$();.tst.dslScopeWithGlobals[txt;globals]];
    hasScopedShadows:$[noScopedNames;0b;
        (0<count globals) or 0<count scopeArg`ranges];
    / Keep the mask that located the assertion. The old loop immediately
    / recomputed the same byte-for-byte mask before binding its left operand.
    masked: .tst.maskQLine txt;
    pair: .tst.rightmostInfixAssertion[masked;scopeArg;limit];
    while[0 <= first pair;
        at: first pair;
        name: pair 1;
        width: pair 2;
        adverb: pair 3;
        explicitlyQualified: pair 4;
        leftStart: .tst.dslAssertionLeftStart[txt;masked;at;width;adverb];
        if[0N ~ leftStart;
            / Name the source: the caller reports this against a whole file.
            lineStart: 1 + last -1, where (at # txt) = "\n";
            lineText: (lineStart _ txt) til ((lineStart _ txt) ? "\n");
            '"resQ could not safely bind infix DSL call ",name,
                "; write it in prefix form, .tst.",name,"[actual;expected]. Source: ",
                .tst.lstrip 120 sublist lineText];
        rhsStart: at + width + count adverb;
        lhs: .tst.rstrip leftStart _ at # txt;
        rhs: rhsStart _ txt;
        gap: $[(count rhs) and first rhs in " \t"; ""; " "];
        target: $[explicitlyQualified; ".tst.",name; ".tst.dsl.",name];
        txt: (leftStart # txt), target,adverb,"[",lhs,";]",gap,rhs;
        / Re-scan the complete rewritten line: an assertion may live inside the
        / left operand (for example probe[{1 .tst.musteq 1f}] musteq 1). The
        / generated prefix call is skipped by rightmostInfixAssertion, so this
        / still terminates without maintaining fragile shifted offsets.
        limit: count txt;
        if[hasScopedShadows;scopeArg:.tst.dslScopeWithGlobals[txt;globals]];
        masked: .tst.maskQLine txt;
        pair: .tst.rightmostInfixAssertion[masked;scopeArg;limit];
    ];
    txt
 };

/ Is the resQ word at `at` used as the framework's function? Assertions and
/ mock always are: they are reserved words in qspec too. Every other word
/ (it, skip, pending, retry, before, after, fixture, ...) is an ordinary q
/ identifier that an application may use for a global or a table column, so
/ it is the framework's only where it is applied:
/   should["x"]{..}   before{..}   before ({..})   fixture `name
/   tempFile ".csv"   fixture each names           fixture'[names]
/ Anything else (`retry mustne 0`, `exec max retry from t`, `where pending`,
/ `delete skip from t`, `after-before`) is left for q to resolve.
.tst.dslWordUsedAsCall:{[masked;at;name]
    if[name in (string key .tst.asserts), enlist "mock"; :1b];
    rest: (at + count name) _ masked;
    if[0 = count rest; :0b];
    c: first rest;
    if[c in "[{'"; :1b];
    if[any (2 sublist rest) ~/: ("/:";"\\:"); :1b];
    if[not c in " \t\n"; :0b];
    tail: ((rest in " \t\n") ? 0b) _ rest;
    if[0 = count tail; :0b];
    if[first[tail] in "[{(`\""; :1b];
    (((tail in .Q.an) ? 0b) # tail) in ("each";"peach")
 };

/ Qualify only bare, executable DSL tokens. Symbols, strings, comments,
/ already-qualified names, and file-declared shadows are left byte-for-byte.
/ Candidate offsets come from native `ss`. The previous walk tested every DSL
/ name at every character (~350k bareTokenAt calls for an ordinary 30-test
/ desc), which made loading dominate suite time. DSL names are plain
/ identifiers, so two bare matches can never overlap and at most one name is
/ bare at any offset: qualifying each surviving offset is the same rewrite.
.tst.qualifyDslLine:{[shadowed;line]
    txt: (),line;
    if[0 = count txt; :""];
    masked: .tst.maskQLine txt;
    names: string key .tst.dslExports;
    hits: raze {[masked;shadowed;name]
        ps: "j"$masked ss name;
        ps where {[masked;shadowed;name;at]
            $[not .tst.bareTokenAt[masked;at;name]; 0b;
              .tst.dslNameShadowed[shadowed;`$name;at]; 0b;
              .tst.dslWordUsedAsCall[masked;at;name]]
          }[masked;shadowed;name] each ps
      }[masked;shadowed] each names;
    if[0 = count hits; :txt];
    pieces: (0,asc distinct hits) cut txt;
    raze enlist[first pieces], ".tst.dsl.",/: 1 _ pieces
 };

.tst.preprocessOrdinaryLine:{[lineNo;shadowed;line]
    if[not 1b ~ @[get; `.tst.app.expectationLineAnnotations; 1b];
        :.tst.rewriteSystemLoad line];
    annotated:.tst.annotateExpectationLineWith[lineNo;line;shadowed];
    .tst.rewriteSystemLoad annotated
 };

/ Bind DSL across complete q statements so an operator-leading continuation
/ (`expr` on one line, `musteq expected` on the next) retains its left operand.
/ Annotation already happened per physical line, preserving declaration lines;
/ qualification returns to per-line masking after the infix pass.
.tst.bindDslSource:{[shadowed;lines]
    lines: .tst.sourceText each lines;
    groups: .tst.statementLineIndexes lines;
    out: enlist ();
    / For each line that comes out, the index of the line it came from: the
    / blank lines between statements do not come out, so the two differ.
    from: `long$();
    i: 0;
    while[i < count groups;
        indexes: groups i;
        statementLines: lines indexes;
        / Most suites have no local whose name collides with the DSL. Rewrite
        / their self-contained physical lines first, then run one statement-wide
        / pass for operator-leading continuations. This preserves multiline q
        / binding while avoiding one whole-desc copy/rescan per ordinary assert.
        / A line that cannot bind by itself is left for the statement-wide pass.
        if[shadowed~`resqNoDslShadows;
            / A line that continues a multi-line string keeps its string.
            statementLines:{[inString;ln]
                .tst.outsideString[{[ln]
                    .[.tst.rewriteInfixAssertions;
                      (`resqNoDslShadows;ln);
                      {[source;err]source}[ln;]]}; inString; ln]
              }'[.tst.lineStartsInString statementLines; statementLines]];
        joined: "\n" sv statementLines;
        rewritten: .tst.rewriteInfixAssertions[shadowed;joined];
        scopeArg:$[shadowed~`resqNoDslShadows;`symbol$();
            .tst.dslScopeWithGlobals[rewritten;shadowed]];
        qualified:.tst.qualifyDslLine[scopeArg;rewritten];
        emitted: "\n" vs qualified;
        out,: emitted;
        / Extra lines from a rewrite belong to the final physical line.
        from,: indexes (til count emitted) & -1 + count indexes;
        i+: 1;
    ];
    (1 _ out; from)
 };

/ Transformed lines travel with their one-based positions in the input file.
/ Dropped comments, blank lines and command continuations all change those positions.
.tst.prepareTestSource:{[lines]
    ls: .tst.qlex.lineStructure lines;
    lines: ls`lines;
    live: ls`live;
    sys: ls`sys;
    / The lines that continue a multi-line string: their string part is data,
    / though each line is rewritten on its own below.
    inString:.tst.lineStartsInString lines;
    potential:.tst.dslPotentialShadowedNames lines;
    hasScopedNames:0<count potential;
    sourceScope:$[hasScopedNames;.tst.dslScopeArgument lines;`symbol$()];
    lineOffsets:$[hasScopedNames;.tst.dslLineOffsets lines;`long$()];
    rootShadowed:$[hasScopedNames;
        [rootRanges:sourceScope`ranges;
         distinct rootRanges[`name] where rootRanges[`scope]=0j];
        `resqNoDslShadows];
    out: enlist ();            / sentinel keeps the accumulator heterogeneous
    origin: `long$();          / the file line of each line in `out`
    i: 0;
    n: count lines;
    while[i < n;
        emittedBefore: count out;
        skipTo: i;
        ln: lines i;
        $[not live i;
            ::;
          sys i;
            / Rewrite \cmd -> system "cmd"; the trailing ";" terminates the
            / statement so it does not chain into the next line when the whole
            / file is joined and value'd (\cmd was line-terminated; system
            / "..." is not).
            [ / q joins the lines that continue a command to it
              / (\t a:select ... / ` where ...`), skipping blank and
              / comment lines between them.
              more: .tst.commandContinuation[lines; i];
              body: "\n" sv (enlist 1 _ ln), lines more;
              / the lines it took are not read again (see the loop's end)
              if[count more; skipTo: last more];
              esc: ssr[ssr[ssr[body; "\\"; "\\\\"]; "\""; "\\\""]; "\n"; "\\n"];
              / A `\l <path>` loads the code-under-test. Route it through
              / .tst.sysl instead of bare `system "l ..."` so coverage can
              / instrument the freshly-loaded source.
              $[(0 = count more) and (body ~ "l") or body like "l *";
                  [ pathArg: $[body ~ "l"; ""; .tst.loadCommandPath 2 _ body];
                    pEsc: ssr[ssr[pathArg; "\\"; "\\\\"]; "\""; "\\\""];
                    out,: enlist ".tst.sysl \"", pEsc, "\";" ];
                  out,: enlist "system \"", esc, "\";" ] ];
            / Ordinary line (includes "/ text" line comments).
            [lineScope:sourceScope;
             p:$[inString i; .tst.stringPrefixLength ln; 0];
             if[hasScopedNames;lineScope[`base]:p+lineOffsets i];
             out,: enlist .tst.outsideString[.tst.preprocessOrdinaryLine[i + 1;lineScope;]; inString i; ln]] ];
        if[emittedBefore < count out; origin,: (i + 1) & n];
        i: 1 + i | skipTo;
    ];
    bound: .tst.bindDslSource[rootShadowed;1 _ out];
    `lines`sourceLines!(bound 0; origin bound 1)
 };

/ Text-only view for DSL rewriting callers.
.tst.preprocessScript:{[lines] (.tst.prepareTestSource lines)`lines};

/ Delegated to unified lib/qlex.q scanner.
.tst.commandContinuation: .tst.qlex.commandContinuation;
.tst.loadCommandPath: .tst.qlex.loadCommandPath;

/ `system "l src/x.q";` with the path inside the one string literal. It is the
/ same load as `\l src/x.q`, and coverage has to see it the same way: left as
/ a bare system call, the file was loaded but never instrumented, and its
/ functions were reported as 0% covered. Returns "" when the line is not
/ exactly that statement.
.tst.rewriteLiteralSystemLoad:{[ln;lt]
    bracketed: "system[\"l " ~ 10 # lt;
    pfx: $[bracketed; "system[\"l "; "system \"l "];
    if[(not bracketed) and not pfx ~ (count pfx) # lt; :""];
    body: (count pfx) _ lt;
    / first quote that is not escaped ends the literal
    escaped: 0b, -1 _ body = "\\";
    closing: first (where (body = "\"") and not escaped), count body;
    if[closing = count body; :""];
    if[any (closing # body) = "\\"; :""];
    rest: trim (closing + 1) _ body;
    if[bracketed;
        if[not any rest ~/: (enlist "]"; "];"); :""];
        rest: $[2 = count rest; enlist ";"; ""]];
    if[(not bracketed) and not any rest ~/: (""; enlist ";"); :""];
    path: .tst.loadCommandPath closing # body;
    if[0 = count path; :""];
    (((count ln) - count lt) # ln), ".tst.sysl \"", path, "\"", rest
 };

/ Validate a computed expression for `.tst.sysl (<expr>)`: single balanced
/ expression with no top-level semicolon and no line comment (wrapping a line
/ comment in parens would place the closing `)` inside the comment).
.tst.rewriteComputedSystemExpr:{[expr]
    trimmed: .tst.rstrip .tst.lstrip expr;
    if[0 = count trimmed; :""];
    lx: .tst.qlex.lexLines enlist trimmed;
    if[any 3 = lx`states; :""];
    masked: .tst.maskQLine trimmed;
    depth: sums (masked in "([{") - masked in ")]}";
    if[(any depth < 0) or 0 <> last 0, depth; :""];
    if[any (masked = ";") and depth = 0; :""];
    / The text must be an expression q can read on its own. A line that ends
    / inside a string (the path goes on below) is balanced and has no
    / semicolon, and wrapped in parentheses it put the closing one inside
    / the string.
    if[`resqUnreadable ~ @[{[text] parse text; `ok}; trimmed; {[e] `resqUnreadable}]; :""];
    trimmed
 };

/ Rewrite runtime `system "l ", <expr>` and `system["l ", <expr>]` loads (with
/ or without trailing `;`) into `.tst.sysl (<expr>)` so coverage can instrument
/ them. Ambiguous, multi-statement, commented, or unbalanced lines stay verbatim.
.tst.rewriteSystemLoad:{[ln]
    lt: .tst.lstrip ln;
    literal: .tst.rewriteLiteralSystemLoad[ln;lt];
    if[count literal; :literal];
    bracketed: "system[\"l \"" ~ 11 # lt;
    pfx: $[bracketed; "system[\"l \""; "system \"l \""];
    if[(not bracketed) and not pfx ~ (count pfx) # lt; :ln];
    rt: .tst.rstrip (count pfx) _ lt;
    after: .tst.lstrip rt;
    if[(0 = count after) or "," <> first after; :ln];
    after: 1 _ after;
    hasSemi: (0 < count after) and ";" = last after;
    if[hasSemi; after: .tst.rstrip -1 _ after];
    if[bracketed;
        if[(0 = count after) or "]" <> last after; :ln];
        after: -1 _ after];
    expr: .tst.rewriteComputedSystemExpr after;
    if[0 = count expr; :ln];
    indent: (count ln) - count lt;
    (indent # ln), ".tst.sysl (", expr, ")", $[hasSemi; ";"; ""]
 };

/ Delegated to unified lib/qlex.q scanner.
.tst.lstrip: .tst.qlex.lstrip;
.tst.bracketDelta: .tst.qlex.bracketDelta;

/ Group raw source lines into top-level statements. A new top-level statement
/ begins only when bracket nesting is back to 0 AND the line is a non-blank
/ column-1 line (q's script continuation rule: leading whitespace continues the
/ previous statement). A line inside an unbalanced {([ ... keeps accumulating
/ regardless of its leading column, so a multi-line `desc[...]{ ... };` block
/ stays ONE statement. Return its indexes so a continuation across a dropped
/ blank line still points to the exact physical line in the original file.
.tst.statementLineIndexes:{[lines]
    / Counted over the whole text: a bracket in a multi-line string is text.
    / Counting each line on its own merged the statements after a string
    / with a bracket in it (TorQ's usage texts) into it.
    netBrackets: .tst.lineBracketCounts lines;
    inStr: .tst.lineStartsInString lines;
    out: ();              / one index vector per statement
    depth: 0;             / current unbalanced bracket depth
    i: 0;
    n: count lines;
    while[i < n;
        ln: lines i;
        blank: 0 = count .tst.rstrip ln;
        leadWs: (0 < count ln) and (first ln) in " \t";
        inS: inStr i;
        / Continue the current statement when inside an open multi-line string,
        / when brackets are still open, or on a whitespace-led continuation line.
        cont: (0 < count out) and (inS or (depth > 0) or leadWs or blank);
        $[blank and (0 = depth) and not inS;
            ::;                                   / separator between statements
          cont;
            out[(count out)-1],: i;
            out,: enlist enlist i                 / start a new top-level stmt
        ];
        depth +: netBrackets i;
        if[depth < 0; depth: 0];                  / defensive: never go negative
        i +: 1;
    ];
    out
 };

/ Statement text and its one-based start line for the evaluator and diagnostics.
.tst.groupStatements:{[lines]
    lines: .tst.sourceText each lines;
    {[lines;ix] (1 + first ix; lines ix)}[lines] each .tst.statementLineIndexes lines
 };

/ Parse-only localization of a load error. Re-grouping the ORIGINAL source into
/ top-level statements and `parse`-ing each (NOT `value`) finds the first
/ statement q cannot PARSE -- i.e. the syntax error -- with ZERO side effects
/ (no re-execution, so already-run statements are never run twice). System
/ commands (\l, \d, ...) and comment/terminator statements are skipped because
/ `parse` cannot handle them and they are not where a user's syntax error lives.
/ Returns the 1-based original line of the first un-parseable statement, or 0N
/ when every statement parses (a RUNTIME error -- caller keeps the plain message).
.tst.localizeSyntaxError:{[content]
    stmts: .tst.groupStatements content;
    if[0 = count stmts; :0N];
    / 1b = "fine / not parseable in isolation" (system command, comment, or a
    / multi-line {} fragment that only parses whole); 0b = genuine parse failure.
    okFlags: {[st]
        joined: "\n" sv @[.tst.preprocessScript; st 1; {()}];
        lt: .tst.lstrip joined;
        if[0 = count lt; :1b];
        if[(lt like "system \"*") or lt like ".tst.sysl*"; :1b];
        @[{parse x; 1b}; joined; {0b}]
    } each stmts;
    bad: where not okFlags;
    $[count bad; stmts[first bad; 0]; 0N]
 };

/ Evaluate a preprocessed script the way q's own `\l` does: line by line, NOT as
/ one `value "\n" sv lines` blob. q's loader is line-buffered - each PHYSICAL
/ line is its own statement, except a leading-whitespace line continues the
/ previous code line (concatenated). `value` of a newline-joined string does NOT
/ honour that: it re-lexes the whole blob, so a complete statement followed by a
/ newline + an operator-led line gets merged by the parser. Two concrete
/ divergences this fixes (both invisible to `\l`, both broke the blob `value`):
/   * Bare continuation:  `r:5` <newline> `  +6`  -> `\l` makes r=11; blob value
/     parses `r:5` then a standalone `+6` and errors ('r / rank).
/   * Bare line comment:   `x:5` <newline> `/ c`  -> `\l` ignores the comment;
/     blob value sees `x:5\n/ c` and parses `5 /` as the over-adverb ('handle).
/ Trailing inline comments (`x:5 / note`) have the same failure mode and are
/ likewise fixed because each line is now value'd alone, exactly as `\l` lexes it.
/ Algorithm (mirrors q): drop standalone comment lines FIRST so a following
/ leading-whitespace line continues the previous CODE line across the comment
/ (this is what `\l` does); regroup with .tst.groupStatements (continuation +
/ blank-transparent); value each statement in source order. A standalone comment
/ is a line whose lstrip begins with "/". Block comments and \-rewrites are
/ already resolved by preprocessing. Return (failed; error; original line).
/ Trapping each statement keeps its position local even if it loads another script.
.tst.evaluateTestSource:{[source]
    lines: source`lines;
    inStr: .tst.lineStartsInString lines;
    isComment: (not inStr) and {lt: .tst.lstrip x; (0 < count lt) and "/" = first lt} each lines;
    kept: where not isComment;
    stmts: .tst.groupStatements lines kept;
    numbers: source[`sourceLines] kept;
    i: 0;
    while[i < count stmts;
        st: stmts i;
        result: @[{value x; (0b;"")}; "\n" sv st 1; {(1b;x)}];
        if[first result; :(1b; last result; numbers (st 0) - 1)];
        i+:1];
    (0b; ""; 0Nj)
 };

/ Legacy text-only callers expect q to signal on error and return null on success.
.tst.evalPreprocessed:{[lines]
    source: `lines`sourceLines!(lines; 1 + til count lines);
    result: .tst.evaluateTestSource source;
    if[first result; 'result 1];
    (::)
 };

.tst.loadTests:{[paths]
    tests: .tst.selectTestFiles .tst.findTests paths;
    .tst.app.discoveredFiles: tests;
    .tst.app.loadedFiles: ();
    .tst.app.fileContexts: ()!();
    .tst.app.emptyFiles: ();
    / Test identities declared so far in this run; see numberDuplicateTests.
    .tst.app.declaredTestIds: ();
    if[0 = count tests;
        -1 "WARNING: No test files found";
        unmatched: @[get; `.tst.app.unmatchedQFiles; {()}];
        if[count unmatched;
            -1 "  ", string[count unmatched], " .q file(s) did not match the test file patterns ",
                (", " sv @[get; `.tst.app.testFilePatternsUsed; {()}]), ", e.g. ",
                .resq.util.pathToString first unmatched;
            -1 "  Rename them, pass them explicitly, set testFilePatterns in resq.json,";
            -1 "  or run them through bin/qspec, which loads every .q file like qspec does."];
        :()];

    / qspec suites often keep helpers in .tst (qspec's own .tst is small).
    / resQ's is not: a helper named like an internal (.tst.toString,
    / .tst.config, ...) broke the runner with an unrelated error, or with no
    / report at all when the function it replaced was one the error path
    / needs. Snapshot the framework's functions and check after every file.
    / On the qspec path any such assignment is a name clash: the definition is
    / put back and the file fails. A native suite may replace an internal on
    / purpose (resQ's own tests do), so there the definition is put back only
    / when the file then failed to load, which is the accidental case.
    fwNames: {` sv' x,'key[x] except `} `.tst;
    fwNames: fwNames where {(type @[get;x;{::}]) within 100 104h} each fwNames;
    .tst.frameworkFunctionSnapshot: fwNames!get each fwNames;

    .tst.loadTestFile each tests;
    ::
 };

/ The sandbox name is stable for a given absolute path. The hash distinguishes
/ paths such as test-a.q and test_a.q that sanitize to the same identifier.
.tst.testFileNamespace:{[absPath;rootLoad]
    if[rootLoad; :`.];
    cleanP: absPath;
    cleanP[where not cleanP in .Q.a,.Q.A,.Q.n]: first "_";
    ns: `$".sandbox_S", cleanP, "_", 8 # raze string md5 absPath;
    .tst.app.sandboxNamespaces: distinct .tst.app.sandboxNamespaces, `$1 _ string ns;
    ns
 };

.tst.recordEmptyTestFile:{[p;empty;helper]
    msg: "File ", p, $[empty;" is empty and added no tests.";" loaded but added no tests."];
    .tst.app.emptyFiles,: enlist p;
    if[not helper; -1 "WARNING: ", msg];
    if[.tst.app.strict and not helper;
        `.tst.app.loadErrors upsert `file`error`type!(`$p; msg; `emptyFile)];
 };

/ Preprocessing can signal before evaluation starts. Only in that case use
/ parse to locate a syntax error. Successful statements must never run twice.
.tst.reportTestSourceError:{[p;content;e;lineNo]
    if[.resq.util.runInterrupted[]; :()];
    e: .tst.dslLoadErrorHint[e;content];
    if[all e in " "; e: "q signalled an unnamed error"];
    if[null lineNo; lineNo: @[.tst.localizeSyntaxError; content; {0N}]];
    if[not null lineNo;
        stmts: @[.tst.groupStatements; content; {()}];
        hits: stmts where stmts[;0] = lineNo;
        stmtTxt: .tst.lstrip $[count hits; "\n" sv (first hits) 1;
            lineNo <= count content; .tst.sourceText content lineNo - 1; ""];
        excerpt: (80 & count stmtTxt) # stmtTxt;
        e: e, " (near line ", string[lineNo], $[count excerpt; ": ", excerpt; ""], ")"];
    e: .tst.limitLoadErrorHint e;
    -1 "CRITICAL LOAD ERROR in ", p, $[null lineNo; ""; " near line ", string lineNo], ": ", e;
    `.tst.app.loadErrors upsert `file`error`type!(`$p; e; `load);
 };

.tst.loadSelectedTestFile:{[p;preCount]
    if[not .resq.util.pathExists p;
        -1 "ERROR: Test file not found: ", p;
        `.tst.app.loadErrors upsert `file`error`type!(`$p;"the test file disappeared between discovery and loading";`load);
        :1b];
    if[not .tst.app.quiet; -1 "Loading Test: ", p];
    .tst.app.loadedFiles,: enlist p;
    absPath: .tst.canonicalPath p;
    helper: 1b~@[get;`.tst.app.qspecDiscovery;0b];
    rootLoad: helper or 1b~@[get;`.tst.app.rootLoad;0b];
    ns: .tst.testFileNamespace[absPath;rootLoad];
    .tst.currentNs: ns;
    .tst.context: ns;
    .resq.FILELOADING: .resq.util.pathToHsym absPath;
    .utl.FILELOADING: .resq.FILELOADING;
    content: @[read0; .resq.FILELOADING; {[p;e]
        -1 "ERROR reading ", p, ": ", e;
        `.tst.app.loadErrors upsert `file`error`type!(`$p; e; `read);
        `resqUnreadable
      }[p]];
    if[`resqUnreadable ~ content; :1b];
    if[0 = count content; .tst.recordEmptyTestFile[p;1b;helper]; :0b];

    if[not rootLoad; value string[ns],".init:0;"];
    system "d ", string ns;
    .tst.assertState: .tst.defaultAssertState;
    .tst.app.numberingTests: 1b;
    / Keep the repair function itself available if a file shadows it.
    restoreOverrides: .tst.restoreFrameworkOverrides;
    result: @[{.tst.evaluateTestSource .tst.prepareTestSource x}; content; {(1b;x;0Nj)}];
    qspec: helper or 1b~@[get;`.tst.app.qspecCompat;0b];
    changed: $[qspec or first result; restoreOverrides[p;content]; `symbol$()];
    failures: .tst.toString each .tst.assertState.failures;
    if[first result; .tst.reportTestSourceError[p;content;result 1;result 2]];
    if[(not first result) and count failures;
        e: "an assertion outside any test failed while the file was loading: ", "; " sv failures;
        -1 "CRITICAL LOAD ERROR in ", p, ": ", e;
        `.tst.app.loadErrors upsert `file`error`type!(`$p; e; `load)];
    .tst.reportFrameworkOverrides[p;changed];
    failed: (first result) or (0 < count failures) or 0 < count changed;
    if[(not failed) and preCount = count .tst.app.allSpecs;
        .tst.recordEmptyTestFile[p;0b;helper]];
    / Fully evaluated files keep their suites even when a top-level assertion
    / or framework-name collision is reported. Only interrupted evaluation
    / leaves partial declarations to discard.
    first result
 };

/ One protected operation per selected file. A read, setup, evaluation or
/ reporting error takes the same path back to the caller's runtime context.
.tst.loadTestFile:{[path]
    if[.resq.util.runInterrupted[]; :()];
    p: .resq.util.pathToString path;
    ctx: .tst.captureRuntimeContext[];
    restore: .tst.restoreRuntimeContext;
    assertState: .tst.assertState;
    numberingSet: `numberingTests in key `.tst.app;
    numbering: @[get;`.tst.app.numberingTests;0b];
    preCount: count .tst.app.allSpecs;
    idCount: count .tst.app.declaredTestIds;
    / The namespace the file is about to be loaded into, as below.
    rootLoad: (1b~@[get;`.tst.app.qspecDiscovery;0b]) or 1b~@[get;`.tst.app.rootLoad;0b];
    ns: .tst.testFileNamespace[.tst.canonicalPath p;rootLoad];
    before: .tst.fileLoadSnapshot ns;
    preContext: @[get; `.tst.context; {`}];
    aborted: .[.tst.loadSelectedTestFile; (p;preCount); {[p;e]
        -1 "CRITICAL LOAD ERROR in ", p, ": ", e;
        `.tst.app.loadErrors upsert `file`error`type!(`$p;e;`load);
        1b
      }[p]];
    / A file that was cut short leaves nothing behind; one that loaded a
    / database or installed top-level mocks gets them back for its own suites.
    .[{[aborted;p;ns;rootLoad;before;cwd]
        $[1b~aborted; .tst.undoFileLoad[ns;rootLoad;before];
          .tst.rememberFileContext[p;ns;before;cwd]]
      }; (aborted;p;ns;rootLoad;before;.tst.toString ctx`cwd); {[p;e]
        -1 "WARNING: could not settle what loading ", p, " left behind: ", e}[p]];
    .tst.context: preContext;
    restore ctx;
    .tst.assertState: assertState;
    $[numberingSet; .tst.app.numberingTests: numbering; delete numberingTests from `.tst.app];
    if[aborted;
        .tst.app.declaredTestIds: idCount # .tst.app.declaredTestIds;
        if[preCount < count .tst.app.allSpecs;
            .tst.app.allSpecs: preCount # .tst.app.allSpecs;
            -1 "  -> Rolled back partial specs from ", p]];
    ::
 };

/ Restore framework functions a test file redefined and fail the file with a
/ message that names the helper to rename. Only names the file assigns in its
/ own source count: the framework legitimately swaps some of its functions
/ while a file loads (coverage) and stores user hooks in function slots.
.tst.restoreFrameworkOverrides:{[p;content]
    snapshot: @[get; `.tst.frameworkFunctionSnapshot; {()!()}];
    if[0 = count snapshot; :`symbol$()];
    names: key snapshot;
    changed: names where not snapshot[names] ~' @[get;;{::}] each names;
    if[0 = count changed; :`symbol$()];
    / sourceAssignedTstNames is itself a resQ function the file may have
    / replaced; the snapshot holds the real one.
    finder: $[`.tst.sourceAssignedTstNames in names;
        snapshot `.tst.sourceAssignedTstNames;
        .tst.sourceAssignedTstNames];
    assigned: @[finder; content; {[e] `symbol$()}];
    changed: changed inter assigned;
    if[0 = count changed; :`symbol$()];
    {[snapshot;name] name set snapshot name}[snapshot] each changed;
    changed
 };

/ Fail the file whose source replaced resQ functions, naming them.
.tst.reportFrameworkOverrides:{[p;changed]
    if[0 = count changed; :()];
    shown: ", " sv string changed;
    msg: "redefines resQ internal ", shown, " (resQ's .tst namespace is larger than ",
        "qspec's). The framework definition was restored; rename the helper, e.g. ",
        ".myTests.", last "." vs string first changed;
    -1 "ERROR: ", p, " ", msg;
    `.tst.app.loadErrors upsert `file`error`type!(`$p; msg; `frameworkOverride);
 };

/ `.tst.<name>` targets of `:`/`::` assignments in code (not strings or
/ comments), as fully qualified symbols.
.tst.sourceAssignedTstNames:{[content]
    code: "\n" sv .tst.maskQLines content;
    starts: "j"$code ss ".tst.";
    starts: starts where {[code;at] (at = 0) or not code[at - 1] in .Q.an,"."}[code] each starts;
    identChars: .Q.an;
    names: {[code;identChars;at]
        from: at + 5;
        width: (from _ code) ? first (from _ code) except identChars;
        rest: ltrim (from + width) _ code;
        $[(width > 0) and ":" = first rest; `$".tst.", width # from _ code; `]
      }[code;identChars] each starts;
    distinct names except `
 };

/ Canonical file selection boundary. Sharding extends this function later; all
/ callers already share it so normal and isolated execution cannot diverge.
.tst.selectTestFiles:{[files]
    ordered:files iasc .resq.util.pathToString each files;
    .tst.app.allDiscoveredFiles:ordered;
    shardIndex:"j"$@[get;`.tst.app.shardIndex;0j];
    shardCount:"j"$@[get;`.tst.app.shardCount;1j];
    if[1>shardCount;'"shardCount must be > 0"];
    if[(0>shardIndex) or shardIndex>=shardCount;
        '"shardIndex must be >= 0 and less than shardCount"];
    unit:@[get;`.tst.app.shardUnit;`file];
    selected:$[unit~`file;
        ordered where shardIndex=(til count ordered) mod shardCount;
        ordered];
    .tst.app.shardAllFileCount:"j"$count ordered;
    .tst.app.shardSelectedFileCount:"j"$count selected;
    if[unit~`file;
        .tst.app.shardAllUnitCount:"j"$count ordered;
        .tst.app.shardSelectedUnitCount:"j"$count selected];
    .tst.app.emptyShard:(0<count ordered) and 0=count selected;
    .tst.orderItems[selected;"files"]
 };

.tst.matchesTestPatterns:{[patterns;path] any (last "/" vs path) like/: patterns};

.tst.findTests:{[paths]
    / Ensure paths is a list
    ps: $[10h = type paths; enlist paths; 0h = type paths; paths; enlist paths];
    / De-dup on the CANONICAL absolute path, not the raw spelling: passing the
    / same file under two spellings (resq test ./x.q x.q) must register and run
    / it ONCE. Raw-string `distinct` saw "./x.q" and "x.q" as different, so the
    / file loaded - and DEFINED - twice. Absolutizing+normalizing first unifies
    / them. loadTests later derives its sandbox from the same canonical form, so
    / making paths absolute here is invariant-preserving.
    ps: distinct .tst.canonicalPath each ps;

    / Explicit q file paths are always honored. Directory scans are filtered
    / to a configurable list of test-file glob patterns so we don't load
    / helper/repro/dependency files. Defaults preserve historical behavior
    / (test_*.q, *_test.q); override via .resq.config.testFilePatterns
    / (a list of strings) or the testFilePatterns key in resq.json.
    patterns: @[get; `.resq.config.testFilePatterns; {("test_*.q"; "*_test.q")}];
    if[10h = type patterns; patterns: enlist patterns];
    / The compatibility launcher targets existing qspec trees, whose pinned
    / public suites use qspec_test_*.q.  Preserve ordinary resQ defaults and do
    / not second-guess an explicit resq.json testFilePatterns override.
    qspecMode:1b~@[get;`.tst.app.qspecCompat;0b];
    patternsExplicit:1b~@[get;`.tst.configTestFilePatternsExplicit;0b];
    if[qspecMode and not patternsExplicit;
        patterns:distinct patterns,enlist "qspec_test_*.q"];
    / qspec's loader takes every *.q file under a directory. bin/qspec asks for
    / the same so an existing tree (tests/pricing.q, tests/specs/fx.q) is found
    / without renaming; an explicit resq.json testFilePatterns still wins.
    if[(1b~@[get;`.tst.app.qspecDiscovery;0b]) and not patternsExplicit;
        patterns:enlist "*.q"];

    if[not `loadErrors in key `.tst.app;
        .tst.app.loadErrors: flip `file`error`type!(`symbol$(); (); `symbol$())];
    entries: .tst.discoveryKey[1b;1b;] each ps;
    kinds: type each entries;
    directFiles: ps where (-11h = kinds) and ps like "*.q";
    dirs: where 11h = kinds;

    / Any explicit arg that is neither an existing file nor an existing
    / directory is a user mistake (typo, deleted path, ...). Historically these
    / were silently dropped, so a run could "succeed" while quietly skipping the
    / file the user asked for. Record each as a load error so the run fails with
    / EXIT.LOAD_ERROR (4) and the missing path is reported.
    missing: ps where () ~/: entries;
    if[0 < count missing;
        {[m]
            -1 "ERROR: Explicit test path not found: ", m;
            `.tst.app.loadErrors upsert `file`error`type!(`$m; "Explicit test path not found"; `missing);
        } each missing;
    ];

    / A path that names an existing file resQ does not load. It was dropped
    / without a word, so `resq test spec_orders.txt tests` ran the directory
    / and reported success for a file it never opened. A shell glob can name
    / such files by accident (tests/*), so this is an error under -strict and
    / a warning otherwise.
    unsupported: ps where (-11h = kinds) and not ps like "*.q";
    {[p] .tst.discoveryError[p;"an explicit path that is not a .q file is not run";0b]} each unsupported;

    .tst.app.discoveryUnreadable: 0#enlist "";
    discovered: distinct raze .tst.scanSuffix[".q";0;1b;;]'[ps dirs;entries dirs];
    isNamedTest: .tst.matchesTestPatterns[patterns;];
    files: distinct directFiles, discovered where isNamedTest each discovered;
    / A directory lists a test file that cannot be opened: a symbolic link to
    / a file that is gone. Its tests did not run and nothing said so.
    gone: distinct .tst.app.discoveryUnreadable;
    gone: gone where isNamedTest each gone;
    {[p] .tst.discoveryError[p;"the directory lists this test file and it cannot be opened; a symbolic link to a missing file?";0b]} each gone;
    / Remembered so "No test files found" can say why, which is the first
    / thing a qspec tree with unprefixed file names hits.
    .tst.app.unmatchedQFiles: discovered where not isNamedTest each discovered;
    .tst.app.testFilePatternsUsed: patterns;

    / Return convention-matching discovered tests plus explicit files.
    files
 };

/ Native key returns a file handle, a directory listing, or () for a missing path.
/ Use generic null for an OS error so the caller cannot mistake it for a missing
/ explicit path. An inaccessible directory symlink is intentionally not followed.
.tst.discoveryKey:{[report;explicit;p]
    @[key;.resq.util.pathToHsym p;{[report;explicit;p;e]
        if[report; if[explicit or not .tst.isSymlink p; .tst.discoveryError[p;e;explicit]]];
        (::)
      }[report;explicit;p]]
 };

.tst.discoveryError:{[p;e;explicit]
    msg:"Incomplete test discovery: ",p," (",e,")";
    failure:explicit or 1b~@[get;`.tst.app.strict;0b];
    -1 $[failure;"ERROR: ";"WARNING: "],msg;
    $[failure; `.tst.app.loadErrors upsert `file`error`type!(`$p;msg;`discovery);
        .tst.recordDiagnostic[`loading;`warning;`discovery;msg;enlist[`file]!enlist .tst.repoRelativePath p]];
    ::
 };

/ True when `p` is a symbolic link. q has no native lstat, so we shell out to
/ `test -L <p>; echo $?` - the same exit-code-absorbing idiom the golden harness
/ uses. `test -L` exits 0 for a symlink, 1 otherwise; appending `; echo $?` makes
/ the shell always exit 0 (so q's `system` never signals 'os) and prints the real
/ exit code on the last stdout line, which we read back. The path is shell-quoted
/ (its closing quote must stay attached to the path, so quote in a separate step:
/ q is right-to-left and would otherwise fold the trailing text into the path
/ before quoting).
.tst.isSymlink:{[p]
    q: .resq.util.shellQuote .resq.util.pathToString p;
    out: @[system; "test -L ", q, "; echo $?"; {[e] enlist "1"}];
    / `echo $?` captures as a 1-char string ("0"), so compare as a string and
    / parse it: exit code 0 from `test -L` means the path is a symlink.
    $[0 = count out; 0b; 0 = "J" $ last out]
 };

.tst.squeezeSlashes:{[s] s where not (s = "/") and "/" = prev s};

/ Symbolic links under a directory root, collected in one subprocess: (known; paths).
/ Uses a trailing slash so an explicit symlinked root directory is still scanned
/ while symlinked subdirectories beneath it are recorded without descending.
/ When `find` cannot run or exits non-zero (e.g. an unreadable subtree), `known`
/ is 0b and callers fall back safely to per-directory .tst.isSymlink checks.
.tst.symlinksUnder:{[p]
    root: .resq.util.pathToString p;
    if[(0 < count root) and not "/" = last root; root,: "/"];
    @[{[r] (1b; `$.tst.squeezeSlashes each system "find ", .resq.util.shellQuote[r], " -type l 2>/dev/null")};
      root; {[e] (0b; `symbol$())}]
 };

/ A general suffix scan (also used by snapshot inventory) is best effort.
/ Only discovery of the requested test paths contributes to the run verdict.
.tst.suffixMatch:{[suffix;path]
    p:.resq.util.pathToString path;
    .tst.scanSuffix[suffix;0;0b;p;.tst.discoveryKey[0b;1b;p]]
 };

.tst.scanSuffix:{[suffix;depth;report;p;entry]
    if[-11h=type entry; :$[p like ("*",suffix);enlist p;0#enlist ""]];
    if[11h<>type entry; :0#enlist ""];
    found:.tst.symlinksUnder p;
    .tst.scanSuffixWith[suffix;depth;report;first found;last found;p;entry]
 };

.tst.scanSuffixWith:{[suffix;depth;report;known;links;p;entry]
    if[-11h=type entry; :$[p like ("*",suffix);enlist p;0#enlist ""]];
    if[11h<>type entry; :0#enlist ""];
    if[depth>32;
        if[report; .tst.discoveryError[p;"maximum directory depth exceeded";0b]];
        :0#enlist ""];

    names:string entry;
    names:names where not names like ".*";
    if[0=count names; :0#enlist ""];
    base:$["/"=last p;p;p,"/"];
    paths:base ,/: names;
    entries:.tst.discoveryKey[report;0b;] each paths;
    kinds:type each entries;
    files:paths where (-11h=kinds) and paths like ("*",suffix);
    / key gives () for a name the listing holds and the system cannot open.
    if[report;
        unreadable:paths where (()~/:entries) and paths like ("*",suffix);
        if[count unreadable;
            .tst.app.discoveryUnreadable:@[get;`.tst.app.discoveryUnreadable;{0#enlist ""}],unreadable]];
    / Follow symlinked files, but never descend into a directory cycle.
    dirs:where 11h=kinds;
    if[count dirs;
        dirs:dirs where not $[known; (`$.tst.squeezeSlashes each paths dirs) in links; .tst.isSymlink each paths dirs]];
    files,raze .tst.scanSuffixWith[suffix;depth+1;report;known;links;;]'[paths dirs;entries dirs]
 };
