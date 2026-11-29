#!/usr/bin/env python3
"""Verify resQ CLI verdict and -pass behavior with pipe and pseudo-TTY stdin."""

from __future__ import annotations

import argparse
import errno
import os
import pty
import select
import subprocess
import tempfile
import time
from pathlib import Path


ROOT = Path(__file__).resolve().parents[1]
FRAMEWORK_MARKERS = (
    "Loading Test:",
    "RUN AUDIT",
    "SUMMARY",
    "All tests passed",
    "Tests FAILED",
    "Report written to",
    "FAILURE DIFF",
)
APPLICATION_MARKER = "RESQ_APPLICATION_OUTPUT"


def private_state(work: Path, lane: str) -> list[str]:
    state = work / "state"
    return [
        "-state-file", str(state / f"{lane}-last-run.json"),
        "-flake-history", str(state / f"{lane}-flake.json"),
        "-quarantine-file", str(state / f"{lane}-quarantine.json"),
        "-flake-proposal-file", str(state / f"{lane}-proposals.json"),
    ]


def run_command(
    command: list[str], environment: dict[str, str], *, tty_stdin: bool, cwd: Path = ROOT,
) -> tuple[int, str]:
    if not tty_stdin:
        completed = subprocess.run(
            command,
            cwd=cwd,
            env=environment,
            stdin=subprocess.DEVNULL,
            stdout=subprocess.PIPE,
            stderr=subprocess.STDOUT,
            text=True,
            check=False,
            timeout=60,
        )
        return completed.returncode, completed.stdout

    master, slave = pty.openpty()
    process = subprocess.Popen(
        command,
        cwd=cwd,
        env=environment,
        stdin=slave,
        stdout=slave,
        stderr=slave,
        close_fds=True,
    )
    os.close(slave)
    chunks: list[bytes] = []
    deadline = time.monotonic() + 60
    try:
        while process.poll() is None or select.select([master], [], [], 0)[0]:
            if time.monotonic() >= deadline:
                process.kill()
                raise RuntimeError(f"pseudo-TTY command timed out: {command!r}")
            ready, _, _ = select.select([master], [], [], 0.1)
            if not ready:
                continue
            try:
                chunk = os.read(master, 65536)
            except OSError as error:
                if error.errno == errno.EIO:
                    break
                raise
            if not chunk:
                break
            chunks.append(chunk)
        return process.wait(timeout=5), b"".join(chunks).decode("utf-8", "replace").replace("\r", "")
    finally:
        os.close(master)


def assert_pass_contract(output: str, label: str) -> None:
    if APPLICATION_MARKER not in output:
        raise AssertionError(f"{label}: application/test output was suppressed\n{output}")
    leaked = [marker for marker in FRAMEWORK_MARKERS if marker in output]
    if leaked:
        raise AssertionError(f"{label}: resQ framework chatter leaked: {leaked}\n{output}")
    if "KDB+" in output:
        raise AssertionError(f"{label}: q quiet-startup banner leaked\n{output}")


def verify_analysis_reports(work: Path, environment: dict[str, str]) -> None:
    project = work / "analysis"
    tests = project / "tests"
    tests.mkdir(parents=True)
    (project / "price.q").write_text(".shop.price:{[x] x+1};\n", encoding="utf-8")
    test = tests / "test_price.q"

    def write_test(body: str) -> None:
        test.write_text(
            '\\l price.q\n.tst.desc["price"]{should["quote"]{' + body + '}};\n', encoding="utf-8",
        )

    def run(args: list[str], expected: int) -> None:
        cmd = [str(ROOT / "bin/resq"), *args, "-json", "-outDir", "reports"]
        code, output = run_command(cmd, environment, tty_stdin=False, cwd=project)
        if code != expected:
            raise AssertionError(f"{args} returned {code}, expected {expected}\n{output}")

    cover = ["cover", "tests", "-source", "price.q"]
    mutate = ["mutate", "price.q", "-tests", "tests", "-mutation-min", "100"]
    write_test(".shop.price[2] musteq 3")
    run(cover, 0)
    run(mutate, 0)
    reports = project / "reports"
    coverage = [
        reports / name for name in ("coverage.lcov", "coverage.html", "coverage.json", "coverage_state.txt")
    ]
    mutation = reports / "mutation-report.json"
    if not all(path.is_file() for path in [*coverage, mutation]):
        raise AssertionError("passing runs must publish all expected reports")
    keep = reports / "coverage-notes.txt"
    keep.write_text("keep", encoding="utf-8")

    write_test("exit 17")
    run(cover, 17)
    if any(path.exists() for path in coverage) or not mutation.is_file():
        raise AssertionError("aborted coverage must clear its own previous reports")

    write_test(".shop.price[2] musteq 4")
    run(mutate, 1)
    if mutation.exists() or keep.read_text(encoding="utf-8") != "keep":
        raise AssertionError("a failing mutation baseline must clear only its previous report")

    write_test(".shop.price[2] musteq 3")
    run(cover, 0)
    (project / "exit.q").write_text("exit 17\n", encoding="utf-8")
    run([*cover, "-plugin", "exit.q"], 17)
    if any(path.exists() for path in [*coverage, reports / "test-results.json"]):
        raise AssertionError("a plugin that exits early must not leave previous coverage or test reports")


