/ Exercise source inventory, wrapping, and the CI decision through the launcher.
.tst.testState.derived.run:{[dir]
    cmd:"cd ",.utl.shellQuote[dir]," && ",.utl.shellQuote[.resq.HOME,"/bin/resq"],
        " cover test_app.q --source src -cov-min 100 > output 2>&1; echo $?";
    code:"J"$last system "sh -c ",.utl.shellQuote cmd;
    (code;read0 hsym `$dir,"/coverage.lcov")
 };

.tst.desc["function coverage for derived callables"]{
 should["gate on explicit projections and compositions without counting data indexing"]{
    dir:first system "mktemp -d ",.utl.shellQuote[.utl.tempRoot[],"/resq-derived-XXXXXXXX"];
    .tst.registerCleanup[{system "rm -rf -- ",.utl.shellQuote x};enlist dir];
    .utl.ensureDir dir,"/src";
    (hsym `$dir,"/src/base.q") 0: (".derived.base:{[a;b] a-b};";".derived.base:{[a;b] a+b};");
    (hsym `$dir,"/src/application.q") 0: (
        "\\d .derived";
        "plusTwo:.derived.base[2;];";
        "invertSum:('[neg;+]);";
        "data:(1 2;3 4);";
        "secondColumn:data[;1];";
        "\\d .");
    file:hsym `$dir,"/test_app.q";
    baseTest:".tst.desc[\"derived\"]{should[\"base\"]{.derived.base[1;2] musteq 3}};";
    file 0: ("\\l src/base.q";baseTest);
    missed:.tst.testState.derived.run dir;
    (first missed) musteq 1;
    must[all ("FNF:1";"FNF:2";"FNDA:0,.derived.plusTwo";"FNDA:0,.derived.invertSum") in last missed;
        "an entirely unloaded module must contribute both callables to the gate"];
    file 0: ("\\l src/base.q";"\\l src/application.q";baseTest);
    missed:.tst.testState.derived.run dir;
    (first missed) musteq 1;
    must[all ("FNDA:0,.derived.plusTwo";"FNDA:0,.derived.invertSum") in last missed;
        "loading a projection or composition does not call it"];
    file 0: ("\\l src/base.q";
        "loadDerived:{system \"l \",x};loadDerived \"src/application.q\";";
        ".derived.plusTwo:.derived.base[99;];";baseTest;
        ".tst.desc[\"replacement\"]{should[\"calls replacement\"]{.derived.plusTwo[1] musteq 100;.derived.invertSum[1;2] musteq -3}};");
    stub:.tst.testState.derived.run dir;
    (first stub) musteq 1;
    must[all ("FNDA:0,.derived.plusTwo";"FNDA:1,.derived.invertSum") in last stub;
        "a replacement projection with a different bound argument must not receive source hits"];
    file 0: ("\\l src/base.q";"\\l src/application.q";baseTest;
        ".tst.desc[\"calls\"]{should[\"derived calls\"]{.derived.plusTwo[8] musteq 10;.derived.invertSum[1;2] musteq -3}};");
    hit:.tst.testState.derived.run dir;
    (first hit) musteq 0;
    must[all ("FNDA:1,.derived.plusTwo";"FNDA:1,.derived.invertSum") in last hit;
        "both derived callables must receive independent entry hits"];
 };
};
