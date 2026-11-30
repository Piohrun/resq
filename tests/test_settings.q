/ lib/settings.q holds one row for each setting of a run. resq.json, the
/ embedded API, the arguments of an isolated child and the report's run.config
/ are read from it. These tests hold the other declarations to it: a setting
/ added in one place and not the other fails here instead of in a pipeline.

.tst.testState.settings.project:{[]
    dir:first system "mktemp -d ",.utl.shellQuote[.utl.tempRoot[],"/resq-settings-XXXXXXXX"];
    .tst.registerCleanup[{system "rm -rf -- ",.utl.shellQuote x};enlist dir];
    .utl.ensureDir dir,"/tests";
    (hsym `$dir,"/tests/test_a.q") 0: (".tst.desc[\"a\"]{";"  should[\"passes a\"]{ 1 musteq 1; };";" };");
    (hsym `$dir,"/tests/test_b.q") 0: (".tst.desc[\"b\"]{";"  should[\"passes b\"]{ 2 musteq 2; };";" };");
    dir
 };

/ Run the launcher in the project: (exit code; stdout and stderr lines).
.tst.testState.settings.run:{[dir;command]
    cmd:"cd ",.utl.shellQuote[dir]," && ",.utl.shellQuote[.resq.HOME,"/bin/resq"]," ",command,
        " -outDir out -state-file state.json > output 2>&1; echo $?";
    code:"J"$last system "sh -c ",.utl.shellQuote cmd;
    (code;read0 hsym `$dir,"/output")
 };

.tst.desc["one table declares the settings of a run"]{
  should["name every key resq.json accepts, and no other as a config setting"]{
    (asc .tst.configSettingNames) mustmatch asc key .tst.defaultConfig;
    must[all .tst.configBooleanNames in .tst.configSettingNames;"every boolean rule is for a config setting"];
    must[all .tst.configIntegerNames in .tst.configSettingNames;"every integer rule is for a config setting"];
    must[all (key .tst.configHandlers) in .tst.configSettingNames;"every handler is for a config setting"];
    (count .tst.settings) musteq count distinct .tst.settings`name;
  };

  should["hold every global the command line writes"]{
    targets:exec target from .tst.cli.spec where not null target;
    (targets except .tst.settingGlobals) mustmatch `symbol$();
  };

  should["forward to a child with options the command line has"]{
    tokens:(exec child from .tst.settings) except enlist "";
    must[all tokens in .tst.cli.optionTokens;"each forwarded option is one the child can parse"];
    / A setting decided for the whole run is not left to the child's resq.json.
    must[all .tst.runScopeSettingNames in .tst.configSettingNames;"run scope is about config settings"];
    `passOnly`snapshotGate`benchmarkGate`lastFailed`failedFirst`describeOnly`shardCount`reportProfile`pluginFiles mustin .tst.runScopeSettingNames;
    must[not any `strict`pollutionGuard`testFilePatterns`maxTestTime`rootLoad in .tst.runScopeSettingNames;
        "a child still reads how tests are found and run"];
  };

  should["give the embedded API the settings marked for it"]{
    (asc .resq.api.allowed) mustmatch asc .tst.apiSettingNames;
    `strict`runCoverage`covStatements`outDir`rootLoad mustin .resq.api.allowed;
    must[not `passOnly in .resq.api.allowed;"a setting not marked for the API is refused there"];
  };

  should["report each setting under one name, from the global that holds it"]{
    reported:exec report from .tst.settings where not null report;
    (count reported) musteq count distinct reported;
    `.tst.coverageStatements mock 1b;
    `.tst.coverageBranches mock 0b;
    `.tst.app.expectationLineAnnotations mock 0b;
    `.tst.app.strict mock 1b;
    cfg:.tst.selectedConfig[];
    / These three live outside .tst.app and were missing from the report.
    (cfg`coverageStatements`coverageBranches`annotationEnabled) mustmatch 100b;
    (cfg`strict) musteq 1b;
    `fmt`outDir`runSpecs`shardCount mustin key cfg;
  };

  should["hand a child each forwarded setting that is on or has a value"]{
    `.tst.app.strict mock 1b;
    `.tst.app.failFast mock 0b;
    `.tst.app.runSpecs mock ("alpha*";"beta*");
    `.tst.app.maxTestTime mock 250;
    `.tst.app.tagFilter mock `symbol$();
    pairs:.tst.childSettingOptions[];
    options:pairs[;0]!pairs[;1];
    (options "-strict") musteq 1b;
    (options "-fail-fast") musteq 0b;
    argv:.tst.isolate.childArgv["tests/test_a.q";"/tmp/resq-child"];
    must["-strict" in argv;"a flag that is on is passed"];
    must[not "-fail-fast" in argv;"a flag that is off is not"];
    (argv 1+argv?"-only") mustmatch "alpha*,beta*";
    (argv 1+argv?"-maxTestTime") mustmatch "250";
    must[not "-tag" in argv;"an empty filter is not passed"];
  };

  should["find the combinations that resq.json and the command line make together"]{
    `.tst.app.lastFailed mock 0b;
    `.tst.app.failedFirst mock 0b;
    `.tst.app.shardIndex mock 0j;
    `.tst.app.shardCount mock 1j;
    `.tst.app.reportProfile mock `full;
    `.tst.app.flakeWindow mock 20j;
    `.tst.app.flakeEvidenceMin mock 3j;
    (.tst.settingConflicts[]) mustmatch ();
    `.tst.app.lastFailed mock 1b;
    `.tst.app.failedFirst mock 1b;
    must[first[.tst.settingConflicts[]] like "last-failed and failed-first cannot be used together*";"both selections on"];
    `.tst.app.failedFirst mock 0b;
    `.tst.app.shardIndex mock 4j;
    `.tst.app.shardCount mock 4j;
    must[first[.tst.settingConflicts[]] like "shard-index must be less than shard-count*";"a shard that does not exist"];
    `.tst.app.shardIndex mock 2j;
    (.tst.settingConflicts[]) mustmatch ();
    `.tst.app.reportProfile mock `results;
    (.tst.settingConflicts[]) mustmatch enlist "sharded runs require report-profile full";
  };

  should["refuse an integer option at q's infinity"]{
    r:.tst.parseCLI ("test";"tests";"-random-order";"-seed";"9223372036854775807");
    (r`ok) musteq 0b;
    (r`error) mustmatch "Invalid integer for -seed: 9223372036854775807";
    (.tst.parseCLI[("test";"tests";"-random-order";"-seed";"9223372036854775806")]`ok) musteq 1b;
  };
 };

.tst.desc["settings from resq.json and the command line make one run #slow"]{
  should["not apply a gate or a report switch from resq.json inside each isolated child"]{
    dir:.tst.testState.settings.project[];
    / Read a second time by every child, passOnly made each report nothing
    / and snapshotGate judged one file's share of the snapshots: exit 1.
    (hsym `$dir,"/resq.json") 0: enlist "{\"passOnly\": true}";
    (first .tst.testState.settings.run[dir;"test tests -isolate"]) musteq 0;
    (hsym `$dir,"/resq.json") 0: enlist "{\"snapshotGate\": true}";
    gated:.tst.testState.settings.run[dir;"test tests -isolate"];
    (gated 0) musteq 0;
    / like does not take a pattern with several wildcards.
    must[any {(0<count ss[x;"Tests:"]) and 0<count ss[x;"2 total (2 passed"]} each gated 1;
        "both files ran and nothing else was reported"];
    / A failing child still ends with its failure: it keeps the default of
    / every setting it leaves to the parent, `exit` among them.
    (hsym `$dir,"/tests/test_b.q") 0: (".tst.desc[\"b\"]{";"  should[\"fails b\"]{ 2 musteq 3; };";" };");
    failing:.tst.testState.settings.run[dir;"test tests -isolate"];
    (failing 0) musteq 1;
    must[any {(0<count ss[x;"Tests:"]) and 0<count ss[x;"1 passed, 1 failed, 0 error"]} each failing 1;
        "the failure is the child's own row, not a report that its exit code disagrees"];
    / What decides how a test runs still reaches the child from the file.
    (hsym `$dir,"/tests/test_b.q") 0: (".tst.desc[\"b\"]{";"  should[\"asserts nothing\"]{ 1 + 1 };";" };");
    (hsym `$dir,"/resq.json") 0: enlist "{\"strict\": true}";
    (first .tst.testState.settings.run[dir;"test tests -isolate"]) musteq 1;
  };

  should["check resq.json and the command line as one set of settings"]{
    dir:.tst.testState.settings.project[];
    (hsym `$dir,"/resq.json") 0: enlist "{\"lastFailed\": true}";
    both:.tst.testState.settings.run[dir;"test tests -failed-first"];
    (both 0) musteq 1;
    must[any (both 1) like "CLI ERROR: last-failed and failed-first cannot be used together*";"the pair is refused"];
    (hsym `$dir,"/resq.json") 0: enlist "{\"shardCount\": 2}";
    / The count is in the file: shard 1 of 2 exists, shard 2 of 2 does not.
    (first .tst.testState.settings.run[dir;"test tests -shard-index 1"]) musteq 0;
    beyond:.tst.testState.settings.run[dir;"test tests -shard-index 2"];
    (beyond 0) musteq 1;
    must[any (beyond 1) like "CLI ERROR: shard-index must be less than shard-count*";"a shard beyond the count is refused"];
    profile:.tst.testState.settings.run[dir;"test tests -json -report-profile results"];
    (profile 0) musteq 1;
    must[any (profile 1) like "CLI ERROR: sharded runs require report-profile full";"a sharded run needs the full profile"];
  };

  should["write the coverage modes into the report's run.config"]{
    dir:.tst.testState.settings.project[];
    .utl.ensureDir dir,"/src";
    (hsym `$dir,"/src/calc.q") 0: enlist ".calc.add:{[a;b] a + b};";
    got:.tst.testState.settings.run[dir;"cover tests --source src -cov-statements -json"];
    (got 0) musteq 0;
    cfg:(.j.k raze read0 hsym `$dir,"/out/test-results.json")[`run;`config];
    (cfg`coverageStatements`runCoverage) mustmatch 11b;
    `coverageBranches`strict`shardCount mustin key cfg;
  };

  should["assess mutants when resq.json switches the report chatter off"]{
    dir:.tst.testState.settings.project[];
    .utl.ensureDir dir,"/src";
    (hsym `$dir,"/src/calc.q") 0: enlist ".calc.add:{[a;b] a + b};";
    (hsym `$dir,"/tests/test_a.q") 0: (
        "\\l src/calc.q";".tst.desc[\"a\"]{";"  should[\"adds\"]{ .calc.add[1;2] musteq 3; };";" };");
    (hsym `$dir,"/resq.json") 0: enlist "{\"passOnly\": true}";
    got:.tst.testState.settings.run[dir;"mutate src/calc.q -tests tests/test_a.q -json"];
    must[not any (got 1) like "MUTATION ERROR*";"the children still report to their parent"];
    summary:(.j.k raze read0 hsym `$dir,"/out/mutation-report.json")`summary;
    must[0<summary`mutants;"mutants were made"];
    (summary`notAssessed) musteq 0f;
  };
 };
