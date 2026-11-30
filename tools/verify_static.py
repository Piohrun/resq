#!/usr/bin/env python3
"""Run resQ checks that require neither q nor a KX licence."""

from __future__ import annotations

import argparse
import copy
import json
import os
import re
import subprocess
import sys
from pathlib import Path
from urllib.parse import unquote, urlsplit
from xml.etree import ElementTree


ROOT = Path(__file__).resolve().parents[1]
sys.path.insert(0, str(ROOT / "tools"))
from validate_report import validate  # noqa: E402
from report_profiles import project  # noqa: E402
from render_quickstart_coverage import check_document as check_quickstart_coverage  # noqa: E402
from render_ingestion_assets import expected_assets as expected_ingestion_assets  # noqa: E402
from verify_formatter_boundaries import check as check_formatter_boundaries  # noqa: E402
from verify_trap_handlers import check as check_trap_handlers  # noqa: E402


REQUIRED = {
    "LICENSE", "README.md", "CHANGELOG.md", "SECURITY.md", "resq.q", "bin/resq",
    "bin/qspec", "lib/init.q", "docs/README.md", "docs/API_REFERENCE.md",
    "docs/schema/resq-report-v2.schema.json", "docs/SUPPORT.md",
    "docs/schema/resq-coverage-v2.schema.json",
    "docs/VERSIONING.md", "docs/IDENTITY.md", "tools/validate_report.py",
    "docs/VERIFICATION.md",
    "docs/EVENTS_AND_PLUGINS.md",
    "tools/verify_hostile_env.py", "tools/verify_external_pilots.py",
    "tools/verify_qspec_differential.py", "pilots/qspec-differential.json",
    "tools/verify_release_gate.py", "tools/verify_benchmark_regression.py",
    "tools/update_benchmark_baseline.py",
    "tools/report_profiles.py", "tools/verify_report_scale.py",
    "tests/contracts/report-scale-budgets.json",
    "docs/schema/resq-benchmark-baseline-v1.schema.json",
    "docs/schema/resq-ingestion-tables-v1.schema.json",
    "docs/schema/resq-ingestion-tables-v2.schema.json", "docs/INGESTION.md",
    "docs/schema/resq-release-audit-v1.schema.json",
    "docs/examples/resq_ingestion.sql", "docs/examples/resq_ingestion_sqlite.sql",
    "docs/examples/grafana-resq-overview.json",
    "tools/ingestion_contract.py", "tools/render_ingestion_assets.py",
    "tools/resq_ingest.py", "tools/resq_to_tables.py", "tools/verify_ingestion_contract.py",
    "tools/verify_labels_context.py",
    "tools/process_control.py",
    "tools/coverage_contract.py", "tools/validate_coverage.py",
    "tools/reconcile_coverage.py", "tools/verify_coverage_contract.py",
    "tools/verify_coverage_performance.py",
    "tools/coverage_performance_probe.q",
    "tests/contracts/coverage-performance-baseline.json",
    "tools/self_coverage_trend.py",
    "tools/verify_python_contracts.py",
    "tools/verify_formatter_boundaries.py", "tools/migrate_identity_state.py",
    "tools/verify_trap_handlers.py",
    "docs/RELEASE_CHECKLIST.md",
    "docs/RELEASE_NOTES_2_4_0.md",
    "docs/RELEASE_NOTES_2_4_1.md",
    "docs/RELEASE_NOTES_2_5_0.md",
    "docs/RELEASE_NOTES_2_5_1.md",
    "docs/RELEASE_NOTES_2_6_0.md",
    "docs/RELEASE_NOTES_2_6_1.md",
    "docs/PRODUCTION_AUDIT_2_4_0.md",
    "docs/RELEASE_NOTES_2_3_0.md",
    "docs/PRODUCTION_AUDIT_2_3_0.md",
    "docs/RELEASE_NOTES_2_2_2.md",
    "docs/PRODUCTION_AUDIT_2_2_2.md",
    "docs/RELEASE_NOTES_2_2_1.md",
    "docs/PRODUCTION_AUDIT_2_2_1.md",
    "docs/RELEASE_NOTES_2_2_0.md",
    "docs/PRODUCTION_AUDIT_2_2_0.md",
    "docs/RELEASE_NOTES_2_1_0.md",
    "docs/PRODUCTION_AUDIT_2_1_0.md",
    "docs/RELEASE_NOTES_2_0.md",
    "docs/RELEASE_NOTES_2_0_1.md",
    "docs/PRODUCTION_AUDIT_2_0_1.md",
    "docs/PRODUCTION_AUDIT_2_0.md",
    "docs/RELEASE_NOTES_1_8_1.md",
    "docs/PRODUCTION_AUDIT_1_8_1.md",
    "docs/PRODUCTION_AUDIT_1_8.md",
    "tests/contracts/report-v2.json", "tests/contracts/junit.xml",
    "tests/contracts/xunit.xml",
    "tests/contracts/lifecycle-v2-golden.json",
    "tests/contracts/quickstart-coverage.json",
    "tests/contracts/ci-lanes.json", "tests/contracts/soak-budgets.json",
    "tools/render_quickstart_coverage.py", "tools/quickstart_contract.py",
    "tools/verify_qspec_compatibility.py", "tools/verify_soak.py",
    "tools/verify_installation.py",
    "docs/OPERATIONS_RUNBOOK.md",
}
GENERATED = {
    "test-results.xml", "test-results.json", "coverage.lcov",
    "coverage_report.html", "coverage_state.txt",
}
LINK = re.compile(r"!?(?:\[[^]]*\])\(([^)]+)\)")
DOCUMENTATION_SCOPE_FILES = (
    "README.md", "docs/ASYNC.md", "docs/API_REFERENCE.md",
    "docs/TROUBLESHOOTING.md", "docs/PARALLEL.md",
    "docs/ROADMAP_POST_1_0.md", "docs/VERIFICATION.md",
    "docs/GETTING_STARTED.md", "docs/README.md",
)
CLAIM_FAMILIES = (
    "Core test semantics", "qspec boundary", "Process isolation",
    "Execution and sharding", "Identity v3", "Configuration", "Snapshots",
    "Flake and quarantine state", "Property generation", "Benchmark statistics",
    "Coverage semantics", "Coverage performance", "Report contracts",
    "Adapters and tables", "SQL and Grafana", "Watch and process lifecycle",
    "Installation and distribution", "Scale", "Supply chain and release",
    "External adoption",
)


