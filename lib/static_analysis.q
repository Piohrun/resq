/ lib/static_analysis.q - Static Code Analysis Utilities
/ ============================================================================

.resq.require .resq.PKGLOADING,"/qlex.q"
.resq.require .resq.PKGLOADING,"/loader.q"

.tst.static.toStr:{[x] $[10h=type x; x; string x] }

.tst.static.rstrip: .tst.qlex.rstrip

/ Return source lines with comments, strings, block comments and everything
/ after a script terminator replaced by spaces. Line lengths are preserved, so
/ an offset into the masked text indexes the same character in the raw text.
/ Delegates to the unified lexer (.tst.qlex.maskLines) while keeping live
/ `\cmd` lines (comment-stripped) visible to legacy callers.
.tst.static.maskLines:{[inputLines]
    .tst.qlex.maskLines[inputLines; 0b; 0b; 1b]
 }

.tst.static.validFunctionName:{[name]
    n: trim .tst.static.toStr name;
    if[not count n; :0b];
    allowed: .Q.a, .Q.A, .Q.n, "._";
    if[not all n in allowed; :0b];
    if[first[n] in .Q.n, "_"; :0b];
    if[n like "*..*"; :0b];
    1b
 }

/ Return the exact q identifiers present in executable source. Delegates to
/ the unified lexer (.tst.qlex.symbolTokens).
.tst.static.symbolTokens:{[source]
    .tst.qlex.symbolTokens source
 }

.tst.static.hasExactSymbol:{[source;name]
    .tst.static.toStr[name] in .tst.static.symbolTokens source
 }

