/ coverage.q - runtime coverage instrumentation and measurement model
/ Check the old ledger before loading helpers that its stop function may need.
if[(not `coverageOwners in key `.tst) and any `origFuncs`covWrappers`coverageInstallOrder in key `.tst;
    {[]
        originals:@[key;`.tst.origFuncs;{()}];
        wrappers:@[key;`.tst.covWrappers;{()}];
        order:@[get;`.tst.coverageInstallOrder;{()}];
        names:distinct order,originals,wrappers;
        if[(not all names in order) or (not all names in originals) or not all names in wrappers;
            '"Cannot upgrade incomplete coverage ownership metadata"];
    }[]];
.resq.require .resq.PKGLOADING,"/qlex.q"
.resq.require .resq.PKGLOADING,"/static_analysis.q"
.resq.require .resq.PKGLOADING,"/loader.q"
.resq.require .resq.PKGLOADING,"/output/coverage.q"
.resq.require .resq.PKGLOADING,"/coverage/ownership.q"
.resq.require .resq.PKGLOADING,"/coverage/wrappers.q"

/ A live upgrade from the previous three-map layout keeps active wrappers
/ callable and restorable. Current installations skip this block on reload.
if[not `coverageOwners in key `.tst;
    {[]
        order:distinct @[get;`.tst.coverageInstallOrder;{`symbol$()}];
        .tst.coverageOwners:$[count order;order!{`original`wrapper`binding!(.tst.origFuncs x;.tst.covWrappers x;x)} each order;()!()];
        legacy:`origFuncs`covWrappers`coverageInstallOrder inter key `.tst;
        if[count legacy;
            / Only positive per-file counters prove a legacy installation.
            hits:@[get;`.tst.coverageData;{()!()}];
            .tst.coverageInstalledFunctions:(key hits)!{(key x) where 0<value x} each value hits;
            ![`.tst;();0b;legacy]];
    }[]];
if[not `coverageData in key `.tst;.tst.coverageData:()!()]; / file -> func -> count
if[not `coverageInstalledFunctions in key `.tst;.tst.coverageInstalledFunctions:()!()];
if[not `coverageFileBindings in key `.tst;.tst.coverageFileBindings:()!()];
if[not `coverageEntryOnly in key `.tst;.tst.coverageEntryOnly:()!()]; / file -> names
if[not `coverageUnmeasured in key `.tst;
    .tst.coverageUnmeasured:([] file:`symbol$();name:`symbol$();reason:())];
if[not `covLastRefusal in key `.tst;.tst.covLastRefusal:""];
if[not `coverageSources in key `.tst;.tst.coverageSources:()!()];
if[not `coverageSourceBodies in key `.tst;.tst.coverageSourceBodies:()!()];
if[not `coverageEnabled in key `.tst;.tst.coverageEnabled:0b];
if[not `coverageEpoch in key `.tst;.tst.coverageEpoch:.z.p];
if[not `trackedFiles in key `.tst;.tst.trackedFiles:()];
if[not `lastCoverageSummary in key `.tst;
    .tst.lastCoverageSummary:
        `linesFound`linesHit`linePercent`functionsFound`functionsHit`functionPercent`branchesFound`branchesHit`branchPercent!(
            0j;0j;0f;0j;0j;0f;0j;0j;0f)];
if[not `lastCoverageModel in key `.tst;.tst.lastCoverageModel:()!()];
if[not `coverageLoadedFiles in key `.tst;.tst.coverageLoadedFiles:`symbol$()];
if[not `loadingStack in key `.tst;.tst.loadingStack:()];
if[not (`$"_covMissing") in key `.tst;.tst._covMissing:`resqCovMissing];

/ Optional attribution is deliberately separate from the aggregate maps above.
/ Aggregate probes are updated first; context accounting is trapped and bounded,
/ so enabling it cannot change application execution or a coverage gate.
if[not `coverageContextRegistry in key `.tst;.tst.coverageContextRegistry:()!()];
if[not `coverageContextMetricMeta in key `.tst;.tst.coverageContextMetricMeta:()!()];
if[not `coverageContextMetricHits in key `.tst;.tst.coverageContextMetricHits:(`symbol$())!`long$()];
if[not `coverageActiveContext in key `.tst;.tst.coverageActiveContext:()!()];
if[not `coverageContextOverflowActivations in key `.tst;.tst.coverageContextOverflowActivations:0j];
if[not `coverageContextDroppedHits in key `.tst;.tst.coverageContextDroppedHits:0j];
/ Context-independent metric identities and context/metric entry lookups are
/ cached for the lifetime of one coverage session. Probe execution must not
/ normalize paths or hash identities on every hit.
if[not `coverageMetricDefinitions in key `.tst;.tst.coverageMetricDefinitions:()!()];
if[not `coverageFunctionMetricKeys in key `.tst;.tst.coverageFunctionMetricKeys:()!()];
if[not `coverageStatementMetricKeys in key `.tst;.tst.coverageStatementMetricKeys:(`symbol$())!`symbol$()];
if[not `coverageBranchTrueMetricKeys in key `.tst;.tst.coverageBranchTrueMetricKeys:(`symbol$())!`symbol$()];
if[not `coverageBranchFalseMetricKeys in key `.tst;.tst.coverageBranchFalseMetricKeys:(`symbol$())!`symbol$()];
if[not `coverageContextEntryCache in key `.tst;.tst.coverageContextEntryCache:()!()];
if[not `coverageParseDiagnostics in key `.tst;.tst.coverageParseDiagnostics:()];
if[not `coverageParseFailed in key `.tst;.tst.coverageParseFailed:0b];

/ Functions that must never be wrapped (avoid recursion/self-instrumentation).
/ Every probe entry point and everything the probes call before the re-entrancy
/ flag is set must be here: a wrapped probe re-enters recordExecution from
/ inside itself, and only the flag bounds that recursion.
.tst.coverageSkipNames: `$(".tst.initCoverage";".tst.stopCoverage";".tst.recordExecution";".tst.resolvePath";".tst.wrapFunc";".tst.instrumentFile";".tst.loadSource";".tst.generateLCOV";".tst.generateHTML";
    ".tst.covL";".tst.covS";".tst.covC";".tst.ensureCoverageEntry";
    ".tst.recordCoverageContextMetric";".tst.recordCoverageContextMetricKey";
    ".tst.coverageMetricKey";".tst.coverageAssign";".tst.nativeCoverageAssign";".tst.safeValue";
    ".tst.recordCoverageLifecycle";".tst.coverageBinding";".tst.coverageInstallOriginal";".tst.coverageInstallProblem";".tst.coverageBlockName";
    ".tst.covBindingName";".tst.coverageBindingNamespace";".tst.installCoverageWrapper";".tst.restoreCoverageOne";".tst.restoreCoverageOwners";".tst.coverageAncestorReplaced";".tst.coverageReplaced";
    ".tst.coverageRecordBinding";".tst.coverageBindingsFor";".tst.coverageCanonicalPath";".tst.coverageWrapAliases";
    ".tst.coverageExcludeMatches";".tst.coverageIsOwnLib";".tst.coverageRealLookup";".tst.coverageRealPathFor";".tst.coverageInProject";
    ".tst.ensureCoverageContext";".tst.coverageCurrentContext";".tst.coverageContextMeta";
    ".tst.recordExecutionFast";".tst.recordExecutionSafe";
    ".tst.covLFast";".tst.covLSafe";".tst.covSFast";".tst.covSSafe";
    ".tst.covCFast";".tst.covCSafe";".tst.covIgnoreNoUpdate";".tst.selectCoverageProbes";
    ".tst.covSI";".tst.covCI";".tst.covCompactProbe";
    ".tst.covFuncArity";".resq.util.funcArity";".tst.covFunctionContext";".tst.covSameSource";
    ".tst.covEpochGuard";".tst.covNeedsOriginalFrame";".tst.covCompileIn";".tst.covCompileRefusal";".tst.covLambdaWrapper";".tst.covDerivedWrapper";".tst.covDispatch";".tst.wrapCoverageBody";".tst.coverageBeginAttempt";".tst.coverageEndAttempt";
    ".tst.coverageMarkEntryOnly";".tst.coverageIsEntryOnly";".tst.coverageRewrapDisplaced";".tst.coverageFunctionsForFile";
    ".tst.coverageNoteUnmeasured";".tst.coverageClearUnmeasured";".tst.coverageNoteMissing";".tst.covRefuse";".tst.coverageUnmeasuredRows");

/ Re-entrancy latch. When resQ's own lib is an explicit coverage source, the
/ bookkeeping helpers above the probes can themselves be wrapped; a hit taken
/ while another hit is being recorded must record nothing, or the wrapper ->
/ recordExecution -> wrapped-helper chain recurses to 'stack.
if[not `coverageRecording in key `.tst;.tst.coverageRecording:0b];

.tst.covIgnoreNoUpdate:{[e]
    if[(10h = type e) and e like "noupdate*"; :()];
    'e
 };

/ Helpers
.tst.resolvePath:{[path]
    s: $[10h = abs type path; path; string path];
    if[s like ":*"; s: 1 _ s];
    if[not s like "/*"; s: (system "cd"), "/", s];
    .resq.util.normalizePath s
 };

.tst._covNameStr:{[x]
    $[-11h=type x;string x;
      10h=type x;x;
      .tst.renderValueFull x]
 };

