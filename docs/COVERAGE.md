# Runtime Code Coverage

resQ provides function coverage plus opt-in measured statement/line and
conditional-edge coverage via `resq cover`. It instruments source functions at
load time and records function entries, statement probes, and branch outcomes.

**Line coverage requires `-cov-statements`.** Without it resQ reports function
coverage only and emits no line records at all — see below for why.

**Branch coverage requires `-cov-branches`.** It measures the true/false edges
of `if[...]`, `while[...]`, and every condition in lazy `$[...]` expressions.

## Usage

```bash
resq cover tests/ --source src/
```

Test paths remain positional. Declare the production source inventory separately
with `--source` (or `-source`); pass multiple files/directories as a comma-separated
value. resQ recursively inventories every `.q` file below those roots before it
runs tests. Statically discoverable functions in modules that are never loaded
are seeded at zero and therefore remain in the denominator and every coverage
artifact.

Configuration-file equivalent:

```json
{"coverageSources": ["src", "shared"]}
```

An explicit source declaration that resolves to no `.q` files is an error. This
fail-closed behavior prevents a misspelled path from producing a green 0/0 run.

### Include and exclude filters

Coverage filters match each normalized absolute source path using q `like`
patterns. Pass comma-separated patterns:

```bash
resq cover tests/ \
  -cov-include "/work/project/src/*" \
  -cov-exclude "/work/project/src/generated/*"
```

An include list admits only matching files; excludes are then removed. Quote
patterns so the shell does not expand them. q `like` does not support arbitrary
regular expressions and can signal `nyi` for patterns with several `*`
wildcards, so prefer an absolute path prefix followed by one `*`.

Without an explicit include, resQ excludes its own `<RESQ_HOME>/lib/*` modules
while allowing application sources elsewhere (including the bundled examples).
An explicit include overrides that framework exclusion, which is primarily
useful when testing resQ itself.

---

## How It Works

### Instrumentation

Before loading tests, `--source` builds the static function inventory. When a
test file then loads a source file via `\l path` or `system "l ", path`, the
coverage-aware loader wraps eligible named functions after the file loads.
Calling a wrapped function records an entry hit.

A test file that loads its code through a loader of its own — a function
that calls `system "l ..."`, as most team codebases have — needs nothing
either. Once the test files have loaded, every `--source` file whose functions
are in memory, as the file defines them (same name, same text), and that was
not instrumented on the way in, is instrumented then. Code loaded only later,
inside a `beforeAll` or a test, is instrumented when it comes in through `\l`,
`system "l ..."` or `.utl.require`, and not otherwise. A function a test
defines itself under a source function's name (a stub) does not count as the
source being loaded. Code evaluated from strings with `value` is not
instrumented.

Explicit named projections and compositions can receive function-entry
coverage. Iterator-derived functions such as `+/` are outside the static
inventory. A projection or composition has entries to count and no statements
of its own: its `statementEligible` is false and it is left out of
`statementFunctionsEligible`, so a file that defines one can still reach
complete statement instrumentation. The same holds for a function with an
empty body, such as a no-op callback (`{[x]}`): its entries are counted and
there is no statement to hold it to.

A definition is found and probed however it is laid out: with a parameter
list that closes on a later line than it opens, with the lambda opening on
the line below its name, and with statements that start with a string.
A bare name at the start of a line, directly followed by `::`, defines a
view (`total::sum prices`): the view is not listed as a function, and nor is
anything its expression would define. Every other `::` is an assignment to a
global, and its function is listed: `.app.f::{...}`, `f ::{...}`, and
`a:1; f::{...}`. `f:{...}` inside a table or dictionary literal names a
column and is not listed, also when the literal runs over several lines.

A function bound to two names at once (`f:g:{...}`) is one function, listed
under the inner name; a call through either name counts for it. The names
can be in different namespaces (`outer:.other.inner:{...}`), and the lambda
can open on the line below.

