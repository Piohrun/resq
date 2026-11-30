/ ============================================================================
/ Generative differential testing for STATEMENT AND BRANCH INSTRUMENTATION.
/ .
/ `-cov-statements` and `-cov-branches` rewrite user function bodies to insert
/ probes. That is the riskiest thing resQ does to code it does not own, and
/ reasoning about it by hand has already been wrong once: probes were inserted
/ at the start of the LINE holding a statement, which for a statement nested in
/ `$[c; if[a;b:1]; ...]` landed a statement probe in the conditional
/ expression's branch list, shifted every branch, and changed its result.
/ It surfaced as a bare 'type deep inside resQ's own loader.
/ .
/ So the property is checked by execution rather than argument:
/ .
/     for a generated function f and generated input x,
/     f[x], its errors, side effects, and RNG state must be IDENTICAL
/     before and after instrumentation.
/ .
/ Same shape as tests/test_loader_differential.q: a seeded LCG makes each seed
/ reproduce its exact function, so a divergence is a permanent, replayable case.
/ A fixed corpus of constructs known to be dangerous runs on every invocation;
/ random seeds explore combinations of them.
/ .
/ Proven to work: reintroducing the line-start insertion defect makes the corpus
/ case `condExprWithNestedIf` fail with "return values differ". Swept clean to
/ seed 400 during development (400 generated functions, 0 divergences, 0 falling
/ back to uninstrumented); the in-suite run uses seeds 1..75 and exercises the
/ full instrumentation pipeline, not only the low-level source rewrite. Nightly
/ CI raises the deterministic count through RESQ_COVERAGE_DIFF_SEEDS.
/ ============================================================================

.utl.require .utl.PKGLOADING, "/coverage.q";

.tst.testState.cdiff.dir: .utl.tempRoot[], "/resq_cdiff_", string .z.i;
.tst.testState.cdiff.keepDir: 0b;
.tst.testState.cdiff.sideEffects: 0;

