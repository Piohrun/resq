/ assertions.q - core assertion DSL (musteq, mustthrow, snapshots, aliases)
\d .tst

/ Name the active expectation on streamed diffs. The summary may appear much
/ later, so an anonymous block is not actionable in a multi-failure CI log.
.tst.diffContextLabel:{[]
    ctx: @[get; `.tst.currentContext; {()!()}];
    if[not 99h = type ctx; :""];
    suiteName: $[`suite in key ctx; .tst.toString ctx`suite; ""];
    testName: $[`test in key ctx; .tst.toString ctx`test; ""];
    $[(count suiteName) and count testName; suiteName, " :: ", testName;
      count testName; testName;
      suiteName]
 };

/ Marker that separates an assertion's one-line summary from its structural diff
/ inside a single recorded failure string. The console listing cuts here (the
/ diff already streamed live, labelled with suite :: test); JSON, JUnit and xUnit
/ keep the whole thing, so a machine report is no longer strictly poorer than the
/ terminal a human happened to be watching.
diffDetailMarker: "\n--- diff ---\n";

/ Render the expected-vs-actual diff as ONE char vector. `.tst.diff` may return a
/ LIST of lines, which `-1` prints happily but which would turn the failure
/ message into a mixed list -- and then `ss` on it signals 'type. Returns "" when
/ it cannot be rendered: a diff problem must never mask the assertion failure.
renderDiffText:{[expected;actual]
    @[{ text: .tst.diff[x 0; x 1];
        $[10h = abs type text; text;
          0h = type text; "\n" sv {$[10h = abs type y; y; .tst.toString y]}[::;] each text;
          .tst.toString text] };
      (expected;actual);
      {[err] ""}]
 };

/ No diff once the run has been told to stop: an assertion that fails then
/ is most likely the interruption's doing (its child process got the signal
/ too), and the run ends as interrupted with no report.
diffQuiet:{[] .tst.suppressAssertionDiff or .resq.util.runInterrupted[]};

/ Print a already-rendered diff under a labelled banner.
printDiffText:{[text]
    if[0 = count text; :()];
    if[.resq.util.runInterrupted[]; :()];
    label: .tst.diffContextLabel[];
    -1 "";
    -1 "FAILURE DIFF", $[count label; " [", label, "] "; " "],
        "---------------------------------------------------";
    -1 text;
    -1 "----------------------------------------------------------------";
 };

/ Append "(assertion #N in this test)" to the SUMMARY line, not to the end of a
/ message that already carries a diff section -- the locator belongs beside the
/ claim it locates, and the diff must stay the last thing in the string so a
/ reader (and the console listing's cut) can rely on the marker.
withOrdinalSuffix:{[m]
    suffix: .tst.assertionOrdinalSuffix[];
    if[0 = count suffix; :m];
    at: ss[m; .tst.diffDetailMarker];
    / NOT named `cut`: that is a q keyword, and assigning to it fails the load.
    $[count at;
        [ splitAt: first at; (splitAt # m), suffix, splitAt _ m ];
        m, suffix]
 };

asserts:()!()

/ Assertion diagnostics are deferred so a successful comparison never renders
/ (or copies) its operands. This matters for the exact workloads resQ is meant
/ to test: million-element vectors and large tables should be cheap when green.
.tst.assertValueText:{[val]
  limit: $[`reportLimit in key `.tst.output; .tst.output.reportLimit; 50000];
  .tst.renderValueHumanBounded[val;`long$limit % 2]
 };

.tst.deferAssertionMessage:{[fn;args]
  `resqDeferredMessage`resqDeferredArgs!(fn;args)
 };

.tst.renderAssertionMessage:{[message]
  if[99h = type message;
    if[`resqDeferredMessage in key message;
      fn: message`resqDeferredMessage;
      if[type[fn] in 100 104h;
        args: $[`resqDeferredArgs in key message; message`resqDeferredArgs; ()];
        outcome: @[{[pair] (0b;.[pair 0;pair 1])};(fn;args);{[err](1b;err)}];
        :$[first outcome;
            "Assertion failed; diagnostic rendering failed: ", .tst.toString last outcome;
            last outcome];
      ];
    ];
  ];
  message
 };
