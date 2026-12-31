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

### Requirement: AI provider listing over RPC
The engine SHALL support the `ai.providers.list` method over JSON-RPC 2.0. Params MUST be omitted, `null`, or a JSON object; any other JSON value type (array, string, number, boolean) MUST return `-32602`. Explicit `null` is accepted only for `ai.providers.list`; `ai.ask` and `ai.cancel` require a JSON object and reject `null` or other non-object params with `-32602`. On success the engine MUST preserve the request `id` and reply with `{providers:[{id, name, available, models?:[{id, name?}]}]}`, listing only enabled configured providers in configuration order. A missing or empty configuration MUST return `{providers:[]}`. Unavailable enabled providers MUST be included with `available: false`. `models` MUST be included when the provider exposes models and omitted otherwise. Listing providers MUST NOT start a prompt or require network access for OpenCode model enumeration.

#### Scenario: List with no providers configured
- **WHEN** the shell sends `ai.providers.list` without params and no AI provider is configured
- **THEN** the engine replies with the same request id and `{providers:[]}`

#### Scenario: List with omitted or null params
- **WHEN** the shell sends `ai.providers.list` with params omitted or explicitly `null`
- **THEN** the engine replies with the normal provider list result

#### Scenario: List configured providers and models
- **WHEN** one enabled provider exposes models and another enabled provider is missing its executable
- **THEN** the result lists both in configuration order with the first `available: true` and its `models`, and the second `available: false`

#### Scenario: Invalid list params
- **WHEN** the shell sends `ai.providers.list` with params as an array, string, number, or boolean
- **THEN** the engine replies with `-32602` and keeps running

### Requirement: AI ask streaming over RPC
The engine SHALL support the `ai.ask` method with params `{prompt, provider?, model?}`. `prompt` MUST be a non-empty string, and `provider`/`model` when present MUST be strings; missing or invalid params MUST return `-32602`. When no eligible provider exists, or the requested provider is unknown, disabled, or unavailable, the engine MUST return a JSON-RPC error with code `-32020` and message `AI_NOT_CONFIGURED` and MUST NOT emit notifications. When accepted, the engine MUST reply with `{requestId}` using a non-empty string unique among in-flight AI requests and, for each accepted request, emit ordered `ai.delta` notifications with params `{requestId, text}` (non-empty text) followed by exactly one terminal notification: either `ai.done` with params `{requestId}` (normal completion) or `{requestId, cancelled:true}` (cancellation), or `ai.error` with params `{requestId, code, message}` where `code`/`message` are `-32021`/`AI_PROVIDER_FAILED` for provider runtime failures or `-32022`/`AI_TIMEOUT` for timeouts. Model rejection or any provider error discovered after acceptance MUST use `ai.error` `AI_PROVIDER_FAILED`. Notifications MUST be JSON-RPC 2.0 messages with no `id`, must carry only their request's data, and MUST NOT be emitted after the terminal notification.

#### Scenario: Successful streaming request
- **WHEN** the shell sends a valid `ai.ask` to an available provider and the provider emits multiple text chunks
- **THEN** the engine returns `{requestId}`, emits ordered `ai.delta` notifications for that id, and ends with a single `ai.done {requestId}` notification

#### Scenario: Invalid ask params
- **WHEN** `ai.ask` is missing `prompt`, has an empty prompt, has non-string `provider`/`model`, or params are not an object
- **THEN** the engine replies with `-32602` and emits no AI notifications

#### Scenario: No provider configured
- **WHEN** `ai.ask` is sent with no configured or enabled provider
- **THEN** the engine replies with JSON-RPC error `-32020` `AI_NOT_CONFIGURED` and emits no AI notifications

#### Scenario: Requested provider is unavailable
- **WHEN** `ai.ask` names a disabled, unknown, or unavailable provider
- **THEN** the engine replies with `-32020` `AI_NOT_CONFIGURED` without starting it

#### Scenario: Rejected model selection
- **WHEN** an accepted `ai.ask` requests a model that the selected provider rejects or cannot apply
- **THEN** the request ends with exactly one `ai.error` with `code: -32021` and `message: "AI_PROVIDER_FAILED"`

#### Scenario: Provider runtime failure
- **WHEN** an accepted `ai.ask` fails because the provider cannot spawn, exits abnormally, or produces invalid output
- **THEN** the engine emits exactly one terminal `ai.error` with `code: -32021` and `message: "AI_PROVIDER_FAILED"` for that request id and stays alive

#### Scenario: Provider timeout
- **WHEN** an accepted `ai.ask` exceeds its provider timeout
- **THEN** the engine emits exactly one terminal `ai.error` with `code: -32022` and `message: "AI_TIMEOUT"` for that request id and stays alive

