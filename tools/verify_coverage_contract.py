#!/usr/bin/env python3
"""Verify source-coverage semantics and correctness-lane reconciliation."""

from __future__ import annotations

import argparse
import json
import os
import subprocess
import sys
import tempfile
from pathlib import Path


ROOT = Path(__file__).resolve().parents[1]
sys.path.insert(0, str(ROOT / "tools"))
from coverage_contract import validate_coverage_artifact  # noqa: E402
from quickstart_contract import CONTRACT, compare_coverage  # noqa: E402
from reconcile_coverage import reconcile_reports  # noqa: E402
from validate_report import validate  # noqa: E402


def run(command: list[str], q_executable: str) -> None:
    environment = dict(os.environ)
    environment["QBIN"] = q_executable
    completed = subprocess.run(
        command, cwd=ROOT, env=environment, stdin=subprocess.DEVNULL,
        text=True, capture_output=True, check=False, timeout=180,
    )
    if completed.returncode != 0:
        raise RuntimeError(
            f"command exited {completed.returncode}: {command!r}\n"
            f"stdout:\n{completed.stdout}\nstderr:\n{completed.stderr}"
        )


def load(path: Path) -> dict:
    document = json.loads(path.read_text(encoding="utf-8"))
    validate(document)
    return document


def verify(q_executable: str, requested_output: Path | None = None) -> Path:
    temporary: tempfile.TemporaryDirectory[str] | None = None
    if requested_output is None:
        temporary = tempfile.TemporaryDirectory(prefix="resq-coverage-contract-")
        root = Path(temporary.name)
    else:
        root = requested_output.resolve()
        if root.exists() and any(root.iterdir()):
            raise RuntimeError(f"coverage contract output must be empty: {root}")
        root.mkdir(parents=True, exist_ok=True)
    try:
        correctness_dir = root / "correctness"
        coverage_dir = root / "coverage"
        common_state = [
            "-flake-history", str(root / "flake-history.json"),
            "-quarantine-file", str(root / "quarantine.json"),
            "-flake-proposal-file", str(root / "proposals.json"),
        ]
        run(
            [
                str(ROOT / "bin/resq"), "test", "examples/quickstart/test",
                "-strict", "-isolate", "-isolateWorkers", "2", "-json", "-quiet",
                "-report-profile", "full", "-outDir", str(correctness_dir),
                "-state-file", str(root / "correctness-state.json"), *common_state,
            ],
            q_executable,
        )
        run(
            [
                str(ROOT / "bin/resq"), "cover", "examples/quickstart/test",
                "--source", "examples/quickstart/src", "-strict", "-cov-statements",
                "-cov-branches", "-cov-contexts", "-json", "-quiet",
                "-report-profile", "full", "-outDir", str(coverage_dir),
                "-state-file", str(root / "coverage-state.json"), *common_state,
            ],
            q_executable,
        )
        correctness = load(correctness_dir / "test-results.json")
        coverage = load(coverage_dir / "test-results.json")
        detail = json.loads((coverage_dir / "coverage.json").read_text(encoding="utf-8"))
        validate_coverage_artifact(detail, coverage)
        # A report can be valid and reconcile with the correctness lane while a
        # function has silently stopped being measured. The recorded figures of
        # this fixed project are what shows that.
        drift = compare_coverage(detail, json.loads(CONTRACT.read_text(encoding="utf-8")))
        if drift:
            raise RuntimeError(
                "quickstart coverage disagrees with tests/contracts/quickstart-coverage.json:\n  "
                + "\n  ".join(drift[:20])
                + "\nIf the change is intended, run tools/quickstart_contract.py --record."
            )
        evidence = reconcile_reports(correctness, coverage)
        (root / "coverage-reconciliation.json").write_text(
            json.dumps(evidence, indent=2) + "\n", encoding="utf-8"
        )
        if not evidence["matched"] or evidence["inventory"]["tests"] != 30:
            raise RuntimeError(f"unexpected reconciliation evidence: {evidence!r}")
        metrics = [
            metric
            for context in detail["contextMeasurement"]["contexts"]
            for metric in context["metrics"]
        ]
        if not metrics or any(not metric["file"] for metric in metrics):
            raise RuntimeError("coverage context metrics lack stable file joins")
        print("coverage contract passed: detailed aggregates, contexts, recorded quickstart figures, and 30-test lane parity")
        return root / "coverage-reconciliation.json"
    finally:
        if temporary is not None:
            temporary.cleanup()


def main() -> int:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--q", default=os.environ.get("QBIN", "q"), help="q executable")
    parser.add_argument("--out-dir", type=Path, help="empty directory for retained evidence")
    args = parser.parse_args()
    try:
        verify(args.q, args.out_dir)
    except (OSError, subprocess.SubprocessError, json.JSONDecodeError, RuntimeError, ValueError) as exc:
        print(f"coverage contract failed: {exc}", file=sys.stderr)
        return 1
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
