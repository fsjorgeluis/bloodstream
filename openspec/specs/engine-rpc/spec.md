# engine-rpc Specification

## Purpose
Defines the local sidecar contract between the Swift shell and the Blood engine: process lifecycle, JSON-RPC framing, handshake, concurrent dispatch with out-of-order responses, restart behavior, and performance expectations.

## Requirements

### Requirement: Sidecar startup and protocol handshake
The shell SHALL launch the Blood engine as a child process and exchange JSON-RPC 2.0 messages with one UTF-8 JSON object per line over stdin/stdout. The first request MUST be `system.hello` with the shell's protocol version, and the engine MUST reply with the protocol version, engine version, and Blood version. The shell MUST validate the major protocol version and show a visible error if the engine is unavailable, incompatible, or the handshake fails.

#### Scenario: Successful startup handshake
- **WHEN** the shell launches the engine and sends `system.hello` with a matching major protocol version
- **THEN** the engine replies with matching protocol version, engine version, and Blood version, and querying can proceed

#### Scenario: Protocol mismatch
- **WHEN** the engine replies with a different major protocol version or the engine cannot start
- **THEN** the shell shows a visible error and does not present a misleading working state

### Requirement: Protocol methods for the walking skeleton
The engine SHALL support `system.hello`, `system.ping`, `query`, and `action.run` over JSON-RPC 2.0. Requests MUST carry an `id` and every response MUST preserve that `id`. Unknown methods MUST return `-32601`; invalid params MUST return `-32602`; application failures MUST use codes in `-32000..-32099`.

#### Scenario: Ping
- **WHEN** the shell sends `system.ping`
- **THEN** the engine replies with a success result and the same request id

#### Scenario: Query
- **WHEN** the shell sends `query` with `{text, limit?}`
- **THEN** the engine replies with `{items:[...]}` using the same request id

#### Scenario: Action request
- **WHEN** the shell sends `action.run` with `{id, action}`
- **THEN** the engine replies with `{effect:{kind, value}}` using the same request id

#### Scenario: Unknown method or invalid params
- **WHEN** the shell sends a request with an unknown method or invalid params
- **THEN** the engine replies with a JSON-RPC error `-32601` or `-32602` respectively and keeps running

### Requirement: stdout and stderr separation
The engine SHALL write only valid JSON-RPC messages to stdout and MUST write diagnostics, warnings, and logs exclusively to stderr. The shell MUST NOT mix stderr output into protocol parsing.

#### Scenario: Logs do not corrupt the protocol
- **WHEN** the engine emits diagnostic logs while handling requests
- **THEN** stdout remains parseable NDJSON with only JSON-RPC messages and the logs are available on stderr

### Requirement: Concurrent requests and explicit out-of-order responses
The shell SHALL support multiple in-flight requests correlated by `id`. The engine SHALL dispatch requests concurrently so a slow request does not block a later request, and responses MAY arrive out of order. A deterministic contract test MUST prove that a later fast request can be answered before an earlier slow request while both responses remain correctly correlated. The shell MUST resolve each response to its own pending request and discard stale query results.

#### Scenario: Out-of-order response correlation
- **WHEN** the engine receives a slow request with id 1 followed by a fast request with id 2
- **THEN** the response for id 2 can arrive before the response for id 1 and both are delivered to the correct callers

#### Scenario: Concurrent burst without stalls
- **WHEN** the shell sends a burst of concurrent `system.ping` and `query` requests
- **THEN** all requests eventually receive their matching responses and no request stalls the RPC loop

### Requirement: Engine restart with state continuity
If the engine process exits unexpectedly, the shell SHALL relaunch it automatically with a bounded backoff, repeat the `system.hello` handshake, and resume serving queries without restarting the app. Persisted state MUST survive engine and app restarts. Repeated launch failures MUST NOT create a tight restart loop and MUST be visible to the user.

#### Scenario: Forced engine kill
- **WHEN** the engine process is killed with `kill -9` while the app is running
- **THEN** the shell relaunches it, completes the handshake, and a new query succeeds without restarting the app

#### Scenario: Persisted state survives restart
- **WHEN** the engine is killed and relaunched after a valid app launch was recorded in SQLite
- **THEN** the usage record is still present after the restart

