/ A partitioned database as a directory fixture, in the default mode where a
/ test file runs in a namespace of its own. q puts what a database load
/ defines into the namespace that is current, and resolves the domain of an
/ enumerated column in root. The fixture helpers looked in root only, so:
/ a filter by sym signalled 'sym; a second test could not read the fixture
/ again; and a host database read as empty once a fixture had come and gone.
/ Each project below runs in both modes: they must agree.

.tst.testState.partFix.canRun:
    (0 < count @[system; "command -v q 2>/dev/null"; {()}]) and
    (0 < count @[system; "command -v timeout 2>/dev/null"; {()}]);

/ A project directory with databases written by a q process of its own:
/ hostdb (partitioned h, two dates), fixtures/pdb (partitioned t with an
/ enumerated sym), fixtures/splay (a splayed table u with its own sym file)
/ and fixtures/baddb, whose load signals.
.tst.testState.partFix.project:{[]
    dir:first system "mktemp -d ",.utl.shellQuote[.utl.tempRoot[],"/resq-partfix-XXXXXXXX"];
    .tst.registerCleanup[{system "rm -rf -- ",.utl.shellQuote x};enlist dir];
    (hsym `$dir,"/build.q") 0: (
        "h:([] sym:`a`b; v:1 2); .Q.dpft[`:hostdb;2021.01.01;`sym;`h];";
        "h:([] sym:`a`b`c; v:1 2 3); .Q.dpft[`:hostdb;2021.01.02;`sym;`h];";
        "t:([] sym:`x`y`z; px:1 2 3f); .Q.dpft[`:fixtures/pdb;2020.01.01;`sym;`t];";
        "`:fixtures/splay/u/ set .Q.en[`:fixtures/splay] ([] sym:`p`q; n:10 20);";
        "system \"mkdir -p fixtures/baddb\"; `:fixtures/baddb/z.q 0: enlist \"'boom\";";
        "exit 0");
    built:"J"$last system "sh -c ",.utl.shellQuote
        "cd ",.utl.shellQuote[dir]," && timeout -k 2 30 q build.q -q < /dev/null > build.log 2>&1; echo $?";
    if[not 0=built; '"could not build the fixture databases: ","\n" sv read0 hsym `$dir,"/build.log"];
    dir
 };

