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
        ".self.bySym:{[s] $[s ~ `done; 1; .z.s `done]};";
        ".self.byStr:{[s] $[s ~ \"done\"; 1; .z.s \"done\"]};";
        ".self.byNeg:{[n] $[n < 0; 0; 1 + .z.s -1]};";
        ".self.byDot:{[a;b] $[a <= 0; b; .z.s . (a - 1; b + 1)]};";
        ".self.target: 0;";
        ".self.byGlobal:{[n] $[n <= 0; 0; 1 + .z.s .self.target]};";
        ".self.origin:{[x] (x; first -3#value .z.s)};");
    (hsym `$dir,"/tests/test_self.q") 0: (
        "\\l src/self.q";
        ".tst.desc[\"self\"]{should[\"call each\"]{";
        "  .self.walk[(1;(2;3))] mustmatch (2;(3;4));";
        "  .self.pairs[(1;2);(10;20)] mustmatch 11 22;";
        "  .self.countdown[3] musteq 0;";
        "  .self.bySym[`go] musteq 1;";
        "  .self.byStr[\"go\"] musteq 1;";
        "  .self.byNeg[2] musteq 1;";
        "  .self.byDot[2;10] musteq 12;";
        "  .self.byGlobal[2] musteq 1;";
        "  must[(last .self.origin 7) like \"*self.q\"; \"the frame still names its source file\"];";
        " }};");
    got:.tst.testState.sourceText.cover[dir;"-cov-statements -cov-min 100 -cov-lines-min 100"];
    (got 0) musteq 0;
    fns:got 1;
    recursive:`.self.walk`.self.pairs`.self.countdown`.self.bySym`.self.byStr`.self.byNeg`.self.byDot`.self.byGlobal;
    must[all 0<fns[recursive;`hits];"recursion through iterators, literals, apply, and globals is recursion"];
    must[all fns[recursive;`statementInstrumented];"and leaves the function open to statement probes"];
    / Recompiling this one would lose the file and line of its frame. It is
    / called through a wrapper that keeps the original object.
    (fns[`.self.origin;`hits]) musteq 1f;
    (fns[`.self.origin;`functionInstrumented`statementEligible]) mustmatch 10b;
  };

  should["keep counting a file that another source loads again"]{
    dir:.tst.testState.sourceText.project[];
    (hsym `$dir,"/src/util.q") 0: (".util.double:{[x] x * 2};";".util.unused:{[x] x};");
    / A module that loads its own dependency. q runs this \l, not resQ, and it
    / binds util.q's functions to fresh definitions over their wrappers.
    (hsym `$dir,"/src/app.q") 0: ("\\l src/util.q";".app.run:{[x] 1 + .util.double x};");
    (hsym `$dir,"/tests/test_app.q") 0: (
        "\\l src/util.q";"\\l src/app.q";
        ".tst.desc[\"app\"]{should[\"call both\"]{";
        "  .util.double[2] musteq 4; .app.run[2] musteq 5;";
        " }};");
    got:.tst.testState.sourceText.cover[dir;"-cov-statements"];
    (got 0) musteq 0;
    fns:got 1;
    (fns[`.util.double`.app.run`.util.unused;`hits]) mustmatch 2 1 0f;
    must[all fns[`.util.double`.util.unused;`statementInstrumented];
        "the file loaded again carries statement probes again"];
  };

  should["probe a function whose parameter list or lambda starts on another line"]{
    dir:.tst.testState.sourceText.project[];
    / The rewriter looked for the body on the definition's first line, and
    / the inventory for the name on the lambda's own line.
    (hsym `$dir,"/src/shape.q") 0: (
        ".shape.params:{[a;";"    b;";"    c]";"    s: a + b;";"    $[s > c; s; c]";" };";
        ".shape.opens:{[";"    a; b]";"    t: a * b;";"    t + 1";" };";
        ".shape.below:";" {[a]";"    u: a + 1;";"    u * 2";" };";
        ".shape.nested:{[xs;";"    k]";"    f: {[y;";"        z] y + z};";"    f[;k] each xs";" };";
        "/ A lambda that is an argument on a continuation line is not a definition.";
        ".shape.table: (`a;";" {[x] x});";
        "/ Nothing to measure: a no-op callback, and a body that is a comment.";
        ".shape.noop:{[x]};";
        ".shape.todo:{[x]";"    / nothing yet";" };";
        "/ A string is a statement.";
        ".shape.text:{[x] \"}}\"};");
    (hsym `$dir,"/tests/test_shape.q") 0: (
        "\\l src/shape.q";
        ".tst.desc[\"shape\"]{should[\"call each\"]{";
        "  .shape.params[1;2;5] musteq 5; .shape.params[4;2;5] musteq 6;";
        "  .shape.opens[2;3] musteq 7; .shape.below[1] musteq 4;";
        "  .shape.nested[1 2;10] mustmatch 11 12;";
        "  .shape.noop[1]; .shape.todo[1]; .shape.text[1] mustmatch \"}}\";";
        " }};");
    got:.tst.testState.sourceText.cover[dir;
        "-cov-statements -cov-branches -cov-min 100 -cov-lines-min 100 -cov-branches-min 100"];
    (got 0) musteq 0;
    fns:got 1;
    names:`.shape.params`.shape.opens`.shape.below`.shape.nested;
    (asc key fns) mustmatch asc names,`.shape.noop`.shape.todo`.shape.text;
    / An empty body has its entries counted and no statement to be held to:
    / it made the line gate refuse the run as partly instrumented.
    (fns[`.shape.noop`.shape.todo`.shape.text;`hits]) mustmatch 1 1 1f;
    (fns[`.shape.noop`.shape.todo`.shape.text;`statementEligible]) mustmatch 001b;
    must[not any (read0 hsym `$dir,"/output") like "*could not measure*";"and no warning names them"];
    (fns[names;`hits]) mustmatch 2 1 1 1f;
    (fns[names;`line]) mustmatch 1 7 13 17f;
    must[all fns[names;`statementInstrumented];"each carries statement probes"];
    / The statements, by the line each starts on, with the nested lambda's own.
    ({asc {x`line} each x`statements} each fns names) mustmatch (4 5f;9 10f;14 15f;19 20 21f);
    (fns[`.shape.params;`branchFound`branchHit]) mustmatch 2 2f;
    ((got 2)`statementInstrumentationPercent`statementFunctionsInstrumented) mustmatch 100 5f;

    code:.tst.testState.sourceText.exit[dir;"mutate src/shape.q -tests tests -json -outDir mut -quiet"];
    must[code in 0 1;"mutation ran to a verdict"];
    summary:(.j.k raze read0 hsym `$dir,"/mut/mutation-report.json")`summary;
    must[0<summary`mutants;"mutants were made"];
    (summary`notAssessed) musteq 0f;
  };

  should["measure source files that define the same names, one for each test file"]{
    dir:.tst.testState.sourceText.project[];
    / Every process file of a kdb+ system defines init and upd. Each test file
    / loads its own into a namespace of its own, so the two never meet; the
    / wrapper record was kept by the bare name and the second load was
    / reported as a conflict that failed the run.
    (hsym `$dir,"/src/feed.q") 0: ("init:{[x] x + 1};";"upd:{[t;x] count x};");
    (hsym `$dir,"/src/rdb.q") 0: ("init:{[x] x * 2};";"upd:{[t;x] t , x};");
    (hsym `$dir,"/tests/test_feed.q") 0: (
        "\\l src/feed.q";
        ".tst.desc[\"feed\"]{should[\"its own\"]{ init[1] musteq 2; upd[`t;1 2 3] musteq 3; }};");
    (hsym `$dir,"/tests/test_rdb.q") 0: (
        "\\l src/rdb.q";
        ".tst.desc[\"rdb\"]{should[\"its own\"]{ init[2] musteq 4; init[3] musteq 6; upd[1 2;3] mustmatch 1 2 3; }};");
    got:.tst.testState.sourceText.cover[dir;"-cov-statements -cov-min 100 -cov-lines-min 100"];
    must[0=got 0;"\n" sv read0 hsym `$dir,"/output"];
    doc:.j.k raze read0 hsym `$dir,"/out/coverage.json";
    hits:{[doc;file] fns:first (doc`files) where (doc`files)[;`path] like "*",file; (`$fns[`functions][;`name])!fns[`functions][;`hits]}[doc];
    (hits["feed.q"]`init`upd) mustmatch 1 1f;
    (hits["rdb.q"]`init`upd) mustmatch 2 1f;
    must[not any (read0 hsym `$dir,"/output") like "*could not measure*";"each file's functions are measured"];

    / Loaded into one namespace the second definition replaces the first,
    / which no test can reach any more. That stays a coverage error naming
    / the binding: two source files claim one global.
    (hsym `$dir,"/tests/test_feed.q") 0: (
        "\\l src/feed.q";"\\l src/rdb.q";
        ".tst.desc[\"both\"]{should[\"the last one loaded\"]{ init[2] musteq 4; upd[1 2;3] mustmatch 1 2 3; }};");
    hdel hsym `$dir,"/tests/test_rdb.q";
    got:.tst.testState.sourceText.cover[dir;""];
    (got 0) musteq 1;
    must[any {0<count ss[x;"init: live definition changed while an owned wrapper was registered"]} each read0 hsym `$dir,"/output";
        "the conflict names the binding"];
  };

  should["name a source a link brings in from outside the project by the project's path"]{
    dir:.tst.testState.sourceText.project[];
    / A shared directory beside the project, linked into it. The file is
    / outside the project, and a report names such a file by its absolute
    / path: lib/calc.q was listed under the shared directory's path on the
    / machine that ran it.
    shared:first system "mktemp -d ",.utl.shellQuote[.utl.tempRoot[],"/resq-shared-XXXXXXXX"];
    .tst.registerCleanup[{system "rm -rf -- ",.utl.shellQuote x};enlist shared];
    (hsym `$shared,"/calc.q") 0: (".calc.add:{[a;b] a + b};";".calc.sub:{[a;b] a - b};");
    system "ln -s ",.utl.shellQuote[shared]," ",.utl.shellQuote dir,"/lib";
    / A second way to the same directory is the same files.
    system "ln -s ",.utl.shellQuote[shared]," ",.utl.shellQuote dir,"/lib2";
    (hsym `$dir,"/src/app.q") 0: enlist ".app.one:{[x] x + 1};";
    (hsym `$dir,"/tests/test_shared.q") 0: (
        "\\l src/app.q";"\\l lib/calc.q";"\\l lib2/calc.q";
        ".tst.desc[\"shared\"]{should[\"call each\"]{";
        "  .app.one[1] musteq 2; .calc.add[1;2] musteq 3; .calc.sub[3;1] musteq 2;";
        " }};");
    got:.tst.testState.sourceText.cover[dir;"-cov-min 100"];
    must[0=got 0;"\n" sv read0 hsym `$dir,"/output"];
    doc:.j.k raze read0 hsym `$dir,"/out/coverage.json";
    paths:asc {x`path} each doc`files;
    paths mustmatch ("lib/calc.q";"src/app.q");
    (((got 1)`.app.one`.calc.add`.calc.sub)[;`hits]) mustmatch 3#1f;
    ((got 2)`functionsFound`functionsHit) mustmatch 3 3f;
  };

  should["count a source once when it is loaded through a linked directory or a linked file"]{
    dir:.tst.testState.sourceText.project[];
    / The file under --source and the path a test loads it by are one file.
    / Under the loaded path it was a second file: the declared one kept 0
    / hits, and 2 functions of 2 called read as 50% (2/4).
    (hsym `$dir,"/src/calc.q") 0: (".calc.add:{[a;b] a + b};";".calc.sub:{[a;b] a - b};");
    (hsym `$dir,"/src/fees.q") 0: enlist ".fees.flat:{[x] x + 1};";
    system "ln -s src ",.utl.shellQuote dir,"/srclink";
    system "ln -s src/fees.q ",.utl.shellQuote dir,"/fees_link.q";
    / A file of the same name that is another file stays another file.
    .utl.ensureDir dir,"/other";
    (hsym `$dir,"/other/calc.q") 0: enlist ".othercalc.twice:{[x] 2 * x};";
    (hsym `$dir,"/tests/test_links.q") 0: (
        "\\l srclink/calc.q";"\\l fees_link.q";"\\l other/calc.q";
        ".tst.desc[\"links\"]{should[\"call each\"]{";
        "  .calc.add[1;2] musteq 3; .calc.sub[3;1] musteq 2; .fees.flat[1] musteq 2; .othercalc.twice[2] musteq 4;";
        " }};");
    got:.tst.testState.sourceText.cover[dir;"-cov-statements -cov-min 100"];
    must[0=got 0;"\n" sv read0 hsym `$dir,"/output"];
    doc:.j.k raze read0 hsym `$dir,"/out/coverage.json";
    paths:asc {x`path} each doc`files;
    must[all not paths like "*srclink*";"the linked directory is not a file of its own: ",.Q.s1 paths];
    must[all not paths like "*fees_link*";"nor is the linked file"];
    (count paths) musteq 3;
    fns:got 1;
    (fns[`.calc.add`.calc.sub`.fees.flat`.othercalc.twice;`hits]) mustmatch 4#1f;
    ((got 2)`functionsFound`functionsHit) mustmatch 4 4f;
    / A symlink cannot bypass -cov-exclude, and -cov-include matches through one.
    .utl.ensureDir dir,"/src/vendor";
    (hsym `$dir,"/src/vendor/dep.q") 0: enlist ".vend.skip:{[x] x + 9};";
    (hsym `$dir,"/tests/test_links.q") 0: (
        "\\l srclink/calc.q";"\\l srclink/vendor/dep.q";
        ".tst.desc[\"links\"]{should[\"call\"]{ .calc.add[1;2] musteq 3; .vend.skip[1] musteq 10; }};");
    exclGot:.tst.testState.sourceText.cover[dir;"-cov-exclude '*/src/vendor/*'"];
    must[0=exclGot 0;"\n" sv read0 hsym `$dir,"/output"];
    exclDoc:.j.k raze read0 hsym `$dir,"/out/coverage.json";
    exclPaths:asc {x`path} each exclDoc`files;
    must[all not exclPaths like "*vendor*";"linked vendor file must respect -cov-exclude: ",.Q.s1 exclPaths];
    / Without --source, -cov-include still matches a source loaded through a symlink.
    incCmd:"cd ",.utl.shellQuote[dir]," && ",.utl.shellQuote[.resq.HOME,"/bin/resq"],
        " cover tests -cov-include '*/src/*' -cov-exclude '*/src/vendor/*' -outDir out_inc",
        " -state-file out_inc/s.json -flake-history out_inc/f.json -flake-proposal-file out_inc/p.json > output_inc 2>&1; echo $?";
    incCode:"J"$last system "sh -c ",.utl.shellQuote incCmd;
    must[0=incCode;"\n" sv read0 hsym `$dir,"/output_inc"];
    incDoc:.j.k raze read0 hsym `$dir,"/out_inc/coverage.json";
    incPaths:asc {x`path} each incDoc`files;
    (incPaths) mustmatch enlist "src/calc.q";
  };

  should["apply coverage filters and own-lib exclusion to physical paths behind external symlinks"]{
    dir:.tst.testState.sourceText.project[];
    ext:.utl.tempRoot[],"/resq_extcov_",string[.z.i],"_",string `long$.z.p;
    .utl.ensureDir ext,"/vendor";
    .tst.registerCleanup[{[d] @[system;"rm -rf -- ",.utl.shellQuote d;{}]};enlist ext];
    (hsym `$ext,"/shared.q") 0: enlist ".extshared.f:{[x] x + 5};";
    (hsym `$ext,"/vendor/dep.q") 0: enlist ".extvend.g:{[x] x * 3};";
    system "ln -s ",.utl.shellQuote[ext]," ",.utl.shellQuote dir,"/ext";
    system "ln -s ",.utl.shellQuote[.resq.HOME,"/lib"]," ",.utl.shellQuote dir,"/own_resq";
    (hsym `$dir,"/tests/test_ext.q") 0: (
        "\\l ext/shared.q";"\\l ext/vendor/dep.q";
        ".tst.desc[\"ext\"]{should[\"call\"]{ .extshared.f[1] musteq 6; .extvend.g[2] musteq 6; }};");
    / Exclude by the external physical path even though the report keeps the in-project symlink path.
    extTag:last "/" vs ext;
    exclPat:"*/",extTag,"/vendor/*";
    runCover:{[dir;outName;extra]
        cmd:"cd ",.utl.shellQuote[dir]," && ",.utl.shellQuote[.resq.HOME,"/bin/resq"],
            " cover tests ",extra," -outDir ",outName,
            " -state-file ",outName,"/s.json -flake-history ",outName,"/f.json",
            " -flake-proposal-file ",outName,"/p.json > ",outName,"_log 2>&1; echo $?";
        code:"J"$last system "sh -c ",.utl.shellQuote cmd;
        (code; $[code=0;.j.k raze read0 hsym `$dir,"/",outName,"/coverage.json";()!()])
      }[dir];
    r1:runCover["out_excl";"-cov-exclude ",.utl.shellQuote exclPat];
    must[0=r1 0;"\n" sv read0 hsym `$dir,"/out_excl_log"];
    (asc {x`path} each (r1 1)`files) mustmatch enlist "ext/shared.q";
    / Explicit --source manifest honors the same physical-path exclusion.
    r2:runCover["out_src";"--source ext -cov-exclude ",.utl.shellQuote exclPat];
    must[0=r2 0;"\n" sv read0 hsym `$dir,"/out_src_log"];
    (asc {x`path} each (r2 1)`files) mustmatch enlist "ext/shared.q";
    / -cov-include also matches the physical external path.
    r3:runCover["out_inc";"-cov-include ",.utl.shellQuote "*/",extTag,"/shared.q"];
    must[0=r3 0;"\n" sv read0 hsym `$dir,"/out_inc_log"];
    (asc {x`path} each (r3 1)`files) mustmatch enlist "ext/shared.q";
    / An in-project symlink into resQ's own lib/ is still excluded by coverageIsOwnLib.
    (hsym `$dir,"/probe_own.q") 0: (
        "system \"l \", (getenv `RESQ_HOME), \"/lib/init.q\";";
        "system \"l \", (getenv `RESQ_HOME), \"/lib/coverage.q\";";
        ".tst.app.baseDir: system \"cd\";";
        ".tst.initCoverage ();";
        ".tst.instrumentFile .tst.app.baseDir,\"/own_resq/qlex.q\";";
        "if[0<count .tst.coverageData; -2 \"FAIL: symlink into resQ lib was instrumented\"; exit 1];";
        "if[.tst.coveragePathIncluded[.tst.app.baseDir,\"/own_resq/qlex.q\"; 0b]; -2 \"FAIL: symlink into resQ lib was included\"; exit 1];";
        ".tst.stopCoverage[];";
        "exit 0");
    ownCmd:"cd ",.utl.shellQuote[dir]," && RESQ_HOME=",.utl.shellQuote[.resq.HOME],
        " q probe_own.q -q > probe_own.log 2>&1; echo $?";
    ownCode:"J"$last system "sh -c ",.utl.shellQuote ownCmd;
    must[0=ownCode;"\n" sv read0 hsym `$dir,"/probe_own.log"];
  };

  should["probe every statement of a function too long for direct probes"]{
    dir:.tst.testState.sourceText.project[];
    / 150 statements, a guard, a conditional and a nested lambda. A direct
    / probe adds two constants to the function it is written into and q allows
    / 239, so such a function was listed as having no statement probes and
    / made -cov-lines-min refuse the run.
    body:{"    acc: acc + x * ",string[x mod 5],";"} each til 150;
    (hsym `$dir,"/src/long.q") 0: (enlist ".long.f:{[x]"),(enlist "    acc: 0;"),body,(
        "    if[x > 2;";"        acc: acc + 1";"    ];";
        "    acc: acc + $[x > 0; 3; 4];";
        "    g: {[y] $[y > 5; y + 1; y - 1]};";
        "    acc: g acc;";"    acc";" };";
        ".long.short:{[x] x + 1};");
    (hsym `$dir,"/tests/test_long.q") 0: (
        "\\l src/long.q";
        ".tst.desc[\"long\"]{should[\"call\"]{";
        "  .long.f[1] musteq 1 + 3 + sum (til 150) mod 5;";
        "  .long.f[3] musteq 1 + 1 + 3 + 3 * sum (til 150) mod 5;";
        "  .long.f[0] musteq 3;";
        "  .long.short[1] musteq 2;";
        " }};");
    got:.tst.testState.sourceText.cover[dir;"-cov-statements -cov-branches -cov-min 100 -cov-lines-min 100"];
    must[0=got 0;"\n" sv read0 hsym `$dir,"/output"];
    must[not any (read0 hsym `$dir,"/output") like "*could not measure*";"the long function is measured"];
    fn:(got 1)`.long.f;
    (fn`hits`statementInstrumented) mustmatch (3f;1b);
    / The assignments, the guard and its body, the conditional, the lambda
    / and its body, the call and the result: each counted as often as it ran.
    hits:{x`hits} each fn`statements;
    (count hits) musteq 157;
    (150#1 _ hits) mustmatch 150#3f;
    (min hits) musteq 1f;
    / Both edges of each of the three conditions.
    (fn`branchFound`branchHit) mustmatch 6 6f;
    ((got 2)`statementInstrumentationPercent) musteq 100f;
  };

  should["count a call through either name of a function bound to two at once"]{
    dir:.tst.testState.sourceText.project[];
    / `f:g:{...}` is listed under the inner name, which got the wrapper. A
    / call through the outer one ran the same code without it: a function
    / called only by its outer name read as not covered.
    (hsym `$dir,"/src/chain.q") 0: (
        "rootA:rootB:rootC:{[x] x + 10};";
        ".abs.one:.abs.two:{[x] x - 1};";
        "later:1; pairA:pairB:{[x] x};";
        "\\d .n";
        "first1:second1:{[x] x * 2};";
        "outerBare:.other.innerDot:{[x] x + 3};";
        "selfA:selfB:{[x] .z.s};";
        "multiA:multiB: / continuation line";
        "  {[x] x + 4};";
        "plain:{[x] x + 1};";
        "\\d .");
    (hsym `$dir,"/tests/test_chain.q") 0: (
        "\\l src/chain.q";
        ".tst.desc[\"chain\"]{should[\"call through each name\"]{";
        "  .n.plain[1] musteq 2; .n.first1[2] musteq 4; .n.second1[2] musteq 4; .n.first1[3] musteq 6;";
        "  rootA[1] musteq 11; rootB[1] musteq 11; rootC[1] musteq 11;";
        "  .abs.one[1] musteq 0; .abs.two[1] musteq 0; pairA[1] musteq 1;";
        "  .n.outerBare[1] musteq 4; (100h = type .n.selfA[1]) musteq 1b; .n.multiA[1] musteq 5;";
        " }};");
    got:.tst.testState.sourceText.cover[dir;"-cov-statements -cov-min 100"];
    must[0=got 0;"\n" sv read0 hsym `$dir,"/output"];
    fns:got 1;
    / One function for each lambda, with the calls of all its names.
    expected:`rootC`.abs.two`pairB`.n.second1`.other.innerDot`.n.selfB`.n.multiB`.n.plain;
    (asc key fns) mustmatch asc expected;
    (fns[expected;`hits]) mustmatch 3 2 1 3 1 1 1 1f;
    / The same run without coverage leaves every name as the file defined it.
    (.tst.testState.sourceText.exit[dir;"test tests -outDir plain"]) musteq 0;
  };

  should["probe a conditional that has comments between its arguments"]{
    dir:.tst.testState.sourceText.project[];
    (hsym `$dir,"/src/grade.q") 0: (
        ".grade.of:{[s]";
        "    $[s>90; `A;    / top";
        "      \"B\"~first string `B; `B;    / a condition that opens with a string";
        "      `F]";
        " };");
    (hsym `$dir,"/tests/test_grade.q") 0: (
        "\\l src/grade.q";
        ".tst.desc[\"grade\"]{should[\"grade\"]{";
        "  .grade.of[95] musteq `A; .grade.of[5] musteq `B;";
        " }};");
    got:.tst.testState.sourceText.cover[dir;"-cov-statements -cov-branches -cov-completeness-min 100 -cov-branch-completeness-min 100"];
    (got 0) musteq 0;
    fn:got[1;`.grade.of];
    (fn`statementInstrumented) musteq 1b;
    (fn`branchSitesEligible`branchSitesInstrumented) mustmatch 2 2f;
    / s>90 goes both ways; the second condition is only ever true.
    (fn`branchFound`branchHit) mustmatch 4 3f;
    / Each site starts at its condition, not at the comment before it.
    (asc {x`line} each fn`branches) mustmatch 2 3f;
  };

  should["restore every namespace's wrapper, scope replacement, and rewrap displaced bare functions"]{
    dir:.tst.testState.sourceText.project[];
    (hsym `$dir,"/src/feed.q") 0: enlist "init:{[x] x + 1};";
    (hsym `$dir,"/src/rdb.q") 0: enlist "init:{[x] x * 2};";
    (hsym `$dir,"/src/mod.q") 0: enlist "work:{[x] x + 10};";
    (hsym `$dir,"/probe_ns.q") 0: (
        "system \"l \", (getenv `RESQ_HOME), \"/lib/init.q\";";
        "system \"l \", (getenv `RESQ_HOME), \"/lib/coverage.q\";";
        ".probe.dir: system \"cd\";";
        ".tst.initCoverage enlist .probe.dir,\"/src\";";
        "system \"d .nsFeed\"; .tst.loadSource .probe.dir,\"/src/feed.q\";";
        ".probe.origFeed: .tst.coverageOwners[`.nsFeed.init;`original];";
        "system \"d .nsRdb\"; .tst.loadSource .probe.dir,\"/src/rdb.q\";";
        "system \"d .nsMod\"; .tst.loadSource .probe.dir,\"/src/mod.q\";";
        "system \"l \",.probe.dir,\"/src/mod.q\";";
        "system \"d .\";";
        "rewrapped: .tst.coverageRewrapDisplaced[];";
        "if[0=count rewrapped; -2 \"FAIL: displaced bare function was not rewrapped\"; exit 1];";
        "if[not .nsMod.work ~ .tst.coverageOwners[`.nsMod.work;`wrapper]; -2 \"FAIL: .nsMod.work not wrapped\"; exit 1];";
        ".nsRdb.init: {[x] 999};";
        "unm: .tst.coverageUnmeasuredRows[];";
        "repFiles: exec file from unm where missing=`replaced;";
        "if[not repFiles ~ enlist `$.probe.dir,\"/src/rdb.q\"; -2 \"FAIL: wrong replaced files\"; exit 1];";
        ".tst.stopCoverage[];";
        "if[not .nsFeed.init ~ .probe.origFeed; -2 \"FAIL: .nsFeed.init was not restored\"; exit 1];";
        "if[not 0=count .tst.coverageOwners; -2 \"FAIL: coverageOwners not empty\"; exit 1];";
        "exit 0");
    cmd:"cd ",.utl.shellQuote[dir]," && RESQ_HOME=",.utl.shellQuote[.resq.HOME],
        " q probe_ns.q -q > probe_ns.log 2>&1; echo $?";
    code:"J"$last system "sh -c ",.utl.shellQuote cmd;
    must[0=code;"\n" sv read0 hsym `$dir,"/probe_ns.log"];
  };
 };
