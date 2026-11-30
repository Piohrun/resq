# resQ post-1.0 delivery ledger

This ledger turns the deferred work from [Road to resQ 1.0](ROADMAP_1_0.md)
and the final 1.0 audit into releasable, independently verifiable work. The
ordering follows dependency and trust: repair the remaining 1.0 paper cuts,
publish stable events and execution manifests, deepen measurement, then add
history-driven automation.

An item is complete only when implementation, regression coverage, user
documentation, schemas/artifacts, supported execution modes, changelog, and
the release audit agree. Each checked delivery task must have its own verified
commit on `main`; no later task may be used to make an earlier unchecked task
appear complete.

## Compatibility rules

1. Existing 1.x defaults remain unchanged unless correcting a false green,
   data-loss risk, or documented defect.
2. New gates, history policies, code rewriting, and filesystem mutation are
   opt-in.
3. The 1.x `testId` and `caseId` algorithms remain unchanged.
4. Partial measurement is labelled and rejected by its corresponding gate
   unless the user explicitly accepts it.
5. Plugins, shards, retries, and contexts may not bypass the unconditional
   cleanup contract or alter an underlying test result silently.
6. Destructive maintenance commands default to audit/dry-run and validate
   their exact roots before changing files.

## 1.0.1 — Audit cleanup

- [x] Sum property-test assertions across generated cases and expose the true
  executed assertion count in console and machine reports.
- [x] Make DSL shadowing scope-aware so a local named `should` does not hide an
  enclosing constructor; retain an actionable diagnostic for ambiguous source.
- [x] Correct qspec migration and reporter-behaviour documentation drift.
- [x] Keep the oversized-lambda diagnostic covered without spending roughly a
  minute in the default suite; retain the real compiler boundary in nightly
  hardening.
- [x] Add optional self-coverage evidence for resQ without pretending its own
  load-time rewriter can safely instrument itself or weakening licence-free CI.

### 1.0.1 gate

- [x] Property assertion totals equal the sum of executed generated cases.
- [x] Every documented DSL-shaped local, including `should`, has a regression.
- [x] The default self-suite no longer pays the oversized-lambda subprocess
  cost, while nightly CI still proves the real q diagnostic.
- [x] Documentation and executable reporter behaviour agree.

## 1.1.0 — Public events and execution manifests

- [x] Publish a versioned, ordered event protocol with run/file/suite/test/
  attempt/case/coverage/benchmark/diagnostic lifecycle events.
- [x] Publish trusted in-process observer and end-of-run reporter registration
  under `.resq`, with trapped failures and explicit strict-plugin policy.
- [x] Ensure plugin return values cannot mutate verdicts and document the
  in-process trust boundary.
- [x] Produce a versioned execution manifest with stable identities,
  shardability, source provenance, and a deterministic digest.
- [x] Preserve event order and payload semantics across normal, repeated,
  isolated, concurrent, and file-sharded execution.

## 1.2.0 — Conditional and LCOV branch coverage

- [x] Add a canonical branch-site inventory with stable site identity, source
  location, edge identity, eligibility, completeness, fallback, and hits.
- [x] Instrument `$[...]`, `if[...]`, and `while[...]` without changing lazy
  evaluation, return values, errors, bindings, side effects, or random state.
- [x] Seed unloaded manifest branch sites at zero and fail closed on an empty or
  partial branch denominator.
- [x] Emit `BRDA`/`BRF`/`BRH` plus matching detailed JSON, HTML, console, state,
  and independent branch/completeness gates.
- [x] Extend fixed, generated, and nightly differential corpora across the
  supported q matrix.

## 1.3.0 — Nested lambdas and coverage contexts

- [x] Discover and instrument eligible nested-lambda statements and branches
  with whole-function semantic rollback.
- [x] Represent anonymous sites under stable enclosing-function identities
  without fabricating named LCOV functions.
- [x] Add opt-in per-test coverage contexts and optional attempt detail while
  preserving identical aggregate counts.
- [x] Keep late work unattributed, bound context cardinality/memory, and merge
  contexts deterministically across workers and shards.

## 1.4.0 — Case-level distributed execution

- [x] Add `file`, `test`, and `case` shard units while retaining file sharding
  as the default.
