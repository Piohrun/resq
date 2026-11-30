.tst.desc["Async and Promise Testing"]{
 should["create and resolve a deferred"]{
  id: .tst.deferred[];
  state: .tst.getState[id];
  state[`state] musteq `pending;
  .tst.resolve[id; 42];
  state: .tst.getState[id];
  state[`state] musteq `resolved;
  state[`val] musteq 42;
  };
 should["create and reject a deferred"]{
  id: .tst.deferred[];
  .tst.reject[id; "error message"];
  state: .tst.getState[id];
  state[`state] mustmatch `rejected;
  state[`err] mustmatch "error message";
  };
 should["await a resolved promise"]{
  id: .tst.deferred[];
  .tst.resolve[id; 123];
  result: .tst.await[id; 1000];
  result musteq 123;
  };
 should["await a string-rejected promise raises the message"]{
  / Regression for promise.q:188 await string-reject bug.
  code: { id: .tst.deferred[]; .tst.reject[id; "connection refused"]; .tst.await[id; 1000] };
  mustthrow["*connection refused*"; code];
  };
 should["await a symbol-rejected promise raises the message"]{
  code: { id: .tst.deferred[]; .tst.reject[id; `boom]; .tst.await[id; 1000] };
  mustthrow["*boom*"; code];
  };
 should["timeout if promise never settles"]{
  code: { id: .tst.deferred[]; .tst.await[id; 100] };
  mustthrow["*timed out*"; code];
  };
 should["eventually succeed when condition becomes true"]{
  .tst.asyncCounter: 0;
  cond: { .tst.asyncCounter+::1; .tst.asyncCounter > 3 };
  .tst.eventually[cond; 2000; 50];
  .tst.asyncCounter mustgt 3;
  };
 should["eventually timeout if condition never succeeds"]{
  code: { .tst.eventually[{0b}; 200; 50] };
  mustthrow["*timed out*"; code];
  };
 should["eventually accept 1i from sum and include last error on timeout"]{
  .tst.eventually[{sum 010b}; 200; 20] musteq 1b;
  mustthrow["*last error: boom_async*"; {.tst.eventually[{'"boom_async"}; 60; 20]}];
  };
 should["track callback invocations"]{
  .tst.clearCallbackLogs[];
  cb: .tst.callbackSpy[`testCallback];
  cb[1 2 3];
  cb[4 5 6];
  calls: .tst.getCallbackCalls[`testCallback];
  count[calls] musteq 2;
  };
 should["handle zero, negative, short, and yielding sleep intervals"]{
  .tst.sleep 0;
  .tst.sleep -10;
  .tst.sleep 0N;
  tShort: .z.p;
  .tst.sleep 5;
  must[(.z.p - tShort) >= 5000000; "short sleep must honor minimum duration"];
  tYield: .z.p;
  .tst.sleep 40;
  must[(.z.p - tYield) >= 40000000; "yielding sleep must not wake early"];
  };
 };

::
