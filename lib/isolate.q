/ lib/isolate.q - Fail-safe process-per-file execution.
/ ============================================================================
/ The parent discovers files once, launches each in a preemptively bounded q
/ child, consumes a private JSON report, merges rows, reports once, and returns
/ the normal granular exit code. The caller owns process exit policy.
/ ============================================================================

\d .tst

.tst.isolate.commandPath:{[name]
    found: @[system; "command -v ", name, " 2>/dev/null"; {()}];
    $[count found; first found; ""]
 };

.tst.isolate.timeoutExe: .tst.isolate.commandPath "timeout";
.tst.isolate.requestedQ:getenv `QBIN;
.tst.isolate.qExe:$[count .tst.isolate.requestedQ;
    .tst.isolate.requestedQ;
    .tst.isolate.commandPath "q"];
.tst.isolate.mktempExe: .tst.isolate.commandPath "mktemp";
.tst.isolate.chmodExe: .tst.isolate.commandPath "chmod";
.tst.isolate.rmExe: .tst.isolate.commandPath "rm";
.tst.isolate.shExe: .tst.isolate.commandPath "sh";
.tst.isolate.childInventory:();
/ Seconds between the polite signal and the kill when a child overruns. A q
/ process stuck in a loop ignores the first, so a run that expects hangs
/ (lib/mutate.q) shortens this.
.tst.isolate.killAfter: 5;

/ All isolation diagnostics pass through one gate so qspec's -pass contract is
/ silent while the parent still returns the aggregated process status.
.tst.isolate.print:{[message]
    if[1b ~ @[get; `.tst.app.passOnly; 0b]; :()];
    -1 message
 };

/ Whether this timeout announces the signals it sends (--verbose, GNU
/ coreutils 8.29 and later). Set by probeTimeout.
.tst.isolate.timeoutVerbose: 1b;

/ Require timeout's kill-after form and prove it can preempt a busy process.
/ --verbose is used when the command has it and is not required: it used to
/ be, which ruled out coreutils before 8.29 (RHEL 7 ships 8.22) and busybox
/ with a message that named a different requirement.
.tst.isolate.probeTimeout:{[exe]
    if[(0 = count exe) or 0 = count .tst.isolate.shExe; :0b];
    help: @[system; "LC_ALL=C ",.resq.util.shellQuote[exe], " --help 2>/dev/null"; {[e] ()}];
    .tst.isolate.timeoutVerbose: any help like "*--verbose*";
    busy: .resq.util.shellQuote "while :; do :; done";
    cmd:"LC_ALL=C ",.resq.util.shellQuote[exe], " -k 1 0.05 ",
         .resq.util.shellQuote[.tst.isolate.shExe], " -c ", busy, " 2>&1; echo $?";
    out: @[system; cmd; {[e] enlist "-1"}];
    if[0 = count out; :0b];
    code: "J"$last out;
    code in 124 137
 };

/ Scratch directories are tracked as strings; only paths returned by mktemp and
/ present in this allocation list may be recursively removed.
.tst.isolate.allocated: ();

