"""Shared harness pieces for the Bloodstream E2E runner (Python stdlib only)."""

from __future__ import annotations

import json
import os
import shutil
import signal
import subprocess
import tempfile
import time
import traceback
from dataclasses import dataclass, field
from datetime import datetime
from pathlib import Path
from typing import Callable, Optional


class E2EInterrupted(Exception):
    def __init__(self, signum: int):
        super().__init__(f"interrupted by {signal.Signals(signum).name}")
        self.signum = signum


class CommandError(RuntimeError):
    def __init__(self, args, returncode: int, stdout: str, stderr: str):
        self.args_list = args
        self.returncode = returncode
        self.stdout = stdout
        self.stderr = stderr
        command = " ".join(str(arg) for arg in args)
        detail = f"command failed ({returncode}): {command}"
        output = (stderr or stdout or "").strip()
        if output:
            detail += "\n" + output[-4000:]
        super().__init__(detail)


@dataclass
class CheckRunner:
    artifacts_dir: Path
    echo: bool = True
    passed: int = 0
    failed: int = 0
    failed_checks: list[str] = field(default_factory=list)
    report_path: Path = field(init=False)
    json_path: Path = field(init=False)

    def __post_init__(self) -> None:
        self.artifacts_dir.mkdir(parents=True, exist_ok=True)
        self.report_path = self.artifacts_dir / "report.txt"
        self.json_path = self.artifacts_dir / "report.json"
        self.report_path.write_text("", encoding="utf-8")

    def _line(self, line: str) -> None:
        if self.echo:
            print(line, flush=True)
        with self.report_path.open("a", encoding="utf-8") as handle:
            handle.write(line + "\n")

    def pass_(self, name: str) -> None:
        self.passed += 1
        self._line(f"PASS  {name}")

    def fail(self, name: str) -> None:
        self.failed += 1
        self.failed_checks.append(name)
        self._line(f"FAIL  {name}")

    def check(self, name: str, condition: bool) -> bool:
        if condition:
            self.pass_(name)
        else:
            self.fail(name)
        return bool(condition)

    def note(self, text: str) -> None:
        self._line(f"      {text}")

    def finish(self, scenario: str) -> int:
        summary = {
            "scenario": scenario,
            "passed": self.passed,
            "failed": self.failed,
            "failedChecks": self.failed_checks,
            "artifacts": str(self.artifacts_dir),
        }
        self.json_path.write_text(json.dumps(summary, indent=2, sort_keys=True) + "\n", encoding="utf-8")
        self._line("")
        self._line("================ E2E SUMMARY ================")
        self._line(f"scenario: {scenario}")
        self._line(f"passed: {self.passed}  failed: {self.failed}  artifacts: {self.artifacts_dir}")
        if self.failed:
            self._line("failed checks:")
            for name in self.failed_checks:
                self._line(f"  - {name}")
            return 1
        return 0


