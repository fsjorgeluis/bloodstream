"""UI headless E2E scenario: real signed release app with the in-app driver."""

from __future__ import annotations

import json
import os
import shutil
import signal
import sqlite3
import stat
import subprocess
import time
import uuid
from pathlib import Path
from typing import Optional

from ..harness import CommandError, RunContext

NAME = "ui-panel"
DESCRIPTION = "Real signed app UI driver (panel query/calculator/navigation/fixture open/copy/hide); local GUI session only"

LSREGISTER = "/System/Library/Frameworks/CoreServices.framework/Frameworks/LaunchServices.framework/Support/lsregister"
LIMMITATIONS = (
    "Controller/model-driven UI verification; not pointer/keyboard automation and no Accessibility TCC. "
    "Requires a logged-in macOS GUI session; screenshots are best-effort evidence."
)


def run(ctx: RunContext) -> None:
    runner = ctx.runner
    runner.note(f"note: {LIMMITATIONS}")

    gui_ok = _gui_session_available()
    if not runner.check("logged-in macOS GUI session available", gui_ok):
        runner.note("UI E2E requires a logged-in Aqua session; use `scripts/e2e.sh run engine-contract` otherwise")
        return

    app_executable = ctx.repo_root / "dist" / "Bloodstream.app" / "Contents" / "MacOS" / "Bloodstream"
    if not ctx.no_build:
        result = ctx.run_capture(
            [str(ctx.repo_root / "scripts" / "build_run.sh"), "--no-open"],
            cwd=ctx.repo_root,
            timeout=300,
        )
        if result.stdout.strip():
            runner.note(result.stdout.strip().splitlines()[-1])
    runner.check(
        "signed release app executable exists",
        app_executable.is_file() and os.access(app_executable, os.X_OK) and (ctx.repo_root / "dist" / "Bloodstream.app" / "Contents" / "Info.plist").is_file(),
    )
    if not app_executable.is_file():
        return

    work = ctx.work_dir
    data_dir = work / "data"
    data_dir.mkdir(parents=True, exist_ok=True)
    fixture_root = work / "fixture-root"
    fixture_root.mkdir(parents=True, exist_ok=True)
    fixture_app = fixture_root / "Fixture.app"
    fixture_marker = work / "fixture-launched.txt"
    suite_name = f"com.bloodstream.e2e.{uuid.uuid4().hex}"
    fixture_bundle_id = f"dev.bloodstream.e2e.fixture.{suite_name.rsplit('.', 1)[-1]}"
    suite_plist = Path.home() / "Library" / "Preferences" / f"{suite_name}.plist"
    ui_out = work / "ui-out"
    ui_out.mkdir(parents=True, exist_ok=True)

    real_defaults_before = _defaults_export("com.bloodstream.app")
    clipboard_before = _clipboard_text()

    cleanup_state = {"fixture": False, "suite": False, "engine_pids": set()}
    clipboard_state = {"driver_restored": False, "done": False}

    def cleanup_clipboard_fallback() -> None:
        if clipboard_state["done"]:
            return
        clipboard_state["done"] = True
        if clipboard_state["driver_restored"]:
            return
        current = _clipboard_text()
        if current != clipboard_before:
            # Forced-exit fallback: text-only in-memory snapshot kept by the host.
            _set_clipboard_text(clipboard_before)

    def cleanup_fixture() -> None:
        if cleanup_state["fixture"]:
            return
        cleanup_state["fixture"] = True
        if fixture_app.exists():
            subprocess.run([LSREGISTER, "-u", str(fixture_app)], capture_output=True, timeout=10)
        shutil.rmtree(fixture_root, ignore_errors=True)

    def cleanup_suite() -> None:
        if cleanup_state["suite"]:
            return
        cleanup_state["suite"] = True
        subprocess.run(["/usr/bin/defaults", "delete", suite_name], capture_output=True, timeout=10)
        if suite_plist.exists():
            suite_plist.unlink()
        for candidate in (suite_plist.with_name(suite_plist.name + ".lock"),):
            if candidate.exists():
                candidate.unlink()

    def cleanup_engine_pids() -> None:
        for pid in list(cleanup_state["engine_pids"]):
            if _pid_alive(pid):
                try:
                    os.kill(pid, signal.SIGTERM)
                except ProcessLookupError:
                    pass
        deadline = time.monotonic() + 1.5
        while time.monotonic() < deadline:
            if not any(_pid_alive(pid) for pid in cleanup_state["engine_pids"]):
                break
            time.sleep(0.05)
        for pid in list(cleanup_state["engine_pids"]):
            if _pid_alive(pid):
                try:
                    os.kill(pid, signal.SIGKILL)
                except ProcessLookupError:
                    pass

    ctx.add_cleanup(cleanup_fixture)
    ctx.add_cleanup(cleanup_suite)
    ctx.add_cleanup(cleanup_engine_pids)
    ctx.add_cleanup(cleanup_clipboard_fallback)

    try:
        _create_fixture_app(fixture_app, fixture_marker, fixture_bundle_id)
        runner.check(
            "disposable temp Fixture.app created outside persistent app roots",
            fixture_app.is_dir() and not str(fixture_app.resolve()).startswith(("/Applications/", str(Path.home() / "Applications") + "/")),
        )
    except CommandError as exc:
        runner.fail(f"disposable temp Fixture.app created outside persistent app roots ({exc})")
        return

    app_env = os.environ.copy()
    app_env.pop("BLOODSTREAM_BENCH_MODE", None)
    app_env.pop("BLOODSTREAM_BENCH_OUT", None)
    app_env["BLOODSTREAM_DATA_DIR"] = str(data_dir)
    app_env["BLOODSTREAM_E2E_OUT"] = str(ui_out)
    app_env["BLOODSTREAM_E2E_SCENARIO"] = NAME
    app_env["BLOODSTREAM_E2E_APP_DIRS"] = str(fixture_root)
    app_env["BLOODSTREAM_E2E_DEFAULTS_SUITE"] = suite_name
    app_env["BLOODSTREAM_E2E_FIXTURE_APP"] = str(fixture_app.resolve())
    app_env["BLOODSTREAM_E2E_FIXTURE_MARKER"] = str(fixture_marker)

    app_stdout_path = ctx.artifacts_dir / "app-stdout.log"
    app_stderr_path = ctx.artifacts_dir / "app-stderr.log"
    app_stdout = app_stdout_path.open("wb")
    app_stderr = app_stderr_path.open("wb")
    app_proc = None
    try:
        app_proc = ctx.spawn(
            [app_executable, "--e2e", NAME],
            stdin=subprocess.DEVNULL,
            stdout=app_stdout,
            stderr=app_stderr,
            env=app_env,
            cwd=ctx.repo_root,
        )
        runner.note(f"launched app pid {app_proc.pid} with isolated data/fixture/preferences")

        done_path = ui_out / "e2e-done.json"
        deadline = time.monotonic() + 40.0
        app_exited = False
        while time.monotonic() < deadline:
            _collect_engine_children(app_proc.pid, cleanup_state["engine_pids"])
            if app_proc.poll() is not None:
                app_exited = True
                break
            if done_path.exists():
                time.sleep(0.2)
                if app_proc.poll() is not None:
                    app_exited = True
                    break
            time.sleep(0.1)
        if not app_exited:
            runner.fail("UI driver finished within timeout")
            ctx.stop_process(app_proc)
            try:
                app_proc.wait(timeout=3)
            except Exception:
                pass
        else:
            runner.pass_("UI driver finished within timeout")
        try:
            app_proc.wait(timeout=10)
        except Exception:
            pass
        exit_status = app_proc.returncode if app_proc is not None else None
        runner.check("UI driver exited with status 0", app_exited and exit_status == 0)
    finally:
        app_stdout.close()
        app_stderr.close()
        if app_proc is not None:
            _collect_engine_children(app_proc.pid, cleanup_state["engine_pids"])

    # Copy driver reports/screenshots into the run artifacts. Partial reports stay for diagnostics.
    ui_report_path = ui_out / "report.json"
    done_path = ui_out / "e2e-done.json"
    copied_screenshots: list[str] = []
    if ui_report_path.is_file():
        shutil.copy2(ui_report_path, ctx.artifacts_dir / "ui-report-partial.json")
    if done_path.is_file():
        shutil.copy2(done_path, ctx.artifacts_dir / "ui-report.json")
    for png in sorted(ui_out.glob("*.png")):
        shutil.copy2(png, ctx.artifacts_dir / png.name)
        copied_screenshots.append(png.name)

    final_report = None
    if done_path.is_file():
        try:
            final_report = json.loads(done_path.read_text(encoding="utf-8"))
        except json.JSONDecodeError:
            final_report = None
    driver_report_ok = (
        isinstance(final_report, dict)
        and final_report.get("scenario") == NAME
        and isinstance(final_report.get("steps"), list)
        and isinstance(final_report.get("passed"), bool)
        and isinstance(final_report.get("finishedAt"), str)
    )
    runner.check("UI driver wrote valid final e2e-done.json", driver_report_ok)
    if driver_report_ok:
        for step in final_report["steps"]:
            runner.check(f"ui driver: {step.get('name', 'unnamed step')}", bool(step.get("passed")))
        driver_passed = bool(final_report.get("passed"))
        runner.check("UI driver report passed", driver_passed)
        clipboard_state["driver_restored"] = any(
            step.get("name") == "clipboard restored to pre-run value" and bool(step.get("passed"))
            for step in final_report["steps"]
        )
        runner.note(f"screenshots captured: {len(copied_screenshots)} (best-effort evidence)")
    else:
        runner.fail("UI driver report passed")
        if ui_report_path.is_file():
            runner.note(f"partial report kept at {ctx.artifacts_dir / 'ui-report-partial.json'}")
        runner.note("UI driver final e2e-done.json missing or malformed")

    # Host-side checks after the app exited.
    marker_seen = ctx.wait_until(
        lambda: fixture_marker.is_file() and "launched" in fixture_marker.read_text(encoding="utf-8", errors="replace"),
        timeout=5.0,
    )
    runner.check("fixture app was launched via real NSWorkspace open path (marker observed)", marker_seen)

    # Verify isolated engine/DB persistence from the real app.
    db_path = data_dir / "bloodstream.db"
    runner.check("isolated engine database exists", db_path.is_file())
    if db_path.is_file():
        mode = stat.S_IMODE(db_path.stat().st_mode)
        dir_mode = stat.S_IMODE(data_dir.stat().st_mode)
        conn = sqlite3.connect(f"file:{db_path}?mode=ro", uri=True)
        try:
            schema = conn.execute("SELECT value FROM meta WHERE key = 'schema_version'").fetchone()
            usage_rows = conn.execute("SELECT item_id, count FROM usage ORDER BY item_id").fetchall()
        finally:
            conn.close()
        expected_id = f"app:{fixture_app.resolve()}"
        runner.check(
            "isolated DB has schema 1, usage row for opened Fixture.app, 0700/0600 modes",
            schema is not None
            and schema[0] == "1"
            and len(usage_rows) == 1
            and usage_rows[0][0] == expected_id
            and usage_rows[0][1] == 1
            and dir_mode == 0o700
            and mode == 0o600,
        )

    # Cleanup the isolated fixture/suite before verifying residue-free workspace.
    cleanup_fixture()
    cleanup_suite()
    cleanup_engine_pids()

    engine_gone = all(not _pid_alive(pid) for pid in cleanup_state["engine_pids"])
    runner.check(
        "engine child process(es) observed and terminated after app exit",
        bool(cleanup_state["engine_pids"]) and engine_gone,
    )
    runner.check(
        "app process exited and no E2E app process remains",
        app_proc is not None and app_proc.poll() is not None and not _any_process_matching(str(app_executable)),
    )

    fixture_absent = not fixture_app.exists() and not Path("/Applications/Fixture.app").exists() and not (Path.home() / "Applications" / "Fixture.app").exists()
    runner.check("temp fixture app cleaned up; nothing installed in /Applications or ~/Applications", fixture_absent)

    real_defaults_after = _defaults_export("com.bloodstream.app")
    runner.check("real com.bloodstream.app defaults unchanged", real_defaults_before == real_defaults_after)
    runner.check("isolated defaults suite domain removed with no plist residue", not suite_plist.exists() and _defaults_domain_absent(suite_name))
    runner.check("temp fixture LaunchServices registration removed", not _launchservices_mentions(fixture_bundle_id, str(fixture_app)))

    cleanup_clipboard_fallback()
    clipboard_after = _clipboard_text()
    runner.check(
        "clipboard restored to pre-run value",
        clipboard_after == clipboard_before or clipboard_state["driver_restored"],
    )

    runner.note(f"screenshots: {', '.join(copied_screenshots) if copied_screenshots else 'none (screen capture unavailable)'}")


