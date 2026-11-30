\d .tst

/ One descriptor per option, in the order returned by parseCLI.
/ aliases lists the accepted spellings without dashes. rule gives the value
/ type (enum includes its choices; integer uses config.q's named bounds).
/ target names the setting to write when supplied. Options with multiple
/ effects have explicit handlers in initCLI. Blank targets have no plain write.
/ section and helpOrder place the entry in short help. reference omits a
/ separate help line; internal marks options for the parent/child protocol.
.tst.cli.spec:flip `name`aliases`rule`target`section`helpOrder`help!flip (
    (`perf;"perf performance";`flag;`.tst.app.runPerformance;`reference;0;"");
    (`passOnly;"pass";`flag;`;`common;50;(
        "  -pass                 Suppress resQ framework/report chatter and artifacts;";
        "                        application, test, and q runtime output may remain"));
    (`junit;"junit xml";`flag;`;`reports;10;
        "  -junit | -xunit | -json      Write a report to -outDir (default '.')");
    (`xunit;"xunit";`flag;`;`reference;0;"");
    (`json;"json";`flag;`;`reference;0;"");
    (`noquit;"noquit";`flag;`;`reference;0;"");
    (`exit;"exit";`flag;`;`reference;0;"");
    (`strict;"strict";`flag;`.tst.app.strict;`common;10;(
        "  -strict               Fail on no tests, all-skipped, a test with no assertion,";
        "                        or a must whose condition is an empty list"));
    (`quiet;"quiet";`flag;`.tst.app.quiet;`common;60;
        "  -quiet                Suppress per-file and passing-suite output");
    (`isolate;"isolate";`flag;`.tst.app.isolate;`common;20;(
        "  -isolate              Run each test FILE in its own q process (survives";
        "                        exit/hang/wsfull); -isolateTimeout N caps each file (s)";
        "                        Fault containment only: not a security sandbox"));
    (`coverage;"cov coverage";`flag;`;`reference;0;"");
    (`version;"v version";`flag;`;`footer;10;
        "  -v/--version    Print version");
    (`describe;"desc describe";`flag;`;`common;90;
        "  -desc                 List suites and tests without running them");
    (`failFast;"ff fail-fast";`flag;`.tst.app.failFast;`selection;10;
        "  -ff / -fh             Fail fast / fail hard");
    (`failHard;"fh fail-hard";`flag;`.tst.app.failHard;`reference;0;"");
    (`debug;"debug";`flag;`.resq.DEBUG;`reference;0;"");
    (`interactive;"interactive";`flag;`;`reference;0;"");
    (`qspecCompat;"qspec-compat qspecCompat";`flag;`.tst.app.qspecCompat;`reference;0;"");
    (`qspecDiscovery;"qspec-discovery qspecDiscovery";`flag;`.tst.app.qspecDiscovery;`reference;0;"");
    (`rootLoad;"root-load rootLoad";`flag;`.tst.app.rootLoad;`common;100;(
        "  -root-load            Load test files into the root namespace (no per-file";
        "                        sandbox), for applications that define root globals"));
    (`covStatements;"cov-statements covStatements";`flag;`.tst.coverageStatements;`coverage;10;(
        "  -cov-statements       Measure per-STATEMENT coverage. Without it coverage";
        "                        is function-level only and reports no line data"));
    (`covBranches;"cov-branches covBranches";`flag;`.tst.coverageBranches;`coverage;20;
        "  -cov-branches         Measure if/while/$ conditional edges");
    (`covContexts;"cov-contexts covContexts";`flag;`.tst.coverageContexts;`coverage;30;
        "  -cov-contexts         Attribute hits to stable test IDs (opt-in)");
    (`covAttemptContexts;"cov-attempt-contexts covAttemptContexts";`flag;`.tst.coverageAttemptContexts;`coverage;40;
        "  -cov-attempt-contexts Attribute retry hits to stable attempt IDs");
    (`noLineAnnotations;"no-line-annotations noLineAnnotations";`disable;`.tst.app.expectationLineAnnotations;`reference;0;"");
    (`help;"help usage";`flag;`;`footer;20;
        "  --help          This message");
    (`scaffold;"scaffold";`flag;`.tst.app.scaffold;`reports;70;
        "  -scaffold                    discover: also write missingTests/ stubs");
    (`isolateChild;"isolate-child isolateChild";`flag;`.tst.app.isolateChild;`internal;0;"");
    (`allowPartialLineCoverage;"cov-allow-partial allow-partial-coverage";`flag;`.tst.app.allowPartialLineCoverage;`coverage;120;
        "  -cov-allow-partial    Allow a line gate to use a partial denominator");
    (`randomOrder;"random-order randomOrder";`flag;`.tst.app.randomOrder;`selection;20;
        "  -random-order -seed N Replayable private-PRNG file/suite/test order");
    (`lastFailed;"last-failed lastFailed lf";`flag;`.tst.app.lastFailed;`selection;30;
        "  -last-failed | -failed-first  Select/prioritize tests from stable-ID history");
    (`failedFirst;"failed-first failedFirst";`flag;`.tst.app.failedFirst;`reference;0;"");
    (`strictPlugins;"strict-plugins strictPlugins";`flag;`.tst.app.strictPlugins;`selection;130;
        "  -strict-plugins       Turn observer/reporter failures into run errors");
    (`quarantineNonBlocking;"quarantine-non-blocking quarantineNonBlocking";`flag;`.tst.app.quarantineNonBlocking;`selection;50;
        "  -quarantine-non-blocking  Let active, unexpired quarantines not fail the run");
    (`flakeProposals;"flake-proposals flakeProposals";`flag;`.tst.app.flakeProposalsEnabled;`selection;40;
        "  -flake-proposals       Write suggestions without changing quarantine policy");
    (`snapshotAudit;"snapshot-audit snapshotAudit";`flag;`.tst.app.snapshotAudit;`selection;60;
        "  -snapshot-audit       Write a complete/partial snapshot inventory");
    (`snapshotGate;"snapshot-gate snapshotGate";`flag;`;`selection;70;
        "  -snapshot-gate        Require complete inventory with no missing/obsolete snapshots");
    (`benchmarkGate;"benchmark-gate benchmarkGate";`flag;`;`selection;90;
        "  -benchmark-gate       Fail on significant, practically meaningful regressions");
    (`benchmarkAcceptEnvironment;"benchmark-accept-environment benchmarkAcceptEnvironment";`flag;`.tst.app.benchmarkAcceptEnvironment;`reference;0;"");
    (`noVcs;"no-vcs noVcs";`disable;`.tst.app.vcsProbe;`selection;150;
        "  -no-vcs               Disable repository context discovery");
    (`finalDiffs;"final-diffs finalDiffs";`flag;`.tst.app.finalDiffs;`reports;50;
        "  -final-diffs [-final-diff-limit N]  Repeat bounded diffs in the final report");
    (`isolateTimeout;"isolateTimeout";`positive;`.tst.app.isolateTimeout;`reference;0;"");
    (`isolateWorkers;"isolateWorkers isolate-workers";`positive;`.tst.app.isolateWorkers;`common;30;(
        "  -isolateWorkers N     Run N isolated files at once (default 1); every";
        "                        worker consumes one q runtime/licence allocation"));
    (`maxTestTime;"maxTestTime";`integer;`.tst.app.maxTestTime;`common;40;
        "  -maxTestTime N        Flag a returned test over N ms; cannot preempt hangs");
    (`fuzzLimit;"fuzzLimit fuzz-display-limt fdl";`integer;`.tst.output.fuzzLimit;`reference;0;"");
    (`coverageMin;"cov-min coverage-min";`integer;`.tst.app.coverageMin;`coverage;60;
        "  -cov-min N            Fail the run below N% coverage (0-100)");
    (`coverageFunctionMin;"cov-functions-min";`integer;`.tst.app.coverageFunctionMin;`coverage;70;
        "  -cov-functions-min N  Gate complete function reachability");
    (`coverageLineMin;"cov-lines-min";`integer;`.tst.app.coverageLineMin;`coverage;80;
        "  -cov-lines-min N      Gate measured statements; partial data fails closed");
    (`coverageCompletenessMin;"cov-completeness-min";`integer;`.tst.app.coverageCompletenessMin;`coverage;90;
        "  -cov-completeness-min N  Gate statement instrumentation completeness");
    (`coverageBranchMin;"cov-branches-min";`integer;`.tst.app.coverageBranchMin;`coverage;100;
        "  -cov-branches-min N   Gate branch-edge coverage; partial data fails closed");
    (`coverageBranchCompletenessMin;"cov-branch-completeness-min";`integer;`.tst.app.coverageBranchCompletenessMin;`coverage;110;
        "  -cov-branch-completeness-min N  Gate branch-site instrumentation");
    (`coverageContextMax;"cov-context-max";`integer;`.tst.coverageContextMax;`coverage;50;
        "  -cov-context-max N / -cov-context-entry-max N  Bound attribution memory");
    (`coverageContextEntryMax;"cov-context-entry-max";`integer;`.tst.coverageContextEntryMax;`reference;0;"");
    (`seed;"seed";`integer;`.tst.app.executionSeed;`reference;0;"");
    (`shardIndex;"shard-index shardIndex";`integer;`.tst.app.shardIndex;`selection;100;
        "  -shard-index I -shard-count N  Run zero-based deterministic shard I/N");
    (`shardCount;"shard-count shardCount";`integer;`.tst.app.shardCount;`reference;0;"");
    (`benchmarkAlphaPercent;"benchmark-alpha benchmarkAlphaPercent";`integer;`.tst.app.benchmarkAlphaPercent;`reference;0;"");
    (`benchmarkEffectMin;"benchmark-effect-min benchmarkEffectMin";`integer;`.tst.app.benchmarkEffectMin;`reference;0;"");
    (`benchmarkMinSamples;"benchmark-min-samples benchmarkMinSamples";`integer;`.tst.app.benchmarkMinSamples;`reference;0;"");
    (`coverageInclude;"cov-include";`csv;`.tst.app.coverageInclude;`coverage;140;
        "  -cov-include / -cov-exclude PATS   Comma-separated path filters");
    (`coverageExclude;"cov-exclude";`csv;`.tst.app.coverageExclude;`reference;0;"");
    (`coverageSources;"source coverage-source";`csv;`.tst.app.coverageSources;`coverage;130;
        "  --source PATHS        Source files/directories to inventory (comma-separated)");
    (`outDir;"outDir";`text;`.resq.config.outDir;`reports;60;
        "  -outDir DIR                  Where reports and coverage files go");
    (`exclude;"exclude";`csv;`.tst.app.excludeSpecs;`reference;0;"");
    (`only;"only";`csv;`.tst.app.runSpecs;`common;70;
        "  -only PAT / -exclude PAT     Filter suites by title glob");
    (`tag;"tag";`tags;`.tst.app.tagFilter;`common;80;
        "  -tag T / -exclude-tag T      Filter suites by #tag");
    (`excludeTag;"exclude-tag";`tags;`.tst.app.excludeTagFilter;`reference;0;"");
    (`stateFile;"state-file stateFile";`text;`.tst.app.stateFile;`reference;0;"");
    (`pluginFiles;"plugin plugins";`csv;`.tst.app.pluginFiles;`selection;120;
        "  -plugin FILES         Load trusted comma-separated plugin files");
    (`shardUnit;"shard-unit shardUnit";`enum`file`test`case;`.tst.app.shardUnit;`selection;110;
        "  -shard-unit file|test|case      Select the shard boundary (default file)");
    (`flakeHistoryFile;"flake-history flakeHistoryFile";`text;`.tst.app.flakeHistoryFile;`reference;0;"");
    (`quarantineFile;"quarantine-file quarantineFile";`text;`.tst.app.quarantineFile;`reference;0;"");
    (`flakeProposalFile;"flake-proposal-file flakeProposalFile";`text;`.tst.app.flakeProposalFile;`reference;0;"");
    (`benchmarkBaseline;"benchmark-baseline benchmarkBaseline";`text;`;`selection;80;
        "  -benchmark-baseline FILE  Compare perf samples with a versioned baseline");
    (`flakeEvidenceMin;"flake-evidence-min flakeEvidenceMin";`integer;`.tst.app.flakeEvidenceMin;`reference;0;"");
    (`flakeFailureMin;"flake-failure-min flakeFailureMin";`integer;`.tst.app.flakeFailureMin;`reference;0;"");
    (`flakeWindow;"flake-window flakeWindow";`positive;`.tst.app.flakeWindow;`reference;0;"");
    (`reportProfile;"report-profile reportProfile";`enum`full`results`telemetry;`.tst.app.reportProfile;`reports;40;(
        "  -report-profile full|results|telemetry  JSON evidence profile (default full)";
        "                        Sharding and release qualification require full"));
    (`labels;"labels label-json";`labels;`;`selection;140;
        "  -labels JSON          Add bounded string labels (CLI overrides env/config)");
    (`finalDiffLimit;"final-diff-limit finalDiffLimit";`integer;`.tst.app.finalDiffLimit;`reference;0;"");
    (`junitNames;"junit-names junitNames";`enum`resq`qspec;`.tst.app.junitNames;`reports;20;(
        "  -junit-names resq|qspec  JUnit test names: suite classname (default) or";
        "                        qspec's \"should ...\" names (bin/qspec's default)"));
    (`xunitFormat;"xunit-format xunitFormat";`enum`xunit2`qspec;`.tst.app.xunitFormat;`reports;30;(
        "  -xunit-format xunit2|qspec  -xunit schema: xUnit.net v2 (default) or qspec's";
        "                        own test-suite/test-case file (bin/qspec's default)"));
    (`mutationTests;"tests mutation-tests";`csv;`.tst.app.mutationTests;`mutation;10;
        "  -tests PATHS          Test files or directories to run (default tests/)");
    (`mutators;"mutators";`text;`.tst.app.mutators;`mutation;30;(
        "  -mutators LIST        Comma-separated: arithmetic, comparison, logical,";
        "                        keyword, constant, condition, statement (default all)"));
    (`mutationSince;"since";`text;`.tst.app.mutationSince;`mutation;20;
        "  -since REV            Only mutate lines changed since a git revision");
    (`mutationPlan;"mutation-plan mutationPlan";`text;`;`internal;0;"");
    (`mutationMin;"mutation-min mutationMin";`percent;`.tst.app.mutationMin;`mutation;50;
        "  -mutation-min N       Exit 1 when the mutation score is below N% (0-100)");
    (`maxMutants;"max-mutants maxMutants";`positive;`.tst.app.maxMutants;`mutation;40;
        "  -max-mutants N        Run an even sample of at most N mutants"));
.tst.cli.spec:update aliases:" " vs/: aliases,kind:{first (),x} each rule,
    choices:{1_(),x} each rule from .tst.cli.spec;
/ The commands an option has an effect in; an empty list is every command.
/ An option given to a command that never reads it was accepted and ignored,
/ gates included: `resq test -mutation-min 100` exited 0, and so did
/ `resq mutate -cov-min 100 -snapshot-gate -junit`, which wrote no JUnit file.
.tst.cli.mutateOnly:`mutationTests`mutators`mutationSince`mutationMin`maxMutants;
.tst.cli.notForMutate:(exec name from .tst.cli.spec where section=`coverage),
    `coverage`covStatements`covBranches`covContexts`covAttemptContexts`coverageContextEntryMax`coverageExclude,
    `snapshotGate`snapshotAudit`benchmarkGate`benchmarkBaseline`benchmarkAcceptEnvironment,
    `benchmarkAlphaPercent`benchmarkEffectMin`benchmarkMinSamples,
    `junit`xunit`junitNames`xunitFormat`shardIndex`shardCount`shardUnit`describe;
.tst.cli.spec:update modes:{[option]
        $[option in .tst.cli.mutateOnly;enlist `mutate;
          option=`scaffold;enlist `discover;
          option in .tst.cli.notForMutate;`test`cover`watch`discover;
          `symbol$()]} each name from .tst.cli.spec;
.tst.cli.modesByName:(.tst.cli.spec`name)!.tst.cli.spec`modes;

/ The message for the first option that this command does not read, or "".
.tst.cli.misplacedOption:{[mode;names;tokens]
    allowed:.tst.cli.modesByName names;
    bad:where {[mode;modes] (0<count modes) and not mode in modes}[mode] each allowed;
    if[0=count bad;:""];
    at:first bad;
    commands:"`resq ",/:(string allowed at),\:"`";
    listed:$[1=count commands;first commands;(", " sv -1 _ commands)," and ",last commands];
    "Option ",(tokens at)," has no effect on `resq ",string[mode],"`. It applies to ",listed,"."
 };

.tst.cli.specNames:.tst.cli.spec`name;
.tst.cli.flagNames:exec name from .tst.cli.spec where kind in `flag`disable;
.tst.cli.numericNames:exec name from .tst.cli.spec where kind in `integer`positive`percent;
.tst.cli.listNames:(exec name from .tst.cli.spec where kind in `csv`tags),`mutators;
.tst.cli.enumSpecs:select from .tst.cli.spec where kind=`enum;
.tst.cli.assignments:select from .tst.cli.spec where not null target;

/ Use config bounds where the CLI has the same contract. Positive and percent
/ rules cover CLI-only options and the stricter CLI minimum for flake-window.
.tst.cli.numericBounds:{[spec]
    sharedNames: exec name from spec where kind=`integer;
    bounds: select name, minimum, maximum from .tst.configIntegerRules where name in sharedNames;
    if[count[bounds] <> count sharedNames; '"cli option missing configuration integer bounds"];
    standalone: select name, minimum:"j"$kind=`positive, maximum:?[`percent=kind;100;0W]
        from spec where kind in `positive`percent;
    `name xkey bounds,standalone
 } .tst.cli.spec;
.tst.cli.aliasLookup: raze {[row]
    tokens: raze {("-",x; "--",x)} each row`aliases;
    ([]token:tokens; name:count[tokens]#row`name)
 } each .tst.cli.spec;
.tst.cli.optionTokens: .tst.cli.aliasLookup`token;
.tst.cli.optionNames: .tst.cli.aliasLookup`name;
if[(count .tst.cli.specNames)<>count distinct .tst.cli.specNames;'"duplicate CLI option name"];
if[(count .tst.cli.optionTokens)<>count distinct .tst.cli.optionTokens;'"duplicate CLI alias"];

.tst.cli.emptyOptions:{[]
    .tst.cli.specNames!{$[x in `flag`disable;0b;""]} each .tst.cli.spec`kind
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
/ boolean; list options accumulate across occurrences; scalar options use the
/ last occurrence (last duplicate wins).
.tst.cli.resolveOption:{[occNames; occPositions; valuePositions; values; numericPositions; numericValues; name]
    matches: where occNames = name;
    if[name in .tst.cli.flagNames; :0 < count matches];
    if[0 = count matches; :""];
    if[name in .tst.cli.listNames;
        :"," sv {(),x} each values valuePositions ? occPositions matches];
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
    index:.tst.cli.optionTokens ? name;
    if[(index=count .tst.cli.optionTokens) or .tst.cli.optionNames[index] in .tst.cli.flagNames; :enlist token];
    (name; (eq + 1) _ token)
 };

.tst.cli.enumError:{[options;shardCount]
    specs:.tst.cli.enumSpecs;
    i:0;
    while[i<count specs;
        row:specs i;
        raw:options row`name;
        profile:row[`name]~`reportProfile;
        if[profile and 0=count raw;
            raw:.tst.toString @[get;`.tst.app.reportProfile;`full]];
        choices:string each row`choices;
        if[(profile or 0<count raw) and not (lower raw) in choices;
            :(first row`aliases)," must be one of: ",", " sv choices];
        if[profile and (shardCount>1) and not "full"~lower raw;
            :"sharded runs require report-profile full"];
        i+:1];
    ""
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
    valuePositions: optionPositions where not occurrenceNames in .tst.cli.flagNames;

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
    / 9223372036854775807 is q's infinity, not a number an isolated child can
    / be handed: it reads -seed 0W and refuses it.
    nullIntegers: where (null numericValues) or numericValues in 0W -0W;
    if[count nullIntegers;
        badIndex: first nullIntegers;
        numericValuePositions: valuePositions where numericMask;
        :.tst.cli.error "Invalid integer for ",
            preTokens[numericValuePositions badIndex], ": ", numericTexts badIndex];

    bounds:.tst.cli.numericBounds ([]name:`symbol$numericOptionNames);
    invalidRanges:where (numericValues<bounds`minimum) or numericValues>bounds`maximum;
    if[count invalidRanges;
        badIndex:first invalidRanges;
        numericValuePositions:valuePositions where numericMask;
        low:bounds[badIndex;`minimum];
        high:bounds[badIndex;`maximum];
        requirement:$[high<>0W;"between ",string[low]," and ",string high;
            low=1;"> 0";">= ",string low];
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
    / The half that is not on the command line is the one in force, as for
    / the flake window above: resq.json may hold it.
    shardIndex:$[10h=type options`shardIndex;"j"$@[get;`.tst.app.shardIndex;0j];"j"$options`shardIndex];
    shardCount:$[10h=type options`shardCount;"j"$@[get;`.tst.app.shardCount;1j];"j"$options`shardCount];
    if[shardIndex>=shardCount;
        :.tst.cli.error "shard-index must be less than shard-count"];
    enumProblem:.tst.cli.enumError[options;shardCount];
    if[count enumProblem;:.tst.cli.error enumProblem];
    if[0<count options`labels;
        parsedLabels:.tst.parseLabelJson options`labels;
        if[not parsedLabels`ok;
            :.tst.cli.error "Invalid labels: ",parsedLabels`error];
        options[`labels]:parsedLabels`labels];

    positionalPositions: allPositions where
        (not isOption) and
        not allPositions in consumedPositions;
    parsedMode: .tst.parseModeArgs (preTokens positionalPositions), postTokens;
    misplaced:.tst.cli.misplacedOption[parsedMode`mode;occurrenceNames;preTokens optionPositions];
    if[count misplaced;:.tst.cli.error misplaced];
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
    specsList: specsList where {[s] $[99h = type s; `title in key s; 0b]} each specsList;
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
        {[e] if[$[99h = type e; `desc in key e; 0b]; -1 "      - ", .tst.toString e`desc]} each exsList;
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

.tst.cli.helpLines:{[sectionName]
    entries:select from .tst.cli.spec where section=sectionName;
    raze {$[10h=type x; enlist x; x]} each (`helpOrder xasc entries)`help
 };

/ Short help includes the common options for each mode and points at the full
/ reference. Grouped spellings share a single help entry.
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
        "COMMON OPTIONS"),
        .tst.cli.helpLines[`common],(
        "  -- PATH ...           Treat what follows as paths, even with a leading dash";
        "                        (spelled -paths when invoking q resq.q directly)";
        "  -args ...             Everything after -args is left for the application";
        "                        (.resq.appArgs, .z.x); resQ does not parse it"),
        .tst.cli.helpLines[`selection],(
        "";
        "REPORTS"),
        .tst.cli.helpLines[`reports],(
        "";
        "COVERAGE";
        "  Coverage cannot run with -isolate; use separate correctness/coverage lanes"),
        .tst.cli.helpLines[`coverage],(
        "";
        "MUTATION";
        "  resq mutate src/a.q [src/b.q:10-40 ...]   Files, directories or line ranges"),
        .tst.cli.helpLines[`mutation],(
        "  -isolateWorkers N     Run N mutants at once; -json writes mutation-report.json";
        "";
        "EXIT CODES";
        "  0 pass   1 failure   3 no test files   4 load error";
        ""),
        .tst.cli.helpLines[`footer],(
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
    
.tst.cli.expandTags:{[s]
    / Title tags carry a leading # while programmatic tags can be bare.
    raze {[t] name:string t;t,$["#"=first name;`$1_name;`$"#",name]} each `$"," vs s
 };

.tst.cli.applyOption:{[row;option]
    kind:row`kind;
    if[kind in `flag`disable;
        if[option;row[`target] set kind~`flag];
        :()];
    if[0=count option;:()];
    row[`target] set $[kind~`csv;"," vs option;
        kind~`enum;`$lower option;
        kind~`tags;.tst.cli.expandTags option;
        option];
 };

