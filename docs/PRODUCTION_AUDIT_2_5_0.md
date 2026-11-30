# resQ 2.5.0 production audit

The sealed candidate qualification passed from a fresh clone at
`05683efc4426fc2ac4293b2971729179cfc34a9f` on 2026-11-30. The run used
kdb+/q 4.1 on the supported Linux x86-64 baseline and produced schema-v1
`release-audit.json` naming that exact commit and resQ 2.5.0.

This certification commit adds the audit and compact evidence. It is run
through the same clean-clone gate before the annotated `v2.5.0` tag is created.
A document cannot contain its own Git commit without changing that commit, so
the remote annotated tag and its peeled target are the authoritative final-SHA
record.

## Result

| Contract | Evidence |
|---|---:|
| Strict suite | 1,409 tests; 1,408 pass, 1 documented skip; 5,020 assertions |
| Four-worker isolated suite, random order (seed 15788591) | Identical 1,409-test semantic inventory, counts, stable IDs, and verdicts |
| Extended differential corpus | 400 loader seeds and 2,000 coverage seeds, each coverage case built in one of five source layouts and required to be instrumented |
| Upstream qspec differential | 206 testcases over eight script-style runs, names and verdicts matching apart from the listed differences |
| Total audit wall time | 842.936 seconds |
| Release-gate steps | 26 / 26 passed |

### Checked quickstart coverage

| Contract | Evidence |
|---|---:|
| Function coverage (gate basis) | 14 / 20 |
| Measured source lines | 48 / 59 |
| Statement sites | 51 / 72 |
| Statement instrumentation completeness | 100% |
| Conditional edges | 19 / 34 |
| Branch instrumentation completeness | 100% |

These are the figures of 2.4.1. Between the two releases `main` reported
10 / 20 functions and 23 / 32 lines for the same tests: functions with a
tab-indented line or blanks at the end of a line were not measured. The suite
now compares every run of the quickstart with its recorded totals,
per-function hits and mutation outcomes (119 mutants: 72 killed, 32 survived,
15 not covered, none unassessed; the `main` before this release left 56
unassessed).

The self-suite contract now also requires these tests to pass:
- functions indented with tabs or with blanks ending a line being measured,
  for coverage and for mutation, and a source directory holding a file with
  no function;
- a projection's entries being counted without making statement
  instrumentation incomplete, recursion through an iterator being measured,
  a source loaded again by another source keeping its hits, and a conditional
  with comments between its arguments keeping its probes;
- the bundled quickstart reporting its recorded coverage and mutation figures;
- a coverage run naming the functions it could not measure;
- `-last-failed` running a file again after it timed out, a named path that
  was not run being reported, `-strict` surviving a test that changes the
  configuration, and an option being refused by a command that does not read
  it;
- a gate in `resq.json` not being applied inside each isolated child,
  `resq.json` and the command line being checked as one set of settings, and
  the settings table naming exactly the keys `resq.json` accepts.

The gate also passed licence-free contracts, dependency-free Python contracts,
TTY/non-TTY behavior, preprocessing growth, supported execution modes,
distributed merging, property generation and shrinking, flake/quarantine
policy, snapshot-v2 inventory and pruning, benchmark statistics and telemetry,
hostile environments, bounded labels, normalized ingestion, two checked
external pilots, native and pinned qspec compatibility, repeated-process soak,
10k report/adapter scale budgets, empty-prefix installation, and
correctness/coverage reconciliation. Its checkout-residue check passed: the
run left no new ignored files in the candidate clone.

The measured preprocessing growth ratios were 2.023 and 1.924 for adjacent
50/100/200-expectation inputs, below the 3.0 fail-closed ceiling. Twenty
post-warm-up same-process soak cycles (including 3 watch cycles) showed zero
growth in used memory, heap, symbols, symbol bytes, namespaces, IPC handles,
and OS handles. The coverage report cost 3,086 ns per entry against its
6,000 ns ceiling. The empty-prefix installation resolved the audited commit,
reported resQ 2.5.0, and passed all 30 quickstart tests and 62 assertions
through installed launchers.

## How the changes were checked

- **Coverage.** Each of the four coverage regressions has a test that fails on
  the `main` before the fix. The strengthened differential fails there too:
  22 of 75 seeds were instrumented.
- **Settings.** Across 10,216 generated command lines and 3,462 `resq.json`
  documents, the parse results and the settings applied are the same before
  and after `lib/settings.q`, apart from the 78 lines that pass an integer at
  q's infinity, which are now refused. The arguments handed to an isolated
  child are the same for all 5,338 accepted lines.
- **The q suite in CI.** The peachq job ran on a GitHub-hosted runner on this
  branch: 1,407 tests, of which the 19 listed in
  `.github/peachq-quarantine.json` differ under peachq, and the job passed.
  It is advisory and not part of this qualification.

## Scope

Qualified: kdb+/q 4.1.x 64-bit on Linux x86-64. Unqualified and explicitly
out of scope for this audit: other q 4.x releases (q 4.0 was last verified
for 2.4.1 and was not run for this release), macOS, Windows, the optional
AxLibraries self-coverage provider, and unlisted external codebases and CI
providers. peachq is an advisory CI engine, not a qualified runtime.

## Known limits carried into this release

- Partitioned-database fixtures in the default, sandboxed mode: a filter by
  `sym` fails and a second test cannot reuse the fixture; `-root-load` works.
- `.z.ac`, `.z.pm`, `.z.ex` and `\C` set by one test file are still set in the
  next in a plain run.
- A function whose parameter list spans lines gets an entry probe and no
  statement probes.
- A test file that replaces a wrapped source function at load time ends a
  coverage run with a restoration error.
