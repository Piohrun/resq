#!/usr/bin/env python3
"""Normalize a resQ report and optional coverage/mutation artifacts into joinable tables."""

from __future__ import annotations

import argparse
import copy
import hashlib
import json
import re
import sys
from pathlib import Path
from typing import Any

from validate_report import validate
from coverage_contract import validate_coverage_artifact


SCHEMA_VERSION = 2
RUN_ID_PATTERN = re.compile(r"^run_[0-9a-f]{32}$")


def execution_id(row: dict[str, Any]) -> str:
    return str(row.get("caseId") or row["testId"])


def validate_mutation_report(mutation: Any) -> dict[str, Any]:
    if not isinstance(mutation, dict):
        raise ValueError("mutation report: expected JSON object")
    if mutation.get("schemaVersion") != 1 or mutation.get("kind") != "resq-mutation-report":
        raise ValueError("mutation report: expected schemaVersion 1 resq-mutation-report")
    summary = mutation.get("summary")
    if not isinstance(summary, dict):
        raise ValueError("mutation report: missing summary object")
    for key in ("mutants", "killed", "timedOut", "survived", "notCovered", "notAssessed"):
        value = summary.get(key)
        if isinstance(value, bool) or not isinstance(value, int) or value < 0:
            raise ValueError(f"mutation report: summary.{key} must be a non-negative integer")
    mutants = mutation.get("mutants")
    if not isinstance(mutants, list):
        raise ValueError("mutation report: mutants must be an array")
    if "runId" in mutation and mutation["runId"]:
        if not isinstance(mutation["runId"], str) or not RUN_ID_PATTERN.fullmatch(mutation["runId"]):
            raise ValueError("mutation report: invalid runId")
    return mutation


def mutation_run_id(mutation: dict[str, Any]) -> str:
    declared = mutation.get("runId")
    if isinstance(declared, str) and RUN_ID_PATTERN.fullmatch(declared):
        return declared
    seed = f"{mutation.get('generatedAt', '')}\n{mutation.get('vcs', {}).get('sha', '')}\n{len(mutation.get('mutants', []))}"
    return "run_" + hashlib.md5(seed.encode("utf-8")).hexdigest()


