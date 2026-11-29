\d .tst

/ Color formatting utility
if[not `fmt in key `.tst; .tst.fmt.init: 1b];

/ Explicit user override for color. Honoured by the central gate below: 0b forces
/ color OFF, 1b lets the gate auto-decide (default).
if[not `diffColors in key `.tst; .tst.diffColors: 1b];

/ Auto-detect whether this process's stdout is a real terminal. q has NO builtin
/ for this and `system` runs commands via popen, so stdout INSIDE the subshell is
/ always a pipe -- `test -t 1`/`stty size` inside it can never see the real
/ terminal. The one reliable signal (Linux only): the subshell's parent (PPID) is
/ the q process itself, so /proc/$PPID/fd/1 is q's OWN stdout. A symlink to a
/ /dev/pts/* or /dev/tty* node means a terminal; a pipe:[...] or regular file
/ means redirected (CI logs, files, golden subprocess capture). On non-Linux no
/ detection is possible so we assume a terminal (color on unless NO_COLOR set).
detectTty:{[]
    if[not .resq.util.isLinux; :1b];
    lnk: first @[{system "readlink /proc/$PPID/fd/1 2>/dev/null"}; ::; {enlist ""}];
    (lnk like "/dev/pts/*") or (lnk like "/dev/tty*")
 };

/ Central color gate, computed ONCE at load. Color is ON only when:
/   - the NO_COLOR env var is empty (https://no-color.org), AND
/   - the explicit .tst.diffColors override is not 0b, AND
/   - stdout auto-detects as a terminal (see detectTty).
/ When OFF, fmt.color emits plain text with no escape sequences at all, so CI
/ logs and redirected files stay clean.
/   - TERM is not "dumb", a terminal that says it shows escape sequences as
/     they are (Emacs shell buffers, some CI consoles).
colorWanted:{[noColor;term;enabled;terminal]
    (0 = count noColor) and (not "dumb" ~ term) and enabled and terminal
 };
useColor: colorWanted[getenv `NO_COLOR; getenv `TERM; .tst.diffColors; detectTty[]];

fmt.color:{[c;txt]
    if[not .tst.useColor; :txt];
    codes: `red`green`yellow`blue`magenta`cyan`bold!(31;32;33;34;35;36;1);
    if[not c in key codes; :txt];
    "\033[",string[codes c],"m",txt,"\033[0m"
 };

/ format Value for diff (colorized)
fmtVal:{[v;color]
    limit:$[`reportLimit in key `.tst.output;.tst.output.reportLimit;50000];
    / as the line above the diff shows it: the way a person would type it
    s:.tst.renderValueHumanBounded[v;"j"$limit%2];
    if[count s; :.tst.fmt.color[color; s]];
    s
 };

/ Differing dictionary keys described per level before summarising the rest.
diffDictKeyLimit: 20;

/ Internal recursive diff
diffDeep:{[path;expected;actual]
    if[expected ~ actual; :()];
    
    tExp: type expected;
    tAct: type actual;
    pStr: $[count path; path, ": "; ""];
    
    if[not tExp = tAct;
        :(enlist pStr, "Type mismatch";"  Expected type: ",.tst.fmtVal[tExp;`green];"  Actual type:   ",.tst.fmtVal[tAct;`red]);
    ];
    
    / Dictionary Diff (Recursive)
    if[99h = tExp;
        kExp: key expected;
        kAct: key actual;
        
        / Key mismatches
        msg: ();
        missing: kExp except kAct;
        extra: kAct except kExp;
        
        if[count missing; msg,: enlist pStr, "Missing keys: ", .tst.fmtVal[missing;`red]];
        if[count extra;   msg,: enlist pStr, "Extra keys:   ", .tst.fmtVal[extra;`cyan]];
        
        / Value mismatches for common keys. Find the differing keys with one
        / vector comparison and describe only the first few: recursing into
        / every common key made a failure on a large dictionary cost seconds
        / and print one block per differing key.
        common: kExp inter kAct;
        pNext: $[count path; path, "."; ""];
        differing: @[{[e;a;k] k where not (e k) ~' a k}[expected;actual]; common; {[k;err] k}[common]];
        shown: .tst.diffDictKeyLimit sublist differing;
        resList: { [p;e;a;k] .tst.diffDeep[p, .tst.toString[k]; e k; a k] }[pNext;expected;actual] each shown;
        msg,: raze resList;
        if[(count differing) > count shown;
            msg,: enlist pStr, "... ", string[(count differing) - count shown], " more differing keys not shown"];
        
        if[count msg; :msg];
    ];
    
    / Table diff
    if[98h=tExp;
        if[not (cExp:cols expected)~(cAct:cols actual);
            :(enlist pStr, "Column mismatch";"  Expected: ",.tst.fmtVal[cExp;`green];"  Actual:   ",.tst.fmtVal[cAct;`red]);
        ];
        
        msg: ();
        nExp: count expected;
        nAct: count actual;
        if[not nExp = nAct;
            msg,: enlist pStr, "Count mismatch (Alignment might be off)";
            msg,: ("  Expected rows: ",.tst.fmtVal[nExp;`green]; "  Actual rows:   ",.tst.fmtVal[nAct;`red]);
            / If row counts differ, return early to avoid length errors
            :msg
        ];
        
        / Check rows
        limit: 5;
        badRows: ();

        / Adaptive diff for large tables: avoid row-by-row full scan. Both
        / thresholds are configurable (diffLargeTableThreshold turns on the
        / sampling mode, diffHugeTableThreshold adds a random extra sample).
        largeT: @[get; `.resq.config.diffLargeTableThreshold; {1000}];
        hugeT:  @[get; `.resq.config.diffHugeTableThreshold;  {10000}];
        isLarge: (count expected) > largeT;

        if[isLarge;
            n: count expected;

            / Sample the head, tail, and middle of the table.
            indices: distinct (til 5), (n - 1 - til 5), (largeT + til 5);
            indices: indices where indices < n;
            indices: asc indices;

            / Five more rows spread evenly through a really huge table. It
            / drew them at random, from q's one random stream: a failure
            / moved the sequence a seeded test (\S 42) went on to see.
            if[n > hugeT; indices: distinct indices, "j"$floor n * (1 + til 5) % 6];
            
            / Check these rows specifically
            badRows: indices where not (expected indices) ~' (actual indices);
            
            / If we found bad rows, great. If not, and we suspect mismatch (count matches), 
            / we might want to do a full scan but it is expensive.
            / For now, report "Diff in large table (partial scan)" if found.
            if[0 < count badRows;
                 msg,: enlist pStr, "Table content mismatch (Adaptive scan on large table):";
            ];
            
            / If no bad rows found in sample, but we know they differ (how? we don't know unless we scan)
            / For strict correctness we should scan all, but that's what crashes/is slow?
            / Let's try full scan on columns if they are atomic?
            
            if[0 = count badRows;
                / Column-wise scan avoids materializing row dictionaries across large tables.
                cNames: cols expected;
                diffColList: cNames where not {[e;a;c] (e c) ~ (a c)}[expected; actual] each cNames;
                if[count diffColList;
                    badMask: (count expected) # 0b;
                    ci: 0;
                    while[(ci < count diffColList) and (limit > sum badMask);
                        cn: diffColList ci;
                        ec: expected cn;
                        ac: actual cn;
                        cm: $[(type[ec] = type ac) and (type ec) in 1 2 4 5 6 7 8 9 10 11 12 13 14 15 16 17 18 19h;
                              not ec = ac;
                              not ec ~' ac];
                        badMask: badMask or cm;
                        ci+: 1];
                    badRows: limit sublist where badMask];
            ];
        ];

        if[not isLarge;
            badRows: limit sublist where not expected ~' actual;
        ];
        
        if[0<count badRows;
             msg,: enlist pStr, "Table content mismatch (showing first ",string[count badRows]," mismatches):";
             msg,: raze {[r;ex;ac] 
                rowExp: ex r;
                rowAct: ac r;
                colNames: key rowExp;
                diffCols: where not (value rowExp) ~' (value rowAct);
                rMsg: enlist "  Row ",string[r],":";
                colMsgs: { [re;ra;cn]
                    enlist "    Col ", string[cn], ": Exp=", .tst.fmtVal[re cn;`green], " Act=", .tst.fmtVal[ra cn;`red]
                }[rowExp;rowAct] each colNames diffCols;
                rMsg, raze colMsgs
             }[;expected;actual] each badRows;
             :msg
        ];
        
        if[count msg; :msg];
    ];
    
    / List diff (generic)
    if[(tExp >= 0h) and (tExp < 20h);
        if[not (nExp:count expected)=(nAct:count actual);
            :(enlist pStr, "Count mismatch";"  Expected len: ",.tst.fmtVal[nExp;`green];"  Actual len:   ",.tst.fmtVal[nAct;`red]);
        ];
        
        badIdx: 5 sublist where not expected ~' actual;
        if[0<count badIdx;
             msg: enlist pStr, "List content mismatch (showing first ",string[count badIdx]," mismatches):";
             msg,: raze {[i;ex;ac] 
                (enlist "  Idx ",string[i],":";
                "    Exp: ", .tst.fmtVal[ex i;`green];
                "    Act: ", .tst.fmtVal[ac i;`red])
             }[;expected;actual] each badIdx;
             :msg
        ];
    ];
    
    / Default fallback
    (enlist pStr, "Value mismatch";"  Expected: ", .tst.fmtVal[expected;`green];"  Actual:   ", .tst.fmtVal[actual;`red])
 }

/ Normalize an arbitrary diff result into a flat list of plain strings (each
/ element type 10h). Wraps a bare string, flattens one level of nested
/ string-lists, and stringifies any non-string element via .tst.toString.
normalizeDiff:{[res]
    if[10h = type res; :enlist res];
    if[not 0h = type res; :enlist .tst.toString res];
    raze {[e] $[10h = type e; enlist e; 0h = type e; .tst.normalizeDiff e; enlist .tst.toString e] } each res
 }

/ detailed difference between two objects.
/ Always returns a flat list of plain strings (10h). Internal diff errors are
/ caught and reported as a single explanatory line so callers (e.g. -1) never
/ choke on a ragged or mixed-depth list.
diff: {[expected;actual]
    .tst.normalizeDiff @[{ .tst.diffDeep["";x 0;x 1] }; (expected;actual); {[err] enlist "(diff unavailable: ", err, ")" }]
 }

\d .
