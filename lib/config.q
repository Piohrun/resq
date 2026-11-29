\d .tst

/ Configuration file support
/ Loads settings from resq.json at project root

/ Default configuration
defaultConfig:`fmt`outDir`describeOnly`xmlOutput`runPerformance`excludeSpecs`runSpecs`passOnly`exit`strict`fuzzLimit`failFast`failHard`pollutionGuard`maxTestTime`reportLimit`reportListLimit`qNamespaceExports`expectationLineAnnotations`diffLargeTableThreshold`diffHugeTableThreshold`testFilePatterns`qspecCompat`covStatements`coverageMin`coverageFunctionMin`coverageLineMin`coverageCompletenessMin`allowPartialLineCoverage`coverageSources`randomOrder`seed`lastFailed`failedFirst`stateFile`shardIndex`shardCount`strictPlugins`pluginFiles`covBranches`coverageBranchMin`coverageBranchCompletenessMin`covContexts`covAttemptContexts`coverageContextMax`coverageContextEntryMax`shardUnit`quarantineNonBlocking`flakeProposals`flakeHistoryFile`quarantineFile`flakeProposalFile`flakeEvidenceMin`flakeFailureMin`flakeWindow`snapshotAudit`snapshotGate`benchmarkBaseline`benchmarkGate`benchmarkAcceptEnvironment`benchmarkAlphaPercent`benchmarkEffectMin`benchmarkMinSamples`reportProfile`labels`vcsProbe!(`text;".";0b;0b;0b;();();0b;1b;0b;100;0b;0b;1b;0;50000;1000;0b;1b;1000;10000;("test_*.q"; "*_test.q");0b;0b;0;0;0;0;0b;();0b;0j;0b;0b;".resq/last-run.json";0j;1j;0b;();0b;0;0;0b;0b;10000j;250000j;`file;0b;0b;".resq/flake-history.json";".resq/quarantine.json";".resq/quarantine-proposals.json";3j;2j;20j;0b;0b;"";0b;0b;5j;5j;5j;`full;()!();1b)
defaultConfig:defaultConfig,`finalDiffs`finalDiffLimit!(0b;4000);
defaultConfig:defaultConfig,enlist[`rootLoad]!enlist 0b;
defaultConfig:defaultConfig,enlist[`watchLoaders]!enlist ();

.tst.LABEL_MAX_COUNT:32j;
.tst.LABEL_MAX_KEY:64j;
.tst.LABEL_MAX_VALUE:256j;
.tst.LABEL_MAX_TOTAL:4096j;
.tst.standardLabelKeys:("environment";"service";"deploymentId";"artifactDigest";
    "cluster";"region";"hostGroup");

.tst.labelSkipWhitespace:{[text;start]
    i:start;
    while[(i<count text) and text[i] in " \t\r\n";i+:1];
    i
 };

.tst.labelScanString:{[text;start;allowEscapes]
    if[(start>=count text) or not "\""=text start;
        :`ok`error`next`value!(0b;"expected JSON string";start;"")];
    i:start+1;escaped:0b;
    while[i<count text;
        ch:text i;
        wasEscaped:escaped;
        if[wasEscaped;escaped:0b;i+:1];
        if[not wasEscaped;
            if[ch="\\";
                if[not allowEscapes;
                    :`ok`error`next`value!(0b;"label keys must not contain JSON escapes";i;"")];
                escaped:1b;i+:1];
            if[(not escaped) and ch="\"";
                :`ok`error`next`value!(1b;"";i+1;(i-(start+1))#(start+1)_text)];
            if[(not escaped) and ("i"$ch)<32;
                :`ok`error`next`value!(0b;"label strings must not contain control characters";i;"")];
            if[not escaped;i+:1]
        ];
    ];
    `ok`error`next`value!(0b;"unterminated JSON string";i;"")
 };

.tst.validLabelKey:{[keyText]
    if[not 10h=type keyText;:0b];
    if[(0=count keyText) or count[keyText]>.tst.LABEL_MAX_KEY;:0b];
    letters:"abcdefghijklmnopqrstuvwxyzABCDEFGHIJKLMNOPQRSTUVWXYZ";
    allowed:letters,"0123456789_.-";
    if[not first[keyText] in letters;:0b];
    if[not all keyText in allowed;:0b];
    if[(keyText like "resq.*") or (keyText like "vcs.*") or
       (keyText like "ci.*") or keyText like "__*";:0b];
    1b
 };

/ Lexically validate the flat string-to-string JSON object before .j.k can
/ intern object keys. Invalid/oversized hostile input therefore causes no
/ symbol-table growth; only at most 32 already-valid keys reach the decoder.
.tst.preflightLabelJson:{[raw]
    text:.tst.toString raw;
    fail:{[message] `ok`error`labelKeys!(0b;message;())};
    if[count[text]>.tst.LABEL_MAX_TOTAL;:fail "labels JSON exceeds 4096 bytes"];
    i:.tst.labelSkipWhitespace[text;0];
    if[(i>=count text) or not "{"=text i;:fail "labels must be a JSON object"];
    i:.tst.labelSkipWhitespace[text;i+1];
    labelKeys:();
    if[(i<count text) and "}"=text i;
        i:.tst.labelSkipWhitespace[text;i+1];
        if[i=count text;:`ok`error`labelKeys!(1b;"";labelKeys)]];
    while[i<count text;
        scanned:.tst.labelScanString[text;i;0b];
        if[not scanned`ok;:fail scanned`error];
        keyText:scanned`value;
        if[not .tst.validLabelKey keyText;
            :fail "invalid label key: ",keyText];
        if[any keyText~/:labelKeys;:fail "duplicate label key: ",keyText];
        labelKeys,:enlist keyText;
        if[count[labelKeys]>.tst.LABEL_MAX_COUNT;:fail "labels exceed maximum count 32"];
        i:.tst.labelSkipWhitespace[text;scanned`next];
        if[(i>=count text) or not ":"=text i;:fail "expected ':' after label key"];
        i:.tst.labelSkipWhitespace[text;i+1];
        scanned:.tst.labelScanString[text;i;1b];
        if[not scanned`ok;:fail "label values must be JSON strings"];
        i:.tst.labelSkipWhitespace[text;scanned`next];
        if[i>=count text;:fail "unterminated labels object"];
        delimiter:text i;
        if[","=delimiter;i:.tst.labelSkipWhitespace[text;i+1]];
        if["}"=delimiter;
            i:.tst.labelSkipWhitespace[text;i+1];
            if[not i=count text;:fail "unexpected content after labels object"];
            :`ok`error`labelKeys!(1b;"";labelKeys)];
        if[not delimiter in ",}";:fail "expected ',' or '}' after label value"];
    ];
    fail "unterminated labels object"
 };

