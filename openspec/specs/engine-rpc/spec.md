# engine-rpc Specification

## Purpose
Defines the local sidecar contract between the Swift shell and the Blood engine: process lifecycle, JSON-RPC framing, handshake, concurrent dispatch with out-of-order responses, restart behavior, and performance expectations.

## Requirements

### Requirement: Sidecar startup and protocol handshake
The shell SHALL launch the Blood engine as a child process from next to its own executable and exchange JSON-RPC 2.0 messages with one UTF-8 JSON object per line over stdin/stdout. The first request MUST be `system.hello` with the shell's protocol version, and the engine MUST reply with the protocol version, product engine version (`2026.1231.0-beta.0` for this slice), and Blood version (`0.0.30`). The shell MUST validate the major protocol version and show a visible error if the engine is unavailable, incompatible, or the handshake fails.

#### Scenario: Successful startup handshake
- **WHEN** the shell launches the engine and sends `system.hello` with a matching major protocol version
- **THEN** the engine replies with protocol `1`, engine version `2026.1231.0-beta.0`, and Blood version `0.0.30`, and querying can proceed

#### Scenario: Protocol mismatch
- **WHEN** the engine replies with a different major protocol version or the engine cannot start
- **THEN** the shell shows a visible error and does not present a misleading working state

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
In a release build of the product V1.1 bundle on the reference machine, `system.ping` round-trip latency SHALL be ≤ 2 ms p95, the engine SHALL be ready for `system.hello` ≤ 150 ms after launch, hotkey to visible panel ≤ 50 ms p95, keypress to updated results ≤ 16 ms p95, first panel frame ≤ 500 ms, and total idle memory for shell plus engine SHALL be ≤ 80 MB with average idle CPU < 1%. A 1-hour continuous scripted-query soak MUST complete with 0 crashes and no RPC stalls. All measurements MUST be recorded with machine, macOS, Blood version, build mode, and method.

#### Scenario: RPC round-trip benchmark
- **WHEN** the benchmark sends N=100 `system.ping` requests to the product engine in a release build
- **THEN** round-trip p95 is ≤ 2 ms and the result is recorded with machine, macOS, and Blood versions

#### Scenario: Cold start budget
- **WHEN** the product app launches the engine from cold
- **THEN** the engine completes `system.hello` within 150 ms and the first panel frame appears within 500 ms

#### Scenario: Idle resource budget
- **WHEN** the product app has been idle after a handshake for the measured window
- **THEN** total RSS for shell plus engine is ≤ 80 MB and average idle CPU is < 1%

#### Scenario: One-hour soak
- **WHEN** the soak script drives continuous queries against the product engine for 1 hour
- **THEN** the engine and shell complete with 0 crashes, 0 unhandled protocol errors, and no RPC loop stalls

### Requirement: Product RPC method surface
The product engine SHALL support exactly `system.hello`, `system.ping`, `query`, and `action.run` over JSON-RPC 2.0 in this slice. Requests MUST carry a numeric or string `id` and every response MUST preserve that `id`. Unknown methods, including `extension.run` and `ai.*`, MUST return `-32601`; invalid params MUST return `-32602`; parse errors MUST return `-32700`; invalid requests MUST return `-32600`; application failures MUST use codes in `-32000..-32099` (for example `-32001` `App not found`), except storage/internal failures which MUST use standard JSON-RPC `-32603` `Internal error`. The engine MUST remain alive after any invalid request or application error. `query` MUST accept `{text, limit?}` where `text` is a string and `limit` is an integer clamped to `1..20` (default `20`), and MUST reply `{items:[...]}`. `action.run` MUST accept `{id, action}` and reply `{effect:{kind, value}}` on success.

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
- **WHEN** the shell sends a request with an unknown method (including `extension.run` or `ai.ask`) or invalid params
- **THEN** the engine replies with a JSON-RPC error `-32601` or `-32602` respectively and keeps running

