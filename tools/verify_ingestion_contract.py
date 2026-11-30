#!/usr/bin/env python3
"""Execute the normalized resQ ingestion contract against SQLite/PostgreSQL."""

from __future__ import annotations

import argparse
import contextlib
import json
import os
import re
import sqlite3
import subprocess
import sys
import tempfile
import uuid
from copy import deepcopy
from pathlib import Path
from typing import Any

from ingestion_contract import (
    FILTER_PARAMETERS, QUERIES, TABLES, execute_ddl, execute_queries,
    load_payload, query_sql,
)
from render_ingestion_assets import expected_assets
from resq_to_tables import table_contract
from review_corpus import coverage_artifact, scale_report


ROOT = Path(__file__).resolve().parents[1]
PARAMETERS = {"service": "orders", "environment": "test", "branch": "", "test": "", "benchmark": ""}


def benchmark_record(report: dict[str, Any]) -> dict[str, Any]:
    benchmark_id = "benchmark_" + "5" * 32
    test_id = report["tests"][0]["testId"]
    comparison = {
        "benchmarkId": benchmark_id, "testId": test_id,
        "file": "tests/generated/review_scale.q", "suite": "review scale corpus",
        "description": "generated benchmark", "classification": "stable",
        "reason": "fixture", "baselineFound": True, "comparable": True,
        "environmentMatch": True, "workloadMatch": True,
        "environmentAccepted": False, "metric": "timeNs", "unit": "nanoseconds",
        "baselineMedian": 100.0, "currentMedian": 101.0,
        "relativeChangePercent": 1.0, "u": 4.0, "z": 0.0,
        "pValue": 0.5, "adjustedPValue": 0.5, "alpha": 0.05,
        "practicalEffectPercent": 5.0, "baselineRuns": 3, "currentRuns": 3,
        "numericStatus": {
            name: "finite" for name in (
                "baselineMedian", "currentMedian", "relativeChangePercent", "u", "z",
                "pValue", "adjustedPValue", "alpha", "practicalEffectPercent",
            )
        },
    }
    return {
        "benchmarkId": benchmark_id, "testId": test_id,
        "file": "tests/generated/review_scale.q", "suite": "review scale corpus",
        "description": "generated benchmark", "metric": "time", "unit": "nanoseconds",
        "runs": 3, "avgTimeMs": 0.101, "minTimeMs": 0.100,
        "medTimeMs": 0.101, "maxTimeMs": 0.102, "devTimeMs": 0.001,
        "avgSpaceBytes": 32.0, "maxSpaceBytes": 32.0,
        "timeLimitMs": None, "spaceLimitBytes": None,
        "workload": {"runs": 3, "warmup": 1, "gcBefore": True, "gcEach": False, "space": True},
        "samples": {"timeNs": [100000, 101000, 102000], "retainedBytes": [32, 32, 32], "heapGrowthBytes": [0, 0, 0]},
        "measurement": {"clock": "q .z.p", "space": "q -22!"},
        "environment": deepcopy(report["benchmarkAnalysis"]["environment"]),
        "comparison": comparison,
        "numericStatus": {
            "avgTimeMs": "finite", "minTimeMs": "finite", "medTimeMs": "finite",
            "maxTimeMs": "finite", "devTimeMs": "finite", "avgSpaceBytes": "finite",
            "maxSpaceBytes": "finite", "timeLimitMs": "notConfigured",
            "spaceLimitBytes": "notConfigured",
        },
    }


