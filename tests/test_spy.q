/ Note: When spying, you must call the global function, not a local variable.
/ Using `f set {...} directly (without local assignment) ensures f[...] calls the spy.

.tst.desc["Spy Verification"]{

    should["verify spy records calls"]{
        / Set global directly - no local variable to shadow the spy
        `f set {[a;b] a+b};
        .tst.spy[`f; (::)];

        res: f[1;2];
        res musteq 3;

        .tst.callCount[`f] musteq 1;
        .tst.calledWith[`f; (1;2)] musteq 1b;
        .tst.lastCall[`f] mustmatch (1;2);

        f[10;20];
        .tst.callCount[`f] musteq 2;
    };

    should["verify spy with mock implementation"]{
        / Set global directly - no local variable to shadow the spy
        `g set {[x] x*2};

        .tst.spy[`g; {[x] x*10}];

        res: g[5];
        res musteq 50;
        .tst.callCount[`g] musteq 1;
    };

    should["spy and mockSequence on 104h projections and 105h compositions"]{
        `.spyproj.add10 set +[10;];
        `.spyproj.sum3 set {[a;b;c] a+b+c};
        `.spyproj.part2 set .spyproj.sum3[1];
        `.spyproj.negAdd set ('[neg; +]);
        .tst.spy[`.spyproj.add10; (::)];
        .tst.spy[`.spyproj.part2; (::)];
        .tst.spy[`.spyproj.negAdd; (::)];
        (.spyproj.add10 5) musteq 15;
        (.spyproj.part2[2; 3]) musteq 6;
        (.spyproj.negAdd[4; 6]) musteq -10;
        .tst.callCount[`.spyproj.add10] musteq 1;
        .tst.calledWith[`.spyproj.part2; (2; 3)] musteq 1b;
        .tst.calledWith[`.spyproj.negAdd; (4; 6)] musteq 1b;
        .tst.mockSequence[`.spyproj.add10; (100; 200)];
        (.spyproj.add10 1) musteq 100;
        (.spyproj.add10 2) musteq 200;
    };
};