def _gui_session_available() -> bool:
    try:
        manager = subprocess.run(["/bin/launchctl", "managername"], capture_output=True, text=True, timeout=5).stdout.strip()
    except Exception:
        return False
    return manager == "Aqua"


def _create_fixture_app(fixture_app: Path, marker: Path, bundle_id: str) -> None:
    contents = fixture_app / "Contents"
    macos = contents / "MacOS"
    macos.mkdir(parents=True, exist_ok=True)
    source = fixture_app.parent / "fixture.c"
    escaped_marker = str(marker).replace("\\", "\\\\").replace('"', '\\"')
    plist = f"""<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
    <key>CFBundleDevelopmentRegion</key><string>en</string>
    <key>CFBundleDisplayName</key><string>Fixture</string>
    <key>CFBundleExecutable</key><string>Fixture</string>
    <key>CFBundleIdentifier</key><string>{bundle_id}</string>
    <key>CFBundleInfoDictionaryVersion</key><string>6.0</string>
    <key>CFBundleName</key><string>Fixture</string>
    <key>CFBundlePackageType</key><string>APPL</string>
    <key>CFBundleShortVersionString</key><string>1.0</string>
    <key>CFBundleVersion</key><string>1</string>
    <key>LSMinimumSystemVersion</key><string>15.0</string>
    <key>LSUIElement</key><true/>
</dict>
</plist>
"""
    (contents / "Info.plist").write_text(plist, encoding="utf-8")
    source.write_text(
        "#include <stdio.h>\n"
        "int main(void) {\n"
        f'    FILE *f = fopen("{escaped_marker}", "w");\n'
        '    if (f) { fputs("launched\\n", f); fclose(f); }\n'
        "    return 0;\n"
        "}\n",
        encoding="utf-8",
    )
    subprocess.run(["/usr/bin/cc", str(source), "-o", str(macos / "Fixture")], check=True, capture_output=True, text=True, timeout=60)
    (macos / "Fixture").chmod(0o755)
    result = subprocess.run(
        ["/usr/bin/codesign", "--force", "--deep", "-s", "-", str(fixture_app)],
        capture_output=True,
        text=True,
        timeout=30,
    )
    if result.returncode != 0:
        raise CommandError(["codesign", str(fixture_app)], result.returncode, result.stdout, result.stderr)