def populated_report() -> dict[str, Any]:
    report = scale_report(3, include_events=False, include_manifest=False)
    report["run"]["labels"] = {
        "artifactDigest": "sha256:fixture", "deploymentId": "deploy-42",
        "environment": "test", "service": "orders",
    }
    measurement = benchmark_record(report)
    report["performance"] = [measurement]
    report["tests"][0]["kind"] = "perf"
    report["tests"][0]["benchmark"] = {
        "benchmarkId": measurement["benchmarkId"], "testId": measurement["testId"],
        "file": measurement["file"], "suite": measurement["suite"],
        "description": measurement["description"], "status": "pass",
        "runs": measurement["runs"], "metric": measurement["metric"],
        "unit": measurement["unit"], "measurement": measurement["measurement"],
        "limits": {"timeLimitMs": None, "spaceLimitBytes": None},
        "workload": measurement["workload"], "samples": measurement["samples"],
        "comparison": measurement["comparison"],
    }
    report["diagnostics"] = [{
        "type": "ingestion.fixture", "severity": "warning", "phase": "report",
        "message": "fixture diagnostic", "data": {"source": "contract"},
    }]
    # Flake/quarantine evidence so the debt panels have fixture rows to prove
    # the whole path, not just an executable statement.
    flaky_row = report["tests"][1]
    flaky_row["retried"] = True
    flaky_row["flaky"] = True
    flaky_row["attempts"] = 2
    flaky_row["status"] = "pass"
    history = flaky_row.get("attemptHistory") or []
    if history:
        first = deepcopy(history[0])
        first.update(attempt=1, status="fail", message="fixture flake", failures=["fixture flake"])
        final = deepcopy(history[0])
        final.update(attempt=2, status="pass")
        flaky_row["attemptHistory"] = [first, final]
    report["tests"][2]["quarantine"] = {
        "schemaVersion": 2, "state": "quarantined", "active": True,
        "nonBlocking": True, "observations": 12, "passes": 7, "failures": 3,
        "flakes": 2, "owner": "core-team", "reason": "known feed race",
        "evidence": "flake-history", "issue": "RESQ-101",
        "createdAt": "2026-08-01T00:00:00Z", "expiresAt": "2026-09-01T00:00:00Z",
    }
    # A HEALTHY tracked test carries the full state object with empty policy
    # fields — the shape every real flake-tracked run emits. Its empty expiry
    # must load as NULL, which only the PostgreSQL lane can prove.
    report["tests"][0]["quarantine"] = {
        "schemaVersion": 2, "state": "healthy", "active": False,
        "nonBlocking": False, "observations": 12, "passes": 12, "failures": 0,
        "flakes": 0, "owner": "", "reason": "", "evidence": "flake-history",
        "issue": "", "createdAt": "", "expiresAt": "",
    }
    return report


def mutation_artifact(report: dict[str, Any]) -> dict[str, Any]:
    return {
        "schemaVersion": 1,
        "kind": "resq-mutation-report",
        "framework": "resQ",
        "frameworkVersion": report["frameworkVersion"],
        "runId": "run_" + "9" * 32,
        "generatedAt": report["run"]["finishedAt"],
        "labels": dict(report["run"].get("labels", {})),
        "ci": dict(report["run"].get("ci", {})),
        "vcs": dict(report["run"].get("vcs", {})),
        "sources": {"src/pricing.q": "a" * 64},
        "summary": {
            "mutants": 2,
            "killed": 1,
            "timedOut": 0,
            "survived": 1,
            "notCovered": 0,
            "notAssessed": 0,
            "score": 50.0,
            "coveredScore": 50.0,
        },
        "testFiles": [{"file": "tests/test_pricing.q", "usable": True, "reason": ""}],
        "filesChanged": [],
        "mutants": [
            {
                "id": 0,
                "file": "src/pricing.q",
                "line": 4,
                "column": 12,
                "function": ".pricing.total",
                "mutator": "arithmetic",
                "description": "`+` replaced with `-`",
                "status": "killed",
                "killedBy": "tests/test_pricing.q",
                "original": "+",
                "mutated": "-",
            },
            {
                "id": 1,
                "file": "src/pricing.q",
                "line": 7,
                "column": 10,
                "function": ".pricing.total",
                "mutator": "comparison",
                "description": "`>=` replaced with `>`",
                "status": "survived",
                "killedBy": "",
                "original": ">=",
                "mutated": ">",
            },
        ],
    }