/ Shares .resq.util.tempRoot (which honours TMPDIR) and then enforces the stricter
/ requirements isolation has: the root must exist and be a real directory,
/ because child processes are about to write scratch into it.
.tst.isolate.tempRoot:{[]
    private:getenv `RESQ_ISOLATE_ROOT;
    root:$[count private;.resq.util.normalizePath private;.resq.util.tempRoot[]];
    if[(0 = count root) or not "/" = first root;
        '"TMPDIR must be an absolute directory: ", root];
    if[not .resq.util.isDir root;
        '"TMPDIR does not exist or is not a directory: ", root];
    root
 };

.tst.isolate.scratchPrefix:{[root]
    root, $["/" = last root; ""; "/"], "resq_isolate."
 };

.tst.isolate.validScratch:{[wd]
    root: .tst.isolate.tempRoot[];
    prefix: .tst.isolate.scratchPrefix root;
    suffix: (count prefix) _ wd;
    (prefix ~ (count prefix) # wd) and
        (0 < count suffix) and
        (not any "/" = suffix) and
        any wd ~/: .tst.isolate.allocated
 };

.tst.isolate.createScratch:{[]
    if[0 = count .tst.isolate.mktempExe; '"mktemp executable is required for isolation"];
    if[0 = count .tst.isolate.chmodExe; '"chmod executable is required for isolation"];
    root: .tst.isolate.tempRoot[];
    template: (.tst.isolate.scratchPrefix root), "XXXXXXXX";
    cmd: .resq.util.shellQuote[.tst.isolate.mktempExe], " -d ", .resq.util.shellQuote template;
    made: @[system; cmd; {[e] '"mktemp failed: ", e}];
    if[0 = count made; '"mktemp returned no scratch directory"];
    wd: first made;
    prefix: .tst.isolate.scratchPrefix root;
    suffix: (count prefix) _ wd;
    if[(not prefix ~ (count prefix) # wd) or (0 = count suffix) or any "/" = suffix;
        '"mktemp returned an unsafe scratch path: ", wd];
    if[not .resq.util.isDir wd; '"mktemp scratch directory does not exist: ", wd];
    .tst.isolate.allocated,: enlist wd;
    secured: @[
        {system x; 1b};
        .resq.util.shellQuote[.tst.isolate.chmodExe], " 700 -- ", .resq.util.shellQuote wd;
        {[e] 0b}];
    if[not secured;
        .tst.isolate.cleanupScratch wd;
        '"failed to restrict isolation scratch permissions: ", wd;
    ];
    wd
 };

.tst.isolate.cleanupScratch:{[wd]
    if[not .tst.isolate.validScratch wd;
        .tst.isolate.print "ERROR: refusing unsafe isolation scratch cleanup: ", wd;
        :0b];
    if[0 = count .tst.isolate.rmExe;
        .tst.isolate.print "ERROR: rm executable unavailable; cannot clean isolation scratch: ", wd;
        :0b];
    cmd: .resq.util.shellQuote[.tst.isolate.rmExe], " -rf -- ", .resq.util.shellQuote wd;
    ok: @[{system x; 1b}; cmd; {[e] 0b}];
    inspected: @[
        {[path] `ok`exists!(1b; .resq.util.pathExists path)};
        wd;
        {[e] `ok`exists!(0b; 1b)}];
    if[not inspected`ok;
        .tst.isolate.print "ERROR: unable to inspect isolation scratch after cleanup: ", wd;
        :0b];
    if[inspected`exists; ok: 0b];
    if[ok;
        .tst.isolate.allocated:
            .tst.isolate.allocated where not wd ~/: .tst.isolate.allocated];
    ok
 };

.tst.isolate.toStrList:{[v]
    $[10h = type v; enlist v;
      0h = type v; v;
      (::) ~ v; ();
      enlist .tst.toString v]
 };

/ Preserve the schema-v2 telemetry emitted by an isolated child. The parent
/ still normalizes the legacy/core columns below, but it must not collapse a
/ retry, parameter/property case, diagnostic, snapshot, or benchmark back to
/ the pre-v2 row shape while merging processes.
.tst.isolate.telemetryFromJson:{[t;base]
    fields:`startedAt`finishedAt`testId`caseId`kind`parameters`attempts`retried`flaky`attemptHistory`parameterCases`property`diagnostics`snapshots`benchmark`quarantine`failureDetails`errorDetail`skipReason;
    out:.tst.completeResultRow base;
    present:fields inter key t;
    if[count present;out[present]:t present];
    if[`startedAt in present;
        out[`startedAt]:$[-9h=type out`startedAt;(::);.tst.toString out`startedAt]];
    if[`finishedAt in present;
        out[`finishedAt]:$[-9h=type out`finishedAt;(::);.tst.toString out`finishedAt]];
    if[`kind in present;out[`kind]:`$.tst.toString out`kind];
    if[`attempts in present;out[`attempts]:"i"$out`attempts];
    if[`retried in present;out[`retried]:1b~out`retried];
    if[`flaky in present;out[`flaky]:1b~out`flaky];
    if[`skipReason in present;out[`skipReason]:.tst.toString out`skipReason];
    if[`failureDetails in present;
        fd:out`failureDetails;
        if[(type fd) in 0 98h;
            if[0<count fd;
                rows:$[98h=type fd;{[tbl;i] tbl i}[fd;] each til count fd;fd];
                out[`failureDetails]:{[item]
                    if[(99h=type item) and `ordinal in key item; item[`ordinal]:"j"$item`ordinal];
                    item} each rows]]];
    if[`errorDetail in present;
        ed:out`errorDetail;
        if[99h=type ed;
            if[`omittedRunnerFrames in key ed; ed[`omittedRunnerFrames]:"j"$ed`omittedRunnerFrames];
            if[`omittedMiddleFrames in key ed; ed[`omittedMiddleFrames]:"j"$ed`omittedMiddleFrames];
            if[`frames in key ed;
                fr:ed`frames;
                if[((type fr) in 0 98h) and 0<count fr;
                    frows:$[98h=type fr;{[tbl;i] tbl i}[fr;] each til count fr;fr];
                    ed[`frames]:{[f]
                        if[99h=type f;
                            if[`index in key f; f[`index]:$[null f`index;0Nj;"j"$f`index]];
                            if[`line in key f; f[`line]:$[null f`line;0Ni;"i"$f`line]]];
                        f} each frows]];
            out[`errorDetail]:ed]];
    out
 };

.tst.isolate.rowWithMeta:{[suite;dsc;status;message;tm;failures;asserts;rowMeta]
    flip `suite`description`status`message`time`startedAt`finishedAt`failures`assertsRun`file`line`namespace`tags`output!(
        enlist suite;
        enlist dsc;
        enlist status;
        enlist message;
        enlist tm;
        enlist $[`startedAt in key rowMeta;rowMeta`startedAt;(::)];
        enlist $[`finishedAt in key rowMeta;rowMeta`finishedAt;(::)];
        enlist failures;
        enlist `int$asserts;
        enlist $[`file in key rowMeta; rowMeta`file; ""];
        enlist $[`line in key rowMeta; "i"$rowMeta`line; 0Ni];
        enlist $[`namespace in key rowMeta; rowMeta`namespace; ""];
        enlist $[`tags in key rowMeta; rowMeta`tags; `symbol$()];
        enlist $[`output in key rowMeta; .tst.toString rowMeta`output; ""])
 };

.tst.isolate.errorRow:{[suiteSym; file; msg]
    stamp:.tst.isoTimestamp .z.p;
    timingMeta:`startedAt`finishedAt!(stamp;stamp);
    base:first .tst.isolate.rowWithMeta[
        suiteSym;`$file;`error;msg;0Nn;enlist msg;0i;timingMeta];
    .tst.oneResultTable base
 };

.tst.isolate.processExitRow:{[file; code; unexpected]
    msg: $[unexpected;
        "child produced a valid report but exited with unexpected code ",
            string[code], "; process status and report disagree";
        "child produced a valid report with no failing rows but exited with code ",
            string[code], "; refusing inconsistent success"];
    .tst.isolate.errorRow[`ISOLATED_PROCESS_EXIT; file; msg]
 };

.tst.isolate.tail:{[wd; n]
    lines: "\n" vs .tst.isolate.readCaptured wd;
    lines: (neg n) sublist lines;
    $[count lines; "\n" sv lines; ""]
 };

/ What a child that left no report had been doing, from the boundary log it
/ writes per test (.tst.noteTestProgress). Returns "" when there is no log.
.tst.isolate.progressSummary:{[wd;recovered]
    lines: @[read0; hsym `$wd, "/progress.txt"; {[err] ()}];
    if[0 = count lines; :""];
    fields: "\t" vs/: lines;
    fields: fields where 4 <= count each fields;
    if[0 = count fields; :""];
    started: fields where fields[;0] ~\: enlist "S";
    finished: fields where fields[;0] ~\: enlist "F";
    statuses: finished[;1];
    passed: sum statuses ~\: "pass";
    lost: 0 | (count finished) - recovered;
    kept: $[0 = lost; "their results are kept";
        0 = recovered; "their results were lost with the process";
        "the results of the last ", string[lost], " were lost with the process"];
    counts: $[0 = count finished; "no test had finished";
        string[count finished], " test", $[1 = count finished; ""; "s"],
        " had finished (", string[passed], " passed, ",
        string[(count finished) - passed], " not passed); ", kept];
    inFlight: (count started) > count finished;
    current: last started;
    $[inFlight;
        "while running '", (current 2), " :: ", (current 3), "'; ", counts;
        "between tests; ", counts]
 };

.tst.isolate.withProgress:{[wd;recovered;msg]
    summary: .tst.isolate.progressSummary[wd;recovered];
    $[count summary; msg, "\n", summary; msg]
 };

/ Rows from the last report checkpoint of a child that left no final report
/ (.tst.checkpointResults). Empty when there is none or it does not decode.
.tst.isolate.checkpointRows:{[wd]
    raw: @[read0; hsym `$wd, "/partial-results.json"; {[err] ()}];
    decoded: .tst.isolate.decodeReport raw;
    if[not decoded`valid; :()];
    @[{[report] .tst.isolate.rowsFromJson report`tests}; decoded`report; {[err] ()}]
 };

/ GNU timeout's verbose line is evidence that the supervisor actually sent a
/ deadline signal. Exit 124/137 alone is ambiguous: a child may return 124
/ itself, and SIGKILL/OOM conventionally appears as 137 without any timeout.
/ A timeout without --verbose leaves only the exit status and the clock.
/ 124 is then taken as a timeout. 137 is the kill after the grace period, or
/ a kill from outside: it counts as a timeout only when the child was still
/ there at the deadline processCommand wrote down.
.tst.isolate.supervisorTimedOut:{[wd]
    supervisor:@[read0;hsym `$wd,"/supervisor.txt";{[e] ()}];
    if[any supervisor like "*timeout: sending signal *"; :1b];
    code: .tst.isolate.readExitCode wd;
    if[(124 = code) and not .tst.isolate.timeoutVerbose; :1b];
    / Use the clock when the supervisor left no signal diagnostic.
    if[not code in 124 137; :0b];
    stamp: {[wd;name] "J"$first @[read0; hsym `$wd, "/", name; {[e] enlist ""}]}[wd];
    deadline: stamp "deadline.txt";
    ended: stamp "end.txt";
    if[(null deadline) or null ended; :0b];
    / 124 is timeout's own status once the deadline has passed. 137 is its
    / kill, which comes the grace period after the deadline, and not before:
    / a child killed from outside a moment before its deadline also ends with
    / 137, and the clock, which counts whole seconds from a rounded deadline,
    / took some of those for a timeout. One second is allowed for the
    / rounding.
    ended >= deadline + $[137 = code; 0 | .tst.isolate.killAfter - 1; 0]
 };

/ Read at most reportLimit bytes from a child's combined stdout/stderr. For a
/ large log keep both ends: setup/user diagnostics tend to be near the front,
/ while the framework verdict and runtime fatal text are near the back.
.tst.isolate.readCaptured:{[wd]
    path: hsym `$wd, "/out.txt";
    size: 0 | @[hcount; path; {[err] 0}];
    / outputWatch cut this file while the child ran: the start of the output
    / is in the file it put aside, the end is what the file holds now.
    cutPath: hsym `$wd, "/out.txt.head";
    cutSize: @[hcount; cutPath; {[err] 0}];
    if[(size <= 0) and cutSize <= 0; :""];
    limit: "j"$@[get; `.tst.output.reportLimit; 50000];
    if[(null limit) or limit <= 0; :""];
    if[cutSize > 0;
        cutMarker: "\n... [the child wrote more than ", string[.tst.isolate.outputLimit[]],
            " bytes; output between the two ends was dropped while it ran] ...\n";
        cutKeep: 0 | limit - count cutMarker;
        headCount: cutSize & cutKeep div 2;
        tailCount: size & cutKeep - headCount;
        head: "c"$@[read1; (cutPath;0;headCount); {[err] `byte$()}];
        tail: "c"$@[read1; (path;size - tailCount;tailCount); {[err] `byte$()}];
        :.tst.isolate.trimChildReport head,cutMarker,tail];
    if[size <= limit;
        :.tst.isolate.trimChildReport "c"$@[read1; (path;0;size); {[err] `byte$()}]];

    marker: "\n... [captured child output truncated ",
        string[size - limit], " bytes] ...\n";
    if[limit <= count marker;
        :.tst.isolate.trimChildReport "c"$@[read1; (path;size - limit;limit); {[err] `byte$()}]];
    keep: limit - count marker;
    headCount: keep div 2;
    tailCount: keep - headCount;
    head: "c"$@[read1; (path;0;headCount); {[err] `byte$()}];
    tail: "c"$@[read1; (path;size - tailCount;tailCount); {[err] `byte$()}];
    .tst.isolate.trimChildReport head,marker,tail
 };

/ Drop the child's own report from its captured stdout, keeping everything the
/ TEST produced. Cuts at the sentinel the child emits immediately before
/ reporting (see .tst.isolatedReportSentinel in lib/runner.q).
/ .
/ Fails open: an absent sentinel -- an old child, a child that died before
/ reporting, or a sentinel split by the head/tail truncation above -- returns the
/ text unchanged, because losing a duplicate summary matters far less than losing
/ a diagnostic. Trailing blank lines go too, so the forwarded transcript does not
/ end in whitespace the reporters would have to trim again.
.tst.isolate.trimChildReport:{[text]
    if[0 = count text; :text];
    sentinel: @[get; `.tst.isolatedReportSentinel; {""}];
    if[0 = count sentinel; :text];
    at: ss[text; sentinel];
    if[0 = count at; :text];
    kept: (first at) # text;
    while[(0 < count kept) and (last kept) in " \t\r\n"; kept: -1 _ kept];
    kept
 };

/ Attach one bounded per-file transcript to the first failing/error row. This
/ avoids repeating a file's log for every failed test while keeping it in the
/ canonical result table for console, JSON, JUnit and xUnit reporters.
.tst.isolate.attachCaptured:{[wd;rows]
    if[(not 98h = type rows) or 0 = count rows; :rows];
    statuses: .tst.normalizeResultStatus each rows`status;
    failing: where statuses in `fail`error;
    if[0 = count failing; :rows];
    captured: .tst.stripAnsi .tst.isolate.readCaptured wd;
    if[0 = count captured; :rows];
    outputs: $[`output in cols rows; rows`output; (count rows) # enlist ""];
    outputs[first failing]: captured;
    rows[`output]: outputs;
    rows
 };

/ A child that dies before JSON exists may have called exit, but its captured
/ tail can identify a fatal q/runtime condition. Prefer that evidence over the
/ old blanket "did a test call exit?" guess.
.tst.isolate.fatalHint:{[detail]
    if[0 = count detail; :""];
    normalized: lower detail;
    needles: ("couldn't connect to license daemon";"wsfull";"stack overflow";"segmentation fault";"segfault";
              "out of memory";"cannot allocate memory";"aborted";"core dumped");
    hits: needles where {[txt;needle] 0 < count ss[txt;needle]}[normalized;] each needles;
    $[count hits; first hits; ""]
 };

.tst.isolate.noReportMessage:{[code;detail]
    hint: .tst.isolate.fatalHint detail;
    prefix: $[hint~"couldn't connect to license daemon";
        "q child could not start because its licence allocation was unavailable; provision one q runtime/licence per concurrent worker or reduce -isolateWorkers";
        count hint;
        "child terminated before producing results; output identifies a q runtime/startup failure (",
            hint,")";
        "process exited (code ",string[code],
            ") without producing results - did a test call exit?"];
    prefix, $[count detail; "\n",detail; ""]
 };

/ Retry only a q process that demonstrably failed before startup because the KX
/ license daemon was temporarily unavailable. Never retry user test failures.
.tst.isolate.retryableStartupFailure:{[rows]
    if[0 = count rows; :0b];
    needle: "couldn't connect to license daemon";
    any {[target;row]
        msg: lower .tst.toString first row`message;
        0 < count ss[msg;target]
    }[needle;] each rows
 };

.tst.isolate.rowsFromJson:{[tests]
    tests: $[98h = type tests; {[t;i] t i}[tests] each til count tests;
             99h = type tests; enlist tests;
             0h = type tests; tests;
             enlist tests];
    raze {[t]
        suite: `$ .tst.toString t`suite;
        dsc: `$ .tst.toString t`description;
        status: `$ .tst.toString t`status;
        msg: $[`message in key t; t`message; ""];
        msg: $[0h = type msg; .tst.isolate.toStrList msg; msg];
        tmText: $[`time in key t; .tst.toString t`time; ""];
        tm: $[count tmText; @["N"$; tmText; 0Nn]; 0Nn];
        fails: .tst.isolate.toStrList $[`failures in key t; t`failures; ()];
        asserts: $[`assertsRun in key t; t`assertsRun; 0];
        sourcePath: $[`file in key t; .tst.toString t`file; ""];
        sourceNs: $[`namespace in key t; .tst.toString t`namespace; ""];
        rowTags: $[`tags in key t; `$(),t`tags; `symbol$()];
        sourceLine: $[`line in key t; "i"$t`line; 0Ni];
        sourceOutput: $[`output in key t; .tst.toString t`output; ""];
        rowMeta: `file`line`namespace`tags`output`startedAt`finishedAt!(
            sourcePath;sourceLine;sourceNs;rowTags;sourceOutput;
            $[`startedAt in key t;t`startedAt;(::)];
            $[`finishedAt in key t;t`finishedAt;(::)]);
        base:first .tst.isolate.rowWithMeta[suite;dsc;status;msg;tm;fails;asserts;rowMeta];
        .tst.oneResultTable .tst.isolate.telemetryFromJson[t;base]
    } each tests
 };

.tst.isolate.decodeReport:{[raw]
    if[0 = count raw; :`valid`report`error!(0b; ()!(); "report missing")];
    attempt: @[
        {[text] `ok`value!(1b; .j.k text)};
        "\n" sv raw;
        {[e] `ok`value!(0b; ()!())}];
    report: attempt`value;
    valid: $[1b ~ attempt`ok; $[99h = type report; `tests in key report; 0b]; 0b];
    error: $[valid; ""; $[1b ~ attempt`ok; "JSON report missing tests"; "malformed JSON report"]];
    `valid`report`error!(valid; report; error)
 };

.tst.isolate.appendValue:{[argv; flag; val]
    $[0 < count val; argv, (flag; .tst.toString val); argv]
 };

.tst.isolate.appendFlag:{[argv; flag; enabled]
    $[1b ~ enabled; argv, enlist flag; argv]
 };

.tst.isolate.serializeValues:{[values]
    if[() ~ values; :""];
    if[10h = type values; :values];
    if[-11h = type values; :string values];
    if[0 = count values; :""];
    "," sv .tst.toString each (),values
 };

.tst.isolate.privateRerunPath:{[wd]wd,"/last-run.json"};

/ Copy the parent's already-validated selection cache into each private child
/ scratch. Children may then apply last-failed/failed-first consistently, but
/ any state they publish is disposable and can never race the durable parent.
.tst.isolate.preparePrivateRerunState:{[wd]
    state:@[get;`.tst.app.rerunState;{.tst.emptyRerunState `missing}];
    usable:(`ok~state`status) and not 1b~@[get;`.tst.app.lastFailedElsewhere;0b];
    ids:$[usable;state`failedTestIds;()];
    / A child must know that something failed last time even when it was a
    / whole file and not a test: with nothing on record it runs its entire file.
    whole:$[usable;.tst.rerunStateFiles state;()];
    doc:`schemaVersion`identityAlgorithm`identityCodec`framework`runId`updatedAt`testCount`failedCount`failedTestIds`failedFiles!(
        .tst.rerunStateVersion;.tst.IDENTITY_ALGORITHM;.tst.identityCodecMetadata[];"resQ";
        $[`runId in key state;.tst.toString state`runId;""];
        $[`updatedAt in key state;.tst.toString state`updatedAt;""];
        "j"$count ids;"j"$count ids;ids;
        {[file]`file`carried!(file;0j)} each whole);
    path:.tst.isolate.privateRerunPath wd;
    / File sharding is performed only by the parent. Test/case children also
    / apply their shard coordinates when deriving the state filename.
    if[not `file~@[get;`.tst.app.shardUnit;`file];
        path:.tst.rerunShardedPath[path;@[get;`.tst.app.shardIndex;0j];@[get;`.tst.app.shardCount;1j]]];
    .tst.atomicWriteJson[path;doc;`isolation]
 };

/ A child owns one file, while suite/tag selection is global to the parent run.
/ Therefore a valid empty child report is neutral when any selector is active;
/ the parent still applies the ordinary no-results failure after all files have
/ been aggregated, so a filter that matches nowhere remains non-zero.
.tst.isolate.filtersActive:{[]
    .tst.lastFailedSelects[] or any 0 < count each (
        @[get; `.tst.app.runSpecs; ()];
        @[get; `.tst.app.excludeSpecs; ()];
        @[get; `.tst.app.tagFilter; ()];
        @[get; `.tst.app.excludeTagFilter; ()])
 };

/ Forward active q runtime flags from the parent process into isolated and
/ mutation children so `-s`, `-S`, `-w`, `-z`, `-g`, `-P`, `-T`, `-W` apply
/ consistently across normal, isolated, and mutation runs.
.tst.isolate.qRuntimeFlags:{[]
    flags: ();
    s: @[system; "s"; {0i}];
    if[0i <> s; flags,: ("-s"; string s)];
    seed: system "S";
    flags,: ("-S"; string seed);
    w: @[system; "w"; {0 0 0 0 0 0j}];
    if[(3 < count w) and 0j < w 3;
        wMb: "j"$w[3] div 1048576;
        if[0j < wMb; flags,: ("-w"; string wMb)]];
    z: @[system; "z"; {0i}];
    if[0i <> z; flags,: ("-z"; string z)];
    g: @[system; "g"; {0i}];
    if[0i <> g; flags,: ("-g"; string g)];
    p: @[system; "P"; {7i}];
    if[7i <> p; flags,: ("-P"; string p)];
    t: @[system; "T"; {0i}];
    if[0i <> t; flags,: ("-T"; string t)];
    wd: @[system; "W"; {2i}];
    if[2i <> wd; flags,: ("-W"; string wd)];
    flags
 };

/ Child argv derives from normalized CLI values plus effective parent settings.
/ Parent reporter/lifecycle/isolation options are deliberately absent.
.tst.isolate.childArgv:{[file; wd]
    argv: (.tst.isolate.qExe; .resq.HOME, "/resq.q"; "-q"), .tst.isolate.qRuntimeFlags[], ("test"; file);
    / A setting the child takes as it stands is forwarded from the `child`
    / column of lib/settings.q: a flag when it is on, a value when it has one.
    argv:{[argv;pair]
        held:pair 1;
        $[-1h=type held;.tst.isolate.appendFlag[argv;pair 0;held];
            .tst.isolate.appendValue[argv;pair 0;.tst.isolate.serializeValues held]]
      }/[argv;.tst.childSettingOptions[]];
    argv: .tst.isolate.appendFlag[argv; "-no-line-annotations";
        not @[get; `.tst.app.expectationLineAnnotations; 1b]];
    if[1b~@[get;`.tst.app.randomOrder;0b];
        argv:.tst.isolate.appendValue[argv;"-seed";@[get;`.tst.app.executionSeed;0j]]];
    / A file that failed as a whole last time (a timeout, a kill, a load error)
    / has no failed test on record to select: its child runs all of it.
    argv:.tst.isolate.appendFlag[argv;"-last-failed";.tst.lastFailedSelects[] and not .tst.rerunWholeFile file];
    argv:.tst.isolate.appendValue[argv;"-state-file";.tst.isolate.privateRerunPath wd];
    / The parent is the sole durable flake-history writer. Give every child
    / private scratch paths so concurrent workers cannot race, while propagating
    / the reviewed manifest and policy needed to keep fail-fast from stopping on
    / a known quarantine. The parent reclassifies every merged raw row.
    argv:.tst.isolate.appendValue[argv;"-flake-history";wd,"/flake-history.json"];
    argv:.tst.isolate.appendValue[argv;"-flake-proposal-file";wd,"/quarantine-proposals.json"];
    argv:.tst.isolate.appendValue[argv;"-quarantine-file";.tst.quarantineManifestPath[]];
    / Children publish reference/declaration fragments, but never gate their
    / necessarily partial per-file inventories. The aggregate parent gates.
    argv:.tst.isolate.appendFlag[argv;"-snapshot-audit";
        (1b~@[get;`.tst.app.snapshotAudit;0b]) or 1b~@[get;`.tst.app.snapshotGate;0b]];
    / File sharding is complete in the parent. Test/case sharding uses stable-ID
    / hashing, so every per-file child can apply the same global topology
    / independently and obtain exactly the parent's selected subset.
    unit:@[get;`.tst.app.shardUnit;`file];
    childIndex:$[unit~`file;0;@[get;`.tst.app.shardIndex;0j]];
    childCount:$[unit~`file;1;@[get;`.tst.app.shardCount;1j]];
    argv:.tst.isolate.appendValue[argv;"-shard-index";childIndex];
    argv:.tst.isolate.appendValue[argv;"-shard-count";childCount];
    argv:.tst.isolate.appendValue[argv;"-shard-unit";string unit];
    / The child JSON is an internal merge protocol and must retain detailed rows
    / even when the parent will publish a compact external profile.
    argv:.tst.isolate.appendValue[argv;"-report-profile";"full"];
    / Only the aggregate parent publishes repository context. Avoid one Git
    / traversal per isolated file, especially in large worktrees.
    argv,:enlist "-no-vcs";
    / Marks where the child's own report starts so readCaptured can forward the
    / test output without the child's duplicate summary and scratch-path
    / reporter lines. See .tst.isolatedReportSentinel in lib/runner.q.
    argv,: enlist "-isolate-child";
    argv,: ("-json"; "-outDir"; wd);
    / A mutation run hands each child its plan through the child's own scratch
    / (see lib/mutate.q); nothing else distinguishes such a child.
    if[1b ~ @[get; `.tst.mutate.parent; 0b];
        argv,: ("-mutation-plan"; .tst.mutate.planPath wd)];
    / Application arguments go last: -args ends resQ's own option parsing.
    appArgs: @[get; `.resq.appArgs; ()];
    $[count appArgs; argv, enlist["-args"], appArgs; argv]
 };

.tst.isolate.shellCommand:{[argv]
    " " sv .resq.util.shellQuote each argv
 };

/ Clear artifacts a previous attempt may have left, so a retry (or a reused
/ scratch) can never decode a stale report.
.tst.isolate.resetScratch:{[wd]
    @[hdel; hsym `$wd, "/out.txt"; {}];
    @[hdel; hsym `$wd, "/out.txt.head"; {}];
    @[hdel; hsym `$wd, "/out.txt.keep"; {}];
    @[hdel; hsym `$wd, "/test-results.json"; {}];
    @[hdel; hsym `$wd, "/rc.txt"; {}];
    @[hdel; hsym `$wd, "/rc.tmp"; {}];
    @[hdel; hsym `$wd, "/pid.txt"; {}];
    @[hdel; hsym `$wd, "/finishing.pid"; {}];
    @[hdel; hsym `$wd, "/supervisor.txt"; {}];
    @[hdel; hsym `$wd, "/progress.txt"; {}];
    @[hdel; hsym `$wd, "/partial-results.json"; {}];
    @[hdel; hsym `$wd, "/leftover.txt"; {}];
    ::
 };

/ The direct shell command for ONE child. It intentionally contains no trailing
/ shell list: runGroup backgrounds this exact timeout process, records its PID
/ (also its process-group ID under GNU timeout), and can therefore terminate the
/ complete child tree if the foreground run is interrupted.
.tst.isolate.processCommand:{[wd; file; timeoutSecs]
    childArgv: .tst.isolate.childArgv[file; wd];
    timedArgv: (enlist .tst.isolate.timeoutExe),
        $[.tst.isolate.timeoutVerbose; enlist "--verbose"; ()],
        ("-k"; .tst.toString .tst.isolate.killAfter; string timeoutSecs;
         .tst.isolate.shExe; "-c"; "exec \"$@\" 2>&1"; "resq-child"), childArgv;
    / When the supervisor would stop this child, in Unix seconds, for when
    / the timeout command's own word is not there to read (see
    / supervisorTimedOut).
    .[{[wd;at] (hsym `$wd, "/deadline.txt") 0: enlist string at};
      (wd; timeoutSecs + "j"$(.z.p - 1970.01.01D00:00:00) % 1000000000);
      {[e] ::}];
    / The parent launcher owns its completion marker. Isolated q children are
    / already supervised by this module and must not complete the parent's run.
    "LC_ALL=C RESQ_RUN_GUARD_DIR='' ", .tst.isolate.shellCommand[timedArgv],
        / Appended, not truncated on open: outputWatch can then cut the file
        / while the child writes, and the next write lands at the new end.
        / Only timeout writes supervisor.txt. The exec above joins the child's
        / stderr to its stdout before starting q.
        " < /dev/null >> ", .resq.util.shellQuote[wd, "/out.txt"],
        " 2> ", .resq.util.shellQuote[wd, "/supervisor.txt"]
 };

/ A child's output goes to a file in its scratch directory, and nothing
/ limited the file: a test that prints in a loop wrote 6.3 GB in four seconds,
/ with 300 seconds to go and, by default, on /tmp. Only the two ends are ever
/ read back (readCaptured), so the middle is dropped while the child runs:
/ once a file passes outputLimit, its first outputKeep bytes are put aside
/ (once) and the file is cut down to its last outputKeep bytes.
.tst.isolate.outputKeep:{[] 1048576 | "j"$0 | 0 ^ "j"$@[get; `.tst.output.reportLimit; 50000]};
.tst.isolate.outputLimit:{[] 8 * .tst.isolate.outputKeep[]};

/ Shell fragment that starts the watch on these scratch directories in the
/ background and leaves its PID in $wdog. Its own output goes nowhere.
/ Stopped (outputWatchStop), it stops its `sleep` and waits for it: killed
/ in a sleep, it left the sleep running for up to its interval, and a test
/ file whose last test started an isolated run was then reported for
/ leaving `sleep 0.2` behind. `wait` with no operand also waits for a sleep
/ started just before the signal, before its PID was in $nap.
/ It also ends when the shell that started it is gone ($$ in a subshell is
/ that shell). A wrapper ended by a signal left its watch looping for ever:
/ the release gate's signal checks left two such loops each, still running a
/ day later.
.tst.isolate.outputWatch:{[wds]
    if[0 = count wds; :""];
    keep: string .tst.isolate.outputKeep[];
    files: " " sv {[wd] "cap ", .resq.util.shellQuote[wd, "/out.txt"], ";"} each wds;
    "( nap=''; trap 'kill $nap 2>/dev/null; wait; exit 0' TERM; ",
        "cap(){ [ -f \"$1\" ] || return 0; ",
        "s=$(( $(wc -c < \"$1\" 2>/dev/null || echo 0) )); ",
        "[ \"$s\" -gt ", string[.tst.isolate.outputLimit[]], " ] || return 0; ",
        "[ -f \"$1.head\" ] || head -c ", keep, " \"$1\" > \"$1.head\"; ",
        "tail -c ", keep, " \"$1\" > \"$1.keep\"; : > \"$1\"; ",
        "cat \"$1.keep\" >> \"$1\"; rm -f \"$1.keep\"; }; ",
        "while :; do sleep ", .tst.isolate.outputWatchInterval[], " & nap=$!; wait $nap || exit 0; kill -0 $$ 2>/dev/null || exit 0; ",
        .tst.isolate.launcherWatch[], files,
        " done ) > /dev/null 2>&1 & wdog=$!;"
 };

/ While q waits for a batch, it cannot look for anything. A launcher that
/ was killed outright left the children of the batch running to their
/ timeout, for nobody. The watch looks for the launcher as well and, when it
/ is gone, stops the children; q then finds the run interrupted. `pids`
/ (a batch) and `p0` (one file) are the children's process groups.
.tst.isolate.launcherWatch:{[]
    pid: @[get; `.resq.launcherPid; {[e] 0Nj}];
    if[null pid; :""];
    "if ! kill -0 ", string[pid], " 2>/dev/null; then ",
        "for p in $pids $p0; do kill -TERM -- \"-$p\" 2>/dev/null; done; sleep 1; ",
        "for p in $pids $p0; do kill -KILL -- \"-$p\" 2>/dev/null; done; exit 0; fi; "
 };

/ How often the watch looks, in seconds. A child can write a gigabyte a
/ second, so a fraction of one where `sleep` takes it (it need not).
.tst.isolate.outputWatchSleep: "";
.tst.isolate.outputWatchInterval:{[]
    if[0 = count .tst.isolate.outputWatchSleep;
        .tst.isolate.outputWatchSleep: @[{[u] system "sh -c 'sleep 0.01 2>/dev/null'"; "0.2"}; ::; {[e] "1"}]];
    .tst.isolate.outputWatchSleep
 };
.tst.isolate.outputWatchStop: "if [ -n \"$wdog\" ]; then kill \"$wdog\" 2>/dev/null; wait \"$wdog\" 2>/dev/null; fi;";

/ The sequential retry helper also needs the exit code in rc.txt. Keeping it in
/ the child's own scratch prevents concurrent stdout from becoming ambiguous.
/ The trailing `; true` is load-bearing. q's `system` swallows a redirection that
/ ENDS the command string -- `... ; echo $? > rc.txt` runs with the redirect
/ stripped, so the code lands on q's stdout and rc.txt is created but left empty.
/ Any command after the redirect restores normal shell behaviour. Verified: with
/ the trailing `; true` removed, every file reports "exit -1".
.tst.isolate.fileCommand:{[wd; file; timeoutSecs]
    "wdog=''; ", .tst.isolate.processCommand[wd;file;timeoutSecs]," & p0=$!; ",
        .tst.isolate.outputWatch[enlist wd], " ",
        "wait \"$p0\"; echo $? > ", .resq.util.shellQuote[wd, "/rc.txt"], "; ",
        "date +%s > ", .resq.util.shellQuote[wd, "/end.txt"], " 2>/dev/null; ",
        .tst.isolate.reapLeftovers["p0";wd], " ", .tst.isolate.outputWatchStop, " true"
 };

/ Shell fragment run once a child has been waited for. GNU timeout puts the
/ child in a process group of its own, led by timeout's PID, so anything still
/ in that group is a process the test file started and never stopped. Left
/ alone it outlives the run, holding ports and licences on a CI host. The
/ signal only succeeds when the group still has members; that is recorded for
/ interpretFile to report. A process that moved itself to another session
/ (setsid, a daemon) is out of reach, as it is for the timeout itself.
/ Only a member that is alive counts. A child killed at the hard timeout is
/ a zombie for a moment after `timeout` has gone, and a signal to a group
/ whose only member is a zombie still succeeds: every such timeout was
/ reported as having left processes behind. Where `ps` cannot list groups
/ the signal is the test, as before.
.tst.isolate.reapLeftovers:{[name;wd]
    groupRef: "\"$", name, "\"";
    / leftover.txt: "1", then the command line of each process found.
    "live=0; left=''; if lv=$(ps -eo pgid=,stat=,args= 2>/dev/null) && [ -n \"$lv\" ]; then ",
        "left=$(printf '%s\\n' \"$lv\" | awk -v g=", groupRef, " '$1==g && $2 !~ /^Z/ {$1=\"\"; $2=\"\"; sub(/^ +/, \"\"); print}'); ",
        "if [ -n \"$left\" ]; then live=1; fi; ",
        "elif kill -0 -- \"-$", name, "\" 2>/dev/null; then live=1; fi; ",
        "if [ \"$live\" = 1 ]; then kill -TERM -- \"-$", name, "\" 2>/dev/null; printf '1\\n%s\\n' \"$left\" > ",
        .resq.util.shellQuote[wd,"/leftover.txt"], "; sleep 0.2; ",
        "kill -KILL -- \"-$", name, "\" 2>/dev/null; fi;"
 };

/ The processes named in leftover.txt (see reapLeftovers) for the warning:
/ the first three command lines, shortened. Empty where ps listed none.
.tst.isolate.leftoverText:{[lines]
    lines: 1 _ lines;
    found: lines where 0 < count each lines;
    if[0 = count found; :""];
    shown: {$[60 < count x; (57#x), "..."; x]} each (3 & count found)#found;
    " (", ("; " sv shown), $[3 < count found; "; ", string[count[found] - 3], " more"; ""], ")"
 };

.tst.isolate.groupStart:{[index;command]
    name:"p",string index;
    command," & ",name,"=$!; pids=\"$pids $",name,"\";"
 };

.tst.isolate.groupWait:{[index;wd]
    name:"p",string index;
    "wait \"$",name,"\"; echo $? > ",.resq.util.shellQuote[wd,"/rc.txt"],"; ",
        "date +%s > ",.resq.util.shellQuote[wd,"/end.txt"]," 2>/dev/null; ",
        .tst.isolate.reapLeftovers[name;wd]
 };

/ Run several child commands at once and wait for all of them. `indexes` name
/ the shell variables, `cmds` are processCommand strings and `wds` the scratch
/ directory each exit code is written to. An interrupted run kills every child.
.tst.isolate.launchGroup:{[indexes;cmds;wds]
    if[0 = count indexes; :()];
    / Told to stop: no more children are started.
    if[.resq.util.runInterrupted[]; :()];
    / Background timeout itself (not a wrapper subshell), retain each PID,
    / then wait and write the corresponding rc file in deterministic order.
    starts:" " sv .tst.isolate.groupStart'[indexes;cmds];
    waits:" " sv .tst.isolate.groupWait'[indexes;wds];
    batch:"true; pids=''; wdog=''; cleanup(){ trap - INT TERM HUP EXIT; ",
        .tst.isolate.outputWatchStop, " ",
        "if [ -n \"$pids\" ]; then for p in $pids; do kill -TERM -$p 2>/dev/null || kill -TERM $p 2>/dev/null || true; done; ",
        "sleep 1; for p in $pids; do kill -KILL -$p 2>/dev/null || kill -KILL $p 2>/dev/null || true; done; ",
        "wait $pids 2>/dev/null || true; fi; }; ",
        / A trapped signal does not end a shell: after cleanup it went on to
        / wait for children that were gone and to write their exit codes into
        / scratch directories that had been removed.
        "trap cleanup EXIT; trap 'cleanup; exit 130' INT; trap 'cleanup; exit 143' TERM; ",
        "trap 'cleanup; exit 129' HUP; ",starts,
        " ",.tst.isolate.outputWatch[wds],
        " ",waits," ",.tst.isolate.outputWatchStop," trap - INT TERM HUP EXIT";
    @[system; batch; {[e] ()}];
 };

/ Exit code recorded by fileCommand. A missing or unparseable rc.txt means the
/ child never got far enough to write one, which is itself a failure (-1), not a
/ success -- defaulting to 0 here would turn a dead child into a green file.
.tst.isolate.readExitCode:{[wd]
    lines: @[read0; hsym `$wd, "/rc.txt"; {()}];
    if[0 = count lines; :-1];
    text: last lines;
    if[not .tst.cli.isIntegerText text; :-1];
    "J"$text
 };

.tst.isolate.runFileBody:{[wd; file; timeoutSecs; k; n]
    .tst.isolate.resetScratch wd;
    if[not .tst.isolate.preparePrivateRerunState wd;
        '"unable to prepare private rerun state"];
    if[.resq.util.runInterrupted[]; :()];
    @[system; .tst.isolate.fileCommand[wd; file; timeoutSecs]; {[e] ()}];
    / A child that was killed with the run is not a child that failed.
    if[.resq.util.runInterrupted[]; :()];
    .tst.isolate.interpretFile[wd; file; timeoutSecs; k; n; .tst.isolate.readExitCode wd]
 };

/ Turn one finished child's artifacts into result rows. Pure with respect to
/ subprocesses -- it only reads what the child left behind -- so it is shared by
/ the sequential and parallel paths and both classify a file identically.
.tst.isolate.interpretFile:{[wd; file; timeoutSecs; k; n; code]
    raw: @[read0; hsym `$wd, "/test-results.json"; {()}];
    decoded: .tst.isolate.decodeReport raw;
    valid: decoded`valid;
    report: decoded`report;
    if[valid and `manifest in key report;
        childManifest:report`manifest;
        if[99h=type childManifest;
            if[`tests in key childManifest;
                .tst.isolate.childInventory,:.tst.eventRows childManifest`tests]]];
    if[valid and `snapshotInventory in key report;
        childSnapshots:report`snapshotInventory;
        if[99h=type childSnapshots;
            if[`entries in key childSnapshots;
                declared:.tst.snapshotRows childSnapshots`entries;
                declared:declared where {1b~x`declared} each declared;
                if[count declared;
                    .tst.app.snapshotDeclarations,:{[entry]
                        `backend`name`path`root`absolutePath`executionId`observedStatus`declared`dynamic!(
                            `$entry`backend;.tst.toString entry`name;.tst.toString entry`path;
                            .tst.toString entry`root;.tst.toString entry`absolutePath;"";"declared";
                            1b;$[`dynamic in key entry;1b~entry`dynamic;1b])
                      } each declared]]]];
    tests: $[valid; report`tests; ()];
    rows: $[valid; .tst.isolate.rowsFromJson tests; ()];
    rowStatus: $[count rows;
        .tst.normalizeResultStatus each {first x`status} each rows;
        `symbol$()];
    hasFailingRows: any rowStatus in `fail`error;
    progress: "[", string[k], "/", string[n], "] ", file, " ... ";
    leftover: @[read0; hsym `$wd, "/leftover.txt"; {[err] ()}];
    if[0 < count leftover;
        .tst.isolate.print "WARNING: ", file, " left background processes running",
            .tst.isolate.leftoverText[leftover], "; resQ terminated them"];
    / A child that died left no final report; keep what it had checkpointed.
    kept: $[valid; (); .tst.isolate.checkpointRows wd];
    recovered: count kept;

    timedOut:.tst.isolate.supervisorTimedOut wd;
    if[timedOut;
        msg: .tst.isolate.withProgress[wd; recovered;
                "file exceeded isolateTimeout (", string[timeoutSecs], "s); killed"],
             $[count detail: .tst.isolate.tail[wd; 20]; "\n", detail; ""];
        .tst.isolate.print progress, "TIMEOUT";
        :.tst.isolate.attachCaptured[wd;
            kept, enlist .tst.isolate.errorRow[`ISOLATED_FILE_TIMEOUT; file; msg]]];

    if[code = .resq.EXIT.LOAD_ERROR;
        hasLoadRow: $[count rows;
            any ({first x`suite} each rows) = `FILE_LOAD_ERROR;
            0b];
        if[hasLoadRow;
            .tst.isolate.print progress, "LOAD ERROR (", string[count rows], " rows)";
            :.tst.isolate.attachCaptured[wd;rows]];
        msg: "file failed to load (exit 4)",
             $[count detail: .tst.isolate.tail[wd; 20]; "\n", detail; ""];
        .tst.isolate.print progress, "LOAD ERROR";
        :.tst.isolate.attachCaptured[wd;
            rows, enlist .tst.isolate.errorRow[`FILE_LOAD_ERROR; file; msg]]];

    if[valid;
        if[code = .resq.EXIT.PASS;
            .tst.isolate.print progress, "ok (", string[count rows], " tests)";
            :rows];
        if[(code = .resq.EXIT.FAIL) and (0 = count rows) and .tst.isolate.filtersActive[];
            .tst.isolate.print progress, "filtered (0 tests)";
            :rows];
        if[(code = .resq.EXIT.FAIL) and hasFailingRows;
            .tst.isolate.print progress, "FAILED (", string[count rows], " tests)";
            :.tst.isolate.attachCaptured[wd;rows]];
        / A file that declares no tests (a helper next to the tests, an empty
        / desc). On its own that is a run with nothing in it, so the child
        / exits 1 with an empty report. Here it is one file among others, and
        / gets what it gets in process: a warning, and a failure under -strict.
        / It used to be reported as a process error, which failed -isolate
        / runs that pass without it.
        if[(code = .resq.EXIT.FAIL) and 0 = count rows;
            helperFile: 1b ~ @[get; `.tst.app.qspecDiscovery; 0b];
            msg: "File ", file, " loaded but added no tests.";
            .tst.app.emptyFiles: @[get; `.tst.app.emptyFiles; {()}], enlist file;
            .tst.isolate.print progress, "no tests";
            if[not helperFile; .tst.isolate.print "WARNING: ", msg];
            if[(1b ~ @[get; `.tst.app.strict; 0b]) and not helperFile;
                :rows, enlist .tst.isolate.errorRow[`FILE_LOAD_ERROR; file; msg]];
            :rows];
        expectedCodes: (.resq.EXIT.PASS; .resq.EXIT.FAIL; .resq.EXIT.LOAD_ERROR);
        unexpected: not code in expectedCodes;
        processRow: .tst.isolate.processExitRow[file; code; unexpected];
        .tst.isolate.print progress, "PROCESS ERROR (exit ", string[code], ")";
        :.tst.isolate.attachCaptured[wd;rows, enlist processRow]];

    detail: .tst.isolate.tail[wd; 20];
    if[0 = count raw;
        if[code=137;
            msg:.tst.isolate.withProgress[wd; recovered;
                    "child exited 137 (SIGKILL; possible OOM or external kill); ",
                    "the isolate supervisor did not initiate a timeout"],
                $[count detail;"\n",detail;""];
            .tst.isolate.print progress,"KILLED (exit 137, no results)";
            :.tst.isolate.attachCaptured[wd;
                kept, enlist .tst.isolate.errorRow[`ISOLATED_PROCESS_KILLED;file;msg]]];
        if[code=-1;
            msg:"isolation infrastructure did not record a child exit status",
                $[count detail;"\n",detail;""];
            .tst.isolate.print progress,"INFRASTRUCTURE ERROR";
            :.tst.isolate.attachCaptured[wd;
                enlist .tst.isolate.errorRow[`ISOLATED_INFRASTRUCTURE_ERROR;file;msg]]];
        msg: .tst.isolate.noReportMessage[code;detail];
        summary: .tst.isolate.progressSummary[wd; recovered];
        if[count summary; msg,: "\n", summary];
        licenseFailure:.tst.isolate.fatalHint[detail]~"couldn't connect to license daemon";
        suite:$[licenseFailure;`ISOLATED_Q_STARTUP_ERROR;`ISOLATED_PROCESS_EXIT];
        .tst.isolate.print progress,
            $[licenseFailure;"Q STARTUP ERROR";"DIED (exit ", string[code], ", no results)"];
        :.tst.isolate.attachCaptured[wd;
            $[licenseFailure; (); kept], enlist .tst.isolate.errorRow[suite; file; msg]]];

    msg: decoded`error, " (exit ", string[code], ")",
         $[count detail; "\n", detail; ""];
    .tst.isolate.print progress, "INVALID REPORT";
    .tst.isolate.attachCaptured[wd;
        enlist .tst.isolate.errorRow[`ISOLATED_REPORT_ERROR; file; msg]]
 };

