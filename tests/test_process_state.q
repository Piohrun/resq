/ What a suite changes in the q process is put back before the next suite
/ runs: every .z name a program may assign and every session setting q
/ reports back. The lists were shorter than what q offers, so an HTTP
/ handler (.z.ac, .z.pm), the debugger's pair (.z.ex, .z.ey) and the HTTP
/ display size (\C) reached the next test file and an embedding host.

.tst.testState.procState.canRun:
    (0 < count @[system; "command -v q 2>/dev/null"; {()}]) and
    (0 < count @[system; "command -v timeout 2>/dev/null"; {()}]);

.tst.testState.procState.project:{[]
    dir:first system "mktemp -d ",.utl.shellQuote[.utl.tempRoot[],"/resq-procstate-XXXXXXXX"];
    .tst.registerCleanup[{system "rm -rf -- ",.utl.shellQuote x};enlist dir];
    dir
 };

/ The statement that changes one setting to a value it does not hold now.
/ The listening port has a test of its own: leaving one open is an error.
.tst.testState.procState.change:("tPcCegosTWz")!(
    "system \"t 50\"";
    "system \"P 3\"";
    "system \"c 30 100\"";
    "system \"C 33 99\"";
    "system \"e \",string 1-system \"e\"";
    "system \"g \",string 1-system \"g\"";
    "system \"o 3\"";
    "system \"s \",string (system \"s\")-1";
    "system \"T 5\"";
    "system \"W 3\"";
    "system \"z \",string 1-system \"z\"");

/ A test file whose first suite assigns every watched name and changes every
/ watched setting, and whose second suite compares the process with what the
/ file saw when it was loaded.
.tst.testState.procState.changingFile:{[]
    assigns:{"    ",string[x],":{[a] `leak};"} each .tst.suiteHandlerNames;
    changes:{"    ",x,";"} each value .tst.testState.procState.change;
    (enlist ".ps.before:.tst.captureProcessState[];"),
    (".tst.desc[\"a: changes the process\"]{";"  should[\"assigns every handler and changes every setting\"]{"),
    assigns,changes,
    ("    must[all first each value .tst.captureProcessState[]`handlers;\"every handler is assigned\"];";
     "    now:.tst.captureProcessState[]`settings;";
     "    must[not any (\"p\" _ now) ~' \"p\" _ .ps.before`settings;\"every setting differs: \",.Q.s1 now];";
     "  };";" };";
     ".tst.desc[\"b: the next suite\"]{";"  should[\"finds the process as it was\"]{";
     "    .tst.captureProcessState[] mustmatch .ps.before;";"  };";" };")
 };

.tst.desc["the process state a suite may change"]{
  should["watch the HTTP handlers, the debugger's pair and the peach handles"]{
    `.z.ac`.z.pm`.z.pq`.z.pd`.z.ex`.z.ey`.z.pg`.z.ts`.z.exit mustin .tst.suiteHandlerNames;
    (count .tst.suiteHandlerNames) musteq count distinct .tst.suiteHandlerNames;
  };

  should["watch each session setting q reports back"]{
    "tPcCegopsTWz" mustin .tst.suiteSettings`command;
    (count .tst.suiteSettings) musteq count distinct .tst.suiteSettings`command;
    / Each has a statement in this file that changes it.
    (asc .tst.suiteSettings[`command] except "p") mustmatch asc key .tst.testState.procState.change;
  };

  should["write a value q reported as the argument that sets it again"]{
    .tst.settingArgument[30 100i] mustmatch "30 100";
    .tst.settingArgument[7i] mustmatch enlist "7";
    / An unset UTC offset reads as a null; string gives "" for it.
    .tst.settingArgument[0Ni] mustmatch "0N";
  };

  should["capture every watched name and setting"]{
    state:.tst.captureProcessState[];
    (key state`handlers) mustmatch .tst.suiteHandlerNames;
    (key state`settings) mustmatch .tst.suiteSettings`command;
    must[not any (::) ~/: value state`settings;"this q reports each setting"];
  };
 };

