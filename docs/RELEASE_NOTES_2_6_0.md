# resQ 2.6.0 release notes

resQ 2.6.0 is a minor release. It adds a setting for watch mode and an
option for embedded runs, lets a test file use the database it loads, and
removes the limits that 2.5.1 listed. It keeps the 2.x DSL, the report-v2
contract and the `resq-test-case-id-v3` identity algorithm, and adds no
report field. The full list is in the [changelog](../CHANGELOG.md).

## New

- `watchExclude` in `resq.json` names directories `resq watch` leaves out of
  its scan: `"hdb"`, `"202*"`, `"data/archive"`. The date partitions of an
  HDB are then not walked once a second. See
  [watch mode](WATCH.md#directories-to-leave-out).
- `.resq.run` accepts `rootLoad`, as `-root-load` on the command line.
- A load written as `system["l ", path]`, or without a closing semicolon, is
  followed by coverage as `system "l ", path;` was.

## A test file and its database

- A test file that loads a database at its top (`\l db`) can query it in its
  own tests, in the default mode and under `-root-load`, filters by `sym`
  included. Every test file is loaded before any suite runs, and the working
  directory, which q reads partitions from, was put back after each one; the
  partition metadata was the last loaded database's. Each suite of such a
  file now runs in its database's directory with its metadata, and two files
  can each load a database of their own.
- A test file whose load is cut short leaves nothing for the files after it:
  its mocks are restored, its cleanup tasks run, the fixtures it registered
  and the database it loaded are gone.
- Switching from one directory fixture to another gives root back the symbol
  lists the first one replaced.

## Coverage

- A function of any length gets statement and branch probes. A probe adds
  two constants to the function it is written into and q allows 239, so a
  function of about a hundred statements kept its entry probe only and made
  `-cov-lines-min` refuse the run. Such a function now gets probes that
  share their constants.
- A source file loaded through a linked directory, or a link to the file, is
  counted as the file it is. It was a second file, and 2 of 2 functions read
  as 50% (2/4).
- A call through either name of a function bound to two at once
  (`f:g:{...}`) is counted.
- `name::{...}` as a statement (a view) and `f:{...}` inside a table or
  dictionary literal (a column) are not listed as functions.
- More forms of self-recursion keep their statement probes (`.z.s x`,
  `.z.s . args`, `.z.s neg x`).

## Runs

- `-last-failed` forgets a failure whose file was deleted at the first run
  that finds the file gone; every `-last-failed` run announced it.
- A child killed from outside a moment before its `-isolateTimeout` is
  reported as killed, not as a timeout.
- The state lock is reclaimed when its `pid` file is empty. Such a lock made
  every run wait five seconds and write no history.
- A run setting a test defines where none was set is removed after the test.
- `.tst.callCount` for a function that was never spied on is 0; it gave the
  number of another spy's calls.
- `.tst.sleep` yields the CPU for a wait of 20 ms or more, honours a
  fraction of a millisecond, and ends when it was asked to.
- Test discovery over many directories takes about half the time.

## Upgrading from 2.5.1

No source changes are needed. Results can differ where 2.5.1 was wrong:

- line and branch coverage can rise for long functions, and function
  coverage for sources loaded through a link or called through the outer
  name of a chained assignment;
- `functionsFound` can fall where a view or a table column was listed;
- a test file that loaded a database at its top and worked around the
  missing working directory (a `cd` in each test, or `-isolate`) no longer
  needs to;
- a `watchExclude` entry that q's `like` cannot read is a configuration
  error.

## Known limits

- A function that holds more than about 220 constants of its own has no room
  for probes of either kind and keeps its entry probe only. The run names it.
- Two source files that define one global end a coverage run with an error
  that names it.
- Under coverage, a function that compares `.z.s` with its own name gets a
  different answer: the name holds the wrapper.
- A mock made at the top of a test file, outside any test, is undone before
  the tests run. Mock inside a test or in `before`.
