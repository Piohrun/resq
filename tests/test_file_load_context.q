/ What a test file does while it loads. Every file is loaded before any suite
/ runs, and the working directory and namespace are put back after each one.
/ A file whose load was cut short left its mocks, fixtures, cleanup tasks and
/ database for the files after it. A file that loads a database at its top
/ could not read it in its own tests: the working directory q reads the
/ partitions from was gone, the partition metadata was the last loaded
/ database's, and its sym file was where q does not look for it.

.tst.testState.loadCtx.canRun:
    (0 < count @[system; "command -v q 2>/dev/null"; {()}]) and
    (0 < count @[system; "command -v timeout 2>/dev/null"; {()}]);

/ A project with two partitioned databases, written by a q process of its own.
.tst.testState.loadCtx.project:{[]
    dir:first system "mktemp -d ",.utl.shellQuote[.utl.tempRoot[],"/resq-loadctx-XXXXXXXX"];
    .tst.registerCleanup[{system "rm -rf -- ",.utl.shellQuote x};enlist dir];
    (hsym `$dir,"/build.q") 0: (
        "h:([] sym:`a`b; v:1 2); .Q.dpft[`:hostdb;2021.01.01;`sym;`h];";
        "h:([] sym:`a`b`c; v:1 2 3); .Q.dpft[`:hostdb;2021.01.02;`sym;`h];";
        "g:([] sym:`p`q`r`s; w:1 2 3 4); .Q.dpft[`:otherdb;2022.05.05;`sym;`g];";
        "exit 0");
    built:"J"$last system "sh -c ",.utl.shellQuote
        "cd ",.utl.shellQuote[dir]," && timeout -k 2 30 q build.q -q < /dev/null > build.log 2>&1; echo $?";
    if[not 0=built; '"could not build the databases: ","\n" sv read0 hsym `$dir,"/build.log"];
    dir
 };

