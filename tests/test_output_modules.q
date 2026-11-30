.tst.desc["Output Module Support"]{
    should["load text output module"]{
        .tst.loadOutputModule["text"];
        must[`reportText in key `.resq; "the text module must publish .resq.reportText"];
    };

    should["load console alias as text module"]{
        .tst.app.xmlOutput: 0b;
        .tst.loadOutputModule["console"];
        must[`reportText in key `.resq; "the console alias must resolve to the text module"];
    };

    should["load uppercase aliases safely"]{
        .tst.app.xmlOutput: 0b;
        .tst.loadOutputModule["XML"];
        must[`top in key `.tst.output; "an uppercase alias must still load the xml module"];
    };

    should["reporting mode can map xml format to junit output"]{
        prevFmt: .resq.config.fmt;
        prevXmlOutput: .tst.app.xmlOutput;
        prevReport: .resq.report;
        / Formats given on the command line (-json) take the place of fmt;
        / this test is about fmt, so there are none. With them it passed only
        / when an earlier test had happened to load the XML reporter.
        `.tst.app.reportFormats mock `symbol$();
        .resq.config.fmt: `xml;
        .tst.initReporting[];
        result: .tst.app.xmlOutput and (`top in key `.tst.output);
        .resq.config.fmt: prevFmt;
        .tst.app.xmlOutput: prevXmlOutput;
        .resq.report: prevReport;
        must[result; "fmt `xml must select the junit/xml reporter and publish .tst.output.top"];
    };

    should["sanitize converts suite specs into flat rows"]{
        spec: `title`expectations`result!(
            "Suite A";
            (`desc`result`time`message`failures!("Example";`pass;0Nn;"ok";()));
            `pass
        );
        rows: .tst.sanitize spec;
        firstRow: rows 0;
        musteq[firstRow`status; `pass];
        musteq[firstRow`suite; "Suite A"];
        musteq[firstRow`description; "Example"];
    };

    should["unknown output module is warned and rejected safely"]{
        0b musteq .tst.loadOutputModule["missing-module"];
    };

    should["builds canonical report topology once for multi-format dispatch"]{
        .tst.testState.canonicalBuilds:0;
        .tst.testState.canonicalStub:`diagnostics`manifest!(();()!());
        `.tst.canonicalRunModel mock {[rows]
            .tst.testState.canonicalBuilds+:1;
            .tst.testState.canonicalStub};
        `.tst.canonicalDiagnosticOverlay mock {[model]model};
        `.resq.reportText mock {[model]::};
        `.resq.reportJson mock {[model]::};
        rows:enlist `suite`description`status`message`time`failures`assertsRun!(
            "S";"ok";`pass;"";0Nn;();1i);
        .resq.reportSelected[`text`json;11b;rows];
        .tst.testState.canonicalBuilds musteq 1;
    };

    should["tries every selected reporter and then fails closed"]{
        .tst.loadOutputModule["json"];
        diagnosticsBefore:.tst.app.diagnostics;
        `diagnostics mustin key .tst.captureRunState[];
        .tst.testState.reporterContinuation: 0;
        `.resq.reportJson mock {[rows] '"json exploded"};
        `.resq.reportText mock {[rows] .tst.testState.reporterContinuation+:1; ::};
        rows: enlist `suite`description`status`message`time`failures`assertsRun!(
            "S";"ok";`pass;"";0Nn;();1i);
        outcome:.tst.withIsolatedRunState[{[payload]
            @[
                {[data] .resq.reportSelected[`json`text;11b;data]; (0b;"")};
                payload;
                {[e] (1b;.tst.toString e)}]
          };enlist rows];
        .tst.app.diagnostics mustmatch diagnosticsBefore;
        must[first outcome; "a reporter failure must make the reporting phase fail"];
        .tst.testState.reporterContinuation musteq 1;
        must[(0 < count ss[last outcome;"REPORTER_FAILURE"]) and
             (0 < count ss[last outcome;"json exploded"]);
             "the aggregate error must identify the failed reporter; got ",last outcome];
    };

    should["attempts loaded reporters but fails when a requested module is unavailable"]{
        diagnosticsBefore:.tst.app.diagnostics;
        .tst.testState.availableReporterRan: 0;
        `.resq.reportText mock {[rows] .tst.testState.availableReporterRan+:1; ::};
        rows: enlist `suite`description`status`message`time`failures`assertsRun!(
            "S";"ok";`pass;"";0Nn;();1i);
        outcome:.tst.withIsolatedRunState[{[payload]
            @[
                {[data] .resq.reportSelected[`junit`text;01b;data]; (0b;"")};
                payload;
                {[e] (1b;.tst.toString e)}]
          };enlist rows];
        .tst.app.diagnostics mustmatch diagnosticsBefore;
        must[first outcome; "an unavailable requested reporter must fail the phase"];
        .tst.testState.availableReporterRan musteq 1;
        must[(0 < count ss[last outcome;"junit"]) and
             (0 < count ss[last outcome;"unavailable"]);
             "the error must identify the unavailable requested format"];
    };

    should["writes a parseable XML diagnostic and signals when serialization fails"]{
        reportDir: .utl.tempRoot[], "/resq_reporter_", string[.z.i], "_", string `long$.z.p;
        .utl.ensureDir reportDir;
        .tst.registerCleanup[{[p]
            safePrefix: .utl.tempRoot[], "/resq_reporter_";
            if[p like safePrefix,"*";
                system "rm -rf -- ", .utl.shellQuote p]
        };enlist reportDir];
        `.resq.config.outDir mock reportDir;
        `.tst.app.runOutputDir mock reportDir;
        rows: enlist `suite`description`status`message`time`failures`assertsRun!(
            "S";"ok";`pass;"";0Nn;();1i);
        outcome: @[
            {[payload] .resq.writeXmlReport[payload;{[ignored] '"serialize boom"};"broken.xml"];
                       (0b;"")};
            rows;
            {[e] (1b;.tst.toString e)}];
        artifact: reportDir,"/broken.xml";
        must[first outcome; "XML serialization failure must be signalled"];
        must[0 < count ss[last outcome;"XML reporter failed: serialize boom"];
             "the signal must retain the serializer error"];
        must[.utl.pathExists artifact; "a diagnostic XML artifact must still be written"];
        xml: raze read0 .utl.pathToHsym artifact;
        must[xml like "<?xml version=\"1.0\" encoding=\"UTF-8\"?>*";
             "the fallback artifact must declare its encoding"];
        must[0 < count ss[xml;"<error message=\"reporter_failed\">"];
             "the fallback artifact must expose the reporter error"];
    };

    / --- Fix 1: report message rendering (sanitize.q .tst.renderReportMessage) -
    should["renders a list of two failures joined with newline, no q-literal artifact"]{
        msg: .tst.renderReportMessage ("Expected 1 to match 2"; "second failure line");
        / Joined on "\n", a single plain char vector.
        musteq[10h; type msg];
        musteq[msg; "Expected 1 to match 2\nsecond failure line"];
        / No leading `,"` artifact from -3! on a 1-element list shape.
        must[not "," = first msg; "rendered message must not start with a comma"];
    };

    should["renders a single-element failure list with no leading comma-quote"]{
        msg: .tst.renderReportMessage enlist "Expected 1 to match 2";
        musteq[msg; "Expected 1 to match 2"];
        must[not (msg like ",\"*"); "single failure must not render as the q literal ,\"...\""];
    };

    should["caps a huge failure message at reportLimit with a truncation marker"]{
        limit: .tst.output.reportLimit;
        msg: .tst.renderReportMessage enlist 100000 # "x";
        must[(count msg) <= limit; "message must be capped at reportLimit"];
        / NB: both `like` and `ss` treat "[" as a char-class opener, so detect the
        / marker by a literal sliding-window match over the tail rather than a
        / pattern. The marker always lands in the final stretch of the message.
        marker: "... [truncated ";
        tail: (neg 60) # msg;
        windows: { x (til 1 + (count x) - y) +\: til y }[tail; count marker];
        must[any marker ~/: windows; "truncation marker should be present"];
    };

    / --- Fix 2: stripAnsi edge cases (sanitize.q .tst.stripAnsi) --------------
    should["stripAnsi keeps text after a lone ESC"]{
        esc: "\033";
        musteq[.tst.stripAnsi "before",esc,"AFTER"; "beforeAFTER"];
    };

    should["stripAnsi never loses the tail after a non-SGR escape"]{
        esc: "\033";
        out: .tst.stripAnsi "x",esc,"[2J","TAIL";
        must[out like "*TAIL"; "the tail after a non-SGR sequence must survive"];
    };

    should["stripAnsi fully strips a well-formed SGR colour run"]{
        esc: "\033";
        musteq[.tst.stripAnsi "a",esc,"[31m","red",esc,"[0m","b"; "aredb"];
    };

    should["stripAnsi handles empty string and a lone ESC"]{
        esc: "\033";
        musteq[.tst.stripAnsi ""; ""];
        / A string of only ESC drops to empty without error.
        musteq[.tst.stripAnsi enlist esc; ""];
    };

    / --- Fix 1: SLOWEST TESTS must not repeat rows on small suites (5 sublist) -
    / q's take (#) WRAPS when fewer rows exist (5 # 2-row table -> 5 rows); the
    / reporter uses `5 sublist` which caps without wrapping.
    should["5 sublist caps a small table without repeating rows"]{
        t: ([] description: `a`b);
        musteq[5; count 5 # t];
        musteq[2; count 5 sublist t];
    };

    / --- Fix 2/3: central color gate (.tst.useColor) drives fmt.color ----------
    should["color gate globals are defined at load"]{
        must[`useColor in key `.tst; ".tst.useColor must be defined at load"];
        must[`diffColors in key `.tst; ".tst.diffColors must be defined at load"];
    };

    should["fmt.color emits SGR escapes when the gate is on"]{
        `.tst.useColor mock 1b;
        musteq[.tst.fmt.color[`red; "X"]; "\033[31mX\033[0m"];
    };

    should["fmt.color is plain text with no escapes when the gate is off"]{
        `.tst.useColor mock 0b;
        musteq[.tst.fmt.color[`red; "X"]; "X"];
        must[not any "\033" in .resq.color[`green; "OK"]; "no ESC when color off"];
    };

    should["NO_COLOR env keeps the color gate off"]{
        must[(0 = count getenv `NO_COLOR) or not .tst.useColor; "NO_COLOR set => color off"];
    };

    / --- Fix 4: a single failing assertion renders its message ONCE -----------
    / When the joined failures equal the message, the reporter drops the
    / redundant "Error:" line; this exercises the exact dup predicate it uses.
    should["detects when the message duplicates the failures content"]{
        spec: `title`expectations`result!("S"; enlist (`desc`result`time`message`failures!("t"; `fail; 0Nn; "G"; enlist "G")); `fail);
        r: first .tst.sanitize spec;
        flStr: "\n    " sv .resq.renderMsg each (),r`failures;
        must[(.resq.renderMsg r`message) ~ flStr; "dup message must be detected so it prints once"];
    };

    should["extract final structural diffs without repeating summaries"]{
        marker:.tst.diffDetailMarker;
        message:"Expected 1 to match 2",marker,"Value mismatch: 1 vs 2";
        .resq.summaryOnly[message] musteq "Expected 1 to match 2";
        .resq.diffDetail[message] musteq "Value mismatch: 1 vs 2";
        .resq.firstDiffDetail[message;enlist message] musteq "Value mismatch: 1 vs 2";
        .resq.diffDetail["plain failure"] musteq "";
    };
 };