def table_contract(
    report: dict[str, Any] | None,
    coverage: dict[str, Any] | None = None,
    mutation: dict[str, Any] | None = None,
    *,
    contract_version: int = SCHEMA_VERSION,
) -> dict[str, Any]:
    if contract_version not in {1, SCHEMA_VERSION}:
        raise ValueError(f"unsupported table contract version: {contract_version}")
    if report is None and mutation is None:
        raise ValueError("at least one of report or mutation must be provided")
    if coverage is not None and report is None:
        raise ValueError("coverage ingestion requires a report-v2 JSON document")
    if report is not None:
        validate(report)
    if coverage is not None:
        validate_coverage_artifact(coverage, report)
    if mutation is not None:
        validate_mutation_report(mutation)

    if report is not None:
        run = report["run"]
        run_id = str(run["id"])
        summary = report["summary"]
        labels = run.get("labels", {})
        report_schema_version = report["schemaVersion"]
        framework_version = report["frameworkVersion"]
        runs = [
            {
                "runId": run_id,
                "startedAt": run["startedAt"],
                "finishedAt": run["finishedAt"],
                "durationSeconds": run["durationSeconds"],
                "frameworkVersion": framework_version,
                "hostname": run["hostname"],
                "qVersion": run["qVersion"],
                "os": run["os"],
                "testCount": summary["testCount"],
                "passCount": summary["passCount"],
                "failCount": summary["failCount"],
                "errorCount": summary["errorCount"],
                "skipCount": summary["skipCount"],
                "assertionCount": summary["assertionCount"],
                "labels": labels,
                "environment": labels.get("environment", ""),
                "service": labels.get("service", ""),
                "deploymentId": labels.get("deploymentId", ""),
                "artifactDigest": labels.get("artifactDigest", ""),
                "vcsSha": run.get("vcs", {}).get("sha", ""),
                "vcsBranch": run.get("vcs", {}).get("branch", ""),
                "ciProvider": run.get("ci", {}).get("provider", "none"),
                "ciPipelineId": run.get("ci", {}).get("pipelineId", ""),
            }
        ]
    else:
        assert mutation is not None
        run_id = mutation_run_id(mutation)
        generated_at = str(mutation.get("generatedAt", ""))
        labels = mutation.get("labels") if isinstance(mutation.get("labels"), dict) else {}
        vcs = mutation.get("vcs") if isinstance(mutation.get("vcs"), dict) else {}
        ci = mutation.get("ci") if isinstance(mutation.get("ci"), dict) else {}
        report_schema_version = 2
        framework_version = str(mutation.get("frameworkVersion", "unknown"))
        runs = [
            {
                "runId": run_id,
                "startedAt": generated_at,
                "finishedAt": generated_at,
                "durationSeconds": 0.0,
                "frameworkVersion": framework_version,
                "hostname": "",
                "qVersion": "",
                "os": "",
                "testCount": 0,
                "passCount": 0,
                "failCount": 0,
                "errorCount": 0,
                "skipCount": 0,
                "assertionCount": 0,
                "labels": labels,
                "environment": labels.get("environment", ""),
                "service": labels.get("service", ""),
                "deploymentId": labels.get("deploymentId", ""),
                "artifactDigest": labels.get("artifactDigest", ""),
                "vcsSha": vcs.get("sha", ""),
                "vcsBranch": vcs.get("branch", ""),
                "ciProvider": ci.get("provider", "none"),
                "ciPipelineId": ci.get("pipelineId", ""),
            }
        ]

    tests: list[dict[str, Any]] = []
    attempts: list[dict[str, Any]] = []
    for row in (report["tests"] if report is not None else []):
        identity = execution_id(row)
        quarantine = row.get("quarantine") or {}
        tests.append(
            {
                "runId": run_id,
                "executionId": identity,
                "testId": row["testId"],
                "caseId": row.get("caseId", ""),
                "suite": row["suite"],
                "description": row["description"],
                "kind": row.get("kind", "test"),
                "status": row["status"],
                "durationSeconds": row["durationSeconds"],
                "assertsRun": row["assertsRun"],
                "attempts": row.get("attempts", 1),
                "retried": row.get("retried", False),
                "flaky": row.get("flaky", False),
                "file": row.get("file", ""),
                "line": row.get("line"),
                "message": row.get("message", ""),
                # Additive v2 fields: absent (None) when the run carries no
                # quarantine evidence, so older loaders see NULLs, not lies.
                "quarantineState": quarantine.get("state"),
                "quarantineActive": quarantine.get("active"),
                "quarantineOwner": quarantine.get("owner"),
                "quarantineReason": quarantine.get("reason"),
                "quarantineIssue": quarantine.get("issue"),
                # Healthy tests carry the full state object with an EMPTY
                # expiry; TIMESTAMPTZ columns need NULL, not "".
                "quarantineExpiresAt": quarantine.get("expiresAt") or None,
            }
        )
        for attempt in row.get("attemptHistory", []):
            number = int(attempt["attempt"])
            attempts.append(
                {
                    "runId": run_id,
                    "executionId": identity,
                    "attemptKey": f"{run_id}/{identity}/{number}",
                    "attempt": number,
                    "status": attempt["status"],
                    "durationSeconds": attempt["durationSeconds"],
                    "startedAt": attempt.get("startedAt"),
                    "finishedAt": attempt.get("finishedAt"),
                    "assertsRun": attempt.get("assertsRun", 0),
                    "message": attempt.get("message", ""),
                }
            )

    benchmarks: list[dict[str, Any]] = []
    raw_performance = (report or {}).get("performance", [])
    if isinstance(raw_performance, dict):
        raw_performance = [raw_performance]
    for row in raw_performance:
        if not isinstance(row, dict) or not row.get("benchmarkId"):
            continue
        benchmarks.append(
            {
                "runId": run_id,
                "benchmarkId": row["benchmarkId"],
                "testId": row.get("testId", ""),
                "suite": row.get("suite", ""),
                "description": row.get("description", ""),
                "metric": row.get("metric", ""),
                "unit": row.get("unit", ""),
                "runs": row.get("runs", 0),
                "avgTimeMs": row.get("avgTimeMs"),
                "medTimeMs": row.get("medTimeMs"),
                "maxTimeMs": row.get("maxTimeMs"),
                "avgSpaceBytes": row.get("avgSpaceBytes"),
                "comparisonClass": row.get("comparison", {}).get("classification", ""),
            }
        )

    diagnostics = [
        {
            "runId": run_id,
            "diagnosticKey": f"{run_id}/diagnostic/{index}",
            "type": row.get("type", ""),
            "severity": row.get("severity", ""),
            "phase": row.get("phase", ""),
            "message": row.get("message", ""),
            "data": row.get("data", {}),
        }
        for index, row in enumerate((report or {}).get("diagnostics", []))
    ]

    detail = coverage or {}
    coverage_runs: list[dict[str, Any]] = []
    coverage_files: list[dict[str, Any]] = []
    coverage_functions: list[dict[str, Any]] = []
    coverage_sites: list[dict[str, Any]] = []
    coverage_edges: list[dict[str, Any]] = []
    coverage_contexts: list[dict[str, Any]] = []
    coverage_context_metrics: list[dict[str, Any]] = []
    if detail:
        summary_row = detail.get("summary", {})
        declared_run = summary_row.get("runId")
        if declared_run is not None and declared_run != run_id:
            raise ValueError(
                f"coverage summary runId {declared_run!r} contradicts report run {run_id!r}"
            )
        coverage_runs.append({**summary_row, "runId": run_id})
    for file_row in detail.get("files", []):
        path = str(file_row["path"])
        file_key = f"{run_id}/{path}"
        coverage_files.append(
            {
                "runId": run_id,
                "coverageFileKey": file_key,
                "path": path,
                "loaded": file_row.get("loaded", False),
                "functionFound": file_row.get("functionFound", 0),
                "functionHit": file_row.get("functionHit", 0),
                "lineFound": file_row.get("lineFound", 0),
                "lineHit": file_row.get("lineHit", 0),
            }
        )
        functions_by_name: dict[str, str] = {}
        for function in file_row.get("functions", []):
            name = str(function["name"])
            line = int(function.get("line", 0))
            function_key = f"{file_key}/{name}/{line}"
            functions_by_name.setdefault(name, function_key)
            coverage_functions.append(
                {
                    "runId": run_id,
                    "coverageFileKey": file_key,
                    "coverageFunctionKey": function_key,
                    "path": path,
                    "name": name,
                    "line": line,
                    "hits": function.get("hits", 0),
                    "covered": function.get("covered", False),
                }
            )
        for kind, source in (
            ("statement", file_row.get("statementSites", [])),
            ("branch", file_row.get("branches", [])),
        ):
            for site in source:
                site_id = str(site["siteId"])
                site_key = f"{file_key}/{site_id}"
                function_name = str(site.get("function", ""))
                site_row = {
                        "runId": run_id,
                        "coverageFileKey": file_key,
                        "coverageFunctionKey": functions_by_name.get(function_name, ""),
                        "coverageSiteKey": site_key,
                        "siteId": site_id,
                        "kind": kind,
                        "path": path,
                        "function": function_name,
                        "line": site.get("line"),
                        "column": site.get("column"),
                        "eligible": site.get("eligible", False),
                        "instrumented": site.get("instrumented", False),
                    }
                if kind == "statement":
                    site_row["hits"] = site.get("hits", 0)
                else:
                    site_row["edgesHit"] = site.get("edgesHit", 0)
                coverage_sites.append(site_row)
                for edge in site.get("edges", []):
                    edge_id = str(edge.get("edgeId", edge.get("index", "")))
                    coverage_edges.append(
                        {
                            "runId": run_id,
                            "coverageSiteKey": site_key,
                            "coverageEdgeKey": f"{site_key}/{edge_id}",
                            "edgeId": edge_id,
                            "label": edge.get("label", edge.get("edgeLabel", "")),
                            "hits": edge.get("hits", 0),
                            "covered": edge.get("covered", False),
                        }
                    )

    measurement = detail.get("contextMeasurement", {})
    for context in measurement.get("contexts", []):
        context_id = str(context["contextId"])
        context_key = f"{run_id}/{context_id}"
        coverage_contexts.append(
            {
                "runId": run_id,
                "coverageContextKey": context_key,
                "contextId": context_id,
                "kind": context.get("kind", ""),
                "testId": context.get("testId", ""),
                "attempt": context.get("attempt", 0),
                "suite": context.get("suite", ""),
                "description": context.get("description", ""),
                "file": context.get("file", ""),
            }
        )
        for metric in context.get("metrics", []):
            path = str(metric.get("file", ""))
            site_id = str(metric.get("siteId", ""))
            coverage_context_metrics.append(
                {
                    "runId": run_id,
                    "coverageContextKey": context_key,
                    "metricId": metric.get("metricId", ""),
                    "kind": metric.get("kind", ""),
                    "coverageFileKey": f"{run_id}/{path}" if path else "",
                    "coverageSiteKey": f"{run_id}/{path}/{site_id}" if path and site_id else "",
                    "function": metric.get("function", ""),
                    "edgeIndex": metric.get("edgeIndex"),
                    "edgeLabel": metric.get("edgeLabel", ""),
                    "hits": metric.get("hits", 0),
                }
            )

    mutation_runs: list[dict[str, Any]] = []
    mutants: list[dict[str, Any]] = []
    if mutation is not None:
        m_summary = mutation["summary"]
        m_run_id = mutation_run_id(mutation)
        mutation_runs.append(
            {
                "runId": run_id,
                "mutationRunId": m_run_id,
                "generatedAt": str(mutation.get("generatedAt", "")),
                "mutants": int(m_summary["mutants"]),
                "killed": int(m_summary["killed"]),
                "timedOut": int(m_summary["timedOut"]),
                "survived": int(m_summary["survived"]),
                "notCovered": int(m_summary["notCovered"]),
                "notAssessed": int(m_summary["notAssessed"]),
                "score": m_summary.get("score"),
                "coveredScore": m_summary.get("coveredScore"),
                "filesChangedCount": len(mutation.get("filesChanged") or []),
            }
        )
        for index, entry in enumerate(mutation.get("mutants", [])):
            mutant_id = int(entry.get("id", index))
            mutants.append(
                {
                    "runId": run_id,
                    "mutantKey": f"{run_id}/{mutant_id}",
                    "mutantId": mutant_id,
                    "file": str(entry.get("file", "")),
                    "line": int(entry.get("line", 0)),
                    "column": int(entry.get("column", 0)),
                    "function": str(entry.get("function", "")),
                    "mutator": str(entry.get("mutator", "")),
                    "description": str(entry.get("description", "")),
                    "status": str(entry.get("status", "")),
                    "killedBy": str(entry.get("killedBy", "")),
                    "original": str(entry.get("original", "")),
                    "mutated": str(entry.get("mutated", "")),
                }
            )

    payload = {
        "schemaVersion": SCHEMA_VERSION,
        "kind": "resq-ingestion-tables",
        "source": {
            "reportSchemaVersion": report_schema_version,
            "frameworkVersion": framework_version,
            "runId": run_id,
            "coverageIncluded": coverage is not None,
            "mutationIncluded": mutation is not None,
        },
        "tables": {
            "runs": runs,
            "tests": tests,
            "attempts": attempts,
            "benchmarks": benchmarks,
            "diagnostics": diagnostics,
            "coverageRuns": coverage_runs,
            "coverageFiles": coverage_files,
            "coverageFunctions": coverage_functions,
            "coverageSites": coverage_sites,
            "coverageEdges": coverage_edges,
            "coverageContexts": coverage_contexts,
            "coverageContextMetrics": coverage_context_metrics,
            "mutationRuns": mutation_runs,
            "mutants": mutants,
        },
    }
    return table_contract_v1(payload) if contract_version == 1 else payload


