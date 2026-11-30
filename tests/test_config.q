.tst.desc["Configuration File Support"]{
 / applyConfig writes run-wide settings (.tst.app.strict, .tst.app.qspecCompat
 / and more). Without a restore, a -strict or -qspec-compat self-suite run lost
 / those settings for every file after this one. The names come from
 / applyCheckedConfig's own source so a new setting is covered automatically.
 before{
  src: last value .tst.applyCheckedConfig;
  names: key[`.tst.app] where {[src;n] 0 < count src ss ".tst.app.",string[n],":"}[src] each key `.tst.app;
  .tst.testState.configSaved: names!get each ` sv/: `.tst.app,/:names;
  .tst.testState.configCovStatements: @[get; `.tst.coverageStatements; 0b];
  };
 after{
  @[hdel; hsym `$":test_config.json"; {}];
  @[hdel; hsym `$":test_config_directory.json"; {}];
  saved: .tst.testState.configSaved;
  {[n;v] (` sv `.tst.app,n) set v}'[key saved; value saved];
  .tst.coverageStatements: .tst.testState.configCovStatements;
  };

 should["load default config when file does not exist"]{
  cfg: .tst.loadConfig["nonexistent.json"];
  cfg[`fmt] musteq `text;
  cfg[`exit] musteq 1b;
 cfg[`pollutionGuard] musteq 1b;
 cfg[`fuzzLimit] musteq 100;
  cfg[`qNamespaceExports] musteq 0b;
  cfg[`expectationLineAnnotations] musteq 1b;
  cfg[`coverageMin] musteq 0;
  cfg[`covBranches] musteq 0b;
  cfg[`coverageBranchMin] musteq 0;
  cfg[`coverageBranchCompletenessMin] musteq 0;
  cfg[`covContexts] musteq 0b;
  cfg[`covAttemptContexts] musteq 0b;
  cfg[`coverageContextMax] musteq 10000j;
  cfg[`coverageContextEntryMax] musteq 250000j;
  cfg[`coverageSources] mustmatch ();
  cfg[`randomOrder] musteq 0b;
  cfg[`seed] musteq 0j;
  cfg[`lastFailed] musteq 0b;
  cfg[`failedFirst] musteq 0b;
  cfg[`stateFile] musteq ".resq/last-run.json";
  cfg[`shardIndex] musteq 0j;
  cfg[`shardCount] musteq 1j;
  cfg[`shardUnit] musteq `file;
  cfg[`strictPlugins] musteq 0b;
  cfg[`pluginFiles] mustmatch ();
  };

 should["accept but ignore the deprecated qNamespaceExports switch"]{
  qKeysBefore:key `.q;
  qValuesBefore:{get .Q.dd[`.q;x]} each qKeysBefore;
  .tst.setQNamespaceExports 1b;
  qKeysAfter:key `.q;
  qValuesAfter:{get .Q.dd[`.q;x]} each qKeysAfter;
  .tst.qNamespaceExports musteq 0b;
  must[(qKeysBefore~qKeysAfter) and qValuesBefore~qValuesAfter;
       "the deprecated switch must leave .q byte-for-byte equivalent"];
  };

 should["apply the expectation-line annotation kill switch"]{
  previous: @[get;`.tst.app.expectationLineAnnotations;1b];
  .tst.applyConfig enlist[`expectationLineAnnotations]!enlist 0b;
  applied: .tst.app.expectationLineAnnotations;
  .tst.app.expectationLineAnnotations: previous;
  applied musteq 0b;
  };
 should["validate and apply replayable ordering settings"]{
  warnings:.tst.validateConfig `randomOrder`seed!(1b;42j);
  warnings mustmatch ();
  previousOrder:.tst.app.randomOrder;
  previousSeed:.tst.app.executionSeed;
  .tst.applyConfig `randomOrder`seed!(1b;42j);
  appliedOrder:.tst.app.randomOrder;
  appliedSeed:.tst.app.executionSeed;
  .tst.app.randomOrder:previousOrder;
  .tst.app.executionSeed:previousSeed;
  appliedOrder musteq 1b;
  appliedSeed musteq 42j;
  badWarnings:.tst.validateConfig (enlist `seed)!enlist -1;
  must[any badWarnings like "seed must be >= 0*";"negative seeds must be rejected"];
  };
 should["JSON config numeric normalization applies gates and exact seeds"]{
  json:"{\"coverageMin\":80,\"coverageLineMin\":75,\"shardIndex\":1,\"shardCount\":3,\"benchmarkAlphaPercent\":5,\"benchmarkEffectMin\":7,\"benchmarkMinSamples\":9,\"seed\":9007199254740991,\"runSpecs\":[\"alpha*\",\"beta*\"],\"excludeSpecs\":\"slow*,flaky*\"}";
  hsym[`$":test_config.json"] 0:enlist json;
  cfg:.tst.loadConfig "test_config.json";
  .tst.validateConfig[cfg] mustmatch ();
  allLong:all -7h=type each cfg `coverageMin`coverageLineMin`shardIndex`shardCount,
      `benchmarkAlphaPercent`benchmarkEffectMin`benchmarkMinSamples`seed;
  allLong musteq 1b;
  cfg[`seed] musteq 9007199254740991j;
  cfg[`runSpecs] mustmatch ("alpha*";"beta*");
  cfg[`excludeSpecs] mustmatch ("slow*";"flaky*");

  previous:@[get;`.tst.app.coverageMin;0];
  .tst.applyConfig cfg;
  decision:.tst.coverageGateDecision[
      `functionsFound`functionsHit`functionPercent!(10j;7j;70f);
      .tst.app.coverageMin];
  .tst.app.coverageMin:previous;
  decision[`minimum] musteq 80j;
  decision[`passed] musteq 0b;
  };
 should["normalize every JSON integer key class from a real config file"]{
  names:.tst.configIntegerNames;
  doc:names!((count names)#7f);
  doc[`seed]:42f;
  doc[`shardIndex]:0f;doc[`shardCount]:1f;
  doc[`flakeEvidenceMin]:3f;doc[`flakeFailureMin]:2f;doc[`flakeWindow]:20f;
  doc[`benchmarkAlphaPercent]:5f;doc[`benchmarkEffectMin]:5f;
  doc[`benchmarkMinSamples]:5f;
  hsym[`$":test_config.json"] 0:enlist .j.j doc;
  loaded:.tst.loadConfig "test_config.json";
  .tst.validateConfig[loaded] mustmatch ();
  (all -7h=type each loaded names) musteq 1b;
  loaded[names] mustmatch "j"$doc names;
  };
 should["accept large decimal seed strings through the finite q-long maximum"]{
  hsym[`$":test_config.json"] 0:enlist "{\"seed\":\"9223372036854775806\"}";
  maximum:.tst.loadConfig "test_config.json";
  maximum[`seed] musteq 9223372036854775806j;
  .tst.validateConfig[maximum] mustmatch ();

  hsym[`$":test_config.json"] 0:enlist "{\"seed\":\"9007199254740992\"}";
  beyondSafe:.tst.loadConfig "test_config.json";
  beyondSafe[`seed] musteq 9007199254740992j;

  hsym[`$":test_config.json"] 0:enlist "{\"seed\":\"+42\"}";
  positive:.tst.loadConfig "test_config.json";
  positive[`seed] musteq 42j;
  };
 should["reject fractional unsafe and overflowing JSON config integers visibly"]{
  hsym[`$":test_config.json"] 0:enlist "{\"coverageMin\":80.5,\"seed\":9007199254740992}";
  unsafe:.tst.loadConfig "test_config.json";
  invalid:.tst.invalidConfigKeys unsafe;
  `coverageMin`seed mustin invalid;
  warnings:.tst.validateConfig unsafe;
  must[any warnings like "seed JSON numbers above 2^53-1*";
       "unsafe numeric seed must direct the user to a string spelling"];

  hsym[`$":test_config.json"] 0:enlist "{\"seed\":\"9223372036854775807\"}";
  overflow:.tst.loadConfig "test_config.json";
  .tst.invalidConfigKeys[overflow] musteq enlist `seed;
  must[any .tst.validateConfig[overflow] like "seed decimal string is*";
       "overflowing decimal seed must be diagnosed"];

  badTexts:("-1";"12x";"");
  {[text]
    cfg:(enlist `seed)!enlist text;
    .tst.invalidConfigKeys[cfg] musteq enlist `seed;
  } each badTexts;
  };
 should["validate rerun selection settings"]{
  warnings:.tst.validateConfig `lastFailed`failedFirst`stateFile!(1b;0b;"cache/state.json");
  warnings mustmatch ();
  conflict:.tst.invalidConfigKeys `lastFailed`failedFirst!(1b;1b);
  `lastFailed`failedFirst mustin conflict;
  emptyPath:.tst.invalidConfigKeys (enlist `stateFile)!enlist "";
  emptyPath musteq enlist `stateFile;
  };
 should["validate native shard bounds"]{
  warnings:.tst.validateConfig `shardIndex`shardCount`shardUnit!(1j;3j;`case);
  warnings mustmatch ();
  badCount:.tst.invalidConfigKeys (enlist `shardCount)!enlist 0;
  badCount musteq enlist `shardCount;
  badIndex:.tst.invalidConfigKeys `shardIndex`shardCount!(3;3);
  `shardIndex`shardCount mustin badIndex;
  .tst.invalidConfigKeys[(enlist `shardUnit)!enlist `process]
      musteq enlist `shardUnit;
  previousUnit:.tst.app.shardUnit;
  .tst.applyConfig (enlist `shardUnit)!enlist `test;
  .tst.app.shardUnit musteq `test;
  .tst.app.shardUnit:previousUnit;
  };
 should["validate and apply trusted plugin settings"]{
  cfg:`strictPlugins`pluginFiles!(1b;("plugins/a.q";"plugins/b.q"));
  .tst.validateConfig[cfg] mustmatch ();
  previousStrict:.tst.app.strictPlugins;
  previousFiles:.tst.app.pluginFiles;
  .tst.applyConfig cfg;
  appliedStrict:.tst.app.strictPlugins;
  appliedFiles:.tst.app.pluginFiles;
  .tst.app.strictPlugins:previousStrict;
  .tst.app.pluginFiles:previousFiles;
  appliedStrict musteq 1b;
  appliedFiles musteq ("plugins/a.q";"plugins/b.q");
  .tst.invalidConfigKeys[(enlist `strictPlugins)!enlist "yes"] musteq enlist `strictPlugins;
  .tst.invalidConfigKeys[(enlist `pluginFiles)!enlist 42] musteq enlist `pluginFiles;
  };
 should["validate and apply branch coverage settings without enabling zero defaults"]{
  previousMode:@[get;`.tst.coverageBranches;0b];
  previousMin:@[get;`.tst.app.coverageBranchMin;0];
  previousCompleteness:@[get;`.tst.app.coverageBranchCompletenessMin;0];
  .tst.coverageBranches:0b;
  .tst.applyConfig `covBranches`coverageBranchMin`coverageBranchCompletenessMin!(
      0b;0;0);
  .tst.coverageBranches musteq 0b;
  cfg:`covBranches`coverageBranchMin`coverageBranchCompletenessMin!(1b;75;90);
  .tst.validateConfig[cfg] mustmatch ();
  .tst.applyConfig cfg;
  .tst.coverageBranches musteq 1b;
  .tst.app.coverageBranchMin musteq 75;
  .tst.app.coverageBranchCompletenessMin musteq 90;
  .tst.coverageBranches:previousMode;
  .tst.app.coverageBranchMin:previousMin;
  .tst.app.coverageBranchCompletenessMin:previousCompleteness;
  .tst.invalidConfigKeys[(enlist `covBranches)!enlist "yes"]
      musteq enlist `covBranches;
  must[all `coverageBranchMin`coverageBranchCompletenessMin in
      .tst.invalidConfigKeys `coverageBranchMin`coverageBranchCompletenessMin!(101;-1);
      "branch coverage percentages must stay in 0..100"];
  };
 should["validate and apply bounded coverage context settings"]{
  previousContexts:@[get;`.tst.coverageContexts;0b];
  previousAttempts:@[get;`.tst.coverageAttemptContexts;0b];
  previousMax:@[get;`.tst.coverageContextMax;10000j];
  previousEntryMax:@[get;`.tst.coverageContextEntryMax;250000j];
  cfg:`covContexts`covAttemptContexts`coverageContextMax`coverageContextEntryMax!(
      0b;1b;25j;500j);
  .tst.validateConfig[cfg] mustmatch ();
  .tst.applyConfig cfg;
  .tst.coverageContexts musteq 1b;
  .tst.coverageAttemptContexts musteq 1b;
  .tst.coverageContextMax musteq 25j;
  .tst.coverageContextEntryMax musteq 500j;
  .tst.coverageContexts:previousContexts;
  .tst.coverageAttemptContexts:previousAttempts;
  .tst.coverageContextMax:previousMax;
  .tst.coverageContextEntryMax:previousEntryMax;
  must[all `coverageContextMax`coverageContextEntryMax in
      .tst.invalidConfigKeys `coverageContextMax`coverageContextEntryMax!(0;-1);
      "coverage context limits must be positive"];
  .tst.invalidConfigKeys[(enlist `covContexts)!enlist "yes"]
      musteq enlist `covContexts;
  };
 should["load and parse JSON config file"]{
  / Create test config file
  testCfg: "{ \"fmt\": \"junit\", \"exit\": true, \"failFast\": true }";
  hsym[`$":test_config.json"] 0: enlist testCfg;
  
  cfg: .tst.loadConfig["test_config.json"];
  cfg[`fmt] musteq `junit;
  cfg[`exit] musteq 1b;
  cfg[`failFast] musteq 1b;
  };
 should["normalize supported format aliases in config"]{
  testCfg: "{ \"fmt\": \"XML\", \"fuzzLimit\": 5 }";
  hsym[`$":test_config.json"] 0: enlist testCfg;
  
  cfg: .tst.loadConfig["test_config.json"];
  cfg[`fmt] musteq `junit;
  };
 should["warn for unsupported format"]{
  warnings: .tst.validateConfig `fmt`maxTestTime!(`unknown; 10);
  must[0 < count warnings; "an unknown format must produce a warning"];
  must[0 < count warnings where warnings like "Unsupported format*";
       "the warning must name the unsupported format"];
  };
 should["warn for non-text format type"]{
  warnings: .tst.validateConfig `fmt!5;
  must[0 < count warnings; "a non-text format must produce a warning"];
  must[0 < count warnings where warnings like "Unsupported format*";
       "the warning must name the unsupported format"];
  };
 should["warn for non-boolean pollution guard"]{
  warnings: .tst.validateConfig `pollutionGuard!5;
  must[0 < count warnings; "a non-boolean pollutionGuard must produce a warning"];
  must[0 < count warnings where warnings like "pollutionGuard must be a boolean";
       "the warning must name the pollutionGuard type requirement"];
  };
 should["merge config with defaults"]{
  testCfg: "{ \"fmt\": \"xunit\" }";
  hsym[`$":test_config.json"] 0: enlist testCfg;

  cfg: .tst.loadConfig["test_config.json"];
  cfg[`fmt] musteq `xunit;
  cfg[`fuzzLimit] musteq 100;
  };
 should["expose diff-table thresholds with sensible defaults"]{
  cfg: .tst.loadConfig["nonexistent.json"];
  cfg[`diffLargeTableThreshold] musteq 1000;
  cfg[`diffHugeTableThreshold] musteq 10000;
  };
 should["validate and apply report evidence profiles"]{
  .tst.validateConfig[(enlist `reportProfile)!enlist `telemetry] mustmatch ();
  must[`reportProfile in .tst.invalidConfigKeys `reportProfile`shardCount!(`results;2j);
    "multi-shard configuration must reject compact evidence"];
  must[`reportProfile in .tst.invalidConfigKeys (enlist `reportProfile)!enlist `tiny;
    "unknown report profiles must be invalid"];
  previous:@[get;`.tst.app.reportProfile;`full];
  .tst.applyConfig[(enlist `reportProfile)!enlist `results];
  applied:.tst.app.reportProfile;
  .tst.app.reportProfile:previous;
  applied musteq `results;
  };
 should["validate, normalize, and apply run labels and VCS policy"]{
  labels:`service`environment!("orders";"prod");
  cfg:`labels`vcsProbe!(labels;0b);
  .tst.validateConfig[cfg] mustmatch ();
  previousLabels:.tst.app.labels;
  previousProbe:.tst.app.vcsProbe;
  .tst.app.labels:()!();
  .tst.applyConfig cfg;
  appliedLabels:.tst.app.labels;
  appliedProbe:.tst.app.vcsProbe;
  .tst.app.labels:previousLabels;
  .tst.app.vcsProbe:previousProbe;
  key[appliedLabels] musteq `environment`service;
  appliedLabels[`service] musteq "orders";
  appliedProbe musteq 0b;
  .tst.invalidConfigKeys[(enlist `labels)!enlist ((enlist `service)!enlist 42)]
      musteq enlist `labels;
  .tst.invalidConfigKeys[(enlist `vcsProbe)!enlist "no"]
      musteq enlist `vcsProbe;
  };
 should["warn if diff-table thresholds are non-integer"]{
  / Build the dict explicitly: shorthand `key!`sym is parsed as enum, not dict.
  warnings: .tst.validateConfig (enlist `diffLargeTableThreshold)!enlist 1.5;
  must[0 < count warnings where warnings like "diffLargeTableThreshold must be an integer*";
       "a non-integer diffLargeTableThreshold must warn and say it must be an integer"];
  };
 should["apply config to global settings"]{
  prevFmt: .resq.config.fmt;
  prevExit: .tst.app.exit;
  prevFailFast: .tst.app.failFast;
  prevGuard: .tst.app.pollutionGuard;
  testCfg: `fmt`exit`failFast`pollutionGuard!(`console; 1b; 1b; 0b);
  .tst.applyConfig[testCfg];
  
  appliedFmt: .resq.config.fmt;
  appliedExit: .tst.app.exit;
  appliedFailFast: .tst.app.failFast;
  appliedGuard: .tst.app.pollutionGuard;
  .resq.config.fmt: prevFmt;
  .tst.app.exit: prevExit;
  .tst.app.failFast: prevFailFast;
  .tst.app.pollutionGuard: prevGuard;
  appliedFmt musteq `console;
  appliedExit musteq 1b;
  appliedFailFast musteq 1b;
  appliedGuard musteq 0b;
  };

 / --- Bug 1: validation is authoritative; applyConfig skips invalid keys ---

 should["flag a bad-boolean key as invalid"]{
  .tst.invalidConfigKeys[(enlist `exit)!enlist "yes"] musteq enlist `exit;
  };
 should["flag a null-coerced integer key as invalid"]{
  / loadConfig's "I"$"abc" yields 0Ni; a null int must be rejected, not applied.
  .tst.invalidConfigKeys[(enlist `fuzzLimit)!enlist 0Ni] musteq enlist `fuzzLimit;
  };
 should["flag an unknown key as invalid"]{
  .tst.invalidConfigKeys[(enlist `bogusKey)!enlist 1] musteq enlist `bogusKey;
  };
 should["report no invalid keys for a good config"]{
  0 musteq count .tst.invalidConfigKeys `exit`fuzzLimit`fmt!(1b; 7i; `junit);
  };

 should["NOT apply a bad-boolean value (default preserved)"]{
  prevExit: .tst.app.exit;
  .tst.app.exit: 0b;
  .tst.applyConfig[(enlist `exit)!enlist "yes"];
  applied: .tst.app.exit;
  .tst.app.exit: prevExit;
  applied musteq 0b;
  };
 should["NOT apply a null integer value (default preserved)"]{
  prevFuzz: .tst.output.fuzzLimit;
  .tst.output.fuzzLimit: 100;
  .tst.applyConfig[(enlist `fuzzLimit)!enlist 0Ni];
  applied: .tst.output.fuzzLimit;
  .tst.output.fuzzLimit: prevFuzz;
  applied musteq 100;
  };
 should["apply good keys even when a sibling key is invalid"]{
  prevExit: .tst.app.exit;
  prevFuzz: .tst.output.fuzzLimit;
  .tst.app.exit: 0b;
  .tst.output.fuzzLimit: 100;
  / `exit is bad ("yes"); `fuzzLimit is good (7i) and must still apply.
  .tst.applyConfig[`exit`fuzzLimit!("yes"; 7i)];
  appliedExit: .tst.app.exit;
  appliedFuzz: .tst.output.fuzzLimit;
  .tst.app.exit: prevExit;
  .tst.output.fuzzLimit: prevFuzz;
  appliedExit musteq 0b;
  appliedFuzz musteq 7i;
  };
 should["produce a validation warning for a bad-boolean key"]{
  warnings: .tst.validateConfig (enlist `exit)!enlist "yes";
  0 mustlt count warnings where warnings like "exit must be a boolean*";
  };

 / --- Bug 4: insane-but-typed numeric values are range-checked ---

 should["flag a negative fuzzLimit as invalid"]{
  / fuzzLimit:-5 is correctly typed (a long) but nonsensical; must be rejected.
  .tst.invalidConfigKeys[(enlist `fuzzLimit)!enlist -5] musteq enlist `fuzzLimit;
  };
 should["flag a negative maxTestTime as invalid"]{
  .tst.invalidConfigKeys[(enlist `maxTestTime)!enlist -1] musteq enlist `maxTestTime;
  };
 should["accept a zero numeric value (boundary)"]{
  0 musteq count .tst.invalidConfigKeys (enlist `fuzzLimit)!enlist 0;
  };
 should["validate and apply a coverage minimum between zero and one hundred"]{
  0 musteq count .tst.invalidConfigKeys (enlist `coverageMin)!enlist 100;
  .tst.invalidConfigKeys[(enlist `coverageMin)!enlist 101] musteq enlist `coverageMin;
  warnings: .tst.validateConfig (enlist `coverageMin)!enlist 101;
  must[any warnings like "coverageMin must be between 0 and 100*";
       "an out-of-range coverage minimum must warn"];
  previous: @[get; `.tst.app.coverageMin; 0];
  .tst.applyConfig[(enlist `coverageMin)!enlist 87];
  applied: .tst.app.coverageMin;
  .tst.app.coverageMin: previous;
  applied musteq 87;
  };
 should["validate and apply independent coverage thresholds"]{
  cfg:`coverageFunctionMin`coverageLineMin`coverageCompletenessMin`allowPartialLineCoverage!(
      81;72;93;1b);
  0 musteq count .tst.invalidConfigKeys cfg;
  priorState:(@[get;`.tst.app.coverageFunctionMin;0];
        @[get;`.tst.app.coverageLineMin;0];
        @[get;`.tst.app.coverageCompletenessMin;0];
        @[get;`.tst.app.allowPartialLineCoverage;0b]);
  .tst.applyConfig cfg;
  applied:(.tst.app.coverageFunctionMin;.tst.app.coverageLineMin;
           .tst.app.coverageCompletenessMin;.tst.app.allowPartialLineCoverage);
  .tst.app.coverageFunctionMin:priorState 0;
  .tst.app.coverageLineMin:priorState 1;
  .tst.app.coverageCompletenessMin:priorState 2;
  .tst.app.allowPartialLineCoverage:priorState 3;
  applied mustmatch (81;72;93;1b);
  };
 should["apply only the benchmark settings that passed validation"]{
  percentages:`benchmarkAlphaPercent`benchmarkEffectMin;
  .tst.applyConfig percentages!3 7;
  cfg:`benchmarkAlphaPercent`benchmarkEffectMin`benchmarkMinSamples!101 101 13;
  .tst.validateConfig[cfg] mustmatch ("benchmarkAlphaPercent must be between 1 and 100";
      "benchmarkEffectMin must be between 0 and 100");
  .tst.invalidConfigKeys[cfg] mustmatch percentages;
  .tst.applyConfig cfg;
  .tst.configIgnoredKeys mustmatch percentages;
  (.tst.app.benchmarkAlphaPercent;.tst.app.benchmarkEffectMin;.tst.app.benchmarkMinSamples)
      mustmatch 3 7 13;
  .tst.validateConfig[percentages!1 0] mustmatch ();
  .tst.validateConfig[percentages!100 100] mustmatch ();
  };
 should["describe rejected shard units and handle compound formats"]{
  cfg:`shardUnit`fmt!(`process;(enlist `name)!enlist "json");
  .tst.invalidConfigKeys[cfg] mustmatch `fmt`shardUnit;
  warnings:.tst.validateConfig cfg;
  must[any warnings like "Unsupported format*";"a format object needs a diagnostic"];
  must[any warnings like "shardUnit must be one of*";"a rejected shard unit needs a diagnostic"];
  };
 should["apply a single legacy symbol filter as a list of strings"]{
  cfg:(enlist `runSpecs)!enlist `fast;
  .tst.validateConfig[cfg] mustmatch ();
  .tst.applyConfig cfg;
  .tst.app.runSpecs mustmatch enlist "fast";
  };
 should["reject out-of-range independent coverage thresholds"]{
  names:`coverageFunctionMin`coverageLineMin`coverageCompletenessMin;
  { [n]
    cfg:(enlist n)!enlist 101;
    .tst.invalidConfigKeys[cfg] musteq enlist n;
    must[any .tst.validateConfig[cfg] like string[n]," must be between 0 and 100*";
         "each independent coverage threshold must be range checked"]
  } each names;
  };
 should["validate, normalize, and apply coverage source roots"]{
  good:("src";`shared);
  0 musteq count .tst.invalidConfigKeys (enlist `coverageSources)!enlist good;
  previous:@[get;`.tst.app.coverageSources;{()}];
  .tst.applyConfig[(enlist `coverageSources)!enlist good];
  applied:.tst.app.coverageSources;
  .tst.app.coverageSources:previous;
  applied mustmatch ("src";"shared");
  };
 should["reject malformed coverage source roots"]{
  cfg:(enlist `coverageSources)!enlist ("src";42);
  .tst.invalidConfigKeys[cfg] musteq enlist `coverageSources;
  warnings:.tst.validateConfig cfg;
  must[any warnings like "coverageSources must be*";
       "malformed coverageSources must produce a config warning"];
  };
 should["warn for a negative fuzzLimit"]{
  warnings: .tst.validateConfig (enlist `fuzzLimit)!enlist -5;
  0 mustlt count warnings where warnings like "fuzzLimit must be >= 0*";
  };
 should["NOT apply a negative fuzzLimit (default preserved)"]{
  prevFuzz: .tst.output.fuzzLimit;
  .tst.output.fuzzLimit: 100;
  .tst.applyConfig[(enlist `fuzzLimit)!enlist -5];
  applied: .tst.output.fuzzLimit;
  .tst.output.fuzzLimit: prevFuzz;
  applied musteq 100;
  };

 should["apply only a boolean runPerformance setting"]{
  prevPerf:.tst.app.runPerformance;
  .tst.app.runPerformance:0b;
  .tst.applyConfig[(enlist `runPerformance)!enlist 1b];
  appliedGood:.tst.app.runPerformance;
  .tst.applyConfig[(enlist `runPerformance)!enlist "yes"];
  appliedBad:.tst.app.runPerformance;
  .tst.app.runPerformance:prevPerf;
  appliedGood musteq 1b;
  appliedBad musteq 1b;
  };

 should["accept and normalize safe test file patterns"]{
  goodString:"*_spec.q";
  goodList:("test_*.q"; "*_test.q"; "exact.q");
  0 musteq count .tst.invalidConfigKeys (enlist `testFilePatterns)!enlist goodString;
  0 musteq count .tst.invalidConfigKeys (enlist `testFilePatterns)!enlist goodList;

  prevPatterns:@[get; `.resq.config.testFilePatterns; {()}];
  .tst.applyConfig[(enlist `testFilePatterns)!enlist goodString];
  applied:.resq.config.testFilePatterns;
  .resq.config.testFilePatterns:prevPatterns;
  applied mustmatch enlist goodString;
  };

 should["warn and reject unsafe test file patterns"]{
  badPatterns:(
    "";
    ();
    42;
    `test;
    ("test_*.q"; "");
    enlist "nested/test_*.q";
    enlist "nested\\test_*.q";
    enlist "test_*_*.q";
    enlist "control\001.q");
  {
    cfg:(enlist `testFilePatterns)!enlist x;
    .tst.invalidConfigKeys[cfg] musteq enlist `testFilePatterns;
    warnings:.tst.validateConfig cfg;
    must[any warnings like "testFilePatterns must be*";
         "invalid testFilePatterns must produce a config warning"];
    } each badPatterns;
  };

 should["retain existing test file patterns after invalid config"]{
  prevPatterns:@[get; `.resq.config.testFilePatterns; {()}];
  expected:("test_*.q"; "*_test.q");
  .resq.config.testFilePatterns:expected;
  .tst.applyConfig[(enlist `testFilePatterns)!enlist 42];
  applied:.resq.config.testFilePatterns;
  .resq.config.testFilePatterns:prevPatterns;
  applied mustmatch expected;
  };

 should["normalize JSON testFilePatterns strings and lists"]{
  singleJson:"{ \"testFilePatterns\": \"*_spec.q\" }";
  hsym[`$":test_config.json"] 0: enlist singleJson;
  single:.tst.loadConfig "test_config.json";

  listJson:"{ \"testFilePatterns\": [\"test_*.q\", \"*_test.q\"] }";
  hsym[`$":test_config.json"] 0: enlist listJson;
  listed:.tst.loadConfig "test_config.json";

  single[`testFilePatterns] mustmatch enlist "*_spec.q";
  listed[`testFilePatterns] mustmatch ("test_*.q"; "*_test.q");
  };

 should["reject integer vectors and infinities as config scalars"]{
  badValues:(1 2; 0W; -0W);
  {
    cfg:(enlist `reportLimit)!enlist x;
    .tst.invalidConfigKeys[cfg] musteq enlist `reportLimit;
    } each badValues;
  };

 should["fail soft on malformed config roots"]{
  prevPerf:.tst.app.runPerformance;
  .tst.app.runPerformance:0b;
  mustnotthrow[();(.tst.applyConfig;42)];
  applied:.tst.app.runPerformance;

  hsym[`$":test_config.json"] 0:enlist "[1, 2]";
  loaded:.tst.loadConfig "test_config.json";
  .tst.app.runPerformance:prevPerf;

  applied musteq 0b;
  loaded[`testFilePatterns] mustmatch .tst.defaultConfig`testFilePatterns;
  };

 should["use defaults when the config path is a directory"]{
  path:"test_config_directory.json";
  .utl.ensureDir path;
  cfg:.tst.loadConfig path;
  @[hdel;hsym `$path;{}];

  cfg[`runPerformance] musteq .tst.defaultConfig`runPerformance;
  cfg[`testFilePatterns] mustmatch .tst.defaultConfig`testFilePatterns;
  };

 should["use defaults when reading an existing config fails"]{
  hsym[`$":test_config.json"] 0:enlist "{\"runPerformance\":true}";
  `.tst.readConfigLines mock {[handle] '"simulated config read failure"};
  cfg:.tst.loadConfig "test_config.json";

  cfg[`runPerformance] musteq .tst.defaultConfig`runPerformance;
  cfg[`testFilePatterns] mustmatch .tst.defaultConfig`testFilePatterns;
  };
 };

.tst.desc["Config: watchLoaders"]{
 should["accept one loader name or a list, as strings"]{
  0 musteq count .tst.invalidConfigKeys (enlist `watchLoaders)!enlist ".lib.load";
  0 musteq count .tst.invalidConfigKeys (enlist `watchLoaders)!enlist (".lib.load"; ".app.require");
  0 musteq count .tst.invalidConfigKeys (enlist `watchLoaders)!enlist ();
  0 musteq count .tst.validateConfig (enlist `watchLoaders)!enlist enlist ".lib.load";
  };

 should["reject values that are not q function names"]{
  bad:{[v] `watchLoaders in .tst.invalidConfigKeys (enlist `watchLoaders)!enlist v};
  must[bad 42; "a number is not a name"];
  must[bad "not a name"; "a name has no spaces"];
  must[bad (".lib.load"; "1bad"); "a name does not start with a digit"];
  must[bad (".lib.load"; ""); "a name is not empty"];
  must[bad ".lib..load"; "a name has no empty namespace"];
  warnings:.tst.validateConfig (enlist `watchLoaders)!enlist "not a name";
  must[any warnings like "watchLoaders*"; "the warning names the key: ", .Q.s1 warnings];
  };

 should["apply a valid value as a list of strings and ignore an invalid one"]{
  `.resq.config.watchLoaders mock enlist "before";
  .tst.applyConfig (enlist `watchLoaders)!enlist ".lib.load";
  .resq.config.watchLoaders mustmatch enlist ".lib.load";
  .tst.applyConfig (enlist `watchLoaders)!enlist (".lib.load"; ".app.require");
  .resq.config.watchLoaders mustmatch (".lib.load"; ".app.require");
  .tst.applyConfig (enlist `watchLoaders)!enlist "not a name";
  .resq.config.watchLoaders mustmatch (".lib.load"; ".app.require");
  };

 should["default to naming no loader"]{
  (count .tst.defaultConfig`watchLoaders) musteq 0;
  };
 };

.tst.desc["Config: watchExclude"]{
 should["accept relative directory names, globs, and relative paths"]{
  0 musteq count .tst.invalidConfigKeys (enlist `watchExclude)!enlist "node_modules";
  0 musteq count .tst.invalidConfigKeys (enlist `watchExclude)!enlist ("hdb"; "data/partitions"; "202*"; "202*/hdb*");
  0 musteq count .tst.invalidConfigKeys (enlist `watchExclude)!enlist ();
  0 musteq count .tst.validateConfig (enlist `watchExclude)!enlist enlist "build/";
  };

 should["reject absolute paths, traversal segments, and non-strings"]{
  bad:{[v] `watchExclude in .tst.invalidConfigKeys (enlist `watchExclude)!enlist v};
  must[bad 42; "a number is not a directory pattern"];
  must[bad "/abs/path"; "absolute paths are rejected"];
  must[bad "../escape"; "parent traversal is rejected"];
  must[bad ("ok"; ""); "empty entry is rejected"];
  must[bad "a*b*c"; "two stars in one segment exceed q like"];
  must[bad "a[b"; "a pattern q's like refuses is rejected"];
  must[bad ("ok"; "data/[x"); "also in one segment of a path"];
  must[not bad "part[0-9]"; "a character class is a pattern"];
  warnings:.tst.validateConfig (enlist `watchExclude)!enlist "/abs";
  must[any warnings like "watchExclude*"; "the warning names the key: ", .Q.s1 warnings];
  };

 should["apply normalized exclude entries and default empty"]{
  `.resq.config.watchExclude mock enlist "before";
  .tst.applyConfig (enlist `watchExclude)!enlist "./hdb/";
  .resq.config.watchExclude mustmatch enlist "hdb";
  .tst.applyConfig (enlist `watchExclude)!enlist ("node_modules"; "data/hdb/");
  .resq.config.watchExclude mustmatch ("node_modules"; "data/hdb");
  (count .tst.defaultConfig`watchExclude) musteq 0;
  };
 };

