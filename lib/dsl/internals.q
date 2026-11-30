\d .tst

/ ============================================================================
/ State Initialization - Safe Defaults
/ These ensure variables exist before any module tries to use them
/ Using direct assignment to create namespace structure (like init.q does)
/ ============================================================================

/ Ensure namespaces exist by touching variables
/ This is the safe pattern - setting a variable creates its parent namespaces
if[not `app in key `.tst; .tst.app.init_: 1b];
if[not `output in key `.tst; .tst.output.init_: 1b];

/ App configuration (with safe defaults) - only set if not already defined
if[not `excludeSpecs in key `.tst.app; .tst.app.excludeSpecs: ()];
if[not `runSpecs in key `.tst.app; .tst.app.runSpecs: ()];
if[not `args in key `.tst.app; .tst.app.args: ()];
/ Sandboxes this run created, so finalCleanup deletes exactly those rather than
/ every root namespace whose name happens to start with "sandbox_".
if[not `sandboxNamespaces in key `.tst.app; .tst.app.sandboxNamespaces: `symbol$()];
if[not `describeOnly in key `.tst.app; .tst.app.describeOnly: 0b];
if[not `xmlOutput in key `.tst.app; .tst.app.xmlOutput: 0b];
if[not `runPerformance in key `.tst.app; .tst.app.runPerformance: 0b];
if[not `runCoverage in key `.tst.app; .tst.app.runCoverage: 0b];
if[not `coverageBranches in key `.tst;.tst.coverageBranches:0b];
if[not `coverageContexts in key `.tst;.tst.coverageContexts:0b];
if[not `coverageAttemptContexts in key `.tst;.tst.coverageAttemptContexts:0b];
if[not `coverageContextMax in key `.tst;.tst.coverageContextMax:10000j];
if[not `coverageContextEntryMax in key `.tst;.tst.coverageContextEntryMax:250000j];
if[not `coverageBranchMin in key `.tst.app; .tst.app.coverageBranchMin:0];
if[not `coverageBranchCompletenessMin in key `.tst.app;
    .tst.app.coverageBranchCompletenessMin:0];
if[not `exit in key `.tst.app; .tst.app.exit: 0b];
/ 1b while the body of a property test (`holds`) runs on one generated value.
if[not `propertyCase in key `.tst; .tst.propertyCase: 0b];
/ 1b while the body of a test runs (not while a desc block is being read).
if[not `testBodyRunning in key `.tst; .tst.testBodyRunning: 0b];
/ `resq mutate` options (lib/mutate.q); the defaults mean "not given".
if[not `mutationTests in key `.tst.app; .tst.app.mutationTests: ()];
if[not `mutators in key `.tst.app; .tst.app.mutators: ""];
if[not `mutationSince in key `.tst.app; .tst.app.mutationSince: ""];
if[not `maxMutants in key `.tst.app; .tst.app.maxMutants: 0];
if[not `mutationMin in key `.tst.app; .tst.app.mutationMin: 0N];
if[not `reportFormats in key `.tst.app; .tst.app.reportFormats: `symbol$()];
/ Set only by the explicit -exit CLI flag. End-of-run exit policy belongs to
/ resq.q; this flag preserves -ff -exit's immediate hard-stop semantics.
if[not `exitImmediately in key `.tst.app; .tst.app.exitImmediately: 0b];
if[not `failFast in key `.tst.app; .tst.app.failFast: 0b];
if[not `failHard in key `.tst.app; .tst.app.failHard: 0b];
if[not `pollutionGuard in key `.tst.app; .tst.app.pollutionGuard: 1b];
if[not `maxTestTime in key `.tst.app; .tst.app.maxTestTime: 0];
if[not `passOnly in key `.tst.app; .tst.app.passOnly: 0b];
if[not `quiet in key `.tst.app; .tst.app.quiet: 0b];
if[not `randomOrder in key `.tst.app; .tst.app.randomOrder: 0b];
if[not `executionSeed in key `.tst.app; .tst.app.executionSeed: 0j];
if[not `lastFailed in key `.tst.app; .tst.app.lastFailed: 0b];
if[not `failedFirst in key `.tst.app; .tst.app.failedFirst: 0b];
if[not `quarantineNonBlocking in key `.tst.app; .tst.app.quarantineNonBlocking:0b];
if[not `flakeProposalsEnabled in key `.tst.app; .tst.app.flakeProposalsEnabled:0b];
if[not `snapshotAudit in key `.tst.app; .tst.app.snapshotAudit:0b];
if[not `snapshotGate in key `.tst.app; .tst.app.snapshotGate:0b];
if[not `flakeHistoryFile in key `.tst.app; .tst.app.flakeHistoryFile:".resq/flake-history.json"];
if[not `quarantineFile in key `.tst.app; .tst.app.quarantineFile:".resq/quarantine.json"];
if[not `flakeProposalFile in key `.tst.app; .tst.app.flakeProposalFile:".resq/quarantine-proposals.json"];
if[not `flakeEvidenceMin in key `.tst.app; .tst.app.flakeEvidenceMin:3j];
if[not `flakeFailureMin in key `.tst.app; .tst.app.flakeFailureMin:2j];
if[not `flakeWindow in key `.tst.app; .tst.app.flakeWindow:20j];
if[not `strictPlugins in key `.tst.app; .tst.app.strictPlugins:0b];
if[not `pluginFiles in key `.tst.app; .tst.app.pluginFiles:()];
if[not `stateFile in key `.tst.app; .tst.app.stateFile: ".resq/last-run.json"];
if[not `shardIndex in key `.tst.app; .tst.app.shardIndex: 0j];
if[not `shardCount in key `.tst.app; .tst.app.shardCount: 1j];
if[not `shardUnit in key `.tst.app; .tst.app.shardUnit: `file];
if[not `reportProfile in key `.tst.app; .tst.app.reportProfile: `full];
if[not `junitNames in key `.tst.app; .tst.app.junitNames: `resq];
if[not `xunitFormat in key `.tst.app; .tst.app.xunitFormat: `xunit2];
if[not `labels in key `.tst.app; .tst.app.labels: ()!()];
if[not `vcsProbe in key `.tst.app; .tst.app.vcsProbe: 1b];
if[not `emptyShard in key `.tst.app; .tst.app.emptyShard: 0b];
if[not `allSpecs in key `.tst.app; .tst.app.allSpecs: ()];
if[not `passed in key `.tst.app; .tst.app.passed: 1b];

