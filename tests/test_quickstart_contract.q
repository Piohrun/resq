/ examples/quickstart is the one fixed project whose coverage and mutation
/ figures are known, and the first one a reader of the docs runs. Its contract,
/ tests/contracts/quickstart-coverage.json, records the totals, the hits of
/ every function and the outcome of the mutants. A change that loses a function
/ shows up here while every test of the instrumenter itself still passes: a
/ function that is no longer measured behaves exactly as before.
/ After a deliberate change, record again with tools/quickstart_contract.py
/ --record and review the diff.

.tst.testState.quickstart.contract:{[]
    .j.k raze read0 hsym `$.resq.HOME,"/tests/contracts/quickstart-coverage.json"
 };

.tst.testState.quickstart.workDir:{[]
    dir:first system "mktemp -d ",.utl.shellQuote[.utl.tempRoot[],"/resq-quickstart-XXXXXXXX"];
    .tst.registerCleanup[{system "rm -rf -- ",.utl.shellQuote x};enlist dir];
    dir
 };

/ Run the launcher from the install root, as the docs do. Returns its exit code.
.tst.testState.quickstart.run:{[dir;command]
    cmd:"cd ",.utl.shellQuote[.resq.HOME]," && ./bin/resq ",command,
        " > ",.utl.shellQuote[dir,"/output"]," 2>&1; echo $?";
    "J"$last system "sh -c ",.utl.shellQuote cmd
 };

/ One line for each name two figure dictionaries disagree on.
.tst.testState.quickstart.differences:{[expected;actual]
    names:asc distinct key[expected],key actual;
    shown:{[figures;name] $[name in key figures;string figures name;"no entry"]};
    agree:{[e;a;name] $[(name in key e) and name in key a;e[name]=a name;0b]}[expected;actual] each names;
    {[e;a;shown;name] string[name],": the contract has ",shown[e;name],", the run has ",shown[a;name]
      }[expected;actual;shown] each names where not agree
 };

.tst.testState.quickstart.report:{[differences]
    $[count differences;
        ("\n" sv differences),"\nIf the change is intended, run tools/quickstart_contract.py --record.";
        ""]
 };

.tst.desc["the bundled quickstart measures what its contract records #slow"]{
  should["report the recorded coverage totals and the recorded hits of every function"]{
    dir:.tst.testState.quickstart.workDir[];
    out:.utl.shellQuote each dir,/:("/cover";"/state.json";"/flake.json";"/quarantine.json";"/proposals.json");
    code:.tst.testState.quickstart.run[dir;
        "cover examples/quickstart/test --source examples/quickstart/src -strict",
        " -cov-statements -cov-branches -json -quiet -outDir ",out[0],
        " -state-file ",out[1]," -flake-history ",out[2],
        " -quarantine-file ",out[3]," -flake-proposal-file ",out 4];
    must[0=code;"\n" sv read0 hsym `$dir,"/output"];
    contract:.tst.testState.quickstart.contract[];
    detail:.j.k raze read0 hsym `$dir,"/cover/coverage.json";
    summary:detail`summary;

    counts:contract`counts;
    found:.tst.testState.quickstart.differences[counts;(key counts)#summary];

    / The contract's name for a completeness figure, and the summary field it is.
    fields:`statementFunctionsFound`statementFunctionsInstrumented`branchSitesFound`branchSitesInstrumented!
        `statementFunctionsEligible`statementFunctionsInstrumented`branchSitesEligible`branchSitesInstrumented;
    found,:.tst.testState.quickstart.differences[contract`completeness;(key fields)!summary value fields];

    hits:raze {[file]
        names:{x`name} each file`functions;
        (`$(file[`path],"::"),/:names)!{x`hits} each file`functions
      } each detail`files;
    found,:.tst.testState.quickstart.differences[contract`functions;hits];
    must[0=count found;.tst.testState.quickstart.report found];
  };

  should["kill, miss and leave uncovered the recorded number of mutants"]{
    dir:.tst.testState.quickstart.workDir[];
    code:.tst.testState.quickstart.run[dir;
        "mutate examples/quickstart/src -tests examples/quickstart/test -json -quiet -outDir ",
        .utl.shellQuote dir,"/mutate"];
    must[0=code;"\n" sv read0 hsym `$dir,"/output"];
    expected:.tst.testState.quickstart.contract[]`mutation;
    summary:(.j.k raze read0 hsym `$dir,"/mutate/mutation-report.json")`summary;
    found:.tst.testState.quickstart.differences[expected;(key expected)#summary];
    must[0=count found;.tst.testState.quickstart.report found];
  };
 };
