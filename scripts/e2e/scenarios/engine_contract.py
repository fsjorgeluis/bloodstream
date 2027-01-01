"""Engine headless E2E scenario: real release engine over stdio JSON-RPC."""

from __future__ import annotations

import json
import os
import select
import shutil
import sqlite3
import stat
import subprocess
import time
from pathlib import Path
from typing import Optional

from ..harness import RunContext

NAME = "engine-contract"
DESCRIPTION = "Real release engine over stdio JSON-RPC: contract, errors, concurrency, persistence, fixture seam"


class ProtocolViolation(RuntimeError):
    pass


class EngineSession:
    def __init__(self, ctx: RunContext, binary: Path, env: dict[str, str], log_path: Path, transcript: list[str]):
        self.ctx = ctx
        self.binary = binary
        self.env = env
        self.log_path = log_path
        self.transcript = transcript
        self._log_handle = log_path.open("ab")
        # Spawn with explicit pipes so stdout stays protocol-only and stderr is captured.
        self.proc = ctx.spawn(
            [binary],
            stdin=subprocess.PIPE,
            stdout=subprocess.PIPE,
            stderr=self._log_handle,
            env=env,
        )
        self._stdout_fd = self.proc.stdout.fileno()
        os.set_blocking(self._stdout_fd, False)
        self._buffer = b""
        self._pending: dict[Optional[int], object] = {}
        self._next_id = 1
        self._closed = False
        self.protocol_errors: list[str] = []
        self._invalid_log = ctx.artifacts_dir / "engine-invalid-stdout.log"

    def _write(self, line: str) -> None:
        if self.proc.poll() is not None:
            raise ProtocolViolation(f"engine exited before write (status {self.proc.returncode})")
        assert self.proc.stdin is not None
        self.proc.stdin.write((line + "\n").encode("utf-8"))
        self.proc.stdin.flush()

    def send(self, method: str, params: Optional[dict] = None, *, rid: Optional[int] = None) -> Optional[int]:
        if rid is None:
            rid = self._next_id
            self._next_id += 1
        payload: dict = {"jsonrpc": "2.0", "id": rid, "method": method}
        if params is not None:
            payload["params"] = params
        self._write(json.dumps(payload, separators=(",", ":")))
        return rid

    def send_raw(self, line: str) -> None:
        self._write(line)

    def _record_invalid(self, text: str, reason: str) -> None:
        entry = f"{reason}: {text!r}\n"
        self.protocol_errors.append(entry)
        try:
            with self._invalid_log.open("a", encoding="utf-8") as handle:
                handle.write(entry)
        except OSError:
            pass

    def _handle_line(self, raw: bytes, *, raise_on_invalid: bool) -> Optional[dict]:
        if raw.endswith(b"\r"):
            raw = raw[:-1]
        try:
            text = raw.decode("utf-8", "strict")
        except UnicodeDecodeError as exc:
            text = raw.decode("utf-8", "replace")
            self.transcript.append(text)
            reason = f"stdout line is not UTF-8: {exc}"
            self._record_invalid(text, reason)
            if raise_on_invalid:
                raise ProtocolViolation(reason) from exc
            return None
        if not text.strip():
            return None
        self.transcript.append(text)
        try:
            message = json.loads(text)
        except json.JSONDecodeError as exc:
            reason = f"stdout line is not JSON: {text!r} ({exc})"
            self._record_invalid(text, reason)
            if raise_on_invalid:
                raise ProtocolViolation(reason) from exc
            return None
        error = self._message_error(message, text)
        if error is not None:
            self._record_invalid(text, error)
            if raise_on_invalid:
                raise ProtocolViolation(error)
            return None
        return message

    def _read_line(self, timeout: float) -> dict:
        deadline = time.monotonic() + timeout
        while True:
            if b"\n" in self._buffer:
                raw, self._buffer = self._buffer.split(b"\n", 1)
                message = self._handle_line(raw, raise_on_invalid=True)
                if message is not None:
                    return message
                continue
            remaining = deadline - time.monotonic()
            if remaining <= 0:
                raise ProtocolViolation("timed out waiting for engine stdout line")
            ready, _, _ = select.select([self._stdout_fd], [], [], remaining)
            if not ready:
                raise ProtocolViolation("timed out waiting for engine stdout line")
            chunk = os.read(self._stdout_fd, 65536)
            if not chunk:
                status = self.proc.poll()
                raise ProtocolViolation(f"engine stdout closed (status {status})")
            self._buffer += chunk

    def _drain_until_eof(self, timeout: float) -> bool:
        deadline = time.monotonic() + timeout
        while True:
            while b"\n" in self._buffer:
                raw, self._buffer = self._buffer.split(b"\n", 1)
                self._handle_line(raw, raise_on_invalid=False)
            remaining = deadline - time.monotonic()
            if remaining <= 0:
                return False
            try:
                ready, _, _ = select.select([self._stdout_fd], [], [], min(remaining, 0.05))
            except (OSError, ValueError):
                return False
            if not ready:
                time.sleep(0.005)
                continue
            try:
                chunk = os.read(self._stdout_fd, 65536)
            except BlockingIOError:
                continue
            except OSError:
                return False
            if not chunk:
                if self._buffer:
                    raw = self._buffer
                    self._buffer = b""
                    self._handle_line(raw, raise_on_invalid=False)
                return True
            self._buffer += chunk

    @staticmethod
    def _message_error(message, text: str) -> Optional[str]:
        if not isinstance(message, dict):
            return f"stdout message is not an object: {text!r}"
        if message.get("jsonrpc") != "2.0":
            return f"stdout message is not JSON-RPC 2.0: {text!r}"
        if "id" not in message:
            return f"stdout message has no id: {text!r}"
        if ("result" in message) == ("error" in message):
            return f"stdout message must contain exactly one of result/error: {text!r}"
        if "error" in message:
            error = message["error"]
            if not isinstance(error, dict) or not isinstance(error.get("code"), int) or not isinstance(error.get("message"), str):
                return f"malformed JSON-RPC error: {text!r}"
        return None

    def response_for(self, rid: Optional[int], timeout: float = 5.0) -> dict:
        if rid in self._pending:
            return self._pending.pop(rid)  # type: ignore[return-value]
        deadline = time.monotonic() + timeout
        while True:
            remaining = deadline - time.monotonic()
            if remaining <= 0:
                raise ProtocolViolation(f"timed out waiting for response id {rid}")
            message = self._read_line(remaining)
            if message.get("id") == rid:
                return message
            key = message.get("id")
            if key in self._pending:
                raise ProtocolViolation(f"duplicate response id {key}")
            self._pending[key] = message

    def request(self, method: str, params: Optional[dict] = None, timeout: float = 5.0) -> dict:
        rid = self.send(method, params)
        return self.response_for(rid, timeout=timeout)

    def request_raw(self, line: str, expected_id: Optional[int], timeout: float = 5.0) -> dict:
        self.send_raw(line)
        return self.response_for(expected_id, timeout=timeout)

    def close(self, kill: bool = False) -> None:
        if self._closed:
            return
        self._closed = True
        try:
            if kill:
                if self.proc.poll() is None:
                    self.proc.kill()
                try:
                    self.proc.wait(timeout=2)
                except Exception:
                    pass
                self._drain_until_eof(2.0)
            else:
                if self.proc.stdin is not None:
                    try:
                        self.proc.stdin.close()
                    except OSError:
                        pass
                self._drain_until_eof(5.0)
                if self.proc.poll() is None:
                    try:
                        self.proc.wait(timeout=2)
                    except Exception:
                        self.proc.terminate()
                        try:
                            self.proc.wait(timeout=2)
                        except Exception:
                            self.proc.kill()
                self._drain_until_eof(0.5)
        finally:
            self._log_handle.close()