/ Counters (reset on each run)
if[not `expectationsRan in key `.tst.app; .tst.app.expectationsRan: 0];
if[not `expectationsPassed in key `.tst.app; .tst.app.expectationsPassed: 0];
if[not `expectationsFailed in key `.tst.app; .tst.app.expectationsFailed: 0];
if[not `expectationsErrored in key `.tst.app; .tst.app.expectationsErrored: 0];

/ Output configuration
if[not `mode in key `.tst.output; .tst.output.mode: `run];
if[not `fuzzLimit in key `.tst.output; .tst.output.fuzzLimit: 10];
if[not `reportLimit in key `.tst.output; .tst.output.reportLimit: 50000];
if[not `reportListLimit in key `.tst.output; .tst.output.reportListLimit: 1000];

/ Truncation utility for safely outputting large values in assertion
/ messages. Prevents memory exhaustion from very large test outputs.
.tst.truncate:{[val;maxLen]
    .tst.renderValueHumanBounded[val;maxLen]
 };

/ Ensure the .resq namespaces exist before the keyed defaults below probe them.
/ (This was written as ``if[not `resq in key `.; ...]``, but `key `.` never
/ reports child namespaces, so the condition was always true and the assignment
/ always ran. Unconditional is what it actually did, and what it needs to do.)
.resq.state.init_: 1b; .resq.config.init_: 1b;