A source file is one file by whatever path it is loaded. A test that loads
`srclink/calc.q` through a linked directory, or a link to the file, adds to
the counts of `src/calc.q`: the file is listed under the path of the file it
is. A file that a link brings in from outside the project (`src` is a link
to a shared directory) keeps the path the project has for it. `-cov-exclude`
and `-cov-include` are asked of the path a file was loaded by and of the
file it is, so a link is not a way round an exclusion.

### Coverage lifecycle and watch mode

Each coverage run owns the wrappers it installs. At finalization resQ disables
probes, restores owned originals in reverse installation order, and clears the
session's hit/probe state. Each successful installation belongs to its source
file, including when two files define the same function name: `init` in
`feed.q` and in `rdb.q` are measured apart when each file is loaded by its own
test file, because a name written without a namespace belongs to the test
file's namespace. Two source files that define one global, such as both
loaded by one test file, end the run with a coverage error that names it.
`initCoverage` performs the same idempotent stop first,
so embedded callers may safely repeat init/run/stop cycles.

A function that carries no probe counts as not covered whatever the tests
call, and its 0 hits look like those of a function no test reached. A run
therefore names the functions of the files it loaded that it could not
measure, with the reason for each:

```text
WARNING: coverage could not measure 2 functions of the source files this run loaded.
  src/app.q:3 .app.registry has no entry probe and counts as not covered: the name holds a value that is not a function
  src/app.q:5 .app.long has no statement probes; its lines are not counted: the body with probes does not compile: it would hold more constants than q allows in one function ('limit)
```

The same list is a `coverage` warning in the report's `diagnostics`. It is a
warning: the gates decide whether the run fails. A file that is declared with
`--source` and never loaded is not listed; `coverage.json` reports its
functions as `source_not_loaded`.

A source file that loads another one itself (`\l src/util.q` at the top of a
module) rebinds the functions of a file that may already carry wrappers. resQ
instruments such a file again, so calls made after the reload are counted.

Instrumentation checks each definition against the source before replacing it.
The check reads the file's text the way q loaded it: q changes a tab that
opens a line to a space and drops the blanks that end one, so a function
indented with tabs, or with blanks at the end of a line, is the same function.
An application override or a registry entry containing a function and metadata
keeps its runtime value. Only the lambda body is compiled for statement and
branch coverage, so a registration expression following its closing brace
runs once during the original load. A callback captured during the run remains
callable after teardown, including when the application later rebinds its name.
Calling that callback during a later run adds no hits to the later session.

