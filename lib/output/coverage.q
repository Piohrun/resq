/ Coverage report writers consume one captured model.

/ Older callers may pass a model built before reportPath was captured.
.tst.coverageReportPath:{[fileRow]
    $[`reportPath in key fileRow;fileRow`reportPath;.tst.repoRelativePath fileRow`path]
 };

.tst.coveragePublicFile:{[fileRow]
    publicKeys:(key fileRow) except `sourceLines`reportPath;
    public:publicKeys!fileRow publicKeys;
    public[`path]:.tst.coverageReportPath fileRow;
    public
 };

.tst.coveragePublicModel:{[model]
    `summary`files`contextMeasurement!(
        model`summary;.tst.coveragePublicFile each model`files;
        model`contextMeasurement)
 };

.tst.coverageStateLines:{[model]
    lines:("# resQ coverage state v5";
        "# F path function hits functionInstrumented statementInstrumented fallback";
        "# S path siteId function line column lambdaId lambdaDepth anonymous eligible instrumented hits fallback";
        "# B path siteId function kind conditionIndex line column lambdaId lambdaDepth anonymous eligible instrumented fallback";
        "# E siteId edgeId index label hits covered";
        "# C contextId kind testId attempt file";
        "# M contextId metricId kind file function siteId edgeIndex edgeLabel hits");
    fileRows:model`files;
    i:0;
    do[count fileRows;
        fileRow:fileRows i;
        filePath:.tst.coverageReportPath fileRow;
        funcs:fileRow`functions;
        j:0;
        do[count funcs;
            fn:funcs j;
            lines,:enlist " " sv (enlist "F";filePath;fn`name;string[fn`hits];
                string[fn`functionInstrumented];
                string[fn`statementInstrumented];fn`fallbackReason);
            j+:1];
        statementSites:fileRow`statementSites;
        j:0;
        do[count statementSites;
            site:statementSites j;
            lambdaText:$[count site`lambdaId;site`lambdaId;enlist "-"];
            lines,:enlist " " sv (enlist "S";filePath;site`siteId;
                site`function;string[site`line];string[site`column];lambdaText;
                string[site`lambdaDepth];string[site`anonymous];
                string[site`eligible];string[site`instrumented];
                string[site`hits];site`fallbackReason);
            j+:1];
        branches:fileRow`branches;
        j:0;
        do[count branches;
            site:branches j;
            lambdaText:$[count site`lambdaId;site`lambdaId;enlist "-"];
            lines,:enlist " " sv (enlist "B";filePath;site`siteId;site`function;
                site`kind;string[site`conditionIndex];string[site`line];
                string[site`column];lambdaText;string[site`lambdaDepth];
                string[site`anonymous];string[site`eligible];
                string[site`instrumented];site`fallbackReason);
            edges:site`edges;
            k:0;
            do[count edges;
                edge:edges k;
                lines,:enlist " " sv (enlist "E";site`siteId;edge`edgeId;
                    string[edge`index];edge`label;string[edge`hits];
                    string[edge`covered]);
                k+:1];
            j+:1];
        i+:1];
    contextMeasurement:model`contextMeasurement;
    if[1b~contextMeasurement`enabled;
        contexts:contextMeasurement`contexts;
        i:0;
        while[i<count contexts;
            ctx:contexts i;
            stateText:{[v]
                s:.tst.toString v;
                if[0=count s;:enlist "-"];
                $[-10h=type s;enlist s;s]
            };
            lines,:enlist " " sv (enlist "C";stateText ctx`contextId;
                stateText ctx`kind;stateText ctx`testId;
                stateText ctx`attempt;stateText ctx`file);
            metrics:ctx`metrics;
            j:0;
            while[j<count metrics;
                metric:metrics j;
                lines,:enlist " " sv (enlist "M";
                    stateText ctx`contextId;stateText metric`metricId;
                    stateText metric`kind;stateText metric`file;
                    stateText metric`function;stateText metric`siteId;
                    stateText metric`edgeIndex;stateText metric`edgeLabel;
                    stateText metric`hits);
                j+:1];
            i+:1]];
    lines
 };

.tst.writeCoverageState:{[model;outPath]
    idx:(count outPath)-(reverse outPath)?"/";
    dir:$[idx=0;".";idx#outPath];
    (hsym `$dir,"/coverage_state.txt") 0:.tst.coverageStateLines model;
    ::
 };

.tst.writeCoverageLCOV:{[model;outFile]
    outPath:.tst.resolvePath outFile;
    txt:"TN:resq\n";
    fileRows:model`files;
    i:0;
    do[count fileRows;
        fileRow:fileRows i;
        filePath:.tst.coverageReportPath fileRow;
        txt,:"SF:",filePath,"\n";
        funcs:fileRow`functions;
        j:0;
        do[count funcs;
            fn:funcs j;
            fnName:fn`name;
            txt,:"FN:",string[fn`line],",",fnName,"\n";
            txt,:"FNDA:",string[fn`hits],",",fnName,"\n";
            j+:1];
        lineRows:fileRow`lines;
        j:0;
        do[count lineRows;
            ln:lineRows j;
            txt,:"DA:",string[ln`line],",",string[ln`hits],"\n";
            j+:1];
        if[count lineRows;
            txt,:"LF:",string[fileRow`lineFound],"\n";
            txt,:"LH:",string[fileRow`lineHit],"\n"];
        if[1b~model[`summary;`branchMode];
            branches:fileRow`branches;
            branches:branches where {1b~x`eligible} each branches;
            j:0;
            do[count branches;
                site:branches j;
                edges:site`edges;
                siteHits:sum 0j,"j"${x`hits} each edges;
                k:0;
                do[count edges;
                    edge:edges k;
                    txt,:"BRDA:",string[site`line],",",string[site`block],",",
                        string[edge`index],",",
                        $[0j=siteHits;"-";string edge`hits],"\n";
                    k+:1];
                j+:1];
            txt,:"BRF:",string[fileRow`branchFound],"\n";
            txt,:"BRH:",string[fileRow`branchHit],"\n"];
        txt,:"FNF:",string[fileRow`functionFound],"\n";
        txt,:"FNH:",string[fileRow`functionHit],"\nend_of_record\n";
        i+:1];
    .tst.writeCoverageState[model;outPath];
    (hsym (`$":" , outPath)) 0:enlist txt;
    -1 "LCOV report written to: ",outPath;
    if[0=count fileRows;
        -1 "WARNING: coverage instrumented 0 functions - this report is empty.";
        -1 "         Declare the source inventory with --source src/.";
    ];
    outPath
 };

.tst.writeCoverageJSON:{[model;outFile]
    outPath:.tst.resolvePath outFile;
    public:.tst.coveragePublicModel model;
    runId:model`runId;
    if[not runId like "run_????????????????????????????????";
        '"coverage JSON requires authoritative run identity"];
    payload:`schemaVersion`kind`framework`frameworkVersion`runId`summary`files`contextMeasurement!(
        2;"resq-coverage";"resQ";model`frameworkVersion;runId;
        public`summary;public`files;public`contextMeasurement);
    (hsym (`$":" , outPath)) 0:enlist .tst.output.strictJson payload;
    -1 "Coverage JSON written to: ",outPath;
    outPath
 };

.tst.coverageHtmlEscape:{[text]
    s:.tst.toString text;
    s:ssr[s;"&";"&amp;"];
    s:ssr[s;"<";"&lt;"];
    s:ssr[s;">";"&gt;"];
    s:ssr[s;"\"";"&quot;"];
    s
 };

.tst.coverageFunctionHtml:{[fn]
    cls:$[fn`covered;"covered";"uncovered"];
    "<tr class=\"",cls,"\"><td>",.tst.coverageHtmlEscape[fn`name],
    "</td><td>",string[fn`line],"</td><td>",string[fn`hits],
    "</td><td>",string[fn`functionInstrumented],"</td><td>",
    string[fn`statementHit]," / ",string[fn`statementFound],
    "</td><td>",string[fn`statementInstrumented],"</td><td>",
    string[fn`statementSitesHit]," / ",string[fn`statementSitesFound],
    "</td><td>",string[fn`statementSitesInstrumented],"</td><td>",
    string[fn`branchHit]," / ",string[fn`branchFound],"</td><td>",
    string[fn`branchSitesInstrumented]," / ",
    string[fn`branchSitesEligible],"</td><td>",
    .tst.coverageHtmlEscape[fn`fallbackReason],"</td></tr>"
 };

.tst.coverageStatementSiteHtml:{[site]
    cls:$[not site`eligible;"unmeasured";site`covered;"covered";"uncovered"];
    lambdaText:$[site`anonymous;site`lambdaId;"named function"];
    "<tr class=\"",cls,"\"><td>",.tst.coverageHtmlEscape[site`siteId],
    "</td><td>",.tst.coverageHtmlEscape[site`function],"</td><td>",
    string[site`line],":",string[site`column],"</td><td>",
    .tst.coverageHtmlEscape[lambdaText],"</td><td>",
    string[site`lambdaDepth],"</td><td>",string[site`hits],"</td><td>",
    string[site`instrumented],"</td><td>",
    .tst.coverageHtmlEscape[site`fallbackReason],"</td></tr>"
 };

.tst.coverageBranchHtml:{[site]
    eligible:1b~site`eligible;
    fullyCovered:(site`edgesHit)=site`edgesFound;
    cls:$[not eligible;"unmeasured";fullyCovered;"covered";"uncovered"];
    edgeText:", " sv {[edge]
        (edge`label),"=",string[edge`hits]
    } each site`edges;
    "<tr class=\"",cls,"\"><td>",.tst.coverageHtmlEscape[site`siteId],
    "</td><td>",.tst.coverageHtmlEscape[site`function],"</td><td>",
    .tst.coverageHtmlEscape[site`kind],"</td><td>",string[site`conditionIndex],
    "</td><td>",string[site`line],":",string[site`column],"</td><td>",
    .tst.coverageHtmlEscape[$[site`anonymous;site`lambdaId;"named function"]],
    "</td><td>",string[site`lambdaDepth],"</td><td>",edgeText,
    "</td><td>",string[site`instrumented],"</td><td>",
    .tst.coverageHtmlEscape[site`fallbackReason],"</td></tr>"
 };

.tst.coverageContextHtml:{[context]
    html:"<details><summary>",.tst.coverageHtmlEscape[context`contextId],
        " — ",.tst.coverageHtmlEscape[context`kind]," — ",
        .tst.coverageHtmlEscape[context`description],"</summary>";
    html,:"<p>testId=",.tst.coverageHtmlEscape[context`testId],
        "; attempt=",string[context`attempt],"; file=",
        .tst.coverageHtmlEscape[context`file],"</p>";
    html,:"<table><thead><tr><th>Metric</th><th>Kind</th><th>File</th><th>Function</th><th>Site</th><th>Edge</th><th>Hits</th></tr></thead><tbody>";
    metrics:context`metrics;
    i:0;
    while[i<count metrics;
        metric:metrics i;
        html,:"<tr><td>",.tst.coverageHtmlEscape[metric`metricId],
            "</td><td>",.tst.coverageHtmlEscape[metric`kind],
            "</td><td>",.tst.coverageHtmlEscape[metric`file],
            "</td><td>",.tst.coverageHtmlEscape[metric`function],
            "</td><td>",.tst.coverageHtmlEscape[metric`siteId],
            "</td><td>",.tst.coverageHtmlEscape[metric`edgeLabel],
            "</td><td>",string[metric`hits],"</td></tr>";
        i+:1];
    html,"</tbody></table></details>"
 };

.tst.coverageSourceHtml:{[fileRow]
    lineRows:fileRow`lines;
    numbers:{x`line} each lineRows;
    html:"<details><summary>Annotated source</summary><table><thead><tr><th>Line</th><th>Hits</th><th>Source</th></tr></thead><tbody>";
    i:0;
    do[count fileRow`sourceLines;
        lineNo:i+1;
        measured:lineNo in numbers;
        hits:$[measured;lineRows[numbers?lineNo]`hits;0j];
        cls:$[not measured;"unmeasured";hits>0;"covered";"uncovered"];
        hitText:$[measured;string hits;"not measured"];
        html,:"<tr class=\"",cls,"\"><td>",string[lineNo],"</td><td>",
            hitText,"</td><td><pre>",
            .tst.coverageHtmlEscape[(fileRow`sourceLines) i],"</pre></td></tr>";
        i+:1];
    html,"</tbody></table></details>"
 };

.tst.writeCoverageHTML:{[model;outFile]
    outPath:.tst.resolvePath outFile;
    s:model`summary;
    html:"<!DOCTYPE html><html><head><meta charset=\"utf-8\"><title>resQ Coverage</title>";
    html,:"<style>body{font-family:sans-serif;margin:2rem}table{border-collapse:collapse;width:100%;margin-bottom:1rem}th,td{border:1px solid #ccc;padding:.35rem;text-align:left}.covered{background:#e7f7ea}.uncovered{background:#fde8e8}.unmeasured{background:#f3f3f3;color:#666}pre{margin:0;white-space:pre-wrap}</style></head><body>";
    html,:"<h1>resQ Coverage</h1><p><strong>Functions:</strong> ",
        string[s`functionsHit]," / ",string[s`functionsFound]," (",
        string[s`functionPercent],"%)</p><p><strong>Measured statements:</strong> ",
        string[s`linesHit]," / ",string[s`linesFound]," (",string[s`linePercent],
        "%)</p><p><strong>Statement sites:</strong> ",
        string[s`statementSitesHit]," / ",string[s`statementSitesFound]," (",
        string[s`statementSitePercent],"%)</p><p><strong>Statement instrumentation completeness:</strong> ",
        string[s`statementFunctionsInstrumented]," / ",
        string[s`statementFunctionsEligible]," (",
        string[s`statementInstrumentationPercent],"%)</p><p><strong>Branches:</strong> ",
        string[s`branchesHit]," / ",string[s`branchesFound]," (",
        string[s`branchPercent],"%)</p><p><strong>Branch instrumentation completeness:</strong> ",
        string[s`branchSitesInstrumented]," / ",
        string[s`branchSitesEligible]," (",
        string[s`branchInstrumentationPercent],"%)</p>";
    fileRows:model`files;
    i:0;
    do[count fileRows;
        fileRow:fileRows i;
        html,:"<section><h2>",.tst.coverageHtmlEscape[fileRow`path],"</h2>";
        html,:"<p>",string[fileRow`functionHit]," / ",
            string[fileRow`functionFound]," functions covered; ",
            string[fileRow`lineHit]," / ",string[fileRow`lineFound],
            " measured statements covered; ",string[fileRow`branchHit]," / ",
            string[fileRow`branchFound]," branch edges covered; loaded=",
            string[fileRow`loaded],"</p>";
        html,:"<table><thead><tr><th>Function</th><th>Line</th><th>Hits</th><th>Function instrumented</th><th>Lines</th><th>Statement instrumented</th><th>Statement sites</th><th>Sites instrumented</th><th>Branches</th><th>Branch sites instrumented</th><th>Fallback</th></tr></thead><tbody>";
        html,:raze .tst.coverageFunctionHtml each fileRow`functions;
        html,:"</tbody></table>";
        if[count fileRow`statementSites;
            html,:"<details open><summary>Statement sites</summary><table><thead><tr><th>Site ID</th><th>Function</th><th>Location</th><th>Owner</th><th>Lambda depth</th><th>Hits</th><th>Instrumented</th><th>Fallback</th></tr></thead><tbody>";
            html,:raze .tst.coverageStatementSiteHtml each fileRow`statementSites;
            html,:"</tbody></table></details>"];
        if[count fileRow`branches;
            html,:"<details open><summary>Branch sites</summary><table><thead><tr><th>Site ID</th><th>Function</th><th>Kind</th><th>Condition</th><th>Location</th><th>Owner</th><th>Lambda depth</th><th>Edge hits</th><th>Instrumented</th><th>Fallback</th></tr></thead><tbody>";
            html,:raze .tst.coverageBranchHtml each fileRow`branches;
            html,:"</tbody></table></details>"];
        html,:.tst.coverageSourceHtml[fileRow],"</section>";
        i+:1];
    contextMeasurement:model`contextMeasurement;
    if[1b~contextMeasurement`enabled;
        cs:contextMeasurement`summary;
        html,:"<section><h2>Coverage contexts</h2><p>Detail: ",
            .tst.coverageHtmlEscape[contextMeasurement`detail],
            "; contexts stored: ",string[cs`contextsStored],
            "; metric entries: ",string[cs`metricEntriesStored],
            "; unattributed hits: ",string[cs`unattributedHits],
            "; overflow activations: ",string[cs`overflowActivations],
            "; dropped metric hits: ",string[cs`droppedMetricHits],
            "; truncated: ",string[cs`truncated],".</p>";
        html,:raze .tst.coverageContextHtml each contextMeasurement`contexts;
        html,:"</section>"];
    html,:"<p>Machine-readable detail: coverage.json. Raw state: coverage_state.txt.</p></body></html>";
    (hsym (`$":" , outPath)) 0:enlist html;
    -1 "HTML report written to: ",outPath;
    outPath
 };

/ The console warning for functions of loaded files that carry no probe. A
/ function without an entry probe counts as not covered whatever the tests
/ call, and its 0 hits look the same as a function no test reached.
.tst.coverageUnmeasuredText:{[rows]
    if[0=count rows;:()];
    shown:20 sublist rows;
    header:"WARNING: coverage could not measure ",string[count rows],
        $[1=count rows;" function";" functions"]," of the source files this run loaded.";
    lines:{[row]
        what:$[`entry~row`missing;
            "has no entry probe and counts as not covered";
            `replaced~row`missing;
            "was replaced while it was measured; calls to the replacement are not counted";
            "has no statement probes; its lines are not counted"];
        "  ",(.tst.repoRelativePath string row`file),":",string[row`line]," ",string[row`name]," ",what,
            $[count row`reason;": ",row`reason;""]
      } each shown;
    more:$[(count rows)>count shown;
        enlist "  ... and ",string[(count rows)-count shown]," more; coverage.json gives each function's fallbackReason.";
        ()];
    (enlist header),lines,more
 };
