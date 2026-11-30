/ A function that carries no probe counts as not covered whatever the tests
/ call, and its 0 hits look exactly like a function no test reached. A run
/ says which functions of the files it loaded it could not measure, and why.

.tst.testState.unmeasured.project:{[]
    dir:first system "mktemp -d ",.utl.shellQuote[.utl.tempRoot[],"/resq-unmeasured-XXXXXXXX"];
    .tst.registerCleanup[{system "rm -rf -- ",.utl.shellQuote x};enlist dir];
    .utl.ensureDir dir,"/src";
    .utl.ensureDir dir,"/tests";
    dir
 };

/ (exit code; console lines; report diagnostics of type coverage)
.tst.testState.unmeasured.cover:{[dir;flags]
    cmd:"cd ",.utl.shellQuote[dir]," && ",.utl.shellQuote[.resq.HOME,"/bin/resq"],
        " cover tests --source src ",flags," -json -outDir out > output 2>&1; echo $?";
    code:"J"$last system "sh -c ",.utl.shellQuote cmd;
    diagnostics:(.j.k raze read0 hsym `$dir,"/out/test-results.json")`diagnostics;
    (code;read0 hsym `$dir,"/output";diagnostics where {x[`type]~"coverage"} each diagnostics)
 };

.tst.desc["coverage names the functions it could not measure #slow"]{
  should["warn with the reason for each function of a loaded file that has no probe"]{
    dir:.tst.testState.unmeasured.project[];
    / q allows 239 constants in one function. A long function gets probes
    / that share theirs, but one that holds 225 constants of its own has no
    / room for even those: it keeps its entry probe only.
    long:(enlist ".app.long:{[x]"),(enlist "    acc: 0;"),
        ({"    acc: acc + x * ",string[1000+x],";"} each til 225),("    acc";" };");
    (hsym `$dir,"/src/app.q") 0: (
        ".app.price:{[x] x * 2};";
        ".app.overridden:{[x] x + 1};";
        ".app.registry:{[x] x};";
        ".app.registry:(.app.registry; \"v2\");"),long,
        enlist "if[0b; .app.never:{[x] x}];";
    / A loader of the team's own: the file is in memory before coverage sees
    / it, and one of its functions has been replaced by then.
    (hsym `$dir,"/tests/test_app.q") 0: (
        "teamLoad:{[file] system \"l \", file};";
        "teamLoad \"src/app.q\";";
        ".app.overridden:{[x] x + 100};";
        ".tst.desc[\"app\"]{should[\"call\"]{";
        "  .app.price[2] musteq 4; .app.overridden[1] musteq 101; .app.long[1] musteq sum 1000+til 225;";
        " }};");
    got:.tst.testState.unmeasured.cover[dir;"-cov-statements"];
    / A warning: the gates decide whether the run fails.
    (got 0) musteq 0;
    out:got 1;
    must[any out like "WARNING: coverage could not measure 4 functions of the source files this run loaded.";
        "the warning gives the number of functions"];
    expected:(
        "*src/app.q:2 .app.overridden has no entry probe and counts as not covered: the function in memory is not the one the file defines*";
        "*src/app.q:3 .app.registry has no entry probe and counts as not covered: the name holds a value that is not a function";
        "*src/app.q:5 .app.long has no statement probes; its lines are not counted: the body with probes does not compile: it would hold more constants than q allows in one function*";
        "*src/app.q:234 .app.never has no entry probe and counts as not covered: the name is not defined after the file loaded");
    {[out;pattern] must[any out like pattern;"missing from the warning: ",pattern]}[out;] each expected;
    must[not any out like "*.app.price has no*";"a measured function is not listed"];

    diagnostic:got[2] where {x[`message]~"Functions of loaded source files were not measured."} each got 2;
    (count diagnostic) musteq 1;
    (first[diagnostic][`data;`count]) musteq 4f;
    (first[diagnostic]`severity) mustmatch "warning";
  };

  should["pass when a test file or the application replaces a function, and name it"]{
    dir:.tst.testState.unmeasured.project[];
    (hsym `$dir,"/src/app.q") 0: (
        ".app.price:{[x] x * 2};";
        ".app.send:{[x] `sent};";
        ".app.handler:{[x] `placeholder};";
        "/ An application that binds its handlers when it starts.";
        ".app.start:{[] .app.handler:{[x] `real}; };";
        ".app.audit:{[x] `audited};");
    / A stub for the whole file in place of a mock in each test, and a start
    / at load time. Without coverage this run passes; with it, both names no
    / longer held their wrappers at the end, and that was a restoration error.
    (hsym `$dir,"/tests/test_app.q") 0: (
        "\\l src/app.q";
        ".app.send:{[x] `stubbed};";
        ".app.start[];";
        ".tst.desc[\"a\"]{";
        "  should[\"uses the stub and the handler\"]{";
        "    .app.price[2] musteq 4; .app.send[1] musteq `stubbed; .app.handler[1] musteq `real;";
        "  };";
        "  should[\"assigns a function in a test\"]{";
        "    .app.audit:{[x] `skipped};";
        "    .app.audit[1] musteq `skipped;";
        "  };";" };";
        ".tst.desc[\"b\"]{";
        "  should[\"finds the function a test assigned measured again\"]{ .app.audit[1] musteq `audited; };";
        " };");
    got:.tst.testState.unmeasured.cover[dir;"-cov-statements"];
    out:got 1;
    must[0=got 0;"\n" sv out];
    must[not any out like "*Coverage restoration failed*";"a replaced function is not a failed restore"];
    must[any out like "WARNING: coverage could not measure 2 functions of the source files this run loaded.";
        "\n" sv out];
    / One line holds every fragment; like does not take several wildcards.
    said:{[out;fragments] any {[fragments;line] all {[line;f] 0<count ss[line;f]}[line] each fragments}[fragments] each out}[out];
    replaced:" was replaced while it was measured; calls to the replacement are not counted: a test or the application assigned the name after the file was loaded";
    must[said ("src/app.q:2 .app.send";replaced);"the stubbed function is named"];
    must[said ("src/app.q:3 .app.handler";replaced);"the handler bound at start is named"];
    / The suite's own cleanup put back what a test assigned: it is measured.
    must[not said enlist ".app.audit was replaced";"a function a test assigned is back for the next suite"];
    fns:{(`$x[;`name])!x} raze {x`functions} each (.j.k raze read0 hsym `$dir,"/out/coverage.json")`files;
    (fns[`.app.price`.app.send`.app.handler`.app.start`.app.audit;`hits]) mustmatch 1 0 0 1 1f;

    / The gates decide: the two replaced functions were never run.
    gated:.tst.testState.unmeasured.cover[dir;"-cov-min 100"];
    (gated 0) musteq 1;
    must[any (gated 1) like "*is below required minimum 100%*";"\n" sv gated 1];
  };

  should["say nothing when every function of every loaded file is measured"]{
    dir:.tst.testState.unmeasured.project[];
    (hsym `$dir,"/src/app.q") 0: (
        ".app.price:{[x] x * 2};";".app.unused:{[x] x};";
        ".app.add:{[a;b] a + b};";".app.inc:.app.add[1;];");
    / A file that is declared and never loaded is not this warning's business.
    (hsym `$dir,"/src/idle.q") 0: enlist ".idle.f:{[x] x};";
    (hsym `$dir,"/tests/test_app.q") 0: (
        "\\l src/app.q";
        ".tst.desc[\"app\"]{should[\"call\"]{ .app.price[2] musteq 4 }};");
    got:.tst.testState.unmeasured.cover[dir;"-cov-statements -cov-branches"];
    (got 0) musteq 0;
    must[not any (got 1) like "*could not measure*";"no warning for measured or unloaded functions"];
    must[not any {x[`message] like "Functions of loaded*"} each got 2;"and no diagnostic"];
  };
 };