.tst.isolate.runFile:{[file; timeoutSecs; k; n]
    scratchAttempt: @[
        {[ignored] `ok`wd!(1b; .tst.isolate.createScratch[])};
        ();
        {[e] `ok`wd!(0b; e)}];
    if[not scratchAttempt`ok;
        msg: "unable to create private isolation scratch: ", .tst.toString scratchAttempt`wd;
        :enlist .tst.isolate.errorRow[`ISOLATED_SETUP_ERROR; file; msg]];

    wd: scratchAttempt`wd;
    result: ();
    retryStartup: 1b;
    attempt: 0;
    while[retryStartup and attempt < 3;
        attempt+: 1;
        result: .[
            .tst.isolate.runFileBody;
            (wd; file; timeoutSecs; k; n);
            {[file; e]
                msg: "isolation helper failed: ", e;
                enlist .tst.isolate.errorRow[`ISOLATED_HELPER_ERROR; file; msg]
            }[file;]];
        retryStartup: .tst.isolate.retryableStartupFailure result;
        if[retryStartup and attempt < 3;
            .tst.isolate.print "  transient q license startup failure; retrying file (attempt ",
                string[attempt + 1], "/3)";
            system "sleep 1"];
    ];
    cleaned: @[
        .tst.isolate.cleanupScratch;
        wd;
        {[file; e]
            .tst.isolate.print "ERROR: isolation scratch cleanup failed for ", file, ": ", e;
            0b
        }[file;]];
    if[not cleaned;
        result,: enlist .tst.isolate.errorRow[
            `ISOLATED_CLEANUP_ERROR; file; "failed to remove private isolation scratch"]];
    result
 };

.tst.isolate.parentLoadRows:{[]
    errors: $[`loadErrors in key `.tst.app;
        .tst.app.loadErrors;
        flip `file`error`type!(`symbol$(); (); `symbol$())];
    if[0 = count errors; :()];
    records: {[table; i] table i}[errors] each til count errors;
    {[record]
        file: .tst.toString record`file;
        msg: .tst.toString record`error;
        if[record[`type]~`missing; msg: "Explicit test path failed discovery: ", file, " (", msg, ")"];
        row: .tst.isolate.errorRow[`FILE_LOAD_ERROR;file;msg];
        .tst.recordDiagnostic[`loading;`error;`loading;msg;
            `file`errorType!(.tst.repoRelativePath file;record`type)];
        row[`kind]:enlist `load;
        row
    } each records
 };

.tst.isolate.upsertRows:{[rows]
    if[0 = count rows; :()];
    {[row] .resq.state.results: .resq.state.results upsert row} each rows;
 };

.tst.isolate.dropChildStrict:{[]
    if[0 = count .resq.state.results; :()];
    .resq.state.results:
        select from .resq.state.results where suite <> `STRICT_MODE_FAILURE;
 };

.tst.isolate.executedCount:{[]
    if[0 = count .resq.state.results; :0];
    status: .tst.normalizeResultStatus each .resq.state.results`status;
    synthetic:`STRICT_MODE_FAILURE`FILE_LOAD_ERROR`ISOLATED_FILE_TIMEOUT`ISOLATED_FILE_DIED`ISOLATED_Q_STARTUP_ERROR`ISOLATED_REPORT_ERROR`ISOLATED_PROCESS_EXIT`ISOLATED_PROCESS_KILLED`ISOLATED_INFRASTRUCTURE_ERROR`ISOLATED_SETUP_ERROR`ISOLATED_HELPER_ERROR`ISOLATED_CLEANUP_ERROR`ISOLATION_UNAVAILABLE;
    executed: status in `pass`fail`error;
    generated: (.resq.state.results`suite) in synthetic;
    sum executed where not generated
 };

.tst.isolate.shouldHalt:{[]
    if[not (1b ~ @[get; `.tst.app.failFast; 0b]) or (1b ~ @[get; `.tst.app.failHard; 0b]); :0b];
    rows: .tst.resultRows .resq.state.results;
    if[0 = count rows; :0b];
    any {[r]
        st: .tst.normalizeResultStatus r`status;
        if[not st in `fail`error; :0b];
        if[1b ~ @[get; `.tst.app.quarantineNonBlocking; 0b];
            tid: .tst.toString $[`testId in key r; r`testId; ""];
            if[(0 < count tid) and .tst.activeQuarantine tid; :0b]];
        1b
    } each rows
 };

.tst.isolate.addGlobalStrict:{[]
    if[not 1b ~ @[get; `.tst.app.strict; 0b]; :()];
    if[1b~@[get;`.tst.app.emptyShard;0b];:()];
    if[0 < .tst.app.expectationsRan; :()];
    .tst.isolate.upsertRows enlist .tst.isolate.errorRow[
        `STRICT_MODE_FAILURE;
        "NO_TESTS_FOUND";
        "Strict mode enabled but no tests were executed (skipped tests do not count under -strict)."]
 };

/ Run ONE group of files concurrently and return their rows in file order.
/ .
/ q cannot do this in-process -- secondary threads cannot write globals, which is
/ why in-process parallelism was removed (docs/PARALLEL.md). But isolation has
/ already paid for separate processes: each child owns a private scratch and
/ communicates only through files in it, so running several at once needs no
/ shared state at all. The shell does the waiting; q stays single-threaded.
/ .
/ Determinism is preserved deliberately: children start together, but their
/ artifacts are interpreted and PRINTED strictly in file order once the whole
/ group has finished. Two runs of the same suite produce byte-identical output.
/ `files` and `ks` are PARALLEL LISTS, not a list of dicts: q silently collapses a
/ list of same-keyed dicts into a table, after which `@\:` and per-row indexing
/ change meaning and this function fails with 'type. Plain lists keep it obvious.
.tst.isolate.runGroup:{[files; ks; timeoutSecs; n]
    wds: {[ignored]
        @[{[i] .tst.isolate.createScratch[]}; 0; {[err] ""}]
    } each files;
    okFlags: 0 < count each wds;
    {[wd] if[count wd; .tst.isolate.resetScratch wd]} each wds;
    prepared:{[wd]$[count wd;.tst.isolate.preparePrivateRerunState wd;0b]} each wds;
    okFlags:okFlags and prepared;

    cmds: {[timeoutSecs; wd; file]
        $[count wd; .tst.isolate.processCommand[wd; file; timeoutSecs]; ""]
    }[timeoutSecs]'[wds; files];

    runnableAt:where okFlags;
    .tst.isolate.launchGroup[runnableAt;cmds runnableAt;wds runnableAt];

    / The launcher was told to stop and killed these children with the run.
    / What they left is not a result: read as one, each became a "timeout"
    / after two seconds or a process error.
    if[.resq.util.runInterrupted[];
        {[wd] if[count wd; @[.tst.isolate.cleanupScratch; wd; {[err] 0b}]];} each wds;
        :()];

    raze .tst.isolate.collectFile[timeoutSecs; n]'[wds; files; ks]
 };

/ The rows of one child that has ended, read from its scratch directory,
/ which is then removed. Prints the file's progress line.
.tst.isolate.collectFile:{[timeoutSecs; n; wd; file; k]
    if[0 = count wd;
        :enlist .tst.isolate.errorRow[`ISOLATED_SETUP_ERROR; file;
            "unable to create private isolation scratch"]];
    rows: .[
        .tst.isolate.interpretFile;
        (wd; file; timeoutSecs; k; n; .tst.isolate.readExitCode wd);
        {[file; err]
            enlist .tst.isolate.errorRow[`ISOLATED_HELPER_ERROR; file;
                "isolation helper failed: ", err]
        }[file;]];
    cleaned: @[.tst.isolate.cleanupScratch; wd;
        {[file; err]
            .tst.isolate.print "ERROR: isolation scratch cleanup failed for ", file, ": ", err;
            0b
        }[file;]];
    if[not cleaned;
        rows,: enlist .tst.isolate.errorRow[
            `ISOLATED_CLEANUP_ERROR; file; "failed to remove private isolation scratch"]];
    / A q licence-startup blip is transient and retryable. Rather than
    / complicate the batch, hand that one file back to the sequential path,
    / which already owns the retry loop. This is rare enough that losing its
    / parallelism costs nothing.
    $[.tst.isolate.retryableStartupFailure rows;
        [ .tst.isolate.print "  transient q license startup failure; re-running file serially";
          .tst.isolate.runFile[file; timeoutSecs; k; n] ];
        rows]
 };

/ ----------------------------------------------------------------------------
/ Worker pool
/ ----------------------------------------------------------------------------
/ -isolateWorkers ran fixed groups: N files were started together and the next
/ N had to wait for the slowest of them. Sixteen files, four of them slow, on
/ four workers took 13.5 s where 3.5 s would do. The pool starts the next
/ child the moment one ends.
/ .
/ q cannot wait for "any child" itself: `system` blocks until its command
/ ends. So each child is started in the background by a wrapper that leaves
/ rc.txt as the last thing it does, and q looks for those files, sleeping a
/ few hundredths of a second in between. That needs a `sleep` that takes
/ fractions; where it does not, the groups above are used.

/ Start one child in the background and return at once. The wrapper keeps the
/ child's PID in pid.txt while it runs, so that an interrupted run (this
/ process, or the launcher when this process is gone) can stop it: the
/ wrapper outlives the shell that started it and is no longer below q.
/ pid.txt holds the child's PID, which leads the child's process group, and
/ on its second line the wrapper's own: the child has ended when the wrapper
/ has, as the wrapper still writes the exit code after the child is gone.
.tst.isolate.startChild:{[wd;command]
    sq: .resq.util.shellQuote;
    script: "wdog=''; ", command, " & p0=$!; printf '%s\\n%s\\n' \"$p0\" \"$$\" > ", sq[wd, "/pid.txt"], "; ",
        "trap 'kill -TERM -- \"-$p0\" 2>/dev/null; ", .tst.isolate.outputWatchStop, " sleep 1; kill -KILL -- \"-$p0\" 2>/dev/null; exit 143' INT TERM HUP; ",
        .tst.isolate.outputWatch[enlist wd], " ",
        "wait \"$p0\"; echo $? > ", sq[wd, "/rc.tmp"], "; ",
        "date +%s > ", sq[wd, "/end.txt"], " 2>/dev/null; ",
        .tst.isolate.reapLeftovers["p0";wd], " ", .tst.isolate.outputWatchStop,
        / The final rename releases scratch to the pool. Retire the process
        / group first, keeping the wrapper PID observable until publication.
        " trap - INT TERM HUP; mv ", sq[wd, "/pid.txt"], " ", sq[wd, "/finishing.pid"],
        " && exec mv ", sq[wd, "/rc.tmp"], " ", sq[wd, "/rc.txt"];
    @[system; "sh -c ", sq[script], " < /dev/null > /dev/null 2>&1 &"; {[e] ()}];
 };

/ Is the process there? From /proc on Linux, else with `kill -0`, which
/ changes nothing. A wrapper that has ended is an orphan, reaped at once, so
/ it is not seen as a zombie for longer than a moment.
.tst.isolate.processAlive:{[pid]
    if[.resq.util.isLinux; :not () ~ @[key; hsym `$"/proc/", pid, "/stat"; {[e] ()}]];
    "0" ~ first last @[system; "sh -c 'kill -0 ", pid, " 2>/dev/null; echo $?'"; {[e] enlist "0"}]
 };

/ While the child runs both its group and the wrapper can be stopped. Once
/ cleanup finishes only the wrapper can still be publishing the exit code.
.tst.isolate.workerPids:{[wd]
    pids: @[read0; hsym `$wd, "/pid.txt"; {()}];
    if[count pids; :pids];
    retiring: @[read0; hsym `$wd, "/finishing.pid"; {()}];
    if[2 <> count retiring; :()];
    if[@[.resq.util.pathExists; wd, "/rc.txt"; {0b}]; :()];
    (""; retiring 1)
 };

/ A child has ended when its wrapper has left rc.txt. A wrapper that never
/ got going leaves neither that nor pid.txt, and one that was killed leaves
/ pid.txt behind with nothing running under it: both count as ended, with no
/ exit code, rather than being waited for until the end of time.
.tst.isolate.childEnded:{[wd;started]
    if[@[.resq.util.pathExists; wd, "/rc.txt"; {0b}]; :1b];
    waited: .z.p - started;
    if[waited < 0D00:00:05; :0b];
    pids: .tst.isolate.workerPids wd;
    / no wrapper on record: one that never got going, given half a minute
    if[2 > count pids; :waited > 0D00:00:30];
    wrapper: pids 1;
    if[not .tst.cli.isIntegerText wrapper; :waited > 0D00:00:30];
    if[.tst.isolate.processAlive wrapper; :0b];
    / the wrapper is gone; it may have finished just now
    1b
 };

/ Stop children that are still running: their process groups, by the PIDs
/ the wrappers wrote down.
.tst.isolate.stopChildren:{[wds]
    pids: raze .tst.isolate.workerPids each wds;
    pids: pids where .tst.cli.isIntegerText each pids;
    if[0 = count pids; :()];
    each1: {[sig;pid] "kill -", sig, " -- -", pid, " 2>/dev/null; kill -", sig, " -- ", pid, " 2>/dev/null;"};
    cmd: (" " sv each1["TERM"] each pids), " sleep 1; ", (" " sv each1["KILL"] each pids), " true";
    @[system; cmd; {[e] ()}];
 };

.tst.isolate.poolPause: 0.01 0.02 0.04 0.08;
.tst.isolate.poolAvailable:{[] not "1" ~ .tst.isolate.outputWatchInterval[]};

/ Run children with at most `workers` at a time. `source[]` hands out the
/ next job to start as (id; scratch directory; command), or () when there is
/ none to start now; it is asked again whenever a child has ended. `ended`
/ is called with (id; scratch directory) for each child that has ended, in
/ the order they end. Returns 0b when the run was interrupted, with the
/ children stopped.
.tst.isolate.pool:{[workers;source;ended]
    ids: `long$();
    wds: ();
    started: `timestamp$();
    idle: 0;
    checked: .z.p;
    while[1b;
        if[.resq.util.runInterrupted[]; .tst.isolate.stopChildren wds; :0b];
        filling: 1b;
        while[filling and workers > count ids;
            job: source[];
            $[0 = count job;
                filling: 0b;
                [ .tst.isolate.startChild[job 1; job 2];
                  ids,: job 0;
                  wds,: enlist job 1;
                  started,: .z.p ]]];
        if[0 = count ids; :1b];
        / The exit code file is looked for every time round. Whether a child
        / that left none is still there is asked once a second at most.
        thorough: 0D00:00:01 < .z.p - checked;
        if[thorough; checked: .z.p];
        done: where $[thorough;
            .tst.isolate.childEnded'[wds; started];
            {[wd] not () ~ @[key; hsym `$wd, "/rc.txt"; {[e] ()}]} each wds];
        $[count done;
            [ doneIds: ids done;
              doneWds: wds done;
              keep: (til count ids) except done;
              ids: ids keep;
              wds: wds keep;
              started: started keep;
              ended'[doneIds; doneWds];
              idle: 0 ];
            [ @[system; "sleep ", string .tst.isolate.poolPause idle; {[e] ::}];
              idle: (idle + 1) & -1 + count .tst.isolate.poolPause ]];
    ];
 };

/ Every file through the pool. Children end in any order; their rows are
/ collected, and their progress lines printed, strictly in file order, each
/ as soon as it and every file before it has ended. Two runs of one suite
/ print the same thing.
.tst.isolate.runPooled:{[files; timeoutSecs; workers]
    n: count files;
    .tst.isolate.pooled: `files`timeout`next`flushed`wds`done!(
        files; timeoutSecs; 0; 0; n # enlist ""; n # 0b);
    source: {[]
        if[.tst.isolate.shouldHalt[];
            if[.tst.isolate.pooled[`next] < count .tst.isolate.pooled`files;
                .tst.app.executionIncompleteReason: "fail-fast"];
            :()];
        st: .tst.isolate.pooled;
        n: count st`files;
        job: ();
        while[(0 = count job) and (st[`next] < n) and not .tst.isolate.shouldHalt[];
            k: st`next;
            .tst.isolate.pooled[`next]: st[`next]: k + 1;
            wd: @[{[i] .tst.isolate.createScratch[]}; 0; {[err] ""}];
            ready: 0 < count wd;
            if[ready;
                .tst.isolate.resetScratch wd;
                ready: 1b ~ @[.tst.isolate.preparePrivateRerunState; wd; {[err] 0b}]];
            .tst.isolate.pooled[`wds; k]: wd;
            $[ready;
                job: (k; wd; .tst.isolate.processCommand[wd; st[`files] k; st`timeout]);
                / Nothing to start: collectFile reports what went wrong.
                [ .tst.isolate.pooled[`done; k]: 1b; .tst.isolate.flushPooled[] ]]];
        job
    };
    ended: {[k;wd] .tst.isolate.pooled[`done; k]: 1b; .tst.isolate.flushPooled[];};
    finished: .tst.isolate.pool[workers; source; ended];
    if[not finished;
        {[wd] if[count wd; @[.tst.isolate.cleanupScratch; wd; {[err] 0b}]];} each
            .tst.isolate.pooled[`wds] where not (til n) < .tst.isolate.pooled`flushed];
    finished
 };

.tst.isolate.flushPooled:{[]
    n: count .tst.isolate.pooled`files;
    while[(.tst.isolate.pooled[`flushed] < n) and .tst.isolate.pooled[`done] .tst.isolate.pooled`flushed;
        k: .tst.isolate.pooled`flushed;
        .tst.isolate.pooled[`flushed]: k + 1;
        .tst.isolate.upsertRows .tst.isolate.collectFile[
            .tst.isolate.pooled`timeout; n; .tst.isolate.pooled[`wds] k; .tst.isolate.pooled[`files] k; k + 1]];
 };

/ Effective worker count: >= 1, and never more than the number of files.
.tst.isolate.workerCount:{[fileCount]
    requested: "j"$ @[get; `.tst.app.isolateWorkers; 1];
    if[null requested; requested: 1];
    1 | requested & fileCount
 };

.tst.isolate.runFiles:{[files;timeoutSecs;workers]
    n:count files;
    $[(workers > 1) and .tst.isolate.poolAvailable[];
        .tst.isolate.runPooled[files; timeoutSecs; workers];
        / One at a time, or no pool on this machine: groups of `workers`.
        [ fileGroups: workers cut files;
          kGroups: workers cut 1 + til n;
          {[timeoutSecs; n; fg; kg]
              if[.resq.util.runInterrupted[]; :()];
              if[.tst.isolate.shouldHalt[];
                  .tst.app.executionIncompleteReason: "fail-fast";
                  :()];
              .tst.isolate.upsertRows .tst.isolate.runGroup[fg; kg; timeoutSecs; n]
          }[timeoutSecs; n]'[fileGroups; kGroups] ]]
 };

/ Discover, execute, merge, report, and return one granular exit code.
.tst.isolate.runAll:{[paths]
    timeoutSecs: @[get; `.tst.app.isolateTimeout; 300];
    .resq.state.results: .resq.state.emptyResults[];
    .tst.app.baseDir: .tst.projectDir[];
    .tst.app.loadErrors: flip `file`error`type!(`symbol$(); (); `symbol$());
    .tst.app.executionIncompleteReason:"";
    .tst.app.canonicalRunSnapshot:()!();
    .tst.beginRunMetadata[];
    .tst.loadFlakeState[];
    .tst.loadRerunState[];
    .tst.isolate.childInventory:();
    .tst.app.snapshotDeclarations:();
    .tst.app.snapshotInventory:.tst.emptySnapshotInventory 0b;
    .tst.app.benchmarkEnvironment:()!();
    .tst.app.benchmarkAnalysis:.tst.emptyBenchmarkAnalysis 0b;

    files: .tst.selectTestFiles .tst.findTests paths;
    n: count files;
    .tst.app.discoveredFiles: files;
    .tst.isolate.upsertRows .tst.isolate.parentLoadRows[];
    / If every known failure is outside these files, skip the filtered pass.
    .tst.app.lastFailedElsewhere: 0b;
    if[(1b~@[get;`.tst.app.lastFailed;0b]) and (0<n) and not .tst.rerunFilesHaveFailure files;
        .tst.noteLastFailedElsewhere count .tst.app.rerunState`failedTestIds];

    unavailable: 0b;
    if[0 < n;
        unavailable: (not .tst.isolate.probeTimeout .tst.isolate.timeoutExe) or
            (0 = count .tst.isolate.qExe) or
            (0 = count .tst.isolate.mktempExe) or
            (0 = count .tst.isolate.chmodExe) or
            (0 = count .tst.isolate.rmExe) or
            (0 = count .tst.isolate.shExe);
    ];
    if[unavailable;
        msg: "Process isolation requires a working timeout with -k support and q/mktemp/chmod/rm/sh executables.";
        .tst.isolate.print "ERROR: ", msg;
        .tst.isolate.upsertRows enlist .tst.isolate.errorRow[
            `ISOLATION_UNAVAILABLE; "isolation"; msg];
    ];

    if[(not unavailable) and 0 < n;
        workers: .tst.isolate.workerCount n;
        .tst.isolate.print "Running ", string[n], " test file(s) in isolated subprocesses (timeout ",
            string[timeoutSecs], "s each",
            $[workers > 1; ", ", string[workers], " at a time"; ""], ")";
        discoveryRows:count .resq.state.results;
        .tst.isolate.runFiles[files;timeoutSecs;workers];
        / A file can still exist after its failing expectation was renamed.
        / Only the children's first pass decides whether any expectation matched.
        / Parent discovery errors remain in the report. A shard may have matched
        / IDs assigned elsewhere, retained in the child inventory.
        ids:.tst.app.rerunState[`failedTestIds],.tst.rerunStateFiles .tst.app.rerunState;
        if[.tst.lastFailedSelects[] and (0<count ids) and
            (discoveryRows=count .resq.state.results) and (0=count .tst.isolate.childInventory) and
            (not .tst.isolate.shouldHalt[]) and not .resq.util.runInterrupted[];
            .tst.noteLastFailedElsewhere count ids;
            .tst.app.snapshotDeclarations:();
            .tst.isolate.runFiles[files;timeoutSecs;workers]];
    ];

    / An interrupted run writes no report and no state: see .tst.noteInterrupted.
    if[.tst.noteInterrupted[]; :.resq.util.interruptExitCode[]];

    / Child manifests describe the full post-filter inventory of their file,
    / including tests a fail-fast child never reached. Normalize those durable
    / entries back to the parent inventory shape so its final manifest can
    / assign the global file/test/case topology consistently.
    childRows:.tst.eventRows .tst.isolate.childInventory;
    if[count childRows;
        .tst.app.executionInventory:{[row]
            `executionId`testId`caseId`file`suite`description`line`kind`parameters`tags`testShardKey`caseShardKey`shardable!(
                .tst.toString row`executionId;.tst.toString row`testId;
                .tst.toString row`caseId;.tst.toString row`file;
                .tst.toString row`suite;.tst.toString row`description;
                "j"$row`line;`$.tst.toString row`kind;
                $[`parameters in key row;row`parameters;()!()];
                `$string each (),$[`tags in key row;row`tags;()];
                .tst.toString row`testId;
                .tst.toString row`executionId;
                $[`shardable in key row;1b~row`shardable;1b])
        } each childRows];
    unit:@[get;`.tst.app.shardUnit;`file];
    invRows:.tst.eventRows @[get;`.tst.app.executionInventory;{()}];
    unitKeys:$[unit~`file;
        .tst.repoRelativePath each @[get;`.tst.app.allDiscoveredFiles;{()}];
        unit~`test;
          distinct .tst.toString each {x`testShardKey} each invRows;
          distinct .tst.toString each {x`caseShardKey} each invRows];
    selectedUnitKeys:$[unit~`file;
        .tst.repoRelativePath each files;
        unitKeys where @[get;`.tst.app.shardIndex;0j]=
            .tst.shardBucket[;@[get;`.tst.app.shardCount;1j]] each unitKeys];
    .tst.app.shardAllUnitCount:"j"$count unitKeys;
    .tst.app.shardSelectedUnitCount:"j"$count selectedUnitKeys;
    selectedInv:$[unit~`file;invRows;
        invRows where @[get;`.tst.app.shardIndex;0j]=
          .tst.shardBucket[;@[get;`.tst.app.shardCount;1j]] each
            {[u;x]$[u~`test;x`testShardKey;x`caseShardKey]}[unit;] each invRows];
    .tst.app.selectedExecutionIds:distinct .tst.toString each
        {x`executionId} each selectedInv;
    .tst.app.selectedTestCount:"j"$count selectedInv;

    .tst.isolate.dropChildStrict[];
    if[not `file~@[get;`.tst.app.shardUnit;`file];
        .tst.app.emptyShard:(0<count unitKeys) and 0=count selectedUnitKeys];
    .tst.app.expectationsRan: .tst.isolate.executedCount[];
    .tst.isolate.addGlobalStrict[];
    / Isolation children emit raw result rows. Apply evidence and quarantine
    / policy once, after all files have been merged, so the parent has one
    / denominator, one verdict, and one atomic history update.
    .tst.restoreRunPersistenceConfig[];
    .tst.finalizeRerunSelectionMetadata count .resq.state.results;
    .tst.captureCanonicalRunSnapshot[];

    / Keep the parent's discovery-specific exit codes. Quarantine, result
    / rows, plugins and gates are judged by the same finalizer as a normal run.
    noRows:0=count .resq.state.results;
    code:$[any .resq.state.results[`suite] in enlist `FILE_LOAD_ERROR;.resq.EXIT.LOAD_ERROR;
           noRows and 1b~@[get;`.tst.app.emptyShard;0b];.resq.EXIT.PASS;
           0=n;.resq.EXIT.NO_TESTS;
           unavailable;.resq.EXIT.FAIL;
           .resq.EXIT.PASS];
    .tst.runAllPhase.finalizeResults[`isolatedParent;code]
 };

\d .
