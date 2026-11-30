/ Tests for the static analysis helpers used by discover/coverage/deps.

.tst.desc["Static analysis: path helpers"]{
    should["toStr return strings unchanged and stringify symbols"]{
        .tst.static.toStr["hello"] musteq "hello";
        .tst.static.toStr[`hello] musteq "hello";
    };

    should["getDir return the directory portion of a path"]{
        .tst.static.getDir["lib/runner.q"] musteq "lib/";
        .tst.static.getDir["a/b/c.q"] musteq "a/b/";
        / no slash means no directory
        .tst.static.getDir["runner.q"] musteq "";
        .tst.static.getDir[""] musteq "";
    };

    should["getBase return the basename of a path"]{
        .tst.static.getBase["lib/runner.q"] musteq "runner.q";
        .tst.static.getBase["a/b/c.q"] musteq "c.q";
        .tst.static.getBase["runner.q"] musteq "runner.q";
    };

    should["normalizePath strip a leading base directory"]{
        .tst.static.normalizePath["lib/runner.q"; "lib"] musteq "runner.q";
        .tst.static.normalizePath["lib/runner.q"; "lib/"] musteq "runner.q";
        / unrelated base leaves path unchanged
        .tst.static.normalizePath["lib/runner.q"; "src"] musteq "lib/runner.q";
        / hsym-style ":" prefixes are stripped before comparison
        .tst.static.normalizePath[":lib/runner.q"; ":lib"] musteq "runner.q";
    };
};

.tst.desc["Static analysis: findDeps"]{
    should["static analysis exact symbols"]{
        source: (".app.runAll[]";
                 "\".app.run\"";
                 "/ .app.run[]";
                 ".app.run[]");
        tokens: .tst.static.symbolTokens source;
        must[".app.run" in tokens; "live fully-qualified symbol must be found"];
        must[".app.runAll" in tokens; "longer symbol must remain distinct"];
        (sum tokens ~\: ".app.run") musteq 1i;

        maskedOnly: ("\".hidden.call[]\""; "/ .hidden.call[]");
        must[not .tst.static.hasExactSymbol[maskedOnly; ".hidden.call"];
             "strings and comments must not create dependencies"];
    };

    should["pick out dotted-namespace references"]{
        body: "{ .foo.bar[x] + .baz.qux y }";
        deps: .tst.static.findDeps[body; ""];
        (`$".foo.bar") mustin deps;
        (`$".baz.qux") mustin deps;
    };

    should["skip kdb+ built-in namespaces"]{
        body: "{ .Q.s1 x; .z.p; .j.j y; .h.hu z; .kx.foo[] }";
        deps: .tst.static.findDeps[body; ""];
        / All of these should be filtered out.
        deps mustmatch `symbol$();
    };

    should["exclude the function's own name"]{
        body: "{ .my.helper[x] }";
        deps: .tst.static.findDeps[body; ".my.helper"];
        must[not (`$".my.helper") in deps; "self-name should be excluded"];
    };

    should["ignore dependencies written only in strings or comments"]{
        body: "{ .live.call[]; \".fake.string[]\"; / .fake.comment[]";
        deps: .tst.static.findDeps[body; ""];
        deps mustmatch enlist `$".live.call";
    };
};

.tst.desc["Static analysis: file walking"]{
    should["findSources accept a single q file path"]{
        tf: .tst.tempFile ".q";
        (hsym `$tf) 0: enlist "show 1+1";
        srcs: .tst.static.findSources tf;
        / Returns absolute symbol; we just need the basename to match.
        must[any (string srcs) like "*", .tst.static.getBase tf;
             "findSources on a single file must return that file"];
    };

    should["exploreFile pick up function definitions with arities"]{
        tf: .tst.tempFile ".q";
        contents: ("/ sample"; "add:{[x;y] x+y}"; "id:{[v] v}");
        (hsym `$tf) 0: contents;
        fns: .tst.static.exploreFile tf;
        / Two function rows, ordered as in source.
        (count fns) musteq 2;
        / exec returns a list; symbol equality via mustmatch.
        (exec name from fns) mustmatch `add`id;
        (exec count each args from fns) mustmatch 2 1;
    };

    should["exploreFile detect a space after the definition colon"]{
        tf: .tst.tempFile ".q";
        / `f: {` (space after colon) must be detected, same as `f:{`.
        contents: ("f: {[x] x}"; "g:{[y] y}");
        (hsym `$tf) 0: contents;
        fns: .tst.static.exploreFile tf;
        (exec name from fns) mustmatch `f`g;
    };

    should["exploreFile not treat indexing as a lambda argument list"]{
        tf: .tst.tempFile ".q";
        contents: ("indexed:{x[0]+1}"; "declared:{ [x;y] x+y }");
        (hsym `$tf) 0: contents;
        fns: .tst.static.exploreFile tf;
        (exec name from fns) mustmatch `indexed`declared;
        (exec count each args from fns) mustmatch 0 2;
    };

    should["exploreFile reset namespace on \\d ."]{
        tf: .tst.tempFile ".q";
        / `\d .a` enters namespace, `\d .` resets to root. The reset must
        / produce a bare `g`, never a `..g` (invalid q).
        contents: ("\\d .a"; "f:{[x] x+1}"; "\\d ."; "g:{[y] y}");
        (hsym `$tf) 0: contents;
        fns: .tst.static.exploreFile tf;
        (exec name from fns) mustmatch `.a.f`g;
    };

    / exploreFile had a lexer of its own that knew no block comments, and it
    / took any `name:{` for a function: resq discover and coverage listed
    / values computed by a lambda, and functions that are commented out.
    should["exploreFile list only functions that a file defines"]{
        tf: .tst.tempFile ".q";
        contents: (
            "f:{x+1}";
            enlist "/";
            "commented:{x+2}";
            enlist "\\";
            "applied:{x+3} 4";
            "indexed:{x+4}[]";
            "projected:{x+y}[1]";
            "if[1b;";
            "    conditional:{x+5}];";
            "withComment:{x+6}  / a note";
            "g:{x+7};");
        (hsym `$tf) 0: contents;
        fns: .tst.static.exploreFile tf;
        (exec name from fns) mustmatch `f`conditional`withComment`g;
    };

    should["exploreFile not take a function inside a block for one of the file's"]{
        tf: .tst.tempFile ".q";
        contents: (
            ".tst.desc[\"d\"]{";
            "  helper:{x+1};";
            "  should[\"s\"]{ 1 musteq 1 };";
            " };";
            "table[`k]:{[a]";
            "  inner:{a+1};";
            "  inner a};";
            "top:{x}");
        (hsym `$tf) 0: contents;
        fns: .tst.static.exploreFile tf;
        (exec name from fns) mustmatch enlist `top;
    };

    should["share exact lambda spans while preserving coverage and mutation eligibility"]{
        path:.tst.tempFile ".q";
        lines:("\\d .sharedinv";
            "f:{x+1}; g:{x+2};";
            "f::{[x] local:{x+3};local x};";
            "`installed set {x};";
            "if[1b;";
            "  guarded:{x+4}];";
            "projected:f[;];";
            "applied:{x+5} 2;";
            "use:({x};{x+6});";
            "\\d .");
        (hsym `$path) 0:lines;
        source:.tst.static.sourceFile path;
        found:source`lambdas;
        / Line 3 defines a view, which q keeps in root: .sharedinv.f is still
        / the lambda of line 2.
        found[`name] mustmatch `.sharedinv.f`.sharedinv.g`.sharedinv.installed`.sharedinv.guarded;
        found[`mutable] mustmatch 1100b;
        (found[`col] 1) musteq 12;
        (found[`text] 1) mustmatch "{x+2}";
        (found[`endCol] 1) musteq 16;
        candidates:.tst.mutate.functionsIn path;
        candidates[`name] mustmatch 2#found`name;
        candidates[`text] mustmatch 2#found`text;
        coverage:.tst.static.coverageRows[source;`symbol$()];
        coverage[`name] mustmatch `.sharedinv.f`.sharedinv.g`.sharedinv.installed`.sharedinv.guarded`.sharedinv.projected;
        (coverage[`line] 0 1) mustmatch 2 2;
        ((.tst.static.exploreFile path)`srcFile) mustmatch 4#`$path;
    };

    should["not list a view or a column of a table literal as a function"]{
        / `name::{...}` as a statement defines a view, in root whatever \d says,
        / and `f:{...}` inside ([] ...) or ([...] ...) names a column or a key.
        / Listed, each was a function that is never defined: 0 hits for ever.
        lines:("\\d .inv";
            "plain:{[x] x};";
            "aView::{[x] x+1};";
            "lazyView::innerViewFn:{[x] x+2};";
            "/ Dotted ::, spaced ::, and post-semicolon :: are global assignments, not views.";
            ".inv.dotted::{[x] x+3};";
            "a:1; semiFn::{[x] x+4};";
            "spaced :: {[x] x+5};";
            "t:([] a:1 2; col:{[x] x});";
            "mt:(";
            "  []";
            "  a:1 2;";
            "  mcol:{[x] x}";
            "  );";
            "kt:([id:1 2] col2:{[x] x});";
            "mkt:(";
            "  [mk:{[x] x}]";
            "  v:1";
            "  );";
            "d:([key1:{[x] x}] v:1);";
            "/ Assignments in a list, an argument or a condition are assignments.";
            "lst:(inList:{[x] x};1);";
            "if[1b; inIf:{[x] x}];";
            ".inv.call[1; inArg:{[x] x}];";
            "/ Inside a function :: assigns a global; the lambda is not a definition of the file.";
            "outer:{[x] inner::{[y] y}; x};";
            "\\d .");
        found:(.tst.static.sourceInventory lines)`lambdas;
        found[`name] mustmatch `.inv.plain`.inv.dotted`.inv.semiFn`.inv.spaced`.inv.inList`.inv.inIf`.inv.inArg`.inv.outer;
        (.tst.static.inTableLiteral["t:([] a:1 2; f:";15]) musteq 1b;
        (.tst.static.inTableLiteral["t:(\n  []\n  f:";13]) musteq 1b;
        (.tst.static.inTableLiteral["d:([k:";6]) musteq 1b;
        (.tst.static.inTableLiteral["d:(\n  [k:";9]) musteq 1b;
        (.tst.static.inTableLiteral["l:(f:";5]) musteq 0b;
        (.tst.static.inTableLiteral["l:(\n  f:";8]) musteq 0b;
        (.tst.static.inTableLiteral["g[1; f:";7]) musteq 0b;
        (.tst.static.inTableLiteral["f:";2]) musteq 0b;
    };

    should["find a lambda that opens on the line below its name"]{
        lines:(".late.f:";
            " {[a]";
            "    a + 1";
            " };";
            ".late.g:  / the name, then a comment";
            "    {[a] a + 2};";
            "/ An argument on a continuation line is not a definition.";
            ".late.list: (`a;";
            " {[x] x});";
            ".late.call[`x;";
            " {[x] x}];";
            "{[x] x} 1;";
            ".late.h:{[a] a + 3};");
        found:(.tst.static.sourceInventory lines)`lambdas;
        found[`name] mustmatch `.late.f`.late.g`.late.h;
        / The definition is listed at the line and column its lambda opens.
        found[`line] mustmatch 2 6 13;
        found[`col] mustmatch 2 5 9;
        found[`endLine] mustmatch 4 6 13;
        (found[`text] 0) mustmatch "{[a]\n    a + 1\n }";
        found[`mutable] mustmatch 111b;
    };

    should["load static_analysis.q standalone and run coverageRows without preloading loader.q"]{
        cmd: "q -q -u 1 < /dev/null 2>&1";
        script: .tst.tempFile ".q";
        (hsym `$script) 0: (
            "system \"l \", (getenv `RESQ_HOME), \"/lib/bootstrap.q\";";
            "system \"l \", (getenv `RESQ_HOME), \"/lib/static_analysis.q\";";
            "src: .tst.static.sourceInventory enlist \"a:+[1;]; b:+[2;]\";";
            "rows: .tst.static.coverageRows[src; `symbol$()];";
            "if[not (rows`name) ~ `a`b; -2 \"FAIL: unexpected rows\"; exit 1];";
            "exit 0");
        runCmd: "RESQ_HOME=", .utl.shellQuote[.resq.HOME], " q ", .utl.shellQuote[script], " -q 2>&1; echo exit=$?";
        out: @[system; "sh -c ", .utl.shellQuote runCmd; {[e] enlist "exit=-1"}];
        (last out) musteq "exit=0";
    };

    should["exploreFile not follow a namespace switch inside a block"]{
        tf: .tst.tempFile ".q";
        contents: (
            ".tst.desc[\"d\"]{";
            "  system \"d .inner\";";
            "  helper:{x};";
            " };";
            "top:{x}");
        (hsym `$tf) 0: contents;
        fns: .tst.static.exploreFile tf;
        (exec name from fns) mustmatch enlist `top;
    };
};

.tst.desc["block comments nest, as in q"]{
  should["keep a region commented out around an inner block comment"]{
    src: ("a:1"; "/"; "old"; "/"; "inner"; "\\"; "b:2"; "\\"; "c:3");
    masked: .tst.static.maskLines src;
    (trim each masked) musteq ("a:1"; ""; ""; ""; ""; ""; ""; ""; "c:3");
  };
  should["read the same structure in the load graph lexer"]{
    / "\n" vs gives one-character lines as strings, as read0 does.
    lx: .tst.loadGraph.lex "\n" vs "a:1\n/\n/\n\\\nb:\"x.q\"\n\\\nc:\"y.q\"\n\\\nd:\"z.q\"";
    / b is inside the outer comment; c is live; the last lone backslash ends
    / the script, so d is not read.
    (lx[`txt] like "*x.q*") musteq 0b;
    (lx[`txt] like "*y.q*") musteq 1b;
    (lx[`txt] like "*z.q*") musteq 0b;
  };
  should["drop the nested region when preprocessing a test file"]{
    out: .tst.preprocessScript ("a:1;"; "/"; "/"; "\\"; "b:2;"; "\\"; "c:3;");
    (out where 0 < count each out) musteq ("a:1;"; "c:3;");
  };
 };

.tst.desc["discover follows both ways of entering a namespace"]{
  should["qualify functions defined after system \"d .ns\", as after \\d .ns"]{
    dir: .resq.util.tempRoot[], "/resq_discover_ns_", string[.z.i], "_", string `long$.z.p;
    .resq.util.ensureDir dir;
    .tst.registerCleanup[{[d] @[system; "rm -rf -- ", .resq.util.shellQuote d; {}]}; enlist dir];
    (hsym `$dir, "/a.q") 0: ("system \"d .orders\";"; "create:{[x] x+1};"; "system \"d .\";"; "top:{[x] x};");
    (hsym `$dir, "/b.q") 0: ("\\d .users"; "add:{[x] x+1};"; "\\d ."; "plain:{[x] x};");
    names: {[f] exec name from .tst.exploreFile hsym `$f};
    (asc names dir, "/a.q") musteq asc `.orders.create`top;
    (asc names dir, "/b.q") musteq asc `.users.add`plain;
  };
 };

/ discover from the command line: a path that is not there, and no paths.
.tst.desc["discover refuses a command it cannot answer #slow"]{
  should["fail when the source or the test path does not exist, and when no paths are given"]{
    wd: .resq.util.tempRoot[], "/resq_discover_cli_", string[.z.i], "_", string `long$.z.p;
    .resq.util.ensureDir wd, "/src";
    .resq.util.ensureDir wd, "/tests";
    .tst.registerCleanup[{[d] @[system; "rm -rf -- ", .resq.util.shellQuote d; {}]}; enlist wd];
    (hsym `$wd, "/src/m.q") 0: enlist ".m.f:{[x] x+1};";
    (hsym `$wd, "/tests/test_m.q") 0: enlist ".tst.desc[\"m\"]{ should[\"f\"]{ .m.f[1] musteq 2; }; };";
    run: {[wd;args]
        cmd: "cd ", .resq.util.shellQuote[wd], " && ", .resq.util.shellQuote[.resq.HOME, "/bin/resq"],
            " discover ", args, " -outDir out 2>&1; echo exit=$?";
        @[system; "sh -c ", .resq.util.shellQuote cmd; {[e] enlist "exit=-1"}]}[wd];
    (last run "src tests") musteq "exit=0";
    missing: run "nope tests";
    (last missing) musteq "exit=1";
    (any missing like "*the source path does not exist: nope*") musteq 1b;
    (last run "src nope") musteq "exit=1";
    none: run "";
    (last none) musteq "exit=1";
    (any none like "*discover needs a source path and a test path*") musteq 1b;
    / nothing was written into the project for the commands that failed
    .resq.util.pathExists[wd, "/coverage_report.html"] musteq 0b;
  };
 };

/ A linked directory that points at an ancestor made the walk recurse until
/ the OS refused the path: `resq watch` and `resq mutate <dir>` died with
/ "Too many levels of symbolic links".
.tst.desc["findSources and symbolic links"]{
  before{
    dir: .resq.util.tempRoot[], "/resq_srclinks_", string[.z.i], "_", string `long$.z.p;
    .resq.util.ensureDir dir, "/src/sub";
    (hsym `$dir, "/src/a.q") 0: enlist ".lnk.a:{x}";
    (hsym `$dir, "/src/sub/b.q") 0: enlist ".lnk.b:{x}";
    system "ln -s .. ", .resq.util.shellQuote dir, "/src/loop";
    system "ln -s sub ", .resq.util.shellQuote dir, "/src/alias";
    `srcDir mock dir, "/src";
    .tst.registerCleanup[{[d] @[system; "rm -rf -- ", .resq.util.shellQuote d; {}]}; enlist dir];
  };
  should["list each file once and not follow a linked directory"]{
    found: .tst.static.findSources srcDir;
    (asc found) musteq asc `$(srcDir, "/a.q"; srcDir, "/sub/b.q");
  };
  should["give the same answer for a root written with a trailing slash"]{
    found: .tst.static.findSources srcDir, "/";
    (asc found) musteq asc `$(srcDir, "/a.q"; srcDir, "/sub/b.q");
  };
  should["stay safe when the one search for links cannot run"]{
    `.tst.static.symlinksUnder mock {[p] (0b; `symbol$())};
    found: .tst.static.findSources srcDir;
    (asc found) musteq asc `$(srcDir, "/a.q"; srcDir, "/sub/b.q");
  };
  should["treat doubled slashes as one when matching a link"]{
    .tst.static.squeezeSlashes["src//loop"] musteq "src/loop";
    .tst.static.squeezeSlashes["/abs/path"] musteq "/abs/path";
  };
 };

/ discover -interactive asks its questions on standard input. Through the
/ launcher there was none, so every answer was empty and the defaults were
/ paths inside the resQ checkout.
.tst.desc["discover -interactive reads its answers #slow"]{
  before{
    wd: .resq.util.tempRoot[], "/resq_discover_int_", string[.z.i], "_", string `long$.z.p;
    .resq.util.ensureDir wd, "/src";
    .resq.util.ensureDir wd, "/tests";
    .tst.registerCleanup[{[d] @[system; "rm -rf -- ", .resq.util.shellQuote d; {}]}; enlist wd];
    (hsym `$wd, "/src/a.q") 0: ("f:{x+1}"; "g:{x*2}");
    (hsym `$wd, "/tests/test_a.q") 0: enlist ".tst.desc[\"a\"]{ should[\"f\"]{ f[1] musteq 2; }; };";
    `ask mock {[wd;answers]
        cmd: "cd ", .resq.util.shellQuote[wd], " && printf ", .resq.util.shellQuote[answers], " | ",
            (.resq.util.shellQuote .resq.HOME, "/bin/resq"), " discover -interactive 2>&1; echo exit=$?";
        @[system; "sh -c ", .resq.util.shellQuote cmd; {[e] enlist "exit=-1"}]}[wd];
  };
  should["take the paths it is given, one answer to a line"]{
    out: ask "src\\ntests\\nn\\n";
    (last out) musteq "exit=0";
    (any out like "Found 1 untested functions.") musteq 1b;
    (any out like "Discovery process complete.") musteq 1b;
  };
  should["use src and tests when the answers are empty"]{
    out: ask "\\n\\nn\\n";
    (last out) musteq "exit=0";
    (any out like "Found 1 untested functions.") musteq 1b;
  };
  should["say which path is not there"]{
    out: ask "nowhere\\ntests\\n";
    (last out) musteq "exit=1";
    (any out like "resQ ERROR: discover: path not found: nowhere") musteq 1b;
  };
 };

.tst.desc["discover empty test dir, trailing \\d comments, and runnable scaffolds #slow"]{
  should["handle \\d .ns / trailing comment and scaffold runnable tests when test dir is empty"]{
    wd: .resq.util.tempRoot[], "/resq_disc_fix_", string[.z.i], "_", string `long$.z.p;
    .resq.util.ensureDir each (wd, "/src"; wd, "/tests");
    .tst.registerCleanup[{[d] @[system; "rm -rf -- ", .resq.util.shellQuote d; {}]}; enlist wd];
    (hsym `$wd, "/src/foo.q") 0: ("\\d .foo / trailing comment"; "bar:{[x] x + 1};"; "\\d .");
    fns: .tst.static.exploreFile hsym `$wd, "/src/foo.q";
    (exec name from fns) musteq enlist `.foo.bar;
    discCmd: "cd ", .resq.util.shellQuote[wd], " && ", .resq.util.shellQuote[.resq.HOME, "/bin/resq"],
        " discover src tests -scaffold -outDir out < /dev/null 2>&1; echo exit=$?";
    discOut: @[system; "sh -c ", .resq.util.shellQuote discCmd; {[e] enlist "exit=-1"}];
    / 1 untested function -> exit 1 (not a 'length crash) and valid scaffold written
    (last discOut) musteq "exit=1";
    (any discOut like "*Untested: 1*") musteq 1b;
    .resq.util.isFile[wd, "/out/missingTests/test_foo.q"] musteq 1b;
    runCmd: "cd ", .resq.util.shellQuote[wd], " && ", .resq.util.shellQuote[.resq.HOME, "/bin/resq"],
        " test out/missingTests -strict -quiet -state-file s.json -flake-history f.json -quarantine-file q.json -flake-proposal-file p.json < /dev/null 2>&1; echo exit=$?";
    runOut: @[system; "sh -c ", .resq.util.shellQuote runCmd; {[e] enlist "exit=-1"}];
    (last runOut) musteq "exit=0";
  };
 };