def table_contract_v1(payload: dict[str, Any]) -> dict[str, Any]:
    """Named compatibility projection for the legacy branch-site `hits` field."""
    legacy = copy.deepcopy(payload)
    legacy["schemaVersion"] = 1
    for site in legacy["tables"]["coverageSites"]:
        if site.get("kind") == "branch":
            site["hits"] = site.pop("edgesHit")
    return legacy


def read_json(path: Path) -> dict[str, Any]:
    value = json.loads(path.read_text(encoding="utf-8"))
    if not isinstance(value, dict):
        raise ValueError(f"{path}: expected JSON object")
    return value


def main() -> int:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument(
        "report", nargs="?", type=Path,
        help="resQ report-v2 JSON (optional when --mutation is given)",
    )
    parser.add_argument("--coverage", type=Path, help="optional detailed coverage.json")
    parser.add_argument("--mutation", type=Path, help="optional mutation-report.json")
    parser.add_argument("--out", type=Path, help="destination (stdout when omitted)")
    parser.add_argument(
        "--contract-version", type=int, choices=(1, 2), default=SCHEMA_VERSION,
        help="normalized table schema (default: 2; 1 is the named legacy projection)",
    )
    args = parser.parse_args()
    try:
        report = read_json(args.report) if args.report else None
        coverage = read_json(args.coverage) if args.coverage else None
        mutation = read_json(args.mutation) if args.mutation else None
        payload = table_contract(
            report, coverage, mutation, contract_version=args.contract_version
        )
    except (OSError, json.JSONDecodeError, ValueError, KeyError) as error:
        print(f"ingestion conversion failed: {error}", file=sys.stderr)
        return 1
    rendered = json.dumps(payload, ensure_ascii=False, indent=2, allow_nan=False) + "\n"
    if args.out:
        args.out.write_text(rendered, encoding="utf-8")
    else:
        sys.stdout.write(rendered)
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