.tst._covNumStr:{[x] string `long$x };

/ Resolve a (possibly dotted, possibly namespaced) name to its value, returning
/ the `.tst._covMissing` sentinel when the name is unbound. The previous walk
/ gated on `nsSym in key \`.`, which is false for dotted CHILD namespaces
/ (e.g. \`.user.create lives under \`.user, not \`.), so it rejected every
/ \`.ns.func and wrapped nothing. A trapped `get` resolves any bound name -
/ root, namespaced, or nested - and the lambda handler keeps the sentinel
/ contract for unbound names. (\`get\` SIGNALS on an unknown name; the trap is
/ mandatory and its handler MUST be a lambda - \`@[f;x;e]\` requires it.)
.tst.safeValue:{[sym] @[get; sym; {[e] .tst._covMissing}] };
/ Clear measurement state only after wrapper ownership has been handled.
.tst.resetCoverageMeasurements:{[]
    .tst.trackedFiles::`symbol$();
    .tst.coverageData::()!();
    .tst.coverageInstalledFunctions::()!();
    .tst.coverageFileBindings::()!();
    .tst.coverageAliases::(`symbol$())!();
    .tst.coverageRealIndex::(`symbol$())!`symbol$();
    .tst.coverageRealPaths::(`symbol$())!();
    / Site records of this session; the numbering goes on, so a body that
    / outlives it finds no record instead of another function's.
    .tst.covCompactSites::(`long$())!();
    .tst.coverageEntryOnly::()!();
    .tst.coverageUnmeasured::([] file:`symbol$();name:`symbol$();reason:());
    .tst.coverageStillBlocked::`symbol$();
    .tst.coverageSources::()!();
    .tst.coverageSourceBodies::()!();
    .tst.coverageLoadedFiles::`symbol$();
    .tst.lastCoverageModel::()!();
    .tst.loadingStack::();
    .tst.lineCoverageData::()!();
    .tst.stmtInstrumented::()!();
    .tst.stmtProbeLines::()!();
    .tst.statementCoverageData::(`symbol$())!`long$();
    .tst.statementSiteInstrumented::()!();
    .tst.branchCoverageData::(`symbol$())!();
    .tst.branchInstrumented::()!();
    .tst.coverageContextRegistry::()!();
    .tst.coverageContextMetricMeta::()!();
    .tst.coverageContextMetricHits::(`symbol$())!`long$();
    .tst.coverageActiveContext::()!();
    .tst.coverageContextOverflowActivations::0j;
    .tst.coverageContextDroppedHits::0j;
    .tst.coverageMetricDefinitions::()!();
    .tst.coverageFunctionMetricKeys::()!();
    .tst.coverageStatementMetricKeys::(`symbol$())!`symbol$();
    .tst.coverageBranchTrueMetricKeys::(`symbol$())!`symbol$();
    .tst.coverageBranchFalseMetricKeys::(`symbol$())!`symbol$();
    .tst.coverageContextEntryCache::()!();
    .tst.coverageParseDiagnostics::();
    .tst.coverageParseFailed::0b;
    ::
 };

/ Disable probes first, restore in reverse installation order, retain ownership
/ only for wrappers whose assignment failed (so they remain callable), and then
/ clear measurement state. Repeated stop calls are safe and retry retained work.
.tst.stopCoverage:{[]
    .tst.coverageEnabled::0b;
    .tst.coverageEpoch::.z.p | .tst.coverageEpoch+0D00:00:00.000000001;
    .tst.coverageRecording::0b;
    errors:.tst.restoreCoverageOwners .tst.coverageAssign;
    .tst.resetCoverageMeasurements[];
    .tst.coverageInstallFailed::0b;
    .tst.coverageInstallErrors::();
    .tst.coverageLifecycleFailed::0<count errors;
    if[count errors;'"Coverage restoration failed: ","; " sv errors];
    1b
 };

.tst.ensureCoverageEntry:{[fileSym]
    if[not fileSym in key .tst.coverageData;
        .tst.coverageData[fileSym]: ()!();
        .tst.trackedFiles,: fileSym;
    ];
 };

.tst.coverageContextReserved:`unattributed`overflow;

.tst.coverageContextMeta:{[contextId;kind;testId;attempt;suite;description;file]
    `contextId`kind`testId`attempt`suite`description`file!(
        .tst.toString contextId;.tst.toString kind;.tst.toString testId;
        "j"$attempt;.tst.toString suite;.tst.toString description;
        .tst.repoRelativePath .tst.toString file)
 };

/ Register one context or fold it into the reserved overflow bucket. The limit
/ applies only to test/attempt contexts; the two reserved buckets never evict a
/ real context and make unattributed/overflow work visible even at the limit.
.tst.ensureCoverageContext:{[metadata]
    id:`$.tst.toString metadata`contextId;
    if[id in key .tst.coverageContextRegistry;
        :.tst.coverageContextRegistry id];
    if[(not id in .tst.coverageContextReserved) and
       count[(key .tst.coverageContextRegistry) except .tst.coverageContextReserved]>=
         "j"$@[get;`.tst.coverageContextMax;10000j];
        .tst.coverageContextOverflowActivations+:1;
        id:`overflow;
        metadata:.tst.coverageContextMeta[
            "overflow";"overflow";"";0j;"";"contexts beyond the configured limit";""]];
    if[not id in key .tst.coverageContextRegistry;
        .tst.coverageContextRegistry[id]:metadata];
    .tst.coverageContextRegistry id
 };

.tst.coverageCurrentContext:{[]
    if[(99h=type .tst.coverageActiveContext) and
       `contextId in key .tst.coverageActiveContext;
        :.tst.coverageActiveContext];
    .tst.ensureCoverageContext .tst.coverageContextMeta[
        "unattributed";"unattributed";"";0j;"";
        "work outside an active test attempt";""]
 };

/ Begin/end are called by the expectation runner. In test-detail mode every
/ retry shares one context; attempt-detail mode creates a stable child context.
.tst.coverageBeginAttempt:{[spec;expec;attempt]
    if[not 1b~@[get;`.tst.coverageContexts;0b];
        .tst.coverageActiveContext:()!();:()];
    / The parent test's identity, as the report's testId column has it. Not
    / .tst.rerunTestId: that is the key -last-failed selects by, which for a
    / shouldEach row is the case. A context that named the case here matched
    / no testId in the report.
    testId:.tst.expectationTestId[spec;expec];
    caseId:.tst.expectationCaseId[spec;expec];
    executionId:$[count caseId;caseId;testId];
    detail:1b~@[get;`.tst.coverageAttemptContexts;0b];
    contextId:$[detail;
        "attempt_",.tst.stableHashText[executionId,"\n",string["j"$attempt]];
        executionId];
    file:$[`tstPath in key spec;.resq.util.pathToString spec`tstPath;""];
    metadata:.tst.coverageContextMeta[
        contextId;$[detail;"attempt";"test"];testId;
        $[detail;"j"$attempt;0j];
        $[`title in key spec;spec`title;`];
        $[`desc in key expec;expec`desc;`];file];
    .tst.coverageActiveContext:.tst.ensureCoverageContext metadata;
    ::
 };

.tst.coverageEndAttempt:{[]
    .tst.coverageActiveContext:()!();
    ::
 };

.tst.coverageMetricMeta:{[contextId;metricId;kind;file;functionName;siteId;edgeIndex]
    `contextId`metricId`kind`file`function`siteId`edgeIndex`edgeLabel!(
        .tst.toString contextId;.tst.toString metricId;.tst.toString kind;
        .tst.repoRelativePath .tst.toString file;.tst.toString functionName;
        .tst.toString siteId;"j"$edgeIndex;
        $[0=edgeIndex;"true";1=edgeIndex;"false";""])
 };

/. Create one stable, context-independent metric definition. The definition
/ count is bounded by the context-entry limit: probes beyond it remain present
/ in aggregate coverage, increment droppedMetricHits, and cannot grow caches.
.tst.defineCoverageMetric:{[kind;file;functionName;siteId;edgeIndex]
    path:.tst.repoRelativePath .tst.toString file;
    identity:(.tst.toString kind),"\n",path,"\n",
        (.tst.toString functionName),"\n",(.tst.toString siteId),"\n",
        string["j"$edgeIndex];
    metricText:"metric_",.tst.stableHashText identity;
    metricKey:`$metricText;
    if[metricKey in key .tst.coverageMetricDefinitions;:metricKey];
    if[count[.tst.coverageMetricDefinitions]>=
       "j"$@[get;`.tst.coverageContextEntryMax;250000j];:`];
    .tst.coverageMetricDefinitions[metricKey]:
        `metricId`kind`file`function`siteId`edgeIndex`edgeLabel!(
            metricText;.tst.toString kind;path;.tst.toString functionName;
            .tst.toString siteId;"j"$edgeIndex;
            $[0=edgeIndex;"true";1=edgeIndex;"false";""]);
    metricKey
 };

.tst.ensureCoverageFunctionMetric:{[file;functionName]
    fileSym:$[10h=abs type file;`$file;file];
    byFunction:$[fileSym in key .tst.coverageFunctionMetricKeys;
        first .tst.coverageFunctionMetricKeys fileSym;()!()];
    if[functionName in key byFunction;:byFunction functionName];
    metricKey:.tst.defineCoverageMetric[
        `function;fileSym;functionName;`; -1j];
    if[not null metricKey;
        byFunction[functionName]:metricKey;
        / Box the nested dictionary. Unboxed dictionary assignment promotes the
        / outer map to a keyed table and later files with different function
        / names fail schema conformance.
        .tst.coverageFunctionMetricKeys[fileSym]:enlist byFunction];
    metricKey
 };

.tst.ensureCoverageStatementMetric:{[siteId;file]
    siteText:.tst.toString siteId;
    siteKey:`$siteText;
    if[siteKey in key .tst.coverageStatementMetricKeys;
        :.tst.coverageStatementMetricKeys siteKey];
    metricKey:.tst.defineCoverageMetric[`statement;file;`;siteText;-1j];
    if[not null metricKey;.tst.coverageStatementMetricKeys[siteKey]:metricKey];
    metricKey
 };

.tst.ensureCoverageBranchMetrics:{[siteId;file;functionName]
    siteText:.tst.toString siteId;
    siteKey:`$siteText;
    if[(siteKey in key .tst.coverageBranchTrueMetricKeys) and
       siteKey in key .tst.coverageBranchFalseMetricKeys;
        :`trueMetric`falseMetric!(
            .tst.coverageBranchTrueMetricKeys siteKey;
            .tst.coverageBranchFalseMetricKeys siteKey)];
    metricKeys:.tst.defineCoverageMetric[
        `branch;file;functionName;siteText;] each 0 1j;
    if[(2=count metricKeys) and not any null metricKeys;
        .tst.coverageBranchTrueMetricKeys[siteKey]:first metricKeys;
        .tst.coverageBranchFalseMetricKeys[siteKey]:last metricKeys];
    `trueMetric`falseMetric!(first metricKeys;last metricKeys)
 };

.tst.coverageBranchMetricKey:{[siteId;file;functionName;edgeIndex]
    metrics:.tst.ensureCoverageBranchMetrics[siteId;file;functionName];
    index:"j"$edgeIndex;
    $[0=index;metrics`trueMetric;1=index;metrics`falseMetric;`]
 };

.tst.coverageMetricKey:{[kind;file;functionName;siteId;edgeIndex]
    kindText:.tst.toString kind;
    kindKey:`$kindText;
    $[kindKey=`function;
        .tst.ensureCoverageFunctionMetric[file;functionName];
      kindKey=`statement;
        .tst.ensureCoverageStatementMetric[siteId;file];
      kindKey=`branch;
        .tst.coverageBranchMetricKey[
            siteId;file;functionName;edgeIndex];
      `]
 };

/. The hot path accepts a precomputed metric key. Its nested cache is the
/ (context, site/edge) join index; only a first-seen pair hashes the private
/ entry ID and constructs public metadata.
.tst.recordCoverageContextMetricKey:{[metricKey]
    if[null metricKey;.tst.coverageContextDroppedHits+:1j;:()];
    if[not metricKey in key .tst.coverageMetricDefinitions;
        .tst.coverageContextDroppedHits+:1j;:()];
    ctx:.tst.coverageCurrentContext[];
    contextId:.tst.toString ctx`contextId;
    contextKey:`$contextId;
    byMetric:$[contextKey in key .tst.coverageContextEntryCache;
        first .tst.coverageContextEntryCache contextKey;()!()];
    if[metricKey in key byMetric;
        cachedEntry:byMetric metricKey;
        if[cachedEntry in key .tst.coverageContextMetricHits;
            .tst.coverageContextMetricHits[cachedEntry]+:1j;:()]];
    if[count[.tst.coverageContextMetricHits]>=
       "j"$@[get;`.tst.coverageContextEntryMax;250000j];
        .tst.coverageContextDroppedHits+:1j;:()];
    definition:.tst.coverageMetricDefinitions metricKey;
    entryText:"entry_",.tst.stableHashText[
        contextId,"\n",.tst.toString definition`metricId];
    entryId:`$entryText;
    metadata:`contextId`metricId`kind`file`function`siteId`edgeIndex`edgeLabel!(
        contextId;definition`metricId;definition`kind;definition`file;
        definition`function;definition`siteId;definition`edgeIndex;
        definition`edgeLabel);
    .tst.coverageContextMetricMeta[entryId]:metadata;
    .tst.coverageContextMetricHits[entryId]:1j;
    byMetric[metricKey]:entryId;
    .tst.coverageContextEntryCache[contextKey]:enlist byMetric;
    ::
 };

/ Add one attributed hit. A unique context/metric pair consumes one bounded
/ entry; once full, existing entries keep counting and only new pairs are
/ dropped. The aggregate hit has already been recorded by every caller.
.tst.recordCoverageContextMetric:{[kind;file;functionName;siteId;edgeIndex]
    if[not 1b~@[get;`.tst.coverageContexts;0b];:()];
    metricKey:.tst.coverageMetricKey[
        kind;file;functionName;siteId;edgeIndex];
    .tst.recordCoverageContextMetricKey metricKey
 };

/ Apply include/exclude rules consistently to both statically inventoried files
/ and files observed at runtime. `explicit` means the user named a source root;
/ that is authoritative and may intentionally include resQ's own lib directory.
.tst.coveragePathIncluded:{[absPath;explicit]
    realPath: .tst.coverageRealPathFor absPath;
    candidates: distinct (enlist absPath), $[count realPath; enlist realPath; ()];
    includes: @[get; `.tst.app.coverageInclude; {()}];
    if[count includes;
        if[not any {[incs; p] any p like/: incs}[includes;] each candidates; :0b]];
    if[any .tst.coverageExcludeMatches each candidates; :0b];
    if[(not explicit) and any .tst.coverageIsOwnLib each candidates; :0b];
    1b
 };

/ A wrapper may still run through a captured callback after another file has
/ rebound its name. Report the installations observed over the entire session.
.tst.coverageFunctionsForFile:{[file]
    $[file in key .tst.coverageInstalledFunctions;.tst.coverageInstalledFunctions file;`symbol$()]
 };

/ Why a discovered function lacks measured statements. This is derived from
/ canonical runtime state so every reporter uses the same classification.
.tst.coverageFallbackReason:{[fileSym;name]
    if[not 1b~@[get;`.tst.coverageStatements;0b]; :`statement_mode_disabled];
    if[not fileSym in .tst.coverageLoadedFiles; :`source_not_loaded];
    if[not name in .tst.coverageFunctionsForFile fileSym; :`function_wrapper_unavailable];
    if[.tst.coverageIsEntryOnly[fileSym;name]; :`none];
    measured:$[fileSym in key .tst.stmtInstrumented;
        .tst.stmtInstrumented fileSym;`symbol$()];
    $[name in measured;`none;`rewrite_rejected]
 };

/ Aggregate instrumentation eligibility/completeness. Function coverage counts
/ every static function; statement completeness counts how many of those same
/ functions were safely rewritten with real probes.
.tst.coverageInstrumentationSummary:{[]
    files:key .tst.coverageData;
    found:sum 0,count each value .tst.coverageData;
    wrapped:sum 0,{[f;d] sum 0,(key d) in .tst.coverageFunctionsForFile f}'[files;value .tst.coverageData];
    measured:sum 0,{[f;d]
        names:$[f in key .tst.stmtInstrumented;.tst.stmtInstrumented f;`symbol$()];
        sum 0,(key d) in names
    }'[files;value .tst.coverageData];
    loaded:sum 0,files in .tst.coverageLoadedFiles;
    filesMeasured:sum 0,{[f] $[f in key .tst.stmtInstrumented;
        0<count .tst.stmtInstrumented f;0b]} each files;
    stmtMode:1b~@[get;`.tst.coverageStatements;0b];
    entryOnly:sum 0,{[f;d] sum 0,.tst.coverageIsEntryOnly[f;] each key d}'[files;value .tst.coverageData];
    stmtFound:found-entryOnly;
    fnPct:$[0=found;0f;100f*wrapped%found];
    stmtPct:$[0=stmtFound;0f;100f*measured%stmtFound];
    reasons:raze {[f;d] .tst.coverageFallbackReason[f;] each key d}'[
        files;value .tst.coverageData];
    reasonNames:`statement_mode_disabled`source_not_loaded`function_wrapper_unavailable`rewrite_rejected;
    reasonCounts:reasonNames!{[allReasons;reason] sum 0,allReasons=reason}[
        reasons;] each reasonNames;
    `filesFound`filesLoaded`filesWithStatements`functionsEligible`functionsInstrumented`functionInstrumentationPercent`statementMode`statementFunctionsEligible`statementFunctionsInstrumented`statementInstrumentationPercent`statementInstrumentationComplete`fallbackCounts!(
        count files;loaded;filesMeasured;found;wrapped;fnPct;stmtMode;stmtFound;measured;stmtPct;
        stmtMode and (0<stmtFound) and stmtFound=measured;reasonCounts)
 };

/ Resolve explicit roots to the canonical set of source files. Empty or invalid
/ declarations fail closed: a typo must not produce a green 0/0 coverage run.
.tst.coverageManifest:{[roots]
    rs: $[10h=type roots; enlist roots;
          -11h=type roots; enlist string roots;
          11h=type roots; string each roots;
          0h=type roots; {$[10h=type x;x;string x]} each roots;
          ()];
    if[0=count rs; '"Coverage source manifest is empty"];
    discovered: raze {[root]
        absRoot: .tst.resolvePath root;
        .tst.static.findSources absRoot
    } each rs;
    paths: distinct .tst.resolvePath each string each discovered;
    if[count paths;
        reals: .tst.static.realPaths paths;
        if[count[reals] = count paths;
            .tst.coverageRealPaths,: (`$paths)!reals]];
    paths: paths where .tst.coveragePathIncluded[;1b] each paths;
    if[0=count paths;
        '"Coverage source manifest matched 0 .q files: ", ", " sv rs];
    `$paths
 };

/ A session keeps the source text and definition positions it measured. A
/ load notification refreshes that file; report generation reads the snapshot.
.tst.coverageIndexBodies:{[]
    / Within a file, the last assignment owns its name. Across files, a
    / multiply claimed name cannot establish the source of a projected base.
    rows:raze {[src]
        fns:src`lambdas;
        fns last each value group fns`name
    } each value .tst.coverageSources;
    bodies:()!();
    if[count rows;
        byName:group rows`name;
        bodies:(key byName)!{[texts;idx] $[1=count idx;.tst.static.loadedText texts first idx;""]}[
            rows`text;] each value byName];
    .tst.coverageSourceBodies:bodies;
 };

.tst.coverageSource:{[file;refresh]
    if[file in key .tst.coverageSources;
        cached:.tst.coverageSources file;
        if[not refresh;:cached];
        lines:@[read0;hsym file;{()}];
        if[lines~cached`lines;:cached];
        source:.tst.static.sourceInventory lines;
        .tst.coverageSources[file]:source;
        .tst.coverageIndexBodies[];
        :source];
    source:.tst.static.sourceFile file;
    .tst.coverageSources[file]:source;
    .tst.coverageIndexBodies[];
    source
 };