### Requirement: AI cancellation over RPC
The engine SHALL support the `ai.cancel` method with params `{requestId}` where `requestId` is a non-empty string; invalid params MUST return `-32602`. For an in-flight request, the engine MUST reply `{ok:true}` and signal cancellation so that the request ends with its single terminal `ai.done` carrying `cancelled: true`; cancellation MUST NOT emit a second terminal notification if the request already completed. For an unknown or already terminal `requestId`, the engine MUST reply `{ok:false}` and emit no notification. Cancellation MUST NOT block other RPC requests, and the cancelled provider process group MUST be terminated and reaped.

#### Scenario: Cancel an in-flight streaming request
- **WHEN** the shell sends `ai.cancel {requestId}` for an active streaming request
- **THEN** the engine replies `{ok:true}`, terminates the provider process group, and emits exactly one `ai.done` with `cancelled: true` for that request

#### Scenario: Cancel unknown or finished request
- **WHEN** `ai.cancel` names a request id that is unknown or whose terminal notification was already emitted
- **THEN** the engine replies `{ok:false}` and emits no additional notifications

#### Scenario: Cancel races with completion
- **WHEN** `ai.cancel` arrives as the provider completes
- **THEN** the request still produces exactly one terminal notification and no provider process remains

#### Scenario: Invalid cancel params
- **WHEN** `ai.cancel` is sent without a string `requestId` or with non-object params
- **THEN** the engine replies with `-32602` and keeps running

### Requirement: AI RPC concurrency and stdout purity
In-flight AI requests MUST be dispatched concurrently with other RPC requests: while an `ai.ask` is streaming, `system.ping`, `query`, `action.run`, and `extension.run` MUST continue to be answered. Multiple `ai.ask` requests MUST stream independently with notifications correlated by `requestId` and without cross-request text mixing. All AI notifications and responses MUST be written only as JSON-RPC messages on stdout; provider output, diagnostics, and logs MUST NOT reach stdout, and the engine MUST remain alive after AI failures, cancellations, and timeouts.

#### Scenario: Other requests are answered during streaming
- **WHEN** an `ai.ask` is streaming from a slow provider and the shell sends `system.ping` or `query`
- **THEN** the ping or query receives its response without waiting for the AI request to finish

#### Scenario: Concurrent AI requests do not mix streams
- **WHEN** two `ai.ask` requests run concurrently against slow providers
- **THEN** notifications for each request id contain only that request's text and exactly one terminal notification each

#### Scenario: stdout stays protocol-only
- **WHEN** providers emit text, diagnostics, or errors while AI requests run
- **THEN** stdout contains only valid JSON-RPC messages and all diagnostics remain on stderr or inside normalized error notifications

### Requirement: Engine shutdown cancels in-flight AI requests and provider enumeration
When the engine's stdin reaches EOF or it shuts down normally, the engine SHALL mark all in-flight AI requests cancelled, stop in-flight provider model-enumeration operations for `ai.providers.list`, and terminate and reap their provider process groups before exiting. Once shutdown begins, new AI requests and new provider model enumerations MUST NOT start a provider process (previous spawns are refused). The engine MUST NOT wait for provider timeouts or the model-enumeration timeout cap to finish in-flight work. In-flight requests MAY emit their cancelled terminal notification if stdout remains writable, but MUST NOT emit notifications after a terminal notification or block engine exit.

#### Scenario: EOF during AI streaming
- **WHEN** an `ai.ask` is streaming from a slow provider (including one with a child process) and the engine's stdin reaches EOF
- **THEN** the engine terminates and reaps the whole provider process group, exits promptly without waiting for the provider timeout, and no provider or child PID remains alive

#### Scenario: EOF during AI provider model enumeration
- **WHEN** `ai.providers.list` is enumerating OpenCode models from an ACP process (with its grandchild) and the engine's stdin reaches EOF
- **THEN** the engine aborts and reaps that process group immediately, exits promptly without waiting for the enumeration timeout cap, and no provider or grandchild PID remains alive

#### Scenario: EOF before provider startup
- **WHEN** stdin EOF occurs after a request was registered but before its provider process was spawned
- **THEN** no provider process is started, the engine exits promptly, and no provider PID exists

### Requirement: AI application error codes
The engine SHALL reserve `-32020` for `AI_NOT_CONFIGURED`, `-32021` for `AI_PROVIDER_FAILED`, and `-32022` for `AI_TIMEOUT`, preserving existing standard JSON-RPC codes (`-32601` unknown method, `-32602` invalid params) and existing extension/action error codes. Existing methods and error behavior MUST remain unchanged, except that `system.hello` now reports `engineVersion: "0.3.0-spike"` (protocol remains `1` and `bloodVersion` remains `"0.0.26"`).

#### Scenario: Unknown AI method
- **WHEN** the shell sends an unknown `ai.*` method
- **THEN** the engine replies with `-32601` Method not found and keeps running

#### Scenario: Existing RPC behavior is preserved
- **WHEN** V0.1 and V0.2 requests (`system.hello`, `system.ping`, `query`, `action.run`, `extension.run`) are sent after this change
- **THEN** their existing results and error codes are unchanged, except `system.hello` reports `engineVersion: "0.3.0-spike"` alongside `protocol: 1` and `bloodVersion: "0.0.26"`
