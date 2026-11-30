\d .tst

runners:()!()

/ Context tracking for better error diagnostics
.tst.currentContext: `file`suite`test!(""; ""; "");
/ A test-body error must cross fixture teardown before the outer runner can turn
/ it into a result. q truncates long signalled strings, so retain the original
/ formatted trace out-of-band for that immediate outer trap.
.tst.pendingBacktrace: "";
.tst.pendingErrorDetail: ()!();

/ Test context retained even when no q backtrace object is available.
.tst.stackTrace:{[]
    / Build context string from current test context
    ctx: "";
    / tstPath is a file handle; print a path, not ":/abs/path".
    fileCtx: .resq.util.pathToString .tst.toString .tst.currentContext`file;
    suiteCtx: .tst.toString .tst.currentContext`suite;
    testCtx: .tst.toString .tst.currentContext`test;
    if[0 < count fileCtx; ctx,: "File: ", fileCtx, "\n"];
    if[0 < count suiteCtx; ctx,: "Suite: ", suiteCtx, "\n"];
    if[0 < count testCtx; ctx,: "Test: ", testCtx, "\n"];
    
    / Return empty if no context available
    $[0 < count ctx; "\n", ctx; ""]
 };

/ True when a .Q.sbt line opens a frame: two spaces, "[", digits, "]".
/ .Q.sbt pads the marker to a fixed width, so from frame 1000 up the digits run
/ straight into the frame text with no "]" ("  [1791{.z.s x+1}"). Those are
/ heads too; a deep recursion consists of little else.
.tst.btIsFrameHead:{[ln]
    if[not 10h = abs type ln; :0b];
    if[3 > count ln; :0b];
    if[not "  [" ~ 3 # ln; :0b];
    rest: 3 _ ln;
    digitCount: (rest in .Q.n) ? 0b;
    if[0 = digitCount; :0b];
    if[4 <= digitCount; :1b];
    (digitCount < count rest) and "]" = rest digitCount
 };

/ Group .Q.sbt's flat text into frames. A frame is its head line plus the
/ continuation lines (source excerpt, caret) that follow it.
.tst.btFrames:{[lines]
    heads: where .tst.btIsFrameHead each lines;
    if[0 = count heads; :()];
    starts: distinct 0, heads;
    bounds: starts, count lines;
    {[lines; lo; hi] lines lo + til hi - lo}[lines]'[-1 _ bounds; 1 _ bounds]
 };

/ Literal substring test. NOT `ss`: `ss` reads "[", "]", "*" and "?" as pattern
/ syntax, so an install path containing a bracket -- entirely legal on disk --
/ turns into a character class and either mismatches or signals. The needles here
/ are filesystem paths, so they must be compared as bytes.
.tst.literalIn:{[needle; hay]
    n: count needle;
    if[0 = n; :1b];
    if[n > count hay; :0b];
    any {[h; nd; i] nd ~ h i + til count nd}[hay; needle] each til 1 + (count hay) - n
 };

/ True when a frame belongs to resQ's own runner rather than to the code under
/ test. Matched on the SOURCE PATH, not on a `.tst.*` name: a test may legally
/ call framework helpers, and those frames are the user's business. Scoped to
/ <HOME>/lib and <HOME>/resq.q rather than all of <HOME>, for the same reason
/ coverage scopes its self-exclusion that way -- a project can live under the
/ install root (the bundled examples do) and must keep its frames.
.tst.btIsRunnerFrame:{[frame]
    head: $[count frame; first frame; ""];
    if[not 10h = abs type head; :0b];
    home: @[get; `.resq.HOME; {""}];
    if[0 = count home; :0b];
    .tst.literalIn[home, "/lib/"; head] or .tst.literalIn[home, "/resq.q:"; head]
 };

/ The text of a frame's head after its "[N]" marker, left-trimmed.
.tst.btFrameBody:{[head]
    if[not 10h = abs type head; :""];
    at: head ? "]";
    if[at >= count head; :""];
    body: (at + 1) _ head;
    while[(0 < count body) and (first body) in " \t"; body: 1 _ body];
    body
 };

/ A frame that is only a dispatch hop through a q primitive -- "(.Q.trp)",
/ "(.q.each)", "(.q.over)". q emits these with no source location, so they carry
/ no information on their own; they are transparent to the tail scan rather than
/ anchors for it. The distinguishing mark is the surrounding parentheses: the
/ test body's own frame is a bare lambda ("{ .deep.outer[] }") and so still stops
/ the scan, which is exactly where trimming must end.
.tst.btIsTransparentFrame:{[frame]
    body: .tst.btFrameBody $[count frame; first frame; ""];
    (body like "(*)") and not any body = "/"
 };

/ Drop the runner frames between the test body and process entry.
/ .
/ A nested error in user code produced ~85 lines, of which ~30 were resQ's own
/ dispatch (.tst.finishFixtureTest, the .Q.trp hop, .tst.runners, runAll, resq.q)
/ -- always the same frames, never actionable, and long enough that the four
/ frames that matter scrolled away. Only the OUTERMOST CONTIGUOUS run is removed,
/ so anything between user frames survives; scanning stops at the first frame
/ that is not the runner's.
/ .
/ Fails open twice over: an unrecognised layout, or a trace that is entirely
/ framework (a genuine resQ bug, where those frames ARE the evidence), returns
/ the trace untouched. A count of what was dropped is appended so the omission is
/ visible rather than silent.
.tst.trimRunnerFrames:{[formatted]
    lines: "\n" vs formatted;
    frames: .tst.btFrames lines;
    if[0 = count frames; :formatted];
    isRunner: .tst.btIsRunnerFrame each frames;
    droppable: isRunner or .tst.btIsTransparentFrame each frames;
    keep: count frames;
    while[(keep > 0) and droppable keep - 1; keep-: 1];
    if[keep in (0; count frames); :formatted];
    / Never trim a tail of bare dispatch hops that contains no runner frame:
    / without one there is no evidence this is the framework's boundary.
    if[not any isRunner keep + til (count frames) - keep; :formatted];
    omitted: (count frames) - keep;
    "\n" sv (raze keep # frames), enlist "  ... (", string[omitted],
        " resQ runner frame", $[1 = omitted; ""; "s"], " omitted)"
 };

/ Keep the innermost and outermost frames of a very deep trace. Runaway
/ recursion fills q's stack with ~1,800 copies of one frame; printed in full
/ that was 3,600 console lines and 100 KB in every report for a single test.
/ The innermost frames show where it failed and the outermost how it was
/ entered; the count of what was dropped is stated in between.
.tst.backtraceHeadFrames: 20;
.tst.backtraceTailFrames: 10;
.tst.capBacktraceFrames:{[formatted]
    lines: "\n" vs formatted;
    frames: .tst.btFrames lines;
    headCount: .tst.backtraceHeadFrames;
    tailCount: .tst.backtraceTailFrames;
    if[(count frames) <= headCount + tailCount; :formatted];
    omitted: (count frames) - headCount + tailCount;
    "\n" sv (raze headCount # frames),
        (enlist "  ... (", string[omitted], " frames omitted)"),
        raze (neg tailCount) # frames
 };

/ Format the backtrace object supplied by .Q.trp while the original failing
/ frames still exist. Formatting is defensive: a formatter problem must never
/ replace the test's original error.
.tst.stackTraceFor:{[bt]
    ctx: .tst.stackTrace[];
    formatted: @[.Q.sbt; bt; {[err] ""}];
    if[not 10h = type formatted; formatted: .tst.toString formatted];
    if[count formatted;
        formatted: @[.tst.trimRunnerFrames; formatted; {[orig; err] orig}[formatted;]]];
    if[count formatted;
        formatted: @[.tst.capBacktraceFrames; formatted; {[orig; err] orig}[formatted;]]];
    if[count formatted;
        ctx,: $[count ctx; "\n"; ""], "Q Backtrace:\n", formatted];
    ctx
 };

.tst.btTrimSpaces:{[s]
    if[not 10h = abs type s; :""];
    s: (),s;
    while[(0 < count s) and (first s) in " \t\r"; s: 1 _ s];
    while[(0 < count s) and (last s) in " \t\r"; s: -1 _ s];
    s
 };

.tst.btFileColonIdx:{[body]
    colons: where body = ":";
    i: 0;
    while[(i + 1) < count colons;
        c1: colons i;
        c2: colons i + 1;
        seg: (c1 + 1) _ c2 # body;
        if[(0 < c1) and (0 < count seg) and (all seg in .Q.n) and not any (c1 # body) in "{([";
            :(c1; c2)];
        i+: 1];
    ()
 };

.tst.btInlineFunc:{[body]
    if[body like "(*)"; :1 _ -1 _ body];
    colonAt: body ? ":";
    braceAt: body ? "{";
    if[(colonAt < braceAt) and (colonAt > 0) and braceAt < count body;
        cand: colonAt # body;
        if[all cand in .Q.a,.Q.A,.Q.n,"._"; :cand]];
    ""
 };

.tst.parseBtFrame:{[frame]
    head: $[count frame; first frame; ""];
    raw: "\n" sv frame;
    if[`stripAnsi in key `.tst; raw: .tst.stripAnsi raw];
    rest: $["  [" ~ 3 # head; 3 _ head; head];
    n: (rest in .Q.n) ? 0b;
    idx: $[n > 0; "j"$"J"$n # rest; 0Nj];
    body: .tst.btTrimSpaces $[(n < count rest) and "]" = rest n; (n + 1) _ rest; n _ rest];
    loc: .tst.btFileColonIdx body;
    if[count loc;
        rawFile: (loc 0) # body;
        fileStr: $[`repoRelativePath in key `.tst; .tst.repoRelativePath rawFile; rawFile];
        lineNum: "i"$"J"$((loc 0) + 1) _ (loc 1) # body;
        afterLine: .tst.btTrimSpaces ((loc 1) + 1) _ body;
        fnStr: $[(0 < count afterLine) and ":" = last afterLine; -1 _ afterLine; afterLine];
        tailLines: .tst.btTrimSpaces each 1 _ frame;
        codeStr: "\n" sv tailLines where 0 < count each tailLines;
        :`index`file`line`function`code`raw!(idx; fileStr; lineNum; fnStr; codeStr; raw)];
    `index`file`line`function`code`raw!(idx; ""; 0Ni; .tst.btInlineFunc body; body; raw)
 };

.tst.buildErrorDetail:{[err;phase;bt]
    ctx: @[get; `.tst.currentContext; {()!()}];
    fileCtx: $[99h = type ctx;
        [p: .resq.util.pathToString .tst.toString $[`file in key ctx; ctx`file; ""];
         $[`repoRelativePath in key `.tst; .tst.repoRelativePath p; p]];
        ""];
    suiteCtx: $[99h = type ctx; .tst.toString $[`suite in key ctx; ctx`suite; ""]; ""];
    testCtx: $[99h = type ctx; .tst.toString $[`test in key ctx; ctx`test; ""]; ""];
    sig: .tst.toString err;
    if[`stripAnsi in key `.tst; sig: .tst.stripAnsi sig];
    formatted: $[0 = count bt; ""; @[.Q.sbt; bt; {[e] ""}]];
    if[not 10h = type formatted; formatted: .tst.toString formatted];
    omittedRunner: 0j;
    omittedMiddle: 0j;
    keptFrames: ();
    if[count formatted;
        frames: .tst.btFrames "\n" vs formatted;
        if[count frames;
            isRunner: .tst.btIsRunnerFrame each frames;
            droppable: isRunner or .tst.btIsTransparentFrame each frames;
            keep: count frames;
            while[(keep > 0) and droppable keep - 1; keep-: 1];
            if[(not keep in (0; count frames)) and any isRunner keep + til (count frames) - keep;
                omittedRunner: "j"$(count frames) - keep;
                frames: keep # frames];
            headCount: .tst.backtraceHeadFrames;
            tailCount: .tst.backtraceTailFrames;
            if[(count frames) > headCount + tailCount;
                omittedMiddle: "j"$(count frames) - headCount + tailCount;
                frames: (headCount # frames), (neg tailCount) # frames];
            keptFrames: .tst.parseBtFrame each frames]];
    `signal`phase`file`suite`test`frames`omittedRunnerFrames`omittedMiddleFrames!(
        sig; .tst.toString phase; fileCtx; suiteCtx; testCtx;
        keptFrames; omittedRunner; omittedMiddle)
 };

.tst.trapExpecError:{[expec;errorType;err;bt]
    pending: @[get; `.tst.pendingBacktrace; ""];
    pendingDetail: @[get; `.tst.pendingErrorDetail; {()!()}];
    .tst.pendingBacktrace: "";
    .tst.pendingErrorDetail: ()!();
    errorText: $[count pending; pending;
        .tst.toString[err],.tst.stackTraceFor bt];
    detail: $[(99h = type pendingDetail) and 0 < count pendingDetail; pendingDetail;
        @[.tst.buildErrorDetail[err; errorType;]; bt; {[e] ()!()}]];
    if[`currentParameterCases in key `.tst;
        expec[`parameterCases]:.tst.currentParameterCases];
    if[`currentSnapshots in key `.tst;
        expec[`snapshots]:.tst.currentSnapshots];
    if[(99h = type detail) and 0 < count detail;
        expec[`errorDetail]: detail];
    .tst.expecError[expec;errorType;errorText]
 };

/ Run a before/after hook through one unary entry point so .Q.trp can preserve
/ nested hook frames and still return the expectation dictionary on success.
.tst.runExpecHook:{[state]
    expec: state`expec;
    code: state`code;
    expec[state`field]: code;
    seen: count .tst.assertState.failures;
    seenDetails: count $[`failureDetails in key .tst.assertState; .tst.assertState`failureDetails; ()];
    ran: .tst.assertState.assertsRun;
    code[];
    / The test's result was taken when its body returned. An assertion that
    / fails in `after` belongs to the same test and must fail it too.
    if[`after ~ state`field; expec: .tst.addHookAssertions[expec;seen;seenDetails;ran;"after"]];
    expec
 };

/ Add the assertions a hook ran after the body to the test they belong to.
/ `seen` and `ran` are the failure and assertion counts before the hook.
.tst.addHookAssertions:{[expec;seen;seenDetails;ran;hook]
    added: .tst.toString each seen _ .tst.assertState.failures;
    allDetails: $[`failureDetails in key .tst.assertState; .tst.assertState`failureDetails; ()];
    addedDetails: seenDetails _ allDetails;
    if[`assertsRun in key expec;
        expec[`assertsRun]: expec[`assertsRun] + .tst.assertState.assertsRun - ran];
    if[0 = count added; :expec];
    existing: $[`failures in key expec; expec`failures; ()];
    if[10h = type existing; existing: enlist existing];
    expec[`failures]: existing, ("In ", hook, ": "),/: added;
    if[count addedDetails;
        existingDetails: $[`failureDetails in key expec; expec`failureDetails; ()];
        prefixed: {[h;d] if[(99h = type d) and `summary in key d; d[`summary]: "In ", h, ": ", d`summary]; d}[hook;] each
            $[98h = type addedDetails; {[t;i] t i}[addedDetails;] each til count addedDetails; addedDetails];
        expec[`failureDetails]: .tst.concatDictLists[existingDetails; prefixed]];
    if[`pass ~ expec`result; expec[`result]: `testFail];
    expec
 };

runners[`perf]:{[expec];
  opts: `runs`gc!(10;1b);
  if[0<count expec`props; opts: opts, expec`props];
  runs: $[`runs in key opts; opts`runs; 100];
  / Pass the gc flag through so measure can skip per-iteration .Q.gc[] when off.
  / NOTE: timings are wall-clock ms (float); maxTime asserts in CI need generous
  / headroom - a loaded runner can be 10-100x slower than a quiet local machine.
  res: .tst.benchmark.measureOpts[runs; expec`code; enlist[`gc]!enlist opts`gc];
  expec[`perf]: res;
  expec[`result]: `pass;
  / perfObj carries no `failures key by default; seed an empty string list so the
  / threshold branches below can `,:` onto it without a 'type error.
  if[not `failures in key expec; expec[`failures]: ()];
  if[not `failureDetails in key expec; expec[`failureDetails]: ()];
  if[`maxTime in key opts;
      avgTime: res[`time;`avg];
      if[avgTime > opts`maxTime;
          expec[`result]: `testFail;
          tMsg: "Performance Failure: Avg Time ",string[avgTime],"ms > Limit ",string[opts`maxTime],"ms";
          expec[`failures],: enlist tMsg;
          expec[`failureDetails]: .tst.appendDictItem[expec`failureDetails;
              .tst.makeFailureDetail["perf.maxTime"; 1j; tMsg;
                  `expected`actual!("<= ",string[opts`maxTime],"ms"; string[avgTime],"ms")]];
      ];
  ];
  if[`maxSpace in key opts;
      avgSpace: res[`space;`avg];
      if[avgSpace > opts`maxSpace;
          expec[`result]: `testFail;
          sMsg: "Performance Failure: Avg Space ",string[avgSpace]," bytes > Limit ",string[opts`maxSpace]," bytes";
          expec[`failures],: enlist sMsg;
          expec[`failureDetails]: .tst.appendDictItem[expec`failureDetails;
              .tst.makeFailureDetail["perf.maxSpace"; 1j; sMsg;
                  `expected`actual!("<= ",string[opts`maxSpace]," bytes"; string[avgSpace]," bytes")]];
      ];
  ];
  / Assertions in the measured body count, and so does each budget checked.
  / The runner used to drop both: a failing assertion inside a perf body
  / reported pass, and -strict failed every perf block as asserting nothing.
  / The body runs once per warm-up and measured iteration, so a failure it
  / records is reported once rather than per iteration. Repeats differ in
  / their "(assertion #n in this test)" ordinal and lack the first one's diff
  / block, so they are matched on the first line without the ordinal.
  rawFailures: .tst.toString each .tst.assertState.failures;
  failureKeys: {i: x ss " (assertion #"; first "\n" vs $[count i; (first i)#x; x]} each rawFailures;
  keepIdx: failureKeys?distinct failureKeys;
  bodyFailures: rawFailures keepIdx;
  if[count bodyFailures;
      expec[`result]: `testFail;
      expec[`failures]: bodyFailures, expec`failures;
      rawDetails: $[`failureDetails in key .tst.assertState; .tst.assertState`failureDetails; ()];
      if[(count rawDetails) = count rawFailures;
          keptDetails: $[98h = type rawDetails;
              {[t;idxs] t idxs}[rawDetails; keepIdx];
              rawDetails keepIdx];
          expec[`failureDetails]: .tst.concatDictLists[keptDetails; expec`failureDetails]]];
  expec[`assertsRun]: .tst.assertState.assertsRun + sum `maxTime`maxSpace in key opts;
  expec
 }

/ True when a 100h lambda declares an explicit non-empty `[...]` parameter list.
hasExplicitParams:{[func]
 if[not 100h=type func; :0b];
 src:(),last value func;
 if[(0=count src) or not "{"=first src; :0b];
 rest:1 _ src;
 i:0;
 while[(i<count rest) and rest[i] in " \t\r\n"; i+:1];
 if[(i>=count rest) or not "["=rest i; :0b];
 rest:i _ rest;
 closeAt:rest ? "]";
 if[closeAt>=count rest; :0b];
 inner:1 _ closeAt # rest;
 any not inner in " \t\r\n"
 }

/ Return the explicit fixture parameters for a test lambda.
/ The implicit x on an argument-free lambda is not a fixture dependency.
testFixtureParams:{[func]
 params:`symbol$();
 if[not 100h=type func; :params];
 if[not .tst.hasExplicitParams func; :params];
 params:`symbol$(),(value func) 1;
 params where not (null params) or params~\:(::)
 }

/ Fail before setup when one or more requested fixtures are unregistered.
validateTestFixtures:{[params;description]
 if[0=count params; :()];
 missing:params where not params in key .tst.fixtures;
 if[0=count missing; :()];
 availFix:", " sv string key .tst.fixtures;
 err:"Fixture Injection Error:\n",
     "  Test: ",.tst.renderValueFull[description],"\n",
     "  Missing fixture(s): ",.tst.renderValueFull[missing],"\n",
     "  Available fixtures: [",availFix,"]\n",
     "  Hint: Register missing fixtures in a before{} block or .tst.registerFixture";
 'err
 }

/ Tear down one captured test-scoped fixture. Capturing the fixture definition
/ at setup time makes teardown resilient if the test mutates the registry.
teardownInstalledFixture:{[entry]
 fixtureDef:entry`fixture;
 if[not 99h=type fixtureDef; :()];
 if[not ((fixtureDef`scope)~`test); :()];
 teardown:fixtureDef`teardown;
 if[teardown~{}; :()];
 @[teardown; entry`value; {[name;e]
   .tst.recordCleanupError[`testFixture;
       "Fixture '",string[name],"' teardown failed: ",e];
   :()
  }[entry`name;]]
 }

/ Unwind successfully-installed fixtures exactly once, in LIFO order.
teardownInstalledFixtures:{[installed]
 if[0=count installed; :()];
 .tst.teardownInstalledFixture each reverse installed;
 }

/ Install fixtures from left to right. A later setup failure first unwinds the
/ successfully-installed prefix, then re-signals with fixture/test context.
installTestFixtures:{[params;description]
 installed:();
 i:0;
 while[i<count params;
   name:params i;
   fixtureDef:.tst.fixtures name;
   got:@[{[n] (`ok;.tst.getFixture n)}; name; {[n;d;e]
     (`error;"Failed to inject fixture '",string[n],"' for test '",string[d],"': ",e)
    }[name;description;]];
   if[`error~first got;
     .tst.teardownInstalledFixtures installed;
     'last got
    ];
   installed,:enlist `name`value`fixture!(name;last got;fixtureDef);
   i+:1;
  ];
 installed
 }

/ Execute the body and extract assertion results as one protected region.
/ The caller owns fixture teardown whether any statement here throws.
finishFixtureTest:{[state]
 args:{x`value} each state`installed;
 func:state`func;
 $[count args; func . args; func[]];
 expec:state`expec;
 expec[`failures]:.tst.assertState.failures;
 expec[`failureDetails]:$[`failureDetails in key .tst.assertState;.tst.assertState`failureDetails;()];
 expec[`assertsRun]:.tst.assertState.assertsRun;
 expec[`result]:$[count expec`failures;`testFail;`pass];
 (`ok;expec)
 }

/ Declarative cases bind their table row first and inject only the body's
/ remaining parameters as fixtures. The body is still protected as one region
/ and every installed fixture is torn down by the caller on success or error.
finishFixtureCase:{[state]
 args:(state`caseArgs),{x`value} each state`installed;
 func:state`func;
 $[count args;func . args;func[]];
 expec:state`expec;
 expec[`failures]:.tst.assertState.failures;
 expec[`failureDetails]:$[`failureDetails in key .tst.assertState;.tst.assertState`failureDetails;()];
 expec[`assertsRun]:.tst.assertState.assertsRun;
 expec[`result]:$[count expec`failures;`testFail;`pass];
 (`ok;expec)
 };

runners[`test]:{[expec]
 .tst.pendingBacktrace: "";
 .tst.pendingErrorDetail: ()!();
 .tst.currentParameterCases:();
 .tst.currentSnapshots:();
 func:expec`code;
 params:.tst.testFixtureParams func;
 .tst.validateTestFixtures[params;expec`desc];
 installed:.tst.installTestFixtures[params;expec`desc];
 state:`func`expec`installed!(func;expec;installed);
 / This inner trap is required because fixture teardown must happen after a
 / throwing body. Keep the original .Q.trp backtrace object until teardown has
 / completed, then turn it into the ordinary test-error result.
 outcome:.Q.trp[.tst.finishFixtureTest; state; {[err;bt] (`error;err;bt)}];
 .tst.teardownInstalledFixtures installed;
 expec[`parameterCases]:.tst.currentParameterCases;
 expec[`snapshots]:.tst.currentSnapshots;
 if[`error~first outcome;
     .tst.pendingBacktrace: (outcome 1), .tst.stackTraceFor outcome 2;
     .tst.pendingErrorDetail: @[.tst.buildErrorDetail[outcome 1; "test";]; outcome 2; {[e] ()!()}];
     'outcome 1];
 .tst.pendingBacktrace: "";
 .tst.pendingErrorDetail: ()!();
 completed:last outcome;
 completed[`parameterCases]:.tst.currentParameterCases;
 completed[`snapshots]:.tst.currentSnapshots;
 completed
 }

runners[`case]:{[expec]
 .tst.pendingBacktrace:"";
 .tst.pendingErrorDetail:()!();
 .tst.currentParameterCases:();
 .tst.currentSnapshots:();
 func:expec`code;
 caseNames:`symbol$(),expec`caseNames;
 allParams:$[100h=type func;
   [raw:`symbol$(),(value func) 1;
    raw:raw where not (null raw) or raw~\:(::);
    $[.tst.hasExplicitParams func; raw;
      (raw~enlist `x) and (caseNames~enlist `x); raw;
      `symbol$()]];
   `symbol$()];
 if[(count allParams)<count caseNames;
   '"Declarative case body has fewer parameters than its recorded case columns"];
 if[not caseNames~count[caseNames]#allParams;
   '"Declarative case columns no longer match the body's leading parameters"];
 fixtureParams:(count caseNames)_allParams;
 .tst.validateTestFixtures[fixtureParams;expec`desc];
 installed:.tst.installTestFixtures[fixtureParams;expec`desc];
 state:`func`expec`installed`caseArgs!(func;expec;installed;(),expec`caseArgs);
 outcome:.Q.trp[.tst.finishFixtureCase;state;{[err;bt](`error;err;bt)}];
 .tst.teardownInstalledFixtures installed;
 expec[`parameterCases]:.tst.currentParameterCases;
 expec[`snapshots]:.tst.currentSnapshots;
 if[`error~first outcome;
   .tst.pendingBacktrace:(outcome 1),.tst.stackTraceFor outcome 2;
   .tst.pendingErrorDetail:@[.tst.buildErrorDetail[outcome 1; "case";]; outcome 2; {[e] ()!()}];
   'outcome 1];
 .tst.pendingBacktrace:"";
 .tst.pendingErrorDetail:()!();
 completed:last outcome;
 completed[`parameterCases]:.tst.currentParameterCases;
 completed[`snapshots]:.tst.currentSnapshots;
 completed
 };

expecError:{[expec;errorType;errorText];
 expec[`result]: `$errorType,"Error";
 expec[`errorText]: (),errorText;
 expec[`failures]:.tst.assertState.failures;
 expec[`failureDetails]:$[`failureDetails in key .tst.assertState;.tst.assertState`failureDetails;()];
 expec[`assertsRun]:.tst.assertState.assertsRun;
 expec
 }

callExpec:{[expec];
 $[expec[`type] in  key .tst.runners;
 .tst.runners[expec`type] expec;
 '`badExpecType]
 }

/ An isolated child logs each test boundary to its private scratch. When the
/ process hangs, exits or is killed there is no report, and this log is how the
/ parent names the test that was running and counts what had finished. The
/ file is opened and closed per line: a handle held across tests would be
/ closed by the leaked-handle guard, and its number then reused by test code.
/ .
/ A run in process keeps the same log in the launcher's guard directory, for
/ the same reason: q that runs out of memory under -w, crashes or exits in
/ the middle of a test named no test at all. A line costs two microseconds.
.tst.noteTestProgress:{[tag;status;expec]
    child: 1b ~ @[get; `.tst.app.isolateChild; 0b];
    if[(not child) and null .resq.runningMarker; :()];
    @[{[child;fields]
        path: $[child; hsym `$(.tst.toString .tst.runOutputDir[]), "/progress.txt"; .resq.runningMarker];
        line: "\t" sv {[text] text: (),text; @[text; where text in "\t\n\r"; :; " "]} each fields;
        h: hopen path;
        neg[h] line;
        hclose h;
      }[child];
      (tag; .tst.toString status; .tst.toString .tst.currentContext`suite;
       $[`desc in key expec; .tst.toString expec`desc; ""];
       .tst.repoRelativePath .resq.util.pathToString .tst.currentContext`file);
      {[err] }];
 };

/ An isolated child also checkpoints its report while it runs, so the parent
/ can keep the finished tests of a file whose process then hangs, exits or is
/ killed. A checkpoint rewrites the whole document, so they are spaced out:
/ one once the row count has grown by a quarter (every test in a small file),
/ or two seconds after the last one. Total work stays linear in the tests run.
/ The write is not atomic; a checkpoint cut short fails to decode and the
/ parent falls back to the progress log's counts.
.tst.checkpointState: `rows`at!(0j; 0Np);
.tst.checkpointResults:{[]
    if[not 1b ~ @[get; `.tst.app.isolateChild; 0b]; :()];
    rowCount: count @[get; `.resq.state.results; ()];
    previous: .tst.checkpointState`rows;
    if[rowCount <= previous; :()];
    grown: rowCount >= previous + 1 | previous div 4;
    waited: 0D00:00:02 < .z.p - .tst.checkpointState`at;
    if[not grown or waited; :()];
    @[{[ignored]
        path: hsym `$(.tst.toString .tst.runOutputDir[]), "/partial-results.json";
        path 0: enlist .tst.output.jsonReportText .resq.state.results;
      }; ::; {[err] }];
    .tst.checkpointState: `rows`at!(rowCount; .z.p);
 };

runExpec:{[spec;expec];
 time:.z.p;
 expec[`startedAt]:.tst.isoTimestamp time;
 startExpec:expec;
 .tst.currentParameterCases:();
 .tst.currentSnapshots:();
 / Record the current test name for stack-trace context.
 .tst.currentContext[`test]: $[`desc in key expec; .tst.toString expec`desc; ""];
 .tst.noteTestProgress["S";"";expec];
 expec:.tst.setupExpec[spec;expec];

 / Skip and pending expectations are terminal states. Do not run hooks or code.
 exStatus: .tst.normalizeResultStatus expec`result;
 if[exStatus in `skip`pending;
    expec[`result]: exStatus;
    expec[`failures]: ();
    expec[`assertsRun]: 0i;
    finishedTime:.z.p;
    expec[`time]: finishedTime - time;
    expec[`finishedAt]:.tst.isoTimestamp finishedTime;
    expec:.tst.teardownExpec[spec;expec];
    .tst.noteTestProgress["F";exStatus;expec];
    .tst.checkpointResults[];
    :expec
 ];
 
 / Retry support: an expectation with `retries:n` (n>0) gets up to n+1 total
 / attempts. Each attempt re-runs the full before+test+after cycle (so flaky
 / state is reset). The FIRST attempt whose result normalizes to `pass wins.
 / Only the FINAL attempt is recorded (teardownExpec fires exactly once, below).
 / retries=0 (every normal test) collapses to a single pass through the loop.
 maxAttempts: 1 + $[`retries in key expec; 0 | `long$expec`retries; 0];
 / Pristine snapshot of the post-setup expec. q dicts are values, so this copies
 / semantically; restoring `expec:pristine` between attempts also resets the
 / accumulated result/failures/errorText/assertsRun and leaves before/after/code
 / keys untouched.
 pristine: expec;
 attempt: 0;
 attemptHistory: ();
 / `do`-style loop via while; `attempt`-guarded break on pass or halt.
 done: 0b;
 while[(attempt < maxAttempts) and not done;
   attempt+: 1;
   attemptStart:.z.p;
   .tst.coverageBeginAttempt[spec;expec;attempt];
   res: .tst.runExpecAttempt[spec; expec];
   / The active interval is exactly before/body/fixture teardown/after. Retry
   / cleanup, final teardown, suite hooks, and late timer work are unattributed.
   .tst.coverageEndAttempt[];
   expec: res`expec;
   beforeBad: res`beforeBad;
   attemptStatus:.tst.normalizeResultStatus expec`result;
   passed: `pass ~ attemptStatus;
   attemptFailures:$[`failures in key expec;(),expec`failures;()];
   attemptFinished:.z.p;
   attemptHistory,:enlist `attempt`status`duration`durationSeconds`startedAt`finishedAt`message`failures`assertsRun!(
       attempt;attemptStatus;string[attemptFinished-attemptStart];
       ("f"$attemptFinished-attemptStart)%1000000000;
       .tst.isoTimestamp attemptStart;.tst.isoTimestamp attemptFinished;
       $[count attemptFailures;.tst.renderReportMessage attemptFailures;""];
       attemptFailures;$[`assertsRun in key expec;expec`assertsRun;0i]);
   / Stop if passed, if halt fired, or if no attempts remain.
   done: passed or .tst.halt or (attempt >= maxAttempts);
   / Between attempts: replicate teardownExpec's per-attempt cleanup, then
   / restore the pristine post-setup expec so the flaky test starts clean.
   if[not done;
      .tst.restoreAfterTest[];
      @[.tst.runCleanupTasks; (); {}];
      .tst.assertState: .tst.defaultAssertState;
      expec: pristine;
   ];
 ];

 expec[`attempts]:attempt;
 expec[`attemptHistory]:attemptHistory;
 expec[`retried]:attempt>1;
 expec[`flaky]:(attempt>1) and `pass~.tst.normalizeResultStatus expec`result;

 / Annotate retry outcomes so flake debt is visible, not hidden.
 if[maxAttempts > 1;
    descStr: .tst.toString expec`desc;
    $[`pass ~ .tst.normalizeResultStatus expec`result;
      if[attempt > 1;
         note: "passed on attempt ", string[attempt], " of ", string maxAttempts;
         expec[`retryNote]: note;
         -1 "NOTE: '", descStr, "' ", note, ".";
      ];
      / Failed every attempt: surface the attempt count on the failures list.
      expec[`failures]: (enlist "failed after ", string[maxAttempts], " attempts"), (),expec`failures
    ];
 ];

 finishedTime:.z.p;
 expec[`time]:finishedTime - time;
 expec[`finishedAt]:.tst.isoTimestamp finishedTime;
 expec:.tst.teardownExpec[spec;expec];
 if[.tst.halt and 1b~@[get;`.tst.app.failHard;0b];
    .tst.stageBadExpec[spec;startExpec;beforeBad]];
 .tst.noteTestProgress["F";.tst.normalizeResultStatus expec`result;expec];
 .tst.checkpointResults[];
 expec
 }

/ One retry attempt: the full before-block + main-test + after-block cycle.
/ Returns `expec`beforeBad!(attemptedExpec; lastStageSym). Does NOT teardown or
/ record - the caller (runExpec) owns the single teardownExpec / expecRan call.
runExpecAttempt:{[spec;expec];
 / A mutation child keeps its probes or its mutant in place: a beforeAll or
 / before hook may have reloaded the source. See lib/mutate.q.
 if[.tst.mutate.active; .tst.mutate.install `.tst.mutate.child];
 / Before Block
 beforeBad:`before;
 if[`before in key expec;
    c: expec`before;
    if[type[c] within 100 104h;
        hookState: `expec`code`field!(expec;c;`before);
        expec: .Q.trp[.tst.runExpecHook;hookState;
            .tst.trapExpecError[expec;"before";;]];
    ];
 ];

  / Main Test
  beforeBad:`test;
  if[.tst.mutate.active; .tst.mutate.install `.tst.mutate.child];
  if[not count expec[`result];
     budgetMs: "f"$first .tst.app.maxTestTime;
     testStart: .z.p;
     / Execute test with a backtrace-aware trap (no session-killing \T command).
     / The ordinary test runner catches body errors one level deeper so it can
     / unwind fixtures without losing the original frames; this outer trap owns
     / setup errors and the other expectation runner types.
     bodyWasRunning: .tst.testBodyRunning;
     .tst.testBodyRunning: 1b;
     res: .Q.trp[.tst.callExpec;expec;
         .tst.trapExpecError[expec;.tst.toString expec`type;;]];
     .tst.testBodyRunning: bodyWasRunning;
     if[99h=type res;
        if[`currentParameterCases in key `.tst;res[`parameterCases]:.tst.currentParameterCases];
        if[`currentSnapshots in key `.tst;res[`snapshots]:.tst.currentSnapshots]];
     / Post-execution duration budget (milliseconds). This deliberately cannot
     / preempt q code; process isolation owns hard hang termination.
     if[budgetMs > 0;
         elapsedMs: ("f"$.z.p - testStart) % 1000000;
         if[elapsedMs > budgetMs;
             timedExpec: $[99h = type res; res; expec];
             timeoutMsg: "Test exceeded duration budget of ", string[budgetMs], "ms (took ",
                 string[elapsedMs], "ms). This check is post-execution; use -isolate",
                 " -isolateTimeout N to terminate hung test files.";
             timedExpec[`errorDetail]: @[.tst.buildErrorDetail[timeoutMsg; "timeout";]; (); {[e] ()!()}];
             res: .tst.expecError[timedExpec; "timeout"; timeoutMsg];
         ];
     ];
     $[99h=type res; expec:res; @[{[e;r] e[`result]:`error; e[`errorText]:r; e}; expec; res]];
  ];

 / After Block
 beforeBad:`after;
 if[`after in key expec;
    c: expec`after;
    if[type[c] within 100 104h;
        hookState: `expec`code`field!(expec;c;`after);
        expec: .Q.trp[.tst.runExpecHook;hookState;
            .tst.trapExpecError[expec;"after";;]];
    ];
 ];

 `expec`beforeBad!(expec; beforeBad)
 }

stageBadExpec:{[spec;expec;beforeBad]
 expec:.tst.setupExpec[spec;expec];
 if[beforeBad ~ `before;:(::)];
 if[`before in key expec; c: expec`before; if[type[c] within 100 104h; @[c; (); {}]]];
 if[beforeBad ~ `test;:(::)];
 @[.tst.callExpec;expec;{.tst.expecError[x;string x`type;y]}[expec]];
 }

setupExpec:{[spec;expec];
  if[not `result in key expec; expec[`result]:()];
  if[expec[`result] ~ `didNotRun; expec[`result]:()];
  if[not `runtimeContext in key expec; expec[`runtimeContext]: .tst.captureRuntimeContext[]];
  / Safe context switch - if no context defined (e.g. unit tests), stay in current
  if[`context in key .tst; system "d ", string .tst.context];
  
  expec
 }

teardownExpec:{[spec;expec];
 ctx: $[`runtimeContext in key expec; expec`runtimeContext; ()!()];
 system "d .tst";
  .tst.restoreAfterTest[];
  @[.tst.runCleanupTasks; (); {}];
  .tst.assertState:.tst.defaultAssertState;
 .tst.callbacks.expecRan[spec;expec];
 if[99h = type ctx; .tst.restoreRuntimeContext ctx];
 expec
 }
