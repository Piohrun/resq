/ ============================================================================
/ tests/test_isolate.q - End-to-end process-isolation contracts.
/ .
/ Every nested resQ process runs under an outer timeout with SIGKILL escalation,
/ uses a scenario-local TMPDIR, and writes only below this process's PID-scoped
/ harness root. Tests assert child semantics, parent aggregation, exit codes,
/ scratch cleanup, and fail-closed setup behavior.
/ ============================================================================

\d .tst

.tst.isotest.qExe: {$[
    count found: @[system; "command -v q 2>/dev/null"; {()}];
        first found;
    (getenv[`QHOME]), "/l64/q"
]};
.tst.isotest.timeoutExe: {$[
    count found: @[system; "command -v timeout 2>/dev/null"; {()}];
        first found;
    ""
]};
.tst.isotest.qBinary: (getenv `QHOME), "/l64/q";
.tst.isotest.canQ: 0 < count .tst.isotest.qExe[];
.tst.isotest.canTimeout: 0 < count .tst.isotest.timeoutExe[];
.tst.isotest.base: .utl.tempRoot[], "/resq_isolate_test_", string .z.i;
.tst.isotest.counter: 0;

.tst.isotest.workDir:{[]
    .tst.isotest.counter+: 1;
    .tst.isotest.base, "/run_", string .tst.isotest.counter
 };

.tst.isotest.cleanupBase:{[]
    expected: .utl.tempRoot[], "/resq_isolate_test_", string .z.i;
    if[not .tst.isotest.base ~ expected;
        '"refusing unsafe isolate test cleanup path"];
    if[.utl.pathExists .tst.isotest.base;
        system "rm -rf -- ", .utl.shellQuote .tst.isotest.base];
 };

.tst.isotest.writeFixture:{[wd; name; lines]
    .utl.ensureDir wd;
    p: wd, "/", name;
    (hsym `$p) 0: lines;
    p
 };

.tst.isotest.markerLine:{[path]
    "(hsym `$\"", path, "\") 0: enlist \"executed\";"
 };

.tst.isotest.pidLine:{[path]
    "(hsym `$\"", path, "\") 0: enlist string .z.i;"
 };

/ Run `resq test ... -isolate` in a fresh parent project CWD.
/ noTimeoutPath hides timeout from the nested parent while the harness's outer
/ absolute timeout remains active.
.tst.isotest.runEnv:{[args; noTimeoutPath]
    wd: .tst.isotest.workDir[];
    tmpDir: wd, "/tmp";
    .utl.ensureDir tmpDir;
    qWd: .utl.shellQuote wd;
    qTmp: .utl.shellQuote tmpDir;
    qOut: .utl.shellQuote wd, "/parent_out.txt";
    qHome: .utl.shellQuote .resq.HOME, "/resq.q";
    nestedQ: $[
        noTimeoutPath and .utl.isFile .tst.isotest.qBinary;
            .tst.isotest.qBinary;
        .tst.isotest.qExe[]];
    qExe: .utl.shellQuote nestedQ;
    outerTimeout: .utl.shellQuote .tst.isotest.timeoutExe[];
    / This harness starts q directly, not through bin/resq. Never let a nested
    / probe arm or mark the outer launcher's completion guard.
    envPrefix: "RESQ_RUN_GUARD_DIR='' RESQ_ISOLATE_ROOT='' TMPDIR=", qTmp, " ";
    if[noTimeoutPath; envPrefix: "PATH='/nonexistent' ", envPrefix];
    cmd: "mkdir -p ", qWd, " && cd ", qWd,
         " && ", envPrefix, outerTimeout, " -k 5 45 ", qExe, " ", qHome,
         " -q test ", args, " -isolate < /dev/null > ", qOut, " 2>&1; echo $?";
    / A license-daemon-backed q installation can reject a burst of nested
    / process starts even though the same command succeeds one second later.
    / Retry ONLY that explicit startup diagnostic; all framework/test failures
    / remain single-attempt observations.
    code: -1;
    out: ();
    retryLicense: 1b;
    attempt: 0;
    while[retryLicense and attempt < 3;
        attempt+: 1;
        statusLines: @[system; cmd; {[e] enlist "-1"}];
        code: "J"$last statusLines;
        out: @[read0; hsym `$wd, "/parent_out.txt"; {()}];
        retryLicense: any {0 < count ss[x;"couldn't connect to license daemon"]} each out;
        if[retryLicense and attempt < 3; system "sleep 1"];
    ];
    tmpEntries: @[key; hsym `$tmpDir; {`symbol$()}];
    scratchCount: sum (string tmpEntries) like "resq_isolate.*";
    `code`out`dir`tmpDir`scratchCount!(code; out; wd; tmpDir; scratchCount)
 };

.tst.isotest.run:{[args] .tst.isotest.runEnv[args; 0b]};
.tst.isotest.anyLike:{[lines; pat] any lines like ("*", pat, "*")};
.tst.isotest.frameworkChatter:{[lines]
    patterns:("Loading Test:";"RUN AUDIT";"SUMMARY";"All tests passed";
              "Tests FAILED";"Report written to";"FAILURE DIFF");
    any {[rows;pattern] any rows like ("*",pattern,"*")}[lines;] each patterns
 };
.tst.isotest.fileExists:{[path] .utl.pathExists path};
.tst.isotest.childAlive:{[pidText]
    if[0 = count pidText; :0b];
    out: @[system; "kill -0 ", pidText, " 2>/dev/null; echo $?"; {[e] enlist "1"}];
    0 = "J"$last out
 };

\d .

.tst.isotest.fxPass1: enlist ".tst.desc[\"iso pass one\"]{ should[\"a\"]{ musteq[1+1; 2] }; should[\"b\"]{ must[1b; \"t\"] }; };";
.tst.isotest.fxPass2: enlist ".tst.desc[\"iso pass two\"]{ should[\"c\"]{ musteq[2*2; 4] }; };";
.tst.isotest.fxFail: enlist ".tst.desc[\"iso fail\"]{ should[\"bad\"]{ musteq[1; 2] }; };";
.tst.isotest.fxDiagnostic: enlist ".tst.desc[\"iso diagnostics\"]{ should[\"noisy mismatch\"]{ -1 \"RESQ_CHILD_DIAGNOSTIC\"; (`a`b!1 2) musteq (`a`b!1 3) }; };";
.tst.isotest.fxExit: enlist ".tst.desc[\"iso exiter\"]{ should[\"quits\"]{ exit 0 }; };";
.tst.isotest.fxExit137: enlist "exit 137;";
.tst.isotest.fxReportThenExit: (".resq.childReport:.resq.report;";
    ".resq.report:{[results] .resq.childReport results; exit 9};";
    ".tst.desc[\"iso contradictory exit\"]{ should[\"passes before process exit\"]{ must[1b; \"yes\"] }; };");
.tst.isotest.fxLoad: ("undefinedTopLevelName[42];"; ".tst.desc[\"iso never\"]{ should[\"x\"]{ must[1b; \"t\"] }; };");
.tst.isotest.fxSkip: (".tst.desc[\"iso skipped\"]{"; " skip[\"not run\"]{ must[0b; \"never\"] };"; "};");

.tst.desc["Isolate: child argv uses effective parent options"]{
  before{
    `.tst.app.runSpecs        mock ("configured*"; "other*");
    `.tst.app.excludeSpecs    mock enlist "excluded*";
    `.tst.app.tagFilter       mock (`fast; `$"#fast");
    `.tst.app.excludeTagFilter mock (`slow; `$"#slow");
    `.tst.app.failFast        mock 1b;
    `.tst.app.qspecCompat     mock 1b;
    `.tst.app.expectationLineAnnotations mock 0b;
  };

  should["serialize config-derived filters and compatibility flags"]{
    argv: .tst.isolate.childArgv["test_a.q"; "/tmp/isolate"];
    must[(argv 1) like "*/resq.q"; "the child script must be q's first positional argument"];
    musteq[argv 2;"-q"];
    (argv 1 + argv ? "-only") musteq "configured*,other*";
    (argv 1 + argv ? "-exclude") musteq "excluded*";
    (argv 1 + argv ? "-tag") musteq "fast,#fast";
    (argv 1 + argv ? "-exclude-tag") musteq "slow,#slow";
    must["-fail-fast" in argv; "failFast must reach the child"];
    must["-qspec-compat" in argv; "qspec compatibility must reach the child"];
    must[not "-qspec-discovery" in argv; "root loading is off unless the parent used it"];
    must[not "-args" in argv; "no application arguments were given"];
    must["-no-line-annotations" in argv; "the annotation kill switch must reach the child"];
    (argv 1 + argv ? "-flake-history") musteq "/tmp/isolate/flake-history.json";
    (argv 1 + argv ? "-flake-proposal-file") musteq "/tmp/isolate/quarantine-proposals.json";
    (argv 1 + argv ? "-state-file") musteq "/tmp/isolate/last-run.json";
    must[not (.tst.rerunStatePath[])~(argv 1+argv?"-state-file");
         "isolation children use private state"];
    must["-quarantine-file" in argv; "the reviewed quarantine manifest must reach the child"];
    (argv 1 + argv ? "-report-profile") musteq "full";
  };

  should["copy immutable parent selection into private child state"]{
    wd:.utl.tempRoot[],"/resq_isolate_state_",string[.z.i],"_",string `long$.z.p;
    .utl.ensureDir wd;
    `.tst.app.rerunState mock `status`failedTestIds`runId`updatedAt!(
        `ok;("test_a";"test_b");"run_parent";"2026-08-14T00:00:00Z");
    must[.tst.isolate.preparePrivateRerunState wd;"private state must be writable"];
    doc:.j.k "\n" sv read0 hsym `$.tst.isolate.privateRerunPath wd;
    doc[`failedTestIds] musteq ("test_a";"test_b");
    doc[`runId] musteq "run_parent";
    system "rm -rf -- ",.utl.shellQuote wd;
  };
 };

.tst.desc["Isolate: child inherits namespace mode and application arguments"]{
  should["forward root loading and place application arguments last"]{
    `.tst.app.qspecDiscovery mock 1b;
    `.tst.app.rootLoad mock 1b;
    `.resq.appArgs mock ("-env"; "prod");
    argv: .tst.isolate.childArgv["test_a.q"; "/tmp/isolate"];
    must["-qspec-discovery" in argv; "qspec root loading must reach the child"];
    must["-root-load" in argv; "-root-load must reach the child"];
    ((-3) # argv) mustmatch ("-args"; "-env"; "prod");
  };
 };

.tst.desc["Isolate: progress log of a child that left no report"]{
  after{.tst.isotest.cleanupBase[]};

  should["name the running test and count what had finished"]{
    wd: .tst.isotest.workDir[];
    .tst.isotest.writeFixture[wd; "progress.txt";
        ("S\t\tpricing\tfirst"; "F\tpass\tpricing\tfirst";
         "S\t\tpricing\tsecond"; "F\tfail\tpricing\tsecond";
         "S\t\trisk\thangs here")];
    summary: .tst.isolate.progressSummary[wd; 0];
    must[10h = type summary; "the summary must be one string"];
    must[summary like "while running 'risk :: hangs here'; 2 tests had finished (1 passed, 1 not passed); their results were lost*";
         "got: ", summary];
    must[(.tst.isolate.progressSummary[wd; 2]) like "*; their results are kept"; "all recovered"];
    must[(.tst.isolate.progressSummary[wd; 1]) like "*; the results of the last 1 were lost*"; "partly recovered"];
  };

  should["say so when the process died between tests or before any finished"]{
    wd: .tst.isotest.workDir[];
    .tst.isotest.writeFixture[wd; "progress.txt"; ("S\t\ta\tone"; "F\tpass\ta\tone")];
    must[(.tst.isolate.progressSummary[wd; 0]) like "between tests; 1 test had finished*"; "between tests"];
    .tst.isotest.writeFixture[wd; "progress.txt"; enlist "S\t\ta\tone"];
    (.tst.isolate.progressSummary[wd; 0]) musteq "while running 'a :: one'; no test had finished";
  };

  should["stay silent without a log and leave the message unchanged"]{
    wd: .tst.isotest.workDir[];
    (.tst.isolate.progressSummary[wd; 0]) musteq "";
    .tst.isolate.withProgress[wd; 0; "killed"] musteq "killed";
    (count .tst.isolate.checkpointRows wd) musteq 0;
    .tst.isotest.writeFixture[wd; "partial-results.json"; enlist "{\"tests\": [truncated"];
    (count .tst.isolate.checkpointRows wd) musteq 0;
  };

  should["write nothing outside an isolated child when no launcher started the run"]{
    `.tst.app.isolateChild mock 0b;
    `.resq.runningMarker mock `;
    .tst.noteTestProgress["S"; ""; enlist[`desc]!enlist "x"] mustmatch ();
  };

  should["note each test for the launcher in a run in process"]{
    wd: .resq.util.ensureDir .tst.isotest.workDir[];
    `.tst.app.isolateChild mock 0b;
    `.resq.runningMarker mock hsym `$wd, "/running";
    `.tst.currentContext mock `file`suite`test!("tests/test_x.q"; "the suite"; "");
    .tst.noteTestProgress["S"; ""; enlist[`desc]!enlist "first test"];
    .tst.noteTestProgress["F"; `pass; enlist[`desc]!enlist "first test"];
    noted: "\t" vs/: read0 hsym `$wd, "/running";
    (count noted) musteq 2;
    (noted 0) musteq (enlist "S"; ""; "the suite"; "first test"; "tests/test_x.q");
    ((noted 1) 0 1) musteq (enlist "F"; "pass");
  };
 };

.tst.desc["Isolate: schema-v2 child telemetry"]{
  should["survive child JSON decoding into the parent result table"]{
    history:enlist `attempt`status`duration`durationSeconds`message`failures`assertsRun!(
      1j;"pass";"0D00:00:00.001";0.001;"";();1j);
    core:`suite`description`status`message`time`failures`assertsRun`file`line`namespace`tags`output!(
      "suite";"test";"pass";"";"0D00:00:00.001";();1j;"tests/test_x.q";7j;".sandbox";enlist "fast";"");
    telemetry:`testId`caseId`kind`attempts`retried`flaky`attemptHistory`parameterCases`property`diagnostics`snapshots`benchmark!(
      "test_fixed";"";"test";1j;0b;0b;history;();()!();();();()!());
    child:core,telemetry;
    rows:.tst.isolate.rowsFromJson enlist child;
    first[rows`testId] musteq "test_fixed";
    first[rows`attempts] musteq 1i;
    count[first rows`attemptHistory] musteq 1;
    first[rows`kind] musteq `test;
  };
 };

.tst.desc["Isolate: dead-child diagnostics"]{
  after{.tst.isotest.cleanupBase[]};

  should["bounds captured output while retaining its head and tail"]{
    wd: .tst.isotest.workDir[];
    .tst.isotest.writeFixture[wd; "out.txt";
        enlist "HEAD-",(500 # "x"),"-TAIL"];
    `.tst.output.reportLimit mock 120;
    captured: .tst.isolate.readCaptured wd;
    must[(count captured) <= 120; "captured output must obey reportLimit"];
    must[0 < count ss[captured;"HEAD-"]; "the diagnostic head must survive"];
    must[0 < count ss[captured;"-TAIL"]; "the diagnostic tail must survive"];
    must[0 < count ss[captured;"captured child output truncated"];
         "truncation must be explicit"];
  };

  should["identifies a captured wsfull instead of guessing exit"]{
    msg: .tst.isolate.noReportMessage[1;"'wsfull\n  [0]  huge allocation"];
    must[0 < count ss[msg;"q runtime/startup failure (wsfull)"];
         "captured fatal evidence must classify the dead child"];
    must[0 = count ss[msg;"did a test call exit?"];
         "a known fatal error must not be mislabeled as exit"];
    must[0 < count ss[msg;"huge allocation"];
         "the captured tail must remain attached"];
  };

  should["keeps the exit hint when the captured tail has no fatal evidence"]{
    msg: .tst.isolate.noReportMessage[7;"last user log line"];
    must[0 < count ss[msg;"process exited (code 7)"];
         "the actual exit code must be retained"];
    must[0 < count ss[msg;"did a test call exit?"];
         "unknown dead children should retain the actionable exit hint"];
  };

  should["names a license-daemon startup rejection explicitly"]{
    msg: .tst.isolate.noReportMessage[1;
        "'2026.08.03T10:17:33 couldn't connect to license daemon -- exiting"];
    must[0 < count ss[msg;"licence allocation was unavailable"];
         "runtime startup failures must name the exhausted allocation"];
    must[0 < count ss[msg;"reduce -isolateWorkers"];
         "the diagnostic must identify the operator-controlled remedy"];
    must[0 < count ss[msg;"couldn't connect to license daemon"];
         "the actionable license diagnostic must survive"];
  };

  should["retries only the explicit license startup failure"]{
    licenseRow: enlist .tst.isolate.errorRow[`ISOLATED_FILE_DIED;"test_a.q";
        "couldn't connect to license daemon -- exiting"];
    ordinaryRow: enlist .tst.isolate.errorRow[`ISOLATED_FILE_DIED;"test_b.q";
        "process exited without producing results"];
    .tst.isolate.retryableStartupFailure[licenseRow] musteq 1b;
    .tst.isolate.retryableStartupFailure[ordinaryRow] musteq 0b;
  };

  should["classifies license startup separately from a malformed child report"]{
    wd:.tst.isotest.workDir[];
    .tst.isotest.writeFixture[wd;"out.txt";
        enlist "couldn't connect to license daemon -- exiting"];
    rows:.tst.isolate.interpretFile[wd;"test_a.q";30;1;1;1];
    musteq[first {first x`suite} each rows;`ISOLATED_Q_STARTUP_ERROR];
    must[0 < count ss[first {first x`message} each rows;"reduce -isolateWorkers"];
         "classified startup failures must retain the capacity remedy"];
  };
 };

.tst.desc["Isolate: core process safety #slow"]{
  after{.tst.isotest.cleanupBase[]};

  skipIf[(not .tst.isotest.canQ) or not .tst.isotest.canTimeout; "two passing files aggregate"]{
    wd: .tst.isotest.workDir[];
    fa: .tst.isotest.writeFixture[wd; "test_a.q"; .tst.isotest.fxPass1];
    fb: .tst.isotest.writeFixture[wd; "test_b.q"; .tst.isotest.fxPass2];
    r: .tst.isotest.run[.utl.shellQuote[fa], " ", .utl.shellQuote[fb], " -quiet"];
    musteq[r`code; 0];
    must[.tst.isotest.anyLike[r`out; "3 total (3 passed"]; "must aggregate all passing tests"];
    must[0 = r`scratchCount; "private scratch must be removed"];
  };

  skipIf[(not .tst.isotest.canQ) or not .tst.isotest.canTimeout; "passing and failing files aggregate"]{
    wd: .tst.isotest.workDir[];
    fa: .tst.isotest.writeFixture[wd; "test_a.q"; .tst.isotest.fxPass1];
    ff: .tst.isotest.writeFixture[wd; "test_f.q"; .tst.isotest.fxFail];
    r: .tst.isotest.run[.utl.shellQuote[fa], " ", .utl.shellQuote[ff], " -quiet"];
    musteq[r`code; 1];
    must[.tst.isotest.anyLike[r`out; "Got 1 — expected 2"]; "failure must surface"];
    must[not .tst.isotest.anyLike[r`out; "ISOLATED_PROCESS_EXIT"]; "normal failure exit must preserve reported failure rows"];
    must[0 = r`scratchCount; "private scratch must be removed"];
  };

  skipIf[(not .tst.isotest.canQ) or not .tst.isotest.canTimeout;
         "failing child output and the full diff reach every parent reporter"]{
    wd: .tst.isotest.workDir[];
    ff: .tst.isotest.writeFixture[wd; "test_diagnostic.q"; .tst.isotest.fxDiagnostic];
    reportDir: wd, "/reports";
    r: .tst.isotest.run[.utl.shellQuote[ff], " -junit -json -outDir ",
        .utl.shellQuote[reportDir], " -quiet"];
    rawJson: @[read0; hsym `$reportDir, "/test-results.json"; {()}];
    report: $[count rawJson; .j.k raze rawJson; ()!()];
    xml: "\n" sv @[read0; hsym `$reportDir, "/test-results.junit.xml"; {()}];

    musteq[1; r`code];
    must[.tst.isotest.anyLike[r`out; "RESQ_CHILD_DIAGNOSTIC"];
         "the parent console must retain child stderr"];
    must[.tst.isotest.anyLike[r`out; "FAILURE DIFF"] and
         .tst.isotest.anyLike[r`out; "b: Value mismatch"];
         "the parent console must retain the child's full structural diff"];
    must[0 < count report; "the parent JSON report must exist"];
    captured: .tst.toString first report[`tests]`output;
    must[0 < count ss[captured;"RESQ_CHILD_DIAGNOSTIC"];
         "JSON output must retain child stderr"];
    must[(0 < count ss[captured;"FAILURE DIFF"]) and
         0 < count ss[captured;"b: Value mismatch"];
         "JSON output must retain the full diff"];
    must[0 < count ss[xml;"<system-out>"];
         "JUnit must publish captured child output as system-out"];
    must[0 < count ss[xml;"RESQ_CHILD_DIAGNOSTIC"];
         "JUnit system-out must contain child stderr"];
    / ... and NOTHING of the child's own report. Forwarding the whole transcript
    / repeated a SUMMARY box per failing file and advertised the child's private
    / mktemp scratch, which also made two runs of the same suite differ.
    must[not .tst.isotest.anyLike[r`out; "resq_isolate."];
         "the child's private scratch path must not reach the parent console"];
    must[1 = sum r[`out] like "SUMMARY";
         "exactly one SUMMARY block (the parent's) must be printed"];
    must[0 = count ss[captured;"JSON Report written to"];
         "captured output must not carry the child's reporter lines"];
    must[0 = count ss[captured;"resq_isolate."];
         "captured output must not carry the child's scratch path"];
    must[0 = count ss[captured;.tst.isolatedReportSentinel];
         "the report sentinel itself must be cut, not forwarded"];
    must[0 = r`scratchCount; "private scratch must be removed"];
  };

  skipIf[(not .tst.isotest.canQ) or not .tst.isotest.canTimeout;
         "a failing isolated suite produces byte-identical output across runs"]{
    wd: .tst.isotest.workDir[];
    ff: .tst.isotest.writeFixture[wd; "test_diagnostic.q"; .tst.isotest.fxDiagnostic];
    args: .utl.shellQuote[ff], " -quiet";
    first_: .tst.isotest.run[args];
    second: .tst.isotest.run[args];
    musteq[first_`code; second`code];
    / Apart from the summary's Duration line (docs/PARALLEL.md: durations vary
    / between runs), the transcripts must match exactly. They did not while
    / the child's mktemp scratch name leaked.
    stable: {x where not x like "Duration:*"};
    musteq[stable first_`out; stable second`out];
  };

  skipIf[(not .tst.isotest.canQ) or not .tst.isotest.canTimeout; "exit-zero child cannot fake green"]{
    wd: .tst.isotest.workDir[];
    fe: .tst.isotest.writeFixture[wd; "test_e.q"; .tst.isotest.fxExit];
    fb: .tst.isotest.writeFixture[wd; "test_b.q"; .tst.isotest.fxPass2];
    r: .tst.isotest.run[.utl.shellQuote[fe], " ", .utl.shellQuote[fb], " -quiet"];
    musteq[r`code; 1];
    must[.tst.isotest.anyLike[r`out; "without producing results"]; "exit-zero must be a failure"];
    must[.tst.isotest.anyLike[r`out; "while running '"]; "the exit must name the test that was running"];
    must[.tst.isotest.anyLike[r`out; "[2/2]"]; "later file must still execute"];
    must[0 = r`scratchCount; "private scratch must be removed"];
  };

  skipIf[(not .tst.isotest.canQ) or not .tst.isotest.canTimeout; "background processes a file leaves behind are terminated and reported"]{
    {[workers]
      wd: .tst.isotest.workDir[];
      pidFile: wd, "/leftover.pid";
      lines: (".tst.desc[\"iso leftover\"]{";
          "  should[\"starts a background process\"]{";
          "    system \"sleep 600 >/dev/null 2>&1 & echo $! > ", pidFile, "; true\";";
          "    1 musteq 1 };";
          "  };");
      f: .tst.isotest.writeFixture[wd; "test_leftover.q"; lines];
      fb: .tst.isotest.writeFixture[wd; "test_b.q"; .tst.isotest.fxPass2];
      r: .tst.isotest.run[.utl.shellQuote[f], " ", .utl.shellQuote[fb], " -isolateWorkers ", string workers];
      pidLines: @[read0; hsym `$pidFile; {()}];
      musteq[r`code; 0];
      must[0 < count pidLines; "the fixture must have started its process"];
      must[.tst.isotest.anyLike[r`out; "left background processes running (sleep 600)"]; "the leftover must be reported by name"];
      must[not .tst.isotest.childAlive $[count pidLines; first pidLines; ""]; "the leftover process must be gone"];
    } each 1 2;
  };

  skipIf[(not .tst.isotest.canQ) or not .tst.isotest.canTimeout; "tests finished before a child died keep their results"]{
    wd: .tst.isotest.workDir[];
    lines: (".tst.desc[\"iso partial\"]{";
        "  should[\"finishes first\"]{ 1 musteq 1 };";
        "  should[\"fails second\"]{ 1 musteq 2 };";
        "  should[\"then exits\"]{ exit 0 };";
        "  };");
    f: .tst.isotest.writeFixture[wd; "test_partial.q"; lines];
    r: .tst.isotest.run[.utl.shellQuote[f], ""];
    musteq[r`code; 1];
    must[.tst.isotest.anyLike[r`out; "while running 'iso partial :: then exits'"]; "the exiting test must be named"];
    must[.tst.isotest.anyLike[r`out; "their results are kept"]; "finished results must be reported as kept"];
    must[.tst.isotest.anyLike[r`out; "(1 passed, 1 failed, 1 error, 0 skipped)"];
         "the finished pass and failure must be counted beside the process error:\n", "\n" sv r`out];
    must[0 = r`scratchCount; "private scratch must be removed"];
  };

  skipIf[(not .tst.isotest.canQ) or not .tst.isotest.canTimeout; "passing report plus nonzero process exit cannot fake green"]{
    wd: .tst.isotest.workDir[];
    f: .tst.isotest.writeFixture[wd; "test_report_exit.q"; .tst.isotest.fxReportThenExit];
    r: .tst.isotest.run[.utl.shellQuote[f], " -quiet"];
    musteq[r`code; 1];
    must[.tst.isotest.anyLike[r`out; "ISOLATED_PROCESS_EXIT"]; "process/report inconsistency must be reported"];
    must[.tst.isotest.anyLike[r`out; "unexpected code 9"]; "unexpected child exit must be explicit"];
    must[0 = r`scratchCount; "private scratch must be removed"];
  };

  skipIf[(not .tst.isotest.canQ) or not .tst.isotest.canTimeout; "hung child is reaped and scratch removed"]{
    wd: .tst.isotest.workDir[];
    pidFile: wd, "/child.pid";
    hangLines: (.tst.isotest.pidLine[pidFile]; ".tst.desc[\"iso hang\"]{ should[\"loops\"]{ while[1b;()] }; };");
    fh: .tst.isotest.writeFixture[wd; "test_h.q"; hangLines];
    fb: .tst.isotest.writeFixture[wd; "test_b.q"; .tst.isotest.fxPass2];
    r: .tst.isotest.run[.utl.shellQuote[fh], " ", .utl.shellQuote[fb], " -isolateTimeout 2 -quiet"];
    pidLines: @[read0; hsym `$pidFile; {()}];
    musteq[r`code; 1];
    must[.tst.isotest.anyLike[r`out; "TIMEOUT"]; "timeout must be reported"];
    must[.tst.isotest.anyLike[r`out; "while running 'iso hang :: loops'"];
         "the timeout must name the test that was running"];
    must[not .tst.isotest.childAlive $[count pidLines; first pidLines; ""]; "timed-out q child must be gone"];
    must[0 = r`scratchCount; "private scratch must be removed"];
  };

  skipIf[(not .tst.isotest.canQ) or not .tst.isotest.canTimeout; "exit 137 is not timeout"]{
    wd: .tst.isotest.workDir[];
    fk: .tst.isotest.writeFixture[wd; "test_killed.q"; .tst.isotest.fxExit137];
    r: .tst.isotest.run[.utl.shellQuote[fk], " -isolateTimeout 20 -quiet"];
    musteq[r`code; 1];
    must[not .tst.isotest.anyLike[r`out; "TIMEOUT"]; "natural 137 must not be called a timeout"];
    must[.tst.isotest.anyLike[r`out; "ISOLATED_PROCESS_KILLED"];
         "natural 137 must have distinct result telemetry"];
    must[.tst.isotest.anyLike[r`out; "possible OOM or external kill"];
         "natural 137 must explain likely causes"];
    must[0 = r`scratchCount; "private scratch must be removed"];
  };

  skipIf[(not .tst.isotest.canQ) or not .tst.isotest.canTimeout; "child load error keeps exit 4"]{
    wd: .tst.isotest.workDir[];
    fp: .tst.isotest.writeFixture[wd; "test_p.q"; .tst.isotest.fxPass1];
    fl: .tst.isotest.writeFixture[wd; "test_l.q"; .tst.isotest.fxLoad];
    r: .tst.isotest.run[.utl.shellQuote[fp], " ", .utl.shellQuote[fl], " -quiet"];
    musteq[r`code; 4];
    must[.tst.isotest.anyLike[r`out; "FILE_LOAD_ERROR"]; "load error row must be reported"];
    must[0 = r`scratchCount; "private scratch must be removed"];
  };
 };

.tst.desc["Isolate: child option propagation #slow"]{
  after{.tst.isotest.cleanupBase[]};

  skipIf[(not .tst.isotest.canQ) or not .tst.isotest.canTimeout; "-only may filter an entire child file"]{
    wd: .tst.isotest.workDir[];
    fd: .tst.isotest.writeFixture[wd; "test_drop.q"; enlist ".tst.desc[\"drop suite\"]{ should[\"drop\"]{ must[1b; \"yes\"] }; };"];
    fk: .tst.isotest.writeFixture[wd; "test_keep.q"; enlist ".tst.desc[\"keep suite\"]{ should[\"keep\"]{ must[1b; \"yes\"] }; };"];
    r: .tst.isotest.run[.utl.shellQuote[fd], " ", .utl.shellQuote[fk], " -only 'keep*' -quiet"];
    musteq[r`code; 0];
    must[.tst.isotest.anyLike[r`out; "1 total (1 passed"]; "the selected file must determine the global verdict"];
    must[not .tst.isotest.anyLike[r`out; "ISOLATED_PROCESS_EXIT"]; "a filtered-empty child is not a process failure"];
    must[0 = r`scratchCount; "private scratch must be removed"];
  };

  skipIf[(not .tst.isotest.canQ) or not .tst.isotest.canTimeout; "-only reaches child"]{
    wd: .tst.isotest.workDir[];
    marker: wd, "/excluded.marker";
    lines: (".tst.desc[\"selected suite\"]{ should[\"runs\"]{ must[1b; \"yes\"] }; };";
            ".tst.desc[\"excluded suite\"]{ should[\"no\"]{ ",.tst.isotest.markerLine[marker]," must[1b; \"yes\"] }; };");
    f: .tst.isotest.writeFixture[wd; "test_filter.q"; lines];
    r: .tst.isotest.run[.utl.shellQuote[f], " -only 'selected*' -quiet"];
    musteq[r`code; 0];
    must[.tst.isotest.anyLike[r`out; "1 total"]; "only one selected expectation must run"];
    must[not .tst.isotest.fileExists marker; "excluded expectation must not execute"];
  };

  skipIf[(not .tst.isotest.canQ) or not .tst.isotest.canTimeout; "-tag reaches child"]{
    wd: .tst.isotest.workDir[];
    marker: wd, "/slow.marker";
    lines: (".tst.desc[\"fast suite #fast\"]{ should[\"runs\"]{ must[1b; \"yes\"] }; };";
            ".tst.desc[\"slow suite #slow\"]{ should[\"no\"]{ ",.tst.isotest.markerLine[marker]," must[1b; \"yes\"] }; };");
    f: .tst.isotest.writeFixture[wd; "test_tag.q"; lines];
    r: .tst.isotest.run[.utl.shellQuote[f], " -tag fast -quiet"];
    musteq[r`code; 0];
    must[.tst.isotest.anyLike[r`out; "1 total"]; "tag filter must select one expectation"];
    must[not .tst.isotest.fileExists marker; "excluded tag must not execute"];
  };

  skipIf[(not .tst.isotest.canQ) or not .tst.isotest.canTimeout; "maxTestTime and fuzzLimit reach child"]{
    wd: .tst.isotest.workDir[];
    lines: enlist ".tst.desc[\"child settings\"]{ should[\"forwarded\"]{ .tst.app.maxTestTime musteq 7; .tst.output.fuzzLimit musteq 3; }; };";
    f: .tst.isotest.writeFixture[wd; "test_settings.q"; lines];
    r: .tst.isotest.run[.utl.shellQuote[f], " -maxTestTime 7 -fuzzLimit 3 -quiet"];
    musteq[r`code; 0];
    must[.tst.isotest.anyLike[r`out; "1 total (1 passed"]; "child must observe both numeric overrides"];
  };

  skipIf[(not .tst.isotest.canQ) or not .tst.isotest.canTimeout; "qspec compatibility reaches child"]{
    wd: .tst.isotest.workDir[];
    lines: enlist ".tst.desc[\"qspec child\"]{ should[\"broadcast\"]{ (0 0 0) musteq 0 }; };";
    f: .tst.isotest.writeFixture[wd; "test_qspec.q"; lines];
    r: .tst.isotest.run[.utl.shellQuote[f], " -qspec-compat -quiet"];
    musteq[r`code; 0];
    must[.tst.isotest.anyLike[r`out; "1 total (1 passed"]; "child must use qspec equality semantics"];
  };
 };

.tst.desc["Isolate: global strict semantics #slow"]{
  after{.tst.isotest.cleanupBase[]};

  skipIf[(not .tst.isotest.canQ) or not .tst.isotest.canTimeout; "filtered-empty file plus executed file passes strict"]{
    wd: .tst.isotest.workDir[];
    fd: .tst.isotest.writeFixture[wd; "test_drop.q"; enlist ".tst.desc[\"drop suite\"]{ should[\"drop\"]{ must[1b; \"yes\"] }; };"];
    fk: .tst.isotest.writeFixture[wd; "test_keep.q"; enlist ".tst.desc[\"keep suite\"]{ should[\"keep\"]{ must[1b; \"yes\"] }; };"];
    r: .tst.isotest.run[.utl.shellQuote[fd], " ", .utl.shellQuote[fk], " -only 'keep*' -strict -quiet"];
    musteq[r`code; 0];
    must[.tst.isotest.anyLike[r`out; "1 total (1 passed"]; "one global execution must satisfy strict"];
    must[not .tst.isotest.anyLike[r`out; "STRICT_MODE_FAILURE"]; "child strict rows must be discarded"];
  };

  skipIf[(not .tst.isotest.canQ) or not .tst.isotest.canTimeout; "all skipped fails strict exactly once"]{
    wd: .tst.isotest.workDir[];
    fs: .tst.isotest.writeFixture[wd; "test_skip.q"; .tst.isotest.fxSkip];
    r: .tst.isotest.run[.utl.shellQuote[fs], " -strict -quiet"];
    musteq[r`code; 1];
    musteq[sum (r`out) like "*STRICT_MODE_FAILURE*"; 1i];
  };

  skipIf[(not .tst.isotest.canQ) or not .tst.isotest.canTimeout; "missing snapshot still fails strict"]{
    wd: .tst.isotest.workDir[];
    snapName: "iso_missing_", string .z.i;
    line: ".tst.desc[\"strict snapshot\"]{ should[\"missing\"]{ .tst.mustmatchs[`a`b!1 2; \"",snapName,"\"]; }; };";
    fs: .tst.isotest.writeFixture[wd; "test_snapshot.q"; enlist line];
    r: .tst.isotest.run[.utl.shellQuote[fs], " -strict -quiet"];
    musteq[r`code; 1];
    must[.tst.isotest.anyLike[r`out; "Snapshot missing under -strict"]; "strict must reach snapshot backend"];
  };
 };

.tst.desc["Isolate: parent discovery and empty reports #slow"]{
  after{.tst.isotest.cleanupBase[]};

  skipIf[(not .tst.isotest.canQ) or not .tst.isotest.canTimeout; "explicit missing path exits 4"]{
    wd: .tst.isotest.workDir[];
    missing: wd, "/does_not_exist.q";
    r: .tst.isotest.run[.utl.shellQuote missing, " -quiet"];
    musteq[r`code; 4];
    must[.tst.isotest.anyLike[r`out; "FILE_LOAD_ERROR"]; "parent missing path must become a load row"];
  };

  skipIf[(not .tst.isotest.canQ) or not .tst.isotest.canTimeout; "mixed valid and missing paths exits 4"]{
    wd: .tst.isotest.workDir[];
    fp: .tst.isotest.writeFixture[wd; "test_pass.q"; .tst.isotest.fxPass2];
    missing: wd, "/missing.q";
    r: .tst.isotest.run[.utl.shellQuote[fp], " ", .utl.shellQuote[missing], " -quiet"];
    musteq[r`code; 4];
    must[.tst.isotest.anyLike[r`out; "FILE_LOAD_ERROR"]; "mixed discovery must preserve missing path"];
    must[.tst.isotest.anyLike[r`out; "[1/1]"]; "valid discovered file must still run"];
  };

  skipIf[(not .tst.isotest.canQ) or not .tst.isotest.canTimeout; "strict plugin errors fail a passing aggregate and preserve discovery exit codes"]{
    wd:.tst.isotest.workDir[];
    testFile:.tst.isotest.writeFixture[wd;"test_pass.q";.tst.isotest.fxPass1];
    plugin:.tst.isotest.writeFixture[wd;"plugin.q";enlist
        ".resq.registerReporter[`broken;{[model;events]'\"reporter boom\"}];"];
    emptyDir:wd,"/empty";
    .utl.ensureDir emptyDir;
    options:" -quiet -strict-plugins -plugin ",.utl.shellQuote plugin;
    paths:(testFile;emptyDir;wd,"/missing.q");
    runs:.tst.isotest.run each (.utl.shellQuote each paths),\:options;
    (runs`code) musteq 1 3 4;
    must[all .tst.isotest.anyLike[;"reporter boom"] each runs`out;
        "the parent plugin must run even when discovery found no files or failed"];
  };

  skipIf[(not .tst.isotest.canQ) or not .tst.isotest.canTimeout; "valid zero-test JSON is not a dead child"]{
    wd: .tst.isotest.workDir[];
    f: .tst.isotest.writeFixture[wd; "test_empty_filter.q"; enlist ".tst.desc[\"nothing selected\"]{ should[\"x\"]{ must[1b; \"yes\"] }; };"];
    r: .tst.isotest.run[.utl.shellQuote[f], " -only 'no-match*' -quiet"];
    musteq[r`code; 1];
    must[not .tst.isotest.anyLike[r`out; "DIED"]; "valid empty JSON must not be called dead"];
  };

  skipIf[(not .tst.isotest.canQ) or not .tst.isotest.canTimeout; "empty discovery keeps no-tests precedence"]{
    wd: .tst.isotest.workDir[];
    emptyDir: wd, "/empty";
    .utl.ensureDir emptyDir;
    r: .tst.isotest.runEnv[.utl.shellQuote[emptyDir], " -quiet"; 1b];
    musteq[r`code; 3];
    must[not .tst.isotest.anyLike[r`out; "ISOLATION_UNAVAILABLE"]; "no child helper is needed when no files were found"];
  };
 };

.tst.desc["Isolate: unsupported and unavailable modes #slow"]{
  after{.tst.isotest.cleanupBase[]};

  skipIf[(not .tst.isotest.canQ) or not .tst.isotest.canTimeout; "coverage plus isolate fails before tests"]{
    wd: .tst.isotest.workDir[];
    marker: wd, "/coverage.marker";
    f: .tst.isotest.writeFixture[wd; "test_marker.q"; (.tst.isotest.markerLine[marker]; ".tst.desc[\"never\"]{ should[\"x\"]{ must[1b; \"yes\"] }; };")];
    reportDir: wd, "/reports";
    r: .tst.isotest.run[.utl.shellQuote[f], " -cov -junit -outDir ", .utl.shellQuote[reportDir], " -quiet"];
    musteq[r`code; 1];
    must[.tst.isotest.anyLike[r`out; "CLI ERROR"]; "unsupported combination must be explicit"];
    must[not .tst.isotest.fileExists marker; "test file must not load"];
    must[not .tst.isotest.fileExists reportDir, "/test-results.xml"; "parent report must not be created"];
  };

  skipIf[(not .tst.isotest.canQ) or not .tst.isotest.canTimeout; "describe plus isolate fails before tests"]{
    wd: .tst.isotest.workDir[];
    marker: wd, "/describe.marker";
    f: .tst.isotest.writeFixture[wd; "test_marker.q"; (.tst.isotest.markerLine[marker]; ".tst.desc[\"never\"]{ should[\"x\"]{ must[1b; \"yes\"] }; };")];
    reportDir: wd, "/reports";
    r: .tst.isotest.run[.utl.shellQuote[f], " -desc -junit -outDir ", .utl.shellQuote[reportDir], " -quiet"];
    musteq[r`code; 1];
    must[.tst.isotest.anyLike[r`out; "CLI ERROR"]; "unsupported combination must be explicit"];
    must[not .tst.isotest.fileExists marker; "test file must not load"];
    must[not .tst.isotest.fileExists reportDir, "/test-results.xml"; "parent report must not be created"];
  };

  skipIf[(not .tst.isotest.canQ) or not .tst.isotest.canTimeout; "missing timeout fails closed before child launch"]{
    wd: .tst.isotest.workDir[];
    marker: wd, "/timeout.marker";
    f: .tst.isotest.writeFixture[wd; "test_marker.q"; (.tst.isotest.markerLine[marker]; ".tst.desc[\"never\"]{ should[\"x\"]{ must[1b; \"yes\"] }; };")];
    r: .tst.isotest.runEnv[.utl.shellQuote[f], " -quiet"; 1b];
    musteq[r`code; 1];
    must[.tst.isotest.anyLike[r`out; "requires a working timeout"]; "must fail closed clearly"];
    must[not .tst.isotest.fileExists marker; "child must never launch"];
  };
 };

.tst.desc["Isolate: parent reporter #slow"]{
  after{.tst.isotest.cleanupBase[]};

  skipIf[(not .tst.isotest.canQ) or not .tst.isotest.canTimeout; "parent junit merges all cases"]{
    wd: .tst.isotest.workDir[];
    fa: .tst.isotest.writeFixture[wd; "test_a.q"; .tst.isotest.fxPass1];
    fb: .tst.isotest.writeFixture[wd; "test_b.q"; .tst.isotest.fxPass2];
    xmlDir: wd, "/xml";
    r: .tst.isotest.run[.utl.shellQuote[fa], " ", .utl.shellQuote[fb], " -junit -outDir ", .utl.shellQuote[xmlDir], " -quiet"];
    xml: @[read0; hsym `$xmlDir, "/test-results.xml"; {()}];
    musteq[r`code; 0];
    must[0 < count xml; "parent XML must exist"];
    musteq[sum sum each xml like "*<testcase*"; 3i];
  };

  skipIf[(not .tst.isotest.canQ) or not .tst.isotest.canTimeout; "pass-only is silent in isolation mode"]{
    wd: .tst.isotest.workDir[];
    f: .tst.isotest.writeFixture[wd; "test_pass.q"; .tst.isotest.fxPass2];
    r: .tst.isotest.run[.utl.shellQuote[f], " -pass"];
    musteq[r`code; 0];
    .tst.isotest.frameworkChatter[r`out] musteq 0b;
  };
 };

/ ============================================================================
/ -isolateWorkers: running N files at once must not change ANY verdict.
/ .
/ Isolation is the feature people trust when a suite contains something that can
/ kill the run, so parallelism earns its place only if it is observably identical
/ to the sequential path. These tests compare the two directly rather than
/ asserting parallel output in isolation.
/ ============================================================================
.tst.desc["Isolate: parallel workers #slow"]{
  / Without this the last run directories stayed in the temp root after every
  / self-suite run.
  after{.tst.isotest.cleanupBase[]};

  skipIf[(not .tst.isotest.canQ) or not .tst.isotest.canTimeout;
         "parallel run reaches the same verdicts as the sequential run"]{
    / Compare the JSON REPORTS rather than console text: the reports are the
    / contract CI consumes, and they carry the per-test verdicts that must not
    / shift. (Console text also differs legitimately in the banner, which names
    / the worker count.)
    wd: .tst.isotest.workDir[];
    fa: .tst.isotest.writeFixture[wd; "test_a.q"; .tst.isotest.fxPass1];
    fb: .tst.isotest.writeFixture[wd; "test_b.q"; .tst.isotest.fxPass2];
    ff: .tst.isotest.writeFixture[wd; "test_f.q"; .tst.isotest.fxFail];
    files: .utl.shellQuote[fa], " ", .utl.shellQuote[fb], " ", .utl.shellQuote[ff];

    serialDir:   wd, "/rep_serial";
    parallelDir: wd, "/rep_parallel";
    serial: .tst.isotest.run[files, " -json -outDir ",
        .utl.shellQuote[serialDir], " -quiet"];
    parallel: .tst.isotest.run[files, " -json -outDir ",
        .utl.shellQuote[parallelDir], " -isolateWorkers 3 -quiet"];

    musteq[parallel`code; serial`code];

    / NOT named `load`: that is a q keyword and assigning to it fails with 'assign.
    readReport: {[dir]
        raw: @[read0; hsym `$dir, "/test-results.json"; {()}];
        $[count raw; .j.k raze raw; ()!()]};
    sJson: readReport serialDir;
    pJson: readReport parallelDir;
    must[0 < count sJson; "the sequential run must write a JSON report"];

    / Counts must agree exactly...
    musteq[pJson[`summary;`testCount];  sJson[`summary;`testCount]];
    musteq[pJson[`summary;`passCount];  sJson[`summary;`passCount]];
    musteq[pJson[`summary;`failCount];  sJson[`summary;`failCount]];
    musteq[pJson[`summary;`errorCount]; sJson[`summary;`errorCount]];

    / ...and so must each individual verdict, in the same order. Ordering is
    / part of the contract: children start together but are interpreted in file
    / order, so a parallel report is not merely equivalent but identical here.
    key3: {[j] (j[`tests]`suite; j[`tests]`description; j[`tests]`status)};
    musteq[key3 pJson; key3 sJson];
  };

  skipIf[(not .tst.isotest.canQ) or not .tst.isotest.canTimeout;
         "a worker count above the file count is clamped, not an error"]{
    wd: .tst.isotest.workDir[];
    fa: .tst.isotest.writeFixture[wd; "test_a.q"; .tst.isotest.fxPass1];
    r: .tst.isotest.run[.utl.shellQuote[fa], " -isolateWorkers 64 -quiet"];
    musteq[r`code; 0];
  };

  skipIf[(not .tst.isotest.canQ) or not .tst.isotest.canTimeout;
         "each concurrent child still gets its own private scratch"]{
    / Two files that both record their pid. Distinct pids prove the children were
    / genuinely separate processes, and a clean run proves neither clobbered the
    / other's report -- the failure mode a shared scratch would produce.
    wd: .tst.isotest.workDir[];
    pidA: wd, "/pid_a.txt";
    pidB: wd, "/pid_b.txt";
    fa: .tst.isotest.writeFixture[wd; "test_a.q";
        (.tst.isotest.pidLine pidA;
         ".tst.desc[\"pa\"]{ should[\"a\"]{ must[1b; \"t\"] }; };")];
    fb: .tst.isotest.writeFixture[wd; "test_b.q";
        (.tst.isotest.pidLine pidB;
         ".tst.desc[\"pb\"]{ should[\"b\"]{ must[1b; \"t\"] }; };")];
    r: .tst.isotest.run[.utl.shellQuote[fa], " ", .utl.shellQuote[fb],
                        " -isolateWorkers 2 -quiet"];
    musteq[r`code; 0];
    a: @[read0; hsym `$pidA; {()}];
    b: @[read0; hsym `$pidB; {()}];
    must[(0 < count a) and 0 < count b; "both children must have run"];
    must[not (first a) ~ first b; "children must be distinct processes"];
  };

  skipIf[(not .tst.isotest.canQ) or not .tst.isotest.canTimeout;
         "no isolation scratch survives a parallel run"]{
    wd: .tst.isotest.workDir[];
    fa: .tst.isotest.writeFixture[wd; "test_a.q"; .tst.isotest.fxPass1];
    fb: .tst.isotest.writeFixture[wd; "test_b.q"; .tst.isotest.fxPass2];
    r: .tst.isotest.run[.utl.shellQuote[fa], " ", .utl.shellQuote[fb],
                        " -isolateWorkers 2 -quiet"];
    musteq[r`code; 0];
    / runEnv gives the nested parent its own TMPDIR, so any leaked scratch would
    / still be sitting under this scenario's tmp directory.
    leftovers: @[{[p] key hsym `$p}; wd, "/tmp"; {`symbol$()}];
    musteq[0; count leftovers where (string leftovers) like "resq_isolate.*"];
  };
 };

/ A file that matches the test pattern and declares no tests: a helper kept
/ next to the tests, or an empty desc. In process that is a warning, and a
/ failure under -strict. Under -isolate it was a process error.
.tst.desc["Isolate: a test file that declares no tests #slow"]{
  skipIf[(not .tst.isotest.canQ) or not .tst.isotest.canTimeout; "is a warning, as it is in process"]{
    wd: .tst.isotest.workDir[];
    fh: .tst.isotest.writeFixture[wd; "test_helpers.q"; enlist ".isohelper.double:{2*x};"];
    fb: .tst.isotest.writeFixture[wd; "test_b.q"; .tst.isotest.fxPass2];
    r: .tst.isotest.run[.utl.shellQuote[fh], " ", .utl.shellQuote[fb]];
    musteq[r`code; 0];
    must[.tst.isotest.anyLike[r`out; "test_helpers.q ... no tests"]; "the file is shown as having no tests"];
    must[.tst.isotest.anyLike[r`out; "loaded but added no tests"]; "with the same warning as in process"];
    must[not .tst.isotest.anyLike[r`out; "PROCESS ERROR"]; "and not as a process error"];
  };
  skipIf[(not .tst.isotest.canQ) or not .tst.isotest.canTimeout; "fails under -strict with the load-error exit code, as it does in process"]{
    wd: .tst.isotest.workDir[];
    fh: .tst.isotest.writeFixture[wd; "test_helpers.q"; enlist ".isohelper.double:{2*x};"];
    fb: .tst.isotest.writeFixture[wd; "test_b.q"; .tst.isotest.fxPass2];
    r: .tst.isotest.run[.utl.shellQuote[fh], " ", .utl.shellQuote[fb], " -strict"];
    musteq[r`code; 4];
    must[.tst.isotest.anyLike[r`out; "loaded but added no tests"]; "and says why"];
  };
 };

/ A child killed at the hard timeout is a zombie for a moment, and signalling
/ a group whose only member is a zombie succeeds: every such timeout was
/ reported as having left background processes running.
.tst.desc["Isolate: a hard timeout is not a leftover process #slow"]{
  skipIf[(not .tst.isotest.canQ) or not .tst.isotest.canTimeout; "say only TIMEOUT for a child that had to be killed"]{
    wd: .tst.isotest.workDir[];
    fh: .tst.isotest.writeFixture[wd; "test_hard.q"; enlist
        ".tst.desc[\"hard\"]{ should[\"will not stop\"]{ .z.exit:{[c] while[1b; ::]}; while[1b; ::]; }; };"];
    fb: .tst.isotest.writeFixture[wd; "test_b.q"; .tst.isotest.fxPass2];
    r: .tst.isotest.run[.utl.shellQuote[fh], " ", .utl.shellQuote[fb], " -isolateWorkers 2 -isolateTimeout 2"];
    musteq[r`code; 1];
    must[.tst.isotest.anyLike[r`out; "test_hard.q ... TIMEOUT"]; "the file timed out"];
    must[not .tst.isotest.anyLike[r`out; "left background processes"]; "and left nothing behind"];
  };
 };

/ The warning names what was left; it used to say only that something was.
.tst.desc["Isolate: the processes a file left behind"]{
  should["be named in the warning, the first three, shortened"]{
    .tst.isolate.leftoverText[enlist "1"] mustmatch "";
    .tst.isolate.leftoverText[("1"; "sleep 600"; "")] mustmatch " (sleep 600)";
    long: 80#"x";
    .tst.isolate.leftoverText[("1"; "aa"; long; "cc"; "dd"; "ee")] mustmatch " (aa; ", (57#"x"), "...; cc; 2 more)";
  };

  / A watch stopped in its sleep left the sleep running for up to its
  / interval: an isolated run at the end of a test file was then reported
  / for leaving `sleep 0.2` behind.
  should["leave no sleep of the output watch running once it is stopped"]{
    if[0 = count @[system; "ps -o pgid= -p $$ 2>/dev/null"; {[e] ()}]; :must[1b; "no ps that lists process groups"]];
    wd: .resq.util.ensureDir .tst.isotest.workDir[];
    nap: .tst.isolate.outputWatchInterval[];
    count1: {[wd;nap;attempt]
        cmd: "wdog=''; ", .tst.isolate.outputWatch[enlist wd], " sleep 0.05; ", .tst.isolate.outputWatchStop,
            " g=$(ps -o pgid= -p $$ | tr -d ' '); ps -eo pgid=,args= | awk -v g=\"$g\" '$1==g && $2==\"sleep\" && $3==\"", nap, "\"' | wc -l";
        "J"$ trim last system cmd
      }[wd; nap];
    (count1 each til 5) mustmatch 5#0j;
  };

  / A wrapper ended by a signal left its watch looping for ever.
  should["end the output watch when the shell that started it is gone"]{
    wd: .resq.util.ensureDir .tst.isotest.workDir[];
    pidFile: wd, "/wdog.txt";
    system "sh -c ", .utl.shellQuote["wdog=''; ", .tst.isolate.outputWatch[enlist wd],
        " echo $wdog > ", .utl.shellQuote[pidFile], "; exit 0"];
    pid: first read0 hsym `$pidFile;
    {[pid;attempt] if[.tst.isolate.processAlive pid; system "sleep 0.2"]}[pid] each til 15;
    alive: .tst.isolate.processAlive pid;
    if[alive; system "kill ", pid, " 2>/dev/null; true"];
    alive musteq 0b;
  };
 };

/ -isolateWorkers ran fixed groups of N and waited for the slowest file of
/ each. The pool starts the next child the moment one ends.
.tst.desc["Isolate: the worker pool #slow"]{
  should["start the next child as soon as one ends, not when the slowest has"]{
    if[not .tst.isolate.poolAvailable[]; :must[1b; "no fractional sleep on this machine"]];
    base: .resq.util.ensureDir .tst.isotest.workDir[];
    .tst.testState.pool.ended: `long$();
    .tst.testState.pool.next: 0;
    .tst.testState.pool.base: base;
    / the first child is slow; four quick ones follow, on two workers
    .tst.testState.pool.secs: ("3"; "0.3"; "0.3"; "0.3"; "0.3");
    source: {[]
        k: .tst.testState.pool.next;
        if[k >= count .tst.testState.pool.secs; :()];
        .tst.testState.pool.next: k + 1;
        wd: .resq.util.ensureDir .tst.testState.pool.base, "/job", string k;
        (k; wd; "sleep ", (.tst.testState.pool.secs k), " < /dev/null >> ", .utl.shellQuote[wd, "/out.txt"], " 2>&1")
    };
    ended: {[k;wd] .tst.testState.pool.ended,: k;};
    .tst.isolate.pool[2; source; ended] musteq 1b;
    / in groups of two, the third could not have started before the first ended
    .tst.testState.pool.ended musteq 1 2 3 4 0;
    / each child left its exit code and no PID behind
    ({[d;k] first read0 hsym `$d, "/job", string[k], "/rc.txt"}[base] each til 5) musteq 5 # enlist enlist "0";
    (any {[d;k] not () ~ key hsym `$d, "/job", string[k], "/pid.txt"}[base] each til 5) musteq 0b;
  };
  should["retire the PID before publishing the worker exit code"]{
    base: .tst.isotest.workDir[];
    wd: base,"/job";
    sq: .utl.shellQuote;
    / Sample the PID exactly at publication. An observation after pool returns
    / can miss a cleanup race if the wrapper happens to run first.
    realMv: first system "command -v mv";
    shim: .tst.isotest.writeFixture[base;"mv";(
        "#!/bin/sh";
        "for dest do :; done";
        "if [ \"$dest\" = ",sq[wd,"/rc.txt"]," ]; then";
        "  if [ -e ",sq[wd,"/pid.txt"]," ]; then echo present; else echo absent; fi > ",sq[base,"/pid-at-publish"];
        "fi";
        "exec ",sq[realMv]," \"$@\"")];
    .tst.registerCleanup[{[d] system "rm -rf -- ",.utl.shellQuote d};enlist base];
    system "chmod +x ",sq shim;
    cmd: "export PATH=",sq[base],":\"$PATH\"; (exit 17)";
    source: {[wd;cmd;unused]
        if[.utl.pathExists wd; :()];
        .utl.ensureDir wd;
        (0;wd;cmd)
    }[wd;cmd;];
    .tst.isolate.pool[1;source;{[id;dir] ::}] musteq 1b;
    (first read0 hsym `$base,"/pid-at-publish") musteq "absent";
    (first read0 hsym `$wd,"/rc.txt") musteq "17";
  };
  should["take a child as ended when its wrapper has, and not while the wrapper runs"]{
    wd: .resq.util.ensureDir .tst.isotest.workDir[];
    long: .z.p - 0D00:01;
    / just started: wait
    .tst.isolate.childEnded[wd; .z.p] musteq 0b;
    / no wrapper on record after half a minute: it never got going
    .tst.isolate.childEnded[wd; long] musteq 1b;
    .tst.isolate.childEnded[wd; .z.p - 0D00:00:10] musteq 0b;
    / the child is gone but its wrapper, still writing the exit code, is not
    (hsym `$wd, "/pid.txt") 0: ("999999999"; string .z.i);
    .tst.isolate.childEnded[wd; long] musteq 0b;
    / the wrapper is gone too
    (hsym `$wd, "/pid.txt") 0: ("999999999"; "999999998");
    .tst.isolate.childEnded[wd; long] musteq 1b;
    / While the exit code is staged, the retired record still names the
    / wrapper. A dead finalizer, or an orphaned temp file, must be bounded.
    hdel hsym `$wd, "/pid.txt";
    (hsym `$wd, "/rc.tmp") 0: enlist "17";
    .tst.isolate.childEnded[wd; long] musteq 1b;
    (hsym `$wd, "/finishing.pid") 0: ("999999999"; string .z.i);
    .tst.isolate.workerPids[wd] mustmatch ("";string .z.i);
    .tst.isolate.childEnded[wd; long] musteq 0b;
    (hsym `$wd, "/finishing.pid") 0: ("999999999"; "999999998");
    .tst.isolate.childEnded[wd; long] musteq 1b;
    / Published workers have no signal targets; retries clear staging records.
    (hsym `$wd, "/rc.txt") 0: enlist "000";
    .tst.isolate.workerPids[wd] mustmatch ();
    (hsym `$wd, "/pid.txt") 0: ("999999999"; string .z.i);
    .tst.isolate.childEnded[wd; .z.p] musteq 1b;
    .tst.isolate.resetScratch wd;
    .utl.pathExists[wd,"/pid.txt"] musteq 0b;
    .utl.pathExists[wd,"/rc.tmp"] musteq 0b;
    .utl.pathExists[wd,"/finishing.pid"] musteq 0b;
    / a process that is running, and one that is not
    .tst.isolate.processAlive[string .z.i] musteq 1b;
    .tst.isolate.processAlive["999999999"] musteq 0b;
  };
  should["collect files in file order whatever order they end in"]{
    if[(not .tst.isotest.canQ) or not .tst.isotest.canTimeout; :must[1b; "q or timeout unavailable"]];
    wd: .tst.isotest.workDir[];
    slow: enlist ".tst.desc[\"pool slow\"]{ should[\"waits\"]{ system \"sleep 2\"; 1 musteq 1; }; };";
    fa: .tst.isotest.writeFixture[wd; "test_a.q"; slow];
    fb: .tst.isotest.writeFixture[wd; "test_b.q"; .tst.isotest.fxPass2];
    fc: .tst.isotest.writeFixture[wd; "test_c.q"; .tst.isotest.fxFail];
    r: .tst.isotest.run[.utl.shellQuote[wd], " -isolateWorkers 2"];
    musteq[r`code; 1];
    progress: r[`out] where r[`out] like "[[]?/3] *";
    (count progress) musteq 3;
    has: {[line;part] 0 < count ss[line; part]};
    (progress like\: "[[]1/3] *") musteq 100b;
    has[progress 0; "test_a.q ... ok"] musteq 1b;
    has[progress 1; "test_b.q ... ok"] musteq 1b;
    has[progress 2; "test_c.q ... FAILED"] musteq 1b;
  };
 };

/ A child's output went to a scratch file with no limit: a test that printed
/ in a loop wrote gigabytes in seconds. The file is now cut down while the
/ child runs; its two ends, which are all that is read back, are kept.
.tst.desc["Isolate: a child's captured output is bounded #slow"]{
  should["keep the start and the end and drop the middle once the limit is passed"]{
    wd: .resq.util.ensureDir .tst.isotest.workDir[];
    `.tst.isolate.outputKeep mock {[] 2000};
    `.tst.isolate.outputLimit mock {[] 16000};
    script: "echo START-OF-OUTPUT; i=0; while [ $i -lt 2 ]; do head -c 40000 /dev/zero | tr '\\000' x; echo; sleep 1; i=$((i+1)); done; echo END-OF-OUTPUT";
    cmd: "sh -c ", .utl.shellQuote[script], " < /dev/null >> ", .utl.shellQuote[wd, "/out.txt"], " 2>&1";
    .tst.isolate.launchGroup[enlist 0; enlist cmd; enlist wd];
    (first read0 hsym `$wd, "/rc.txt") musteq enlist "0";
    / 80 KB were written; what is left is the two ends
    (hcount hsym `$wd, "/out.txt.head") musteq 2000;
    must[45000 > hcount hsym `$wd, "/out.txt"; "the file was cut while the child ran"];
    captured: .tst.isolate.readCaptured wd;
    (captured like "START-OF-OUTPUT*") musteq 1b;
    (captured like "*END-OF-OUTPUT*") musteq 1b;
    (0 < count ss[captured; "dropped while it ran"]) musteq 1b;
  };
  should["leave a child that stays under the limit exactly as it was"]{
    wd: .resq.util.ensureDir .tst.isotest.workDir[];
    cmd: "sh -c 'echo one; echo two' < /dev/null >> ", .utl.shellQuote[wd, "/out.txt"], " 2>&1";
    .tst.isolate.launchGroup[enlist 0; enlist cmd; enlist wd];
    (() ~ key hsym `$wd, "/out.txt.head") musteq 1b;
    (.tst.isolate.readCaptured wd) musteq "one\ntwo\n";
  };
  should["let the clock decide a timeout when the supervisor's own line was dropped"]{
    wd: .resq.util.ensureDir .tst.isotest.workDir[];
    `.tst.isolate.timeoutVerbose mock 1b;
    put: {[wd;name;text] (hsym `$wd, "/", name) 0: enlist text}[wd];
    put["out.txt"; "no word from the supervisor here"];
    put["rc.txt"; "124"]; put["deadline.txt"; "1000"]; put["end.txt"; "1000"];
    .tst.isolate.supervisorTimedOut[wd] musteq 1b;
    / gone before the deadline: the child returned 124 itself
    put["end.txt"; "999"];
    .tst.isolate.supervisorTimedOut[wd] musteq 0b;
    put["rc.txt"; "001"]; put["end.txt"; "1000"];
    .tst.isolate.supervisorTimedOut[wd] musteq 0b;
  };
 };