def replace_run(value: Any, old: str, new: str) -> Any:
    if isinstance(value, str):
        return value.replace(old, new)
    if isinstance(value, list):
        return [replace_run(item, old, new) for item in value]
    if isinstance(value, dict):
        return {key: replace_run(item, old, new) for key, item in value.items()}
    return value


def assert_loaded(connection: Any, dialect: str, payloads: list[dict[str, Any]]) -> None:
    expected = {
        table.source: sum(len(payload["tables"][table.source]) for payload in payloads)
        for table in TABLES
    }
    for table in TABLES:
        if dialect == "sqlite":
            count = connection.execute(f"SELECT COUNT(*) FROM {table.name}").fetchone()[0]
        else:
            with connection.cursor() as cursor:
                cursor.execute(f"SELECT COUNT(*) FROM {table.name}")
                count = cursor.fetchone()[0]
        if count != expected[table.source]:
            raise AssertionError(f"{dialect} {table.name}: expected {expected[table.source]}, got {count}")

    results = execute_queries(connection, dialect, PARAMETERS)
    if set(results) != {query.key for query in QUERIES}:
        raise AssertionError(f"{dialect}: query inventory drift")
    for key in (
        "headline_trend", "tests_list", "benchmarks_list", "daily_duration",
        "test_detail_history", "test_detail_runs", "test_detail_attempts",
        "pass_rate", "failure_breakdown", "run_duration",
        "test_volume", "test_history", "slowest_tests", "failing_tests",
        "benchmark_history", "benchmark_verdicts", "coverage_trend",
        "coverage_completeness", "coverage_files_latest", "quarantine_debt",
        "quarantined_tests", "diagnostics_trend", "deployment_host",
        "deploy_annotations", "coverage_context", "mutation_trend",
        "surviving_mutants",
    ):
        if not results[key]:
            raise AssertionError(f"{dialect}: dashboard query {key} returned no fixture rows")
    correlation = results["deployment_host"][0]
    rendered = " ".join(str(value) for value in correlation)
    if "deploy-42" not in rendered or "contract-runner" not in rendered:
        raise AssertionError(f"{dialect}: labels and hostname did not survive the same query")


def verify_sqlite(empty: dict[str, Any], populated: dict[str, Any]) -> None:
    connection = sqlite3.connect(":memory:")
    try:
        execute_ddl(connection, "sqlite")
        load_payload(connection, "sqlite", empty)
        load_payload(connection, "sqlite", populated)
        assert_loaded(connection, "sqlite", [empty, populated])

        before = connection.execute("SELECT COUNT(*) FROM resq_runs").fetchone()[0]
        broken = replace_run(
            deepcopy(populated), populated["source"]["runId"], "run_" + "e" * 32,
        )
        broken["source"]["runId"] = "run_" + "e" * 32
        broken["tables"]["attempts"][0]["executionId"] = "test_" + "f" * 32
        try:
            load_payload(connection, "sqlite", broken)
        except sqlite3.IntegrityError:
            pass
        else:
            raise AssertionError("SQLite accepted an orphan attempt")
        after = connection.execute("SELECT COUNT(*) FROM resq_runs").fetchone()[0]
        if after != before:
            raise AssertionError("SQLite failed to roll back the rejected run transaction")

        dashboard = json.loads(
            (ROOT / "docs/examples/grafana-resq-overview.json").read_text(encoding="utf-8")
        )
        for raw in dashboard_raw_sql(dashboard):
            connection.execute(executable_sql(raw), PARAMETERS).fetchall()
    finally:
        connection.close()


def dashboard_raw_sql(dashboard: dict[str, Any]) -> list[str]:
    statements = [
        panel["targets"][0]["rawSql"]
        for panel in dashboard["panels"] if panel["type"] != "row"
    ]
    statements += [
        annotation["target"]["rawSql"]
        for annotation in dashboard["annotations"]["list"]
    ]
    statements += [
        variable["query"]["rawSql"] for variable in dashboard["templating"]["list"]
        if variable.get("type") == "query"
    ]
    return statements