A function that hands out or inspects its own frame through `.z.s`
(`value .z.s`, `callback: .z.s`) keeps its original definition: the compiler
cannot reproduce the original file and line for such a frame. Its entries are
counted through a wrapper that calls the original object. It carries no
statement or branch probes and, like a projection, is left out of the
statement-instrumentation counts. Recursion is not such a use, whether direct
(`.z.s[x-1]`, `.z.s x`, ``.z.s `sym``, `.z.s -1`), applied (`.z.s . args`,
`.z.s @ x`), through an iterator (`.z.s each x`, `.z.s'[x;y]`) or on the
result of a keyword (`.z.s neg x`); those functions are measured in full.

A test file may stub a function of the source it loaded (`.app.send:{[x]
`stubbed}` after `\l src/app.q`), and an application may bind its handlers
when it starts. When a wrapped function, or a namespace above it, is given
another value while it is measured, resQ leaves that value where it is: it is
the program's. Calls to it are not calls to the source function and are not
counted, and the run lists the function with the others it could not measure:

```text
  src/app.q:2 .app.send was replaced while it was measured; calls to the replacement are not counted: a test or the application assigned the name after the file was loaded
```

This is a warning, and the gates decide whether the run fails; without
coverage the same run passes. A function a test assigns inside a suite is put
back by the suite's own cleanup and is measured again afterwards; prefer
`mock`, which restores after the test. A value left in place is never wrapped
as if it were the source's function: a later coverage session in the same
process, such as the next cycle of `resq watch`, lists it as not measured
until loading the source defines the function again.

When restoring an owned wrapper fails because the name cannot be assigned,
its original remains available for retry. Embedded runs
retry with native q assignment before restoring host state. If that write also
fails, `.resq.run` reports pending restoration on the next call. After fixing
the cause, load `lib/coverage.q` with `.resq.require` if it was loaded only
inside the embedded run, then call `.tst.stopCoverage[]`.

A live upgrade from the earlier registry preserves the originals needed for
restoration. For the portion of a coverage session that ran before the upgrade,
positive hit counts identify the source file. Start a fresh session to measure
uncalled functions with complete per-file instrumentation history.

`resq watch` starts a fresh coverage session immediately before every changed-
file rerun and tears it down in the run finalizer. The idle watcher therefore
holds no instrumentation wrappers, and hit counts do not leak between cycles.

### Statement-level coverage (`-cov-statements`, opt-in)

By default there are no line records at all (see below). Pass `-cov-statements`
— or set `"covStatements": true` — for **measured** per-statement coverage:

```bash
resq cover tests/ -cov-statements
```

```q
.calc.classify:{[x]          / classify[5] only
    if[x < 0;                DA:2,1
        :`negative           DA:3,0   <- branch not taken
    ];
    if[x = 0;                DA:5,1
        :`zero               DA:6,0   <- branch not taken
    ];
    `positive                DA:8,1
 };                          LF:5  LH:3  -> 60%
```

Probes go on every top-level statement, eligible statements inside anonymous
lambdas, and statements inside `if[…]`, `do[…]` and `while[…]`, which evaluate
each argument in turn. `$[…]` is deliberately left alone: it is a conditional
*expression* whose branches are values, and a probe among them would change what
it returns. LCOV still rolls sites up by source line; detailed JSON and HTML
retain stable per-site identities, anonymous-lambda ownership, and hit counts.

**Why this is opt-in.** It works by rewriting your function bodies at load time
and re-evaluating them in their original namespace. Each function is attempted
independently and verified afterwards — the rewritten definition must parse, and
must keep the same parameters, locals and referenced globals, or the original is
restored and that function reports at function level only (no line records).

Behaviour preservation is checked by execution, not by argument:
`tests/test_coverage_differential.q` generates q functions from a grammar of the
constructs that make instrumentation hard — guards with early return, loops,
conditional expressions, nested lambdas, strings holding semicolons, comments,
multi-line brackets — then calls each one before and after instrumenting it and
runs the same seeded random stream, and requires identical return values,
errors, side effects, and post-call random state. Each generated function goes
through the full file pipeline: statement/branch rewrite, function wrapper, hit
accounting, and canonical-model projection must all succeed. It
runs a fixed corpus plus 75 seeded random functions on every suite run, and was
swept clean to seed 400. Reintroducing the line-start insertion defect makes it fail, so it
demonstrably catches the class of bug it exists for.

Even with that, it remains a transformation of the code under test. **resQ cannot instrument itself**: with
its own `lib/` instrumented the framework stops running tests, because the code
being rewritten is the code doing the rewriting. Turn statement coverage on
deliberately, and confirm your suite still passes with it on before trusting the
numbers.

### Conditional-edge coverage (`-cov-branches`, opt-in)

Branch mode wraps only each condition, then returns the condition value
unchanged to q's original control form:

```q
.calc.grade:{[s]
    if[s<0; :`invalid];
    $[s>90; `A;
      s>80; `B;
      s>70; `C;
      `F]
 };
