/ Tests for the coverage subsystem's pure helpers and accounting.
/ Intentionally avoids the global instrumentation path (initCoverage,
/ wrapFunc) because those rewrite live function definitions and would
/ pollute the rest of the test session.

/ Coverage isn't loaded by default; pull it in here.
.utl.require .utl.PKGLOADING, "/coverage.q";

/ generateLCOV writes coverage_state.txt beside the requested LCOV file. Keep
/ both artifacts in a per-expectation temp directory so the framework's own
/ suite never dirties a checkout.
.tst.coverageTestCounter: 0;
.tst.coverageTestOutput:{[]
    .tst.coverageTestCounter+: 1;
    dir: .utl.tempRoot[], "/resq_coverage_unit_", string[.z.i], "_",
         string[.tst.coverageTestCounter], "_", string `long$.z.p;
    .utl.ensureDir dir;
    .tst.registerCleanup[{[p]
        safePrefix: .utl.tempRoot[], "/resq_coverage_unit_";
        if[p like safePrefix,"*";
            system "rm -rf -- ", .utl.shellQuote p]
    };enlist dir];
    dir, "/coverage.lcov"
 };

.tst.desc["Coverage: scalar helpers"]{
    should["_covNumStr render a numeric count as a long string"]{
        / Multi-character results so we are unambiguously comparing strings
        / (q's single-char strings vs char atoms have asymmetric `~` semantics).
        .tst._covNumStr[42] musteq "42";
        .tst._covNumStr[1000] musteq "1000";
    };

    should["_covNameStr strip the leading backtick from a symbol's -3! form"]{
        .tst._covNameStr[`hello] musteq "hello";
        .tst._covNameStr[(`$".foo.bar")] musteq ".foo.bar";
    };

    should["resolvePath turn a relative path into an absolute one"]{
        rel: "lib/runner.q";
        / Avoid the name `abs` -- it is a q built-in and shadowing errors in some contexts.
        resolved: .tst.resolvePath rel;
        / Must start with "/" and contain the input as a suffix.
        must["/" = first resolved; "resolvePath should return an absolute path"];
        must[resolved like "*", rel; "resolvePath should preserve the input as a suffix"];
    };

    should["resolvePath strip the hsym ':' prefix"]{
        resolved: .tst.resolvePath ":lib/runner.q";
        / No remaining colons in the absolute path (other than possibly a Windows drive, n/a here).
        must[not ":" in resolved; "':' prefix should be stripped"];
    };

    should["derive aggregate line, function, and branch percentages from LCOV records"]{
        summary: .tst.coverageSummaryFromLines (
            "TN:resq"; "LF:3"; "LH:2"; "FNF:2"; "FNH:1"; "BRF:6"; "BRH:2";
            "LF:1"; "LH:1"; "FNF:2"; "FNH:2"; "BRF:2"; "BRH:1");
        summary[`linesFound] musteq 4;
        summary[`linesHit] musteq 3;
        summary[`linePercent] musteq 75f;
        summary[`functionsFound] musteq 4;
        summary[`functionsHit] musteq 3;
        summary[`functionPercent] musteq 75f;
        summary[`branchesFound] musteq 8;
        summary[`branchesHit] musteq 3;
        summary[`branchPercent] musteq 37.5f;
    };
};

.tst.desc["Coverage: explicit source manifest"]{
    should["inventory nested q files and seed every function at zero"]{
        root: .utl.tempRoot[], "/resq_coverage_manifest_", string[.z.i], "_",
              string `long$.z.p;
        nested: root, "/nested";
        .utl.ensureDir nested;
        (hsym `$root,"/loaded.q") 0: enlist ".manifest.loaded:{[x] x+1};";
        (hsym `$nested,"/never_loaded.q") 0: (
            ".manifest.missA:{[x] x-1};";
            ".manifest.missB:{[x] x*2};");
        (hsym `$root,"/README.txt") 0: enlist "not q source";
        .tst.registerCleanup[{[p]
            if[p like .utl.tempRoot[],"/resq_coverage_manifest_*";
                system "rm -rf -- ", .utl.shellQuote p]
        };enlist root];

        manifest: .tst.coverageManifest enlist root;
        (count manifest) musteq 2;
        must[any (string manifest) like "*/loaded.q";
             "the root-level source must be inventoried"];
        must[any (string manifest) like "*/nested/never_loaded.q";
             "nested source discovery must be recursive"];

        `.tst.coverageData mock ()!();
        `.tst.trackedFiles mock `symbol$();
        .tst.seedCoverageFile each manifest;
        allNames: raze key each value .tst.coverageData;
        must[all `.manifest.loaded`.manifest.missA`.manifest.missB in allNames;
             "the manifest must seed loaded and unloaded functions"];
        allHits: raze value each value .tst.coverageData;
        allHits mustmatch 3#0j;
    };

    should["fail closed when an explicit source root matches no q files"]{
        missing: .utl.tempRoot[], "/resq_manifest_missing_", string `long$.z.p;
        err: @[.tst.coverageManifest;enlist missing;{[e] e}];
        must[.tst.toString[err] like "Coverage source manifest matched 0 .q files:*";
             "an empty manifest must name the coverage source error"];
    };
};

.tst.desc["Coverage: accounting"]{
    before{
        / Snapshot and reset state so this suite is hermetic.
        `.tst.origCovData mock .tst.coverageData;
        `.tst.origCovEnabled mock .tst.coverageEnabled;
        `.tst.origCovFiles mock .tst.trackedFiles;
        .tst.coverageData: ()!();
        .tst.trackedFiles: ();
        .tst.coverageEnabled: 1b;
    };
    after{
        .tst.coverageData: .tst.origCovData;
        .tst.coverageEnabled: .tst.origCovEnabled;
        .tst.trackedFiles: .tst.origCovFiles;
    };

    should["ensureCoverageEntry register a file once"]{
        .tst.ensureCoverageEntry `sample.q;
        .tst.ensureCoverageEntry `sample.q;
        (count .tst.trackedFiles) musteq 1;
        `sample.q mustin key .tst.coverageData;
    };

    should["recordExecution count repeated calls per function"]{
        .tst.recordExecution[`sample.q; `add];
        .tst.recordExecution[`sample.q; `add];
        .tst.recordExecution[`sample.q; `sub];
        .tst.coverageData[`sample.q; `add] musteq 2;
        .tst.coverageData[`sample.q; `sub] musteq 1;
    };

    should["recordExecution be a no-op when coverage is disabled"]{
        .tst.coverageEnabled: 0b;
        .tst.recordExecution[`sample.q; `add];
        must[not `sample.q in key .tst.coverageData; "no entry should be created when disabled"];
    };
};