### Requirement: Calculator item in query response
The `query` JSON-RPC result SHALL remain `{items:[...]}` and MAY include a calculator item alongside app items without adding a new RPC method or error code. Calculator items MUST use the same envelope fields as app items so existing clients can decode the list, with the following complete contract:

- **Successful calculator item**: `id` is a deterministic string `calc:<normalized-expression>`, `kind` is `"calculator"`, `status` is `"ok"`, `title` is the engine's canonical plain result string (the same value as `copyValue`; the shell applies locale-aware display formatting), `subtitle` is the canonical normalized expression string per the calculator canonical-serialization requirement (lowercase function names, no whitespace, explicit `*` for implicit multiplication, canonical number literals, `%`/`°` attached), `path` is the empty string `""`, `score` is numeric `0`, `copyValue` is the canonical plain result string, `actions` is `["copy"]`, and `defaultAction` is `"copy"`.
- **Calculator error item**: `id` is a deterministic string `calc:error:<normalized-input>` where `<normalized-input>` is the canonical serialization of the lowered token stream (for example `calc:error:2+*3`), `kind` is `"calculator"`, `status` is `"error"`, `title` and `subtitle` carry a human-readable clean error reason, `path` is `""`, `score` is numeric `0`, `actions` is `[]`, and `defaultAction` is `""`; `copyValue` MUST be omitted.
- **App items**: retain their existing shape unchanged (`kind:"app"`, `path`, numeric `score`, `actions:["open"]`, `defaultAction:"open"`); `status` and `copyValue` MUST be omitted for app items.
- **Status values**: the only calculator `status` values are the literal strings `"ok"` and `"error"`; app items do not carry the field.
- The engine MUST NOT perform clipboard operations; the shell owns any clipboard write.

#### Scenario: Successful calculator response shape
- **WHEN** the shell sends `query` with `text: "2+2"`
- **THEN** the first item has `id` `"calc:2+2"`, `kind` `"calculator"`, `status` `"ok"`, `title` `"4"`, `subtitle` `"2+2"`, `path` `""`, `score` `0`, `copyValue` `"4"`, `actions` `["copy"]`, and `defaultAction` `"copy"`, followed by any app items

#### Scenario: Calculator error response shape
- **WHEN** the shell sends `query` with a calculator-like failing input such as `1/0` or `2+*3`
- **THEN** the calculator item has `id` `"calc:error:1/0"` or `"calc:error:2+*3"`, `kind` `"calculator"`, `status` `"error"`, a clean readable `title`/`subtitle`, `path` `""`, `score` `0`, no `copyValue` field, `actions` `[]`, and `defaultAction` `""`

#### Scenario: Phrase and function canonical id/subtitle
- **WHEN** the shell sends `query` with `cuanto es 2 mas 2`, `square root of 81`, `20% de 150`, or `sin(30 grados)`
- **THEN** the calculator item has `id`/`subtitle` `calc:2+2`/`2+2`, `calc:sqrt(81)`/`sqrt(81)`, `calc:20%*150`/`20%*150`, and `calc:sin(30°)`/`sin(30°)` respectively

#### Scenario: Incomplete input has no calculator item
- **WHEN** the shell sends `query` with an incomplete calculator-like input such as `2+`, `sin(`, `(2+3`, or `2++`
- **THEN** the response contains no calculator item and app results follow the ordinary app-search behavior

#### Scenario: App item shape is preserved
- **WHEN** the shell sends a query that returns apps alongside or without a calculator item
- **THEN** every app item keeps its existing fields, `kind` `"app"`, `actions` `["open"]`, and `defaultAction` `"open"`, and omits `status` and `copyValue`

#### Scenario: Clipboard remains a shell concern
- **WHEN** the engine returns a successful calculator item
- **THEN** the engine response only describes the value and action; the shell performs any clipboard write through macOS APIs
