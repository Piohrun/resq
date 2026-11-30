/ Run against a fresh host process so the outer self-suite cannot mask leaks.
.tst.testState.embedded.run:{[scenario]
    wd:first system "mktemp -d ",.utl.shellQuote[.utl.tempRoot[],"/resq-embedded-test-XXXXXXXX"];
    .tst.registerCleanup[{system "rm -rf -- ",.utl.shellQuote x};enlist wd];
    probe:.resq.HOME,"/tests/fixtures/embedded/probe.q";
    cmd:"cd ",.utl.shellQuote[wd]," && timeout -k 2 45 q ",.utl.shellQuote[probe],
        " ",.utl.shellQuote[.resq.HOME]," ",scenario," -q -e 1 > out.txt 2>&1; echo $?";
    code:"J"$last system "sh -c ",.utl.shellQuote cmd;
    output:"\n" sv read0 hsym `$wd,"/out.txt";
    must[0=code;output];
    must["EMBEDDED_OK" in "\n" vs output;output];
 };
.tst.desc["embedded public run API #slow"]{
    should["return independent results across success, failure and filtering"]{
        .tst.testState.embedded.run "repeated";
    };
    should["restore scoped run metadata after a nested callback returns or raises"]{
        .tst.testState.embedded.run "nestedState";
    };
    should["restore host callbacks, timer, directory and namespace"]{
        .tst.testState.embedded.run "callbacks";
    };
    should["clean fixtures, mocks, tasks and handles after a load failure"]{
        .tst.testState.embedded.run "cleanup";
    };
    should["reject unsupported and nested calls before loading tests"]{
        .tst.testState.embedded.run "validation";
    };
    should["restore coverage instrumentation across repeated calls"]{
        .tst.testState.embedded.run "coverage";
    };
    should["preserve rebound parent namespaces and retry outstanding coverage restoration"]{
        .tst.testState.embedded.run "coverageRestoreFailure";
    };
    should["fail cleanly when temporary history cannot be created"]{
        .tst.testState.embedded.run "tempFailure";
    };
    should["preserve an existing qutil application loader across runs"]{
        .tst.testState.embedded.run "qutil";
    };
    should["restore host state after a framework setup exception"]{
        .tst.testState.embedded.run "setupFailure";
    };
    should["preserve existing default root aliases while binding DSL in test source"]{
        .tst.testState.embedded.run "rootAliases";
    };
    should["put a bare-named function back where the test file loaded it, across runs"]{
        .tst.testState.embedded.run "bareNames";
    };
    should["restore partition state after a directory fixture with and without a host database"]{
        .tst.testState.embedded.run "partitionState";
    };
    should["set up and tear down a null-valued session fixture exactly once"]{
        .tst.testState.embedded.run "nullSession";
    };
    should["preserve host root globals when .resq.noRootExports is enabled"]{
        wd:first system "mktemp -d ",.utl.shellQuote[.utl.tempRoot[],"/resq-emb-noroot-XXXXXXXX"];
        .tst.registerCleanup[{system "rm -rf -- ",.utl.shellQuote x};enlist wd];
        (hsym `$wd,"/test_ok.q") 0: enlist ".tst.desc[\"ok\"]{ should[\"runs\"]{ 1 musteq 1 }; };";
        (hsym `$wd,"/host.q") 0: (
            "after: 999; before: 888; skip: 777; retry: 666; mock: 555;";
            ".resq.noRootExports: 1b;";
            "system \"l \", ",(.tst.renderValueFull .resq.HOME,"/lib/init.q"),";";
            "if[not (after;before;skip;retry;mock) ~ 999 888 777 666 555; '\"clobbered\"];";
            "res: .resq.run[enlist \"test_ok.q\"; ()!()];";
            "if[not 0 = res`exitCode; '\"run failed\"];";
            "if[not (after;before;skip;retry;mock) ~ 999 888 777 666 555; '\"clobbered after run\"];";
            "-1 \"NOROOT_OK\";";
            "exit 0");
        cmd:"cd ",.utl.shellQuote[wd]," && timeout -k 2 30 q host.q -q -e 1 > out.txt 2>&1; echo $?";
        code:"J"$last system "sh -c ",.utl.shellQuote cmd;
        output:"\n" sv read0 hsym `$wd,"/out.txt";
        must[0=code;output];
        must["NOROOT_OK" in "\n" vs output;output];
    };

    should["support rootLoad and restore session settings even if finish fails"]{
        wd:first system "mktemp -d ",.utl.shellQuote[.utl.tempRoot[],"/resq-emb-rootload-XXXXXXXX"];
        .tst.registerCleanup[{system "rm -rf -- ",.utl.shellQuote x};enlist wd];
        (hsym `$wd,"/test_root.q") 0: (
            "rootNsSeen: system \"d\";";
            ".tst.desc[\"rootLoad\"]{";
            "  should[\"loads directly into root namespace\"]{";
            "    rootNsSeen musteq `.;";
            "    (legacyHelper 21) musteq 42;";
            "    system \"P 4\";";
            "    system \"c 15 60\";";
            "  };";
            " };");
        (hsym `$wd,"/host.q") 0: (
            "legacyHelper:{[x] x * 2};";
            "system \"P 7\"; system \"c 25 80\";";
            "system \"l \", ",(.tst.renderValueFull .resq.HOME,"/lib/init.q"),";";
            "res: .resq.run[enlist \"test_root.q\"; enlist[`rootLoad]!enlist 1b];";
            "if[not 0 = res`exitCode; '\"rootLoad run failed: \", res`frameworkError];";
            "if[not (7i ~ system \"P\") and (25 80i ~ system \"c\"); '\"session settings not restored\"];";
            "/ Simulate finish throwing before finalizeSpecResources: fallback restore must still recover P and c.";
            ".resq.api.finish:{[a;b;c] '\"forced finish failure\"};";
            "res2: .resq.run[enlist \"test_root.q\"; enlist[`rootLoad]!enlist 1b];";
            "if[0 = res2`exitCode; '\"expected failure from finish\"];";
            "if[not (7i ~ system \"P\") and (25 80i ~ system \"c\"); '\"fallback restore missed session settings\"];";
            "-1 \"ROOTLOAD_OK\";";
            "exit 0");
        cmd:"cd ",.utl.shellQuote[wd]," && timeout -k 2 30 q host.q -q -e 1 > out.txt 2>&1; echo $?";
        code:"J"$last system "sh -c ",.utl.shellQuote cmd;
        output:"\n" sv read0 hsym `$wd,"/out.txt";
        must[0=code;output];
        must["ROOTLOAD_OK" in "\n" vs output;output];
    };
};
