\d .tst

/ Versioned, repository-local execution history for --last-failed and
/ --failed-first. This is deliberately a cache, never an authority: missing or
/ malformed history falls back to the complete selected suite.
.tst.rerunStateVersion:2;

.tst.rerunShardedPath:{[configured;shardIndex;shardCount]
    if[shardCount<=1; :configured];
    suffix:".shard-",string[shardIndex],"-of-",string shardCount;
    $[configured like "*.json";
        ((count[configured]-5)#configured),suffix,".json";
        configured,suffix]
 };

.tst.rerunStatePath:{[]
    configured:.tst.rerunShardedPath[
        .tst.toString @[get;`.tst.app.stateFile;{".resq/last-run.json"}];
        @[get;`.tst.app.shardIndex;0j];@[get;`.tst.app.shardCount;1j]];
    base:.tst.toString @[get;`.tst.app.baseDir;{system "cd"}];
    $[count[configured] and "/"=first configured;
        .resq.util.normalizePath configured;
        .resq.util.normalizePath base,"/",configured]
 };

.tst.emptyRerunState:{[statusName]
    `status`diagnostic`failedTestIds`failedTests`failedFiles`runId`updatedAt!(statusName;"";();();();"";"")
 };

/ The files of a state document that failed as a whole, as (file; carried). An
/ isolated file that timed out, was killed or could not be loaded produced no
/ test results, so no test ID records that it failed.
.tst.rerunFailedFiles:{[doc]
    listed:$[`failedFiles in key doc;@[.tst.jsonObjectRows;doc`failedFiles;{[err]()}];()];
    usable:listed where {[entry]
        $[99h=type entry;$[`file in key entry;(type entry`file) in 10 -10h;0b];0b]} each listed;
    {[entry](.tst.toString entry`file;$[`carried in key entry;"j"$entry`carried;0j])} each usable
 };

/ The whole-file failures of the loaded state, as paths. A state built by a
/ caller without the field has none.
.tst.rerunStateFiles:{[state]
    $[(`ok~state`status) and `failedFiles in key state;
        {[entry].tst.toString first entry} each state`failedFiles;()]
 };

.tst.rerunSpecFile:{[spec]
    .tst.repoRelativePath $[`tstPath in key spec;.resq.util.pathToString spec`tstPath;""]
 };

/ The failed tests of a state document with the file each is in, as a list
/ of (testId; file; carried). A document from before files were recorded
/ has only IDs: the file is then "".
.tst.rerunFailedTests:{[doc;ids]
    listed:$[`failedTests in key doc;@[.tst.jsonObjectRows;doc`failedTests;{[err]()}];()];
    usable:listed where {[entry]
        $[99h=type entry;
            $[all `testId`file in key entry;
                all (type each entry`testId`file) in 10 -10h;0b];
            0b]} each listed;
    known:{[entry]
        (.tst.toString entry`testId;.tst.toString entry`file;
         $[`carried in key entry;"j"$entry`carried;0j])} each usable;
    knownIds:known[;0];
    known,{[id](id;"";0j)} each ids where not ids in knownIds
 };

.tst.validFailedIds:{[ids]
    if[0=count ids;:1b];
    (0h=type ids) and all 10h=type each ids
 };

.tst.decodeRerunState:{[lines]
    if[0=count lines;:.tst.emptyRerunState `missing];
    decoded:@[{[text](0b;.j.k text)};"\n" sv lines;{[err](1b;err)}];
    if[first decoded;
        state:.tst.emptyRerunState `invalid;
        state[`diagnostic]:"JSON parse failed: ",.tst.toString last decoded;
        :state];
    doc:last decoded;
    if[not 99h=type doc;
        state:.tst.emptyRerunState `invalid;
        state[`diagnostic]:"JSON root must be an object";
        :state];
    if[not `schemaVersion in key doc;
        state:.tst.emptyRerunState `invalid;
        state[`diagnostic]:"missing schemaVersion";
        :state];
    if[not .tst.validJsonLong[doc`schemaVersion;0j];
        state:.tst.emptyRerunState `invalid;
        state[`diagnostic]:"schemaVersion must be an integral JSON number";
        :state];
    if[not .tst.rerunStateVersion="j"$doc`schemaVersion;
        state:.tst.emptyRerunState `unsupported;
        state[`diagnostic]:"unsupported schemaVersion";
        :state];
    if[not all `failedTestIds`identityAlgorithm`identityCodec in key doc;
        state:.tst.emptyRerunState `unsupported;
        state[`diagnostic]:"identity metadata is missing; migrate or rebuild the cache";
        :state];
    if[not .tst.identityDocumentMatches doc;
        state:.tst.emptyRerunState `unsupported;
        state[`diagnostic]:"identity algorithm or codec does not match this runtime";
        :state];
    if[not .tst.validFailedIds doc`failedTestIds;
        state:.tst.emptyRerunState `invalid;
        state[`diagnostic]:"failedTestIds must be an array of strings";
        :state];
    ids:doc`failedTestIds;
    ids:distinct .tst.toString each ids;
    `status`diagnostic`failedTestIds`failedTests`failedFiles`runId`updatedAt!(
        `ok;"";ids;.tst.rerunFailedTests[doc;ids];.tst.rerunFailedFiles doc;
        $[`runId in key doc;.tst.toString doc`runId;""];
        $[`updatedAt in key doc;.tst.toString doc`updatedAt;""])
 };

.tst.readRerunStateAt:{[path]
    $[.resq.util.pathExists path;.tst.decodeRerunState read0 hsym `$path;
        .tst.emptyRerunState `missing]
 };

/ Read again under the writer lock before moving a generation. Another run
/ may already have promoted this runtime's archive since our first read.
.tst.readLockedRerunState:{[path]
    state:.tst.readRerunStateAt path;
    if[not `unsupported~state`status;:state];
    archive:.tst.archiveIdentityState path;
    if[0=count archive;'"unable to archive incompatible rerun state"];
    state[`diagnostic]:state[`diagnostic],"; archived at ",.tst.repoRelativePath archive;
    .tst.noteIdentityState .tst.repoRelativePath[path],
        " was written by another q runtime or resQ identity generation; kept as ",
        .tst.repoRelativePath archive;
    $[.tst.restoreIdentityState path;.tst.readRerunStateAt path;state]
 };

/ The action reads or changes identity archives and the live cache together.
/ Return (ok; result or diagnostic) and release the lock on every q error.
.tst.withRerunStateLock:{[path;action]
    code:.tst.acquireStateLock path;
    if[0<>code;:(0b;$[code=73;"cannot create the state-file lock";"state file locked by another run"])];
    result:@[{[fn;p](1b;fn p)}[action;];path;{[e](0b;.tst.toString e)}];
    .tst.releaseStateLock path;
    result
 };

.tst.loadRerunState:{[]
    path:.tst.rerunStatePath[];
    state:@[.tst.readRerunStateAt;path;{[e]
        state:.tst.emptyRerunState `invalid;
        state[`diagnostic]:"read failed: ",.tst.toString e;
        state}];
    if[`unsupported~state`status;
        result:.tst.withRerunStateLock[path;.tst.readLockedRerunState];
        $[first result;state:last result;state[`diagnostic]:state[`diagnostic],"; ",last result]];
    .tst.app.rerunState:state;
    .tst.app.rerunStateStatus:state`status;
    / State from another identity generation was archived and said so
    / above; a malformed file was ignored without a word.
    if[(state`status) in `invalid`unsupported;
        $[`invalid~state`status;.tst.recordStateWarning[`rerun;`selection];
            .tst.recordDiagnostic[`rerun;`warning;`selection]][
            "Ignoring malformed or unsupported rerun state; running the full selection: ",state`diagnostic;
            `path`status`diagnostic!(.tst.repoRelativePath path;state`status;state`diagnostic)]];
    state
 };

.tst.rerunExpectations:{[spec]
    if[not `expectations in key spec;:()];
    expecs:spec`expectations;
    if[98h=type expecs;:expecs];
    if[not 0h=type expecs;expecs:enlist expecs];
    expecs where not (::)~/:expecs
 };

.tst.rerunTestId:{[spec;expec]
    cid:.tst.expectationCaseId[spec;expec];
    $[count cid;cid;.tst.expectationTestId[spec;expec]]
 };

.tst.rerunFailedMask:{[spec;expecs;failedIds]
    / Every test of a file that failed as a whole is one to run again.
    files:.tst.rerunStateFiles @[get;`.tst.app.rerunState;{.tst.emptyRerunState `missing}];
    if[count files;
        if[any .tst.rerunSpecFile[spec]~/:files;:(count expecs)#1b]];
    {[ids;s;e]
        eid:.tst.rerunTestId[s;e];
        tid:.tst.expectationTestId[s;e];
        (any ids~\:eid) or any ids~\:tid
    }[failedIds;spec;] each expecs
 };

.tst.rerunSpecHasFailure:{[failedIds;spec]
    expecs:.tst.rerunExpectations spec;
    if[0=count expecs;:0b];
    any .tst.rerunFailedMask[spec;expecs;failedIds]
 };

.tst.rerunAmendSpec:{[mode;failedIds;spec]
    expecs:.tst.rerunExpectations spec;
    if[0=count expecs;:spec];
    failed:.tst.rerunFailedMask[spec;expecs;failedIds];
    spec[`expectations]:$[mode~`lastFailed;
        expecs where failed;
        (expecs where failed),expecs where not failed];
    spec
 };

.tst.rerunExpectationCount:{[specs]
    sum 0,{count .tst.rerunExpectations x} each specs
 };

.tst.applyRerunSelection:{[specs]
    mode:$[1b~@[get;`.tst.app.lastFailed;0b];`lastFailed;
           1b~@[get;`.tst.app.failedFirst;0b];`failedFirst;
           `all];
    .tst.app.rerunMode:mode;
    .tst.app.rerunApplied:0b;
    state:@[get;`.tst.app.rerunState;{.tst.emptyRerunState `missing}];
    ids:$[`ok~state`status;state`failedTestIds;()];
    failedFiles:.tst.rerunStateFiles state;
    .tst.app.priorFailedCount:count ids;
    if[(mode~`all) or 0=count specs;
        .tst.app.selectedTestCount:.tst.rerunExpectationCount specs;
        :specs];
    if[not `ok~state`status;
        .tst.recordDiagnostic[`rerun;`info;`selection;
            "No usable rerun history; running the full selection";
            `mode`status!(mode;state`status)];
        .tst.app.selectedTestCount:.tst.rerunExpectationCount specs;
        :specs];
    if[(0=count ids) and 0=count failedFiles;
        .tst.recordDiagnostic[`rerun;`info;`selection;
            "The previous run had no failed tests; running the full selection";
            enlist[`mode]!enlist mode];
        .tst.app.selectedTestCount:.tst.rerunExpectationCount specs;
        :specs];
    amended:.tst.rerunAmendSpec[mode;ids;] each specs;
    if[mode~`lastFailed;
        amended:amended where 0<count each .tst.rerunExpectations each amended];
    / None of the earlier failures is in this selection. An isolated child
    / returns its own matches; the parent handles fallback across all files.
    if[(mode~`lastFailed) and (0=count amended) and not 1b~@[get;`.tst.app.isolateChild;0b];
        .tst.noteLastFailedElsewhere (count ids)+count failedFiles;
        .tst.app.selectedTestCount:.tst.rerunExpectationCount specs;
        :specs];
    if[mode~`failedFirst;
        priority:.tst.rerunSpecHasFailure[ids;] each amended;
        amended:(amended where priority),amended where not priority];
    .tst.app.rerunApplied:1b;
    .tst.app.selectedTestCount:.tst.rerunExpectationCount amended;
    amended
 };

/ -last-failed when none of the tests that failed last time is in the
/ selection: the whole selection runs, as with no failures on record. It used
/ to run nothing, print "No tests ran" and exit 1, so `resq test tests/b.q
/ -last-failed` failed whenever the failures were in another file.
.tst.noteLastFailedElsewhere:{[known]
    .tst.app.lastFailedElsewhere:1b;
    .tst.recordDiagnostic[`rerun;`info;`selection;
        "None of the previous failures is in this selection; running the full selection";
        `mode`priorFailedCount!(`lastFailed;"j"$known)];
    if[not 1b~@[get;`.tst.app.passOnly;0b];
        -1 "resQ: -last-failed: ",$[1=known;
            "the test that failed last time is not";
            "none of the ",string[known]," tests that failed last time is"],
            " in this selection; running all of it."];
 };

/ Whether -last-failed selects anything from these files: a test that failed
/ last time is in one of them, or its file is not on record. Without usable
/ history or failures, children run their whole file anyway.
.tst.rerunFilesHaveFailure:{[files]
    state:@[get;`.tst.app.rerunState;{.tst.emptyRerunState `missing}];
    if[not `ok~state`status;:1b];
    failures:state`failedTests;
    whole:.tst.rerunStateFiles state;
    if[(0=count failures) and 0=count whole;:1b];
    known:failures[;1];
    if[any 0=count each known;:1b];
    looked:.tst.repoRelativePath each files;
    any {[looked;file] any file~/:looked}[looked] each known,whole
 };

/ Whether -last-failed runs every test of this file: it failed as a whole.
.tst.rerunWholeFile:{[file]
    whole:.tst.rerunStateFiles @[get;`.tst.app.rerunState;{.tst.emptyRerunState `missing}];
    any .tst.repoRelativePath[.tst.toString file]~/:whole
 };

/ Whether this run selects by -last-failed.
.tst.lastFailedSelects:{[]
    (1b~@[get;`.tst.app.lastFailed;0b]) and not 1b~@[get;`.tst.app.lastFailedElsewhere;0b]
 };

.tst.selectionMetadata:{[]
    state:@[get;`.tst.app.rerunState;{.tst.emptyRerunState `missing}];
    `mode`stateFile`historyStatus`priorFailedCount`applied`selectedTestCount!(
        @[get;`.tst.app.rerunMode;`all];
        .tst.repoRelativePath .tst.rerunStatePath[];
        state`status;
        count state`failedTestIds;
        1b~@[get;`.tst.app.rerunApplied;0b];
        "j"$@[get;`.tst.app.selectedTestCount;0])
 };

.tst.finalizeRerunSelectionMetadata:{[selectedCount]
    mode:$[1b~@[get;`.tst.app.lastFailed;0b];`lastFailed;
           1b~@[get;`.tst.app.failedFirst;0b];`failedFirst;
           `all];
    state:@[get;`.tst.app.rerunState;{.tst.emptyRerunState `missing}];
    .tst.app.rerunMode:mode;
    .tst.app.priorFailedCount:count state`failedTestIds;
    .tst.app.rerunApplied:(not mode~`all) and (`ok~state`status) and
        (0<(count state`failedTestIds)+count .tst.rerunStateFiles state) and
        not 1b~@[get;`.tst.app.lastFailedElsewhere;0b];
    .tst.app.selectedTestCount:"j"$selectedCount;
    ::
 };

/ How many runs a failure with no known file is carried for.
.tst.RERUN_UNPLACED_RUNS:20j;

/ Whether this run can tell that a recorded file is gone. It finished, it is
/ not one isolated child, and discovery could read every directory it was
/ pointed at: an unreadable one makes a file under it look absent.
.tst.rerunCanSeeFiles:{[]
    if[not `completed~@[get;`.tst.app.executionState;`notStarted];:0b];
    if[count .tst.toString @[get;`.tst.app.executionIncompleteReason;""];:0b];
    if[1b~@[get;`.tst.app.isolateChild;0b];:0b];
    0=count @[get;`.tst.app.discoveryUnreadable;{()}]
 };

/ The earlier failures (testId; file; complete runs carried) that stay after
/ a run that executed `executedIds`.
.tst.rerunCarriedFailures:{[previous;executedIds;complete]
    previous:previous where not previous[;0] in executedIds;
    if[0=count previous;:previous];
    / A run that selected some of the tests (-last-failed, -only, a tag) says
    / nothing about the others. A file that no longer exists is another
    / matter: no test of it is left to fail. Kept, its entry made every
    / -last-failed run report a failure it could not find, until a run with
    / no selection cleared it.
    if[not complete;
        :$[.tst.rerunCanSeeFiles[];
            previous where {[entry] (0=count entry 1) or .tst.stateFileExists entry 1} each previous;
            previous]];
    looked:.tst.runScopeFiles[];
    keep:{[looked;entry]
        file:entry 1;
        / no file on record: carried for a limited number of runs
        if[0=count file;:.tst.RERUN_UNPLACED_RUNS>entry 2];
        / This complete run saw its file without finding that test.
        if[any file~/:looked;:0b];
        .tst.stateFileExists file
    }[looked] each previous;
    {[entry](entry 0;entry 1;1+entry 2)} each previous where keep
 };

/ The file a failed row is about when it is not about a test: isolation
/ writes one row, described by the file's path, for a file that timed out,
/ was killed, exited without a report or could not be loaded. "" otherwise.
.tst.rerunRowFile:{[discovered;row]
    if[count .tst.toString $[`file in key row;row`file;""];:""];
    described:.tst.toString row`description;
    $[any described~/:discovered;.tst.repoRelativePath described;""]
 };

/ The whole-file failures that stay after this run: its own, and each earlier
/ one that this run gave no verdict on. A file is cleared by a run that had it
/ in scope, ran it without a filter and did not see it fail again.
.tst.rerunCarriedFiles:{[previous;current;complete]
    earlier:previous where not previous[;0] in current;
    if[0=count earlier;:earlier];
    looked:.tst.runScopeFiles[];
    filtered:any 0<count each (@[get;`.tst.app.runSpecs;{()}];@[get;`.tst.app.excludeSpecs;{()}];
        @[get;`.tst.app.tagFilter;{()}];@[get;`.tst.app.excludeTagFilter;{()}]);
    visible:complete or .tst.rerunCanSeeFiles[];
    keep:{[looked;filtered;visible;entry]
        file:entry 0;
        if[(any file~/:looked) and not filtered;:0b];
        $[visible;.tst.stateFileExists file;1b]
    }[looked;filtered;visible] each earlier;
    {[entry](entry 0;1+entry 1)} each earlier where keep
 };

.tst.mergeRerunState:{[eligible;complete;path]
    previous:.tst.readLockedRerunState path;
    statuses:.tst.normalizeResultStatus each {x`status} each eligible;
    failedRows:eligible where statuses in `fail`error;
    discovered:.tst.toString each @[get;`.tst.app.discoveredFiles;{()}];
    rowFiles:.tst.rerunRowFile[discovered] each failedRows;
    failedFiles:distinct rowFiles where 0<count each rowFiles;
    / Such a row's ID belongs to no test, so it could never select anything.
    failedRows:failedRows where 0=count each rowFiles;
    failed:{[row](.tst.flakeExecutionId row;.tst.stateRowFile row;0j)} each failedRows;
    failed:failed (failed[;0])?distinct failed[;0];
    / A test that failed before and was not run this time is still on the
    / list: this run says nothing about it. It used to be dropped, so one
    / run of another file, or a watch-mode rerun, made -last-failed forget a
    / test that still fails. It goes when a complete run of its file no
    / longer has it, or when its file is gone.
    carried:.tst.rerunCarriedFailures[
        $[`ok~previous`status;previous`failedTests;()];
        distinct .tst.flakeExecutionId each eligible;complete];
    failed:failed,carried;
    ids:failed[;0];
    files:({[file](file;0j)} each failedFiles),.tst.rerunCarriedFiles[
        $[(`ok~previous`status) and `failedFiles in key previous;previous`failedFiles;()];
        failedFiles;complete];
    runMeta:@[get;`.tst.app.runMetadata;{()!()}];
    doc:`schemaVersion`identityAlgorithm`identityCodec`framework`runId`updatedAt`testCount`failedCount`failedTestIds`failedTests`failedFiles!(
        .tst.rerunStateVersion;.tst.IDENTITY_ALGORITHM;.tst.identityCodecMetadata[];"resQ";
        $[`id in key runMeta;runMeta`id;""];
        .tst.isoTimestamp .z.p;
        count eligible;count ids;ids;
        {[entry]`testId`file`carried!entry} each failed;
        {[entry]`file`carried!entry} each files);
    .tst.atomicWriteJson[path;doc;`rerun]
 };

.tst.persistRerunState:{[]
    if[1b~@[get;`.tst.app.isolateChild;0b];:1b];
    if[1b~@[get;`.tst.app.describeOnly;0b];:1b];
    rows:.tst.resultRows .resq.state.results;
    eligible:rows where .tst.flakeEligibleRow each rows;
    / Collection/framework-only runs must leave both the prior state and a
    / previously absent state directory alone.
    if[0=count eligible;:1b];
    path:.tst.rerunStatePath[];
    merge:.tst.mergeRerunState[eligible;.tst.flakeCompleteInventoryRun rows;];
    result:.tst.withRerunStateLock[path;merge];
    if[not first result;
        .tst.recordDiagnostic[`rerun;`warning;`persistence;
            "Unable to write rerun state: ",last result;enlist[`path]!enlist .tst.repoRelativePath path];
        :0b];
    last result
 };

\d .
::
