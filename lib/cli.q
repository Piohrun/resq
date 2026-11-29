\d .tst

/ Authoritative CLI option schema. Aliases are stored as strings so unknown
/ user input is never interned as a symbol. Every alias accepts both -x and --x.
/ NOTE: `help` carries no "h" alias. q itself claims -h and errors with '-h before
/ the script ever sees .z.x, so a short form cannot be honoured here -- bin/resq
/ rewrites -h to --help before exec'ing q.
/ `isolateChild` is INTERNAL: the parent sets it on each child it launches so the
/ child marks where its own report begins (see .tst.isolatedReportSentinel).
/ Deliberately a flag rather than an environment variable -- a variable is
/ inherited by every process the child then spawns, and a test that launches a
/ nested resQ run would have had the marker appear in output it asserts on.
/ Not listed in printUsage; it is a protocol detail, not a user option.
/ `mutationPlan` is INTERNAL in the same way: `resq mutate` passes it to the
/ children it starts (see lib/mutate.q).
.tst.cli.specNames:`perf`passOnly`junit`xunit`json`noquit`exit`strict`quiet`isolate`coverage`version`describe`failFast`failHard`debug`interactive`qspecCompat`qspecDiscovery`rootLoad`covStatements`covBranches`covContexts`covAttemptContexts`noLineAnnotations`help`scaffold`isolateChild`allowPartialLineCoverage`randomOrder`lastFailed`failedFirst`strictPlugins`quarantineNonBlocking`flakeProposals`snapshotAudit`snapshotGate`benchmarkGate`benchmarkAcceptEnvironment`noVcs`finalDiffs`isolateTimeout`isolateWorkers`maxTestTime`fuzzLimit`coverageMin`coverageFunctionMin`coverageLineMin`coverageCompletenessMin`coverageBranchMin`coverageBranchCompletenessMin`coverageContextMax`coverageContextEntryMax`seed`shardIndex`shardCount`benchmarkAlphaPercent`benchmarkEffectMin`benchmarkMinSamples`coverageInclude`coverageExclude`coverageSources`outDir`exclude`only`tag`excludeTag`stateFile`pluginFiles`shardUnit`flakeHistoryFile`quarantineFile`flakeProposalFile`benchmarkBaseline`flakeEvidenceMin`flakeFailureMin`flakeWindow`reportProfile`labels`finalDiffLimit`junitNames`xunitFormat`mutationTests`mutators`mutationSince`mutationPlan`mutationMin`maxMutants;
.tst.cli.specAliases:(("perf";"performance");enlist "pass";("junit";"xml");enlist "xunit";enlist "json";enlist "noquit";enlist "exit";enlist "strict";enlist "quiet";enlist "isolate";("cov";"coverage");("v";"version");("desc";"describe");("ff";"fail-fast");("fh";"fail-hard");enlist "debug";enlist "interactive";("qspec-compat";"qspecCompat");("qspec-discovery";"qspecDiscovery");("root-load";"rootLoad");("cov-statements";"covStatements");("cov-branches";"covBranches");("cov-contexts";"covContexts");("cov-attempt-contexts";"covAttemptContexts");("no-line-annotations";"noLineAnnotations");("help";"usage");enlist "scaffold";("isolate-child";"isolateChild");("cov-allow-partial";"allow-partial-coverage");("random-order";"randomOrder");("last-failed";"lastFailed";"lf");("failed-first";"failedFirst");("strict-plugins";"strictPlugins");("quarantine-non-blocking";"quarantineNonBlocking");("flake-proposals";"flakeProposals");("snapshot-audit";"snapshotAudit");("snapshot-gate";"snapshotGate");("benchmark-gate";"benchmarkGate");("benchmark-accept-environment";"benchmarkAcceptEnvironment");("no-vcs";"noVcs");("final-diffs";"finalDiffs");enlist "isolateTimeout";("isolateWorkers";"isolate-workers");enlist "maxTestTime";("fuzzLimit";"fuzz-display-limt";"fdl");("cov-min";"coverage-min");enlist "cov-functions-min";enlist "cov-lines-min";enlist "cov-completeness-min";enlist "cov-branches-min";enlist "cov-branch-completeness-min";enlist "cov-context-max";enlist "cov-context-entry-max";enlist "seed";("shard-index";"shardIndex");("shard-count";"shardCount");("benchmark-alpha";"benchmarkAlphaPercent");("benchmark-effect-min";"benchmarkEffectMin");("benchmark-min-samples";"benchmarkMinSamples");enlist "cov-include";enlist "cov-exclude";("source";"coverage-source");enlist "outDir";enlist "exclude";enlist "only";enlist "tag";enlist "exclude-tag";("state-file";"stateFile");("plugin";"plugins");("shard-unit";"shardUnit");("flake-history";"flakeHistoryFile");("quarantine-file";"quarantineFile");("flake-proposal-file";"flakeProposalFile");("benchmark-baseline";"benchmarkBaseline");("flake-evidence-min";"flakeEvidenceMin");("flake-failure-min";"flakeFailureMin");("flake-window";"flakeWindow");("report-profile";"reportProfile");("labels";"label-json");("final-diff-limit";"finalDiffLimit");("junit-names";"junitNames");("xunit-format";"xunitFormat");("tests";"mutation-tests");enlist "mutators";enlist "since";("mutation-plan";"mutationPlan");("mutation-min";"mutationMin");("max-mutants";"maxMutants"));
.tst.cli.specKinds:(41 # `flag), 47 # `value;
.tst.cli.numericNames: `isolateTimeout`isolateWorkers`maxTestTime`fuzzLimit`coverageMin`coverageFunctionMin`coverageLineMin`coverageCompletenessMin`coverageBranchMin`coverageBranchCompletenessMin`coverageContextMax`coverageContextEntryMax`seed`shardIndex`shardCount`benchmarkAlphaPercent`benchmarkEffectMin`benchmarkMinSamples`flakeEvidenceMin`flakeFailureMin`flakeWindow`finalDiffLimit`mutationMin`maxMutants;
.tst.cli.percentNames:`coverageMin`coverageFunctionMin`coverageLineMin`coverageCompletenessMin`coverageBranchMin`coverageBranchCompletenessMin`benchmarkAlphaPercent`benchmarkEffectMin`mutationMin;

/ The three spec lists are positionally coupled; refuse to load if an edit to
/ one of them ever leaves them misaligned (a silent mislabel otherwise).
if[not (count .tst.cli.specNames) = count .tst.cli.specAliases;
    '"cli option schema mismatch: specNames vs specAliases"];
if[not (count .tst.cli.specNames) = count .tst.cli.specKinds;
    '"cli option schema mismatch: specNames vs specKinds"];
if[not all .tst.cli.numericNames in .tst.cli.specNames;
    '"cli option schema mismatch: numericNames not in specNames"];

.tst.cli.expandAliases:{[aliases]
    raze {("-",x; "--",x)} each aliases
 };

.tst.cli.optionTokens:raze .tst.cli.expandAliases each .tst.cli.specAliases;
.tst.cli.optionNames:raze {[name; aliases] (2 * count aliases) # enlist name}'[.tst.cli.specNames; .tst.cli.specAliases];
.tst.cli.optionKinds:raze {[kind; aliases] (2 * count aliases) # enlist kind}'[.tst.cli.specKinds; .tst.cli.specAliases];

.tst.cli.emptyOptions:{[]
    .tst.cli.specNames!
        {$[x ~ `flag; 0b; ""]} each .tst.cli.specKinds
 };

