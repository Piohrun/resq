/ Unit tests for the unified q source lexer (lib/qlex.q).

.tst.desc["qlex: line normalization and trimming"]{
  should["normalize strings, char atoms, symbols and lists without stripping leading colons"]{
    .tst.qlex.toLines[()] mustmatch ();
    .tst.qlex.toLines[""] mustmatch enlist "";
    .tst.qlex.toLines["a:1\nb:2"] mustmatch ("a:1"; "b:2");
    .tst.qlex.toLines["/"] mustmatch enlist enlist "/";
    .tst.qlex.toLines["::"] mustmatch enlist "::";
    .tst.qlex.toLines[("::"; ":x"; "/")] mustmatch ("::"; ":x"; enlist "/");
  };

  should["strip trailing spaces, tabs and CR while preserving content"]{
    .tst.qlex.rstrip["ab \t\r"] mustmatch "ab";
    .tst.qlex.rstrip["/  \r"] mustmatch enlist "/";
    .tst.qlex.rstrip["\\ \t\r"] mustmatch enlist "\\";
    .tst.qlex.rstrip["   \t\r"] mustmatch "";
    .tst.qlex.lstrip["  \tfoo"] mustmatch "foo";
  };
 };

.tst.desc["qlex: whole-line structure"]{
  should["track nested block comments, CRLF delimiters, shebang and script terminator"]{
    lines: (
      "#!/usr/bin/env q";
      "a: 1";
      "/\r";
      "outer: 1";
      "/  ";
      "inner: 2";
      "\\\r";
      "stillOuter: 3";
      "\\";
      "b: 2";
      "\\  \r";
      "afterTerminator: 99");
    ls: .tst.qlex.lineStructure lines;
    ls[`shebang] musteq 1b;
    ls[`live] mustmatch 010000000100b;
    ls[`codeLine] mustmatch 010000000100b;
  };

  should["separate system commands, their continuations, and k) statements from q code"]{
    lines: (
      "\\d .app";
      "\\t res: select";
      "";
      "/ ignored comment inside continuation";
      "  from t";
      "k)kf:{x+1";
      "  }";
      "real: 42");
    ls: .tst.qlex.lineStructure lines;
    ls[`sys] mustmatch 11000000b;
    ls[`sysCont] mustmatch 00001000b;
    ls[`inK] mustmatch 00000110b;
    ls[`codeLine] mustmatch 00110001b;
  };

  should["stop system command continuation at lone / or lone \\"]{
    lines: (
      "\\t a:1";
      enlist "/";
      "  inside block";
      enlist "\\";
      "b: 2");
    ls: .tst.qlex.lineStructure lines;
    ls[`sys] mustmatch 10000b;
    ls[`sysCont] mustmatch 00000b;
    ls[`live] mustmatch 10001b;
    ls[`codeLine] mustmatch 00001b;
  };
 };

.tst.desc["qlex: character masking, strings and brackets"]{
  should["mask strings, escapes, comments and symbol bodies while preserving offsets"]{
    .tst.qlex.maskQLine["a: \"x/y\" / c \"z\""] mustmatch "a: \"   \"        ";
    .tst.qlex.maskQLine["a: 10/2 +/ xs"] mustmatch "a: 10/2 +/ xs";
    .tst.qlex.maskQLine["a: `:dir/after 1"] mustmatch "a: `           1";
    .tst.qlex.maskQLine["`a/b"] mustmatch "` /b";
    .tst.qlex.maskText["a: \"hi\\\"there\" / c"; 0b; 0b] mustmatch "a:                ";
  };

  should["prevent odd quotes in system commands from corrupting later lines"]{
    lines: (
      "\\c 25 80 / \"odd quote";
      "x: 1";
      "y: \"ok\"");
    mNoSys: .tst.qlex.maskLines[lines; 0b; 0b; 0b];
    mKeepSys: .tst.qlex.maskLines[lines; 0b; 0b; 1b];
    (count each mNoSys) mustmatch count each lines;
    (count each mKeepSys) mustmatch count each lines;
    (trim mNoSys 0) mustmatch "";
    (trim mKeepSys 0) mustmatch "\\c 25 80";
    (mNoSys 1) mustmatch "x: 1";
    (mKeepSys 1) mustmatch "x: 1";
    (trim mKeepSys 2) mustmatch "y:";
  };

  should["track multi-line strings and net bracket counts accurately"]{
    lines: (
      "f:{[x]";
      "  s: \"line1 }";
      "  /not a comment {";
      "  line3\";";
      "  x + 1";
      " }");
    .tst.qlex.lineStartsInString[lines] mustmatch 001100b;
    .tst.qlex.lineBracketCounts[lines] mustmatch 1 0 0 0 0 -1j;
    .tst.qlex.stringPrefixLength["  line3\"; y: 1"] musteq 8;
    .tst.qlex.stringPrefixLength["still open string"] musteq 17;
    .tst.qlex.bracketDelta["a: (1 + 2); / {{{"] musteq 0;
  };

  should["handle empty inputs cleanly across all helpers"]{
    .tst.qlex.lexableLines[()] mustmatch ();
    .tst.qlex.maskLines[(); 0b; 0b; 0b] mustmatch ();
    .tst.qlex.lineStartsInString[()] mustmatch `boolean$();
    .tst.qlex.lineBracketCounts[()] mustmatch `long$();
    .tst.qlex.namespacesByLine[()] mustmatch ();
    .tst.qlex.symbolTokens[()] mustmatch ();
    .tst.qlex.maskQLine[""] mustmatch "";
    .tst.qlex.bracketDelta[""] musteq 0;
  };

  should["ignore unbalanced k) parenthesis in lineBracketCounts"]{
    lines: ("f:{x+1}"; "k)kf:{x+1}"; "g:{[a] a+2}");
    .tst.qlex.lineBracketCounts[lines] mustmatch 0 0 0j;
  };
 };

.tst.desc["qlex: load paths, namespaces and symbol tokens"]{
  should["extract \\l load targets honoring trailing comments and spaces"]{
    .tst.qlex.loadCommandPath["dep.q / code under test"] mustmatch "dep.q";
    .tst.qlex.loadCommandPath["other.q /nospace"] mustmatch "other.q";
    .tst.qlex.loadCommandPath["my dir/dep.q"] mustmatch "my dir/dep.q";
    .tst.qlex.loadCommandPath["/abs/path.q"] mustmatch "/abs/path.q";
  };

  should["track \\d and top-level system d namespace changes while ignoring comments and lambdas"]{
    lines: (
      "a: 1";
      "\\d .alpha / enter alpha";
      "f:{x+1}";
      "system \"d .beta\";";
      "g:{";
      "  system \"d .insideLambda\";";
      "  1";
      " };";
      "h:{x}";
      enlist "/";
      "\\d .inBlock";
      "system \"d .alsoInBlock\";";
      enlist "\\";
      "k:{x}";
      "\\d . / back to root";
      "rootFn:{x}";
      "system \"d .gamma\";";
      "system \"d `.\";";
      "afterReset:{x}");
    ns: .tst.qlex.namespacesByLine lines;
    (count ns) musteq count lines;
    (ns 0) mustmatch "";
    (ns 2) mustmatch ".alpha";
    (ns 4) mustmatch ".beta";
    (ns 8) mustmatch ".beta";
    (ns 13) mustmatch ".beta";
    (ns 15) mustmatch "";
    (ns 16) mustmatch ".gamma";
    (ns 18) mustmatch "";
  };

  should["extract exact executable symbol tokens only"]{
    src: (
      ".app.runAll[]";
      "\".app.ghost\"";
      "/ .app.comment[]";
      "\\l src/file.q";
      ".app.run[]");
    toks: .tst.qlex.symbolTokens src;
    must[".app.run" in toks; "must include .app.run"];
    must[".app.runAll" in toks; "must include .app.runAll"];
    must[not ".app.ghost" in toks; "must exclude string contents"];
    must[not ".app.comment" in toks; "must exclude line comments"];
  };
 };