.tst.desc["process state is put back between suites, files and embedded runs #slow"]{
  should["restore every handler and setting before the next suite and the next file"]{
    if[not .tst.testState.procState.canRun; :must[1b; "q or timeout unavailable"]];
    dir:.tst.testState.procState.project[];
    (hsym `$dir,"/test_a.q") 0: .tst.testState.procState.changingFile[];
    (hsym `$dir,"/test_b.q") 0: (
        ".ps2.before:.tst.captureProcessState[];";
        ".tst.desc[\"c: the next file\"]{";
        "  should[\"finds the process as it was\"]{";
        "    .tst.captureProcessState[] mustmatch .ps2.before;";
        "  };";" };");
    / -s 2 lets the first suite lower the number of secondary threads.
    cmd:"cd ",.utl.shellQuote[dir]," && timeout -k 2 60 ",.utl.shellQuote[.resq.HOME,"/bin/resq"],
        " test . -s 2 -outDir out -state-file out/s.json -flake-history out/f.json",
        " -flake-proposal-file out/p.json > output 2>&1; echo $?";
    code:"J"$last system "sh -c ",.utl.shellQuote cmd;
    out:read0 hsym `$dir,"/output";
    must[0=code;"\n" sv out];
    said:{[out;part] any {[part;line] 0 < count line ss part}[part] each out}[out];
    must[said "3 total (3 passed";"\n" sv out];
    must[said "modified ",(", " sv string .tst.suiteHandlerNames),". Restoring.";"every handler is named"];
    shown:exec shown from .tst.suiteSettings where command<>"p";
    {[said;shown] must[said "changed the ",shown,". Restoring.";shown]}[said] each shown;
    must[not said "could not restore";"each one went back"];
  };

  should["close a port a suite left listening, and still fail the run for it"]{
    if[not .tst.testState.procState.canRun; :must[1b; "q or timeout unavailable"]];
    dir:.tst.testState.procState.project[];
    (hsym `$dir,"/test_port.q") 0: (
        ".tst.desc[\"a: opens a port\"]{";
        "  should[\"listens and does not stop\"]{ system \"p 0W\"; must[0<system \"p\";\"listening\"]; };";" };";
        ".tst.desc[\"b: the next suite\"]{";
        "  should[\"finds no port\"]{ (system \"p\") musteq 0i; };";" };");
    cmd:"cd ",.utl.shellQuote[dir]," && timeout -k 2 60 ",.utl.shellQuote[.resq.HOME,"/bin/resq"],
        " test . -outDir out -state-file out/s.json -flake-history out/f.json",
        " -flake-proposal-file out/p.json > output 2>&1; echo $?";
    code:"J"$last system "sh -c ",.utl.shellQuote cmd;
    out:read0 hsym `$dir,"/output";
    said:{[out;part] any {[part;line] 0 < count line ss part}[part] each out}[out];
    / The open descriptor is the suite's failure; the next suite is not handed it.
    must[1=code;"\n" sv out];
    must[said "handles remained open after suite cleanup";"\n" sv out];
    must[said "changed the listening port (\\p). Restoring.";"\n" sv out];
    must[said "b: the next suite: 1 passed";"\n" sv out];
  };

  should["leave an embedding host's handlers and settings as they were"]{
    if[not .tst.testState.procState.canRun; :must[1b; "q or timeout unavailable"]];
    dir:.tst.testState.procState.project[];
    (hsym `$dir,"/test_a.q") 0: .tst.testState.procState.changingFile[];
    (hsym `$dir,"/host.q") 0: (
        "system \"l \",(.z.x 0),\"/lib/init.q\";";
        "state:.tst.captureProcessState;";
        "before:state[];";
        "r:.resq.run[\"test_a.q\";()!()];";
        "after:state[];";
        "-1 \"exitCode=\",string r`exitCode;";
        "-1 \"frameworkError=\",r`frameworkError;";
        "changed:{[b;a] k:key b; k where not (value b) ~' a k};";
        "-1 \"handlers=\",.Q.s1 changed[before`handlers;after`handlers];";
        "-1 \"settings=\",.Q.s1 changed[before`settings;after`settings];";
        "exit 0");
    cmd:"cd ",.utl.shellQuote[dir]," && timeout -k 2 60 q host.q ",.utl.shellQuote[.resq.HOME],
        " -q -s 2 < /dev/null > output 2>&1; echo $?";
    code:"J"$last system "sh -c ",.utl.shellQuote cmd;
    out:read0 hsym `$dir,"/output";
    must[0=code;"\n" sv out];
    must["exitCode=0" in out;"\n" sv out];
    must["frameworkError=" in out;"\n" sv out];
    must["handlers=`symbol$()" in out;"\n" sv out];
    must["settings=\"\"" in out;"\n" sv out];
  };
 };