def _collect_engine_children(root_pid: int, output: set[int]) -> None:
    try:
        text = subprocess.run(["/bin/ps", "-axo", "pid=,ppid=,command="], capture_output=True, text=True, timeout=5).stdout
    except Exception:
        return
    children: dict[int, list[tuple[int, str]]] = {}
    for line in text.splitlines():
        parts = line.strip().split(None, 2)
        if len(parts) < 3:
            continue
        try:
            pid = int(parts[0])
            ppid = int(parts[1])
        except ValueError:
            continue
        children.setdefault(ppid, []).append((pid, parts[2]))
    stack = [root_pid]
    seen: set[int] = set()
    while stack:
        parent = stack.pop()
        for child_pid, command in children.get(parent, []):
            if child_pid in seen:
                continue
            seen.add(child_pid)
            if "bloodstream-engine" in command:
                output.add(child_pid)
            stack.append(child_pid)


def _pid_alive(pid: int) -> bool:
    if pid <= 0:
        return False
    try:
        result = subprocess.run(["/bin/ps", "-p", str(pid), "-o", "pid="], capture_output=True, text=True, timeout=5)
    except Exception:
        return False
    return result.returncode == 0 and bool(result.stdout.strip())


def _any_process_matching(needle: str) -> bool:
    try:
        text = subprocess.run(["/bin/ps", "-axo", "command="], capture_output=True, text=True, timeout=5).stdout
    except Exception:
        return False
    return any(needle in line for line in text.splitlines())


def _clipboard_text() -> Optional[str]:
    try:
        result = subprocess.run(["/usr/bin/pbpaste"], capture_output=True, text=True, timeout=5)
    except Exception:
        return None
    return result.stdout if result.returncode == 0 else None


def _set_clipboard_text(value: Optional[str]) -> None:
    try:
        subprocess.run(["/usr/bin/pbcopy"], input=value or "", text=True, timeout=5)
    except Exception:
        pass


def _defaults_export(domain: str) -> tuple[int, str]:
    result = subprocess.run(["/usr/bin/defaults", "export", domain, "-"], capture_output=True, text=True, timeout=10)
    return result.returncode, result.stdout


def _defaults_domain_absent(domain: str) -> bool:
    result = subprocess.run(["/usr/bin/defaults", "read", domain], capture_output=True, text=True, timeout=10)
    return result.returncode != 0


def _launchservices_mentions(bundle_id: str, path: str) -> bool:
    try:
        result = subprocess.run([LSREGISTER, "-dump"], capture_output=True, text=True, timeout=25)
    except Exception:
        return False
    output = result.stdout
    return bundle_id in output or path in output
