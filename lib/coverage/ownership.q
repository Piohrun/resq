/ Live q bindings owned by coverage, in first-install order. Reload replaces an
/ entry in place. A failed restore retains the exact original and wrapper for retry.
/ A name the program gave another value while it was measured is not a failed
/ restore: the value is the program's and stays, and the run names the
/ function among those it could not measure.
if[not `coverageBlockedValues in key `.tst;.tst.coverageBlockedValues:()!()];
if[not `coverageLifecycleDiagnostics in key `.tst;.tst.coverageLifecycleDiagnostics:()];
if[not `coverageLifecycleFailed in key `.tst;.tst.coverageLifecycleFailed:0b];
if[not `coverageInstallFailed in key `.tst;.tst.coverageInstallFailed:0b];
if[not `coverageInstallErrors in key `.tst;.tst.coverageInstallErrors:()];
/ Names found, in this session, still holding a value from an earlier one.
if[not `coverageStillBlocked in key `.tst;.tst.coverageStillBlocked:`symbol$()];

.tst.nativeCoverageAssign:{[name;definition]
    .[{[n;v] n set v;`ok`error!(1b;"")};(name;definition);{[e]`ok`error!(0b;e)}]
 };
.tst.coverageAssign:.tst.nativeCoverageAssign;

.tst.recordCoverageLifecycle:{[phase;name;status;message]
    row:`phase`name`status`message!(phase;.tst.toString name;status;.tst.toString message);
    .tst.coverageLifecycleDiagnostics,:enlist row;
    ::
 };

/ Whether two definitions are one source definition. q keeps a lambda's
/ namespace in the lambda, so the same text compiled in two namespaces is not
/ `~`. Each test file has a sandbox namespace of its own: a source file a second
/ test file loads again gives exactly such a pair, and it is a reload, not a
/ stub. The text is the last item of a lambda's value.
.tst.covSameSource:{[a;b]
    if[a ~ b; :1b];
    ta: type a;
    if[not ta = type b; :0b];
    if[100h = ta; :(last value a) ~ last value b];
    if[ta in 104 105h;
        va: value a; vb: value b;
        if[not count[va] = count vb; :0b];
        / Pass elements as a 1-arg pair: passing (::) (an omitted projection
        / slot) directly to a dyadic function creates a projection instead of
        / evaluating it.
        :all {[p] x: p 0; y: p 1;
            $[((::)~x) or (::)~y; x~y; .tst.covSameSource[x;y]]
          } each flip (va; vb)];
    0b
 };

/ A symbol may be a legitimate host value, including resQ's missing-value
/ sentinel. Preserve binding existence separately when deciding who owns it.
.tst.coverageBinding:{[name] @[{(1b;get x)};name;{(0b;::)}]};

/ Joining singleton dictionaries widens the values when one name is rebound
/ to a symbol and another to a lambda. Index assignment can signal type.
.tst.coverageBlockName:{[name;live]
    .tst.coverageBlockedValues:.tst.coverageBlockedValues,(enlist name)!enlist live;
    .tst.coverageOwners _:name;
 };

.tst.coverageInstallProblem:{[name;status;reason]
    message:$[status~`error;"Coverage wrap failed for ",string[name],": ",reason;
        string[name],": ",reason];
    if[status~`error;-1 message];
    .tst.recordCoverageLifecycle[`install;name;status;$[status~`error;message;reason]];
    .tst.coverageInstallFailed:1b;
    .tst.coverageInstallErrors,:enlist message;
    ::
 };

/ Return the live callable eligible for wrapping. The caller uses its actual
/ compilation namespace even after another test has loaded the same source.
.tst.coverageInstallOriginal:{[name]
    if[name in .tst.coverageSkipNames;:.tst._covMissing];
    binding:.tst.coverageBinding name;
    if[not first binding;:.tst._covMissing];
    live:last binding;
    if[name in key .tst.coverageBlockedValues;
        if[live~.tst.coverageBlockedValues name;
            / The value the program assigned in an earlier session is still
            / there. It is not the source's function and gets no wrapper;
            / the caller lists the function as not measured.
            .tst.recordCoverageLifecycle[`install;name;`blocked;
                "a value assigned in place of the wrapper still holds the name"];
            .tst.coverageStillBlocked:distinct .tst.coverageStillBlocked,name;
            :.tst._covMissing];
        .tst.coverageBlockedValues _:name];
    if[not name in key .tst.coverageOwners;:live];
    owner:.tst.coverageOwners name;
    if[live~owner`wrapper;:.tst._covMissing];
    if[.tst.covSameSource[live;owner`original];:live];
    / The name holds another definition than the one wrapped here. Written
    / without a namespace, a name is a member of the namespace its file was
    / loaded from, and each test file has one of its own: `init` in feed.q and
    / `init` in rdb.q are two globals when two test files load them. That is
    / no conflict. The caller compares the value with the file it is
    / instrumenting, wraps that file's function and takes the record over;
    / the first file's wrapper stays in its own namespace and keeps counting.
    if[not (.tst.covBindingName name)~owner`binding;
        .tst.recordCoverageLifecycle[`install;name;`superseded;"the name is bound in another namespace"];
        :live];
    .tst.coverageBlockName[name;live];
    .tst.coverageInstallProblem[name;`ownership_conflict;"live definition changed while an owned wrapper was registered"];
    .tst._covMissing
 };

/ The global a name is bound to from the current namespace, written so that
/ it names the same global from any namespace: a name with a leading dot is
/ absolute, and a bare name is a member of the current namespace (`..name
/ in root).
.tst.covBindingName:{[name]
    if["."=first string name;:name];
    ` sv (system "d"),name
 };

/ Reserve the complete restoration record before changing the live name. An
/ assignment hook can signal after writing, in which case rollback still owns it.
/ The record keeps the global the wrapper went into: coverage stops under
/ another namespace than the one a bare name was installed from.
.tst.installCoverageWrapper:{[name;original;wrapper]
    .tst.coverageOwners[name]:`original`wrapper`binding!(original;wrapper;.tst.covBindingName name);
    assigned:.[.tst.coverageAssign;(name;wrapper);{[e]`ok`error!(0b;e)}];
    if[assigned`ok;:1b];
    binding:.tst.coverageBinding name;
    if[(first binding) and original~last binding;.tst.coverageOwners _:name];
    .tst.coverageInstallProblem[name;`error;assigned`error];
    0b
 };

/ A host can replace an entire namespace with data. Restoring a missing
/ descendant through that value would overwrite or corrupt the new binding.
.tst.coverageAncestorReplaced:{[name]
    path:string name;
    separators:where "."=path;
    parents:{[s;n]`$n#s}[path;] each separators where separators>0;
    any {[p]
        binding:.tst.coverageBinding p;
        if[not first binding;:0b];
        container:last binding;
        / Native q namespaces are dictionaries with the empty-symbol member.
        if[not 99h=type container;:1b];
        members:key container;
        $[11h=type members;not ` in members;1b]
    } each parents
 };

/ Compare the live binding before restoring it. Failed writes keep their
/ record. A value the program assigned in the wrapper's place is left where it
/ is and stays blocked until it changes again: it is never wrapped as if it
/ were the source's function. That is not an error of the run. A test file
/ that stubs a function of the source it loaded, or an application that binds
/ its handlers when it starts, ended every coverage run with a restoration
/ error while the same run without coverage passed.
.tst.restoreCoverageOne:{[assign;name]
    owner:.tst.coverageOwners name;
    / The global the wrapper went into, whatever namespace is current now.
    bound:owner`binding;
    binding:.tst.coverageBinding bound;
    live:last binding;
    if[not first binding;
        if[.tst.coverageAncestorReplaced bound;
            .tst.coverageOwners _:name;
            message:"ancestor was replaced; foreign value left untouched";
            .tst.recordCoverageLifecycle[`restore;name;`replaced;message];
            :""]];
    if[(not first binding) or live~owner`wrapper;
        assigned:assign[bound;owner`original];
        if[not assigned`ok;
            message:"assignment failed: ",assigned`error;
            .tst.recordCoverageLifecycle[`restore;name;`error;message];
            :message];
        .tst.coverageOwners _:name;
        .tst.recordCoverageLifecycle[`restore;name;`restored;""];
        :""];
    if[live~owner`original;
        .tst.coverageOwners _:name;
        .tst.recordCoverageLifecycle[`restore;name;`already_restored;""];
        :""];
    .tst.coverageBlockName[name;live];
    message:"live definition is not the owned wrapper; foreign value left untouched";
    .tst.recordCoverageLifecycle[`restore;name;`replaced;message];
    ""
 };

/ Whether a name coverage wrapped now holds something else: the program
/ assigned it, or replaced a namespace above it. A name that was deleted is
/ not replaced; its original is put back when coverage stops.
.tst.coverageReplaced:{[name]
    if[not name in key .tst.coverageOwners;:0b];
    owner:.tst.coverageOwners name;
    bound:owner`binding;
    binding:.tst.coverageBinding bound;
    if[not first binding;:.tst.coverageAncestorReplaced bound];
    live:last binding;
    not (live~owner`wrapper) or live~owner`original
 };

.tst.restoreCoverageOwners:{[assign]
    names:reverse key .tst.coverageOwners;
    errors:{[fn;name] @[.tst.restoreCoverageOne[fn;];name;{[n;e]
        .tst.recordCoverageLifecycle[`restore;n;`error;e];e}[name]]}[assign;] each names;
    errors where 0<count each errors
 };