.tst.cli.error:{[message]
    `ok`error`mode`args`options!(
        0b;
        message;
        `test;
        ();
        .tst.cli.emptyOptions[])
 };

.tst.cli.startsDash:{[token]
    (1 < count token) and "-" = first token
 };

.tst.cli.isIntegerText:{[text]
    if[not 10h = abs type text; :0b];
    if[0 = count text; :0b];
    body: $[first[text] in "+-"; 1 _ text; text];
    (0 < count body) and all body in "0123456789"
 };

/ Resolve one canonical option from its occurrences. Flags normalize to a
/ boolean; value options use the last occurrence (last duplicate wins).
.tst.cli.resolveOption:{[occNames; occPositions; valuePositions; values; numericPositions; numericValues; name]
    matches: where occNames = name;
    kind: .tst.cli.specKinds .tst.cli.specNames ? name;
    if[kind ~ `flag; :0 < count matches];
    if[0 = count matches; :""];
    chosenPosition: occPositions last matches;
    if[chosenPosition in numericPositions;
        :numericValues numericPositions ? chosenPosition];
    values valuePositions ? chosenPosition
 };

/ qutil's option parser, which qspec scripts are written against, also accepts
/ --name=value. Split that spelling for a known value option; any other token
/ containing "=" is left for the unknown-option check.
.tst.cli.splitInlineValue:{[token]
    if[not .tst.cli.startsDash token; :enlist token];
    eq: token ? "=";
    if[eq >= count token; :enlist token];
    name: eq # token;
    if[not `value ~ .tst.cli.optionKinds .tst.cli.optionTokens ? name; :enlist token];
    (name; (eq + 1) _ token)
 };

