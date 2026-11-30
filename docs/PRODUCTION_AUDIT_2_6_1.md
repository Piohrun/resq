# resQ 2.6.1 production audit

The sealed candidate qualification passed from a fresh clone at
`f66b4578e0dbd9a56d199b1b3b029ab7270d0388` on 2026-11-30. The run used
kdb+/q 4.1 on the supported Linux x86-64 baseline and produced schema-v1
`release-audit.json` naming that exact commit and resQ 2.6.1.

This certification commit adds the audit and compact evidence. It is run
through the same clean-clone gate before the annotated `v2.6.1` tag is created.
A document cannot contain its own Git commit without changing that commit, so
the remote annotated tag and its peeled target are the authoritative final-SHA
record.

## Result

| Contract | Evidence |
|---|---:|
| Strict suite | 1,462 tests; 1,461 pass, 1 documented skip; 5,307 assertions |
| Four-worker isolated suite, random order (seed 15048499) | Identical 1,462-test semantic inventory, counts, stable IDs, and verdicts |
| Extended differential corpus | 400 loader seeds and 2,000 coverage seeds, each coverage case built in one of seven source layouts and required to be instrumented, with two functions too long for direct probes in the corpus |
| Upstream qspec differential | 206 testcases over eight script-style runs, names and verdicts matching apart from the listed differences |
| Total audit wall time | 912.731 seconds |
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

These are the figures of 2.6.0 and 2.5.1. The bundled quickstart assigns no
function with `::` and loads no source through a link, and the suite
compares every run of it with the recorded totals, per-function hits and
mutation outcomes.

The self-suite contract now also requires these tests to pass:
- two test files that load one database under `-root-load`, a file that
  returns to the directory it started in, a file with no database after
  them, and a file cut short under `-root-load` leaving its tables out of
  root;
- a source that a link brings in from outside the project being listed under
  the project's path, once, through two links;
- a watch scan with a path pattern, and with patterns `find` reads otherwise
  than q's `like`, reaching no source through a link.

The gate also passed licence-free contracts, dependency-free Python contracts,
TTY/non-TTY behavior, preprocessing growth, supported execution modes,
distributed merging, property generation and shrinking, flake/quarantine
policy, snapshot-v2 inventory and pruning, benchmark statistics and telemetry,
hostile environments, bounded labels, normalized ingestion, two checked
external pilots, native and pinned qspec compatibility, repeated-process soak,
10k report/adapter scale budgets, empty-prefix installation, and
correctness/coverage reconciliation. Its checkout-residue check passed: the
run left no new ignored files in the candidate clone.

The measured preprocessing growth ratios were 1.966 and 1.940 for adjacent
50/100/200-expectation inputs, below the 3.0 fail-closed ceiling. Twenty
post-warm-up same-process soak cycles (including 3 watch cycles) showed zero
growth in used memory, heap, symbols, symbol bytes, namespaces, IPC handles,
and OS handles. The coverage report cost 3,166 ns per entry against its
6,000 ns ceiling, and a direct statement probe 4.38 times an unprobed
statement against a ceiling of 5. The empty-prefix installation resolved the
audited commit, reported resQ 2.6.1, and passed all 30 quickstart tests and
62 assertions through installed launchers.

## How the changes were checked

- **Against 2.6.0.** A scenario for each fix was run on both versions.
  - A source with four `::` definitions: 2.5.1 listed four functions, a view
    among them; 2.6.0 listed one; 2.6.1 lists the three that are functions.
  - Two files that load databases with a table of the same name, a file with
    none and a file cut short, under `-root-load`: 2.6.0 passed 2 of 6
    tests; 2.6.1 passes 5, and the sixth is the load error the scenario
    asks for.
  - A chain across two namespaces and a chain over two lines had no hits in
    2.6.0 and have them in 2.6.1.
  - `-cov-exclude '*/src/vendor/*'` with the file loaded as
    `srclink/vendor/dep.q`: 2.6.0 listed the file; 2.6.1 does not.
  - `watchExclude` `"202*/hdb*"`: 2.6.0 left out nothing; 2.6.1 leaves out
    `2026/hdb_old` and keeps `2026/x/hdb_y`.
  - The function inventory of the 292 q files of this repository is the same
    under both versions: 1,795 functions.
  - One hundred interrupts of an isolated run with four hanging files (INT,
    TERM and HUP, with and without `setsid` and `pkill`) each ended within
    four seconds and left no process.
- **Two faults that did not reach a release.** The fixes that followed 2.6.0
  on `main` brought two faults of their own, found in review and fixed
  before this candidate.
  - `find` pruned more than the watch scan leaves out, and a link below such
    a directory was walked: 38 sources where there were 10, 32 levels deep,
    and a scan that had not ended after two minutes with two links to a
    parent.
  - A source that a link brings in from outside the project was listed under
    its absolute path on the machine that ran it.
- **The q suite in CI.** The peachq job ran on a GitHub-hosted runner on the
  candidate: 1,460 tests, all 29 listed in `.github/peachq-quarantine.json`
  differed under peachq, and the job passed. It is advisory and not part of
  this qualification. One listed difference is new with this release's
  tests; with 28 listed the job failed on `main` after 2.6.0.

## Additional runtime evidence

Outside the release gate, kdb+/q 4.0 (KX build 2023.08.11) ran the complete
26-step gate on the candidate's tree. Only the gate's q-version guards were
relaxed, in a scratch commit on top of the candidate that was not published.
The run reported 1,462 tests, 5,307 assertions and normal/isolated parity in
905.9 seconds. This is compatibility evidence; q 4.0 remains outside the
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
- `--source` given twice keeps the last one; several directories are given
  as one comma-separated list.
- In the default mode, the bare names a source file defines after it returns
  to root with `\d .` are in root, where a test's unqualified names do not
  look, and coverage reports them as not defined. Such a project runs with
  `-root-load`.