.tst.desc["Coverage: bounded test and attempt contexts"]{
    before{
        `.tst.coverageData mock ()!();
        `.tst.trackedFiles mock `symbol$();
        `.tst.coverageEnabled mock 1b;
        `.tst.coverageContexts mock 1b;
        `.tst.coverageAttemptContexts mock 0b;
        `.tst.coverageContextMax mock 10000j;
        `.tst.coverageContextEntryMax mock 250000j;
        `.tst.coverageContextRegistry mock ()!();
        `.tst.coverageContextMetricMeta mock ()!();
        `.tst.coverageContextMetricHits mock (`symbol$())!`long$();
        `.tst.coverageMetricDefinitions mock ()!();
        `.tst.coverageFunctionMetricKeys mock ()!();
        `.tst.coverageStatementMetricKeys mock (`symbol$())!`symbol$();
        `.tst.coverageBranchTrueMetricKeys mock (`symbol$())!`symbol$();
        `.tst.coverageBranchFalseMetricKeys mock (`symbol$())!`symbol$();
        `.tst.coverageContextEntryCache mock ()!();
        `.tst.coverageParseDiagnostics mock ();
        `.tst.coverageParseFailed mock 0b;
        `.tst.coverageActiveContext mock ()!();
        `.tst.coverageContextOverflowActivations mock 0j;
        `.tst.coverageContextDroppedHits mock 0j;
        `.tst.lineCoverageData mock ()!();
        `.tst.statementCoverageData mock (`symbol$())!`long$();
        `.tst.branchCoverageData mock (`symbol$())!();
    };

    should["preserve aggregate counts and label work outside attempts unattributed"]{
        file:`$"src/context.q";
        / Setup/beforeAll-style work has no active attempt.
        .tst.recordExecution[file;`.context.f];
        .tst.coverageActiveContext:.tst.ensureCoverageContext
            .tst.coverageContextMeta[
                "test_alpha";"test";"test_alpha";0j;"suite";"alpha";
                "tests/context.q"];
        .tst.recordExecution[file;`.context.f];
        .tst.recordExecution[file;`.context.f];
        .tst.covS["statement_alpha";file;7];
        .tst.covC["branch_alpha";file;`.context.f;1b];
        .tst.covC["branch_alpha";file;`.context.f;0b];
        .tst.coverageEndAttempt[];
        / afterAll/timer-style late work is also outside the boundary.
        .tst.recordExecution[file;`.context.f];

        .tst.coverageData[file;`.context.f] musteq 4j;
        .tst.statementCoverageData[`statement_alpha] musteq 1j;
        .tst.branchCoverageData[`branch_alpha] musteq 1 1j;
        contextModel:.tst.coverageContextModel[];
        contextModel[`summary;`functionHits] musteq 4j;
        contextModel[`summary;`statementHits] musteq 1j;
        contextModel[`summary;`branchHits] musteq 2j;
        contextModel[`summary;`unattributedHits] musteq 2j;
        contextIds:{x`contextId} each contextModel`contexts;
        contextIds mustmatch asc ("test_alpha";"unattributed");
    };

    should["coverage context hot path budget"]{
        file:`$"src/hot-context.q";
        .tst.coverageActiveContext:.tst.ensureCoverageContext
            .tst.coverageContextMeta[
                "test_hot";"test";"test_hot";0j;"suite";"hot";
                "tests/hot-context.q"];
        .tst.recordCoverageContextMetric[
            `statement;file;`.hot.context;"statement_hot";-1j];
        firstDefinitionCount:count .tst.coverageMetricDefinitions;
        firstEntryCount:count .tst.coverageContextMetricHits;
        .tst.recordCoverageContextMetric[
            `statement;file;`.hot.context;"statement_hot";-1j];
        (count .tst.coverageMetricDefinitions) musteq firstDefinitionCount;
        (count .tst.coverageContextMetricHits) musteq firstEntryCount;
        first[value .tst.coverageContextMetricHits] musteq 2j;
        (count .tst.coverageContextEntryCache) musteq 1;
    };

    should["name the parent test, and the case as the context, for a shouldEach row"]{
        spec:`title`tstPath!(`case_suite;`$"tests/cases.q");
        row:`desc`parentDesc`type`caseIndex`parameters!(
            `$"clips [case 2]";`clips;`case;1j;`x`expected!250 100);
        parent:.tst.expectationTestId[spec;row];
        case:.tst.expectationCaseId[spec;row];
        must[(case like "case_*") and parent like "test_*";"a case row has both identities"];
        .tst.coverageBeginAttempt[spec;row;1j];
        context:.tst.coverageActiveContext;
        .tst.coverageEndAttempt[];
        / The report lists this execution with testId = parent and caseId = case.
        (context`testId) mustmatch parent;
        (context`contextId) mustmatch case;
        / An ordinary test is its own context.
        plain:enlist[`desc]!enlist `ordinary;
        .tst.coverageBeginAttempt[spec;plain;1j];
        ordinary:.tst.coverageActiveContext;
        .tst.coverageEndAttempt[];
        (ordinary`testId) mustmatch .tst.expectationTestId[spec;plain];
        (ordinary`contextId) mustmatch ordinary`testId;
        / -last-failed still selects the failing row by its case.
        .tst.rerunTestId[spec;row] mustmatch case;
    };

    should["share retries by test by default and split them only when requested"]{
        spec:`title`tstPath!(`retry_suite;`$"tests/retry.q");
        expec:enlist[`desc]!enlist `eventually_passes;
        .tst.coverageBeginAttempt[spec;expec;1j];
        firstId:.tst.coverageActiveContext`contextId;
        .tst.recordCoverageContextMetric[
            `function;`$"src/retry.q";`.retry.f;`; -1j];
        .tst.coverageEndAttempt[];
        .tst.coverageBeginAttempt[spec;expec;2j];
        secondId:.tst.coverageActiveContext`contextId;
        .tst.recordCoverageContextMetric[
            `function;`$"src/retry.q";`.retry.f;`; -1j];
        .tst.coverageEndAttempt[];
        firstId musteq secondId;
        testModel:.tst.coverageContextModel[];
        (count testModel`contexts) musteq 1;
        (first[testModel`contexts])[`metrics;0;`hits] musteq 2j;

        .tst.coverageContextRegistry:()!();
        .tst.coverageContextMetricMeta:()!();
        .tst.coverageContextMetricHits:(`symbol$())!`long$();
        .tst.coverageAttemptContexts:1b;
        .tst.coverageBeginAttempt[spec;expec;1j];
        firstId:.tst.coverageActiveContext`contextId;
        .tst.recordCoverageContextMetric[
            `function;`$"src/retry.q";`.retry.f;`; -1j];
        .tst.coverageEndAttempt[];
        .tst.coverageBeginAttempt[spec;expec;2j];
        secondId:.tst.coverageActiveContext`contextId;
        .tst.recordCoverageContextMetric[
            `function;`$"src/retry.q";`.retry.f;`; -1j];
        .tst.coverageEndAttempt[];
        must[not firstId~secondId;
             "attempt-detail contexts must have distinct stable IDs"];
        attemptModel:.tst.coverageContextModel[];
        (attemptModel`detail) musteq "attempt";
        attempts:asc "j"${x`attempt} each attemptModel`contexts;
        attempts musteq 1 2j;
    };

    should["bound context cardinality and unique metric memory without changing aggregates"]{
        .tst.coverageContextMax:1j;
        .tst.coverageContextEntryMax:1j;
        firstContext:.tst.coverageContextMeta[
            "test_a";"test";"test_a";0j;"s";"a";"tests/a.q"];
        secondContext:.tst.coverageContextMeta[
            "test_b";"test";"test_b";0j;"s";"b";"tests/b.q"];
        .tst.coverageActiveContext:.tst.ensureCoverageContext firstContext;
        .tst.recordExecution[`$"src/bounds.q";`.bounds.a];
        .tst.recordExecution[`$"src/bounds.q";`.bounds.a];
        .tst.coverageActiveContext:.tst.ensureCoverageContext secondContext;
        .tst.recordExecution[`$"src/bounds.q";`.bounds.b];
        .tst.coverageData[`$"src/bounds.q";`.bounds.a] musteq 2j;
        .tst.coverageData[`$"src/bounds.q";`.bounds.b] musteq 1j;
        bounded:.tst.coverageContextModel[];
        bounded[`summary;`contextsStored] musteq 1j;
        bounded[`summary;`metricEntriesStored] musteq 1j;
        bounded[`summary;`overflowActivations] musteq 1j;
        bounded[`summary;`droppedMetricHits] musteq 1j;
        bounded[`summary;`truncated] musteq 1b;
        must[all `test_a`overflow in key .tst.coverageContextRegistry;
             "overflow must be explicit without exceeding the real-context limit"];
        must[count[.tst.coverageMetricDefinitions]<=.tst.coverageContextEntryMax;
             "metric identity cache must share the configured entry bound"];
        must[count[.tst.coverageContextEntryCache]<=
                .tst.coverageContextMax+count .tst.coverageContextReserved;
             "context lookup cache must remain bounded by stored contexts"];
        .tst.resetCoverageMeasurements[];
        (count .tst.coverageMetricDefinitions) musteq 0;
        (count .tst.coverageContextEntryCache) musteq 0;
        (count .tst.coverageFunctionMetricKeys) musteq 0;
        (count .tst.coverageStatementMetricKeys) musteq 0;
        (count .tst.coverageBranchTrueMetricKeys) musteq 0;
        (count .tst.coverageBranchFalseMetricKeys) musteq 0;
    };

    should["merge worker and shard contexts by stable identity independent of arrival order"]{
        .tst.coverageActiveContext:.tst.ensureCoverageContext
            .tst.coverageContextMeta[
                "test_a";"test";"test_a";0j;"s";"a";"tests/a.q"];
        .tst.recordCoverageContextMetric[
            `function;`$"src/merge.q";`.merge.f;`; -1j];
        shardA:.tst.coverageContextModel[];

        .tst.coverageContextRegistry:()!();
        .tst.coverageContextMetricMeta:()!();
        .tst.coverageContextMetricHits:(`symbol$())!`long$();
        .tst.coverageActiveContext:.tst.ensureCoverageContext
            .tst.coverageContextMeta[
                "test_a";"test";"test_a";0j;"s";"a";"tests/a.q"];
        .tst.recordCoverageContextMetric[
            `function;`$"src/merge.q";`.merge.f;`; -1j];
        .tst.recordCoverageContextMetric[
            `statement;`$"src/merge.q";`;"statement_merge";-1j];
        .tst.coverageActiveContext:.tst.ensureCoverageContext
            .tst.coverageContextMeta[
                "test_b";"test";"test_b";0j;"s";"b";"tests/b.q"];
        .tst.recordCoverageContextMetric[
            `function;`$"src/merge.q";`.merge.g;`; -1j];
        shardB:.tst.coverageContextModel[];

        mergedAB:.tst.mergeCoverageContexts (shardA;shardB);
        mergedBA:.tst.mergeCoverageContexts (shardB;shardA);
        mergedAB mustmatch mergedBA;
        mergedAB[`summary;`contextsStored] musteq 2j;
        mergedAB[`summary;`metricEntriesStored] musteq 3j;
        mergedAB[`summary;`functionHits] musteq 3j;
        mergedAB[`summary;`statementHits] musteq 1j;

        shardA[`contextLimit]:1j;shardB[`contextLimit]:1j;
        shardA[`entryLimit]:1j;shardB[`entryLimit]:1j;
        boundedMerge:.tst.mergeCoverageContexts (shardB;shardA);
        boundedMerge[`summary;`contextsStored] musteq 1j;
        boundedMerge[`summary;`metricEntriesStored] musteq 1j;
        boundedMerge[`summary;`overflowActivations] musteq 1j;
        must[boundedMerge[`summary;`droppedMetricHits]>0;
             "the deterministic merge must disclose bounded-away hits"];
    };

    should["publish contexts in schema-v2 JSON, state v5, and HTML"]{
        .tst.coverageActiveContext:.tst.ensureCoverageContext
            .tst.coverageContextMeta[
                "test_output";"test";"test_output";0j;"s";"output";
                "tests/output.q"];
        .tst.recordCoverageContextMetric[
            `function;`$"src/output.q";`.output.f;`; -1j];
        model:.tst.coverageModel[];
        state:.tst.coverageStateLines model;
        first[state] musteq "# resQ coverage state v5";
        must[any state like "C test_output *";
             "state output must include the stable context"];
        must[any state like "M test_output *";
             "state output must include attributed metrics"];

        out:.tst.coverageTestOutput[];
        idx:(count out)-(reverse out)?"/";
        outDir:idx#out;
        `.tst.lastCoverageModel mock model;
        jsonPath:outDir,"/contexts.json";
        htmlPath:outDir,"/contexts.html";
        .tst.generateCoverageJSON jsonPath;
        .tst.generateHTML htmlPath;
        payload:.j.k raze read0 hsym `$jsonPath;
        (payload`schemaVersion) musteq 2f;
        (payload`runId) musteq .tst.app.runMetadata`id;
        payload[`contextMeasurement;`enabled] musteq 1b;
        outputContext:.tst.coverageCollectionAt[
            payload[`contextMeasurement;`contexts];0];
        (outputContext`contextId) musteq "test_output";
        html:"\n" sv read0 hsym `$htmlPath;
        must[0<count ss[html;"Coverage contexts"];
             "HTML must render the context section"];
    };
};

.tst.desc["Coverage: instrumentation completeness"]{
    before{
        `.tst.origCompletenessData mock .tst.coverageData;
        `.tst.origCompletenessLoaded mock .tst.coverageLoadedFiles;
        `.tst.origCompletenessMeasured mock .tst.stmtInstrumented;
        `.tst.origCompletenessMode mock @[get;`.tst.coverageStatements;0b];
        .tst.coverageData:(enlist `a.q)!enlist `a`b`c!0 0 0j;
        .tst.coverageLoadedFiles:enlist `a.q;
        `.tst.coverageInstalledFunctions mock (enlist `a.q)!enlist `a`b;
        .tst.stmtInstrumented:(enlist `a.q)!enlist enlist `a;
        .tst.coverageStatements:1b;
    };
    after{
        .tst.coverageData:.tst.origCompletenessData;
        .tst.coverageLoadedFiles:.tst.origCompletenessLoaded;
        .tst.stmtInstrumented:.tst.origCompletenessMeasured;
        .tst.coverageStatements:.tst.origCompletenessMode;
    };

    should["report eligible, wrapped, measured, and fallback counts"]{
        s:.tst.coverageInstrumentationSummary[];
        s[`functionsEligible] musteq 3;
        s[`functionsInstrumented] musteq 2;
        s[`functionInstrumentationPercent] musteq 100f*2%3;
        s[`statementFunctionsInstrumented] musteq 1;
        s[`statementInstrumentationPercent] musteq 100f%3;
        s[`statementInstrumentationComplete] musteq 0b;
        s[`fallbackCounts;`rewrite_rejected] musteq 1;
        s[`fallbackCounts;`function_wrapper_unavailable] musteq 1;
    };
};

.tst.desc["Coverage: canonical model"]{
    should["project one model into public per-file and per-function detail"]{
        src:.tst.tempFile ".q";
        (hsym `$src) 0:(
            ".model.hit:{[x] x+1};";
            ".model.miss:{[x] x-1};");
        fs:`$src;
        `.tst.canonicalData mock .tst.coverageData;
        `.tst.canonicalLoaded mock .tst.coverageLoadedFiles;
        `.tst.canonicalMode mock @[get;`.tst.coverageStatements;0b];
        .tst.coverageData:(enlist fs)!enlist (`$(".model.hit";".model.miss"))!2 0j;
        .tst.coverageLoadedFiles:enlist fs;
        `.tst.coverageInstalledFunctions mock (enlist fs)!enlist enlist `.model.hit;
        .tst.coverageStatements:1b;

        model:.tst.coverageModel[];
        public:.tst.coveragePublicModel model;
        model[`summary;`functionsFound] musteq 2;
        model[`summary;`functionsHit] musteq 1;
        (count public`files) musteq 1;
        publicFile:(public`files) 0;
        must[not `sourceLines in key publicFile;
             "public coverage JSON must omit embedded source text"];
        funcs:publicFile`functions;
        (count funcs) musteq 2;
        funcs[0;`name] musteq ".model.hit";

        .tst.coverageData:.tst.canonicalData;
        .tst.coverageLoadedFiles:.tst.canonicalLoaded;
        .tst.coverageStatements:.tst.canonicalMode;
    };
};

.tst.desc["Coverage: safeValue name resolution"]{
    should["resolve a dotted child-namespace name (the bug-1 regression)"]{
        / safeValue used to gate on `nsSym in key \`.`, which is false for a
        / dotted CHILD namespace, so it rejected EVERY .ns.fn and wrapped
        / nothing. A trapped get must resolve it now.
        `.covtest.fn set {[a;b] a+b};
        v: .tst.safeValue `.covtest.fn;
        must[not v ~ .tst._covMissing; "dotted name must resolve, not return the sentinel"];
        v[3;4] musteq 7;
        delete fn from `.covtest;
    };

    should["resolve a plain root-level name"]{
        `covtestRoot set {[x] x*x};
        v: .tst.safeValue `covtestRoot;
        must[not v ~ .tst._covMissing; "root name must resolve"];
        v[5] musteq 25;
        delete covtestRoot from `.;
    };

    should["return the sentinel for an unbound name"]{
        .tst.safeValue[`.covtest.doesNotExistXYZ] musteq .tst._covMissing;
    };
};

.tst.desc["Coverage: live instrumentation"]{
    before{
        `.tst.origCovData mock .tst.coverageData;
        `.tst.origCovEnabled mock .tst.coverageEnabled;
        `.tst.origCovFiles mock .tst.trackedFiles;
        `.tst.coverageOwners mock ()!();
        `.tst.coverageInstalledFunctions mock ()!();
        `.tst.origCovBlockedLive mock .tst.coverageBlockedValues;
        .tst.coverageData: ()!();
        .tst.trackedFiles: ();
        .tst.coverageBlockedValues:()!();
        .tst.coverageEnabled: 1b;

        / Scratch source: a \d-namespaced module mixing an explicit-arg fn, an
        / implicit-arg fn, a zero-arg fn, plus a non-function global that must be
        / skipped. Written then loaded so the definitions exist before wrapping.
        .tst.covSrc: .tst.tempFile ".q";
        (hsym `$.tst.covSrc) 0: (
            "\\d .covscratch";
            "expl:{[x;y] x+y};";
            "impl:{x*y};";
            "zero:{[] 99};";
            "notAFn: 123;";
            "\\d .");
        system "l ", .tst.covSrc;
        .tst.instrumentFile .tst.covSrc;
        .tst.covSym: `$.tst.resolvePath .tst.covSrc;
    };
    after{
        .tst.coverageData: .tst.origCovData;
        .tst.coverageEnabled: .tst.origCovEnabled;
        .tst.trackedFiles: .tst.origCovFiles;
        .tst.coverageBlockedValues:.tst.origCovBlockedLive;
        @[{delete covscratch from `.}; ::; {}];
    };

    should["wrap exactly the functions, skipping the non-function global"]{
        wrapped: key .tst.coverageOwners;
        `.covscratch.expl mustin wrapped;
        `.covscratch.impl mustin wrapped;
        `.covscratch.zero mustin wrapped;
        must[not `.covscratch.notAFn in wrapped; "a non-function global must NOT be wrapped"];
    };

    should["keep wrapped functions computing the same result (explicit, implicit, zero-arg)"]{
        / Implicit-arg fns ARE wrapped: value[f] 1 resolves their arg names, so
        / the rebuilt {[x;y] ...} preserves rank and behaviour. No skipping.
        .covscratch.expl[3;4] musteq 7;
        .covscratch.impl[5;6] musteq 30;
        .covscratch.zero[] musteq 99;
    };

    should["record a hit per call under the source-file key"]{
        .covscratch.expl[1;1];
        .covscratch.expl[2;2];
        .covscratch.impl[2;3];
        / .covscratch.zero NOT called.
        fData: .tst.coverageData[.tst.covSym];
        fData[`.covscratch.expl] musteq 2;
        fData[`.covscratch.impl] musteq 1;
        fData[`.covscratch.zero] musteq 0j;
    };
};

.tst.desc["Coverage: reload + re-instrument (bug-1 regression)"]{
  before{
    `.tst.coverageEnabled mock 1b;
    `.tst.coverageData mock ()!();
    `.tst.trackedFiles mock ();
    `.tst.coverageOwners mock ()!();
    `.tst.coverageInstalledFunctions mock ()!();
    `.tst.coverageInstallFailed mock 0b;
    `.tst.coverageInstallErrors mock ();
    `.tst.coverageLifecycleDiagnostics mock ();
    `.tst.coverageBlockedValues mock ()!();
    `.tst.coverageLoadedFiles mock `symbol$();
    `.tst.coverageSources mock ()!();
    `.tst.coverageSourceBodies mock ()!();

    / A simple \d-namespaced source, loaded then instrumented.
    .tst.relSrc: .tst.tempFile ".q";
    (hsym `$.tst.relSrc) 0: (
      "\\d .relscratch";
      "add:{[x;y] x+y};";
      "\\d .");
    system "l ", .tst.relSrc;
    .tst.instrumentFile .tst.relSrc;
    .tst.relSym: `$.tst.resolvePath .tst.relSrc;
  };
  after{
    @[{delete relscratch from `.}; ::; {}];
  };

  should["record hits again after a file reload + re-instrument"]{
    / First pass: a call records a hit under the source-file key.
    .relscratch.add[1;2];
    fData1: .tst.coverageData[.tst.relSym];
    fData1[`.relscratch.add] musteq 1;

    / Reload the file: this installs a FRESH, UNWRAPPED `add`. The old guard
    / skipped re-wrapping (name still owned) so the live fn stayed
    / unwrapped and subsequent hits were lost. Re-instrument must re-wrap.
    system "l ", .tst.relSrc;
    .tst.instrumentFile .tst.relSrc;

    / The reloaded+re-wrapped fn must still compute correctly...
    .relscratch.add[3;4] musteq 7;
    / ...and the call must be counted (cumulative: 1 from before + 1 now).
    fData2: .tst.coverageData[.tst.relSym];
    must[fData2[`.relscratch.add] > 1; "hits must keep accruing after reload+re-instrument"];
  };

  should["report the measured source until a load refreshes its inventory"]{
    measured:.tst.coverageFileModel .tst.relSym;
    updated:measured`sourceLines;
    updated,:enlist ".relscratch.another:{[x] x-1};";
    (hsym `$.tst.relSrc) 0:updated;
    pending:.tst.coverageFileModel .tst.relSym;
    pending[`sourceLines] mustmatch measured`sourceLines;
    pending[`functionFound] musteq 1j;
    system "l ",.tst.relSrc;
    .tst.instrumentFile .tst.relSrc;
    .relscratch.another[5] musteq 4;
    refreshed:.tst.coverageFileModel .tst.relSym;
    refreshed[`sourceLines] mustmatch updated;
    refreshed[`functionFound] musteq 2j;
    refreshed[`functionHit] musteq 1j;
  };

  should["match the last binding in one file and refuse ambiguous projected bases"]{
    src:.tst.static.sourceInventory (".relscratch.add:{[x;y] x-y};";".relscratch.add:{[x;y] x+y};");
    .tst.coverageSources:(enlist `first)!enlist src;
    .tst.coverageIndexBodies[];
    .tst.coverageSourceBodies[`.relscratch.add] mustmatch "{[x;y] x+y}";
    operand:(`.relscratch.add;.relscratch.add);
    .tst.covOperandMatches["";operand] musteq 1b;
    .tst.coverageSources[`second]:src;
    .tst.coverageIndexBodies[];
    .tst.covOperandMatches["";operand] musteq 0b;
  };

  should["keep counting when a second test file's namespace loads the source again"]{
    / Two test files that each load one source file compile its functions in
    / two sandbox namespaces. The source names its function absolutely and
    / reads an unqualified global, which belongs to whichever namespace loaded it.
    src: .tst.tempFile ".q";
    (hsym `$src) 0: ("relabsBase:100;"; ".relabs.total:{[x] x + relabsBase};");
    sym: `$.tst.resolvePath src;
    origCtx: system "d";
    system "d .relabs_first";
    system "l ", src;
    .tst.instrumentFile src;
    one: .relabs.total 1;
    system "d .relabs_second";
    system "l ", src;
    .tst.instrumentFile src;
    wrapped: (get `.relabs.total) ~ .tst.coverageOwners[`.relabs.total;`wrapper];
    / The live definition is the second namespace's: it reads that namespace's base.
    .relabs_second.relabsBase: 200;
    two: .relabs.total 1;
    system "d ", string origCtx;
    hits: .tst.coverageData[sym; `.relabs.total];
    failed: .tst.coverageInstallFailed;
    @[{delete relabs from `.; delete relabs_first from `.; delete relabs_second from `.}; ::; {}];
    one musteq 101;
    two musteq 201;
    wrapped musteq 1b;
    hits musteq 2;
    failed musteq 0b;
  };

  should["keep statement and function hits across a reload from a second namespace"]{
    `.tst.coverageStatements mock 1b;
    `.tst.stmtProbeLines mock ()!();
    `.tst.statementSiteInstrumented mock ()!();
    `.tst.stmtInstrumented mock ()!();
    `.tst.statementCoverageData mock (`symbol$())!`long$();
    src: .tst.tempFile ".q";
    (hsym `$src) 0: ("relstmtBase:100;"; ".relstmt.total:{[x]"; "  y: x + relstmtBase;"; "  y};");
    sym: `$.tst.resolvePath src;
    origCtx: system "d";
    system "d .relstmt_first";
    system "l ", src;
    .tst.instrumentFile src;
    one: .relstmt.total 1;
    system "d .relstmt_second";
    system "l ", src;
    .tst.instrumentFile src;
    .relstmt_second.relstmtBase: 200;
    two: .relstmt.total 1;
    system "d ", string origCtx;
    hits: .tst.coverageData[sym; `.relstmt.total];
    probed: `.relstmt.total in .tst.stmtInstrumented sym;
    statementHits: value .tst.statementCoverageData;
    @[{delete relstmt from `.; delete relstmt_first from `.; delete relstmt_second from `.}; ::; {}];
    one musteq 101;
    two musteq 201;
    hits musteq 2;
    probed musteq 1b;
    / Both statements of the body ran once before the reload and once after it.
    statementHits mustmatch 2 2;
  };

  should["probe a function whose name a system d in the same statement moved"]{
    / q parses a statement before it runs it. The indented lines continue the
    / first one, so `total` is bound in .relsys and compiled in the namespace
    / the statement was read in. The probes must reach the bound name.
    `.tst.coverageStatements mock 1b;
    `.tst.stmtProbeLines mock ()!();
    `.tst.statementSiteInstrumented mock ()!();
    `.tst.stmtInstrumented mock ()!();
    `.tst.statementCoverageData mock (`symbol$())!`long$();
    src: .tst.tempFile ".q";
    (hsym `$src) 0: ("system \"d .relsys\";"; "  total:{[x]"; "    y: x + 1;"; "    y};"; "system \"d .\";");
    sym: `$.tst.resolvePath src;
    origCtx: system "d";
    system "d .relsys_load";
    system "l ", src;
    .tst.instrumentFile src;
    res: .relsys.total 1;
    system "d ", string origCtx;
    hits: .tst.coverageData[sym; `.relsys.total];
    statementHits: value .tst.statementCoverageData;
    compiledIn: .tst.covFunctionContext .tst.coverageOwners[`.relsys.total;`original];
    probed: `.relsys.total in .tst.stmtInstrumented sym;
    stray: `total in key `.relsys_load;
    @[{delete relsys from `.; delete relsys_load from `.}; ::; {}];
    res musteq 2;
    hits musteq 1;
    probed musteq 1b;
    statementHits mustmatch 1 1;
    compiledIn mustmatch ".relsys_load";
    stray musteq 0b;
  };

  should["refuse a different definition a test put under a source function's name"]{
    / First pass wrapped the source's add. A stub replaces it: that is not a reload.
    `.relscratch.add set {[x;y] 0};
    .tst.wrapFunc[`.relscratch.add; .tst.relSym];
    blocked: `.relscratch.add in key .tst.coverageBlockedValues;
    owned: `.relscratch.add in key .tst.coverageOwners;
    .tst.coverageInstallFailed musteq 1b;
    (count .tst.coverageInstallErrors) musteq 1;
    blocked musteq 1b;
    owned musteq 0b;
  };

  should["not double-count a single call after re-instrument"]{
    / Re-instrument WITHOUT a reload: the live value is still our wrapper, so
    / wrapFunc must skip (no second layer of wrapping -> no double counting).
    .tst.instrumentFile .tst.relSrc;
    .tst.instrumentFile .tst.relSrc;
    hitsBefore: $[`.relscratch.add in key .tst.coverageData[.tst.relSym]; .tst.coverageData[.tst.relSym;`.relscratch.add]; 0];
    .relscratch.add[5;5];
    hitsAfter: .tst.coverageData[.tst.relSym;`.relscratch.add];
    (hitsAfter - hitsBefore) musteq 1;
  };
 };