/ Parse command-line tokens once into normalized options, mode, and positionals.
/ This is a bounded CLI state analysis: option/value positions are derived
/ vectorially, so values can never leak into positional dispatch.
.tst.parseCLI:{[args]
    / `-args` ends resQ's own options. What follows belongs to the application
    / under test, which reads it from .z.x (q cannot rewrite .z.x) or from
    / .resq.appArgs. Nothing after it is parsed, validated or treated as a path.
    appArgsAt: where {any x ~/: ("-args";"--args")} each args;
    .resq.appArgs: $[count appArgsAt; (1 + first appArgsAt) _ args; ()];
    if[count appArgsAt; args: (first appArgsAt) # args];
    / q rejects a bare "--" on its own command line ('- invalid) before this
    / script runs, so bin/resq passes the separator as -paths. Both spellings
    / mean the same here.
    separatorPositions: where {any x ~/: ("--";"-paths";"--paths")} each args;
    separator: $[count separatorPositions; first separatorPositions; count args];
    preTokens: raze .tst.cli.splitInlineValue each separator # args;
    postTokens: $[separator < count args; (separator + 1) _ args; ()];
    / q's native `\l -name.q` treats the leading dash as syntax. Preserve the
    / user's relative path semantics while making the downstream load safe.
    cliCwd: system "cd";
    postTokens: {[cwd; x]
        $[.tst.cli.startsDash x; cwd, "/", x; x]
    }[cliCwd;] each postTokens;

    tokenIndexes: .tst.cli.optionTokens ? preTokens;
    isOption: tokenIndexes < count .tst.cli.optionTokens;
    optionPositions: where isOption;
    occurrenceNames: .tst.cli.optionNames tokenIndexes optionPositions;
    occurrenceKinds: .tst.cli.optionKinds tokenIndexes optionPositions;
    valuePositions: optionPositions where occurrenceKinds = `value;

    missingPositions: valuePositions where valuePositions >= -1 + count preTokens;
    if[count missingPositions;
        badPosition: first missingPositions;
        :.tst.cli.error "Missing value for ", preTokens badPosition];

    values: preTokens 1 + valuePositions;
    emptyValues: where 0 = count each values;
    if[count emptyValues;
        badIndex: first emptyValues;
        :.tst.cli.error "Empty value for ", preTokens valuePositions badIndex];

    nextIndexes: .tst.cli.optionTokens ? values;
    nextIsOption: nextIndexes < count .tst.cli.optionTokens;
    if[any nextIsOption;
        badIndex: first where nextIsOption;
        :.tst.cli.error "Missing value for ", preTokens[valuePositions badIndex],
            "; next token is option ", values badIndex];

    valueNames: .tst.cli.optionNames tokenIndexes valuePositions;
    dashValues: .tst.cli.startsDash each values;
    signedNumeric: (valueNames in .tst.cli.numericNames) and
        .tst.cli.isIntegerText each values;
    invalidDash: where dashValues and not signedNumeric;
    if[count invalidDash;
        badIndex: first invalidDash;
        :.tst.cli.error "Missing value for ", preTokens[valuePositions badIndex],
            "; next token looks like option ", values badIndex];

    consumedPositions: 1 + valuePositions;
    allPositions: til count preTokens;
    unknownPositions: where
        (.tst.cli.startsDash each preTokens) and
        (not isOption) and
        not allPositions in consumedPositions;
    if[count unknownPositions;
        :.tst.cli.error "Unknown option: ", preTokens first unknownPositions];

    numericMask: valueNames in .tst.cli.numericNames;
    numericTexts: values where numericMask;
    numericOptionNames: valueNames where numericMask;
    invalidIntegers: where not .tst.cli.isIntegerText each numericTexts;
    if[count invalidIntegers;
        badIndex: first invalidIntegers;
        numericValuePositions: valuePositions where numericMask;
        :.tst.cli.error "Invalid integer for ",
            preTokens[numericValuePositions badIndex], ": ", numericTexts badIndex];

    numericValues: {"J"$x} each numericTexts;
    nullIntegers: where null numericValues;
    if[count nullIntegers;
        badIndex: first nullIntegers;
        numericValuePositions: valuePositions where numericMask;
        :.tst.cli.error "Invalid integer for ",
            preTokens[numericValuePositions badIndex], ": ", numericTexts badIndex];

    invalidRanges: where
        (numericValues < 0) or
        ((numericOptionNames = `isolateTimeout) and numericValues = 0) or
        ((numericOptionNames in `isolateWorkers`shardCount`coverageContextMax`coverageContextEntryMax`maxMutants) and numericValues = 0) or
        ((numericOptionNames in `flakeEvidenceMin`benchmarkMinSamples) and numericValues < 2) or
        ((numericOptionNames = `benchmarkAlphaPercent) and numericValues = 0) or
        ((numericOptionNames in `flakeFailureMin`flakeWindow) and numericValues = 0) or
        ((numericOptionNames in .tst.cli.percentNames) and numericValues > 100);
    if[count invalidRanges;
        badIndex: first invalidRanges;
        numericValuePositions: valuePositions where numericMask;
        requirement: $[numericOptionNames[badIndex] in `isolateTimeout`isolateWorkers`shardCount`coverageContextMax`coverageContextEntryMax`flakeFailureMin`flakeWindow`maxMutants; "> 0";
                       numericOptionNames[badIndex] in `flakeEvidenceMin`benchmarkMinSamples; ">= 2";
                       numericOptionNames[badIndex]~`benchmarkAlphaPercent; "between 1 and 100";
                       numericOptionNames[badIndex] in .tst.cli.percentNames; "between 0 and 100";
                       ">= 0"];
        :.tst.cli.error "Value must be ", requirement, " for ",
            preTokens[numericValuePositions badIndex], ": ", numericTexts badIndex];

    numericValuePositions: valuePositions where numericMask;
    optionValues:
        .tst.cli.resolveOption[
            occurrenceNames;
            optionPositions;
            valuePositions;
            values;
            numericValuePositions;
            numericValues;] each .tst.cli.specNames;
    options: .tst.cli.specNames ! optionValues;

    if[(1b ~ options`exit) and 1b ~ options`noquit;
        :.tst.cli.error "Options -exit and -noquit cannot be used together"];
    if[(1b~options`lastFailed) and 1b~options`failedFirst;
        :.tst.cli.error "Options -last-failed and -failed-first cannot be used together"];
    effectiveEvidence:$[10h=type options`flakeEvidenceMin;
        "j"$@[get;`.tst.app.flakeEvidenceMin;3j];"j"$options`flakeEvidenceMin];
    effectiveWindow:$[10h=type options`flakeWindow;
        "j"$@[get;`.tst.app.flakeWindow;20j];"j"$options`flakeWindow];
    if[effectiveWindow<effectiveEvidence;
        :.tst.cli.error "flake-window must be greater than or equal to flake-evidence-min"];
    shardIndex:$[10h=type options`shardIndex;0j;"j"$options`shardIndex];
    shardCount:$[10h=type options`shardCount;1j;"j"$options`shardCount];
    if[shardIndex>=shardCount;
        :.tst.cli.error "shard-index must be less than shard-count"];
    shardUnit:$[0=count options`shardUnit;"file";lower options`shardUnit];
    if[not shardUnit in ("file";"test";"case");
        :.tst.cli.error "shard-unit must be one of: file, test, case"];
    reportProfile:$[0=count options`reportProfile;
        lower .tst.toString @[get;`.tst.app.reportProfile;`full];
        lower options`reportProfile];
    if[not reportProfile in ("full";"results";"telemetry");
        :.tst.cli.error "report-profile must be one of: full, results, telemetry"];
    if[(shardCount>1) and not ("full"~reportProfile);
        :.tst.cli.error "sharded runs require report-profile full"];
    if[(0<count options`junitNames) and not (lower options`junitNames) in ("resq";"qspec");
        :.tst.cli.error "junit-names must be one of: resq, qspec"];
    if[(0<count options`xunitFormat) and not (lower options`xunitFormat) in ("xunit2";"qspec");
        :.tst.cli.error "xunit-format must be one of: xunit2, qspec"];
    if[0<count options`labels;
        parsedLabels:.tst.parseLabelJson options`labels;
        if[not parsedLabels`ok;
            :.tst.cli.error "Invalid labels: ",parsedLabels`error];
        options[`labels]:parsedLabels`labels];

    positionalPositions: allPositions where
        (not isOption) and
        not allPositions in consumedPositions;
    parsedMode: .tst.parseModeArgs (preTokens positionalPositions), postTokens;
    `ok`error`mode`args`options!(
        1b;
        "";
        parsedMode`mode;
        parsedMode`args;
        options)
 };