```

This inventories four sites (one `if`, three `$` conditions) and eight edges.
Calling `grade 95` hits the false edge of the `if` and the true edge of the
first `$` condition; later `$` conditions remain unevaluated, proving their
values stayed lazy. `while` records a true edge for iterations and its final
false edge on termination. Each site has a stable `branch_<hash>` identity,
source line/column, condition index, and two stable `edge_<hash>` identities.

The runtime uses q's own conditional truthiness (including numeric atoms) to
classify an edge, then passes the original value through. A value that q cannot
use as a control condition credits neither edge and still reaches the original
control form, which raises its original error. The differential corpus pins
return/error behavior, namespace bindings, side effects, and RNG state.

Use it independently or with statement coverage:

```bash
resq cover tests/ --source src/ -cov-statements -cov-branches
```

LCOV receives standard `BRDA`, `BRF`, and `BRH` records. The metric is
conditional-edge coverage—not path coverage, MC/DC, or proof that every value
expression was evaluated. `do[...]` is not a boolean branch and is not counted.
`BRDA` uses `-` only when the condition block was never evaluated. Once either
edge executes, the untaken edge is emitted as numeric `0`, as required by LCOV
consumers. `SF` records use invocation-relative paths for files beneath the
project root; genuinely external sources remain absolute.
Conditions inside eligible anonymous lambdas are instrumented in the same
atomic rewrite. They retain the enclosing named function plus a stable
`lambdaId`, depth, and source location. LCOV emits their `BRDA` records under
the source file and line but deliberately emits no invented `FN`/`FNDA` name.

### Nested lambdas and atomic rollback

resQ inventories each anonymous lambda under its enclosing named function.
Stable `statement_<hash>`, `branch_<hash>`, `edge_<hash>`, and `lambda_<hash>`
identities are checkout-relative and appear in detailed JSON, HTML, and state.
The named function remains the only LCOV function identity.

The entire named definition—including every nested probe—is evaluated and
accepted as one unit. Binding-shape verification recursively compares
parameters, locals, and globals for the outer and compiled nested lambdas after
normalizing only resQ's probe helpers. If any level fails to parse or changes
bindings, resQ restores the original named function and excludes every site in
that definition from the measured denominator. No partially rewritten nested
lambda can remain installed.

### Line records are emitted only where lines were measured

Default mode instruments **whole functions**. It knows "this function ran" and
nothing finer, so it emits `FN`/`FNDA`/`FNF`/`FNH` and **no `DA`/`LF`/`LH`
records**:

```
SF:/proj/src/calc.q
FN:1,.calc.classify
FNDA:1,.calc.classify   <- called; which branches ran is unknown
FN:15,.calc.unused
FNDA:0,.calc.unused     <- never called
FNF:2
FNH:1
end_of_record
```

resQ used to derive line records here by giving every line of a called function
that function's hit count. That was actively misleading: a 13-line function with
three branches, of which a test exercised one, emitted `LF:13 LH:13` — **100%
line coverage** in Codecov, Coveralls, SonarQube and `genhtml`, and a *passing*
`-cov-min 90`. An absent record reads as "not measured"; a fabricated one reads
as "measured and fine". Only the second can hide a gap.

With `-cov-statements`, line records come from executed statement probes and are
real measurements:

```
DA:2,1
DA:4,0     <- branch not taken
LF:9
LH:5
```

### Granularity

| Mode | Measures | LCOV records | Available gates |
|------|----------|--------------|-----------------|
| default | function entered at least once | `FN`/`FNDA`/`FNF`/`FNH` | `-cov-min`, `-cov-functions-min` |
| `-cov-statements` | each safely instrumented statement probe | the above plus `DA`/`LF`/`LH` | the above plus `-cov-lines-min`, `-cov-completeness-min` |
| `-cov-branches` | true/false edges for eligible `if`, `while`, and `$` conditions | function records plus `BRDA`/`BRF`/`BRH` | function gates plus `-cov-branches-min`, `-cov-branch-completeness-min` |
| both | statements and conditional edges in one verified rewrite | all records above | all independent gates above |

A function-level 100% means every function was entered, **not** that every branch
inside them ran. The console says so explicitly when reporting on that basis.

### What `-cov-statements` can still miss

A function whose statements cannot be rewritten safely keeps its `FN`/`FNDA`
records and contributes **no** `DA` lines — it drops out of the line
denominator rather than being counted as covered. Rewrites are rejected when
the body cannot be re-evaluated, or when re-evaluating it would change the
function's parameters, locals, or the globals it binds. So a line percentage is
always a statement about the code that was actually instrumented; compare `LF`
against the file's real statement count if you need to know how much that is.
The function percentage, reported alongside, covers every discovered function
either way.

resQ reports statement instrumentation completeness as
`instrumented functions / eligible functions`. Each function that lacks probes
has one canonical fallback reason:

- `statement_mode_disabled`: statement instrumentation was not requested;
- `source_not_loaded`: present in `--source`, but never loaded during the run;
- `function_wrapper_unavailable`: loaded, but no safe callable wrapper exists;
- `rewrite_rejected`: function coverage works, but the statement rewrite was
  rejected by parsing or shape-preservation checks.

These counts appear in JSON as `coverage.fallbackCounts`; completeness appears
as `statementFunctionsInstrumented`, `statementFunctionsEligible`, and
`statementInstrumentationPercent`.

Each statement site and branch site in `coverage.json` has a `fallbackReason`
of its own. Besides `none`, `source_not_loaded` and `rewrite_rejected` it can be:

- `statement_mode_disabled` (statement sites) or `branch_mode_disabled` (branch
  sites): the run did not ask for that kind of probe. A function-only run lists
  every site this way;
- `invalid_parameters` (statement sites): the lambda the statement is in has a
  parameter list resQ does not rewrite;
- `unowned_condition`, `empty_condition`, `lambda_rewrite_rejected` (branch
  sites): the condition is outside any rewritable lambda, has no text, or sits
  in a lambda resQ does not rewrite.

A gate in the report's `coverage.gates` is `measurable` only when its mode was
on and its denominator is positive. A function-only run still counts the
statements and branches the source offers, so `completeness`, `branches` and
`branchCompleteness` keep a positive `found` and are not measurable.

Source masking is a safety boundary for statement, branch, and anonymous-lambda
inventory. If it throws or returns malformed lines, resQ does not attempt an
unsafe raw-source rewrite. It still writes the aggregate artifacts, records the
exact file/function/phase under `summary.sourceParseDiagnostics`, sets
`summary.sourceParseComplete` to `false`, and fails the coverage decision closed.

Branch completeness is site-based. `branchSitesEligible`,
`branchSitesInstrumented`, `branchInstrumentationPercent`, and
`branchInstrumentationComplete` reveal the denominator directly. Eligible
sites in unloaded manifest files remain at zero hits with
`source_not_loaded`; a loaded function whose whole rewrite is rejected uses
`rewrite_rejected`. Ineligible nested sites remain visible but do not inflate
`BRF`. A branch gate refuses an empty or partial eligible-site denominator.

---

## Output

Reports are written to `outDir` (default: `.`):

| File | Contents |
|------|----------|
| `coverage.lcov` | Standard LCOV function records, `DA`/`LF`/`LH` under statement mode, and `BRDA`/`BRF`/`BRH` under branch mode. |
| `coverage.json` | [Schema v2](schema/resq-coverage-v2.schema.json) detailed canonical model: totals, eligibility/completeness, fallbacks, files, functions, line roll-ups, stable statement sites, anonymous owners, branch sites, edges, hits, and optional bounded contexts. |
| `coverage.html` | Annotated source/function tables plus branch-site locations, edge hits, completeness, fallbacks, and optional context detail. |
| `coverage_state.txt` | Grep-friendly v5 `F` function, `S` statement-site, `B` branch-site, `E` edge, `C` context, and `M` attributed-metric records, including zero-hit and anonymous-owner state. |

LCOV, detailed JSON, HTML, and state are rendered from the same in-memory
coverage snapshot. The self-suite parses their outputs and requires function,
statement, and branch totals to agree. `test-results.json` embeds the same
aggregate summary and independent gate decisions; `coverage.json` carries the
detailed model.

`tools/validate_coverage.py coverage.json --report test-results.json` performs
dependency-free semantic validation beyond the structural schema: every
percentage is recomputed, aggregate rows are reconciled with their children,
covered flags must agree with hits, and context metrics must join to known
functions, sites, and edges. CI additionally runs an isolated correctness lane
and uses `tools/reconcile_coverage.py` to require the same manifest, execution
inventory, verdicts, and assertion counts from the non-isolated coverage lane.
Only run identity/timing, isolation metadata, coverage configuration, and
coverage artifacts are permitted to differ.

### Per-test and per-attempt attribution (opt-in)

`-cov-contexts` records the function, statement, and branch hits produced while
each test attempt is active and groups retries under the stable execution ID:
`caseId` for a declarative row, otherwise `testId`.
`-cov-attempt-contexts` implies it and instead records one stable context per
attempt. LCOV and every aggregate counter/gate are unchanged: aggregate probes
are updated first and context accounting is a separate trapped data plane.

```bash
resq cover tests/ --source src/ -cov-statements -cov-branches \
  -cov-contexts -cov-context-max 10000 \
  -cov-context-entry-max 250000