/ Seed statically discovered names before tests load code. Runtime probes
/ update the same keys, including for modules that were declared but unused.
.tst.seedCoverageFile:{[file]
    fileSym:`$.tst.resolvePath file;
    .tst.ensureCoverageEntry fileSym;
    source:.tst.coverageSource[fileSym;0b];
    rows:.tst.static.coverageRows[source;key .tst.coverageSourceBodies];
    missing:rows[`name] except key .tst.coverageData fileSym;
    if[count missing;.tst.coverageData[fileSym;missing]:(count missing)#0j];
    .tst.coverageMarkEntryOnly[fileSym;] each rows[`name] where 0<count each rows`expression;
    ::
 };

/ Definitions with an entry to count and no statements of their own: a named
/ projection or composition, and a lambda kept by reference because it hands
/ out its own frame. They stay out of the statement-instrumentation counts,
/ which otherwise could never be complete for a file that defines one.
.tst.coverageMarkEntryOnly:{[file;name]
    known:$[file in key .tst.coverageEntryOnly;.tst.coverageEntryOnly file;`symbol$()];
    .tst.coverageEntryOnly[file]:distinct known,name;
 };

.tst.coverageIsEntryOnly:{[file;name]
    $[file in key .tst.coverageEntryOnly;name in .tst.coverageEntryOnly file;0b]
 };

/ Record execution (called by wrappers)
.tst.recordExecutionFast:{[file;funcName]
    if[not .tst.coverageEnabled; :()];
    / A wrapped bookkeeping helper called from THIS body re-enters here through
    / its wrapper; absorbing the nested call bounds the recursion at depth one
    / while the helper's original definition still runs.
    if[1b~.tst.coverageRecording; :()];
    .tst.coverageRecording::1b;

    fileSym: $[10h = abs type file; `$file; file];
    .tst.ensureCoverageEntry[fileSym];

    if[not funcName in key .tst.coverageData[fileSym];
        .tst.coverageData[fileSym;funcName]: 0;
    ];

    .tst.coverageData[fileSym;funcName]+: 1;
    .[.tst.recordCoverageContextMetric;
        (`function;fileSym;funcName;`; -1j);{[e] ::}];
    .tst.coverageRecording::0b;
 };

.tst.recordExecutionSafe:{[file;funcName]
    @[{[a] .tst.recordExecutionFast[a 0; a 1]}; (file; funcName); .tst.covIgnoreNoUpdate]
 };

.tst.recordExecution: $[0i < system "s"; .tst.recordExecutionSafe; .tst.recordExecutionFast];

.tst.wrapFunc:{[name;file]
    original:.tst.coverageInstallOriginal name;
    .tst.wrapCoverageBody[name;file;original;original]
 };

.tst.wrapCoverageBody:{[name;file;original;body]
    if[not type[original] in 100 101 102 104 105h;
        .tst.coverageNoteUnmeasured[file;name;"the name holds a value that is not a function"];
        :0b];
    arity:@[.tst.covFuncArity;original;{0Nj}];
    if[(null arity) or not arity within 1 8;
        .tst.coverageNoteUnmeasured[file;name;"its number of arguments could not be read"];
        :0b];
    byReference:$[100h=type original;.tst.covNeedsOriginalFrame original;1b];
    wrapper:$[byReference;.tst.covDerivedWrapper[name;file;original;arity];
        .tst.covLambdaWrapper[name;file;original;body]];
    if[(::)~wrapper;
        .tst.coverageNoteUnmeasured[file;name;"its wrapper did not compile"];
        :0b];
    if[1b~@[get;`.tst.coverageContexts;0b];.tst.ensureCoverageFunctionMetric[file;name]];
    if[not .tst.installCoverageWrapper[name;original;wrapper];
        .tst.coverageNoteUnmeasured[file;name;"the name could not be assigned"];
        :0b];
    .tst.coverageInstalledFunctions[file]:distinct (.tst.coverageFunctionsForFile file),name;
    .tst.coverageRecordBinding[file;name;.tst.covBindingName name];
    .tst.coverageClearUnmeasured[file;name];
    1b
 };

.tst.coverageRecordBinding:{[file;name;bound]
    cur:$[file in key .tst.coverageFileBindings;.tst.coverageFileBindings file;([] name:`symbol$();binding:`symbol$())];
    if[not any (cur[`name]=name) and cur[`binding]=bound;
        .tst.coverageFileBindings[file]:cur,enlist `name`binding!(name;bound)];
    ::
 };

.tst.coverageBindingsFor:{[file;fnName]
    if[not file in key .tst.coverageFileBindings;:enlist .tst.covBindingName fnName];
    cur:.tst.coverageFileBindings file;
    found:cur[`binding] where cur[`name]=fnName;
    $[count found;found;enlist .tst.covBindingName fnName]
 };

/ Why a function of a loaded file carries no probe, kept for the warning a
/ run prints. A function without one counts as not covered, and nothing else
/ tells the reader it was never measured. One row per file and name: a
/ dictionary of dictionaries turns into a table when its values conform.
.tst.coverageNoUnmeasured:{[] ([] file:`symbol$();name:`symbol$();reason:())};

.tst.coverageNoteUnmeasured:{[sourceFile;fnName;why]
    .tst.coverageClearUnmeasured[sourceFile;fnName];
    .tst.coverageUnmeasured,:enlist `file`name`reason!(sourceFile;fnName;.tst.toString why);
 };

.tst.coverageClearUnmeasured:{[sourceFile;fnName]
    known:.tst.coverageUnmeasured;
    .tst.coverageUnmeasured:known where not (sourceFile=known`file) and fnName=known`name;
 };

/ coverageInstallOriginal gives nothing for a name that is already wrapped,
/ which is the measured case, and for names it cannot or must not wrap.
.tst.coverageNoteMissing:{[file;name]
    bound:.tst.covBindingName name;
    binding:.tst.coverageBinding bound;
    if[not first binding;
        .tst.coverageNoteUnmeasured[file;name;"the name is not defined after the file loaded"];
        :()];
    if[bound in key .tst.coverageOwners;
        if[(last binding)~.tst.coverageOwners[bound;`wrapper];
            / Wrapped already. It is this file's unless another one owns the name.
            if[not name in .tst.coverageFunctionsForFile file;
                .tst.coverageNoteUnmeasured[file;name;
                    "another source file defines this name and holds its probe"]];
            :()]];
    .tst.coverageNoteUnmeasured[file;name;$[(name in .tst.coverageSkipNames) or bound in .tst.coverageSkipNames;
        "resQ does not measure its own coverage helpers";
        bound in .tst.coverageStillBlocked;
        "a value assigned in its place during an earlier run still holds the name";
        "another definition took this name while it was being measured"]];
 };

/ The reason a statement rewrite was refused, read by the caller right after.
.tst.covRefuse:{[reason] .tst.covLastRefusal:reason; ::};

/ The functions of loaded files a run could not measure, one row each with
/ what is missing (`entry: no probe at all; `statements: an entry probe and
/ no statement probes; `replaced: the program gave the name another value,
/ whose calls are not this function's) and why.
.tst.coverageUnmeasuredRows:{[]
    stmtMode:1b~@[get;`.tst.coverageStatements;0b];
    raze {[stmtMode;file]
        source:.tst.coverageSource[file;0b];
        rows:.tst.static.coverageRows[source;key .tst.coverageSourceBodies];
        installed:.tst.coverageFunctionsForFile file;
        measured:$[file in key .tst.stmtInstrumented;.tst.stmtInstrumented file;`symbol$()];
        noted:.tst.coverageUnmeasured where file=.tst.coverageUnmeasured`file;
        reasons:(noted`name)!noted`reason;
        raze {[stmtMode;file;installed;measured;reasons;row]
            name:row`name;
            missing:$[not name in installed;`entry;
                any .tst.coverageReplaced each .tst.coverageBindingsFor[file;name];`replaced;
                stmtMode and (not .tst.coverageIsEntryOnly[file;name]) and not name in measured;`statements;
                `];
            if[null missing;:()];
            reason:$[`replaced~missing;"a test or the application assigned the name after the file was loaded";
                name in key reasons;reasons name;""];
            enlist `file`line`name`missing`reason!(file;"j"$row`line;name;missing;reason)
          }[stmtMode;file;installed;measured;reasons] each rows
      }[stmtMode] each .tst.coverageLoadedFiles
 };

/ Instrument a loaded file (analyze and wrap functions)
/ @param pathStr (string) Absolute normalized path
/ A source file can be reached by more than one path: through a linked
/ directory, or a link to the file itself. Counted under the path it was
/ loaded by it became a second file, and the one under --source kept 0 hits
/ for functions the tests had run. A path that is not a known source is
/ resolved to the file it is, and is counted as the known source that is
/ the same file. The exclusions and the inclusions are asked of both paths:
/ a link is not a way round -cov-exclude.
if[not `coverageAliases in key `.tst;.tst.coverageAliases:(`symbol$())!()];
if[not `coverageRealIndex in key `.tst;.tst.coverageRealIndex:(`symbol$())!`symbol$()];
if[not `coverageRealPaths in key `.tst;.tst.coverageRealPaths:(`symbol$())!()];

.tst.coverageRealPathFor:{[absPath]
    asked:`$absPath;
    if[asked in key .tst.coverageRealPaths;:.tst.coverageRealPaths asked];
    real:.tst.static.realPath absPath;
    .tst.coverageRealPaths[asked]:real;
    real
 };

.tst.coverageExcludeMatches:{[absPath]
    excludes: @[get; `.tst.app.coverageExclude; {()}];
    (0 < count excludes) and any absPath like/: excludes
 };

.tst.coverageIsOwnLib:{[absPath]
    includes: @[get; `.tst.app.coverageInclude; {()}];
    if[0 < count includes; :0b];
    home: @[get; `.resq.HOME; {""}];
    (0 < count home) and absPath like home,"/lib/*"
 };

.tst.coverageRealLookup:{[realPath]
    known: key .tst.coverageData;
    if[0 = count known; :""];
    realSym: `$realPath;
    if[realSym in known; :realPath];
    missing: known except key .tst.coverageRealIndex;
    if[count missing;
        resolved: .tst.static.realPaths string missing;
        if[count[resolved] = count missing;
            .tst.coverageRealIndex[missing]: `$resolved]];
    vals: value .tst.coverageRealIndex;
    knownKeys: key .tst.coverageRealIndex;
    at: vals ? realSym;
    $[at < count knownKeys; string knownKeys at; ""]
 };

.tst.coverageCanonicalPath:{[absPath]
    asked:`$absPath;
    known:key .tst.coverageData;
    if[asked in known;:absPath];
    if[asked in key .tst.coverageAliases;:.tst.coverageAliases asked];
    real:.tst.coverageRealPathFor absPath;
    found:.tst.coverageRealLookup real;
    / A file no known one is: named by where it is, which is one name however
    / it was reached. A link that leads out of the project is the exception.
    / The file is then outside it, and a report names such a file by its
    / absolute path: src/calc.q, with src a link to a shared directory, was
    / listed under that directory's path on the machine that ran it. It
    / keeps the path the project has for it.
    resolved:$[count found;found;
               0=count real;absPath;
               .tst.coverageInProject[absPath] and not .tst.coverageInProject real;absPath;
               real];
    .tst.coverageAliases[asked]:resolved;
    resolved
 };

/ Whether the path is below the project directory, the one reports name
/ paths from.
.tst.coverageInProject:{[path]
    prefix:(.resq.util.normalizePath @[get;`.tst.app.baseDir;{system "cd"}]),"/";
    ((count path)>count prefix) and prefix~(count prefix)#path
 };

.tst.instrumentFile:{[pathStr]
    if[not .tst.coverageEnabled; :()];
    / The load that brought us here can have loaded other sources on its way.
    .tst.coverageRewrapDisplaced[];

    absPath: .tst.resolvePath pathStr;
    if[.tst.coverageExcludeMatches absPath; :()];
    if[.tst.coverageIsOwnLib absPath; :()];

    canonPath: .tst.coverageCanonicalPath absPath;
    realPath: .tst.coverageRealPathFor absPath;
    candidates: distinct (absPath; canonPath), $[count realPath; enlist realPath; ()];
    if[any .tst.coverageExcludeMatches each candidates; :()];
    if[any .tst.coverageIsOwnLib each candidates; :()];
    includes: @[get; `.tst.app.coverageInclude; {()}];
    if[count includes;
        if[not any {[incs; p] any p like/: incs}[includes;] each candidates; :()]];
    absPath: canonPath;


    fileSym: `$absPath;
    .tst.ensureCoverageEntry[fileSym];

    fHandle: hsym (`$":" , absPath);
    if[() ~ key fHandle; :()];

    source:.tst.coverageSource[fileSym;1b];
    fns:.tst.static.coverageRows[source;key .tst.coverageSourceBodies];
    if[0=count fns;:()];
    .tst.coverageLoadedFiles:distinct .tst.coverageLoadedFiles,fileSym;
    .tst.instrumentSourceDefinition[fileSym;source;] each fns;
 };

/ A source file can load another one itself (\l src/util.q at the top of a
/ module). q runs that line, so nothing here sees the load, and it binds the
/ functions of a file that already carries wrappers to fresh definitions. Its
/ calls then went uncounted for the rest of the run. Instrument again each
/ loaded file with a name that holds its own source once more instead of the
/ wrapper. A name bound to anything else is left alone, as it is everywhere:
/ a stub a test put there, or the same text loaded from another file, which
/ owns the name from then on. Returns the files instrumented again.
if[not `coverageRewrapping in key `.tst;.tst.coverageRewrapping:0b];
.tst.coverageRewrapDisplaced:{[]
    if[.tst.coverageRewrapping;:`symbol$()];
    files:@[get;`.tst.coverageLoadedFiles;{`symbol$()}];
    targets:raze {[file]
        names:.tst.coverageFunctionsForFile file;
        raze {[file;name]
            bounds:.tst.coverageBindingsFor[file;name];
            bounds:bounds where bounds in key .tst.coverageOwners;
            hit:bounds where {[file;bound]
                binding:.tst.coverageBinding bound;
                if[not first binding;:0b];
                owner:.tst.coverageOwners bound;
                live:last binding;
                if[live~owner`wrapper;:0b];
                if[not .tst.covSameSource[live;owner`original];:0b];
                $[100h=type live;.tst.static.loadedFrom[live;string file];1b]
              }[file] each bounds;
            {[file;name;bound]
                ns:$[name~bound;"";.tst.coverageBindingNamespace bound];
                (file;ns)
              }[file;name] each hit
          }[file] each names
      } each files;
    targets:distinct targets;
    if[0=count targets;:`symbol$()];
    .tst.coverageRewrapping:1b;
    prevNs:system "d";
    {[prevNs;pair]
        file:pair 0; ns:pair 1;
        .[{[file;ns]
            if[count ns; system "d ",ns];
            .tst.instrumentFile string file
          };(file;ns);{[p;e]
            -1 "Coverage: could not instrument ",p,": ",.tst.toString e}[string file]];
        system "d ",string prevNs;
      }[prevNs] each targets;
    .tst.coverageRewrapping:0b;
    distinct targets[;0]
 };

/ Match a saved parse tree against the live closure, without evaluating code
/ from the application. A different projection at the same name is a stub.
.tst.covOperandMatches:{[ns;pair]
    expected:pair 0;
    actual:pair 1;
    if[-11h=type expected;
        name:.tst.static.qualified[ns;expected];
        bodies:.tst.coverageSourceBodies;
        if[name in key bodies;if[0=count bodies name;:0b]];
        live:.tst.safeValue name;
        bound:.tst.covBindingName name;
        if[(bound in key .tst.coverageOwners) and live~.tst.coverageOwners[bound;`wrapper];
            if[actual~live;:1b];
            live:.tst.coverageOwners[bound;`original]];
        if[not live~actual;:0b];
        if[(100h=type live) and name in key bodies;
            :bodies[name]~.tst.static.loadedText last value live];
        :1b];
    / q quotes symbol literals (including symbol vectors) in the parse tree.
    if[(type expected) in 0 11h;
        if[1=count expected;:(first expected)~actual];
        / Any other list is an expression q evaluated when it bound the
        / argument (add[1+1;]). Its value is not known without running
        / application code; the base and the open slots identify the definition.
        :1b];
    / An inline lambda is parsed here and was compiled in the file's namespace
    / there: the same text, and not the same object.
    if[100h=type expected;:.tst.covSameSource[expected;actual]];
    expected~actual
 };

.tst.covDerivedMatches:{[ns;expr;live]
    composition:(')~first expr;
    if[not type[live]=$[composition;105h;104h];:0b];
    expected:$[composition;1_expr;expr];
    actual:value live;
    if[count[actual]<>count expected;:0b];
    all .tst.covOperandMatches[ns;] each flip (expected;actual)
 };

/ Keep original line and column numbers for probes, while excluding other
/ expressions on the opening and closing lines of this particular lambda.
.tst.coverageDefinitionLines:{[lines;row]
    lo:row[`line]-1;hi:row[`endLine]-1;
    lines[hi]:row[`endCol]#lines hi;
    startCol:row[`col]-1;
    lines[lo]:(startCol#" "),startCol _ lines lo;
    lines
 };

.tst.instrumentSourceDefinition:{[file;source;row]
    name:row`name;
    / Runtime-discovered files share the same denominator as explicit roots,
    / including functions that were installed but never called.
    if[not name in key .tst.coverageData file; .tst.coverageData[file;name]:0j];
    original:.tst.coverageInstallOriginal name;
    if[original~.tst._covMissing;
        .tst.coverageNoteMissing[file;name];
        :()];
    if[count row`expression;
        .tst.coverageMarkEntryOnly[file;name];
        $[.tst.covDerivedMatches[source[`namespaces] row[`line]-1;row`expression;original];
            .tst.wrapCoverageBody[name;file;original;original];
            .tst.coverageNoteUnmeasured[file;name;
                "the value in memory is not the projection or composition the file defines"]];
        :()];
    if[not 100h=type original;
        .tst.coverageNoteUnmeasured[file;name;"the name holds a value that is not a function"];
        :()];
    / A caller can replace one live definition with a stub from another file.
    if[not .tst.static.loadedText[row`text]~.tst.static.loadedText last value original;
        .tst.coverageNoteUnmeasured[file;name;
            "the function in memory is not the one the file defines (redefined after the load, or a stub)"];
        :()];
    / A function that hands out its own frame keeps its body. Its entries are
    / counted through a wrapper that calls the original object.
    if[.tst.covNeedsOriginalFrame original;
        .tst.coverageMarkEntryOnly[file;name];
        if[.tst.wrapCoverageBody[name;file;original;original];
            .tst.coverageWrapAliases[name;original;source;row]];
        :()];
    plan:(::);
    probing:(1b~@[get;`.tst.coverageStatements;0b]) or 1b~@[get;`.tst.coverageBranches;0b];
    / A body with nothing in it has no statement to carry a probe. Its entries
    / are counted and it is not held against statement completeness: a no-op
    / callback (`{[x]}`) made the line gate refuse the run as partial.
    if[probing and .tst.covBodyIsEmpty row`text;
        .tst.coverageMarkEntryOnly[file;name];
        if[.tst.wrapCoverageBody[name;file;original;original];
            .tst.coverageWrapAliases[name;original;source;row]];
        :()];
    if[probing;
        lines:.tst.coverageDefinitionLines[source`lines;row];
        .tst.covLastRefusal:"";
        plan:@[.tst.covPrepareStatements[name;file;lines;row`line;];row`endLine;
            {[e] .tst.covRefuse "rewriting it signalled ",.tst.toString e}]];
    body:$[plan~(::);original;plan`body];
    installed:.tst.wrapCoverageBody[name;file;original;body];
    if[installed;.tst.coverageWrapAliases[name;original;source;row]];
    if[installed and probing and plan~(::);
        .tst.coverageNoteUnmeasured[file;name;.tst.covLastRefusal]];
    if[(not installed) or plan~(::);:()];
    .tst.covPublishProbes[file;plan];
    if[1b~@[get;`.tst.coverageStatements;0b];
        measured:$[file in key .tst.stmtInstrumented;.tst.stmtInstrumented file;`symbol$()];
        .tst.stmtInstrumented[file]:distinct measured,name];
    ::
 };

/ `f:g:{...}` binds one function to two names. The inventory lists it under
/ the inner one, which gets the wrapper; a call through the outer name ran
/ the same code without it and was not counted. Each outer name that still
/ holds that function gets the same wrapper, and its calls count for the
/ function. Supports continuation lines, comments, and mixed bare/dotted names.
.tst.coverageWrapAliases:{[name;original;source;row]
    lines:source`lines;
    if[(row[`line]<1) or row[`line]>count lines;:()];
    ln:row[`line]-1;
    text:(row[`col]-1)#lines ln;
    if[(ln>0) and (0=count text except " \t") and (first lines[ln],"x") in " \t";
        opensStatement:{[line] (0<count line) and not (first line) in " \t\r"} each ln#lines;
        if[any opensStatement;
            from:last where opensStatement;
            seg:lines from+til 1+ln-from;
            seg[count[seg]-1]:text;
            text:" " sv .tst.qlex.maskLines[seg; 1b; 0b; 1b]]];
    text:first .tst.qlex.maskLines[enlist text; 1b; 0b; 1b];
    if[.tst.static.isViewStatement text;:()];
    text:(1+(-1)^last where text=";") _ text;
    names:{.tst.qlex.lstrip .tst.qlex.rstrip x} each ":" vs text;
    names:names where 0<count each names;
    if[(2>count names) or not all .tst.static.validFunctionName each names;:()];
    ns:$[ln<count source`namespaces;source[`namespaces] ln;""];
    inner:last names;
    if[not name~.tst.static.qualified[ns;`$inner];:()];
    wrapper:last .tst.coverageBinding .tst.covBindingName name;
    rootViews:@[views; ::; {`symbol$()}];
    {[ns;original;wrapper;rootViews;outer]
        target:.tst.static.qualified[ns;`$outer];
        bound:.tst.covBindingName target;
        bs:string bound;
        if[(bs like "..*") and (`$2 _ bs) in rootViews; :()];
        held:.tst.coverageBinding bound;
        if[(first held) and original~last held;
            .tst.installCoverageWrapper[target;original;wrapper]];
      }[ns;original;wrapper;rootViews] each -1 _ names;
 };

/ Build a per-line active-namespace vector from a file's `\d <ns>` and top-level
/ `system "d <ns>"` directives via the unified qlex scanner. Returns a list of
/ strings ("" at root, ".user", ...) in effect ON each line.
.tst.coverageSysDNamespaces:{[lines]
    if[0 = count lines; :enlist ""];
    .tst.qlex.namespacesByLine lines
 };

/ Qualify a bare function name with the runtime-`d` namespace active at `line`
/ (1-based, as exploreFile reports). Already-dotted names pass through.
.tst.coverageQualifyName:{[nsAt;line;name]
    s: string name;
    if[s like ".*"; :name];                 / already namespaced
    idx: line - 1;                          / nsAt is 0-based per source line
    if[(idx < 0) or idx >= count nsAt; :name];
    ns: nsAt idx;
    if[0 = count ns; :name];
    `$ns, ".", s
 };

/ Load a .q file by absolute path, tolerating spaces in the path.
/ q's `\l` (system "l ...") cannot parse a path containing spaces - it splits on
/ whitespace and raises 'nyi. The portable workaround is to chdir into the file's
/ directory (q's `system "cd <dir>"` IS the supported way to chdir the q process,
/ and it does accept a spaced directory) and `\l` the bare basename, then restore
/ the previous working directory. The cwd is restored on BOTH success and error.
.tst.coverageLoadFile:{[pathStr]
    .resq.util.loadQFile pathStr
 };

/ Load and instrument a source file explicitly
.tst.loadSource:{[file]
    pathStr: .tst.resolvePath file;

    if[any pathStr~/:.tst.loadingStack; :()];
    .tst.loadingStack,: enlist pathStr;

    @[.tst.coverageLoadFile; pathStr; {[e]
        .tst.loadingStack:: -1 _ .tst.loadingStack;
        'e
    }];

    .tst.instrumentFile pathStr;
    .tst.loadingStack:: -1 _ .tst.loadingStack;
 };

/ Instrument already-loaded .q files once coverage is enabled
.tst.instrumentLoadedFiles:{[]
    / `utl in key `.` is ALWAYS false: q's root key list does not report child
    / namespaces (`key `.` is empty even when .utl exists, while `key `.utl`
    / works). This guard therefore returned before instrumenting anything, so
    / coverage only ever saw files loaded through .tst.sysl (\l) and nothing
    / loaded via .utl.require. Probe the variable itself instead.
    loaded: @[get; `.resq.loaded; {()}];
    if[0 = count loaded; :()];

    files: loaded where (loaded like "*.q") and not loaded like "*coverage.q";
    files: files where 0 < count each files;

    / Trapped per file for the same reason: one unreadable or unparseable source
    / must not stop the remaining files being instrumented.
    { @[.tst.instrumentFile; .tst.resolvePath x; {[p;e]
          -1 "Coverage: could not instrument ", p, ": ", .tst.toString e
        }[.tst.resolvePath x]] } each files;
 };

/ Whether memory holds a function as the source file defines it: same name,
/ same text. A function of that name that a test defined itself (a stub for a
/ module it never loads) does not make the file loaded.
.tst.coverageFileInMemory:{[fileSym]
    source:.tst.coverageSource[fileSym;1b];
    fns:source`lambdas;
    if[any {[r] live:.tst.safeValue r`name;
        $[100h=type live;.tst.static.loadedText[r`text]~.tst.static.loadedText last value live;0b]} each fns;:1b];
    defs:.tst.static.coverageRows[source;key .tst.coverageSourceBodies];
    derived:select from defs where 0<count each expression;
    any {[ns;r].tst.covDerivedMatches[ns[r[`line]-1];r`expression;.tst.safeValue r`name]}[
        source`namespaces] each derived
 };

/ The source files whose functions are in memory but were never instrumented.
/ A test file that loads its code through a loader of its own (a function
/ that calls system "l", as team codebases do) gets it in by a road coverage
/ did not watch: only \l, system "l" in a test file and .utl.require were.
/ Those files were listed from --source with no hits, called or not. Once
/ the test files have loaded, each is instrumented as if loaded with \l. A
/ file already instrumented is left alone: instrumenting twice would replace
/ the wrappers in place. Returns the files instrumented.
.tst.instrumentSourcesInMemory:{[]
    if[not 1b ~ @[get; `.tst.coverageEnabled; 0b]; :`symbol$()];
    .tst.coverageRewrapDisplaced[];
    files: (key .tst.coverageData) except @[get; `.tst.coverageLoadedFiles; {`symbol$()}];
    files: files where .tst.coverageFileInMemory each files;
    {[f] @[.tst.instrumentFile; string f; {[p;e]
        -1 "Coverage: could not instrument ", p, ": ", .tst.toString e}[string f]]} each files;
    files
 };

/ Initialize coverage and instrument already-loaded files
.tst.initCoverage:{[files]
    / Never clear ownership before unwinding the preceding session.
    .tst.stopCoverage[];
    .tst.coverageLifecycleDiagnostics::();
    .tst.coverageLifecycleFailed::0b;
    .tst.coverageInstallFailed::0b;
    .tst.coverageInstallErrors::();
    raw: $[10h=type files; enlist files;
           -11h=type files; enlist string files;
           11h=type files; string each files;
           0h=type files; {$[10h=type x;x;string x]} each files;
           ()];
    fs: `$distinct .tst.resolvePath each raw;
    .tst.resetCoverageMeasurements[];
    .tst.selectCoverageProbes[];
    .tst.coverageEnabled:: 1b;

    / Resolve references to lambdas in other declared modules even when none
    / of the modules has been loaded. Their bodies are used to identify a live
    / projected base without running any code from the declared source.
    .tst.coverageSources:fs!.tst.static.sourceFile each fs;
    .tst.coverageIndexBodies[];
    .tst.seedCoverageFile each fs;

    / Wrap what is already loaded so coverage has a chance to observe calls
    .tst.instrumentLoadedFiles[];

    if[.tst.coverageInstallFailed;
        installErrors:.tst.coverageInstallErrors;
        rollback:@[
            {[fn]fn[];(0b;"")};
            .tst.stopCoverage;
            {[e](1b;.tst.toString e)}];
        msg:"Coverage initialization failed: ","; " sv installErrors;
        if[first rollback;msg,:"; rollback failed: ",last rollback];
        'msg];

    -1 "Coverage tracking initialized.";
 };

/ ---------------------------------------------------------------------------
/ Statement-level instrumentation.
/ .
/ Function-level wrapping cannot say WHICH lines of a called function ran, so
/ line records derived from it read as covered even for a branch that never
/ executed. Real per-line data needs a probe on each statement, which means
/ rewriting the function's source at load time -- a transformation on the user's
/ own code. It is therefore attempted per function and abandoned per function:
/ any parse failure, rank change or exception restores the original definition
/ and that function falls back to derived lines. Correctness of the code under
/ test always wins over resolution of the report.
/ ---------------------------------------------------------------------------

/ line -> hit count, per file. Separate from coverageData (function hits).
if[not `lineCoverageData in key `.tst;.tst.lineCoverageData:()!()];
/ Files whose lines are genuinely MEASURED (not derived), per function name.
if[not `stmtInstrumented in key `.tst;.tst.stmtInstrumented:()!()];
/ Lines carrying a probe, per file -- the denominator for measured coverage.
if[not `stmtProbeLines in key `.tst;.tst.stmtProbeLines:()!()];
/ Stable statement-site id -> executions. Line totals remain a separate LCOV
/ roll-up because several outer/anonymous statements may share one source line.
if[not `statementCoverageData in key `.tst;.tst.statementCoverageData:(`symbol$())!`long$()];
/ Files -> stable statement-site ids whose enclosing named-function rewrite
/ survived as one unit.
if[not `statementSiteInstrumented in key `.tst;.tst.statementSiteInstrumented:()!()];
/ Stable branch-site id -> two edge counters (`true` then `false`).
if[not `branchCoverageData in key `.tst;.tst.branchCoverageData:(`symbol$())!()];
/ Files -> stable branch-site ids whose enclosing function rewrite survived.
if[not `branchInstrumented in key `.tst;.tst.branchInstrumented:()!()];

.tst.covLFast:{[f;n]
    if[not f in key .tst.lineCoverageData;
        .tst.lineCoverageData[f]:(`long$())!`long$()];
    if[not n in key .tst.lineCoverageData f;
        .tst.lineCoverageData[f;n]:0j];
    / Amend the nested counter in place. Copying the whole per-file dictionary
    / made one statement hit scale with the number of sites in its source file.
    .tst.lineCoverageData[f;n]+:1j;
 };

.tst.covLSafe:{[f;n]
    @[{[a] .tst.covLFast[a 0; a 1]}; (f; n); .tst.covIgnoreNoUpdate]
 };

.tst.covSFast:{[siteId;f;n]
    siteKey:`$.tst.toString siteId;
    .tst.statementCoverageData[siteKey]:1+$[siteKey in key .tst.statementCoverageData;
        .tst.statementCoverageData siteKey;0j];
    .tst.covLFast[f;n];
    .[.tst.recordCoverageContextMetric;
        (`statement;f;`;siteId;-1j);{[e] ::}]
 };

.tst.covSSafe:{[siteId;f;n]
    @[{[a] .tst.covSFast[a 0; a 1; a 2]}; (siteId; f; n); .tst.covIgnoreNoUpdate]
 };

/ ---- Compact probes ----------------------------------------------------------
/ A direct probe names its site in its own text: a symbol and a line number,
/ two constants of the function it is written into. q allows 239 constants in
/ one function, so a long one cannot carry direct probes. A compact probe is
/ `.tst.cs.s64x2[17;5]`: the dispatcher's name carries the high part of the
/ site's index (2 * 64), the first argument the low part and the second the
/ function. A function with any number of sites then needs `size` small
/ integers, one number of its own and one global for each `size` sites. The
/ dispatcher looks the site up and calls the direct probe, so everything
/ behind the probe is the same. Slower by a lookup and a call, it is used
/ only for a function whose direct probes do not compile.
if[not `covCompactSites in key `.tst;.tst.covCompactSites:(`long$())!()];
if[not `covCompactNext in key `.tst;.tst.covCompactNext:0j];
if[not `covCompactPlan in key `.tst;.tst.covCompactPlan:()];
/ Fewer constants first; then fewer still, at the price of more globals.
.tst.covCompactSizes:64 16j;

.tst.covSI:{[f;i]
    if[not f in key .tst.covCompactSites; :()];
    site:.tst.covCompactSites[f] i;
    .tst.covS[site 0;site 1;site 2]
 };

/ A probed body can outlive its session (a callback kept by the application):
/ the condition is returned as it is when the site is no longer on record.
.tst.covCI:{[f;i;condition]
    if[not f in key .tst.covCompactSites; :condition];
    site:.tst.covCompactSites[f] i;
    .tst.covC[site 0;site 1;site 2;condition]
 };

/ The text of a compact probe up to its last argument: "s" for a statement
/ (complete but for the closing bracket), "b" for a condition (the condition
/ follows). Defines the dispatcher it names when it is new.
.tst.covCompactProbe:{[kind;plan;index]
    size:plan`size;
    bucket:index div size;
    name:".tst.cs.",kind,string[size],"x",string bucket;
    if[not (`$kind,string[size],"x",string bucket) in key `.tst.cs;
        (`$name) set value $[kind~"s";
            "{[c;f] .tst.covSI[f;c+",string[size*bucket],"]}";
            "{[c;f;x] .tst.covCI[f;c+",string[size*bucket],";x]}"]];
    name,"[",string[index mod size],";",string plan`fid
 };
.tst.cs.init:0;

/ Record one condition evaluation and return the value byte-for-byte. q control
/ forms accept numeric truthy/falsy atoms as well as booleans, so classification
/ uses q's own conditional semantics. Invalid conditions are trapped only for
/ accounting, then reach the original control form and raise their original
/ error; neither edge is credited for a condition that cannot select one.
.tst.covCFast:{[siteId;file;functionName;condition]
    siteKey:`$.tst.toString siteId;
    outcome:@[{[x](1b;$[x;1b;0b])};condition;{[e](0b;0b)}];
    if[first outcome;
        hits:$[siteKey in key .tst.branchCoverageData;
            .tst.branchCoverageData siteKey;0 0j];
        edge:$[last outcome;0;1];
        hits[edge]+:1;
        .tst.branchCoverageData[siteKey]:hits;
        .[.tst.recordCoverageContextMetric;
            (`branch;file;functionName;siteId;"j"$edge);{[e] ::}]];
    condition
 };

.tst.covCSafe:{[siteId;file;functionName;condition]
    @[{[a] .tst.covCFast[a 0; a 1; a 2; a 3]};
      (siteId; file; functionName; condition); .tst.covIgnoreNoUpdate];
    condition
 };

/ Select fast (single-thread) vs noupdate-safe (peach / -s N) probes once per
/ session so single-threaded statement coverage pays zero dispatch overhead.
.tst.selectCoverageProbes:{[]
    mt: 0i < system "s";
    .tst.recordExecution:: $[mt; .tst.recordExecutionSafe; .tst.recordExecutionFast];
    .tst.covL:: $[mt; .tst.covLSafe; .tst.covLFast];
    .tst.covS:: $[mt; .tst.covSSafe; .tst.covSFast];
    .tst.covC:: $[mt; .tst.covCSafe; .tst.covCFast];
    ::
 };
.tst.selectCoverageProbes[];

.tst.covOffsetLocation:{[flat;startLine;offset]
    prefix:offset#flat;
    breaks:where prefix="\n";
    line:"j"$startLine+count breaks;
    column:"j"$$[count breaks;offset-(1+last breaks);offset];
    (line;column)
 };

.tst.covTrimRange:{[flat;range]
    firstAt:"j"$range 0;
    afterAt:"j"$range 1;
    whitespace:" \t\r\n";
    while[(firstAt<afterAt) and flat[firstAt] in whitespace;firstAt+:1];
    while[(afterAt>firstAt) and flat[afterAt-1] in whitespace;afterAt-:1];
    (firstAt;afterAt)
 };

/ Return half-open argument ranges for a bracket call. Strings/comments have
/ already been space-masked, so delimiters inside them cannot participate.
.tst.covCallArgumentRanges:{[masked;openAt]
    if[(openAt<0) or openAt>=count masked;:()];
    if[not "["=masked openAt;:()];
    square:1;round:0;curly:0;
    starts:enlist 1+openAt;
    ends:`long$();
    i:1+openAt;
    while[i<count masked;
        c:masked i;
        if[(c=";") and square=1 and round=0 and curly=0;
            ends,:i;starts,:i+1];
        $[c="[";square+:1;
          c="]";[square-:1;if[square=0;ends,:i;:flip (starts;ends)]];
          c="(";round+:1;
          c=")";round-:1;
          c="{";curly+:1;
          c="}";curly-:1;
          ::];
        i+:1];
    ()
 };

.tst.covKeywordBoundary:{[masked;at;length]
    ident: .tst.qlex.identChars;
    beforeOk:(at=0) or not masked[at-1] in ident;
    afterAt:at+length;
    afterOk:(afterAt>=count masked) or not masked[afterAt] in ident;
    beforeOk and afterOk
 };

.tst.covNextCodeAt:{[masked;at]
    i:at;
    while[(i<count masked) and masked[i] in " \t\r\n";i+:1];
    i
 };

/. A mask failure means source syntax cannot be inventoried safely. Record one
/. deduplicated diagnostic, return a tagged outcome, and let callers omit the
/. unsafe rewrite while the canonical model and aggregate artifacts still form.
/. The runner later treats sourceParseComplete=false as an unconditional
/. coverage error, after LCOV/JSON/HTML evidence has been written.
.tst.recordCoverageParseFailure:{[file;functionName;phase;message]
    row:`file`function`phase`message!(
        .tst.repoRelativePath .tst.toString file;
        .tst.toString functionName;.tst.toString phase;.tst.toString message);
    duplicate:any {x~y}[row;] each .tst.coverageParseDiagnostics;
    if[not duplicate;.tst.coverageParseDiagnostics,:enlist row];
    .tst.coverageParseFailed::1b;
    ::
 };

/ The text the lambda, statement and branch scanners read: comments and what
/ is inside a string are blanked, and a string keeps its quotes. A body and a
/ statement are found at their first character; with the quotes blanked too,
/ one that starts with a string was placed after it, or not found when the
/ string was all of it, and the function lost every statement probe.
.tst.coverageMaskForParsing:{[file;functionName;phase;srcLines]
    outcome:@[
        {[lines](1b;.tst.static.maskKeepingQuotes lines)};
        srcLines;
        {[e](0b;.tst.toString e)}];
    if[not first outcome;
        message:"source masking failed: ",.tst.toString last outcome;
        .tst.recordCoverageParseFailure[file;functionName;phase;message];
        :`ok`lines`error!(0b;();message)];
    masked:last outcome;
    if[(not 0h=type masked) or not count[masked]=count srcLines;
        message:"source masking returned an invalid line structure";
        .tst.recordCoverageParseFailure[file;functionName;phase;message];
        :`ok`lines`error!(0b;();message)];
    `ok`lines`error!(1b;masked;"")
 };

/ Inventory the named outer lambda and every anonymous lambda nested inside it.
/ Private offsets let both statement and branch scanners attribute sites to the
/ innermost lambda without inventing LCOV function names. Anonymous identities
/ are stable under checkout relocation and remain children of the named owner.
.tst.covLambdaSpansInFunction:{[fileSym;functionName;srcLines;startLine;endLine]
    if[(startLine<1) or (endLine>count srcLines) or endLine<startLine;:()];
    seg:srcLines[(startLine-1)+til 1+endLine-startLine];
    raw:"\n" sv {(),x} each seg;
    mask:.tst.coverageMaskForParsing[
        fileSym;functionName;`lambda_inventory;seg];
    if[not mask`ok;:()];
    maskedLines:mask`lines;
    masked:"\n" sv {(),x} each maskedLines;
    if[not (count masked)=count raw;:()];
    relativePath:.tst.repoRelativePath string fileSym;
    functionText:.tst._covNameStr functionName;
    stack:();spans:();depth:0;i:0;
    while[i<count masked;
        c:masked i;
        if[c="{";
            depth+:1;
            stack,:enlist `openAt`depth!("j"$i;"j"$depth)];
        if[c="}";
            if[count stack;
                opened:last stack;
                stack:-1 _ stack;
                openAt:opened`openAt;
                lambdaDepth:("j"$opened`depth)-1;
                bodyStart:openAt+1;
                while[(bodyStart<i) and masked[bodyStart] in " \t\r\n";
                    bodyStart+:1];
                eligible:1b;fallback:"none";
                if[(bodyStart<i) and "["=masked bodyStart;
                    square:1;k:bodyStart+1;
                    while[(k<i) and square>0;
                        $[masked[k]="[";square+:1;
                          masked[k]="]";square-:1;::];
                        k+:1];
                    if[square=0;
                        bodyStart:k;
                        while[(bodyStart<i) and masked[bodyStart] in " \t\r\n";
                            bodyStart+:1]];
                    if[square<>0;
                        eligible:0b;fallback:"invalid_parameters"]];
                location:.tst.covOffsetLocation[raw;startLine;openAt];
                anonymous:lambdaDepth>0;
                lambdaId:$[anonymous;
                    "lambda_",.tst.stableHashText[
                        relativePath,"\n",functionText,"\n",
                        string[location 0],":",string[location 1]];
                    ""];
                spans,:enlist `lambdaId`function`line`column`lambdaDepth`anonymous`eligible`fallbackReason`openAt`bodyStart`closeAt!(
                    lambdaId;functionText;location 0;location 1;lambdaDepth;
                    anonymous;eligible;fallback;openAt;"j"$bodyStart;"j"$i)];
            depth-:1;
            if[depth=0;i:count masked]];
        i+:1];
    if[0=count spans;:()];
    spans:spans iasc[spans`openAt];
    spans
 };

/ Run the established statement parser over one exact lambda body and convert
/ its first-line-relative columns back to function-source coordinates.
.tst.covStatementPositionsInRange:{[masked;startLine;rangeStart;rangeEnd]
    if[rangeEnd<=rangeStart;:()];
    body:(rangeEnd-rangeStart)#rangeStart _ masked;
    if[0=count body;:()];
    location:.tst.covOffsetLocation[masked;startLine;rangeStart];
    texts:"\n" vs body;
    if[0=count texts;:()];
    lineNumbers:location[0]+til count texts;
    positions:.tst.covStatementPositions flip (lineNumbers;texts);
    if[0=count positions;:()];
    {[firstLine;firstColumn;p]
        $[p[0]=firstLine;(p 0;firstColumn+p 1);p]
    }[location 0;location 1;] each positions
 };

/ Canonical statement sites include outer and anonymous-lambda statements.
/ Each site belongs to the enclosing named function; lambdaId/lambdaDepth add
/ anonymous ownership without fabricating FN/FNDA records.
.tst.covStatementSitesInFunction:{[fileSym;functionName;srcLines;startLine;endLine]
    if[(startLine<1) or (endLine>count srcLines) or endLine<startLine;:()];
    seg:srcLines[(startLine-1)+til 1+endLine-startLine];
    raw:"\n" sv {(),x} each seg;
    mask:.tst.coverageMaskForParsing[
        fileSym;functionName;`statement_inventory;seg];
    if[not mask`ok;:()];
    maskedLines:mask`lines;
    masked:"\n" sv {(),x} each maskedLines;
    if[not (count masked)=count raw;:()];
    spans:.tst.covLambdaSpansInFunction[
        fileSym;functionName;srcLines;startLine;endLine];
    if[0=count spans;:()];
    relativePath:.tst.repoRelativePath string fileSym;
    functionText:.tst._covNameStr functionName;
    lineOffsets:0,1+where raw="\n";
    sites:();i:0;
    while[i<count spans;
        owner:spans i;
        ownerMasked:masked;
        children:spans where
            (spans[`openAt]>owner`openAt) &
            (spans[`closeAt]<owner`closeAt);
        j:0;
        while[j<count children;
            child:children j;
            childLength:max 0,(child`closeAt)-(1+child`openAt);
            childIndexes:(1+child`openAt)+til childLength;
            if[count childIndexes;
                replaceIndexes:childIndexes where ownerMasked[childIndexes]<>"\n";
                if[count replaceIndexes;
                    ownerMasked[replaceIndexes]:count[replaceIndexes]#" "]];
            j+:1];
        positions:$[1b~owner`eligible;
            .tst.covStatementPositionsInRange[
                ownerMasked;startLine;owner`bodyStart;owner`closeAt];()];
        j:0;
        while[j<count positions;
            position:positions j;
            rewriteAt:lineOffsets[("j"$position 0)-startLine]+position 1;
            siteId:"statement_",.tst.stableHashText[
                relativePath,"\n",functionText,"\n",
                string[position 0],":",string[position 1],"\n",
                .tst.toString owner`lambdaId];
            sites,:enlist `siteId`function`line`column`lambdaId`lambdaDepth`anonymous`eligible`fallbackReason`rewriteAt!(
                siteId;functionText;"j"$position 0;"j"$position 1;
                owner`lambdaId;"j"$owner`lambdaDepth;owner`anonymous;
                owner`eligible;owner`fallbackReason;"j"$rewriteAt);
            j+:1];
        i+:1];
    if[0=count sites;:()];
    sites iasc[sites`rewriteAt]
 };

/ Canonical branch inventory for one named outer lambda. Sites inside anonymous
/ lambdas retain the enclosing named function plus a stable lambda identity.
/ Private rewriteStart/rewriteEnd fields are removed by the public model.
.tst.covBranchSitesInFunction:{[fileSym;functionName;srcLines;startLine;endLine]
    if[(startLine<1) or (endLine>count srcLines) or endLine<startLine;:()];
    seg:srcLines[(startLine-1)+til 1+endLine-startLine];
    raw:"\n" sv {(),x} each seg;
    mask:.tst.coverageMaskForParsing[
        fileSym;functionName;`branch_inventory;seg];
    if[not mask`ok;:()];
    maskedLines:mask`lines;
    masked:"\n" sv {(),x} each maskedLines;
    if[not (count masked)=count raw;:()];
    / A comment after an argument of $[...] sits inside the next argument's
    / range. Find where a condition starts and ends in text that has comments
    / blanked and string quotes kept, so a probe is never written into one.
    commentFree:"\n" sv {(),x} each .tst.qlex.maskLines[seg;1b;0b;1b];
    if[not (count commentFree)=count raw;commentFree:raw];
    relativePath:.tst.repoRelativePath string fileSym;
    functionText:.tst._covNameStr functionName;
    lambdaSpans:.tst.covLambdaSpansInFunction[
        fileSym;functionName;srcLines;startLine;endLine];
    if[count lambdaSpans; masked:(1+first lambdaSpans`closeAt)#masked];
    sites:();
    i:0;
    while[i<count masked;
        c:masked i;
        token:"";tokenLength:0;openAt:-1;
        if[(2<=(count masked)-i) and "if"~2#i _ masked;
            if[.tst.covKeywordBoundary[masked;i;2];
                candidate:.tst.covNextCodeAt[masked;i+2];
                if[(candidate<count masked) and "["=masked candidate;
                    token:"if";tokenLength:2;openAt:candidate]]];
        if[(0=count token) and (5<=(count masked)-i) and "while"~5#i _ masked;
            if[.tst.covKeywordBoundary[masked;i;5];
                candidate:.tst.covNextCodeAt[masked;i+5];
                if[(candidate<count masked) and "["=masked candidate;
                    token:"while";tokenLength:5;openAt:candidate]]];
        if[(0=count token) and c="$";
            candidate:.tst.covNextCodeAt[masked;i+1];
            if[(candidate<count masked) and "["=masked candidate;
                token:enlist "$";tokenLength:1;openAt:candidate]];
        if[count token;
            args:.tst.covCallArgumentRanges[masked;openAt];
            argCount:count args;
            conditionIndexes:$[token~enlist "$";
                $[(argCount>=3) and 1=argCount mod 2;
                    2*til ((argCount-1) div 2);`long$()];
                $[argCount>=2;enlist 0j;`long$()]];
            ci:0;
            while[ci<count conditionIndexes;
                conditionIndex:conditionIndexes ci;
                range:.tst.covTrimRange[commentFree;args conditionIndex];
                location:.tst.covOffsetLocation[raw;startLine;range 0];
                nonempty:range[1]>range 0;
                owners:lambdaSpans where
                    ((range 0)>=lambdaSpans`bodyStart) &
                    ((range 0)<lambdaSpans`closeAt);
                owner:$[count owners;last owners;()!()];
                owned:99h=type owner;
                eligible:owned and nonempty and 1b~owner`eligible;
                fallback:$[not owned;`unowned_condition;
                    not nonempty;`empty_condition;
                    not 1b~owner`eligible;`lambda_rewrite_rejected;`none];
                lambdaId:$[owned;owner`lambdaId;""];
                lambdaDepth:$[owned;"j"$owner`lambdaDepth;0j];
                siteId:"branch_",.tst.stableHashText[
                    relativePath,"\n",functionText,"\n",token,"\n",
                    string[location 0],":",string[location 1],"\n",string ci];
                sites,:enlist `siteId`function`kind`conditionIndex`line`column`lambdaId`lambdaDepth`anonymous`eligible`fallbackReason`rewriteStart`rewriteEnd!(
                    siteId;functionText;token;"j"$ci;location 0;location 1;
                    lambdaId;lambdaDepth;lambdaDepth>0;eligible;string fallback;
                    range 0;range 1);
                ci+:1]];
        i+:1];
    sites
 };

/ Split a function body into top-level statements, returning the source line
/ each one starts on. Depth-, string- and comment-aware.
/ Statements nested in `if[...]`, `do[...]` and `while[...]` count too: those
/ forms evaluate every argument after the first, so each is a real statement and
/ q guard clauses (`if[bad; :error]`) are exactly what needs measuring.
/ `$[...]` is deliberately NOT descended into -- it is a conditional EXPRESSION
/ whose branches are values, and probing there would change what it returns.
.tst.covStatementPositions:{[bodyLines]
    if[0 = count bodyLines; :()];
    / Mask string interiors and inline comments via unified qlex (keeping `"`
    / delimiters so string-led statements still register at their opening col).
    texts: {(), x} each bodyLines[;1];
    lens: "j"$count each texts;
    startsOff: 0, -1 _ sums 1 + lens;
    joined: "\n" sv texts;
    maskedTexts: $[count joined;
        .tst.qlex.sliceLines[.tst.qlex.maskText[joined; 1b; 0b]; startsOff; lens];
        texts];
    depth: 0;
    atStart: 1b;
    stmtDepths: enlist 0;    / bracket depths that hold a statement LIST
    word: "";                / identifier immediately before the next "["
    wordChars: .tst.qlex.identChars, "`";
    starts: ();
    i: 0;
    while[i < count bodyLines;
        lineNo: bodyLines[i;0];
        txt: maskedTexts i;
        word: "";
        j: 0;
        while[j < count txt;
            c: txt j;
            $[c in "{([";
                [ if[atStart and depth in stmtDepths; starts,: enlist (lineNo; j); atStart: 0b];
                  depth+: 1;
                  / `if`/`do`/`while` open a statement list; anything else does not.
                  if[(c = "[") and word in ("if"; "do"; "while");
                      stmtDepths,: depth];
                  word: "" ];
              c in "})]";
                [ stmtDepths: stmtDepths except depth;
                  depth-: 1; if[depth < 0; depth: 0];
                  word: "" ];
              (c = ";") and depth in stmtDepths;
                [ atStart: 1b; word: "" ];
              c in " \t";
                word: "";
                [ if[atStart and depth in stmtDepths; starts,: enlist (lineNo; j); atStart: 0b];
                  word: $[c in wordChars; word, c; ""] ]];
            j+: 1];
        i+: 1];
    distinct starts
 };

/ Backwards-compatible view: just the lines that begin a statement.
.tst.covStatementLines:{[bodyLines] distinct .tst.covStatementPositions[bodyLines][;0] };

/ Offset just past a lambda's opening `{` and optional `[params]`, i.e. where
/ the body begins on the definition's first line. Null when not a lambda open.
.tst.covBodyStart:{[txt]
    t: (), txt;
    b: t ? "{";
    if[b >= count t; :0N];
    k: b + 1;
    while[(k < count t) and t[k] in " \t"; k+: 1];
    if[(k < count t) and t[k] = "[";
        depth: 0;
        while[k < count t;
            $[t[k] = "["; depth+: 1; t[k] = "]"; depth-: 1; ::];
            k+: 1;
            if[depth = 0; :k]];
        :0N];
    b + 1
 };

/ Whether a lambda's text has nothing after its parameter list: comments are
/ blanked, and a string keeps its quotes so that `{"text"}` is not empty.
.tst.covBodyIsEmpty:{[text]
    if[not 10h=type text; :0b];
    masked:"\n" sv .tst.static.maskKeepingQuotes "\n" vs text;
    if[(2>count masked) or not ("{"=first masked) and "}"=last masked; :0b];
    start:.tst.covBodyStart masked;
    if[null start; :0b];
    0=count (start _ -1 _ masked) except " \t\r\n;"
 };

/ Byte offset and length of the outer lambda, excluding any expression its
/ closing line executes afterward. Masked text has the same byte offsets.
.tst.covLambdaBounds:{[lines]
    masked:"\n" sv .tst.static.maskLines lines;
    at:masked?"{";
    if[at=count masked; :`long$()];
    tail:at _ masked;
    end:first where 0=sums (tail="{")-tail="}";
    $[null end;`long$();(at;1+end)]
 };

/ Rewrite one function definition, inserting a probe at the start of every line
/ that begins a statement. Returns (newSourceText; probedLineNumbers), or `::`
/ when the shape is not one we will touch. The probed lines are returned rather
/ than recomputed later: the report must count exactly the lines that carry a
/ probe, and recomputing invites the two views drifting apart.
.tst.covRewriteFunctionForName:{[srcLines; startLine; endLine; fileSym;functionName]
    if[(startLine < 1) or endLine > count srcLines; :(::)];
    idx: (startLine - 1) + til 1 + endLine - startLine;
    seg: srcLines idx;
    / The lambda opens somewhere in the definition and its parameter list may
    / close on a later line: look in the whole definition, with comments and
    / string contents blanked. Reading the first line alone refused every
    / function written as `f:{[a;` / `b]`.
    bodyAt: .tst.covBodyStart "\n" sv .tst.static.maskLines seg;
    if[null bodyAt; :(::)];

    / Parent scans mask child bodies; every anonymous lambda is then scanned on
    / its own. Sites therefore belong once to their innermost stable owner.
    statementSites:$[1b~@[get;`.tst.coverageStatements;0b];
        .tst.covStatementSitesInFunction[
            fileSym;functionName;srcLines;startLine;endLine];()];
    eligibleStatements:$[count statementSites;
        statementSites where statementSites`eligible;()];
    statementIds:$[count eligibleStatements;eligibleStatements`siteId;()];
    stmtLines:$[count eligibleStatements;
        distinct "j"$eligibleStatements`line;`long$()];
    branchSites:$[1b~@[get;`.tst.coverageBranches;0b];
        .tst.covBranchSitesInFunction[
            fileSym;functionName;srcLines;startLine;endLine];()];
    eligibleSites:branchSites where {1b~x`eligible} each branchSites;
    branchIds:$[count eligibleSites;eligibleSites`siteId;()];
    if[(0=count eligibleStatements) and 0=count eligibleSites;:(::)];

    / Site and edge identities are context-independent. Precompute them before
    / installing probes so repeated execution never normalizes a path or hashes
    / a stable ID. Legacy direct calls still populate the same caches lazily.
    if[1b~@[get;`.tst.coverageContexts;0b];
        {[fs;site].tst.ensureCoverageStatementMetric[site`siteId;fs]}[
            fileSym;] each eligibleStatements;
        {[fs;fn;site].tst.ensureCoverageBranchMetrics[
            site`siteId;fs;fn]}[fileSym;functionName;] each eligibleSites];

    / The file symbol is written as `$"..." -- a path contains slashes and a bare
    / backtick literal would not parse. Escape so any path survives embedding.
    pathTxt: string fileSym;
    pathTxt: ssr[ssr[pathTxt; "\\"; "\\\\"]; "\""; "\\\""];
    functionTxt:.tst.toString functionName;
    functionTxt:ssr[ssr[functionTxt;"\\";"\\\\"];"\"";"\\\""];
    guard:.tst.covEpochGuard[];
    / Compact probes, for a function whose direct ones do not fit: see
    / covCompactProbe. Statements take the first indexes, conditions the rest.
    compact:@[get;`.tst.covCompactPlan;{()}];
    isCompact:99h=type compact;
    if[isCompact;
        .tst.covCompactSites[compact`fid]:
            ({[fs;site](site`siteId;fs;site`line)}[fileSym] each eligibleStatements),
            {[fs;fn;site](site`siteId;fs;fn)}[fileSym;functionName] each eligibleSites];
    probeFor:{[p;guard;compact;isCompact;index;site]
        probe:$[isCompact;.tst.covCompactProbe["s";compact;index],"]";
            ".tst.covS[`",(.tst.toString site`siteId),";`$\"",p,
            "\";",string[site`line],"]"];
        $[site`anonymous;"if[",guard,";",probe,"];";probe,";"]
    }[pathTxt;guard;compact;isCompact;;];
    bounds:.tst.covLambdaBounds seg;
    if[0=count bounds; :(::)];
    flat:sum[bounds]#"\n" sv {(),x} each seg;
    lineOffsets:0,1+where flat="\n";
    insertAt:`long$();
    insertText:();
    if[count eligibleStatements;
        insertAt,:"j"$eligibleStatements`rewriteAt;
        insertText,:{[probe;sites;index]probe[index;sites index]}[
            probeFor;eligibleStatements;] each til count eligibleStatements];
    if[count eligibleSites;
        insertAt,:"j"${x`rewriteStart} each eligibleSites;
        insertText,:{[p;fn;guard;compact;isCompact;base;sites;k]
            site:sites k;
            probe:$[isCompact;.tst.covCompactProbe["b";compact;base+k],";";
                ".tst.covC[`",(.tst.toString site`siteId),";`$\"",p,
                "\";`$\"",fn,"\";"];
            $[site`anonymous;"($[",guard,";",probe,"];(::)])[";
                probe]}[pathTxt;functionTxt;guard;compact;isCompact;count eligibleStatements;eligibleSites;] each til count eligibleSites;
        insertAt,:"j"${x`rewriteEnd} each eligibleSites;
        / A one-character q literal is a char atom. Double-enlist it so each
        / site contributes one independent one-character STRING; otherwise
        / `n#enlist "]"` becomes the single string "]]..." and all closers
        / land at one offset.
        insertText,:count[eligibleSites]#enlist enlist "]"];
    order:idesc insertAt;
    newFlat:flat;
    i:0;
    while[i<count order;
        at:insertAt order i;
        insertion:insertText order i;
        newFlat:(at#newFlat),insertion,at _ newFlat;
        i+:1];
    (newFlat;stmtLines;branchIds;statementIds)
 };

/ Backward-compatible low-level statement-rewriter view used by existing
/ extension tests. Production instrumentation supplies the actual function
/ identity through covRewriteFunctionForName.
.tst.covRewriteFunction:{[srcLines;startLine;endLine;fileSym]
    statementMode:1b~@[get;`.tst.coverageStatements;0b];
    branchMode:1b~@[get;`.tst.coverageBranches;0b];
    / This exported low-level helper predates the runtime feature flags and its
    / contract is specifically "show the statement rewrite". Keep it pure and
    / deterministic even when a surrounding run enabled branch coverage.
    .tst.coverageStatements:1b;
    .tst.coverageBranches:0b;
    rw:@[{[a].tst.covRewriteFunctionForName[a 0;a 1;a 2;a 3;`anonymous]};
        (srcLines;startLine;endLine;fileSym);{[e](::)}];
    .tst.coverageStatements:statementMode;
    .tst.coverageBranches:branchMode;
    $[(::)~rw;(::);(rw 0;rw 1)]
 };

/ Recursively capture the binding surface of a named lambda and every lambda
/ constant compiled inside it. Probe helpers and q's compiler namespace marker
/ are normalized away at each level; user globals inside an anonymous lambda
/ are not. This makes the atomic rollback check cover nested bindings too.
.tst.covNestedBindingShapesAt:{[item;depth]
    itemType:type item;
    if[100h=itemType;:enlist .tst.covBindingShapeAt[item;depth]];
    if[0h=itemType;
        shapes:();
        i:0;
        while[i<count item;
            shapes,:.tst.covNestedBindingShapesAt[item i;depth];
            i+:1];
        :shapes];
    ()
 };

.tst.covBindingShapeAt:{[fn;depth]
    if[depth>64;:(`depth_limit;())];
    v:value fn;
    header:1 3 sublist v;
    globals:header 2;
    globals:globals except `.tst.covL`.tst.covS`.tst.covC;
    globals:globals where not (string globals) like ".tst.cs.*";
    if[count globals;globals:1 _ globals];
    header[2]:globals;
    nested:();
    i:4;
    while[i<count v;
        nested,:.tst.covNestedBindingShapesAt[v i;depth+1];
        i+:1];
    (header;nested)
 };

.tst.covBindingShape:{[fn].tst.covBindingShapeAt[fn;0]};

/ The low-level public helper installs its result by name. The coverage
/ lifecycle uses the preparer directly to keep the untouched original.
.tst.covInstrumentStatements:{[name;file;lines;start;end]
    plan:.tst.covPrepareStatements[name;file;lines;start;end];
    if[plan~(::);:0b];
    if[not (.tst.coverageAssign[name;plan`body])`ok;:0b];
    .tst.covPublishProbes[file;plan];
    1b
 };

.tst.covPrepareStatements:{[name;fileSym;srcLines;startLine;endLine]
    orig:.tst.safeValue name;
    if[not 100h=type orig; :.tst.covRefuse "the name holds a value that is not a function"];
    if[.tst.covNeedsOriginalFrame orig; :.tst.covRefuse "it hands out its own frame through .z.s"];
    / q exposes a lambda's structure: [1] parameters, [2] locals, [3] the globals
    / it references. Comparing those before and after is a far stronger check
    / than "it still parses" -- a probe inserted somewhere that changes how a
    / name binds shows up as a different local or global set.
    origShape:.tst.covBindingShape orig;

    rw: @[.tst.covRewriteFunctionForName[
        srcLines;startLine;endLine;fileSym;];name;{[e](::)}];
    if[(::) ~ rw; :.tst.covRefuse "its statements could not be located in the source"];
    if[not 4 = count rw; :.tst.covRefuse "its statements could not be located in the source"];
    newSrc: rw 0;
    if[not 10h = type newSrc; :.tst.covRefuse "its statements could not be located in the source"];

    / Compile only the lambda expression, in the original binding context.
    / The source assignment and any following top-level expressions never run.
    evalNs:.tst.covFunctionContext orig;
    bounds:.tst.covLambdaBounds "\n" vs newSrc;
    if[0=count bounds; :.tst.covRefuse "the body with probes is not one lambda"];
    now:.tst.covCompileIn[evalNs;bounds sublist newSrc];
    / q allows 239 constants in one function, and a direct probe adds up to two
    / of its own, so a function of about a hundred statements did not compile
    / with its probes and kept its entry probe only. Compact probes share
    / their constants; try them before giving up.
    sizes:$["limit"~.tst.covLastCompileError;.tst.covCompactSizes;`long$()];
    attempt:0;
    while[(not 100h=type now) and attempt<count sizes;
        fid:.tst.covCompactNext;
        .tst.covCompactNext+:1;
        .tst.covCompactPlan:`fid`size!(fid;sizes attempt);
        again:@[.tst.covRewriteFunctionForName[srcLines;startLine;endLine;fileSym;];name;{[e](::)}];
        .tst.covCompactPlan:();
        if[4=count again;
            if[10h=type again 0;
                span:.tst.covLambdaBounds "\n" vs again 0;
                if[count span;
                    now:.tst.covCompileIn[evalNs;span sublist again 0];
                    if[100h=type now; rw:again; newSrc:again 0]]]];
        if[not 100h=type now; .tst.covCompactSites _: fid];
        attempt+:1];
    if[not 100h=type now; :.tst.covRefuse .tst.covCompileRefusal[]];
    if[not origShape~.tst.covBindingShape now;
        :.tst.covRefuse "the body with probes binds its names differently"];
    if[not evalNs~.tst.covFunctionContext now;
        :.tst.covRefuse "the body with probes compiled in another namespace"];
    if[(last value now)~last value orig; :.tst.covRefuse "it has no statement that can carry a probe"];

    `body`lines`branches`statements!(now;rw 1;rw 2;rw 3)
 };

/ Only committed rewrites contribute measurable lines and sites to reports.
.tst.covPublishProbes:{[fileSym;plan]
    if[1b~@[get;`.tst.coverageStatements;0b];
        pl:$[fileSym in key .tst.stmtProbeLines;
            .tst.stmtProbeLines fileSym;`long$()];
        .tst.stmtProbeLines[fileSym]:asc distinct pl,"j"$plan`lines;
        si:$[fileSym in key .tst.statementSiteInstrumented;
            .tst.statementSiteInstrumented fileSym;()];
        .tst.statementSiteInstrumented[fileSym]:distinct si,plan`statements];
    if[1b~@[get;`.tst.coverageBranches;0b];
        bi:$[fileSym in key .tst.branchInstrumented;
            .tst.branchInstrumented fileSym;()];
        .tst.branchInstrumented[fileSym]:distinct bi,plan`branches];
    ::
 };

/ Aggregate the standard LCOV summary records emitted below. Keeping the gate
/ based on the artifact itself guarantees that the percentage printed to users
/ is exactly what downstream coverage services will calculate.
.tst.lcovTotal:{[lines;prefix]
    matches: lines where lines like prefix,"*";
    if[0 = count matches; :0j];
    sum "J"$ {[n;line] n _ line}[count prefix;] each matches
 };

.tst.coverageSummaryFromLines:{[lines]
    linesFound: .tst.lcovTotal[lines;"LF:"];
    linesHit: .tst.lcovTotal[lines;"LH:"];
    functionsFound: .tst.lcovTotal[lines;"FNF:"];
    functionsHit: .tst.lcovTotal[lines;"FNH:"];
    branchesFound: .tst.lcovTotal[lines;"BRF:"];
    branchesHit: .tst.lcovTotal[lines;"BRH:"];
    linePercent: $[0 = linesFound; 0f; 100f * linesHit % linesFound];
    functionPercent: $[0 = functionsFound; 0f; 100f * functionsHit % functionsFound];
    branchPercent: $[0 = branchesFound; 0f; 100f * branchesHit % branchesFound];
    `linesFound`linesHit`linePercent`functionsFound`functionsHit`functionPercent`branchesFound`branchesHit`branchPercent!(
        linesFound;linesHit;linePercent;functionsFound;functionsHit;functionPercent;
        branchesFound;branchesHit;branchPercent)
 };

/ ---------------------------------------------------------------------------
/ Canonical coverage model and renderers.
/ Every artifact below consumes this one immutable snapshot. This prevents an
/ LCOV denominator, JSON total, HTML table, or state dump from independently
/ rediscovering the source and silently disagreeing with another artifact.
/ ---------------------------------------------------------------------------

.tst.coverageStatementModel:{[hitMap;lineNo]
    hits:$[lineNo in key hitMap;"j"$hitMap lineNo;0j];
    `line`hits`covered!("j"$lineNo;hits;hits>0)
 };

.tst.coverageStatementSiteModel:{[fileSym;site]
    siteId:site`siteId;
    siteKey:`$.tst.toString siteId;
    eligible:1b~site`eligible;
    instrumentedIds:$[fileSym in key .tst.statementSiteInstrumented;
        .tst.statementSiteInstrumented fileSym;()];
    instrumented:eligible and any siteId~/:instrumentedIds;
    hits:$[siteKey in key .tst.statementCoverageData;
        "j"$.tst.statementCoverageData siteKey;0j];
    mode:1b~@[get;`.tst.coverageStatements;0b];
    fallback:$[not mode;"statement_mode_disabled";
        not eligible;site`fallbackReason;
        not (fileSym in .tst.coverageLoadedFiles);"source_not_loaded";
        instrumented;"none";
        "rewrite_rejected"];
    `siteId`function`line`column`lambdaId`lambdaDepth`anonymous`eligible`instrumented`fallbackReason`hits`covered!(
        siteId;site`function;"j"$site`line;"j"$site`column;site`lambdaId;
        "j"$site`lambdaDepth;site`anonymous;eligible;instrumented;fallback;
        hits;hits>0)
 };

.tst.coverageBranchSiteModel:{[fileSym;block;site]
    siteId:site`siteId;
    siteKey:`$.tst.toString siteId;
    eligible:1b~site`eligible;
    instrumentedIds:$[fileSym in key .tst.branchInstrumented;
        .tst.branchInstrumented fileSym;()];
    / Site ids are char vectors. Plain `in` would test every character and
    / return a boolean vector; compare each complete id for one scalar verdict.
    instrumented:eligible and any siteId~/:instrumentedIds;
    hits:$[siteKey in key .tst.branchCoverageData;
        "j"$.tst.branchCoverageData siteKey;0 0j];
    if[2>count hits;hits:2#hits,0 0j];
    hits:2#hits;
    labels:("true";"false");
    edges:{[id;allLabels;allHits;index]
        label:allLabels index;
        hit:allHits index;
        `edgeId`index`label`hits`covered!(
            "edge_",.tst.stableHashText[id,"\n",label];"j"$index;label;
            "j"$hit;hit>0)
      }[siteId;labels;hits;] each 0 1j;
    mode:1b~@[get;`.tst.coverageBranches;0b];
    fallback:$[not mode;"branch_mode_disabled";
        not eligible;site`fallbackReason;
        not (fileSym in .tst.coverageLoadedFiles);"source_not_loaded";
        instrumented;"none";
        "rewrite_rejected"];
    `siteId`function`kind`conditionIndex`line`column`lambdaId`lambdaDepth`anonymous`block`eligible`instrumented`fallbackReason`edgesFound`edgesHit`edges!(
        siteId;site`function;site`kind;"j"$site`conditionIndex;
        "j"$site`line;"j"$site`column;site`lambdaId;"j"$site`lambdaDepth;
        site`anonymous;"j"$block;eligible;instrumented;
        fallback;2j;"j"$sum {x`covered} each edges;edges)
 };

.tst.coverageFunctionModel:{[fileSym;fData;statementSiteRows;branchRows;row]
    nm:row`name;
    hits:$[nm in key fData;"j"$fData nm;0j];
    measuredNames:$[fileSym in key .tst.stmtInstrumented;
        .tst.stmtInstrumented fileSym;`symbol$()];
    measured:nm in measuredNames;
    span:row `line`endLine;
    probes:$[fileSym in key .tst.stmtProbeLines;
        .tst.stmtProbeLines fileSym;`long$()];
    inSpan:$[measured and span[1]>=span[0];
        probes where probes within (span 0;span 1);`long$()];
    hitMap:$[fileSym in key .tst.lineCoverageData;
        .tst.lineCoverageData fileSym;(`long$())!`long$()];
    statements:.tst.coverageStatementModel[hitMap;] each inSpan;
    statementHits:sum 0,{x`covered} each statements;
    reason:.tst.coverageFallbackReason[fileSym;nm];
    fnName:.tst._covNameStr nm;
    fnStatementSites:$[count statementSiteRows;
        statementSiteRows where fnName~/:statementSiteRows`function;()];
    fnBranches:$[count branchRows;
        branchRows where fnName~/:branchRows`function;()];
    eligibleBranches:$[count fnBranches;
        fnBranches where fnBranches`eligible;()];
    `name`line`hits`covered`functionEligible`functionInstrumented`statementEligible`statementInstrumented`fallbackReason`statementFound`statementHit`statements`statementSitesFound`statementSitesHit`statementSitesInstrumented`statementSites`branchSitesEligible`branchSitesInstrumented`branchFound`branchHit`branches!(
        fnName;"j"$row`line;hits;hits>0;1b;
        nm in .tst.coverageFunctionsForFile fileSym;not .tst.coverageIsEntryOnly[fileSym;nm];measured;string reason;
        count statements;statementHits;statements;
        count fnStatementSites;sum 0,$[count fnStatementSites;
            fnStatementSites`covered;`boolean$()];
        sum 0,$[count fnStatementSites;
            fnStatementSites`instrumented;`boolean$()];fnStatementSites;
        count eligibleBranches;sum 0,$[count eligibleBranches;
            eligibleBranches`instrumented;`boolean$()];
        sum 0,$[count eligibleBranches;eligibleBranches`edgesFound;`long$()];
        sum 0,$[count eligibleBranches;eligibleBranches`edgesHit;`long$()];fnBranches)
 };

.tst.coverageFileModel:{[fileSym]
    path:string fileSym;
    if[path like ":*";path:1 _ path];
    source:.tst.coverageSource[fileSym;0b];
    srcLines:source`lines;
    staticFns:.tst.static.coverageRows[source;key .tst.coverageSourceBodies];
    fData:.tst.coverageData fileSym;
    rawStatementSites:();rawBranches:();
    i:0;
    while[i<count staticFns;
        row:staticFns i;
        if[0=count row`expression;
            lines:.tst.coverageDefinitionLines[srcLines;row];
            rawStatementSites,:.tst.covStatementSitesInFunction[
                fileSym;row`name;lines;row`line;row`endLine];
            rawBranches,:.tst.covBranchSitesInFunction[
                fileSym;row`name;lines;row`line;row`endLine]];
        i+:1];
    statementSiteRows:();
    i:0;
    while[i<count rawStatementSites;
        statementSiteRows,:enlist .tst.coverageStatementSiteModel[
            fileSym;rawStatementSites i];
        i+:1];
    branchRows:();
    i:0;
    while[i<count rawBranches;
        branchRows,:enlist .tst.coverageBranchSiteModel[fileSym;i;rawBranches i];
        i+:1];
    fnRows:.tst.coverageFunctionModel[
        fileSym;fData;statementSiteRows;branchRows;] each staticFns;
    / More than one named function can contribute probes to one source line.
    lineRows:distinct raze {x`statements} each fnRows;
    functionHit:sum 0,{x`covered} each fnRows;
    lineHit:sum 0,{x`covered} each lineRows;
    measuredFns:sum 0,{x`statementInstrumented} each fnRows;
    eligibleStatementSites:$[count statementSiteRows;
        statementSiteRows where statementSiteRows`eligible;()];
    eligibleBranches:$[count branchRows;
        branchRows where branchRows`eligible;()];
    `path`reportPath`loaded`functionFound`functionHit`statementFunctionsInstrumented`lineFound`lineHit`statementSitesEligible`statementSitesInstrumented`statementSitesHit`branchSitesEligible`branchSitesInstrumented`branchFound`branchHit`functions`lines`statementSites`branches`sourceLines!(
        path;.tst.repoRelativePath path;fileSym in .tst.coverageLoadedFiles;count fnRows;functionHit;
        measuredFns;count lineRows;lineHit;count eligibleStatementSites;
        sum 0,$[count eligibleStatementSites;
            eligibleStatementSites`instrumented;`boolean$()];
        sum 0,$[count eligibleStatementSites;
            eligibleStatementSites`covered;`boolean$()];count eligibleBranches;
        sum 0,$[count eligibleBranches;eligibleBranches`instrumented;`boolean$()];
        sum 0,$[count eligibleBranches;eligibleBranches`edgesFound;`long$()];
        sum 0,$[count eligibleBranches;eligibleBranches`edgesHit;`long$()];
        fnRows;lineRows;statementSiteRows;branchRows;srcLines)
 };

.tst.coverageContextMetricRowsFrom:{[entryIds;metricMetadata;metricHits]
    rows:();
    i:0;
    while[i<count entryIds;
        entryId:entryIds i;
        metadata:metricMetadata entryId;
        rows,:enlist metadata,enlist[`hits]!enlist
            "j"$metricHits entryId;
        i+:1];
    if[count rows;
        order:iasc {.tst.toString x`metricId} each rows;
        rows:rows order];
    rows
 };

.tst.coverageContextRowsFrom:{[registry;metricMetadata;metricHits]
    rows:();
    ids:key registry;
    if[count ids;ids:ids iasc string each ids];
    / Index the flat entry map once. The prior implementation scanned every
    / metric once for every context, making report cost O(contexts*entries).
    entriesByContext:()!();
    entryIds:key metricMetadata;
    i:0;
    while[i<count entryIds;
        entryId:entryIds i;
        metadata:metricMetadata entryId;
        contextText:.tst.toString metadata`contextId;
        contextKey:`$contextText;
        contextEntries:$[contextKey in key entriesByContext;
            entriesByContext contextKey;`symbol$()];
        entriesByContext[contextKey]:contextEntries,entryId;
        i+:1];
    i:0;
    while[i<count ids;
        metadata:registry ids i;
        contextText:.tst.toString metadata`contextId;
        contextKey:`$contextText;
        contextEntries:$[contextKey in key entriesByContext;
            entriesByContext contextKey;`symbol$()];
        metrics:.tst.coverageContextMetricRowsFrom[
            contextEntries;metricMetadata;metricHits];
        rows,:enlist metadata,enlist[`metrics]!enlist metrics;
        i+:1];
    rows
 };

.tst.coverageContextDocument:{[state]
    enabled:1b~state`enabled;
    attemptDetail:enabled and 1b~state`attemptDetail;
    registry:state`registry;
    metricMetadata:state`metricMetadata;
    metricHits:state`metricHits;
    contexts:$[enabled;.tst.coverageContextRowsFrom[
        registry;metricMetadata;metricHits];()];
    metrics:$[count contexts;raze {x`metrics} each contexts;()];
    kinds:$[count metrics;{`$.tst.toString x`kind} each metrics;`symbol$()];
    hits:$[count metrics;"j"${x`hits} each metrics;`long$()];
    unattributedHits:0j;
    if[count contexts;
        unattributed:where {"unattributed"~.tst.toString x`contextId} each contexts;
        if[count unattributed;
            unattributedHits:sum 0j,"j"${x`hits} each
                (contexts first unattributed)`metrics]];
    normalIds:(key registry) except
        .tst.coverageContextReserved;
    summary:`contextsStored`metricEntriesStored`functionHits`statementHits`branchHits`unattributedHits`overflowActivations`droppedMetricHits`truncated!(
        "j"$count normalIds;"j"$count metricHits;
        sum 0j,hits where kinds=`function;
        sum 0j,hits where kinds=`statement;
        sum 0j,hits where kinds=`branch;
        unattributedHits;"j"$state`overflowActivations;
        "j"$state`droppedMetricHits;
        (0<state`overflowActivations) or 0<state`droppedMetricHits);
    `schemaVersion`enabled`detail`contextLimit`entryLimit`summary`contexts!(
        1j;enabled;$[attemptDetail;"attempt";"test"];
        "j"$state`contextLimit;"j"$state`entryLimit;
        summary;contexts)
 };

.tst.coverageContextModel:{[]
    .tst.coverageContextDocument
        `enabled`attemptDetail`contextLimit`entryLimit`overflowActivations`droppedMetricHits`registry`metricMetadata`metricHits!(
            1b~@[get;`.tst.coverageContexts;0b];
            1b~@[get;`.tst.coverageAttemptContexts;0b];
            "j"$@[get;`.tst.coverageContextMax;10000j];
            "j"$@[get;`.tst.coverageContextEntryMax;250000j];
            "j"$.tst.coverageContextOverflowActivations;
            "j"$.tst.coverageContextDroppedHits;
            .tst.coverageContextRegistry;.tst.coverageContextMetricMeta;
            .tst.coverageContextMetricHits)
 };

.tst.coverageCollectionCount:{[items]
    $[(::)~items;0j;99h=type items;1j;"j"$count items]
 };

.tst.coverageCollectionAt:{[items;index]
    $[99h=type items;items;items index]
 };

/ Deterministically merge context documents from workers or shards. Stable IDs
/ are the join keys, duplicate metrics are summed, and limits are applied after
/ lexical sorting so input arrival order cannot decide which data survives.
.tst.mergeCoverageContexts:{[measurements]
    n:.tst.coverageCollectionCount measurements;
    if[0=n;:.tst.coverageContextDocument
        `enabled`attemptDetail`contextLimit`entryLimit`overflowActivations`droppedMetricHits`registry`metricMetadata`metricHits!(
            0b;0b;10000j;250000j;0j;0j;()!();()!();(`symbol$())!`long$())];
    firstMeasurement:.tst.coverageCollectionAt[measurements;0];
    if[not 99h=type firstMeasurement;'"coverage context merge expects dictionaries"];
    enabled:1b~firstMeasurement`enabled;
    detail:.tst.toString firstMeasurement`detail;
    contextLimit:1j|"j"$firstMeasurement`contextLimit;
    entryLimit:1j|"j"$firstMeasurement`entryLimit;
    allRegistry:()!();
    inputOverflow:0j;
    inputDropped:0j;
    i:0;
    while[i<n;
        measurement:.tst.coverageCollectionAt[measurements;i];
        if[not 99h=type measurement;
            '"coverage context merge expects dictionaries"];
        if[not enabled~1b~measurement`enabled;
            '"cannot merge enabled and disabled coverage contexts"];
        if[not detail~.tst.toString measurement`detail;
            '"cannot merge test-detail and attempt-detail coverage contexts"];
        contextLimit:min contextLimit,1j|"j"$measurement`contextLimit;
        entryLimit:min entryLimit,1j|"j"$measurement`entryLimit;
        inputSummary:$[`summary in key measurement;measurement`summary;()!()];
        if[99h=type inputSummary;
            if[`overflowActivations in key inputSummary;
                inputOverflow+:"j"$inputSummary`overflowActivations];
            if[`droppedMetricHits in key inputSummary;
                inputDropped+:"j"$inputSummary`droppedMetricHits]];
        ctxRows:$[`contexts in key measurement;measurement`contexts;()];
        j:0;
        while[j<.tst.coverageCollectionCount ctxRows;
            ctxRow:.tst.coverageCollectionAt[ctxRows;j];
            contextId:`$.tst.toString ctxRow`contextId;
            metadataKeys:(key ctxRow) except `metrics;
            metadata:metadataKeys!ctxRow metadataKeys;
            if[contextId in key allRegistry;
                if[not metadata~allRegistry contextId;
                    '"coverage context metadata conflict for ",string contextId]];
            if[not contextId in key allRegistry;
                allRegistry[contextId]:metadata];
            j+:1];
        i+:1];
    normalIds:(key allRegistry) except .tst.coverageContextReserved;
    if[count normalIds;normalIds:normalIds iasc string each normalIds];
    keepIds:(contextLimit & count normalIds)#normalIds;
    collapsedIds:normalIds except keepIds;
    reservedIds:.tst.coverageContextReserved where
        .tst.coverageContextReserved in key allRegistry;
    registry:(keepIds,reservedIds)#allRegistry;
    if[count collapsedIds;
        if[not `overflow in key registry;
            registry[`overflow]:.tst.coverageContextMeta[
                "overflow";"overflow";"";0j;"";
                "contexts beyond the configured limit";""]]];

    metricMetadata:()!();
    metricHits:(`symbol$())!`long$();
    i:0;
    while[i<n;
        measurement:.tst.coverageCollectionAt[measurements;i];
        ctxRows:$[`contexts in key measurement;measurement`contexts;()];
        j:0;
        while[j<.tst.coverageCollectionCount ctxRows;
            ctxRow:.tst.coverageCollectionAt[ctxRows;j];
            sourceId:`$.tst.toString ctxRow`contextId;
            targetId:$[sourceId in collapsedIds;`overflow;sourceId];
            metricRows:$[`metrics in key ctxRow;ctxRow`metrics;()];
            k:0;
            while[k<.tst.coverageCollectionCount metricRows;
                metricRow:.tst.coverageCollectionAt[metricRows;k];
                metricId:.tst.toString metricRow`metricId;
                entryKey:`$"merge_",.tst.stableHashText[
                    string[targetId],"\n",metricId];
                metricKeys:(key metricRow) except `hits;
                metricMetadataRow:metricKeys!metricRow metricKeys;
                metricMetadataRow[`contextId]:.tst.toString targetId;
                if[entryKey in key metricMetadata;
                    existing:metricMetadata entryKey;
                    if[not existing~metricMetadataRow;
                        '"coverage metric metadata conflict for ",metricId]];
                if[not entryKey in key metricMetadata;
                    metricMetadata[entryKey]:metricMetadataRow;
                    metricHits[entryKey]:0j];
                metricHits[entryKey]+:"j"$metricRow`hits;
                k+:1];
            j+:1];
        i+:1];
    entryKeys:key metricMetadata;
    if[count entryKeys;
        entryOrder:iasc {[allMetadata;entryId]
            row:allMetadata entryId;
            (.tst.toString row`contextId),"\n",
                .tst.toString row`metricId
          }[metricMetadata;] each entryKeys;
        entryKeys:entryKeys entryOrder];
    keptEntryKeys:(entryLimit & count entryKeys)#entryKeys;
    droppedEntryKeys:entryKeys except keptEntryKeys;
    droppedMetricHits:inputDropped+sum 0j,$[count droppedEntryKeys;
        "j"$metricHits droppedEntryKeys;`long$()];
    metricMetadata:keptEntryKeys#metricMetadata;
    metricHits:keptEntryKeys#metricHits;
    .tst.coverageContextDocument
        `enabled`attemptDetail`contextLimit`entryLimit`overflowActivations`droppedMetricHits`registry`metricMetadata`metricHits!(
            enabled;"attempt"~detail;contextLimit;entryLimit;
            inputOverflow+count collapsedIds;droppedMetricHits;
            registry;metricMetadata;metricHits)
 };

.tst.coverageModel:{[]
    fileRows:.tst.coverageFileModel each key .tst.coverageData;
    fnFound:sum 0,{x`functionFound} each fileRows;
    fnHit:sum 0,{x`functionHit} each fileRows;
    lineFound:sum 0,{x`lineFound} each fileRows;
    lineHit:sum 0,{x`lineHit} each fileRows;
    statementSitesEligible:sum 0,{x`statementSitesEligible} each fileRows;
    statementSitesInstrumented:sum 0,{x`statementSitesInstrumented} each fileRows;
    statementSitesHit:sum 0,{x`statementSitesHit} each fileRows;
    branchSitesEligible:sum 0,{x`branchSitesEligible} each fileRows;
    branchSitesInstrumented:sum 0,{x`branchSitesInstrumented} each fileRows;
    branchFound:sum 0,{x`branchFound} each fileRows;
    branchHit:sum 0,{x`branchHit} each fileRows;
    branchMode:1b~@[get;`.tst.coverageBranches;0b];
    statementMode:1b~@[get;`.tst.coverageStatements;0b];
    base:`linesFound`linesHit`linePercent`functionsFound`functionsHit`functionPercent`statementSitesFound`statementSitesHit`statementSitePercent`statementSitesInstrumented`statementSiteInstrumentationPercent`statementSiteInstrumentationComplete`branchesFound`branchesHit`branchPercent`branchMode`branchSitesEligible`branchSitesInstrumented`branchInstrumentationPercent`branchInstrumentationComplete!(
        lineFound;lineHit;$[0=lineFound;0f;100f*lineHit%lineFound];
        fnFound;fnHit;$[0=fnFound;0f;100f*fnHit%fnFound];
        statementSitesEligible;statementSitesHit;
        $[0=statementSitesEligible;0f;100f*statementSitesHit%statementSitesEligible];
        statementSitesInstrumented;
        $[0=statementSitesEligible;0f;100f*statementSitesInstrumented%statementSitesEligible];
        statementMode and 0<statementSitesEligible and
            statementSitesEligible=statementSitesInstrumented;
        branchFound;branchHit;$[0=branchFound;0f;100f*branchHit%branchFound];
        branchMode;branchSitesEligible;branchSitesInstrumented;
        $[0=branchSitesEligible;0f;100f*branchSitesInstrumented%branchSitesEligible];
        branchMode and 0<branchSitesEligible and branchSitesEligible=branchSitesInstrumented);
    instrumentation:.tst.coverageInstrumentationSummary[];
    parseSummary:`sourceParseComplete`sourceParseDiagnostics!(
        not .tst.coverageParseFailed;.tst.coverageParseDiagnostics);
    `summary`files`contextMeasurement!(
        base,instrumentation,parseSummary;fileRows;.tst.coverageContextModel[])
 };

/ Capture report metadata together with measurements so all formats describe
/ the same run, including when the caller writes them later.
.tst.coverageReportMetadata:{[model]
    runMeta:@[get;`.tst.app.runMetadata;{()!()}];
    model[`runId]:$[99h=type runMeta;.tst.toString runMeta`id;""];
    model[`frameworkVersion]:.tst.toString @[get;`.resq.VERSION;{"unknown"}];
    if[not `contextMeasurement in key model;
        model[`contextMeasurement]:.tst.coverageContextModel[]];
    model
 };

.tst.captureCoverageModel:{[]
    if[not .tst.coverageEnabled;'"Coverage not enabled"];
    model:.tst.coverageReportMetadata .tst.coverageModel[];
    .tst.lastCoverageModel:model;
    .tst.lastCoverageSummary:model`summary;
    model
 };

/ Compatibility entry points used directly by q callers. LCOV starts a fresh
/ snapshot; subsequent JSON/HTML writes share it.
.tst.coverageReportModel:{[]
    if[not .tst.coverageEnabled;'"Coverage not enabled"];
    model:.tst.lastCoverageModel;
    if[not $[99h=type model;`files in key model;0b];model:.tst.coverageModel[]];
    $[all `runId`frameworkVersion`contextMeasurement in key model;model;
        .tst.coverageReportMetadata model]
 };

.tst.generateLCOV:{[outFile] .tst.writeCoverageLCOV[.tst.captureCoverageModel[];outFile]};
.tst.generateCoverageJSON:{[outFile] .tst.writeCoverageJSON[.tst.coverageReportModel[];outFile]};
.tst.generateHTML:{[outFile] .tst.writeCoverageHTML[.tst.coverageReportModel[];outFile]};
