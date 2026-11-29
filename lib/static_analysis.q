/ lib/static_analysis.q - Static Code Analysis Utilities
/ ============================================================================

.resq.require .resq.PKGLOADING,"/qlex.q"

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
  p: .tst.static.toStr p;

  / Accept either a directory or a single q file. The previous implementation
  / appended "/" unconditionally, which made single-file discovery fail.
  if[p like "*.q";
    if[@[{read0 x; 1b}; hsym `$p; {0b}]; :enlist `$p];
  ];

  if[(count p) and not "/"=last p; p,: "/"];
  found: .tst.static.symlinksUnder p;
  .tst.static.findSourcesUnder[first found; last found; 0; p]
 }

/ "a//b" and "a/b" are one path. BSD find prints the first for a root given
/ with a trailing slash.
.tst.static.squeezeSlashes:{[s] s where not (s = "/") and "/" = prev s}

/ Symbolic links under a root, found with one subprocess: (found; paths).
/ `found` is 0b when the search could not run.
.tst.static.symlinksUnder:{[p]
  @[{[p] (1b; `$.tst.static.squeezeSlashes each system "find ", .resq.util.shellQuote[p], " -type l 2>/dev/null")};
    p; {[e] (0b; `symbol$())}]
 }

/ A linked directory is not descended into, as in test discovery. One that
/ points at an ancestor (`ln -s .. src/loop`) otherwise recurses until the OS
/ gives up, which ended `resq watch` and `resq mutate <dir>` with "Too many
/ levels of symbolic links". When the one search for links could not run, each
/ directory is checked on its own; the depth limit is the backstop for both.
.tst.static.findSourcesUnder:{[known;links;depth;p]
  if[depth > 32; :`symbol$()];
  pts: @[key; hsym `$p; {[e] ()}];
  if[() ~ pts; :`symbol$()];
  pts: pts where not (string pts) like ".*";
  if[not count pts; :`symbol$()];
  raze {[known;links;depth;p;f]
    full: p, string f;
    listing: @[key; hsym `$full; {[e] ()}];
    if[() ~ listing; :`symbol$()];
    itemType: type listing;
    if[(itemType < 0) and full like "*.q"; :enlist `$full];
    if[not itemType = 11h; :`symbol$()];
    linked: $[known; (`$.tst.static.squeezeSlashes full) in links; .tst.isSymlink full];
    $[linked; `symbol$(); .tst.static.findSourcesUnder[known; links; depth + 1; full, "/"]]
  }[known;links;depth;p] each pts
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

/ Character constants to avoid q parser issues with braces in strings
.tst.static.LBRACE: "c"$123  / "{"
.tst.static.RBRACE: "c"$125  / "}"

.tst.static.exploreFile:{[file]
  emptyResult: ([] name:`$(); args:(); line:`int$(); srcFile:`$(); dependencies:(); body:());
  fHandle: $[10h=type file; hsym `$file; file];
  if[() ~ key fHandle; :emptyResult];
  lines: read0 fHandle;
  fns: ([name:`$()] args:(); line:`int$(); srcFile:`$(); dependencies:(); body:());
  currentNs: "";
  inFunc: 0b;
  braceDepth: 0;
  / Braces of blocks that are not a function found here: a desc block, a
  / lambda kept by index (`asserts[`m]:{...}`). A definition inside one is
  / not one of the file's, and was taken for one.
  outerDepth: 0;
  currName: "";
  currBody: "";
  currArgs: ();
  currLine: 0;
  / Strings, comments, block comments, system commands, and script terminator
  / masked via the unified qlex scanner. Namespace changes (`\d .ns` and
  / top-level `system "d .ns"`) come from the same pass.
  masked: .tst.static.maskLines lines;
  nsByLine: .tst.qlex.namespacesByLine lines;

  / Pattern for function definition: *:{*
  funcPat: "*:", (enlist .tst.static.LBRACE), "*";
  / Characters to exclude from function names
  badChars: " \t()[]", (enlist .tst.static.LBRACE), (enlist .tst.static.RBRACE), "/";

  i: 0;
  do[count lines;
    l: lines i;
    cleanL: trim l;
    maskedL: masked i;
    / a line q does not run: a comment, a block comment, string contents
    live: any not maskedL in " \t";
    delta: sum (maskedL=.tst.static.LBRACE) - (maskedL=.tst.static.RBRACE);
    wasInFunc: inFunc;
    if[i < count nsByLine; currentNs: nsByLine i];
    if[(not inFunc) and (braceDepth=0) and (outerDepth=0) and live;
       / Collapse whitespace around the first ":" so `name: {` (space after
       / the colon, or before it) is detected the same as `name:{`. We only
       / normalize for definition detection / name extraction below; the raw
       / cleanL is still used for body capture.
       normL: cleanL;
       if[":" in cleanL;
         ci: cleanL ? ":";
         lhs: trim ci # cleanL;
         rhs: trim (ci+1) _ cleanL;
         normL: lhs, ":", rhs;
       ];
       isColon: normL like funcPat;
       isSet: cleanL like "* set {*";  / Remove extra wildcard in middle
       
       if[isColon or isSet;
           bracePos: l ? .tst.static.LBRACE;
           
           / Verify brace is real (masked check)
           if[bracePos < count maskedL;
           if[maskedL[bracePos] = .tst.static.LBRACE;
              validStart: 0b;
              
              if[isColon;
                  parts: ":" vs cleanL;
                  namePart: trim first parts;
                  if[(count namePart) and not any namePart in badChars;
                      currName: $[namePart like ".*"; namePart; count currentNs; currentNs,".",namePart; namePart];
                      validStart: 1b;
                  ];
              ];
              
              if[isSet;
                  parts: " set " vs cleanL;
                  namePart: trim first parts;
                  / Handle symbol usage `myFunc set ...
                  if[namePart like "`*"; namePart: 1 _ namePart];
                  
                  if[(count namePart) and not any namePart in badChars;
                      currName: $[namePart like ".*"; namePart; count currentNs; currentNs,".",namePart; namePart];
                      validStart: 1b;
                  ];
              ];

              if[validStart;
                  currLine: i+1;
                  currBody: cleanL;
                  currArgs: ();
                  / A lambda has an explicit argument declaration only when
                  / the first executable character after "{" is "[". The old
                  / first-bracket search misclassified indexing such as
                  / f:{x[0]+1} as a one-argument declaration.
                  tailMasked: (bracePos+1) _ maskedL;
                  codePositions: where not tailMasked in " \t";
                  if[count codePositions;
                    openRel: first codePositions;
                    closeRel: tailMasked ? "]";
                    if[((tailMasked openRel)="[") and (openRel < closeRel);
                      tailRaw: (bracePos+1) _ l;
                      argPart: (openRel+1) _ closeRel # tailRaw;
                      currArgs: trim each ";" vs argPart;
                      / Remove empty args
                      currArgs: currArgs where 0 < count each currArgs;
                    ];
                  ];
                  inFunc: 1b;
              ];
           ];
           ];
       ];
    ];
    if[inFunc;
        if[i+1 > currLine; currBody,: " ", l];
        before: braceDepth;
        braceDepth+: delta;
        if[braceDepth <= 0;
            inFunc: 0b;
            braceDepth: 0;
            / Only a lambda that is the whole value is a function: after its
            / closing brace come at most ";", a bracket that closes around it
            / (`if[c; f:{...}]`) and a comment. `x:{...} getenv y` and
            / `x:{...}[]` are values, and were reported as functions.
            from: $[(i+1)=currLine; bracePos; 0];
            depthAt: before + sums (maskedL=.tst.static.LBRACE) - maskedL=.tst.static.RBRACE;
            closeAt: first where (depthAt<=0) and (til count maskedL) >= from;
            rest: $[null closeAt; ""; (1+closeAt) _ maskedL];
            rest: rest where not rest in " \t\r";
            plain: (0=count rest) or (first rest) in ";])";
            deps: .tst.static.findDeps[currBody; currName];
            / Ensure args is a enlisted list of strings if empty
            if[0=count currArgs; currArgs: enlist ""];
            if[currArgs ~ enlist ""; currArgs: ()]; 
            
            fileSym: $[10h=type file; `$file; -11h=type file; file; `$string file];
            row: (`$currName; currArgs; currLine; fileSym; enlist deps; enlist currBody);
            if[plain; fns: fns upsert row];
        ];
    ];
    / a line that is no function's, and starts none
    if[(not wasInFunc) and not currLine=i+1; outerDepth: 0|outerDepth+delta];
    i+: 1;
  ];
  0!fns }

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
.tst.static.coverageDefinitions:{[file]
    raw:.tst.static.exploreFile file;
    result:select name,line from raw;
    result[`expression]:(count result)#enlist ();
    h:$[10h=type file;hsym `$file;file];
    lines:read0 h;
    nsAt:.tst.qlex.namespacesByLine lines;
    groups:.tst.groupStatements .tst.qlex.lexableLines lines;
    known:key @[get;`.tst.coverageSourceBodies;{()!()}];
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
                added:([]name:first each found;line:(count found)#st 0;expression:last each found);
                result,:added]];
        i+:1];
    / Match exploreFile's last-definition ownership for repeated names.
    result:`line xasc result;
    `line xasc 0!select last line,last expression by name from result
 };