def tracked_files() -> set[str]:
    completed = subprocess.run(
        ["git", "ls-files", "-z"], cwd=ROOT, check=True,
        capture_output=True,
    )
    return {item.decode() for item in completed.stdout.split(b"\0") if item}


def package_version() -> str:
    init = (ROOT / "lib/init.q").read_text(encoding="utf-8")
    match = re.search(r'^\.resq\.VERSION:\s*"([^"]+)";', init, re.MULTILINE)
    if not match:
        raise ValueError("lib/init.q does not declare .resq.VERSION")
    return match.group(1)


def check_package(expected_tag: str = "") -> None:
    tracked = tracked_files()
    missing = sorted(relative for relative in REQUIRED if not (ROOT / relative).is_file())
    if missing:
        raise ValueError("required package files are missing: " + ", ".join(missing))
    leaked = sorted(GENERATED & tracked)
    if leaked:
        raise ValueError("generated artifacts are tracked: " + ", ".join(leaked))
    for relative in (
        "bin/resq", "bin/qspec", "tools/validate_report.py",
        "tools/verify_static.py", "tools/verify_hostile_env.py",
        "tools/verify_external_pilots.py", "tools/verify_qspec_differential.py",
        "tools/verify_release_gate.py",
        "tools/verify_benchmark_regression.py", "tools/update_benchmark_baseline.py",
        "tools/verify_report_scale.py",
        "tools/resq_to_tables.py", "tools/verify_ingestion_contract.py",
        "tools/verify_labels_context.py",
        "tools/validate_coverage.py", "tools/reconcile_coverage.py",
        "tools/verify_coverage_contract.py",
        "tools/verify_coverage_performance.py",
        "tools/verify_python_contracts.py",
        "tools/verify_formatter_boundaries.py", "tools/migrate_identity_state.py",
        "tools/render_quickstart_coverage.py", "tools/quickstart_contract.py",
        "tools/verify_qspec_compatibility.py", "tools/verify_soak.py",
        "tools/verify_installation.py",
    ):
        if not os.access(ROOT / relative, os.X_OK):
            raise ValueError(f"package entry point is not executable: {relative}")
    version = package_version()
    version_contracts = {
        "README.md": f"--branch v{version}",
        "docs/GETTING_STARTED.md": f"--branch v{version}",
        "CHANGELOG.md": f"## [{version}]",
        "docs/API_REFERENCE.md": f"Generated for resQ v{version}",
        "docs/TROUBLESHOOTING.md": f"Generated for resQ v{version}",
    }
    for relative, marker in version_contracts.items():
        if marker not in (ROOT / relative).read_text(encoding="utf-8"):
            raise ValueError(f"release version {version} missing from {relative}")
    if expected_tag and expected_tag != f"v{version}":
        raise ValueError(
            f"release tag {expected_tag!r} does not match package version v{version}"
        )