def _build_engine(ctx: RunContext) -> Path:
    binary = ctx.repo_root / ".build" / "product" / "engine" / "bloodstream-engine"
    if ctx.no_build:
        ctx.runner.check("release engine binary exists (--no-build)", binary.is_file() and os.access(binary, os.X_OK))
        return binary
    blood = shutil.which("blood") or "blood"
    binary.parent.mkdir(parents=True, exist_ok=True)
    result = ctx.run_capture(
        [blood, "build", "bloodstream_engine.app.main", "--release", "-o", str(binary)],
        cwd=ctx.repo_root / "engine",
    )
    if result.stdout.strip():
        ctx.runner.note(result.stdout.strip().splitlines()[-1])
    ctx.runner.check("release engine built", binary.is_file() and os.access(binary, os.X_OK))
    return binary


def _assert(condition: bool, message: str) -> None:
    if not condition:
        raise AssertionError(message)


def _start_session(ctx: RunContext, binary: Path, env: dict[str, str], artifact_log: Path, transcript: list[str]) -> EngineSession:
    with artifact_log.open("a", encoding="utf-8") as handle:
        handle.write("\n===== engine start =====\n")
    return EngineSession(ctx, binary, env, artifact_log, transcript)


def run(ctx: RunContext) -> None:
    runner = ctx.runner
    versions = json.loads((ctx.repo_root / "versions.json").read_text(encoding="utf-8"))
    product_version = versions["product"]
    blood_version = versions["blood"]

    binary = _build_engine(ctx)
    if not (binary.is_file() and os.access(binary, os.X_OK)):
        return

    data_dir = ctx.work_dir / "data"
    data_dir.mkdir(parents=True, exist_ok=True)
    base_env = os.environ.copy()
    base_env["BLOODSTREAM_DATA_DIR"] = str(data_dir)
    base_env.pop("BLOODSTREAM_E2E_APP_DIRS", None)
    engine_log = ctx.artifacts_dir / "engine.log"
    stdout_transcript: list[str] = []

    session = _start_session(ctx, binary, base_env, engine_log, stdout_transcript)
    try:
        hello = session.request(
            "system.hello",
            {"protocol": 1, "shellVersion": product_version},
        )
        runner.check(
            "handshake returns engine and Blood versions",
            hello.get("result") == {
                "protocol": 1,
                "engineVersion": product_version,
                "bloodVersion": blood_version,
            },
        )
        ping = session.request("system.ping")
        runner.check("system.ping returns empty result", ping.get("result") == {})

        empty = session.request("query", {"text": "   "})
        runner.check("whitespace query returns empty items", empty.get("result") == {"items": []})

        term = session.request("query", {"text": "term"})
        term_items = term.get("result", {}).get("items", [])
        term_item = next((item for item in term_items if item.get("kind") == "app" and item.get("title") == "Terminal"), None)
        runner.check("term query returns an app-shaped Terminal item", term_item is not None and _app_item_shape_ok(term_item))
        if term_item is not None:
            runner.check("Terminal item id is app:<absolute path>", term_item.get("id") == f"app:{term_item.get('path')}" and term_item.get("path", "").startswith("/"))
            runner.check("Terminal item actions/default action are open", term_item.get("actions") == ["open"] and term_item.get("defaultAction") == "open")

        calc = session.request("query", {"text": "2+2"})
        calc_items = calc.get("result", {}).get("items", [])
        calc_first = calc_items[0] if calc_items else None
        runner.check(
            "calculator 2+2 returns leading canonical calculator item",
            calc_first is not None
            and calc_first.get("id") == "calc:2+2"
            and calc_first.get("kind") == "calculator"
            and calc_first.get("status") == "ok"
            and calc_first.get("title") == "4"
            and calc_first.get("subtitle") == "2+2"
            and calc_first.get("path") == ""
            and calc_first.get("score") == 0
            and calc_first.get("actions") == ["copy"]
            and calc_first.get("defaultAction") == "copy"
            and calc_first.get("copyValue") == "4",
        )
        calc_error = session.request("query", {"text": "1/0"})
        error_items = calc_error.get("result", {}).get("items", [])
        error_first = error_items[0] if error_items else None
        runner.check(
            "calculator 1/0 returns clean calculator error item without copyValue",
            error_first is not None
            and error_first.get("kind") == "calculator"
            and error_first.get("status") == "error"
            and error_first.get("id") == "calc:error:1/0"
            and error_first.get("actions") == []
            and error_first.get("defaultAction") == ""
            and "copyValue" not in error_first,
        )

        # Malformed / unknown / invalid-params requests must produce standard errors and keep the engine alive.
        parse_error = session.request_raw("not json", None)
        runner.check(
            "malformed JSON returns parse error with null id",
            parse_error.get("id") is None
            and parse_error.get("error") == {"code": -32700, "message": "Parse error"},
        )
        unknown_ext = session.request("extension.run", {})
        runner.check(
            "unknown extension.run method returns -32601",
            unknown_ext.get("error") == {"code": -32601, "message": "Method not found"},
        )
        unknown_ai = session.request("ai.ask", {})
        runner.check(
            "unknown ai.ask method returns -32601",
            unknown_ai.get("error") == {"code": -32601, "message": "Method not found"},
        )
        bad_params = session.request("query", {})
        runner.check(
            "query with missing params returns -32602 Invalid params",
            bad_params.get("error") == {"code": -32602, "message": "Invalid params"},
        )
        reveal = session.request("action.run", {"id": app_id_for(term_item), "action": "reveal"})
        runner.check(
            "action.run reveal returns -32602 Invalid params",
            reveal.get("error") == {"code": -32602, "message": "Invalid params"},
        )
        alive = session.request("system.ping")
        runner.check("engine stays alive after malformed and error requests", alive.get("result") == {})

        # Concurrent burst must correlate every response id without duplicates.
        burst_ids = list(range(100, 132))
        for rid in burst_ids:
            if rid % 2 == 0:
                session.send("query", {"text": "term"}, rid=rid)
            else:
                session.send("system.ping", {}, rid=rid)
        seen: dict[int, dict] = {}
        deadline = time.monotonic() + 10
        while len(seen) < len(burst_ids) and time.monotonic() < deadline:
            remaining = max(0.1, deadline - time.monotonic())
            message = session._read_line(remaining)
            rid = message.get("id")
            if rid not in burst_ids or rid in seen:
                raise ProtocolViolation(f"unexpected or duplicate burst response id {rid}")
            seen[rid] = message
        runner.check(
            "32 concurrent mixed requests correlate all ids without duplicates",
            len(seen) == len(burst_ids) and all(rid in seen for rid in burst_ids),
        )
        query_burst_ok = all(
            isinstance(seen[rid].get("result", {}).get("items"), list)
            and all(item.get("kind") == "app" for item in seen[rid]["result"]["items"])
            for rid in burst_ids
            if rid % 2 == 0
        )
        ping_burst_ok = all(seen[rid].get("result") == {} for rid in burst_ids if rid % 2 == 1)
        runner.check("burst query and ping results have expected shapes", query_burst_ok and ping_burst_ok)

        if term_item is not None:
            app_id = term_item["id"]
            app_path = term_item["path"]
            opened = session.request("action.run", {"id": app_id, "action": "open"})
            runner.check(
                "action.run open returns expected open effect",
                opened.get("result") == {"effect": {"kind": "open", "value": app_path}},
            )
        else:
            runner.check("action.run open returns expected open effect", False)
            app_id = ""
            app_path = ""

        # Fixture scan-root seam: create a temp Fixture.app, verify default session does not see it.
        fixture_root = ctx.work_dir / "fixture-root"
        fixture_app = fixture_root / "Fixture.app"
        (fixture_app / "Contents").mkdir(parents=True, exist_ok=True)
        (fixture_app / "Contents" / "Info.plist").write_text(
            "<?xml version=\"1.0\"?><plist><dict><key>CFBundleExecutable</key><string>Fixture</string><key>CFBundleIdentifier</key><string>dev.bloodstream.e2e.fixture</string></dict></plist>",
            encoding="utf-8",
        )
        default_fixture = session.request("query", {"text": "fixture"})
        default_items = default_fixture.get("result", {}).get("items", [])
        runner.check(
            "temp Fixture.app is absent without test-only scan override",
            all(item.get("path") != str(fixture_app.resolve()) for item in default_items),
        )

        # Kill -9 drill: restart with the same data directory and verify persistence.
        runner.check("engine pid is running before kill", session.proc.poll() is None)
        session.close(kill=True)
        time.sleep(0.1)

        restarted = _start_session(ctx, binary, base_env, engine_log, stdout_transcript)
        try:
            hello2 = restarted.request("system.hello", {"protocol": 1, "shellVersion": product_version})
            runner.check(
                "restarted engine handshake succeeds",
                hello2.get("result") == {"protocol": 1, "engineVersion": product_version, "bloodVersion": blood_version},
            )
            query_after = restarted.request("query", {"text": "term"})
            after_items = query_after.get("result", {}).get("items", [])
            runner.check(
                "restarted engine answers query from fresh data dir",
                any(item.get("kind") == "app" and item.get("title") == "Terminal" for item in after_items),
            )
            default_fixture = restarted.request("query", {"text": "fixture"})
            runner.check(
                "temp Fixture.app is absent from default roots after restart",
                all(
                    item.get("path") != str(fixture_app.resolve())
                    for item in default_fixture.get("result", {}).get("items", [])
                ),
            )
        finally:
            restarted.close()

        fixture_session = _start_session(
            ctx,
            binary,
            {**base_env, "BLOODSTREAM_E2E_APP_DIRS": str(fixture_root)},
            engine_log,
            stdout_transcript,
        )
        try:
            fixture_hello = fixture_session.request("system.hello", {"protocol": 1, "shellVersion": product_version})
            runner.check(
                "fixture-override engine handshake succeeds",
                fixture_hello.get("result", {}).get("engineVersion") == product_version,
            )
            fixture_query = fixture_session.request("query", {"text": "fixture"})
            fixture_items = fixture_query.get("result", {}).get("items", [])
            fixture_item = next((item for item in fixture_items if item.get("kind") == "app" and item.get("title") == "Fixture"), None)
            runner.check(
                "test-only BLOODSTREAM_E2E_APP_DIRS discovers temp Fixture.app",
                fixture_item is not None
                and fixture_item.get("id") == f"app:{fixture_app.resolve()}"
                and _app_item_shape_ok(fixture_item),
            )
        finally:
            fixture_session.close()

        # Database/schema/permission checks after restart.
        db_path = data_dir / "bloodstream.db"
        runner.check("product database exists after restart", db_path.is_file())
        if db_path.is_file():
            dir_mode = stat.S_IMODE(data_dir.stat().st_mode)
            file_mode = stat.S_IMODE(db_path.stat().st_mode)
            runner.check("data dir is 0700 and database is 0600", dir_mode == 0o700 and file_mode == 0o600)
            conn = sqlite3.connect(f"file:{db_path}?mode=ro", uri=True)
            try:
                schema = conn.execute("SELECT value FROM meta WHERE key = 'schema_version'").fetchone()
                tables = [row[0] for row in conn.execute(
                    "SELECT name FROM sqlite_master WHERE type='table' AND name NOT LIKE 'sqlite_%' ORDER BY name"
                )]
                usage_rows = conn.execute("SELECT item_id, count FROM usage ORDER BY item_id").fetchall()
            finally:
                conn.close()
            runner.check("schema_version is 1", schema is not None and schema[0] == "1")
            runner.check("product tables are meta and usage", tables == ["meta", "usage"] or sorted(tables) == ["meta", "usage"])
            runner.check(
                "usage row survives kill -9 restart with count 1",
                len(usage_rows) == 1 and usage_rows[0][0] == (term_item["id"] if term_item else "") and usage_rows[0][1] == 1,
            )
            state = {
                "dataDir": str(data_dir),
                "dataDirMode": oct(dir_mode),
                "database": str(db_path),
                "databaseMode": oct(file_mode),
                "schemaVersion": schema[0] if schema else None,
                "tables": tables,
                "usage": [{"itemId": row[0], "count": row[1]} for row in usage_rows],
            }
            (ctx.artifacts_dir / "state.json").write_text(json.dumps(state, indent=2, sort_keys=True) + "\n", encoding="utf-8")

        stdout_valid = bool(stdout_transcript) and all(
            _is_jsonrpc_line(line) for line in stdout_transcript
        ) and all("engine:" not in line.lower() for line in stdout_transcript)
        runner.check("stdout contained valid JSON-RPC responses only", stdout_valid)
        stderr_text = engine_log.read_text(encoding="utf-8", errors="replace") if engine_log.exists() else ""
        runner.check("stderr contains engine diagnostics", "engine" in stderr_text.lower() and "bloodstream-engine" in stderr_text)
        (ctx.artifacts_dir / "engine-stdout.log").write_text("\n".join(stdout_transcript) + "\n", encoding="utf-8")
    finally:
        session.close()
        for proc in ctx._children:
            if proc.poll() is None:
                ctx.stop_process(proc)


def app_id_for(item: Optional[dict]) -> str:
    if item is not None and item.get("id"):
        return str(item["id"])
    return "app:/System/Applications/Utilities/Terminal.app"


def _is_jsonrpc_line(line: str) -> bool:
    try:
        message = json.loads(line)
    except json.JSONDecodeError:
        return False
    return (
        isinstance(message, dict)
        and message.get("jsonrpc") == "2.0"
        and "id" in message
        and (("result" in message) ^ ("error" in message))
    )


def _app_item_shape_ok(item: dict) -> bool:
    required = ("id", "kind", "title", "subtitle", "path", "score", "actions", "defaultAction")
    if any(key not in item for key in required):
        return False
    if "icon" in item:
        return False
    return (
        item.get("kind") == "app"
        and item.get("id") == f"app:{item.get('path')}"
        and isinstance(item.get("path"), str)
        and item.get("path", "").startswith("/")
        and isinstance(item.get("score"), (int, float))
        and item.get("actions") == ["open"]
        and item.get("defaultAction") == "open"
    )