.tst.desc["Coverage: LCOV generation"]{
    before{
        `.tst.origCovData mock .tst.coverageData;
        `.tst.origCovEnabled mock .tst.coverageEnabled;
        `.tst.origCovFiles mock .tst.trackedFiles;
        .tst.coverageEnabled: 1b;
        .tst.coverageData: ()!();
        .tst.trackedFiles: ();
    };
    after{
        .tst.coverageData: .tst.origCovData;
        .tst.coverageEnabled: .tst.origCovEnabled;
        .tst.trackedFiles: .tst.origCovFiles;
    };

    should["produce an LCOV file with the expected sections"]{
        / Synthesize a tiny source file so exploreFile finds something.
        srcPath: .tst.tempFile ".q";
        (hsym `$srcPath) 0: ("/ sample"; "add:{[x;y] x+y}"; "id:{[v] v}");
        srcSym: `$":", srcPath;
        .tst.ensureCoverageEntry srcSym;
        .tst.coverageData[srcSym; `add]: 5;

        outPath: .tst.coverageTestOutput[];
        .tst.generateLCOV outPath;

        lines: read0 hsym `$outPath;
        / Must include the LCOV preamble, an SF: header for our file, and the
        / FN/FNDA records for the function we registered.
        first[lines] musteq "TN:resq";
        expectedSource:.tst.repoRelativePath srcPath;
        must[any ("SF:",expectedSource)~/:lines;
             "SF: line should use the invocation-relative synth source path"];
        must[any lines like "FN:*add"; "FN: line should list the add function"];
        must[any lines like "FNDA:5,*add"; "FNDA: line should record 5 hits for add"];
        must[any lines like "end_of_record"; "record should be terminated"];
    };

    should["LCOV edge and path semantics"]{
        suffix:string[.z.i],"_",string `long$.z.p;
        relative:"tests/.resq_lcov_semantics_",suffix,".q";
        src:.resq.HOME,"/",relative;
        sourceLines:(
            ".lcovsem.taken:{[x] if[x;1];0};";
            ".lcovsem.never:{[x] if[x;1];0};");
        (hsym `$src) 0:sourceLines;
        .tst.registerCleanup[{[path]
            if[path like .resq.HOME,"/tests/.resq_lcov_semantics_*.q";
                system "rm -f -- ",.utl.shellQuote path]
        };enlist src];

        fs:`$src;
        `.tst.app.baseDir mock .resq.HOME;
        (.tst.repoRelativePath src) musteq relative;
        `.tst.coverageLoadedFiles mock enlist fs;
        `.tst.coverageBranches mock 1b;
        `.tst.coverageStatements mock 0b;
        `.tst.branchInstrumented mock ()!();
        `.tst.branchCoverageData mock (`symbol$())!();
        `.tst.statementSiteInstrumented mock ()!();
        `.tst.statementCoverageData mock (`symbol$())!`long$();
        `.tst.stmtInstrumented mock ()!();
        `.tst.stmtProbeLines mock ()!();
        `.tst.lineCoverageData mock ()!();
        .tst.coverageData:(enlist fs)!enlist
            (`$(".lcovsem.taken";".lcovsem.never"))!1 0j;
        firstSite:first .tst.covBranchSitesInFunction[
            fs;`.lcovsem.taken;sourceLines;1;1];
        secondSite:first .tst.covBranchSitesInFunction[
            fs;`.lcovsem.never;sourceLines;2;2];
        .tst.branchInstrumented[fs]:(firstSite`siteId;secondSite`siteId);
        firstKey:`$firstSite`siteId;
        .tst.branchCoverageData[firstKey]:3 0j;

        out:.tst.coverageTestOutput[];
        .tst.generateLCOV out;
        lines:read0 hsym `$out;
        (first lines where lines like "SF:*") musteq "SF:",relative;
        taken:lines where lines like "BRDA:1,0,*";
        never:lines where lines like "BRDA:2,1,*";
        (count taken) musteq 2;
        must[any taken like "*,3";
             "the taken edge must retain its positive execution count"];
        must[any taken like "*,0";
             "an executed block's untaken edge must be numeric zero"];
        (count never) musteq 2;
        must[all never like "*,-";
             "only a genuinely unexecuted block may use '-' in BRDA"];
    };
};

