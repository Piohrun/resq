.tst.testState.dirfix.start: system "cd";
.tst.desc["Loading Directory Fixtures"]{
 before{
  `notAFixture mock 1 _ string ` sv (-1 _ ` vs .tst.tstPath),`fixtures`not_a_fixture;
  `emptyDir mock 1 _ string ` sv (-1 _ ` vs .tst.tstPath),`fixtures`emptyDir;
  };
 / Several tests load a database with \l themselves. That leaves its tables,
 / and q's working directory inside it, for the next test, so each test saw
 / what the one before it had loaded; under -random-order they failed. Each
 / test now ends with no database loaded.
 after{
  .tst.restoreDir[];
  system "cd ", .tst.testState.dirfix.start;
  {[ns] loaded: ((tables ns) inter `mytable`sometable`othertable), ((key ns) inter enlist `date);
        if[count loaded; ![ns; (); 0b; distinct loaded]]} each distinct (`.; .tst.context);
  };
 should["clear any loaded partition"]{
  system "l ",notAFixture; 
  `mytable mustin tables `;
  fixture `a_fixture;
  `mytable mustnin tables `;
  };
 should["only load one directory fixture at a time"]{
  fixture `a_fixture;
  `sometable mustin tables `;
  fixture `other_fixture;
  `sometable mustnin tables `;
  `othertable mustin tables `;
  .tst.restoreDir[];         / This is a limitation of the fixture system: If a directory is loaded through the normal manner without first restoring (IE: Cleaningup the fixture) the fixture that was loaded will left hanging around.  Moral of the story: Don't load directories in Specification objects that use fixtures
  };
 should["allow you to restore to the previously loaded partition"]{
  system "l ", notAFixture;
  fixture `a_fixture;
  .tst.restoreDir[];
  `mytable mustin tables `;
  };
 should["leave loaded partitions untouched if restore is called twice after loading a directory fixture"]{
  system "l ", notAFixture;
  fixture `a_fixture;
  .tst.restoreDir[];
  .tst.restoreDir[];
  `mytable mustin tables `;
  `othertable mustnin tables `;
  };
 should["load directory fixtures not containing partitions"]{
  origQ: .Q;
  // Newer Q versions will load hidden files
  ep:` sv (hsym `$emptyDir;`.empty);
  / Ensure the sentinel exists before deleting it
  if[() ~ key ep; ep 0: enlist ""];
  hdel ep;
  / Remove any stray coverage artifacts from prior runs
  covHtml:` sv (hsym `$emptyDir;`coverage.html);
  covLcov:` sv (hsym `$emptyDir;`coverage.lcov);
  covState:` sv (hsym `$emptyDir;`coverage_state.txt);
  if[not () ~ key covHtml; hdel covHtml];
  if[not () ~ key covLcov; hdel covLcov];
  if[not () ~ key covState; hdel covState];
  // Q doesn't clean up all internal variables between each file load. Simulate no previous db's having been loaded
  system "l ", emptyDir;
  .Q:`pv`pt`pf _ .Q;
  mustnotthrow[();{fixture `no_part_fixture}];
  @[`.Q; `pv`pt`pf; :; origQ[`pv`pt`pf]];
  ep set ()
  };
};

.tst.testState.dirfix.project:{[subdir;tableNames]
  project:.utl.tempRoot[],"/resq-dirfix-",string[.z.i],"-",string `long$.z.p;
  .utl.ensureDir project,"/",subdir;
  (hsym `$project,"/startup.q") 0: enlist "`:ran 0: enlist \"startup\"";
  .tst.registerCleanup[{[d;p;names] .tst.restoreDir[]; system "cd ",d;
      @[![;();0b;names];.tst.context;{}];
      system "rm -rf -- ",.utl.shellQuote p};(system "cd";project;tableNames)];
  system "cd ",project;
  project
 };

.tst.desc["restoreDir preserves pre-existing in-memory tables"]{
 should["restore two in-memory tables without executing a project startup script"]{
  project:.tst.testState.dirfix.project["trade";`trade`quote];
  orders:([] a:1 2 3; b:`x`y`z);
  quotes:([sym:`a`b] px:3 4);
  `trade set orders;
  `quote set quotes;
  fixture `a_fixture;
  must[not any `trade`quote in tables[];"fixture did not displace both tables"];
  .tst.restoreDir[];
  (get `trade) musteq orders;
  (get `quote) musteq quotes;
  must[not .utl.pathExists project,"/ran";"teardown executed startup.q"];
  };
 should["not take a partition-like directory without the table"]{
  project:.tst.testState.dirfix.project["2024.01.02/other";enlist `trade];
  orders:([]px:1 2);
  `trade set orders;
  fixture `a_fixture;
  .tst.restoreDir[];
  (get `trade) musteq orders;
  must[not .utl.pathExists project,"/ran";"teardown loaded an unrelated partition tree"];
  };
 should["place tempFile in tempRoot without colons"]{
  p: .tst.tempFile ".txt";
  must[p like .resq.util.tempRoot[], "/*"; "tempFile must live inside tempRoot: ", p];
  (":" in p) musteq 0b;
  };
};