/ Describe-only reporter. Installed as the `.resq.report` hook (replacing the
/ text reporter) when -desc/-describe is set, so the normal summary path -- which
/ consumes the EMPTY results table and prints "( passed, failed, ...)" garbage in
/ describe mode -- is bypassed entirely. In describe mode runDiscoveredSpecs
/ leaves specs UNEXECUTED and stores them in .tst.app.results, so we list from
/ there (the `results` arg, the .resq.state.results table, is empty by design).
.tst.describeReport:{[results]
    specs: $[`results in key `.tst.app; .tst.app.results; ()];
    specsList: $[98h = type specs;
                 {[tbl; idx] tbl idx}[specs] each til count specs;
                 specs];
    / Keep only genuine spec dicts (skip any synthetic/empty entries).
    specsList: specsList where {[s] (99h = type s) and `title in key s} each specsList;
    nSuites: count specsList;
    nTests: sum {[s] $[`expectations in key s; count s`expectations; 0]} each specsList;
    -1 "";
    -1 "Discovered ", string[nSuites], " suite(s), ", string[nTests], " test(s):";
    -1 "----------------------------------------------------------------------";
    {[s]
        -1 "  ", .tst.toString s`title;
        exs: $[`expectations in key s; s`expectations; ()];
        exsList: $[98h = type exs;
                   {[tbl; idx] tbl idx}[exs] each til count exs;
                   exs];
        {[e] if[(99h = type e) and `desc in key e; -1 "      - ", .tst.toString e`desc]} each exsList;
    } each specsList;
    -1 "----------------------------------------------------------------------";
    / Nothing ran, so there is no report to write. Asked for one, the run
    / wrote none and did not say so: a pipeline then found no file.
    wanted: (),@[get; `.tst.app.reportFormats; {`symbol$()}];
    wanted: wanted where wanted in `json`junit`xunit`xml;
    if[count wanted;
        -1 "NOTE: -desc lists the tests without running them; no ",
            ("/" sv string wanted), " report is written."];
 };

