/ Native child process: the enclosing self-suite must not pre-initialize resQ.
if["qutil"~.z.x 1;
    system "l ",(.z.x 0),"/pilots/vendor/nugend-qutil/lib/bootstrap.q";
    .utl.DEBUG:1b;
    .utl.PKGLOADING:"host-package";
    .utl.FILELOADING:`:host.q];
if["rootAliases"~.z.x 1; before:11;after:22;should:33;musteq:44;mock:55];
system "l ",(.z.x 0),"/lib/init.q";
.host.check:{[ok;message]if[not ok;'message]};
.host.write:{[path;lines](hsym `$path) 0: lines};
.host.ok:".tst.desc[\"good\"]{should[\"passes\"]{1 musteq 1}};";
.host.write["test_good.q";enlist .host.ok];
.host.write["test_bad.q";enlist ".tst.desc[\"bad\"]{should[\"fails\"]{1 musteq 2};should[\"later\"]{1 musteq 1}};"];
.host.write["test_empty.q";enlist ".application.empty:1;"];
.host.write["test_load.q";enlist "'\"deliberate load failure\";"];
.host.beforeCwd:system "cd";
setenv[`TMPDIR;.host.beforeCwd];
.host.beforeQ:get `.q;
.host.snapshot:{[]get each `.tst`.resq`.utl};
.host.clean:{[before]
    .host.check[before~.host.snapshot[];"framework state leaked"];
    .host.check[.host.beforeCwd~system "cd";"working directory leaked"];
    .host.check[.host.beforeQ~get `.q;"q namespace changed"];
    .host.check[not .utl.pathExists ".resq";"persistent history leaked"];
    .host.check[not any (string key hsym `$ .host.beforeCwd) like "resq-embedded-*";"temporary history leaked"];
 };
.host.expect:{[path;opts;code;rows]
    before:.host.snapshot[];
    r:.resq.run[path;opts];
    .host.check[code=r`exitCode;"unexpected exit code: ",string r`exitCode];
    .host.check[(0=code)~r`passed;"inconsistent passed flag"];
    .host.check[rows=count r`results;"unexpected result count: ",string count r`results];
    .host.check[1j~r`schemaVersion;"unexpected schema"];
    .host.clean before;
    r
 };

.host.nestedState:{[]
    .tst.app.vcsProbe:0b;
    .tst.app.stateNotes:enlist "outer notice";
    .tst.app.hostCounter:0j;
    .host.check[not `runMetadata in key `.tst.app;"expected a fresh host"];
    checkOuter:{[expected]
        .host.check[expected~.tst.captureRunState[];"nested run state changed"];
        .host.check[(enlist "outer notice")~.tst.app.stateNotes;"outer notices changed"];
        .host.check[not `runMetadata in key `.tst.app;"nested metadata leaked"]
     };
    before:.tst.captureRunState[];
    exercise:{[fail]
        .tst.beginRunMetadata[];
        .tst.captureCanonicalRunSnapshot[];
        .tst.recordDiagnostic[`probe;`info;`execution;"nested notice";()!()];
        .tst.finishRunMetadata[];
        .tst.app.hostCounter+:1;
        if[fail;'"nested error"];
        17j
     };
    result:.tst.withIsolatedRunState[exercise;enlist 0b];
    .host.check[17j~result;"nested result changed"];
    checkOuter before;
    .host.check[1j=.tst.app.hostCounter;"successful callback lost unrelated host state"];
    err:.[.tst.withIsolatedRunState;(exercise;enlist 1b);{x}];
    .host.check["nested error"~err;"nested callback error changed"];
    checkOuter before;
    .host.check[2j=.tst.app.hostCounter;"failing callback lost unrelated host state"];
 };

.host.repeated:{[]
    / An existing project's config/history must not configure the API implicitly.
    .host.write["resq.json";enlist "{\"runSpecs\":[\"nothing\"],\"exit\":true}"];
    .tst.app.strict:1b;
    .tst.registerFixtureWithOpts[`host;42;`scope`teardown!(`session;{[x]'"host fixture must not be torn down"})];
    .tst.getFixture `host;
    .tst.registerCleanup[{[x]'"host cleanup must not run"};enlist 1];
    .host.expect["test_bad.q";()!();1;2];
    .host.expect["test_good.q";()!();0;1];
    .host.expect[`test_good.q;()!();0;1];
    .host.expect[("test_good.q";"test_bad.q");()!();1;3];
    .host.expect["test_load.q";()!();4;1];
    .host.expect["test_good.q";()!();0;1];
    .host.expect["missing";()!();4;1];
    .utl.ensureDir "empty";
    .host.expect["empty";()!();3;0];
    .host.expect["test_empty.q";()!();1;0];
    .host.expect["test_empty.q";(enlist `strict)!enlist 1b;4;2];
    .host.expect["test_bad.q";(enlist `failFast)!enlist 1b;1;1];
    .host.expect["test_bad.q";()!();1;2];
    .host.expect["test_good.q";(enlist `runSpecs)!enlist "absent";1;0];
    .host.expect["test_good.q";()!();0;1];
 };

.host.callbacks:{[]
    .z.pg:{[x]`original};
    .z.ts:{[]::};
    system "t 123456";
    .host.originalPg:.z.pg;
    .host.originalTs:.z.ts;
    .host.write["test_callbacks.q";(
        ".z.pg:{[x]`changed};";
        ".z.ps:{[x]::};";
        "system \"t 7\";";
        .host.ok)];
    .host.expect["test_callbacks.q";()!();0;1];
    .host.check[.host.originalPg~.z.pg;"sync callback leaked"];
    .host.check[.host.originalTs~.z.ts;"timer callback leaked"];
    .host.check[123456=system "t";"timer interval leaked"];
    .host.check[@[{get `.z.ps;0b};();{[e]1b}];"new async callback leaked"];
    .host.write["test_callbacks.q";(".z.pg:{[x]`changed};";"system \"cd /\";";"'\"load failure after callback\";")];
    .host.expect["test_callbacks.q";()!();4;1];
    .host.check[.host.originalPg~.z.pg;"load error leaked callback"];
    system "d .host";
    r:.resq.run["test_good.q";()!()];
    .host.check[0=r`exitCode;"non-root invocation failed"];
    .host.check[".host"~string system "d";"namespace leaked"];
    system "d .";
    system "t 0";
 };

.host.cleanup:{[]
    hostHandle:hopen `:host_handle.txt;
    .application.original:{[x]x+1};
    original:.application.original;
    .host.write["test_cleanup.q";(
        ".tst.registerFixtureWithOpts[`owned;42;`scope`teardown!(`session;{[x]`:teardown.txt 0: enlist string x})];";
        ".tst.getFixture `owned;";
        ".tst.mock[`.application.original;{[x]99}];";
        ".tst.registerCleanup[{[]`:cleanup.txt 0: enlist \"cleaned\"};()];";
        ".tst.registerSpecCleanup[{[]'\"deliberate teardown failure\"};()];";
        ".host.leaked:hopen `:leaked.txt;";
        "'\"load failed after setup\";")];
    before:.host.snapshot[];
    r:.resq.run["test_cleanup.q";()!()];
    .host.check[4=r`exitCode;"setup load failure not reflected"];
    .host.check[2=count r`results;"cleanup failure not recorded"];
    .host.check[any `cleanup=r[`results]`kind;"missing cleanup result"];
    .host.check[original~.application.original;"mock leaked"];
    .host.check["42"~first read0 `:teardown.txt;"session fixture not torn down"];
    .host.check["cleaned"~first read0 `:cleanup.txt;"load cleanup not drained"];
    .host.check[@[{x enlist "bad";0b};.host.leaked;{[e]1b}];"load handle leaked"];
    .host.clean before;
    neg[hostHandle] enlist "host still open";
    hclose hostHandle;
    .host.check["host still open"~first read0 `:host_handle.txt;"host handle closed"];
    .host.expect["test_good.q";()!();0;1];
 };

.host.reject:{[opts]
    before:.host.snapshot[];
    e:.[{[o].resq.run["test_forbidden.q";o];"unexpected success"};enlist opts;{[e]e}];
    .host.check[e like "resQ run:*";"invalid call accepted: ",.Q.s1 opts];
    .host.check[not .utl.pathExists "loaded.txt";"invalid call loaded tests"];
    .host.clean before;
 };
.host.validation:{[]
    .host.write["test_forbidden.q";enlist "`:loaded.txt 0: enlist \"loaded\";"];
    .host.reject each (42;enlist 1;("strict";"exit")!11b;
        (enlist `strict)!enlist 1;
        (enlist `isolate)!enlist 1b;
        (enlist `exit)!enlist 0b;
        (enlist `runCoverage)!enlist 1b;
        (enlist `seed)!enlist -1;
        (enlist `outDir)!enlist `a`b;
        (enlist `outDir)!enlist "";
        `strict`strict!01b);
    .host.write["test_nested.q";enlist ".tst.desc[\"nested\"]{should[\"reject nested\"]{e:@[{.resq.run[\"test_good.q\";()!()]};();{[e]e}];must[e like \"resQ run: an execution*\";\"nested call accepted\"]}};"];
    .host.expect["test_nested.q";()!();0;1];
    .tst.mock[`.application.busy;1];
    .host.reject ()!();
    .tst.restore[];
    .tst.coverageEnabled:1b;
    .host.reject ()!();
    .tst.coverageEnabled:0b;
    {[path]
        before:.host.snapshot[];
        e:.[{[p].resq.run[p;()!()];"unexpected success"};enlist path;{[e]e}];
        .host.check[e like "resQ run:*";"invalid paths accepted"];
        .host.clean before;
    } each (();"";42;`;("test_good.q";42));
    .host.expect["test_good.q";()!();0;1];
 };

.host.coverageCallbacks:{[opts]
    .host.write["callbacks.q";(
        "\\d .hostapp";
        "registrations:0;";
        "price:{[x] x+20};if[1b;registrations+:1];";
        "make:{[] {[x] $[x>0;x+1;0]}};";
        "location:{[]first -3#value .z.s};";
        "recur:{[x]$[x>0;1+.z.s[x-1];0]};";
        "entry:{[x] x+1};";
        "entry:(entry;\"pricing-v2\");";
        "\\d .")];
    .host.write["test_callbacks.q";(
        "\\l callbacks.q";
        ".hostapp.saved:.hostapp.price;";
        ".hostapp.inner:.hostapp.make[];";
        ".tst.desc[\"callbacks\"]{should[\"preserves registrations and types\"]{";
        "  .hostapp.registrations musteq 1; type[.hostapp.price] musteq 100h;";
        "  .hostapp.saved[1] musteq 21; .hostapp.inner[1] musteq 2;";
        "  .hostapp.recur[2] musteq 2; (.hostapp.location[] like \"*/callbacks.q\") musteq 1b;";
        "  .hostapp.entry[1] musteq \"pricing-v2\"}};")];
    / The next run loads the same source and calls only the old exported values.
    .host.write["test_retained.q";(
        "\\l callbacks.q";
        ".tst.desc[\"retained callbacks\"]{should[\"keep their original behavior\"]{";
        " .hostapp.saved[2] musteq 22; .hostapp.inner[-1] musteq 0}};")];
    opts[`coverageSources]:enlist "callbacks.q";
    {[opts;mode]
        opts:opts,`covStatements`covBranches!(mode;mode);
        .host.expect["test_callbacks.q";opts;0;1];
        if[mode;
            summary:(.j.k raze read0 `:coverage/coverage.json)`summary;
            / location hands out its own frame. It has an entry probe and no
            / statements to instrument, so it stays out of the statement count.
            .host.check[summary[`statementFunctionsEligible]=summary[`functionsFound]-1;
                "runtime files and explicit roots used different denominators"];
            .host.check[not null summary`statementFunctionsInstrumented;
                "a file with no calls erased the instrumentation count"]];
        .host.check[21=.hostapp.price 1;"named function broke after coverage"];
        .hostapp.price:{[x]x+300};
        .host.check[21=.hostapp.saved 1;"captured callback depended on restored name or helpers"];
        .host.check[0=.hostapp.inner -1;"escaped lambda retained probes from a finished run"];
        .host.expect["test_retained.q";opts;0;1];
        summary:(.j.k raze read0 `:coverage/coverage.json)`summary;
        .host.check[0<summary`functionsInstrumented;"expected active coverage in the second run"];
        .host.check[all 0=summary `functionsHit`statementSitesHit`branchesHit;
            "retained callback recorded coverage in a later run"];
    }[opts;] each 01b;
    .host.write["test_overlay.q";(
        ".hostapp.teamLoad:{[file]system \"l \",file};";
        ".hostapp.teamLoad \"callbacks.q\";";
        ".hostapp.price:{[x]x+300};";
        ".tst.desc[\"overlay\"]{should[\"uses installed implementation\"]{.hostapp.price[1] musteq 301}};")];
    .host.expect["test_overlay.q";opts,`covStatements`covBranches!11b;0;1];
    .host.check[301=.hostapp.price 1;"coverage replaced the installed pricing overlay"];
 };
/ Both source manifests claim the same q name. Only the loaded file owns it.
.host.coverageFileOwnership:{[opts]
    original:.application.covered;
    .host.write["shadow.q";enlist ".application.covered:{[x] x+100};"];
    opts[`coverageSources]:("source.q";"shadow.q");
    .host.expect["test_coverage.q";opts;0;1];
    report:.j.k raze read0 `:coverage/coverage.json;
    files:report`files;
    paths:{last "/" vs x`path} each files;
    active:files paths?"source.q";
    idle:files paths?"shadow.q";
    .host.check[active[`loaded] and not idle`loaded;"expected only source.q to be loaded"];
    .host.check[(first active`functions)`functionInstrumented;"loaded definition missing its wrapper"];
    .host.check[not (first idle`functions)`functionInstrumented;"unloaded definition claimed a wrapper"];
    .host.check[1=report[`summary;`functionsInstrumented];"a shared function name counted twice"];

    / A reload can move the live name while an earlier callback still records hits.
    .host.write["shadow.q";enlist ".application.covered:{[x]x+1};"];
    .host.write["test_shared.q";(
        "\\l source.q";".application.savedFirst:.application.covered;";"\\l shadow.q";
        ".tst.desc[\"both files\"]{should[\"call each definition once\"]{";
        " .application.covered[4] musteq 5; .application.savedFirst[7] musteq 8}};")];
    .host.expect["test_shared.q";opts;0;1];
    report:.j.k raze read0 `:coverage/coverage.json;
    .host.check[2=report[`summary;`functionsInstrumented];"lost a previously installed wrapper"];
    .host.check[all {fn:first x`functions;fn[`functionInstrumented] and 1=fn`hits} each report`files;
        "each file must retain its own instrumented flag and hit"];
    `.application.covered set original;
 };
.host.coverage:{[]
    .host.write["source.q";("\\d .application";"covered:{[x]x+1};";"\\d .")];
    .utl.require (system "cd"),"/source.q";
    original:.application.covered;
    .host.write["test_coverage.q";enlist ".tst.desc[\"coverage\"]{should[\"calls source\"]{.application.covered[1] musteq 2}};"];
    opts:`runCoverage`coverageSources`outDir!(1b;enlist "source.q";"coverage");
    .host.expect["test_coverage.q";opts;0;1];
    .host.check[any (read0 `:coverage/coverage.lcov) like "FNDA:1,*";"coverage hits missing"];
    .host.check[original~.application.covered;"coverage wrapper leaked"];
    .host.check[.utl.pathExists "coverage/coverage.json";"coverage evidence missing"];
    .host.expect["test_coverage.q";opts;0;1];
    .host.check[original~.application.covered;"second coverage wrapper leaked"];
    .host.coverageFileOwnership opts;
    .host.coverageCallbacks opts;
    / A failed coverage helper must not strand a wrapper whose state is removed.
    .resq.require .resq.HOME,"/lib/coverage.q";
    .host.original:original;
    .host.assign:.tst.coverageAssign;
    `.tst.coverageAssign set {[name;definition]
        if[definition~.host.original;:`ok`error!(0b;"deliberate restore failure")];
        .host.assign[name;definition]};
    before:.host.snapshot[];
    r:.resq.run["test_coverage.q";opts];
    .host.check[1=r`exitCode;"coverage cleanup failure passed"];
    .host.check[any `cleanup=r[`results]`kind;"coverage cleanup failure not recorded"];
    .host.check[original~.application.covered;"failed coverage cleanup stranded wrapper"];
    .host.clean before;
    `.tst.coverageAssign set .host.assign;
    .host.expect["test_good.q";()!();0;1];
 };

.host.setupFailure:{[]
    original:.tst.initReporting;
    .tst.initReporting:{[]'"deliberate reporting setup failure"};
    before:.host.snapshot[];
    r:.resq.run["test_good.q";()!()];
    .host.check[1=r`exitCode;"setup failure passed"];
    .host.check[r[`frameworkError] like "*deliberate reporting setup failure*";"setup error missing"];
    .host.check[0=count r`results;"stale results after setup error"];
    .host.clean before;
    `.tst.initReporting set original;
    .host.expect["test_good.q";()!();0;1];
 };

.host.tempFailure:{[]
    old:getenv `TMPDIR;
    before:.host.snapshot[];
    setenv[`TMPDIR;.host.beforeCwd,"/absent"];
    r:.resq.run["test_good.q";()!()];
    setenv[`TMPDIR;old];
    .host.check[1=r`exitCode;"temporary directory failure passed"];
    .host.check[r[`frameworkError] like "temporary directory:*";"temporary directory error missing"];
    .host.check[0=count r`results;"temporary directory failure returned stale rows"];
    .host.clean before;
    .host.expect["test_good.q";()!();0;1];
 };
.host.qutil:{[]
    .host.expect["test_good.q";()!();0;1];
    .host.expect["test_bad.q";()!();1;2];
    .host.expect["test_good.q";()!();0;1];
    .host.write["module.q";enlist ".application.qutilLoaded:42;"];
    .utl.require (system "cd"),"/module.q";
    .host.check[42=.application.qutilLoaded;"host loader broken"];
    .host.check[.utl.DEBUG;"host debug option changed"];
 };

.host.rootAliases:{[]
    names:`before`after`should`musteq`mock;
    .host.check[11 22 33 44 55~get each ` sv' `.,'names;"initialization replaced a host alias"];
    .host.expect["test_good.q";()!();0;1];
    .host.check[11 22 33 44 55~get each ` sv' `.,'names;"test-source DSL replaced a host alias"];
 };

.host.nullSession:{[]
    .host.write["test_session.q";(
        ".tst.registerFixtureWithOpts[`resource;0;`scope`setup`teardown!(`session;";
        "  {[x] h:hopen `:setup;neg[h] \"setup\";hclose h;(::)};";
        "  {[x] h:hopen `:teardown;neg[h] \"teardown\";hclose h})];";
        ".tst.desc[\"null session fixture\"]{";
        " should[\"first\"]{[resource] resource musteq (::)};";
        " should[\"second\"]{[resource] resource musteq (::)};";
        "};")];
    .host.expect["test_session.q";()!();0;2];
    .host.check[(enlist "setup")~read0 `:setup;"session setup did not run exactly once"];
    .host.check[(enlist "teardown")~read0 `:teardown;"session teardown did not run exactly once"];
 };

.host.coverageRestoreFailure:{[]
    .host.write["quote.q";(".prices.parent.quote:{[x] x+1};";".host.loadedQuote:.prices.parent.quote;")];
    opts:`runCoverage`coverageSources`outDir!(1b;enlist "quote.q";"coverage");
    / The application may replace the whole namespace as well as one binding.
    .host.write["test_parent.q";("\\l quote.q";".host.retained:.prices.parent.quote;";
        ".prices.parent:42;";.host.ok)];
    r:.resq.run["test_parent.q";opts];
    / What the application assigned stays, and the run passes: it names the
    / function among those it could not measure.
    .host.check[0=r`exitCode;"a namespace the application replaced failed the run: ",r`frameworkError];
    named:raze {[d] $[(`coverage~d`type) and d[`message] like "Functions of loaded source files were not measured*";
        d[`data;`functions];()]} each r`diagnostics;
    .host.check[any named like "*quote.q:1 .prices.parent.quote";"the replaced function is not named"];
    .host.check[42~.prices.parent;"cleanup overwrote a replacement namespace"];
    .host.check[3=.host.retained 2;"callback lost its implementation"];
    .host.expect["test_good.q";()!();0;1];

    / Simulate a write failure in both the runner and the embedded fallback.
    delete parent from `.prices;
    .host.write["test_denied.q";("\\l quote.q";
        ".tst.coverageAssign:{[n;v] `ok`error!(0b;\"simulated assignment failure\")};";
        ".tst.nativeCoverageAssign:.tst.coverageAssign;";.host.ok)];
    r:.resq.run["test_denied.q";opts];
    .host.check[1=r`exitCode;"failed native retry passed"];
    e:.[.resq.run;("test_good.q";()!());{[message]message}];
    .host.check["resQ run: coverage restoration is pending"~e;"next run lost pending restoration"];
    .host.check[3=.prices.parent.quote 2;"pending wrapper is no longer callable"];
    .resq.require .resq.HOME,"/lib/coverage.q";
    .tst.stopCoverage[];
    .host.check[.host.loadedQuote~.prices.parent.quote;"retry did not restore the original"];
    .host.expect["test_good.q";()!();0;1];
 };

/ A function the source writes without a namespace is a member of the test
/ file's own namespace. Coverage put its original back by the bare name, in
/ whatever namespace was current when it stopped: the host got a root
/ function it never had, and the next run after the source changed failed.
.host.bareNames:{[]
    system "mkdir -p src";
    opts:`runCoverage`coverageSources`outDir!(1b;enlist "src";"coverage");
    .host.write["src/app.q";enlist "add:{[a;b] a+b};"];
    .host.write["test_bare.q";("\\l src/app.q";".tst.desc[\"app\"]{should[\"add\"]{add[1;2] musteq 3}};")];
    r:.resq.run["test_bare.q";opts];
    .host.check[0=r`exitCode;"the first run failed: ",r`frameworkError];
    .host.check[not `add in key `.;"a function of the test file's namespace was left in root"];
    / The source changes between runs, as under a watcher.
    .host.write["src/app.q";enlist "add:{[a;b] b+a};"];
    r:.resq.run["test_bare.q";opts];
    .host.check[0=r`exitCode;"a run after the source changed failed: ",r`frameworkError];
    .host.check[not `add in key `.;"the second run left a function in root"];
    / A host with a root function of that name keeps it, and the run passes.
    `..add set {[a;b] `host};
    r:.resq.run["test_bare.q";opts];
    .host.check[0=r`exitCode;"a host with a function of the same name failed the run: ",r`frameworkError];
    .host.check[`host~(get `..add)[1;2];"the host's own function was replaced"];
 };

.host.partitionState:{[]
    system "mkdir -p fixtures hostdb";
    fixturePath:(.z.x 0),"/tests/fixture_tests/fixtures/a_fixture";
    system "cp -R ",.utl.shellQuote[fixturePath]," fixtures/db";
    .host.write["test_db.q";enlist ".tst.desc[\"db\"]{should[\"partition\"]{fixture `db; .Q.pv musteq enlist 2009.01.01}};"];
    initial:get `.Q;
    .host.expect["test_db.q";()!();0;1];
    .host.check[initial~get `.Q;"fixture partition metadata leaked into a host without a database"];
    / The host serves just its second partition via .Q.view.
    day:fixturePath,"/2009.01.01";
    system "cp -R ",.utl.shellQuote[day]," hostdb/2016.01.01";
    system "cp -R ",.utl.shellQuote[day]," hostdb/2016.01.02";
    testPath:.host.beforeCwd,"/test_db.q";
    system "l hostdb";
    .Q.view enlist 2016.01.02;
    before:select from sometable;
    result:.resq.run[testPath;()!()];
    .host.check[0=result`exitCode;"host partition fixture run failed"];
    .host.check[(enlist 2016.01.02)~.Q.pv;"host partition filter changed"];
    .host.check[before~select from sometable;"host partition query changed"];
    / A suite can catch a bad directory load and continue with a valid fixture.
    broken:.host.beforeCwd,"/fixtures/broken";
    .utl.ensureDir broken;
    .host.write[broken,"/corrupt";enlist "invalid serialized object"];
    .host.write[testPath;(
        ".tst.desc[\"fallback\"]{should[\"recover\"]{";
        "  err:@[.tst.fixture;`broken;{x}];";
        "  (err like \"Fixture load failed*\") musteq 1b;";
        "  must[`sometable in tables `.;\"host table missing after corrupt fixture\"];";
        "  fixture `db; .Q.pv musteq enlist 2009.01.01}};")];
    result:.resq.run[testPath;()!()];
    .host.check[0=result`exitCode;"recovery from a corrupt fixture failed"];
    .host.check[before~select from sometable;"host partition query changed after fixture retry"];
    / Data-only database loading also imports extensionless objects. A host
    / can change cwd after loading a database; restoring its table handles
    / must never treat that unrelated directory as the database root.
    dbDirectory:system "cd";
    system "cd ",.host.beforeCwd;
    `:resqUnrelatedCwdObject set 100;
    .host.write[testPath;enlist ".tst.desc[\"cwd\"]{should[\"restore\"]{fixture `db;.tst.restoreDir[];must[not `resqUnrelatedCwdObject in key `.;\"loaded unrelated object\"]}};"];
    result:.resq.run[testPath;()!()];
    .host.check[0=result`exitCode;"fixture opened the caller's cwd as a database"];
    system "cd ",dbDirectory;
    .host.check[before~select from sometable;"host partition handle changed after cwd round trip"];
 };

(get `$".host.",.z.x 1)[];
-1 "EMBEDDED_OK";
exit 0;