def link_target(markdown: Path, raw: str) -> Path | None:
    value = raw.strip()
    if value.startswith("<") and ">" in value:
        value = value[1:value.index(">")]
    else:
        value = value.split(maxsplit=1)[0]
    if not value or value.startswith("#"):
        return None
    parsed = urlsplit(value)
    if parsed.scheme or parsed.netloc:
        return None
    path = unquote(parsed.path)
    if not path:
        return None
    return (markdown.parent / path).resolve()


def check_docs() -> int:
    checked = 0
    failures: list[str] = []
    for markdown in sorted(ROOT.rglob("*.md")):
        if ".git" in markdown.parts:
            continue
        text = markdown.read_text(encoding="utf-8")
        for raw in LINK.findall(text):
            target = link_target(markdown, raw)
            if target is None:
                continue
            checked += 1
            try:
                target.relative_to(ROOT)
            except ValueError:
                failures.append(f"{markdown.relative_to(ROOT)}: link escapes repository: {raw}")
                continue
            if not target.exists():
                failures.append(f"{markdown.relative_to(ROOT)}: missing link target: {raw}")
    if failures:
        raise ValueError("documentation link errors:\n" + "\n".join(failures))
    return checked


def documentation_scope_sources() -> dict[str, str]:
    sources = {
        relative: (ROOT / relative).read_text(encoding="utf-8")
        for relative in DOCUMENTATION_SCOPE_FILES
    }
    historical = {"PRODUCTION_AUDIT_1_8.md", "RELEASE_NOTES_1_8.md"}
    for markdown in (ROOT / "docs").glob("*.md"):
        if markdown.name not in historical:
            sources[str(markdown.relative_to(ROOT))] = markdown.read_text(encoding="utf-8")
    return sources