/ Accepted conditions: a boolean, or a number (q's own truthiness, as `if` and
/ qspec both use -- `must[count x; "non-empty"]` is a legitimate idiom and stays
/ source-compatible with qspec). A NULL number is rejected: it is the result of
/ a computation that did not produce an answer, not a truth value. So is a
/ string, symbol or anything else, because `all` maps those to true and the
/ usual cause is a swapped `must["message"; cond]`.
/ A test library may report a false failure; it must never report a false pass.
/ An empty boolean vector still passes: "all of zero items hold" is the intended
/ reading where a test checks every element of a possibly-empty set.
.tst.mustConditionKind:{[val]
    t: abs type val;
    $[1h = t;                 `boolean;
      t in 4 5 6 7 8 9h;      $[any null val; `null; `numeric];
      `unusable]
 };

/ Append a dictionary to a homogeneous table (98h) or heterogeneous list (0h)
/ without raising 'mismatch when optional keys differ across items.
.tst.appendDictItem:{[xs;d]
  if[0=count xs; :enlist d];
  if[98h=type xs;
    if[(cols xs)~key d; :xs,enlist d];
    out:enlist (::);
    i:0;
    while[i<count xs; out,:enlist xs i; i+:1];
    :1 _ out,enlist d];
  xs,enlist d
 };

.tst.concatDictLists:{[a;b]
  if[0=count a; :b];
  if[0=count b; :a];
  out:a;
  i:0;
  while[i<count b; out:.tst.appendDictItem[out; b i]; i+:1];
  out
 };

