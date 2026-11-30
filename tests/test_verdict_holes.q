/ Each of these was a way for a run to exit 0 although something it had been
/ asked to check did not happen: a file that timed out was not run again, a
/ named file was not opened, a test switched -strict off, a gate was given to
/ a command that never reads it.

.tst.testState.holes.project:{[]
    dir:first system "mktemp -d ",.utl.shellQuote[.utl.tempRoot[],"/resq-verdict-XXXXXXXX"];
    .tst.registerCleanup[{system "rm -rf -- ",.utl.shellQuote x};enlist dir];
    .utl.ensureDir dir,"/tests";
    dir
 };

/ Run the launcher in the project: (exit code; stdout and stderr lines).
.tst.testState.holes.run:{[dir;command]
    cmd:"cd ",.utl.shellQuote[dir]," && ",.utl.shellQuote[.resq.HOME,"/bin/resq"]," ",command,
        " -outDir out -state-file state.json > output 2>&1; echo $?";
    code:"J"$last system "sh -c ",.utl.shellQuote cmd;
    (code;read0 hsym `$dir,"/output")
 };

.tst.testState.holes.state:{[dir] .j.k raze read0 hsym `$dir,"/state.json"};

/ Whether one line holds every fragment. like does not take a pattern with
/ several wildcards.
.tst.testState.holes.lineWith:{[lines;fragments]
    any {[fragments;line] all {[line;fragment] 0<count ss[line;fragment]}[line] each fragments}[fragments] each lines
 };

.tst.testState.holes.files:{[entries] {x`file} each entries};

.tst.testState.holes.passing:(".tst.desc[\"ok\"]{";"  should[\"passes\"]{ 1 musteq 1; };";" };");

.tst.desc["a run that did not check what it was asked to does not pass #slow"]{
  skipIf[0=count @[system;"command -v timeout 2>/dev/null";{()}];
         "run a file again with -last-failed after it timed out"]{
    dir:.tst.testState.holes.project[];
    failing:(".tst.desc[\"f\"]{";"  should[\"fails\"]{ 1 musteq 2; };";" };");
    hanging:(".tst.desc[\"h\"]{";"  should[\"hangs\"]{ while[1b; system \"sleep 1\"]; };";" };");
    (hsym `$dir,"/tests/test_fail.q") 0: failing;
    (hsym `$dir,"/tests/test_hang.q") 0: hanging;
    (hsym `$dir,"/tests/test_ok.q") 0: .tst.testState.holes.passing;
    first1:.tst.testState.holes.run[dir;"test tests -isolate -isolateTimeout 2"];
    (first1 0) musteq 1;
    state:.tst.testState.holes.state dir;
    / The timeout is a failure of the file. No test of it has a result.
    (.tst.testState.holes.files state`failedFiles) mustmatch enlist "tests/test_hang.q";
    (.tst.testState.holes.files state`failedTests) mustmatch enlist "tests/test_fail.q";

    / The failing test is fixed and the hang is not. The second run used to
    / pass: it selected the fixed test and filtered the hanging file away.
    (hsym `$dir,"/tests/test_fail.q") 0: ssr[;"1 musteq 2";"1 musteq 1"] each failing;
    second:.tst.testState.holes.run[dir;"test tests -isolate -isolateTimeout 2 -last-failed"];
    (second 0) musteq 1;
    must[any (second 1) like "*ISOLATED_FILE_TIMEOUT*";"the file that timed out ran again"];
    must[.tst.testState.holes.lineWith[second 1;("Tests:";"2 total")];
        "the fixed test and the file that timed out ran, and the file with nothing on record did not"];
    (.tst.testState.holes.files .tst.testState.holes.state[dir]`failedFiles) mustmatch enlist "tests/test_hang.q";

    (hsym `$dir,"/tests/test_hang.q") 0: .tst.testState.holes.passing;
    third:.tst.testState.holes.run[dir;"test tests -isolate -isolateTimeout 2 -last-failed"];
    (third 0) musteq 0;
    (count .tst.testState.holes.state[dir]`failedFiles) musteq 0;
  };

  should["say that a named path was not run, and fail under -strict"]{
    dir:.tst.testState.holes.project[];
    (hsym `$dir,"/tests/test_ok.q") 0: .tst.testState.holes.passing;
    (hsym `$dir,"/spec_orders.txt") 0: (".tst.desc[\"orders\"]{";"  should[\"fails\"]{ 1 musteq 2; };";" };");
    system "ln -s /nonexistent/test_gone.q ",.utl.shellQuote dir,"/tests/test_gone.q";
    lenient:.tst.testState.holes.run[dir;"test spec_orders.txt tests"];
    (lenient 0) musteq 0;
    must[.tst.testState.holes.lineWith[lenient 1;
            ("WARNING: Incomplete test discovery: ";"spec_orders.txt";"an explicit path that is not a .q file is not run")];
        "a named file that is not run is named"];
    must[.tst.testState.holes.lineWith[lenient 1;
            ("WARNING: Incomplete test discovery: ";"tests/test_gone.q";"cannot be opened")];
        "a test file that cannot be opened is named"];
    strict:.tst.testState.holes.run[dir;"test spec_orders.txt tests -strict"];
    (strict 0) musteq 4;
    must[2=sum (strict 1) like "ERROR: Incomplete test discovery: *";"both are errors under -strict"];
    / A directory with other files in it is not a named file.
    (hsym `$dir,"/tests/README.md") 0: enlist "notes";
    system "rm -- ",.utl.shellQuote dir,"/tests/test_gone.q";
    clean:.tst.testState.holes.run[dir;"test tests -strict"];
    (clean 0) musteq 0;
    must[not any (clean 1) like "*Incomplete test discovery*";"a directory is scanned for test files only"];
  };

  should["keep -strict for the tests that follow one that changes the configuration"]{
    dir:.tst.testState.holes.project[];
    (hsym `$dir,"/tests/test_cfg.q") 0: (
        ".tst.desc[\"settings\"]{";
        "  should[\"changes them\"]{ .tst.applyConfig .tst.defaultConfig; .tst.app.strict: 0b; 1 musteq 1; };";
        "  should[\"asserts nothing\"]{ 1 + 1 };";
        " };");
    plain:.tst.testState.holes.run[dir;"test tests -strict"];
    (plain 0) musteq 1;
    must[any (plain 1) like "*without running any assertion*";"the test without an assertion is reported"];
    (first .tst.testState.holes.run[dir;"test tests -strict -isolate"]) musteq 1;
  };

  should["unset setting globals that started undefined when a test assigns them"]{
    dir:.tst.testState.holes.project[];
    (hsym `$dir,"/tests/test_undef_setting.q") 0: (
        ".tst.desc[\"suite1\"]{";
        "  should[\"defines an unset setting global\"]{";
        "    must[not first @[{[n] (1b;get n)};`.tst.app.tagFilter;{[e] (0b;::)}];\"tagFilter starts unset\"];";
        "    .tst.app.tagFilter: enlist `nevermatches;";
        "    1 musteq 1;";
        "  };";
        " };";
        ".tst.desc[\"suite2\"]{";
        "  should[\"still runs and sees tagFilter unset\"]{";
        "    must[not first @[{[n] (1b;get n)};`.tst.app.tagFilter;{[e] (0b;::)}];\"tagFilter must not outlive the previous test\"];";
        "  };";
        " };");
    got:.tst.testState.holes.run[dir;"test tests"];
    must[0=got 0;"\n" sv got 1];
    must[.tst.testState.holes.lineWith[got 1;("Tests:";"2 total (2 passed")];"\n" sv got 1];
  };

  should["refuse an option the command does not read"]{
    dir:.tst.testState.holes.project[];
    (hsym `$dir,"/tests/test_ok.q") 0: .tst.testState.holes.passing;
    .utl.ensureDir dir,"/src";
    (hsym `$dir,"/src/calc.q") 0: enlist ".calc.add:{[a;b] a + b};";
    gate:.tst.testState.holes.run[dir;"test tests -mutation-min 100"];
    (gate 0) musteq 1;
    must[any (gate 1) like "CLI ERROR: Option -mutation-min has no effect on `resq test`. It applies to `resq mutate`.";
        "a mutation gate given to test is refused"];
    mutate:.tst.testState.holes.run[dir;"mutate src/calc.q -tests tests -cov-min 100"];
    (mutate 0) musteq 1;
    must[any (mutate 1) like "CLI ERROR: Option -cov-min has no effect on `resq mutate`.*";
        "a coverage gate given to mutate is refused"];
    must[()~key hsym `$dir,"/out/mutation-report.json";"nothing ran"];
  };

  should["fail a mutation run whose plugin ends q"]{
    dir:.tst.testState.holes.project[];
    (hsym `$dir,"/tests/test_ok.q") 0: .tst.testState.holes.passing;
    .utl.ensureDir dir,"/src";
    (hsym `$dir,"/src/calc.q") 0: enlist ".calc.add:{[a;b] a + b};";
    (hsym `$dir,"/plug.q") 0: enlist "exit 0";
    got:.tst.testState.holes.run[dir;"mutate src/calc.q -tests tests -mutation-min 100 -plugin plug.q"];
    (got 0) musteq 1;
    must[any (got 1) like "*q exited before resQ completed*";"the launcher says why"];
  };
 };
