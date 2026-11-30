# resQ 2.5.1 release notes

resQ 2.5.1 is a patch release. It removes the limits that 2.5.0 listed, and
fixes what turned up in the same code while they were reproduced. It keeps
the 2.x DSL, the report-v2 contract and the `resq-test-case-id-v3` identity
algorithm, and adds no report field. The full list is in the
[changelog](../CHANGELOG.md).

## A partitioned database as a directory fixture

q defines what a database load brings in the namespace that is current, and
resolves the domain of an enumerated column in root. A test file runs in a
namespace of its own unless `-root-load` is on, and the fixture helpers
looked for these names in root only.

- ``select from t where sym=`x`` works on a fixture; it signalled `'sym`.
  The symbol lists a fixture brings are also set in root while it is loaded,
  and root gets back what it held.
- A second test of the suite can ask for the same fixture. It failed with
  `./2020.01.01/t/sym. OS reports: No such file or directory`, also under
  `-root-load`.
- A database the suite had loaded itself reads correctly after a fixture is
  restored or fails to load. It read as empty, without an error.

## A suite leaves the q process as it found it

- Every `.z` name a program may assign and every session setting q reports
  back is restored after each suite and after an embedded run. `.z.ac`,
  `.z.pm`, `.z.pq`, `.z.pd`, `.z.ex` and `.z.ey`, and `\C`, `\e`, `\g`, `\o`,
  `\s`, `\T`, `\W` and `\z`, stayed as one test file left them.
- A port a suite leaves listening still fails the run, and is now closed for
  the suites after it.
- A handler or setting that cannot be put back is a cleanup error.
- Mocks that overlap are undone in the reverse of the order they were made.
  A member mocked after its namespace kept the mock's value for the rest of
  the suite.

## Coverage reaches more functions

A function kept its entry probe and lost every statement and branch probe,
with the warning `has no statement probes; its lines are not counted`, when:

- its parameter list closed on a later line than it opened (`f:{[a;` /
  `b]`);
- a statement started with a string (`"n=",string x`), or its body was one
  string.

Also:

- A function with an empty body (`{[x]}`) is counted by its entries and is
  not held to statement completeness; it made `-cov-lines-min` refuse the
  run as partly instrumented.
- A function whose lambda opens on the line below its name is listed.
  Coverage did not report it and `resq mutate` made no mutant of it.
- When a body does not compile with its probes, the warning gives q's error.

## Coverage runs that failed and now pass

- A test file may stub a function of the source it loaded, and an
  application may bind its handlers when it starts. The value stays where
  the program put it, its calls are not counted, and the run lists the
  function with those it could not measure (`was replaced while it was
  measured`). The run ended with `Coverage restoration failed: live
  definition is not the owned wrapper`; the same run without coverage
  passed.
- Source files that define the same names are measured apart when each is
  loaded by its own test file, as `init` and `upd` are in the process files
  of a kdb+ system. The second load was reported as `live definition changed
  while an owned wrapper was registered`.
- An embedded coverage run puts a function written without a namespace back
  where the test file loaded it. The host got a root function it never had,
  and the next run after the source changed failed.

## Upgrading from 2.5.0

No source changes are needed. Results can differ where 2.5.0 was wrong:

- line and branch coverage can rise for the functions listed above, and
  `functionsFound` can rise where a lambda opens below its name;
- a function with an empty body is no longer counted in
  `statementFunctionsEligible`;
- a suite that changes one of the newly watched `.z` names or settings
  prints a `Restoring` warning, as it did for the others;
- a coverage run whose only fault was a replaced function exits 0 with a
  warning. A gate such as `-cov-min` still decides on the figures.

## Known limits

- A function of roughly a hundred statements or more keeps its entry probe
  and gets no statement probes: q allows 239 constants in one function and a
  probe adds up to two. The run names the function and says why.
- Two source files that define one global, such as both loaded by one test
  file, end a coverage run with an error that names it.
- A database a test file loads itself with `\l` is not a fixture: in the
  default mode its `sym` file stays in the file's namespace and a filter by
  `sym` fails. Load it as a fixture or run with `-root-load`.
- A source reached through a symlinked directory is counted as a second
  file.
- What a test file defines before it fails to load (a mock, a registered
  fixture or cleanup task, a loaded database) is still there for the next
  file in a plain run; `-isolate` separates them.