def executable_sql(raw: str) -> str:
    executable = raw
    for name in FILTER_PARAMETERS:
        executable = executable.replace("${" + name + ":sqlstring}", ":" + name)
    return re.sub(r"AND \$__timeFilter\([a-z0-9_.]+\)", "", executable)


def verify_postgres(dsn: str, empty: dict[str, Any], populated: dict[str, Any]) -> None:
    try:
        import psycopg  # type: ignore[import-not-found]
        from psycopg import sql  # type: ignore[import-not-found]
    except ImportError as exc:
        raise RuntimeError("PostgreSQL contract requires psycopg 3") from exc
    schema = "resq_contract_" + uuid.uuid4().hex
    connection = psycopg.connect(dsn, autocommit=True)
    try:
        try:
            with connection.cursor() as cursor:
                cursor.execute(sql.SQL("CREATE SCHEMA {}").format(sql.Identifier(schema)))
                cursor.execute(sql.SQL("SET search_path TO {}").format(sql.Identifier(schema)))
            execute_ddl(connection, "postgres")
            load_payload(connection, "postgres", empty)
            load_payload(connection, "postgres", populated)
            assert_loaded(connection, "postgres", [empty, populated])
            with connection.cursor() as cursor:
                cursor.execute("SELECT COUNT(*) FROM resq_runs")
                before = cursor.fetchone()[0]
            broken = replace_run(
                deepcopy(populated), populated["source"]["runId"], "run_" + "d" * 32,
            )
            broken["source"]["runId"] = "run_" + "d" * 32
            broken["tables"]["attempts"][0]["executionId"] = "test_" + "f" * 32
            try:
                load_payload(connection, "postgres", broken)
            except psycopg.IntegrityError:
                pass
            else:
                raise AssertionError("PostgreSQL accepted an orphan attempt")
            with connection.cursor() as cursor:
                cursor.execute("SELECT COUNT(*) FROM resq_runs")
                after = cursor.fetchone()[0]
            if after != before:
                raise AssertionError("PostgreSQL failed to roll back the rejected run transaction")
        except psycopg.Error as exc:
            raise RuntimeError(f"PostgreSQL ingestion contract failed: {exc}") from exc
    finally:
        with connection.cursor() as cursor:
            cursor.execute(sql.SQL("DROP SCHEMA IF EXISTS {} CASCADE").format(sql.Identifier(schema)))
        connection.close()


def verify_cli(report: dict[str, Any], coverage: dict[str, Any], mutation: dict[str, Any]) -> None:
    with tempfile.TemporaryDirectory(prefix="resq-ingestion-cli-") as raw:
        root = Path(raw)
        report_path, coverage_path = root / "report.json", root / "coverage.json"
        mutation_path = root / "mutation.json"
        database, tables_path = root / "warehouse.sqlite", root / "tables.json"
        report_path.write_text(json.dumps(report, allow_nan=False), encoding="utf-8")
        coverage_path.write_text(json.dumps(coverage, allow_nan=False), encoding="utf-8")
        mutation_path.write_text(json.dumps(mutation, allow_nan=False), encoding="utf-8")
        completed = subprocess.run(
            [
                sys.executable, str(ROOT / "tools/resq_ingest.py"), str(report_path),
                "--coverage", str(coverage_path), "--mutation", str(mutation_path),
                "--sqlite", str(database), "--tables-out", str(tables_path),
            ],
            check=False, capture_output=True, text=True, timeout=30,
        )
        if completed.returncode:
            raise AssertionError(f"reference ingestion command failed: {completed.stderr}")
        normalized = json.loads(tables_path.read_text(encoding="utf-8"))
        if normalized["source"]["runId"] != report["run"]["id"]:
            raise AssertionError("reference ingestion command changed run identity")
        if not normalized["source"]["mutationIncluded"]:
            raise AssertionError("reference ingestion command did not mark mutationIncluded")
        with contextlib.closing(sqlite3.connect(database)) as connection:
            if connection.execute("SELECT COUNT(*) FROM resq_runs").fetchone()[0] != 1:
                raise AssertionError("reference ingestion command did not commit one run")
            if connection.execute("SELECT COUNT(*) FROM resq_mutants").fetchone()[0] != len(mutation["mutants"]):
                raise AssertionError("reference ingestion command did not commit mutants")