/ Isolation needs a timeout command that can kill after a grace period. It
/ used to demand --verbose as well, which older GNU coreutils (RHEL 7) and
/ busybox do not have.
.tst.desc["isolation with a timeout command that has no --verbose"]{
  before{
    dir: .resq.util.tempRoot[], "/resq_oldtimeout_", string[.z.i], "_", string `long$.z.p;
    .resq.util.ensureDir dir;
    real: first @[system; "command -v timeout"; {[e] enlist ""}];
    (hsym `$dir, "/timeout") 0: (
        "#!/bin/sh";
        "case \"$1\" in";
        "  --help) ", real, " --help | grep -v -- --verbose; exit 0 ;;";
        "  -v|--verbose) echo \"timeout: unrecognized option\" >&2; exit 125 ;;";
        "esac";
        "exec ", real, " \"$@\"");
    system "chmod +x ", .resq.util.shellQuote dir, "/timeout";
    `.tst.testState.oldTimeout set dir, "/timeout";
    .tst.registerCleanup[{[d] @[system; "rm -rf -- ", .resq.util.shellQuote d; {}]}; enlist dir];
  };
  should["accept it, and leave --verbose out of the command"]{
    if[0 = count first @[system; "command -v timeout"; {[e] enlist ""}]; :must[1b; "no timeout command here"]];
    `.tst.isolate.timeoutVerbose mock 1b;
    `.tst.isolate.timeoutExe mock .tst.testState.oldTimeout;
    .tst.isolate.probeTimeout[.tst.testState.oldTimeout] musteq 1b;
    .tst.isolate.timeoutVerbose musteq 0b;
    scratch: .resq.util.tempRoot[], "/resq_oldtimeout_cmd_", string[.z.i], "_", string `long$.z.p;
    .resq.util.ensureDir scratch;
    .tst.registerCleanup[{[d] @[system; "rm -rf -- ", .resq.util.shellQuote d; {}]}; enlist scratch];
    command: .tst.isolate.processCommand[scratch; "tests/test_x.q"; 30];
    (0 < count command ss "--verbose") musteq 0b;
    (0 < count command ss "-k") musteq 1b;
    / and it wrote down when the supervisor would stop the child
    .resq.util.isFile[scratch, "/deadline.txt"] musteq 1b;
  };
  should["take exit status 124 as the timeout when nothing else says so"]{
    wd: .resq.util.tempRoot[], "/resq_oldtimeout_wd_", string[.z.i], "_", string `long$.z.p;
    .resq.util.ensureDir wd;
    .tst.registerCleanup[{[d] @[system; "rm -rf -- ", .resq.util.shellQuote d; {}]}; enlist wd];
    (hsym `$wd, "/out.txt") 0: enlist "some output";
    (hsym `$wd, "/rc.txt") 0: enlist "124";
    `.tst.isolate.timeoutVerbose mock 0b;
    .tst.isolate.supervisorTimedOut[wd] musteq 1b;
    / 137 is the kill after the grace period only if the child was still
    / there at the deadline; before it, the kill came from somewhere else
    (hsym `$wd, "/rc.txt") 0: enlist "137";
    (hsym `$wd, "/deadline.txt") 0: enlist "1000";
    (hsym `$wd, "/end.txt") 0: enlist "1005";
    .tst.isolate.supervisorTimedOut[wd] musteq 1b;
    (hsym `$wd, "/end.txt") 0: enlist "999";
    .tst.isolate.supervisorTimedOut[wd] musteq 0b;
    / The supervisor's kill comes the grace period after the deadline. A kill
    / from outside a moment before the deadline lands, in whole seconds, on
    / the deadline or a second past it, and was taken for a timeout.
    `.tst.isolate.killAfter mock 5;
    {[wd;at] (hsym `$wd, "/end.txt") 0: enlist string at;
        .tst.isolate.supervisorTimedOut[wd] musteq 0b}[wd] each 1000 1001 1003;
    {[wd;at] (hsym `$wd, "/end.txt") 0: enlist string at;
        .tst.isolate.supervisorTimedOut[wd] musteq 1b}[wd] each 1004 1005 1006;
    (hsym `$wd, "/end.txt") 0: enlist "999";
    (hsym `$wd, "/rc.txt") 0: enlist "124";
    / with --verbose the supervisor's own line is the evidence, not the status
    `.tst.isolate.timeoutVerbose mock 1b;
    .tst.isolate.supervisorTimedOut[wd] musteq 0b;
    (hsym `$wd, "/out.txt") 0: enlist "timeout: sending signal TERM to command 'q'";
    .tst.isolate.supervisorTimedOut[wd] musteq 0b;
    (hsym `$wd, "/supervisor.txt") 0: enlist "timeout: sending signal TERM to command 'q'";
    .tst.isolate.supervisorTimedOut[wd] musteq 1b;
  };
 };

