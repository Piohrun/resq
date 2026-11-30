# Changelog

All notable changes to the **resQ** project will be documented in this file.

## [Unreleased]

No unreleased changes.

## [2.6.1] - 2026-11-30 - Double-Colon Functions, Root-Load Databases and Links

resQ 2.6.1 is a patch release. It lists again the functions 2.6.0 left out
of coverage, and completes what 2.6.0 changed for a test file's database
under `-root-load`, for chained assignments, for sources reached through
links and for `watchExclude` paths. It adds no option and no report field
and keeps the 2.x DSL, the report-v2 contract and identity v3. See the
[release notes](docs/RELEASE_NOTES_2_6_1.md).

### Fixed

- **Regression in 2.6.0.** A function assigned with `::` that is not a view
  is listed by coverage again: `.app.f::{...}`, `f ::{...}`, and
  `a:1; f::{...}`. 2.6.0 took every top-level `::` for a view. Such a
  function was neither found nor counted as not covered, so a report could
  only read higher than it should. A view is a bare name at the start of a
  line directly followed by `::`; it is left out, with anything its
  expression would define (`v::inner:{...}`).
- Under `-root-load`, two test files that load a database with a table of
  the same name each read their own, a file with no database sees no table
  and no partition field of another file's, and a file whose load is cut
  short leaves root as it was: the names it defined are removed and the ones
  it changed are put back. In 2.6.0 the database's tables stayed in root for
  the files after it, the second file's queries failed, and the names of a
  file that failed to load stayed. A file that loads a database
  and returns to the directory it started in leaves no partition metadata,
  in either mode.
- A call through an outer name of a chained assignment is counted when the
  names are in different namespaces (`outer:.other.inner:{...}`), when the
  lambda opens on the line below, and for a function that refers to itself
  with `.z.s`. 2.6.0 counted it for names in one namespace on one line.
- A link is not a way round `-cov-exclude`. A file loaded through a linked
  directory was compared with the exclusions by the path it was loaded by
  alone: `srclink/vendor/dep.q` was instrumented and listed with
  `-cov-exclude '*/src/vendor/*'`. `-cov-include` matches through a link as
  well.
- A table or dictionary literal written over several lines keeps its columns
  out of the function inventory.
- A `watchExclude` entry with a slash and a `*` in more than one part
  (`"202*/hdb*"`) leaves out the directories it names. 2.6.0 accepted the
  entry and left out nothing: the whole path was one pattern, and q's `like`
  refuses a pattern with several `*`.
- An isolated run interrupted with INT or QUIT stops the wrappers of its
  pooled children. A wrapper is a background job of a non-interactive shell,
  where those two signals are ignored; it is sent TERM.

### Changed

- A source is recorded under the path of the file it is, whichever path
  loaded it first: with `srclink` a link to `src`, `coverage.json` lists
  `src/calc.q` also when no `--source` names it. A file that a link brings
  in from outside the project keeps the project's path.
- Each part of a `watchExclude` path is a pattern of its own, and `*` does
  not reach across a slash: `"*/c"` is `x/c` and no longer `a/b/c`.

## [2.6.0] - 2026-11-30 - File Databases, Compact Probes and Watch Exclusions

resQ 2.6.0 lets a test file use the database it loads at its top, gives a
function of any length its statement probes, counts a source once however
it is reached, and adds `watchExclude` for watch mode and `rootLoad` for
embedded runs. It adds no report field and keeps the 2.x DSL, the report-v2
contract and identity v3. See the [release notes](docs/RELEASE_NOTES_2_6_0.md).

### Added