/ Resq config defaults
if[not `fmt in key `.resq.config; .resq.config.fmt: `text];
if[not `outDir in key `.resq.config; .resq.config.outDir: "."];

/ Resq state - results table
if[not `results in key `.resq.state; .resq.state.results: .resq.state.emptyResults[]];

/ Default reporter (can be overridden)
if[not `report in key `.resq; .resq.report: {[x]}];

/ ============================================================================

.tst.defaultAssertState:.tst.assertState:``failures`failureDetails`assertsRun!(::;();();0);
.tst.tstPath: `;
/ When true, failing assertions skip the per-call FAILURE DIFF banner.
/ The fuzz runner flips this on inside its iteration + shrink loops so
/ a single fuzz spec does not flood stdout with one banner per attempt
/ (the runner reports a single shrunk repro at the end instead).
if[not `suppressAssertionDiff in key `.tst; .tst.suppressAssertionDiff: 0b];

/ Type-safe string conversion
/ Handles: symbols, strings, atoms, lists, nulls
/ Use this instead of `string` when concatenating with strings
.tst.toString:{
    t: type x;
    $[10h = t; x;                           / Already a string - return as-is
      -11h = t; string x;                   / Symbol - convert normally
      11h = t; " " sv string x;             / Symbol list - join with spaces
      t within -19 -1h; string x;           / Negative atom types (atoms)
      t within 1 19h; .tst.renderValueFull x; / Positive simple list types
      0h = t; .tst.renderValueFull x;       / General list
      99h = t; .tst.renderValueFull x;      / Dictionary
      98h = t; .tst.renderValueFull x;      / Table
      null x; "";                           / Null - empty string
      .tst.renderValueFull x]                / Geometry-independent fallback
 };

/ Normalize internal execution states to the public result contract.
/ returns: one of `pass`fail`error`skip`pending
.tst.normalizeResultStatus:{[status]
    if[not -11h = type status; :`error];
    $[status in `pass`skip`pending; status;
      status in `fail`testFail`fuzzFail; `fail;
      status ~ `error; `error;
      status like "*Error"; `error;
      `error]
 };

/ Reading the working directory costs about a millisecond in q (`system "cd"`
/ with no argument goes through a shell) and every test captured it, which
/ made it most of resQ's per-test overhead. Changing directory is cheap, and
/ right after a restore the directory is known, so the next capture reuses it.
/ Any capture consumes the remembered value: whatever runs before the next
/ restore (a test body, hooks, cleanups, a nested expectation) is read fresh.
.tst.cwdAfterRestore:"";
.tst.currentCwd:{[]
    cwd:.tst.cwdAfterRestore;
    .tst.cwdAfterRestore:"";
    $[count cwd; cwd; system "cd"]
 };

/ Capture mutable process-level state affected while loading and running tests.
/ returns: dictionary suitable for .tst.restoreRuntimeContext
.tst.captureRuntimeContext:{[]
    `namespace`context`tstPath`currentNs`fileLoadingSet`fileLoading`ownFileLoadingSet`ownFileLoading`cwd!(
        system "d";
        @[get; `.tst.context; `.];
        @[get; `.tst.tstPath; `];
        @[get; `.tst.currentNs; `];
        `FILELOADING in key `.utl;
        @[get; `.utl.FILELOADING; {::}];
        `FILELOADING in key `.resq;
        @[get; `.resq.FILELOADING; {::}];
        .tst.currentCwd[])
 };

/ Restore state captured by .tst.captureRuntimeContext.
/ side effects: current namespace, current directory, loader bookkeeping, test context
.tst.restoreRuntimeContext:{[ctx]
    if[not 99h = type ctx; :()];

    if[`context in key ctx; .tst.context: ctx`context];
    if[`tstPath in key ctx; .tst.tstPath: ctx`tstPath];
    if[`currentNs in key ctx; .tst.currentNs: ctx`currentNs];

    if[`fileLoadingSet in key ctx;
        if[ctx`fileLoadingSet; .utl.FILELOADING: ctx`fileLoading];
        if[not ctx`fileLoadingSet; delete FILELOADING from `.utl];
    ];
    if[`ownFileLoadingSet in key ctx;
        if[ctx`ownFileLoadingSet; .resq.FILELOADING: ctx`ownFileLoading];
        if[not ctx`ownFileLoadingSet; delete FILELOADING from `.resq];
    ];

    if[`cwd in key ctx;
        cwd: .tst.toString ctx`cwd;
        .tst.cwdAfterRestore: "";
        if[0 < count cwd;
            .tst.cwdAfterRestore: $[@[{system "cd ", x; 1b}; cwd; {0b}]; cwd; ""]];
    ];

    if[`namespace in key ctx;
        ns: .tst.toString ctx`namespace;
        if[0 < count ns; @[system; "d ", ns; {}]];
    ];

    :: 
 };

