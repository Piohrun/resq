/ Coverage and mutation compare a definition in a source file with the one q
/ holds. These run the launcher on source as teams write it: tab indentation,
/ blanks that end a line, files with no function, projections, and functions
/ that refer to themselves.

.tst.testState.sourceText.project:{[]
    dir:first system "mktemp -d ",.utl.shellQuote[.utl.tempRoot[],"/resq-source-text-XXXXXXXX"];
    .tst.registerCleanup[{system "rm -rf -- ",.utl.shellQuote x};enlist dir];
    .utl.ensureDir dir,"/src";
    .utl.ensureDir dir,"/tests";
    dir
 };

/ Run one launcher command in the project: (exit code; functions by name; summary).
.tst.testState.sourceText.cover:{[dir;flags]
    cmd:"cd ",.utl.shellQuote[dir]," && ",.utl.shellQuote[.resq.HOME,"/bin/resq"],
        " cover tests --source src ",flags," -json -outDir out > output 2>&1; echo $?";
    code:"J"$last system "sh -c ",.utl.shellQuote cmd;
    report:hsym `$dir,"/out/coverage.json";
    if[()~key report;:(code;()!();()!())];
    doc:.j.k raze read0 report;
    fns:raze {x`functions} each doc`files;
    (code;(`$fns[;`name])!fns;doc`summary)
 };

.tst.testState.sourceText.exit:{[dir;command]
    cmd:"cd ",.utl.shellQuote[dir]," && ",.utl.shellQuote[.resq.HOME,"/bin/resq"],
        " ",command," > output 2>&1; echo $?";
    "J"$last system "sh -c ",.utl.shellQuote cmd
 };

