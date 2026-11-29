/ Per-run metadata, discovery snapshots, diagnostic recording and nested-run restoration.

.tst.shardMetadata:{[]
    allFiles:@[get;`.tst.app.allDiscoveredFiles;{()}];
    selected:@[get;`.tst.app.discoveredFiles;{()}];
    unit:@[get;`.tst.app.shardUnit;`file];
    `index`count`unit`algorithm`allFileCount`selectedFileCount`allUnitCount`selectedUnitCount`selectedFiles`selectedExecutionIds!(
        "j"$@[get;`.tst.app.shardIndex;0j];
        "j"$@[get;`.tst.app.shardCount;1j];
        string unit;
        $[unit~`file;"sorted-index-mod-v1";"stable-id-weighted-hash-v1"];
        "j"$count allFiles;
        "j"$count selected;
        "j"$@[get;`.tst.app.shardAllUnitCount;0j];
        "j"$@[get;`.tst.app.shardSelectedUnitCount;0j];
        .tst.repoRelativePath each selected;
        .tst.toString each @[get;`.tst.app.selectedExecutionIds;{()}])
 };

/ The post-filter inventory is the durable evidence boundary for a run. Tests,
/ plugins and reporters are all permitted to build nested/synthetic models, so
/ the final report must not reconstruct discovery and selection from whatever
/ mutable .tst.app values happen to remain at serialization time.
.tst.runSnapshot:{[]
    snapshot:@[get;`.tst.app.canonicalRunSnapshot;{()!()}];
    $[99h=type snapshot;snapshot;()!()]
 };

.tst.captureCanonicalRunSnapshot:{[]
    .tst.app.canonicalRunSnapshot:(
        `runMetadata`runStartedAt`allDiscoveredFiles`discoveredFiles,
        `executionInventory`selectedExecutionIds`selection`shard)!(
            .tst.app.runMetadata;
            .tst.app.runStartedAt;
            (),@[get;`.tst.app.allDiscoveredFiles;{()}];
            (),@[get;`.tst.app.discoveredFiles;{()}];
            @[get;`.tst.app.executionInventory;{()}];
            .tst.toString each @[get;`.tst.app.selectedExecutionIds;{()}];
            .tst.selectionMetadata[];
            .tst.shardMetadata[]);
    ::
 };

/ Nested report generation shares .tst.app with the enclosing run. Save only
/ the keys owned by the run and restore their values and presence on exit.
.tst.runStateKeys:`runStartedAt`runFinishedAt`runMetadata`diagnostics`stateNotes,
    `canonicalRunSnapshot`runOutputDir`selectedExecutionIds`selectedTestCount,
    `allDiscoveredFiles`discoveredFiles`executionInventory,
    `shardAllUnitCount`shardSelectedUnitCount`shardAllFileCount,
    `shardSelectedFileCount`executionState`executionIncompleteReason,
    `cleanupErrors`sandboxNamespaces`labels`vcsProbe,
    `vcsContextCache`vcsContextCacheRoot`vcsProbeCount;

.tst.captureRunState:{[]
    present:.tst.runStateKeys inter key `.tst.app;
    present!(get each {` sv (`.tst.app;x)} each present)
 };

.tst.restoreRunState:{[state]
    names:key state;
    introduced:(.tst.runStateKeys inter key `.tst.app) except names;
    if[count introduced;![`.tst.app;();0b;introduced]];
    i:0;
    while[i<count names;
        set[` sv (`.tst.app;names i);state names i];
        i+:1];
    ::
 };

.tst.withIsolatedRunState:{[fn;args]
    state:.tst.captureRunState[];
    .tst.app.canonicalRunSnapshot:()!();
    outcome:.[
        {[callable;arguments]
            result:$[0=count arguments;callable[];callable . arguments];
            (0b;result)};
        (fn;args);
        {[err](1b;err)}];
    .tst.restoreRunState state;
    if[first outcome;'last outcome];
    last outcome
 };

.tst.beginRunMetadata:{[]
    started:.z.p;
    root:.resq.util.normalizePath system "cd";
    host:getenv `HOSTNAME;
    if[0=count host;host:.tst.firstCommandLine "hostname 2>/dev/null"];
    runId:"run_",.tst.stableHashText[string[started],"\n",root,"\n",host];
    .tst.app.runStartedAt:started;
    .tst.app.runFinishedAt:0Np;
    .tst.app.vcsContextCache:()!();
    .tst.app.vcsContextCacheRoot:"";
    .tst.app.vcsProbeCount:0j;
    ordering:`randomized`seed`algorithm!(
        1b~@[get;`.tst.app.randomOrder;0b];
        "j"$@[get;`.tst.app.executionSeed;0j];
        "md5-counter-v1");
    metaKeys:`id`startedAt`finishedAt`durationSeconds`wallDurationSeconds`hostname`cwd,
        `qVersion`qRelease`os`resqVersion`labels`vcs`ci`config`ordering`selection`shard;
    .tst.app.runMetadata:metaKeys!(
        runId;.tst.isoTimestamp started;"";0f;0f;host;root;.tst.formatQVersion .z.K;
        string .z.k;string .z.o;$[`VERSION in key `.resq;.resq.VERSION;"unknown"];
        .tst.normalizeLabels @[get;`.tst.app.labels;{()!()}];
        .tst.vcsContext root;.tst.ciContext[];.tst.selectedConfig[];ordering;
        .tst.selectionMetadata[];.tst.shardMetadata[]);
    .tst.app.diagnostics:();
    .tst.app.stateNotes:();
    ::
 };

.tst.finishRunMetadata:{[]
    if[not `runMetadata in key `.tst.app;.tst.beginRunMetadata[]];
    current:.tst.app.runMetadata;
    if[count .tst.toString current`finishedAt;:current];
    snapshot:.tst.runSnapshot[];
    runMeta:$[`runMetadata in key snapshot;snapshot`runMetadata;current];
    started:$[`runStartedAt in key snapshot;snapshot`runStartedAt;.tst.app.runStartedAt];
    finished:.z.p;
    .tst.app.runFinishedAt:finished;
    runMeta[`finishedAt]:.tst.isoTimestamp finished;
    runMeta[`durationSeconds]:0f|("f"$finished-started)%1000000000;
    runMeta[`wallDurationSeconds]:runMeta`durationSeconds;
    runMeta[`selection]:$[`selection in key snapshot;
        snapshot`selection;.tst.selectionMetadata[]];
    runMeta[`shard]:$[`shard in key snapshot;
        snapshot`shard;.tst.shardMetadata[]];
    .tst.app.runMetadata:runMeta;
    runMeta
 };

.tst.recordDiagnostic:{[typeName;severity;phase;message;data]
    if[not `diagnostics in key `.tst.app;.tst.app.diagnostics:()];
    .tst.app.diagnostics,:enlist `type`severity`phase`message`data`timestamp!(
        typeName;severity;phase;.tst.toString message;data;.tst.isoTimestamp .z.p);
    ::
 };