```

The active interval includes the expectation's `before`, body, fixture
teardown, and `after`. Source loading, `beforeAll`/`afterAll`, retry cleanup,
registered/final teardown, and work that runs after the attempt boundary (for
example a timer callback) are stored under the reserved `unattributed` context.
Contexts beyond `-cov-context-max` are folded into `overflow`. After
`-cov-context-entry-max` unique context/metric pairs, existing pairs continue
counting but new pairs are dropped. `contextMeasurement.summary` exposes
`overflowActivations`, `droppedMetricHits`, and `truncated`; loss is never
silent. Configuration keys are `covContexts`, `covAttemptContexts`,
`coverageContextMax`, and `coverageContextEntryMax`.

Metric identities are computed once per function/site/edge and the runtime
keeps a bounded `(context, metric)` lookup for repeated hits. Both lookup layers
share the configured entry bound and are cleared on coverage stop/re-init. The
checked `tools/verify_coverage_performance.py` contract retains seven pre-fix
samples and enforces self-normalized warm-hit and report-assembly ceilings; the
nightly soak repeats full statement/branch/context coverage initialization and
bounds post-warmup memory, symbol, namespace, and handle growth.

`.tst.mergeCoverageContexts` merges coverage JSON `contextMeasurement`
documents by stable context and metric identity. It validates detail modes and
metadata, sums duplicate hits, applies the lowest declared bounds after stable
sorting, and is commutative. `bin/resq-merge` applies the same identity contract
while summing aggregate function/statement/branch records from a complete shard
topology and writes merged `coverage.json` plus LCOV. Coverage itself remains a
separate non-isolated command because in-process instrumentation cannot observe
isolated children.

### Generating HTML locally

```bash
genhtml coverage.lcov -o report/
open report/index.html
```

---

## CI/CD Integration

The `coverage.lcov` file is industry-standard and works with:

- **GenHTML**: `genhtml coverage.lcov -o report/`
- **Codecov / Coveralls**: Upload directly.
- **SonarQube**: Import as generic test coverage.

Gate a build with an integer percentage from 0 through 100:

```bash
resq cover tests/ -strict -cov-min 80 -json -outDir artifacts/coverage
```

For a trustworthy project-wide gate, add the source inventory:

```bash
resq cover tests/ --source src/ -strict -cov-min 80 -json -outDir artifacts/coverage
```

`-cov-min` compares the complete function percentage, including when
`-cov-statements` produces line records. Statement instrumentation can reject
unsafe rewrites, so its denominator may cover only part of the function
inventory; using that partial denominator for a legacy gate could produce a
false green. The console reports measured lines as a diagnostic and names the
function basis used by the gate. The run exits 1 when it misses the threshold, measures no
executable code, or cannot generate its reports. The JSON report includes the
exact counts, percentage, threshold, basis, and pass/fail decision under its
`coverage` object. Configuration-file equivalents: `"coverageMin": 80` and
`"coverageSources": ["src"]`.

### Independent coverage gates

For new CI, prefer the explicit thresholds:

```bash
resq cover tests/ --source src/ -cov-statements \
  -cov-branches \
  -cov-functions-min 80 \
  -cov-lines-min 75 \
  -cov-completeness-min 95 \
  -cov-branches-min 70 \
  -cov-branch-completeness-min 100
