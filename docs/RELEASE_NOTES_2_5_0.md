# resQ 2.5.0 release notes

resQ 2.5.0 is a minor release. It repairs coverage for source as teams write
it, closes the ways a run could pass without checking what it was asked to,
declares each run setting once, and adds optional fields to the reports. It
keeps the 2.x DSL, the report-v2 contract and the `resq-test-case-id-v3`
identity algorithm. The full list is in the [changelog](../CHANGELOG.md).

## Coverage measures source as q loads it

- A function with a tab-indented line, or with blanks at the end of a line,
  is measured. q changes a tab that opens a line to a space and drops the
  blanks that end one when it loads a script; a check added after 2.4.1
  compared that text with the file's characters and reported such a function
  with 0 hits, without a warning. `resq mutate` set the same functions'
  mutants aside: on the bundled quickstart 56 of 119 were not assessed.
- A source directory may hold a q file with no function, such as table
  schemas or settings. `resq cover` and `resq discover` ended with `'type`.
- A named projection or composition (`inc:add[1;]`) has entries to count and
  no statements. It no longer makes `-cov-lines-min` refuse the run, and a
  projection bound to an expression (`add[1 + 1;]`) is matched to its source.
- Recursion through an iterator (`.z.s each x`) is measured in full. A
  function that hands out its own frame (`value .z.s`) keeps its definition
  and has its entries counted.
- A source file loaded again by another source's own `\l` keeps being
  counted, and a comment between the arguments of `$[...]` no longer costs
  the function its probes.
- A run names the functions of the files it loaded that it could not
  measure, with the reason for each, on the console and in the report's
  diagnostics.

## A run does not pass unchecked

- `-last-failed` runs a file again in full after it timed out, was killed or
  could not be loaded under `-isolate`. No test of such a file has a result,
  so the next run selected nothing from it and exited 0.
- A path on the command line that is not a `.q` file, and a test file that a
  directory lists and that cannot be opened, are reported: a warning, and an
  error with exit code 4 under `-strict`.
- A test that calls `.tst.applyConfig` or assigns a run setting no longer
  changes it for the rest of the run. `-strict` switched off this way let
  every later test pass without an assertion.
- An option given to a command that does not read it is a `CLI ERROR`:
  `resq test -mutation-min 100`, `resq mutate -cov-min 80 -junit`.
- `resq mutate` fails when a plugin ends q before any mutant ran.

## One table of settings

`lib/settings.q` declares each setting of a run once: the global that holds
it, who may set it, and who reads it.

- A gate or a report switch in `resq.json` is evaluated once, on the whole
  run. Each isolated child read the file again, so `passOnly`,
  `snapshotGate` or `benchmarkGate` there made `resq test -isolate` exit 1
  on passing tests and `resq mutate` find no usable test file.
- `resq.json` and the command line are checked as one set of settings:
  `lastFailed` in the file with `-failed-first`, or `shardCount` in the file
  with `-shard-index`.
- The report's `run.config` includes `coverageStatements`,
  `coverageBranches` and `annotationEnabled`.

## Reports

All additions are optional fields; report schema 2 and mutation report
schema 1 are unchanged.

- `run.vcs` says what kind of difference a dirty tree had (`trackedDirty`,
  `untrackedSources`) and where the report's paths start (`pathBase`), so a
  reader can accept a run whose only difference was a report directory left
  in the checkout.
- `mutation-report.json` records the commit (`vcs`) and the SHA-256 of each
  mutated source file (`sources`).
- The rerun state (`.resq/last-run.json`) records files that failed as a
  whole (`failedFiles`).

## Checks that guard these

- The suite and `tools/verify_coverage_contract.py` compare the bundled
  quickstart's coverage totals, per-function hits and mutation outcomes with
  `tests/contracts/quickstart-coverage.json` on every run.
  `tools/quickstart_contract.py --record` rewrites the contract.
- The coverage differential builds each function in five source layouts
  and requires every case and seed to be instrumented.
- CI runs the q suite on a hosted runner under [peachq](https://peachq.org),
  an open source q, as an advisory job (contributed by Ryan Hamilton). See
  [CI](CI.md#the-q-suite-without-a-licence-the-peachq-job).

## Other changes since 2.4.1

These landed without changelog entries; the list is taken from the commit
history.

- One vectorized q source lexer (`lib/qlex.q`) behind static analysis, the
  load graph, the dependency scanner, the loader and coverage.
- Coverage: one captured model behind every report format, one ownership
  ledger for wrappers, statement probes for functions defined with `set`,
  projections and compositions, probes that do not signal `'noupdate` in
  `peach` threads, and code a test file loads through a loader of its own.
- Runner: one final verdict and gate sequence across runner modes, run state
  in a module of its own, one assessment for configuration warnings and
  application, CLI parsing, settings and help declared together.
- Isolation and reruns: `-fail-fast` across files, q runtime flags forwarded
  to children, concurrent runs merging their rerun history, failing
  `shouldEach` cases tracked by `-last-failed`, stale coverage and mutation
  reports removed at startup.
- Embedded use: host callbacks, timers, directory and namespace restored
  after a run, and `.resq.noRootExports` to keep resQ's DSL names out of the
  root namespace.
- Fixtures, mocks and discovery: the host database restored after a failed
  fixture load, root mocks restored by their absolute name, inaccessible test
  directories reported.

## Upgrading from 2.4.1

No source changes are needed. Results can differ where 2.4.1 was wrong, and
some commands that ran now stop:

- function and line coverage can rise, and `resq mutate` can assess more
  mutants, for tab-indented source and source with trailing blanks;
- named projections and compositions count as functions, so `functionsFound`
  can rise; they are not counted in `statementFunctionsEligible`;
- an option given to a command that ignores it is an error;
- a path that is not a `.q` file is a warning, and an error under `-strict`;
- a gate in `resq.json` is no longer applied inside each isolated child;
- an integer option given as 9223372036854775807 is refused.

## Known limits

- Partitioned-database fixtures in the default, sandboxed mode: a filter by
  `sym` fails and a second test cannot reuse the fixture. `-root-load` works.
- `.z.ac`, `.z.pm`, `.z.ex` and `\C` set by one test file are still set in
  the next in a plain run; `-isolate` separates them.
- A function whose parameter list spans lines gets an entry probe and no
  statement probes; the run says so.