.tst.validLabels:{[labels]
    if[not 99h=type labels;:0b];
    if[0=count labels;:1b];
    names:.tst.toString each key labels;
    if[count[names]>.tst.LABEL_MAX_COUNT;:0b];
    if[not all .tst.validLabelKey each names;:0b];
    vals:{[d;k]d k}[labels;] each key labels;
    if[not all 10h=type each vals;:0b];
    if[any (count each vals)>.tst.LABEL_MAX_VALUE;:0b];
    ((sum (count each names))+(sum (count each vals)))<=.tst.LABEL_MAX_TOTAL
 };

.tst.normalizeLabels:{[labels]
    if[not .tst.validLabels labels;:()!()];
    order:iasc .tst.toString each key labels;
    (key[labels] order)!value[labels] order
 };

.tst.parseLabelJson:{[raw]
    checked:.tst.preflightLabelJson raw;
    if[not checked`ok;:`ok`error`labels!(0b;checked`error;()!())];
    decoded:@[{[text](0b;.j.k text)};.tst.toString raw;{[err](1b;err)}];
    if[first decoded;:`ok`error`labels!(0b;"invalid labels JSON: ",.tst.toString last decoded;()!())];
    labels:last decoded;
    if[not .tst.validLabels labels;
        :`ok`error`labels!(0b;"labels require at most 32 string values of at most 256 bytes";()!())];
    `ok`error`labels!(1b;"";.tst.normalizeLabels labels)
 };

.tst.mergeLabels:{[base;overlay]
    left:$[.tst.validLabels base;base;()!()];
    right:$[.tst.validLabels overlay;overlay;()!()];
    .tst.normalizeLabels left,right
 };

.tst.applyEnvironmentLabels:{[]
    raw:getenv `RESQ_LABELS_JSON;
    if[0=count raw;:""];
    parsed:.tst.parseLabelJson raw;
    if[not parsed`ok;:parsed`error];
    .tst.app.labels:.tst.mergeLabels[.tst.app.labels;parsed`labels];
    ""
 };

.tst.readConfigLines:{[handle] read0 handle};

/ Inspect and read as one trapped operation. `key` distinguishes a regular file
/ (hsym atom), directory (symbol list), and a missing path (empty general list).
.tst.readConfigSource:{[handle]
    info:key handle;
    if[()~info; :`state`value!(`missing;())];
    if[11h=type info;
        :`state`value!(`error;"path is a directory, not a regular file")];
    if[not -11h=type info;
        :`state`value!(`error;"path is not a regular file")];
    lines:.tst.readConfigLines handle;
    if[not 0h=type lines;
        :`state`value!(`error;"config reader returned a malformed value")];
    if[not all 10h=type each lines;
        :`state`value!(`error;"config reader returned non-text content")];
    `state`value!(`ok;lines)
 };

/ JSON numbers are decoded by .j.k as floats. They are trustworthy as integer
/ spellings only through IEEE-754's exact-integer boundary. Larger execution
/ seeds remain available through strict decimal strings.
.tst.CONFIG_JSON_SAFE_INTEGER_MAX:"J"$"9007199254740991";
.tst.CONFIG_SPEC_MAX_COUNT:256j;
.tst.CONFIG_SPEC_MAX_LENGTH:1024j;
/ Normalize and validate integer fields from the same ordered list of bounds.
.tst.configIntegerRules:flip `name`minimum`maximum!flip (
    (`fuzzLimit;0;0W);
    (`maxTestTime;0;0W);
    (`reportLimit;0;0W);
    (`reportListLimit;0;0W);
    (`diffLargeTableThreshold;0;0W);
    (`diffHugeTableThreshold;0;0W);
    (`coverageMin;0;100);
    (`coverageFunctionMin;0;100);
    (`coverageLineMin;0;100);
    (`coverageCompletenessMin;0;100);
    (`coverageBranchMin;0;100);
    (`coverageBranchCompletenessMin;0;100);
    (`coverageContextMax;1;0W);
    (`coverageContextEntryMax;1;0W);
    (`seed;0;0W);
    (`shardIndex;0;0W);
    (`shardCount;1;0W);
    (`flakeEvidenceMin;2;0W);
    (`flakeFailureMin;1;0W);
    (`flakeWindow;0;0W);
    (`benchmarkAlphaPercent;1;100);
    (`benchmarkEffectMin;0;100);
    (`benchmarkMinSamples;2;0W);
    (`finalDiffLimit;0;0W));
.tst.configIntegerNames:.tst.configIntegerRules`name;

.tst.configDecimalSyntax:{[text]
    if[not 10h=type text;:0b];
    if[0=count text;:0b];
    body:$[(first text) in "+-";1_text;text];
    if[0=count body;:0b];
    all body in "0123456789"
 };

.tst.parseConfigSeedText:{[raw]
    if[not .tst.configDecimalSyntax raw;:raw];
    parsed:"J"$raw;
    if[(null parsed) or parsed in (0W;-0W);:raw];
    if[parsed<0;:raw];
    parsed
 };

.tst.configJsonSkipValue:{[text;start]
    i:.tst.labelSkipWhitespace[text;start];
    if[i>=count text;:i];
    ch:text i;
    if[ch="\"";
        scanned:.tst.labelScanString[text;i;1b];
        :$[scanned`ok;scanned`next;i]];
    if[ch in "[{";
        stack:enlist ch;
        i+:1;
        inString:0b;escaped:0b;
        while[(i<count text) and count stack;
            ch:text i;
            wasInString:inString;
            if[wasInString;
                $[escaped;escaped:0b;
                  ch="\\";escaped:1b;
                  ch="\"";inString:0b;
                  ::];
                i+:1];
            if[not wasInString;
                if[ch="\"";inString:1b;i+:1];
                if[not inString;
                    if[ch in "[{";stack,:ch;i+:1];
                    if[ch in "]}";stack:-1_stack;i+:1];
                    if[not ch in "[]{}";i+:1]]];
        ];
        :i];
    while[(i<count text) and not text[i] in ",}";i+:1];
    i
 };

/ Recover an exactly-spelled top-level JSON seed at the one boundary where
/ .j.k rounds 2^53-1 upward. Other values still come from the JSON decoder.
.tst.exactJsonNumericSeed:{[text]
    missing:`found`seed!(0b;0j);
    i:.tst.labelSkipWhitespace[text;0];
    if[(i>=count text) or not text[i]="{";:missing];
    i:.tst.labelSkipWhitespace[text;i+1];
    answer:missing;
    while[(i<count text) and not text[i]="}";
        keyScan:.tst.labelScanString[text;i;1b];
        if[not keyScan`ok;:missing];
        i:.tst.labelSkipWhitespace[text;keyScan`next];
        if[(i>=count text) or not text[i]=":";:missing];
        valueStart:.tst.labelSkipWhitespace[text;i+1];
        valueEnd:.tst.configJsonSkipValue[text;valueStart];
        tokenEnd:valueEnd;
        while[(tokenEnd>valueStart) and text[tokenEnd-1] in " \t\r\n";tokenEnd-:1];
        token:(tokenEnd-valueStart)#valueStart _ text;
        if[((keyScan`value)~"seed") and .tst.configDecimalSyntax token;
            parsed:"J"$token;
            if[not null parsed;
                if[not parsed in (0W;-0W);
                    if[parsed>=0;
                        if[parsed<=.tst.CONFIG_JSON_SAFE_INTEGER_MAX;
                            answer:`found`seed!(1b;parsed)]]]]];
        i:.tst.labelSkipWhitespace[text;valueEnd];
        if[(i<count text) and text[i]=",";i:.tst.labelSkipWhitespace[text;i+1]];
    ];
    answer
 };

.tst.normalizeConfigIntegerValue:{[setting;raw]
    if[(setting~`seed) and 10h=type raw;:.tst.parseConfigSeedText raw];
    if[not -9h=type raw;:raw];
    if[(null raw) or raw in (0w;-0w);:raw];
    if[raw<>floor raw;:raw];
    parsed:"j"$raw;
    if[(parsed in (0W;-0W)) or abs[parsed]>.tst.CONFIG_JSON_SAFE_INTEGER_MAX;:raw];
    parsed
 };

/ Spec filters stay as strings: config input is untrusted and must never grow
/ the process symbol table. The validator below enforces the public bounds.
.tst.normalizeConfigSpecPatterns:{[patterns]
    $[10h=type patterns;"," vs patterns;
      -11h=type patterns;enlist string patterns;
      11h=type patterns;string each patterns;
      0h=type patterns;{$[10h=type x;x;-11h=type x;string x;x]} each patterns;
      patterns]
 };

.tst.validConfigSpecPatterns:{[patterns]
    if[not 0h=type patterns;:0b];
    if[count[patterns]>.tst.CONFIG_SPEC_MAX_COUNT;:0b];
    if[not all {10h=type x} each patterns;:0b];
    all (count each patterns) within (0;.tst.CONFIG_SPEC_MAX_LENGTH)
 };

/ Pure value-layer normalization shared by file loading, validation, and
/ application. It returns a new dictionary and never weakens an invalid value
/ into a default; rejected values remain visible to validation diagnostics.
/ Merge each converted value. Single-key documents may have a typed value
/ vector that cannot accept the new type through indexed assignment.
.tst.normalizeConfigDocument:{[cfg]
    if[(type cfg) in -20 20h;cfg:(enlist key cfg)!enlist value cfg];
    if[not 99h=type cfg;:cfg];
    integerNames:.tst.configIntegerNames inter key cfg;
    if[count integerNames;
        integerValues:{[doc;setting]
            .tst.normalizeConfigIntegerValue[setting;doc setting]}[cfg;] each integerNames;
        cfg:cfg,integerNames!integerValues];
    specs:`excludeSpecs`runSpecs inter key cfg;
    cfg:cfg,specs!.tst.normalizeConfigSpecPatterns each cfg specs;
    enums:`shardUnit`reportProfile inter key cfg;
    enums:enums where 10h=type each cfg enums;
    cfg:cfg,enums!(`$lower each cfg enums);
    if[`testFilePatterns in key cfg;
        if[10h=type cfg`testFilePatterns;
            cfg:cfg,(enlist `testFilePatterns)!enlist enlist cfg`testFilePatterns]];
    cfg
 };

/ The resq.json a run reads: the nearest one in the given directory or above
/ it, up to the top of the checkout (a directory holding .git) and at most 12
/ levels up; "" when there is none. resq.json used to be read from the start
/ directory only: started one level down, in tests/, a suite that is strict
/ from the project root was not strict, and nothing said so.
findConfigFile:{[dir]
    here: .resq.util.normalizePath dir;
    levels: 0;
    while[(levels < 13) and 0 < count here;
        if[.resq.util.pathExists here, "/resq.json"; :here, "/resq.json"];
        / the top of a checkout is as far as a project goes
        if[.resq.util.pathExists here, "/.git"; :""];
        if[here ~ enlist "/"; :""];
        slash: where here = "/";
        here: $[0 = count slash; ""; 0 = last slash; enlist "/"; (last slash) # here];
        levels+: 1];
    ""
 };

/ The project directory, when resq.json was found above the start directory:
/ that file's directory. "" otherwise, and then the start directory is the
/ project directory, as before. Set by loadConfig when it looks for the file.
configProjectDir: "";

/ Where defaults (.resq/, snapshots) and test IDs resolve.
.tst.projectDir:{[]
    dir: @[get; `.tst.configProjectDir; {""}];
    $[count dir; dir; system "cd"]
 };

/ The settings in resq.json that name files or directories. Read from a
/ resq.json further up, they are relative to that file, not to the directory
/ resQ was started in, so they are made absolute when the file is read.
CONFIG_PATH_KEYS: `outDir`stateFile`flakeHistoryFile`quarantineFile`flakeProposalFile`benchmarkBaseline`pluginFiles`coverageSources;

/ One path setting, relative to `dir`, keeping its JSON shape (a string, a
/ symbol, or a list of them) so that validation sees what the file said. An
/ empty string stays empty; a value of another type is left for validation.
.tst.anchorConfigPath:{[dir;setting]
    anchor: {[dir;p] $[(0 = count p) or "/" = first p; p; .resq.util.normalizePath dir, "/", p]}[dir];
    $[10h = type setting; anchor setting;
      -11h = type setting; `$anchor string setting;
      11h = type setting; `$anchor each string setting;
      0h = type setting; {[anchor;v] $[10h = type v; anchor v; -11h = type v; `$anchor string v; v]}[anchor] each setting;
      setting]
 };

.tst.anchorConfigPaths:{[dir;cfg]
    names: .tst.CONFIG_PATH_KEYS where .tst.CONFIG_PATH_KEYS in key cfg;
    if[0 = count names; :cfg];
    / pluginFiles may be one comma-separated string
    if[`pluginFiles in names;
        if[10h = type cfg`pluginFiles;
            cfg[`pluginFiles]: "," sv .tst.anchorConfigPath[dir] each "," vs cfg`pluginFiles;
            names: names except `pluginFiles]];
    cfg, names!.tst.anchorConfigPath[dir] each cfg names
 };

/ Load configuration from JSON file
/ @param path (string) Path to config file (default: "resq.json")
/ @return (dict) Configuration dictionary
loadConfig:{[path]
    / Discovery can distinguish the built-in pattern set from an intentional
    / user override.  bin/qspec adds pinned qspec filename conventions only in
    / the former case; an explicit testFilePatterns value remains authoritative.
    .tst.configTestFilePatternsExplicit:0b;
    / What kept the file from being read as written. The command line treats
    / any entry as fatal; see resq.q.
    .tst.configLoadProblems:();
    / The run's own file: the nearest resq.json from here up. A caller naming a
    / file gets that file, and the project directory is left alone.
    if[not 10h = type path;
        here: .resq.util.normalizePath system "cd";
        found: .tst.findConfigFile here;
        slash: $[count found; last where found = "/"; 0N];
        dir: $[null slash; ""; 0 = slash; enlist "/"; slash # found];
        .tst.configProjectDir: $[(count dir) and not dir ~ here; dir; ""]];
    p:$[10h = type path; path; count .tst.configProjectDir; .tst.configProjectDir, "/resq.json"; "resq.json"];
    source:@[.tst.readConfigSource;hsym `$p;{[e]
        `state`value!(`error;e)
    }];
    if[`missing~source`state; :.tst.defaultConfig];
    if[`error~source`state;
        .tst.configLoadProblems,:enlist "cannot read '",p,"': ",.tst.toString source`value;
        -1 "WARNING: Failed to read config '",p,"': ",
            .tst.toString[source`value],"; using defaults";
        :.tst.defaultConfig
    ];
    cfgText:"\n" sv source`value;

    cfg:()!();
    if[0 < count cfgText;
        cfg: @[.j.k; cfgText; {[p;e]
            .tst.configLoadProblems,:enlist "'",p,"' is not valid JSON: ",e;
            -1 "WARNING: Failed to parse config JSON: ", e;
            ()!()
        }[p]];
    ];
    if[not 99h=type cfg;
        .tst.configLoadProblems,:enlist "'",p,"' must hold a JSON object";
        -1 "WARNING: Config JSON root must be an object; using defaults";
        cfg:()!()
    ];
    if[`seed in key cfg;
        exactSeed:.tst.exactJsonNumericSeed cfgText;
        if[exactSeed`found;
            cfg:cfg,(enlist `seed)!enlist exactSeed`seed]];
    .tst.configTestFilePatternsExplicit:`testFilePatterns in key cfg;
    cfg:.tst.normalizeConfigDocument cfg;
    if[(not 10h = type path) and count .tst.configProjectDir;
        cfg:.tst.anchorConfigPaths[.tst.configProjectDir;cfg]];
    / A supported format is normalised here (xml -> junit, console -> text).
    / Anything else keeps the value the file gave, for validation to reject:
    / normalising it too turned every unknown format into `text, so
    / "fmt": "yaml" produced no report and no message.
    if[`fmt in key cfg;
        if[.tst.normalizeFmtInput[cfg`fmt] in `text`console`xml`junit`xunit`json;
            cfg[`fmt]:.tst.normalizeFmt cfg`fmt]];
    $[0<count cfg;.tst.defaultConfig,cfg;.tst.defaultConfig]
 }

.tst.normalizeFmtInput:{[fmt]
    $[10h = type fmt; `$lower fmt;
      -11h = type fmt; `$lower string fmt;
      11h = type fmt; `$lower string first fmt;
      0 > type fmt; `$lower string fmt;
      `]
 }

.tst.normalizeFmt:{[fmt]
    rawFmt: .tst.normalizeFmtInput fmt;
    $[rawFmt ~ `console; `text;
      rawFmt ~ `xml; `junit;
      rawFmt in (`text; `junit; `xunit; `json); rawFmt;
      `text]
 }

/ A configured test pattern must be a basename-only glob that q `like` can
/ evaluate safely. q signals 'nyi for patterns containing multiple stars.
.tst.validTestFilePattern:{[pattern]
    if[not 10h=type pattern; :0b];
    if[0=count pattern; :0b];
    if[any pattern in "/\\"; :0b];
    codes:"i"$pattern;
    if[(any 32>codes) or any 127=codes; :0b];
    if[1<count where pattern="*"; :0b];
    @[{[p] "" like p;1b};pattern;{[e] 0b}]
 };

.tst.validTestFilePatterns:{[patterns]
    if[10h=type patterns; :.tst.validTestFilePattern patterns];
    if[not 0h=type patterns; :0b];
    if[0=count patterns; :0b];
    all .tst.validTestFilePattern each patterns
 };

.tst.normalizeTestFilePatterns:{[patterns]
    $[10h=type patterns;enlist patterns;patterns]
 };

/ Watch-mode loader names: one q function name or a list of them, as strings
/ or symbols. An empty list is valid and names no loader.
.tst.normalizeWatchLoaders:{[loaders]
    $[10h=type loaders;enlist loaders;
      -11h=type loaders;enlist string loaders;
      11h=type loaders;string each loaders;
      0h=type loaders;{$[10h=type x;x;-11h=type x;string x;""]} each loaders;
      ()]
 };

.tst.validWatchLoaders:{[loaders]
    if[not (type loaders) in 0 10 11 -11h; :0b];
    names:.tst.normalizeWatchLoaders loaders;
    if[0=count names; :1b];
    all {[n] (0<count n) and (all n in .Q.a,.Q.A,.Q.n,"._") and
        (not first[n] in .Q.n,"_") and not n like "*..*"} each names
 };

/ Coverage source roots accept one path or a list of string/symbol paths. Keep
/ them as strings so filesystem discovery never interns user-controlled text.
.tst.validCoverageSources:{[sources]
    if[10h=type sources; :0<count sources];
    if[-11h=type sources; :0<count string sources];
    if[11h=type sources; :0<count sources];
    if[not 0h=type sources; :0b];
    all {[x] ((10h=type x) or -11h=type x) and 0<count string x} each sources
 };

.tst.normalizeCoverageSources:{[sources]
    $[10h=type sources; enlist sources;
      -11h=type sources; enlist string sources;
      11h=type sources; string each sources;
      0h=type sources; {$[10h=type x;x;string x]} each sources;
      ()]
 };

/ True only for finite, non-null integer atoms accepted by config.
.tst.validConfigInteger:{[v]
    if[not (type v) in -5 -6 -7h; :0b];
    if[null v; :0b];
    if[v in (0Wh;-0Wh;0Wi;-0Wi;0W;-0W); :0b];
    1b
 };

/ An issue carries every key to ignore and one diagnostic for the caller.
.tst.configIssue:{[names;message] enlist ((),names;message)};

.tst.configNamedIssues:{[names;suffix]
    {[n;s] (enlist n;string[n],s)}[;suffix] each names
 };

.tst.configTypeIssues:{[cfg;names;types;suffix]
    present:((),names) inter key cfg;
    invalid:present where not (type each cfg present) in types;
    .tst.configNamedIssues[invalid;suffix]
 };

.tst.configIntegerRangeIssue:{[rule]
    name:rule`name;
    low:rule`minimum;
    high:rule`maximum;
    suffix:$[high<>0W;" must be between ",string[low]," and ",string high;
        name~`flakeWindow;" must be >= flakeEvidenceMin";
        low=1;" must be > 0";
        " must be >= ",string low];
    .tst.configIssue[name;string[name],suffix]
 };

/ A seed that survived normalization as a float or string may need a more
/ specific diagnostic alongside the integer type requirement.
.tst.configSeedIssues:{[seed]
    if[-9h=type seed;
        if[(not null seed) and not seed in (0w;-0w);
            if[("j"$abs seed)>.tst.CONFIG_JSON_SAFE_INTEGER_MAX;
                :.tst.configIssue[`seed;"seed JSON numbers above 2^53-1 are unsafe; use a decimal string"]]]];
    if[10h=type seed;
        :.tst.configIssue[`seed;$[.tst.configDecimalSyntax seed;
            "seed decimal string is negative or outside the finite q-long range";
            "seed must be a strict decimal string"]]];
    ()
 };

.tst.configIntegerIssues:{[cfg]
    rules:.tst.configIntegerRules;
    rules:select from rules where name in key cfg;
    integers:(type each cfg rules`name) in -5 -6 -7h;
    issues:.tst.configNamedIssues[rules[`name] where not integers;" must be an integer scalar"];
    if[`seed in key cfg;issues,:.tst.configSeedIssues cfg`seed];
    rules:rules where integers;
    issues,raze {[rule;v]
        if[not .tst.validConfigInteger v;
            :.tst.configIssue[rule`name;string[rule`name]," must be a finite non-null integer scalar"]];
        $[v within (rule`minimum;rule`maximum);();.tst.configIntegerRangeIssue rule]
        }'[rules;cfg rules`name]
 };

/ Relational checks identify both offending keys when applying either half
/ independently would leave the pair inconsistent.
.tst.configNumberPair:{[cfg;names]
    if[not all names in key cfg;:0b];
    vals:cfg names;
    if[not all (type each vals) in -5 -6 -7h;:0b];
    not any null vals
 };

.tst.configSelectionIssues:{[cfg]
    issues:();
    if[.tst.configNumberPair[cfg;`flakeWindow`flakeEvidenceMin];
        if[cfg[`flakeWindow]<cfg`flakeEvidenceMin;
            issues,:.tst.configIssue[`flakeWindow`flakeEvidenceMin;"flakeWindow must be >= flakeEvidenceMin"]]];
    if[.tst.configNumberPair[cfg;`shardIndex`shardCount];
        if[cfg[`shardIndex]>=cfg`shardCount;
            issues,:.tst.configIssue[`shardIndex`shardCount;"shardIndex must be less than shardCount"]]];
    if[`shardUnit in key cfg;
        if[not any cfg[`shardUnit]~/: `file`test`case;
            issues,:.tst.configIssue[`shardUnit;"shardUnit must be one of: file, test, case"]]];
    if[`reportProfile in key cfg;
        if[not any cfg[`reportProfile]~/: `full`results`telemetry;
            issues,:.tst.configIssue[`reportProfile;"reportProfile must be one of: full, results, telemetry"]]];
    if[`labels in key cfg;
        if[not .tst.validLabels cfg`labels;
            issues,:.tst.configIssue[`labels;"labels must be a bounded string-to-string object with valid keys"]]];
    if[all `reportProfile`shardCount in key cfg;
        if[(type cfg`shardCount) in -5 -6 -7h;
            if[(cfg[`shardCount]>1) and not `full~cfg`reportProfile;
                issues,:.tst.configIssue[`reportProfile;"sharded runs require reportProfile full"]]]];
    issues
 };