.tst.desc["coverage of source as q loads it #slow"]{
  should["measure functions indented with tabs or with blanks ending a line"]{
    dir:.tst.testState.sourceText.project[];
    / q changes a tab that opens a line to a space and drops the blanks that
    / end one, so the text it holds differs from the file's characters.
    (hsym `$dir,"/src/layout.q") 0: (
        ".layout.clean:{[x]";"    y: x + 1;";"    y * 2";" };";
        ".layout.tabbed:{[x]";"\ty: x + 1;";"\ty * 2";" };";
        ".layout.trailing:{[x]   ";"    y: x + 1;  ";"    y * 2";" };";
        ".layout.blankline:{[x]";"    y: x + 1;";"    ";"    y * 2";" };";
        ".layout.mixed:{[x]";"\t\ty:\tx + 1; \t ";"  \tz: y * 2;";"\tz";" };");
    (hsym `$dir,"/src/windows.q") 0: (".win.crlf:{[x]\r";"    y: x + 1;\r";"    y * 2\r";" };\r");
    (hsym `$dir,"/tests/test_layout.q") 0: (
        "\\l src/layout.q";"\\l src/windows.q";
        ".tst.desc[\"layout\"]{should[\"call each\"]{";
        "  .layout.clean[1] musteq 4; .layout.tabbed[1] musteq 4; .layout.trailing[1] musteq 4;";
        "  .layout.blankline[1] musteq 4; .layout.mixed[1] musteq 4; .win.crlf[1] musteq 4;";
        " }};");
    got:.tst.testState.sourceText.cover[dir;"-cov-statements -cov-min 100 -cov-lines-min 100"];
    (got 0) musteq 0;
    fns:got 1;
    names:`.layout.clean`.layout.tabbed`.layout.trailing`.layout.blankline`.layout.mixed`.win.crlf;
    names mustin key fns;
    (fns[names;`hits]) mustmatch 6#1f;
    must[all fns[names;`functionInstrumented];"every layout carries an entry probe"];
    must[all fns[names;`statementInstrumented];"every layout carries statement probes"];

    / Mutation asks the same question before it credits a result to a function.
    code:.tst.testState.sourceText.exit[dir;"mutate src/layout.q -tests tests -json -outDir mut -quiet"];
    code musteq 0;
    statuses:(.j.k raze read0 hsym `$dir,"/mut/mutation-report.json")[`mutants;;`status];
    must[0<count statuses;"the layouts have mutants"];
    must[not any statuses like "unmatched";"no mutant is set aside as a different definition"];
  };

  should["accept a source directory that holds a file with no function"]{
    dir:.tst.testState.sourceText.project[];
    (hsym `$dir,"/src/calc.q") 0: enlist ".calc.add:{[a;b] a + b};";
    (hsym `$dir,"/src/schema.q") 0: (
        "/ schemas and settings only";
        "trade:([] sym:`symbol$(); px:`float$());";
        ".cfg.port: 5010;");
    (hsym `$dir,"/tests/test_calc.q") 0: (
        "\\l src/schema.q";"\\l src/calc.q";
        ".tst.desc[\"calc\"]{should[\"add\"]{.calc.add[1;2] musteq 3}};");
    got:.tst.testState.sourceText.cover[dir;"-cov-min 100"];
    (got 0) musteq 0;
    (got[2;`functionsFound`functionsHit]) mustmatch 1 1f;
    (.tst.testState.sourceText.exit[dir;"discover src tests -outDir disc"]) musteq 0;
  };

  should["count a projection's entries and keep it out of the statement counts"]{
    dir:.tst.testState.sourceText.project[];
    (hsym `$dir,"/src/derived.q") 0: (
        "\\d .derived";
        "add:{[a;b] a + b};";
        "inc:add[1;];";
        "incExpr:add[1 + 1;];";
        "incDict:add[`a`b!1 2;];";
        "scale:{[a;b] a * b}[10;];";
        "negAdd:('[neg;add]);";
        "\\d .");
    (hsym `$dir,"/tests/test_derived.q") 0: (
        "\\l src/derived.q";
        ".tst.desc[\"derived\"]{should[\"call each\"]{";
        "  .derived.add[1;2] musteq 3; .derived.inc[1] musteq 2; .derived.incExpr[1] musteq 3;";
        "  .derived.incDict[1] mustmatch `a`b!2 3; .derived.scale[2] musteq 20; .derived.negAdd[1;2] musteq -3;";
        " }};");
    / A line gate refuses a run with a function it could not rewrite. A
    / projection has no statements to rewrite and must not count as one.
    got:.tst.testState.sourceText.cover[dir;"-cov-statements -cov-min 100 -cov-lines-min 100 -cov-completeness-min 100"];
    (got 0) musteq 0;
    fns:got 1;
    derived:`.derived.inc`.derived.incExpr`.derived.incDict`.derived.scale`.derived.negAdd;
    derived mustin key fns;
    must[all 0<fns[derived;`hits];"each projection and composition records its own entry"];
    must[not any fns[derived;`statementEligible];"a derived definition has no statements of its own"];
    must[all "none"~/:fns[derived;`fallbackReason];"and is not a rejected rewrite"];
    (fns[`.derived.add;`statementEligible`statementInstrumented]) mustmatch 11b;
    (got[2;`statementFunctionsEligible`statementFunctionsInstrumented]) mustmatch 1 1f;
  };

  should["measure a function that recurses through an iterator, and one that inspects its frame"]{
    dir:.tst.testState.sourceText.project[];
    (hsym `$dir,"/src/self.q") 0: (
        ".self.walk:{[x] $[0h = type x; .z.s each x; x + 1]};";
        ".self.pairs:{[x;y] $[0h = type x; .z.s'[x;y]; x + y]};";
        ".self.countdown:{[x] $[x > 0; .z.s[x - 1]; x]};";
        ".self.origin:{[x] (x; first -3#value .z.s)};");
    (hsym `$dir,"/tests/test_self.q") 0: (
        "\\l src/self.q";
        ".tst.desc[\"self\"]{should[\"call each\"]{";
        "  .self.walk[(1;(2;3))] mustmatch (2;(3;4));";
        "  .self.pairs[(1;2);(10;20)] mustmatch 11 22;";
        "  .self.countdown[3] musteq 0;";
        "  must[(last .self.origin 7) like \"*self.q\"; \"the frame still names its source file\"];";
        " }};");
    got:.tst.testState.sourceText.cover[dir;"-cov-statements -cov-min 100 -cov-lines-min 100"];
    (got 0) musteq 0;
    fns:got 1;
    recursive:`.self.walk`.self.pairs`.self.countdown;
    must[all 0<fns[recursive;`hits];"recursion through an iterator is recursion"];
    must[all fns[recursive;`statementInstrumented];"and leaves the function open to statement probes"];
    / Recompiling this one would lose the file and line of its frame. It is
    / called through a wrapper that keeps the original object.
    (fns[`.self.origin;`hits]) musteq 1f;
    (fns[`.self.origin;`functionInstrumented`statementEligible]) mustmatch 10b;
  };
 };