.tst.testState.cdiff.seedCount:{[]
  raw:getenv `RESQ_COVERAGE_DIFF_SEEDS;
  if[0=count raw;:75];
  parsed:@["J"$;raw;{-1j}];
  if[(parsed<1) or parsed>10000;
    '"RESQ_COVERAGE_DIFF_SEEDS must be an integer from 1 through 10000"];
  parsed
 };

/ Snapshot all mutable coverage state: this suite now drives the same public
/ instrumentFile pipeline a real coverage run uses (rewrite + wrapper + model).
.tst.testState.cdiff.coverageKeys:`$((
  ".tst.coverageData";".tst.coverageEnabled";".tst.trackedFiles";
  ".tst.coverageOwners";".tst.coverageInstalledFunctions";".tst.coverageLoadedFiles";
  ".tst.lineCoverageData";".tst.stmtInstrumented";".tst.stmtProbeLines";
  ".tst.statementCoverageData";".tst.statementSiteInstrumented";
  ".tst.coverageStatements";".tst.branchCoverageData";
  ".tst.branchInstrumented";".tst.coverageBranches";
  ".tst.lastCoverageModel"));

.tst.testState.cdiff.resetCoverage:{[]
  .tst.coverageData:()!();
  .tst.coverageEnabled:1b;
  .tst.trackedFiles:`symbol$();
  .tst.coverageOwners:()!();
  .tst.coverageInstalledFunctions:()!();
  .tst.coverageLoadedFiles:`symbol$();
  .tst.lineCoverageData:()!();
  .tst.stmtInstrumented:()!();
  .tst.stmtProbeLines:()!();
  .tst.statementCoverageData:(`symbol$())!`long$();
  .tst.statementSiteInstrumented:()!();
  .tst.coverageStatements:1b;
  .tst.branchCoverageData:(`symbol$())!();
  .tst.branchInstrumented:()!();
  .tst.coverageBranches:1b;
  .tst.lastCoverageModel:()!();
 };

/ ---- seeded RNG (same idiom as the loader harness) -------------------------
.tst.testState.cdiff.seedRng:{[s] .tst.testState.cdiff.lcg: "j"$ 1 + s; };
.tst.testState.cdiff.rng:{[]
  st: .tst.testState.cdiff.lcg;
  st: (6364136223846793005 * st) + 1442695040888963407;
  .tst.testState.cdiff.lcg: st;
  (abs (st mod 1000000)) % 1000000
 };
.tst.testState.cdiff.randInt:{[n] "j"$ n * .tst.testState.cdiff.rng[]};
.tst.testState.cdiff.pick:{[xs] xs .tst.testState.cdiff.randInt count xs};

/ ---- statement templates ---------------------------------------------------
/ Each is a body fragment. They mutate `acc` (returned) and a GLOBAL counter, so
/ a rewrite that changes control flow shows up as either a different result or a
/ different number of side effects. Deliberately covers the constructs that make
/ instrumentation hard: guards with early return, loops, conditional
/ EXPRESSIONS (whose conditions may be probed but values stay lazy), nested
/ lambdas, strings holding
/ semicolons and braces, trailing comments, and multi-line brackets.
.tst.testState.cdiff.templates: (
  (enlist "    acc: acc + 1;");
  (enlist "    acc: acc + x;");
  ("    if[x > 2;"; "        acc: acc + 10";"    ];");
  ("    if[x < 0;"; "        :`negative";"    ];");
  ("    if[x > 100;"; "        acc: acc + 1;"; "        acc: acc + 2";"    ];");
  ("    do[3;"; "        acc: acc + 1";"    ];");
  ("    i2: 0;"; "    while[i2 < 2;"; "        acc: acc + 1;"; "        i2: i2 + 1";"    ];");
  (enlist "    acc: acc + $[x > 1; 5; 7];");
  ("    acc: acc + $[x > 1;"; "        5;"; "        7];");
  (enlist "    g: {[y] y * 2}; acc: acc + g 1;");
  (enlist "    s: \"a;b{c}\"; acc: acc + count s;");
  (enlist "    acc: acc + 1;  / trailing comment with ; and }");
  ("    / a standalone comment line"; "    acc: acc + 1;");
  ("    acc: acc +"; "        1;");
  (enlist "    acc: acc + 1; acc: acc + 1;");
  ("    $[x > 1;"; "        acc: acc + 3;"; "      x < 0;"; "        acc: acc + 4;"; "        acc: acc + 5];");
  (enlist "    .tst.testState.cdiff.sideEffects: .tst.testState.cdiff.sideEffects + 1;");
  (enlist "    acc: acc + first 1?100;")
 );

/ Build one function's source. Always ends with `acc` so it returns a value.
.tst.testState.cdiff.genBody:{[nStmts]
  raze {[i] .tst.testState.cdiff.pick .tst.testState.cdiff.templates} each til nStmts
 };

.tst.testState.cdiff.genSource:{[name; nStmts]
  (enlist name, ":{[x]"), (enlist "    acc: 0;"),
    .tst.testState.cdiff.genBody[nStmts], (enlist "    acc"), enlist " };"
 };

/ ---- source layouts ---------------------------------------------------------
/ The same function as teams write it. q changes a tab that opens a line to a
/ space and drops the blanks that end one when it loads a script, so the text
/ it holds is not the file's. An instrumenter that compares the two sees
/ another function and leaves it unmeasured, which no behaviour check can
/ notice: every layout must instrument, and that is asserted below.
.tst.testState.cdiff.layoutTabs:{[src]
  {[line] n: (sum mins line = " ") div 4; (n # "\t"), (4 * n) _ line} each src
 };
.tst.testState.cdiff.layoutTrailing:{[src]
  @[src; where 0 = (til count src) mod 2; {[line] line, "  \t "}]
 };
.tst.testState.cdiff.layoutBlankLines:{[src]
  if[4 > count src; :src];
  (2 # src), (enlist "    "), (2 _ -2 _ src), (enlist ""), -2 # src
 };
.tst.testState.cdiff.layoutCrlf:{[src] src ,\: "\r"};
/ The parameter list closes on a later line than it opens. The rewriter read
/ the definition's first line alone and refused such a function.
.tst.testState.cdiff.layoutParamLines:{[src]
  head: first src; at: 2 + head ? "{";
  (enlist at # head), (enlist "    ", at _ head), 1 _ src
 };
/ The lambda opens on the line below its name. The inventory looked for the
/ name on the lambda's own line and did not list such a function at all.
.tst.testState.cdiff.layoutOpenBelow:{[src]
  head: first src; at: head ? "{";
  (enlist at # head), (enlist " ", at _ head), 1 _ src
 };
.tst.testState.cdiff.layouts: `spaces`tabs`trailing`blankLines`crlf`paramLines`openBelow!(
  {[src] src}; .tst.testState.cdiff.layoutTabs; .tst.testState.cdiff.layoutTrailing;
  .tst.testState.cdiff.layoutBlankLines; .tst.testState.cdiff.layoutCrlf;
  .tst.testState.cdiff.layoutParamLines; .tst.testState.cdiff.layoutOpenBelow);

/ ---- the differential check ------------------------------------------------
/ Load a generated function, exercise it, instrument it, exercise it again, and
/ compare BOTH the returned values and the side-effect count.
.tst.testState.cdiff.checkSource:{[label; src]
  / Each check starts from no coverage state. Every source defines the same
  / .cdiffgen.f, and what an earlier check left decided whether a later one
  / instrumented: the corpus fell short when the seeded checks ran first,
  / as under -random-order.
  .tst.testState.cdiff.resetCoverage[];
  d: .tst.testState.cdiff.dir;
  .utl.ensureDir d;
  path: d, "/", label, ".q";
  (hsym `$path) 0: src;

  name: `$".cdiffgen.f";
  inputs: -1 0 1 2 3 5 200;

  / Baseline: the function as written.
  ok: @[{[p] system "l ", p; 1b}; path; {[e] 0b}];
  if[not ok; :`loadFail];
  .tst.testState.cdiff.sideEffects: 0;
  system "S 424242";
  / NB: not `before`/`after` -- those are DSL verbs exported into .q, and q
  / signals 'assign for a local shadowing a .q name.
  baseVals: @[{[n;xs] {[n;v] @[value n; v; {[e] `$"ERR:", e}]}[n;] each xs}[name;]; inputs; {[e] `callFail}];
  if[baseVals ~ `callFail; system "S 1"; :`callFail];
  baseFx: .tst.testState.cdiff.sideEffects;
  baseRandom:5?1000000;

  / Instrument through the production file pipeline. This verifies namespace
  / qualification, statement rewriting, wrapper installation, hit accounting,
  / and the canonical model as one composed behavior.
  fileSym:`$.tst.resolvePath path;
  applied:@[{[p] .tst.instrumentFile p;1b};path;{[e] 0b}];
  if[not applied; system "S 1"; :`notInstrumented];
  measured:$[fileSym in key .tst.stmtInstrumented;
    .tst.stmtInstrumented fileSym;`symbol$()];
  if[(not name in key .tst.coverageOwners) or (not name in measured);
    system "S 1"; :`notInstrumented];
  srcLines:read0 hsym `$path;
  branchSites:.tst.covBranchSitesInFunction[
    fileSym;name;srcLines;1;count srcLines];
  eligibleSites:branchSites where {1b~x`eligible} each branchSites;
  instrumentedSites:$[fileSym in key .tst.branchInstrumented;
    .tst.branchInstrumented fileSym;()];
  if[10h=type instrumentedSites;instrumentedSites:enlist instrumentedSites];
  if[count eligibleSites;
    eligibleIds:eligibleSites`siteId;
    if[10h=type eligibleIds;eligibleIds:enlist eligibleIds];
    if[not all {[ids;siteId]any siteId~/:ids}[
        instrumentedSites;] each eligibleIds;
      system "S 1"; :`notInstrumented]];

  .tst.testState.cdiff.sideEffects: 0;
  system "S 424242";
  instVals: @[{[n;xs] {[n;v] @[value n; v; {[e] `$"ERR:", e}]}[n;] each xs}[name;]; inputs; {[e] `callFail}];
  if[instVals ~ `callFail; system "S 1"; :`divergeCall];
  instFx: .tst.testState.cdiff.sideEffects;
  instRandom:5?1000000;
  system "S 1";

  if[not baseVals ~ instVals;
      .tst.testState.cdiff.report[label; src; baseVals; instVals; "return values differ"];
      :`divergeValue];
  if[not baseFx ~ instFx;
      .tst.testState.cdiff.report[label; src; baseFx; instFx; "side-effect counts differ"];
      :`divergeEffects];
  if[not baseRandom~instRandom;
      .tst.testState.cdiff.report[label;src;baseRandom;instRandom;
        "random state differs"];
      :`divergeRandom];
  fileModel:.tst.coverageFileModel fileSym;
  fnModels:fileModel`functions;
  modelOk:1=count fnModels;
  if[modelOk;modelOk:1b~fnModels[0;`functionInstrumented]];
  if[modelOk;modelOk:1b~fnModels[0;`statementInstrumented]];
  if[modelOk;modelOk:"none"~fnModels[0;`fallbackReason]];
  if[modelOk;modelOk:0<fnModels[0;`statementFound]];
  if[modelOk;modelOk:0<fnModels[0;`statementSitesFound]];
  if[modelOk;modelOk:fnModels[0;`statementSitesFound]=
      fnModels[0;`statementSitesInstrumented]];
  if[modelOk and count eligibleSites;
    modelOk:(count eligibleSites)=fnModels[0;`branchSitesInstrumented]];
  if[not modelOk;
      .tst.testState.cdiff.report[label;src;"instrumented function";fnModels;
        "canonical model lost instrumentation state"];
      :`divergeModel];
  `pass
 };

.tst.testState.cdiff.report:{[label; src; b; a; why]
  -1 "";
  -1 "==== INSTRUMENTATION DIVERGENCE [", label, "]: ", why, " ====";
  -1 "---- source ----";
  {[i;l] -1 ((-4$string i), ": "), l}'[1 + til count src; src];
  -1 "---- before ----"; -1 .Q.s1 b;
  -1 "---- after  ----"; -1 .Q.s1 a;
  -1 "(source kept at ", .tst.testState.cdiff.dir, "/", label, ".q)";
  -1 "";
  .tst.testState.cdiff.keepDir: 1b;
 };

.tst.testState.cdiff.runSeed:{[seed]
  .tst.testState.cdiff.seedRng seed;
  n: 2 + .tst.testState.cdiff.randInt 5;
  src: .tst.testState.cdiff.genSource[".cdiffgen.f"; n];
  / Drawn after the body, so a seed still builds the function it always did.
  layout: .tst.testState.cdiff.pick key .tst.testState.cdiff.layouts;
  .tst.testState.cdiff.checkSource["seed_", string[seed], "_", string layout;
    .tst.testState.cdiff.layouts[layout] src]
 };

/ ---- fixed corpus: one function per dangerous construct --------------------
/ Every one of these has a specific reason to exist. The conditional-expression
/ cases are the regression that motivated the harness.
.tst.testState.cdiff.corpus: (
  (`guardEarlyReturn;
    (".cdiffgen.f:{[x]"; "    acc: 0;"; "    if[x < 0;"; "        :`negative"; "    ];";
     "    acc: acc + 1;"; "    acc"; " };"));
  (`condExprInline;
    (".cdiffgen.f:{[x]"; "    acc: $[x > 1; 5; 7];"; "    acc"; " };"));
  (`condExprMultiline;
    (".cdiffgen.f:{[x]"; "    acc: $[x > 1;"; "        5;"; "        7];"; "    acc"; " };"));
  (`condExprWithNestedIf;
    (".cdiffgen.f:{[x]"; "    acc: 0;"; "    $[x > 1;"; "        if[x > 2; acc: acc + 1];";
     "      x < 0;"; "        acc: acc + 2;"; "        acc: acc + 3];"; "    acc"; " };"));
  (`nestedIfMultiStatement;
    (".cdiffgen.f:{[x]"; "    acc: 0;"; "    if[x > 0;"; "        acc: acc + 1;";
     "        acc: acc + 2"; "    ];"; "    acc"; " };"));
  (`whileLoop;
    (".cdiffgen.f:{[x]"; "    acc: 0;"; "    i2: 0;"; "    while[i2 < 3;"; "        acc: acc + x;";
     "        i2: i2 + 1"; "    ];"; "    acc"; " };"));
  (`doLoop;
    (".cdiffgen.f:{[x]"; "    acc: 0;"; "    do[4; acc: acc + 1];"; "    acc"; " };"));
  (`nestedLambda;
    (".cdiffgen.f:{[x]"; "    g: {[y] z: y * 2; z + 1};"; "    acc: g x;"; "    acc"; " };"));
  (`nestedLambdaBranch;
    (".cdiffgen.f:{[x]"; "    g: {[y] if[y > 0; :y * 2]; y - 2};";
     "    acc: g x;"; "    acc"; " };"));
  (`stringWithSemicolon;
    (".cdiffgen.f:{[x]"; "    s: \"a;b;c{}\";"; "    acc: count s;"; "    acc"; " };"));
  (`trailingComments;
    (".cdiffgen.f:{[x]"; "    acc: 1;  / one ; here"; "    / whole-line comment";
     "    acc: acc + 1;"; "    acc"; " };"));
  (`multiStatementLine;
    (".cdiffgen.f:{[x]"; "    acc: 0; acc: acc + 1; acc: acc + 2;"; "    acc"; " };"));
  (`multiLineExpression;
    (".cdiffgen.f:{[x]"; "    acc: 1 +"; "        2 +"; "        3;"; "    acc"; " };"));
  (`signatureOnly;
    (enlist ".cdiffgen.f:{[x] x + 1 };"));
  (`noParams;
    (enlist ".cdiffgen.f:{ 42 };"));
  / A comment after an argument of $[...] sits inside the next argument's
  / range; a probe written there is commented out or breaks the rewrite.
  (`condExprCommentsBetweenArguments;
    (".cdiffgen.f:{[x]"; "    acc: $[x > 2; 5;    / high"; "      x > 0; 6;    / low";
     "      7];"; "    acc"; " };"));
  / A statement that starts with a string. Its probe goes before the string;
  / written after it, the function did not compile and lost every probe.
  (`stringLedStatements;
    (".cdiffgen.f:{[x]"; "    acc: \"n=\", string x;"; "    if[x > 1; \"big\"; acc: acc, \"!\"];";
     "    \"a; note with } and {\";"; "    \"|\", acc"; " };"));
  (`stringLedOneLine;
    (enlist ".cdiffgen.f:{[x] \"v\", string x };"));
  (`stringOnlyBody;
    (enlist ".cdiffgen.f:{[x] \"constant\" };"));
  (`stringLedKeyword;
    (".cdiffgen.f:{[x]"; "    pattern: $[x > 1; \"a*\"; \"b*\"];"; "    \"abc\" like pattern"; " };"))
 );

/ One function with a guard, a loop, a conditional expression and both kinds
/ of comment, in every layout.
.tst.testState.cdiff.layoutBase: (
  ".cdiffgen.f:{[x]"; "    acc: 0;"; "    if[x < 0;"; "        :`negative"; "    ];";
  "    / a comment line"; "    do[2;"; "        acc: acc + 1"; "    ];";
  "    acc: acc + $[x > 1;"; "        5;"; "        7];   / trailing comment";
  "    acc"; " };");
.tst.testState.cdiff.corpus,: {[layout]
  (`$"layout_", string layout; .tst.testState.cdiff.layouts[layout] .tst.testState.cdiff.layoutBase)
 } each key .tst.testState.cdiff.layouts;

/ A function too long for direct probes. q allows 239 constants in one
/ function and a direct probe adds two of its own, so these kept their entry
/ probe only; they now get compact probes, which must count the same and
/ leave the result alone. With a guard, a conditional and a nested lambda.
.tst.testState.cdiff.longFunction:{[n]
  (enlist ".cdiffgen.f:{[x]"), (enlist "    acc: 0;"),
    ({"    acc: acc + x * ", string[x mod 7], ";"} each til n),
    ("    if[x > 2;"; "        acc: acc + 1"; "    ];"; "    acc: acc + $[x > 0; 3; 4];";
     "    g: {[y] $[y > 5; y + 1; y - 1]};"; "    acc: g acc;"; "    acc"; " };")
 };
.tst.testState.cdiff.corpus,: {[n] (`$"longFunction", string n; .tst.testState.cdiff.longFunction n)} each 130 300;

.tst.testState.cdiff.runCorpus:{[]
  {[e] (e 0; .tst.testState.cdiff.checkSource[string e 0; e 1])}
    each .tst.testState.cdiff.corpus
 };

.tst.testState.cdiff.runSeeds:{[seeds]
  {[s] (`$"seed_", string s; .tst.testState.cdiff.runSeed s)} each seeds
 };

.tst.testState.cdiff.summarise:{[results]
  bad: results where not (results[;1]) in `pass`notInstrumented`loadFail;
  notInst: results where (results[;1]) = `notInstrumented;
  passed: results where (results[;1]) = `pass;
  `diverged`notInstrumented`passed!(bad; notInst; passed)
 };

/ ============================================================================
.tst.desc["statement/branch instrumentation: differential vs uninstrumented (#slow)"]{
  beforeAll{
    .tst.testState.cdiff.savedCoverage:
      .tst.testState.cdiff.coverageKeys!
      {@[get;x;{[e] ::}]} each .tst.testState.cdiff.coverageKeys;
    .tst.testState.cdiff.resetCoverage[];
  };
  afterAll{
    d: .tst.testState.cdiff.dir;
    $[.tst.testState.cdiff.keepDir;
        -1 "NOTE: differential sources kept for post-mortem: ", d;
        if[(d like "*/resq_cdiff_*") and .utl.pathExists d;
            @[system; "rm -rf -- ", .utl.shellQuote d; {[e] }]]];
    saved:.tst.testState.cdiff.savedCoverage;
    {[n;v] set[n;v]}'[key saved;value saved];
  };

  should["preserve behaviour across the dangerous-construct corpus"]{
    res: .tst.testState.cdiff.summarise .tst.testState.cdiff.runCorpus[];
    bad: $[count res`diverged; -3! (res`diverged)[;0]; ""];
    must[0 = count res`diverged;
         "instrumentation changed behaviour for: ", bad];
    / Each case must be measured. One that loads and is left uninstrumented
    / behaves the same before and after, so it would pass the check above.
    must[(count res`passed) = count .tst.testState.cdiff.corpus;
         "the whole corpus must load and instrument; not instrumented: ",
         (-3! (res`notInstrumented)[;0]), ", passed ", string[count res`passed],
         " of ", string count .tst.testState.cdiff.corpus];
  };

  should["preserve behaviour across seeded random functions"]{
    seedCount:.tst.testState.cdiff.seedCount[];
    -1 "COVERAGE_DIFFERENTIAL_SEEDS=",string seedCount;
    res: .tst.testState.cdiff.summarise .tst.testState.cdiff.runSeeds 1 + til seedCount;
    bad: $[count res`diverged; -3! (res`diverged)[;0]; ""];
    must[0 = count res`diverged;
         "instrumentation changed behaviour for: ", bad];
    must[seedCount = count res`passed;
         "every seed must load and instrument; not instrumented: ",
         (-3! 20 sublist (res`notInstrumented)[;0]), ", passed ", string[count res`passed],
         " of ", string seedCount];
  };
 };