/ Nothing pinned the emitted XML, so a reporter could publish structurally
/ meaningless output and stay green. These build a mixed result set and assert
/ on the generated document directly.
.tst.desc["Reporter XML structure"]{
    should["shared output helpers"]{
        beforeEscape:.tst.output.escapeXml;
        beforeDecimal:.tst.output.decimalSeconds;
        .tst.loadOutputModule["junit"];
        .tst.loadOutputModule["xunit"];
        .tst.loadOutputModule["json"];
        must[beforeEscape~.tst.output.escapeXml;
            "loading reporters must not replace the shared XML escaper"];
        must[beforeDecimal~.tst.output.decimalSeconds;
            "loading reporters must not replace the shared duration formatter"];
        .tst.output.escapeXml["<&"] musteq "&lt;&amp;";
        .tst.output.decimalSeconds[0D00:00:00.000000001] musteq "0.000000001";
        / Float-seconds path: inexact products must not round up a nanosecond.
        .tst.output.decimalSeconds[0.000012] musteq "0.000012000";
        .tst.output.decimalSeconds[0D00:00:00.000012] musteq "0.000012000";
        .tst.output.decimalSeconds[1.5] musteq "1.500000000";
    };

    should["strict JSON encodes arbitrary non-finite values canonically"]{
        safe:.tst.output.jsonSafeValue
            `parameters`durationSeconds!((enlist `limit)!enlist 0w;1f);
        envelope:safe[`parameters;`limit];
        (envelope`kind) musteq "resq-canonical-value";
        (envelope[`codec;`name]) musteq .tst.VALUE_CODEC_NAME;
        rendered:.tst.output.strictJson safe;
        must[0=count ss[rendered;":inf"];
            "strict JSON must not contain a bare infinity token"];
        parsed:.j.k rendered;
        (parsed`durationSeconds) musteq 1f;
    };

    should["XML durations use fixed decimal"]{
        rows:(
            `suite`description`status`message`time`failures`assertsRun!("S";"zero";`pass;"";0D00:00:00.000000000;();1i);
            `suite`description`status`message`time`failures`assertsRun!("S";"tiny";`pass;"";0D00:00:00.000000001;();1i);
            `suite`description`status`message`time`failures`assertsRun!("S";"large";`pass;"";1000D00:00:00.000000000;();1i));
        prevTop:@[get;`.tst.output.top;{::}];
        prevReport:.resq.report;
        .tst.loadOutputModule["junit"];junitXml:.tst.output.top rows;
        .tst.loadOutputModule["xunit"];xunitXml:.tst.output.top rows;
        .tst.output.top:prevTop;.resq.report:prevReport;
        check:{[xml;label]
            must[0<count ss[xml;"time=\"0.000000000\""];
                label,": zero must be a fixed decimal"];
            must[0<count ss[xml;"time=\"0.000000001\""];
                label,": one nanosecond must not use exponent notation"];
            must[0<count ss[xml;"time=\"86400000.000000000\""];
                label,": large durations must remain fixed decimal"];
        };
        check[junitXml;"junit"];
        check[xunitXml;"xunit"];
    };

    should["omit empty and non-material quarantine property boilerplate"]{
        row:.tst.completeResultRow `suite`description`status`assertsRun!(
            `S;"plain";`pass;1i);
        .tst.loadOutputModule["json"];
        jsonRow:.tst.output.jsonRow row;
        row[`quarantine]:`state`active`nonBlocking`observations`passes`failures`flakes`owner`reason`issue`createdAt`expiresAt!(
            "healthy";0b;0b;8j;8j;0j;0j;"";"";"";"";"");
        prevTop:@[get;`.tst.output.top;{::}];
        prevReport:.resq.report;
        .tst.loadOutputModule["junit"];
        junitProps:.tst.output.junitPropertyNode row;
        .tst.loadOutputModule["xunit"];
        xunitProps:.tst.output.xunitPropertyNode row;
        .tst.output.top:prevTop;.resq.report:prevReport;
        junitProps musteq "";
        xunitProps musteq "";
        must[not `quarantine in key jsonRow;
             "an empty quarantine object must not be serialized"];
    };

    should["emit full property replay inputs in JUnit and xUnit"]{
        tail:(240#"p"),"PROPERTY_REPLAY_TAIL";
        row:.tst.completeResultRow `suite`description`status`assertsRun!(
            `S;"property";`fail;1i);
        row[`property]:`originalInput`minimalInput!(
            `nested`input!((enlist `payload)!enlist tail;til 120);
            `nested`input!((enlist `payload)!enlist tail;til 3));
        prevTop:@[get;`.tst.output.top;{::}];
        prevReport:.resq.report;
        .tst.loadOutputModule["junit"];
        junitProps:.tst.output.junitPropertyNode row;
        .tst.loadOutputModule["xunit"];
        xunitProps:.tst.output.xunitPropertyNode row;
        .tst.output.top:prevTop;.resq.report:prevReport;
        must[0<count ss[junitProps;"PROPERTY_REPLAY_TAIL"];
             "JUnit property evidence must retain the full original/minimal input"];
        must[0<count ss[xunitProps;"PROPERTY_REPLAY_TAIL"];
             "xUnit property evidence must retain the full original/minimal input"];
    };

    should["declare exact full results and telemetry profile projections"]{
        prevTop:@[get;`.tst.output.top;{::}];
        prevReport:.resq.report;
        .tst.loadOutputModule["json"];
        row:.tst.output.jsonRow .tst.completeResultRow
            `suite`description`status`assertsRun!("S";"plain";`pass;1i);
        model:`schemaVersion`framework`frameworkVersion`run`summary`tests`performance`coverage`diagnostics`flake`snapshotInventory`benchmarkAnalysis`manifest`events!(
            2;"resQ";"1.8.0";()!();()!();enlist row;();()!();();()!();()!();()!();()!();());
        full:.tst.output.profileRunModel[model;`full];
        results:.tst.output.profileRunModel[model;`results];
        telemetry:.tst.output.profileRunModel[model;`telemetry];
        .tst.output.top:prevTop;.resq.report:prevReport;
        full[`completeness;`evidenceComplete] musteq 1b;
        must[all `manifest`events`coverage in key full;
             "full must preserve release evidence"];
        must[not any `manifest`events`coverage in key results;
             "results must omit and declare non-result sections"];
        results[`completeness;`omittedSections] mustmatch
            ("performance";"coverage";"flake";"snapshotInventory";
             "benchmarkAnalysis";"manifest";"events");
        must[not `attemptHistory in key first telemetry`tests;
             "telemetry rows must omit detailed histories"];
        must[all `testId`status`message`durationSeconds in key first telemetry`tests;
             "telemetry must retain normalized ingestion identity and verdict"];
    };

    / A test's `namespace` is its generated SANDBOX name, which embeds the file's
    / absolute path. Using it as classname/type made CI grouping depend on the
    / checkout directory, so historical runs could never be matched. The SUITE
    / title leads instead; namespace remains a fallback for rows without one.
    should["group by stable suite title, not the path-derived sandbox namespace"]{
        sandboxNs: ".sandbox_S_home_someone_checkout_tests_test_s_q_a1b2c3";
        / `suite` is a SYMBOL, as real result rows carry: the reporter groups with
        / `(t`suite) = x`, which is elementwise on a multi-character string and
        / signals 'length. Build with flip + one-element columns.
        rows: flip `suite`description`status`message`time`failures`assertsRun`file`line`namespace`tags!(
            enlist `$"Order validation"; enlist "grouped"; enlist `fail; enlist "bad";
            enlist 0Nn; enlist enlist "bad"; enlist 1i;
            enlist "/project/tests/test_s.q"; enlist 7i; enlist sandboxNs; enlist ());
        prevTop: @[get; `.tst.output.top; {::}];
        prevReport: .resq.report;
        .tst.loadOutputModule["junit"]; junitXml: .tst.output.top rows;
        .tst.loadOutputModule["xunit"]; xunitXml: .tst.output.top rows;
        .tst.output.top: prevTop; .resq.report: prevReport;

        must[0 < count ss[junitXml;"classname=\"Order validation\""];
             "JUnit classname must be the suite title"];
        must[0 < count ss[xunitXml;"type=\"Order validation\""];
             "xUnit type must be the suite title"];
        must[0 = count ss[junitXml;sandboxNs];
             "the sandbox namespace must not reach the JUnit grouping key"];
        must[0 = count ss[xunitXml;sandboxNs];
             "the sandbox namespace must not reach the xUnit grouping key"];
    };

    / bin/qspec defaults to qspec's testcase names so a CI server's test
    / history (keyed on classname + name) continues across the switch.
    should["write qspec's testcase names under -junit-names qspec"]{
        rows: flip `suite`description`status`message`time`failures`assertsRun`file`line`kind!(
            (`SHA;`SHA;`SHA;`FILE_LOAD_ERROR); ("Generate SHA256";"hash any input";"hash quickly";"tests/x.q");
            `pass`pass`pass`error; ("";"";"";"boom"); 4#0Nn; (();();();enlist "boom"); 1 1 1 0i;
            4#enlist "tests/sha.q"; 5 9 12 0Ni; `test`fuzz`perf`load);
        `.tst.app.junitNames mock `qspec;
        prevTop: @[get; `.tst.output.top; {::}];
        prevReport: .resq.report;
        .tst.loadOutputModule["junit"]; qspecXml: .tst.output.top rows;
        `.tst.app.junitNames mock `resq;
        resqXml: .tst.output.top rows;
        .tst.output.top: prevTop; .resq.report: prevReport;

        must[0 < count ss[qspecXml;"<testcase name=\"should Generate SHA256\""];
             "a should block is named the way qspec names it"];
        must[0 < count ss[qspecXml;"<testcase name=\"it holds that hash any input\""];
             "a holds block is named the way qspec names it"];
        must[0 < count ss[qspecXml;"<testcase name=\"performs hash quickly\""];
             "a perf block is named the way qspec names it"];
        must[0 < count ss[qspecXml;"<testcase name=\"tests/x.q\""];
             "a load error keeps its plain name"];
        must[0 = count ss[qspecXml;"classname="]; "qspec writes no classname"];
        must[0 < count ss[resqXml;"classname=\"SHA\" name=\"Generate SHA256\""];
             "the default keeps resQ's names"];
    };

    / bin/qspec defaults to qspec's own --xunit file (test-suite/test-case with
    / qspec's attribute names), not the xUnit.net v2 schema.
    should["write qspec's --xunit format under -xunit-format qspec"]{
        rows: flip `suite`description`status`message`time`failures`assertsRun`file`line`kind!(
            `SHA`SHA`SHA`SHA`HMAC; ("ok";"bad";"boom";"later";"fuzzed");
            `pass`fail`error`skip`fail; ("";"";"kaboom";"not yet";"");
            5#0Nn; (();("one";"two");enlist "kaboom";();enlist "f"); 2 1 0 0 3i;
            5#enlist "tests/sha.q"; 1 2 3 4 5i; `test`test`test`test`fuzz);
        `.tst.app.xunitFormat mock `qspec;
        prevTop: @[get; `.tst.output.top; {::}];
        prevReport: .resq.report;
        .tst.loadOutputModule["xunit"]; xml: .tst.output.top rows;
        empty: .tst.output.top 0#rows;
        .tst.output.top: prevTop; .resq.report: prevReport;

        must[xml like "<test-suite>\n<test-suite name=\"SHA\"*"; "root and first spec as qspec writes them"];
        must[0 < count ss[xml;"<test-suite name=\"SHA\" reports=\"1\" skips=\"1\" tests=\"3\" errors=\"1\" failures=\"1\" test-cases=\"4\" errors-detail=\"1\" failures-detail=\"3\">"];
             "spec attributes carry qspec's counts"];
        must[0 < count ss[xml;"<test-case name=\"ok\" label=\"should ok\" errors=\"0\" failures=\"0\" skip=\"0\" tests=\"2\"/>"];
             "a passing case is an empty test-case"];
        must[0 < count ss[xml;"label=\"should bad\" errors=\"0\" failures=\"2\""]; "failures count the failure messages"];
        must[0 < count ss[xml;"Failure: two"]; "failure messages go in sysout"];
        must[0 < count ss[xml;"label=\"should boom\" errors=\"1\""]; "an error sets errors"];
        must[0 < count ss[xml;"Error: &apos;kaboom"]; "the error text goes in sysout, escaped"];
        must[0 < count ss[xml;"label=\"should later\" errors=\"0\" failures=\"0\" skip=\"1\""]; "a skip sets skip"];
        must[0 < count ss[xml;"<test-suite name=\"HMAC\" reports=\"1\" skips=\"0\" tests=\"3\" errors=\"0\" failures=\"0\""];
             "qspec counts only should failures in the spec failures attribute"];
        must[0 < count ss[xml;"label=\"it holds that fuzzed\""]; "a holds block is labelled as qspec labels it"];
        must[not xml like "<?xml*"; "qspec's file has no XML declaration"];
        empty musteq "<test-suite/>";
    };

    should["XML groups string suites"]{
        raw:(
            `suite`description`status`assertsRun!("Order validation";"from string";`pass;1i);
            `suite`description`status`assertsRun!(`$"Order validation";"from symbol";`pass;1i);
            `suite`description`status`assertsRun!("Returns";"other suite";`pass;1i));
        completed:.tst.completeResultRow each raw;
        must[all -11h=type each {x`suite} each completed;
             "completeResultRow must normalize every suite to a symbol atom"];
        rows:flip flip completed;
        prevTop:@[get;`.tst.output.top;{::}];
        prevReport:.resq.report;
        .tst.loadOutputModule["junit"];junitXml:.tst.output.top rows;
        .tst.loadOutputModule["xunit"];xunitXml:.tst.output.top rows;
        .tst.output.top:prevTop;.resq.report:prevReport;
        must[0<count ss[junitXml;"<testsuite name=\"Order validation\" tests=\"2\""];
             "JUnit must group multi-character string and symbol suites"];
        must[0<count ss[xunitXml;"type=\"Order validation\""];
             "xUnit must accept the same normalized grouping key"];
    };

    / XML attribute-value normalization collapses a newline to a space, so a
    / multi-line message crammed into message="..." reaches the consumer as one
    / run-on line. Summary in the attribute, full detail in the element body.
    should["keep the XML message attribute single-line and the body complete"]{
        multi: "type\nFile: /project/tests/test_s.q\nSuite: S\nTest: boom";
        rows: flip `suite`description`status`message`time`failures`assertsRun`file`line`namespace`tags!(
            enlist `S; enlist "boom"; enlist `error; enlist multi;
            enlist 0Nn; enlist enlist multi; enlist 0i;
            enlist "/project/tests/test_s.q"; enlist 3i; enlist ""; enlist ());
        prevTop: @[get; `.tst.output.top; {::}];
        prevReport: .resq.report;
        .tst.loadOutputModule["junit"]; junitXml: .tst.output.top rows;
        .tst.output.top: prevTop; .resq.report: prevReport;

        must[0 < count ss[junitXml;"message=\"type ...\""];
             "the attribute must carry a single-line summary with a continuation marker"];
        must[0 < count ss[junitXml;"Suite: S"];
             "the element body must retain the full multi-line detail"];
        / Find the attribute itself and prove no raw newline survives inside it.
        attrStart: first ss[junitXml;"message=\""];
        attrTail: (attrStart + 9) _ junitXml;
        attrText: (first ss[attrTail;"\""]) # attrTail;
        must[not "\n" in attrText; "no raw newline may remain inside the attribute"];
    };

    should["publish source locations in both XML schemas"]{
        rows: enlist `suite`description`status`message`time`failures`assertsRun`file`line`namespace`tags!(
            "S";"located";`fail;"bad";0Nn;enlist "bad";1i;"/project/tests/test_s.q";42i;".spec";());
        prevTop: @[get; `.tst.output.top; {::}];
        prevReport: .resq.report;
        .tst.loadOutputModule["junit"]; junitXml: .tst.output.top rows;
        .tst.loadOutputModule["xunit"]; xunitXml: .tst.output.top rows;
        .tst.output.top: prevTop; .resq.report: prevReport;
        must[0 < count ss[junitXml;"file=\"/project/tests/test_s.q\" line=\"42\""];
             "JUnit must expose file and line attributes"];
        must[0 < count ss[xunitXml;"source-file=\"/project/tests/test_s.q\" source-line=\"42\""];
             "xUnit v2 must expose source-file and source-line attributes"];
    };

    should["publish captured subprocess output in JSON, JUnit and xUnit"]{
        captured: "child says <hello> & keeps going";
        row: `suite`description`status`message`time`failures`assertsRun`file`line`namespace`tags`output!(
            `S;"isolated";`fail;"bad";0Nn;enlist "bad";1i;
            "/project/tests/test_s.q";7i;"";();captured);
        rows: enlist row;
        prevTop: @[get; `.tst.output.top; {::}];
        prevReport: .resq.report;
        .tst.loadOutputModule["junit"]; junitXml: .tst.output.top rows;
        .tst.loadOutputModule["xunit"]; xunitXml: .tst.output.top rows;
        .tst.loadOutputModule["json"]; jsonRow: .tst.output.jsonRow row;
        .tst.output.top: prevTop; .resq.report: prevReport;

        (jsonRow`output) musteq captured;
        must[0 < count ss[junitXml;"<system-out>child says &lt;hello&gt; &amp; keeps going</system-out>"];
             "JUnit must expose escaped captured output in system-out"];
        must[0 < count ss[xunitXml;"<output>child says &lt;hello&gt; &amp; keeps going</output>"];
             "xUnit must expose escaped captured output"];
    };

    should["mark every xunit test with a result CI can read"]{
        rows: (
            `suite`description`status`message`time`failures`assertsRun!("S";"passes";  `pass;  ""; 0Nn; (); 1i);
            `suite`description`status`message`time`failures`assertsRun!("S";"fails";   `fail;  "bad"; 0Nn; enlist "bad"; 1i);
            `suite`description`status`message`time`failures`assertsRun!("S";"errors";  `error; "boom"; 0Nn; enlist "boom"; 0i);
            `suite`description`status`message`time`failures`assertsRun!("S";"skipped"; `skip;  ""; 0Nn; (); 0i));
        / Only one output module is resident at a time; load xunit, then put
        / the previous reporter back so later tests are unaffected.
        prevTop: @[get; `.tst.output.top; {::}];
        prevReport: .resq.report;
        .tst.loadOutputModule["xunit"];
        xml: .tst.output.top rows;
        .tst.output.top: prevTop; .resq.report: prevReport;

        / Without result= every test is indeterminate to an xUnit consumer.
        must[xml like "*result=\"Pass\"*";  "a passing test must be result=Pass"];
        must[xml like "*result=\"Skip\"*";  "a skipped test must be result=Skip"];
        must[xml like "*result=\"Fail\"*";  "a failing test must be result=Fail"];
        / 2 Fail: the assertion failure AND the errored test (xUnit has no third
        / per-test outcome). Both must be included in the failed aggregate.
        (count xml ss "result=\"Fail\"") musteq 2;
        must[xml like "*passed=\"1\"*"; "the assembly must report its passed count"];
        must[xml like "*failed=\"2\"*"; "the assembly must count both failed tests"];
        must[xml like "*schema-version=\"2\"*"; "the root must identify xUnit schema v2"];
        must[xml like "*<collection *"; "tests must be nested inside an xUnit collection"];
        must[xml like "*<failure exception-type=\"resQ.Error\"*";
             "an errored test must be represented as a failed xUnit test"];
        must[not xml like "*<error message=*";
             "per-test errors are not valid xUnit <error> elements"];
    };

    should["mark junit failures, errors and skips with distinct elements"]{
        rows: (
            `suite`description`status`message`time`failures`assertsRun!("S";"passes";  `pass;  ""; 0Nn; (); 1i);
            `suite`description`status`message`time`failures`assertsRun!("S";"fails";   `fail;  "bad"; 0Nn; enlist "bad"; 1i);
            `suite`description`status`message`time`failures`assertsRun!("S";"errors";  `error; "boom"; 0Nn; enlist "boom"; 0i);
            `suite`description`status`message`time`failures`assertsRun!("S";"skipped"; `skip;  ""; 0Nn; (); 0i));
        prevTop: @[get; `.tst.output.top; {::}];
        prevReport: .resq.report;
        .tst.loadOutputModule["junit"];
        xml: .tst.output.top rows;
        .tst.output.top: prevTop; .resq.report: prevReport;

        must[xml like "*<failure*";  "a failing test must emit <failure>"];
        must[xml like "*<error*";    "an errored test must emit <error>"];
        must[xml like "*<skipped*";  "a skipped test must emit <skipped>"];
        must[xml like "*failures=\"1\"*"; "the testsuite must report its failure count"];
        must[xml like "*errors=\"1\"*";   "the testsuite must report its error count"];
        must[xml like "*<testsuites tests=\"4\"*";
             "the root must carry aggregate counts"];
    };

    should["escape XML-hostile characters in both reporters"]{
        rows: enlist `suite`description`status`message`time`failures`assertsRun!(
            "S"; "name <tag> & \"q\""; `fail; "msg <b> & \"q\""; 0Nn; enlist "msg <b> & \"q\""; 1i);

        prevTop: @[get; `.tst.output.top; {::}];
        prevReport: .resq.report;
        .tst.loadOutputModule["xunit"];  xunitXml: .tst.output.top rows;
        .tst.loadOutputModule["junit"];  junitXml: .tst.output.top rows;
        .tst.output.top: prevTop; .resq.report: prevReport;

        {[xml; lbl]
            must[not xml like "*<tag>*";   lbl, ": a raw < > from a test name must be escaped"];
            must[xml like "*&lt;tag&gt;*"; lbl, ": the escaped form must be present"];
            / A bare & would make the document unparseable.
            must[not xml like "*\" & \"*"; lbl, ": a raw ampersand must be escaped"];
         }[xunitXml; "xunit"];
        {[xml; lbl]
            must[not xml like "*<tag>*";   lbl, ": a raw < > from a test name must be escaped"];
            must[xml like "*&lt;tag&gt;*"; lbl, ": the escaped form must be present"];
            must[not xml like "*\" & \"*"; lbl, ": a raw ampersand must be escaped"];
         }[junitXml; "junit"];
    };
 };

.tst.desc["JSON evidence for values q's JSON writer cannot represent"]{
  should["record a dictionary with char, string or list keys in the canonical envelope"]{
    / .j.j writes {""B"":1} for char keys and signals for string or list keys
    kinds: {[v] (.j.k .tst.output.evidenceJson v)`kind} each ("BS"!1 -1; ("ab";"cd")!1 2; (1 2;3 4)!1 2);
    kinds musteq 3#enlist "resq-canonical-value";
  };
  should["find one nested inside a symbol-keyed dictionary or a table"]{
    doc: .j.k .tst.output.evidenceJson `side`qty!("BS"!1 -1; 100);
    doc[`side;`kind] musteq "resq-canonical-value";
    doc[`qty] musteq 100f;
    rows: .j.k .tst.output.evidenceJson ([] sign:("BS"!1 -1; "BS"!1 -1); n:1 2);
    (rows[0;`sign;`kind]) musteq "resq-canonical-value";
    (rows[1;`n]) musteq 2f;
  };
  should["leave dictionaries it can write as they are"]{
    (.tst.output.evidenceJson 1 2!3 4) musteq "{\"1\":3,\"2\":4}";
    (.tst.output.evidenceJson `a`b!1 2) musteq "{\"a\":1,\"b\":2}";
    (.tst.output.evidenceJson ([k:`a`b] v:3 4)) musteq "[{\"k\":\"a\",\"v\":3},{\"k\":\"b\",\"v\":4}]";
  };
 };

.tst.desc["Reports stay well-formed whatever bytes a suite contains"]{
  should["leave well-formed UTF-8 alone"]{
    text: "caf\303\251 \342\202\254 \360\237\230\200";
    .tst.output.cleanUtf8[text; "\\x"] musteq text;
    .tst.output.escapeXml[text] musteq text;
  };
  should["replace each byte that is not UTF-8 with its hex value"]{
    .tst.output.escapeXml["caf\351 latin-1"] musteq "caf\\xE9 latin-1";
    / a lone lead byte, a truncated sequence, an overlong form, a surrogate,
    / a code point above U+10FFFF and stray continuation bytes
    .tst.output.escapeXml["\351"] musteq "\\xE9";
    .tst.output.escapeXml["a\342\202"] musteq "a\\xE2\\x82";
    .tst.output.escapeXml["\300\257"] musteq "\\xC0\\xAF";
    .tst.output.escapeXml["\355\240\200"] musteq "\\xED\\xA0\\x80";
    .tst.output.escapeXml["\364\220\200\200"] musteq "\\xF4\\x90\\x80\\x80";
    .tst.output.escapeXml["\200\277"] musteq "\\x80\\xBF";
  };
  should["replace the two code points XML does not allow"]{
    .tst.output.escapeXml["a\357\277\276b\357\277\277c"] musteq "a\\uFFFEb\\uFFFFc";
  };
  should["write JSON that is UTF-8 and keeps the byte readable"]{
    doc: .tst.output.strictJson enlist[`name]!enlist "caf\351";
    (.tst.output.invalidUtf8 doc) musteq (count doc)#0b;
    ((.j.k doc)`name) musteq "caf\\xE9";
  };
 };

/ A run that never reaches its reporters must not leave the previous run's
/ report for whatever collects artifacts afterwards.
.tst.testState.stale.canRun:
    (0 < count @[system; "which q 2>/dev/null"; {()}]) and
    (0 < count @[system; "which timeout 2>/dev/null"; {()}]);

.tst.desc["a report from an earlier run does not outlive a run that dies #slow"]{
  should["be gone after a run in which a test calls exit"]{
    if[not .tst.testState.stale.canRun; :must[1b; "q or timeout unavailable"]];
    wd: .resq.util.tempRoot[], "/resq_stale_", string[.z.i], "_", string `long$.z.p;
    .resq.util.ensureDir wd;
    .tst.registerCleanup[{[d] @[system; "rm -rf -- ", .resq.util.shellQuote d; {}]}; enlist wd];
    (hsym `$wd, "/test_a.q") 0: enlist ".tst.desc[\"a\"]{ should[\"passes\"]{ 1 musteq 1; }; };";
    / a last parameter left open keeps these two as functions to call later
    run: {[wd;u]
        cmd: "cd ", .resq.util.shellQuote[wd], " && ", .resq.util.shellQuote[.resq.HOME, "/bin/resq"],
            " test . -json -junit -outDir out -state-file out/s.json -flake-history out/f.json",
            " -flake-proposal-file out/p.json >/dev/null 2>&1; echo $?";
        "J"$last @[system; "sh -c ", .resq.util.shellQuote cmd; {[e] enlist "-1"}]}[wd];
    reports: {[wd;u] asc (string key hsym `$wd, "/out") inter ("test-results.json"; "test-results.junit.xml")}[wd];
    run[::] musteq 0;
    reports[::] musteq ("test-results.json"; "test-results.junit.xml");
    (hsym `$wd, "/test_b.q") 0: enlist ".tst.desc[\"b\"]{ should[\"calls exit\"]{ exit 0; }; };";
    run[::] musteq 1;
    reports[::] musteq ();
  };
 };

.tst.desc["JSON numbers are written in full"]{
  should["not depend on the display precision in force"]{
    doc: enlist[`px]!enlist 1234567.891;
    was: system "P";
    (.j.k .tst.output.strictJson doc)[`px] musteq 1234567.891;
    system "P 3";
    low: .tst.output.strictJson doc;
    during: system "P";
    system "P ", string was;
    (.j.k low)[`px] musteq 1234567.891;
    / and the caller's setting is left as it was
    during musteq 3i;
  };
  should["put the precision back when a value cannot be written"]{
    was: system "P";
    outcome: @[{.tst.output.strictJson x; `written}; ("ab";"cd")!1 2; {`signalled}];
    outcome musteq `signalled;
    (system "P") musteq was;
  };
 };

.tst.desc["a float vector with a non-finite item keeps its length in JSON"]{
  should["put only the item JSON cannot hold in the envelope"]{
    safe: .tst.output.jsonSafeValue 1.5 0w 2.5 -0w;
    (count safe) musteq 4;
    (safe 0) musteq 1.5;
    (safe 2) musteq 2.5;
    ((safe 1)`kind) musteq "resq-canonical-value";
    ((safe 3)`kind) musteq "resq-canonical-value";
    doc: .j.k .tst.output.evidenceJson enlist[`failedInputs]!enlist 1.5 0w 2.5;
    (count doc`failedInputs) musteq 3;
  };
  should["leave a finite vector as numbers"]{
    (.tst.output.jsonSafeValue 1.5 2.5) musteq 1.5 2.5;
  };
 };

/ What a CI server reads from the JUnit report.
.tst.testState.junitNames.canRun: 0 < count @[system; "which q 2>/dev/null"; {()}];

.tst.desc["JUnit: what a CI server tells tests apart by #slow"]{
  before{
    wd: .resq.util.tempRoot[], "/resq_junit_names_", string[.z.i], "_", string `long$.z.p;
    .resq.util.ensureDir wd, "/a";
    .resq.util.ensureDir wd, "/b";
    .resq.util.ensureDir wd, "/none";
    .tst.registerCleanup[{[d] @[system; "rm -rf -- ", .resq.util.shellQuote d; {}]}; enlist wd];
    (hsym `$wd, "/a/test_x.q") 0: enlist ".tst.desc[\"pricing\"]{ should[\"rounds\"]{ 1 musteq 1; }; should[\"only in a\"]{ 1 musteq 1; }; };";
    (hsym `$wd, "/b/test_x.q") 0: enlist ".tst.desc[\"pricing\"]{ should[\"rounds\"]{ 1 musteq 1; }; };";
    (hsym `$wd, "/test_bad.q") 0: enlist ".tst.desc[\"broken\"]{ should[\"x\"]{ 1 musteq 1; };";
    `junitRun mock {[wd;words]
        cmd: "cd ", .resq.util.shellQuote[wd], " && ", (.resq.util.shellQuote .resq.HOME, "/bin/resq"),
            " test ", words, " -junit -outDir out -state-file out/s.json -flake-history out/f.json",
            " -flake-proposal-file out/p.json < /dev/null > run.log 2>&1; true";
        @[system; "sh -c ", .resq.util.shellQuote cmd; {[e] ()}];
        read0 hsym `$wd, "/out/test-results.xml"}[wd];
    `attribute mock {[line;name]
        at: ss[line; " ", name, "=\""];
        if[0 = count at; :""];
        rest: (3 + (count name) + first at) _ line;
        (rest ? "\"") # rest};
  };

  should["give tests of the same suite and name in two files different classnames"]{
    if[not .tst.testState.junitNames.canRun; :must[1b; "q unavailable"]];
    xml: junitRun "a b";
    cases: xml where xml like "*<testcase *";
    named: cases where {[attribute;line] "rounds" ~ attribute[line; "name"]}[attribute] each cases;
    (asc attribute[;"classname"] each named) musteq ("pricing (a/test_x)"; "pricing (b/test_x)");
    / a test whose name is in one file only keeps the plain classname
    alone: first cases where {[attribute;line] "only in a" ~ attribute[line; "name"]}[attribute] each cases;
    attribute[alone; "classname"] musteq "pricing";
  };

  should["name a file that failed to load from the run's directory, not from the root of the disk"]{
    if[not .tst.testState.junitNames.canRun; :must[1b; "q unavailable"]];
    xml: junitRun "test_bad.q";
    bad: first xml where xml like "*<testcase *";
    attribute[bad; "name"] musteq "test_bad.q";
    attribute[bad; "classname"] musteq "FILE_LOAD_ERROR";
  };

  should["count to zero in a report of no tests"]{
    if[not .tst.testState.junitNames.canRun; :must[1b; "q unavailable"]];
    xml: junitRun "none";
    root: first xml where xml like "<testsuites*";
    (attribute[root;] each ("tests"; "failures"; "errors"; "skipped")) musteq 4 # enlist enlist "0";
  };

  should["render text reports without type error when suite or description columns hold strings"]{
    .tst.loadOutputModule `text;
    rows: flip `suite`description`status`message`time`failures`assertsRun`quarantine!(
        ("str suite"; "str suite");
        ("asserts nothing"; "fails cleanly");
        (`pass; `fail);
        (""; "boom");
        0D00:00:00.001 0D00:00:00.002;
        ((); enlist "boom");
        0 1i;
        (`state`observations`failures`passes`nonBlocking`owner!(`suspect;3;1;2;0b;""); ()!()));
    mustnotthrow[(); (.resq.reportText; rows)];
  };

  should["render junit and xunit reports without length error on string-typed suite columns"]{
    rows: flip `suite`description`status`message`time`failures`assertsRun!(
        ("short"; "much longer suite name");
        (`; "ok");
        (`pass; `pass);
        (""; "");
        0D00:00:00.001 0D00:00:00.002;
        ((); ());
        1 1i);
    .tst.loadOutputModule `junit;
    jXml: .tst.output.junitTop rows;
    must[0 < count ss[jXml; "unspecified"]; "junit must treat null symbol description as unspecified"];
    must[0 < count ss[jXml; "much longer suite name"]; "junit must render varying-length string suites"];
    .tst.loadOutputModule `xunit;
    xXml: .tst.output.xunitTop rows;
    must[0 < count ss[xXml; "unspecified"]; "xunit must treat null symbol description as unspecified"];
    must[0 < count ss[xXml; "much longer suite name"]; "xunit must render varying-length string suites"];
    xqXml: .tst.output.xunitQspecTop rows;
    must[0 < count ss[xqXml; "much longer suite name"]; "qspec xunit must render varying-length string suites"];
  };
 };

.tst.desc["Structured failureDetails, errorDetail, and skipReason in JSON reports #slow"]{
  should["emit structured failure diffs, parsed backtrace frames, and skipReason consistently in normal, isolated, and telemetry modes"]{
    if[not .tst.testState.junitNames.canRun; :must[1b; "q unavailable"]];
    dir: .resq.util.tempRoot[], "/resq_structured_json_", string[.z.i], "_", string `long$.z.p;
    .resq.util.ensureDir dir;
    .tst.registerCleanup[{[d] @[system; "rm -rf -- ", .resq.util.shellQuote d; {}]}; enlist dir];
    (hsym `$dir, "/test_structured.q") 0: (
        ".sd.boom:{[] '\"structured_boom\"};";
        ".tst.desc[\"structured\"]{";
        "  should[\"passes cleanly\"]{ 1 musteq 1; };";
        "  should[\"fails with multiple assertions\"]{";
        "    1 musteq 2;";
        "    10 mustlt 5;";
        "    must[0b; \"plain must\"];";
        "  };";
        "  should[\"throws nested runtime error\"]{ .sd.boom[]; };";
        "  skip[\"not yet implemented\"]{ 1 musteq 1; };";
        "  pending[\"waiting on schema\"];";
        "};");
    runMode:{[dir;outName;extra]
        cmd: "cd ", .resq.util.shellQuote[dir], " && ", .resq.util.shellQuote[.resq.HOME, "/bin/resq"],
            " test test_structured.q -json ", extra, " -outDir ", outName,
            " -state-file ", outName, "/s.json -flake-history ", outName, "/f.json",
            " -flake-proposal-file ", outName, "/p.json > ", outName, ".log 2>&1; echo $?";
        code: "J"$last @[system; "sh -c ", .resq.util.shellQuote cmd; {[e] enlist "-1"}];
        repPath: dir, "/", outName, "/test-results.json";
        valCmd: "python3 ", .resq.util.shellQuote[.resq.HOME, "/tools/validate_report.py"], " ",
            .resq.util.shellQuote[repPath], " 2>&1; echo $?";
        valOut: @[system; "sh -c ", .resq.util.shellQuote valCmd; {[e] enlist "-1"}];
        (code; "J"$last valOut; "\n" sv -1 _ valOut; .j.k "\n" sv read0 hsym `$repPath)
      }[dir];

    checkFull:{[label;res]
        (res 0) musteq 1;
        must[0 = res 1; label, " validate_report failed: ", res 2];
        doc: res 3;
        byDesc: {[rows;d] first rows where {x~y}[d;] each rows[;`description]}[doc`tests;];

        pRow: byDesc "passes cleanly";
        (count pRow`failureDetails) musteq 0;
        (count pRow`errorDetail) musteq 0;
        pRow[`skipReason] musteq "";

        fRow: byDesc "fails with multiple assertions";
        (count fRow`errorDetail) musteq 0;
        fRow[`skipReason] musteq "";
        fds: fRow`failureDetails;
        (count fds) musteq 3;
        fd0: fds 0;
        fd0[`assertion] musteq "musteq";
        ("j"$fd0`ordinal) musteq 1j;
        fd0[`expected] musteq enlist "2";
        fd0[`actual] musteq enlist "1";
        fd0[`expectedType] musteq "-7h";
        fd0[`actualType] musteq "-7h";
        must[0 = count ss[fd0`summary; "--- diff ---"]; label, ": failureDetail.summary must not embed diff block"];
        must[(`diff in key fd0) and 0 < count fd0`diff; label, ": musteq failureDetail must carry structured diff"];
        fd1: fds 1;
        fd1[`assertion] musteq "mustlt";
        ("j"$fd1`ordinal) musteq 2j;
        fd1[`expected] musteq enlist "5";
        fd1[`actual] musteq "10";
        fd2: fds 2;
        fd2[`assertion] musteq "must";
        ("j"$fd2`ordinal) musteq 3j;
        fd2[`summary] musteq "plain must";

        eRow: byDesc "throws nested runtime error";
        (count eRow`failureDetails) musteq 0;
        ed: eRow`errorDetail;
        ed[`signal] musteq "structured_boom";
        ed[`phase] musteq "test";
        ed[`file] musteq "test_structured.q";
        ed[`suite] musteq "structured";
        ed[`test] musteq "throws nested runtime error";
        must[0 < count ed`frames; label, ": errorDetail must parse stack frames"];
        must[any {[f] (f[`function] ~ ".sd.boom") or 0 < count ss[f`raw; ".sd.boom"]} each ed`frames;
            label, ": parsed frames must contain .sd.boom"];
        must[0 < "j"$ed`omittedRunnerFrames; label, ": runner frames must be counted in omittedRunnerFrames"];

        sRow: byDesc "SKIP: not yet implemented";
        sRow[`skipReason] musteq "not yet implemented";
        pendRow: byDesc "PENDING: waiting on schema";
        pendRow[`skipReason] musteq "waiting on schema";
        / All test rows keep a uniform key set so .j.k decodes tests as a q table (98h).
        (type doc`tests) musteq 98h;
      };

    checkFull["normal"; runMode["out_normal"; ""]];
    checkFull["isolate"; runMode["out_iso"; "-isolate"]];

    tel: runMode["out_tel"; "-report-profile telemetry"];
    (tel 0) musteq 1;
    must[0 = tel 1; "telemetry validate_report failed: ", tel 2];
    telTests: (tel 3)`tests;
    must[all {[r] not any `failureDetails`errorDetail`skipReason in key r} each telTests;
        "telemetry profile must omit structured failure/error/skip fields"];
  };
 };