.tst.printRunAudit:{[]
    if[$[`quiet in key `.tst.app; .tst.app.quiet; 0b]; :()];
    discovered: $[`discoveredFiles in key `.tst.app; count .tst.app.discoveredFiles; 0];
    loaded: $[`loadedFiles in key `.tst.app; count .tst.app.loadedFiles; 0];
    empty: $[`emptyFiles in key `.tst.app; count .tst.app.emptyFiles; 0];
    specs: $[`allSpecs in key `.tst.app; count .tst.app.allSpecs; 0];
    executed: $[`expectationsRan in key `.tst.app; .tst.app.expectationsRan; 0];

    -1 "\nRUN AUDIT";
    -1 "---------";
    -1 "Files discovered:      ", string discovered;
    -1 "Files loaded:          ", string loaded;
    -1 "Files with no tests:   ", string empty;
    -1 "Specs registered:      ", string specs;
    -1 "Expectations executed: ", string executed;
    / Not on the qspec path: its suites build expectations by hand as a matter
    / of course.
    inside: distinct @[get; `.tst.app.declaredInsideTests; {()}];
    qspecPath: any 1b~/:@[get;;0b] each `.tst.app.qspecCompat`.tst.app.qspecDiscovery;
    if[(0 < count inside) and not qspecPath;
        -1 "Declared inside a test: ", string[count inside], " test(s) declare a should/holds/perf in their own body.";
        -1 "  The runner never runs those. If that is not intended, move them into the desc block:";
        {[row] -1 "    ", .tst.repoRelativePath[row 0], ": ", .tst.toString[row 1], " / ", .tst.toString row 2;} each 5 sublist inside;
        if[5 < count inside; -1 "    ... and ", string[(count inside) - 5], " more"]];
 };

if[not `declaredInsideTests in key `.tst.app; .tst.app.declaredInsideTests: ()];

.tst.snapshotNamespaceValues:{[ns]
    rootNs: ` sv (`; ns);
    ks: @[key; rootNs; {`symbol$()}];
    if[-11h = type ks; ks: enlist ks];
    if[not 11h = type ks; :()!()];
    ks: ks where ks <> rootNs;
    if[0=count ks; :()!()];
    paths: .Q.dd[rootNs;] each ks;
    vals: { @[get; x; { (`GENERIC_ERROR; x) }] } each paths;
    paths!vals
 };

halt:0b
internals:()!()
internals[`]:()!()
internals[`specObj]:`result`title`failHard!(`didNotRun;"";0b)
/ Shared key superset so every DSL constructor (should/skip/pending/retry/
/ testOnly/holds/perf) emits the SAME columns. In q, `enlist d` is a TABLE, so
/ appending a dict only works when every appended dict has identical keys. The
/ `type` value still distinguishes test/fuzz/perf. fuzz-specific keys
/ (runs/vars/maxFailRate) live in the base too; holds[] overrides them directly.
/ Constructors MUST append through .tst.appendExpecs, never `,:`. The first row
/ fixes each column's type (vars is a symbol, maxFailRate a float), and in-place
/ `,:` signals 'type when a later holds[] supplies a dict, list or lambda `vars`
/ or an integer maxFailRate, which kills the whole file at load.
/ NOTE: before/after are deliberately NOT in the base - fillExpecBA attaches them
/ uniformly and its `not `before in key ex` guard must still fire.
internals[`defaultExpecObj]:`result`errorText`desc`code`tags`namespace`line`skipReason`retries`only`props`runs`vars`maxFailRate`parentDesc`caseIndex`parameters`caseNames`caseArgs!(
    `didNotRun;();"";{};`symbol$();`.;0Ni;"";0;0b;()!();100;`int;0f;"";0Nj;()!();`symbol$();())
internals[`testObj]: internals[`defaultExpecObj], ((),`type)!(),`test
internals[`fuzzObj]: internals[`defaultExpecObj], ((),`type)!(),`fuzz
internals[`perfObj]: internals[`defaultExpecObj], ((),`type)!(),`perf
internals[`caseObj]: internals[`defaultExpecObj], ((),`type)!(),`case

/ Callbacks - must exist before any test loading
if[not `callbacks in key `.tst; .tst.callbacks.descLoaded: {[specObj]}; .tst.callbacks.expecRan: {[spec;expec]}];

/ Coverage is loaded lazily, after the expectation runner. These no-op hooks
/ let the runner own an unconditional attempt boundary without making normal
/ (non-coverage) runs load the coverage rewriter. lib/coverage.q replaces them.
if[not `coverageBeginAttempt in key `.tst;
    .tst.coverageBeginAttempt:{[spec;expec;attempt] ::}];
if[not `coverageEndAttempt in key `.tst;.tst.coverageEndAttempt:{[] ::}];
