#!/usr/bin/env python3
"""Compare, or record, what the bundled quickstart measures.

`examples/quickstart` is the project every reader of the docs runs first, and
the one fixed project whose coverage and mutation figures are known. The
contract in tests/contracts/quickstart-coverage.json holds them: the totals,
the hits of every function, and the fate of every mutant by kind. A change to
the instrumenter that loses a function shows up here although every unit test
of the instrumenter still passes.

    tools/quickstart_contract.py            compare a fresh run with the contract
    tools/quickstart_contract.py --record   write the contract from a fresh run

Record after a deliberate change to the example or to what resQ counts, and
review the diff of the contract like any other change.
"""

from __future__ import annotations

import argparse
import json
import os
import subprocess
import sys
import tempfile
from pathlib import Path
from typing import Any


ROOT = Path(__file__).resolve().parents[1]
CONTRACT = ROOT / "tests/contracts/quickstart-coverage.json"
TESTS = "examples/quickstart/test"
SOURCE = "examples/quickstart/src"
COUNTS = (
    "functionsFound", "functionsHit", "linesFound", "linesHit",
    "statementSitesFound", "statementSitesHit", "branchesFound", "branchesHit",
)
# The contract's name for a completeness figure, and the summary field it is.
COMPLETENESS = {
    "statementFunctionsFound": "statementFunctionsEligible",
    "statementFunctionsInstrumented": "statementFunctionsInstrumented",
    "branchSitesFound": "branchSitesEligible",
    "branchSitesInstrumented": "branchSitesInstrumented",
}
MUTATION = ("mutants", "killed", "timedOut", "survived", "notCovered", "notAssessed")


def coverage_figures(detail: dict[str, Any]) -> dict[str, Any]:
    """The contract's view of one coverage.json."""
    summary = detail["summary"]
    functions = {
        f"{file['path']}::{function['name']}": int(function["hits"])
        for file in detail["files"]
        for function in file["functions"]
    }
    return {
        "counts": {name: int(summary[name]) for name in COUNTS},
        "completeness": {name: int(summary[field]) for name, field in COMPLETENESS.items()},
        "functions": dict(sorted(functions.items())),
    }


def mutation_figures(report: dict[str, Any]) -> dict[str, int]:
    """The contract's view of one mutation-report.json."""
    return {name: int(report["summary"][name]) for name in MUTATION}


def differences(expected: Any, actual: Any, where: str = "") -> list[str]:
    """Every place two figure trees disagree, as readable lines."""
    if isinstance(expected, dict) and isinstance(actual, dict):
        lines: list[str] = []
        for key in sorted(set(expected) | set(actual)):
            path = f"{where}.{key}" if where else str(key)
            if key not in actual:
                lines.append(f"{path}: the contract has {expected[key]!r}, the run has no such entry")
            elif key not in expected:
                lines.append(f"{path}: the run has {actual[key]!r}, the contract has no such entry")
            else:
                lines.extend(differences(expected[key], actual[key], path))
        return lines
    return [] if expected == actual else [f"{where}: the contract has {expected!r}, the run has {actual!r}"]


def compare_coverage(detail: dict[str, Any], contract: dict[str, Any]) -> list[str]:
    figures = coverage_figures(detail)
    return differences({name: contract[name] for name in figures if name in contract}, figures)


def run(command: list[str], q_executable: str) -> None:
    environment = dict(os.environ)
    environment["QBIN"] = q_executable
    completed = subprocess.run(
        command, cwd=ROOT, env=environment, stdin=subprocess.DEVNULL,
        text=True, capture_output=True, check=False, timeout=600,
    )
    if completed.returncode != 0:
        raise RuntimeError(
            f"command exited {completed.returncode}: {command!r}\n"
            f"stdout:\n{completed.stdout}\nstderr:\n{completed.stderr}"
        )


def measure(q_executable: str, work: Path) -> dict[str, Any]:
    """Run coverage and mutation on the quickstart and return the figures."""
    state = [
        "-state-file", str(work / "state.json"),
        "-flake-history", str(work / "flake-history.json"),
        "-quarantine-file", str(work / "quarantine.json"),
        "-flake-proposal-file", str(work / "proposals.json"),
    ]
    run(
        [
            str(ROOT / "bin/resq"), "cover", TESTS, "--source", SOURCE, "-strict",
            "-cov-statements", "-cov-branches", "-json", "-quiet",
            "-outDir", str(work / "cover"), *state,
        ],
        q_executable,
    )
    run(
        [
            str(ROOT / "bin/resq"), "mutate", SOURCE, "-tests", TESTS, "-json", "-quiet",
            "-outDir", str(work / "mutate"),
        ],
        q_executable,
    )
    detail = json.loads((work / "cover/coverage.json").read_text(encoding="utf-8"))
    report = json.loads((work / "mutate/mutation-report.json").read_text(encoding="utf-8"))
    return {**coverage_figures(detail), "mutation": mutation_figures(report)}


def main() -> int:
    parser = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    parser.add_argument("--q", default=os.environ.get("QBIN", "q"), help="q executable")
    parser.add_argument("--record", action="store_true", help="write the contract from this run")
    args = parser.parse_args()
    contract = json.loads(CONTRACT.read_text(encoding="utf-8"))
    try:
        with tempfile.TemporaryDirectory(prefix="resq-quickstart-contract-") as work:
            figures = measure(args.q, Path(work))
    except (OSError, subprocess.SubprocessError, json.JSONDecodeError, RuntimeError, KeyError) as exc:
        print(f"quickstart contract could not be measured: {exc}", file=sys.stderr)
        return 1
    if args.record:
        contract.update(figures)
        CONTRACT.write_text(json.dumps(contract, indent=2) + "\n", encoding="utf-8")
        print(f"recorded {CONTRACT.relative_to(ROOT)}: {figures['counts']['functionsHit']} of "
              f"{figures['counts']['functionsFound']} functions hit, "
              f"{figures['mutation']['killed']} of {figures['mutation']['mutants']} mutants killed")
        return 0
    found = differences({name: contract.get(name) for name in figures}, figures)
    if found:
        print("the quickstart no longer measures what its contract records:", file=sys.stderr)
        for line in found[:40]:
            print(f"  {line}", file=sys.stderr)
        print("If the change is intended, run tools/quickstart_contract.py --record and review the diff.",
              file=sys.stderr)
        return 1
    print("quickstart contract passed: coverage totals, per-function hits and mutation outcomes")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
