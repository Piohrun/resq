\d .tst
/ Part of qspec's surface, kept for source compatibility: resQ assigns into
/ .tst directly and does not call this itself, but an out-of-tree tool built
/ on qspec may.
uiSet:{.[`.tst;(),x;:;y]}

resetExpecList:{.tst.expecList: ()} 
resetExpecList[];
currentBefore:{}
currentAfter:{}
currentNs:`.
currentSourceLine:0Ni

before:{[code]
 .tst.currentBefore: code
 }

after:{[code]
 .tst.currentAfter: code
 }

/ File-level setup/teardown hooks (run once per describe block).
currentBeforeAll:{}
currentAfterAll:{}
/ Flags track whether beforeAll/afterAll was set by a setter since the last
/ desc consumed (and reset) them. Robust against lambda-identity pitfalls:
/ comparing two empty lambdas from different definition sites with ~ is not
/ reliable, so we never compare lambdas to detect "was it set" -- a flag is.
currentBeforeAllSet:0b
currentAfterAllSet:0b

beforeAll:{[code]
 .tst.currentBeforeAll: code;
 .tst.currentBeforeAllSet: 1b
 }

afterAll:{[code]
 .tst.currentAfterAll: code;
 .tst.currentAfterAllSet: 1b
 }

/ A hook is "already set" only if the key is present AND carries a real value.
/ Joining expectations that HAVE before/after (e.g. those returned by an alt
/ block, which fills them on the way out) with ones that do not coerces the list
/ to a table, and q fills the new rows' before/after with a `::` placeholder.
/ Treating that placeholder as a real hook meant a `before`/`after` declared
/ AFTER an alt block silently never ran -- qspec explicitly allows hooks to be
/ declared after the expectations they apply to.
hookUnset:{[ex;k]
  if[not k in key ex; :1b];
  v: ex k;
  ((::) ~ v) or (() ~ v)
 }

fillExpecBA:{[x]
  { [ex]
    if[.tst.hookUnset[ex; `before]; ex[`before]: .tst.currentBefore];
    if[.tst.hookUnset[ex; `after];  ex[`after]:  .tst.currentAfter];
    ex
  } each x
 }

/ q refuses to join tables with different schemas. Expectations collected
/ before an alt block do not yet have hook columns, while the alt's expectations
/ are filled before being merged back into the outer list. Add only placeholder
/ columns here: fillExpecBA still gets the final say, so hooks declared after an
/ expectation retain qspec's documented behaviour.
ensureExpecHookColumns:{[expecs]
  if[not 98h = type expecs; :expecs];
  if[not `before in cols expecs; expecs:update before:(::) from expecs];
  if[not `after in cols expecs; expecs:update after:(::) from expecs];
  expecs
 }

/ Every DSL constructor appends through here. `new` is one expectation dict or
/ a table of them. In-place `,:` is NOT usable: it type-checks against the first
/ row, so a holds[] with a dict/list/lambda `vars` or an integer maxFailRate
/ after a should signalled 'type and the whole file failed to load. A plain `,`
/ promotes such columns to general lists, but needs identical columns, so the
/ `::` fill that `,:` used to give rows missing an alt block's before/after
/ columns is done explicitly (hookUnset reads `::` as "not yet set").
appendExpecs:{[expecs;new]
  / A declaration made while a test body runs, outside any desc block being
  / read, is never run by the runner: a `should` written inside another test
  / by mistake looks like a test and is not one. Code that builds an
  / expectation to run it by hand (qspec's own suite does) looks the same, so
  / this is counted for the run audit, not refused.
  if[.tst.testBodyRunning and not .tst.dslDeclarationAuditActive;
    .tst.app.declaredInsideTests,: enlist .tst.currentContext`file`suite`test];
  if[99h = type new; new: enlist new];
  if[0 = count new; :expecs];
  if[not 98h = type expecs; :expecs, new];
  if[0 = count expecs; :new];
  fill:{[names;ex] ex, names!(count names)#enlist (::)};
  extra: (cols new) except cols expecs;
  if[count extra; expecs: fill[extra] each expecs];
  missing: (cols expecs) except cols new;
  if[count missing; new: fill[missing] each new];
  expecs, (cols expecs)#new
 }

alt:{[code]
 oldBefore: .tst.currentBefore;
 oldAfter: .tst.currentAfter;
 oldExpecList: .tst.ensureExpecHookColumns .tst.expecList;
 .tst.expecList: ();
 code[];
 el:fillExpecBA .tst.expecList;
 .tst.currentBefore: oldBefore;
 .tst.currentAfter: oldAfter;
 .tst.expecList: oldExpecList, el;
 }

should:{[des;code]
  desStr: .tst.toString des;
  tags: `$ {x where x like "#*"} " " vs desStr;
  .tst.expecList: .tst.appendExpecs[.tst.expecList; .tst.internals.testObj, (`desc`code`tags`namespace`line!(desStr;code;tags;.tst.currentNs;.tst.currentSourceLine))]
 }

/ Register a table of cases without executing the test body. Every row becomes
/ an independently identifiable expectation, which lets discovery, sharding,
/ and reporters see the complete case inventory before execution. Case columns
/ must be the leading lambda parameters; any remaining parameters are fixtures.
shouldEach:{[des;data;code]
  if[not 98h=type data;
    '"shouldEach expects a table of declarative parameter rows"];
  if[0=count data;
    '"shouldEach expects at least one declarative parameter row"];
  if[not type[code] within 100 104h;
    '"shouldEach expects a q function as its test body"];
  names:`symbol$cols data;
  args:`symbol$(),(value code) 1;
  args:args where not (null args) or args~\:(::);
  if[(count args)<count names;
    '"shouldEach body has fewer parameters than the case table"];
  if[not names~count[names]#args;
    '"shouldEach table columns must match the body's leading parameter names"];
  desStr:.tst.toString des;
  tags:`$ {x where x like "#*"} " " vs desStr;
  cases:{[desStr;tags;names;code;i;params]
    .tst.internals.caseObj,
      `desc`parentDesc`code`tags`namespace`line`caseIndex`parameters`caseNames`caseArgs!(
        desStr," [case ",string[i+1],"]";
        desStr;code;tags;.tst.currentNs;.tst.currentSourceLine;
        "j"$i;params;names;value params)
  }[desStr;tags;names;code]'[til count data;{[table;i]table i}[data] each til count data];
  / One join for the whole case table (see .tst.internals.defaultExpecObj).
  .tst.expecList: .tst.appendExpecs[.tst.expecList; cases];
  ::
 }

holds:{[des;props;code]
  desStr: .tst.toString des;
  d: .tst.internals.fuzzObj, (`desc`code`namespace`line!(desStr;code;.tst.currentNs;.tst.currentSourceLine));
  / Handle single-key dict (type -20 enumeration) and regular dict (type 99)
  propsDict: $[99h = type props; props;
               (type props) in -20 20h; (enlist key props)!(enlist value props);
               ()!()];
  / The fuzz runner reads runs/vars/maxFailRate as top-level keys (all in the
  / base), so override those directly; stash everything under `props too so the
  / column set stays uniform and any other consumer can read it back.
  if[0 < count propsDict;
    known: (key propsDict) inter `runs`vars`maxFailRate;
    if[0 < count known; d: d, known#propsDict];
    d[`props]: propsDict];
  .tst.expecList: .tst.appendExpecs[.tst.expecList; d]
 }

perf:{[des;props;code]
  desStr: .tst.toString des;
  d: .tst.internals.perfObj, (`desc`code`line!(desStr;code;.tst.currentSourceLine));
  / Handle single-key dict (type -20 enumeration) and regular dict (type 99)
  propsDict: $[99h = type props; props;
               (type props) in -20 20h; (enlist key props)!(enlist value props);
               ()!()];
  / The perf runner reads opts from expec`props, so stash props there.
  if[0 < count propsDict; d[`props]: propsDict];
  .tst.expecList: .tst.appendExpecs[.tst.expecList; d]
 }

/ Register a skipped expectation under an explicit description.
skipNamed:{[desStr;reason;code]
  d: .tst.internals.testObj, (`desc`code`result`skipReason`line!(.tst.toString desStr; {}; `skip; reason;.tst.currentSourceLine));
  .tst.expecList: .tst.appendExpecs[.tst.expecList; d]
 }

/ Skip a test with a reason
skip:{[reason;code]
  .tst.skipNamed["SKIP: ", .tst.toString reason; reason; code]
 }

/ Mark a test as pending (placeholder)
pending:{[reason]
  desStr: "PENDING: ", .tst.toString reason;
  d: .tst.internals.testObj, (`desc`code`result`skipReason`line!(desStr; {}; `pending; reason;.tst.currentSourceLine));
  .tst.expecList: .tst.appendExpecs[.tst.expecList; d]
 }

/ Conditionally skip based on a condition.
/ The description stays the SAME whether or not it skips. Reporters key test
/ identity on the description, and this test previously reported as "reason"
/ where it ran and "SKIP: reason" where it did not — so every environment-gated
/ test (a platform check, a `which q` probe) looked like a different test
/ between environments, breaking CI history and flaky-test tracking. An
/ explicit skip[] keeps its prefix: it is always skipped, so its name is stable.
skipIf:{[condition;reason;code]
  $[condition; .tst.skipNamed[reason; reason; code]; should[reason; code]]
 }

/ Retry a flaky test up to N times before failing the suite.
retry:{[retries;des;code]
  desStr: .tst.toString des;
  d: .tst.internals.testObj, (`desc`code`retries`namespace`line!(desStr;code;retries;.tst.currentNs;.tst.currentSourceLine));
  .tst.expecList: .tst.appendExpecs[.tst.expecList; d]
 }

/ testOnly: focus the suite on specific tests. When any testOnly test is
/ defined in a suite, only the testOnly tests run for that suite; the
/ remaining tests are reported as skipped (see .tst.applyTestOnlyFocus).
/ The `only:1b flag and `only tag are what the focus pre-step consumes.
testOnly:{[des;code]
  desStr: .tst.toString des;
  tags: (`$"only"), `$ {x where x like "#*"} " " vs desStr;
  .tst.expecList: .tst.appendExpecs[.tst.expecList; .tst.internals.testObj, (`desc`code`tags`namespace`only`line!(desStr;code;tags;.tst.currentNs;1b;.tst.currentSourceLine))]
 }

/ Loader-side declaration audit. q silently turns an under-applied function into
/ a projection, so `holds["name"]{...}` can otherwise vanish without adding a
/ test or raising an error. preprocessScript enters through the unary *Entry
/ functions below; a fully-applied constructor marks its declaration complete.
/ desc[] rejects anything still incomplete after its body returns.
.tst.emptyDslDeclarations:{[]
  flip `id`line`verb`completed!(`long$();`int$();`symbol$();`boolean$())
 };
.tst.dslDeclarations: .tst.emptyDslDeclarations[];
.tst.dslDeclarationNextId: 0j;
.tst.dslDeclarationAuditActive: 0b;
.tst.dslArityUsage:
  `should`it`shouldEach`holds`perf`skip`pending`skipIf`retry`testOnly!
  ("should[description]{code}";
   "it[description]{code}";
   "shouldEach[description;table]{code}";
   "holds[description;properties]{code}";
   "perf[description;properties]{code}";
   "skip[reason]{code}";
   "pending[reason]";
   "skipIf[condition;description]{code}";
   "retry[count;description]{code}";
   "testOnly[description]{code}");

.tst.beginDslDeclaration:{[lineNo;verb]
  if[not .tst.dslDeclarationAuditActive; :0Nj];
  .tst.dslDeclarationNextId+: 1;
  .tst.dslDeclarations,: enlist
    `id`line`verb`completed!(.tst.dslDeclarationNextId;"i"$lineNo;verb;0b);
  .tst.dslDeclarationNextId
 };

.tst.finishDslDeclaration:{[id]
  if[null id; :()];
  matches: where .tst.dslDeclarations[`id] = id;
  if[count matches;
    .tst.dslDeclarations[first matches;`completed]: 1b];
  ::
 };

.tst.dslArityError:{[declarations]
  row: first declarations;
  verb: row`verb;
  usage: $[verb in key .tst.dslArityUsage;
            .tst.dslArityUsage verb;
            string[verb], "[...]" ];
  at: $[null row`line; " declaration"; " declaration at line ", string row`line];
  "DSL arity error: ", string[verb], at, " was not fully applied; expected ", usage
 };

/ Line-aware wrappers inserted by loader.q. The shared dispatcher restores the
/ previous value even when a constructor signals, so nested/programmatic DSL use
/ cannot inherit a stale source line.
.tst.callExpectationAt:{[lineNo;fn;args]
  previous: .tst.currentSourceLine;
  .tst.currentSourceLine: "i"$lineNo;
  outcome: @[{[pair] (0b;.[pair 0;pair 1])};(fn;args);{[err](1b;err)}];
  .tst.currentSourceLine: previous;
  if[first outcome; 'last outcome];
  last outcome
 };

shouldAt:{[lineNo;des;code] .tst.callExpectationAt[lineNo;.tst.should;(des;code)]}
itAt:{[lineNo;des;code] .tst.callExpectationAt[lineNo;.tst.should;(des;code)]}
shouldEachAt:{[lineNo;des;data;code] .tst.callExpectationAt[lineNo;.tst.shouldEach;(des;data;code)]}
holdsAt:{[lineNo;des;props;code] .tst.callExpectationAt[lineNo;.tst.holds;(des;props;code)]}
perfAt:{[lineNo;des;props;code] .tst.callExpectationAt[lineNo;.tst.perf;(des;props;code)]}
skipAt:{[lineNo;reason;code] .tst.callExpectationAt[lineNo;.tst.skip;(reason;code)]}
pendingAt:{[lineNo;reason] .tst.callExpectationAt[lineNo;.tst.pending;enlist reason]}
skipIfAt:{[lineNo;condition;reason;code] .tst.callExpectationAt[lineNo;.tst.skipIf;(condition;reason;code)]}
retryAt:{[lineNo;retries;des;code] .tst.callExpectationAt[lineNo;.tst.retry;(retries;des;code)]}
testOnlyAt:{[lineNo;des;code] .tst.callExpectationAt[lineNo;.tst.testOnly;(des;code)]}

/ Unary entry points are deliberately applied before any user-supplied
/ arguments. Each returns a projection carrying its declaration id, so only the
/ exact source declaration that reaches full arity can complete the audit row.
/ The loader passes 0N and prefixes a literal description with
/ "\001<line>\001" (see .tst.lineTaggedVerbs in loader.q). Returns the
/ effective line and the description the user wrote.
.tst.untagDescription:{[lineNo;des]
  if[not null lineNo; :(lineNo;des)];
  if[not 10h = type des; :(lineNo;des)];
  if[not "\001" = first des; :(lineNo;des)];
  close: 1 + (1 _ des) ? "\001";
  if[close >= count des; :(lineNo;des)];
  ("I"$ 1 _ close # des; (close + 1) _ des)
 };
shouldEntry:{[lineNo]
  id: .tst.beginDslDeclaration[lineNo;`should];
  {[id;lineNo;des;code]
    .tst.finishDslDeclaration id;
    tagged: .tst.untagDescription[lineNo;des];
    .tst.shouldAt[tagged 0;tagged 1;code]}[id;lineNo;;]
 };
itEntry:{[lineNo]
  id: .tst.beginDslDeclaration[lineNo;`it];
  {[id;lineNo;des;code]
    .tst.finishDslDeclaration id;
    tagged: .tst.untagDescription[lineNo;des];
    .tst.itAt[tagged 0;tagged 1;code]}[id;lineNo;;]
 };
shouldEachEntry:{[lineNo]
  id:.tst.beginDslDeclaration[lineNo;`shouldEach];
  {[id;lineNo;des;data;code] .tst.finishDslDeclaration id; .tst.shouldEachAt[lineNo;des;data;code]}[id;lineNo;;;]
 };
holdsEntry:{[lineNo]
  id: .tst.beginDslDeclaration[lineNo;`holds];
  {[id;lineNo;des;props;code] .tst.finishDslDeclaration id; .tst.holdsAt[lineNo;des;props;code]}[id;lineNo;;;]
 };
perfEntry:{[lineNo]
  id: .tst.beginDslDeclaration[lineNo;`perf];
  {[id;lineNo;des;props;code] .tst.finishDslDeclaration id; .tst.perfAt[lineNo;des;props;code]}[id;lineNo;;;]
 };
skipEntry:{[lineNo]
  id: .tst.beginDslDeclaration[lineNo;`skip];
  {[id;lineNo;reason;code] .tst.finishDslDeclaration id; .tst.skipAt[lineNo;reason;code]}[id;lineNo;;]
 };
pendingEntry:{[lineNo]
  id: .tst.beginDslDeclaration[lineNo;`pending];
  {[id;lineNo;reason] .tst.finishDslDeclaration id; .tst.pendingAt[lineNo;reason]}[id;lineNo;]
 };
skipIfEntry:{[lineNo]
  id: .tst.beginDslDeclaration[lineNo;`skipIf];
  {[id;lineNo;condition;reason;code] .tst.finishDslDeclaration id; .tst.skipIfAt[lineNo;condition;reason;code]}[id;lineNo;;;]
 };
retryEntry:{[lineNo]
  id: .tst.beginDslDeclaration[lineNo;`retry];
  {[id;lineNo;retries;des;code] .tst.finishDslDeclaration id; .tst.retryAt[lineNo;retries;des;code]}[id;lineNo;;;]
 };
testOnlyEntry:{[lineNo]
  id: .tst.beginDslDeclaration[lineNo;`testOnly];
  {[id;lineNo;des;code] .tst.finishDslDeclaration id; .tst.testOnlyAt[lineNo;des;code]}[id;lineNo;;]
 };

uiRuntimeNames:`fixture`fixtureAs`mock
uiRuntimeCode: (.tst.fixture;.tst.fixtureAs;.tst.mock)

.tst.desc:{[title;expectations]
 oldBefore: .tst.currentBefore;
 oldAfter: .tst.currentAfter;
 oldBeforeAll: .tst.currentBeforeAll;
 oldAfterAll: .tst.currentAfterAll;
 / A beforeAll/afterAll defined OUTSIDE a describe block is a silent footgun:
 / the reset below wipes it before the block's hooks are captured. If the
 / corresponding flag is already set at entry (i.e. a setter ran before this
 / desc body executes), warn once -- that hook will be ignored. We rely on the
 / flag rather than comparing lambdas (empty lambdas from different sites are
 / not guaranteed ~-equal).
 if[.tst.currentBeforeAllSet;
   -1 "WARNING: beforeAll defined outside a describe block is ignored (call it inside the block)";
 ];
 if[.tst.currentAfterAllSet;
   -1 "WARNING: afterAll defined outside a describe block is ignored (call it inside the block)";
 ];
 .tst.currentBeforeAll: {};
 .tst.currentAfterAll: {};
 .tst.currentBeforeAllSet: 0b;
 .tst.currentAfterAllSet: 0b;
 oldExpecList: .tst.expecList;
 oldDslDeclarations: .tst.dslDeclarations;
 oldDslDeclarationAuditActive: .tst.dslDeclarationAuditActive;
 .tst.dslDeclarations: .tst.emptyDslDeclarations[];
 .tst.dslDeclarationAuditActive: 1b;
 .tst.expecList: ();
 specObj: .tst.internals.specObj;
 titleStr: .tst.toString title;
 specObj[`title]: titleStr;
 specObj[`tags]: `$ {x where x like "#*"} " " vs titleStr;
 / Capture the context where this spec is defined
  specObj[`context]: specObj[`namespace]: system "d";

 oldDir: system "d";
 bodyOutcome: @[
   {[fn] fn[]; (0b;::)};
   expectations;
   {[err] (1b;err)}];
 system "d ", string oldDir;
 incompleteDeclarations:
   .tst.dslDeclarations where not .tst.dslDeclarations`completed;
 .tst.dslDeclarations: oldDslDeclarations;
 .tst.dslDeclarationAuditActive: oldDslDeclarationAuditActive;

 / Restore collection/hook state before surfacing either the original body
 / exception or an arity audit error. loadTests can then roll the file back
 / without leaving the next describe block in a half-open state.
 if[(first bodyOutcome) or 0 < count incompleteDeclarations;
   .tst.currentBefore: oldBefore;
   .tst.currentAfter: oldAfter;
   .tst.currentBeforeAll: oldBeforeAll;
   .tst.currentAfterAll: oldAfterAll;
   .tst.currentBeforeAllSet: 0b;
   .tst.currentAfterAllSet: 0b;
   .tst.expecList: oldExpecList;
   if[first bodyOutcome; 'last bodyOutcome];
   '.tst.dslArityError incompleteDeclarations;
 ];
 
 / Use hsym format for tstPath - compatible with ` vs for path operations
 specObj[`tstPath]: $[`FILELOADING in key `.resq; .resq.FILELOADING;
     `FILELOADING in key `.utl; .utl.FILELOADING; `$":unknown"];
  specObj[`expectations]:fillExpecBA .tst.expecList;
  if[1b~@[get;`.tst.app.numberingTests;0b];specObj:.tst.numberDuplicateTests specObj];
  / Attach suite-level hooks unconditionally ({} when never set) so every spec
  / dict carries identical keys (enlist-dict-becomes-table requires this).
  specObj[`beforeAll]: .tst.currentBeforeAll;
  specObj[`afterAll]: .tst.currentAfterAll;
  .tst.currentBefore: oldBefore;
  .tst.currentAfter: oldAfter;
  .tst.currentBeforeAll: oldBeforeAll;
  .tst.currentAfterAll: oldAfterAll;
  / The in-block hooks have been captured into specObj; clear the set-flags so
  / a later top-level desc does not inherit this block's "was set" state.
  .tst.currentBeforeAllSet: 0b;
  .tst.currentAfterAllSet: 0b;
  .tst.expecList: oldExpecList;
  / Note: Don't add spec to expecList - it causes type conflicts when tests
  / call should[] while expecList contains specs (different column structure).
  / The descLoaded callback handles spec collection via .tst.app.allSpecs.
  .tst.restore[];
  .tst.callbacks.descLoaded specObj;
  specObj
 }
/ desc is a q keyword: a bare `desc` here is q's sort, not .tst.desc, and
/ describe was bound to it.
describe:.tst.desc
it:should

uiNames:`before`after`should`it`holds`perf`alt`describe`skip`pending`skipIf
uiCode:(before;after;should;it;holds;perf;alt;.tst.desc;skip;pending;skipIf)

\d .
/ Expose DSL in root for direct/root-context compatibility. init.q also captures
/ the same values under stable .tst.dsl bindings; reserved .q is untouched.
if[.resq.exportRootDsl[];
    describe: .tst.desc; should: .tst.should; it: .tst.should; shouldEach:.tst.shouldEach;
    before: .tst.before; after: .tst.after;
    beforeAll: .tst.beforeAll; afterAll: .tst.afterAll;
    holds: .tst.holds; perf: .tst.perf; alt: .tst.alt;
    skip: .tst.skip; pending: .tst.pending; skipIf: .tst.skipIf;
    retry: .tst.retry; testOnly: .tst.testOnly];

.tst.uiExports: `describe`should`it`shouldEach`before`after`beforeAll`afterAll`holds`perf`alt`skip`pending`skipIf`retry`testOnly!(
    .tst.desc;
    .tst.should;
    .tst.should;
    .tst.shouldEach;
    .tst.before;
    .tst.after;
    .tst.beforeAll;
    .tst.afterAll;
    .tst.holds;
    .tst.perf;
    .tst.alt;
    .tst.skip;
    .tst.pending;
    .tst.skipIf;
    .tst.retry;
    .tst.testOnly);

\d .tst
::