- [x] Add declarative parameter cases discoverable without executing test
  bodies; keep existing dynamic `parametrize`/`forall` atomic and compatible.
- [x] Add a strict artifact merger that validates revision, manifest digest,
  shard union, duplicates, missing IDs, results, coverage, contexts,
  diagnostics, snapshots, and benchmarks.
- [x] Prove the merged shard result is equivalent to the unsharded manifest and
  verdict, including empty shards, retries, fixtures, isolation, and fail-fast.

## 1.5.0 — Property generator and shrink protocol

- [x] Publish deterministic `.resq.gen` sampling and shrinking protocols while
  adapting all legacy `vars` forms.
- [x] Add bounded scalar/boundary, nullable, weighted choice, collection,
  dictionary, tuple, table, map, and filter generators without consuming q's
  global random stream or interning unbounded symbols.
- [x] Replace vector bisection with deterministic, type-aware shrink trees that
  preserve the failure signature and obey step/time/candidate limits.
- [x] Emit replay tokens, original/minimal inputs, shrink counts, and explicit
  termination reasons across console and machine reports.

## 1.6.0 — Flake classification and quarantine

- [x] Add a versioned history/quarantine model keyed by stable test identity,
  including owner, reason, evidence, issue, creation, and expiry.
- [x] Detect healthy/suspect/quarantined/expired states only after configurable
  evidence; never auto-quarantine a first failure.
- [x] Separate read-only proposals from explicit manifest updates and continue
  running quarantined tests with their underlying result visible.
- [x] Make non-blocking quarantine opt-in, restore expired entries to blocking,
  and emit state consistently to console, JSON, events, and XML properties.

## 1.7.0 — Snapshot inventory and obsolete management

- [x] Produce complete/partial snapshot-reference manifests for both backends,
  including dynamic-name declarations and shard merging.
- [x] Classify referenced, missing, obsolete, and unverified snapshots without
  treating filtered, sharded, interrupted, or failed runs as complete.
- [x] Add read-only audit and CI gates plus explicit dry-run-first pruning that
  moves files to recoverable `.resq/trash` storage.
- [x] Refuse symlinks and paths outside validated snapshot roots; prove
  idempotence and hostile-path safety.

## 1.8.0 — Benchmark regression analysis

- [x] Add stable benchmark identities and versioned baselines containing raw
  samples, summaries, workload configuration, and environment fingerprints.
- [x] Compare distributions with a documented, reference-validated
  non-parametric method, multiple-comparison correction, and a separate
  practical-effect threshold.
- [x] Classify improved/stable/inconclusive/regressed; environment mismatches
  remain non-gating unless explicitly accepted.
- [x] Keep baseline updates explicit, merge shard samples without identity loss,
  and emit comparisons through console, JSON, events, and adapters.

## Final completion gate

- [x] Every item above is checked with linked executable evidence.
- [x] The complete normal/isolated/concurrent/repeated/watch/sharded matrix is
  green and produces equivalent stable verdicts.
- [x] Console, JSON, XML, LCOV, HTML, state, events, manifests, and merged
  artifacts agree on their shared totals and identities.
- [x] The qspec contract, production application corpus, external pilots,
  licence-free checks, hostile-environment audit, and supported q matrix pass.
- [x] Defaults contain no new false green, silent data loss, implicit history
  mutation, or unsafe filesystem mutation.
- [x] A clean-checkout release audit passes at the final version and the audited
  commit is pushed before the roadmap is declared complete.

## Executable evidence

The consolidated [resQ 1.8.0 production audit](PRODUCTION_AUDIT_1_8.md) records
the clean-clone result. Each milestone is independently exercised by the
following checked-in contracts; the final release gate invokes all of them:

