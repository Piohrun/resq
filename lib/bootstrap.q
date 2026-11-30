/ lib/bootstrap.q - Clean & Robust Loader
/ resQ keeps its own helpers and state in .resq. `.utl` is the name of qutil's
/ namespace, and also what many teams call their own utilities: a codebase
/ that defined .utl.isDir or .utl.require with a different meaning used to
/ break resQ, and resQ used to overwrite theirs. resQ now reads nothing from
/ .utl. It only offers names there for existing test code (see the end of
/ this file), and never replaces one it did not put there itself.
/ Loaded on its own (`\l lib/init.q` in a host process) there is no command
/ line to answer for the q version: signal it.
if[.z.K < 4.0; '"resQ needs q 4.0 or newer; this is q ", string .z.K];
if[not `utl in key `; .utl: enlist[`]!enlist (::)];
if[not `loaded in @[key; `.resq; {`symbol$()}]; .resq.loaded: enlist ""];
/ .utl names resQ has set, with the value it gave each.
if[not `utlOffered in @[key; `.resq; {`symbol$()}]; .resq.utlOffered: (enlist `)!enlist (::)];
/ Set .utl.<name> when nobody else owns it: the name is absent, or it still
/ holds what resQ last put there.
.resq.offerUtl:{[name;val]
    present: name in key `.utl;
    ours: $[name in key .resq.utlOffered; .resq.utlOffered[name] ~ @[get; ` sv `.utl,name; {::}]; 0b];
    if[present and not ours; :0b];
    (` sv `.utl,name) set val;
    .resq.utlOffered[name]: val;
    1b
 };

/ qspec requires qutil, so a qspec shop's q.q usually loads qutil's bootstrap
/ before resQ starts. qutil owns .utl.require (packages on QPATH, signalling
/ on failure), .utl.PKGLOADING, .utl.FILELOADING and .utl.DEBUG. Overwriting
/ them broke `.utl.require "mypkg"` in migrated suites, so resQ keeps its own
/ loader state under .resq and only fills the .utl names qutil did not define.
.resq.bootKeys: @[key; `.resq; {`symbol$()}];
if[(not `qutilRequire in .resq.bootKeys) and `requireVH in key `.utl;
    .resq.qutilRequire: .utl.require];
.resq.hasQutil: `qutilRequire in @[key; `.resq; {`symbol$()}];

/ Anchor at the install root when resq.q has set it; falls back to "lib"
/ for direct invocations from inside the repo.
.resq.homeAtBoot: @[get; `.resq.HOME; {""}];
.resq.PKGLOADING: $[count .resq.homeAtBoot; .resq.homeAtBoot,"/lib"; "lib"];
if[not .resq.hasQutil; .resq.offerUtl[`PKGLOADING; .resq.PKGLOADING]];
if[not `DEBUG in key `.resq; .resq.DEBUG: 0b];

/ OS Detection Utilities
.resq.util.OS: $[(string .z.o) like "l*"; `linux; (string .z.o) like "m*"; `macos; `windows];
.resq.util.isLinux: .resq.util.OS = `linux;
.resq.util.isMac: .resq.util.OS = `macos;
.resq.util.isWindows: .resq.util.OS = `windows;

.resq.require: {[path]
  / Convert to string
  p: $[10h=abs type path; path; string path];
  
  / Validation: ignore empty, namespace-like, or bracketed paths. A leading
  / dot alone does not make a namespace: ./src/x.q and ../lib/x.q are paths,
  / and so is a dot-file that exists.
  namespaceLike: (p like ".*") and not any (p like "./*"; p like "../*"; .resq.util.pathExists p);
  if[(not count p) or namespaceLike; :(::)];
  / Check for leading bracket safely
  if["[" = first p; :(::)];
  
  / Track dependency
  if[not `testDeps in key `.resq; .resq.testDeps: ()!()];
  if[`FILELOADING in key `.resq;
     caller: .resq.util.pathToHsym .resq.FILELOADING;
     req: .resq.util.pathToHsym p;
     .resq.testDeps[caller]: distinct except[ (),.resq.testDeps[caller], req; (::) ];
  ];
  if[count .resq.testDeps; .resq.testDeps: (key[.resq.testDeps] except hsym `) # .resq.testDeps];

  / Avoid double loading
  if[any p ~/: .resq.loaded; :(::)];

  if[.resq.DEBUG; -1 "DEBUG: loading ", p];
  
  / Try load. A file that cannot be loaded is an error, as it is for `\l`:
  / a warning here let a test file run without the code it asked for, and
  / pass. The one quiet case is the optional coverage module being absent.
  failure: "";
  res: @[{.resq.util.loadQFile x; 1b}; p; { [p;e]
    / Coverage is loaded lazily by the runner only when -cov is passed, so a
    / MISSING coverage.q is expected and stays quiet. One that EXISTS but fails
    / to load is a real defect: suppressing that hid a half-loaded coverage
    / module -- initCoverage defined, generateLCOV not -- behind the vague
    / "Coverage LCOV generator not available", and cost a long bisect to find.
    quiet: (p like "*coverage.q") and not .resq.util.pathExists p;
    if[quiet; :0b];
    if[(not "/" in p) and not p like "*.q";
        -1 "  '", p, "' looks like a qutil package name. qspec ran with qutil, whose ",
           ".utl.require finds packages on QPATH; load qutil's bootstrap (q.q or ",
           "QINIT) before resQ and resQ will hand package names to it."];
    `resqRequireFailed, enlist "failed to load ", p, ": ", e
  }[p]];
  if[not -1h = type res; 'last res];
  
  if[res;
    .resq.loaded,: enlist p;

    / If coverage is enabled and the coverage module is loaded, instrument
    / any .q file that is loaded through .utl.require.
    / This branch used to be guarded by ``if[`tst in key `.]``, which is ALWAYS
    / false -- q's root key list does not report child namespaces (`key `.` is
    / empty even when .tst exists, while `key `.tst` works). The whole branch
    / was therefore dead and NOTHING loaded via .utl.require was ever
    / instrumented. Probe the namespace directly instead.
    tstKeys: @[key; `.tst; {`symbol$()}];
    covSuppressed: 1b ~ @[get; `.tst.coverageLoading; 0b];
    if[not covSuppressed;
      if[all `instrumentFile`coverageEnabled in tstKeys;
        / Parenthesised deliberately: q evaluates right-to-left with uniform
        / precedence, so the bare form parsed as
        / `p like ("*.q" and (not p like "*coverage.q"))` and signalled 'type.
        if[.tst.coverageEnabled and (p like "*.q") and (not p like "*coverage.q");
          covPath: $[p like ":*"; 1 _ p; p];
          covAbs: $[`resolvePath in key `.tst; .tst.resolvePath covPath; covPath];
          @[.tst.instrumentFile; covAbs; {[cp;e]
              -1 "WARNING: coverage instrumentation failed for ", cp, ": ", e
          }[covAbs]];
        ];
      ];
    ];
  ];
 };

/ With qutil present, an existing path still loads through resQ (coverage and
/ watch-mode dependency tracking); anything else is a qutil package name.
.resq.requireOrQutil:{[path]
  p: $[10h=abs type path; path; string path];
  $[.resq.util.pathExists p; .resq.require path; .resq.qutilRequire path]
 };
/ With qutil, .utl.require is wrapped so paths still load through resQ. Without
/ it, resQ offers its own require, and leaves alone a .utl.require that some
/ other library (a team's own loader) defined first.
$[.resq.hasQutil; .utl.require: .resq.requireOrQutil; .resq.offerUtl[`require; .resq.require]];

/ ============================================================================
/ Path Utilities
/ ============================================================================

/ Convert any path representation to a clean string
/ Handles: strings, symbols, hsym symbols, file handles
.resq.util.pathToString:{[p]
    $[10h = type p; $[p like ":*"; 1 _ p; p];
      -11h = type p; $[(s:string p) like ":*"; 1 _ s; s];
      p]
 };

/ Convert any path to hsym (file handle symbol)
.resq.util.pathToHsym:{[p] hsym `$.resq.util.pathToString p};

/ Load a q file or directory as `\l <path>` does. A path without whitespace
/ goes straight to q, so the working directory stays where it is while the
/ file loads: an application that loads its own files by paths relative to
/ the project root (`\l src/util.q` inside src/app.q) keeps working, as it
/ does under plain q.
/ q's `system "l <path>"` splits a path containing spaces, whereas
/ `system "cd <dir>"` accepts the rest of the command as one directory. Only
/ such a path is loaded through its basename while visiting its parent, and
/ the working directory is that parent for the duration of the load.
/ q source-file loads leave cwd unchanged; directory/database loads deliberately
/ change it to the loaded root. Preserve that native distinction, and always
/ restore cwd on error.
.resq.util.loadQFile:{[path]
    s:.resq.util.pathToString path;
    if[0=count s;'"cannot load an empty q path"];
    if[not any s in " \t"; :system "l ",s];
    if[not "/"=first s;s:(system "cd"),"/",s];
    slashes:where s="/";
    at:last slashes;
    dir:$[0=at;"/";at#s];
    base:(1+at)_s;
    previous:system "cd";
    isDirectory:.resq.util.isDir s;
    outcome:@[
        {[pair]system "cd ",pair 0;system "l ",pair 1;(0b;"")};
        (dir;base);
        {[e](1b;e)}];
    if[(first outcome) or not isDirectory;system "cd ",previous];
    if[first outcome;'last outcome];
    ::
 };

/ Normalize path - resolve . and .. components
.resq.util.normalizePath:{[path]
    s: (), .resq.util.pathToString path;
    parts: "/" vs s;
    isAbs: (count s) and "/" = first s;
    stack: {[isAbs;state;p]
        $[p ~ "..";
            $[(count state) and not (last state) ~ ".."; -1 _ state;
              isAbs; state;
              state, enlist ".."];
          (p ~ enlist ".") or (0 = count p); state;
          state, enlist p]
    }[isAbs]/[(); parts];
    result: $[isAbs; "/"; ""], "/" sv stack;
    $[0 = count result; "."; result]
 };

/ Check if path exists (file or directory)
.resq.util.pathExists:{[p] not () ~ key .resq.util.pathToHsym p};

/ Check if path is a directory
.resq.util.isDir:{[p] k: key .resq.util.pathToHsym p; $[() ~ k; 0b; 11h = type k; 1b; 0b]};

/ Check if path is a file
.resq.util.isFile:{[p] k: key .resq.util.pathToHsym p; $[() ~ k; 0b; 11h = type k; 0b; 1b]};

/ Quote a path for POSIX shell commands.
.resq.util.shellQuote:{[p]
    s: .resq.util.pathToString p;
    $[.resq.util.isWindows;
        "\"", ssr[s; "\""; "\\\""], "\"";
        "'", ssr[s; "'"; "'\"'\"'"], "'"]
 };

/ The launcher leaves this marker in its guard directory when it is told to
/ stop (INT, TERM, HUP, QUIT), before it signals q. A busy q does not stop at
/ a signal: it went on to start the next batch of isolated children, and to
/ write a report and state files from a run that had been cut short. The
/ marker holds the exit status the launcher leaves with. An isolated child
/ runs with an empty RESQ_RUN_GUARD_DIR, so only the run the launcher started
/ looks for it; without a launcher there is nothing to look for.
/ .
/ The guard directory belongs to the one q the launcher started. A test
/ that starts `q resq.q ...` itself hands its environment on, and that
/ second run wrote its own markers into the first run's directory: its
/ `complete` stood for a run that had not completed. The first q to arm the
/ guard writes its PID there; a process that finds another's has no guard.
.resq.guardDir: {[dir]
    if[0 = count dir; :""];
    owner: @[read0; hsym `$dir, "/armed"; {[e] ()}];
    $[(0 = count owner) or (first owner) ~ string .z.i; dir; ""]
  } getenv `RESQ_RUN_GUARD_DIR;
.resq.interruptMarker: {[dir] $[count dir; hsym `$dir, "/interrupted"; `]} .resq.guardDir;
/ Beside it, the run notes each test as it starts and ends. A q that dies in
/ the middle of a test (out of memory under -w, a crash, an exit) leaves no
/ report and says nothing; the launcher reads the last line and names the
/ test. See .tst.noteTestProgress.
.resq.runningMarker: {[dir] $[count dir; hsym `$dir, "/running"; `]} .resq.guardDir;
/ The launcher writes its own PID there too. q runs in a session of its own,
/ so when the launcher is killed outright (SIGKILL, the OOM killer) nothing
/ reaches q: it ran on to the end, its isolated children with it, for a
/ caller that had gone. Without its launcher the run stops as if told to.
.resq.launcherPid: {[dir]
    if[0 = count dir; :0Nj];
    text: @[read0; hsym `$dir, "/launcher"; {[e] ()}];
    $[count text; "J"$first text; 0Nj]
  } .resq.guardDir;
.resq.launcherCheckedAt: 0Np;
.resq.launcherWasGone: 0b;
/ From /proc where there is one, every time it is asked: a look costs about
/ a microsecond. Elsewhere with `kill -0`, which changes nothing but costs a
/ process, so at most once a second.
.resq.util.launcherGone:{[]
    if[null .resq.launcherPid; :0b];
    if[.resq.launcherWasGone; :1b];
    pid: string .resq.launcherPid;
    if[.resq.util.isLinux;
        :.resq.launcherWasGone: () ~ @[key; hsym `$"/proc/", pid, "/stat"; {[e] ()}]];
    if[(not null .resq.launcherCheckedAt) and 0D00:00:01 > .z.p - .resq.launcherCheckedAt; :0b];
    .resq.launcherCheckedAt: .z.p;
    .resq.launcherWasGone: "1" ~ last @[system; "sh -c 'kill -0 ", pid, " 2>/dev/null; echo $?'"; {[e] enlist "0"}]
 };
.resq.util.runInterrupted:{[]
    if[null .resq.interruptMarker; :0b];
    if[not () ~ @[key; .resq.interruptMarker; {[e] ()}]; :1b];
    .resq.util.launcherGone[]
 };
.resq.util.interruptExitCode:{[]
    text: @[read0; .resq.interruptMarker; {[e] ()}];
    code: $[count text; "J"$first text; 0Nj];
    / no word from the launcher: it was killed
    $[not null code; code; .resq.launcherWasGone; 137; 130]
 };
/ Leave a run that was stopped. A launcher that is gone left its guard
/ directory, and the scratch of any isolated children in it, behind: q
/ takes it away, the children being stopped by then.
.resq.util.leaveInterrupted:{[]
    code: .resq.util.interruptExitCode[];
    if[.resq.launcherWasGone and count .resq.guardDir;
        @[system; "rm -rf -- ", .resq.util.shellQuote[.resq.guardDir], " 2>/dev/null; true"; {[e] ::}]];
    exit code
 };

/ Root directory for scratch files, honouring TMPDIR. On many systems /tmp is
/ tmpfs (RAM-backed), so anything written there costs memory rather than disk —
/ respecting TMPDIR lets a caller point scratch at real storage.
/ Returns a normalized absolute path with no trailing slash.
.resq.util.tempRoot:{[]
    root: getenv `TMPDIR;
    if[0 = count root; root: "/tmp"];
    root: .resq.util.normalizePath root;
    if[(0 = count root) or not "/" = first root; root: "/tmp"];
    $[(1 < count root) and "/" = last root; -1 _ root; root]
 };

/ Ensure a directory exists. Centralizes shell use and path quoting.
.resq.util.ensureDir:{[path]
    p: .resq.util.normalizePath path;
    if[0 = count p; p: "."];
    if[not .resq.util.tryEnsureDir p;
        -1 "WARNING: Failed to create directory ", p];
    p
 };

/ Make a directory, with its parents, and say whether it is there. Nothing
/ is printed: mkdir's own "Permission denied" went straight to the terminal,
/ beside the warning above, once for every file that wanted the directory.
.resq.util.tryEnsureDir:{[path]
    p: .resq.util.normalizePath path;
    if[0 = count p; p: "."];
    if[.resq.util.isDir p; :1b];
    cmd: $[.resq.util.isWindows; "mkdir ", .resq.util.shellQuote p;
        "mkdir -p -- ", .resq.util.shellQuote[p], " 2>/dev/null; true"];
    @[system; cmd; {[e] ()}];
    .resq.util.isDir p
 };

/ ============================================================================

/ The helpers above under their old .utl names, for test code written against
/ them. Each is offered only where the name is free.
{[name] .resq.offerUtl[name; .resq.util name]} each (key .resq.util) except `;

.tst.die: {[x] exit x};

/ Remaining positional arity of a q callable (lambda, primitive, projection,
/ or composition), or 0Nj when it cannot be determined safely. Shared by
/ mocking (lib/mock.q) and coverage (lib/coverage/wrappers.q).
.resq.util.funcArity:{[fn]
    t: type fn;
    $[100h = t; "j"$count (value fn) 1;
      101h = t; 1j;
      102h = t; 2j;
      104h = t;
        [p: value fn;
         ba: .z.s first p;
         $[null ba; 0Nj; 1j | ba - "j"$sum not (1 _ p)~\:(::)]];
      105h = t; .z.s last value fn;
      0Nj]
 };

/ Guard root-namespace DSL aliases so embedded host processes can opt out
/ via `.resq.noRootExports: 1b` or `RESQ_NO_ROOT_EXPORTS=1` without losing
/ `.tst.*` / `.tst.dsl.*` bindings.
.resq.exportRootDsl:{[]
    env: (), getenv `RESQ_NO_ROOT_EXPORTS;
    not (1b ~ @[get; `.resq.noRootExports; 0b]) or any env ~/: (enlist "1"; "true"; "TRUE")
 };

/ The root is shared with the host application. Test source binds to the
/ canonical .tst DSL, so it can still use names that the host already owns.
.resq.installRootDsl:{[exports]
    if[not .resq.exportRootDsl[]; :()];
    names:(key exports) except key `.;
    {[k;v] (` sv `.,k) set v}'[names;exports names];
    ::
 };

/ Canonical empty results table. Defined here so every module (bootstrap
/ order: bootstrap -> init -> dsl/internals -> runner) can call it without
/ re-typing the schema. Returns a fresh table each call -- it's a builder,
/ not a shared instance, to avoid accidental aliasing.
.resq.state.emptyResults:{[]
    columns:`suite`description`status`message`time`startedAt`finishedAt`failures`assertsRun`file`line`namespace`tags`output,
        `testId`caseId`kind`parameters`attempts`retried`flaky`attemptHistory`parameterCases`property`diagnostics`snapshots`benchmark`quarantine,
        `failureDetails`errorDetail`skipReason;
    flip columns!(
        `symbol$(); `symbol$(); `symbol$(); (); `timespan$(); (); (); (); `int$();
        (); `int$(); (); (); ();
        (); (); `symbol$(); (); `int$(); `boolean$(); `boolean$(); (); (); (); (); (); (); ();
        (); (); ())
 };