def main() -> int:
    parser = argparse.ArgumentParser()
    parser.add_argument("--q", default=os.environ.get("QBIN", "q"))
    args = parser.parse_args()
    environment = dict(os.environ)
    environment["QBIN"] = args.q

    with tempfile.TemporaryDirectory(prefix="resq-cli-terminal-") as raw:
        work = Path(raw)
        verify_analysis_reports(work, environment)
        passing = work / "test_terminal_pass.q"
        failing = work / "test_terminal_fail.q"
        passing.write_text(
            f'-1 "{APPLICATION_MARKER}";\n'
            '.tst.desc["terminal contract"]{ should["passes"]{ 1 musteq 1; }; };\n',
            encoding="utf-8",
        )
        failing.write_text(
            f'-1 "{APPLICATION_MARKER}";\n'
            '.tst.desc["terminal contract"]{ should["fails"]{ 1 musteq 2; }; };\n',
            encoding="utf-8",
        )

        plugin = work / "early_exit.q"
        plugin.write_text("exit 0\n", encoding="utf-8")
        code, output = run_command(
            [str(ROOT / "bin/resq"), "test", str(failing), "-plugin", str(plugin)],
            environment, tty_stdin=False,
        )
        if code == 0 or "exited before resQ completed" not in output or APPLICATION_MARKER in output:
            raise AssertionError(f"plugin exited before the suite, but the launcher lost its verdict\n{output}")

        observed: dict[tuple[str, bool], int] = {}
        for fixture, expected in ((passing, 0), (failing, 1)):
            for tty_stdin in (False, True):
                mode = "tty" if tty_stdin else "redirected"
                out_dir = work / f"{fixture.stem}-{mode}"
                command = [
                    str(ROOT / "bin/resq"), "test", str(fixture), "-pass", "-json",
                    "-outDir", str(out_dir), *private_state(work, f"{fixture.stem}-{mode}"),
                ]
                code, output = run_command(command, environment, tty_stdin=tty_stdin)
                label = f"{fixture.name}/{mode}"
                if code != expected:
                    raise AssertionError(f"{label}: expected exit {expected}, got {code}\n{output}")
                assert_pass_contract(output, label)
                if (out_dir / "test-results.json").exists():
                    raise AssertionError(f"{label}: -pass wrote a JSON report")
                observed[(fixture.name, tty_stdin)] = code

        for fixture in (passing, failing):
            if observed[(fixture.name, False)] != observed[(fixture.name, True)]:
                raise AssertionError(f"{fixture.name}: TTY changed the exit code")

        code, output = run_command(
            [
                str(ROOT / "bin/resq"), "test", str(passing),
                *private_state(work, "normal-output"),
            ],
            environment,
            tty_stdin=False,
        )
        if code != 0 or APPLICATION_MARKER not in output or "SUMMARY" not in output:
            raise AssertionError(f"normal output did not retain application and framework output\n{output}")

    print("resQ CLI terminal verification passed: TTY/non-TTY exits match and -pass suppresses only framework chatter")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