| Milestone | Executable evidence |
|---|---|
| 1.0.1 cleanup | [strict self-suite](../tests), [static/package contracts](../tools/verify_static.py), [independent self-coverage adapter](../tools/run_self_coverage.py) |
| 1.1 events/manifests | [execution matrix](../tools/verify_execution_matrix.py), [event/plugin tests](../tests/test_events_plugins.q) |
| 1.2–1.3 deep coverage | [coverage contracts](../tests/test_coverage.q), [semantic differential](../tests/test_coverage_differential.q), [nightly hardening](../.github/workflows/nightly.yml) |
| 1.4 distributed cases | [strict shard merger matrix](../tools/verify_shard_merge.py), [declarative-case tests](../tests/test_declarative_cases.q) |
| 1.5 property protocol | [property verifier](../tools/verify_property_protocol.py), [generator tests](../tests/test_generators.q) |
| 1.6 flake policy | [quarantine verifier](../tools/verify_quarantine.py), [policy tests](../tests/test_quarantine.q) |
| 1.7 snapshot lifecycle | [snapshot verifier](../tools/verify_snapshot_inventory.py), [snapshot tests](../tests/test_snapshot.q) |
| 1.8 benchmark analysis | [benchmark verifier](../tools/verify_benchmark_regression.py), [performance tests](../tests/test_perf.q) |
| Production boundary | [hostile-environment audit](../tools/verify_hostile_env.py), [external pilots](../tools/verify_external_pilots.py), [complete release gate](../tools/verify_release_gate.py) |

## 2.0.0 — Evidence integrity and major-version identity

- [x] Replace console-rendered identity inputs with framed, typed identity v3
  and reject mixed algorithm/codec evidence before joining it.
- [x] Publish text snapshot v2, strict finite JSON evidence, normalized tables
  v2, and executable SQLite/PostgreSQL/Grafana ingestion contracts.
- [x] Bound coverage hot paths and lifecycle assembly with repeated-sample,
  soak, 10k required-scale, and recorded 100k qualification gates.
- [x] Harden isolated process classification, launcher signal cleanup,
  symlinked installs, and immutable GitHub Actions dependencies.
- [x] Complete the clean-clone v2.0.0 release qualification and archive the
  exact candidate evidence. The certification commit is itself requalified
  before the pushed annotated tag is accepted by its remote peeled target.

## 2.1.0 — qspec drop-in for script-driven suites

- [x] Run real third-party qspec suites through upstream qspec and `bin/qspec`
  and fix every drop-in breaker found: discovery, JUnit on stdout, qutil
  ownership of `.utl`, `--name=value` options, adverb-carrying assertions,
  root-namespace helpers, the per-`desc` size limit, and `.tst` collisions.
- [x] Keep qspec's JUnit testcase names on `bin/qspec` so CI history survives.
- [x] Gate releases on a testcase-level differential against pinned upstream
  qspec suites.
- [x] Bring loading of a 3,000-test suite from 30-34 s to about 6.6 s.
- [x] Complete the clean-clone v2.1.0 release qualification and archive the
  exact candidate evidence; the certification commit is requalified before the
  annotated tag is pushed.

## 2.2.0 — Runner overhead and qspec's xunit file

- [x] Halve per-test and per-run overhead without changing working-directory
  behaviour, pinned by a subprocess contract test.
- [x] Write qspec's own `--xunit` file from `bin/qspec` and compare it with
  upstream qspec in the release differential.
- [x] Complete the clean-clone v2.2.0 release qualification and archive the
  exact candidate evidence; the certification commit is requalified before the
  annotated tag is pushed.

## 2.2.1 — qspec drop-in fixes

- [x] Load `holds` with dict, list or function `vars` and integer
  `maxFailRate` alongside other expectations, pinned by the qspec surface test.
- [x] Keep `holds` samples inside qspec's value domain under `-qspec-compat`,
  and keep typed booleans boolean.
- [x] Treat unwritable rerun/flake state as a warning, not a failed run.
- [x] Complete the clean-clone v2.2.1 release qualification and archive the
  exact candidate evidence; the certification commit is requalified before the
  annotated tag is pushed.

## 2.2.2 — perf correctness and regression guards

- [x] Fail `perf` blocks on body assertion failures, and count budgets and
  body assertions under `-strict`.
- [x] Report q 4.0's version as `4.0` in reports, envelopes and fingerprints.
- [x] Guard DSL constructor combinations, unprojected trap handlers and
  qspec's `holds` value domain with release-gated checks.
- [x] Complete the clean-clone v2.2.2 release qualification and archive the
  exact candidate evidence; the certification commit is requalified before the
  annotated tag is pushed.