/ Usage text. Kept deliberately short: it lists the flags a user reaches for
/ without docs and points at API_REFERENCE.md for the full set, rather than
/ drifting into a second, staler copy of that table.
printUsage:{[]
    {-1 x;} each (
        "resQ ", .resq.VERSION, " - testing, benchmarking and discovery for kdb+/q";
        "";
        "USAGE";
        "  resq <mode> [paths...] [options]";
        "";
        "MODES";
        "  test <paths>          Run tests (default when no mode is given)";
        "  cover <paths>         Run tests with coverage (LCOV + HTML)";
        "  discover <src> <tst>  Report source functions not referenced by tests;";
        "                        writes coverage_report.html to -outDir";
        "  watch <dirs>          Re-run affected tests on file change";
        "  mutate <source>       Plant small bugs in functions and report the ones";
        "                        no test notices (see MUTATION below)";
        "";
        "COMMON OPTIONS";
        "  -strict               Fail on no tests, all-skipped, a test with no assertion,";
        "                        or a must whose condition is an empty list";
        "  -isolate              Run each test FILE in its own q process (survives";
        "                        exit/hang/wsfull); -isolateTimeout N caps each file (s)";
        "                        Fault containment only: not a security sandbox";
        "  -isolateWorkers N     Run N isolated files at once (default 1); every";
        "                        worker consumes one q runtime/licence allocation";
        "  -maxTestTime N        Flag a returned test over N ms; cannot preempt hangs";
        "  -pass                 Suppress resQ framework/report chatter and artifacts;";
        "                        application, test, and q runtime output may remain";
        "  -quiet                Suppress per-file and passing-suite output";
        "  -only PAT / -exclude PAT     Filter suites by title glob";
        "  -tag T / -exclude-tag T      Filter suites by #tag";
        "  -desc                 List suites and tests without running them";
        "  -root-load            Load test files into the root namespace (no per-file";
        "                        sandbox), for applications that define root globals";
        "  -- PATH ...           Treat what follows as paths, even with a leading dash";
        "                        (spelled -paths when invoking q resq.q directly)";
        "  -args ...             Everything after -args is left for the application";
        "                        (.resq.appArgs, .z.x); resQ does not parse it";
        "  -ff / -fh             Fail fast / fail hard";
        "  -random-order -seed N Replayable private-PRNG file/suite/test order";
        "  -last-failed | -failed-first  Select/prioritize tests from stable-ID history";
        "  -flake-proposals       Write suggestions without changing quarantine policy";
        "  -quarantine-non-blocking  Let active, unexpired quarantines not fail the run";
        "  -snapshot-audit       Write a complete/partial snapshot inventory";
        "  -snapshot-gate        Require complete inventory with no missing/obsolete snapshots";
        "  -benchmark-baseline FILE  Compare perf samples with a versioned baseline";
        "  -benchmark-gate       Fail on significant, practically meaningful regressions";
        "  -shard-index I -shard-count N  Run zero-based deterministic shard I/N";
        "  -shard-unit file|test|case      Select the shard boundary (default file)";
        "  -plugin FILES         Load trusted comma-separated plugin files";
        "  -strict-plugins       Turn observer/reporter failures into run errors";
        "  -labels JSON          Add bounded string labels (CLI overrides env/config)";
        "  -no-vcs               Disable repository context discovery";
        "";
        "REPORTS";
        "  -junit | -xunit | -json      Write a report to -outDir (default '.')";
        "  -junit-names resq|qspec  JUnit test names: suite classname (default) or";
        "                        qspec's \"should ...\" names (bin/qspec's default)";
        "  -xunit-format xunit2|qspec  -xunit schema: xUnit.net v2 (default) or qspec's";
        "                        own test-suite/test-case file (bin/qspec's default)";
        "  -report-profile full|results|telemetry  JSON evidence profile (default full)";
        "                        Sharding and release qualification require full";
        "  -final-diffs [-final-diff-limit N]  Repeat bounded diffs in the final report";
        "  -outDir DIR                  Where reports and coverage files go";
        "  -scaffold                    discover: also write missingTests/ stubs";
        "";
        "COVERAGE";
        "  Coverage cannot run with -isolate; use separate correctness/coverage lanes";
        "  -cov-statements       Measure per-STATEMENT coverage. Without it coverage";
        "                        is function-level only and reports no line data";
        "  -cov-branches         Measure if/while/$ conditional edges";
        "  -cov-contexts         Attribute hits to stable test IDs (opt-in)";
        "  -cov-attempt-contexts Attribute retry hits to stable attempt IDs";
        "  -cov-context-max N / -cov-context-entry-max N  Bound attribution memory";
        "  -cov-min N            Fail the run below N% coverage (0-100)";
        "  -cov-functions-min N  Gate complete function reachability";
        "  -cov-lines-min N      Gate measured statements; partial data fails closed";
        "  -cov-completeness-min N  Gate statement instrumentation completeness";
        "  -cov-branches-min N   Gate branch-edge coverage; partial data fails closed";
        "  -cov-branch-completeness-min N  Gate branch-site instrumentation";
        "  -cov-allow-partial    Allow a line gate to use a partial denominator";
        "  --source PATHS        Source files/directories to inventory (comma-separated)";
        "  -cov-include / -cov-exclude PATS   Comma-separated path filters";
        "";
        "MUTATION";
        "  resq mutate src/a.q [src/b.q:10-40 ...]   Files, directories or line ranges";
        "  -tests PATHS          Test files or directories to run (default tests/)";
        "  -since REV            Only mutate lines changed since a git revision";
        "  -mutators LIST        Comma-separated: arithmetic, comparison, logical,";
        "                        keyword, constant, condition, statement (default all)";
        "  -max-mutants N        Run an even sample of at most N mutants";
        "  -mutation-min N       Exit 1 when the mutation score is below N% (0-100)";
        "  -isolateWorkers N     Run N mutants at once; -json writes mutation-report.json";
        "";
        "EXIT CODES";
        "  0 pass   1 failure   3 no test files   4 load error";
        "";
        "  -v/--version    Print version";
        "  --help          This message";
        "";
        "Full reference: docs/API_REFERENCE.md");
 };

