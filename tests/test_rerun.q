/ End-to-end stable-ID rerun cache and selection contract.

\d .tst

.tst.reruntest.base:.utl.tempRoot[],"/resq_rerun_test_",string .z.i;
.tst.reruntest.counter:0;

.tst.reruntest.run:{[mode;markerPresent;isolated]
  .tst.reruntest.counter+:1;
  wd:.tst.reruntest.base,"/run_",string .tst.reruntest.counter;
  .utl.ensureDir wd;
  report:wd,"/report";
  stateFile:.tst.reruntest.base,"/state/last-run.json";
  marker:.tst.reruntest.base,"/pass.marker";
  if[markerPresent;(hsym `$marker) 0:enlist "pass"];
  if[not markerPresent;@[hdel;hsym `$marker;{}]];
  fixture:.resq.HOME,"/tests/fixtures/rerun/rerun_suite.q";
  qexe:first @[system;"command -v q 2>/dev/null";{enlist (getenv[`QHOME]),"/l64/q"}];
  cmd:"cd ",.utl.shellQuote[.resq.HOME]," && RESQ_RERUN_MARKER=",
      .utl.shellQuote[marker]," timeout -k 5 30 ",.utl.shellQuote[qexe]," ",
      .utl.shellQuote[.resq.HOME,"/resq.q"]," test ",.utl.shellQuote[fixture],
      $[count mode;" ",mode;""],$[isolated;" -isolate";""],
      " -state-file ",.utl.shellQuote[stateFile],
      " -flake-history ",.utl.shellQuote[wd,"/flake.json"],
      " -quarantine-file ",.utl.shellQuote[wd,"/quarantine.json"],
      " -flake-proposal-file ",.utl.shellQuote[wd,"/proposals.json"],
      " -json -quiet -outDir ",.utl.shellQuote[report],
      " < /dev/null > ",.utl.shellQuote[wd,"/out.txt"]," 2>&1; echo $?";
  statusLines:@[system;"sh -c ",.utl.shellQuote cmd;{[err]enlist "-1"}];
  code:"J"$last statusLines;
  raw:@[read0;hsym `$report,"/test-results.json";{()}];
  doc:$[count raw;.j.k "\n" sv raw;()!()];
  rows:$[(99h=type doc) and `tests in key doc;doc`tests;()];
  labels:{.tst.toString x`description} each rows;
  statuses:{`$.tst.toString x`status} each rows;
  testIds:{.tst.toString x`testId} each rows;
  selection:$[(99h=type doc) and `run in key doc;doc[`run;`selection];()!()];
  diagnostics:$[(99h=type doc) and `diagnostics in key doc;doc`diagnostics;()];
  `code`labels`statuses`testIds`selection`stateFile`diagnostics!(
      code;labels;statuses;testIds;selection;stateFile;diagnostics)
 };

.tst.reruntest.corrupt:{[]
  path:.tst.reruntest.base,"/state/last-run.json";
  .utl.ensureDir .tst.reruntest.base,"/state";
  (hsym `$path) 0:enlist "{not-json";
 };

.tst.reruntest.legacy:{[]
  path:.tst.reruntest.base,"/state/last-run.json";
  .utl.ensureDir .tst.reruntest.base,"/state";
  doc:`schemaVersion`framework`failedTestIds!(1j;"resQ";enlist "test_legacy");
  (hsym `$path) 0:enlist .j.j doc;
 };

/ Run resQ in `wd` with `args`: (exit code; descriptions of the tests in
/ the report; console output).
.tst.reruntest.runIn:{[wd;args]
  qexe:first @[system;"command -v q 2>/dev/null";{enlist (getenv[`QHOME]),"/l64/q"}];
  cmd:"cd ",.utl.shellQuote[wd]," && timeout -k 5 30 ",.utl.shellQuote[qexe]," ",
      .utl.shellQuote[.resq.HOME,"/resq.q"]," test ",args,
      " -state-file state/last-run.json -flake-history state/flake.json",
      " -flake-proposal-file state/proposals.json -json -quiet -outDir report",
      " < /dev/null > out.txt 2>&1; echo $?";
  code:"J"$last @[system;"sh -c ",.utl.shellQuote cmd;{[err]enlist "-1"}];
  doc:.j.k "\n" sv read0 hsym `$wd,"/report/test-results.json";
  (code;{.tst.toString x`description} each doc`tests;read0 hsym `$wd,"/out.txt")
 };