## 2.3.0 — mutation testing and load-aware watch

- [x] Add `resq mutate`: one in-memory mutant per child process, a kill only
  with proof the mutant was in place, and a list of files mutants changed.
- [x] Select watch-mode tests by what they load, flag loads that cannot be
  read, run the full-suite fallback, and re-read files loaded by require.
- [x] Add the embedded `.resq.run` API, `-root-load`, `-args`, and isolation
  diagnostics that name the running test and keep finished results.
- [x] Fail an empty `must` condition under `-strict`.
- [x] Bound failure rendering and backtraces; fix infix rewriting after a
  word, per-file bind errors and `.z` mock restoration.
- [x] Require the load-graph, watch-selection, mutation and strict-`must`
  tests in the release gate.
- [x] Complete the clean-clone v2.3.0 release qualification and archive the
  exact candidate evidence; the certification commit is requalified before the
  annotated tag is pushed.

## 2.4.0 — audit hardening

- [x] Fix every P1, P2 and P3 finding of the 2.3.0 audit that affects a
  verdict, a result, a process or portability.
- [x] Stop on interrupts and on a dead launcher without writing reports or
  state; name the running test when q dies.
- [x] Run `-isolateWorkers` as a pool and cap captured child output.
- [x] Keep flake history one test to a line; scope state ageing to the files a
  run looked at; reclaim stale locks; apply the quarantine manifest under any
  q build.
- [x] Read `resq.json` from the nearest directory up to the top of the
  checkout, with its directory as the project directory.
- [x] Make resQ's own suite order-independent and run the gate's isolated lane
  in random order.
- [x] Require the interrupt, worker-pool, output-cap, directory-fixture,
  manifest and `resq.json` lookup tests in the release gate.
- [x] Complete the clean-clone v2.4.0 release qualification and archive the
  exact candidate evidence; the certification commit is requalified before the
  annotated tag is pushed.
- [x] Run `resq mutate` mutants through the worker pool (in 2.4.1).

## 2.4.1 — loader and process fixes

- [x] Fall back to the full selection when `-last-failed` holds none of the
  earlier failures.
- [x] Run `resq mutate` through the worker pool.
- [x] Print one line on an interrupt, however early; leave no output watch
  or `sleep` behind.
- [x] Measure the q-source scanners against q's tokenizer on a 3,240-file
  corpus and fix what disagrees: multi-line strings in test files, continued
  system commands, leading `:` lines, `k)` lines and tabs in `resq mutate`,
  the function inventory of discover and coverage, `\l` comments in the
  dependency graph, `.tst.describe`.
- [x] Complete the clean-clone v2.4.1 release qualification and archive the
  exact candidate evidence; the certification commit is requalified before the
  annotated tag is pushed.
- [ ] Merge the two dependency scanners (`deps.q`, `load_graph.q`) and the two
  function finders (`exploreFile`, `.tst.mutate.functionsIn`).
- [ ] Record the repository state (`vcs`) and a digest of each source and
  test file in `mutation-report.json`, so a mutant can be tied to the code
  it was made from without a separate receipt.


## 2.5.0 — coverage, verdicts and settings

- [x] Compare a definition in a source file with the one in memory as q loads
  it (tabs, blanks ending a line), for coverage and for mutation.
- [x] Check what the bundled quickstart measures on every suite run, and
  require every case of the coverage differential to be instrumented, in five
  source layouts.
- [x] Name the functions a coverage run could not measure.
- [x] Close the runs that passed unchecked: `-last-failed` after a timeout, a
  named path that was not run, a test that changed the run's settings, an
  option given to a command that does not read it.
- [x] Declare each run setting once (`lib/settings.q`) and read the config
  applier, the embedded API, the child arguments and the report from it.
- [x] Run the q suite in CI without a licence (peachq, advisory).
- [x] Complete the clean-clone v2.5.0 release qualification and archive the
  exact candidate evidence; the certification commit is requalified before the
  annotated tag is pushed.
- [x] Give partitioned-database fixtures the test's namespace: in the default,
  sandboxed mode a filter by `sym` fails and a second test cannot reuse the
  fixture (in 2.5.1).