class RunContext:
    def __init__(self, repo_root: Path, scenario: str, no_build: bool, keep: bool):
        self.repo_root = repo_root.resolve()
        self.scenario = scenario
        self.no_build = no_build
        self.keep = keep
        self.artifacts_dir = self._make_artifacts_dir(scenario)
        self.work_dir = Path(tempfile.mkdtemp(prefix=f"bloodstream-e2e-{scenario}-"))
        self.runner = CheckRunner(self.artifacts_dir)
        self._children: list[subprocess.Popen] = []
        self._cleanups: list[Callable[[], None]] = []
        self._cleaned = False

    def _make_artifacts_dir(self, scenario: str) -> Path:
        root = self.repo_root / ".local" / "e2e"
        root.mkdir(parents=True, exist_ok=True)
        base = f"{scenario}-{datetime.now().strftime('%Y%m%d-%H%M%S')}"
        candidate = root / base
        index = 2
        while candidate.exists():
            candidate = root / f"{base}-{index}"
            index += 1
        candidate.mkdir(parents=True)
        return candidate

    def spawn(self, args, *, stdout=None, stderr=None, stdin=None, env=None, cwd=None) -> subprocess.Popen:
        proc = subprocess.Popen(
            [str(arg) for arg in args],
            stdin=stdin,
            stdout=stdout,
            stderr=stderr,
            env=env,
            cwd=str(cwd) if cwd else None,
            start_new_session=True,
            text=False,
        )
        self._children.append(proc)
        return proc

    def add_cleanup(self, fn: Callable[[], None]) -> None:
        self._cleanups.append(fn)

    def run_capture(
        self,
        args,
        *,
        cwd: Optional[Path] = None,
        env: Optional[dict[str, str]] = None,
        timeout: Optional[float] = None,
    ) -> subprocess.CompletedProcess:
        proc = self.spawn(
            args,
            stdout=subprocess.PIPE,
            stderr=subprocess.PIPE,
            stdin=subprocess.DEVNULL,
            env=env,
            cwd=cwd or self.repo_root,
        )
        try:
            stdout_b, stderr_b = proc.communicate(timeout=timeout)
        except subprocess.TimeoutExpired:
            self.stop_process(proc)
            stdout_b, stderr_b = proc.communicate()
            raise CommandError(args, 124, stdout_b.decode("utf-8", "replace"), stderr_b.decode("utf-8", "replace"))
        stdout = stdout_b.decode("utf-8", "replace")
        stderr = stderr_b.decode("utf-8", "replace")
        result = subprocess.CompletedProcess(args, proc.returncode, stdout, stderr)
        if proc.returncode != 0:
            raise CommandError(args, proc.returncode, stdout, stderr)
        return result

    @staticmethod
    def stop_process(proc: subprocess.Popen, grace: float = 2.0) -> None:
        # start_new_session makes the child a process-group leader, so its group can still hold
        # engine children after the app process itself has exited.
        try:
            os.killpg(proc.pid, signal.SIGTERM)
        except ProcessLookupError:
            pass
        if proc.poll() is None:
            deadline = time.monotonic() + grace
            while time.monotonic() < deadline:
                if proc.poll() is not None:
                    break
                time.sleep(0.05)
            if proc.poll() is None:
                try:
                    os.killpg(proc.pid, signal.SIGKILL)
                except ProcessLookupError:
                    pass
                try:
                    proc.wait(timeout=2)
                except subprocess.TimeoutExpired:
                    pass

    def wait_until(self, predicate: Callable[[], bool], timeout: float = 10.0, interval: float = 0.1) -> bool:
        deadline = time.monotonic() + timeout
        while time.monotonic() < deadline:
            try:
                if predicate():
                    return True
            except Exception:
                pass
            time.sleep(interval)
        try:
            return bool(predicate())
        except Exception:
            return False

    def cleanup(self) -> None:
        if self._cleaned:
            return
        self._cleaned = True
        for fn in reversed(self._cleanups):
            try:
                fn()
            except Exception as exc:
                self.runner.note(f"cleanup step failed: {exc}")
        for proc in reversed(self._children):
            self.stop_process(proc)
        if self.work_dir.exists():
            if self.keep:
                self.runner.note(f"kept work dir: {self.work_dir}")
            else:
                shutil.rmtree(self.work_dir, ignore_errors=True)


def install_signal_handlers() -> None:
    def handle(signum, _frame):
        raise E2EInterrupted(signum)

    signal.signal(signal.SIGINT, handle)
    signal.signal(signal.SIGTERM, handle)


def run_scenario(scenario, *, no_build: bool, keep: bool) -> int:
    repo_root = Path(__file__).resolve().parents[2]
    ctx = RunContext(repo_root, scenario.NAME, no_build=no_build, keep=keep)
    install_signal_handlers()
    exit_code = 1
    signal_number: Optional[int] = None
    try:
        ctx.runner.note(f"work dir: {ctx.work_dir}")
        scenario.run(ctx)
    except E2EInterrupted as exc:
        signal_number = exc.signum
        ctx.runner.fail(f"run interrupted by {signal.Signals(exc.signum).name}")
    except Exception as exc:  # keep artifacts/report even on unexpected failure
        detail = f"{type(exc).__name__}: {exc}"
        ctx.runner.fail(f"scenario crashed: {detail}")
        try:
            (ctx.artifacts_dir / "crash.log").write_text(traceback.format_exc(), encoding="utf-8")
        except OSError:
            pass
    finally:
        try:
            ctx.cleanup()
        finally:
            exit_code = ctx.runner.finish(scenario.NAME)
    if signal_number is not None:
        return 128 + signal_number
    return exit_code
