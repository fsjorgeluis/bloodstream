"""UI E2E for settings access, isolated preferences, and live appearance updates."""

from __future__ import annotations

import json
import os
import shutil
import subprocess
import time
import uuid
from pathlib import Path

from ..harness import RunContext
from .ui_panel import _defaults_domain_absent, _gui_session_available, _process_group_alive

NAME = "ui-settings"
DESCRIPTION = "Settings window access and isolated live appearance preferences; local GUI session only"


def run(ctx: RunContext) -> None:
    runner = ctx.runner
    if not runner.check("logged-in macOS GUI session available", _gui_session_available()):
        runner.note("UI E2E requires a logged-in Aqua session")
        return

    app = ctx.repo_root / "dist" / "Bloodstream.app" / "Contents" / "MacOS" / "Bloodstream"
    if not ctx.no_build:
        ctx.run_capture([str(ctx.repo_root / "scripts" / "build_run.sh"), "--no-open"],
                        cwd=ctx.repo_root, timeout=300)
    if not runner.check("signed release app executable exists", app.is_file() and os.access(app, os.X_OK)):
        return

    work = ctx.work_dir
    data_dir = work / "data"
    ui_out = work / "ui-out"
    data_dir.mkdir(parents=True, exist_ok=True)
    ui_out.mkdir(parents=True, exist_ok=True)
    suite = f"com.bloodstream.e2e.{uuid.uuid4().hex}"
    suite_plist = Path.home() / "Library" / "Preferences" / f"{suite}.plist"
    real_defaults_before = _defaults_export("com.bloodstream.app")
    cleanup_state = {"process": None, "suite": False}

    def cleanup_suite() -> None:
        if cleanup_state["suite"]:
            return
        cleanup_state["suite"] = True
        subprocess.run(["/usr/bin/defaults", "delete", suite], capture_output=True, timeout=10)
        for path in (suite_plist, suite_plist.with_name(suite_plist.name + ".lock")):
            if path.exists():
                path.unlink()

    def cleanup_process() -> None:
        proc = cleanup_state["process"]
        if proc is not None and proc.poll() is None:
            ctx.stop_process(proc)
            try:
                proc.wait(timeout=5)
            except Exception:
                pass

    ctx.add_cleanup(cleanup_process)
    ctx.add_cleanup(cleanup_suite)

    env = os.environ.copy()
    for key in ("BLOODSTREAM_BENCH_MODE", "BLOODSTREAM_BENCH_OUT", "BLOODSTREAM_BENCH_RUNS"):
        env.pop(key, None)
    env.update({
        "BLOODSTREAM_DATA_DIR": str(data_dir),
        "BLOODSTREAM_E2E_OUT": str(ui_out),
        "BLOODSTREAM_E2E_DEFAULTS_SUITE": suite,
    })
    stdout_path = ctx.artifacts_dir / "app-stdout.log"
    stderr_path = ctx.artifacts_dir / "app-stderr.log"
    with stdout_path.open("wb") as stdout, stderr_path.open("wb") as stderr:
        proc = ctx.spawn([str(app), "--e2e", NAME], stdin=subprocess.DEVNULL, stdout=stdout,
                         stderr=stderr, env=env, cwd=ctx.repo_root)
        cleanup_state["process"] = proc
        done = ui_out / "e2e-done.json"
        deadline = time.monotonic() + 30
        while time.monotonic() < deadline and proc.poll() is None:
            time.sleep(0.1)
        if proc.poll() is None:
            runner.fail("settings UI driver exits within timeout")
            cleanup_process()
        else:
            runner.check("settings UI driver exits successfully", proc.returncode == 0)

    report_path = ui_out / "report.json"
    report = None
    if report_path.is_file():
        shutil.copy2(report_path, ctx.artifacts_dir / "ui-report.json")
        try:
            report = json.loads(report_path.read_text(encoding="utf-8"))
        except json.JSONDecodeError:
            report = None
    runner.check("settings UI driver wrote a passing report",
                 isinstance(report, dict) and report.get("scenario") == NAME and report.get("passed") is True)
    data_file = data_dir / "launcher-preferences.json"
    runner.check("settings preferences use only the disposable data directory", data_file.is_file() and data_file.parent == data_dir)
    cleanup_process()
    cleanup_suite()
    runner.check("isolated defaults suite removed with no plist residue",
                 not suite_plist.exists() and _defaults_domain_absent(suite))
    runner.check("product defaults domain unchanged",
                 real_defaults_before is not None and _defaults_export("com.bloodstream.app") == real_defaults_before)
    runner.check("app process group has no remaining processes",
                 cleanup_state["process"] is not None and not _process_group_alive(cleanup_state["process"].pid))


def _defaults_export(domain: str) -> str | None:
    try:
        result = subprocess.run(["/usr/bin/defaults", "export", domain, "-"], capture_output=True,
                                text=True, timeout=10)
        return result.stdout if result.returncode == 0 else None
    except Exception:
        return None