```

- `-cov-functions-min N` gates the complete static function inventory.
- `-cov-lines-min N` gates only statements carrying real probes.
- `-cov-completeness-min N` gates the percentage of inventoried functions that
  were safely statement-instrumented.
- `-cov-branches-min N` gates eligible true/false edges.
- `-cov-branch-completeness-min N` gates safely instrumented eligible sites.

A line gate fails closed when statement instrumentation is incomplete, even if
the measured subset exceeds its threshold. The checked quickstart contract
currently measures 48 of 59 source lines and 51 of 72 statement sites, with all
20 eligible functions instrumented; its line basis is therefore complete. To
knowingly gate an incomplete measured subset, add `-cov-allow-partial` (configuration:
`"allowPartialLineCoverage": true`). JSON exposes each decision under
`coverage.gates.functions`, `.lines`, and `.completeness`, plus the overall
`coverage.passed` verdict. Branch decisions are `.branches` and
`.branchCompleteness`. Branch percentage gates always fail closed on partial
site instrumentation; there is deliberately no branch equivalent of
`-cov-allow-partial`.

---

## Limitations

- **Line data is diagnostic** — default mode emits no `DA`/`LF`/`LH` records.
  `-cov-statements` adds measured records for safely rewritten functions, but
  the legacy `-cov-min` gate stays function-based. `-cov-lines-min` is available
  for CI and refuses partial instrumentation unless explicitly acknowledged.
- **`\l` / `system "l "` only** — the loader intercepts these two forms. Custom loaders are not auto-detected unless loader hijacking is explicitly enabled (experimental, see below).
- **Projections and compositions** contribute function entries when their source
  explicitly assigns a projection with an omitted argument (such as
  `addTax:base[2;]`) or composes known callables (such as
  `invertSum:('[neg;+])`). Include the module that defines a named base in
  `--source` so a projection can be identified even when both files are
  unloaded. Calling the exported name records its own entry. resQ checks the
  live closure against the source without running bound argument expressions:
  a literal argument must match, and an argument the source computes
  (`add[1 + 1;]`) is not compared.
  Calls to a factory that returns a function, ambiguous data indexing, and
  compiled operators such as `+/` fall outside this source inventory.
  Derived callables have function-entry coverage only.
- **Functions with very many constants** keep their entry probe and get no
  statement or branch probes. q allows 239 constants and 110 globals in one
  function. A probe normally adds two constants of its own; a function too
  long for that gets compact probes, which share a handful, so its length
  does not matter. One that holds more than about 220 constants of its own
  has no room for either kind. The run names each such function.
- **A function that compares `.z.s` with its own name** gets a different
  answer under coverage: the name holds the wrapper, `.z.s` the function.
- **Multi-threaded `peach` (`-s N`)** — kdb+ forbids updating globals from secondary threads (`'noupdate`). When `system "s"` is positive, resQ automatically switches its coverage probes to thread-safe mode so `peach` workloads run without crashing, while skipping probe counter updates on secondary threads. Main-thread hits remain accurate; run `resq cover` without `-s` (single-threaded) for complete hit accounting across `peach` bodies.
- **Branch coverage is conditional-edge coverage** — no path or MC/DC records.
  Eligible anonymous-lambda conditions are included under their enclosing
  function; dynamically constructed source and compiled operators remain out of
  scope.

---

## Loader Hijacking (Experimental)

For codebases that load source via a custom loader function rather than `\l`, set `.tst.loaderHijackEnabled: 1b` to allow hijacking:

```q
.tst.loaderHijackEnabled: 1b;
.tst.loader.autoHijack["/opt/kdb/core"];
```

This is **off by default** and **experimental**. `resq discover` does not require it. Only enable it if your codebase is confirmed to use a custom loader and the default `\l`-interception misses significant coverage.