.tst.static.getDir:{[x]
  x: .tst.static.toStr x; 
  if[not count x; :"" ];
  i: (count x) - (reverse x) ? "/"; 
  $[i=0; ""; i # x] 
 }

.tst.static.getBase:{[x] 
  x: .tst.static.toStr x; 
  if[not count x; :"" ];
  i: (count x) - (reverse x) ? "/"; 
  i _ x 
 }

.tst.static.normalizePath:{[f;base]
  s: .tst.static.toStr f;
  s: $[s like ":*"; 1 _ s; s];
  b: .tst.static.toStr base;
  b: $[b like ":*"; 1 _ b; b];
  if[not count b; :s];
  b: $[not "/"=last b; b, "/"; b];
  $[(count b) and s like b, "*"; (count b) _ s; s]
 }

.tst.static.findSources:{[p]
  .tst.static.findSourcesExcluding[p; ()]
 }

.tst.static.findSourcesExcluding:{[p;exclude]
  p: .tst.static.toStr p;

  / Accept either a directory or a single q file. The previous implementation
  / appended "/" unconditionally, which made single-file discovery fail.
  if[p like "*.q";
    if[@[{read0 x; 1b}; hsym `$p; {0b}]; :enlist `$p];
  ];

  if[(count p) and not "/"=last p; p,: "/"];
  excludes: $[0=count exclude; (); 10h=type exclude; enlist exclude; -11h=type exclude; enlist string exclude;
              11h=type exclude; string each exclude; {$[10h=type x;x;string x]} each exclude];
  excludes: excludes where 0<count each excludes;
  found: $[count excludes; .tst.static.symlinksUnderExcluding[p; excludes]; .tst.static.symlinksUnder p];
  .tst.static.findSourcesUnderExcluding[first found; last found; excludes; 0; p; p]
 }

/ "a//b" and "a/b" are one path. BSD find prints the first for a root given
/ with a trailing slash. Shared with lib/loader.q.
.tst.static.squeezeSlashes: .tst.squeezeSlashes

/ Symbolic links under a root, found with one subprocess: (found; paths).
/ `found` is 0b when the search could not run.
.tst.static.symlinksUnder:{[p] .tst.symlinksUnder p}

/ Escape glob metacharacters in a literal directory prefix for `find -path`.
.tst.static.escapeFindGlob:{[s]
    raze {$[x in "\\*?["; "\\", x; enlist x]} each s
 }

/ Whether find reads the pattern as the scan does. The scan matches each
/ segment with q's like; find matches with fnmatch, where "[" and "\" mean
/ other things and a pattern like refuses (several "*") still matches.
.tst.static.findReadsAsLike:{[pattern]
  segs: "/" vs pattern;
  (all 0 < count each segs) and (not any pattern in "[\\") and
    all {[seg] @[{[p] "" like p; 1b}; seg; {[e] 0b}]} each segs
 }

/ The same search for links, with find kept out of the excluded trees (the
/ date partitions of an HDB, data/hdb). find may leave out only what the scan
/ leaves out. A link below a directory find pruned and the scan went into is
/ not in the list, so the scan took it for a directory and walked it: a
/ second copy of the sources behind it, and a link to a parent walked to the
/ depth limit. So find gets only the patterns it reads as like does, and a
/ pattern with a slash is held to its own depth: "*" in find's -path matches
/ "/" as well, and "202*/hdb*" pruned 2026/x/hdb_y, which the scan keeps.
.tst.static.symlinksUnderExcluding:{[p;excludes]
  usable: excludes where .tst.static.findReadsAsLike each excludes;
  baseNames: usable where not any each "/" =/: usable;
  relPaths: usable where any each "/" =/: usable;
  if[(0 = count baseNames) and 0 = count relPaths; :.tst.static.symlinksUnder p];
  root: .resq.util.pathToString p;
  findRoot: $[0 = count root; "."; (1 < count root) and "/" = last root; -1 _ root; root];
  escapedPrefix: .tst.static.escapeFindGlob[findRoot], $["/" = last findRoot; ""; "/"];
  clauses: ({"-name ", .resq.util.shellQuote x} each baseNames),
           {[pfx;rel]
             deeper: pfx, (raze (count "/" vs rel) # enlist "*/"), "*";
             "\\( -path ", .resq.util.shellQuote[pfx, rel], " ! -path ", .resq.util.shellQuote[deeper], " \\)"
           }[escapedPrefix] each relPaths;
  prune: " -o " sv clauses;
  cmd: "find ", .resq.util.shellQuote[findRoot], " -mindepth 1 \\( ", prune, " \\) -prune -o -type l -print 2>/dev/null";
  @[{[c] (1b; `$.tst.static.squeezeSlashes each system c)}; cmd; {[e] (0b; `symbol$())}]
 }

/ An exclusion set in code (.tst.watch.excludeDirs) has not been through the
/ configuration's checks: a pattern q's like refuses matches nothing.
.tst.static.likeOrNot:{[text;pattern] @[{[t;p] t like p}[text;]; pattern; {[e] 0b}]}

/ Match a relative path segment-by-segment so patterns with one `*` per segment
/ (e.g. "202*/hdb*") work under q's single-star `like` limit and stay consistent
/ with `.tst.validWatchExclude`.
.tst.static.relPathMatches:{[rel;pattern]
  rSegs: "/" vs rel;
  pSegs: "/" vs pattern;
  if[count[rSegs] <> count pSegs; :0b];
  all .tst.static.likeOrNot'[rSegs; pSegs]
 }

.tst.static.dirExcluded:{[root;full;name;excludes]
  if[0 = count excludes; :0b];
  baseNames: excludes where not any each "/" =/: excludes;
  if[(count baseNames) and any .tst.static.likeOrNot[name;] each baseNames; :1b];
  relPaths: excludes where any each "/" =/: excludes;
  if[0 = count relPaths; :0b];
  rel: $[(count[root] <= count full) and root ~ (count root) # full; (count root) _ full; full];
  any .tst.static.relPathMatches[rel;] each relPaths
 }

/ A linked directory is not descended into, as in test discovery. One that
/ points at an ancestor (`ln -s .. src/loop`) otherwise recurses until the OS
/ gives up, which ended `resq watch` and `resq mutate <dir>` with "Too many
/ levels of symbolic links". When the one search for links could not run, each
/ directory is checked on its own; the depth limit is the backstop for both.
.tst.static.findSourcesUnder:{[known;links;depth;p]
  .tst.static.findSourcesUnderExcluding[known; links; (); depth; p; p]
 }

.tst.static.findSourcesUnderExcluding:{[known;links;excludes;depth;root;p]
  if[depth > 32; :`symbol$()];
  pts: @[key; hsym `$p; {[e] ()}];
  if[() ~ pts; :`symbol$()];
  pts: pts where not (string pts) like ".*";
  if[not count pts; :`symbol$()];
  raze {[known;links;excludes;depth;root;p;f]
    name: string f;
    full: p, name;
    listing: @[key; hsym `$full; {[e] ()}];
    if[() ~ listing; :`symbol$()];
    itemType: type listing;
    if[(itemType < 0) and full like "*.q"; :enlist `$full];
    if[not itemType = 11h; :`symbol$()];
    if[.tst.static.dirExcluded[root; full; name; excludes]; :`symbol$()];
    linked: $[known; (`$.tst.static.squeezeSlashes full) in links; .tst.isSymlink full];
    $[linked; `symbol$(); .tst.static.findSourcesUnderExcluding[known; links; excludes; depth + 1; root; full, "/"]]
  }[known;links;excludes;depth;root;p] each pts
 }

.tst.static.findDeps:{[body;selfName]
  tokens: .tst.static.symbolTokens body;
  tokens: tokens where (count each tokens) > 2;
  deps: tokens where { ("."=first x) and "." in 1_x } each tokens;
  deps: deps where not deps like ".q.*";
  deps: deps where not deps like ".Q.*";
  deps: deps where not deps like ".z.*";
  deps: deps where not deps like ".h.*";
  deps: deps where not deps like ".j.*";
  deps: deps where not deps like ".kx.*";
  deps: deps where not deps like ".m.*";
  deps: deps except enlist selfName;
  `$deps
 }

/ Discover named lambda assignments once using physical source positions.
/ Coverage and discovery include literal set and conditional bindings. Mutation
/ replaces only an unconditional, directly assigned lambda. Repeated bindings
/ remain separate here so each consumer can apply its ownership rules.
.tst.static.emptyLambdas:{[]
    ([]name:`symbol$();line:`long$();col:`long$();endLine:`long$();endCol:`long$();
        text:();mutable:`boolean$())
 };

.tst.static.lambdaBinding:{[prefix]
    / An earlier statement can share the opening line.
    splitAt:last where prefix=";";
    lhs:.tst.qlex.rstrip (1+(-1)^splitAt) _ prefix;
    if[0=count lhs;:()];
    direct:":"=last lhs;
    if[direct;
        lhs:-1 _ lhs;
        if[":"=last lhs;lhs:-1 _ lhs];
        / In a chained assignment the innermost binding receives the lambda.
        lhs:.tst.qlex.rstrip lhs;
        start:count[lhs]-(reverse lhs in .tst.qlex.identChars)?0b;
        if[(start>0) and "`"=lhs start-1;:()];
        lhs:start _ lhs];
    if[not direct;
        if[not ("set"~-3#lhs) and lhs[count[lhs]-4] in " \t";:()];
        lhs:.tst.qlex.rstrip -3 _ lhs];
    lhs:.tst.qlex.lstrip .tst.qlex.rstrip lhs;
    if[not direct;
        if[not "`"=first lhs;:()];
        lhs:1 _ lhs];
    $[.tst.static.validFunctionName lhs;(lhs;direct);()]
 };

.tst.static.sourceInventory:{[lines]
    lx:.tst.qlex.lexLines lines;
    raw:lx`lines;
    txt:lx`txt;
    code:$[count txt;?[(.tst.qlex.keepWithQuotesFlat (5*lx`states)+lx`cls);txt;" "];""];
    changes:.tst.qlex.namespaceChangesFromLex[lx;code;txt;lx`starts];
    nsAtIndex:{[names;i] $[i<0;"";names i]}[changes`name;];
    nsAt:nsAtIndex each changes[`line] bin til count raw;
    rows:.tst.static.emptyLambdas[];
    / Ignore nested anonymous lambdas and local assignments inside functions.
    before:count[code]#0,-1 _ sums (code="{")-code="}";
    opens:where (code="{") and 0=before;
    closes:where (code="}") and 1=before;
    matches:closes binr opens;
    opens:opens where matches<count closes;
    ends:closes matches where matches<count closes;
    depth:count[code]#0,-1 _ sums (code in "([{")-code in ")]}";
    starts:lx`starts;
    source:"\n" sv raw;
    i:0;
    while[i<count opens;
        op:opens i;cl:ends i;
        ln:starts bin op;endLn:starts bin cl;
        prefixStart:starts ln;
        prefix:(prefixStart;op-prefixStart) sublist code;
        / The name can sit on the line above, with the lambda opening an
        / indented continuation line: read the statement from where it starts.
        if[(ln>0) and (0=count prefix except " \t") and (first raw[ln],"x") in " \t";
            opensStatement:{[line] (0<count line) and not (first line) in " \t\r"} each ln#raw;
            if[any opensStatement;
                prefixStart:starts last where opensStatement;
                prefix:ssr[(prefixStart;op-prefixStart) sublist code;"\n";" "]]];
        lineEnd:starts[endLn]+count raw endLn;
        rest:(1+cl;lineEnd-(1+cl)) sublist code;
        rest:rest where not rest in " \t\r";
        if[(0=count rest) or (first rest) in ";])";
            binding:.tst.static.lambdaBinding prefix;
            / A column-1 bare `name::...` statement defines a view in root
            / (whatever \d says), and nothing inside its lazy expression is
            / defined at load time. Dotted `.ns.name::` and post-semicolon
            / `a:1; name::` are ordinary global assignments in q, not views.
            / `name:{...}` among the columns or keys of a table or dictionary
            / literal (`([] a:1 2; f:{x})`) names a column.
            if[count binding;
                if[(0=depth prefixStart) and .tst.static.isViewStatement prefix; binding:()]];
            if[count binding;
                if[.tst.static.inTableLiteral[code;op]; binding:()]];
            if[count binding;
                ns:nsAtIndex changes[`pos] bin op;
                name:.tst.static.qualified[ns;`$first binding];
                plainEnd:(0=count rest) or ";"=first rest;
                mutable:(last binding) and (0=depth op) and plainEnd;
                rows,:enlist (name;1+ln;1+op-starts ln;1+endLn;1+cl-starts endLn;
                    (op;1+cl-op) sublist source;mutable)]];
        i+:1];
    `lines`namespaces`lambdas!(raw;nsAt;rows)
 };

/ Source with comments and the inside of each string blanked, and the quotes
/ of a string kept: where code starts and ends can be read off it, a string
/ that opens a statement included.
.tst.static.maskKeepingQuotes:{[inputLines]
    .tst.qlex.maskLines[inputLines; 1b; 0b; 1b]
 };

/ q defines a view only for a column-1 bare identifier immediately followed by
/ `::` (no dot, no whitespace before `::`, no preceding statement).
.tst.static.isViewStatement:{[prefix]
    if[3 > count prefix; :0b];
    if[not (first prefix) in .Q.a,.Q.A; :0b];
    end: (prefix in .Q.a,.Q.A,.Q.n,"_")?0b;
    tail: end _ prefix;
    (end > 0) and (2 <= count tail) and "::" ~ 2 # tail
 };

.tst.static.trimLeadingWs:{[s] (sum mins s in " \t\r\n") _ s};
.tst.static.trimTrailingWs:{[s] (neg sum mins reverse s in " \t\r\n") _ s};

/ Whether the position is among the columns or keys of a table or dictionary
/ literal: the bracket that encloses it is the "(" of "([" or the "[" that
/ follows one, including across newlines in multiline literals.
.tst.static.inTableLiteral:{[code;at]
    before:at#code;
    if[0=count before; :0b];
    level:sums (before in "([{")-before in ")]}";
    / An opener still open at `at`: the depth never falls below its own again.
    open:where (before in "([{") and level=reverse mins reverse level;
    if[0=count open; :0b];
    opener:last open;
    $["("=before opener; "["=first (.tst.static.trimLeadingWs (opener+1) _ before),"x";
      "["=before opener; "("=last "x",.tst.static.trimTrailingWs opener#before;
      0b]
 };

/ The text q keeps for a definition it loads from a script: q changes a tab
/ that opens a line to a space and drops the blanks that end one. The
/ inventory holds the file's own characters, so a comparison of a definition
/ in the file with the one in memory goes through this.
.tst.static.loadedText:{[text]
    if[not 10h=type text;:text];
    "\n" sv {[line]
        if[0=count line;:line];
        if["\t"=first line;line[0]:" "];
        (neg sum mins reverse line in " \t\r") _ line
      } each "\n" vs text
 };

/ q keeps the source path, line, and original text at the tail of a lambda's
/ value. Dynamically evaluated text can have no source path. A native load
/ resolves symlinks, so compare file identity when the spellings differ.
.tst.static.sameSourceFile:{[origin;target]
    if[(not 10h=type origin) or 0=count origin; :0b];
    if[origin~target; :1b];
    if[(not count target) or not "/"=first origin; :0b];
    cmd: "(test ",.resq.util.shellQuote[origin]," -ef ",.resq.util.shellQuote[target]," && echo yes; true)";
    (enlist "yes")~@[system; cmd; {[e] ()}]
 };

/ Resolve symbolic links in a list of absolute paths to canonical physical
/ paths, preserving 1-to-1 order. Uses POSIX `cd -P` / `readlink` in batches so
/ spaces/metacharacters are safe and large source inventories stay bounded.
.tst.static.realPaths:{[paths]
    if[0 = count paths; :()];
    script: "for orig in \"$@\"; do ",
        "s=$orig; i=0; ok=1; ",
        "while [ -h \"$s\" ] && [ $i -lt 40 ]; do ",
        "d=$(cd -P -- \"$(dirname -- \"$s\")\" 2>/dev/null && pwd -P) || { ok=0; break; }; ",
        "t=$(readlink -- \"$s\" 2>/dev/null) || { ok=0; break; }; ",
        "case \"$t\" in /*) s=$t ;; *) s=$d/$t ;; esac; i=$((i+1)); done; ",
        "if [ $ok = 1 ] && d=$(cd -P -- \"$(dirname -- \"$s\")\" 2>/dev/null && pwd -P); then ",
        "b=$(basename -- \"$s\"); ",
        "case \"$d\" in /) printf '/%s\\n' \"$b\" ;; *) printf '%s/%s\\n' \"$d\" \"$b\" ;; esac; ",
        "else printf '%s\\n' \"$orig\"; fi; done";
    chunks: 200 cut paths;
    raze {[script;chunk]
        cmd: "sh -c ", .resq.util.shellQuote[script], " _ ", " " sv .resq.util.shellQuote each chunk;
        out: @[system; cmd; {[e] ()}];
        $[count[out] = count chunk; out; chunk]
      }[script] each chunks
 };

.tst.static.realPath:{[p]
    if[(not 10h=type p) or 0=count p; :""];
    if[not "/"=first p; :p];
    first .tst.static.realPaths enlist p
 };

/ The first of `targets` that is the same file as `origin`, or "": bounded
/ batches so huge source trees never exceed shell argument limits.
.tst.static.firstSameFile:{[origin;targets]
    if[(0=count targets) or (not 10h=type origin) or 0=count origin; :""];
    chunks: 200 cut targets;
    i: 0;
    while[i < count chunks;
        / In parentheses: q's system gives the output of the last command of a list.
        cmd: "(for t in ",(" " sv .resq.util.shellQuote each chunks i),"; do if test ",
            .resq.util.shellQuote[origin]," -ef \"$t\"; then printf '%s\\n' \"$t\"; break; fi; done; true)";
        found: @[system; cmd; {[e] ()}];
        if[count found; :first found];
        i+: 1];
    ""
 };

/ Whether q loaded this lambda from that file. Two files can hold one text.
.tst.static.loadedFrom:{[fn;file]
    if[not 100h=type fn; :0b];
    .tst.static.sameSourceFile[first -3#value fn; file]
 };

/ The last assignment of each name, in the order the names first appear.
/ Indexing an empty table with the empty grouping signals type.
.tst.static.lastByName:{[rows]
    $[count rows;rows last each value group rows`name;rows]
 };

.tst.static.sourceFile:{[file]
    h:$[10h=type file;hsym `$file;hsym file];
    .tst.static.sourceInventory @[read0;h;{()}]
 };

.tst.static.lambdaArgs:{[text]
    tail:.tst.qlex.lstrip 1 _ first "\n" vs text;
    if[not "["=first tail;:()];
    args:trim each ";" vs 1 _ (tail?"]")#tail;
    args where 0<count each args
 };

.tst.static.exploreFile:{[file]
    src:.tst.static.sourceFile file;
    rows:src`lambdas;
    rows:.tst.static.lastByName rows;
    srcLines:src`lines;
    bodies:{[lines;r]
        ls:lines (r[`line]-1)+til 1+r[`endLine]-r`line;
        ls[0]:trim first ls;
        " " sv ls
      }[srcLines;] each rows;
    deps:.tst.static.findDeps'[bodies;string rows`name];
    fileSym:$[10h=type file;`$file;file];
    ([] name:rows`name;args:.tst.static.lambdaArgs each rows`text;line:"i"$rows`line;
        srcFile:(count rows)#fileSym;dependencies:enlist each deps;body:enlist each bodies)
 };

/ A projection hole and an explicit (::) compare equal in q. Only the hole
/ makes a projection; serializing the parse-tree item preserves that distinction.
.tst.static.holeBytes: -8!enlist first 1_parse "f[;]";
.tst.static.isHole:{[item]
    if[101h<>type item;:0b];
    .tst.static.holeBytes ~ -8!enlist item
 };

.tst.static.qualified:{[ns;name]
    s:string name;
    $[(0=count ns) or s like ".*";name;`$ns,".",s]
 };

/ A named base must be a known callable: orders[;1] can instead index data.
.tst.static.callableOperand:{[ns;known;operand]
    if[-11h=type operand;:.tst.static.qualified[ns;operand] in known];
    (type operand) in 100 101 102h
 };

.tst.static.coverageDerived:{[ns;known;assignment]
    if[not (0h=type assignment) and 3=count assignment;:()];
    if[not ((:)~first assignment) and -11h=type assignment 1;:()];
    rhs:assignment 2;
    if[not 0h=type rhs;:()];
    if[2>count rhs;:()];
    operands:1_rhs;
    valid:$[(')~first rhs;
        (2=count operands) and all .tst.static.callableOperand[ns;known;] each operands;
        (.tst.static.callableOperand[ns;known;first rhs]) and any .tst.static.isHole each operands];
    $[valid;(.tst.static.qualified[ns;assignment 1];rhs);()]
 };

/ Coverage also inventories explicit projections and compositions, including
/ unloaded modules. Parse source without evaluating assignments or their args.
.tst.static.coverageRows:{[source;known]
    result:source`lambdas;
    result[`expression]:(count result)#enlist ();
    nsAt:source`namespaces;
    groups:.tst.groupStatements .tst.qlex.lexableLines source`lines;
    i:0;
    while[i<count groups;
        st:groups i;
        code:"\n" sv st 1;
        if[(":" in code) and any code in "['";
            tree:@[parse;code;{()}];
            assignments:$[(0h=type tree) and ";"~first tree;1_tree;enlist tree];
            found:.tst.static.coverageDerived[nsAt[st[0]-1];known,result`name;] each assignments;
            found:found where 0<count each found;
            if[count found;
                n:count found;
                line:n#st 0;
                result,:([]name:first each found;line:line;col:n#0j;endLine:line;
                    endCol:n#0j;text:n#enlist "";mutable:n#0b;expression:last each found)]];
        i+:1];
    / Match exploreFile's last-definition ownership for repeated names.
    `line xasc .tst.static.lastByName `line xasc result
 };

/ Public static view for a single file; cross-file callables are supplied by
/ coverage to coverageRows explicitly.
.tst.static.coverageDefinitions:{[file]
    rows:.tst.static.coverageRows[.tst.static.sourceFile file;`symbol$()];
    select name,line,expression from rows
 };