/ Run the launcher in the project: (exit code; output lines).
.tst.testState.loadCtx.run:{[dir;arguments]
    cmd:"cd ",.utl.shellQuote[dir]," && timeout -k 2 60 ",.utl.shellQuote[.resq.HOME,"/bin/resq"],
        " test ",arguments," -outDir out -state-file out/s.json -flake-history out/f.json",
        " -flake-proposal-file out/p.json < /dev/null > output 2>&1; echo $?";
    code:"J"$last system "sh -c ",.utl.shellQuote cmd;
    (code;read0 hsym `$dir,"/output")
 };

.tst.testState.loadCtx.said:{[out;part] any {[part;line] 0 < count line ss part}[part] each out};

.tst.desc["what a test file does while it loads #slow"]{
  should["leave nothing of a file whose load was cut short for the next file"]{
    if[not .tst.testState.loadCtx.canRun; :must[1b; "q or timeout unavailable"]];
    dir:.tst.testState.loadCtx.project[];
    (hsym `$dir,"/test_a.q") 0: (
        "\\l hostdb";
        ".app.send: {[x] `real};";
        ".tst.desc[\"a\"]{";"  should[\"a1\"]{ 1 musteq 1; };";" };";
        "`.app.send mock {[x] `mockedByFileA};";
        ".tst.registerFixture[`leftByA; 1];";
        ".tst.registerCleanup[{[x] -1 \"CLEANUP TASK OF FILE A RAN\"}; enlist 1];";
        "x: 1 +;;; ]");
    (hsym `$dir,"/test_b.q") 0: (
        ".b.pf: @[get;`.Q.pf;`none];";
        ".b.send: @[{.app.send x};1;`undefined];";
        ".b.fixture: `leftByA in key .tst.fixtures;";
        ".tst.desc[\"b\"]{";
        "  should[\"b1 no partitioned database from file a\"]{ .b.pf musteq `none; };";
        "  should[\"b2 no mock from file a\"]{ .b.send mustne `mockedByFileA; };";
        "  should[\"b3 no fixture from file a\"]{ .b.fixture musteq 0b; };";
        "  should[\"b4 runs where the run started\"]{ must[not (system \"cd\") like \"*hostdb\";\"not in file a's database\"]; };";
        " };");
    got:.tst.testState.loadCtx.run[dir;"test_a.q test_b.q"];
    out:got 1;
    / The load error of file a is the run's only failure.
    must[4=got 0;"\n" sv out];
    must[.tst.testState.loadCtx.said[out;"4 passed, 0 failed, 1 error"];"\n" sv out];
    / Its cleanup task ran when its load was given up, before file b loaded.
    ran:first where out like "CLEANUP TASK OF FILE A RAN";
    loadedB:first where out like "Loading Test: *test_b.q";
    must[(not null ran) and ran<loadedB;"the cleanup task of file a ran before file b was loaded"];
  };

  should["let a file read the database it loads at its top, whatever loads after it"]{
    if[not .tst.testState.loadCtx.canRun; :must[1b; "q or timeout unavailable"]];
    dir:.tst.testState.loadCtx.project[];
    (hsym `$dir,"/test_host.q") 0: (
        "\\l hostdb";
        ".tst.desc[\"a database loaded at the top of the file\"]{";
        "  should[\"read a partition\"]{ (count select from h where date=2021.01.02) musteq 3; };";
        "  should[\"filter by sym\"]{ (count select from h where date=2021.01.02, sym=`c) musteq 1; };";
        "  should[\"still read it in a later test\"]{ (count select from h where date=2021.01.01) musteq 2; };";
        " };");
    (hsym `$dir,"/test_other.q") 0: (
        "system \"l otherdb\";";
        ".tst.desc[\"another file with another database\"]{";
        "  should[\"read its own\"]{ (count select from g where date=2022.05.05, sym in `q`s) musteq 2; };";
        "  should[\"see its own partitions\"]{ .Q.pv mustmatch enlist 2022.05.05; };";
        " };");
    (hsym `$dir,"/test_plain.q") 0: (
        ".p.start: system \"cd\";";
        ".tst.desc[\"a file with no database\"]{";
        "  should[\"run where the run started, with no database loaded\"]{";
        "    (system \"cd\") mustmatch .p.start;";
        "    (@[get;`.Q.pf;`none]) musteq `none;";
        "  };";" };");
    {[dir;mode]
        got:.tst.testState.loadCtx.run[dir;". ",mode];
        shown:"[",mode,"]\n","\n" sv got 1;
        must[0=got 0;shown];
        must[.tst.testState.loadCtx.said[got 1;"6 total (6 passed"];shown];
    }[dir] each ("";"-root-load";"-isolate";"-random-order -seed 7");
  };

  should["leave root as it was after the suites of a file with a database"]{
    if[not .tst.testState.loadCtx.canRun; :must[1b; "q or timeout unavailable"]];
    dir:.tst.testState.loadCtx.project[];
    / The application's own root sym is lent to the database's for that file's
    / suites only.
    (hsym `$dir,"/test_1_host.q") 0: (
        "`..sym set `appA`appB;";
        "\\l hostdb";
        ".tst.desc[\"with the database\"]{";
        "  should[\"filter by sym\"]{ (count select from h where date=2021.01.02, sym=`c) musteq 1; };";
        " };");
    (hsym `$dir,"/test_2_after.q") 0: (
        ".tst.desc[\"the next file\"]{";
        "  should[\"find root's sym as the application set it\"]{ (get `..sym) mustmatch `appA`appB; };";
        " };");
    got:.tst.testState.loadCtx.run[dir;"."];
    must[0=got 0;"\n" sv got 1];
    must[.tst.testState.loadCtx.said[got 1;"2 total (2 passed"];"\n" sv got 1];
  };

  should["isolate two files loading the same database under -root-load and restore metadata after cd back"]{
    if[not .tst.testState.loadCtx.canRun; :must[1b; "q or timeout unavailable"]];
    dir:.tst.testState.loadCtx.project[];
    (hsym `$dir,"/test_1_same.q") 0: (
        "\\l hostdb";
        ".tst.desc[\"first same-db file\"]{";
        "  should[\"query hostdb\"]{ (count select from h where date=2021.01.02, sym=`c) musteq 1; };";
        " };");
    (hsym `$dir,"/test_2_same.q") 0: (
        "\\l hostdb";
        ".tst.desc[\"second same-db file\"]{";
        "  should[\"query hostdb too\"]{ (count select from h where date=2021.01.02, sym=`c) musteq 1; };";
        " };");
    (hsym `$dir,"/test_3_cdback.q") 0: (
        ".cdback.orig: system \"cd\";";
        "\\l hostdb";
        "system \"cd \", .cdback.orig;";
        ".tst.desc[\"cd back after load\"]{";
        "  should[\"pass\"]{ 1 musteq 1; };";
        " };");
    (hsym `$dir,"/test_4_plain.q") 0: (
        ".tst.desc[\"plain file after root-load dbs\"]{";
        "  should[\"see no leaked tables or partition metadata\"]{";
        "    (`h in key `.) musteq 0b;";
        "    (@[get;`.Q.pf;`none]) musteq `none;";
        "  };";
        " };");
    {[dir;mode]
        got:.tst.testState.loadCtx.run[dir;". ",mode];
        shown:"[",mode,"]\n","\n" sv got 1;
        must[0=got 0;shown];
        must[.tst.testState.loadCtx.said[got 1;"4 total (4 passed"];shown];
    }[dir] each ("";"-root-load");
    / An aborted -root-load file also removes the database tables it put into root.
    (hsym `$dir,"/test_0_aborted.q") 0: (
        "\\l hostdb";
        "broken: 1 +;;; ]");
    aborted:.tst.testState.loadCtx.run[dir;"test_0_aborted.q test_4_plain.q -root-load"];
    must[4=aborted 0;"\n" sv aborted 1];
    must[.tst.testState.loadCtx.said[aborted 1;"1 passed, 0 failed, 1 error"];"\n" sv aborted 1];
  };

  should["scope a mock made at the top of a test file to that file's suites"]{
    if[not .tst.testState.loadCtx.canRun; :must[1b; "q or timeout unavailable"]];
    dir:.tst.testState.loadCtx.project[];
    (hsym `$dir,"/app_mock.q") 0: enlist "if[not `fn in key `.topmock; .topmock.fn: {[x] `real}];";
    (hsym `$dir,"/test_1_mocked.q") 0: (
        "\\l app_mock.q";
        "`.topmock.fn mock {[x] `fromFileTop};";
        "`.topmock.created mock 99;";
        ".tst.desc[\"first suite with top mock\"]{";
        "  should[\"see top mock in test 1\"]{ .topmock.fn[1] musteq `fromFileTop; .topmock.created musteq 99; };";
        "  should[\"still see top mock in test 2 after test 1 overrides it\"]{";
        "    .topmock.fn[1] musteq `fromFileTop;";
        "    `.topmock.fn mock {[x] `fromTest2};";
        "    .topmock.fn[1] musteq `fromTest2;";
        "  };";
        "  should[\"restore top mock for test 3\"]{ .topmock.fn[1] musteq `fromFileTop; };";
        " };";
        ".tst.desc[\"second suite in same file\"]{";
        "  beforeAll{ `.topmock.extra mock 7; };";
        "  should[\"see both top mock and beforeAll mock\"]{ .topmock.fn[1] musteq `fromFileTop; .topmock.extra musteq 7; };";
        " };");
    (hsym `$dir,"/test_2_unmocked.q") 0: (
        "\\l app_mock.q";
        ".unmocked.atLoad: .topmock.fn[1];";
        ".tst.desc[\"next file has no top mock from file 1\"]{";
        "  should[\"see real value at load and at run time\"]{";
        "    .unmocked.atLoad musteq `real;";
        "    .topmock.fn[1] musteq `real;";
        "    (`created in key `.topmock) musteq 0b;";
        "  };";
        " };");
    {[dir;mode]
        got:.tst.testState.loadCtx.run[dir;"test_1_mocked.q test_2_unmocked.q ",mode];
        shown:"[",mode,"]\n","\n" sv got 1;
        must[0=got 0;shown];
        must[.tst.testState.loadCtx.said[got 1;"5 total (5 passed"];shown];
    }[dir] each ("";"-root-load";"-random-order -seed 11");
  };
 };