initCLI:{[parsed]
    / Apply normalized options, never reparse .z.x. Absent settings keep the
    / value supplied by config or by the embedding application.
    options:parsed`options;
    writes:.tst.cli.assignments;
    .tst.cli.applyOption'[writes;options writes`name];
    reportNames:`junit`xunit`json;
    .tst.app.reportFormats:reportNames where options reportNames;
    / An option that switches another setting on does it as its key in
    / resq.json does: one handler for both.
    {[options;name] if[1b~options name;.tst.configHandlers[name] 1b]}[options] each `passOnly`snapshotGate`benchmarkGate;
    if[options`junit;.resq.config.fmt:`junit;.tst.app.xmlOutput:1b];
    if[options`xunit;.resq.config.fmt:`xunit;.tst.app.xmlOutput:1b];
    if[options`json;.resq.config.fmt:`json;.tst.app.xmlOutput:0b];
    .tst.app.exitImmediately:1b~options`exit;
    if[options`noquit;.tst.app.exit:0b];
    if[options`exit;.tst.app.exit:1b];
    if[count options`benchmarkBaseline;.tst.configHandlers[`benchmarkBaseline] options`benchmarkBaseline];
    if[99h=type options`labels;.tst.configHandlers[`labels] options`labels];
    if[count options`mutationPlan;
        if[not .tst.mutate.startChild[`.tst.mutate.child;options`mutationPlan];
            -2 "resQ ERROR: unreadable mutation plan: ",options`mutationPlan;
            exit 1]];

    / A CLI threshold of zero explicitly requests measurement. Config thresholds
    / enable the corresponding mode when positive.
    functionThresholds:`coverageMin`coverageFunctionMin;
    lineThresholds:`coverageLineMin`coverageCompletenessMin;
    branchThresholds:`coverageBranchMin`coverageBranchCompletenessMin;
    requested:{[opts;names]
        (any 10h<>type each opts names) or any 0<@[get;;0] each ` sv/: `.tst.app,/:names
        }[options;];
    if[requested lineThresholds;.tst.coverageStatements:1b];
    if[requested branchThresholds;.tst.coverageBranches:1b];
    if[options`covAttemptContexts;.tst.coverageContexts:1b];
    .tst.app.runCoverage:options[`coverage] or (requested functionThresholds) or
        (0<count options`coverageSources) or
        any 1b~/:@[get;;0b] each `.tst.coverageStatements`.tst.coverageBranches`.tst.coverageContexts;

    / Version check
    if[options`version; @[{-1 x;}; "resQ version ", .resq.VERSION; {[e] ::}]; exit 0];

    / Help is checked before anything that could load tests or write artifacts.
    / `resq --help | head` closes the pipe before the text is out: that is
    / the reader having read enough, not an error to print a q trace for.
    if[options`help; @[.tst.printUsage; ::; {[e] ::}]; exit 0];

    if[options`describe;.tst.app.describeOnly:1b;.tst.output.mode:`describe];
 };
\d .