def verify_assets() -> None:
    for path, expected in expected_assets().items():
        if path.read_text(encoding="utf-8") != expected:
            raise AssertionError(f"generated ingestion asset is stale: {path.relative_to(ROOT)}")
    dashboard = json.loads(
        (ROOT / "docs/examples/grafana-resq-overview.json").read_text(encoding="utf-8")
    )
    rendered = json.dumps(dashboard)
    if '"expr"' in rendered or "resq_tests_total" in rendered:
        raise AssertionError("Grafana example still references an unshipped Prometheus metric")
    # Frontend-only contract: these three shapes cannot fail any SQL lane but
    # each silently blanks the dashboard in a browser (found against a live
    # Grafana 13): a target without editorMode "code" is treated as an empty
    # builder query; a string-typed variable query yields a fieldless frame;
    # a falsy or unquoted allValue breaks every chained interpolation.
    for panel in dashboard["panels"]:
        if panel["type"] == "row":
            continue
        if panel["targets"][0].get("editorMode") != "code":
            raise AssertionError(f"panel {panel['title']!r}: target must set editorMode code")
    for annotation in dashboard["annotations"]["list"]:
        if annotation["target"].get("editorMode") != "code":
            raise AssertionError(f"annotation {annotation['name']!r}: target must set editorMode code")
    for variable in dashboard["templating"]["list"]:
        if variable.get("type") != "query":
            continue
        if not isinstance(variable.get("query"), dict):
            raise AssertionError(f"variable {variable['name']!r}: query must be a SQL target object")
        if variable.get("includeAll") and variable.get("allValue") != "''":
            raise AssertionError(
                f"variable {variable['name']!r}: allValue must be the verbatim SQL literal \'\'"
            )
    contract_sql = {query_sql(query, "grafana") for query in QUERIES}
    used_sql = set(dashboard_raw_sql(dashboard))
    foreign = used_sql - contract_sql
    if foreign:
        raise AssertionError(
            "dashboard carries SQL outside the executable contract: "
            + " | ".join(sorted(statement[:80] for statement in foreign))
        )
    unused = {
        query.key for query in QUERIES
        if query_sql(query, "grafana") not in used_sql
    }
    if unused:
        raise AssertionError(f"contract queries missing from the dashboard: {sorted(unused)}")


def verify(postgres_dsn: str | None = None) -> None:
    empty_report = scale_report(1)
    empty = table_contract(empty_report)
    report = populated_report()
    coverage = coverage_artifact(report)
    mutation = mutation_artifact(report)
    populated = table_contract(report, coverage, mutation)
    verify_assets()
    verify_sqlite(empty, populated)
    verify_cli(report, coverage, mutation)
    if postgres_dsn:
        verify_postgres(postgres_dsn, empty, populated)


def main() -> int:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--postgres-dsn", default=os.environ.get("RESQ_POSTGRES_DSN"))
    args = parser.parse_args()
    try:
        verify(args.postgres_dsn)
    except (
        OSError, RuntimeError, ValueError, KeyError, AssertionError,
        json.JSONDecodeError, sqlite3.DatabaseError, subprocess.SubprocessError,
    ) as exc:
        print(f"ingestion contract failed: {exc}", file=sys.stderr)
        return 1
    lanes = "SQLite + PostgreSQL" if args.postgres_dsn else "SQLite"
    print(f"ingestion contract passed: {lanes} DDL/load/query/dashboard transaction path")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
