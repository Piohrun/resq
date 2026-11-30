/ lib/mock.q - Mocking and spying framework

.tst.mockState.store: enlist[`]!enlist(::)
.tst.mockState.removeList:()
.tst.spyLog.calls:()!()
.tst.spyLog.impls:()!()
.tst.seqs:()!()

/ Mocks installed by a suite's beforeAll, for the whole suite. () when the
/ suite has none. Suites nest (a test may run a suite), so the enclosing
/ suite's entry waits on a stack, with the names that were already mocked
/ when this suite began.
.tst.mockState.suite: ();
.tst.mockState.suiteStack: ();
.tst.mockState.mockedBeforeSuite: `symbol$();

.tst.mockedNames:{[] (key[.tst.mockState.store] except `), .tst.mockState.removeList};

/ A suite starts: set aside the enclosing suite's mocks and note what is
/ mocked already, so beforeAll's additions can be told apart.
.tst.beginSuiteMocks:{[]
    .tst.mockState.suiteStack,: enlist (.tst.mockState.suite; .tst.mockState.mockedBeforeSuite);
    .tst.mockState.suite: ();
    .tst.mockState.mockedBeforeSuite: .tst.mockedNames[];
 };

/ Remember the mocks beforeAll installed. After each test every mock is
/ undone, which is right for the test's own; without this it also undid the
/ suite's after the first test, and from the second test on the real
/ dependency ran.
.tst.captureSuiteMocks:{[]
    names: .tst.mockedNames[] except .tst.mockState.mockedBeforeSuite;
    if[0 = count names; .tst.mockState.suite: (); :()];
    inStore: names inter key .tst.mockState.store;
    .tst.mockState.suite: `originals`removeList`names`values`impls`seqs!(
        inStore!.tst.mockState.store inStore; names inter .tst.mockState.removeList; names;
        {@[get; x; {[e] ::}]} each names; .tst.spyLog.impls; .tst.seqs);
 };

/ End of the suite, after afterAll: undo the suite's own mocks, and only
/ those. A suite run from inside a test must leave that test's mocks alone.
.tst.releaseSuiteMocks:{[]
    suite: .tst.mockState.suite;
    if[99h = type suite;
        mockSet: {[n;v] $[not (string n) like ".*"; @[`.;n;:;v]; n set v]};
        originals: suite`originals;
        {[mockSet;n;v] @[{[f;p] f . p}[mockSet]; (n;v); {[e] ::}]}[mockSet]'[key originals; value originals];
        .tst.deleteVar each suite`removeList;
        .tst.mockState.store: (key[originals]) _ .tst.mockState.store;
        .tst.mockState.removeList: .tst.mockState.removeList except suite`removeList];
    if[count .tst.mockState.suiteStack;
        enclosing: last .tst.mockState.suiteStack;
        .tst.mockState.suiteStack: -1 _ .tst.mockState.suiteStack;
        .tst.mockState.suite: enclosing 0;
        .tst.mockState.mockedBeforeSuite: enclosing 1];
 };

/ After a test: undo its mocks, and put the suite's back as beforeAll left
/ them (a test may have mocked the same name again). Spy logs start empty.
.tst.restoreAfterTest:{[]
    suite: .tst.mockState.suite;
    .tst.restore[];
    if[not 99h = type suite; :()];
    mockSet: {[n;v] $[not (string n) like ".*"; @[`.;n;:;v]; n set v]};
    mockSet'[suite`names; suite`values];
    .tst.mockState.store: .tst.mockState.store, suite`originals;
    .tst.mockState.removeList: distinct .tst.mockState.removeList, suite`removeList;
    .tst.spyLog.impls: suite`impls;
    spied: key suite`impls;
    .tst.spyLog.calls: $[count spied; spied!(count spied)#enlist (); ()!()];
    .tst.seqs: suite`seqs;
 };

/ Is this name a view (`name::expression`)? q keeps views in the root
/ namespace, by bare name.
.tst.isView:{[fqn]
    / `..name and `name address the same root member.
    name:string fqn;
    if[name like "..*"; fqn:`$2 _ name];
    fqn in views `.
 };

/ Resolve a mock/spy target symbol with respect to .tst.context, normalizing
/ root bindings to their absolute `..name spelling so `foo and `..foo share
/ one backup, spy log, sequence, and restore record.
.tst.resolveMockTarget:{[name]
    if[not -11h=type name; '"Mock name must be symbol"];
    if[null name; '"Mock name null"];
    fctx: @[get;`.tst.context;{` }];
    fqn: $[(string[name] like ".*") or fctx in ``.; name; ` sv fctx,name];
    if[not "." in string fqn; fqn: ` sv `.,fqn];
    fqn
 };

.tst.mock:{[name;newVal]
    if[not -11h=type name; '"Mock name must be symbol"];
    if[null name; '"Mock name null"];
    fctx: @[get;`.tst.context;{` }];
    rawFqn: $[(string[name] like ".*") or fctx in ``.; name; ` sv fctx,name];
    fqnStr: string rawFqn;
    fqn: .tst.resolveMockTarget name;

    / Validate - cannot mock system namespaces
    systemNs: `.q`.Q`.z`.h`.j`.tst`.resq`.utl;
    if[fqn in systemNs; '"Cannot mock a system namespace"];

    / Helper to set a value regardless of current q namespace
    / For global vars (no dot), use functional update to root namespace
    / For namespaced vars, use regular set
    mockSet: {[n;v] $[not (string n) like ".*"; @[`.;n;:;v]; n set v] };

    / A view cannot be mocked and put back. What q hands over for it is its
    / last value (or nothing, before first use), not its definition, so the
    / "restored" name was a plain variable that no longer followed what it
    / was defined on, for the rest of the run.
    if[.tst.isView fqn;
        '"cannot mock the view ", fqnStr, ": after the test it would be a plain value, no longer a view. Mock the variables it is defined on instead."];
    / Save original state if not already saved
    if[fqn in .tst.mockState.removeList; :mockSet[fqn;newVal]];

    / Tag the lookup outside its value. A legitimate original value of `dne (or
    / any other q value) must never be confused with "name does not exist".
    lookup: @[{[n] (1b; get n)}; fqn; {[err] (0b; err)}];
    exists: 1b ~ first lookup;
    if[not exists;
        / Record the name for removal once it is set. A member of a plain
        / dictionary cannot be read or assigned by a dotted name: the mock
        / signals, and a name recorded before that was "removed" afterwards,
        / which deleted the dictionary's real key.
        result: mockSet[fqn;newVal];
        if[not fqn in .tst.mockState.removeList; .tst.mockState.removeList,: fqn];
        :result];

    if[not fqn in key .tst.mockState.store;
        .tst.mockState.store[fqn]: last lookup];

    mockSet[fqn;newVal]
 }

.tst.partialMock:{[name;partialVal]
    fqn: .tst.resolveMockTarget name;
    orig: @[get; fqn; {[n;e] '"partialMock target not defined: ", string n}[name]];
    if[not 99h=type orig; '"partialMock only supports dictionaries"];
    if[not 99h=type partialVal; '"Partial value must be a dictionary"];
    .tst.mock[fqn; orig, partialVal];
 }

/ Arity-indexed spy wrappers. Each template takes `name` as its first
/ parameter and is projected with the target name when a spy is installed,
/ giving back a function whose remaining arity matches the original. This
/ replaces an earlier value-eval of a constructed q source string, which was
/ correct but a generic injection surface.
.tst.spyTemplates: enlist[0]!enlist {[name] .tst.spyLogCallback[name; ()]; (.tst.spyLog.impls name)[]};
.tst.spyTemplates[1]: {[name; a0] .tst.spyLogCallback[name; enlist a0]; (.tst.spyLog.impls name) . enlist a0};
.tst.spyTemplates[2]: {[name; a0; a1] .tst.spyLogCallback[name; (a0; a1)]; (.tst.spyLog.impls name) . (a0; a1)};
.tst.spyTemplates[3]: {[name; a0; a1; a2] .tst.spyLogCallback[name; (a0; a1; a2)]; (.tst.spyLog.impls name) . (a0; a1; a2)};
.tst.spyTemplates[4]: {[name; a0; a1; a2; a3] .tst.spyLogCallback[name; (a0; a1; a2; a3)]; (.tst.spyLog.impls name) . (a0; a1; a2; a3)};
.tst.spyTemplates[5]: {[name; a0; a1; a2; a3; a4] .tst.spyLogCallback[name; (a0; a1; a2; a3; a4)]; (.tst.spyLog.impls name) . (a0; a1; a2; a3; a4)};
.tst.spyTemplates[6]: {[name; a0; a1; a2; a3; a4; a5] .tst.spyLogCallback[name; (a0; a1; a2; a3; a4; a5)]; (.tst.spyLog.impls name) . (a0; a1; a2; a3; a4; a5)};
.tst.spyTemplates[7]: {[name; a0; a1; a2; a3; a4; a5; a6] .tst.spyLogCallback[name; (a0; a1; a2; a3; a4; a5; a6)]; (.tst.spyLog.impls name) . (a0; a1; a2; a3; a4; a5; a6)};

/ Arity-8 fallback: q's hard lambda-arity ceiling (8) means the templated
/ approach cannot cover it (8 user args + `name` would need 9 params).
/ Construct via `value` on a fixed source string. Inputs to the format are
/ all internally generated, so this re-introduces no user-controlled eval.
.tst.spy8Wrapper:{[name]
    nameStr: .tst.renderValueFull name;
    value "{[a0;a1;a2;a3;a4;a5;a6;a7] .tst.spyLogCallback[",nameStr,"; (a0;a1;a2;a3;a4;a5;a6;a7)]; .tst.spyLog.impls[",nameStr,"] . (a0;a1;a2;a3;a4;a5;a6;a7)}"
 };

.tst.mockFuncArity: .resq.util.funcArity;

.tst.spy:{[name;impl]
    fqn: .tst.resolveMockTarget name;
    orig: @[get; fqn; {[n;e] '"Spy on undefined function: ", string n}[name]];
    if[not (type orig) in 100 101 102 104 105h; '"Not a func"];
    if[impl~(::); impl:orig];
    arity: .tst.mockFuncArity orig;
    if[null arity; '"Not a func"];
    compiled: $[arity in key .tst.spyTemplates;
                .tst.spyTemplates[arity] fqn;
                arity = 8;
                .tst.spy8Wrapper fqn;
                '"Cannot spy on arity-", string[arity], " functions"
              ];
    .tst.spyLog.impls[fqn]: impl;
    .tst.spyLog.calls[fqn]: ();
    .tst.mock[fqn; compiled];
 }

.tst.spyLogCallback:{[name;args]
    if[not name in key .tst.spyLog.calls; .tst.spyLog.calls[name]: ()];
    .tst.spyLog.calls[name],: enlist args
 }
/ Return the recorded call list for a spied target, or () when absent.
/ Direct indexing into a non-empty spyLog.calls dict returns q's missing-key
/ prototype (e.g. ,`long$(), count 1) instead of an empty list.
.tst.spyCallsFor:{[name]
    fqn: .tst.resolveMockTarget name;
    $[fqn in key .tst.spyLog.calls; .tst.spyLog.calls fqn; ()]
 }
.tst.calledWith:{[name;args] any {x ~ y}[args] each .tst.spyCallsFor name}
.tst.callCount:{[name] count .tst.spyCallsFor name}
.tst.lastCall:{[name] calls: .tst.spyCallsFor name; $[count calls; last calls; ()]}
.tst.clearSpyLogs:{[] .tst.spyLog.calls: ()!()}

.tst.restore:{[]
    / Helper to set a value regardless of current q namespace
    mockSet: {[n;v] $[not (string n) like ".*"; @[`.;n;:;v]; n set v] };
    / Undo in the reverse of the order the mocks were made. Names a mock
    / created go first, then each original, the last one saved first: a
    / member mocked after its namespace was saved from the mocked namespace,
    / and written back last it put the mock's value into the restored one.
    if[0<count .tst.mockState.removeList;
        .tst.deleteVar each reverse .tst.mockState.removeList];
    if[0<count .tst.mockState.store;
        { [mockSet;k;v] 
            if[not null k; 
                / Discard the setter's return value and add our own status tag;
                / otherwise an original (`restoreErr;...) value impersonates an
                / error even though restoration succeeded.
                res: .[{[setFn;n;original] setFn[n;original]; (0b; "")};
                         (mockSet;k;v);
                         {[err] (1b; err)}];
                if[1b ~ first res;
                    if[`recordCleanupError in key `.tst;
                        .tst.recordCleanupError[`mockRestore;
                            "Failed to restore mock '", string[k], "': ", last res]
                    ];
                    if[not `recordCleanupError in key `.tst;
                        -1 "ERROR: Failed to restore mock '", string[k], "': ", last res
                    ];
                ]
            ]
        }[mockSet]' [reverse key .tst.mockState.store; reverse value .tst.mockState.store]];
    .tst.mockState.store: enlist[`]!enlist(::);
    .tst.mockState.removeList: ();
    .tst.spyLog.calls: ()!();
    .tst.spyLog.impls: ()!();
    .tst.seqs: ()!();
 }

/ Snapshot the mocks/spies/sequences installed since a point (`names` from
/ mockState.store, `removals` from mockState.removeList) so a file's top-level
/ mocks can be undone after loading and re-applied for each of that file's suites.
.tst.captureMocksSince:{[names;removals]
    addedStore: ((key .tst.mockState.store) except names) except `;
    addedRemovals: .tst.mockState.removeList except removals;
    mocked: distinct addedStore, addedRemovals;
    if[0 = count mocked; :()!()];
    implKeys: mocked inter key .tst.spyLog.impls;
    seqKeys: mocked inter key .tst.seqs;
    `names`values`impls`seqs!(
        mocked;
        {@[get; x; {[e] ::}]} each mocked;
        $[count implKeys; implKeys!.tst.spyLog.impls implKeys; ()!()];
        $[count seqKeys; seqKeys!.tst.seqs seqKeys; ()!()])
 };

/ Re-apply mocks/spies/sequences captured by captureMocksSince.
.tst.applySavedMocks:{[saved]
    if[(not 99h = type saved) or 0 = count saved; :()];
    names: saved`names;
    vals: saved`values;
    if[0 = count names; :()];
    .tst.mock'[names; vals];
    impls: saved`impls;
    if[(99h = type impls) and 0 < count impls;
        .tst.spyLog.impls: .tst.spyLog.impls, impls;
        spied: key impls;
        .tst.spyLog.calls: .tst.spyLog.calls, spied!(count spied)#enlist ()];
    seqs: saved`seqs;
    if[(99h = type seqs) and 0 < count seqs;
        .tst.seqs: .tst.seqs, seqs];
 };

/ Undo the mocks made since a point, given the names the store held then and
/ the removal list as it was, and leave the earlier ones in place. For a test
/ file whose load was cut short, or after capturing a file's top-level mocks.
.tst.restoreMocksSince:{[names;removals]
    mockSet: {[n;v] $[not (string n) like ".*"; @[`.;n;:;v]; n set v] };
    created: .tst.mockState.removeList except removals;
    if[count created; .tst.deleteVar each reverse created];
    added: (key .tst.mockState.store) except names;
    {[mockSet;k]
        if[null k; :()];
        .[{[setFn;n;original] setFn[n;original]; ::}; (mockSet;k;.tst.mockState.store k); {[e] ::}];
      }[mockSet] each reverse added;
    if[count added; .tst.mockState.store: added _ .tst.mockState.store];
    .tst.mockState.removeList: .tst.mockState.removeList except created;
    undone: distinct (added except `), created;
    if[count undone;
        if[count undone inter key .tst.spyLog.impls; .tst.spyLog.impls: (undone inter key .tst.spyLog.impls) _ .tst.spyLog.impls];
        if[count undone inter key .tst.spyLog.calls; .tst.spyLog.calls: (undone inter key .tst.spyLog.calls) _ .tst.spyLog.calls];
        if[count undone inter key .tst.seqs; .tst.seqs: (undone inter key .tst.seqs) _ .tst.seqs]];
 };

/ Helper to properly delete a variable by symbol
.tst.deleteVar:{[sym]
    s: string sym;
    / Delete an absolute root member directly from its dictionary.
    if[(s like "..*") and not "." in 2 _ s; s:2 _ s; sym:`$s];
    / Handle namespaced variables (e.g. .foo.bar)
    / .z callbacks (.z.pg, .z.ps, .z.ts, ...) are not dictionary entries; q
    / unsets one with \x. Without this a handler mocked while unset stayed
    / installed for every later test.
    if[s like ".z.*";
        @[system; "x ", s; {[s;e] -1 "WARN: deleteVar failed for ", s, ": ", e}[s]];
        :()];
    if[s like ".*";
        parts: "." vs s;
        ns: `$ "." sv -1 _ parts;  / namespace (e.g. .foo)
        vn: `$ last parts;          / variable name (e.g. bar)
        .[{x set ![value x;();0b;enlist y]}; (ns;vn); {[n;v;e] -1 "WARN: deleteVar failed for ",string[n],".",string[v],": ",e}[ns;vn]];
        :()
    ];
    / Handle root-level variables (e.g. foo)
    @[{![`.;();0b;enlist x]}; sym; {}];
 }

.tst.mockSequence:{[name;vals]
    fqn: .tst.resolveMockTarget name;
    orig: @[get; fqn; {[n;e] '"mockSequence target not defined: ", string n}[name]];
    r: .tst.mockFuncArity orig;
    if[(null r) or (r < 1j) or (r > 8j); '"mockSequence target is not a supported callable"];
    .tst.seqs[fqn]: vals;
    argNames: `$"a",/:string til r;
    args: ";" sv string argNames;
    wrapper: "{[",args,"] .tst.nextSeq[",(.tst.renderValueFull fqn),"]}";
    .tst.mock[fqn; value wrapper];
 }

.tst.nextSeq:{[name]
    if[not count .tst.seqs[name]; '"Mock sequence exhausted"];
    v: first .tst.seqs[name];
    .tst.seqs[name]: 1 _ .tst.seqs[name];
    v
 }
