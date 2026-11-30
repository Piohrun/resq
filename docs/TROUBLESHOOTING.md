# resQ Troubleshooting Guide

Common issues and their solutions when using the resQ testing framework.

---

## Table of Contents

1. [Test Loading Errors](#1-test-loading-errors)
2. [Assertion Failures](#2-assertion-failures)
3. [Mock and Spy Issues](#3-mock-and-spy-issues)
4. [Fixture Problems](#4-fixture-problems)
5. [Async and Timing Issues](#5-async-and-timing-issues)
6. [Property-Based Testing](#6-property-based-testing)
7. [Snapshot Testing](#7-snapshot-testing)
8. [CI/CD Integration](#8-cicd-integration)
9. [Performance Issues](#9-performance-issues)
10. [q Language Limitations](#10-q-language-limitations)

---

## 1. Test Loading Errors

### Syntax errors report "near line N"

When a test file fails to parse, resQ reports the location:

```
CRITICAL LOAD ERROR in tests/mytest.q near line 7: { (near line 7: bad q syntax {)
```

The `near line N` fragment points to the failing construct so you can find the
problem without manually scanning the file. Note: for multi-line constructs (e.g.
a lambda spanning several lines) the reported line number is where the parser
encountered the problem, which may be slightly after the actual mistake.

---

### Error: "CRITICAL LOAD ERROR" with backslash

**Symptom:**
```
CRITICAL LOAD ERROR in tests/mytest.q: "\l lib/mock.q"
```

**Cause:** String containing `\l` is being interpreted as a system command during `value` evaluation.

**Solution:** Escape the backslash in strings:
```q
/ Wrong
testContent: "\l lib/mock.q";

/ Correct
testContent: "\\l lib/mock.q";
```

---

### Error: "/" during test loading

**Symptom:**
```
CRITICAL LOAD ERROR in tests/mytest.q: /
```

**Cause:** Forward slashes in symbol literals are being interpreted as comments during `value` evaluation.

**Solution:** Construct symbols from strings instead:
```q
/ Wrong
expected: `lib/mock.q`lib/fixture.q;

/ Correct
expected: (`$"lib/mock.q"; `$"lib/fixture.q");
```

---

### Error: "type" error when loading test file

**Symptom (previous versions):**
```
!!! HALTING FAILURE !!!
Suite: My Test Suite
Error: type
```

**Note:** In current resQ this error class no longer surfaces from a failing assertion — a failing `musteq` is now classified as a failure and shows a proper `Got X — expected Y` FAILURE DIFF. If you still see `Error: type` it is a genuine type mismatch in the test body itself (not in the diff renderer). Check for the right-to-left precedence trap: `(2 + 2) musteq 4`, not `2 + 2 musteq 4`.

---

### Error: FILE_LOAD_ERROR: mismatch

**Symptom (previous versions):**
```
FILE_LOAD_ERROR: mismatch
```

**Cause:** Mixing `skip`, `pending`, `skipIf`, `retry`, or `testOnly` with `should` inside one desc block used to crash the whole file due to mismatched internal schemas.

**Current behaviour:** This is fixed. All DSL constructors share one unified expectation schema and can be mixed freely. If you still see a `mismatch` error it is a genuine q type mismatch elsewhere in the file.

---

### Every test errors with the name of an application table or function

**Symptom:** each test in a file reports `Error: trade` (or another bare
application name), although the application loaded without complaint.

**Cause:** the application returned to the root namespace with `\d .` or `system "d ."` and
defined that name there. resQ loads each test file into its own `.sandbox_S_*` namespace by default, and q
looks a bare name up in the namespace of the code using it (never falling back to root).

**Solution:** run with `-root-load`, set `"rootLoad": true` in `resq.json`, or
use `bin/qspec`. See [Sandboxed Loading](MIGRATION.md#sandboxed-loading). If the
host embeds resQ via `lib/init.q` and wants to avoid adding resQ's bare root
aliases (`describe`, `must*`, etc.), set `.resq.noRootExports: 1b` or
`RESQ_NO_ROOT_EXPORTS=1` before loading `lib/init.q` (see [Embedded execution](EMBEDDED.md)).

---

### An application function named `after`, `skip`, `fixture`, ... is not called

**Symptom:** A test calls an application function that has the name of a
resQ word, `after[1]` or `skip[x]`, and gets `::` back or registers a hook.

**Cause:** In a test file, these names followed by `[`, `{`, `(`, a quote, a
backtick, an adverb, or `each` are resQ's: `after`, `afterAll`, `alt`,
`before`, `beforeAll`, `describe`, `fixture`, `fixtureAs`, `holds`, `it`,
`pending`, `perf`, `registerCleanup`, `registerSpecCleanup`, `retry`,
`should`, `shouldEach`, `skip`, `skipIf`, `tempFile`, `testOnly`. The
assertions (`musteq`, `must`, ...) and `mock` are resQ's in every position.

**Solution:** Call the application's function by juxtaposition, which resQ
leaves alone: `after 1`, `skip x`, `after . (a;b)` for several arguments,
or by its qualified name (`.app.after[1]`). Used as a value, as in
`f: after`, the name is the application's too.

---

### Error: Test file not found

**Symptom:**
```
Error loading test: tests/mytest.q not found
```

**Cause:** Path is incorrect or file doesn't exist.

**Solutions:**
1. Verify the file exists: `ls tests/mytest.q`
2. Use absolute paths or paths relative to project root
3. Check file extension is `.q`

**Note:** When a path is passed explicitly on the command line and the file does not exist, resQ now exits with code 4 (`LOAD_ERROR`) and prints `Explicit test path not found: <path>`. A typo will no longer produce a silent green run.

A path that names a file resQ does not load, such as `resq test notes.txt tests/`,
and a test file a directory lists but the system cannot open (a symbolic link
to a file that is gone) are reported as `Incomplete test discovery`. That is a
warning, because a shell glob such as `tests/*` names other files by accident,
and an error with exit code 4 under `-strict`.

An option is refused by a command that does not read it:
`resq test -mutation-min 100` and `resq mutate -cov-min 80` end with
`CLI ERROR: Option ... has no effect on ...` and exit 1. Both used to run and
ignore the gate.

---

## 2. Assertion Failures

### Reading the backtrace on a runtime error

A test that *throws* (as opposed to failing an assertion) reports the q error,
the file/suite/test context, and a `Q Backtrace:` with the frames of your code:

```
BOOM_AT_LEAF

File: :/proj/tests/test_bt.q
Suite: Backtrace
Test: nested runtime error

Q Backtrace:
  [23] .deep.leaf:{[] '"BOOM_AT_LEAF"}
                      ^
  [22] .deep.middle:{[] .deep.leaf[]}
                        ^
  [21] .deep.outer:{[] .deep.middle[]}
                       ^
  [20] { .deep.outer[] }
         ^
  ... (18 resQ runner frames omitted)
```

Frames read innermost first, and the caret marks the failing expression. The
trailing note counts resQ's own dispatch frames, which are dropped because they
are identical for every error and never point at the cause. Only the outermost
run of them is removed: a q primitive hop inside your own call chain (such as
`(.q.each)`) is kept, and an error raised inside resQ itself keeps its full
trace, since there those frames *are* the evidence.

Assertion failures do not throw, so they carry a `FAILURE DIFF` rather than a
backtrace. If you want a backtrace for a failing comparison, signal instead:
`if[not cond; '"explain"]`.

### Unexpected type mismatch

**Symptom:**
```
Type mismatch
  Expected type: -7h
  Actual type:   -6h
```

**Cause:** Comparing int (type -6h) with long (type -7h).

**Solution:** Ensure consistent types:
```q
/ Problem
42 musteq 42j;  / int vs long

/ Solutions
42j musteq 42j;          / Both long
(`long$42) musteq 42j;   / Cast to match
```

---

### Float comparison fails

**Symptom:**
```
Got 3.14159 — expected 3.14159
```

**Cause:** Floating point precision differences.

**Solution:** Use `mustdelta` for floating point comparisons:
```q
/ Problem
result musteq 3.14159;

/ Solution
mustdelta[0.00001; result; 3.14159];
```

---

### Table comparison shows no obvious difference

**Symptom:** Tables look identical but `musteq` fails.

**Cause:** Could be column order, key differences, or metadata.

**Solutions:**
```q
/ Check column order
cols expected
cols actual

/ Check if keyed
type expected  / 98h = unkeyed, 99h = keyed

/ Use order-ignoring comparison
mustmatchignoringorder[actual; expected];

/ Compare specific columns only
actual mustincludecols expected;
```

---

### "Expected X to be greater than 0" when value is 0

**Symptom:**
```
Expected 0 to be greater than 0
```

**Cause:** The value being tested is actually 0, not what you expected.

**Solutions:**
1. Debug the actual value:
```q
should["test something"]{
    result: .myFunc[];
    -1 "DEBUG: result = ", .Q.s1 result;  / Add debug output
    count result mustgt 0;
};
```

2. Check if the function is being mocked incorrectly
3. Verify test setup is correct

---

## 3. Mock and Spy Issues

### Mock not being restored

**Symptom:** Mock value persists after test, affecting other tests.

**Cause:** A manually installed mock or direct assignment bypassed resQ's mock
registry, or the target was changed outside the test lifecycle.

**Solution:** resQ automatically restores mocks after each test. If you see this issue:
1. Ensure mocks are installed through `mock`/`.tst.mock` rather than assignment.
2. Manually call `.tst.restore[]` if the mock was created outside a test.
3. Ensure mock names use the correct namespace prefix.

Fail-hard, hook errors, and recoverable runner exceptions all execute mandatory
mock, pollution, resource, and registered cleanup before reporting.

---

### Mock creates wrong variable location

**Symptom:** Global variable `foo` becomes `.tst.foo` instead.

**Cause:** When running in `.tst` namespace, `foo set value` creates `.tst.foo`.

**Solution:** This is fixed in resQ. If you see this in custom code, use:
```q
/ For global variables, use functional form
@[`.;`foo;:;value];

/ Or use the full mock function which handles this
`foo mock value;
```

---

### Spy not recording calls

**Symptom:** `.tst.callCount` returns 0 even though function was called.

**Causes and Solutions:**

1. **Function was called before spy was set up:**
```q
/ Wrong order
.myFunc[];  / Called before spy
.tst.spy[`.myFunc; ::];

/ Correct order
.tst.spy[`.myFunc; ::];
.myFunc[];  / Now calls are tracked
```

2. **Wrong function name:**
```q
/ Check the exact name
.tst.spy[`.module.func; ::];  / Note the leading dot and full path
```

3. **Function doesn't exist:**
```q
/ Verify function exists before spying
type `.module.func  / Should return 100h for functions
```

---

### "Cannot mock a system namespace"

**Symptom:**
```
'Cannot mock a system namespace
```

**Cause:** Attempting to mock the bare namespace symbol itself — `.q`, `.Q`, `.z`, `.h`, `.j`, `.tst`, `.resq`, or `.utl`.

The guard checks whether the mock target equals one of those namespace symbols exactly. Individual members (e.g. `.Q.s`) are **not** blocked by this guard — though mocking framework internals is still inadvisable.

**Solution:** Create a wrapper function and mock that instead:
```q
/ Wrong — tries to replace the entire .Q namespace dict
`.Q mock (::);

/ Correct: wrap the specific function you need to control
.myModule.serialize: .Q.s;
/ Then mock your wrapper
`.myModule.serialize mock {x};
```

---

## 4. Fixture Problems

### "Fixture not found"

**Symptom:**
```
'Error loading fixture 'mydata', not found in /path/to/tests
```

**Causes and Solutions:**

1. **File doesn't exist:** Create the fixture file
2. **Wrong location:** Place fixture in:
   - Same directory as test file
   - `fixtures/` subdirectory of test directory
3. **Wrong name:**
```q
/ If file is "users.json", use:
fixture[`users];  / or
.tst.fixtureAs[`users; `myUsers];
```

---

### Fixture not being cleaned up

**Symptom:** Temporary files or resources persist after tests.

**Solution:** Register fixture with teardown:
```q
.tst.registerFixtureWithOpts[`tempFile; "/tmp/test.txt";
    `scope`teardown!(
        `test;  / Cleanup after each test
        {[path] system "rm -f ",path}
    )
];
```

---

### Session fixture runs multiple times

**Symptom:** Expensive setup runs for every test.

**Cause:** Fixture scope is `test` (default) instead of `session`.

**Solution:**
```q
.tst.registerFixtureWithOpts[`dbConn; (::);
    `scope`setup`teardown!(
        `session;  / Only run once
        {hopen `:localhost:5000};
        {[h] hclose h}
    )
];
```

---

## 5. Async and Timing Issues

### "Eventually timed out"

**Symptom:**
```
'Eventually timed out after 5000ms
```

**Causes and Solutions:**

`eventually` and `await` are polling-only. Their blocking sleep does not yield
to q's event loop, so a timer or IPC callback in the same process cannot make
the condition true while the helper is waiting. If progress requires event-loop
dispatch, drive the integration from another process or structure the test so
the callback runs before polling. `waitEx[...,1b]` can directly invoke `.z.ts[]`
between polls, but it does not dispatch IPC.

1. **Condition never becomes true:**
```q
/ Debug by checking condition manually
-1 "Condition result: ", string myCondition[];
```

2. **Timeout too short:**
```q
/ Increase timeout
.tst.eventually[condition; 30000; 100];  / 30 seconds
```

3. **Condition throws instead of returning false:**
```q
/ Wrap in error handler
safeCond: {[c] @[c; ::; {0b}]};
.tst.eventually[safeCond condition; 5000; 100];
```

---

### Polling test passes locally but fails in CI

**Symptom:** Tests pass on developer machine but fail in CI.

**Causes:**
1. CI machines are slower
2. Resource contention
3. The test incorrectly expects timer or IPC progress during blocking polling

**Solutions:**
```q
/ Increase timeouts for CI
timeout: $[`CI in key .z.e; 30000; 5000];
.tst.eventually[condition; timeout; 100];

/ If timer-only progress is deliberate, invoke .z.ts between polls
.tst.waitEx[condition; timeout; 100; 1b];
```

---

### Promise in unexpected state

**Symptom:**
```
'Promise in unexpected state
```

**Cause:** Awaiting a promise that was neither resolved nor rejected.

**Solution:** Ensure async operations always call resolve or reject:
```q
.async.operation:{[id]
    @[{
        result: doWork[];
        .tst.resolve[id; result];
    }; ::; {[id;e]
        .tst.reject[id; e];
    }[id]];
};
```

---

## 6. Property-Based Testing

### "Over max failure rate"

**Symptom:**
```
Over max failure rate. Shrunk: [minimal case]
```

**Cause:** Too many generated inputs failed the property.

**Solutions:**

1. **Property is too strict:**
```q
/ Relax the property or add preconditions
holds["positive sqrt"; `vars!`float]{[x]
    if[x < 0; :()];  / Skip negative inputs
    (sqrt x) * (sqrt x) mustwithin (x-0.0001; x+0.0001);
};
```

2. **Increase allowed failure rate:**
```q
holds["occasionally fails"; `maxFailRate`vars!(0.05; `int)]{[x]
    / Allow 5% failure rate
};
```

---

### Shrinking produces unhelpful minimal case

**Symptom:** Shrunk case is not actually minimal or is confusing.

**Cause:** Current shrinking only does binary search on lists.

**Solution:** Manually investigate the failure:
```q
/ Test the shrunk case directly
testProperty[shrunkCase];

/ Or add debug output
holds["debug"; `vars!`int]{[x]
    -1 "Testing: ", string x;
    / ... property ...
};
```

---

### Fuzz test is slow

**Symptom:** Property tests take too long.

**Solutions:**
```q
/ Reduce number of runs
holds["fast test"; `runs`vars!(10; `int)]{[x] ...};

/ Use simpler generators
holds["simple"; `vars!(`a`b`c)]{[x] ...};  / Pick from 3 values
```

---

## 7. Snapshot Testing

### Snapshot mismatch on different machines

**Symptom:** Snapshots match locally but fail in CI.

**Causes:**
1. Line ending differences (Windows vs Unix)
2. Floating point representation
3. Timestamp or date differences
4. Dictionary/table key ordering

**Solutions:**
```q
/ Normalize data before snapshot
normalized: asc data;  / Sort for consistent order
normalized mustmatchs "snapshot";

/ For timestamps, use relative or mock
`now mock 2024.01.01D00:00:00;
```

---

### How to update snapshots

**Solution:**
```q
/ In test file or before running
.tst.setUpdateSnaps[1b];

/ Or delete the snapshot file and re-run
system "rm tests/snapshots/mytest.snap";
```

---

### Snapshot directory not created

**Symptom:**
```
WARNING: Failed to create directory ./tests/snapshots
```

**Solution:** Manually create the directory or check permissions:
```bash
mkdir -p tests/snapshots
chmod 755 tests/snapshots
```

---

## 8. CI/CD Integration

### Exit code reference

| Code | Constant | Meaning |
|------|----------|---------|
| 0 | `EXIT.PASS` | All tests passed |
| 1 | `EXIT.FAIL` | One or more tests failed or errored; also `-strict` with no executed tests, or `-strict` with a test that ran no assertions; also files were found but none declares a test |
| 3 | `EXIT.NO_TESTS` | No test files found (no `-strict`); with `-strict`, injects a FAIL and exits 1 |
| 4 | `EXIT.LOAD_ERROR` | A test file failed to load, or an explicitly-passed path was not found; under `-strict` also a test file that declares no tests |
| 127 | — | The launcher could not find q (`PATH`, or `QBIN` when set) |

| 129, 130, 131, 143 | — | The launcher was told to stop: hangup, Ctrl+C (INT), quit, SIGTERM |
| 137 | — | The launcher was killed outright (SIGKILL); q noticed and stopped |

Codes 2 (`CONFIG_ERROR`) and 5 (`PARTIAL`) were removed — no code path emits them.

An interrupted run prints `resQ: interrupted.` and writes nothing: no report,
no `-last-failed` state, no flake history. It has not seen all of its tests,
and the one that was running was killed, not finished. A CI job that was
cancelled therefore leaves no report behind; a report that is there is from a
run that finished. Under `-isolate` no further test file is started, and every
child process is stopped, also on machines without `setsid` and `pkill`.
That line is all it prints, however early the signal comes: while resQ is
still loading, the launcher stops q at once, and a test file or an assertion
cut short by the signal is not reported as broken or failed. q has a second
to stop by itself; when the launcher has to kill it, the launcher prints the
line.

Skipped and pending tests do **not** cause a non-zero exit on their own; only actual failures and errors do.

`resq discover` is a gate on test-source *references*, not test outcomes: **0**
when every discovered source-function name appears in live test source and **1**
when any are absent (the count is printed as `Untested: N`). This lets CI flag a
new function that has no corresponding test reference.

Discovery is a static name-presence scan after q comments and strings are
masked. Fully-qualified identifiers match as exact tokens, so `.app.runAll`
does not cover `.app.run`. A function name in live test code counts even if
that branch never executes. Use
`resq cover` when the question is whether code actually ran. Discovery always
writes `coverage_report.html` to `outDir`; it writes `missingTests/` stubs only
with `-scaffold`.

**Default exit behaviour**: resQ exits with the appropriate code by default. Use `-noquit` to suppress the `exit` call (process stays running; useful for interactive sessions). `-exit` is a synonym that explicitly enables exit-on-completion and overrides a `"exit": false` in `resq.json`. Failures exit 1 even without `-exit`.

---

### All tests skipped but CI is green under `-strict`

**Symptom:** Every test in the suite is skipped, but the run exits 0 when `-strict` is expected to catch this.

**Cause:** `-strict` counts only **executed** tests. A suite where every test was skipped has zero executed tests, which creates a `STRICT_MODE_FAILURE` error row and exits 1. If your CI is still green, check that `-strict` is actually being passed.

Without `-strict`, an all-skipped suite exits 0 — this is intentional.

---

### The run stops with `CONFIG ERROR`

**Symptom:** `resq` prints one or more `CONFIG ERROR` lines and exits 1 before any test runs.

**Cause:** `resq.json` could not be applied as written: it is not valid JSON, it is not a JSON object, it has a key resQ does not know (often a misspelling), or a value has the wrong type or range. resQ used to warn and carry on with the default for that key, so one typo could remove `strict` or a coverage gate from a pipeline that then stayed green.

**Solution:** Correct `resq.json` as the message says, or remove the file. A process that loads resQ as a library still only gets the warning.

---

### Exit code is always 0

**Symptom:** CI doesn't fail even when tests fail.

**Cause:** resQ is being started as `q resq.q ... -noquit` (or with `"exit": false` in `resq.json`), which suppresses the `exit` call so q falls through to the end of its input with exit 0. Through `bin/resq` and `bin/qspec` this no longer happens: the launcher returns the run's verdict whether or not resQ called `exit`.

**Solution:** Use the launcher, or remove `-noquit` (or set `"exit": true` in `resq.json`). The default behaviour already exits with the correct code — no extra flag is required:
```bash
resq test tests/
# Exits 0 on pass, 1 on failure, 3 if no tests found, 4 on load error.
```

If you explicitly want to force exit-on-completion regardless of the config file, pass `-exit`:
```bash
resq test tests/ -exit
```

**A test calling `exit`.** The `resq` and `qspec` launchers supervise test-run
completion. A stray `exit 0` inside a test file or loaded application now emits
an explicit premature-exit diagnostic and is forced to status 1. Use
`-isolate` as well when you want the remaining files to continue: a child that
exits without a report becomes a per-file failure, and an infinite loop is
killed at `-isolateTimeout N` (default 300s; needs the `timeout` binary).

Calling `q resq.q ...` directly can print the diagnostic through `.z.exit`, but
q cannot change an exit code once requested. Use the launcher whenever the
process status is your CI verdict. Exit-code precedence remains load error → 4,
any failure → 1, no files → 3.

---

### JUnit XML not generated

**Symptom:** No XML file in output directory.

**Solutions:**
```bash
# Ensure flags are set
resq test tests/ -junit -outDir reports/ -exit
```

resQ creates a missing output directory. If the file is still absent, check the
reported absolute output path and the parent directory's write permissions.

When more than one reporter is selected, look for
`test-results.junit.xml`, `test-results.xunit.xml`, and/or
`test-results.json`; resQ deliberately does not write an ambiguous
`test-results.xml` in multi-format mode. A reporter generation or file-write
error makes the run fail after the other selected reporters have been attempted.

### Machine report exists but the console summary is missing

This is not expected. Selecting `-junit`, `-xunit`, or `-json` writes that
artifact in addition to the final text summary. Other progress and diagnostics
may still appear unless `-quiet` is
set. See [Test reporting](REPORTING.md).

### A passing test is followed by a cleanup error

`afterAll`, registered cleanup callbacks, and fixture teardowns are part of the
test contract. If one throws, resQ records a structured `error` row and exits 1,
even when the test body passed. This is intentional: leaked resources and failed
teardown can corrupt later tests. resQ continues attempting the remaining
cleanup work so all teardown failures are visible in one run.

### Coverage does not fail the build

Generating LCOV alone does not choose a policy. Add `-cov-min N`, or set
`"coverageMin": N` in `resq.json`:

```bash
resq cover tests/ -strict -cov-min 80 -json -outDir reports/
```

The threshold is an integer percentage from 0 through 100. The run also fails
when coverage measures no executable code or cannot write its reports. Coverage
cannot be combined with `-isolate`; run it as a separate CI command. The legacy
gate uses function coverage even with `-cov-statements`; measured lines are
reported as a diagnostic until completeness-aware line thresholds are available.

---

### Tests timeout in CI

**Symptom:** Tests complete locally but timeout in CI.

**Solutions:**
1. Increase CI timeout
2. Use `-ff` (fail-fast) to stop at the first failure. It prints
   `!!! HALTING FAILURE !!!`, starts no further test, runs cleanup, and writes
   the reports for what ran; the run exits 1.
3. Use `-isolate -isolateWorkers N` for bounded local process concurrency, or
   run subsets in parallel CI jobs. Each worker consumes memory and a q
   runtime/licence allocation.
4. Profile slow tests and optimize

---

### Tests pass locally but fail in CI (general)

**Checklist:**
1. **q version:** Ensure CI uses same q version
2. **Timezone:** Tests with dates/times may be affected
3. **File paths:** Use relative paths, not absolute
4. **Environment variables:** Check all required vars are set
5. **Randomness:** Seed random generators for reproducibility
6. **Resource limits:** CI may have memory/CPU constraints

---

## 9. Performance Issues

### Tests are slow

**Diagnosis:**
```bash
# Run with timing
resq test tests/ -perf
```

**Solutions:**
1. **Use session-scoped fixtures** for expensive setup
2. **Mock slow dependencies** (databases, APIs)
3. **Reduce fuzz test iterations** in CI
4. **Split test directories across CI jobs** for parallelism — see `docs/PARALLEL.md`.

---

### Memory usage is high

**Causes:**
1. Large fixtures not being cleaned up
2. Spy logs accumulating
3. Coverage tracking on large codebase

**Solutions:**
```q
/ Clear spy logs periodically
.tst.clearSpyLogs[];

/ Use test-scoped fixtures instead of session
/ Disable coverage for memory-constrained environments
```

---

## 10. q Language Limitations

### `'limit` when loading a large test file

A `desc` block compiles to a single q lambda, and q caps how much one lambda can
hold. Around **110–120 `should` blocks in one `desc`** the file stops loading:

```
CRITICAL LOAD ERROR in tests/test_big.q near line 1: limit -- a desc block is a
single q lambda and this one exceeds q's per-lambda capacity (roughly 110-120
should blocks). Split it into several desc blocks, or group with alt{}.
```

The line number points at the `desc` opening, not at anything wrong. This is q's
limit and cannot be raised. Two fixes, both verified:

```q
/ 1. split into separate desc blocks
.tst.desc["Orders — validation"]{ ... };
.tst.desc["Orders — pricing"]{ ... };

/ 2. or group inside one desc with alt{} — each alt body is its own lambda,
/    so the tests inside it do not count against the enclosing desc
.tst.desc["Orders"]{
  alt{ should["..."]{ ... }; / ...50 more });
  alt{ should["..."]{ ... }; / ...50 more });
};
```

(150 `should` blocks across three `alt` blocks in one `desc` loads fine; the
same 150 directly in the `desc` does not.)


### A name collides with a DSL name

resQ does not reserve DSL spellings in `.q`. Words such as `it`, `skip`,
`pending`, `retry`, `before`, `after` and `fixture` are the framework's only
where they are applied: `should["..."]{...}`, `before{...}`, `` fixture `name ``,
`tempFile ".csv"`, `fixture each names`. Anywhere else they are ordinary q
names, so a table column or an application variable with one of these names
works as it does in q:

```q
(exec max retry from orders) musteq 5;
(select from orders where pending, not skip) musteq expected;
retry mustne 0;            / reads the application's retry
```

Two limits follow from reading source text. An application *function* with
one of these names cannot be called from a test body in applied form
(`after[x]` is the hook); call it as `` (`. `after)[x] ``. And a variable with
one of these names that is indexed in applied form (`pending[0]`) must be
declared in the test file, as below. Assertions (`must`, `musteq`, ...) and
`mock` are the framework's everywhere, as they are in qspec.

A bare assignment or explicit lambda parameter in a test file shadows the
matching DSL alias:

```q
should["indexes a local named it"]{
  it: 1 2 3;
  it[1] musteq 2;
};
```

Shadowing follows q's lexical lambda scopes. A declaration hides the matching
DSL alias only in its owning lambda and lambdas nested beneath it; constructors
in a parent or sibling scope remain available. This means an enclosing
`should[...]` can safely contain a test body with a local named `should`, even
when both appear on the same source line.

For deliberately ambiguous or dynamically constructed source, call the helper
explicitly (for example `.tst.should[...]` or `.tst.dsl.musteq[...]`). If q still
reports a bare DSL-name lookup, the loader adds a hint naming the colliding
local and the explicit `.tst` spelling. The deprecated `qNamespaceExports`
setting does not change this behavior and never authorizes writes to `.q`.

If valid test source still triggers an expectation-annotation rewrite error,
use `-no-line-annotations` (or `"expectationLineAnnotations": false`) as a
temporary kill switch. The suite will run, but reporter line fields and the
incomplete-constructor audit are unavailable; keep a minimal reproducer when
filing the loader issue.

---

### Multi-line strings in code blocks

**Problem:** q doesn't support multi-line strings in lambdas loaded via `value`.

**Workaround:**
```q
/ Instead of multi-line:
should["test"]{
    sql: "SELECT *
          FROM users";  / This can fail
};

/ Use concatenation:
should["test"]{
    sql: "SELECT * FROM users";
    / Or
    sql: "SELECT * ","FROM users";
};
```

---

### Nested function definitions

**Problem:** Deeply nested function definitions can fail during parsing.

**Workaround:** Define helper functions at module level:
```q
/ Instead of:
should["test"]{
    helper: {[x] {[y] x+y}[x]};  / Nested
};

/ Define at top level:
myHelper: {[x;y] x+y};
should["test"]{
    helper: myHelper[;someValue];
};
```

---

### Cannot mock operators

**Problem:** Cannot mock `+`, `-`, etc.

**Workaround:** Wrap operations in functions:
```q
.math.add: {x+y};
`.math.add mock {[x;y] 0};  / Now mockable
```

---

## 11. Color Output

resQ colorizes console output when stdout is a TTY. On Linux it inspects
`/proc/self/fd/1` for `/dev/pts/*` or `/dev/tty*`; on non-Linux hosts it
defaults to color-on. CI pipelines that pipe output will not receive color
sequences.

**To disable color:**
```bash
NO_COLOR=1 resq test tests/   # env var (https://no-color.org)
```

Or in a test helper loaded before the run:
```q
.tst.diffColors: 0b;
```

---

## Quick Reference: Common Error Messages

| Error | Likely Cause | Quick Fix |
|-------|--------------|-----------|
| `'type` | Type mismatch in comparison | Check types with `type` |
| `'rank` | Wrong number of arguments | Check function arity |
| `'length` | List length mismatch | Check `count` of operands |
| `'nyi` | Feature not yet implemented | Use alternative approach. Watch mode and coverage no longer raise `'nyi` — they are functional. |
| `'` (empty) | Assignment to undefined variable | Define before use |
| `'domain` | Invalid input to function | Validate inputs |
| `'limit` | Exceeded q limits | Reduce data size |
| `Cannot mock` | Mocking system namespace | Use wrapper function |
| `Fixture not found` | Wrong path or name | Check location |
| `Eventually timed out` | Condition never true | Increase timeout or fix condition |

---

## Getting Help

1. **Check the API Reference:** `docs/API_REFERENCE.md`
2. **Review examples:** `examples/quickstart/`
3. **Read the docs:** `docs/` directory (see `docs/README.md` for a guide)
4. **File an issue:** [GitHub Issues](https://github.com/Piohrun/resq/issues)

---

## Debug Mode

Enable debug output for more information:

```q
.resq.DEBUG: 1b;
/ Then run your tests
```

Or from command line:
```bash
resq test tests/ -debug
```

---

*Generated for resQ v2.6.0*
