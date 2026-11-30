/ lib/runner.q - Simplified
/ Remove what an earlier run left under the names this run is going to write.
/ A run that dies before reporting (a test calls exit, q runs out of memory),
/ or whose reporter fails, otherwise leaves the previous run's report in the
/ output directory: the exit status is red, and whatever publishes the
/ artifacts regardless of status picks up an older, green report.
.tst.removeStaleReports:{[formats;mode]
    several: 1 < count formats except `text;
    names: distinct raze {[several;fmt]
        $[fmt ~ `json; enlist "test-results.json";
          fmt ~ `junit; enlist $[several; "test-results.junit.xml"; "test-results.xml"];
          fmt ~ `xunit; enlist $[several; "test-results.xunit.xml"; "test-results.xml"];
          ()]}[several] each formats;
    if[mode~`mutate; names:enlist "mutation-report.json"];
    if[(mode~`cover) or ((mode~`test) and 1b~@[get;`.tst.app.runCoverage;0b]);
        names,: ("coverage.lcov";"coverage.html";"coverage.json";"coverage_state.txt")];
    if[0 = count names; :()];
    dir: .tst.toString .tst.runOutputDir[];
    if[0 = count dir; dir: "."];
    if[not dir like "/*"; dir: (system "cd"), "/", dir];
    dir: .resq.util.normalizePath dir;
    {[dir;name]
        target: dir, "/", name;
        if[.resq.util.isFile target;
            @[hdel; hsym `$target; {[p;e] '"Could not remove stale report ",p,": ",e}[target;]]];
    }[dir] each names;
 };

.tst.requestedReportFormats:{[reportFmt]
    requested: @[get; `.tst.app.reportFormats; `symbol$()];
    formats: $[count requested; requested;
               .tst.app.xmlOutput and reportFmt ~ `text; enlist `junit;
               enlist reportFmt];
    distinct {$[x~`console;`text;x~`xml;`junit;x]} each formats
 };

.tst.initReporting:{[]
    / Defensive: ensure state exists
    if[not `xmlOutput in key `.tst.app; .tst.app.xmlOutput: 0b];
    if[not `runCoverage in key `.tst.app; .tst.app.runCoverage: 0b];
    / Pin the CLI/configured artifact destination before loading or executing
    / test code. A test may exercise private config helpers, but it must never
    / redirect the enclosing run's reporters, snapshots, coverage evidence, or
    / persistence caches.  The shard coordinates are part of persistence path
    / derivation, so pin them alongside the configured paths.
    if[not `runOutputDir in key `.tst.app;
        .tst.app.runOutputDir:.resq.config.outDir];
    if[not `runStateFile in key `.tst.app;
        .tst.app.runStateFile:.tst.app.stateFile];
    if[not `runFlakeHistoryFile in key `.tst.app;
        .tst.app.runFlakeHistoryFile:.tst.app.flakeHistoryFile];
    if[not `runQuarantineFile in key `.tst.app;
        .tst.app.runQuarantineFile:.tst.app.quarantineFile];
    if[not `runFlakeProposalFile in key `.tst.app;
        .tst.app.runFlakeProposalFile:.tst.app.flakeProposalFile];
    if[not `runShardIndex in key `.tst.app;
        .tst.app.runShardIndex:.tst.app.shardIndex];
    if[not `runShardCount in key `.tst.app;
        .tst.app.runShardCount:.tst.app.shardCount];
    reportFmt: .tst.normalizeFmt .resq.config.fmt;

    / Respect config format even when explicit xml flag was not set.
    if[not .tst.app.xmlOutput;
        .tst.app.xmlOutput: reportFmt in `junit`xunit;
    ];

    / Shared XML writer. A single-format run retains test-results.xml; when
    / both XML schemas are requested, schema-specific names prevent overwrite.
    / Serialization failures still leave a small, parseable diagnostic artifact,
    / then signal so the enclosing multi-reporter dispatcher can fail the run.
    .resq.writeXmlReport:{[results;builder;fileName]
      / JUnit/XUnit output expects flat result rows (the results argument),
      / which .tst.resultRows (called inside the reporter) sanitizes itself.
      buildOutcome: $[type[builder] in 100 104h;
        @[
          {[pair]
            buildFn: pair 0;
            payload: pair 1;
            (0b; buildFn payload)
          };
          (builder;results);
          {[e] (1b;.tst.toString e)}];
        (1b;"xml_generator_unavailable")];
      xmlReport: $[first buildOutcome;
        "<?xml version=\"1.0\" encoding=\"UTF-8\"?><testsuites tests=\"1\" failures=\"0\" errors=\"1\"><testsuite name=\"resq reporter\" tests=\"1\" failures=\"0\" errors=\"1\"><testcase name=\"report generation\"><error message=\"reporter_failed\">Reporter generation failed; see stderr.</error></testcase></testsuite></testsuites>";
        last buildOutcome];
      outDirStr: .tst.toString .tst.runOutputDir[];
      if[0 = count outDirStr; outDirStr: "."];
      baseDirStr: .tst.toString .tst.app.baseDir;
      if[0 = count baseDirStr; baseDirStr: system "cd"];
      if[not outDirStr like "/*"; outDirStr: baseDirStr, "/", outDirStr];
      outDirStr: .resq.util.normalizePath outDirStr;
      outFile: outDirStr, "/", fileName;
      .resq.util.ensureDir outDirStr;
      hsym[`$outFile] 0: enlist xmlReport;
      -1 $[count getenv`RESQ_XML_REPORT_STDOUT; "XML Report written to stdout";
          "XML Report written to ", outFile];
      if[first buildOutcome;
        '"XML reporter failed: ", last buildOutcome];
     };

    formats: .tst.requestedReportFormats reportFmt;
    / Console text is the HUMAN channel, not a format competing with the file
    / reporters. Selecting -junit/-json/-xunit used to REPLACE it, so the
    / recommended CI invocation (see docs/CI.md) printed no summary, no counts,
    / no verdict and no failure list -- an errored test produced nothing at all
    / on stdout, leaving a correct exit code as the only signal in the log.
    / Text now always leads, so the human-readable result comes first and the
    / "Report written to ..." lines follow it. Silence is still available and is
    / applied after this: -pass replaces .resq.report with a no-op, -quiet keeps
    / failures and the summary while dropping passing-suite chatter, and -desc
    / swaps the reporter wholesale in resq.q.
    formats: distinct `text, formats;
    / JSON is the richest observability artifact. Run it after XML so it can
    / include typed diagnostics recorded by an earlier reporter failure.
    if[`json in formats;formats:(formats except `json),`json];
    reportAvailability: .tst.loadOutputModule each formats;
    .tst.app.activeReportFormats: formats where reportAvailability;
    .tst.removeStaleReports[formats;`test];

    / Invoke one reporter under a structural tag. This lets reportSelected try
    / every requested format even when an earlier serializer or file write fails.
    .resq.invokeReporter:{[results;multiple;available;format]
        if[not available;
            .tst.recordDiagnostic[`reporter;`error;`report;
                "Requested reporter is unavailable";
                enlist[`format]!enlist format];
            :(1b;"requested output module unavailable")];
        @[
          {[args]
            resultRows: args 0;
            isMultiple: args 1;
            reportFormat: args 2;
            $[reportFormat ~ `text;
                .resq.reportText resultRows;
              reportFormat ~ `json;
                .resq.reportJson resultRows;
              reportFormat ~ `junit;
                .resq.writeXmlReport[resultRows;.tst.output.junitTop;
                    $[isMultiple;"test-results.junit.xml";"test-results.xml"]];
              reportFormat ~ `xunit;
                .resq.writeXmlReport[resultRows;.tst.output.xunitTop;
                    $[isMultiple;"test-results.xunit.xml";"test-results.xml"]];
              ::];
            (0b;"")
          };
          (results;multiple;format);
          {[fmt;e]
            .tst.recordDiagnostic[`reporter;`error;`report;
                "Reporter failed: ",.tst.toString e;
                `format`error!(fmt;.tst.toString e)];
            (1b;.tst.toString e)}[format;]]
     };

    .resq.reportSelected:{[selected;availability;results]
        / "Multiple" means multiple FILE reporters. Console text is always in the
        / selected list now, so counting it would make every -junit run look
        / multi-format and rename test-results.xml to test-results.junit.xml.
        multiple: 1 < count selected except `text;
        / Build the expensive canonical topology once. Reporter N may record a
        / typed failure diagnostic; reporter N+1 receives a lightweight overlay
        / that updates only diagnostics and their projected lifecycle events.
        coreModel:.tst.canonicalRunModel results;
        outcomes:();
        i:0;
        while[i<count selected;
            runModel:.tst.canonicalDiagnosticOverlay coreModel;
            outcomes,:enlist .resq.invokeReporter[
                runModel;multiple;availability i;selected i];
            i+:1];
        failedAt: where first each outcomes;
        if[count failedAt;
            details: {[fmt;err] string[fmt], ": ", err}'[
                selected failedAt; last each outcomes failedAt];
            '"REPORTER_FAILURE: ", "; " sv details];
        ::
     };
    / Capture the selected list in a projection. A later initReporting call may
    / change activeReportFormats, but restoring a previously saved reporter must
    / restore its behavior too (important for embedded/repeated-process use).
    .resq.report: .resq.reportSelected[formats;reportAvailability;];
     

    if[.tst.app.runCoverage;
        if[not `coverageLoading in key `.tst; .tst.coverageLoading: 0b];
        .tst.coverageLoading: 1b;
        home: @[get; `.resq.HOME; {"."}];
        if[not `initCoverage in key `.tst;
            @[.resq.require; home,"/lib/coverage.q"; {[e] -1 "WARNING: ", e;}];
        ];
        .tst.coverageLoading: 0b;

        / Fallback: attempt a direct load if the require path did not register coverage.
        if[not `initCoverage in key `.tst;
            @[.resq.util.loadQFile; home,"/lib/coverage.q"; {[e]
                -1 "Coverage module load failed: ", .tst.toString e;
                :()
            }];
        ];

        / A q file that opens an unterminated block comment does not FAIL to
        / load -- it silently stops defining, so `system "l"` reports success and
        / half the module is missing. That produced a coverage run with
        / initCoverage present but a report writer absent. Name missing entry
        / points before running tests.
        covExports: `initCoverage`stopCoverage`restoreCoverageOwners`nativeCoverageAssign`instrumentFile`captureCoverageModel`writeCoverageLCOV`writeCoverageHTML`writeCoverageJSON;
        covMissing: covExports where not covExports in key `.tst;
        if[count covMissing;
            -1 "Coverage module loaded INCOMPLETELY - missing: ",
               " " sv string covMissing;
            -1 "  (a truncated load usually means an unterminated block comment";
            -1 "   in lib/coverage.q: a line containing only \"/\" opens one.)";
        ];

        covInit: @[get; `.tst.initCoverage; {::}];
        covSources: @[get; `.tst.app.coverageSources; {()}];
        .tst._covInitOk: 1b;
        @[{[initFn;sources]
            manifest: $[count sources; .tst.coverageManifest sources; ()];
            initFn manifest
          }[covInit]; covSources; {[e]
            .tst._covInitOk: 0b;
            -1 "Coverage init failed: ", .tst.toString e;
            :()
        }];
        if[1b ~ .tst._covInitOk; -1 "Coverage enabled."];
     ];

    / qspec compatibility: -pass executes the suite and preserves its exit
    / status, but suppresses every result reporter (text, XML, JSON).
    if[1b ~ @[get; `.tst.app.passOnly; 0b];
        .resq.report: {[results] ()}];
    .tst.pinRunSettings[];
 };

/ A test may call .tst.applyConfig or assign a run setting, and what it sets
/ must not outlive the test. -strict switched off this way let every later
/ test pass without an assertion and the run exit 0. The settings the run
/ started with are kept here and put back after each test.
.tst.pinRunSettings:{[]
    if[`runSettings in key `.tst.app; :()];
    names:.tst.settingGlobals;
    held:{[name] @[{[n] (1b;get n)};name;{[e] (0b;::)}]} each names;
    defined:where first each held;
    absent:where not first each held;
    .tst.app.runSettings:(names defined)!last each held defined;
    .tst.app.runSettingsAbsent:names absent;
 };

.tst.restoreRunSettings:{[]
    if[not `runSettings in key `.tst.app; :()];
    pinned:.tst.app.runSettings;
    {[name;held]
        live:@[{[n] (1b;get n)};name;{[e] (0b;::)}];
        if[(not first live) or not held~last live; name set held]
      }'[key pinned;value pinned];
    absent:@[get;`.tst.app.runSettingsAbsent;{`symbol$()}];
    {[name]
        if[first @[{[n] (1b;get n)};name;{[e] (0b;::)}];
            .tst.deleteVar name]
      } each absent;
 };

/ Restore the persistence paths captured before test loading. Configuration
/ self-tests legitimately exercise .tst.applyConfig, but those mutations must
/ not retarget the enclosing run's durable state or alter shard suffixes.
.tst.restoreRunPersistenceConfig:{[]
    / The verdict below this point is the run's own, whatever the last test set.
    / The next run in this process (watch mode) pins its own settings.
    .tst.restoreRunSettings[];
    if[`runSettings in key `.tst.app; ![`.tst.app;();0b;enlist `runSettings]];
    if[`runSettingsAbsent in key `.tst.app; ![`.tst.app;();0b;enlist `runSettingsAbsent]];
    if[`runStateFile in key `.tst.app;
        .tst.app.stateFile:.tst.app.runStateFile];
    if[`runFlakeHistoryFile in key `.tst.app;
        .tst.app.flakeHistoryFile:.tst.app.runFlakeHistoryFile];
    if[`runQuarantineFile in key `.tst.app;
        .tst.app.quarantineFile:.tst.app.runQuarantineFile];
    if[`runFlakeProposalFile in key `.tst.app;
        .tst.app.flakeProposalFile:.tst.app.runFlakeProposalFile];
    if[`runShardIndex in key `.tst.app;
        .tst.app.shardIndex:.tst.app.runShardIndex];
    if[`runShardCount in key `.tst.app;
        .tst.app.shardCount:.tst.app.runShardCount];
    ::
 };

/ Run a suite-level hook (beforeAll/afterAll). Returns `ok or (`failed;errText).
/ Hooks are trapped: a throwing hook must never crash the runner.
/ A failed assertion in a suite hook belongs to no test. It is the hook's
/ failure, and is taken out of the assertion state so the next test to run is
/ not blamed for it.
.tst.runHook:{[h]
    if[not (type h) within 100 104h; :`ok];
    seen: count .tst.assertState.failures;
    seenDetails: count $[`failureDetails in key .tst.assertState; .tst.assertState`failureDetails; ()];
    res: @[{x[]; `ok}; h; {[e] (`failed; e)}];
    added: .tst.toString each seen _ .tst.assertState.failures;
    .tst.assertState.failures: seen # .tst.assertState.failures;
    if[`failureDetails in key .tst.assertState;
        .tst.assertState[`failureDetails]: seenDetails # .tst.assertState`failureDetails];
    if[(`ok ~ res) and count added;
        res: (`failed; "assertion failed: ", "; " sv added)];
    res
 };

/ testOnly focus filtering -- PER-SUITE, not global. If ANY expectation in this
/ spec is focused (`1b ~ x`only`), the non-focused expectations are converted to
/ SKIPPED results (result `skip + a skipReason) so they still appear in the
/ results table as skipped -- CI output then shows the suite is focused and the
/ -strict executed-count (which excludes skips) stays correct. Only suites that
/ contain a testOnly entry are affected; other suites run untouched. We mutate
/ existing dicts in place (set `result`skipReason, mirroring how ui.q skip[]
/ builds its dict) and never change a dict's key set -- the unified schema
/ invariant (every expectation already carries `only and `skipReason) makes this
/ safe, preserving the enlist-dict-becomes-table column uniformity.
.tst.applyTestOnlyFocus:{[specTitle; exList]
    if[0 = count exList; :exList];
    onlyFlags: {$[`only in key x; 1b ~ x`only; 0b]} each exList;
    if[not any onlyFlags; :exList];
    nKeep: sum onlyFlags;
    nTotal: count exList;
    -1 "NOTE: testOnly active in suite '", .tst.toString[specTitle], "': running ",
       string[nKeep], " of ", string[nTotal], " tests";
    skipReason: "skipped: testOnly active in this suite";
    {[focused; ex; reason]
        if[focused; :ex];
        ex[`result]: `skip;
        ex[`skipReason]: reason;
        ex
    }'[onlyFlags; exList; nTotal # enlist skipReason]
 };

/ Filter top-level namespaces watched by the pollution guard: skip framework
/ namespaces and other test files' `.sandbox_S_*` namespaces (O(files * suites)
/ overhead and memory retention), while keeping application namespaces and this
/ spec's own sandbox.
.tst.pollutionWatchedNamespaces:{[specNs]
    ownStr: .tst.toString specNs;
    own: $[0 = count ownStr; `; "." = first ownStr; `$1 _ ownStr; `$ownStr];
    ns: (key `) except `q`Q`j`h`o`s`v`z`tst`resq`utl;
    ns where {[own;n] (n = own) or not (string n) like "sandbox_S_*"}[own] each ns
 };

/ Restore application namespaces after a spec. Kept separate from resource and
/ runtime cleanup so each stage can be trapped independently by the finalizer.
.tst.finalizeSpecPollution:{[specTitle;pollutionGuard;namespaces;fullSnapshot]
    if[not pollutionGuard; :()];
    currentNamespaces: (key `) except `q`Q`j`h`o`s`v`z`tst`resq`utl;
    / Foreign test sandboxes that already existed before the spec are skipped
    / in `namespaces`; do not report them as newly introduced by this spec.
    newNamespaces: (currentNamespaces except namespaces) where
        {not (string x) like "sandbox_S_*"} each currentNamespaces except namespaces;
    / q retains a top-level identifier after deletion, so clear non-trivial
    / values to :: and avoid warning forever about already-empty names.
    if[count newNamespaces;
        nonTrivial: newNamespaces where {[n]
            nsSym: `$".", string n;
            0 < count @[{(key x) except `}; nsSym; {`symbol$()}]
        } each newNamespaces;
        if[count nonTrivial;
            .tst.recordDiagnostic[`pollution;`warning;`cleanup;
                "Suite introduced top-level names";
                `suite`names!(.tst.toString specTitle;nonTrivial)];
            -1 "WARNING: Test '", .tst.toString[specTitle], "' introduced top-level names: ", .tst.toString nonTrivial;
            {[n]
                nsSym: `$".", string n;
                .[set; (nsSym; (enlist `)!enlist (::)); {[e] ::}]
            } each nonTrivial;
            -1 "  -> Cleared values (q retains the bare names).";
        ];
    ];

    checkNs: namespaces inter currentNamespaces;
    if[count checkNs;
        { [title; ns; originalState]
            currentState: .tst.snapshotNamespaceValues ns;

            newKeys: (key currentState) except key originalState;
            if[count newKeys;
                .tst.recordDiagnostic[`pollution;`warning;`cleanup;
                    "Suite leaked namespace members";
                    `suite`namespace`members!(.tst.toString title;.tst.toString ns;newKeys)];
                -1 "WARNING: Test '", .tst.toString[title], "' leaked members in ", string[ns], ": ", .tst.toString newKeys;
                .tst.deleteVar each newKeys;
                -1 "  -> Cleaned up leaked members in ", string[ns], ".";
            ];

            / A member the suite deleted is put back like one it changed.
            goneKeys: (key originalState) except key currentState;
            if[count goneKeys;
                .tst.recordDiagnostic[`pollution;`warning;`cleanup;
                    "Suite deleted namespace members";
                    `suite`namespace`members!(.tst.toString title;.tst.toString ns;goneKeys)];
                -1 "WARNING: Test '", .tst.toString[title], "' deleted members in ", string[ns], ": ", .tst.toString goneKeys;
                {[k;v] @[{x set y}[k]; v; {[e] ::}]}'[goneKeys; originalState goneKeys];
                -1 "  -> Restored deleted members in ", string[ns], ".";
            ];

            commonKeys: (key currentState) inter key originalState;
            modifiedKeys: commonKeys where not {x ~ y}'[
                originalState commonKeys; currentState commonKeys];
            if[count modifiedKeys;
                .tst.recordDiagnostic[`pollution;`warning;`cleanup;
                    "Suite modified globals";
                    `suite`namespace`members!(.tst.toString title;.tst.toString ns;modifiedKeys)];
                -1 "WARNING: Test '", .tst.toString[title], "' modified globals in ", string[ns], ": ", .tst.toString modifiedKeys;
                { [k; v]
                    viewResult: @[{(1b; view x)}; k; {(0b; x)}];
                    if[not first viewResult; k set v];
                }'[modifiedKeys; originalState modifiedKeys];
                -1 "  -> Restored modified globals in ", string[ns], ".";
            ];
        }[specTitle]'[checkNs; fullSnapshot checkNs];
    ];
    ::
 };

.tst.linuxOpenDescriptors:{[]
    if[not .resq.util.isLinux; :`long$()];
    / Read q's own proc directory with q-native directory enumeration. Calling
    / `system "ls /proc/self/fd"` inspects the helper process, and shell probing
    / once per suite adds minutes to a large run. `key` opens/closes the
    / directory internally and returns only the q process's live descriptors.
    path:hsym `$":/proc/",string[.z.i],"/fd";
    names:string @[key;path;{`symbol$()}];
    $[count names;"J"$names;`long$()]
 };

.tst.captureResourceState:{[]
    ipcHandles:key .z.W;
    if[not .resq.util.isLinux;
        :`osHandles`ipcHandles`fileHandleOffset!(`long$();ipcHandles;0j)];
    osHandles:.tst.linuxOpenDescriptors[];
    cachedOffset:@[get;`.tst.app.resourceFileHandleOffset;{0Nj}];
    if[not null cachedOffset;
        :`osHandles`ipcHandles`fileHandleOffset!(osHandles;ipcHandles;cachedOffset)];
    / q connection-handle integers need not equal Linux descriptor numbers
    / when q owns internal descriptors. A temporary /dev/null handle measures
    / the process-local offset without touching application resources.
    probeHandle:@[hopen;":/dev/null";{[e] -1i}];
    if[probeHandle<0;
        :`osHandles`ipcHandles`fileHandleOffset!(osHandles;ipcHandles;0Nj)];
    withProbe:.tst.linuxOpenDescriptors[];
    added:withProbe except osHandles;
    @[hclose;probeHandle;{}];
    offset:$[1=count added;first[added]-"j"$probeHandle;0Nj];
    .tst.app.resourceFileHandleOffset:offset;
    `osHandles`ipcHandles`fileHandleOffset!(osHandles;ipcHandles;offset)
 };

/ Process-wide handlers and settings a suite can change behind the back of
/ the next one. Only .z.ts used to be watched, and it was "restored" to the
/ identity function when it had not been set at all, which leaves a timer
/ handler installed.
/ Every name in .z that q reads and a program may assign: the message, HTTP,
/ websocket and timer callbacks, the peach handles and the debugger's pair.
/ tests/test_process_state.q holds this list to what q accepts.
.tst.suiteHandlerNames: `.z.ts`.z.pg`.z.ps`.z.po`.z.pc`.z.ph`.z.pp`.z.pm`.z.ac`.z.pw`.z.pi`.z.pq`.z.pd,
    `.z.ws`.z.wo`.z.wc`.z.bm`.z.vs`.z.zd`.z.ex`.z.ey`.z.exit;

/ The session settings q reports back through the system command that sets
/ them: its letter and how a warning names it. One that this q does not
/ report reads as (::) before and after, and is left alone. A listening
/ port (\p) a suite leaves open is also a descriptor, which the handle check
/ reports as a cleanup error before the port is closed here. The random seed
/ (\S) is left out: q reports the seed it was given, and setting that again
/ would restart the sequence.
.tst.suiteSettings: flip `command`shown!flip (
    ("t"; "timer (\\t)");
    ("P"; "display precision (\\P)");
    ("c"; "console size (\\c)");
    ("C"; "HTTP display size (\\C)");
    ("e"; "error trap mode (\\e)");
    ("g"; "garbage collection mode (\\g)");
    ("o"; "UTC offset (\\o)");
    ("p"; "listening port (\\p)");
    ("s"; "number of secondary threads (\\s)");
    ("T"; "client query timeout (\\T)");
    ("W"; "week offset (\\W)");
    ("z"; "date parsing order (\\z)"));

.tst.handlerState:{[name] @[{[n] (1b; get n)}; name; {[e] (0b; ::)}]};

.tst.settingState:{[command] @[system; enlist command; {[e] (::)}]};

/ The argument that sets a value q reported. An unset UTC offset reads as a
/ null, and string gives an empty text for it.
.tst.settingArgument:{[state] " " sv {$[null x; "0N"; string x]} each (), state};

.tst.captureProcessState:{[]
    `handlers`settings!(
        .tst.suiteHandlerNames!.tst.handlerState each .tst.suiteHandlerNames;
        .tst.suiteSettings[`command]!.tst.settingState each .tst.suiteSettings`command)
 };

.tst.restoreProcessState:{[specTitle;orig]
    names: key orig`handlers;
    was: value orig`handlers;
    changed: where not was ~' .tst.handlerState each names;
    if[count changed;
        shown: ", " sv string names changed;
        .tst.recordDiagnostic[`resource;`warning;`cleanup;
            "Suite modified ", shown;
            enlist[`suite]!enlist .tst.toString specTitle];
        -1 "WARNING: Test Suite '", .tst.toString[specTitle], "' modified ", shown, ". Restoring.";
        {[name;state]
            / Put back the handler that was there, or unset one that was not.
            $[first state; name set last state; @[system; "x ", string name; {[e] ::}]];
        }'[names changed; was changed];
        left: (names changed) where not (was changed) ~' .tst.handlerState each names changed;
        if[count left;
            .tst.recordCleanupError[`resource;
                "could not restore ", (", " sv string left), " after suite '", .tst.toString[specTitle], "'"]]];
    {[specTitle;orig;setting]
        command: setting`command;
        was: orig[`settings] command;
        if[was ~ .tst.settingState command; :()];
        -1 "WARNING: Test Suite '", .tst.toString[specTitle], "' changed the ", (setting`shown), ". Restoring.";
        / One setting that q refuses must not keep the others from going back.
        failed: @[{[text] system text; ""}; command, " ", .tst.settingArgument was; {[e] "'", e}];
        if[(count failed) or not was ~ .tst.settingState command;
            .tst.recordCleanupError[`resource;
                "could not restore the ", (setting`shown), " after suite '", .tst.toString[specTitle], "'",
                $[count failed; ": ", failed; ""]]];
    }[specTitle;orig] each .tst.suiteSettings;
 };

.tst.finalizeSpecResources:{[specTitle;origResources;origTs]
    leakedIpc:(key .z.W) except origResources`ipcHandles;
    / Close IPC handles by their native q handle before re-reading Linux file
    / descriptors, so they cannot also be mistaken for leaked file handles.
    if[count leakedIpc;{@[hclose;x;{}]} each leakedIpc];
    leakedOs:$[.resq.util.isLinux;
        .tst.linuxOpenDescriptors[] except origResources`osHandles;
        `long$()];
    offset:origResources`fileHandleOffset;
    if[(count leakedOs) and null offset;
        .tst.recordCleanupError[`resource;
            "could not map leaked Linux descriptors to q handles: ",
            .tst.toString leakedOs]];
    leakedFiles:$[(count leakedOs) and not null offset;leakedOs-offset;`long$()];
    leakedHandles:distinct leakedIpc,leakedFiles;
    if[count leakedHandles;
        .tst.recordDiagnostic[`resource;`warning;`cleanup;
            "Suite leaked handles";
            `suite`handles!(.tst.toString specTitle;leakedHandles)];
        -1 "WARNING: Test Suite '", .tst.toString[specTitle], "' leaked handles: ", .tst.toString leakedHandles;
        { @[hclose;x;{}] } each leakedFiles;
        -1 "  -> Closed leaked handles.";
    ];

    if[count leakedHandles;
        remainingIpc:(key .z.W) except origResources`ipcHandles;
        remainingOs:$[.resq.util.isLinux;
            .tst.linuxOpenDescriptors[] except origResources`osHandles;
            `long$()];
        if[count remainingIpc,remainingOs;
            .tst.recordCleanupError[`resource;
                "handles remained open after suite cleanup: ",
                .tst.toString distinct remainingIpc,remainingOs]];
    ];

    .tst.restoreProcessState[specTitle;origTs];
    ::
 };

.tst.finalizeSpecAfterAll:{[spec]
    if[`afterAll in key spec;
        specTitle: $[`title in key spec; spec`title; `];
        afterAllResult: .tst.runHook spec`afterAll;
        if[not afterAllResult ~ `ok;
            .tst.recordCleanupError[`afterAll;
                "afterAll hook failed for suite '", .tst.toString[specTitle], "': ",
                .tst.toString afterAllResult 1];
        ]];
    ::
 };

/ One finally tail for every recoverable runSpec outcome. Each stage is trapped
/ independently so a broken directory fixture cannot suppress pollution,
/ resource, or registered-cleanup restoration.
.tst.finalizeSpec:{[runCtx;specTitle;pollutionGuard;namespaces;fullSnapshot;origResources;origTs]
    @[.tst.restoreDir; (); {[e]
        .tst.recordCleanupError[`specFinalizer; "restoreDir failed: ", .tst.toString e]}];
    @[.tst.leaveFileContext; (); {[e]
        .tst.recordCleanupError[`specFinalizer; "file database restore failed: ", .tst.toString e]}];
    @[.tst.restoreRuntimeContext; runCtx; {[e]
        .tst.recordCleanupError[`specFinalizer; "runtime context restore failed: ", .tst.toString e]}];
    .[.tst.finalizeSpecPollution; (specTitle;pollutionGuard;namespaces;fullSnapshot); {[e]
        .tst.recordCleanupError[`specFinalizer; "pollution restore failed: ", .tst.toString e]}];
    .[.tst.finalizeSpecResources; (specTitle;origResources;origTs); {[e]
        .tst.recordCleanupError[`specFinalizer; "resource restore failed: ", .tst.toString e]}];
    / Spec-scope cleanups run after handles and global state are restored, so a
    / registered probe/file delete observes the clean post-suite environment.
    hadSpecCleanups: 0 < count @[get; `.tst.specCleanupTasks; {()}];
    @[.tst.runSpecCleanupTasks; (); {[e]
        .tst.recordCleanupError[`specFinalizer; "spec cleanup dispatch failed: ", .tst.toString e]}];
    / Spec cleanups are user code that ran after the restore above.
    if[hadSpecCleanups; .tst.cwdAfterRestore: ""];
    ::
 };

/ Execute the user-visible part of a spec. Cleanup belongs exclusively to the
/ wrapper below; early returns here are therefore safe.
.tst.runSpecBody:{[spec]
    specTitle: $[`title in key spec; spec`title; `];

    / Switch to spec context if defined (default to root)
    ctx: $[`namespace in key spec; spec`namespace; `context in key spec; spec`context; `.`];
    if[ctx ~ `; ctx: `.`];
    .tst.context: ctx;
    system "d ", string ctx;
    if[`tstPath in key spec; .tst.tstPath: spec`tstPath];

    / Set current context for stack traces.
    .tst.currentContext[`file]: .tst.toString .tst.tstPath;
    .tst.currentContext[`suite]: .tst.toString specTitle;

    / If halting prior to running, skip hooks/expectations. The wrapper still
    / executes the same finalizer as every other path.
    if[.tst.halt; :spec];

    / Run suite-level beforeAll hook (once per spec, before any expectation).
    / The hook is user code and may change directory: forget the directory
    / runSpec remembered for the first expectation.
    if[`beforeAll in key spec; .tst.cwdAfterRestore: ""];
    beforeAllResult: $[`beforeAll in key spec; .tst.runHook spec`beforeAll; `ok];
    / Mocks installed by beforeAll stay for every test of the suite.
    if[beforeAllResult ~ `ok; .tst.captureSuiteMocks[]];

    if[not beforeAllResult ~ `ok;
        / beforeAll threw: do NOT run expectations. Synthesize a single error
        / expectation (same shape as injectLoadErrors) and route it through the
        / normal expecRan callback so it lands in .resq.state.results and fails.
        errText: .tst.toString beforeAllResult 1;
        syntheticExpec: `desc`type`time`result`errorText`failures`code`before`after`assertsRun!(
            "beforeAll hook failed";
            `test;
            0Nn;
            `error;
            errText;
            enlist errText;
            {}; {}; {};
            0i
        );
        .tst.callbacks.expecRan[spec; syntheticExpec];
        spec[`expectations]: enlist syntheticExpec;
        spec[`result]: `fail;
        :spec;
    ];

    / Run Expectations
    / UI tests store tests in `expectations`, simple tests in `code`
    exList: $[`expectations in key spec; spec`expectations; spec`code];

    / Clean up list (ensure it is a list of objects)
    t: type exList;
    if[98h = t;
        exList: $[0 = count exList; (); {[tbl; idx] tbl idx}[exList] each til count exList];
        t: type exList;
    ];
    if[not t in 0 98h; exList: enlist exList];
    / Remove null expectations
    exList: exList where not (::)~/: exList;

    / Per-suite testOnly focus: if any expectation is focused, convert the rest
    / to skipped (they flow through runExpec's terminal skip path unchanged).
    exList: .tst.applyTestOnlyFocus[specTitle; exList];
    orderStream:"expectations/",.tst.repoRelativePath[.tst.currentContext`file],"/",
        .tst.toString specTitle;
    exList:.tst.orderItems[exList;orderStream];

    res: {[s; ex]
        / Told to stop: the tests not yet started are left alone.
        if[.resq.util.runInterrupted[]; .tst.halt: 1b];
        if[.tst.halt; :(::)];
        ran:.tst.runExpec[s; ex];
        / Here and not in the expectation's own teardown: a test that runs an
        / expectation of its own (.tst.runExpec) keeps what it set until it ends.
        @[.tst.restoreRunSettings; (); {}];
        ran}[spec] each exList;
    / Remove skipped expectations (halt)
    res: res where not (::)~/: res;

    / Set spec result
    specResult: $[count res; $[all (.tst.normalizeResultStatus each res[;`result]) in `pass`skip`pending; `pass; `fail]; `pass];
    spec[`expectations]: res;
    spec[`result]: specResult;

    if[.tst.halt; :spec];

    spec
 };

/ Consume the tagged runSpecBody outcome explicitly. The previous trailing
/ defensive expression was easy to read as a discarded projection and had no
/ direct contract test; one path returns the completed spec, the other rethrows
/ the original framework error.
.tst.consumeRunSpecOutcome:{[outcome]
    if[not first outcome; :last outcome];
    originalError:last outcome;
    'originalError
 };

/ Lifecycle wrapper: snapshot once, execute under a structural outcome tag,
/ always finalize, then preserve the original result or re-signal the original
/ exception for runDiscoveredSpecs to turn into a canonical error row.
.tst.runSpec:{[spec]
    runCtx: .tst.captureRuntimeContext[];
    / Only framework code runs before the first expectation's capture (unless
    / a beforeAll hook does; runSpecBody forgets this then), so the directory
    / just read stays valid for it.
    .tst.cwdAfterRestore: .tst.toString runCtx`cwd;
    specTitle: $[`title in key spec; spec`title; `];
    specNs: $[`namespace in key spec; spec`namespace; `];
    pollutionGuard: $[`pollutionGuard in key `.tst.app; .tst.app.pollutionGuard; 1b];
    namespaces: $[pollutionGuard; .tst.pollutionWatchedNamespaces specNs; `symbol$()];
    fullSnapshot: $[pollutionGuard;
        namespaces!.tst.snapshotNamespaceValues each namespaces;
        ()!()];
    origResources:.tst.captureResourceState[];
    origTs: .tst.captureProcessState[];
    runAfterAll: not .tst.halt;
    .tst.beginSuiteMocks[];
    / A database the suite's file loaded at its top: see lib/fixture.q.
    @[.tst.enterFileContext; spec; {[err]
        .tst.recordCleanupError[`specFinalizer;
            "the database loaded by the test file could not be entered: ", .tst.toString err]}];

    runOutcome: @[{[s] (0b; .tst.runSpecBody s)}; spec; {[err] (1b; err)}];
    / Framework faults must not leak the last test's attribution into afterAll
    / or the suite finalizer. Normal attempts already clear this boundary.
    .tst.coverageEndAttempt[];
    if[runAfterAll;
        @[.tst.finalizeSpecAfterAll; spec; {[err]
            .tst.recordCleanupError[`specFinalizer;
                "afterAll dispatch failed: ", .tst.toString err]}]];
    / afterAll still saw the suite's mocks; now they go, and only they.
    @[.tst.releaseSuiteMocks; ::; {[err]
        .tst.recordCleanupError[`specFinalizer;
            "suite mock restore failed: ", .tst.toString err]}];
    .tst.finalizeSpec[
        runCtx;specTitle;pollutionGuard;namespaces;fullSnapshot;origResources;origTs];
    .tst.consumeRunSpecOutcome runOutcome
 };

/ Per-expectation callback. Records the result row in .resq.state.results
/ and bumps the per-status counters. Honours failFast (stop run) and
/ failHard (set .tst.halt so subsequent specs short-circuit too).
.tst.callbacks.expecRan:{[s;e]
    .[{[s;e]
        r: e[`result];
        status: .tst.normalizeResultStatus r;
        / expectationsRan tracks expectations that actually EXECUTED. A skip or
        / pending expectation did not run, so it must NOT bump this counter --
        / otherwise an all-skip suite looks like it ran tests and green-washes
        / under -strict (see .tst.runAllPhase.applyStrictMode). The audit line
        / labels this value "Expectations executed", matching this semantics.
        if[status in `pass`fail`error; .tst.app.expectationsRan+: 1];
        if[status ~ `pass;  .tst.app.expectationsPassed+: 1];
        if[status ~ `fail;  .tst.app.expectationsFailed+: 1];
        if[status ~ `error; .tst.app.expectationsErrored+: 1];

        messageText: $[status ~ `pass; "";
                       status in `skip`pending; $[`skipReason in key e; .tst.toString e`skipReason; .tst.toString e`desc];
                       0 < count e[`failures]; e[`failures];
                       e[`errorText]];

        toSym: {`$ .tst.toString x};
        dur: `timespan$ first e[`time];
        fileText: .tst.repoRelativePath $[`tstPath in key s; .resq.util.pathToString s`tstPath; ""];
        namespaceText: $[`namespace in key e; .tst.toString e`namespace;
                         `namespace in key s; .tst.toString s`namespace;
                         ""];
        if[namespaceText like ".sandbox_*";namespaceText:""];
        specTags: $[`tags in key s; (),s`tags; ()];
        expecTags: $[`tags in key e; (),e`tags; ()];
        rowTags: distinct specTags, expecTags;
        sourceLine: $[`line in key e; "i"$e`line; 0Ni];
        baseRow:`suite`description`status`message`time`startedAt`finishedAt`failures`assertsRun`file`line`namespace`tags`output!(
            toSym s[`title];toSym e[`desc];status;messageText;dur;
            $[`startedAt in key e;e`startedAt;(::)];
            $[`finishedAt in key e;e`finishedAt;(::)];
            $[`failures in key e;e`failures;()];
            $[`assertsRun in key e;e`assertsRun;0i];
            fileText;sourceLine;namespaceText;rowTags;"");
        telemetry:.tst.expectationTelemetry[s;e;fileText];
        toInsert:.tst.oneResultTable baseRow,telemetry;
        / Keep a perf block's measurement. runners[`perf] stores it on the
        / expectation as `perf (time/space stats from benchmark.measureOpts) but
        / nothing downstream read it, so a passing benchmark reported nothing at
        / all and only a breached budget ever surfaced a number.
        if[`perf in key e;
            if[99h=type e`perf;
                perfRecord:.tst.performanceRecord first .tst.resultRows toInsert;
                .tst.app.perfResults:.tst.app.perfResults upsert perfRecord];
        ];

        / Defensive: re-initialise the results table if something clobbered it.
        if[not 98h = type .resq.state.results;
            .resq.state.results: .resq.state.emptyResults[];
        ];
        .resq.state.results: .resq.state.results upsert toInsert;

        / failFast / failHard escapes.
        isFail: not r ~ `pass;
        testIdentity:.tst.expectationTestId[s;e];
        if[isFail and 1b~@[get;`.tst.app.quarantineNonBlocking;0b];
            if[.tst.activeQuarantine testIdentity;isFail:0b]];
        shouldHalt: (1b ~ .tst.app.failFast) or (1b ~ .tst.app.failHard);
        if[shouldHalt and isFail;
            -1 "!!! HALTING FAILURE !!!";
            -1 "Suite: ", .tst.toString s[`title];
            -1 "Desc:  ", .tst.toString e[`desc];
            -1 "Error: ", .tst.toString messageText;
            / Both modes stop scheduling further expectations; cleanup runs,
            / and the run reports what it did. failHard also stages the
            / failing test again for a person to debug (stageBadExpec). With
            / -exit, fail-fast used to end q here: no report, no cleanup, and
            / the launcher took it for an exit behind resQ's back.
            .tst.halt:1b;
        ];
    };
    (s;e);
    / q calls a trap handler with the error alone, so bind the arguments first.
    / A nested qspec-style .tst.runExpec[();e] passes no spec; there is nothing
    / to record it under, so that case stays silent as it always was.
    {[args; err]
        spec: first args;
        expec: last args;
        if[99h = type spec;
            -1 "ERROR: expecRan failed for suite ", .tst.toString spec`title, " / desc ", .tst.toString expec`desc, ": ", .tst.toString err];
        :()
    }[(s;e);]]
 };

/ ----------------------------------------------------------------------------
/ runAll phases. Each phase is independently testable and called in sequence
/ by .tst.runAll. They share state through .tst.app.* and .resq.state.* --
/ no phase returns into the next; ordering is the contract.
/ ----------------------------------------------------------------------------

/ Reset per-run mutable state. Sets defensive defaults for any .tst.app key
/ a downstream phase reads, then captures the base directory so output paths
/ survive a test that changes CWD mid-run.
.tst.runAllPhase.initRun:{[]
    if[not `failFast in key `.tst.app; .tst.app.failFast: 0b];
    if[not `failHard in key `.tst.app; .tst.app.failHard: 0b];
    if[not `exit in key `.tst.app; .tst.app.exit: 0b];
    if[not `describeOnly in key `.tst.app; .tst.app.describeOnly: 0b];
    if[not `pollutionGuard in key `.tst.app; .tst.app.pollutionGuard: 1b];

    .tst.app.allSpecs: ();
    .tst.app.results: ();
    .tst.app.expectationsRan: 0;
    .tst.app.expectationsPassed: 0;
    .tst.app.expectationsFailed: 0;
    .tst.app.expectationsErrored: 0;
    .tst.app.discoveredFiles: ();
    .tst.app.allDiscoveredFiles: ();
    .tst.app.emptyShard: 0b;
    .tst.app.shardAllFileCount: 0j;
    .tst.app.shardSelectedFileCount: 0j;
    .tst.app.shardAllUnitCount:0j;
    .tst.app.shardSelectedUnitCount:0j;
    .tst.app.executionInventory:();
    .tst.app.selectedExecutionIds:();
    .tst.app.rerunMode: `all;
    .tst.app.rerunApplied: 0b;
    .tst.app.lastFailedElsewhere: 0b;
    .tst.app.priorFailedCount: 0j;
    .tst.app.selectedTestCount: 0j;
    .tst.app.loadedFiles: ();
    .tst.app.emptyFiles: ();
    .tst.app.executionState: `notStarted;
    .tst.app.executionIncompleteReason:"";
    .tst.app.canonicalRunSnapshot:()!();
    / First: relative paths below (a benchmark baseline, for one) resolve
    / against it. It is the start directory, or the directory of a resq.json
    / found above it.
    .tst.app.baseDir: .tst.projectDir[];
    .tst.app.declaredInsideTests: ();
    .tst.app.snapshotDeclarations:();
    .tst.app.snapshotInventory:.tst.emptySnapshotInventory 0b;
    .tst.app.benchmarkEnvironment:()!();
    .tst.app.benchmarkAnalysis:.tst.emptyBenchmarkAnalysis 0b;
    .tst.beginRunMetadata[];
    .tst.loadFlakeState[];
    .tst.loadRerunState[];
    configWarnings:@[get;`.resq.config.validationWarnings;{()}];
    if[count configWarnings;
        {.tst.recordDiagnostic[`configuration;`warning;`configuration;x;()!()]} each configWarnings];
    .tst.app.loadErrors: flip `file`error`type!(`symbol$(); (); `symbol$());
    .tst.app.cleanupErrors: ();
    .tst.app.perfResults: .tst.app.emptyPerfResults[];
    .tst.app.interrupted: 0b;
    .tst.halt: 0b;
    .tst.assertState: .tst.defaultAssertState;
    .tst.pendingBacktrace: "";
    .tst.pendingErrorDetail: ()!();
    .tst.suppressAssertionDiff: 1b ~ @[get; `.tst.app.passOnly; 0b];
    if[`testDeps in key `.resq; .resq.testDeps: ()!()];

    / On non-Linux, per-spec leak detection only sees IPC handles (.z.W),
    / not file descriptors. Warn once per session if we are using the fallback.
    if[(not .resq.util.isLinux) and (not .tst.app.quiet) and not `handleWarnPrinted in key `.tst.app;
        -1 "NOTE: file-handle leak detection requires Linux /proc; on this OS only IPC handles (.z.W) are tracked.";
        .tst.app.handleWarnPrinted: 1b;
    ];

    .resq.state.results: .resq.state.emptyResults[];
    .tst.callbacks.descLoaded: {[specObj] .tst.app.allSpecs,: enlist specObj};
 };

/ Apply runSpecs / excludeSpecs / tagFilter / excludeTagFilter to the
/ loaded spec list. failHard is also propagated into each spec dict here
/ so individual expecs can see it without re-reading .tst.app.
.tst.orderSpecsByFile:{[specs]
    if[2>count specs;:specs];
    paths:{[s].tst.toString $[`tstPath in key s;s`tstPath;""]} each specs;
    groupPaths:distinct paths;
    groups:{[allSpecs;allPaths;p]
        / keyed by the path inside the project, so a seed gives the same order
        / in every checkout
        .tst.orderItems[allSpecs where allPaths~\:p;"specs/",.tst.repoRelativePath p]
    }[specs;paths;] each groupPaths;
    raze groups
 };

/ Turn the post-filter discovery model into stable, body-free identities. A
/ declarative case has a unique execution ID while retaining its parent test ID;
/ dynamic parametrize/forall expectations remain one atomic test identity.
.tst.executionInventoryEntry:{[spec;expec]
    file:.tst.repoRelativePath $[`tstPath in key spec;spec`tstPath;""];
    suite:.tst.toString $[`title in key spec;spec`title;""];
    testId:.tst.expectationTestId[spec;expec];
    caseId:.tst.expectationCaseId[spec;expec];
    executionId:$[count caseId;caseId;testId];
    specTags:$[`tags in key spec;(),spec`tags;()];
    expecTags:$[`tags in key expec;(),expec`tags;()];
    `executionId`testId`caseId`file`suite`description`line`kind`parameters`tags`testShardKey`caseShardKey`shardable!(
        executionId;testId;caseId;file;suite;.tst.toString expec`desc;
        "j"$$[`line in key expec;expec`line;0Nj];
        $[`type in key expec;expec`type;`test];
        $[`case~$[`type in key expec;expec`type;`test];expec`parameters;()!()];
        distinct specTags,expecTags;
        testId;executionId;1b)
 };

.tst.executionInventoryForSpecs:{[specs]
    groups:{[s]
        expecs:.tst.rerunExpectations s;
        $[count expecs;.tst.executionInventoryEntry[s;] each expecs;()]
    } each specs;
    raze {.tst.eventRows x} each groups
 };

/ Stable-ID hashing makes test/case assignment independent of which files a
/ process loaded. That property is what lets per-file isolation compose with a
/ global test/case shard without shipping executable q objects between parents
/ and children.
.tst.shardBucket:{[identity;shardCount]
    if[shardCount<=1;:0j];
    chars:"j"$"c"$.tst.toString identity;
    "j"$(sum chars*1+til count chars) mod shardCount
 };

.tst.shardExpectationSelected:{[unit;index;shardCount;spec;expec]
    if[unit~`file;:1b];
    shardKey:$[unit~`test;
        .tst.expectationTestId[spec;expec];
        [cid:.tst.expectationCaseId[spec;expec];
         $[count cid;cid;.tst.expectationTestId[spec;expec]]]];
    index=.tst.shardBucket[shardKey;shardCount]
 };

.tst.shardOneSpec:{[unit;index;shardCount;spec]
    expecs:.tst.rerunExpectations spec;
    if[0=count expecs;:spec];
    mask:.tst.shardExpectationSelected[unit;index;shardCount;spec;] each expecs;
    spec[`expectations]:expecs where mask;
    spec
 };

.tst.applyExecutionSharding:{[specs]
    unit:@[get;`.tst.app.shardUnit;`file];
    index:"j"$@[get;`.tst.app.shardIndex;0j];
    shardCount:"j"$@[get;`.tst.app.shardCount;1j];
    inventory:.tst.executionInventoryForSpecs specs;
    inventoryRows:.tst.eventRows inventory;
    executionIds:.tst.toString each {x`executionId} each inventoryRows;
    if[count[executionIds]<>count distinct executionIds;
        unique:distinct executionIds;
        dup:first unique where 1<{[ids;id]sum ids~\:id}[executionIds;] each unique;
        / Name the tests, not only the hash: the reader has to find them.
        clash:inventoryRows where executionIds~\:dup;
        named:"; " sv {[r] .tst.toString[r`file],": suite \"",.tst.toString[r`suite],
            "\", test \"",.tst.toString[r`description],"\" (line ",string[r`line],")"} each clash;
        '"Duplicate executable test/case identity: ",dup," (",named,
          "). Suite and test descriptions and declarative case positions must be unique within a file."];
    .tst.app.executionInventory:inventory;
    shardKeys:$[unit~`test;
        distinct .tst.toString each {x`testShardKey} each inventoryRows;
        unit~`case;
          distinct .tst.toString each {x`caseShardKey} each inventoryRows;
        .tst.repoRelativePath each @[get;`.tst.app.allDiscoveredFiles;{()}]];
    selectedKeys:$[unit~`file;
        .tst.repoRelativePath each @[get;`.tst.app.discoveredFiles;{()}];
        shardKeys where index=.tst.shardBucket[;shardCount] each shardKeys];
    .tst.app.shardAllUnitCount:"j"$count shardKeys;
    .tst.app.shardSelectedUnitCount:"j"$count selectedKeys;
    if[not unit~`file;
        specs:.tst.shardOneSpec[unit;index;shardCount;] each specs;
        specs:specs where 0<count each .tst.rerunExpectations each specs];
    / File sharding leaves every spec's expectations unchanged, so the
    / selected inventory is the one already built.
    selectedInventory:$[unit~`file;inventory;.tst.executionInventoryForSpecs specs];
    .tst.app.selectedExecutionIds:.tst.toString each
        {x`executionId} each .tst.eventRows selectedInventory;
    .tst.app.emptyShard:(0<count shardKeys) and 0=count selectedKeys;
    .tst.app.selectedTestCount:"j"$count selectedInventory;
    specs
 };

.tst.runAllPhase.filterSpecs:{[]
    if[0 = count .tst.app.allSpecs; :()];
    if[1b ~ .tst.app.failHard; .tst.app.allSpecs[; `failHard]: 1b];
    / Match qspec: perf expectations are opt-in and disappear from the run
    / unless -perf/-performance (or runPerformance:true) was selected.
    specKeys: $[98h = type .tst.app.allSpecs;
                cols .tst.app.allSpecs;
                key first .tst.app.allSpecs];
    if[(not 1b ~ .tst.app.runPerformance) and `expectations in specKeys;
        .tst.app.allSpecs[; `expectations]: {
            expecs:x;
            if[98h = type expecs;
                :expecs where not expecs[`type] = `perf];
            expecs where not {`perf ~ x`type} each expecs
        } each .tst.app.allSpecs[; `expectations];
    ];
    if[0 <> count .tst.app.excludeSpecs;
        .tst.app.allSpecs: .tst.app.allSpecs where not (or) over .tst.app.allSpecs[; `title] like/: .tst.app.excludeSpecs
    ];
    if[0 <> count .tst.app.runSpecs;
        .tst.app.allSpecs: .tst.app.allSpecs where (or) over .tst.app.allSpecs[; `title] like/: .tst.app.runSpecs
    ];
    if[`tagFilter in key .tst.app;
        if[0 < count .tst.app.tagFilter;
            .tst.app.allSpecs: .tst.app.allSpecs where
                {[spec;tags] any tags in $[`tags in key spec; spec`tags; ()]}[; .tst.app.tagFilter] each .tst.app.allSpecs
        ]
    ];
    if[`excludeTagFilter in key .tst.app;
        if[0 < count .tst.app.excludeTagFilter;
            .tst.app.allSpecs: .tst.app.allSpecs where
                {[spec;tags] not any tags in $[`tags in key spec; spec`tags; ()]}[; .tst.app.excludeTagFilter] each .tst.app.allSpecs
        ]
    ];
    if[1b~@[get;`.tst.app.randomOrder;0b];
        specsList:$[98h=type .tst.app.allSpecs;
            {[tbl;idx] tbl idx}[.tst.app.allSpecs] each til count .tst.app.allSpecs;
            .tst.app.allSpecs];
        / Preserve randomized FILE groups so isolated and in-process runs replay
        / the same sequence; suites are permuted independently within each file.
        .tst.app.allSpecs:.tst.orderSpecsByFile specsList;
    ];
    specsList:$[98h=type .tst.app.allSpecs;
        {[tbl;idx]tbl idx}[.tst.app.allSpecs] each til count .tst.app.allSpecs;
        .tst.app.allSpecs];
    specsList:.tst.applyRerunSelection specsList;
    .tst.app.allSpecs:.tst.applyExecutionSharding specsList;
 };

/ Iterate the filtered spec list, running each via .tst.runSpec inside a
/ per-spec error trap so a crashing spec does not abort the rest of the run.
/ In describeOnly mode, leave specs untouched (no execution).
.tst.runAllPhase.runDiscoveredSpecs:{[]
    .tst.app.executionState: `running;
    specsList: $[98h = type .tst.app.allSpecs;
                 {[tbl; idx] tbl idx}[.tst.app.allSpecs] each til count .tst.app.allSpecs;
                 .tst.app.allSpecs];
    .tst.app.results: $[1b ~ .tst.app.describeOnly;
        specsList;
        {[spec]
            @[.tst.runSpec; spec; {[s; err]
                -1 "ERROR running spec: ", .tst.toString s[`title], ": ", .tst.toString err;
                / Record a result row, the same way the beforeAll failure path
                / does. Without one the spec contributes nothing: a throwing
                / before[]/after[] produced "0 total tests" and an EMPTY
                / <testsuites></testsuites>, so a pipeline reading the report saw
                / no tests and no failures. The exit code was the only signal.
                errText: .tst.toString err;
                syntheticExpec: `desc`type`time`result`errorText`failures`code`before`after`assertsRun!(
                    "spec failed to run";
                    `test;
                    0Nn;
                    `error;
                    errText;
                    enlist errText;
                    {}; {}; {};
                    0i
                );
                .tst.callbacks.expecRan[s; syntheticExpec];
                s[`expectations]: enlist syntheticExpec;
                s[`result]: `fail;
                s
            }[spec;]]
        } each specsList
    ];
 };

/ Synthesize FILE_LOAD_ERROR pseudo-specs for any test files that failed
/ to load. Surfaces load failures in both the text reporter and XML output.
.tst.runAllPhase.injectLoadErrors:{[]
    if[0 = count .tst.app.loadErrors; :()];
    {[err]
        .tst.recordDiagnostic[`loading;`error;`loading;err`error;
            `file`errorType!(.tst.repoRelativePath err`file;err`type)];
        / A discovery error identifies a directory, outside the test-file manifest.
        baseRow:`suite`description`status`message`time`failures`assertsRun`file`line`namespace`tags`output`kind!(
            `FILE_LOAD_ERROR;err`file;`error;err`error;0Nn;enlist err`error;0i;
            $[err[`type]~`discovery;"";.resq.util.pathToString err`file];0Ni;"";`symbol$();"";`load);
        toInsert:.tst.oneResultTable baseRow;
        `.resq.state.results upsert toInsert;

        syntheticExpec: `desc`type`time`result`errorText`failures`code`before`after`assertsRun!(
            "File: ", string err`file;
            `test;
            0Nn;
            `fileLoadError;
            err`error;
            enlist err`error;
            {}; {}; {};
            0
        );
        syntheticSpec: `title`expectations!(`FILE_LOAD_ERROR; enlist syntheticExpec);
        .tst.app.results,: enlist syntheticSpec;
    } each .tst.app.loadErrors;
 };

/ Under -strict, a run where no expectation actually EXECUTED becomes a
/ failure. expectationsRan now counts only EXECUTED expectations (skips and
/ pendings no longer bump it -- see expecRan above), so an all-skip suite
/ correctly reports 0 here and fails loudly instead of green-washing. Insert
/ a synthetic row so the failure is visible in the results table and
/ propagates through computePassed.
/ Under -strict, a test that PASSED while running zero assertions is a failure.
/ A `should` block's return value is ignored, so a bare expression
/ (`0 < count warnings;`) is a value the block discards rather than a check, and
/ the test passes however broken the code beneath it is. -strict already means
/ "a run that verified nothing must not pass"; this applies the same rule per
/ test instead of only to the run as a whole. Without -strict these are reported
/ by the text reporter but do not fail the run.
.tst.runAllPhase.applyStrictAssertions:{[]
    if[not .tst.app.strict; :()];
    if[0 = count .resq.state.results; :()];
    r: .resq.state.results;
    silent: where (r[`status] = `pass) and 0 = r`assertsRun;
    if[0 = count silent; :()];
    testMsg: "Test passed without running any assertion (-strict). A bare expression is not a check: wrap it as must[cond; \"message\"].";
    perfMsg: "Performance block checked nothing (-strict): give it a maxTime or maxSpace budget, or assert in its body.";
    msgs: {[t;p;k] $[k~`perf;p;t]}[testMsg;perfMsg] each $[`kind in cols r; r[`kind] silent; count[silent]#`test];
    / Rewrite the offending rows in place so each keeps its own suite and
    / description rather than collapsing into one synthetic failure. Columns are
    / rebuilt explicitly: a table amend over several row indices needs the
    / replacement to conform per row, so each value is repeated count[silent] times.
    st: r`status;   st[silent]: `fail;
    ms: r`message;  ms[silent]: msgs;
    fl: r`failures; fl[silent]: enlist each msgs;
    r[`status]: st; r[`message]: ms; r[`failures]: fl;
    .resq.state.results: r;
 };

.tst.runAllPhase.applyStrictMode:{[]
    .tst.runAllPhase.applyStrictAssertions[];
    / An isolated -last-failed pass can legitimately select nothing in one
    / file. The parent decides whether the full selection needs to run.
    if[(1b~@[get;`.tst.app.isolateChild;0b]) and .tst.lastFailedSelects[];:()];
    if[1b~@[get;`.tst.app.emptyShard;0b];:()];
    if[not (.tst.app.strict and 0 = .tst.app.expectationsRan); :()];
    baseRow:`suite`description`status`message`time`failures`assertsRun`kind!(
        `STRICT_MODE_FAILURE;`NO_TESTS_FOUND;`error;
        "Strict mode enabled but no tests were executed (skipped tests do not count under -strict).";
        0Nn;enlist "No tests were executed (skipped tests do not count under -strict).";0i;`framework);
    toInsert:.tst.oneResultTable baseRow;
    `.resq.state.results upsert toInsert;
 };

/ Convert every recorded teardown/cleanup failure into an ordinary error row.
/ Called only after finalCleanup, so late session-fixture and restore errors are
/ included in both exit status and machine-readable reports.
.tst.runAllPhase.injectCleanupErrors:{[]
    records: @[get; `.tst.app.cleanupErrors; {()}];
    if[0 = count records; :()];
    {[rec]
        suiteText: $[`suite in key rec; .tst.toString rec`suite; ""];
        testText: $[`test in key rec; .tst.toString rec`test; ""];
        scopeText: $[`scope in key rec; .tst.toString rec`scope; "cleanup"];
        messageText: $[`message in key rec; .tst.toString rec`message; "Cleanup failed"];
        sourcePath: $[`file in key rec; .resq.util.pathToString rec`file; ""];
        .tst.recordDiagnostic[`cleanup;`error;`cleanup;messageText;rec];
        suiteSym: `$ $[count suiteText; suiteText; "CLEANUP_ERROR"];
        descSym: `$ "cleanup [",scopeText,"]",$[count testText; " after ",testText; ""];
        baseRow:`suite`description`status`message`time`failures`assertsRun`file`kind`diagnostics!(
            suiteSym;descSym;`error;messageText;0Nn;enlist messageText;0i;sourcePath;
            `cleanup;enlist `type`severity`phase`message`data!(
                `cleanup;`error;`cleanup;messageText;rec));
        toInsert:.tst.oneResultTable baseRow;
        `.resq.state.results upsert toInsert;
      } each records;
    / Injection is a drain operation. Clearing only after every row was added
    / keeps a mid-injection error diagnosable while preventing duplicate rows
    / if a caller invokes this phase again.
    .tst.app.cleanupErrors: ();
 };

/ Turn an unexpected framework-phase exception into the same canonical result
/ contract as a test error. The runner must never print an exception and then
/ leave machine reporters (or the process exit status) green.
.tst.runAllPhase.recordFrameworkError:{[phase;err]
    / Self-contained on purpose. This runs when something in the framework is
    / already wrong, outside the phase trap: if it relied on a helper that
    / was the thing broken, q died here and the run ended with no report.
    / Strings and symbols need no helper. Anything else goes through the
    / framework's renderer, trapped, and must come back as text.
    plain: {[v]
        if[10h = type v; :v];
        if[-10h = type v; :enlist v];
        if[-11h = type v; :string v];
        shown: @[.tst.toString; v; {[e] "?"}];
        $[10h = type shown; shown; "?"]};
    phaseText: plain phase;
    errText: plain err;
    messageText: "Framework phase '",phaseText,"' failed: ",errText;
    -1 "ERROR: ",messageText;
    .tst.app.passed: 0b;
    recorded: @[.tst.runAllPhase.recordFrameworkErrorRow; (phase;phaseText;errText;messageText); {[e] 0b}];
    if[not 1b ~ recorded;
        -1 "ERROR: the framework error above could not be added to the results; the run fails without it."];
 };

.tst.runAllPhase.recordFrameworkErrorRow:{[args]
    phase: args 0; phaseText: args 1; errText: args 2; messageText: args 3;
    .tst.recordDiagnostic[`framework;`error;phase;messageText;
        enlist[`error]!enlist errText];
    baseRow:`suite`description`status`message`time`failures`assertsRun`kind`diagnostics!(
        `RESQ_FRAMEWORK_ERROR;`$phaseText;`error;messageText;0Nn;enlist messageText;
        0i;`framework;enlist `type`severity`phase`message`data!(
            `framework;`error;phase;messageText;enlist[`error]!enlist errText));
    toInsert:.tst.oneResultTable baseRow;
    `.resq.state.results upsert toInsert;
    .tst.app.passed: 0b;
    .tst.app.executionIncompleteReason:phaseText;
    1b
 };

/ Aggregate per-spec results into the global pass/fail bit. Any load error
/ forces failure. An empty shard may complete successfully.
.tst.runAllPhase.computePassed:{[]
    rows:.tst.resultRows .resq.state.results;
    .tst.app.passed:(0=count .tst.app.loadErrors) and
        $[count rows;not any .tst.rowBlocksRun each rows;
          1b~@[get;`.tst.app.emptyShard;0b]];
 };

/ Coverage report writers. Skipped entirely unless -cov / -coverage was
/ set. Both LCOV and HTML are individually trapped so a failure in one
/ does not block the other.
.tst.coverageGateDecision:{[summary;minimum]
    emptyDecision: `measurable`basis`percent`hit`found`minimum`passed!(
        0b; "functions"; 0f; 0j; 0j; minimum; 0b);
    if[not 99h = type summary; :emptyDecision];
    requiredKeys: `functionsFound`functionsHit`functionPercent;
    if[not all requiredKeys in key summary; :emptyDecision];

    foundCount: `long$summary`functionsFound;
    if[0 >= foundCount; :emptyDecision];
    hitCount: `long$summary`functionsHit;
    percentValue: `float$summary`functionPercent;
    `measurable`basis`percent`hit`found`minimum`passed!(
        1b;
        "functions";
        percentValue;
        hitCount;
        foundCount;
        minimum;
        percentValue >= minimum)
 };

.tst.coverageMetricDecision:{[summary;basis;foundKey;hitKey;percentKey;minimum]
    emptyDecision:`measurable`basis`percent`hit`found`minimum`passed!(
        0b;basis;0f;0j;0j;minimum;0b);
    if[not 99h=type summary;:emptyDecision];
    if[not all (foundKey;hitKey;percentKey) in key summary;:emptyDecision];
    foundCount:`long$summary foundKey;
    if[foundCount<=0;:emptyDecision];
    hitCount:`long$summary hitKey;
    percentValue:`float$summary percentKey;
    `measurable`basis`percent`hit`found`minimum`passed!(
        1b;basis;percentValue;hitCount;foundCount;minimum;percentValue>=minimum)
 };

/ Evaluate the independent coverage dimensions. A line threshold over a
/ partial statement denominator is rejected unless the user explicitly accepts
/ that weaker contract with -cov-allow-partial. Branch thresholds always fail
/ closed on a partial site denominator: unlike derived lines, there is no honest
/ branch percentage when some eligible conditions could not carry probes.
.tst.coverageGateEvaluation:{[summary]
    legacyMin:@[get;`.tst.app.coverageMin;0];
    functionMin:max legacyMin,@[get;`.tst.app.coverageFunctionMin;0];
    lineMin:@[get;`.tst.app.coverageLineMin;0];
    completeMin:@[get;`.tst.app.coverageCompletenessMin;0];
    branchMin:@[get;`.tst.app.coverageBranchMin;0];
    branchCompleteMin:@[get;`.tst.app.coverageBranchCompletenessMin;0];
    allowPartial:1b~@[get;`.tst.app.allowPartialLineCoverage;0b];
    functionGate:.tst.coverageGateDecision[summary;functionMin];
    lineGate:.tst.coverageMetricDecision[
        summary;"measured_lines";`linesFound;`linesHit;`linePercent;lineMin];
    completeGate:.tst.coverageMetricDecision[
        summary;"statement_instrumentation";`statementFunctionsEligible;
        `statementFunctionsInstrumented;`statementInstrumentationPercent;completeMin];
    branchGate:.tst.coverageMetricDecision[
        summary;"branches";`branchesFound;`branchesHit;`branchPercent;branchMin];
    branchCompleteGate:.tst.coverageMetricDecision[
        summary;"branch_instrumentation";`branchSitesEligible;
        `branchSitesInstrumented;`branchInstrumentationPercent;branchCompleteMin];
    stmtMode:1b~$[`statementMode in key summary;summary`statementMode;0b];
    if[not stmtMode;completeGate[`measurable]:0b;completeGate[`passed]:0b];
    partial:stmtMode and (not 1b~$[`statementInstrumentationComplete in key summary;
        summary`statementInstrumentationComplete;0b]);
    branchMode:1b~$[`branchMode in key summary;summary`branchMode;0b];
    if[not branchMode;
        branchGate[`measurable]:0b;branchGate[`passed]:0b;
        branchCompleteGate[`measurable]:0b;branchCompleteGate[`passed]:0b];
    partialBranches:branchMode and
        (not 1b~$[`branchInstrumentationComplete in key summary;
            summary`branchInstrumentationComplete;0b]);
    errors:();
    if[99h=type summary;
        if[(`sourceParseComplete in key summary) and not 1b~summary`sourceParseComplete;
            parseDiagnostics:$[`sourceParseDiagnostics in key summary;
                summary`sourceParseDiagnostics;()];
            errors,:enlist "Coverage source parsing was incomplete (",
                string[count parseDiagnostics],
                " diagnostic(s)); coverage gates fail closed. See coverage.json."]];
    if[not functionGate`measurable;
        errors,:enlist "Coverage measured no executable functions."];
    if[(functionGate`measurable) and not functionGate`passed;
        errors,:enlist "Function coverage ",string[functionGate`percent],
            "% is below required minimum ",string[functionMin],"% (",
            string[functionGate`hit],"/",string[functionGate`found]," functions)."];
    if[lineMin>0;
        $[partial and (not allowPartial);
            errors,:enlist "Line coverage gate refused partial statement instrumentation (",
                string[completeGate`hit],"/",string[completeGate`found],
                " functions instrumented). Use -cov-completeness-min, fix fallbacks,",
                " or explicitly pass -cov-allow-partial.";
          not lineGate`measurable;
            errors,:enlist "Line coverage gate requested but no statements were measured.";
          not lineGate`passed;
            errors,:enlist "Measured line coverage ",string[lineGate`percent],
                "% is below required minimum ",string[lineMin],"% (",
                string[lineGate`hit],"/",string[lineGate`found]," statements).";
          ::]
    ];
    if[completeMin>0;
        $[not completeGate`measurable;
            errors,:enlist "Statement instrumentation completeness gate requested but statement mode is unavailable.";
          not completeGate`passed;
            errors,:enlist "Statement instrumentation completeness ",
                string[completeGate`percent],"% is below required minimum ",
                string[completeMin],"% (",string[completeGate`hit],"/",
                string[completeGate`found]," functions).";
          ::]
    ];
    if[branchMin>0;
        $[not branchGate`measurable;
            errors,:enlist "Branch coverage gate requested but no eligible branch edges were inventoried.";
          partialBranches;
            errors,:enlist "Branch coverage gate refused partial branch instrumentation (",
                string[branchCompleteGate`hit],"/",string[branchCompleteGate`found],
                " branch sites instrumented). Fix the reported fallbacks before gating.";
          not branchGate`passed;
            errors,:enlist "Branch coverage ",string[branchGate`percent],
                "% is below required minimum ",string[branchMin],"% (",
                string[branchGate`hit],"/",string[branchGate`found]," edges).";
          ::]
    ];
    if[branchCompleteMin>0;
        $[not branchCompleteGate`measurable;
            errors,:enlist "Branch instrumentation completeness gate requested but no eligible branch sites were inventoried.";
          not branchCompleteGate`passed;
            errors,:enlist "Branch instrumentation completeness ",
                string[branchCompleteGate`percent],"% is below required minimum ",
                string[branchCompleteMin],"% (",string[branchCompleteGate`hit],"/",
                string[branchCompleteGate`found]," branch sites).";
          ::]
    ];
    gates:`functions`lines`completeness`branches`branchCompleteness!(
        functionGate;lineGate;completeGate;branchGate;branchCompleteGate);
    `gates`errors`allowPartialLines`partialLines`partialBranches`effectiveFunctionMinimum!(
        gates;errors;allowPartial;partial;partialBranches;functionMin)
 };

/ Each writer gets the same snapshot. A failed output does not suppress the others.
.tst.coverageArtifactErrors:{[model;generator;label;path]
    writer:@[get;generator;{::}];
    if[writer~(::);:enlist "Coverage ",label," generator not available."];
    .[{[fn;m;p] fn[m;p];()};(writer;model;path);
      {[formatName;e] enlist formatName," generation failed: ",.tst.toString e}[label]]
 };

.tst.runAllPhase.generateCoverage:{[]
    if[not 1b ~ .tst.app.runCoverage; :()];

    outDirStr: .tst.toString .tst.runOutputDir[];
    if[0 = count outDirStr; outDirStr: "."; -1 "Coverage outDir was empty; defaulting to '.'"];
    baseDirStr: .tst.toString .tst.app.baseDir;
    if[0 = count baseDirStr; baseDirStr: system "cd"];
    if[not outDirStr like "/*"; outDirStr: baseDirStr, "/", outDirStr];
    outDirStr: .resq.util.normalizePath outDirStr;
    -1 "Coverage outDir: ", outDirStr;
    .resq.util.ensureDir outDirStr;

    captured:@[{[unused] (1b;.tst.captureCoverageModel[])};::;{[e](0b;e)}];
    / Read while the session's state is still here: teardown clears it.
    unmeasured:@[{[unused] .tst.coverageUnmeasuredRows[]};::;{[e] ()}];
    / Test-file loads can discover an install failure after initCoverage returned.
    errors:@[get;`.tst.coverageInstallErrors;{()}];
    summary:()!();
    $[first captured;
        [model:last captured;
         summary:model`summary;
         errors,:.tst.coverageArtifactErrors[model;`.tst.writeCoverageLCOV;"LCOV";outDirStr,"/coverage.lcov"];
         errors,:.tst.coverageArtifactErrors[model;`.tst.writeCoverageHTML;"HTML";outDirStr,"/coverage.html"];
         errors,:.tst.coverageArtifactErrors[model;`.tst.writeCoverageJSON;"JSON";outDirStr,"/coverage.json"]];
        errors,:enlist "Coverage model generation failed: ",.tst.toString last captured];
    evaluation:.tst.coverageGateEvaluation summary;
    gateDecision:evaluation[`gates;`functions];
    .tst.lastCoverageSummary:summary,
        `gates`allowPartialLines`partialLines`partialBranches!(evaluation`gates;
            evaluation`allowPartialLines;evaluation`partialLines;
            evaluation`partialBranches);
    errors,:evaluation`errors;
    if[evaluation`partialLines;
        .tst.recordDiagnostic[`coverage;`warning;`coverage;
            "Statement instrumentation is partial.";
            `instrumented`eligible`allowPartial!(
                summary`statementFunctionsInstrumented;
                summary`statementFunctionsEligible;
                evaluation`allowPartialLines)]];
    if[evaluation`partialBranches;
        .tst.recordDiagnostic[`coverage;`warning;`coverage;
            "Branch instrumentation is partial.";
            `instrumented`eligible!(
                summary`branchSitesInstrumented;
                summary`branchSitesEligible)]];
    if[count errors;
        {[coverageSummary;msg]
            .tst.recordDiagnostic[`coverage;`error;`coverage;msg;coverageSummary]
        }[summary;] each errors];
    .tst.app.coveragePercent:gateDecision`percent;
    .tst.app.coverageBasis:gateDecision`basis;
    .tst.app.coverageEffectiveMinimum:evaluation`effectiveFunctionMinimum;
    .tst.app.coveragePassed:(gateDecision`measurable) and 0=count errors;
    if[gateDecision`measurable;
        headline: "Coverage: ", string[gateDecision`percent], "% functions (",
            string[gateDecision`hit], "/", string[gateDecision`found], ")";
        summaryIsDict: 99h = type summary;
        hasLinesFound: $[summaryIsDict; $[`linesFound in key summary; 0 < summary`linesFound; 0b]; 0b];
        if[hasLinesFound;
            headline,: "; measured lines ", string[summary`linePercent], "% (",
                string[summary`linesHit], "/", string[summary`linesFound], ")"];
        -1 headline;
        if[1b~$[summaryIsDict; $[`statementMode in key summary;summary`statementMode;0b]; 0b];
            -1 "  Statement instrumentation completeness: ",
                string[summary`statementInstrumentationPercent],"% (",
                string[summary`statementFunctionsInstrumented],"/",
                string[summary`statementFunctionsEligible]," functions)."];
        hasBranchMode: 1b~$[summaryIsDict; $[`branchMode in key summary;summary`branchMode;0b]; 0b];
        if[hasBranchMode;
            -1 "  Branch coverage: ",string[summary`branchPercent],"% (",
                string[summary`branchesHit],"/",string[summary`branchesFound],
                " edges); instrumentation completeness ",
                string[summary`branchInstrumentationPercent],"% (",
                string[summary`branchSitesInstrumented],"/",
                string[summary`branchSitesEligible]," sites)."];
        if[(not hasLinesFound) and not hasBranchMode;
            -1 "  (function-level: a function counts as covered once entered.",
               " Statement/branch execution is NOT measured -- add",
               " -cov-statements and/or -cov-branches.)"];
        if[hasLinesFound and (0 < evaluation`effectiveFunctionMinimum);
            -1 "  (-cov-min gates on complete function coverage; measured lines are diagnostic.)"];
    ];
    if[count unmeasured;
        -1 each .tst.coverageUnmeasuredText unmeasured;
        .tst.recordDiagnostic[`coverage;`warning;`coverage;
            "Functions of loaded source files were not measured.";
            `count`functions!(count unmeasured;
                {[row] (.tst.repoRelativePath string row`file),":",string[row`line]," ",string row`name
                  } each unmeasured)]];
    if[count errors; '"Coverage failed: ","; " sv errors];
 };

.tst.runAllPhase.finishExecution:{[]
    .tst.app.executionState:$[count .tst.toString
        @[get;`.tst.app.executionIncompleteReason;""];`incomplete;`completed];
 };

/ End-of-run cleanup. Every step is trapped so one bad cleanup does not
/ skip the rest. Only namespaces THIS run created are removed.
.tst.runAllPhase.finalCleanup:{[]
    .tst.runAllPhase.finishExecution[];
    @[.tst.cleanupAllFixtures; (); {[e] .tst.recordCleanupError[`sessionFixture;e]}];
    @[.tst.restore; (); {[e] .tst.recordCleanupError[`mockRestore;e]}];
    @[.tst.clearDeferreds; (); {[e] .tst.recordCleanupError[`deferredCleanup;e]}];

    / Coverage wrappers outlive test loading, so they need their own finally
    / boundary. stopCoverage is idempotent and keeps failed wrapper ownership
    / callable for a later retry while reporting the run as failed closed.
    if[`stopCoverage in key `.tst;
        active:1b~@[get;`.tst.coverageEnabled;0b];
        owned:0<count @[key;`.tst.coverageOwners;{()}];
        if[(1b~@[get;`.tst.app.runCoverage;0b]) or active or owned;
            @[.tst.stopCoverage;();{[e]
                .tst.recordCleanupError[`coverageRestore;.tst.toString e]}]]];

    .tst.releaseSandboxes[];
    .tst.finishRunMetadata[];
 };

/ Release each sandbox this run created. Kept separate from finalCleanup so it
/ can be exercised without also restoring every mock and .q export, which
/ finalCleanup does and which is destructive in the middle of a run.
/ .
/ Two q facts shape this:
/ .
/   1. `key `.` lists only root VARIABLES, never child namespaces, so the old
/      `rootKeys where (string rootKeys) like "sandbox_*"` matched nothing --
/      it could neither free a sandbox nor, as feared, hit a user namespace
/      sharing the prefix. It was dead code.
/   2. q cannot remove a namespace. `![`.; (); 0b; enlist `sandbox_a]` returns
/      cleanly and changes nothing.
/ .
/ What IS reclaimable is the namespace's CONTENTS, which is where the memory
/ actually is: clearing one sandbox holding a 5M-element vector returned ~67MB.
/ So delete the members of exactly the registered sandboxes. The empty namespace
/ name persists, matching how top-level names behave elsewhere.
.tst.releaseSandboxes:{[]
    registered: distinct @[get; `.tst.app.sandboxNamespaces; {`symbol$()}];
    {[ns]
        full: `$".", string ns;
        / Deleting the last member of a homogeneous dictionary can leave
        / typed empty values, which q cannot traverse as a namespace on reuse.
        / Leave what a new namespace holds: the null name with the generic
        / null. Without it the first member a later run defines makes the
        / values a typed vector, and q's tables signals 'type for those.
        @[{[n] n set (enlist `)!enlist (::)};full;{[e] ::}];
    } each registered;
    .tst.app.sandboxNamespaces: `symbol$();
 };

/ Phase-runner helper. Records the current phase name as a symbol
/ (overwriting earlier string-literal style) and optionally emits a trace
/ line under .resq.DEBUG. Used as the single dispatch point in runAll so a
/ crash mid-run shows where via .tst._runAllStep.
.tst.runAllPhase.run:{[name; fn]
    .tst._runAllStep: name;
    if[.resq.DEBUG; -1 "[runAll] ", string name];
    fn[]
 };

/ Execute one orchestration phase under a structural outcome tag. The tag is
/ added outside user/framework code so an ordinary return value cannot imitate
/ an exception. Returns 1b on success and records a framework error on failure.
.tst.runAllPhase.runSafely:{[name;fn]
    outcome: @[
        {[pair] .tst.runAllPhase.run[pair 0;pair 1]; (0b;"")};
        (name;fn);
        {[err] (1b;err)}];
    / A phase cut short by Ctrl+C or a signal ('stop) is not a framework
    / error: the run ends as interrupted, and says so once.
    if[first outcome;
        if[not .resq.util.runInterrupted[]; .tst.runAllPhase.recordFrameworkError[name;last outcome]]];
    not first outcome
 };

/ ----------------------------------------------------------------------------
/ runAll: the public entry point. Every phase is trapped, and cleanup/reporting
/ still run after an unexpected framework error. A phase failure stops only the
/ remaining execution phases; the lifecycle tail is unconditional.
/ ----------------------------------------------------------------------------

/ Boundary between a child's TEST output and its own report.
/ .
/ Under -isolate the parent forwards a failing child's captured stdout so user
/ diagnostics (show, -1, library chatter) survive into the merged report. But the
/ child also runs a full reporter: its per-suite listing, SUMMARY box, verdict
/ line and "JSON Report written to <private scratch>" line. Forwarding those
/ duplicated the parent's own summary once per failing file and advertised a
/ scratch directory that is deleted moments later -- and, because the scratch
/ name comes from mktemp, it made two runs of the same failing suite differ,
/ breaking the byte-stable output docs/PARALLEL.md promises.
/ .
/ The child therefore marks where its report starts and the parent cuts there.
/ Emitted ONLY for isolation children (the parent passes -isolate-child), so an
/ ordinary run's stdout is unchanged. The text is human-readable on purpose: if
/ the cut is ever missed, the line explains itself rather than looking like junk.
/ .
/ Silent under -pass, whose contract is that a run prints nothing at all; there
/ is no report to trim in that mode anyway.
/ .
/ Keep the text free of "[", "]", "*" and "?": the parent locates it with `ss`,
/ where those are pattern syntax rather than literal characters.
.tst.isolatedReportSentinel: "--- resq: child report follows (trimmed by parent) ---";

.tst.markIsolatedReportBegin:{[]
    if[not 1b ~ @[get; `.tst.app.isolateChild; 0b]; :()];
    if[1b ~ @[get; `.tst.app.passOnly; 0b]; :()];
    -1 .tst.isolatedReportSentinel;
 };

/ A run the launcher was told to stop has not seen all of its tests, and the
/ test that was running was killed, not finished. What it would write is false
/ evidence: a report that ends in a made-up error, an `error` observation in
/ the flake history, a failed entry for -last-failed. True when the run was
/ interrupted; the caller then writes nothing and leaves.
.tst.noteInterrupted:{[]
    if[not .resq.util.runInterrupted[]; :0b];
    .tst.app.interrupted: 1b;
    .tst.app.passed: 0b;
    1b
 };

/ An isolated parent gets its execution verdict from the merged worker rows
/ and discovery. A load or infrastructure failure must survive plugin callbacks
/ and gate evaluation even if the callbacks only see passing test rows.
.tst.runAllPhase.finalizeResults:{[mode;executionCode]
    isolatedParent:mode~`isolatedParent;
    / The in-process runner records framework errors and continues reporting.
    / The isolated parent propagates unexpected I/O/report errors to the
    / launcher. Plugin and benchmark exceptions are recorded in both modes.
    phase:$[isolatedParent;{[name;fn]fn[]};.tst.runAllPhase.runSafely];
    summarize:$[executionCode=.resq.EXIT.PASS;.tst.runAllPhase.computePassed;{.tst.app.passed:0b}];
    phase[`flakeState;.tst.applyFlakeState];
    phase[`resultsSummary;summarize];
    .tst.runAllPhase.runSafely[`plugins;.tst.runRegisteredPlugins];
    / Strict plugins can add blocking result rows.
    phase[`pluginResultsSummary;summarize];
    if[isolatedParent;.tst.runAllPhase.finishExecution[]];
    .tst.runAllPhase.runSafely[`benchmarkRegression;.tst.applyBenchmarkRegression];
    phase[`snapshotAudit;.tst.applySnapshotAudit];
    phase[`snapshotManifest;.tst.writeSnapshotInventory];
    / The isolated parent returns this post-gate code even if a reporter
    / subsequently changes app.passed. In-process callers read the live flag.
    if[(executionCode=.resq.EXIT.PASS) and not 1b~.tst.app.passed;executionCode:.resq.EXIT.FAIL];
    phase[`flakePersistence;.tst.persistFlakeState];
    phase[`rerunState;.tst.persistRerunState];
    phase[`report;$[isolatedParent;{.resq.report .resq.state.results};
        {.tst.markIsolatedReportBegin[];.tst.printRunAudit[];.resq.report .resq.state.results}]];
    executionCode
 };

.tst.runAll:{[]
    continue: .tst.runAllPhase.runSafely[`initRun; .tst.runAllPhase.initRun];
    if[continue; continue: .tst.runAllPhase.runSafely[`loadTests; {.tst.loadTests .tst.app.args}]];
    / Code the test files loaded through a loader of their own: see
    / .tst.instrumentSourcesInMemory.
    if[continue and 1b ~ @[get; `.tst.coverageEnabled; 0b];
        continue: .tst.runAllPhase.runSafely[`coverageLoaded; .tst.instrumentSourcesInMemory]];
    / A mutation child puts its probes or its mutant in place once the test
    / files, and the source they load, are in memory. See lib/mutate.q.
    if[continue and .tst.mutate.active; .tst.mutate.install `.tst.mutate.child];
    if[continue; continue: .tst.runAllPhase.runSafely[`filterSpecs; .tst.runAllPhase.filterSpecs]];
    if[continue; continue: .tst.runAllPhase.runSafely[`snapshotRun; .tst.captureCanonicalRunSnapshot]];
    if[continue; continue: .tst.runAllPhase.runSafely[`runSpecs; .tst.runAllPhase.runDiscoveredSpecs]];
    if[.tst.mutate.active; @[.tst.mutate.finish; `.tst.mutate.child; {[e] ::}]];
    if[continue; continue: .tst.runAllPhase.runSafely[`loadErrors; .tst.runAllPhase.injectLoadErrors]];
    if[continue; continue: .tst.runAllPhase.runSafely[`strictMode; .tst.runAllPhase.applyStrictMode]];
    if[continue; continue: .tst.runAllPhase.runSafely[`coverage; .tst.runAllPhase.generateCoverage]];

    / These phases deliberately ignore `continue`: they are the finally path.
    .tst.runAllPhase.runSafely[`cleanup; .tst.runAllPhase.finalCleanup];
    .tst.runAllPhase.runSafely[`cleanupErrors; .tst.runAllPhase.injectCleanupErrors];
    .tst.runAllPhase.runSafely[`restorePersistence; .tst.restoreRunPersistenceConfig];
    / Cleanup has run. Nothing below is written for an interrupted run.
    if[.tst.noteInterrupted[]; :(::)];
    .tst.runAllPhase.finalizeResults[`inProcess;.resq.EXIT.PASS];
    ::
 };