.tst.configPathIssues:{[cfg]
    allowed:10 -10 -11h;
    issues:.tst.configTypeIssues[cfg;`outDir;allowed;" must be a string or symbol"];
    issues,:.tst.configTypeIssues[cfg;`stateFile;allowed;" must be a nonempty string or symbol"];
    if[`stateFile in key cfg;
        if[0=count .tst.toString cfg`stateFile;
            issues,:.tst.configIssue[`stateFile;"stateFile must be a nonempty string or symbol"]]];
    names:`flakeHistoryFile`quarantineFile`flakeProposalFile inter key cfg;
    issues,:.tst.configTypeIssues[cfg;names;allowed;" must be a nonempty string or symbol"];
    empty:names where 0=count each .tst.toString each cfg names;
    issues,:.tst.configNamedIssues[empty;" must be nonempty"];
    issues,.tst.configTypeIssues[cfg;`benchmarkBaseline;allowed;" must be a string or symbol"]
 };

.tst.configListIssues:{[cfg]
    specs:`excludeSpecs`runSpecs inter key cfg;
    invalid:specs where not .tst.validConfigSpecPatterns each cfg specs;
    issues:.tst.configNamedIssues[invalid;" must be at most 256 strings of at most 1024 bytes"];
    issues,:.tst.configTypeIssues[cfg;`pluginFiles;0 10 11 -11h;" must be a string/symbol or list"];
    if[`testFilePatterns in key cfg;
        if[not .tst.validTestFilePatterns cfg`testFilePatterns;
            issues,:.tst.configIssue[`testFilePatterns;"testFilePatterns must be a nonempty string or list of safe basename glob strings"]]];
    if[`coverageSources in key cfg;
        if[not .tst.validCoverageSources cfg`coverageSources;
            issues,:.tst.configIssue[`coverageSources;"coverageSources must be a nonempty path string/symbol or list of paths"]]];
    if[`watchLoaders in key cfg;
        if[not .tst.validWatchLoaders cfg`watchLoaders;
            issues,:.tst.configIssue[`watchLoaders;"watchLoaders must be a q function name or a list of function names"]]];
    issues
 };

.tst.configBooleanNames:`describeOnly`xmlOutput`runPerformance`passOnly`exit`strict,
    `failFast`failHard`pollutionGuard`qNamespaceExports`expectationLineAnnotations,
    `qspecCompat`covStatements`allowPartialLineCoverage`randomOrder`lastFailed,
    `failedFirst`strictPlugins`covBranches`covContexts`covAttemptContexts,
    `quarantineNonBlocking`flakeProposals`snapshotAudit`snapshotGate`benchmarkGate,
    `benchmarkAcceptEnvironment`vcsProbe`finalDiffs`rootLoad;

/ Validate once, retaining the normalized values that passed through the rules.
/ Both error reporting and selective application are projections of these issues.
.tst.configAssessment:{[document]
    cfg:.tst.normalizeConfigDocument document;
    if[99h<>type cfg;cfg:()!()];
    issues:();
    unknown:(key cfg) except key .tst.defaultConfig;
    if[count unknown;
        issues,:.tst.configIssue[unknown;"Unknown config keys: ",", " sv string unknown]];
    if[`fmt in key cfg;
        fmt:.tst.normalizeFmtInput cfg`fmt;
        if[not fmt in `text`console`xml`junit`xunit`json;
            issues,:.tst.configIssue[`fmt;"Unsupported format: ",string[fmt]," (expected text, console, junit, xunit, or json)"]]];
    issues,:.tst.configTypeIssues[cfg;.tst.configBooleanNames;enlist -1h;" must be a boolean"];
    issues,:.tst.configIntegerIssues cfg;
    issues,:.tst.configSelectionIssues cfg;
    issues,:.tst.configPathIssues cfg;
    if[(1b~cfg`lastFailed) and 1b~cfg`failedFirst;
        issues,:.tst.configIssue[`lastFailed`failedFirst;"lastFailed and failedFirst cannot both be true"]];
    issues,:.tst.configListIssues cfg;
    invalid:distinct (`symbol$()),raze first each issues;
    `config`warnings`invalidKeys!(cfg;last each issues;invalid)
 };

validateConfig:{[cfg] (.tst.configAssessment cfg)`warnings}
invalidConfigKeys:{[cfg] (.tst.configAssessment cfg)`invalidKeys}

/ Print validation warnings (separated from validateConfig so unit tests can
/ inspect warnings without polluting the run output).
printConfigWarnings:{[warnings]
    if[0<count warnings; {-1 "CONFIG WARNING: ", .tst.toString x} each warnings];
 }

/ Apply configuration to .tst.app and .resq.config
/ @param cfg (dict) Configuration dictionary
/ Validation is authoritative: any key flagged by invalidConfigKeys is skipped
/ (its current default is preserved) and a warning is printed. This stops a
/ warned-but-wrong value -- e.g. the string "yes" for `exit -- from being
/ written into .tst.app where if[] would treat it as truthy.
applyConfig:{[cfg]
    if[(type cfg) in -20 20h; cfg:(enlist key cfg)!enlist value cfg];
    if[not 99h=type cfg;
        -1 "CONFIG WARNING: ignoring malformed configuration (expected dictionary)";
        :()
    ];
    .tst.applyCheckedConfig .tst.configAssessment cfg
 }

/ Apply exactly the values checked by configAssessment.
applyCheckedConfig:{[assessment]
    cfg:assessment`config;
    invalid:assessment`invalidKeys;
    .tst.configIgnoredKeys: invalid;
    if[0 < count invalid;
        -1 "CONFIG WARNING: ignoring invalid value(s) for: ", ", " sv string invalid;
    ];
    / ok[k] is true when key k is present AND passed validation.
    ok:{[cfg;invalid;k] (k in key cfg) and not k in invalid}[cfg;invalid];

    if[ok`describeOnly; .tst.app.describeOnly: cfg`describeOnly];
    if[ok`xmlOutput; .tst.app.xmlOutput: cfg`xmlOutput];
    if[ok`runPerformance; .tst.app.runPerformance: cfg`runPerformance];
    if[ok`excludeSpecs; .tst.app.excludeSpecs: cfg`excludeSpecs];
    if[ok`runSpecs; .tst.app.runSpecs: cfg`runSpecs];
    if[ok`passOnly;
        .tst.app.passOnly: cfg`passOnly;
        if[cfg`passOnly; .tst.app.quiet: 1b]];
    if[ok`exit; .tst.app.exit: cfg`exit];
    if[ok`strict; .tst.app.strict: cfg`strict];
    / qspec source-compatibility switch (musteq `=`, mustne `<>`).
    if[ok`qspecCompat; .tst.app.qspecCompat: cfg`qspecCompat];
    if[ok`covStatements; .tst.coverageStatements: cfg`covStatements];
    if[ok`allowPartialLineCoverage;
        .tst.app.allowPartialLineCoverage: cfg`allowPartialLineCoverage];
    if[ok`failFast; .tst.app.failFast: cfg`failFast];
    if[ok`failHard; .tst.app.failHard: cfg`failHard];
    if[ok`pollutionGuard; .tst.app.pollutionGuard: cfg`pollutionGuard];
    if[ok`expectationLineAnnotations;
        .tst.app.expectationLineAnnotations: cfg`expectationLineAnnotations];
    if[ok`randomOrder; .tst.app.randomOrder: cfg`randomOrder];
    if[ok`seed; .tst.app.executionSeed: "j"$cfg`seed];
    if[ok`lastFailed; .tst.app.lastFailed: cfg`lastFailed];
    if[ok`failedFirst; .tst.app.failedFirst: cfg`failedFirst];
    if[ok`strictPlugins;.tst.app.strictPlugins:cfg`strictPlugins];
    if[ok`pluginFiles;
        .tst.app.pluginFiles:$[10h=type cfg`pluginFiles;"," vs cfg`pluginFiles;
            -11h=type cfg`pluginFiles;enlist .tst.toString cfg`pluginFiles;
            .tst.toString each (),cfg`pluginFiles]];
    if[ok`stateFile; .tst.app.stateFile: .tst.toString cfg`stateFile];
    if[ok`shardIndex; .tst.app.shardIndex:"j"$cfg`shardIndex];
    if[ok`shardCount; .tst.app.shardCount:"j"$cfg`shardCount];
    if[ok`shardUnit;.tst.app.shardUnit:cfg`shardUnit];
    if[ok`reportProfile;.tst.app.reportProfile:cfg`reportProfile];
    if[ok`labels;.tst.app.labels:.tst.mergeLabels[.tst.app.labels;cfg`labels]];
    if[ok`vcsProbe;.tst.app.vcsProbe:cfg`vcsProbe];
    if[ok`finalDiffs;.tst.app.finalDiffs:cfg`finalDiffs];
    if[ok`rootLoad;.tst.app.rootLoad:cfg`rootLoad];
    if[ok`finalDiffLimit;.tst.app.finalDiffLimit:"j"$cfg`finalDiffLimit];
    if[ok`quarantineNonBlocking;.tst.app.quarantineNonBlocking:cfg`quarantineNonBlocking];
    if[ok`flakeProposals;.tst.app.flakeProposalsEnabled:cfg`flakeProposals];
    if[ok`snapshotAudit;.tst.app.snapshotAudit:cfg`snapshotAudit];
    if[ok`snapshotGate;
        .tst.app.snapshotGate:cfg`snapshotGate;
        if[cfg`snapshotGate;.tst.app.snapshotAudit:1b]];
    if[ok`benchmarkBaseline;
        .tst.app.benchmarkBaseline:.tst.toString cfg`benchmarkBaseline;
        if[count .tst.app.benchmarkBaseline;.tst.app.runPerformance:1b]];
    if[ok`benchmarkGate;
        .tst.app.benchmarkGate:cfg`benchmarkGate;
        if[cfg`benchmarkGate;.tst.app.runPerformance:1b]];
    if[ok`benchmarkAcceptEnvironment;
        .tst.app.benchmarkAcceptEnvironment:cfg`benchmarkAcceptEnvironment];
    if[ok`benchmarkAlphaPercent;.tst.app.benchmarkAlphaPercent:"j"$cfg`benchmarkAlphaPercent];
    if[ok`benchmarkEffectMin;.tst.app.benchmarkEffectMin:"j"$cfg`benchmarkEffectMin];
    if[ok`benchmarkMinSamples;.tst.app.benchmarkMinSamples:"j"$cfg`benchmarkMinSamples];
    if[ok`flakeHistoryFile;.tst.app.flakeHistoryFile:.tst.toString cfg`flakeHistoryFile];
    if[ok`quarantineFile;.tst.app.quarantineFile:.tst.toString cfg`quarantineFile];
    if[ok`flakeProposalFile;.tst.app.flakeProposalFile:.tst.toString cfg`flakeProposalFile];
    if[ok`flakeEvidenceMin;.tst.app.flakeEvidenceMin:"j"$cfg`flakeEvidenceMin];
    if[ok`flakeFailureMin;.tst.app.flakeFailureMin:"j"$cfg`flakeFailureMin];
    if[ok`flakeWindow;.tst.app.flakeWindow:"j"$cfg`flakeWindow];

    if[ok`fuzzLimit; .tst.output.fuzzLimit: cfg`fuzzLimit];
    if[ok`maxTestTime; .tst.app.maxTestTime: cfg`maxTestTime];
    if[ok`reportLimit; .tst.output.reportLimit: cfg`reportLimit];
    if[ok`reportListLimit; .tst.output.reportListLimit: cfg`reportListLimit];
    if[ok`coverageMin; .tst.app.coverageMin: cfg`coverageMin];
    if[ok`coverageFunctionMin; .tst.app.coverageFunctionMin: cfg`coverageFunctionMin];
    / A positive line or completeness threshold needs statement coverage, as
    / the -cov-lines-min and -cov-completeness-min flags do.
    if[ok`coverageLineMin;
        .tst.app.coverageLineMin: cfg`coverageLineMin;
        if[0 < cfg`coverageLineMin; .tst.coverageStatements: 1b]];
    if[ok`coverageCompletenessMin;
        .tst.app.coverageCompletenessMin: cfg`coverageCompletenessMin;
        if[0 < cfg`coverageCompletenessMin; .tst.coverageStatements: 1b]];
    if[ok`covBranches;.tst.coverageBranches:cfg`covBranches];
    if[ok`covContexts;.tst.coverageContexts:cfg`covContexts];
    if[ok`covAttemptContexts;
        .tst.coverageAttemptContexts:cfg`covAttemptContexts;
        if[cfg`covAttemptContexts;.tst.coverageContexts:1b]];
    if[ok`coverageContextMax;
        .tst.coverageContextMax:"j"$cfg`coverageContextMax];
    if[ok`coverageContextEntryMax;
        .tst.coverageContextEntryMax:"j"$cfg`coverageContextEntryMax];
    if[ok`coverageBranchMin;
        .tst.app.coverageBranchMin:cfg`coverageBranchMin;
        if[0<cfg`coverageBranchMin;.tst.coverageBranches:1b]];
    if[ok`coverageBranchCompletenessMin;
        .tst.app.coverageBranchCompletenessMin:cfg`coverageBranchCompletenessMin;
        if[0<cfg`coverageBranchCompletenessMin;.tst.coverageBranches:1b]];
    if[ok`coverageSources;
        .tst.app.coverageSources: .tst.normalizeCoverageSources cfg`coverageSources];

    if[ok`qNamespaceExports;
        if[`setQNamespaceExports in key `.tst;
            .tst.setQNamespaceExports cfg`qNamespaceExports
        ];
    ];

    if[ok`fmt; .resq.config.fmt: cfg`fmt];
    if[ok`outDir; .resq.config.outDir: cfg`outDir];

    if[ok`diffLargeTableThreshold; .resq.config.diffLargeTableThreshold: cfg`diffLargeTableThreshold];
    if[ok`diffHugeTableThreshold; .resq.config.diffHugeTableThreshold: cfg`diffHugeTableThreshold];
    if[ok`testFilePatterns;
        .resq.config.testFilePatterns:.tst.normalizeTestFilePatterns cfg`testFilePatterns];
    if[ok`watchLoaders;
        .resq.config.watchLoaders:.tst.normalizeWatchLoaders cfg`watchLoaders];
 }


\d .
::