def check_documentation_scope(documents: dict[str, str] | None = None) -> None:
    if documents is None:
        documents = documentation_scope_sources()

    def require(relative: str, markers: tuple[str, ...], contract: str) -> None:
        text = documents.get(relative, "")
        normalized = " ".join(text.split())
        missing = [
            marker for marker in markers
            if " ".join(marker.split()) not in normalized
        ]
        if missing:
            raise ValueError(
                f"{contract} drift in {relative}: missing {', '.join(missing)}"
            )

    # polling-only async scope
    require(
        "docs/ASYNC.md",
        (
            "These are polling-only test helpers, not real asynchronous execution support.",
            "does not dispatch IPC or create a general event loop",
            "Do not call `await` or `eventually` and expect a future timer or IPC",
        ),
        "polling-only async scope",
    )
    require(
        "docs/API_REFERENCE.md",
        ("This is not an event-loop await.", "it is not general asynchronous execution"),
        "polling-only API scope",
    )

    # parallel group and licence scope
    require(
        "docs/PARALLEL.md",
        (
            "The unit of concurrency is the file",
            "does not run tests inside a file concurrently",
            "one q runtime/licence allocation",
        ),
        "parallel group and licence scope",
    )

    # ecosystem claims remain scoped
    require(
        "docs/ROADMAP_POST_1_0.md",
        (
            "## Post-2.0 ecosystem ideas — not implemented",
            "No IDE/editor integration is shipped.",
            "No plugin registry, package discovery, or third-party distribution ecosystem is shipped.",
            "No mutation-testing service is shipped.",
        ),
        "ecosystem claims remain scoped",
    )

    verification = documents.get("docs/VERIFICATION.md", "")
    require(
        "docs/VERIFICATION.md",
        ("# Claim-to-gate index", "This is the claim-to-gate index for every correctness and performance"),
        "claim-to-gate index",
    )
    for family in CLAIM_FAMILIES:
        rows = [
            line for line in verification.splitlines()
            if line.startswith(f"| {family} |")
        ]
        if len(rows) != 1 or not re.search(r"\]\(\.\./(?:tests|tools|examples|pilots)/", rows[0]):
            raise ValueError(
                f"claim-to-gate index must contain one executable evidence row for {family}"
            )

    active = "\n".join(documents.values())
    recommendation = re.compile(
        r"(?i)(?:--branch\s+v1\.8\.0\b|"
        r"(?:current|recommended)[^\n]{0,80}\bv?1\.8\.0\b|"
        r"\bv?1\.8\.0\b[^\n]{0,80}(?:current|recommended))"
    )
    if recommendation.search(active):
        raise ValueError("active documentation recommends superseded v1.8.0")