.tst.summaryBeforeDiff:{[m]
  s: $[10h = abs type m; m; .tst.toString m];
  if[`stripAnsi in key `.tst; s: .tst.stripAnsi s];
  at: ss[s; .tst.diffDetailMarker];
  $[count at; (first at) # s; s]
 };

.tst.cleanDetailText:{[s]
  t: $[10h = abs type s; s; .tst.toString s];
  $[`stripAnsi in key `.tst; .tst.stripAnsi t; t]
 };

.tst.makeFailureDetail:{[assertion;ordinal;summary;extras]
  base: `assertion`ordinal`summary!(assertion; "j"$ordinal; .tst.summaryBeforeDiff summary);
  $[99h = type extras; base, extras; base]
 };

.tst.recordFailureDetail:{[detail]
  if[not 99h = type detail; :()];
  if[not `failureDetails in key .tst.assertState;
    .tst.assertState[`failureDetails]: ()];
  .tst.assertState[`failureDetails]: .tst.appendDictItem[.tst.assertState`failureDetails; detail];
 };

/ Lazy detail builder for two-operand assertions (called only on failure).
.tst.pairDetailFn:{[actual;expected]
  {[a;b;unused]
    `expected`actual`expectedType`actualType!(
      .tst.cleanDetailText .tst.assertValueText b;
      .tst.cleanDetailText .tst.assertValueText a;
      (string type b),"h";
      (string type a),"h")
  }[actual;expected;]
 };

/ The check every assertion ends in: a boolean or numeric condition that must
/ hold, with the message to record when it does not. Optional structured detail
/ metadata is evaluated only when the assertion fails.
.tst.assertConditionDetail:{[val;message;assertion;detailFn];
  .tst.assertState.assertsRun+:1;
  ord: .tst.assertState.assertsRun;
  kind: .tst.mustConditionKind val;
  $[kind = `unusable;
      [ lim: $[`reportLimit in key `.tst.output; .tst.output.reportLimit; 50000];
        actualText: .tst.truncate[val; `long$lim % 2];
        msg: "must expects a boolean or numeric condition, got type ",
          (string type val), "h: ", actualText;
        .tst.assertState.failures,: enlist msg;
        .tst.recordFailureDetail .tst.makeFailureDetail[assertion; ord; msg;
          `actual`actualType!(.tst.cleanDetailText actualText; (string type val),"h")] ];
    kind = `null;
      [ msg: "must condition is null, which is not a truth value: ", .tst.toString val;
        .tst.assertState.failures,: enlist msg;
        .tst.recordFailureDetail .tst.makeFailureDetail[assertion; ord; msg;
          `actual`actualType!(.tst.cleanDetailText .tst.toString val; (string type val),"h")] ];
    not all $[kind = `numeric; 0 <> val; val];
      [ renderedMessage: .tst.renderAssertionMessage message;
        m: $[10h = abs type renderedMessage; renderedMessage;.tst.renderValueFull renderedMessage];
        / Which assertion in this test failed. assertState resets per
        / expectation, so assertsRun is this assertion's ordinal. q gives no
        / file/line for a failing assertion (nothing throws, and definitions
        / evaluated via `value` carry no source position), so the ordinal is the
        / locator available: in a test with several assertions it says which one.
        .tst.assertState.failures,: enlist .tst.withOrdinalSuffix m;
        extras: $[type[detailFn] in 100 104h;
          @[{[f] f[::]}; detailFn; {[err] ()!()}];
          99h = type detailFn; detailFn;
          ()!()];
        .tst.recordFailureDetail .tst.makeFailureDetail[assertion; ord; m; extras] ];
    (::)];
  };

.tst.assertCondition:{[val;message];
  .tst.assertConditionDetail[val; message; "must"; ()!()]
  }

/ Rendered only past the first assertion: "(assertion #1)" on a single-assertion
/ test is noise, and goldens pin those messages exactly.
.tst.assertionOrdinalSuffix:{[]
  n: .tst.assertState.assertsRun;
  $[n > 1; " (assertion #", string[n], " in this test)"; ""]
 };

/ True when qspec's `=` comparison would have accepted this pair but `~` did
/ not: a scalar broadcast across a vector (`1 1 1 musteq 1`) or a type-loose
/ numeric match (`1 musteq 1.0`). Trapped, because `=` signals on tables and on
/ length-mismatched operands, which are exactly the cases `~` handles better.
.tst.qspecEqWouldPass:{[l;r] 1b ~ @[{[a;b] all a = b}[l;]; r; {[e] 0b}] };

/ must, as tests write it. Under -strict an empty list is not accepted as a
/ condition. "All of no items hold" is true, so it passes in qspec and here
/ without -strict, but it verifies nothing, and in a test it is nearly always
/ a comparison made on a result that came back empty (`must[x like "a*"; ...]`
/ with x empty). Two things are left alone on purpose:
/ - assertions that compare lists item by item (mustlt, mustlike, ...) call
/   assertCondition directly: an empty operand is ordinary data to them;
/ - the body of `holds`, which is given empty values deliberately.
asserts[`must]:{[val;message];
  empty: (0 = count val) and .tst.mustConditionKind[val] in `boolean`numeric;
  if[empty and (not .tst.propertyCase) and 1b ~ @[get; `.tst.app.strict; 0b];
      .tst.assertState.assertsRun+:1;
      renderedMessage: .tst.renderAssertionMessage message;
      m: $[10h = abs type renderedMessage; renderedMessage; .tst.renderValueFull renderedMessage];
      fullMsg: "must condition is an empty list, which checks nothing (-strict): ", m;
      .tst.assertState.failures,: enlist .tst.withOrdinalSuffix fullMsg;
      .tst.recordFailureDetail .tst.makeFailureDetail["must"; .tst.assertState.assertsRun; fullMsg;
        `actual`actualType!(.tst.cleanDetailText .tst.assertValueText val; (string type val),"h")];
      :(::)];
  .tst.assertConditionDetail[val; message; "must"; ()!()]
  }

.tst.assertEqImpl:{[name;l;r];
    if[l ~ r; :.tst.assertState.assertsRun+:1];
    / qspec's musteq is `=`, resQ's is `~`. Under -qspec-compat accept anything
    / qspec would have, so an unported suite runs unchanged; otherwise fail as
    / usual but say so in the message, since this is the single most common
    / reason a working qspec suite goes red on resQ.
    qspecWouldPass: .tst.qspecEqWouldPass[l; r];
    if[qspecWouldPass;
        if[1b ~ @[get; `.tst.app.qspecCompat; 0b];
            :.tst.assertState.assertsRun+:1]];
    / Use truncation for large values to prevent memory issues
    limit: $[`reportLimit in key `.tst.output; .tst.output.reportLimit; 50000];
    lStr: .tst.truncate[l; `long$limit % 2];
    rStr: .tst.truncate[r; `long$limit % 2];
    m: "Got ", lStr, " — expected ", rStr;
    if[not (type l) = type r; m,: " (Type mismatch: ", string[type l], " vs ", string[type r], ")"];
    / Show numeric diff for numbers
    if[(type l) within (-9h;-6h); if[(type r) within (-9h;-6h);
        / no difference to show when one side is null
        if[not null l - r; m,: " (diff: ", string[l - r], ")"]
    ]];
    / Show length diff for lists
    if[(type l) >= 0h; if[(type r) >= 0h;
        if[not (count l) = count r;
            m,: " (length: ", string[count l], " vs ", string[count r], ")"
        ]
    ]];
   / Self-guiding migration hint: name the exact reason and the switch.
   if[qspecWouldPass;
       m,: " [qspec compatibility: qspec's musteq used `=`, which would have"
            , " accepted this (scalar broadcast or loose numeric type)."
            , " resQ uses `~`. Run with -qspec-compat, or compare like-for-like"
            , " -- see docs/MIGRATION.md]"];
   / Render the diff ONCE, then use it twice: streamed to the console at failure
   / time, and appended to the recorded failure so it survives into the machine
   / reports. Under -pass nothing is reported at all, so skip the work entirely.
   diffText: "";
   if[not .tst.suppressAssertionDiff;
       diffText: .tst.renderDiffText[r;l];
       .tst.printDiffText diffText;
       if[count diffText; m,: .tst.diffDetailMarker, diffText]];
   extras: `expected`actual`expectedType`actualType!(
       .tst.cleanDetailText rStr; .tst.cleanDetailText lStr;
       (string type r),"h"; (string type l),"h");
   if[count diffText; extras[`diff]: .tst.cleanDetailText diffText];
   .tst.assertConditionDetail[0b; m; name; extras];
  };

asserts[`musteq]:{[l;r]; .tst.assertEqImpl["musteq"; l; r]}
/ mustmatch shares musteq's ~-equality semantics; route it through the same body
/ so a mismatch renders the rich FAILURE DIFF instead of a bare -3! message.
asserts[`mustmatch]:{[l;r]; .tst.assertEqImpl["mustmatch"; l; r]}
/ A snapshot comparison is an assertion and is counted as one. It was not, so
/ a test whose only check was `x mustmatchst "name"` was listed under "tests
/ that asserted nothing" and failed under -strict, which the snapshot guide
/ recommends.
asserts[`mustmatchs]:{[l;r]; .tst.snapshotAssertion["mustmatchs";.tst.mustmatchSnap;l;r]}
asserts[`mustmatchst]:{[l;r]; .tst.snapshotAssertion["mustmatchst";.tst.mustmatchTxtSnap;l;r]}

/ A value that no longer matches its snapshot is a failed assertion, like a
/ value that no longer matches an expected one. It was signalled instead: the
/ test was an error with a backtrace into resQ, the diff went to the console
/ and never reached the report, and the assertions after it did not run.
/ Everything else stays an error: no snapshot under -strict, a snapshot that
/ has to be migrated, a name that is refused.
.tst.snapshotMismatch: ();
.tst.snapshotAssertionActive: 0b;
.tst.snapshotAssertion:{[assertionName;compare;actual;name]
    .tst.snapshotMismatch: ();
    .tst.snapshotAssertionActive: 1b;
    outcome: .[{[compare;actual;name] (1b; compare[actual;name])}; (compare;actual;name); {[err] (0b; err)}];
    .tst.snapshotAssertionActive: 0b;
    found: .tst.snapshotMismatch;
    .tst.snapshotMismatch: ();
    if[first outcome; .tst.assertState.assertsRun+:1; :last outcome];
    if[0 = count found; .tst.assertState.assertsRun+:1; ' last outcome];
    m: "Snapshot mismatch for '", (found`name), "'";
    diffText: "";
    if[not .tst.suppressAssertionDiff;
        diffText: "\n" sv found`lines;
        .tst.printDiffText diffText;
        if[count diffText; m,: .tst.diffDetailMarker, diffText]];
    extras: `expected`actual!("snapshot:", found`name; .tst.cleanDetailText .tst.assertValueText actual);
    if[count diffText; extras[`diff]: .tst.cleanDetailText diffText];
    .tst.assertConditionDetail[0b; m; assertionName; extras];
    0b
 };
asserts[`mustnmatch]:{[l;r]; .tst.assertConditionDetail[not l~r;
  .tst.deferAssertionMessage[{[a;b] "Got ",.tst.assertValueText[a],
    " — expected it NOT to match ",.tst.assertValueText[b]};(l;r)];
  "mustnmatch"; .tst.pairDetailFn[l;r]]}
/ mustne is the exact inverse of musteq, so it must use `~` (whole-value match),
/ not `<>` (elementwise). With `<>` any non-atom yielded a boolean VECTOR rather
/ than an atom: `must` then applied `all`, so mustne silently meant "every
/ element differs" — 1 2 3 vs 9 2 3 reported a failure despite differing — and
/ tables/ragged pairs crashed with 'type / 'length.
/ qspec's mustne is `<>` ("every element differs"); resQ's is the exact inverse
/ of musteq. -qspec-compat restores the original semantics for unported suites.
asserts[`mustne]:{[l;r];
  cond: $[1b ~ @[get; `.tst.app.qspecCompat; 0b]; l <> r; not l ~ r];
  .tst.assertConditionDetail[cond; .tst.deferAssertionMessage[{[a;b]
    "Got ",.tst.assertValueText[a]," — expected it NOT to equal ",.tst.assertValueText[b]};(l;r)];
    "mustne"; .tst.pairDetailFn[l;r]]}

/ Evaluate a comparison under a functional trap. Invalid assertion operands
/ remain test errors (never ordinary mismatches), but the signal names the user
/ verb and q operand types instead of leaking a bare primitive `type/`length.
.tst.assertTypedComparison:{[name;fn;args;message]
  outcome:@[{[pair](0b;.[pair 0;pair 1])};(fn;args);{[err](1b;err)}];
  if[first outcome;
    .tst.assertState.assertsRun+:1;
    typeText:("h and " sv string type each args),"h";
    '"Assertion ",name," cannot compare operand types ",typeText,
      " (",.tst.toString[last outcome],")"];
  detailFn:$[2=count args; .tst.pairDetailFn[args 0; args 1];
    3=count args; {[t;a;b;u] `expected`actual`expectedType`actualType!(
      .tst.cleanDetailText[.tst.assertValueText[b], " +/- ", .tst.assertValueText[t]];
      .tst.cleanDetailText .tst.assertValueText a;
      (string type b),"h"; (string type a),"h")}[args 0; args 1; args 2;];
    ()!()];
  .tst.assertConditionDetail[last outcome; message; name; detailFn]
 };

asserts[`mustlt]:{[l;r]; .tst.assertTypedComparison["mustlt";{[a;b]a<b};(l;r);
  .tst.deferAssertionMessage[{[a;b]
    "Got ",.tst.assertValueText[a]," — expected it to be less than ",.tst.assertValueText[b]};(l;r)]]}
asserts[`mustgt]:{[l;r]; .tst.assertTypedComparison["mustgt";{[a;b]a>b};(l;r);
  .tst.deferAssertionMessage[{[a;b]
    "Got ",.tst.assertValueText[a]," — expected it to be greater than ",.tst.assertValueText[b]};(l;r)]]}
asserts[`mustlike]:{[l;r]; .tst.assertConditionDetail[l like r; .tst.deferAssertionMessage[{[a;b]
  "Expected ",.tst.assertValueText[a]," to be like ",.tst.assertValueText[b]};(l;r)];
  "mustlike"; .tst.pairDetailFn[l;r]]}
asserts[`mustin]:{[l;r]; .tst.assertTypedComparison["mustin";{[a;b]a in b};(l;r);
  .tst.deferAssertionMessage[{[a;b]
  "Expected ",.tst.assertValueText[a]," to be in ",.tst.assertValueText[b]};(l;r)]]}
asserts[`mustnin]:{[l;r]; .tst.assertTypedComparison["mustnin";{[a;b]not a in b};(l;r);
  .tst.deferAssertionMessage[{[a;b]
  "Expected ",.tst.assertValueText[a]," to not be in ",.tst.assertValueText[b]};(l;r)]]}
asserts[`mustwithin]:{[l;r]; .tst.assertTypedComparison["mustwithin";{[a;b]a within b};(l;r);
  .tst.deferAssertionMessage[{[a;b]
  "Expected ",.tst.assertValueText[a]," to be within ",.tst.assertValueText[b]};(l;r)]]}
asserts[`mustdelta]:{[tol;l;r]; .tst.assertTypedComparison["mustdelta";
  {[t;a;b]a within (b - abs t;b + abs t)};(tol;l;r);
  .tst.deferAssertionMessage[{[t;a;b] "Expected ",.tst.assertValueText[a],
    " to be within +/-",.tst.assertValueText[t]," of ",.tst.assertValueText[b]};(tol;l;r)]]}

/ Execute the code forms accepted by mustthrow/mustnotthrow. Kept outside the
/ assertions so both use exactly the same dispatch semantics.
.tst.executeAssertionCode:{[code]
  t:type code;
  if[t in 100 104h; :code[]];
  if[0h = t;
    if[0 = count code; :()];
    f:first code;
    args: 1 _ code;
    fval: $[-11h = type f; value f; f];
    if[(type fval) in 100 104h; :fval . args];
    :value code
  ];
  value code
 };

/ Return (didThrow; payload). The success tag is added OUTSIDE the user result,
/ so no ordinary return value can collide with the error representation.
.tst.captureAssertionCode:{[code]
  @[{[c] (0b; .tst.executeAssertionCode c)}; code; {[err] (1b; err)}]
 };

asserts[`mustthrow]:{[e;c];
  / Arg-shape guard: convention is mustthrow[pattern; code]. If the FIRST arg is
  / a function and the SECOND is not, the caller swapped them (typically by
  / writing it infix). Signal a clear message instead of crashing with 'type.
  if[((type e) within 100 104h) and not (type c) within 100 104h;
    '"mustthrow expects [pattern; code] — got code first; did you call it infix? Use mustthrow[pattern; {code}]"];
  r:.tst.captureAssertionCode c;
  isErr: 1b ~ first r;
  errMsg: $[isErr; last r; ""];
  / Ensure errMsg is string for concatenation
  errStr: $[10h = type errMsg; errMsg;.tst.renderValueFull errMsg];
  p:1b;
  m:"Expected '",.tst.assertValueText[c], "' to throw ";

  / Normalize patterns to a list of STRING patterns. A pattern may be a string,
  / a SYMBOL (stringified so `like` works), a symbol vector, or a list of
  / strings. `like` cannot match a string against a symbol, so symbols must be
  / coerced here -- otherwise a symbol pattern crashes with 'type.
  pats: $[0=count (),e;     ();
          10h=type e;        enlist e;          / single string
          -10h=type e;       enlist enlist e;   / one character: q reads "x" as a char
          -11h=type e;       enlist string e;   / single symbol
          11h=type e;        string e;          / symbol vector
          (),e];                                / list of strings

  m,: $[0=count pats; "an error.";
        1=count pats; "the error '",(first pats),"'.";
        "one of the errors ", ("," sv { "'",x,"'" } each pats), "."];

  if[not isErr; m,:" No error thrown"; p:0b];
  if[isErr and (0 < count pats) and not any (), errStr like/: pats; m,: " Error thrown: '",errStr,"'";p:0b];
  extras: $[p; ()!();
    `expected`actual!($[0 = count pats; "any error"; ", " sv pats];
      $[isErr; .tst.cleanDetailText errStr; "(no error thrown)"])];
  .tst.assertConditionDetail[p; m; "mustthrow"; extras]
  }

asserts[`mustnotthrow]:{[e;c];
  / Arg-shape guard: convention is mustnotthrow[pattern; code]. See mustthrow.
  if[((type e) within 100 104h) and not (type c) within 100 104h;
    '"mustnotthrow expects [pattern; code] — got code first; did you call it infix? Use mustnotthrow[pattern; {code}]"];
  r:.tst.captureAssertionCode c;
  isErr: 1b ~ first r;
  errMsg: $[isErr; last r; ""];
  / Ensure errMsg is string for concatenation
  errStr: $[10h = type errMsg; errMsg;.tst.renderValueFull errMsg];
  m:"Expected '",.tst.assertValueText[c], "' to not throw ";

  / Normalize patterns to a list of STRING patterns (see mustthrow: symbols are
  / stringified so `like` matches against the string error message).
  pats: $[0=count (),e;     ();
          10h=type e;        enlist e;          / single string
          -10h=type e;       enlist enlist e;   / one character: q reads "x" as a char
          -11h=type e;       enlist string e;   / single symbol
          11h=type e;        string e;          / symbol vector
          (),e];

  p:1b;
  if[isErr and not 0 < count pats; m,:"an error. Error thrown: '",errStr,"'";p:0b];
  if[isErr and (0 < count pats) and any (), errStr like/: pats; m,: "the error '",errStr,"'";p:0b];
  extras: $[p; ()!();
    `expected`actual!($[0 = count pats; "no error"; "not matching: ", ", " sv pats];
      .tst.cleanDetailText errStr)];
  .tst.assertConditionDetail[p; m; "mustnotthrow"; extras]
  }

asserts[`mustmatchignoringorder]:{[l;r];
  norm:{[x]
    if[98h=type x; t:0!x; :(cols t) xasc t];
    / A keyed table is unkeyed and its rows sorted. A plain dictionary is
    / not a table: `0!` on one signalled 'type. It matches another with the
    / same keys and values in any order, so it is put in key order.
    if[99h=type x;
      if[(98h=type key x) and 98h=type value x; t:0!x; :(cols t) xasc t];
      :@[{[d] i:iasc key d; (key[d] i)!value[d] i}; x; {[d;err] d}[x]]];
    if[(t:type x) within 0 19h; :asc x];
    x
  };
  l1: norm l;
  r1: norm r;
  m: "Expected value (ignoring order) match failed.";
  diffText: "";
  if[not l1~r1;
    diffText: .tst.renderDiffText[r1;l1];
    if[not .tst.diffQuiet[];
      -1 "FAILURE DIFF (Ignoring Order) ------------------------------------";
      $[count diffText; -1 diffText;
        (type .tst.diff) in 100 104h; -1 "  (diff rendering failed)";
        -1 "Diff not available"];
      -1 "----------------------------------------------------------------";
    ];
  ];
  extras: $[l1~r1; ()!();
    [d: `expected`actual`expectedType`actualType!(
        .tst.cleanDetailText .tst.assertValueText r1;
        .tst.cleanDetailText .tst.assertValueText l1;
        (string type r1),"h"; (string type l1),"h");
     if[count diffText; d[`diff]: .tst.cleanDetailText diffText];
     d]];
  .tst.assertConditionDetail[l1~r1; m; "mustmatchignoringorder"; extras]
 }

asserts[`mustincludecols]:{[l;r];
  if[not 98h=type l; '`mustIncludeColsApplicableOnlyToTables];
  if[not 98h=type r; '`mustIncludeColsExpectsTableAsRightArg];
  cl: cols l; cr: cols r;
  missing: cr except cl;
  if[0<count missing;
    .tst.assertConditionDetail[0b; "Missing columns in target: ", ", " sv string missing;
      "mustincludecols";
      `expected`actual!(", " sv string cr; ", " sv string cl)];
    :();
  ];
  lSub: cr # l;
  m: "Columns match failed.";
  diffText: "";
  if[not lSub~r;
    diffText: .tst.renderDiffText[r;lSub];
    if[not .tst.diffQuiet[];
      -1 "FAILURE DIFF (Included Columns) ------------------------------------";
      $[count diffText; -1 diffText;
        (type .tst.diff) in 100 104h; -1 "  (diff rendering failed)";
        -1 "Diff not available"];
      -1 "----------------------------------------------------------------";
    ];
  ];
  extras: $[lSub~r; ()!();
    [d: `expected`actual`expectedType`actualType!(
        .tst.cleanDetailText .tst.assertValueText r;
        .tst.cleanDetailText .tst.assertValueText lSub;
        (string type r),"h"; (string type lSub),"h");
     if[count diffText; d[`diff]: .tst.cleanDetailText diffText];
     d]];
  .tst.assertConditionDetail[lSub~r; m; "mustincludecols"; extras]
 }

asserts[`mustBeFasterThan]:{[code;limitMs]
  if[not type[code] in 100 104h; '`type];
  res: .tst.benchmark.measure[20; code];
  avgTime: res[`time;`avg];
  .tst.assertConditionDetail[avgTime <= limitMs;
    "Execution time ",string[avgTime],"ms > Limit ",string[limitMs],"ms";
    "mustBeFasterThan";
    {[lim;act;u] `expected`actual!("<= ",string[lim],"ms"; string[act],"ms")}[limitMs;avgTime;]];
 };

asserts[`mustAllocLessThan]:{[code;limitBytes]
  if[not type[code] in 100 104h; '`type];
  res: .tst.benchmark.measure[20; code];
  avgSpace: res[`space;`avg];
  .tst.assertConditionDetail[avgSpace <= limitBytes;
    "Allocation ",string[avgSpace]," bytes > Limit ",string[limitBytes]," bytes";
    "mustAllocLessThan";
    {[lim;act;u] `expected`actual!("<= ",string[lim]," bytes"; string[act]," bytes")}[limitBytes;avgSpace;]];
 };

asserts[`mustHaveBeenCalledWith]:{[name;args]
  fqn: .tst.resolveMockTarget name;
  if[not fqn in key .tst.spyLog.calls;
    .tst.assertConditionDetail[0b; "Function ", (.tst.toString name), " is not spied on.";
      "mustHaveBeenCalledWith"; ()!()];
    :();
  ];
  calls: .tst.spyLog.calls[fqn];
  / Use ~ match for complex args comparison
  found: any { x ~ y }[args] each calls;
  msg: "Expected ", (.tst.toString name), " to have been called with ",.tst.assertValueText args;
  if[not found; msg,: ". Actual calls: ", $[0 = count calls; "(none)";.tst.assertValueText calls]];
  .tst.assertConditionDetail[found; msg; "mustHaveBeenCalledWith";
    {[exp;cls;u] `expected`actual!(
      .tst.cleanDetailText .tst.assertValueText exp;
      $[0=count cls; "(none)"; .tst.cleanDetailText .tst.assertValueText cls])}[args;calls;]];
 };

/ Additive camelCase aliases (compat surface). Assigned AFTER their targets
/ exist so they capture live function values. Added to .tst.asserts so init.q's
/ canonical test-source export table includes them too.
asserts[`mustEqual]:                asserts[`musteq];
asserts[`mustNotEqual]:             asserts[`mustne];
asserts[`mustLessThan]:             asserts[`mustlt];
asserts[`mustGreaterThan]:          asserts[`mustgt];
asserts[`mustMatchSnapshot]:        asserts[`mustmatchs];
asserts[`mustMatchTextSnapshot]:    asserts[`mustmatchst];
asserts[`mustMatchIgnoringOrder]:   asserts[`mustmatchignoringorder];

\d .
.resq.installRootDsl .tst.asserts;

/ The explicit spelling of every assertion: .tst.musteq[actual;expected]. The
/ loader's own error text, the troubleshooting guide and the API reference all
/ tell users to write this when a call cannot be bound in infix form, but
/ only the two snapshot assertions were defined, so following the advice
/ ended in "Error: .tst.musteq".
{[name] (` sv `.tst,name) set .tst.asserts name} each key .tst.asserts;