/ An LCOV report with no records is the one coverage outcome that looks like
/ success while measuring nothing — the usual cause being source loaded through
/ a loader the instrumenting hook never sees (only `\l` / `system "l "` are
/ intercepted). generateLCOV warns in that case; here we pin the structural
/ facts it warns about.
.tst.desc["Coverage: empty report is detectable"]{
    before{
        `.tst.origCovData2 mock .tst.coverageData;
        `.tst.origCovFiles2 mock .tst.trackedFiles;
        `.tst.origCovEnabled2 mock .tst.coverageEnabled;
        / generateLCOV refuses to run unless coverage is on.
        .tst.coverageEnabled: 1b;
    };
    after{
        .tst.coverageData: .tst.origCovData2;
        .tst.trackedFiles: .tst.origCovFiles2;
        .tst.coverageEnabled: .tst.origCovEnabled2;
    };

    should["produce an LCOV with no SF records when nothing was instrumented"]{
        .tst.coverageData: ()!();
        .tst.trackedFiles: ();
        out: .tst.coverageTestOutput[];
        .tst.generateLCOV out;
        txt: "\n" sv read0 hsym `$out;
        must[not txt like "*SF:*";
             "an uninstrumented run must yield no SF records, got: ", txt];
    };

    should["produce SF records once a file has coverage data"]{
        / generateLCOV re-parses the source on disk for function names and line
        / numbers, so the file must really exist -- a recorded hit alone is not
        / enough to make a record.
        src: .tst.tempFile ".q";
        (hsym `$src) 0: (".probe.add:{[a;b] a+b};"; ".probe.sub:{[a;b] a-b};");

        .tst.coverageData: ()!();
        .tst.trackedFiles: ();
        .tst.coverageData[`$src]: (`$(".probe.add"; ".probe.sub"))!(2; 0);

        out: .tst.coverageTestOutput[];
        .tst.generateLCOV out;
        txt: "\n" sv read0 hsym `$out;
        must[txt like "*SF:*";   "an instrumented file must appear as an SF record"];
        must[txt like "*FNF:2*"; "both functions must be counted"];
        must[txt like "*FNH:1*"; "only the called function counts as hit"];
        must[txt like "*FNDA:2,.probe.add*"; "the call count must be reported per function"];
        must[txt like "*FNDA:0,.probe.sub*"; "an uncalled function must report zero hits"];
    };
 };

/ Two stacked bugs made .utl.require-loaded source permanently invisible to
/ coverage, and made instrumentLoadedFiles a no-op:
/   1. both paths were guarded by ``if[`tst in key `.]`` / ``if[`utl in key `.]``,
/      and `key `.` NEVER reports child namespaces (it is empty even when the
/      namespace exists), so the guards were always false;
/   2. behind that, the condition `p like "*.q" and not p like "*coverage.q"`
/      signalled 'type — q is right-to-left with uniform precedence, so it
/      parsed as `p like ("*.q" and (not p like "*coverage.q"))`.
/ Neither had a test, and `resq cover` looked fine because the `\l` path
/ (.tst.sysl) does not go through either of them.
.tst.desc["Coverage: namespace probing and require instrumentation"]{
    should["not use `key \\`.` to detect a namespace"]{
        / The idiom the bugs were built on. Pinning it here so the assumption is
        / recorded rather than rediscovered.
        must[not `tst in key `.;  "`key `.` does not report child namespaces"];
        must[0 < count key `.tst; "`key `.tst` does report its members"];
    };

    should["evaluate the require instrumentation condition without signalling"]{
        p: "/some/where/user_src.q";
        / Unparenthesised this throws 'type; the fix is the parentheses.
        r: @[{[x] (1b) and (x like "*.q") and (not x like "*coverage.q")}; p; {`$"THREW: ",x}];
        r musteq 1b;
        c: @[{[x] (1b) and (x like "*.q") and (not x like "*coverage.q")}; "/l/coverage.q"; {`$"THREW: ",x}];
        c musteq 0b;
    };

    should["skip resQ's own lib by default but not other files under the root"]{
        `.tst.origCovData3 mock .tst.coverageData;
        `.tst.origCovEnabled3 mock .tst.coverageEnabled;
        .tst.coverageEnabled: 1b;
        .tst.coverageData: ()!();

        home: @[get; `.resq.HOME; {""}];
        must[0 < count home; "this test needs .resq.HOME"];

        / A framework module: excluded.
        .tst.instrumentFile home, "/lib/diff.q";
        must[not (`$home, "/lib/diff.q") in key .tst.coverageData;
             "resQ's own lib must not be instrumented by default"];

        / A file under the install root that is NOT the framework: included.
        / (The bundled examples live here; excluding all of HOME hid them.)
        ex: home, "/examples/quickstart/src/gateway/auth.q";
        if[.utl.pathExists ex;
            .tst.instrumentFile ex;
            must[(`$ex) in key .tst.coverageData;
                 "a non-framework file under the install root must still be instrumented"];
        ];

        .tst.coverageData: .tst.origCovData3;
        .tst.coverageEnabled: .tst.origCovEnabled3;
    };
 };

/ LCOV line records must describe MEASURED execution only. Deriving them -- giving
/ every line of a called function that function's hit count -- made a one-branch-of-
/ three function report LF:13 LH:13, i.e. 100% line coverage, in every LCOV service
/ and in -cov-min. Default (function-level) mode therefore emits FN/FNDA and NO
/ DA/LF/LH at all; -cov-statements is what produces real line data. These tests pin
/ that split, so the derivation cannot come back unnoticed.
.tst.desc["Coverage: LCOV line records"]{
    before{
        `.tst.origCovData4 mock .tst.coverageData;
        `.tst.origCovFiles4 mock .tst.trackedFiles;
        `.tst.origCovEnabled4 mock .tst.coverageEnabled;
        .tst.coverageEnabled: 1b;
    };
    after{
        .tst.coverageData: .tst.origCovData4;
        .tst.trackedFiles: .tst.origCovFiles4;
        .tst.coverageEnabled: .tst.origCovEnabled4;
    };

    should["emit function records but NO derived line records in default mode"]{
        src: .tst.tempFile ".q";
        (hsym `$src) 0: (
            ".calc.add:{[a;b]";
            "    a+b";
            " };";
            "";
            "/ a comment line";
            ".calc.unused:{[a;b]";
            "    a*b";
            " };");

        .tst.coverageData: ()!();
        .tst.trackedFiles: ();
        .tst.coverageData[`$src]: (`$(".calc.add"; ".calc.unused"))!(3; 0);

        out: .tst.coverageTestOutput[];
        .tst.generateLCOV out;
        txt: read0 hsym `$out;

        / Function-level truth is still reported in full.
        must[any txt like "FN:1,.calc.add";    "the called function must be listed"];
        must[any txt like "FNDA:3,.calc.add";  "with its hit count"];
        must[any txt like "FNDA:0,.calc.unused"; "an uncalled function must report zero"];
        must[any txt like "FNF:2"; "a function-found total must be present"];
        must[any txt like "FNH:1"; "a function-hit total must be present"];

        / Nothing was statement-instrumented, so no line was measured. An absent
        / DA/LF/LH block reads as "not measured"; LF:0 would read as "no code".
        must[not any txt like "DA:*"; "an unmeasured line must not get a DA record"];
        must[not any txt like "LF:*"; "no line-found total without measured lines"];
        must[not any txt like "LH:*"; "no line-hit total without measured lines"];
    };

    should["emit measured line records once statements are instrumented"]{
        src: .tst.tempFile ".q";
        (hsym `$src) 0: (".a.one:{[x] x+1 };"; ".a.two:{[x] x+2 };");
        .tst.coverageData: ()!();
        .tst.trackedFiles: ();
        .tst.coverageData[`$src]: (`$(".a.one"; ".a.two"))!(1; 0);
        / Mark both functions as statement-instrumented and supply per-line hits,
        / which is the state -cov-statements leaves behind.
        `.tst.stmtInstrumented mock .tst.stmtInstrumented;
        `.tst.stmtProbeLines   mock .tst.stmtProbeLines;
        `.tst.lineCoverageData mock .tst.lineCoverageData;
        .tst.stmtInstrumented[`$src]: `$(".a.one"; ".a.two");
        .tst.stmtProbeLines[`$src]:   1 2;
        .tst.lineCoverageData[`$src]: (1 2j)!(1 0j);

        out: .tst.coverageTestOutput[];
        .tst.generateLCOV out;
        txt: read0 hsym `$out;
        must[any txt like "DA:1,1"; "the executed statement must report its hits"];
        must[any txt like "DA:2,0"; "the unexecuted statement must report zero"];
        lf: "J"$ 3 _ first txt where txt like "LF:*";
        lh: "J"$ 3 _ first txt where txt like "LH:*";
        must[lf > 0;  "some lines must be found"];
        must[lh < lf; "an unexecuted statement must leave lines unhit"];
    };
 };

/ Statement-level instrumentation rewrites function bodies at load time, so the
/ splitter that decides where a probe may go is the safety-critical piece: it
/ must find real statement boundaries and must NOT descend into a conditional
/ EXPRESSION, whose branches are values rather than statements.
.tst.desc["Coverage: statement boundary detection"]{
    / The name is the selector a review contract records for this regression.
    / A statement that starts with a string is placed; a masking failure
    / still falls back and fails coverage closed.
    should["coverage string-led statement fallback"]{
        mk:{[lines] flip (1+til count lines;lines)};
        lines:("\"alpha\";";
               "\"escaped \\\"; delimiter\";";
               "value:1;";
               "if[value;";
               "  \"selected\";";
               "  value+:1];");
        positions:.tst.covStatementPositions mk lines;
        must[all 2=count each positions;
             "every statement position must remain a (line;column) pair"];
        (.tst.covStatementLines mk lines) musteq 1 2 3 4 5 6j;

        `.tst.coverageParseDiagnostics mock ();
        `.tst.coverageParseFailed mock 0b;
        / A statement site sits where its string opens, in a body that is
        / nothing but a string as well.
        sites:.tst.covStatementSitesInFunction[
            `$"src/strings.q";`.strings.f;
            (".strings.f:{[x] \"lead\",string x};";".strings.g:{[x]";"  \"only\"";" };");1;1];
        ({x`column} each sites) mustmatch enlist 16;
        sites:.tst.covStatementSitesInFunction[
            `$"src/strings.q";`.strings.g;
            (".strings.f:{[x] \"lead\",string x};";".strings.g:{[x]";"  \"only\"";" };");2;4];
        ({x`line`column} each sites) mustmatch enlist 3 2;

        `.tst.static.maskKeepingQuotes mock {[ignored] '"forced mask failure"};
        sites:.tst.covStatementSitesInFunction[
            `$"src/forced-mask.q";`.forced.mask;
            (".forced.mask:{[]";"  \"first\";";"  1";" };");1;4];
        (count sites) musteq 0;
        .tst.coverageParseFailed musteq 1b;
        (count .tst.coverageParseDiagnostics) musteq 1;
        diagnostic:first .tst.coverageParseDiagnostics;
        diagnostic[`phase] musteq "statement_inventory";
        summary:`functionsFound`functionsHit`functionPercent`statementMode`branchMode`sourceParseComplete`sourceParseDiagnostics!(
            1j;1j;100f;1b;0b;0b;.tst.coverageParseDiagnostics);
        evaluation:.tst.coverageGateEvaluation summary;
        must[any {x like "Coverage source parsing was incomplete*"} each
                evaluation`errors;
             "a masking failure must fail coverage closed after preserving diagnostics"];
    };

    should["find top-level statements, ignoring nested and quoted semicolons"]{
        mk: {[lines] flip (1 + til count lines; lines)};
        (.tst.covStatementLines mk ("a: 1;"; "a+1"))                musteq 1 2;
        (.tst.covStatementLines mk ("s: \"a;b\";"; "s"))            musteq 1 2;
        (.tst.covStatementLines mk ("f: {[x] y: x*2; y+1};"; "f 3")) musteq 1 2;
        (.tst.covStatementLines mk ("a: 1;"; "/ note"; "a+1"))      musteq 1 3;
        (.tst.covStatementLines mk (enlist "a: 1; b: 2; a+b"))      musteq enlist 1;
    };

    should["descend into if/do/while bodies, which evaluate every argument"]{
        mk: {[lines] flip (1 + til count lines; lines)};
        (.tst.covStatementLines mk ("if[x<0;"; "  :`neg"; " ];"; "`pos")) musteq 1 2 4;
        (.tst.covStatementLines mk ("do[3;"; "  i+:1"; " ];"; "i"))       musteq 1 2 4;
        (.tst.covStatementLines mk ("while[c;"; "  i+:1"; " ];"; "i"))    musteq 1 2 4;
    };

    should["NOT descend into a conditional expression"]{
        / $[c;a;b] returns one of its branches. A probe inserted among them would
        / change what the expression evaluates to, so it must be left alone.
        mk: {[lines] flip (1 + til count lines; lines)};
        (.tst.covStatementLines mk ("r: $[x>0;"; "   \"pos\";"; "   \"neg\"];"; "r"))
            musteq 1 4;
    };

    should["place a nested statement's probe INSIDE its own construct"]{
        / Regression. Probes were inserted at the START of the line, so a
        / statement nested inside `if[...]` had its probe land in whatever
        / enclosed the line. For `$[c; if[a;b:1]; ...]` that put it in the
        / conditional expression's branch list, shifting every branch and
        / silently changing what the expression returned -- it broke resQ's own
        / loader. The probe must go at the statement's column, inside the if.
        src: (".f:{[x]";
              "    $[x;";
              "        if[x; y: 1];";
              "      z: 2];";
              " };");
        rw: .tst.covRewriteFunction[src; 1; 5; `$"/tmp/p.q"];
        must[2 = count rw; "the rewriter returns (text; probedLines)"];
        lines: "\n" vs rw 0;
        ifLine: first lines where lines like "*if*";
        / The probe must follow "if[x; ", not precede "if". (Two wildcards max:
        / q's `like` signals 'nyi on three or more.)
        trimmed: trim ifLine;
        must["if" ~ 2 # trimmed;
             "the line must still start with the construct, got: ", trimmed];
        must[trimmed like "*covS*";
             "the nested statement must carry a probe, got: ", trimmed];
    };

    should["place probes after the signature, never before the brace"]{
        src: (".f:{[x]"; "    y: x+1;"; "    y*2"; " };");
        rw: .tst.covRewriteFunction[src; 1; 4; `$"/tmp/probe.q"];
        must[2 = count rw; "the rewriter returns (text; probedLines)"];
        (rw 1) musteq 2 3;
        / rw 0 is already one joined string.
        txt: rw 0;
        firstLine: first "\n" vs txt;
        / `like` treats "[" as a char class, so compare the prefix directly.
        must[".f:{" ~ 4 # firstLine;
             "the signature must be untouched, got: ", firstLine];
        must[not (4 # firstLine) like "*covS*";
             "no probe may precede the opening brace"];
        must[any (("\n" vs txt) 1) like "*covS*";
             "the first body statement must carry a probe"];
    };
 };

.tst.desc["Coverage: canonical branch sites"]{
    should["inventory if, while, and every lazy conditional condition"]{
        src:(".branch.mixed:{[x]";
             "  if[x<0; :`negative];";
             "  while[x>10; x-:1];";
             "  $[x=0; `zero;";
             "    x=1; `one;";
             "    `many];";
             "  {if[x;1;0]}[x]";
             " };");
        fs:`$"/tmp/branch_sites.q";
        sites:.tst.covBranchSitesInFunction[
            fs;`.branch.mixed;src;1;count src];
        eligible:sites where sites`eligible;
        (count sites) musteq 5;
        (eligible`kind) mustmatch ("if";"while";enlist "$";enlist "$";"if");
        (eligible`conditionIndex) musteq 0 0 0 1 0j;
        (eligible`line) musteq 2 3 4 5 7j;
        (eligible`column) musteq 5 8 4 4 6j;
        (eligible`lambdaDepth) musteq 0 0 0 0 1j;
        (eligible`anonymous) musteq 00001b;
        (count distinct eligible`siteId) musteq 5;
        must[all "none"~/:eligible`fallbackReason;
             "nested sites must be eligible without a fallback"];
        must[0=count first eligible`lambdaId;
             "outer sites must stay owned by the named function"];
        must[0<count last eligible`lambdaId;
             "the nested site must expose a stable anonymous owner"];
        again:.tst.covBranchSitesInFunction[
            fs;`.branch.mixed;src;1;count src];
        (sites`siteId) mustmatch again`siteId;
        (sites`lambdaId) mustmatch again`lambdaId;
    };

    should["inventory anonymous statements under the named enclosing function"]{
        src:(".branch.mixed:{[x]";
             "  if[x<0; :`negative];";
             "  while[x>10; x-:1];";
             "  $[x=0; `zero;";
             "    x=1; `one;";
             "    `many];";
             "  {if[x;1;0]}[x]";
             " };");
        fs:`$"/tmp/branch_sites.q";
        sites:.tst.covStatementSitesInFunction[
            fs;`.branch.mixed;src;1;count src];
        (count sites) musteq 9;
        must[all sites`eligible;"every parsed statement site must be eligible"];
        must[all ".branch.mixed"~/:sites`function;
             "anonymous sites must retain the enclosing function identity"];
        ("j"$sum sites`anonymous) musteq 3j;
        (sites[`line] where sites`anonymous) musteq 7 7 7j;
        must[1=count distinct sites[`lambdaId] where sites`anonymous;
             "one nested lambda must have one stable owner identity"];
        (count distinct sites`siteId) musteq 9;
        again:.tst.covStatementSitesInFunction[
            fs;`.branch.mixed;src;1;count src];
        (sites`siteId) mustmatch again`siteId;
        (sites`lambdaId) mustmatch again`lambdaId;
    };

    should["keep statement, branch, and lambda identities stable after relocation"]{
        `.tst.app.baseDir mock "/checkout/one";
        src:(".relocated.f:{[x]";
             "  {[y] if[y;:1];0}[x]";
             " };");
        firstStatements:.tst.covStatementSitesInFunction[
            `$"/checkout/one/src/logic.q";`.relocated.f;src;1;3];
        firstBranches:.tst.covBranchSitesInFunction[
            `$"/checkout/one/src/logic.q";`.relocated.f;src;1;3];
        .tst.app.baseDir:"/copy/two";
        movedStatements:.tst.covStatementSitesInFunction[
            `$"/copy/two/src/logic.q";`.relocated.f;src;1;3];
        movedBranches:.tst.covBranchSitesInFunction[
            `$"/copy/two/src/logic.q";`.relocated.f;src;1;3];
        (firstStatements`siteId) mustmatch movedStatements`siteId;
        (firstStatements`lambdaId) mustmatch movedStatements`lambdaId;
        (firstBranches`siteId) mustmatch movedBranches`siteId;
        (firstBranches`lambdaId) mustmatch movedBranches`lambdaId;
    };

    should["wrap conditions only and keep lazy branch values untouched"]{
        src:(".branch.grade:{[s]";
             "  if[s<0; :`invalid];";
             "  $[s>90; `A;";
             "    s>80; `B;";
             "    `C]";
             " };");
        oldStatementMode:@[get;`.tst.coverageStatements;0b];
        oldBranchMode:@[get;`.tst.coverageBranches;0b];
        .tst.coverageStatements:0b;
        .tst.coverageBranches:1b;
        rw:.tst.covRewriteFunctionForName[
            src;1;count src;`$"/tmp/branch_grade.q";`.branch.grade];
        .tst.coverageStatements:oldStatementMode;
        .tst.coverageBranches:oldBranchMode;
        must[3=count ss[rw 0;".tst.covC"];
             "one probe must wrap each condition: ",rw 0];
        must[0<count ss[rw 0;"; `A;"];
             "a selected value must not be replaced by a probe"];
        must[0<count ss[rw 0;"; `B;"];
             "a later selected value must remain lazy"];
    };

    should["use q truthiness for edges and return the exact condition"]{
        oldData:.tst.branchCoverageData;
        .tst.branchCoverageData:(`symbol$())!();
        (.tst.covC["site_one";`$"src/branch.q";`.branch.f;1b]) musteq 1b;
        (.tst.covC["site_one";`$"src/branch.q";`.branch.f;0b]) musteq 0b;
        (.tst.covC["site_one";`$"src/branch.q";`.branch.f;42]) musteq 42;
        (.tst.covC["site_one";`$"src/branch.q";`.branch.f;0]) musteq 0;
        .tst.branchCoverageData[`site_one] musteq 2 2j;
        (.tst.covC["site_one";`$"src/branch.q";`.branch.f;`invalid]) musteq `invalid;
        .tst.branchCoverageData[`site_one] musteq 2 2j;
        .tst.branchCoverageData:oldData;
    };
 };

.tst.desc["Coverage: nested lambda runtime model"]{
    should["instrument anonymous statements and branches without fake functions"]{
        `.tst.coverageData mock ()!();
        `.tst.coverageEnabled mock 1b;
        `.tst.trackedFiles mock `symbol$();
        `.tst.coverageOwners mock ()!();
        `.tst.coverageInstalledFunctions mock ()!();
        `.tst.coverageLoadedFiles mock `symbol$();
        `.tst.lineCoverageData mock ()!();
        `.tst.stmtInstrumented mock ()!();
        `.tst.stmtProbeLines mock ()!();
        `.tst.statementCoverageData mock (`symbol$())!`long$();
        `.tst.statementSiteInstrumented mock ()!();
        `.tst.branchCoverageData mock (`symbol$())!();
        `.tst.branchInstrumented mock ()!();
        `.tst.coverageStatements mock 1b;
        `.tst.coverageBranches mock 1b;
        src:.tst.tempFile ".q";
        (hsym `$src) 0:(
            ".nestedcov.run:{[xs]";
            "  transform:{[x]";
            "    y:x+1;";
            "    if[y>2; :y*2];";
            "    y-1";
            "  };";
            "  transform each xs";
            " };");
        system "l ",src;
        .tst.instrumentFile src;
        .nestedcov.run[0 2] musteq 0 6;
        fileSym:`$.tst.resolvePath src;
        model:.tst.coverageFileModel fileSym;
        model[`functionFound] musteq 1;
        fn:first model`functions;
        fn[`name] musteq ".nestedcov.run";
        nestedStatements:model[`statementSites] where
            model[`statementSites;`anonymous];
        must[0<count nestedStatements;
             "anonymous statement sites must be present"];
        must[all nestedStatements`instrumented;
             "every anonymous statement site must survive the atomic rewrite"];
        must[all 0<nestedStatements`hits;
             "the selected inputs must execute every anonymous statement"];
        nestedBranches:model[`branches] where model[`branches;`anonymous];
        (count nestedBranches) musteq 1;
        branch:first nestedBranches;
        branch[`lambdaDepth] musteq 1;
        branch[`edgesHit] musteq 2;
        branch[`instrumented] musteq 1b;
        nestedOwner:(first nestedStatements)`lambdaId;
        must[branch[`lambdaId]~nestedOwner;
             "statement and branch sites must share their anonymous owner"];
        out:.tst.coverageTestOutput[];
        .tst.generateLCOV out;
        lcov:read0 hsym `$out;
        must[1=sum lcov like "FN:*";
             "LCOV must list only the enclosing named function"];
        fnLines:lcov where lcov like "FN:*";
        must[not any {0<count ss[x;"lambda_"]} each fnLines;
             "anonymous owner identities must never become fake functions"];
        must[any lcov like "BRDA:4,*";
             "LCOV must retain the nested condition's real source line"];
        idx:(count out)-(reverse out)?"/";
        outDir:idx#out;
        state:read0 hsym `$outDir,"/coverage_state.txt";
        nestedState:{(x like "S *") and 0<count ss[x;"lambda_"]} each state;
        must[any nestedState;
             "state v4 must expose anonymous statement ownership"];
        jsonPath:outDir,"/nested.json";
        .tst.generateCoverageJSON jsonPath;
        payload:.j.k raze read0 hsym `$jsonPath;
        jsonStatements:raze {x`statementSites} each payload`files;
        must[any jsonStatements`anonymous;
             "coverage JSON must expose anonymous statement sites"];
        htmlPath:outDir,"/nested.html";
        .tst.generateHTML htmlPath;
        html:"\n" sv read0 hsym `$htmlPath;
        must[(0<count ss[html;"Statement sites"]) and
             0<count ss[html;nestedOwner];
             "HTML must render the stable anonymous owner"];
        @[{delete nestedcov from `.};::;{}];
    };

    should["roll back the whole named function when a nested binding changes"]{
        `.tst.coverageStatements mock 1b;
        `.tst.coverageBranches mock 0b;
        `.tst.stmtProbeLines mock ()!();
        `.tst.statementSiteInstrumented mock ()!();
        `.nestedrollback.f set {[x] {[y] y+1}[x]};
        original:.tst.safeValue `.nestedrollback.f;
        / The supplied source adds a global only inside the anonymous lambda.
        / Shape verification must reject the whole transformed definition and
        / restore the live named function; no partial nested edit can survive.
        src:(".nestedrollback.f:{[x]";
              "  {[y] y+.nestedrollback.offset}[x]";
              " };");
        ok:.tst.covInstrumentStatements[
            `.nestedrollback.f;`$"/tmp/nested_rollback.q";src;1;3];
        ok musteq 0b;
        (.nestedrollback.f 2) musteq 3;
        must[original~.tst.safeValue `.nestedrollback.f;
             "rejected nested instrumentation must restore the original lambda"];
        must[0=count .tst.statementSiteInstrumented;
             "rejected sites must not enter the measured denominator"];
        @[{delete nestedrollback from `.};::;{}];
    };
 };

/ Fixture for the span tests below. File scope, not a `desc` local: a q lambda
/ does not close over its enclosing locals, so a `should` block cannot see them.
/ Lines:  3-6 first_ (multi-line), 8 second (single-line), 9-12 last_,
/ with a top-level statement on 7 and a `\d .` footer on 13.
.tst.covSpanSrc: ("\\d .m";
                  "sideEffect: 1;";
                  "first_:{[x]";
                  "  a: x + 1;";
                  "  a * 2";
                  " };";
                  "sideEffect: 2;";
                  "second:{[y] y - 1};";
                  "last_:{[z]";
                  "  b: z * 3;";
                  "  b + 1";
                  " };";
                  "\\d .");

.tst.desc["Coverage: definition spans"]{
    should["end definitions at their own closing braces, excluding intervening statements and the footer"]{
        rows:(.tst.static.sourceInventory .tst.covSpanSrc)`lambdas;
        rows[`line] mustmatch 3 8 9;
        rows[`endLine] mustmatch 6 8 12;
    };

    should["probe only the definition's own lines"]{
        rw: .tst.covRewriteFunction[.tst.covSpanSrc; 9; 12; `$"/tmp/span.q"];
        must[2 = count rw; "the rewriter returns (text; probedLines)"];
        (rw 1) musteq 10 11;
        must[not (rw 0) like "*d .*";
             "the trailing namespace directive must not be rewritten"];
    };

    should["exclude an unterminated lambda from instrumentation"]{
        broken:("ok:{x};";"f:{[x]";"  x + 1");
        rows:(.tst.static.sourceInventory broken)`lambdas;
        rows[`name] mustmatch enlist `ok;
        rows[`endLine] mustmatch enlist 1j;
    };

    should["not treat identifiers ending in if/do/while as control statement lists"]{
        src: (
            "caller:{[x;y]";
            "  r1: my_if[x; y];";
            "  r2: .app.run_do[x; y];";
            "  r3: calc2while[x; y];";
            "  if[r1 > 0; r2+: 1; r3+: 1];";
            "  r1 + r2 + r3";
            " }");
        body: (
            (2; "  r1: my_if[x; y];");
            (3; "  r2: .app.run_do[x; y];");
            (4; "  r3: calc2while[x; y];");
            (5; "  if[r1 > 0; r2+: 1; r3+: 1];");
            (6; "  r1 + r2 + r3"));
        pos: .tst.covStatementPositions body;
        / Lines 2, 3, 4 must have only 1 statement start each (not inside arguments).
        (sum pos[;0] = 2) musteq 1i;
        (sum pos[;0] = 3) musteq 1i;
        (sum pos[;0] = 4) musteq 1i;
        / Real `if[...]` on line 5 still instruments its body statements.
        must[2 < sum pos[;0] = 5; "real if[...] statements must still be probed"];
        rw: .tst.covRewriteFunction[src; 1; 7; `$"/tmp/if_ident.q"];
        must[2 = count rw; "rewriter must accept valid function"];
        flat: @[rw 0; where (rw 0) = "["; :; "<"];
        must[0 < count ss[flat; "my_if<x; y]"]; "my_if call must remain untouched"];
        must[0 < count ss[flat; ".app.run_do<x; y]"]; "run_do call must remain untouched"];
        must[0 < count ss[flat; "calc2while<x; y]"]; "calc2while call must remain untouched"];
    };

    should["track system d resets and ignore block comments and lambdas in coverageSysDNamespaces"]{
        lines: (
            "system \"d .foo\";";
            "inFoo:{[x] x + 1};";
            "system \"d .\";";
            "inRoot:{[x] x + 2};";
            "/";
            "system \"d .commented\"";
            "\\";
            "afterComment:{[x] x + 3};";
            "switchInside:{[]";
            "  system \"d .tmp\";";
            "  1";
            " };";
            "afterLambda:{[x] x + 4};";
            "system \"d .bar\";";
            "\\d .";
            "afterSlashD:{[x] x + 5};");
        nsAt: .tst.coverageSysDNamespaces lines;
        .tst.coverageQualifyName[nsAt; 2; `inFoo] musteq `.foo.inFoo;
        .tst.coverageQualifyName[nsAt; 4; `inRoot] musteq `inRoot;
        .tst.coverageQualifyName[nsAt; 8; `afterComment] musteq `afterComment;
        .tst.coverageQualifyName[nsAt; 13; `afterLambda] musteq `afterLambda;
        .tst.coverageQualifyName[nsAt; 16; `afterSlashD] musteq `afterSlashD;
    };

    should["wrap 104h projections and 105h compositions without raising type"]{
        `.tst.coverageOwners mock ()!();
        `.tst.coverageInstalledFunctions mock ()!();
        `.tst.coverageData mock ()!();
        `.tst.coverageEnabled mock 1b;
        `.covproj.add10 set +[10;];
        `.covproj.sum3 set {[a;b;c] a + b + c};
        `.covproj.part2 set .covproj.sum3[1];
        `.covproj.negAdd set ('[neg; +]);
        fileSym: `$"/tmp/resq_proj_wrap.q";
        .tst.wrapFunc[`.covproj.add10; fileSym];
        .tst.wrapFunc[`.covproj.part2; fileSym];
        .tst.wrapFunc[`.covproj.negAdd; fileSym];
        r1: .covproj.add10 5;
        r2: .covproj.part2[2; 3];
        r3: .covproj.negAdd[4; 6];
        hits1: .tst.coverageData[fileSym; `.covproj.add10];
        hits2: .tst.coverageData[fileSym; `.covproj.part2];
        hits3: .tst.coverageData[fileSym; `.covproj.negAdd];
        .tst.stopCoverage[];
        r1 musteq 15;
        r2 musteq 6;
        r3 musteq -10;
        hits1 musteq 1;
        hits2 musteq 1;
        hits3 musteq 1;
    };

    should["retain a complete lambda containing braces in a multiline string"]{
        src: (
            "f:{[x]";
            "  s: \"unbalanced } in string";
            "  still string {\";";
            "  x + count s";
            " };";
            "g:{[y] y * 2}");
        rows:(.tst.static.sourceInventory src)`lambdas;
        rows[`endLine] mustmatch 5 6;
    };

    should["evaluate a statement rewrite in the namespace its function was compiled in"]{
        `.tst.coverageStatements mock 1b;
        `.tst.stmtProbeLines mock ()!();
        `.tst.statementSiteInstrumented mock ()!();
        `.tst.stmtInstrumented mock ()!();
        origCtx: system "d";
        / A lambda written in this file is compiled in the file's sandbox
        / namespace, whatever name it is given. Compile each original from text:
        / one at the root, and one in a namespace of its own, as a source that a
        / test file loads is compiled in that file's sandbox.
        system "d .";
        value "covctxHelper:{[x] x * 10}";
        value ".covctx.rootFn:{[x] a: covctxHelper x; a + 1}";
        system "d .covctx_load";
        value "covctxHelper:{[x] x * 100}";
        value ".covctx.loadedFn:{[x] a: covctxHelper x; a + 1}";
        / Instrument both while a third namespace is current.
        system "d .covctx_other";
        okRoot: .tst.covInstrumentStatements[`.covctx.rootFn; `$"/tmp/covctx.q";
            (".covctx.rootFn:{[x]"; "  a: covctxHelper x;"; "  a + 1"; " }"); 1; 4];
        okLoaded: .tst.covInstrumentStatements[`.covctx.loadedFn; `$"/tmp/covctx.q";
            (".covctx.loadedFn:{[x]"; "  a: covctxHelper x;"; "  a + 1"; " }"); 1; 4];
        curAfter: system "d";
        system "d ", string origCtx;
        resRoot: .covctx.rootFn 3;
        resLoaded: .covctx.loadedFn 3;
        ctxRoot: .tst.covFunctionContext .covctx.rootFn;
        ctxLoaded: .tst.covFunctionContext .covctx.loadedFn;
        @[{delete covctxHelper from `.; delete covctx from `.; delete covctx_load from `.;
           delete covctx_other from `.}; ::; {}];
        okRoot musteq 1b;
        okLoaded musteq 1b;
        curAfter musteq `.covctx_other;
        / Each still reads the helper of the namespace it was compiled in.
        resRoot musteq 31;
        resLoaded musteq 301;
        ctxRoot mustmatch enlist ".";
        ctxLoaded mustmatch ".covctx_load";
    };

    should["tell one source definition compiled in two namespaces from a different definition"]{
        origCtx: system "d";
        system "d .covsame_a";
        a: value "{[x] x + base}";
        system "d .covsame_b";
        b: value "{[x] x + base}";
        other: value "{[x] x - base}";
        pair: value "{[x;y] x + y + base}";
        system "d ", string origCtx;
        @[{delete covsame_a from `.; delete covsame_b from `.}; ::; {}];
        / q keeps the namespace in the lambda, so the two are not identical.
        (a ~ b) musteq 0b;
        .tst.covSameSource[a; b] musteq 1b;
        .tst.covSameSource[a; a] musteq 1b;
        .tst.covSameSource[a; other] musteq 0b;
        .tst.covSameSource[a; .tst._covMissing] musteq 0b;
        .tst.covSameSource[+[1;]; +[1;]] musteq 1b;
        .tst.covSameSource[+[1;]; +[2;]] musteq 0b;
        (.tst.covFunctionContext a) mustmatch ".covsame_a";
        / A projection resolves names where its lambda does.
        (.tst.covFunctionContext pair[;1]) mustmatch ".covsame_b";
        triple: value "{[x;y;z] x + y + z}";
        (.tst.covFunctionContext triple[1;;][2;]) mustmatch string system "d";
        / A lambda written here belongs to the namespace this file is loaded in.
        (.tst.covFunctionContext {x}) mustmatch string system "d";
        .tst.covFunctionContext[+] mustmatch enlist ".";
    };

    should["instrument set-defined namespaced functions with and without colons in body"]{
        @[{system "d .covset"; `plain set {[x] x + 1}; `withColon set {[x] a: 1; x + a}; system "d ."}; ::; {[e] system "d ."}];
        src: (
            "\\d .covset";
            "`plain set {[x] x + 1};";
            "`withColon set {[x] a: 1; x + a};";
            "\\d .");
        `.tst.coverageStatements mock 1b;
        `.tst.lineCoverageData mock ()!();
        `.tst.statementCoverageData mock (`symbol$())!`long$();
        `.tst.stmtProbeLines mock ()!();
        `.tst.statementSiteInstrumented mock ()!();
        `.tst.stmtInstrumented mock ()!();
        fs: `$"/tmp/covset.q";
        ok1: .tst.covInstrumentStatements[`.covset.plain; fs; src; 2; 2];
        ok2: .tst.covInstrumentStatements[`.covset.withColon; fs; src; 3; 3];
        r1: .covset.plain 4;
        r2: .covset.withColon 4;
        hits: .tst.lineCoverageData fs;
        @[system; "x .covset"; {[e] ::}];
        ok1 musteq 1b;
        ok2 musteq 1b;
        r1 musteq 5;
        r2 musteq 5;
        (hits 2) musteq 1j;
        (hits 3) musteq 2j;
    };

    should["treat reloaded 104h projections and 105h compositions across namespaces as same source"]{
        origCtx: system "d";
        p1: @[{system "d .covrelA"; {[a;b] a + b}[10;]}; ::; {[e] ::}];
        p2: @[{system "d .covrelB"; {[a;b] a + b}[10;]}; ::; {[e] ::}];
        pDiff: @[{system "d .covrelB"; {[a;b] a * b}[10;]}; ::; {[e] ::}];
        c1: @[{system "d .covrelA"; '[neg; {[x] x + 1}]}; ::; {[e] ::}];
        c2: @[{system "d .covrelB"; '[neg; {[x] x + 1}]}; ::; {[e] ::}];
        system "d ", string origCtx;
        .tst.covSameSource[p1; p2] musteq 1b;
        .tst.covSameSource[p1; pDiff] musteq 0b;
        .tst.covSameSource[c1; c2] musteq 1b;
    };
 };

.tst.desc["coverage repeated lifecycle"]{
    should["finish the ownership and rollback probe without recursion"]{
        root:.utl.tempRoot[],"/resq_cov_lifecycle_",string[.z.i],"_",string `long$.z.p;
        out:root,"/out.txt";
        status:root,"/status.txt";
        fixture:.resq.HOME,"/tests/fixtures/coverage_lifecycle_probe.q";
        system "mkdir -p ",.utl.shellQuote root;
        inner:"timeout -k 2 20 ",.utl.shellQuote[.resq.HOME,"/bin/resq"],
            " test ",.utl.shellQuote[fixture]," -strict -quiet",
            " -outDir ",.utl.shellQuote[root,"/report"],
            " -state-file ",.utl.shellQuote[root,"/state.json"],
            " -flake-history ",.utl.shellQuote[root,"/flake.json"],
            " -quarantine-file ",.utl.shellQuote[root,"/quarantine.json"],
            " -flake-proposal-file ",.utl.shellQuote[root,"/proposals.json"]," > ",
            .utl.shellQuote[out]," 2>&1; code=$?; echo $code > ",
            .utl.shellQuote[status],"; true";
        @[system;"sh -c ",.utl.shellQuote inner;{[e]e}];
        statusLines:@[read0;hsym `$status;{()}];
        output:@[read0;hsym `$out;{()}];
        exitCode:$[count statusLines;"J"$first statusLines;0Nj];
        system "rm -rf ",.utl.shellQuote root;
        must[0=exitCode;
             "coverage lifecycle child failed/timeout (",string[exitCode],"): ",
             "\n" sv output];
        must[not any {0<count ss[x;"stack"]} each output;
             "the second coverage session must not recurse"];
    };

    should["not fail with noupdate when instrumented functions run under peach with -s 2"]{
        root:.utl.tempRoot[],"/resq_cov_peach_",string[.z.i],"_",string `long$.z.p;
        srcDir:root,"/src";
        tstDir:root,"/tests";
        outDir:root,"/out";
        out:root,"/out.txt";
        status:root,"/status.txt";
        .utl.ensureDir each (srcDir;tstDir);
        (hsym `$srcDir,"/par.q") 0: (
            "\\d .par";
            "step:{[x]";
            "  if[x > 1; :x * 2];";
            "  x + 1";
            " };";
            "run:{[xs]";
            "  step peach xs";
            " };";
            "\\d .");
        (hsym `$tstDir,"/test_par.q") 0: (
            "\\l src/par.q";
            ".tst.desc[\"par\"]{";
            "  should[\"runs peach\"]{";
            "    (.par.run 1 2 3) musteq 2 4 6";
            "  };";
            " }");
        inner:"cd ",.utl.shellQuote[root]," && timeout -k 2 20 ",
            .utl.shellQuote[.resq.HOME,"/bin/resq"],
            " cover tests --source src -cov-statements -cov-branches -s 2 -strict -quiet",
            " -outDir ",.utl.shellQuote[outDir],
            " -state-file ",.utl.shellQuote[root,"/state.json"],
            " -flake-history ",.utl.shellQuote[root,"/flake.json"],
            " -quarantine-file ",.utl.shellQuote[root,"/quarantine.json"],
            " -flake-proposal-file ",.utl.shellQuote[root,"/proposals.json"]," > ",
            .utl.shellQuote[out]," 2>&1; code=$?; echo $code > ",
            .utl.shellQuote[status],"; true";
        @[system;"sh -c ",.utl.shellQuote inner;{[e]e}];
        statusLines:@[read0;hsym `$status;{()}];
        output:@[read0;hsym `$out;{()}];
        exitCode:$[count statusLines;"J"$first statusLines;0Nj];
        system "rm -rf ",.utl.shellQuote root;
        must[0=exitCode;
             "peach coverage child failed (",string[exitCode],"): ",
             "\n" sv output];
    };

    should["fall back cleanly in coverageReportModel when lastCoverageModel is non-dict"]{
        `.tst.coverageEnabled mock 1b;
        `.tst.lastCoverageModel mock ();
        `.tst.coverageModel mock {[] `files`summary!((); ()!())};
        m: .tst.coverageReportModel[];
        .tst.restore[];
        must[`files in key m; "coverageReportModel must not throw 'type on non-dict lastCoverageModel"];
    };
 };