/ Run the launcher in the project: (exit code; output lines).
.tst.testState.partFix.run:{[dir;arguments]
    cmd:"cd ",.utl.shellQuote[dir]," && timeout -k 2 60 ",.utl.shellQuote[.resq.HOME,"/bin/resq"],
        " test ",arguments," -outDir out -state-file out/s.json -flake-history out/f.json",
        " -flake-proposal-file out/p.json < /dev/null > output 2>&1; echo $?";
    code:"J"$last system "sh -c ",.utl.shellQuote cmd;
    (code;read0 hsym `$dir,"/output")
 };

/ The file passes with every test, in the default mode and under -root-load.
.tst.testState.partFix.passesInBothModes:{[dir;file;tests]
    {[dir;file;tests;mode]
        got:.tst.testState.partFix.run[dir;file,mode];
        shown:"[",file,mode,"]\n","\n" sv got 1;
        must[0=got 0;shown];
        expected:string[tests]," total (",string[tests]," passed";
        must[any {[e;line] 0<count line ss e}[expected] each got 1;shown];
    }[dir;file;tests] each ("";" -root-load");
 };

.tst.desc["a partitioned database as a directory fixture #slow"]{
  should["filter by an enumerated column"]{
    if[not .tst.testState.partFix.canRun; :must[1b; "q or timeout unavailable"]];
    dir:.tst.testState.partFix.project[];
    (hsym `$dir,"/test_sym.q") 0: (
        ".tst.desc[\"sym column of a directory fixture\"]{";
        "  should[\"filter by sym\"]{";
        "    fixture `pdb;";
        "    (count select from t where date=2020.01.01, sym=`y) musteq 1;";
        "    ((select px from t where date=2020.01.01, sym in `x`z)`px) mustmatch 1 3f;";
        "  };";" };");
    .tst.testState.partFix.passesInBothModes[dir;"test_sym.q";1];
  };

  should["read the fixture again in a later test of the suite"]{
    if[not .tst.testState.partFix.canRun; :must[1b; "q or timeout unavailable"]];
    dir:.tst.testState.partFix.project[];
    (hsym `$dir,"/test_twice.q") 0: (
        ".tst.desc[\"partitioned fixture\"]{";
        "  should[\"first use\"]{ fixture `pdb; (count select from t where date=2020.01.01) musteq 3; };";
        "  should[\"second use\"]{ fixture `pdb; (count select from t where date=2020.01.01, sym=`z) musteq 1; };";
        "  should[\"third use, under another name\"]{ .tst.fixtureAs[`pdb;`db]; (count select from t where date=2020.01.01) musteq 3; };";
        " };");
    .tst.testState.partFix.passesInBothModes[dir;"test_twice.q";3];
  };

  should["give a host database back after a fixture and after a fixture that fails to load"]{
    if[not .tst.testState.partFix.canRun; :must[1b; "q or timeout unavailable"]];
    dir:.tst.testState.partFix.project[];
    (hsym `$dir,"/test_host.q") 0: (
        ".ff.root: system \"cd\";";
        ".tst.desc[\"host database and a failing fixture\"]{";
        "  beforeAll{ system \"l \",.ff.root,\"/hostdb\"; };";
        "  should[\"1 host rows before\"]{ (count select from h where date=2021.01.02) musteq 3; };";
        "  should[\"2 host rows right after a good and then a failing fixture\"]{";
        "    fixture `pdb;";
        "    (count select from t where date=2020.01.01) musteq 3;";
        "    mustthrow[\"Fixture load failed*\"; {fixture[`baddb]}];";
        "    (count select from h where date=2021.01.02) musteq 3;";
        "    (count select from h where date=2021.01.01) musteq 2;";
        "  };";
        "  should[\"3 host rows in the next test\"]{ (count select from h where date=2021.01.02) musteq 3; };";
        "  should[\"4 host rows after a fixture the test puts back itself\"]{";
        "    fixture `pdb;";
        "    .tst.restoreDir[];";
        "    (count select from h where date=2021.01.02) musteq 3;";
        "    must[not `t in tables[];\"the fixture's table went with it\"];";
        "  };";
        " };");
    .tst.testState.partFix.passesInBothModes[dir;"test_host.q";4];
  };

  should["lend root the enumeration domain and give back what root held"]{
    if[not .tst.testState.partFix.canRun; :must[1b; "q or timeout unavailable"]];
    dir:.tst.testState.partFix.project[];
    / The application has a root sym of its own. A database load from root
    / replaces it; so does the fixture, for the suite that asked for it.
    (hsym `$dir,"/test_root.q") 0: (
        "`..sym set `appA`appB;";
        ".tst.desc[\"a: uses the fixture\"]{";
        "  should[\"filters by sym\"]{";
        "    fixture `pdb;";
        "    (count select from t where date=2020.01.01, sym=`y) musteq 1;";
        "    (get `..sym) mustmatch `x`y`z;";
        "  };";" };";
        ".tst.desc[\"b: the next suite\"]{";
        "  should[\"finds root and its own namespace as they were\"]{";
        "    (get `..sym) mustmatch `appA`appB;";
        "    must[not any `t`date in key system \"d\";\"no table or partition variable is left\"];";
        "    (@[get;`.Q.pf;`none]) musteq `none;";
        "  };";" };");
    .tst.testState.partFix.passesInBothModes[dir;"test_root.q";2];
  };

  should["replace one directory fixture with another, domains included"]{
    if[not .tst.testState.partFix.canRun; :must[1b; "q or timeout unavailable"]];
    dir:.tst.testState.partFix.project[];
    (hsym `$dir,"/test_switch.q") 0: (
        ".tst.desc[\"a: two fixtures\"]{";
        "  should[\"loads one, then the other\"]{";
        "    fixture `pdb;";
        "    (count select from t where date=2020.01.01, sym=`y) musteq 1;";
        "    fixture `splay;";
        "    must[not `t in tables[];\"the first fixture's table is gone\"];";
        "    (exec n from u where sym=`q) mustmatch enlist 20;";
        "    fixture `pdb;";
        "    must[not `u in tables[];\"the second fixture's table is gone\"];";
        "    (count select from t where date=2020.01.01, sym=`x) musteq 1;";
        "  };";" };";
        ".tst.desc[\"b: the next suite\"]{";
        "  should[\"finds neither\"]{";
        "    must[not any `t`u`date`sym in key system \"d\";\"nothing of either fixture is left\"];";
        "    must[not `sym in key `.;\"root holds no domain of a fixture\"];";
        "  };";" };");
    .tst.testState.partFix.passesInBothModes[dir;"test_switch.q";2];
  };

  should["distinguish directory fixtures with the same basename and restore root domains on switch"]{
    if[not .tst.testState.partFix.canRun; :must[1b; "q or timeout unavailable"]];
    dir:.tst.testState.partFix.project[];
    (hsym `$dir,"/build_extra.q") 0: (
        "`:case1/hdb/t1/ set ([] a: 1 2 3);";
        "`:case2/hdb/t1/ set ([] a: 99 100);";
        "`:fixtures/plain/p/ set ([] n: 7 8);";
        "exit 0");
    built:"J"$last system "sh -c ",.utl.shellQuote
        "cd ",.utl.shellQuote[dir]," && timeout -k 2 30 q build_extra.q -q < /dev/null > build_extra.log 2>&1; echo $?";
    must[0=built;"extra fixtures built"];
    (hsym `$dir,"/test_basename_and_switch.q") 0: (
        "`..sym set `appA`appB;";
        ".ff.dir: system \"cd\";";
        ".tst.desc[\"same basename and root domain restoration on switch\"]{";
        "  should[\"loads case2/hdb instead of reusing case1/hdb\"]{";
        "    .tst.loadFixtureDir[.ff.dir,\"/case1/hdb\";`];";
        "    (t1`a) mustmatch 1 2 3;";
        "    .tst.loadFixtureDir[.ff.dir,\"/case2/hdb\";`];";
        "    (t1`a) mustmatch 99 100;";
        "  };";
        "  should[\"restores root sym when switching to a fixture with no sym domain\"]{";
        "    fixture `pdb;";
        "    (get `..sym) mustmatch `x`y`z;";
        "    fixture `plain;";
        "    (p`n) mustmatch 7 8;";
        "    (get `..sym) mustmatch `appA`appB;";
        "  };";" };");
    .tst.testState.partFix.passesInBothModes[dir;"test_basename_and_switch.q";2];
  };
 };