def check_contracts() -> None:
    check_quickstart_coverage()
    check_documentation_scope()
    for path, expected in expected_ingestion_assets().items():
        if not path.is_file() or path.read_text(encoding="utf-8") != expected:
            raise ValueError(f"generated ingestion asset is stale: {path.relative_to(ROOT)}")
    schema = json.loads(
        (ROOT / "docs/schema/resq-report-v2.schema.json").read_text(encoding="utf-8")
    )
    if schema.get("$schema") != "https://json-schema.org/draft/2020-12/schema":
        raise ValueError("report schema must declare JSON Schema draft 2020-12")
    if schema.get("properties", {}).get("schemaVersion", {}).get("const") != 2:
        raise ValueError("report schema does not describe schemaVersion 2")
    snapshot_statuses = set(
        schema.get("$defs", {}).get("snapshot", {}).get("properties", {})
        .get("status", {}).get("enum", [])
    )
    if snapshot_statuses != {
        "created", "updated", "matched", "missing", "mismatch", "unsupported",
    }:
        raise ValueError("report schema snapshot statuses differ from runtime evidence")
    if (
        schema.get("$defs", {}).get("event", {}).get("properties", {})
        .get("schemaVersion", {}).get("const") != 2
    ):
        raise ValueError("report schema does not describe observed-time event v2")
    coverage_schema = json.loads(
        (ROOT / "docs/schema/resq-coverage-v2.schema.json").read_text(encoding="utf-8")
    )
    if coverage_schema.get("$schema") != "https://json-schema.org/draft/2020-12/schema":
        raise ValueError("coverage schema must declare JSON Schema draft 2020-12")
    if coverage_schema.get("properties", {}).get("schemaVersion", {}).get("const") != 2:
        raise ValueError("coverage schema does not describe schemaVersion 2")
    if coverage_schema.get("properties", {}).get("kind", {}).get("const") != "resq-coverage":
        raise ValueError("coverage schema has the wrong document kind")
    profile_core = {
        "schemaVersion", "framework", "frameworkVersion", "run", "summary",
        "tests", "diagnostics",
    }
    if set(schema.get("required", [])) != profile_core:
        raise ValueError("report schema profile core is inconsistent")
    baseline_schema = json.loads(
        (ROOT / "docs/schema/resq-benchmark-baseline-v1.schema.json").read_text(
            encoding="utf-8"
        )
    )
    if baseline_schema.get("$schema") != "https://json-schema.org/draft/2020-12/schema":
        raise ValueError("benchmark baseline schema must declare JSON Schema draft 2020-12")
    if baseline_schema.get("properties", {}).get("schemaVersion", {}).get("const") != 1:
        raise ValueError("benchmark baseline schema does not describe schemaVersion 1")
    if baseline_schema.get("properties", {}).get("kind", {}).get("const") != "resq-benchmark-baseline":
        raise ValueError("benchmark baseline schema has the wrong document kind")
    ingestion_schema_v1 = json.loads(
        (ROOT / "docs/schema/resq-ingestion-tables-v1.schema.json").read_text(
            encoding="utf-8"
        )
    )
    ingestion_schema_v2 = json.loads(
        (ROOT / "docs/schema/resq-ingestion-tables-v2.schema.json").read_text(
            encoding="utf-8"
        )
    )
    if ingestion_schema_v1.get("properties", {}).get("schemaVersion", {}).get("const") != 1:
        raise ValueError("legacy ingestion schema does not describe schemaVersion 1")
    if ingestion_schema_v2.get("properties", {}).get("schemaVersion", {}).get("const") != 2:
        raise ValueError("ingestion schema does not describe schemaVersion 2")
    release_schema = json.loads(
        (ROOT / "docs/schema/resq-release-audit-v1.schema.json").read_text(
            encoding="utf-8"
        )
    )
    if release_schema.get("$schema") != "https://json-schema.org/draft/2020-12/schema":
        raise ValueError("release audit schema must declare JSON Schema draft 2020-12")
    if release_schema.get("properties", {}).get("schemaVersion", {}).get("const") != 1:
        raise ValueError("release audit schema does not describe schemaVersion 1")
    if release_schema.get("properties", {}).get("kind", {}).get("const") != "resq-release-audit":
        raise ValueError("release audit schema has the wrong document kind")
    lanes = json.loads((ROOT / "tests/contracts/ci-lanes.json").read_text(encoding="utf-8"))
    expected_lanes = {
        "licence-free", "correctness", "coverage", "compatibility",
        "performance", "hostile-release", "soak-scale",
    }
    if lanes.get("schemaVersion") != 1 or lanes.get("kind") != "resq-ci-lanes":
        raise ValueError("CI lane contract identity is invalid")
    if set(lanes.get("lanes", {})) != expected_lanes:
        raise ValueError("CI lane contract is incomplete")
    workflow_text = "\n".join(
        path.read_text(encoding="utf-8") for path in
        (ROOT / ".github/workflows/ci.yml", ROOT / ".github/workflows/nightly.yml")
    )
    for lane, detail in lanes["lanes"].items():
        if lane not in workflow_text or detail["workflow"] not in {"ci.yml", "nightly.yml"}:
            raise ValueError(f"CI lane lacks executable workflow target: {lane}")
        if not isinstance(detail.get("retentionDays"), int) or detail["retentionDays"] < 1:
            raise ValueError(f"CI lane retention is invalid: {lane}")
    soak = json.loads((ROOT / "tests/contracts/soak-budgets.json").read_text(encoding="utf-8"))
    soak_limits = {
        "maxUsedGrowthBytes", "maxHeapGrowthBytes", "maxSymbolGrowth",
        "maxSymbolBytesGrowth", "maxNamespaceGrowth", "maxIpcHandleGrowth",
        "maxOsHandleGrowth",
    }
    if soak.get("schemaVersion") != 1 or soak.get("kind") != "resq-soak-budgets":
        raise ValueError("soak budget contract identity is invalid")
    if set(soak.get("limits", {})) != soak_limits:
        raise ValueError("soak budget contract is incomplete")
    if soak.get("cycles", 0) < soak.get("warmupCycles", 0) + 2:
        raise ValueError("soak budget lacks measured post-warmup cycles")
    if any(not isinstance(value, int) or value < 0 for value in soak["limits"].values()):
        raise ValueError("soak budget limits must be non-negative integers")
    coverage_performance = json.loads(
        (ROOT / "tests/contracts/coverage-performance-baseline.json").read_text(
            encoding="utf-8"
        )
    )
    if (
        coverage_performance.get("schemaVersion") != 1
        or coverage_performance.get("kind") != "resq-coverage-performance-baseline"
    ):
        raise ValueError("coverage performance baseline identity is invalid")
    expected_coverage_budgets = {
        "maxStatementOverheadRatio", "maxContextOverheadRatio", "maxReportNsPerEntry"
    }
    if set(coverage_performance.get("budgets", {})) != expected_coverage_budgets:
        raise ValueError("coverage performance budget set is incomplete")
    if any(
        not isinstance(value, (int, float)) or value <= 0
        for value in coverage_performance["budgets"].values()
    ):
        raise ValueError("coverage performance budgets must be positive numbers")
    definitions = schema.get("$defs", {})
    extensible = [schema, *(definitions[name] for name in (
        "run", "summary", "test", "attempt", "case", "diagnostic",
        "snapshot", "benchmarkAnalysis", "benchmarkMeasurement", "manifest", "event",
    ))]
    if not all(item.get("additionalProperties") is True for item in extensible):
        raise ValueError("report-v2 objects must accept additive minor-version fields")
    report = json.loads((ROOT / "tests/contracts/report-v2.json").read_text(encoding="utf-8"))
    validate(report)
    for profile in ("full", "results", "telemetry"):
        validate(project(report, profile))
    legacy = copy.deepcopy(report)
    for name in ("flake", "snapshotInventory", "benchmarkAnalysis", "manifest", "events"):
        legacy.pop(name, None)
    for name in ("ordering", "selection", "shard"):
        legacy["run"].pop(name, None)
    for row in legacy["tests"]:
        row.pop("parameters", None)
        row.pop("quarantine", None)
        for snapshot in row["snapshots"]:
            snapshot.pop("root", None)
    validate(legacy)
    init = (ROOT / "lib/init.q").read_text(encoding="utf-8")
    version = re.search(r'^\.resq\.VERSION:\s*"([^"]+)";', init, re.MULTILINE).group(1)
    if report["frameworkVersion"] != version or report["run"]["resqVersion"] != version:
        raise ValueError("checked-in report contract version differs from .resq.VERSION")
    if report.get("manifest", {}).get("frameworkVersion") != version:
        raise ValueError("checked-in manifest contract version differs from .resq.VERSION")

    public_docs = "\n".join(
        (ROOT / relative).read_text(encoding="utf-8")
        for relative in ("README.md", "docs/GETTING_STARTED.md", "docs/MIGRATION.md", "docs/QSPEC_COMPATIBILITY.md")
    ).lower()
    for overclaim in ("100% compatible", "fully qspec compatible"):
        if overclaim in public_docs:
            raise ValueError(f"unsupported compatibility overclaim: {overclaim}")
    required_doc_markers = (
        ("docs/QSPEC_COMPATIBILITY.md", "9b846b68a8d808e472ba504d18c325b14b468087"),
        ("docs/QSPEC_COMPATIBILITY.md", "two explicit lanes"),
        ("docs/IDENTITY.md", "MD5 is used only as a"),
        ("docs/EVENTS_AND_PLUGINS.md", "event v1 remains readable for compatibility"),
        ("docs/REPORTING.md", "summary.testDurationSumSeconds"),
        ("docs/REPORTING.md", "-report-profile telemetry"),
        ("docs/REPORTING.md", "-final-diff-limit N"),
        ("docs/SNAPSHOTS.md", "Text snapshot migration required"),
        ("docs/IDENTITY.md", "resq-test-case-id-v3"),
        ("docs/REPORTING.md", "JSON numbers are strict and finite"),
        ("docs/INGESTION.md", "Table contract v2 separates statement execution"),
        ("docs/QUARANTINE.md", "unseenCompleteRuns"),
        ("docs/COVERAGE.md", "contract retains seven pre-fix"),
        ("docs/PBT.md", "Typed default domains"),
        ("docs/PERFORMANCE.md", "(n - 1) * p"),
        ("docs/INGESTION.md", "Grafana dashboard"),
    )
    for relative, marker in required_doc_markers:
        if marker not in (ROOT / relative).read_text(encoding="utf-8"):
            raise ValueError(f"documentation contract marker missing from {relative}: {marker}")
    for name, root_name, row_name in (
        ("junit.xml", "testsuites", "testcase"),
        ("xunit.xml", "assemblies", "test"),
    ):
        root = ElementTree.parse(ROOT / "tests/contracts" / name).getroot()
        if root.tag != root_name:
            raise ValueError(f"{name}: expected root {root_name}, got {root.tag}")
        rows = root.findall(f".//{row_name}")
        if len(rows) != 1:
            raise ValueError(f"{name}: expected one contract test row")
        if not rows[0].get("name"):
            raise ValueError(f"{name}: contract row has no name")


