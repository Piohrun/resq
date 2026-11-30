# resQ 2.6.0 production audit

The sealed candidate qualification passed from a fresh clone at
`ab221e853edcaf1c72e89739d93d152893626789` on 2026-11-30. The run used
kdb+/q 4.1 on the supported Linux x86-64 baseline and produced schema-v1
`release-audit.json` naming that exact commit and resQ 2.6.0.

This certification commit adds the audit and compact evidence. It is run
through the same clean-clone gate before the annotated `v2.6.0` tag is created.
A document cannot contain its own Git commit without changing that commit, so
the remote annotated tag and its peeled target are the authoritative final-SHA
record.

## Result

| Contract | Evidence |
|---|---:|
| Strict suite | 1,459 tests; 1,458 pass, 1 documented skip; 5,278 assertions |
| Four-worker isolated suite, random order (seed 14892239) | Identical 1,459-test semantic inventory, counts, stable IDs, and verdicts |
| Extended differential corpus | 400 loader seeds and 2,000 coverage seeds, each coverage case built in one of seven source layouts and required to be instrumented, with two functions too long for direct probes in the corpus |
| Upstream qspec differential | 206 testcases over eight script-style runs, names and verdicts matching apart from the listed differences |
| Total audit wall time | 869.669 seconds |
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

These are the figures of 2.5.1. The bundled quickstart has no function long
enough for compact probes, no linked source and no chained assignment, and
the suite compares every run of it with the recorded totals, per-function
hits and mutation outcomes.

The self-suite contract now also requires these tests to pass:
- a test file reading the database it loads at its top, in the default mode,
  under `-root-load`, under `-isolate` and in random order, with a second
  file's database and a file with none beside it; root being as it was
  afterwards; and a file whose load was cut short leaving nothing behind;
- every statement of a function too long for direct probes being probed and
  counted as often as it ran;
- a source loaded through a linked directory or a linked file being counted
  once, a call through either name of a chained assignment being counted,
  and a view or a table column not being listed as a function;
- `-last-failed` forgetting a failure whose file is gone, at the first run
  and on a run that selected tests;
- a load whose line ends inside a string being left as written, and watch
  mode skipping excluded directories.

The gate also passed licence-free contracts, dependency-free Python contracts,
TTY/non-TTY behavior, preprocessing growth, supported execution modes,
distributed merging, property generation and shrinking, flake/quarantine
policy, snapshot-v2 inventory and pruning, benchmark statistics and telemetry,
hostile environments, bounded labels, normalized ingestion, two checked
external pilots, native and pinned qspec compatibility, repeated-process soak,
10k report/adapter scale budgets, empty-prefix installation, and
correctness/coverage reconciliation. Its checkout-residue check passed: the
run left no new ignored files in the candidate clone.

The measured preprocessing growth ratios were 1.933 and 2.016 for adjacent
50/100/200-expectation inputs, below the 3.0 fail-closed ceiling. Twenty
post-warm-up same-process soak cycles (including 3 watch cycles) showed zero
growth in used memory, heap, symbols, symbol bytes, namespaces, IPC handles,
and OS handles. The coverage report cost 3,112 ns per entry against its
6,000 ns ceiling, and a direct statement probe 4.38 times an unprobed
statement against a ceiling of 5; compact probes are used only where direct
ones do not fit and are outside that budget. The empty-prefix installation
resolved the audited commit, reported resQ 2.6.0, and passed all 30
quickstart tests and 62 assertions through installed launchers.

## How the changes were checked

- **Against 2.5.1.** Each fix has a test, and the reproduction it started
  from fails on the `main` it was made from. The thirteen commits that
  preceded the fixes on `main` were compared with
  v2.5.1: command-line parsing and the arguments handed to isolated children
  are the same across 10,216 generated command lines; configuration handling
  across 3,462 `resq.json` documents apart from the new key; watch
  declarations over the 291 q files of this repository (1,783 declarations)
  apart from one intended addition; test discovery on a tree with links, a
  loop, a dangling link and an unreadable directory.
- **One gate step failed once, on the `main` before these fixes.** The
  hostile-environment audit timed out waiting for an interrupted isolated run
  to stop. It passed in the next gate run, in ten direct runs of the step,
  and in two hundred further interrupts of the same scenario (INT, TERM and
  HUP, with and without `setsid` and `pkill`). The cause is not known and the
  roadmap carries it.
- **The q suite in CI.** The peachq job ran on a GitHub-hosted runner on the
  candidate: 1,457 tests, of which 27 of the 28 listed in
  `.github/peachq-quarantine.json` differed under peachq, and the job
  passed. It is advisory and not part of this qualification. Three of the
  listed differences are new with this release's tests.

## Additional runtime evidence

Outside the release gate, kdb+/q 4.0 (KX build 2023.08.11) ran the complete
26-step gate on the candidate's tree. Only the gate's q-version guards were
relaxed, in a scratch commit on top of the candidate that was not published.
The run reported 1,459 tests, 5,278 assertions and normal/isolated parity in
872.5 seconds. This is compatibility evidence; q 4.0 remains outside the
qualified scope below.

## Scope

Qualified: kdb+/q 4.1.x 64-bit on Linux x86-64. Unqualified and explicitly
out of scope for this audit: other q 4.x releases (q 4.0 is verified, not
release-gated), macOS, Windows, the optional AxLibraries self-coverage
provider, and unlisted external codebases and CI providers. peachq is an
advisory CI engine, not a qualified runtime.

## Known limits carried into this release

- A function that holds more than about 220 constants of its own keeps its
  entry probe and gets no statement probes. The run names it.
- Two source files that define one global end a coverage run with an error
  that names it.
- Under coverage, a function that compares `.z.s` with its own name gets a
  different answer.
- A mock made at the top of a test file, outside any test, is undone before
  the tests run.
