# resQ 2.5.1 production audit

The sealed candidate qualification passed from a fresh clone at
`72a1a53c0809ac1d22ff1b40617584efd9c58ac0` on 2026-11-30. The run used
kdb+/q 4.1 on the supported Linux x86-64 baseline and produced schema-v1
`release-audit.json` naming that exact commit and resQ 2.5.1.

This certification commit adds the audit and compact evidence. It is run
through the same clean-clone gate before the annotated `v2.5.1` tag is created.
A document cannot contain its own Git commit without changing that commit, so
the remote annotated tag and its peeled target are the authoritative final-SHA
record.

## Result

| Contract | Evidence |
|---|---:|
| Strict suite | 1,432 tests; 1,431 pass, 1 documented skip; 5,126 assertions |
| Four-worker isolated suite, random order (seed 4419866) | Identical 1,432-test semantic inventory, counts, stable IDs, and verdicts |
| Extended differential corpus | 400 loader seeds and 2,000 coverage seeds, each coverage case built in one of seven source layouts and required to be instrumented |
| Upstream qspec differential | 206 testcases over eight script-style runs, names and verdicts matching apart from the listed differences |
| Total audit wall time | 875.206 seconds |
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

These are the figures of 2.5.0: the changes to the statement scanners and
to the function inventory leave what the bundled quickstart measures as it
was, and the suite compares every run of it with the recorded totals,
per-function hits and mutation outcomes.

The self-suite contract now also requires these tests to pass:
- a partitioned-database fixture being filtered by an enumerated column,
  read again by a later test, replaced by another fixture, and giving a host
  database and root's own `sym` back;
- every watched `.z` name and session setting being restored before the next
  suite and the next file, and in an embedding host; a port left listening
  being closed and still failing the run;
- a function whose parameter list or lambda starts on another line being
  probed, and the inventory listing a lambda that opens below its name;
- a coverage run passing and naming the function when a test file or the
  application replaces it;
- source files that define the same names being measured apart, and a
  bare-named function being put back where the test file loaded it across
  embedded runs;
- overlapping mocks being undone in reverse order, and a mock that signals
  leaving its dictionary whole.

The gate also passed licence-free contracts, dependency-free Python contracts,
TTY/non-TTY behavior, preprocessing growth, supported execution modes,
distributed merging, property generation and shrinking, flake/quarantine
policy, snapshot-v2 inventory and pruning, benchmark statistics and telemetry,
hostile environments, bounded labels, normalized ingestion, two checked
external pilots, native and pinned qspec compatibility, repeated-process soak,
10k report/adapter scale budgets, empty-prefix installation, and
correctness/coverage reconciliation. Its checkout-residue check passed: the
run left no new ignored files in the candidate clone.

The measured preprocessing growth ratios were 1.955 and 2.003 for adjacent
50/100/200-expectation inputs, below the 3.0 fail-closed ceiling. Twenty
post-warm-up same-process soak cycles (including 3 watch cycles) showed zero
growth in used memory, heap, symbols, symbol bytes, namespaces, IPC handles,
and OS handles. The coverage report cost 3,132 ns per entry against its
6,000 ns ceiling. The empty-prefix installation resolved the audited commit,
reported resQ 2.5.1, and passed all 30 quickstart tests and 62 assertions
through installed launchers.

## How the changes were checked

- **Each limit.** The tests added for the fixtures, the process state, the
  replaced function, the mocks and the embedded runs fail on v2.5.0, as do
  the reproductions the fixes started from. The coverage differential with
  its two new layouts fails there too: 50 of 75 seeds were instrumented.
- **Contracts that changed.** A function the program replaces was a
  restoration error that tests pinned; it is now a warning that names the
  function, and those tests state the new behaviour. A name that cannot be
  assigned during restoration is still an error, and two source files that
  define one global are still a coverage error.
- **The q suite in CI.** The peachq job ran on a GitHub-hosted runner on the
  candidate: 1,430 tests, of which the 25 listed in
  `.github/peachq-quarantine.json` differ under peachq, and the job passed.
  It is advisory and not part of this qualification. Six of the listed
  differences are new with this release's tests.

## Additional runtime evidence

Outside the release gate, kdb+/q 4.0 (KX build 2023.08.11) ran the complete
26-step gate on the candidate's tree. Only the gate's q-version guards were
relaxed, in a scratch commit on top of the candidate that was not published.
The run reported 1,432 tests, 5,126 assertions and normal/isolated parity in
875.0 seconds. This is compatibility evidence; q 4.0 remains outside the
qualified scope below. It had last been run for 2.4.1.

## Scope

Qualified: kdb+/q 4.1.x 64-bit on Linux x86-64. Unqualified and explicitly
out of scope for this audit: other q 4.x releases (q 4.0 is verified, not
release-gated), macOS, Windows, the optional AxLibraries self-coverage
provider, and unlisted external codebases and CI providers. peachq is an advisory CI engine, not a qualified
runtime.

## Known limits carried into this release

- A function of roughly a hundred statements or more keeps its entry probe
  and gets no statement probes: q allows 239 constants in one function and a
  statement probe adds up to two. The run names the function and the reason.
- Two source files that define one global end a coverage run with an error
  that names it.
- A database a test file loads itself with `\l`, not as a fixture, keeps its
  `sym` file in the file's namespace in the default mode, where a filter by
  `sym` fails.
- A source reached through a symlinked directory is counted as a second file.
- What a test file defines before it fails to load is still there for the
  next file in a plain run.
