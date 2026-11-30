/ Dedicated subprocess probe for coverage ownership and rollback. This file is
/ intentionally not named test_*.q, so normal discovery never runs it directly.
.utl.require .utl.PKGLOADING,"/coverage.q";
.tst.testState.coverageLifecycle.init_:1b;
`.tst.testState.coverageLifecycle.setFn set .tst.coverageAssign;
.tst.testState.coverageLifecycle.src:.tst.tempFile ".q";
(hsym `$.tst.testState.coverageLifecycle.src) 0:(
    "\\d .covcycle";
    "a:{[x]x+1};";
    "b:{[x]x+2};";
    "c:{[x]x+3};";
    "\\d .");
system "l ",.tst.testState.coverageLifecycle.src;
.resq.loaded:enlist .tst.testState.coverageLifecycle.src;

.tst.desc["coverage repeated lifecycle child"]{
    should["restore, roll back, and reject foreign ownership"]{
        src:.tst.testState.coverageLifecycle.src;
        fileSym:`$.tst.resolvePath src;
        original:.covcycle.a;
        observed:`long$();

        / Three clean sessions must each start at one hit and restore the exact
        / source lambda rather than layering another wrapper around it.
        do[3;
            .tst.initCoverage enlist src;
            .covcycle.a[10] musteq 11;
            observed,:enlist .tst.coverageData[fileSym;`.covcycle.a];
            .tst.stopCoverage[];
            must[original~.tst.safeValue `.covcycle.a;
                 "the exact original lambda must be restored after every cycle"];
        ];
        observed musteq 1 1 1j;
        must[0=count .tst.coverageOwners;
             "clean stop must release every owned name"];

        / Fail the third install. The first two assignments must unwind b,a.
        .tst.testState.coverageLifecycle.assignments:`symbol$();
        `.tst.coverageAssign set {[name;definition]
            .tst.testState.coverageLifecycle.assignments,:name;
            if[3=count .tst.testState.coverageLifecycle.assignments;
                :`ok`error!(0b;"injected install failure")];
            .tst.testState.coverageLifecycle.setFn[name;definition]
        };
        installErr:@[.tst.initCoverage;enlist src;{[e]e}];
        `.tst.coverageAssign set .tst.testState.coverageLifecycle.setFn;
        must[0<count ss[.tst.toString installErr;"injected install failure"];
             "partial installation must fail closed"];
        installLog:.tst.testState.coverageLifecycle.assignments;
        (3#installLog) musteq `.covcycle.a`.covcycle.b`.covcycle.c;
        (-2#installLog) musteq `.covcycle.b`.covcycle.a;
        .covcycle.a[1] musteq 2;
        .covcycle.b[1] musteq 3;
        .covcycle.c[1] musteq 4;

        / A failed restore retains only that wrapper and original, keeping the
        / live function callable until an idempotent retry succeeds.
        .tst.initCoverage enlist src;
        .tst.testState.coverageLifecycle.restoreLog:`symbol$();
        `.tst.coverageAssign set {[name;definition]
            .tst.testState.coverageLifecycle.restoreLog,:name;
            if[name~`.covcycle.b;
                :`ok`error!(0b;"injected restore failure")];
            .tst.testState.coverageLifecycle.setFn[name;definition]
        };
        restoreErr:@[.tst.stopCoverage;();{[e]e}];
        `.tst.coverageAssign set .tst.testState.coverageLifecycle.setFn;
        must[0<count ss[.tst.toString restoreErr;"injected restore failure"];
             "restore failure must be visible"];
        .tst.testState.coverageLifecycle.restoreLog musteq
            `.covcycle.c`.covcycle.b`.covcycle.a;
        (key .tst.coverageOwners) musteq enlist `.covcycle.b;
        .covcycle.b[1] musteq 3;
        statuses:{x`status} each .tst.eventRows .tst.coverageLifecycleDiagnostics;
        `error mustin statuses;
        .tst.stopCoverage[];

        / A value the program assigned in a wrapper's place is never
        / overwritten or blessed as an original, and it is not an error of
        / the session: a test file may stub a function of the source it
        / loaded. It stays blocked until loading the source gives the name
        / another value.
        .tst.initCoverage enlist src;
        delete a from `.covcycle;
        `.covcycle.b set {[x]x+100};
        `.covcycle.c set `resqCovMissing;
        (.tst.coverageReplaced each `.covcycle.a`.covcycle.b`.covcycle.c) mustmatch 011b;
        replaced:.tst.coverageUnmeasuredRows[];
        (exec name from replaced where missing=`replaced) mustmatch `.covcycle.b`.covcycle.c;
        (.tst.stopCoverage[]) musteq 1b;
        must[original~.covcycle.a;"deleting an owned name should restore the original"];
        .covcycle.b[1] musteq 101;
        (get `.covcycle.c) musteq `resqCovMissing;
        must[all `.covcycle.b`.covcycle.c in key .tst.coverageBlockedValues;
             "both foreign values must remain blocked"];
        (count .tst.coverageOwners) musteq 0;
        restored:.tst.eventRows .tst.coverageLifecycleDiagnostics;
        (asc {x`name} each restored where {(x[`phase]~`restore) and x[`status]~`replaced} each restored)
            mustmatch (".covcycle.b";".covcycle.c");
        / The next session leaves both alone and names them as not measured.
        .tst.initCoverage enlist src;
        .covcycle.b[1] musteq 101;
        (get `.covcycle.c) musteq `resqCovMissing;
        must[not any `.covcycle.b`.covcycle.c in key .tst.coverageOwners;"neither is wrapped"];
        unmeasured:.tst.coverageUnmeasuredRows[];
        (exec name from unmeasured where missing=`entry) mustmatch `.covcycle.b`.covcycle.c;
        must[all (exec reason from unmeasured) like "a value assigned in its place during an earlier run*";
            "the reason says where the value came from"];
        (.tst.stopCoverage[]) musteq 1b;
        system "l ",src;
        .tst.initCoverage enlist src;
        .covcycle.b[1] musteq 3;
        (count .tst.coverageUnmeasuredRows[]) musteq 0;
        .tst.stopCoverage[];
    };

    should["publish probe locations only after the assignment succeeds"]{
        src:.tst.tempFile ".q";
        file:`$.tst.resolvePath src;
        name:`.covcycle.rejected;
        lines:enlist ".covcycle.rejected:{[x] a:x+1;$[x<3;a;0]};";
        (hsym file) 0:lines;
        .resq.util.loadQFile src;
        original:get name;
        `.resq.loaded mock ();
        `.tst.coverageStatements mock 1b;
        `.tst.coverageBranches mock 1b;
        .tst.initCoverage enlist src;
        `.tst.coverageAssign mock {[name;definition]`ok`error!(0b;"declined by host")};

        .tst.covInstrumentStatements[name;file;lines;1;1] musteq 0b;
        must[not file in key .tst.stmtProbeLines;"failed assignment published line probes"];
        (count .tst.statementSiteInstrumented) musteq 0;
        (count .tst.branchInstrumented) musteq 0;

        .tst.instrumentFile src;
        summary:(.tst.coverageModel[])`summary;
        .tst.stopCoverage[];
        must[original~get name;"failed assignment changed the host function"];
        delete rejected from `.covcycle;
        must[(0<summary`statementSitesFound) and 0<summary`branchSitesEligible;
             "the source must contain measurable statements and a branch"];
        actual:summary `functionsInstrumented`statementFunctionsInstrumented`statementSitesInstrumented`branchSitesInstrumented;
        actual musteq 0 0 0 0j;
    };
 };

.tst.desc["coverage self-instrumentation child"]{
    should["survive two context-attributed cycles with framework helpers instrumented"]{
        / Instrument framework helper files that the recording path itself
        / calls (toString via context metrics). A hit taken while another hit
        / is being recorded then re-enters recordExecution through a wrapped
        / helper, and only the re-entrancy latch prevents 'stack: the skip
        / list cannot name every helper the recorder will ever call.
        / Suite 1's temp source is torn down with suite 1, so this suite
        / creates its own.
        src:.tst.tempFile ".q";
        (hsym `$src) 0:("\\d .covself";"a:{[x]x+1};";"\\d .");
        system "l ",src;
        priorLoaded:.resq.loaded;
        priorInclude:@[get;`.tst.app.coverageInclude;{()}];
        priorContexts:.tst.coverageContexts;
        helpers:(.resq.HOME,"/lib/dsl/internals.q";
            .resq.HOME,"/lib/value_codec.q";
            .resq.HOME,"/lib/output/sanitize.q");
        / The fixture header rewrote .resq.loaded, so name the helper files
        / explicitly: instrumentation walks the loaded list, not the include
        / patterns.
        .resq.loaded:distinct .resq.loaded,enlist[src],helpers;
        .tst.app.coverageInclude:enlist[src],helpers;
        .tst.coverageContexts:1b;
        observed:`long$();
        helperWrapped:0b;
        do[2;
            .tst.initCoverage enlist src;
            helperWrapped:helperWrapped or `.tst.toString in key .tst.coverageOwners;
            .covself.a[10] musteq 11;
            observed,:enlist .tst.coverageData[`$.tst.resolvePath src;`.covself.a];
            .tst.stopCoverage[];
        ];
        .tst.coverageContexts:priorContexts;
        .tst.app.coverageInclude:priorInclude;
        .resq.loaded:priorLoaded;
        must[helperWrapped;
             "the probe must actually wrap a framework helper the recorder calls"];
        observed musteq 1 1j;
        must[0=count .tst.coverageOwners;
             "self-instrumented stop must release every owned name"];
        must[not 1b~.tst.coverageRecording;
             "the re-entrancy latch must be clear after stopCoverage"];
    };
 };

.tst.desc["upgrading live coverage ownership"]{
    should["validate and adopt the previous install order before retiring its maps"]{
        names:`.covmigration.a`.covmigration.b;
        originals:names!({x+1};{x+2});
        wrappers:names!({1+x};{2+x});
        `.covmigration.a mock wrappers first names;
        `.covmigration.b mock wrappers last names;
        `.tst.coverageOwners mock ()!();
        `.tst.coverageInstalledFunctions mock ()!();
        `.tst.coverageData mock (enlist `oldFile)!enlist names!2 0;
        `.tst.origFuncs mock originals;
        `.tst.covWrappers mock (enlist first names)#wrappers;
        `.tst.coverageInstallOrder mock reverse names;
        `.resq.PKGLOADING mock .resq.HOME,"/lib";
        path:.resq.PKGLOADING,"/coverage.q";
        delete coverageOwners from `.tst;
        mustthrow["*incomplete coverage ownership metadata*";(.resq.util.loadQFile;path)];
        must[not `coverageOwners in key `.tst;"incomplete metadata must remain available for recovery"];
        .tst.origFuncs mustmatch originals;
        .tst.covWrappers:wrappers;
        .resq.util.loadQFile path;
        (key .tst.coverageOwners) mustmatch reverse names;
        .tst.coverageInstalledFunctions[`oldFile] mustmatch enlist first names;
        .resq.util.loadQFile path;
        (key .tst.coverageOwners) mustmatch reverse names;
        `.covmigration.b set `resqCovMissing;
        (.tst.stopCoverage[]) musteq 1b;
        must[.covmigration.a~originals first names;"restore the exact legacy original"];
        .covmigration.b musteq `resqCovMissing;
        (count .tst.coverageOwners) musteq 0;
        must[not any `origFuncs`covWrappers`coverageInstallOrder in key `.tst;"retire the old maps after a successful transfer"];
    };
 };
