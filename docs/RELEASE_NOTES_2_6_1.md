# resQ 2.6.1 release notes

resQ 2.6.1 is a patch release. It lists again the functions that 2.6.0 left
out of coverage, and completes four things 2.6.0 changed. It adds no option
and no report field, and keeps the 2.x DSL, the report-v2 contract and the
`resq-test-case-id-v3` identity algorithm. The full list is in the
[changelog](../CHANGELOG.md).

## A regression in 2.6.0

2.6.0 stopped listing views as functions, and took every top-level `::` for
a view. These are assignments to a global, and coverage left their functions
out:

```q
.app.f::{[x] x+1}
f ::{[x] x+1}
a:1; f::{[x] x+1}
```

A function that was left out was neither found nor counted as not covered,
so a report could only read higher than it should. 2.6.1 lists them again.
A view is a bare name at the start of a line directly followed by `::`, and
only that is left out, with anything its expression would define.

If a project defines functions this way, its `functionsFound` rises again
with this release and its coverage can fall to what 2.5.1 reported.

## A test file and its database, under `-root-load`

2.6.0 let a test file read the database it loads at its top. Under
`-root-load` that held for one such file. Now:

- two test files that load a database with a table of the same name each
  read their own;
- a file with no database sees no table and no partition field of another
  file's;
- a file whose load is cut short leaves root as it was: the names it defined
  are removed and the ones it changed are put back;
- a file that loads a database and returns to the directory it started in
  leaves no partition metadata, in either mode.

## Coverage

- A call through an outer name of a chained assignment is counted when the
  names are in different namespaces (`outer:.other.inner:{...}`), when the
  lambda opens on the line below, and for a function that refers to itself
  with `.z.s`.
- A link is not a way round `-cov-exclude`: a file loaded through a linked
  directory is excluded when the path it was loaded by or the file it is
  matches. `-cov-include` matches either as well.
- A source is listed under the path of the file it is, whichever path loaded
  it first. A file that a link brings in from outside the project keeps the
  project's path.
- A table or dictionary literal written over several lines keeps its columns
  out of the function inventory.

## Watch mode

- A `watchExclude` entry with a slash is matched part by part, so
  `"202*/hdb*"` leaves out `2026/hdb_old`. 2.6.0 accepted the entry and left
  out nothing. See [watch mode](WATCH.md#directories-to-leave-out).

## Interrupts

- An isolated run interrupted with INT or QUIT stops the wrappers of its
  pooled children: they ignore those two signals and are sent TERM.

## Upgrading from 2.6.0

No source changes are needed. Results can differ where 2.6.0 was wrong:

- `functionsFound` rises, and coverage percentages can fall, where functions
  are assigned with `::`;
- a file reached only through a link past an exclusion is no longer in the
  report;
- a linked source can be listed under another path: the path of the file it
  is, when that is inside the project;
- in a `watchExclude` path a `*` no longer reaches across a slash: write
  `"a/*/c"` for what `"*/c"` matched two levels down.

## Known limits

- A function that holds more than about 220 constants of its own has no room
  for probes of either kind and keeps its entry probe only. The run names it.
- Two source files that define one global end a coverage run with an error
  that names it.
- Under coverage, a function that compares `.z.s` with its own name gets a
  different answer: the name holds the wrapper.
- A mock made at the top of a test file, outside any test, is undone before
  the tests run. Mock inside a test or in `before`.
- `--source` given twice keeps the last one. Give several directories as one
  comma-separated list: `--source src,lib`.
- In the default mode, a source file that returns to root with `\d .` defines
  the bare names after that line in root, where a test's unqualified names do
  not look, and coverage reports them as not defined. Run such a project
  with `-root-load`.
