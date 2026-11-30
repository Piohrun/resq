/ One row for each setting of a run: the global that holds it, and who may set
/ and read it. resq.json, the embedded API, the arguments of an isolated child
/ and the report's run.config are all read from this table. They used to be
/ six lists, and a setting added to one was missing from another: resq.json
/ switched a gate on inside every isolated child, and the report left out the
/ coverage modes.
/ .
/   name    the setting; its key in resq.json and in .resq.run options
/   global  the global that holds it (` for a setting applied by a function)
/   config  resq.json may set it
/   api     .resq.run may set it
/   scope   `run: decided once for the whole run - the verdict, gates,
/           reporters, selection and history. An isolated child does not take
/           it from resq.json; the parent hands over what the child needs.
/           `test: how tests are found and run. A child reads it like the parent.
/   child   the option that hands the value to an isolated child, "" for none
/           (settings a child gets by a rule of their own are in lib/isolate.q)
/   report  its name in the report's run.config, ` when it is not reported
/   cast    `long or `text when a document's value is converted, else `
.tst.settings:flip `name`global`config`api`scope`child`report`cast!flip (
    (`strict;                   `.tst.app.strict;                   1b;1b;`test;"-strict";                 `strict;                   `);
    (`quiet;                    `.tst.app.quiet;                    0b;0b;`test;"-quiet";                  `quiet;                    `);
    (`failFast;                 `.tst.app.failFast;                 1b;1b;`test;"-fail-fast";              `failFast;                 `);
    (`failHard;                 `.tst.app.failHard;                 1b;0b;`test;"-fail-hard";              `failHard;                 `);
    (`passOnly;                 `.tst.app.passOnly;                 1b;0b;`run; "";                        `passOnly;                 `);
    (`describeOnly;             `.tst.app.describeOnly;             1b;0b;`run; "";                        `describeOnly;             `);
    (`pollutionGuard;           `.tst.app.pollutionGuard;           1b;0b;`test;"";                        `pollutionGuard;           `);
    (`runCoverage;              `.tst.app.runCoverage;              0b;1b;`run; "";                        `runCoverage;              `);
    (`covStatements;            `.tst.coverageStatements;           1b;1b;`run; "";                        `coverageStatements;       `);
    (`coverageMin;              `.tst.app.coverageMin;              1b;0b;`run; "";                        `coverageMin;              `);
    (`coverageFunctionMin;      `.tst.app.coverageFunctionMin;      1b;0b;`run; "";                        `coverageFunctionMin;      `);
    (`coverageLineMin;          `.tst.app.coverageLineMin;          1b;0b;`run; "";                        `coverageLineMin;          `);
    (`coverageCompletenessMin;  `.tst.app.coverageCompletenessMin;  1b;0b;`run; "";                        `coverageCompletenessMin;  `);
    (`allowPartialLineCoverage; `.tst.app.allowPartialLineCoverage; 1b;0b;`run; "";                        `allowPartialLineCoverage; `);
    (`runPerformance;           `.tst.app.runPerformance;           1b;1b;`test;"-perf";                   `runPerformance;           `);
    (`maxTestTime;              `.tst.app.maxTestTime;              1b;1b;`test;"-maxTestTime";            `maxTestTime;              `);
    (`isolate;                  `.tst.app.isolate;                  0b;0b;`run; "";                        `isolate;                  `);
    (`isolateWorkers;           `.tst.app.isolateWorkers;           0b;0b;`run; "";                        `isolateWorkers;           `);
    (`isolateTimeout;           `.tst.app.isolateTimeout;           0b;0b;`run; "";                        `isolateTimeout;           `);
    (`qspecCompat;              `.tst.app.qspecCompat;              1b;1b;`test;"-qspec-compat";           `qspecCompat;              `);
    (`expectationLineAnnotations;`.tst.app.expectationLineAnnotations;1b;0b;`test;"";                      `annotationEnabled;        `);
    (`reportFormats;            `.tst.app.reportFormats;            0b;0b;`run; "";                        `reportFormats;            `);
    (`reportProfile;            `.tst.app.reportProfile;            1b;0b;`run; "";                        `reportProfile;            `);
    (`vcsProbe;                 `.tst.app.vcsProbe;                 1b;0b;`run; "";                        `vcsProbe;                 `);
    (`runSpecs;                 `.tst.app.runSpecs;                 1b;1b;`test;"-only";                   `runSpecs;                 `);
    (`excludeSpecs;             `.tst.app.excludeSpecs;             1b;1b;`test;"-exclude";                `excludeSpecs;             `);
    (`randomOrder;              `.tst.app.randomOrder;              1b;1b;`run; "-random-order";           `randomOrder;              `);
    (`seed;                     `.tst.app.executionSeed;            1b;1b;`run; "";                        `executionSeed;            `long);
    (`lastFailed;               `.tst.app.lastFailed;               1b;0b;`run; "";                        `lastFailed;               `);
    (`failedFirst;              `.tst.app.failedFirst;              1b;0b;`run; "-failed-first";           `failedFirst;              `);
    (`stateFile;                `.tst.app.stateFile;                1b;0b;`run; "";                        `stateFile;                `text);
    (`shardIndex;               `.tst.app.shardIndex;               1b;0b;`run; "";                        `shardIndex;               `long);
    (`shardCount;               `.tst.app.shardCount;               1b;0b;`run; "";                        `shardCount;               `long);
    (`shardUnit;                `.tst.app.shardUnit;                1b;0b;`run; "";                        `shardUnit;                `);
    (`quarantineNonBlocking;    `.tst.app.quarantineNonBlocking;    1b;0b;`run; "-quarantine-non-blocking";`quarantineNonBlocking;    `);
    (`flakeProposals;           `.tst.app.flakeProposalsEnabled;    1b;0b;`run; "";                        `flakeProposalsEnabled;    `);
    (`flakeHistoryFile;         `.tst.app.flakeHistoryFile;         1b;0b;`run; "";                        `flakeHistoryFile;         `text);
    (`quarantineFile;           `.tst.app.quarantineFile;           1b;0b;`run; "";                        `quarantineFile;           `text);
    (`flakeProposalFile;        `.tst.app.flakeProposalFile;        1b;0b;`run; "";                        `flakeProposalFile;        `text);
    (`flakeEvidenceMin;         `.tst.app.flakeEvidenceMin;         1b;0b;`run; "";                        `flakeEvidenceMin;         `long);
    (`flakeFailureMin;          `.tst.app.flakeFailureMin;          1b;0b;`run; "";                        `flakeFailureMin;          `long);
    (`flakeWindow;              `.tst.app.flakeWindow;              1b;0b;`run; "";                        `flakeWindow;              `long);
    (`tagFilter;                `.tst.app.tagFilter;                0b;0b;`test;"-tag";                    `tagFilter;                `);
    (`excludeTagFilter;         `.tst.app.excludeTagFilter;         0b;0b;`test;"-exclude-tag";            `excludeTagFilter;         `);
    (`coverageSources;          `.tst.app.coverageSources;          1b;1b;`run; "";                        `coverageSources;          `);
    (`strictPlugins;            `.tst.app.strictPlugins;            1b;0b;`run; "";                        `strictPlugins;            `);
    (`pluginFiles;              `.tst.app.pluginFiles;              1b;0b;`run; "";                        `pluginFiles;              `);
    (`benchmarkBaseline;        `.tst.app.benchmarkBaseline;        1b;0b;`run; "";                        `benchmarkBaseline;        `);
    (`benchmarkGate;            `.tst.app.benchmarkGate;            1b;0b;`run; "";                        `benchmarkGate;            `);
    (`benchmarkAcceptEnvironment;`.tst.app.benchmarkAcceptEnvironment;1b;0b;`run;"";                       `benchmarkAcceptEnvironment;`);
    (`benchmarkAlphaPercent;    `.tst.app.benchmarkAlphaPercent;    1b;0b;`run; "";                        `benchmarkAlphaPercent;    `long);
    (`benchmarkEffectMin;       `.tst.app.benchmarkEffectMin;       1b;0b;`run; "";                        `benchmarkEffectMin;       `long);
    (`benchmarkMinSamples;      `.tst.app.benchmarkMinSamples;      1b;0b;`run; "";                        `benchmarkMinSamples;      `long);
    (`covBranches;              `.tst.coverageBranches;             1b;1b;`run; "";                        `coverageBranches;         `);
    (`coverageBranchMin;        `.tst.app.coverageBranchMin;        1b;0b;`run; "";                        `coverageBranchMin;        `);
    (`coverageBranchCompletenessMin;`.tst.app.coverageBranchCompletenessMin;1b;0b;`run;"";                 `coverageBranchCompletenessMin;`);
    (`fmt;                      `.resq.config.fmt;                  1b;0b;`run; "";                        `fmt;                      `);
    (`outDir;                   `.resq.config.outDir;               1b;1b;`run; "";                        `outDir;                   `);
    / Not in the report.
    (`xmlOutput;                `.tst.app.xmlOutput;                1b;0b;`run; "";                        `;                         `);
    (`exit;                     `.tst.app.exit;                     1b;0b;`run; "";                        `;                         `);
    (`fuzzLimit;                `.tst.output.fuzzLimit;             1b;1b;`test;"-fuzzLimit";              `;                         `);
    (`reportLimit;              `.tst.output.reportLimit;           1b;0b;`test;"";                        `;                         `);
    (`reportListLimit;          `.tst.output.reportListLimit;       1b;0b;`test;"";                        `;                         `);
    (`qNamespaceExports;        `;                                  1b;0b;`test;"";                        `;                         `);
    (`diffLargeTableThreshold;  `.resq.config.diffLargeTableThreshold;1b;0b;`test;"";                      `;                         `);
    (`diffHugeTableThreshold;   `.resq.config.diffHugeTableThreshold;1b;0b;`test;"";                       `;                         `);
    (`testFilePatterns;         `.resq.config.testFilePatterns;     1b;1b;`test;"";                        `;                         `);
    (`covContexts;              `.tst.coverageContexts;             1b;0b;`run; "";                        `;                         `);
    (`covAttemptContexts;       `.tst.coverageAttemptContexts;      1b;0b;`run; "";                        `;                         `);
    (`coverageContextMax;       `.tst.coverageContextMax;           1b;0b;`run; "";                        `;                         `long);
    (`coverageContextEntryMax;  `.tst.coverageContextEntryMax;      1b;0b;`run; "";                        `;                         `long);
    (`snapshotAudit;            `.tst.app.snapshotAudit;            1b;0b;`run; "";                        `;                         `);
    (`snapshotGate;             `.tst.app.snapshotGate;             1b;0b;`run; "";                        `;                         `);
    (`labels;                   `.tst.app.labels;                   1b;0b;`run; "";                        `;                         `);
    (`finalDiffs;               `.tst.app.finalDiffs;               1b;0b;`test;"";                        `;                         `);
    (`finalDiffLimit;           `.tst.app.finalDiffLimit;           1b;0b;`test;"";                        `;                         `long);
    (`rootLoad;                 `.tst.app.rootLoad;                 1b;1b;`test;"-root-load";              `;                         `);
    (`watchLoaders;             `.resq.config.watchLoaders;         1b;0b;`test;"";                        `;                         `);
    (`watchExclude;             `.resq.config.watchExclude;         1b;0b;`test;"";                        `;                         `);
    / Set on the command line only.
    / A child must load its file into the namespace the parent would have used:
    / bin/qspec -isolate otherwise sandboxed files that qspec loads in root.
    (`qspecDiscovery;           `.tst.app.qspecDiscovery;           0b;0b;`test;"-qspec-discovery";        `;                         `);
    (`coverageInclude;          `.tst.app.coverageInclude;          0b;0b;`run; "";                        `;                         `);
    (`coverageExclude;          `.tst.app.coverageExclude;          0b;0b;`run; "";                        `;                         `);
    (`junitNames;               `.tst.app.junitNames;               0b;0b;`run; "";                        `;                         `);
    (`xunitFormat;              `.tst.app.xunitFormat;              0b;0b;`run; "";                        `;                         `);
    (`scaffold;                 `.tst.app.scaffold;                 0b;0b;`run; "";                        `;                         `);
    (`isolateChild;             `.tst.app.isolateChild;             0b;0b;`run; "";                        `;                         `);
    (`debug;                    `.resq.DEBUG;                       0b;0b;`run; "";                        `;                         `);
    (`mutationTests;            `.tst.app.mutationTests;            0b;0b;`run; "";                        `;                         `);
    (`mutators;                 `.tst.app.mutators;                 0b;0b;`run; "";                        `;                         `);
    (`mutationSince;            `.tst.app.mutationSince;            0b;0b;`run; "";                        `;                         `);
    (`mutationMin;              `.tst.app.mutationMin;              0b;0b;`run; "";                        `;                         `);
    (`maxMutants;               `.tst.app.maxMutants;               0b;0b;`run; "";                        `;                         `));

/ The keys resq.json accepts, and the ones .resq.run accepts.
.tst.configSettingNames:exec name from .tst.settings where config;
.tst.apiSettingNames:exec name from .tst.settings where api;

/ The settings a child must not take from resq.json: the parent has decided
/ them for the whole run.
.tst.runScopeSettingNames:exec name from .tst.settings where config,scope=`run;

/ Every global a setting lives in.
.tst.settingGlobals:exec distinct global from .tst.settings where not null global;

/ The report's run.config: each reported setting that is defined, by the name
/ the report uses.
.tst.reportedSettings:{[]
    rows:select from .tst.settings where not null report;
    held:{[v] @[{[n] (1b;get n)};v;{[e] (0b;::)}]} each rows`global;
    defined:where first each held;
    (rows[`report] defined)!last each held defined
 };

/ The options that hand a setting to an isolated child as it stands: a flag
/ when it is on, a value when it has one. (option; value) pairs.
.tst.childSettingOptions:{[]
    rows:select from .tst.settings where 0<count each child;
    {[option;v] (option;@[get;v;{[e] ()}])}'[rows`child;rows`global]
 };

/ Combinations no single source can check, read from the settings in force.
/ resq.json and the command line were each checked alone: lastFailed in the
/ file with -failed-first on the command line ran as -last-failed, and
/ shardCount in the file with -shard-index was refused as if the count were 1.
.tst.settingConflicts:{[]
    held:{[name;fallback] @[get;` sv `.tst.app,name;fallback]};
    problems:();
    if[(1b~held[`lastFailed;0b]) and 1b~held[`failedFirst;0b];
        problems,:enlist "last-failed and failed-first cannot be used together (resq.json and the command line are read as one)"];
    index:"j"$held[`shardIndex;0j];
    total:"j"$held[`shardCount;1j];
    if[index>=total;
        problems,:enlist "shard-index must be less than shard-count (",string[index]," and ",string[total],")"];
    if[(total>1) and not `full~held[`reportProfile;`full];
        problems,:enlist "sharded runs require report-profile full"];
    if[("j"$held[`flakeWindow;20j])<"j"$held[`flakeEvidenceMin;3j];
        problems,:enlist "flake-window must be greater than or equal to flake-evidence-min"];
    problems
 };
