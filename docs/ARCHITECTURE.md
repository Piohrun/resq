# resQ Namespace Architecture
<!-- Internal/contributor reference document. Users can skip this; see API_REFERENCE.md instead. -->

## Core Namespaces

### `.tst` - Test Framework
Primary namespace for all testing functionality.

| Function | Purpose |
|----------|---------|
| `.tst.desc` / `.tst.should` | BDD DSL for test specs |
| `.tst.asserts` | Assertion registry (musteq, must, etc.) |
| `.tst.mock` / `.tst.spy` | Mocking and spying |
| `.tst.fixtures` | Fixture registry |
| `.tst.skip` / `.tst.pending` | Skip/pending test support (may be mixed freely with `should`) |
| `.tst.beforeAll` / `.tst.afterAll` | Suite-level setup/teardown hooks (run once per desc block) |
| `.tst.stackTrace` | Debug trace capture |
| `.tst.normalizeResultStatus` | Maps internal execution states to public statuses |

### `.resq` - Runner State
Runtime state and configuration.

| Key | Purpose |
|-----|---------|
| `.resq.state.results` | Test results table |
| `.resq.config` | Configuration settings |
| `.resq.VERSION` | Library version |
| `.resq.EXIT.*` | Exit code constants |

**Exit Codes** (see the authoritative table in TROUBLESHOOTING.md § CI/CD Integration):
- `0` - PASS: All tests passed
- `1` - FAIL: One or more tests failed or errored
- `3` - NO_TESTS: No test files found and no results (without `-strict`)
- `4` - LOAD_ERROR: File load/syntax error, or explicitly-passed path not found

Codes 2 (CONFIG_ERROR) and 5 (PARTIAL) were removed — no code path emits them.

**Public result statuses**:
- `pass` - expectation completed successfully
- `fail` - assertion, fuzz, or explicit test failure
- `error` - load, hook, timeout, reporter, or unexpected execution error
- `skip` - skipped expectation
- `pending` - pending placeholder expectation

### Settings

`lib/settings.q` holds one row for each setting of a run. Add a setting there
first: the row says which global holds it, whether `resq.json` and
`.resq.run` may set it, whether an isolated child reads it from `resq.json`
(`test` scope) or is handed it by its parent (`run` scope), which option
forwards it to a child, and under which name the report shows it. The config
applier (`lib/config.q`), `.resq.api.allowed`, `.tst.isolate.childArgv`,
`.tst.selectedConfig` and the settings put back after each test read the
table. `lib/cli.q` declares the command-line syntax and help, and each option
writes a global of the table; `tests/test_settings.q` fails when the two, or
the config rules, disagree.

### `.resq.util` - Utilities
Low-level utilities and loader. resQ reads nothing from `.utl`, which belongs
to qutil and to many teams' own code. For test code written against the old
names, each helper is also offered as `.utl.<name>` where that name is free.

| Function | Purpose |
|----------|---------|
| `.resq.require` (`.utl.require`) | Module loader |
| `.resq.util.pathToString` | Path normalization |
| `.resq.util.loadQFile` | Load a file as `\l` does, also when its path has spaces |
| `.resq.util.shellQuote` | Quote a path for a shell command |
| `.resq.util.isDir/isFile/pathExists` | File system checks |
| `.resq.util.isLinux/isMac/isWindows` | OS detection |
| `.resq.loaded` | Loaded modules tracking |

## Root Namespace Exports
For convenience, key DSL functions are exported:
- `describe`, `should`, `it`, `before`, `after`
- `musteq`, `mustmatch`, `mustthrow`, etc.
- `mock`, `fixture`, `fixtureAs`
- `skip`, `pending`, `skipIf`

Test-source preprocessing binds unqualified public names to stable
`.tst.dsl.*` helpers. This preserves qspec syntax without writing into reserved
`.q`, so ordinary application locals such as `before`, `after`, `mock`, or `it`
remain legal. Explicit `.tst.*` calls stay available and intentionally remain
mockable. The legacy `qNamespaceExports` key is deprecated and ignored.