- [x] Restore `.z.ac`, `.z.pm`, `.z.ex` and `\C` between test files (in 2.5.1).
- [x] Rewrite a function whose parameter list spans lines for statement
  coverage (in 2.5.1).

## 2.5.1 — the limits 2.5.0 listed

- [x] Record what a database load defines or replaces in the namespace it ran
  in, lend root the enumeration domains, and return to the database
  directory when a later test asks for the loaded fixture.
- [x] Restore every assignable `.z` name and every session setting q reports
  back after a suite and after an embedded run; undo overlapping mocks in
  reverse order.
- [x] Probe functions whose parameter list spans lines or whose statements
  start with a string; count an empty body by its entries; list a lambda that
  opens below its name.
- [x] Leave a function the program replaced to the program and name it,
  instead of failing the coverage run; measure same-named functions that
  test files load into their own namespaces.
- [x] Complete the clean-clone v2.5.1 release qualification and archive the
  exact candidate evidence; the certification commit is requalified before the
  annotated tag is pushed.
- [x] Give a statement probe one constant, or probe a long function in
  parts: q allows 239 constants in one function, so a function of about a
  hundred statements gets no statement probes (in 2.6.0).
- [x] Recognise one source file reached through two paths (a symlinked
  directory) as one file in coverage (in 2.6.0).
- [x] Undo what a test file defined before it failed to load: mocks,
  registered fixtures and cleanup tasks, a loaded database (in 2.6.0).

## 2.6.0 — file databases, compact probes and watch exclusions

- [x] Keep the database a test file loads at its top for that file's suites:
  its directory, its partition metadata, its symbol lists in root.
- [x] Undo what a test file did before its load was cut short.
- [x] Fall back to probes that share their constants for a function too long
  for direct ones.
- [x] Count a source once when it is loaded through a link, and a call
  through either name of a chained assignment; leave views and table columns
  out of the function inventory.
- [x] `watchExclude` for watch mode; `rootLoad` for `.resq.run`.
- [x] Forget a `-last-failed` entry whose file is gone; tell a kill just
  before the deadline from a timeout.
- [x] Complete the clean-clone v2.6.0 release qualification and archive the
  exact candidate evidence; the certification commit is requalified before the
  annotated tag is pushed.
- [ ] Find out why the release gate's signal-cleanup step timed out once: it
  passed in every one of more than two hundred later attempts. The wrappers
  of pooled children ignored INT, which 2.6.1 fixes and which may have been
  the cause; the timeout has not been reproduced before or since.
- [ ] Undo a mock made at the top of a test file when that file's suites are
  done instead of before they run, or refuse it with a message.

## 2.6.1 — double-colon functions, root-load databases and links

- [x] List the functions assigned with `::` that 2.6.0 took for views.
- [x] Under `-root-load`, keep each test file's database to that file, and
  undo in root what a file did before its load was cut short.
- [x] Count a call through a chained name across namespaces and lines; apply
  `-cov-exclude` through a link; name a linked source by the file it is, and
  by the project's path when the link leads out of the project.
- [x] Match a `watchExclude` path part by part, and let `find` prune only
  what the scan leaves out.
- [x] Send TERM to the wrappers of pooled children on INT and QUIT.
- [x] Complete the clean-clone v2.6.1 release qualification and archive the
  exact candidate evidence; the certification commit is requalified before the
  annotated tag is pushed.
- [ ] Accept `--source` more than once, or refuse it: the last one given
  replaces the others without a word.
- [ ] Keep the bare names of a source file in the test file's namespace
  after the source returns to root with `\d .`.

## Post-2.0 ecosystem ideas — not implemented

These are roadmap ideas, not resQ capabilities or release commitments:

- No IDE/editor integration is shipped. A future adapter could expose discovery
  and execution through an editor-neutral test protocol.
- No plugin registry, package discovery, or third-party distribution ecosystem
  is shipped. The implemented feature is only the documented trusted,
  in-process observer/reporter API loaded from explicit files.
- No mutation-testing service is shipped. `resq mutate`
  ([MUTATION.md](MUTATION.md)) is a local command: it mutates named top-level
  functions in memory, one child process per mutant. There is no hosted
  service, no incremental result cache and no statement-level coverage gating.