#### Scenario: Repeated crash does not spin
- **WHEN** the engine exits immediately several times in a row
- **THEN** the shell backs off between restart attempts and surfaces the failure instead of spinning unboundedly

### Requirement: Performance and reliability budget
In a release build on the reference machine, `system.ping` round-trip latency SHALL be ≤ 2 ms p95, the engine SHALL be ready for `system.hello` ≤ 150 ms after launch, and total idle memory for shell plus engine SHALL be ≤ 80 MB with average idle CPU < 1%. A 1-hour continuous scripted-query soak MUST complete with 0 crashes and no RPC stalls.

#### Scenario: RPC round-trip benchmark
- **WHEN** the benchmark sends N=100 `system.ping` requests in a release build
- **THEN** round-trip p95 is ≤ 2 ms and the result is recorded with machine, macOS, and Blood versions

#### Scenario: Cold start budget
- **WHEN** the app launches the engine from cold
- **THEN** the engine completes `system.hello` within 150 ms and the first panel frame appears within 500 ms

#### Scenario: Idle resource budget
- **WHEN** the app has been idle after a handshake for the measured window
- **THEN** total RSS for shell plus engine is ≤ 80 MB and average idle CPU is < 1%

#### Scenario: One-hour soak
- **WHEN** the soak script drives continuous queries for 1 hour
- **THEN** the engine and shell complete with 0 crashes, 0 unhandled protocol errors, and no RPC loop stalls

### Requirement: Extension command execution over RPC
The engine SHALL support the `extension.run` method with params `{extensionId, commandId}`. On success it SHALL return `{view?, effects}` where `effects` is an ordered list of `{kind, value}` objects produced by the command and `view` is an optional declarative view: `{type:"toast", text}`, `{type:"text", text}`, or `{type:"list", items:[{id, title, subtitle?}]}`. The engine MUST preserve request ids, and unknown or invalid params MUST use `-32602`. Unknown extension ids or command ids MUST return application error `EXT_NOT_FOUND` with code `-32013`; permission denial MUST use `EXT_PERMISSION_DENIED` (`-32010`), uncaught script errors `EXT_SCRIPT_ERROR` (`-32011`), and limit/deadline failures `EXT_LIMIT_EXCEEDED` (`-32012`). Extension storage (SQLite) failures MUST return `-32603` `Internal error` (matching `action.run` storage failures), with no partial effects and regardless of whether the script attempted to catch the host error. Extension execution MUST be dispatched concurrently so a slow or infinite-looping extension request does not prevent concurrent `system.ping` or `query` requests from being answered, and the engine MUST remain alive after extension failures.

#### Scenario: Run an extension command
- **WHEN** the shell sends `extension.run` with a valid `extensionId` and `commandId`
- **THEN** the engine replies with the same request id and a result containing the ordered effects and optional declarative view

#### Scenario: Unknown extension or command
- **WHEN** the shell sends `extension.run` for an unknown extension id or command id
- **THEN** the engine replies with `EXT_NOT_FOUND` (`-32013`) and keeps running

#### Scenario: Invalid params
- **WHEN** the shell sends `extension.run` without `extensionId` or `commandId`
- **THEN** the engine replies with `-32602` and keeps running

#### Scenario: Extension errors use application codes
- **WHEN** an extension run is denied a permission, raises a script error, or exceeds a limit
- **THEN** the engine replies with `EXT_PERMISSION_DENIED` (`-32010`), `EXT_SCRIPT_ERROR` (`-32011`), or `EXT_LIMIT_EXCEEDED` (`-32012`) respectively

#### Scenario: Storage failure returns an internal error
- **WHEN** an extension calling `bs.storage.get` or `bs.storage.set` encounters a storage backend failure, including when Lua wraps the call in `pcall`
- **THEN** the engine replies with `-32603` `Internal error`, returns no partial effects, and discards the VM

#### Scenario: Extension runs do not stall other RPC requests
- **WHEN** the shell has an in-flight `extension.run` for an infinite-loop fixture and sends a `system.ping` or `query`
- **THEN** the ping or query is answered while the extension run is bounded and cut by its limits

#### Scenario: Engine survives extension failure
- **WHEN** an extension run fails with a permission, script, or limit error
- **THEN** the engine remains alive and subsequent `query`, `extension.run`, and `system.ping` requests succeed