::

.tst.desc["a report format the config cannot mean"]{
  should["be reported, not turned into text"]{
    unsupported: {[v] any (.tst.validateConfig .tst.defaultConfig, enlist[`fmt]!enlist v) like "Unsupported format*"};
    unsupported["yaml"] musteq 1b;
    unsupported["junitxml"] musteq 1b;
    unsupported[""] musteq 1b;
    unsupported[5f] musteq 1b;
    unsupported[("junit";"json")] musteq 1b;
    unsupported["JSON"] musteq 0b;
    unsupported["xml"] musteq 0b;
  };
  should["survive a document whose values are all of one type"]{
    / fmt 5 alone used to signal 'type while the file was being read
    doc: .tst.normalizeConfigDocument enlist[`fmt]!enlist 5f;
    (doc`fmt) musteq 5f;
    (`shardUnit in .tst.invalidConfigKeys .tst.defaultConfig, enlist[`shardUnit]!enlist 5f) musteq 1b;
    (`reportProfile in .tst.invalidConfigKeys .tst.defaultConfig, enlist[`reportProfile]!enlist 1b) musteq 1b;
  };
 };

/ From the command line a resq.json that cannot be applied as written stops
/ the run. As a warning, one trailing comma or misspelled key removed
/ `strict` and every configured gate from a pipeline that stayed green.
.tst.testState.badcfg.canRun:
    (0 < count @[system; "which q 2>/dev/null"; {()}]) and
    (0 < count @[system; "which timeout 2>/dev/null"; {()}]);

.tst.testState.badcfg.run:{[configText]
    wd: .resq.util.tempRoot[], "/resq_badcfg_", string[.z.i], "_", string `long$.z.p;
    .resq.util.ensureDir wd, "/tests";
    (hsym `$wd, "/tests/test_s.q") 0: enlist ".tst.desc[\"s\"]{ should[\"asserts nothing\"]{ 1+1; }; };";
    (hsym `$wd, "/resq.json") 0: enlist configText;
    cmd: "true && cd ", (.resq.util.shellQuote wd), " && timeout -k 2 60 q ",
         (.resq.util.shellQuote .resq.HOME, "/resq.q"), " test tests -outDir out",
         " -state-file out/state.json -flake-history out/flake.json",
         " -quarantine-file out/quarantine.json -flake-proposal-file out/proposals.json",
         " > out.txt 2>&1; echo $?";
    exitLines: @[system; cmd; {[err] enlist "-1"}];
    output: "\n" sv @[read0; hsym `$wd, "/out.txt"; {()}];
    if[wd like "*/resq_badcfg_*"; system "rm -rf -- ", .resq.util.shellQuote wd];
    `code`output!("J"$last exitLines; output)
 };

.tst.desc["a resq.json that cannot be applied as written #slow"]{
  should["stop the run instead of dropping the setting"]{
    if[not .tst.testState.badcfg.canRun; :must[1b; "q or timeout unavailable"]];
    / the fixture's one test asserts nothing: with strict applied it fails
    good: .tst.testState.badcfg.run "{\"strict\": true}";
    good[`code] musteq 1;
    (0 < count good[`output] ss "CONFIG ERROR") musteq 0b;
    cases: ("{\"strict\": true,}"; "{\"strct\": true}"; "{\"strict\": \"true\"}"; "[1,2]";
            "{\"fmt\": 5}"; "{\"fmt\": \"yaml\"}"; "{\"shardUnit\": 5}"; "{\"reportProfile\": true}");
    results: .tst.testState.badcfg.run each cases;
    (results`code) musteq (count cases)#1;
    ({0 < count x ss "CONFIG ERROR"} each results`output) musteq (count cases)#1b;
    / stopped before any test ran
    ({0 < count x ss "Tests:"} each results`output) musteq (count cases)#0b;
  };
 };

/ resq.json used to be read from the start directory only. Started in tests/,
/ a suite that is strict from the project root was not strict, and nothing
/ said so. The nearest one from the start directory up is read now.
.tst.desc["the resq.json a run reads"]{
  before{
    root: .resq.util.tempRoot[], "/resq_cfg_above_", string[.z.i], "_", string `long$.z.p;
    .resq.util.ensureDir root, "/proj/tests/unit";
    .tst.registerCleanup[{[d] @[system; "rm -rf -- ", .resq.util.shellQuote d; {}]}; enlist root];
    (hsym `$root, "/proj/resq.json") 0: enlist "{\"strict\": true}";
    `proj mock root, "/proj";
  };
  should["be the one in the start directory, or the nearest above it"]{
    .tst.findConfigFile[proj] musteq proj, "/resq.json";
    .tst.findConfigFile[proj, "/tests"] musteq proj, "/resq.json";
    .tst.findConfigFile[proj, "/tests/unit"] musteq proj, "/resq.json";
    (hsym `$proj, "/tests/resq.json") 0: enlist "{}";
    .tst.findConfigFile[proj, "/tests/unit"] musteq proj, "/tests/resq.json";
  };
  should["not be looked for above the top of a checkout"]{
    .resq.util.ensureDir proj, "/tests/.git";
    / tests/ is the top of a checkout here: the file above it is another project's
    .tst.findConfigFile[proj, "/tests/unit"] musteq "";
    .tst.findConfigFile[proj, "/tests"] musteq "";
  };
  should["have its paths read relative to itself"]{
    cfg: `outDir`stateFile`pluginFiles`coverageSources`benchmarkBaseline`strict!(
      "reports"; "/abs/state.json"; "p/a.q,/abs/b.q"; ("src"; `lib); `base.json; 1b);
    anchored: .tst.anchorConfigPaths["/proj"; cfg];
    anchored[`outDir] musteq "/proj/reports";
    anchored[`stateFile] musteq "/abs/state.json";
    anchored[`pluginFiles] musteq "/proj/p/a.q,/abs/b.q";
    anchored[`coverageSources] musteq ("/proj/src"; `$"/proj/lib");
    anchored[`benchmarkBaseline] musteq `$"/proj/base.json";
    anchored[`strict] musteq 1b;
    / a value of the wrong type is left for validation to reject
    .tst.anchorConfigPaths["/proj"; enlist[`outDir]!enlist 5] musteq enlist[`outDir]!enlist 5;
  };
 };

/ Started below the project directory, a run reads the project's resq.json
/ and keeps its state and test IDs where a run from the project would.
.tst.testState.cfgAbove.canRun: (0 < count @[system; "command -v q 2>/dev/null"; {()}]) and
    0 < count @[system; "command -v timeout 2>/dev/null"; {()}];
.tst.desc["a run started below the project directory #slow"]{
  should["read the project's resq.json and keep state and test IDs with the project"]{
    if[not .tst.testState.cfgAbove.canRun; :must[1b; "q or timeout unavailable"]];
    root: .resq.util.tempRoot[], "/resq_cfg_run_", string[.z.i], "_", string `long$.z.p;
    .tst.registerCleanup[{[d] @[system; "rm -rf -- ", .resq.util.shellQuote d; {}]}; enlist root];
    .resq.util.ensureDir root, "/proj/tests/unit";
    .resq.util.ensureDir root, "/proj/.git";
    (hsym `$root, "/proj/resq.json") 0: enlist "{\"strict\": true, \"outDir\": \"reports\"}";
    / with strict applied, the test that asserts nothing fails
    (hsym `$root, "/proj/tests/unit/test_a.q") 0: enlist
      ".tst.desc[\"a\"]{ should[\"assert nothing\"]{ 1+1; }; should[\"pass\"]{ 1 musteq 1 }; };";
    run: {[dir; args]
      cmd: "true && cd ", (.resq.util.shellQuote dir), " && timeout -k 2 60 q ",
           (.resq.util.shellQuote .resq.HOME, "/resq.q"), " test ", args, " -json > out.txt 2>&1; echo $?";
      code: "J"$last @[system; cmd; {[err] enlist "-1"}];
      `code`output!(code; "\n" sv @[read0; hsym `$dir, "/out.txt"; {()}])};
    proj: root, "/proj";
    fromRoot: run[proj; "tests"];
    fromRoot[`code] musteq 1;
    rootRows: (.j.k raze read0 hsym `$proj, "/reports/test-results.json")`tests;
    fromBelow: run[proj, "/tests/unit"; "."];
    fromBelow[`code] musteq 1;
    (0 < count fromBelow[`output] ss "resQ: using ", proj, "/resq.json") musteq 1b;
    belowRows: (.j.k raze read0 hsym `$proj, "/reports/test-results.json")`tests;
    ({x`file} each belowRows) musteq 2#enlist "tests/unit/test_a.q";
    ({x`testId} each belowRows) musteq {x`testId} each rootRows;
    ({x`status} each belowRows) musteq ("fail"; "pass");
    / one .resq/, the project's
    (.resq.util.pathExists proj, "/.resq/last-run.json") musteq 1b;
    (.resq.util.pathExists proj, "/tests/unit/.resq") musteq 0b;
    / a path typed on the command line is relative to where it was typed
    typed: run[proj, "/tests/unit"; "test_a.q -outDir here -last-failed"];
    typed[`code] musteq 1;
    hereRows: (.j.k raze read0 hsym `$proj, "/tests/unit/here/test-results.json")`tests;
    / -last-failed found the project's state: only the failing test ran
    ({x`testId} each hereRows) musteq enlist first {x`testId} each rootRows;
  };

  should["enable statement coverage under resq test when resq.json sets covStatements"]{
    if[not .tst.testState.cfgAbove.canRun; :must[1b; "q or timeout unavailable"]];
    root: .resq.util.tempRoot[], "/resq_cfg_cov_", string[.z.i], "_", string `long$.z.p;
    .tst.registerCleanup[{[d] @[system; "rm -rf -- ", .resq.util.shellQuote d; {}]}; enlist root];
    .resq.util.ensureDir each (root, "/src"; root, "/tests");
    (hsym `$root, "/src/m.q") 0: ("\\d .m"; "f:{[x] x + 1};"; "\\d .");
    (hsym `$root, "/tests/test_m.q") 0: ("\\l src/m.q"; ".tst.desc[\"m\"]{ should[\"f\"]{ (.m.f 1) musteq 2 } }");
    (hsym `$root, "/resq.json") 0: enlist "{\"covStatements\": true, \"coverageSources\": [\"src\"]}";
    cmd: "cd ", .resq.util.shellQuote[root], " && ", .resq.util.shellQuote[.resq.HOME, "/bin/resq"],
        " test tests -json -quiet -outDir out -state-file s.json -flake-history f.json -quarantine-file q.json -flake-proposal-file p.json 2>&1; echo exit=$?";
    out: @[system; "sh -c ", .resq.util.shellQuote cmd; {[e] enlist "exit=-1"}];
    (last out) musteq "exit=0";
    .resq.util.isFile[root, "/out/coverage.json"] musteq 1b;
    covDoc: .j.k raze read0 hsym `$root, "/out/coverage.json";
    covDoc[`summary;`statementMode] musteq 1b;
    covDoc[`summary;`linesHit] musteq 1f;
  };

  should["accept symbol atoms for path config keys and keep deprecated qNamespaceExports false"]{
    symCfg: `outDir`stateFile`flakeHistoryFile`quarantineFile`flakeProposalFile`benchmarkBaseline!(
        `reports; `state.json; `flake.json; `q.json; `prop.json; `base.json);
    (.tst.validateConfig symCfg) mustmatch ();
    (.tst.invalidConfigKeys symCfg) mustmatch `symbol$();
    .tst.applyConfig (enlist `qNamespaceExports)!enlist 1b;
    .tst.qNamespaceExports musteq 0b;
  };
 };