## File Structure

```
lib/
├── bootstrap.q      # Loader, OS utilities
├── init.q           # State, reporting
├── runner.q         # In-process execution and shared run finalization
├── isolate.q        # Worker dispatch, result collection, and isolation exit codes
├── run_state.q      # Run metadata, discovery snapshots, and nested-run restoration
├── config.q         # Normalize, validate, and apply settings
├── cli.q            # CLI parsing
├── loader.q         # Test source rewriting, evaluation, and per-file cleanup
├── dsl/
│   ├── ui.q         # DSL (describe/should/skip)
│   ├── spec.q       # Spec runner
│   ├── expec.q      # Expectation runner
│   ├── assertions.q # Assertions
│   ├── fuzz.q       # Fuzz / property-based testing
│   └── internals.q  # Shared state, helpers
├── fixture.q        # Fixtures
├── mock.q           # Mocking
├── diff.q           # Deep diff
└── output/
    ├── coverage.q   # LCOV, coverage state, HTML, and coverage JSON writers
    ├── sanitize.q   # Canonical result normalization
    ├── text.q       # Console reporter
    ├── json.q       # JSON reporter
    ├── junit.q      # JUnit XML
    └── xunit.q      # XUnit XML
```

## Where to make a change

| Change | Implementation | Check |
|---|---|---|
| Add a CLI option or alias | [CLI option declarations](../lib/cli.q) and, for a setting also accepted in JSON, [configuration rules](../lib/config.q) | [Parser and launcher tests](../tests/test_cli.q) |
| Recognize a q callable | [Static source discovery](../lib/static_analysis.q) records the name, source span, and mutation eligibility. [Coverage](../lib/coverage.q) also inventories projections and compositions. | [Discovery tests](../tests/test_static_analysis.q), [derived callable tests](../tests/test_coverage_derived.q), and [mutation tests](../tests/test_mutate.q) |
| Change how coverage wraps a live function | [Ownership and restoration](../lib/coverage/ownership.q) controls assignments to live names. [Wrapper construction](../lib/coverage/wrappers.q) preserves callable behavior and binds probes to the installing session. | [Lifecycle tests](../tests/fixtures/coverage_lifecycle_probe.q) and [embedded host tests](../tests/test_embedded_run.q) |
| Change a coverage report field | Capture the measurement in [coverage.q](../lib/coverage.q) and render it from that snapshot in the [coverage writers](../lib/output/coverage.q). | [Coverage gate and report tests](../tests/test_coverage_gate.q) |
| Change how a test file loads | In [loader.q](../lib/loader.q), `.tst.prepareTestSource` pairs rewritten text with its original line numbers. `.tst.loadTestFile` restores the caller’s context and discards declarations if evaluation stops partway. | [Load-error regressions](../tests/test_load_error.q) and [comparison with native q loading](../tests/test_loader_differential.q) |
| Change the final verdict | The shared finalizer in [runner.q](../lib/runner.q). The [isolated parent](../lib/isolate.q) supplies its discovery exit code. | [Runner tests](../tests/test_runner.q) and [isolated exit-code tests](../tests/test_isolate.q) |

Coverage keeps one restoration record per live q name in `.tst.coverageOwners`.
Reloading the same source definition in another namespace updates that record
with the newly compiled original, so the function still resolves its globals
in the correct namespace after teardown. Reports read
`.tst.coverageInstalledFunctions` by source file. Two files can both have
installed the same name during one run.

## Testing the Framework

`tests/` contains the framework's own unit tests (`test_*.q`). In addition, `tests/golden/` holds an end-to-end golden test harness (`test_golden.q`) that runs resQ itself as a subprocess against small fixture suites (`tests/golden/fixtures/f_*.q`) and asserts exit codes, summary lines, and report-file content (JUnit XML structure, JSON via `.j.k`). Fixture files use the `f_` prefix so they are not auto-discovered by normal test runs.
