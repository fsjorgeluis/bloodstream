## ADDED Requirements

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