.tst.desc["isolation and mutation forward q runtime flags #slow"]{
  should["preserve thread count and random seed in isolated and mutation children"]{
    root: .resq.util.tempRoot[], "/resq_iso_rtflags_", string[.z.i], "_", string `long$.z.p;
    .resq.util.ensureDir each (root, "/src"; root, "/tests");
    .tst.registerCleanup[{[d] @[system; "rm -rf -- ", .resq.util.shellQuote d; {}]}; enlist root];
    (hsym `$root, "/src/th.q") 0: (
        "\\d .th";
        "check:{[x] if[2i <> system \"s\"; '\"wrong threads\"]; if[4321i <> system \"S\"; '\"wrong seed\"]; x + 1 };";
        "\\d .");
    (hsym `$root, "/tests/test_th.q") 0: (
        "\\l src/th.q";
        ".tst.desc[\"th\"]{";
        "  should[\"inherits q runtime flags\"]{ (.th.check 4) musteq 5 };";
        " }");
    isoCmd: "cd ", .resq.util.shellQuote[root], " && ", .resq.util.shellQuote[.resq.HOME, "/bin/resq"],
        " test tests -isolate -s 2 -S 4321 -strict -quiet -state-file s.json -flake-history f.json -quarantine-file q.json -flake-proposal-file p.json 2>&1; echo exit=$?";
    isoOut: @[system; "sh -c ", .resq.util.shellQuote isoCmd; {[e] enlist "exit=-1"}];
    (last isoOut) musteq "exit=0";
    mutCmd: "cd ", .resq.util.shellQuote[root], " && ", .resq.util.shellQuote[.resq.HOME, "/bin/resq"],
        " mutate src/th.q -tests tests -s 2 -S 4321 2>&1; echo exit=$?";
    mutOut: @[system; "sh -c ", .resq.util.shellQuote mutCmd; {[e] enlist "exit=-1"}];
    (last mutOut) musteq "exit=0";
  };

  should["stop launching remaining files under -isolate -ff after a failing file"]{
    root: .resq.util.tempRoot[], "/resq_iso_ff_", string[.z.i], "_", string `long$.z.p;
    .resq.util.ensureDir root;
    .tst.registerCleanup[{[d] @[system; "rm -rf -- ", .resq.util.shellQuote d; {}]}; enlist root];
    (hsym `$root, "/test_1.q") 0: enlist ".tst.desc[\"f1\"]{ should[\"fails\"]{ 1 musteq 2 } }";
    (hsym `$root, "/test_2.q") 0: enlist ".tst.desc[\"f2\"]{ should[\"runs2\"]{ 1 musteq 1 } }";
    (hsym `$root, "/test_3.q") 0: enlist ".tst.desc[\"f3\"]{ should[\"runs3\"]{ 1 musteq 1 } }";
    cmd: "cd ", .resq.util.shellQuote[root], " && ", .resq.util.shellQuote[.resq.HOME, "/bin/resq"],
        " test . -isolate -ff -json -quiet -outDir out -state-file s.json -flake-history f.json -quarantine-file q.json -flake-proposal-file p.json 2>&1; echo exit=$?";
    out: @[system; "sh -c ", .resq.util.shellQuote cmd; {[e] enlist "exit=-1"}];
    (last out) musteq "exit=1";
    doc: .j.k raze read0 hsym `$root, "/out/test-results.json";
    (count doc`tests) musteq 1;
    (doc[`tests; 0; `suite]) musteq "f1";
  };
 };

.tst.desc["non-short-circuiting dict guards stay safe on non-dict inputs"]{
  should["handle scalar JSON in decodeReport, non-dict cleanup context, describe entries, and flake state"]{
    d1: .tst.isolate.decodeReport enlist "42";
    (d1`valid) musteq 0b;
    (d1`error) mustmatch "JSON report missing tests";

    `.tst.currentContext mock ();
    `.tst.app.cleanupErrors mock ();
    .tst.recordCleanupError[`afterEach; "boom"] mustmatch "boom";
    (count .tst.app.cleanupErrors) musteq 1;
    .tst.restore[];

    `.tst.app.results mock (42; `title`expectations!(`ok; (99; `desc`code!("one";{}))));
    mustnotthrow[(); {.tst.describeReport ()}];
    .tst.restore[];

    `.resq.state.results mock enlist `suite`desc`result`quarantine!(`s;`d;`pass;42);
    fm: .tst.flakeMetadata[];
    .tst.restore[];
    must[99h = type fm; "flakeMetadata handles non-dict quarantine field"];
  };
 };
