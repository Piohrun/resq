.tst.desc["Mocking"]{
 should["assign the given value to the named variable"]{
  `foo mock 0;
  foo musteq 0;
  };
 should["assign to a non-fully qualifeid name with respect to the current context"]{
  `.tst.context mock `.foo;
  `foo mock 3;
  .foo.foo musteq 3;
  };
 should["backup a variable if it already exists"]{
  `..foo set 0;
  `..foo mock 1;
  .tst.restore[];
  (get `..foo) musteq 0;
  delete foo from `.;
  };
 should["restore a root binding mocked through both spellings"]{
  `.tst.context mock `.;
  .tst.registerCleanup[{[u] ![`.;();0b;enlist `resqAliasPrice]}; enlist (::)];
  `..resqAliasPrice set 100;
  `resqAliasPrice mock 200;
  `..resqAliasPrice mock 300;
  (get `..resqAliasPrice) musteq 300;
  .tst.restore[];
  (get `..resqAliasPrice) musteq 100;
  };
 should["remove a new root binding mocked through both spellings"]{
  `.tst.context mock `.;
  `..resqAliasCreated mock 200;
  `resqAliasCreated mock 300;
  .tst.restore[];
  (`resqAliasCreated in key `.) musteq 0b;
  };
 should["restore a legitimate dne-valued target instead of deleting it"]{
  .tst.testState.mockDneOriginal: `dne;
  `.tst.testState.mockDneOriginal mock 42;
  .tst.restore[];
  (get `.tst.testState.mockDneOriginal) musteq `dne;
  @[{![`.tst.testState;();0b;enlist x]}; `mockDneOriginal; {}];
  };
 should["restore values shaped like the old restore-error sentinel"]{
  original: (`restoreErr; "ordinary value");
  .tst.testState.mockRestoreTuple: original;
  `.tst.testState.mockRestoreTuple mock 42;
  .tst.restore[];
  (get `.tst.testState.mockRestoreTuple) musteq original;
  @[{![`.tst.testState;();0b;enlist x]}; `mockRestoreTuple; {}];
  };
 should["remove any variables that did not originally exist when all variables are restored"]{
  `foo mock 1;
  .tst.restore[];
  mustthrow["foo"] {get `foo};
  };
 should["refuse to mock a top level namespace"]{
  mustthrow[()] { `.tst mock ` };
  };
 should["support namespaces at top level that are just local variables"]{
  mustnotthrow[()] {`var.name mock 1};
  };
 };

/ A .z callback mocked while unset must be unset again afterwards. `key `.z`
/ does not list callbacks, so "unset" is observed as `get` signalling.
.tst.testState.zCallbackSet:{[name] @[{get x; 1b}; name; {[e] 0b}]};
.tst.desc["mocking an unset .z callback"]{
  should["install the handler for the test"]{
    must[not .tst.testState.zCallbackSet `.z.ps; "this test needs .z.ps unset beforehand"];
    `.z.ps mock {[x] x};
    must[.tst.testState.zCallbackSet `.z.ps; "the mock must be installed"];
  };
  should["leave it unset for the next test"]{
    must[not .tst.testState.zCallbackSet `.z.ps; "a mocked .z.ps must not outlive its test"];
  };
  should["restore a handler that was set"]{
    .z.ps: {[x] `original};
    .tst.registerCleanup[{system "x .z.ps"}; enlist (::)];
    `.z.ps mock {[x] `mocked};
    .tst.restore[];
    (.z.ps 1) musteq `original;
  };
 };

/ A view is `name::expression`. Mocked like a variable it came back as a
/ plain value and no longer followed what it was defined on. q keeps views in
/ the root namespace.
.tst.desc["mocking a view"]{
  before{
    here: system "d";
    system "d .";
    value "resqViewBase:10";
    value "resqViewDoubled::resqViewBase*2";
    system "d ", string here;
    .tst.registerCleanup[{[u] @[{![`.;();0b;x]}; `resqViewDoubled`resqViewBase; {[e] ::}]}; enlist (::)];
  };
  should["be refused with a message, and leave the view a view"]{
    .tst.isView[`resqViewDoubled] musteq 1b;
    .tst.isView[`resqViewBase] musteq 0b;
    / as a test loaded into the root namespace would call it
    saved: .tst.context;
    .tst.context: `.;
    outcome: @[{.tst.mock[`resqViewDoubled; 999]; "mocked"}; ::; {x}];
    .tst.context: saved;
    (outcome like "cannot mock the view resqViewDoubled*") musteq 1b;
    mustthrow["cannot mock the view*"; {.tst.mock[`..resqViewDoubled;999]}];
    / the view is untouched and still follows its base
    @[`.; `resqViewBase; :; 50];
    here: system "d";
    system "d .";
    doubled: get `resqViewDoubled;
    system "d ", string here;
    doubled musteq 100;
  };
  should["mock an ordinary name in a namespace that does not exist yet"]{
    `.resqNoSuchNamespace.item mock 1;
    .resqNoSuchNamespace.item musteq 1;
  };
 };

/ Mocks are undone in the reverse of the order they were made. Written back
/ in the order they were saved, a member mocked after its namespace put the
/ mock's value into the restored namespace for the rest of the suite.
.resqMockOrder.port: 8080;
.resqMockOrder.host: `prod;
.resqMockOrder.extra: `kept;
.resqMockOrder.limits: `lo`hi!1 2;

.tst.desc["mocks that overlap are undone in reverse order"]{
  should["mock a namespace, then members of it"]{
    `.resqMockOrder mock `port`host!(1;`test);
    `.resqMockOrder.port mock 2;
    / A member the mocked namespace does not have, and the real one does.
    `.resqMockOrder.extra mock `added;
    .resqMockOrder.port musteq 2;
    .resqMockOrder.extra musteq `added;
  };
  should["find every member as it was"]{
    .resqMockOrder.port musteq 8080;
    .resqMockOrder.host musteq `prod;
    .resqMockOrder.extra musteq `kept;
  };
  should["mock a member, then its namespace"]{
    `.resqMockOrder.port mock 3;
    `.resqMockOrder mock `port`host!(4;`test);
    .resqMockOrder.port musteq 4;
  };
  should["find both as they were"]{
    .resqMockOrder.port musteq 8080;
    .resqMockOrder.extra musteq `kept;
  };
  should["signal for a member of a plain dictionary"]{
    mustthrow[".resqMockOrder.limits.hi"; {`.resqMockOrder.limits.hi mock 99}];
  };
  should["leave the dictionary whole after the mock that signalled"]{
    / The name was recorded for removal before the assignment failed, and
    / removing it afterwards deleted the dictionary's real key.
    .resqMockOrder.limits mustmatch `lo`hi!1 2;
  };
 };

.tst.desc["spy, partialMock, and mockSequence target resolution and log safety"]{
  should["return 0 calls for un-spied names even after recording 1-arg uniform calls"]{
    .tst.testState.spyProto.fn: {[x] x * 2};
    .tst.registerCleanup[{@[{![`.tst.testState.spyProto;();0b;enlist `fn]}; (); {}]}; enlist (::)];
    .tst.spy[`.tst.testState.spyProto.fn; (::)];
    (.tst.testState.spyProto.fn 5) musteq 10;
    (.tst.callCount `.tst.testState.spyProto.fn) musteq 1;
    / Missing key lookup in a non-empty calls dict used to return q's prototype
    / (,`long$(), count 1) instead of 0.
    (.tst.callCount `.tst.testState.spyProto.neverSpied) musteq 0;
    (.tst.calledWith[`.tst.testState.spyProto.neverSpied; enlist 5]) musteq 0b;
    (.tst.lastCall `.tst.testState.spyProto.neverSpied) mustmatch ();
    / Clearing logs and calling again must start cleanly at 1 call.
    .tst.clearSpyLogs[];
    (.tst.callCount `.tst.testState.spyProto.fn) musteq 0;
    (.tst.testState.spyProto.fn 7) musteq 14;
    (.tst.callCount `.tst.testState.spyProto.fn) musteq 1;
    (.tst.lastCall `.tst.testState.spyProto.fn) mustmatch enlist 7;
  };

  should["resolve unqualified names against .tst.context and root aliases in spy, partialMock, and mockSequence"]{
    .tst.testState.mockCtx.cfg: `a`b!1 2;
    .tst.testState.mockCtx.fn: {[x] x + 1};
    .tst.registerCleanup[{@[{![`.tst.testState.mockCtx;();0b;`cfg`fn]}; (); {}]}; enlist (::)];
    `.tst.context mock `.tst.testState.mockCtx;
    .tst.partialMock[`cfg; enlist[`a]!enlist 99];
    .tst.testState.mockCtx.cfg mustmatch `a`b!99 2;
    .tst.spy[`fn; (::)];
    (.tst.testState.mockCtx.fn 4) musteq 5;
    (.tst.callCount `fn) musteq 1;
    (.tst.callCount `.tst.testState.mockCtx.fn) musteq 1;
    `fn mustHaveBeenCalledWith enlist 4;
    `.tst.testState.mockCtx.fn mustHaveBeenCalledWith enlist 4;
    .tst.mockSequence[`fn; 10 20];
    (.tst.testState.mockCtx.fn 1) musteq 10;
    (.tst.testState.mockCtx.fn 1) musteq 20;
    .tst.restore[];
    .tst.testState.mockCtx.cfg mustmatch `a`b!1 2;
    (.tst.testState.mockCtx.fn 4) musteq 5;

    / Root bindings addressed with or without leading .. share the same spy log.
    `.tst.context mock `.;
    `..resqRootSpyFn set {[x] x * 3};
    .tst.registerCleanup[{@[{![`.;();0b;enlist `resqRootSpyFn]}; (); {}]}; enlist (::)];
    .tst.spy[`resqRootSpyFn; (::)];
    ((get `..resqRootSpyFn) 4) musteq 12;
    (.tst.callCount `resqRootSpyFn) musteq 1;
    (.tst.callCount `..resqRootSpyFn) musteq 1;
    `..resqRootSpyFn mustHaveBeenCalledWith enlist 4;
  };
 };
