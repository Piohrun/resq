\d .tst

/ Async Utilities

/ Lazy check for fractional-second `sleep` support (GNU/macOS/BusyBox).
/ Probed only when a wait >= 20ms is requested so module load forks nothing.
sleepFractional: `unknown;

/ What starting and reaping the host `sleep` costs on top of the wait it is
/ asked for, in milliseconds, with room to spare. The wait handed to it is
/ shorter by this much and the rest is spun, so that a wait ends when it was
/ asked to and not a fork later.
sleepForkMargin: 10;

/ Sleep for `ms` milliseconds; `ms` may carry a fraction of one. Short waits
/ (< 20ms) spin in-process to avoid fork latency. Longer waits yield the CPU
/ through the host `sleep` for all but the last few milliseconds instead of
/ pinning a core, and the timestamp check ends the wait on time: never early,
/ and not late by the cost of the fork.
sleep:{[ms]
    if[(null ms) or ms <= 0; :()];
    limit: .z.p + "j"$1000000 * ms;
    yield: ("j"$ms) - .tst.sleepForkMargin;
    if[ms >= 20;
        if[`unknown ~ .tst.sleepFractional;
            .tst.sleepFractional: 1b ~ @[{system "sleep 0.001"; 1b}; ::; {0b}]];
        if[1b ~ .tst.sleepFractional;
            secs: string[yield div 1000], ".", -3#"000", string yield mod 1000;
            @[system; "sleep ", secs; {[e] ()}]]];
    while[.z.p < limit; ];
 }

/ Wait for condition to be true
/ @param cond (function) Returns boolean
/ @param timeout (int) Max wait in milliseconds
/ @param interval (int) Check interval in milliseconds
/ @param heartbeat (bool) If true, calls .z.ts[] during wait to allow timer-based logic
/ @return (boolean) 1b when the condition holds. On timeout this SIGNALS
/          ("wait timeout: ...") -- it never returns 0b.
waitEx:{[cond;timeout;interval;heartbeat]
    start: .z.p;
    limit: start + `long$timeout * 1000000;
    
    res: 0b;
    while[not res: cond[];
        if[.z.p > limit; 
            '"wait timeout: condition not met in ",string[timeout],"ms"];
        
        / Heartbeat: allow timers to run
        if[heartbeat;
            @[value; ".z.ts[]"; { [e] -1 "ERROR in heartbeat (.z.ts): ", e }];
        ];
        
        sleep[interval];
    ];
    res
 }

/ Standard wait (backwards compatible)
wait:{[cond;timeout;interval]
    waitEx[cond; timeout; interval; 0b]
 }

/ Simplified wait (default 1s timeout, 100ms interval)
until:{[cond]
    wait[cond; 1000; 100]
 }

\d .