validModes:`test`cover`discover`watch`mutate;

parseModeArgs:{[args]
    mode:`test;
    rest: args;
    if[0 < count args;
        cmd: `$first args;
        if[cmd in .tst.validModes;
            mode: cmd;
            rest: 1 _ args;
        ];
    ];
    `mode`args!(mode; rest)
 };
    
initCLI:{[parsed]
    / Apply only normalized values from parseCLI; .z.x is never reparsed here.
    options: parsed`options;
    reportNames: `junit`xunit`json;
    .tst.app.reportFormats: reportNames where options reportNames;
    if[options`debug; .resq.DEBUG: 1b];
    if[options`perf; .tst.app.runPerformance: 1b];
    / qspec's -pass means "run and return the status, but print no result".
    / quiet also suppresses loading/audit chatter; initReporting installs a
    / no-op reporter so summaries and file reporters are suppressed as well.
    if[options`passOnly; .tst.app.passOnly: 1b; .tst.app.quiet: 1b];
    if[options`junit; .resq.config.fmt: `junit; .tst.app.xmlOutput: 1b];
    / -xunit used to force outDir to "test-results", so it alone wrote to a
    / SUBDIRECTORY while -junit and -json wrote to outDir itself. That was
    / undocumented -- every doc promises outDir/test-results.xml (default ".")
    / -- and made the reporters inconsistent for no stated reason. An explicit
    / -outDir still wins for all three (applied below).
    if[options`xunit; .resq.config.fmt: `xunit; .tst.app.xmlOutput: 1b];
    if[options`json; .resq.config.fmt: `json; .tst.app.xmlOutput: 0b];
    .tst.app.exitImmediately: 1b ~ options`exit;
    if[options`noquit; .tst.app.exit: 0b];
    if[options`exit; .tst.app.exit: 1b; .tst.app.exitImmediately: 1b];
    if[options`strict; .tst.app.strict: 1b];
    / Restore qspec's musteq (`=`) and mustne (`<>`) semantics so an unported
    / qspec suite runs unchanged. See docs/MIGRATION.md.
    if[options`qspecCompat; .tst.app.qspecCompat: 1b];
    / qspec's loader takes every *.q file under a directory argument; resQ's
    / default takes test_*.q and *_test.q. bin/qspec passes this so an
    / existing qspec tree is found without renaming its files.
    if[options`qspecDiscovery; .tst.app.qspecDiscovery: 1b];
    / Load test files into the root namespace instead of a per-file sandbox.
    / Application code that returns to root with `\d .` defines its globals
    / there, and a sandboxed test cannot reach them by bare name.
    if[options`rootLoad; .tst.app.rootLoad: 1b];
    / Statement-level coverage rewrites function bodies at load time, so it is
    / opt-in: see docs/COVERAGE.md for what it costs and what it buys.
    if[options`covStatements; .tst.coverageStatements: 1b];
    if[options`covBranches;
        .tst.coverageBranches:1b;
        .tst.app.runCoverage:1b];
    if[options`covContexts;.tst.coverageContexts:1b];
    if[options`covAttemptContexts;
        .tst.coverageAttemptContexts:1b;
        .tst.coverageContexts:1b];
    if[options`allowPartialLineCoverage; .tst.app.allowPartialLineCoverage: 1b];
    if[options`noLineAnnotations; .tst.app.expectationLineAnnotations: 0b];
    if[options`quiet; .tst.app.quiet: 1b];
    if[options`randomOrder; .tst.app.randomOrder: 1b];
    if[not 10h=type options`seed; .tst.app.executionSeed: "j"$options`seed];
    if[options`lastFailed; .tst.app.lastFailed: 1b];
    if[options`failedFirst; .tst.app.failedFirst: 1b];
    if[options`strictPlugins; .tst.app.strictPlugins:1b];
    if[options`quarantineNonBlocking;.tst.app.quarantineNonBlocking:1b];
    if[options`flakeProposals;.tst.app.flakeProposalsEnabled:1b];
    if[options`snapshotAudit;.tst.app.snapshotAudit:1b];
    if[options`snapshotGate;.tst.app.snapshotGate:1b;.tst.app.snapshotAudit:1b];
    if[options`benchmarkGate;.tst.app.benchmarkGate:1b;.tst.app.runPerformance:1b];
    if[options`benchmarkAcceptEnvironment;.tst.app.benchmarkAcceptEnvironment:1b];
    if[0<count options`pluginFiles;.tst.app.pluginFiles:"," vs options`pluginFiles];
    if[0<count options`stateFile; .tst.app.stateFile: options`stateFile];
    if[not 10h=type options`shardIndex; .tst.app.shardIndex:"j"$options`shardIndex];
    if[not 10h=type options`shardCount; .tst.app.shardCount:"j"$options`shardCount];
    if[0<count options`shardUnit;.tst.app.shardUnit:`$lower options`shardUnit];
    if[0<count options`reportProfile;.tst.app.reportProfile:`$lower options`reportProfile];
    if[0<count options`junitNames;.tst.app.junitNames:`$lower options`junitNames];
    if[0<count options`xunitFormat;.tst.app.xunitFormat:`$lower options`xunitFormat];
    if[options`noVcs;.tst.app.vcsProbe:0b];
    if[options`finalDiffs;.tst.app.finalDiffs:1b];
    if[not 10h=type options`finalDiffLimit;
        .tst.app.finalDiffLimit:"j"$options`finalDiffLimit];
    if[99h=type options`labels;
        .tst.app.labels:.tst.mergeLabels[.tst.app.labels;options`labels]];
    if[0<count options`flakeHistoryFile;.tst.app.flakeHistoryFile:options`flakeHistoryFile];
    if[0<count options`quarantineFile;.tst.app.quarantineFile:options`quarantineFile];
    if[0<count options`flakeProposalFile;.tst.app.flakeProposalFile:options`flakeProposalFile];
    if[not 10h=type options`flakeEvidenceMin;.tst.app.flakeEvidenceMin:"j"$options`flakeEvidenceMin];
    if[not 10h=type options`flakeFailureMin;.tst.app.flakeFailureMin:"j"$options`flakeFailureMin];
    if[not 10h=type options`flakeWindow;.tst.app.flakeWindow:"j"$options`flakeWindow];
    if[0<count options`benchmarkBaseline;
        .tst.app.benchmarkBaseline:options`benchmarkBaseline;
        .tst.app.runPerformance:1b];
    if[not 10h=type options`benchmarkAlphaPercent;
        .tst.app.benchmarkAlphaPercent:"j"$options`benchmarkAlphaPercent];
    if[not 10h=type options`benchmarkEffectMin;
        .tst.app.benchmarkEffectMin:"j"$options`benchmarkEffectMin];
    if[not 10h=type options`benchmarkMinSamples;
        .tst.app.benchmarkMinSamples:"j"$options`benchmarkMinSamples];

    / Process-isolation mode: each discovered test FILE runs in its own q
    / subprocess (see lib/isolate.q). -isolateTimeout sets the per-FILE wall
    / clock cap in seconds (default 300), enforced via the `timeout` binary.
    / -isolateWorkers N runs N files at once. Default 1 (strictly sequential), so
    / the reliability path everyone already relies on is unchanged unless asked.
    if[options`isolate; .tst.app.isolate: 1b];
    if[options`isolateChild; .tst.app.isolateChild: 1b];
    if[0 < count options`isolateTimeout;
        .tst.app.isolateTimeout: options`isolateTimeout];
    if[0 < count options`isolateWorkers;
        .tst.app.isolateWorkers: options`isolateWorkers];
    if[0 < count options`maxTestTime;
        .tst.app.maxTestTime: options`maxTestTime];
    if[0 < count options`fuzzLimit;
        .tst.output.fuzzLimit: options`fuzzLimit];

    / Mutation testing (lib/mutate.q). A plan marks this process as one of the
    / children `resq mutate` starts; the rest configure the parent.
    if[0 < count options`mutationPlan;
        if[not .tst.mutate.startChild[`.tst.mutate.child; options`mutationPlan];
            -2 "resQ ERROR: unreadable mutation plan: ", options`mutationPlan;
            exit 1]];
    if[0 < count options`mutationTests; .tst.app.mutationTests: "," vs options`mutationTests];
    if[0 < count options`mutators; .tst.app.mutators: options`mutators];
    if[0 < count options`mutationSince; .tst.app.mutationSince: options`mutationSince];
    if[not 10h = type options`mutationMin; .tst.app.mutationMin: "j"$options`mutationMin];
    if[not 10h = type options`maxMutants; .tst.app.maxMutants: "j"$options`maxMutants];

    / Coverage Support
    .tst.app.runCoverage: 0b;
    if[options`coverage; .tst.app.runCoverage: 1b];
    if[1b~@[get;`.tst.coverageStatements;0b]; .tst.app.runCoverage: 1b];
    if[options`covBranches;.tst.app.runCoverage:1b];
    if[1b~@[get;`.tst.coverageBranches;0b];.tst.app.runCoverage:1b];
    if[(options`covContexts) or options`covAttemptContexts;
        .tst.app.runCoverage:1b];
    if[1b~@[get;`.tst.coverageContexts;0b];.tst.app.runCoverage:1b];
    if[not 10h = type options`coverageMin;
        .tst.app.coverageMin: options`coverageMin;
        .tst.app.runCoverage: 1b];
    if[0 < @[get; `.tst.app.coverageMin; 0]; .tst.app.runCoverage: 1b];
    / Any coverage threshold set in resq.json turns coverage (and its matching
    / instrumentation mode) on, as its CLI flag does.
    if[0 < @[get; `.tst.app.coverageFunctionMin; 0]; .tst.app.runCoverage: 1b];
    if[any 0 < @[get;;0] each `.tst.app.coverageLineMin`.tst.app.coverageCompletenessMin;
        .tst.coverageStatements: 1b;
        .tst.app.runCoverage: 1b];
    if[any 0 < @[get;;0] each `.tst.app.coverageBranchMin`.tst.app.coverageBranchCompletenessMin;
        .tst.coverageBranches: 1b;
        .tst.app.runCoverage: 1b];
    if[not 10h=type options`coverageFunctionMin;
        .tst.app.coverageFunctionMin:options`coverageFunctionMin;
        .tst.app.runCoverage:1b];
    if[not 10h=type options`coverageLineMin;
        .tst.app.coverageLineMin:options`coverageLineMin;
        .tst.coverageStatements:1b;
        .tst.app.runCoverage:1b];
    if[not 10h=type options`coverageCompletenessMin;
        .tst.app.coverageCompletenessMin:options`coverageCompletenessMin;
        .tst.coverageStatements:1b;
        .tst.app.runCoverage:1b];
    if[not 10h=type options`coverageBranchMin;
        .tst.app.coverageBranchMin:options`coverageBranchMin;
        .tst.coverageBranches:1b;
        .tst.app.runCoverage:1b];
    if[not 10h=type options`coverageBranchCompletenessMin;
        .tst.app.coverageBranchCompletenessMin:options`coverageBranchCompletenessMin;
        .tst.coverageBranches:1b;
        .tst.app.runCoverage:1b];
    if[not 10h=type options`coverageContextMax;
        .tst.coverageContextMax:"j"$options`coverageContextMax];
    if[not 10h=type options`coverageContextEntryMax;
        .tst.coverageContextEntryMax:"j"$options`coverageContextEntryMax];
    
    / Coverage include/exclude filters.
    if[0 < count options`coverageInclude;
        .tst.app.coverageInclude: "," vs options`coverageInclude];
    if[0 < count options`coverageExclude;
        .tst.app.coverageExclude: "," vs options`coverageExclude];
    if[0 < count options`coverageSources;
        .tst.app.coverageSources: "," vs options`coverageSources;
        .tst.app.runCoverage: 1b];

    / Version check
    if[options`version; @[{-1 x;}; "resQ version ", .resq.VERSION; {[e] ::}]; exit 0];

    / Help is checked before anything that could load tests or write artifacts.
    / `resq --help | head` closes the pipe before the text is out: that is
    / the reader having read enough, not an error to print a q trace for.
    if[options`help; @[.tst.printUsage; ::; {[e] ::}]; exit 0];

    / discover mode writes a test scaffold only when asked. Generating files into
    / the caller's tree is not what "scan and report" implies, and it used to
    / happen with no flag and no prompt.
    if[options`scaffold; .tst.app.scaffold: 1b];

    if[0 < count options`outDir;
        .resq.config.outDir: options`outDir];
    
    if[options`describe; .tst.app.describeOnly: 1b; .tst.output.mode: `describe];
    
    if[options`failFast; .tst.app.failFast: 1b];
    if[options`failHard; .tst.app.failHard: 1b];
    
    / runSpecs / excludeSpecs are TITLE glob patterns matched with `like` in
    / runner.q's filterSpecs (`spec[`title] like pattern`). `like` requires a
    / STRING pattern -- a symbol pattern raises 'type -- so these must be lists
    / of strings, not symbols (cf. tests/test_runner.q which sets `enlist "a*"`).
    if[0 < count options`exclude;
        .tst.app.excludeSpecs: "," vs options`exclude];
    if[0 < count options`only;
        .tst.app.runSpecs: "," vs options`only];

    / Tag-based filtering. Tags are matched by `in` against spec[`tags] in
    / runner.q's filterSpecs. The DSL (ui.q) stores a title tag WITH its leading
    / "#" (e.g. "describe ... #fast" -> `#fast), while config/programmatic tags
    / use the bare symbol (`fast). A user typing `-tag fast` means either, so we
    / expand each entry to BOTH the bare and "#"-prefixed symbol; `in` then
    / matches whichever form the suite actually carries.
    tagExpand: {[s] raze {[t] s: string t; t, $["#" = first s; `$1 _ s; `$"#", s]} each `$"," vs s};
    if[0 < count options`tag;
        .tst.app.tagFilter: tagExpand options`tag];
    if[0 < count options`excludeTag;
        .tst.app.excludeTagFilter: tagExpand options`excludeTag];
 };
\d .