- `watchExclude` in `resq.json` (and `.tst.watch.excludeDirs` from a plugin
  file) names directories `resq watch` leaves out of its scan: a name or a
  glob at any depth (`"hdb"`, `"202*"`), or a path below a watched directory
  (`"data/archive"`). The date partitions of an HDB or a vendored tree are
  then not walked once a second. See [watch mode](docs/WATCH.md#directories-to-leave-out).
- `.resq.run` accepts `rootLoad`, as `-root-load` on the command line. What a
  test file defines at its top is then defined in the host's root namespace
  and stays there after the run.
- A load written as `system["l ", path]`, or without a closing semicolon, is
  rewritten for coverage as `system "l ", path;` was.

### Changed

- Test discovery finds the symbolic links under a directory with one `find`
  instead of one check for each directory: 400 directories are discovered in
  about half the time. Results are the same; when `find` cannot run, the
  check for each directory is used.
- `.tst.sleep` yields the CPU for a wait of 20 ms or more instead of spinning
  for all of it. It honours a fraction of a millisecond and ends when it was
  asked to.
- A coverage record is kept by the global its wrapper went into, so the same
  bare name loaded into two namespaces has two records.
- Spy records are kept by the resolved name of the target, so `` `f `` and
  `` `..f `` share one log. `.tst.calledWith` compares the arguments with
  match.

### Fixed

- A test file that loads a database at its top (`\l db`) can query it in its
  own tests, in the default mode and under `-root-load`. Every test file is
  loaded before any suite runs and the working directory is put back after
  each, so the partitions could not be read; the partition metadata was the
  last loaded database's; and the `sym` file was in the file's namespace,
  where q does not look for it. The directory, the metadata and the
  database's variables are kept for the file and entered for each of its
  suites, with its symbol lists lent to root. Two files can each load a
  database of their own.
- A test file whose load is cut short leaves nothing for the files after
  it. The mocks it had made, the fixtures and cleanup tasks it had registered
  and the database it had loaded stayed, and its cleanup tasks ran in another
  file's first test. They are undone when the load is given up.
- Statement and branch probes reach a function too long for them. A probe
  adds two constants to the function it is written into and q allows 239, so
  a function of about a hundred statements kept its entry probe only and
  made `-cov-lines-min` refuse the run. Such a function gets compact probes
  that share their constants. A function with more than about 220 constants
  of its own still cannot be probed, and the run says so.
- A source file loaded through a linked directory, or a link to the file, is
  counted as the file it is. It was a second file, the one under `--source`
  kept 0 hits, and 2 of 2 functions read as 50% (2/4).
- `name::{...}` as a statement of its own (a view, which q keeps in root) and
  `f:{...}` inside a table or dictionary literal (a column) are not listed as
  functions. Each was reported as never defined and counted as not covered.
- A call through either name of a function bound to two at once
  (`f:g:{...}`) is counted. Only the inner name had the wrapper, so a function
  called by its outer name read as not covered.
- `-last-failed` forgets a failure whose file was deleted at the first run
  that finds the file gone. A run with `-last-failed`, `-only` or a tag
  filter kept the entry, and every later `-last-failed` run announced a
  failure it could not find.
- A child killed from outside a moment before its `-isolateTimeout` is
  reported as killed. About one such run in four called it a timeout.
- A `watchExclude` pattern that q's `like` refuses (`"a[b"`) is rejected when
  the configuration is loaded; it ended `resq watch` with a q error.
- A computed load whose line ends inside a string is left as written.
- The state lock is reclaimed when its `pid` file is empty: a writer killed
  right after creating it left a lock that made every run wait five seconds
  and write no history.
- Switching from one directory fixture to another gives root back the symbol
  lists the first one replaced, and a fixture is recognised by its path, not
  by the name of its directory.
- A run setting that a test defines where none was set is removed after the
  test, as one it changes is put back.
- `.tst.callCount` and `.tst.lastCall` for a function that was never spied on
  no longer answer with another spy's calls.
- More forms of self-recursion keep their statement probes (`.z.s x`,
  ``.z.s `sym``, `.z.s -1`, `.z.s . args`, `.z.s neg x`).
- After an embedded run that could not finish its own teardown, every session
  setting is put back, not only the timer.

## [2.5.1] - 2026-11-30 - Fixtures, Process State and Probes

resQ 2.5.1 is a patch release. It removes the limits that 2.5.0 listed:
partitioned-database fixtures in the default mode, `.z` names and session
settings that outlived a suite, functions that got no statement probes, and
coverage runs that ended with a restoration error when the program replaced
a function. It adds no report field and keeps the 2.x DSL, the report-v2
contract and identity v3. See the [release notes](docs/RELEASE_NOTES_2_5_1.md).

### Fixed

- A partitioned database works as a directory fixture in the default mode,
  where a test file runs in a namespace of its own. q defines what a
  database load brings in the namespace that is current and resolves the
  domain of an enumerated column in root; the fixture helpers looked for
  these names in root only.
  - A filter by an enumerated column (``where sym=`x``) signalled `'sym`. The
    symbol lists a fixture brings are now also set in root while it is
    loaded, and root gets back what it held.
  - A second test of the suite that asked for the same fixture could not
    read its partitions (`./2020.01.01/t/sym. OS reports: No such file or
    directory`), also under `-root-load`: the database stayed loaded and the
    working directory had been put back. A repeated `fixture` call returns
    to the database directory.
  - A host database the suite had loaded read as empty, without an error,
    once a fixture had been loaded and restored or had failed to load: its
    partition variable and `sym` kept the fixture's values. What a load
    defines or replaces is now found by comparing the namespace before and
    after it, and is removed or put back with the fixture.
- A coverage run passes when a test file or the application replaces a
  function of a source file while it is measured: a stub assigned after
  `\l src/app.q`, or handlers an application binds when it starts. The value
  stays where the program put it, its calls are not counted, and the run
  lists the function with those it could not measure (`was replaced while it
  was measured`). This ended the run with `Coverage restoration failed: live
  definition is not the owned wrapper`, an error only a coverage run had. A
  namespace replaced above a wrapped function is handled the same way, and a
  value still in place at the next coverage session of the process is listed
  as not measured instead of failing `initCoverage`. A name that cannot be
  assigned during restoration is still an error, with the original kept for
  retry.
- A coverage run measures source files that define the same names when each
  is loaded by its own test file, as the process files of a kdb+ system are
  (`init` and `upd` in `feed.q` and in `rdb.q`). The second load was reported
  as `live definition changed while an owned wrapper was registered` and
  failed the run, although a name written without a namespace is a member of
  each test file's own namespace. Two source files that define one global
  (both loaded by one test file, or a dotted name) are still that error. A
  wrapper is restored into the global it was installed in, whatever namespace
  is current when coverage stops.
- Statement and branch probes reach functions that kept an entry probe only,
  with the warning `has no statement probes; its lines are not counted`:
  - a function whose parameter list closes on a later line than it opens
    (`f:{[a;` / `b]`). The rewriter looked for the body on the first line of
    the definition.
  - a function with a statement that starts with a string (`"n=",string x`),
    or whose body is one string. The scanners read text with the quotes
    blanked, so the statement was placed after its string and the body with
    probes did not compile.
  - a function with an empty body (`{[x]}`) has no statement to measure. It
    is counted by its entries and left out of `statementFunctionsEligible`,
    like a projection; it made `-cov-lines-min` refuse the run as partly
    instrumented.
- A function whose lambda opens on the line below its name (`f:` / ` {[x]
  ...}`) is listed by the source inventory. Coverage did not report it at all
  and `resq mutate` made no mutant of it.
- When a body does not compile with its probes, the warning gives q's error.
  A function of roughly a hundred statements or more exceeds q's limit on the
  constants of one function; this is now said, and documented as a limit.
- Mocks that overlap are undone in the reverse of the order they were made.
  A member mocked after its namespace (`` `.cfg mock ... `` then
  `` `.cfg.port mock 2 ``) was saved from the mocked namespace and written
  back last, so the rest of the suite saw the mock's value. A mock that
  signals for a member of a plain dictionary no longer deletes that key
  afterwards.
- A sandbox released at the end of an embedded run keeps the null entry of a
  namespace. Without it the first variable a later run defined there made
  the namespace a typed dictionary, for which q's `tables` signals `'type`.
- What a suite changes in the q process is put back before the next suite,
  for every `.z` name a program may assign and every session setting q
  reports back. The lists were shorter than what q offers: `.z.ac`, `.z.pm`,
  `.z.pq`, `.z.pd`, `.z.ex` and `.z.ey`, and the settings `\C`, `\e`, `\g`,
  `\o`, `\s`, `\T`, `\W` and `\z`, stayed as one test file left them for the
  next file and for the host of an embedded run. A port a suite leaves
  listening still fails the run, and is now closed for the suites after it.
  A handler or setting that cannot be put back is a cleanup error instead of
  a silent difference. After an embedded run only a name that holds
  something else is written or removed.

## [2.5.0] - 2026-11-30 - Coverage, Verdicts and Settings

resQ 2.5.0 repairs coverage for source as teams write it, closes the ways a
run could pass without checking what it was asked to, and declares each run
setting once. It adds optional fields to the reports and keeps the 2.x DSL,
the report-v2 contract and identity v3. The entries below cover the work that
carries a changelog entry; the [release notes](docs/RELEASE_NOTES_2_5_0.md)
also summarise the other changes since 2.4.1 from the commit history.

### Added

- `mutation-report.json` says what the mutants were made from: `vcs` (the
  commit, the branch and whether a tracked file differed from it) and
  `sources` (the SHA-256 of each mutated source file), both taken before any
  mutant runs. A reader such as Atlas can tie a survivor to the commit and
  the bytes it came from without a receipt written beside the report. The
  report stays schema version 1.
- `docs/TEAM_CHEATSHEET.md`: resQ on one page for a team, with the five
  commands that matter, the exit codes and a three-step CI recipe, each
  checked on the bundled quickstart.
- `run.vcs` says what kind of difference a dirty tree had and where the
  report's paths start: `trackedDirty` (a tracked file differed from the
  commit), `untrackedSources` (q files git neither tracks nor ignores) and
  `pathBase` (the project directory's path below the top of the repository).
  `dirty` is unchanged and still counts an untracked file, so a report
  directory an earlier job step left in the checkout made the next run look
  modified; a reader such as Atlas can now see that the q source was the
  commit's. `mutation-report.json` gains `vcs.trackedDirty` and
  `vcs.pathBase`. The fields are additions to report schema 2;
  `manifest.revision` is unchanged.
- CI runs the q suite on a hosted runner under [peachq](https://peachq.org),
  an open source q that needs no kdb+ licence (contributed by Ryan Hamilton,
  #4). Until a licensed runner is enabled it is the only job that runs q
  code. It is advisory: `continue-on-error` keeps a difference between the
  engines from failing the commit, and `.github/peachq-quarantine.json`
  lists the 19 tests that differ under peachq today, with the reason for
  each. See [CI](docs/CI.md#the-q-suite-without-a-licence-the-peachq-job).
- `tests/contracts/quickstart-coverage.json` also records the hits of every
  function of the bundled quickstart and its mutation outcomes. The suite
  (`tests/test_quickstart_contract.q`) and `tools/verify_coverage_contract.py`
  compare a run with it, so a change that stops measuring a function fails a
  check; before, the figures were compared at release time only.
  `tools/quickstart_contract.py --record` rewrites the contract.
- A coverage run names the functions of the files it loaded that it could
  not measure, on the console and as a `coverage` warning in the report's
  `diagnostics`, with the reason for each: the name holds a value that is not
  a function, the function in memory is not the one the file defines, the
  name is not defined after the load, or the statements could not be
  rewritten. Such a function counted as not covered and nothing said it had
  never been measured.
- The coverage differential builds its functions in five source layouts
  (spaces, tabs, blanks ending a line, blank lines, CRLF) and requires every
  corpus case and every seed to be instrumented. It used to accept a third of
  the seeds being left unmeasured, and a function that is not measured behaves
  the same before and after.

### Changed

- `lib/settings.q` declares each setting of a run once: the global that
  holds it, whether `resq.json` and `.resq.run` may set it, whether an
  isolated child takes it from the file or from its parent, the option that
  forwards it, and its name in the report. The config applier, the embedded
  API's option list, the arguments of an isolated child, the report's
  `run.config` and the settings restored after each test are read from that
  table. They were six lists kept in step by hand. Across 10,216 generated
  command lines and 3,462 `resq.json` documents the settings applied are the
  same as before, apart from the fixes listed below.

### Fixed

- Coverage measured no function that had a tab-indented line or blanks at the
  end of a line. q changes a tab that opens a line to a space and drops the
  blanks that end one when it loads a script, and a check added after 2.4.1
  compared that text with the file's own characters. Such a function was
  reported with 0 hits and `function_wrapper_unavailable`, without a
  warning: the bundled quickstart fell from 70% to 50% function coverage.
  Mutation set the same functions' mutants aside as `unmatched`. Both now
  read the file's text the way q loaded it.
- `resq cover` and `resq discover` failed with `'type` when a source
  directory held a q file with no function, such as a file of table schemas
  or settings.
- A named projection or composition (`inc:add[1;]`) counted as a function
  whose statements could not be instrumented, so `-cov-lines-min` refused
  every run that loaded one. It has entries to count and no statements of its
  own: `statementEligible` is false for it and it is left out of
  `statementFunctionsEligible`. A projection whose bound argument is an
  expression (`add[1 + 1;]`), or whose base is an inline lambda under `\d`,
  never matched its source and stayed at 0 hits; both are measured.
- A function that recursed through an iterator (`.z.s each x`) was treated as
  one that inspects its own frame and reported with 0 hits. It is measured in
  full. A function that does hand out its frame (`value .z.s`) keeps its
  original definition and now has its entries counted through a wrapper that
  calls the original object.
- A source file loaded by a test and then again by another source's own `\l`
  lost its wrappers: its functions were reported with 0 hits however often
  they were called. Such a file is instrumented again.
- A comment after an argument of `$[...]` put the next condition's branch site
  inside the comment, and the function lost all its statement and branch
  probes (`rewrite_rejected`).
- `-last-failed -isolate` exited 0 without running a file that had timed out,
  been killed or failed to load in the previous run: no test of such a file
  has a result, so nothing selected it. The rerun state records these files
  (`failedFiles`), and `-last-failed` runs every test of them, isolated or in
  process, until a run that has the file in scope sees it finish.
- A path given on the command line that is not a `.q` file, and a test file
  that a directory lists and that cannot be opened, were skipped without a
  word. Each is reported as incomplete discovery: a warning, and an error
  with exit code 4 under `-strict`.
- A test that called `.tst.applyConfig`, or assigned a run setting, changed
  it for the rest of the run: `-strict` switched off this way let every later
  test pass without an assertion. The settings the run started with are put
  back after each test.
- An option given to a command that does not read it was accepted and
  ignored, gates included: `resq test -mutation-min 100`, and
  `resq mutate -cov-min 100 -snapshot-gate -junit`, which wrote no JUnit
  file. Each is now a `CLI ERROR` naming the commands the option applies to.
- `resq mutate` exited 0 when a plugin ended q before any mutant ran. The
  launcher's premature-exit guard covers mutation.
- A test of the quarantine policy read the policy of the run it was part of,
  so the suite failed when started with `-quarantine-non-blocking`.
- A gate or a report switch set in `resq.json` was applied a second time
  inside every isolated child: `passOnly` made each child report nothing, and
  `snapshotGate` and `benchmarkGate` judged one file's share, so
  `resq test -isolate` exited 1 on passing tests and `resq mutate` ended with
  "no test file passes on its own". A child now takes the settings of the
  whole run from its parent and reads from `resq.json` only how tests are
  found and run.
- `resq.json` and the command line were each checked alone. `lastFailed` in
  the file with `-failed-first` ran as `-last-failed`; `shardCount` in the
  file with `-shard-index 2` was refused as if the count were 1, and with
  `-report-profile results` it was accepted. The settings in force are
  checked together.
- The report's `run.config` left out `coverageStatements`,
  `coverageBranches` and `annotationEnabled`.
- An integer option given as 9223372036854775807, q's infinity, was accepted
  and then refused by each isolated child. It is refused on the command line.
- `resq cover` measures code a test file loads through a loader of its own
  (a function that calls `system "l ..."`, as team codebases do). Only
  `\l`, `system "l ..."` in the test file and `.utl.require` were watched,
  so such code was listed from `--source` with no hits, called or not. Once
  the test files have loaded, every `--source` file that memory holds as the
  file defines it, and that was not instrumented on the way in, is
  instrumented. A stub a test defines under a source function's name does
  not count.
- `resq cover` keeps counting a function after a second test file loads its
  source again. Each test file has a sandbox namespace of its own, and q keeps
  the namespace in a compiled function, so the reloaded definition was not
  the one resQ had wrapped: it was taken for a stub, left unwrapped, and the
  run reported `Coverage: 0% functions` for code its passing tests called.
  The same source text compiled in another namespace is now a reload.
- Statement and branch probes go into a function in the namespace the
  function was compiled in. They went in at the root for a function named
  with a leading dot, so `.desk.reprice` loaded by a test file no longer
  found that file's `trade`, and a test that passed without `-cov-statements`
  ended in `'trade` with it. The rewrite is now refused when it would move a
  function to another namespace.
- A coverage context for a `shouldEach` row names its parent test in `testId`,
  as the report does. It named the case since `-last-failed` began to select
  rows by case, so `tools/validate_coverage.py` rejected the `coverage.json`
  of any run with a `shouldEach` table and `-cov-contexts`.
- Reports of `resq cover` without `-cov-statements`, or without
  `-cov-branches`, pass `tools/validate_report.py` and
  `tools/validate_coverage.py`, and their shards merge with `resq-merge`. The
  validators took a gate with a positive denominator for measurable and knew
  the function-level fallback reasons only. A gate is measurable when its
  mode was on; a site can also say `branch_mode_disabled`,
  `invalid_parameters`, `unowned_condition`, `empty_condition` or
  `lambda_rewrite_rejected`, which `resq-coverage-v2.schema.json` now lists.
- `generatedAt` in `mutation-report.json` and in the self-coverage artifact is
  UTC. It was local time with a `Z` suffix.

### Documentation

- The cheatsheet and the CI guide say to list the report directory in
  `.gitignore`: reports one job step leaves in the checkout are untracked
  files to the next, whose report then records `run.vcs.dirty`.
- `docs/IDENTITY.md` says what `repoRelativeFile` is relative to: the project
  directory, which can be a subdirectory of a git repository.

## [2.4.1] - 2026-11-25 - Loader and Process Fixes

resQ 2.4.1 finishes the follow-ups to the 2.4.0 audit and fixes what a
measurement of resQ's q-source scanners against q's own tokenizer found over
3,240 distinct q files. It keeps the 2.x DSL, the report-v2 contract and
identity v3. See [the release notes](docs/RELEASE_NOTES_2_4_1.md).

### Changed

- `resq mutate -isolateWorkers N` runs its baseline and its mutants through
  the worker pool `-isolate` uses: the next child starts as soon as one
  ends. They ran in groups of N, each group waiting for its slowest child.
  A small project with one slow test file went from 9.8 s to 8.0 s on four
  workers, with the same report. Where `sleep` takes no fractions they still
  run in groups. Each test file's baseline time is now its own, not its
  group's.

### Fixed

- A test file's multi-line string keeps its text. The loader read each line on
  its own, so the lines that continue a string looked like code: resQ words in
  them were rewritten (`should[x]` became `.tst.shouldEntry[2][x]`, `a musteq
  b` became `.tst.dsl.musteq[a;] b`), a bracket in them made the statements
  after the string run as one (TorQ's usage texts), and `it: x` in one made
  `it` look like a name the file defines. The loader now reads the lines as
  one text. Over a 3,240-file corpus its statements now match q's on every
  file q accepts in full.
- `resq mutate` no longer skips a function whose definition is followed by a
  tab: `f:{x+1}<tab>/ note` and `g:{x+2}<tab>` were left out, because q's
  `trim` takes spaces only. KX's `e/c.q` and TorQ's settings are written so.
  The watch-mode dependency graph judged a load inside such a function as a
  load of the file itself.
- `resq mutate` no longer stops finding functions at a `k)` line: the `)` of
  the prefix counted as a closing bracket, so every function after the line
  looked nested and was left out (13 of 15 in KX's `csvutil.q`). A `k)`
  statement is now left alone, as k code is not something q mutators can
  change; the watch-mode dependency graph reads past it correctly too.
- A property test shrinks the cells of a generated table
  (`.resq.gen.table`) as far as its other inputs: each cell was offered only
  its first shrink, and shrinking gave up on the cell when that one passed.
- `.tst.describe` is resQ's `desc`. It was q's `desc` (sort descending):
  `desc` is a q keyword, so `describe:desc` in the `.tst` namespace bound
  q's. The root `describe` was right.
- `resq discover` and coverage list only the functions a file defines. The
  scanner they share had a lexer of its own that knew no block comments, and
  took any `name:{` for a function: a function that was commented out, and a
  value computed by a lambda (`x:{...} getenv y`, `x:{...}[]`), and a
  helper defined inside a `desc` block or a lambda kept by index
  (`asserts[`m]:{...}`) were listed and counted in the function coverage
  denominator, and a `system "d .x"` inside such a block moved every later
  function to `.x`. It now reads the file as the rest of resQ does.
- A system command continued on the next line is one command, as q reads
  it: `\t a:select ... from trade` followed by an indented ` where ...` (as
  in KX's TAQ scripts). The loader ended the command at its first line and
  ran the rest on its own.
- A test-file line that starts with `:` is loaded as written. The loader
  passed source lines through a path helper that drops a leading `:` (as
  from a file handle): `:x` became `x`, `::` disappeared, and every offset
  after such a line in the DSL scope analysis was one off.
- The dependency graph (`deps.q`) reads `\l dep.q / note` as a load of
  `dep.q`. It kept the comment as part of the path, as the loader did before
  2.4.0, and so pointed at a file that does not exist.
- `-last-failed` runs the whole selection, and says so, when none of the
  tests that failed last time is in it. It ran nothing, printed "No tests
  ran" and exited 1, so `resq test tests/test_b.q -last-failed` failed
  whenever last run's failures were in another file. Under `-isolate` the
  parent decides from the files the failures were in.
- The release gate's first step checks each launcher's syntax with the shell
  it names. It ran `bash -n bin/resq bin/qspec bin/resq-merge`, which checks
  only `bin/resq`; the gate's static step already checked all three.
- A test file whose last test ran an `-isolate` run was sometimes reported,
  when itself run isolated, for leaving background processes behind. The
  process was the `sleep` of the inner run's output watch, which was left
  running for up to 0.2 s when the watch was stopped; the watch now stops
  it. The warning now names what was left (`left background processes
  running (sleep 600)`).
- Ctrl+C, or another signal, prints only `resQ: interrupted. ...`, however
  early it comes. In the first half-second it printed q's trace of the
  library load it cut short, `CRITICAL LOAD ERROR ... stop` for the test
  file being loaded, `Framework phase 'loadTests' failed: stop`, or the
  failure diff of a test whose child process the signal had also stopped;
  and when q, busy in a system call, did not stop within its second, the
  launcher killed it and nothing was printed at all. Until resQ has loaded,
  the launcher now stops q at once.
- An isolated child's output watch ends when the shell that started it has
  gone, and a pool wrapper stopped by a signal stops its watch. A wrapper
  that ended any other way left the watch checking a deleted file every
  0.2 s for ever: fourteen such loops from release-gate stress runs were
  still going a day later. The hostile-environment audit now fails when
  any process of a signalled run outlives it.

## [2.4.0] - 2026-11-24 - Audit Hardening

resQ 2.4.0 fixes every finding of a full audit of 2.3.0 that could change a
verdict, lose a result or leave a process behind, and a few found while
fixing them. It keeps the 2.x DSL, the report-v2 contract and identity v3.
Some gates that were silently off now apply, so a run that was green can
fail: see "Runs that can now fail" in
[the release notes](docs/RELEASE_NOTES_2_4_0.md).

### Fixed

- A comment that starts at column 1 inside a test block no longer fails the
  file when it mentions an assertion or `mock` (a commented-out
  `/    r musteq 3;`, or `/ TODO: mock the feed`). qspec loads such files.
- resQ's own suite passes under `-random-order`. Ten tests checked what an
  earlier suite or test had left (retry and hook counts, `afterAll`, `alt`
  hooks, a temporary file, a leaked handle, a fixture registered by another
  test, a loaded database, coverage state, a loaded reporter); each is now
  self-contained or runs its pair in a child resQ where declaration order
  holds. The release gate's isolated run of the suite is in random order,
  with a seed that changes each release.
- `-random-order -seed N` gives the same order wherever the project is checked
  out. The order of suites and tests was keyed on each file's absolute path,
  so a seed printed by CI replayed another order on a laptop. Orders for a
  given seed differ from 2.3.0's.
- A directory fixture no longer loads the project directory as a database.
  After the fixture, resQ reloads the database it displaced, and decided
  whether there was one with a check that always said yes (the directory and
  table names were joined right to left, and `"/"` is a directory). Whenever
  the test's namespace held an in-memory table, it ran `\l` on the current
  directory, which loads the q scripts found there. The check now looks for
  the tables on disk, splayed or partitioned.
- `.gitignore` covers every report resQ writes by default
  (`test-results.junit.xml`, `test-results.xunit.xml`,
  `snapshot-manifest.json`, `mutation-report.json`), and lists each entry
  once.
- A qspec suite may keep helpers in `.tst` under names resQ does not use.
  Loading copied all 52 `.resq` names into `.tst` (unused there), and a
  suite's own `.tst.color` or `.tst.state` then failed as a clash with a
  "resQ internal". Seven unused functions and two duplicate definitions are
  gone too.
- CI's syntax check of the launchers checked only `bin/resq`:
  `bash -n a b c` takes `b` and `c` as arguments. Each launcher is checked on
  its own, in CI and in `tools/verify_static.py`.
- Documentation: the README's commands use the launcher (`resq ...`) and
  work from any directory, where `q resq.q ...` worked only inside the resQ
  checkout; `QBIN`, the `.resq/` state directory and q's own single-letter
  options are described; the exit-code tables include a run whose files
  declare no tests and the launcher's 127, and the CI guide has its own; and
  the troubleshooting guide says how to call an application function named
  like a resQ word (`after 1`, not `after[1]`).
- `-ff -exit` stops at the first failure as `-ff` does: cleanup runs and the
  reports are written. It ended q on the spot, with no report, and the
  launcher reported a premature exit. The README, troubleshooting guide and
  reference described `-ff` the wrong way round (that without `-exit` it
  runs the remaining tests).
- resQ no longer draws from q's random stream: a temporary file's name and
  the rows a huge-table diff samples took a random number each, which moved
  the sequence a test that had seeded q (`\S 42`) went on to see.
- An isolated file that had to be killed at its timeout is no longer also
  reported as having "left background processes running". The killed child
  is a zombie for a moment, and the check took it for a live process.
- A run whose launcher is killed outright (SIGKILL, the OOM killer) stops.
  q runs in a session of its own and was told nothing: it ran on to the end
  with its isolated children, and the launcher's guard directory stayed in
  `TMPDIR` for good. q now notices the launcher is gone, stops its children,
  writes no report or state, removes the guard directory and exits 137; and
  each launcher removes guard directories whose processes are all gone.
- A run in a git checkout no longer rewrites `.git/index`. Reading the
  commit for the report ran `git status`, which refreshes the index and
  writes it back, racing an editor's own git.
- JUnit: two files that each hold a suite and a test of the same names gave
  testcases with the same `classname` and `name`, which is all a CI server
  tells tests apart by; those testcases now carry the file in their
  classname (`pricing (a/test_x)`), and no other testcase changes. A file
  that failed to load is named from the run's directory, not by its absolute
  path. A report of no tests has `tests="0"` and the other counts on its
  root element.
- The benchmark table is printed on a run that failed too; it was shown only
  when every test passed. `benchPrint` shows figures under 100 microseconds
  with decimals instead of rounding them to `0us`. No colour is written when
  `TERM=dumb`. `-desc` with `-json` or `-junit` says that it writes no report.
- Property tests shrink inputs given as a dictionary of generators, which is
  how `vars` is usually written. Only the first simplification of each field
  was tried; for a list field that is its shortest form, which usually
  passes, so the "minimal" input reported was the original one. A failing
  list of 19 numbers whose length was the problem now shrinks to `0 0 0 0 0`.
  Short lists also try each one-item-shorter form, and a bounded number
  shrinks toward zero, as the guide says, where it went to its lower bound.
- `skill/SKILL.md`, the guide AI assistants follow, covers `shouldEach`, the
  `.resq.gen` generators and how to keep failures shrinkable, `-isolateWorkers`,
  `-last-failed`, `-benchmark-baseline` and `-cov-contexts`, the launcher's exit
  codes, where `resq.json` is read from and that a bad one stops the run, and
  when `.utl.require` is a codebase's own.
- `mustmatchignoringorder` compares plain dictionaries (the same keys and
  values in any order). It signalled `'type` on one.
- resQ says "needs q 4.0 or newer" when it is started on an older q, where
  it used to fail somewhere in the middle of loading.
- A test that starts `q resq.q ...` itself no longer lets that second run
  write into the first run's guard directory, where its "complete" marker
  could stand for a run that had not completed.
- `resq discover -interactive` works through the launcher. It read its
  answers from an input that was closed, so each one was empty, and its
  defaults were paths inside the resQ checkout. It now reads the terminal or
  piped answers, defaults to `src` and `tests`, and names a path that is not
  there.
- A run started below the project root reads the project's `resq.json`. The
  file was read only from the directory resQ is started in, so the same suite
  was strict from the root and not from `tests/`, without a word. resQ now
  reads the nearest `resq.json` from the start directory up to the top of the
  checkout. When that file is further up, its directory is the project
  directory: the file's own paths, `.resq/` (last-run state, flake history,
  quarantine manifest), the default snapshot directories and test IDs are
  relative to it, so `-last-failed` and the flake history are the same from
  anywhere in the project, and resQ says which file it read. Paths typed on
  the command line, and the default report directory, stay relative to where
  resQ was started.
- Command-line mistakes that ended in a q error are named in one line: a
  single-letter option q does not know (`-x`, also after `-args`), q not
  found (`QBIN` or `PATH`), a `-plugin` file that is not there, an empty path
  (`resq test "$UNSET"` tested `tests/` instead). `-isolateTimeout` and
  `-isolateWorkers` without `-isolate` give a warning. `resq --help | head`
  no longer prints a broken-pipe trace, and `-q` may be given.
- `resq watch` with no path works (it died with `'type`), a watch path that
  does not exist is refused instead of being watched for ever, and watch and
  `resq mutate` no longer die with `'type` where `stat` gives whole seconds
  only or is missing (macOS, busybox).
- State problems are said on the console, once and in one line: a corrupt
  last-run or flake-history file that is ignored, state that cannot be
  written, a history that is locked. They reached only the JSON report's
  diagnostics. A project directory that cannot be written to printed
  `mkdir: ... Permission denied` and a warning twice a run; it is now one
  line that says what is not saved and how to point the state elsewhere.
- A statement that signals while a test file loads is reported with its
  line: `test_x.q near line 8: undefinedThing (near line 8: b: a + ...)`.
  Only a syntax error had one, and a line inside a block comment could be
  blamed instead of the real one. Under `-strict` such a file is no longer
  reported a second time as a file that "loaded but added no tests".
- After a property test whose generator signalled, every later failure in
  the run came without its diff. The property runner turns the diff off while
  it runs and now turns it back on however it ends.
- When q dies in the middle of an in-process run (out of memory under `-w`,
  a crash, an `exit` in a test), the launcher says which test was running and
  in which file. It said only that q had exited, or nothing at all.
- A value that no longer matches its snapshot (`mustmatchs`, `mustmatchst`)
  is a failed assertion with the difference in its message, in every report.
  It was an error with a backtrace into resQ, the difference was printed to
  the console only, and the assertions after it did not run.
- A float that q's display precision cannot say exactly is shown with the
  fewest digits that read back to the same number, `0.30000000000000004`,
  where it was shown with its serialized bytes, `0.3[ipc=0100...]`.
- A null in a failure message is written as its literal: `Got 1 0N 3 —
  expected 1 2 3` and `Got 0Ni — expected 5`, where it read `Got 1  3` and
  `Got  — expected 5 (diff: )`.
- The flake history no longer slows every run down as it grows. It holds
  every observation in the window for every known test, and each run parsed,
  rebuilt and rewrote all of it: with 9,000 tests (25.7 MB) a run of one file
  took 1.75 s instead of 0.24 s. The same document is now laid out one test
  to a line, and a run parses only the entries it has something to say about:
  that run takes 0.40 s. Schema, keys and file name are unchanged, and a
  history in the old layout is converted the first time it is saved.
- A flake-history lock that a killed run left behind is reclaimed. It was
  kept as long as its PID was running, and in a container that PID is running
  again in the next one, as another process: every run then waited five
  seconds and saved no evidence, without a word on the console. A lock is now
  also stale when the process with its PID is not the one that took it, or
  when it is more than two minutes old; and a run that cannot save says so.
- A run of some of the test files no longer wears away what is known about
  the others. A complete run of one file aged the flake history of every test
  it had not seen, so 21 such runs erased it, and one such run emptied the
  failed list, so `-last-failed` forgot a test that still failed. Watch mode
  did both on every rerun. State entries now record their test file, and a
  run speaks only for the files it looked at and for files that are gone.
- `-isolateWorkers N` keeps N files running. (A check that landed between
  a child's end and its wrapper writing the exit code reported "exited with
  unexpected code -1"; the pool now waits for the wrapper.) It ran fixed groups of N and
  waited for the slowest file of each before starting the next: sixteen files,
  four of them slow, took 13.2 s on four workers and now take 5.2 s. Output is
  still in file order and identical to before. (`resq mutate` still runs its
  mutants in groups.)
- The output of an isolated test file no longer fills the disk. It went to a
  scratch file with no limit: a test that printed in a loop wrote 6.3 GB in
  four seconds, with the default 300 seconds to go and, by default, on `/tmp`.
  The file is now cut down while the child runs. Its start and its end are
  kept, which is all a report ever showed, and the report says that output in
  between was dropped. Such a file is also reported as a timeout again; it
  was shown as "exited 137" because the supervisor's own line was no longer
  among what was read back.
- A run that is told to stop (Ctrl+C, SIGTERM, a closed terminal) stops.
  q does not stop at a signal while it is busy, so in the second before the
  launcher killed it an isolated run started its next batch of children, and
  any run went on to write a report and state files: a "timeout" after two
  seconds, an `error` observation in the flake history, a failed entry for
  `-last-failed`. The launcher now tells the run first. It starts nothing
  new, writes no report and no state, prints `resQ: interrupted.` and leaves
  with the signal's status; `resq mutate` and `resq watch` do the same, and
  watch no longer prints an error trace on Ctrl+C. This holds also when the
  signal reaches q while it runs its own code rather than waiting: q's
  `'stop` error used to end such a run with a trace (rarely: 1 of 140
  signals in a stress test under `-isolate`, and once in the release gate).
- On a machine without `setsid` and `pkill`, an interrupted `-isolate` run
  left its children running. The launcher now signals every process below q.
- `resq watch`, `resq mutate <dir>`, `resq discover` and coverage no longer
  follow a symbolic link to a directory when they look for source files, as
  test discovery already did not. A link that points at an ancestor
  (`ln -s .. src/loop`) ended watch and mutate with "Too many levels of
  symbolic links".
- `-isolate` treats a test file that declares no tests as an in-process run
  does: a warning, and a failure under `-strict`. A helper file that matches
  the test pattern (or an empty `desc`) was reported as "PROCESS ERROR ...
  refusing inconsistent success" and failed isolated runs of suites that pass
  without `-isolate`.
- More of what a suite changes is put back for the next one: a namespace
  member it deleted, every message handler it set (only `.z.ts` was watched,
  and it was "restored" to an identity function when it had not been set), the
  timer, the display precision and the console size. Each is reported.
- Mocking a view is refused with a message. A view (`name::expression`)
  mocked like a variable was "restored" as a plain value: for the rest of the
  run it no longer followed the variables it was defined on.
- A mock installed in `beforeAll` lasts for the whole suite. Mocks are
  undone after each test, and that included the suite's: from the second test
  on the real dependency ran. The suite's mocks are now put back after each
  test and undone after `afterAll`.
- A report with a float property test passes resQ's own validation. When
  the failing inputs of a `holds` test included an infinity, the whole list
  was replaced by one envelope object, so the report no longer had one failed
  input per failure, and `validate_report`, the converters, ingestion and
  `resq-merge` refused it, also for a run that passed. Only the items JSON
  cannot hold are put in the envelope now; the list keeps its length.
- JSON reports hold numbers in full. They were written at q's display
  precision, 7 digits by default, so a parameter `1234567.891` was recorded as
  `1234568`, and a `\P 3` in test or application code coarsened every number
  in the report. All JSON output now uses 17 significant digits, which
  identify every double. A value such as `0.1` therefore reads
  `0.10000000000000001`.
- A run that dies does not leave the previous run's report behind. After a
  green run, a run in which a test called `exit`, or whose JSON reporter
  failed, exited 1 but left the earlier, green `test-results.json` and JUnit
  file in `-outDir`. The reports a run is going to write are now removed when
  it starts.
- `resq discover` follows `system "d .ns"`. It only followed `\d .ns`, so
  a source file that enters its namespace the other way had its functions
  recorded without the namespace and matched no test: resQ's own example
  project, and the command in the README, reported 0% for every directory.
- `resq discover` fails on a path that does not exist (it printed "Files
  found: 0" and exited 0) and requires its two paths (with none it analysed
  the example bundled with resQ and wrote the report into the caller's
  directory).
- `-isolate` and `resq mutate` no longer need `timeout --verbose`. They
  refused to run where `timeout` lacks that option (GNU coreutils before 8.29,
  as on RHEL 7, and busybox), with a message that asked for "-k support". The
  option is used when present; otherwise exit status 124 is taken as the
  timeout.
- The Python tools that read reports work on Python 3.8 to 3.10. Report
  validation, the converters, ingestion and `resq-merge` refused every valid
  report there ("Invalid isoformat string"), because timestamps carry
  nanoseconds and `datetime.fromisoformat` takes those only from 3.11. The
  message blamed the report. The documented requirement is now "Python 3.8 or
  newer".
- `-noquit` and `"exit": false` no longer turn a failing run green. Through
  the launcher q has no input, so without the `exit` call it ended with status
  0 whatever the tests did, and one committed config key disabled CI. The
  launcher now returns the run's verdict either way. Started directly as
  `q resq.q ... -noquit`, q stays open as before.
- A `resq.json` that cannot be applied as written stops the run with
  `CONFIG ERROR` and exit 1. It was a warning: the affected key kept its
  default and the run went on, so `{"strict": true,}` (a trailing comma), a
  misspelled key or a value of the wrong type silently removed `strict` and
  every configured gate. `"fmt": "yaml"` is now rejected (it produced no
  report and no message), and `"fmt": 5`, `"shardUnit": 5` and
  `"reportProfile": true` give a message where they gave a raw q error.
- Tests no longer disappear from a run without a word. An empty test file
  was skipped silently, also under `-strict`; it now gets the warning and the
  `-strict` failure that a file without tests gets. A test file that has gone
  between discovery and loading printed an error and left the run green; it
  is now a load error. A `should` written inside another test's body is never
  run by the runner; the run audit now says which tests do that. (It is not
  refused: code that builds an expectation to run it by hand looks the same.)
- A test file that replaces a resQ function by accident fails by name. A
  helper called `.tst.toString` (qspec-era suites keep helpers in `.tst`)
  ended the whole run with a raw `'type` and no report, because the code that
  reports errors used the function it had replaced. The definition is put
  back before anything is reported, the file fails with "redefines resQ
  internal ...", and the other files run. A native suite that replaces an
  internal on purpose, and still loads, is left alone as before.
- `resq-merge` writes consistent branch coverage. Each branch site is
  recorded under its file and under its function; after adding up the edges
  of several shards only the file copy got new totals, so a merged coverage
  file with real branch data failed its own validation. The gate had not seen
  this because its coverage fixture loaded its source in the one way coverage
  did not see (fixed above) and measured nothing; it now refuses to compare
  empty coverage.
- A repeated test description no longer stops the run. Two tests with the
  same description in one suite share an identity, and resQ refused the whole
  run, every file included, with a message that named only a hash. qspec runs
  such a suite. The later declaration is now reported as "same name (2)", with
  a warning that names the file, suite and line. Where an identity still
  clashes (two suites with the same title and test in one file), the error
  names the tests.
- `.tst.musteq[actual;expected]` and the other explicit assertion spellings
  exist. resQ's own error message, the troubleshooting guide and the API
  reference recommend them, but only `.tst.mustmatchs` and `.tst.mustmatchst`
  were defined.
- `-mutation-min` no longer passes on the few mutants that could be
  assessed. The score leaves unassessed mutants out, so one killed mutant out
  of twelve, with eleven not assessed, read "100.0%" and passed any minimum.
  For the gate, unassessed mutants now count as undetected, and the message
  says so.
- `resq mutate` no longer counts a child killed from outside as a detection.
  Exit 137 (SIGKILL) was read as "timed out", which counts as detected, so an
  out-of-memory killer could turn a 25% score into 100%. Only resQ's own
  timeout counts; anything else is retried and then not assessed.
- `resq mutate -since REV` reads the changed lines when git is configured
  with an external diff program. It saw no hunks, printed "Nothing to
  mutate" and exited 0, which also passed `-mutation-min`.
- A quarantine entry with an empty `expiresAt` no longer quarantines for
  ever. The proposal file suggests entries with empty owner, reason, issue and
  expiry; pasted into the manifest unfinished, they were accepted and never
  expired. A manifest with such an entry is now invalid, with a console
  warning, and its quarantines do not apply.
- `resq -v` prints the version, as the help says. It failed with q's
  `'v invalid`.
- `mustmatchs`, `mustmatchst` and `mustbench` count as assertions. A test
  whose only check was a snapshot comparison passed without `-strict` under
  "tests that asserted nothing" and failed with `-strict`, which the snapshot
  guide recommends.
- `-snapshot-audit` and `-snapshot-gate` work in a project that has no
  snapshots yet. They failed with "Framework phase 'snapshotAudit' failed:
  type".
- The console report prints why the snapshot gate failed. It crashed on that
  line ("REPORTER_FAILURE: text: type"), so neither the reason nor the verdict
  appeared.
- `-benchmark-baseline` accepts a relative path. The documented command
  stopped the run before any test loaded ("Framework phase 'initRun' failed:
  .tst.app.baseDir"); only an absolute path worked.
- State written by another q runtime no longer costs the quarantine manifest.
  In a workspace used by both q 4.0 and q 4.1, one run under the other build
  renamed `.resq/quarantine.json` to a `.bak` file without a console message,
  and every later run failed. The manifest is now never moved, and it is no
  longer tied to the q build: test IDs are the same under every runtime, so
  one committed manifest applies under q 4.0 and q 4.1 alike, and
  `tools/update_quarantine.py` adds proposals from either. Only a manifest for
  another test-ID algorithm or value codec is ignored, where it is, with a
  warning. Flake history and
  last-run state are archived under a name that says which runtime wrote them
  (one archive per runtime, where a new time-stamped file used to be left on
  every switch), and each runtime takes up its own copy again.
- A hangup stops the run. `bin/resq` trapped only INT and TERM, and q runs in
  its own session, so closing the terminal or SSH session killed the launcher
  and left q and every child running. HUP and QUIT are now handled like TERM
  (exit 129 and 131).
- `bin/qspec --junit`, `--xunit` and `--xml` pass signals on. They ran the
  launcher as a child without forwarding anything: a TERM ended the wrapper
  and left the run alive.
- JUnit, xUnit and JSON reports stay well-formed whatever bytes a suite
  contains. A single byte that is not UTF-8 (a test name in a Latin-1 source
  file, a compared value, error text, an environment variable, captured
  output) made the XML unparseable and the JSON non-UTF-8, also on a passing
  run. Such a byte is now written as `\xNN`, and the two code points XML does
  not allow as `\uFFFE` and `\uFFFF`.
- The JSON report is valid whatever values a test uses. A parameter that was
  a dictionary with char keys (`"BS"!1 -1`) was written as `{""B"":1}`, which
  no parser accepts, on a run that passed. String or list keys made the JSON
  reporter fail instead: every test passed, the run exited 1, and no JSON was
  written. Such a dictionary is now recorded in the canonical value envelope.
- resQ's start-up no longer leaves `config`, `args` and
  `textReporterLoaded` in the root namespace. An application that sets
  `config` only when it is undefined took resQ's settings dictionary.
- A codebase with its own `.utl` namespace no longer breaks resQ, and resQ
  no longer replaces its definitions. resQ kept 25 helpers and state variables
  in `.utl` (`isDir`, `isFile`, `normalizePath`, `shellQuote`, `loaded`,
  `DEBUG`, ...). An application that defined the same names stopped the run
  with "Framework phase 'loadTests' failed: type" and no reports, or stopped
  resQ from starting when its `.utl` was loaded from `q.q`. resQ's helpers now
  live in `.resq.util` and its state in `.resq`; nothing is read from `.utl`.
  The old `.utl.<name>` spellings are still offered where the name is free.
  Debug tracing is `.resq.DEBUG` (or `-debug`); `.utl.DEBUG` is no longer read.
- Coverage sees source loaded with `system "l src/x.q"`. A test file that
  loaded its source that way was reported at 0%, because only `\l` and the
  computed form `system "l ", path` were instrumented.
- `coverageFunctionMin`, `coverageLineMin` and `coverageCompletenessMin` in
  `resq.json` are enforced under `resq test`. They were stored and never
  checked unless coverage was switched on some other way, so a configured gate
  could be off without a word. A positive threshold now turns coverage on, and
  the line and completeness thresholds turn statement coverage on, as their
  command-line flags do.
- `.utl.require` fails when the file cannot be loaded. It printed a warning
  and carried on, so a test file could run without the code it asked for and
  pass. It now signals as `\l` does, which makes it a load error for the test
  file (exit 4). A path that starts with `./` or `../` was skipped without a
  word and is now loaded. A resQ module that fails to load stops resQ.
- An assertion counts wherever it runs. One that failed in `after` was
  printed and ignored; it now fails its test ("In after: ..."). One that
  failed in `afterAll` or `beforeAll` is the hook's failure. One that failed
  outside any test, while the file was loading, is a load error for that file
  (exit 4). None of them is blamed on the next test any more.
- `\l src/app.q` in a test file no longer changes directory while the file
  loads. An application that loads its own files by paths relative to the
  project root failed with "No such file"; it now loads as it does under
  plain q. The same holds for `.utl.require` and `.tst.sysl`. Only a path
  that contains whitespace is still loaded from its own directory.
  `\l dep.q / comment` is accepted, as in q.
- A resQ word is the framework's only where it is applied. `it`, `skip`,
  `pending`, `retry`, `before`, `after`, `fixture` and the other non-assertion
  words were replaced wherever they appeared, so a qSQL column named `pending`
  or `retry` broke (`exec max retry from orders` returned a function), and an
  application variable `retry` read in a test became the resQ function, which
  let `retry mustne 0` pass. They are now qualified only in applied form
  (`should[..]{..}`, `before{..}`, `` fixture `name ``); elsewhere q resolves
  them. Assertions and `mock` are unchanged.
- A symbol that contains a resQ word is left alone. `` `:out/after set x ``
  wrote to `out/.tst.dsl.after`, and `` read0 `:data/fixture/trades.csv ``
  looked for `data/.tst.dsl.fixture/trades.csv`.
- Block comments nest, as they do in q. A commented-out region that contained
  a block comment of its own was closed early: the disabled code ran, and the
  code after the region was dropped without a word. Watch mode's load graph
  and `resq discover` read the same structure.

## [2.3.0] - 2026-11-23 - Mutation Testing & Load-Aware Watch

resQ 2.3.0 adds `resq mutate`, makes watch mode re-run the tests that load a
changed file, adds the embedded `.resq.run` API, and fixes loader, isolation
and failure-output defects found on production-style code. It keeps the 2.x
DSL, report-v2 contract and identity v3; the CLI only gains options.

### Added

- `resq mutate <source>`: mutation testing. It plants one small change at a
  time in a named function (an operator, a comparison boundary, a constant, a
  negated condition, a removed statement) and re-runs the tests that call the
  function. A change no test fails on is reported with its file, line and
  column. No source file is edited or copied: each mutant runs in its own
  child process, which loads the tests as usual and then redefines the one
  function in memory, so it works whatever loader the project uses. A kill is
  only reported with proof that the mutant was in place; a function whose
  definition in memory is not the one in the file is reported as not assessed
  rather than guessed at. Options: `-tests`, `-since REV` (only changed
  lines), `file.q:10-40` line ranges, `-mutators`, `-max-mutants`,
  `-mutation-min`, `-isolateWorkers`, and `-json` for `mutation-report.json`.
  In a git checkout the report also lists files that were created, changed or
  deleted while mutants ran, with the mutant responsible: a mutant of code
  that writes files can write to the wrong place. See `docs/MUTATION.md`.
- Public `.resq.run[paths;options]` library API with structured results, per-call
  configuration and temporary history, host-state restoration, and cleanup after
  file-load failures. Fresh-process regressions cover repeated runs, callbacks,
  fixtures, mocks, handles, coverage, invalid calls, and setup failures.
- Workplace qspec migration parity tool: configurable commands and startup
  environments, JUnit/qspec-xUnit testcase inventories, diagnostics, exact
  allowances with stale detection, bounded execution and retained evidence.
  Parity and passing-suite status are reported independently.

- `-root-load` (`rootLoad` in `resq.json`) loads test files into the root
  namespace instead of a per-file sandbox. Applications that return to root
  with `\d .` define their globals there, out of reach of a sandboxed test.
- `-args` ends resQ's own options. What follows is left for the application
  under test (`.resq.appArgs`, `.z.x`) and forwarded to `-isolate` children.
  `bin/qspec` keeps its own flags ahead of it.
- A `-isolate` child that hangs, exits or is killed now names the test that
  was running, and the tests that had finished keep their results: the child
  checkpoints its report while it runs. In a large file the last few finished
  tests may fall after the final checkpoint; the message says how many.

### Changed

- Under `-strict`, `must` fails when its condition is an empty list. "All of no
  items hold" is true, so `must[names like "a*"; ...]` passed when `names` was
  empty, having checked nothing. Without `-strict` it still passes, as it does
  in qspec. The rule is for `must` itself: assertions that compare lists item
  by item (`mustlt`, `mustlike`, ...) and `must` inside `holds` still pass on
  empty data, which is ordinary there. Found while testing `resq mutate`, where
  several assertions of this shape had been passing vacuously.

### Fixed

- Watch mode re-runs every test that loads a changed file. It used to map
  `src/foo.q` to `test_foo.q` by name alone, so a second test file that loaded
  `foo.q` was skipped without a word. Loads are now read from source: any
  literal naming a `.q` file is a dependency, followed through intermediate
  files. A project's own loader function is recognised when it is defined in
  a watched directory; one defined elsewhere is named with `watchLoaders` in
  `resq.json`. A test that reaches a load with no fixed target (a computed
  path, a module name) re-runs on every source change, and watch lists those
  loads at startup. The name match still applies in addition.
- Watch mode no longer takes a lambda that runs where it is written for a
  loader. `loaded: {system "l ",x} each paths;` was read as defining a loader
  named `loaded`, so its computed loads were never flagged and the tests
  depending on them could be skipped. It now marks the file as having a load
  that cannot be read, as does a lambda that is projected or stored in a
  dictionary. Found by running `resq mutate` on the load graph, which also led
  to these smaller corrections: `\l .` counts as a load of a watched
  directory; a directory named by a joined path that begins with "/" is matched
  by whole components, so `root,"/src"` no longer matches `mysrc/`; and the
  startup list names each source line once.
- Watch mode's full-suite fallback runs the suite. It handed the runner an
  empty file list, which discovered nothing, so `Running ALL tests` after a
  deletion or an unmatched source change ran no tests and reported
  `No test files found`.
- Watch mode re-reads an edited file that a test loads with `.utl.require`.
  require loads a file once per process and watch re-runs in one process, so
  after the first run the test kept the old definitions and a broken edit
  stayed green. Watched files are now forgotten before each re-run. A loader
  of your own that caches what it has loaded is still outside resQ's reach.

- `bin/qspec -isolate` loaded each file into a sandbox instead of the root
  namespace, because the child did not inherit `-qspec-discovery`. Suites
  that pass under `bin/qspec` failed with a bare-name error once isolated.
- Failure messages show floats as they are typed (`2f`, `1 2 3f`) instead
  of with 15 decimal places, and enumerated symbols (the sym column of a
  splayed or partitioned table) as symbols instead of one bare name per
  line. Report evidence and identities keep their exact form.
- An infix assertion whose left operand follows a word, such as
  `count x musteq 3` or `f each xs musteq ys`, was rewritten into one fused
  identifier and failed at run time with `count.tst.dsl.musteq` as the error.
- A test file the loader cannot bind is now that file's load error. It used
  to abort the whole run as a framework failure, so no other file ran. The
  message names the source line and the prefix form to use instead.
- A `.z` callback (`.z.pg`, `.z.ps`, `.z.ts`, ...) mocked while unset is
  unset again after the test. It used to stay installed for later tests,
  with a `deleteVar failed` warning.
- Under `-isolate`, background processes a test file started and left
  running are terminated when the file finishes, with a warning naming the
  file. They used to outlive the run. A process that moved to its own
  session is out of reach.
- `resq test -- -name.q` works. q rejected the bare `--` with `'- invalid`
  before resQ started, so the documented separator for dash-leading paths
  never reached the parser. The launcher now passes it as `-paths`, which
  `q resq.q` also accepts directly.
- A leading `#!` interpreter line in a test file is skipped, as q does,
  instead of failing the load.
- A failing assertion on a large value no longer renders the whole value
  before cutting it to `reportLimit`. Rendering now stops once the limit is
  covered: a failed `musteq` on a 2M-row table took 79 s and now takes under
  a second. Text within the limit is unchanged. The truncation marker is now
  `... [truncated; md5=<digest>]`; it no longer states the untruncated length,
  which required the full rendering.
- The dictionary diff describes the first 20 differing keys and counts the
  rest, instead of recursing into every common key.
- A very deep backtrace (runaway recursion) keeps its 20 innermost and 10
  outermost frames and states how many were omitted. One such test used to
  add about 1,800 frames, 100 KB, to the console and every report. Frames
  numbered 1000 and above are now recognised as frames.
- Library initialization now locates its own source under nested native and
  qutil loads, bootstraps even when qutil already supplies `.utl.require`,
  preserves `.utl.DEBUG`, and restores the caller's directory on bootstrap
  failure. Fresh-process regressions exercise qutil package loading afterward.
- The bundled agent skill now explains side-by-side qspec evaluation,
  compatibility semantics and library loading, and corrects stale DSL,
  teardown, coverage-command and launcher guidance.

## [2.2.2] - 2026-11-09 - perf Correctness & Regression Guards

resQ 2.2.2 fixes `perf` blocks that passed despite a failing assertion,
reports q 4.0 as `4.0`, and adds permanent checks for the defect classes
fixed in 2.2.1. It keeps the 2.x DSL, report-v2 contract and identity v3.

### Fixed

- A failing assertion inside a `perf` body now fails the block. The perf
  runner discarded the body's assertion state, so `1 musteq 2` inside `perf`
  reported pass. The failure is reported once, not once per iteration.
- Under `-strict`, a `perf` block's `maxTime`/`maxSpace` budget and its body
  assertions now count as checks. Every `perf` block used to fail as having
  asserted nothing. A block that checks nothing gets a perf-specific message.
- Reports, identity envelopes and benchmark fingerprints give the q version
  with one decimal (`.tst.formatQVersion`), so q 4.0 is `4.0`, not `4`. State
  written by resQ on q 4.0 under the old `4` is archived once on upgrade, as
  for any identity-envelope change.
- The self-suite no longer leaves `resq_isolate_test_*` directories and
  `resq_selfcov_*.out` files in the temp directory after each run.

### Added

- `tests/test_dsl_combinations.q` declares every ordered pair of 14 DSL
  constructor forms in one `desc` and requires all 196 files to load and pass,
  natively and through `bin/qspec`'s loader path. In 2.2.0 this would have
  failed for 55 files.
- `tools/verify_trap_handlers.py`, run by `verify_static.py`, rejects
  `@[f;x;h]` / `.[f;x;h]` handlers that take more than the error argument
  without being projected. It flags all seven defects fixed in 2.2.1.
- The upstream qspec differential runs a resQ-authored probe suite
  (`pilots/probes/qspec-domain`). Its `holds` properties hold for every value
  qspec's generator produces, so `bin/qspec` must pass them too. The
  differential is now 8 runs and 206 testcases.

## [2.2.1] - 2026-11-09 - qspec Drop-in Fixes

resQ 2.2.1 fixes defects a qspec suite meets on its first `bin/qspec` run:
property tests that failed their file at load, qspec properties fed nulls
and infinities, and unwritable state that failed green runs. It keeps the
2.x DSL, report-v2 contract and identity v3.

### Fixed

- A `holds` whose `vars` is a dictionary, list or generator function, or whose
  `maxFailRate` is an integer, no longer fails the whole test file with a bare
  `'type`. Before, this happened whenever it shared a `desc` with any other
  expectation: a `should` before it, or for an integer `maxFailRate` anything
  after it. 43 of 169 two-expectation combinations failed to load, and upstream
  qspec runs all of them. The DSL constructors now append through
  `.tst.appendExpecs`, which promotes column types instead of using in-place
  `,:`.
- A run whose state files cannot be written (a read-only checkout, or a
  `.resq/` owned by another user) no longer fails with "Framework phase
  'rerunState' failed: type". The state-write traps used two-argument
  handlers. q passes a handler only the error, so each returned a
  projection. Failed writes are now the warning diagnostics they were meant
  to be. The `expecRan` callback's error handler had the same defect and
  silently swallowed its message.
- An uncreatable flake-history lock no longer busy-waits 5 s on every run and
  then blames "another live writer". The diagnostic now names the unwritable
  state directory.
- A `boolean` property variable was a long `0`/`1` in three samples of four,
  and a generated boolean list was a long list. Both are now boolean.

### Changed

- Under `-qspec-compat`, and so `bin/qspec`, typed numeric `holds` variables
  draw edge values only from what qspec's own generator could produce: `-1 0 1`
  for integer types, and `0` plus a tiny positive value for `real`/`float`.
  There are no nulls, infinities, negative reals or huge magnitudes. Before,
  about one sample in eight was null or infinite. That turned qspec properties
  without guards for them red on their first resQ run. Native `resq test`
  keeps the full edge-biased pool.

### Documentation

- MIGRATION.md documents the `.resq/` state directory and how `holds`
  sampling differs from qspec in each mode. QSPEC_COMPATIBILITY.md and PBT.md
  describe the compatibility-mode edge pool.

## [2.2.0] - 2026-10-17 - Faster Runs & qspec xunit

resQ 2.2.0 halves runner overhead and makes `bin/qspec --xunit` produce
qspec's own report file. It keeps the 2.x DSL, report-v2 contract and
identity v3.

### Added

- `-xunit-format xunit2|qspec`. `qspec` writes qspec's own `--xunit` file (a
  bare `<test-suite>` root, `<test-suite>` per suite, `<test-case name label
  errors failures skip tests>` per test); `xunit2` keeps xUnit.net v2.
- The upstream qspec differential also compares `--xunit` runs: 7 runs, 194
  testcases.

### Changed

- `bin/qspec` passes `-xunit-format qspec` unless the caller chooses a
  format, so `--xunit` output matches qspec's. On cryptoq it is
  byte-identical to upstream qspec's file.
- The licensed q CI jobs run only when the repository variable
  `RESQ_KDB_RUNNER` is `true`; without a registered runner they show as
  skipped instead of queueing until GitHub cancels them.

### Fixed

- `bin/qspec --junit` (XML on stdout) deleted any other report requested in
  the same run, such as `-json`; those now land in the working directory. The
  console names stdout instead of a deleted scratch file.

### Performance

- A 3,000-test suite runs in about 3 s instead of about 7 s, and a 30-test
  file in about 0.37 s instead of 0.5 s. Reading the working directory costs
  about 1 ms in q and happened for every test; resQ now reuses the directory
  it just restored. The run model is no longer built twice when no plugin is
  registered, the loader skips assertion names absent from a line, file
  sharding reuses the execution inventory, and flake history is validated
  column-wise.

### Documentation

- MIGRATION.md lists the three deliberate exit-code differences from qspec.

## [2.1.0] - 2026-10-17 - qspec Drop-in & Work Adoption

resQ 2.1.0 makes `bin/qspec` a drop-in for qspec suites run from CI scripts,
found by running real third-party qspec suites through upstream qspec and
resQ side by side. It keeps the 2.x DSL, report-v2 contract and identity v3.

### Added

- `tools/verify_qspec_differential.py` runs three vendored, pinned qspec
  suites (nugend/qspec, nugend/qutil, asatirahul/cryptoq) through unmodified
  upstream qspec and through `bin/qspec`, and requires identical JUnit
  testcase names and verdicts apart from five listed private-API tests. The
  release gate and the licensed CI lane run it.
- `-junit-names resq|qspec`. `qspec` writes qspec's testcase names (no
  `classname`, `should ...` / `it holds that ...` / `performs ...`) so CI test
  history continues across a switch.
- `-qspec-discovery` loads every `.q` file under a directory, as qspec does.
- `--name=value` spellings for value options (`--only=pricing*`, `--fdl=5`),
  as qutil's option parser accepts.
- `.tst.testFilePath`, qspec's helper for data files next to a test.
- A Grafana evidence dashboard over tables v2 with drill-down, delta and
  alert panels, and example alert provisioning.

### Changed

- `bin/qspec` passes `-qspec-discovery` and `-junit-names qspec`, and with
  `--junit`/`--xunit` and no `-outDir` it prints the XML report on stdout and
  the console on stderr, so `qspec --junit tests > results.xml` works.
- On the qspec path, test files load into the root namespace as in qspec, so
  helper files reach later files; spec-free helper files are counted, not
  flagged. With qutil present, `bin/qspec` preloads `qutil/opts.q` as qspec's
  `spec.q` does.
- resQ loads its own modules through `.resq.require` and leaves qutil's
  `.utl.require`, `.utl.PKGLOADING` and `.utl.DEBUG` alone when qutil is
  loaded first; package names go to qutil's loader.
- `.resq/` carries its own `.gitignore` (everything except
  `quarantine.json`), so a first run leaves `git status` clean, and a run
  with nothing to record no longer creates an empty `.resq/`.
- Failure messages render tables, dictionaries and general lists as q
  literals; durations print as `0.4 ms` / `37 ms` / `4.21 s`; a passing suite
  prints one line.
- q 4.0 (KX build 2023.08.11) is verified, though not release-gated.

### Fixed

- Infix assertions written with `\:`, `/:` or `':` (`x mustin\: y`) lost the
  adverb and failed the whole file with a blank q error.
- A `desc` with more than about 78 `should` blocks failed to load (q's lambda
  constant limit); the line number now travels inside the description, so a
  desc holds about 118 like qspec.
- A test helper that redefines one of resQ's `.tst` internals now gets the
  framework definition restored and fails its file by name, instead of
  breaking the runner with an unrelated error.
- `removeDirVars` signalled `'length` when the saved variables differed from
  the current ones.
- Self-suite isolation: `test_config.q` reset `-strict`, `-qspec-compat` and
  other run settings for every later file; two other files leaked compat
  mode and an expectation-list type.

### Performance

- A 3,000-test suite loads and runs in about 6.6 s instead of 30-34 s: the
  loader's per-character rewriting loops became native index scans, and
  flake-history lookups are no longer quadratic.

## [2.0.1] - 2026-08-15 - Diagnostic Identity & Gate Hardening

### Fixed

- Diagnostic IDs (`resq-diagnostic-id-v4`) hash canonical typed value bytes
  instead of `.j.j` output, removing the last display-precision (`\P`)
  dependency from an identity boundary. The shard merger reuses q-emitted
  `diagnostic.recorded` event IDs for shard-owned diagnostics and mints local
  IDs only for merged-run entities.
- Coverage recording carries a re-entrancy latch and the probe/bookkeeping
  entry points joined the wrap skip list, so explicitly instrumenting resQ's
  own coverage runtime no longer recurses to `'stack` on a second
  `initCoverage` cycle.
- The formatter-boundary gate no longer treats a q iterator `/` glued to code
  as a comment, so `.Q.s1`/`-3!` after an adverb on the same line is detected.
- The Fable findings ledger meta-test runs in the licence-free contracts lane;
  P0 findings additionally pin their fixed-state source patterns via
  `closedProbe`, so "closed" asserts the bug pattern is gone rather than only
  that a regression selector exists.

### Documentation

- Isolation documents its GNU coreutils `timeout --verbose` requirement and
  the behavior on hosts without it.
- Text snapshots document that a q upgrade is a bulk migration event requiring
  one explicit update-mode rewrite; binary snapshots are unaffected.

## [2.0.0] - 2026-08-14 - Typed Identity & Evidence Integrity

resQ 2.0.0 intentionally changes stable test/case identity from v2's rendered
parameters to framed canonical typed bytes. It retains the public DSL and CLI,
but identity-bearing caches and cross-run joins must follow the migration rules
below rather than mixing 1.x and 2.x evidence.

### Changed

- Identity v3 length-frames textual fields and hashes parameter values from a
  canonical typed-byte codec, making test/case/diagnostic identities independent
  of console geometry and preserving q type and shape. Execution-manifest schema
  v3 records the exact q serialization envelope and shard merging rejects mixed
  identity generations.
- Rerun, flake-history, quarantine, and proposal state now records the identity
  algorithm and codec. Incompatible state is preserved in a named recovery
  archive; the explicit `migrate_identity_state.py` tool migrates only mappings
  proven unambiguous by old/new execution manifests.
- Console-dependent q formatters are confined to the console reporter by a
  licence-free static gate. Machine evidence uses full rendering and identity or
  equality paths use framed text or canonical bytes.
- Coverage hit accounting caches context-independent function/site/edge
  identities, amends line counters in place, and indexes context metrics once
  during report assembly. A checked seven-sample baseline and repeated coverage
  soak enforce the resulting hot-path, cardinality, and lifecycle budgets.
- Statement parsing preserves `(line,column)` pairs for string-led, escaped, and
  nested multiline statements. Source-mask failures retain artifacts with
  structured incompleteness diagnostics and fail coverage closed.
- LCOV now emits invocation-relative `SF` paths, numeric `0` for an untaken edge
  in an executed block, and `-` only when the whole branch block was unexecuted;
  shard-generated LCOV follows the same rule.
- Typed property generators publish deterministic edge-biased domains,
  full-width GUID generation, bounded temporal values, filter exhaustion, and
  replay-stable shrinking. Benchmark p50/p90/p95/p99 values use one documented
  linear-interpolation method that is defined for singleton and small samples.
- Lifecycle event assembly indexes rows once per file/suite and the report gate
  now requires 10k scale while retaining a recorded 100k qualification run.
- Async/deferred helpers are documented as blocking polling only. Isolated
  concurrency is file-level process parallelism with group barriers and one q
  runtime/licence allocation per worker; no in-process test parallelism is
  claimed.

### Fixed

- Machine evidence now rejects bare non-finite JSON numbers. Known benchmark
  fields use `null` with an explicit numeric-status map, while arbitrary q values
  use the versioned canonical-value envelope. JUnit/xUnit durations use stable
  fixed-point decimals and timestamp validation requires an explicit offset.
- The ingestion table contract v2 preserves branch `edgesHit`, validates detailed
  coverage against its authoritative run before normalization or shard merge,
  and carries host, q, and OS metadata. A named v1 compatibility projection
  remains available for existing consumers.
- Report/shard validation now applies to full, results, and telemetry profiles;
  Allure treats historical offsetless timestamps as UTC, and Python's unittest
  and pytest collectors share the same adapter corpus without accidental helper
  collection.
- SQL ingestion is now executable end to end: one contract generates PostgreSQL
  and SQLite DDL, transactional loader mappings, reference queries, and a
  PostgreSQL-backed Grafana dashboard. The dashboard no longer assumes
  unshipped Prometheus metrics, and CI executes every query after loading both
  sparse and populated evidence.
- Partial flake runs preserve unrelated history, malformed non-policy caches
  fail open with diagnostics, same-second watch edits are detected, and
  isolated children cannot share durable rerun state.
- Isolated exit 137 is no longer called a timeout without supervisor evidence.
  The launcher forwards INT/TERM, reaps descendants, cleans private state, and
  returns conventional 130/143 status; `resq-merge` resolves external symlinks.
- GitHub Actions are immutable SHA pins, checkout credentials are not persisted,
  and Dependabot updates are subject to a documented maintainer review policy.

### Migration

- State schema v2 records `identityAlgorithm` and the full identity codec
  envelope. resQ archives mismatched non-authoritative state; use
  `tools/migrate_identity_state.py` with complete old/new reports for an
  unambiguous migration. Quarantine policy remains blocking until reviewed.
- Text snapshots use snapshot v2. Unversioned text may already be truncated and
  is never auto-migrated; only explicit update mode can rewrite it. The envelope
  records the q serialization/build details, so a codec mismatch is an explicit
  migration event.
- Normalized ingestion defaults to tables v2, where statement `hits` and branch
  `edgesHit` are distinct. `--contract-version 1` is the named compatibility
  projection for a staged warehouse migration.
- Strict JSON never emits bare NaN or infinities. Numeric measurement fields use
  `null` plus `numericStatus`; only arbitrary evidence values that require it
  use the versioned canonical-value envelope.

## [1.8.1] - 2026-08-14 - Evidence Integrity Hotfix

`v1.8.0` is superseded by this release and should not be used for production
qualification. This patch repairs false-green and evidence-loss paths without
changing the documented identity-v2 algorithm or other major-version contracts.

### Fixed

- Benchmark regression analysis now computes Mann-Whitney ranks from the sorted
  samples, applies the tie correction with the intended q evaluation order, and
  is checked against independent reference statistics for identical, reversed,
  tied, and unequal distributions.
- Text snapshots use the versioned full-fidelity snapshot-v2 codec instead of a
  console-width renderer. Legacy unversioned text snapshots are distrusted and
  require explicit update mode, preventing previously truncated evidence from
  being silently blessed. Full diagnostic rendering is likewise independent of
  console geometry while console output retains an explicit size budget.
- Whole-valued JSON numbers now reach integer configuration keys, list-valued
  settings normalize element-by-element, and large execution seeds have an
  explicit decimal-string spelling instead of being lost to JSON float
  precision.
- Repeated coverage initialization now restores prior wrappers and clears stale
  runtime state, so coverage works across consecutive in-process and watch-mode
  runs without recursive instrumentation.
- Flake history is merge-safe under filtered and sharded runs, ages unseen
  entries only after complete inventories, retains bounded evidence, and uses a
  single-writer lock around read/merge/atomic publish. Malformed rerun, history,
  and quarantine caches fail open for execution with structured diagnostics;
  malformed quarantine policy remains non-authoritative and blocking.
- NDJSON envelopes retain labels and hostname, XML suite grouping normalizes
  scalar text, shard snapshot completeness is aggregated rather than inferred,
  and benchmark lifecycle events use their owning test's finish timestamp.
- Watch fingerprints detect same-size same-second rewrites, isolated children
  receive private rerun state, and q-backed verification/self-coverage helpers
  have bounded process-group cleanup with staged evidence publication.
- The run's configured artifact directory is pinned before test loading, so
  test code that exercises internal config helpers cannot redirect final JSON,
  XML, snapshot-inventory, or coverage evidence.
- Legacy fuzz vectors retain their q element type even when a deterministic
  seed produces an empty vector, removing checkout-path-dependent failures in
  the pinned upstream qspec compatibility corpus.

### Compatibility and migration

- Report schema v2 receives additive evidence fields only; existing conforming
  consumers remain valid. Stable test/case identity remains the documented v2
  algorithm.
- Binary snapshots are unchanged. Text snapshots created before snapshot-v2
  fail with an actionable migration diagnostic and may be rewritten only with
  explicit snapshot update mode; review the resulting diff before commit.

## [1.8.0] - 2026-08-14 - Production Automation & Deep Coverage

### Added

- Benchmark regression analysis now assigns stable benchmark identities and
  retains raw samples, workload settings, summaries, and a portable environment
  fingerprint. Explicit, versioned baselines are compared with a tie-corrected
  two-sided Mann-Whitney U test, Holm-Bonferroni correction, and an independent
  practical-effect threshold. Regressions fail the opt-in gate only when both
  thresholds are crossed; incompatible environments/workloads remain visibly
  inconclusive. Strict shard merges recompute the global correction, and the
  console, schema-v2 JSON/events, NDJSON, and Allure adapters share the result.

- Snapshot lifecycle management now publishes versioned complete/partial
  inventories across both backends, supports explicit dynamic-name
  declarations, reconstructs complete topology from strict shard merges, and
  offers fail-closed `-snapshot-gate` policy. Obsolete pruning is dry-run-first,
  moves files to audited recoverable trash, and refuses symlinks or paths
  outside validated roots.

- Evidence-based flake management now keeps a bounded, versioned stable-ID
  observation history separate from reviewed quarantine policy. Configurable
  multi-run evidence produces healthy/suspect classifications but never
  auto-quarantines a first failure. Read-only proposal artifacts and the
  dry-run-first `tools/update_quarantine.py` workflow make manifest mutation
  explicit and atomic; entries carry owner, reason, evidence, issue, creation,
  and expiry.
- Quarantined tests continue to run with raw status/counts intact. They remain
  blocking by default, can become non-blocking only through explicit policy,
  and automatically return to blocking after expiry. Console, JSON, lifecycle
  events, JUnit properties, and xUnit traits expose the same state; malformed
  policy fails closed.

- Property testing now has a public, deterministic `.resq.gen` protocol with
  bounded scalar and boundary generators, weighted choice, nullability,
  collections, dictionaries, tuples, tables, mapping, filtering, and custom
  sampling/shrinking. Every legacy `vars` spelling is adapted at the boundary;
  built-ins use resQ's private counter hash, never q's global random stream, and
  symbol generation remains confined to a fixed interned pool.
- The old vector-only bisection is replaced by bounded, deterministic,
  type-aware shrink trees. Shrinks preserve the original failure class and
  independently enforce accepted-step, candidate, and wall-time ceilings.
  Portable replay tokens, original/minimal inputs, work counts, failure
  signatures, duration, and explicit termination reasons now appear in the
  console and schema-v2 property object.
- Native sharding now supports backward-compatible `file`, stable parent
  `test`, and declarative `case` units. The new `shouldEach` DSL registers table
  rows without executing their bodies, emits first-class case identities and
  parameters, binds remaining body arguments as fixtures, and preserves the
  atomic behavior of runtime `.tst.parametrize`/`.tst.forall`.
- The fail-closed `bin/resq-merge` companion validates the complete shard
  topology, revision, manifest/source digests, effective configuration,
  assignments, duplicate/missing results, and snapshot/benchmark ownership.
  It produces one schema-v2 run with canonical lifecycle events and merges
  diagnostics, aggregate function/statement/branch coverage, bounded coverage
  contexts, and LCOV by stable identity.
- Statement and conditional-edge instrumentation now descends into eligible
  anonymous lambdas. Stable statement, branch, edge, and lambda identities keep
  the enclosing named function as owner, flow through detailed JSON/HTML/state,
  and never fabricate LCOV functions. Recursive binding-shape verification and
  a repaired trapped `set` helper make rejection atomic: any nested parse or
  binding change restores the complete original named definition.
- Opt-in conditional-edge coverage instruments eligible `if`, `while`, and
  lazy `$` conditions without evaluating value branches. Stable branch-site and
  edge identities, hits, fallbacks, and completeness now flow through the
  canonical model, LCOV `BRDA`/`BRF`/`BRH`, detailed JSON, annotated HTML,
  complete state output, console diagnostics, and independent fail-closed
  branch/completeness gates. The production differential corpus verifies
  returns, errors, side effects, and random state before and after the combined
  statement/branch rewrite.
- Versioned execution-manifest and ordered lifecycle-event contracts now ship
  in every canonical JSON report. Stable source/test identities, source
  provenance, shard assignment, and a deterministic manifest digest are
  invariant across repeated, relocated, isolated, concurrent execution and all
  members of one shard topology.
- Trusted in-process plugins can register named event observers and end-of-run
  reporters under `.resq`. Callbacks are trapped, return values and direct
  verdict mutations are non-authoritative, and opt-in strict plugin policy
  turns callback failures into canonical error rows.
- An opt-in KX Developer `.cov` adapter can measure loaded resQ framework
  functions without using resQ's own source rewriter. Its versioned JSON and
  text artifacts are explicitly partial and non-gating, the adapter is covered
  by an external-provider contract double, and licensed nightly CI enables it
  only when AxLibraries is configured.

### Fixed

- Test-source preprocessing is now lexer-aware and bounded: DSL-shaped text in
  strings/comments, escaped quotes, same-line constructors, and shadowed names
  retain native q meaning. Deterministic native-`\l` differentials and a
  preprocessing-growth budget guard the corrected semantics.
- Canonical reports are built once and projected to every reporter. Lifecycle
  event v2 records native observation timestamps while retaining event-v1 read
  compatibility; wall duration and summed test duration are separate fields,
  and normal/isolated release evidence reconciles exact semantic inventories.

- Assertion-dense test files now discover infix DSL candidates by native token
  occurrence instead of rescanning every character against every assertion
  after each rewrite. The release audit reduced the 45-test configuration
  file's isolated runtime from a 90-second timeout to about 5.6 seconds without
  changing q binding, shadowing, adverb, or RHS semantics.
- `-fail-fast` now stops remaining expectations even without `-exit`; the
  unconditional cleanup tail still restores application state before return.
- Property tests now sum assertions executed by every generated case instead
  of reporting only the largest per-case count. Shrink probes remain diagnostic
  work and do not inflate test or run assertion totals.
- DSL-name shadowing now follows lexical lambda scopes instead of suppressing
  an alias across the whole file. An inner local such as `should` or `it` no
  longer breaks an enclosing constructor, same-line declarations are handled,
  and irreducibly ambiguous lookup errors include an explicit `.tst` hint.
- qspec migration docs now identify nested `desc` as an intentional public DSL
  difference, and getting-started docs correctly state that machine reporters
  add artifacts without replacing the human CI summary.
- The oversized-`desc` message contract is now a fast default-suite unit test;
  the real, roughly minute-long q compiler-boundary subprocess remains covered
  by nightly hardening instead of slowing every local and release-gate run.

## [1.0.0] - 2026-08-12 - Production Trust, Coverage & Observability

### Added

- Pinned, offline `strQ` and `reQ` external adoption pilots with exact source
  provenance and normal/isolated execution parity in the licensed CI gate.
- A one-command release audit now verifies the full self-suite in normal and
  concurrent-isolated modes, every machine contract, canonical coverage totals,
  hardening checks, external pilots, and emits retained JSON evidence.
- CI now has a licence-free GitHub-hosted gate for shell syntax, package layout,
  internal documentation links, JSON v2/schema fixtures, JUnit/xUnit fixtures,
  and the Python observability adapters. Licensed q execution waits for this
  contract gate to pass.
- A scheduled, manually configurable nightly workflow now expands the
  deterministic native-`\l` loader differential and statement-instrumentation
  differential corpora, validates their JSON report, and records the exact seed
  counts needed for reproduction.
- The v1 process/filesystem boundary now has an executable hostile-environment
  audit covering shell/path metacharacters, symlinked and spaced installs,
  explicit-q propagation, relative and blocked artifact destinations, private
  temp permissions, interruption, child reaping, and launcher cleanup.
- Public support, security/trust-boundary, SemVer/schema evolution, stable
  identity, and deprecation policies now define the resQ 1.x compatibility and
  maintenance contract. JSON schema v2 explicitly permits additive fields while
  retaining its required core and invariant validator.
- Coverage source manifests now inventory unloaded modules at zero hits. One
  canonical coverage model produces LCOV, detailed JSON, annotated HTML, and a
  complete state file, with independent function, line, and instrumentation-
  completeness gates that fail closed on partial line denominators.
- JSON schema v2 adds stable run/test/case identities, portable source paths,
  run/VCS/CI metadata, typed diagnostics, retry attempt history, parameter and
  property-case telemetry, benchmark results, and snapshot lifecycle events.
- Seeded private-PRNG ordering, stable-ID last-failed/failed-first workflows,
  deterministic file sharding, repeated/watch-mode contract tests, and thin
  NDJSON/Allure adapters complete the production developer workflow.

### Fixed

- resQ no longer exports common DSL names through reserved `.q`. Bare qspec
  syntax is bound to stable `.tst.dsl.*` helpers during test-source loading,
  including infix assertions and mocks, while file-declared locals safely
  shadow aliases. The deprecated `qNamespaceExports` key is accepted but
  ignored. This restores loading for valid application locals such as
  `before`, `after`, `mock`, `it`, `holds`, `perf`, and `must`.
- Expectation annotation now respects test-file locals that share DSL names and
  has an explicit `-no-line-annotations` /
  `"expectationLineAnnotations":false` kill switch. Isolated children inherit
  the setting. Disabling it also disables declaration-line metadata and the
  incomplete-constructor audit, which is documented rather than hidden.
- A checked-in production application corpus now loads documented, indented
  namespace source through both `system "l"` and native `\l`, using ordinary
  locals named `before`, `after`, `mock`, `it`, `holds`, `perf`, `must`,
  `should`, `fixture`, `beforeAll`, and `afterAll`. Its unchanged qspec-shaped
  tests run as a required subprocess contract.
- The qspec compatibility promise now has an explicit version-1 contract:
  guaranteed DSL/assertions/options, intentional comparison behavior, private
  API/output exclusions, upstream commit pin, and SemVer change policy. Project
  wording now says "mostly test-source-compatible replacement" rather than
  implying a strict superset.
- Every recoverable `runSpec` path now executes one independently trapped
  finalizer. `beforeAll` failures, fail-hard halts, and unexpected suite-runner
  exceptions restore application globals, close resources, restore runtime
  context, run `afterAll`, and drain registered spec cleanup before the next
  suite or reporter observes state.
- `-cov-min` now always gates on the complete discovered-function inventory.
  Previously, enabling `-cov-statements` made any available line records take
  precedence even when safe instrumentation covered only part of the source;
  this could pass CI at 88% measured lines while complete function coverage was
  70%. Measured line results remain in the console, LCOV, and JSON as a
  diagnostic, while JSON `coverage.basis` records `"functions"`.
- Isolated parent runs now preserve all JSON v2 child telemetry, including
  retry attempts, parameter/property cases, diagnostics, snapshots, and
  benchmarks, instead of merging only the legacy result columns.
- Framework and application q files now load through a cwd-restoring basename
  helper, so install/source paths containing spaces work. Isolated groups track
  timeout process groups and reap them on INT/TERM/HUP/EXIT; launcher-owned
  scratch is removed even when the foreground run is interrupted.
- Linux file-handle leak detection now inspects q's own `/proc` descriptors and
  maps them to q connection handles before closing them. Cleanup is verified by
  the following suite and remains visible in structured diagnostics.
- Default binary and text snapshot paths are anchored to the caller's project
  root rather than the framework's temporary module-loading directory.

## [0.4.0] - 2026-08-03 - qspec Drop-in, Measured Coverage & Fail-Closed Runs

A minor bump: new capabilities and fixes, no removals. Several of the fixes
are **fail-closed** and can turn a previously-green suite red — deliberately,
because each one marks a run that was passing without having proved what it
claimed. Expect to see, in rough order of likelihood:

- an under-applied DSL constructor (`holds["x"]{...}` with no properties
  argument) is now a load error instead of a silently missing test;
- a test or loaded source calling `exit` before the runner finishes now fails
  the run instead of exiting 0 with no report;
- a test that passes without running an assertion fails under `-strict`.

`bin/qspec` runs an unmodified qspec suite with qspec's comparison semantics,
so migration needs no source changes; see [MIGRATION.md](docs/MIGRATION.md).

### Added

- **Production CI gate and deployment guide.** `.github/workflows/ci.yml` runs
  strict normal and isolated suites, a coverage threshold, and independent
  JSON/XML parsing on a licensed self-hosted q runner. `docs/CI.md` documents
  runner prerequisites, reporter filenames, and sharding.
- **Coverage thresholds** (`-cov-min N` / `-coverage-min N` and
  `"coverageMin": N`). Coverage now prints exact line/function percentages,
  includes its decision in JSON, and fails closed when below threshold, when no
  code was measured, or when reports cannot be generated.

- **A qspec-compatible `bin/qspec` launcher and pinned upstream contract.** The
  launcher enables qspec comparison semantics automatically and accepts the
  legacy `-performance`, `-pass`, `-fuzz-display-limt` and `-fdl` options. Seven
  byte-identical public qspec test files at commit `9b846b6` now run through it
  in the normal resQ suite, covering assertions, UI, mocks, fuzzing, and file,
  directory, text, and splayed fixtures.

- **`docs/ASYNC.md`** — the async and promise helpers were shipped
  undocumented. Covers deferreds (`deferred`/`resolve`/`reject`/`await`),
  the polling helpers (`until`/`wait`/`waitEx`/`eventually`) and callback spies,
  including the behaviours that surprise: the polling helpers **signal** on
  timeout rather than returning `0b`, `eventually` treats a *throwing* condition
  as "not ready yet" and polls on, `sleep` is a busy-wait, and callback logs are
  global and persist between tests. Every example is executed by
  `tests/test_async_documented.q`.

- **Statement-level coverage** (`-cov-statements` / `"covStatements": true`,
  opt-in). Measured per-statement hits rather than derived ones: an untaken
  `if` branch inside a called function now reports zero. Probes are placed on
  top-level statements and inside `if`/`do`/`while` bodies, which evaluate every
  argument; `$[…]` is left alone because a probe among the branches of a
  conditional *expression* would change its value. It works by rewriting
  function bodies at load time, attempted per function and verified afterwards
  (must still parse, must keep the same parameter list) with the original
  restored on any failure. **Opt-in because it is a transformation of the code
  under test and is not proven safe on every construct** — instrumenting resQ's
  own `lib/loader.q` breaks it. See docs/COVERAGE.md.
- **Recorded benchmark measurements.** A `perf` block computed its averages and
  discarded them unless a budget was breached, so performance could be gated but
  never tracked. Measurements now reach a console `PERFORMANCE` section, a
  `performance` array in the JSON report (per-benchmark min/max/avg/stdev, run
  count, allocation, and the declared budgets), and `.tst.app.perfResults`.

### Fixed

- Statement coverage no longer stops at the second-to-last function in a file.
  A function's line span ran to the line before the *next* definition, so the
  last one absorbed everything after it — usually a `\d .` footer, which the
  rewriter cannot `value`, so the rewrite was rejected and that function
  silently lost its line records while still reporting `FN:`/`FNDA:`. The
  denominator was correspondingly short, making the line percentage a claim
  about fewer lines than the file actually has. The same over-reach also
  swallowed any top-level statement sitting *between* two definitions: it was
  given a probe and **re-executed** at instrumentation time, so a source file
  with side effects at top level ran them twice under `-cov-statements`. Spans
  are now closed by bracket balancing, and fail open to the old bound when a
  definition's brackets never balance.
- Tests that asserted nothing are now reported on failing runs too. The list sat
  after the `Tests FAILED.` early return, so a single real failure hid every
  vacuous test in the suite — precisely when the reader is working through that
  suite. The verdict still prints last, and green output is unchanged.
- A runtime error's backtrace now stops at the test body. The runner's own
  dispatch frames (`.tst.finishFixtureTest`, the `.Q.trp` hops, `runAll`,
  `resq.q`) are always the same and never actionable, but accounted for roughly
  30 of the ~85 lines a nested user error produced, pushing the frames that
  matter out of view; a four-frame error is now 15 lines. Only the outermost
  contiguous run of framework frames is dropped, and the count of omitted frames
  is stated. Anything bracketed by user code — including a `(.q.each)` hop
  inside the user's own call chain — is kept, and a trace with no user frames at
  all (a genuine resQ bug, where those frames are the evidence) is left intact.
- Isolated runs no longer forward a failing child's own report. The captured
  transcript kept the child's per-suite listing, SUMMARY box, verdict line and
  `JSON Report written to <private scratch>` line, so every failing file
  duplicated the parent's summary and advertised a scratch directory deleted
  moments later. Because that path comes from `mktemp`, it also made two runs of
  the same failing suite differ, breaking the byte-stable output
  `docs/PARALLEL.md` promises. The child now marks where its report begins and
  the parent cuts there, keeping test-produced output (`show`, `-1`, library
  chatter) and the structural diff in the console, JSON and JUnit `system-out`.
- Source-loaded DSL declarations now fail at load time when a constructor is
  under-applied and leaves a q projection (for example,
  `holds["property"]{...}`). All line-annotated constructors, including
  explicit `.tst.*` calls, participate in the arity audit instead of silently
  registering fewer tests than were written.
- Isolated suite/tag filtering now treats a valid, filtered-empty child file as
  neutral. The parent computes the verdict after aggregating all files, so a
  filter that selects tests in another file passes while a filter that matches
  nothing globally still fails.
- The `resq` and `qspec` launchers now supervise test-run completion. A test or
  loaded application calling `exit 0` before the runner finishes is forced to
  exit 1, even if it replaces `.z.exit`; ordinary completed runs retain their
  granular exit status. Isolation children cannot complete the parent marker.
- Runtime errors now use `.Q.trp` at the test/hook execution boundary and format
  the original frames with `.Q.sbt`, retaining nested function names and source
  snippets after fixture teardown instead of reporting only file/suite/test
  context.
- Process isolation now retains a bounded head/tail transcript of a failing
  child's combined stdout/stderr, replays it in the parent console, and exposes
  it as JSON `output`, JUnit `<system-out>`, and xUnit `<output>`. Passing child
  output is still discarded, and one transcript is attached per failing file to
  avoid multiplying logs across result rows.
- Reporters now compose without filename collisions, preserve file/line and skip
  metadata, expose aggregate JSON `assertionCount`, use stable JSON field types,
  and fail the run on serialization or
  write errors after attempting every selected reporter. A requested reporter
  module that is missing or fails to load also fails closed after the available
  formats have been written.
- Parametrized assertions execute every row, retain assertion diffs and parameter
  values, and remain failures rather than being converted into generic errors.
- `-maxTestTime` is consistently milliseconds and reports a post-execution
  budget breach precisely; process isolation remains the preemptive timeout.
- Isolated children that die after printing `wsfull`, stack overflow, allocation,
  or crash diagnostics are now labeled as fatal q/runtime failures instead of
  being misleadingly described as a probable call to `exit`.
- Process isolation retries a child up to three times only when captured output
  proves q was rejected by a temporarily unavailable KX license daemon. Test
  failures and all other process exits remain single-attempt.

- Repeated in-process runs (`watch` and `-noquit`) now reset load errors,
  benchmark rows, halt/assertion/dependency state, and reactivate compatibility
  exports without losing genuine pre-resQ `.q` values.
- `perf` now defaults to ten measured runs with per-iteration GC; the previous
  `10b` literal was a two-element boolean vector and silently meant one run
  with GC disabled. Non-positive iteration counts are rejected clearly.
- Exit policy now has one owner: `resq.json` `"exit": false` is honoured,
  `-exit` overrides it while retaining granular exit codes, and `-ff -exit`
  keeps its explicit immediate-stop behavior.
- The documented relative `q resq.q ...` entrypoint canonicalizes `.resq.HOME`,
  avoiding `/.` path keys in coverage and other normalized registries.
- Isolation children receive effective suite/tag filters, fail-fast and qspec
  compatibility settings. `-pass -isolate` is silent at the parent boundary.
- `-pass` suppresses assertion diff banners in addition to result reporters.
- Watch mode now detects deletions and uses the same configurable test-file
  patterns as discovery, including both `test_*.q` and `*_test.q` by default.
- An `alt{}` block after ordinary expectations failed while loading with
  `'mismatch` because q cannot join expectation tables before and after hook
  columns are attached. The merge now adds placeholder hook columns without
  changing qspec's late-hook behavior; the original file/splayed fixture test
  is restored and passing.
- Performance expectations are again opt-in, matching qspec: they are filtered
  unless `-perf`/`-performance` or `runPerformance:true` is selected.

- `docs/API_REFERENCE.md` documented the wrong properties for `perf`
  (`iterations`/`warmup`, which belong to the low-level bench API) where the
  block actually reads `runs`/`maxTime`/`maxSpace`.


## [0.3.0] - 2026-08-01 - Isolation & Reporting Integrity

### Changed

- **`mustne` compares whole values.** It used `<>`, which is elementwise in q, so
  any non-atom produced a boolean vector rather than an atom: `must` then applied
  `all`, giving it the meaning "every element differs" (`1 2 3` vs `9 2 3`
  reported a failure), and tables/ragged operands signalled `'type`/`'length`.
  It now uses `not l~r`, making it the exact inverse of `musteq` — including
  type strictness, so `1 mustne 1.0` passes where `1 musteq 1.0` fails.
  Previously both failed at once.
- **`must` requires a boolean condition.** `all` maps `5`, `0N` and any non-empty
  string to true, so `must[0N; …]` and a swapped `must["message"; cond]` passed
  silently. A non-boolean is now a failure naming the offending type. Boolean
  vectors are unchanged; an empty one still passes ("all of zero items hold").
- **`-xunit` writes to `outDir`**, like `-junit` and `-json`. It previously forced
  `outDir` to `test-results`, so it alone wrote into a subdirectory. An explicit
  `-outDir` was already honoured and still is.
- **`skipIf` keeps one stable test name.** It registered `"SKIP: <reason>"` when it
  skipped but `"<reason>"` when it ran, so an environment-gated test appeared under
  a different name in different environments, breaking CI test history and
  flaky-test tracking. Both branches now use the plain reason. Explicit
  `skip[]`/`pending[]` keep their `SKIP:`/`PENDING:` prefix.

### Added

- **Zero-assertion tests are reported.** A `should` block's return value is ignored,
  so a bare expression (`0 < count warnings;`) is discarded rather than checked and
  the test passes however broken the code is. The text reporter now lists any test
  that passed while running zero assertions (shown under `-quiet` too; silent when
  there are none). 17 such tests in this suite were found and given real assertions.
- **`resq cover` warns when it instruments nothing.** An empty LCOV looks like
  success while measuring nothing; the usual cause is loading the code under test
  with a loader the hook does not see (only `\l` and `system "l "` are intercepted).
- **Reporter XML is covered by tests** — per-test results, distinct failure/error/
  skipped elements, suite-level counts, escaping, and output locations. None of it
  was pinned before.
- **Process isolation mode: `resq test -isolate [-isolateTimeout N]`.** Each test file runs in its own q subprocess (sequentially); the parent aggregates results from per-file JSON reports and drives the normal reporting/exit pipeline. A test that calls `exit` is reported as an error ("process exited without producing results") instead of silently ending — or faking — the run; an infinite loop is killed after `isolateTimeout` seconds (default 300, requires the `timeout` binary) and the remaining files still run; a process-fatal error (`'wsfull`, stack) fails only its file.
- **Generative differential loader testing** (`tests/test_loader_differential.q`): seeded random q scripts (comments, block comments, continuations, namespaces, terminators, CRLF) are loaded via native `\l` and via resQ's preprocessor in separate processes and the resulting definitions compared. Runs a fixed corpus of historical regressions plus deterministic seeds in-suite; swept clean to seed 400.

### Fixed

- **xUnit tests carry a `result` attribute.** `<test>` elements had none, which is
  how an xUnit v2 consumer determines per-test status — so every test was
  indeterminate and a red run could be read as green. Tests now report
  `result="Pass"/"Fail"/"Skip"` and the assembly reports `passed`/`failed`.
- **A throwing `before[]`/`after[]` reaches the report.** The per-spec error trap
  recorded no expectation, so the run summarised as "0 total tests" and the JUnit
  document was an empty `<testsuites></testsuites>`: a pipeline reading the report
  saw no tests and no failures. A spec that fails to run now produces an error
  testcase, as the `beforeAll` failure path already did.
- **`parametrize` streams the Cartesian product** instead of materializing it via
  `cross over`, which could exhaust the heap on a handful of parameters. Ordering
  is unchanged and the cardinality is overflow-checked. Verified on an 8,000,000-case product.
- **Snapshot names are contained.** A name went straight into a path, so `"../x"`
  escaped the snapshot root. Both binary and text paths now validate the name as a
  bare leaf before any filesystem access.
- **Load directives are located in masked source.** The scanner matched `like`
  patterns against raw lines, so a require named in a comment or string became a
  real graph edge; it compensated with a heuristic that skipped any line containing
  `"like"`, which also dropped genuine requires. Comments, strings, block comments
  and post-terminator text are now masked before detection, and a concatenated
  tail stays distinguishable from a standalone absolute target.
- **Loader evaluation now matches q's line-buffered `\l` semantics.** Found by the differential harness: evaluating a file as one `value` blob diverged from native `\l` for bare continuation lines, standalone comment lines between a statement and its continuation, and trailing inline comments without `;`. Files are now evaluated statement-by-statement after comment-line removal; error reporting ("near line N") and partial-spec rollback are unchanged.
- **`retry[n; "desc"]{...}` now actually retries.** Previously a silent no-op; now makes up to n+1 total attempts. `before`/`after` hooks re-run per attempt. The first passing attempt wins and records one result row. A late pass prints `NOTE: '<desc>' passed on attempt k of m` for flake visibility. Exhausted retries report "failed after m attempts".
- **Block-comment parsing matches real q.** A line containing only `/` always opens a block comment closed by a lone `\`; a lone `\` outside a block terminates the script. The previous heuristic diverged on the common single-`/` banner idiom.
- **Duplicate path spellings are deduped.** Passing the same file as `./x.q` and `x.q` now runs it once (canonical absolute-path dedup).
- **`.tst.forall` first-row false failure fixed.** A precedence bug caused the first row to spuriously fail when prior assertion state contained failures.
- **`await` on rejected promises raises the actual reason.** String rejection reasons are now signalled correctly; previously raised `'stype`.
- **`partialMock`/`mockSequence` give clear errors on typos.** A target that is not yet defined now emits `"target not defined: <name>"` instead of a raw q name error.
- **`resq.json` validation is authoritative.** Invalid values (wrong type, unparseable numbers, unknown keys) are warned AND ignored — defaults remain in effect. Previously bad values were applied after the warning.
- **`-strict` counts only executed tests.** A suite where every test was skipped now fails under `-strict` with "skipped tests do not count under -strict". Without `-strict`, all-skipped still exits 0.
- **Empty snapshots validate correctly.** An empty list, dict, or table is no longer mistaken for "missing" — file presence is the existence check. Empty values compare like any other snapshot and work under `-strict`.
- **Report messages are clean and bounded.** Failure messages in JUnit/xUnit/JSON are newline-joined plain text (no q literal artifacts), capped at `reportLimit` (default 50000) with a truncation marker. `time` attributes are never empty (null durations → 0). Empty classnames fall back to the suite name. ANSI stripping no longer risks eating text after malformed escape sequences.
- **`resq cover` is now functional.** Instruments functions loaded by test files via `\l` or simple `system "l ", path` forms through a coverage-aware loader. Emits real LCOV (SF/FN/FNDA/FNF/FNH records), a per-function HTML report, and a complete `coverage_state.txt`. Limitations: compiled operators/derived functions are skipped; coverage is function-level (hit counts per function), not line-level; files loaded by other mechanisms are not instrumented.
- **`resq watch` is now functional.** Change detection uses file size+mtime fingerprints. Test-file classification no longer errors. Works without a TTY (redirected stdin/CI). Uses a foreground poll loop instead of `.z.ts`. Poll interval configurable via `.tst.watch.interval` (seconds, default 1).
- **Loader hijacking gated behind explicit flag.** `.tst.loader.hijack`/`autoHijack` refuse to run unless `.tst.loaderHijackEnabled: 1b` is set. Also now handles namespaced loaders and has a lower false-positive detection rate. Status: experimental, off by default. `resq discover` does not require it.
- **Static analysis / discover fixes.** `name: {...}` (space after colon) is now detected. `\d .` namespace resets are handled correctly; generated templates no longer contain invalid `..name` identifiers.
- **`deps.q` dependency graph is traversable.** Dependency targets resolve to the same absolute paths as graph keys; self-referential pattern matches are excluded.
- **`.q` namespace exports lifecycle is honest.** Disabling (`qNamespaceExports:false` or restore) neutralises resq-added `.q` keys (sets them to `::`) rather than claiming removal. The original-value snapshot is taken before resQ writes anything. Existing caveat stands: with exports disabled, unqualified DSL names won't resolve inside sandboxed test files.
- Empty test runs no longer claim "All tests passed." The reporter prints `No tests ran.` and exit code is `EXIT.NO_TESTS` (3) instead of a generic fail.
- Cleanup ordering: per-expectation `runCleanupTasks` raced the spec-level resource teardown, so a cleanup registered alongside a leaked handle silently failed on non-Linux. New `registerSpecCleanup` defers work until after handles are closed.
- "leaked new namespaces" warning was misleading — q does not allow removing a top-level identifier once defined, so the runner now reports "introduced top-level names" and clears values to `::` (skipping the warning on re-runs within the same session).
- Quickstart example's `get active users only` test errored on `exec ... from` greedy parsing; parenthesized correctly.
- README CLI examples used `-test` and `-strict` as flags; the real CLI uses positional modes (`q resq.q test path`).
- JSON / JUnit reporter no longer appends `_<pid>` to the output filename, so reruns overwrite rather than accumulate.
- **Failing assertions now report correctly.** A failing `musteq` could previously surface as `Error: type` with no message when the diff renderer crashed; it is now classified as a failure (not an error), and the message reads `Got X — expected Y`. A readable FAILURE DIFF is shown. Diff rendering errors can no longer mask the underlying assertion failure.
- **`skip` / `pending` / `skipIf` / `retry` / `testOnly` now work together in any mix.** Mixing them with `should` inside one desc block previously crashed the whole file with `FILE_LOAD_ERROR: mismatch`. All DSL constructors now share one unified expectation schema.
- **Skipped and pending tests no longer fail the run.** A suite that contains only skips exits 0 when nothing failed; skipped tests are counted as skipped in the summary.
- **JUnit/xUnit XML output now contains actual results.** Previously every report was an empty `<testsuites><testsuite name="resq"/>`. Now: real testcases, correct `failures`/`errors`/`skipped` attributes, `<skipped/>` elements, XML-escaped text, control characters (illegal in XML 1.0) stripped, ANSI colour codes stripped. Output is parseable by standard XML parsers (Jenkins/GitLab compatible). `-junit` writes `test-results.xml` in CWD (or configured `outDir`); `-xunit` writes under `test-results/`.
- **`beforeAll` / `afterAll` are now actually executed** (previously silently ignored). Semantics: `beforeAll` runs once per desc block before its tests — if it throws, the block's tests are skipped and one error result is recorded (the run fails); other desc blocks still run. `afterAll` runs after the block's tests even when `beforeAll` failed; a throwing `afterAll` prints a WARNING but does not fail the suite.
- **Test files may use q system commands** (`\l`, `\d`, etc. at column 1) without crashing. Block comments (`/ ... \`) and the lone-`\` script terminator are handled correctly.
- **Explicitly-passed paths that do not exist are now load errors (exit 4)** with a clear "Explicit test path not found" message. Previously a typo could silently produce a green CI run.
- **Sandbox namespaces no longer collide.** Per-file sandbox names now include a path hash, so `test_a.q` and `test-a.q` no longer share state.
- **`holds` (property/fuzz tests) pass by default when no inputs fail.** The default `maxFailRate` of 0 combined with a `>=` comparison made every default `holds` block fail. The comparison is now strict (`failRate > maxFailRate`); `maxFailRate: 0` means zero tolerance for failures, not "fail always".
- **Text reporter renders failure messages cleanly** — q list literals like `,"..."` no longer appear in console output.

### Added
- **Additive camelCase assertion aliases**: `mustEqual`, `mustNotEqual`, `mustLessThan`, `mustGreaterThan`, `mustMatchSnapshot`, `mustMatchTextSnapshot`, `mustMatchIgnoringOrder`. These are identical to their lowercase counterparts and are exported to root and `.tst.asserts`.
- **CLI filtering works end-to-end**: `-only PATTERN`, `-exclude PATTERN`, `-tag TAG`, `-exclude-tag TAG`, `-maxTestTime N` all filter correctly. Patterns are `like` globs (title matching); tags are `#word` tokens embedded in suite titles.
- **`-desc` / `--describe`** prints a clean suite/test listing and exits 0 (exits 4 if a file had a load error).
- **Load errors report "near line N"** for syntax errors, so the failing construct is locatable without manual scanning.
- **Text snapshots (`mustmatchst`) have full parity with binary snapshots**: first-run prints `NOTE: text snapshot created: ...`; under `-strict`, a missing text snapshot fails with `Snapshot missing under -strict`.
- **`mustmatch` produces the same rich FAILURE DIFF as `musteq`** — it routes through the same diff body.
- **`mustthrow` misuse guard**: passing code as the first argument (infix style) now gives a guidance error instead of a raw `'type`.
- **Exit codes 2 (`CONFIG_ERROR`) and 5 (`PARTIAL`) removed.** No code path emitted them; the remaining codes are 0 (pass), 1 (fail/error), 3 (no tests), 4 (load error).
- **New test files**: `tests/test_retry.q`, `tests/test_watch.q`, `tests/test_strict_behavior.q`, `tests/test_promise_reject.q`. The golden harness gained scenarios for block comments, duplicate-path spelling, coverage LCOV content, strict snapshots, `beforeAll`-junit, and graceful degradation when the `timeout` binary is absent (macOS).
- `registerSpecCleanup` — cleanup hook that fires after per-spec resource teardown.
- `.tst.suppressAssertionDiff` flag, used by the fuzz runner so a failing fuzz spec no longer spams one `FAILURE DIFF` banner per iteration.
- `./bin/resq test` (no path) defaults to `tests/` when the directory exists.
- `-quiet` CLI flag: suppresses `Loading Test:` lines, the RUN AUDIT block, and per-suite output for passing suites; failures still print.
- `testFilePatterns` config option (list of globs) overrides the default `test_*.q` / `*_test.q` discovery convention.
- `diffLargeTableThreshold` / `diffHugeTableThreshold` config options expose the previously-hardcoded sampling thresholds in `lib/diff.q`.
- `RESQ_HOME` environment variable: `bin/resq` exports it so `resq.q` finds its own modules regardless of CWD. Makes the framework usable as a globally-installed CLI against any project.
- One-time NOTE printed on non-Linux hosts explaining that file-handle leak detection requires `/proc` and only IPC handles are tracked on macOS/Windows.
- `skill/SKILL.md` — Claude Code skill that teaches an LLM how to set up and write tests with resQ.
- **`tests/golden/`** — golden test harness that runs resQ as a subprocess against fixture suites (`f_*.q`) and asserts exit codes, summary lines, and report-file content (JUnit XML structure, JSON via `.j.k`). Fixture files are not auto-discovered.
- **`tests/test_suite_hooks.q`** — test file covering `beforeAll`/`afterAll` semantics.
- **Snapshot CI safety**: first-run snapshot creation prints `NOTE: snapshot created: <path> - review and commit it`. Under `-strict`, a missing snapshot fails with `Snapshot missing under -strict` instead of silently creating the file.
- **Discovery robustness**: depth cap of 32 on directory recursion; unreadable entries and broken symlinks are skipped rather than fatal; symlinked directories are not followed (prevents symlink loops from multiplying or hanging discovery).

### Changed
- `validateConfig` is silent; new `printConfigWarnings` is what the entry point calls. Unit tests can inspect warnings without polluting output.
- `lib/tests/` (framework DSL modules) renamed to `lib/dsl/` so it no longer collides visually with the user-facing `tests/` tree.
- Duplicate text reporter in `lib/init.q` removed; `lib/output/text.q` is now the single source of truth.
- `getDependents` now uses a cycle-safe recursion (visited-set accumulator), so a circular `\l`/`require` graph in user code no longer blows the stack.
- `.tst.spy` builds its wrapper from a table of arity-indexed template lambdas instead of `value`-ing a constructed source string. Removes the eval surface for arities 0–7 (arity 8 still uses the fallback because q's lambda ceiling is 8 params).
- **`qNamespaceExports: false`** now also gates per-expectation `.q` exports (previously only init-time exports were gated). Note: with this flag off, unqualified DSL names will not resolve inside sandboxed test files; fully-qualified `.tst.*` names are required.
- **`testOnly` focus-filtering is now implemented (per-suite).** If any test in a `describe` block is a `testOnly`, only the `testOnly` tests in that block run; the rest are reported as **skipped** (visible in CI output) rather than silently dropped. Focus is per-suite — other suites run normally. A `NOTE: testOnly active in suite '<title>': running N of M tests` line is printed once per focused suite. Under `-strict`, a focused-and-passing suite still counts as executed (skips do not).

### Removed
- **`parallel_runner.q` removed.** The file was unreachable dead code and architecturally unsound — q threads cannot write globals. Use CI-level parallelism (split test directories across jobs) instead. See `docs/PARALLEL.md`.
- Watch-mode debouncing was listed under 0.2.0 but the implementation never landed — only four config vars were declared and a test that asserted their existence (not the behavior). Removed the dead vars from `lib/watch.q` and the placeholder test.

## [0.2.0] - 2026-02-07 - Hardening Release

### New Features
- **Test Execution Safety**: Per-test timeouts without session kill, improved exit codes, mock restoration warnings
- **Output Robustness**: Value truncation for large outputs, XML reporter truncation
- **Enhanced Diagnostics**: Stack traces include file/suite/test context, coverage include/exclude filters (`--cov-include`, `--cov-exclude`)
- **Developer Experience**: Watch mode debouncing (later removed — not fully implemented), `beforeAll`/`afterAll` hooks (declared but silently ignored until the Unreleased overhaul), config validation with unknown key warnings
- **Testing Patterns**: `retry` DSL for flaky tests, `testOnly` for focused testing, improved skip/pending support (mixing these in one block still crashed until the Unreleased fix)

### Improved
- Stack traces now show file, suite, and test context for better debugging
- Configuration validation logs warnings for unknown keys and type mismatches
- All DSL functions exposed to root and `.q` namespaces

## [0.1.0-alpha] - 2026-01-27
- Initial public release.
- Core test runner, snapshots, fixtures, mocking/spies, performance tests, coverage, discovery, and watch mode.
