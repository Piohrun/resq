\d .tst

/ Ensure fixtures is a global in .tst
if[not `fixtures in key `.tst; fixtures:: ((),`)!(),(::)];

/ The registry legitimately stores mixed value shapes: definition dicts AND
/ bare symbol references (see cleanupAllFixtures). The null-key (::) sentinel
/ keeps the value list generic; if it is ever lost, q collapses the values to
/ a typed vector (or a table, for uniform dicts) and every later registration
/ of a different shape dies with 'type. Rebuild the sentinel before amending.
ensureFixtureRegistry:{[]
    reg: @[get; `.tst.fixtures; {[e] ()!()}];
    if[not 99h = type reg; reg: ()!()];
    vals: value reg;
    / uniform definition dicts collapse to a table; recover the rows as dicts
    if[98h = type vals; vals: {x} each vals];
    reg: key[reg]!vals;
    / dict join re-materializes the value list; the (::) cannot conform to any
    / typed vector, so the result is guaranteed generic again
    .tst.fixtures:: (((),`)!(),(::)) , ((),`) _ reg;
 }

/ qspec's public helper for data kept next to a test file:
/ .tst.testFilePath `configs`normal -> `:/abs/test/dir/configs/normal
testFilePath:{[parts] ` sv (` vs .resq.util.pathToHsym .tst.tstPath)[0],parts};

currentDirFixture: `
/ Normalized source directory of the loaded directory fixture.
currentDirFixtureSource: ""
/ Where the loaded directory fixture left q's working directory.
currentDirFixturePath: ""
savedDir: ()!()

fixtureAs:{[fixtureName;name]
    / Get directory of current test file (tstPath should be absolute from loader)
    tstPath: .resq.util.pathToString .tst.tstPath;
    dirPath: $[0 = count tstPath; "."; "/" sv -1 _ "/" vs tstPath];
    if[0 = count dirPath; dirPath: "."];

    / Look for fixture in test directory first
    fp: .tst.fixtureInDir[fixtureName; dirPath];

    / If not found, try fixtures subdirectory
    fixturesDir: dirPath, "/fixtures";
    if[(fp ~ `) and .resq.util.isDir fixturesDir; fp: .tst.fixtureInDir[fixtureName; fixturesDir]];

    / Error if still not found
    if[fp ~ `; '"Error loading fixture '", (.tst.toString fixtureName), "', not found in ", dirPath];

    / Load and register
    fixture: .tst.loadFixture[fp; name];
    .tst.ensureFixtureRegistry[];
    .tst.fixtures[name]: fixture;
    fixture ^ name
 }

fixtureInDir:{[fname;dir]
    / Normalize inputs
    fnameStr: .tst.toString fname;
    dirPath: .resq.util.pathToString dir;

    / Check directory exists
    if[not .resq.util.isDir dirPath; :` ];

    / Get directory contents
    h: .resq.util.pathToHsym dirPath;
    contents: key h;
    if[() ~ contents; :` ];

    / Look for fixture by name (with or without extension)
    matches: contents where {[target;name] n: string name; base: first "." vs n; (base ~ target) or (n ~ target)}[fnameStr] each contents;

    if[0 = count matches; :` ];

    / Return full path as symbol for compatibility
    `$":", dirPath, "/", string first matches
 }

/ Register a fixture - 2-arg version (simple case)
registerFixture:{[name;val]
    d: `val`scope`setup`teardown`instance`initialized!(val;`test;{};{};(::);0b);
    .tst.ensureFixtureRegistry[];
    .tst.fixtures[name]: d
 }

/ Register a fixture with options - 3-arg version
registerFixtureWithOpts:{[name;val;opts]
    d: `val`scope`setup`teardown`instance`initialized!(val;`test;{};{};(::);0b);
    if[(99h = type opts) and (0 < count opts); d: d, opts];
    .tst.ensureFixtureRegistry[];
    .tst.fixtures[name]: d
 }

/ Registries created before the flag used a non-null instance as their marker.
fixtureInitialized:{[f] $[`initialized in key f; f`initialized; not (::) ~ f`instance]}

getFixture:{[name]
    if[not name in key .tst.fixtures; '"Fixture not found: ", string[name]];
    f: .tst.fixtures[name];
    if[(f[`scope]~`session) and .tst.fixtureInitialized f; :f`instance];
    v: f`val;
    if[not f[`setup]~{}; v: @[f[`setup]; v; {[name;e] '"Setup failed for '", string[name], "': ", e}[name]]];
    if[f[`scope]~`session; .tst.fixtures[name]: f,`instance`initialized!(v;1b)];
    v
 }

teardownFixture:{[name;val]
  if[not name in key .tst.fixtures; :()];
  f: .tst.fixtures name;
  if[not f[`teardown]~{};
    @[f[`teardown]; val; {[fixtureName;err]
        .tst.recordCleanupError[`sessionFixture;
            "Fixture '",string[fixtureName],"' teardown failed: ",err]
      }[name]]];
 }

cleanupAllFixtures:{[]
    if[not count .tst.fixtures; :()];
    fks: key .tst.fixtures;
    / Filter to session fixtures with instances, safely handling missing/invalid entries
    sFixtures: fks where {
        f: @[{.tst.fixtures x}; x; {`invalid}];
        if[f ~ `invalid; :0b];
        if[-11h = type f; :0b];  / Just a symbol reference, not a dict
        if[not 99h = type f; :0b];  / Not a dictionary
        (f[`scope] ~ `session) and .tst.fixtureInitialized f
    } each fks;
    if[0 < count sFixtures;
        {[fname]
            f: @[{.tst.fixtures x}; fname; {(::)}];
            if[(::) ~ f; :()];
            if[99h = type f;
                .tst.fixtures[fname]: f,`instance`initialized!((::);0b);
                .tst.teardownFixture[fname; f`instance]];
        } each sFixtures;
    ];
 }

loadFixture:{[path;name]
    / Get file extension from path
    p: .resq.util.pathToString path;
    base: last "/" vs p;
    parts: "." vs base;
    fext: `$$[1 < count parts; last parts; ""];

    / Handle based on extension or type (single line for q parser)
    $[fext in `txt`csv`psv`tsv; .tst.loadFixtureTxt[path;name]; .resq.util.isFile p; .tst.loadFixtureFile[path;name]; .tst.loadFixtureDir[path;name]]
 }

fixture: .tst.fixtureAs[;` ]

/ What a database load defines is found by comparing the namespace before and
/ after it. q puts the tables, the partition variable and each file of the
/ database root (the sym file among them) into the namespace that is current
/ when the load runs, which is the test file's sandbox unless -root-load is
/ on. The helpers used to look for these names in root only.
dirNamespace:{[] $[`context in key `.tst; .tst.context; system "d"]};

/ get `.name gives the namespace as a dictionary; its values are references.
dirNames:{[ns] get ns};

/ A root name is written `..name, so that get and set reach root from any
/ current namespace.
dirQualify:{[ns;names] ` sv' ns,'names};

/ q's tables signals 'type for a namespace whose values make one typed
/ vector. Such a namespace holds no table.
dirTables:{[ns] @[tables; ns; {[e] `symbol$()}]};

dirDrop:{[ns;names]
    names: names inter key ns;
    if[count names; ![ns; (); 0b; names]];
 };

/ Record what one load did to the namespace: names it created are removed
/ with the fixture, and the host's value of a name it replaced is kept once,
/ from before the first fixture touched it.
dirRecordLoad:{[ns;before]
    after: .tst.dirNames ns;
    names: (key after) except `;
    created: names except key before;
    kept: names inter key before;
    changed: kept where not (before kept) ~' after kept;
    saved: .tst.savedDir;
    changed: changed except (saved`introduced), key saved`replaced;
    saved[`introduced]: distinct (saved`introduced), created;
    saved[`replaced]: (saved`replaced), changed!before changed;
    .tst.savedDir: saved;
    created, changed
 };

/ q resolves the domain of an enumerated column in root, wherever the
/ database was loaded: `select from t where sym=`x` signals 'sym when the
/ sym file sits in a sandbox. Give root the symbol lists a load brought in,
/ as a load from root would, and remember what root held.
dirMirrorDomains:{[ns]
    if[ns ~ `.; :()];
    saved: .tst.savedDir;
    names: (saved`introduced), key saved`replaced;
    names: names where {[ns;n] 11h = type @[get; ` sv ns,n; {[e] ::}]}[ns] each names;
    fresh: names except (saved`rootIntroduced), key saved`rootReplaced;
    present: fresh inter key `.;
    saved[`rootReplaced]: (saved`rootReplaced), present!get each .tst.dirQualify[`.;present];
    saved[`rootIntroduced]: (saved`rootIntroduced), fresh except present;
    .tst.savedDir: saved;
    {[ns;n] (` sv `.,n) set get ` sv ns,n}[ns] each names;
 };

loadFixtureDir:{[f;name]
    / Extract fixture/directory name
    p: .resq.util.pathToString f;
    fixtureName: `$last "/" vs p;
    origCtx: system "d";
    ctx: .tst.dirNamespace[];
    sourcePath: .resq.util.normalizePath $[(0 < count p) and "/" = first p; p; (system "cd"), "/", p];

    if[(sourcePath ~ .tst.currentDirFixtureSource) and (count .tst.savedDir) and ctx ~ .tst.savedDir`context;
        / Loaded by an earlier test of this suite. The runner puts the
        / working directory back after every test, and q reads a partition
        / relative to it; a test's leak check may have taken root's copy of
        / an enumeration domain.
        system "cd ", .tst.currentDirFixturePath;
        .tst.dirMirrorDomains ctx;
        :fixtureName ^ name];

    / The first load owns one snapshot until the host is restored.
    prepared: @[{[x] $[count .tst.savedDir; .tst.dirUnload[]; .tst.saveDir[]]; (0b; "")}; (); {[e] (1b; e)}];
    system "d ", string origCtx;
    if[first prepared;
        .tst.restoreDir[];
        '"Fixture load failed for '", p, "': ", last prepared];
    before: .tst.dirNames ctx;
    outcome: .[{[ctx;p]
          system "d ", string ctx;
          (0b; .resq.util.loadQFile p)
        };
        (ctx;p);
        {[e](1b;e)}];
    system "d ", string origCtx;
    / A failed load can already have defined tables and partition variables.
    .tst.dirRecordLoad[ctx;before];
    if[first outcome;
        .tst.restoreDir[];
        '"Fixture load failed for '", p, "': ", last outcome];
    .tst.dirMirrorDomains ctx;
    .tst.currentDirFixture: fixtureName;
    .tst.currentDirFixtureSource: sourcePath;
    .tst.currentDirFixturePath: system "cd";
    / Return the fixture name (like other load functions)
    fixtureName ^ name
 }

loadFixtureTxt:{[f;name]
    / Extract fixture name from path (filename without extension)
    p: .resq.util.pathToString f;
    base: last "/" vs p;
    parts: "." vs base;
    fnameDefault: `$$[1 < count parts; "." sv -1 _ parts; base];
    fname: fnameDefault ^ name;

    / Read and parse content
    h: .resq.util.pathToHsym f;
    content: (raze l[0;1] vs l[0];enlist l[0;1]) 0: 1 _ l: read0 h;
    .tst.mock[fname; content];
    fname
 }

loadFixtureFile:{[f;name]
    / Extract fixture name from path
    p: .resq.util.pathToString f;
    base: last "/" vs p;
    fnameDefault: `$base;
    fname: fnameDefault ^ name;

    / Load file content
    h: .resq.util.pathToHsym f;
    .tst.mock[fname; get h];
    fname
 }

/ q's directory loader sets these process-wide partition and segment values,
/ including the current .Q.view and the cached table/partition counts.
fixtureDbKeys: `d`D`P`PD`PV`PN`pd`pv`pf`pt`pn`u`vp

saveDir:{
  origCtx: system "d";
  ctx: .tst.dirNamespace[];
  system "d ", string ctx;
  / The host's partition variables, in the namespace its database was loaded
  / into and in root.
  ctxVars: .tst.findDirVarsIn ctx;
  rootVars: $[ctx~`.; `symbol$(); .tst.findDirVars[]];
  tbls: tables[];
  / Save table values by qualified name. For a splay this retains the table's
  / original mapped path. A partitioned table also requires q's database
  / metadata, which is shared even when the fixture runs in another namespace.
  tblNames: ` sv' ctx,'tbls;
  ctxNames: ` sv' ctx,'ctxVars except tbls;
  rootNames: ` sv' `.,'rootVars;
  dirNames: distinct ctxNames, rootNames;
  metaKeys:.tst.fixtureDbKeys inter key `.Q;
  .tst.savedDir:`directory`context`vars`tables`dbMetadata`introduced`replaced`rootIntroduced`rootReplaced!(
      system "cd"; ctx;
      dirNames!get each dirNames;tblNames!get each tblNames;metaKeys#(get `.Q);
      `symbol$(); ()!(); `symbol$(); ()!());
  if[count tbls; ![ctx; (); 0b; tbls]];
  .tst.dirDrop[ctx; ctxVars];
  if[count rootVars; .tst.removeDirVars rootVars];
  system "d ", string origCtx;
 }

/ Take the loaded fixture out of its namespace before the next one loads:
/ drop names and tables it created, and put back any names or root domains
/ it temporarily replaced so the next fixture sees a clean host state.
dirUnload:{[]
  saved: .tst.savedDir;
  ctx: saved`context;
  .tst.removeDirVars `;
  .tst.dirDrop[ctx; saved`introduced];
  .tst.dirDrop[ctx; .tst.dirTables ctx];
  replaced: saved`replaced;
  if[count replaced; (.tst.dirQualify[ctx; key replaced]) set' value replaced];
  / Root's copies of the enumeration domains this fixture brought in, and
  / any pre-existing root domains it shadowed.
  .tst.dirDrop[`.; saved`rootIntroduced];
  rootReplaced: saved`rootReplaced;
  if[count rootReplaced; (.tst.dirQualify[`.; key rootReplaced]) set' value rootReplaced];
  saved[`introduced]: `symbol$();
  saved[`replaced]: ()!();
  saved[`rootIntroduced]: `symbol$();
  saved[`rootReplaced]: ()!();
  .tst.savedDir: saved;
 }

/ Explicit vars win; ` or (::) means "whatever is loaded now" (as in qspec).
/ The old x^findDirVars[] signalled 'length whenever an explicit list and the
/ current vars differed in length, which happens once the saved tables have
/ been deleted from root context. Null names are dropped: "delete  from `."
/ would clear the whole root namespace.
removeDirVars:{
  v:reverse $[(x~(::)) or x~`;.tst.findDirVars[];(),x];
  v:v where not null v;
  if[0<count v; {value "delete ",string[x]," from `."} each v]}

restoreDir:{
  origCtx: system "d";
  saved:.tst.savedDir;
  if[0=count saved; :()];
  / A failed load can already have installed partition variables.
  .tst.dirUnload[];
  .tst.currentDirFixture: `;
  .tst.currentDirFixtureSource: "";
  .tst.currentDirFixturePath: "";
  ctx:saved`context;
  / Restore the live table handles and metadata. Opening this directory as
  / a database could load unrelated files when the caller had changed cwd.
  outcome:@[{system "cd ",x;(0b;"")};saved`directory;{[e](1b;e)}];
  metadata:saved`dbMetadata;
  introduced:.tst.fixtureDbKeys except key metadata;
  .Q:(introduced _ .Q),metadata;
  rootReplaced:saved`rootReplaced;
  (.tst.dirQualify[`.;key rootReplaced]) set' value rootReplaced;
  replaced:saved`replaced;
  (.tst.dirQualify[ctx;key replaced]) set' value replaced;
  vars:saved`vars;
  (key vars) set' value vars;
  originalTables:saved`tables;
  (key originalTables) set' value originalTables;
  system "d ",string origCtx;
  .tst.savedDir:()!();
  if[first outcome;'last outcome];
 }

/ The partition variables of a database loaded into a namespace: the
/ partition field, the partitioned tables and the files of the database root
/ that the load turned into variables.
findDirVarsIn:{[ns]
 $[0<count where -1h = (type .Q.qp get @) each .tst.dirQualify[ns;.tst.dirTables ns];
  [
      c: distinct @[get;`.Q.pf;()], @[get;`.Q.pt;()], pvals where not any (pvals:key `:.) like/:(string @[get;`.Q.pv;()]),enlist "par.txt";
      c where c in key ns
  ];
  `symbol$()]
 }

findDirVars:{
 $[0<count where -1h = (type .Q.qp get @) each ` sv' `.,'tables `.;
  [
      c: distinct @[get;`.Q.pf;()], @[get;`.Q.pt;()], pvals where not any (pvals:key `:.) like/:(string @[get;`.Q.pv;()]),enlist "par.txt";
      c where c in key `.
  ];
  ()]
 }

/ ---- What a test file does while it loads --------------------------------
/ A test file is loaded once, before any suite runs, and the caller's working
/ directory and namespace are put back after it. Two things went wrong with
/ what the file itself had done by then.
/ A file whose load was cut short has no suite left, but the mocks it made,
/ the fixtures and cleanup tasks it registered and the database it loaded
/ stayed for the files after it.
/ A file that loads a database at its top (\l db) could not query it in its
/ own tests: q reads a partition relative to the working directory, which
/ had been put back, keeps one set of partition metadata for the process,
/ which the next file's database replaced, and resolves an enumeration in
/ root, where a file with a namespace of its own had put nothing.

/ The state a load can change, taken before it.
fileLoadSnapshot:{[ns]
    `mockNames`mockRemovals`fixtures`cleanups`specCleanups`dbMetadata`names!(
        key .tst.mockState.store; .tst.mockState.removeList;
        key .tst.fixtures; count .tst.cleanupTasks; count .tst.specCleanupTasks;
        (.tst.fixtureDbKeys inter key `.Q)#get `.Q;
        @[get; ns; {[e] ()!()}])
 };

restoreDbMetadata:{[metadata]
    introduced: (.tst.fixtureDbKeys inter key `.Q) except key metadata;
    .Q: (introduced _ .Q), metadata;
 };

restoreNamespaceKeys:{[ns;old;names]
    if[0 = count names; :()];
    .tst.dirDrop[ns; names except key old];
    kept: names inter key old;
    if[count kept;
        {[k;v] @[{[n;val] if[not first @[{(1b; view x)}; n; {(0b; x)}]; n set val]}[k]; v; {[e] ::}]}'[
            .tst.dirQualify[ns; kept]; old kept]];
 };

/ After a load that was cut short. Cleanup tasks the file registered are for
/ what it had created: they run now, not in another file's first test.
undoFileLoad:{[ns;rootLoad;before]
    .tst.restoreMocksSince[before`mockNames; before`mockRemovals];
    added: (key .tst.fixtures) except before`fixtures;
    / A session fixture the file had already created is torn down first.
    {[fname]
        f: @[{.tst.fixtures x}; fname; {[e] (::)}];
        if[not 99h = type f; :()];
        if[not (`session ~ @[{x`scope}; f; {[e] `}]) and 1b ~ @[.tst.fixtureInitialized; f; {[e] 0b}]; :()];
        .tst.fixtures[fname]: f,`instance`initialized!((::);0b);
        .tst.teardownFixture[fname; f`instance];
      } each added;
    if[count added; .tst.fixtures:: added _ .tst.fixtures];
    tasks: (before`cleanups) _ .tst.cleanupTasks;
    .tst.cleanupTasks:: (before`cleanups) # .tst.cleanupTasks;
    if[count tasks; .tst.drainQueue tasks];
    specTasks: (before`specCleanups) _ .tst.specCleanupTasks;
    .tst.specCleanupTasks:: (before`specCleanups) # .tst.specCleanupTasks;
    if[count specTasks; .tst.drainQueue specTasks];
    .tst.restoreDbMetadata before`dbMetadata;
    / What the file defined is in its own namespace, which nothing else uses.
    / Under -root-load it went into root: undo the names this load changed.
    if[not rootLoad; @[{[n] n set (enlist `)!enlist (::)}; ns; {[e] ::}]];
    if[rootLoad;
        after: @[get; `.; {[e] ()!()}];
        old: before`names;
        afterNames: (key after) except `;
        oldNames: (key old) except `;
        created: afterNames except oldNames;
        gone: oldNames except afterNames;
        kept: afterNames inter oldNames;
        changed: kept where not (old kept) ~' after kept;
        .tst.restoreNamespaceKeys[`.; old; distinct created, gone, changed]];
 };

fileContextKey:{[path] `$.tst.canonicalPath .resq.util.pathToString path};

/ After a load that completed: keep any top-level mocks the file installed
/ (and undo them now so later files load cleanly), and when the file left the
/ working directory in a database it loaded, keep what its suites need to read
/ it. Both are entered for each of this file's suites and restored afterwards.
rememberFileContext:{[path;ns;before;cwdBefore]
    fileMocks: .tst.captureMocksSince[before`mockNames; before`mockRemovals];
    if[count fileMocks; .tst.restoreMocksSince[before`mockNames; before`mockRemovals]];
    cwdNow: system "cd";
    dbMetaNow: (.tst.fixtureDbKeys inter key `.Q)#get `.Q;
    after: @[get; ns; {[e] ()!()}];
    names: (key after) except `;
    old: before`names;
    touched: names where {[old;after;n] $[n in key old; not old[n] ~ after n; 1b]}[old;after] each names;
    hasDb: 0b;
    dbNames: `symbol$();
    dbVals: ();
    if[cwdNow ~ cwdBefore;
        if[not dbMetaNow ~ before`dbMetadata;
            if[ns ~ `.;
                pt: @[get; `.Q.pt; {[e] `symbol$()}];
                pf: @[get; `.Q.pf; {[e] `symbol$()}];
                .tst.restoreNamespaceKeys[`.; old; touched inter distinct pt, pf]];
            .tst.restoreDbMetadata before`dbMetadata]];
    if[not cwdNow ~ cwdBefore;
        mapped: touched where {[after;n] v: after n; $[98h = type v; -1h = type .Q.qp v; 0b]}[after] each touched;
        files: @[{[d] key hsym `$d}; cwdNow; {[e] `symbol$()}];
        field: @[get; `.Q.pf; {[e] `symbol$()}];
        if[0 = count mapped;
            / Reloading a database whose tables already stood in the namespace leaves
            / identical mapped descriptors, so `touched` can be empty.
            pt: @[get; `.Q.pt; {[e] `symbol$()}];
            cand: names inter distinct files, pt;
            mapped: cand where {[after;n] v: after n; $[98h = type v; -1h = type .Q.qp v; 0b]}[after] each cand];
        if[0 = count mapped;
            if[not dbMetaNow ~ before`dbMetadata; .tst.restoreDbMetadata before`dbMetadata]];
        if[0 < count mapped;
            hasDb: 1b;
            dirDomains: (names inter files) where {[after;n] 11h = type after n}[after] each names inter files;
            dbNames: distinct (touched inter distinct mapped, files, field), mapped, (names inter field), dirDomains;
            dbVals: after dbNames;
            / Under -root-load the database's tables and symbol lists went into root,
            / which every file shares. Put root back now so later files do not see this
            / file's database while loading or running; enterFileContext brings it back
            / for this file's suites.
            if[ns ~ `.; .tst.restoreNamespaceKeys[`.; old; dbNames]];
            / The metadata is the process's. The files loaded after this one, and
            / the suites of files with no database, get it as it was.
            .tst.restoreDbMetadata before`dbMetadata]];
    if[hasDb or 0 < count fileMocks;
        if[not `fileContexts in key `.tst.app; .tst.app.fileContexts: ()!()];
        .tst.app.fileContexts[.tst.fileContextKey path]: `hasDb`cwd`ns`names`values`dbMetadata`mocks!(
            hasDb; cwdNow; ns; dbNames; dbVals; dbMetaNow; fileMocks)];
 };

/ Before a suite of such a file runs: its database's directory, metadata and
/ variables (with its symbol lists lent to root), and any top-level mocks the
/ file installed. What was there is kept for leaveFileContext / releaseSuiteMocks.
enterFileContext:{[spec]
    .tst.app.activeFileContext: ();
    if[not `tstPath in key spec; :()];
    contexts: @[get; `.tst.app.fileContexts; {[e] ()!()}];
    if[0 = count contexts; :()];
    k: .tst.fileContextKey spec`tstPath;
    if[not k in key contexts; :()];
    c: contexts k;
    if[1b ~ $[`hasDb in key c; c`hasDb; 1b];
        ns: c`ns; names: c`names; vals: c`values;
        domains: $[ns ~ `.; `symbol$(); names where 11h = type each vals];
        held: names inter key ns;
        rootHeld: domains inter key `.;
        .tst.app.activeFileContext: `ns`names`held`heldValues`domains`rootHeld`rootValues`dbMetadata!(
            ns; names; held; get each .tst.dirQualify[ns;held];
            domains; rootHeld; get each .tst.dirQualify[`.;rootHeld];
            (.tst.fixtureDbKeys inter key `.Q)#get `.Q);
        (.tst.dirQualify[ns;names]) set' vals;
        (.tst.dirQualify[`.;domains]) set' vals names?domains;
        .tst.restoreDbMetadata c`dbMetadata;
        system "cd ", c`cwd;
        .tst.cwdAfterRestore: c`cwd];
    if[`mocks in key c;
        if[(99h = type c`mocks) and 0 < count c`mocks;
            .tst.applySavedMocks c`mocks;
            .tst.captureSuiteMocks[]]];
 };

/ After the suite: what enterFileContext replaced. The working directory is
/ put back with the rest of the suite's runtime context.
leaveFileContext:{[]
    p: @[get; `.tst.app.activeFileContext; {[e] ()}];
    .tst.app.activeFileContext: ();
    if[not 99h = type p; :()];
    ns: p`ns;
    .tst.dirDrop[ns; (p`names) except p`held];
    (.tst.dirQualify[ns;p`held]) set' p`heldValues;
    .tst.dirDrop[`.; (p`domains) except p`rootHeld];
    (.tst.dirQualify[`.;p`rootHeld]) set' p`rootValues;
    .tst.restoreDbMetadata p`dbMetadata;
 };

/ Cleanup Registry
/ Two queues: expec-scope (runs after each expectation) and spec-scope
/ (runs at end of spec, AFTER resource teardown). Spec scope is the right
/ choice for cleanups that depend on resources the runner closes for you,
/ e.g. unlinking a file whose handle the test deliberately leaks.
if[not `cleanupTasks in key `.tst; cleanupTasks:: ()];
if[not `specCleanupTasks in key `.tst; specCleanupTasks:: ()];
if[not `cleanupErrors in key `.tst.app; .tst.app.cleanupErrors: ()];

/ Record cleanup failures as structured run state. They are injected into the
/ final result set after all cleanup attempts finish, so CI cannot go green when
/ teardown failed and later cleanup steps still get a chance to run.
recordCleanupError:{[scope;err]
    ctx: @[get; `.tst.currentContext; {()!()}];
    isDict: 99h = type ctx;
    sourcePath: $[isDict; $[`file in key ctx; .tst.toString ctx`file; ""]; ""];
    suiteName: $[isDict; $[`suite in key ctx; .tst.toString ctx`suite; ""]; ""];
    testName: $[isDict; $[`test in key ctx; .tst.toString ctx`test; ""]; ""];
    messageText: .tst.toString err;
    .tst.app.cleanupErrors,: enlist `scope`file`suite`test`message!(
        scope;sourcePath;suiteName;testName;messageText);
    -1 "ERROR: Cleanup failure [", .tst.toString[scope], "]",
        $[count suiteName; " in ",suiteName; ""],
        $[count testName; " :: ",testName; ""], ": ", messageText;
    messageText
 };

registerCleanup:{[func;args]
    .tst.cleanupTasks,: enlist `func`args!(func;args);
 }

registerSpecCleanup:{[func;args]
    .tst.specCleanupTasks,: enlist `func`args!(func;args);
 }

drainQueue:{[q]
    if[0 = count q; :()];
    outcomes: {[t]
        $[0 = count t`args;
          @[{[fn] (0b;fn[])};t`func;{[err] (1b;err)}];
          @[{[task] (0b;.[task`func;task`args])};t;{[err] (1b;err)}]]
      } each q;
    failed: outcomes where 1b ~/: first each outcomes;
    if[count failed; .tst.recordCleanupError[`cleanupTask;] each last each failed];
    last each failed
 }

runCleanupTasks:{[]
    tasks: .tst.cleanupTasks;
    .tst.cleanupTasks:: (); / Clear first to prevent recursion or double runs
    .tst.drainQueue tasks;
 }

runSpecCleanupTasks:{[]
    tasks: .tst.specCleanupTasks;
    .tst.specCleanupTasks:: ();
    .tst.drainQueue tasks;
 }

/ A name of its own for each temporary file: the time, the process and a
/ count. It drew a random number, from q's one random stream, which moved
/ every later draw of a test that had seeded it (\S 42) to get a known
/ sequence.
tempFileCount: 0;
tempFile:{[suffix]
    / Generate unique name inside tempRoot without colons so read-only project
    / checkouts work and paths stay clean across POSIX tools.
    .tst.tempFileCount+: 1;
    fn: "resq_", string[`long$.z.p], "_", string[.z.i], "_", string[.tst.tempFileCount], suffix;
    path: .resq.util.normalizePath .resq.util.tempRoot[], "/", fn;
    
    / Register for cleanup
    .tst.registerCleanup[{[p] @[hdel; hsym `$p; {}]}; enlist path];
    
    path
 }

\d .
