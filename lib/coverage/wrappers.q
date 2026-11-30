/ Build q callables in their original namespace. A retained wrapper bypasses
/ measurement when its captured epoch differs from the active session.
/ Remaining positional arity of a q callable (lambda, primitive, projection,
/ or composition), or 0Nj when it cannot be wrapped safely.
.tst.covFuncArity:{[fn]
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

/ The namespace a function resolves its unqualified globals in, as "." or
/ ".name". q fixes it when it compiles a lambda and keeps it as the first item
/ of the lambda's globals; a projection has that of the lambda it projects.
.tst.covFunctionContext:{[fn]
    f: fn;
    / A projection of a projection still ends in one lambda or primitive.
    while[104h = type f; f: first value f];
    if[not 100h = type f; :enlist "."];
    ctx: first (value f) 3;
    $[null ctx; enlist "."; ".", string ctx]
 };

/ A retained callback must still work after its coverage session ends, even
/ when an embedded caller restores a .tst namespace without any probe helpers.
.tst.covEpochGuard:{[]
    string[.tst.coverageEpoch],"~@[get;`.tst.coverageEpoch;0Np]"
 };

/ The error of the last compilation that failed, for the refusal that names it.
.tst.covLastCompileError:"";

.tst.covCompileIn:{[ns;source]
    previous:system "d";
    .tst.covLastCompileError:"";
    compiled:@[{[pair]system "d ",pair 0;value pair 1};(ns;source);
        {[e] .tst.covLastCompileError:e; ::}];
    system "d ",string previous;
    compiled
 };

/ Why a body with probes did not compile. q allows 239 constants and 110
/ globals in one function; a statement probe adds up to two constants, so a
/ function of about a hundred statements keeps its entry probe only.
.tst.covCompileRefusal:{[]
    e:.tst.covLastCompileError;
    "the body with probes does not compile",$[
        e~"limit";": it would hold more constants than q allows in one function ('limit)";
        e~"globals";": it would refer to more globals than q allows in one function ('globals)";
        count e;" ('",e,")";
        ""]
 };

.tst.covNeedsOriginalFrame:{[fn]
    source:last value fn;
    if[0=count ss[source;".z.s"]; :0b];
    code:"\n" sv .tst.static.maskKeepingQuotes "\n" vs source;
    sites:ss[code;".z.s"];
    sites:sites where .tst.qlex.wholeIdentAt[code;;".z.s"] each sites;
    locals:raze (value fn)1 2;
    globals:1 _ (value fn) 3;
    prefixWords:`each`peach`over`scan`prior`neg`not`abs`first`last`count`reverse,
        `enlist`til`raze`distinct`asc`desc`floor`ceiling`sum`prd`string`type`null,
        `prev`next`deltas`ratios`differ`sums`prds`mins`maxs`where`group`flip`cols`meta`tables`views;
    any {[code;locals;globals;prefixWords;site]
        rawTail:(site+4) _ code;
        tail:(sum mins rawTail in " \t") _ rawTail;
        if[0=count tail; :1b];
        / Self recursion can use its new frame, including literals (`sym, "str", -1),
        / iterators (.z.s each x, .z.s'[x;y]), apply (.z.s . args, .z.s @ x),
        / and local/global/unary arguments. A value that escapes or inspects that
        / frame needs the original function's native metadata.
        c:first tail;
        if[c in "[(0123456789'\"`/\\@"; :0b];
        if[("-"=c) and (1<count tail) and (tail 1) in "0123456789."; :0b];
        if[("."=c) and (1<count tail) and (tail 1) in " \t([",.Q.a,.Q.A,"."; :0b];
        word:(sum mins tail in .tst.qlex.identChars)#tail;
        if[(`$word) in prefixWords; :0b];
        not ((0<count word) and (`$word) in locals,globals)
    }[code;locals;globals;prefixWords;] each sites
 };

.tst.covLambdaWrapper:{[name;file;original;body]
    source:last value original;
    args:";" sv string (value original)1;
    call:"[",args,"]";
    path:ssr[ssr[string file;"\\";"\\\\"];"\"";"\\\""];
    record:".tst.recordExecution[`$\"",path,"\";`",string[name],"]";
    active:$[original~body;record;
        record,";:(",last[value body],")",call];
    text:"{",call,"if[",.tst.covEpochGuard[],";",active,"];(",source,")",call,"}";
    .tst.covCompileIn[.tst.covFunctionContext original;text]
 };

/ Projections and compositions capture bound arguments, sometimes far larger
/ than the source file. Preserve them by reference, including their namespace.
/ A lambda that hands out or inspects its own frame through .z.s is kept by
/ reference too: recompiling its source cannot reproduce the file and line of
/ that frame, and the original object called from here still has them.
.tst.covDispatch:{[epoch;file;name;original;args]
    if[epoch~@[get;`.tst.coverageEpoch;0Np]; .tst.recordExecution[file;name]];
    original . args
 };

.tst.covDerivedWrapper:{[name;file;original;arity]
    args:";" sv "a",/:string til arity;
    pack:$[arity=1;"enlist a0";"(",args,")"];
    dispatch:.tst.covDispatch[.tst.coverageEpoch;file;name;original;];
    if[(104h=type original) and arity<8;
        / Binding the dispatcher leaves exactly the application's open slots.
        / A unary composition applied to a hole can call its packer eagerly.
        applyFn:value "{[fn;",args,"] fn[",pack,"]}";
        :applyFn[dispatch;]];
    packFn:$[arity=1;enlist;value "{[",args,"] ",pack,"}"];
    composed:('[dispatch;packFn]);
    / An eight-slot projection already occupies q's maximum valence. Project
    / its eight-argument packer with q's actual omitted-argument value.
    $[104h=type original; composed . 8#enlist last value +[;]; composed]
 };