.tst.reruntest.cleanup:{[]
  expected:.utl.tempRoot[],"/resq_rerun_test_",string .z.i;
  if[not .tst.reruntest.base~expected;'"refusing unsafe rerun cleanup path"];
  if[.utl.pathExists .tst.reruntest.base;
    system "rm -rf -- ",.utl.shellQuote .tst.reruntest.base];
 };

\d .

.tst.desc["Stable-ID rerun workflow #slow"]{
  after{
    .tst.reruntest.cleanup[];
    if[.utl.pathExists .tst.reruntest.base;'"rerun test state cleanup failed"];
  };

  skipIf[0=count @[system;"command -v timeout 2>/dev/null";{()}];
         "persist, prioritize, select and isolate previous failures"]{
    initial:.tst.reruntest.run["";0b;0b];
    initial[`code] musteq 1;
    initial[`statuses] musteq `pass`fail`pass;
    must[.utl.pathExists initial`stateFile;"the first run must atomically publish state"];
    stateEntries:string key hsym `$ .tst.reruntest.base,"/state";
    must[not any stateEntries like "*.tmp.*";"atomic publish must leave no temp file"];
    stateLines:read0 hsym `$initial`stateFile;
    stateDoc:.j.k "\n" sv stateLines;
    stateVersion:"j"$stateDoc`schemaVersion;
    stateVersion musteq 2j;
    stateDoc[`identityAlgorithm] musteq .tst.IDENTITY_ALGORITHM;
    must[.tst.identityCodecMatches stateDoc`identityCodec;
         "persisted identity codec must match this runtime"];
    failedIds:initial[`testIds] where initial[`statuses]=`fail;
    stateDoc[`failedTestIds] musteq failedIds;

    prioritized:.tst.reruntest.run["-failed-first";1b;0b];
    prioritized[`code] musteq 0;
    prioritized[`labels] musteq ("previously failing";"first passes";"third passes");
    prioritized[`selection;`mode] musteq "failedFirst";
    priorCount:"j"$prioritized[`selection;`priorFailedCount];
    priorCount musteq 1j;

    primed:.tst.reruntest.run["";0b;0b];
    primed[`code] musteq 1;
    selected:.tst.reruntest.run["-last-failed";1b;0b];
    selected[`code] musteq 0;
    selected[`labels] musteq enlist "previously failing";
    selected[`selection;`applied] musteq 1b;

    primedAgain:.tst.reruntest.run["";0b;0b];
    primedAgain[`code] musteq 1;
    isolated:.tst.reruntest.run["-last-failed";1b;1b];
    isolated[`code] musteq 0;
    isolated[`labels] musteq enlist "previously failing";
    isolated[`selection;`applied] musteq 1b;
  };

  skipIf[0=count @[system;"command -v timeout 2>/dev/null";{()}];
         "a run with nothing to record leaves no state directory behind"]{
    / The rerun cache used to create .resq/ before deciding there was nothing
    / to save, so a run whose only file failed to load left an empty .resq/
    / in the caller's directory.
    wd:.tst.reruntest.base,"/load_failure";
    .utl.ensureDir wd;
    (hsym `$wd,"/test_broken.q") 0: enlist ".tst.desc[\"x\"]{ should[\"y\"]{ 1 musteq 1 };";
    qexe:first @[system;"command -v q 2>/dev/null";{enlist (getenv[`QHOME]),"/l64/q"}];
    cmd:"cd ",.utl.shellQuote[wd]," && timeout -k 5 30 ",.utl.shellQuote[qexe]," ",
        .utl.shellQuote[.resq.HOME,"/resq.q"]," test test_broken.q -quiet < /dev/null > out.txt 2>&1; echo $?";
    code:"J"$last @[system;"sh -c ",.utl.shellQuote cmd;{[err]enlist "-1"}];
    code musteq 4;
    (.utl.pathExists wd,"/.resq") musteq 0b;
  };

  skipIf[0=count @[system;"command -v timeout 2>/dev/null";{()}];
         "unwritable state is a warning, not a failed run"]{
    / Every state write is trapped, but the trap handlers took two arguments.
    / q passes a handler the error alone, so it returned a projection, `not`
    / on that signalled 'type, and a green suite in a read-only checkout (or a
    / .resq/ owned by another user) failed with "Framework phase 'rerunState'
    / failed: type". /dev/null/... is unwritable even for root.
    wd:.tst.reruntest.base,"/unwritable_state";
    .utl.ensureDir wd;
    (hsym `$wd,"/test_green.q") 0: enlist ".tst.desc[\"x\"]{ should[\"y\"]{ 1 musteq 1 }; };";
    qexe:first @[system;"command -v q 2>/dev/null";{enlist (getenv[`QHOME]),"/l64/q"}];
    cmd:"cd ",.utl.shellQuote[wd]," && timeout -k 5 30 ",.utl.shellQuote[qexe]," ",
        .utl.shellQuote[.resq.HOME,"/resq.q"]," test test_green.q",
        " -state-file /dev/null/resq/last-run.json",
        " -flake-history /dev/null/resq/flake-history.json",
        " -json -quiet -outDir report < /dev/null > out.txt 2>&1; echo $?";
    code:"J"$last @[system;"sh -c ",.utl.shellQuote cmd;{[err]enlist "-1"}];
    code musteq 0;
    doc:.j.k "\n" sv read0 hsym `$wd,"/report/test-results.json";
    statuses:{`$.tst.toString x`status} each doc`tests;
    statuses musteq enlist `pass;
    messages:{.tst.toString x`message} each doc`diagnostics;
    must[any messages like "Unable to write rerun state*";
         "the failed rerun-state write must surface as a diagnostic"];
    / and on the console: once, in resQ's words, without mkdir's own
    shown:read0 hsym `$wd,"/out.txt";
    (sum shown like "resQ: cannot create the state directory /dev/null/resq;*") musteq 1i;
    (any shown like "mkdir:*") musteq 0b;
    (any shown like "WARNING: Failed to create directory*") musteq 0b;
    / An uncreatable lock is reported as such, not as a live writer after a
    / 5 s busy-wait.
    must[any messages like "Unable to create the flake history lock*";
         "an unwritable flake-history lock must be named as the cause"];
    must[not any messages like "*locked by another live writer*";
         "an unwritable lock must not be blamed on another writer"];
  };

  skipIf[0=count @[system;"command -v timeout 2>/dev/null";{()}];
         "corrupt state falls back to the complete suite"]{
    .tst.reruntest.corrupt[];
    fallback:.tst.reruntest.run["-last-failed";1b;0b];
    fallback[`code] musteq 0;
    count[fallback`labels] musteq 3;
    fallback[`selection;`historyStatus] musteq "invalid";
    fallback[`selection;`applied] musteq 0b;
  };

  skipIf[0=count @[system;"command -v timeout 2>/dev/null";{()}];
         "legacy identity state is archived before a clean rebuild"]{
    .tst.reruntest.legacy[];
    fallback:.tst.reruntest.run["-last-failed";1b;0b];
    fallback[`code] musteq 0;
    count[fallback`labels] musteq 3;
    fallback[`selection;`historyStatus] musteq "unsupported";
    fallback[`selection;`applied] musteq 0b;
    entries:string key hsym `$ .tst.reruntest.base,"/state";
    archives:entries where entries like "last-run.json.identity-mismatch.*.bak";
    count[archives] musteq 1;
    archived:.j.k raze read0 hsym `$ .tst.reruntest.base,"/state/",first archives;
    archivedVersion:"j"$archived`schemaVersion;
    archivedVersion musteq 1j;
    rebuilt:.j.k raze read0 hsym `$fallback`stateFile;
    rebuiltVersion:"j"$rebuilt`schemaVersion;
    rebuiltVersion musteq 2j;
    rebuiltAlgorithm:rebuilt`identityAlgorithm;
    rebuiltAlgorithm musteq .tst.IDENTITY_ALGORITHM;
    messages:{.tst.toString x`message} each fallback`diagnostics;
    must[any messages like "*archived at*";"the migration diagnostic must name the archive"];
  };
 };

/ A run of one file, or a watch-mode rerun, wrote the failed list from what
/ it had run alone: -last-failed forgot a test that still failed elsewhere.
.tst.desc["a failure this run did not run stays on the last-failed list"]{
  before{
    base:.utl.tempRoot[],"/resq_rerun_scope_",string[.z.i],"_",string `long$.z.p;
    .utl.ensureDir base,"/tests";
    (hsym `$base,"/tests/test_a.q") 0: enlist "/ a";
    (hsym `$base,"/tests/test_b.q") 0: enlist "/ b";
    .tst.registerCleanup[{[d] @[system;"rm -rf -- ",.utl.shellQuote d;{}]};enlist base];
    `.tst.app.baseDir mock base;
    / the run looked at test_a.q only
    `.tst.app.allDiscoveredFiles mock enlist base,"/tests/test_a.q";
    `earlier mock (
      ("id_ran";"tests/test_a.q";0j);
      ("id_elsewhere";"tests/test_b.q";2j);
      ("id_gone_from_a";"tests/test_a.q";0j);
      ("id_file_deleted";"tests/test_deleted.q";0j);
      ("id_no_file";"";0j);
      ("id_no_file_old";"";.tst.RERUN_UNPLACED_RUNS));
  };

  should["carry what the run cannot speak for, and count the runs"]{
    kept:.tst.rerunCarriedFailures[earlier;enlist "id_ran";1b];
    (kept[;0]) musteq ("id_elsewhere";"id_no_file");
    (kept[;1]) musteq ("tests/test_b.q";"");
    (kept[;2]) musteq 3 1j;
  };

  should["keep a test of a file it ran when it did not run the whole file"]{
    kept:.tst.rerunCarriedFailures[earlier;enlist "id_ran";0b];
    ("id_gone_from_a" in kept[;0]) musteq 1b;
  };

  should["drop a failure whose file is gone, also on a run that selected tests"]{
    / -last-failed, -only and tags make a run incomplete. It kept the entry of
    / a deleted file, and every later -last-failed run announced a failure it
    / could not find.
    `.tst.app.executionState mock `completed;
    `.tst.app.executionIncompleteReason mock "";
    `.tst.app.isolateChild mock 0b;
    `.tst.app.discoveryUnreadable mock 0#enlist "";
    kept:.tst.rerunCarriedFailures[earlier;enlist "id_ran";0b];
    (kept[;0]) mustmatch ("id_elsewhere";"id_gone_from_a";"id_no_file";"id_no_file_old");
    / It says nothing else about them: the counts stay.
    (kept[;2]) mustmatch (2j;0j;0j;.tst.RERUN_UNPLACED_RUNS);
    (.tst.rerunCarriedFiles[(("tests/test_deleted.q";1j);("tests/test_b.q";1j));();0b])[;0] mustmatch enlist "tests/test_b.q";
    / A directory discovery could not read makes a file under it look absent.
    `.tst.app.discoveryUnreadable mock enlist .tst.app.baseDir,"/tests/locked";
    ("id_file_deleted" in (.tst.rerunCarriedFailures[earlier;enlist "id_ran";0b])[;0]) musteq 1b;
    / A run that was cut short, and one isolated child, say nothing either.
    `.tst.app.discoveryUnreadable mock 0#enlist "";
    `.tst.app.executionIncompleteReason mock "interrupted";
    ("id_file_deleted" in (.tst.rerunCarriedFailures[earlier;enlist "id_ran";0b])[;0]) musteq 1b;
    `.tst.app.executionIncompleteReason mock "";
    `.tst.app.isolateChild mock 1b;
    ("id_file_deleted" in (.tst.rerunCarriedFailures[earlier;enlist "id_ran";0b])[;0]) musteq 1b;
  };

  should["read the files that failed as a whole, and none from an older state"]{
    doc:`schemaVersion`failedTestIds!(2j;enlist "id_one");
    (.tst.rerunFailedFiles doc) mustmatch ();
    listed:doc,enlist[`failedFiles]!enlist (
        `file`carried!("tests/test_hang.q";2j);enlist[`file]!enlist "tests/test_dead.q";`file`carried!(42;0j));
    (.tst.rerunFailedFiles listed) mustmatch (("tests/test_hang.q";2j);("tests/test_dead.q";0j));
    state:.tst.emptyRerunState `ok;
    (.tst.rerunStateFiles state) mustmatch ();
    state[`failedFiles]:.tst.rerunFailedFiles listed;
    (.tst.rerunStateFiles state) mustmatch ("tests/test_hang.q";"tests/test_dead.q");
    / A state another caller built without the field has no such files.
    (.tst.rerunStateFiles `status`failedTestIds!(`ok;())) mustmatch ();
    (.tst.rerunStateFiles @[state;`status;:;`invalid]) mustmatch ();
  };

  should["take a failed row described by a discovered file as that file's failure"]{
    files:("/proj/tests/test_hang.q";"/proj/tests/test_ok.q");
    `.tst.app.baseDir mock "/proj";
    synthetic:`description`file`status!(`$"/proj/tests/test_hang.q";"";`error);
    (.tst.rerunRowFile[files;synthetic]) mustmatch "tests/test_hang.q";
    / A test's row names its file in `file` and its title in `description`.
    (.tst.rerunRowFile[files;`description`file`status!(`fails;"tests/test_ok.q";`fail)]) mustmatch "";
    (.tst.rerunRowFile[files;`description`file`status!(`NO_TESTS_FOUND;"";`error)]) mustmatch "";
  };

  should["carry a failed file until a run that had it in scope did not see it fail"]{
    `.tst.app.allDiscoveredFiles mock ("tests/test_a.q";"tests/test_hang.q");
    `.tst.app.baseDir mock system "cd";
    `.tst.app.runSpecs mock ();
    `.tst.app.excludeSpecs mock ();
    `.tst.app.tagFilter mock ();
    `.tst.app.excludeTagFilter mock ();
    earlier:(("tests/test_hang.q";0j);("tests/test_elsewhere.q";3j));
    / Failed again: this run's own entry replaces the earlier one.
    (.tst.rerunCarriedFiles[earlier;enlist "tests/test_hang.q";0b]) mustmatch enlist ("tests/test_elsewhere.q";4j);
    / In scope and did not fail: cleared. Out of scope: carried.
    (.tst.rerunCarriedFiles[earlier;();0b]) mustmatch enlist ("tests/test_elsewhere.q";4j);
    / A filtered run gave no verdict on the file.
    `.tst.app.runSpecs mock enlist "one suite";
    (.tst.rerunCarriedFiles[earlier;();0b])[;0] mustmatch ("tests/test_hang.q";"tests/test_elsewhere.q");
    / A complete run drops a file that is gone.
    `.tst.app.runSpecs mock ();
    (.tst.rerunCarriedFiles[earlier;();1b]) mustmatch ();
  };

  should["read a state file from before files were recorded"]{
    doc:`schemaVersion`failedTestIds!(2j;("id_one";"id_two"));
    (.tst.rerunFailedTests[doc;doc`failedTestIds]) musteq (("id_one";"";0j);("id_two";"";0j));
    listed:doc,enlist[`failedTests]!enlist enlist `testId`file`carried!("id_one";"tests/test_a.q";4j);
    (.tst.rerunFailedTests[listed;doc`failedTestIds]) musteq (("id_one";"tests/test_a.q";4j);("id_two";"";0j));
  };

  skipIf[0=count @[system;"command -v timeout 2>/dev/null";{()}];
         "merge failures from concurrent runs sharing a state file #slow"]{
    wd:.tst.app.baseDir;
    make:{[wd;name;other]
      / Both test processes have read the old cache before either can finish.
      (hsym `$wd,"/tests/test_",name,".q") 0:enlist
        ".tst.desc[\"concurrent\"]{ should[\"",name,"\"]{ ",
        "system \"touch ready_",name,"\"; ",
        "system \"timeout 15 sh -c 'while [ ! -e ready_",other," ]; do sleep 0.05; done'\"; ",
        "1 musteq 2 }; };"}[wd;;];
    make["a";"b"];
    make["b";"a"];
    launch:{[name] .utl.shellQuote[.resq.HOME,"/bin/resq"]," test tests/test_",name,
      ".q -state-file state/last-run.json -flake-history state/flake.json -outDir out_",name,
      " -strict -quiet > run_",name,".log 2>&1 < /dev/null"};
    cmd:"cd ",.utl.shellQuote[wd]," && { ",launch["a"]," & a=$!; ",launch["b"],
      " & b=$!; wait $a; echo $?; wait $b; echo $?; }";
    codes:system "sh -c ",.utl.shellQuote cmd;
    codes musteq (enlist "1";enlist "1");
    state:.j.k raze read0 hsym `$wd,"/state/last-run.json";
    (asc {x`file} each state`failedTests) musteq ("tests/test_a.q";"tests/test_b.q");
    rerun:.tst.reruntest.runIn[wd;"tests -last-failed -strict"];
    (rerun 0) musteq 1;
    (rerun 1) musteq (enlist "a";enlist "b");
  };

  skipIf[0=count @[system;"command -v timeout 2>/dev/null";{()}];
         "retain uncollected failures and flake evidence in normal and isolated runs #slow"]{
    wd:.tst.app.baseDir;
    file:hsym `$wd,"/tests/test_a.q";
    a:enlist ".tst.desc[\"alpha\"]{ should[\"failed A\"]{ 1 musteq 2 }; };";
    (hsym `$wd,"/tests/test_b.q") 0:enlist ".tst.desc[\"beta\"]{ should[\"failed B\"]{ 1 musteq 2 }; };";
    run:.tst.reruntest.runIn wd;
    file 0:a;
    (first run "tests") musteq 1;
    verify:{[wd;run;file;a;mode]
      file 0:enlist "'`broken";
      (first run "tests -strict",mode) musteq 4;
      report:.j.k raze read0 hsym `$wd,"/report/test-results.json";
      report[`run;`completion;`reason] musteq "loadError";
      flake:.j.k raze read0 hsym `$wd,"/state/flake.json";
      unseen:first flake[`tests] where {x[`file]~"tests/test_a.q"} each flake`tests;
      unseen[`unseenCompleteRuns] musteq 0f;
      file 0:a;
      rerun:run "tests -strict -last-failed",mode;
      (rerun 0) musteq 1;
      (rerun 1) musteq ("failed A";"failed B");
    }[wd;run;file;a;];
    verify "";
    verify " -isolate";
  };

  skipIf[0=count @[system;"command -v timeout 2>/dev/null";{()}];
         "still select the failing test after a run of another file #slow"]{
    wd:.tst.reruntest.base,"/scope_e2e";
    .utl.ensureDir wd,"/tests";
    (hsym `$wd,"/tests/test_red.q") 0: enlist ".tst.desc[\"red\"]{ should[\"still fails\"]{ 1 musteq 2 }; };";
    (hsym `$wd,"/tests/test_green.q") 0: enlist ".tst.desc[\"green\"]{ should[\"passes\"]{ 1 musteq 1 }; };";
    run:.tst.reruntest.runIn wd;
    (first run "tests") musteq 1;
    / a run of the other file, as watch mode does after an edit
    (first run "tests/test_green.q") musteq 0;
    again:run "tests -last-failed";
    (again 0) musteq 1;
    (again 1) musteq enlist "still fails";
    state:.j.k "\n" sv read0 hsym `$wd,"/state/last-run.json";
    ({.tst.toString x`file} each state`failedTests) musteq enlist "tests/test_red.q";
  };
 };

/ -last-failed ran nothing, said "No tests ran" and exited 1 when the tests
/ that failed last time were all in files outside the selection.
.tst.desc["-last-failed when none of the earlier failures is selected"]{
  before{
    base:.utl.tempRoot[],"/resq_rerun_elsewhere_",string[.z.i],"_",string `long$.z.p;
    .utl.ensureDir base,"/tests";
    .tst.registerCleanup[{[d] @[system;"rm -rf -- ",.utl.shellQuote d;{}]};enlist base];
    `.tst.app.baseDir mock base;
    `.tst.app.rerunState mock `status`diagnostic`failedTestIds`failedTests`runId`updatedAt!(
        `ok;"";enlist "id_red";enlist ("id_red";"tests/test_red.q";0j);"";"");
    `selected mock (base,"/tests/test_red.q";base,"/tests/test_green.q");
  };

  should["decide for isolated children from the files the failures were in"]{
    (.tst.rerunFilesHaveFailure selected) musteq 1b;
    (.tst.rerunFilesHaveFailure 1#selected) musteq 1b;
    (.tst.rerunFilesHaveFailure 1_selected) musteq 0b;
  };

  should["count a failure whose file is not on record as selected"]{
    `.tst.app.rerunState mock @[.tst.app.rerunState;`failedTests;:;enlist ("id_red";"";0j)];
    (.tst.rerunFilesHaveFailure 1_selected) musteq 1b;
  };

  should["leave a run without usable history to the children"]{
    `.tst.app.rerunState mock .tst.emptyRerunState `missing;
    (.tst.rerunFilesHaveFailure 1_selected) musteq 1b;
  };

  skipIf[0=count @[system;"command -v timeout 2>/dev/null";{()}];
         "run the whole selection, in process and isolated #slow"]{
    wd:.utl.tempRoot[],"/resq_rerun_lf_",string[.z.i],"_",string `long$.z.p;
    .utl.ensureDir wd,"/tests";
    .tst.registerCleanup[{[d] @[system;"rm -rf -- ",.utl.shellQuote d;{}]};enlist wd];
    (hsym `$wd,"/tests/test_red.q") 0: enlist ".tst.desc[\"red\"]{ should[\"still fails\"]{ 1 musteq 2 }; };";
    (hsym `$wd,"/tests/test_green.q") 0: enlist ".tst.desc[\"green\"]{ should[\"passes\"]{ 1 musteq 1 }; should[\"passes too\"]{ 2 musteq 2 }; };";
    run:.tst.reruntest.runIn wd;
    (first run "tests") musteq 1;
    note:"resQ: -last-failed: the test that failed last time is not in this selection*";
    inProcess:run "tests/test_green.q -last-failed";
    (inProcess 0) musteq 0;
    (inProcess 1) musteq ("passes";"passes too");
    (any (inProcess 2) like note) musteq 1b;
    isolated:run "tests/test_green.q -last-failed -isolate";
    (isolated 0) musteq 0;
    (isolated 1) musteq ("passes";"passes too");
    (any (isolated 2) like note) musteq 1b;
    / the failure in the other file is still the one -last-failed selects
    again:run "tests -last-failed";
    (again 0) musteq 1;
    (again 1) musteq enlist "still fails";
  };

  skipIf[0=count @[system;"command -v timeout 2>/dev/null";{()}];
         "fall back across isolated files after a failing expectation is renamed #slow"]{
    wd:.tst.reruntest.base,"/renamed";
    .utl.ensureDir wd,"/tests";
    .tst.registerCleanup[{[d] @[system;"rm -rf -- ",.utl.shellQuote d;{}]};enlist wd];
    target:hsym `$wd,"/tests/test_z.q";
    target 0: enlist ".tst.desc[\"red\"]{ should[\"old name\"]{ 1 musteq 2 }; };";
    (hsym `$wd,"/tests/test_other.q") 0: enlist ".tst.desc[\"green\"]{ should[\"sibling\"]{ 1 musteq 1 }; };";
    run:.tst.reruntest.runIn wd;
    (first run "tests") musteq 1;
    matched:run "tests -isolate -last-failed -strict -fail-fast";
    (matched 0) musteq 1;
    (matched 1) musteq enlist "old name";
    target 0: enlist ".tst.desc[\"red\"]{ should[\"new name\"]{ 1 musteq 1 }; };";
    result:run "tests -isolate -last-failed -strict -fail-fast";
    (result 0) musteq 0;
    (result 1) musteq ("sibling";"new name");
    (any (result 2) like "resQ: -last-failed:*running all of it.") musteq 1b;
    report:.j.k "\n" sv read0 hsym `$wd,"/report/test-results.json";
    report[`run;`selection;`applied] musteq 0b;
  };

  skipIf[0=count @[system;"command -v timeout 2>/dev/null";{()}];
         "record and rerun only failing shouldEach cases under -last-failed #slow"]{
    wd:.utl.tempRoot[],"/resq_rerun_case_",string[.z.i],"_",string `long$.z.p;
    .utl.ensureDir wd,"/tests";
    .tst.registerCleanup[{[d] @[system;"rm -rf -- ",.utl.shellQuote d;{}]};enlist wd];
    (hsym `$wd,"/tests/test_cases.q") 0: (
        ".tst.desc[\"cases\"]{";
        "  shouldEach[\"pair\"; ([] a: 1 2 3)]{[a] a musteq 1 };";
        "  should[\"plain pass\"]{ 1 musteq 1 };";
        " };");
    run:.tst.reruntest.runIn wd;
    firstRun:run "tests";
    (firstRun 0) musteq 1;
    lf:run "tests -last-failed";
    (lf 0) musteq 1;
    (lf 1) musteq ("pair [case 2]";"pair [case 3]");
  };
 };

::

.tst.desc["-last-failed after the file of a failure was deleted #slow"]{
  should["forget the failure at the first run that finds its file gone"]{
    dir:first system "mktemp -d ",.utl.shellQuote[.utl.tempRoot[],"/resq-rerun-gone-XXXXXXXX"];
    .tst.registerCleanup[{system "rm -rf -- ",.utl.shellQuote x};enlist dir];
    (hsym `$dir,"/test_a.q") 0: (".tst.desc[\"a\"]{";"  should[\"fails\"]{ 1 musteq 2; };";" };");
    (hsym `$dir,"/test_b.q") 0: (".tst.desc[\"b\"]{";"  should[\"passes\"]{ 1 musteq 1; };";" };");
    run:{[dir;flags]
        cmd:"cd ",.utl.shellQuote[dir]," && ",.utl.shellQuote[.resq.HOME,"/bin/resq"]," test . ",flags,
            " -outDir out -state-file state.json > output 2>&1; echo $?";
        code:"J"$last system "sh -c ",.utl.shellQuote cmd;
        (code;read0 hsym `$dir,"/output";(.j.k raze read0 hsym `$dir,"/state.json")`failedTests)
      }[dir];
    first1:run "";
    (first1 0) musteq 1;
    (count first1 2) musteq 1;
    hdel hsym `$dir,"/test_a.q";
    / The file is gone. The run says once that it ran everything instead.
    second:run "-last-failed";
    (second 0) musteq 0;
    must[any (second 1) like "*-last-failed*";"the first run says why it ran the whole selection"];
    (count second 2) musteq 0;
    third:run "-last-failed";
    (third 0) musteq 0;
    must[not any (third 1) like "*is not in this selection*";"the next one has nothing to say"];
    (count third 2) musteq 0;
    / The same under -isolate, where the parent keeps the state.
    (hsym `$dir,"/test_a.q") 0: (".tst.desc[\"a\"]{";"  should[\"fails\"]{ 1 musteq 2; };";" };");
    (first run "-isolate") musteq 1;
    hdel hsym `$dir,"/test_a.q";
    isolated:run "-isolate -last-failed";
    (isolated 0) musteq 0;
    (count isolated 2) musteq 0;
  };
 };