# Each launcher with the shell named on its first line. `bash -n a b c` checks
# only `a`: the other names become its arguments.
LAUNCHERS = ("bin/resq", "bin/qspec", "bin/resq-merge")


def check_launchers(root: Path = ROOT) -> int:
    for name in LAUNCHERS:
        path = root / name
        first = path.read_text(encoding="utf-8").splitlines()[0]
        shell = "bash" if "bash" in first else "sh"
        completed = subprocess.run(
            [shell, "-n", str(path)], capture_output=True, text=True, check=False,
        )
        if completed.returncode != 0:
            raise ValueError(f"{name} does not parse with {shell} -n: {completed.stderr.strip()}")
    return len(LAUNCHERS)


def main() -> int:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument(
        "--expected-tag", default="",
        help="require the package version to match this vMAJOR.MINOR.PATCH tag",
    )
    parser.add_argument(
        "--launchers-only", action="store_true",
        help="only check that each launcher parses with the shell it names",
    )
    args = parser.parse_args()
    if args.launchers_only:
        try:
            count = check_launchers()
        except (OSError, subprocess.SubprocessError, ValueError) as exc:
            print(f"launcher syntax failed: {exc}", file=sys.stderr)
            return 1
        print(f"launcher syntax passed: {count} launchers ({', '.join(LAUNCHERS)})")
        return 0
    try:
        check_package(args.expected_tag)
        check_launchers()
        formatter_violations = check_formatter_boundaries()
        if formatter_violations:
            details = ", ".join(
                f"{item.path}:{item.line}:{item.token}" for item in formatter_violations
            )
            raise ValueError(f"formatter boundary violations: {details}")
        handler_violations = check_trap_handlers()
        if handler_violations:
            details = ", ".join(
                f"{item.path}:{item.line}:{{[{item.params}]}}" for item in handler_violations
            )
            raise ValueError(f"unprojected multi-argument trap handlers: {details}")
        links = check_docs()
        check_contracts()
    except (OSError, subprocess.SubprocessError, json.JSONDecodeError, ElementTree.ParseError, ValueError) as exc:
        print(f"static verification failed: {exc}", file=sys.stderr)
        return 1
    print(f"static verification passed: package, launcher syntax, schema/report, XML, trap handlers, and {links} local documentation links")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
