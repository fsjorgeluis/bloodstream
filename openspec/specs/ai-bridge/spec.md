# ai-bridge Specification

## Purpose
Lets the engine use an optional AI provider that the user already has installed and configured, with local provider configuration, streaming responses, cancellation, timeouts, model selection where exposed, and a fully functional zero-provider state.

## Requirements

### Requirement: Local provider configuration is optional and user-selected
The engine SHALL read optional provider configuration from the JSON file named by `BLOODSTREAM_AI_CONFIG` when set, otherwise from `<data_dir>/ai.json`, where `data_dir` follows the existing `BLOODSTREAM_DATA_DIR` / `~/Library/Application Support/Bloodstream` rule. A missing configuration file MUST be treated as zero configured providers and MUST NOT be an error. The file (`schema: 1`) SHALL contain an optional `defaultProvider` id and a `providers` array whose entries have `id` (unique non-empty string), `type` (`"opencode"` or `"command"`), optional `enabled` (boolean, default `true`), optional `name`, optional `model`, and optional `timeoutMs` (positive integer milliseconds, default `60000`). OpenCode entries MAY set `path`; command entries MUST set a non-empty `command` array of strings and MAY set `models`. Only enabled providers SHALL be listed or used; a user MAY enable zero, one, or many providers. Configuration changes MUST apply to subsequent `ai.providers.list` and `ai.ask` calls without restarting the engine. Malformed file-level JSON (or an invalid top-level schema) MUST yield zero configured providers with a diagnostic on stderr and MUST NOT affect the engine. Valid JSON with an invalid individual entry MUST skip only that entry with a stderr diagnostic and keep other valid providers usable. The engine MUST NOT create, modify, or persist credentials or provider authentication data.

#### Scenario: Zero configured providers by default
- **WHEN** no configuration file exists and no `BLOODSTREAM_AI_CONFIG` is set
- **THEN** the engine starts normally with zero configured providers

#### Scenario: Only enabled providers are used
- **WHEN** the configuration enables one provider and disables another
- **THEN** only the enabled provider is listed and eligible to serve `ai.ask`

#### Scenario: Malformed config file yields zero providers
- **WHEN** the configuration file is not valid JSON or fails top-level schema validation
- **THEN** the engine starts normally with zero configured providers, writes a stderr diagnostic, and still answers existing non-AI RPC requests

#### Scenario: Invalid entries in valid JSON are isolated
- **WHEN** the configuration is valid JSON containing one valid provider entry and one invalid provider entry
- **THEN** the invalid entry is skipped with a stderr diagnostic, the valid provider remains usable, and the engine stays healthy

#### Scenario: Configuration changes apply without restart
- **WHEN** the user edits the configuration file to enable or disable a provider and then calls `ai.providers.list` or `ai.ask`
- **THEN** the new configuration is reflected without restarting the engine

### Requirement: Provider discovery does not depend on the interactive shell PATH
For `opencode` providers, the engine SHALL resolve the executable from the configured `path` when present, otherwise from known install locations (including `~/.opencode/bin/opencode`, `/opt/homebrew/bin/opencode`, `/usr/local/bin/opencode`) and the engine's `PATH`. For `command` providers, the first `command` element SHALL be resolved as an explicit path or through the engine's `PATH`. Resolution MUST work when the engine is launched by a macOS app started via `open` with a minimal environment. A provider whose executable cannot be found or is not executable MUST be reported as `available: false` rather than omitted, and MUST NOT be invoked.

#### Scenario: Executable found in a known location with minimal PATH
- **WHEN** an OpenCode provider has no explicit `path` and the engine runs with a minimal PATH where `~/.opencode/bin` and `/opt/homebrew/bin` are absent
- **THEN** the engine finds the executable in the known install location and reports the provider as available

#### Scenario: Missing executable is reported unavailable
- **WHEN** an enabled provider points to a missing or non-executable binary
- **THEN** `ai.providers.list` reports that provider with `available: false` and no child process is spawned for an `ai.ask` targeting it

### Requirement: Provider and model listing exposes what each provider supports
`ai.providers.list` SHALL return enabled configured providers in configuration order with their `id`, display `name`, `available` flag, and `models` when the provider exposes them. For OpenCode, models SHALL be discovered from the ACP model configuration options (model value ids and optional display names) without sending a prompt; enumeration MUST clean up its temporary ACP session/process and a failure to enumerate models MUST leave the provider listed with its availability and omit `models` rather than failing the listing. For command providers, `models` SHALL be the configured model ids when provided. Model selection SHALL be applied per request: an `ai.ask` `model` overrides the provider's configured default model, and OpenCode applies the selection through its ACP configuration before prompting. If a selected model is rejected or cannot be applied by the provider (including an unsupported OpenCode model or a command template that cannot accept the selected model), the request SHALL end with the provider failure outcome.

#### Scenario: OpenCode models are listed and selectable
- **WHEN** an OpenCode provider is available and `ai.providers.list` is called
- **THEN** the result includes the model ids exposed by ACP, and an `ai.ask` specifying one of those models selects it before streaming

#### Scenario: Command-template models come from configuration
- **WHEN** a command provider declares `models: ["fast", "smart"]`
- **THEN** `ai.providers.list` reports those model ids and `ai.ask` substitutes the selected model into the command template

#### Scenario: Rejected model fails as provider failure
- **WHEN** `ai.ask` selects a model that the provider rejects or the command template cannot receive
- **THEN** the request ends with `ai.error` `AI_PROVIDER_FAILED` and does not report a normal done outcome

#### Scenario: Model enumeration failure is non-fatal
- **WHEN** an OpenCode provider executable exists but ACP model enumeration fails
- **THEN** `ai.providers.list` still succeeds, reports the provider as available, and omits its `models`

### Requirement: OpenCode adapter streams, cancels, and times out over ACP
The OpenCode adapter SHALL invoke the configured `opencode acp` executable as a child process over NDJSON JSON-RPC on stdin/stdout, perform the ACP initialize and new-session handshake in a neutral working directory, select read-only plan mode, apply the requested model when present, and send the prompt through ACP. Assistant text from `session/update` `agent_message_chunk` updates SHALL be forwarded in order as streamed deltas; thought chunks and unrelated updates MUST NOT be exposed as answer text. The request SHALL finish normally on an `end_turn` prompt result, and SHALL emit the cancelled terminal outcome on a `cancelled` prompt result. On cancellation the adapter SHALL request `session/cancel`, wait a bounded grace for cancellation/exit, then perform the non-timeout cleanup sequence before terminating the child process group; on timeout it MUST terminate the child process group immediately and report the timeout outcome. On protocol error, spawn failure, malformed output, or abnormal child exit it MUST report a provider failure. For non-timeout terminal outcomes (normal completion, cancellation, or failure while the provider process is still running), the adapter SHALL attempt bounded best-effort cleanup of its ACP session (`session/delete` when a session was created) before unconditionally terminating and reaping the process group, and cleanup failure MUST NOT change the request outcome; on timeout it MUST NOT attempt session cleanup or further reading before aborting. Every terminal outcome (normal completion, cancellation, timeout, or failure) MUST terminate and reap the provider process group so no provider process or child process remains alive, including the ACP child server process.

#### Scenario: OpenCode streams deltas before completion
- **WHEN** a valid `ai.ask` targets an available OpenCode provider and the fake or real ACP peer emits multiple `agent_message_chunk` text updates followed by an `end_turn` result
- **THEN** the engine emits matching `ai.delta` notifications in order before a single `ai.done` terminal notification

#### Scenario: OpenCode normal completion cleans up the whole process group
- **WHEN** an OpenCode request completes normally while the ACP child has spawned a long-lived grandchild process
- **THEN** the adapter emits the normal `ai.done` outcome, terminates and reaps the provider process group, and neither the ACP process nor its grandchild remains alive

#### Scenario: OpenCode cancellation ends cleanly
- **WHEN** `ai.cancel` arrives while an OpenCode request is streaming
- **THEN** the adapter requests ACP cancellation, terminates the process group, emits `ai.done` with `cancelled: true`, and no provider process remains

#### Scenario: OpenCode timeout kills the process group
- **WHEN** an OpenCode request exceeds its configured `timeoutMs`
- **THEN** the adapter aborts the process group immediately without session cleanup, emits `ai.error` with `AI_TIMEOUT`, and no provider process remains

#### Scenario: OpenCode failure is reported without crashing the engine
- **WHEN** the ACP executable fails to spawn, exits abnormally, or emits malformed protocol output
- **THEN** the engine emits `ai.error` with `AI_PROVIDER_FAILED` and remains alive and responsive

### Requirement: Command-template adapter streams, cancels, and times out
The command-template adapter SHALL spawn the configured argv array directly without a shell, substitute `{model}` with the selected model, and substitute `{prompt}` when that placeholder appears in the arguments; when `{prompt}` is absent, it SHALL write the prompt to the child's stdin and close stdin. If the argv template contains `{model}` and no model is selected by the request or provider configuration, the request MUST end with `ai.error` `AI_PROVIDER_FAILED` without spawning the child. If a model is selected but the template has no `{model}` placeholder, or the configured `models` list is non-empty and does not contain the selected model, the request MUST likewise end with `ai.error` `AI_PROVIDER_FAILED`. UTF-8 stdout chunks SHALL be forwarded in read order as streamed deltas. The child's stderr MUST NOT be forwarded to engine stdout, logged, or included in error messages. A zero exit after stdout closes SHALL produce the normal done outcome; a non-zero exit, spawn failure, invalid UTF-8 output, or read failure MUST produce a provider failure. Every terminal outcome (normal completion, cancellation, timeout, or failure) MUST terminate and reap the child process group so no child process remains alive. The adapter MUST NOT perform provider-specific authentication or credential handling.

#### Scenario: Prompt through stdin streams stdout
- **WHEN** a command-template provider is invoked with a prompt and its template has no `{prompt}` placeholder
- **THEN** the prompt is written to stdin and closed, and stdout text is emitted as `ai.delta` notifications in order

#### Scenario: Prompt and model placeholders in arguments
- **WHEN** a command template contains `{prompt}` and `{model}` placeholders and the request selects a model
- **THEN** the child argv receives the substituted prompt and model without shell interpretation

#### Scenario: Missing model for a model placeholder
- **WHEN** a command template contains `{model}` and the request selects no model and the provider configuration has no default model
- **THEN** the request ends with exactly one `ai.error` `AI_PROVIDER_FAILED` and no child process is spawned

#### Scenario: Non-zero exit reports provider failure
- **WHEN** a command-template child exits with a non-zero status
- **THEN** the engine emits `ai.error` with `AI_PROVIDER_FAILED` and does not expose the child's stderr content

#### Scenario: Normal completion cleans up the process group
- **WHEN** a command-template provider exits zero after streaming while it has spawned a background child process
- **THEN** the engine emits normal `ai.done`, terminates and reaps the process group, and no child process remains alive

#### Scenario: Command-template cancellation and timeout kill the process tree
- **WHEN** a running command-template request is cancelled or exceeds `timeoutMs`
- **THEN** its process group is terminated, the matching terminal outcome is emitted, and no child process remains

### Requirement: Provider stdin writes are bounded and interruptible
Writes of provider input (ACP request lines and command-template prompts sent to stdin) SHALL NOT block indefinitely when a provider stops reading stdin. All input writes MUST be interruptible by request cancellation, the provider timeout, and engine shutdown, and MUST remain bounded by the request's monotonic deadline. While writing, the engine SHALL continue to observe provider stdout where needed to avoid pipe-fill deadlocks and MUST keep polling the request cancel flag and deadline. On cancel, timeout, or shutdown during a blocked write, the engine MUST abort and reap the provider process group and produce the corresponding outcome instead of hanging: `ai.done` with `cancelled:true` for cancellation, `ai.error` `AI_TIMEOUT` for timeout, and for shutdown at most `ai.done` with `cancelled:true` if stdout remains writable (no notification otherwise).

#### Scenario: Cancel while provider is not reading stdin
- **WHEN** a large prompt is being written to a provider that has stopped reading stdin and `ai.cancel` arrives
- **THEN** the engine aborts the provider process group promptly, emits `ai.done` with `cancelled: true`, and no provider process remains

#### Scenario: Timeout while provider is not reading stdin
- **WHEN** a provider stops reading stdin during a large prompt write and the provider timeout expires
- **THEN** the engine aborts the provider process group, emits `ai.error` with `AI_TIMEOUT`, and no provider process remains

#### Scenario: Shutdown while provider is not reading stdin
- **WHEN** stdin EOF occurs while the engine is blocked writing a prompt to a provider that is not reading stdin
- **THEN** the engine aborts and reaps the provider process group and exits promptly without waiting for the provider timeout

### Requirement: Provider timeout is configurable per provider
Each enabled provider SHALL apply its configured `timeoutMs` (default `60000` ms) to each `ai.ask` request started on it. When the timeout expires before a terminal provider outcome, the engine MUST terminate the provider process group and emit exactly one `ai.error` notification with code `AI_TIMEOUT` for that request. Provider timeouts MUST be isolated to that request and MUST NOT affect engine responsiveness or other in-flight requests.

#### Scenario: Slow provider hits its timeout
- **WHEN** a provider is configured with a small `timeoutMs` and its child does not finish within that budget
- **THEN** the engine kills the child process group and emits `ai.error` with `AI_TIMEOUT` for that `requestId`

### Requirement: Zero-provider and unavailable-provider states are clean
When no provider is configured or enabled, `ai.providers.list` SHALL return an empty provider list, and `ai.ask` MUST return the synchronous JSON-RPC error `AI_NOT_CONFIGURED` without spawning a process or emitting notifications. When an `ai.ask` explicitly targets an unknown, disabled, or unavailable provider, the engine MUST also return `AI_NOT_CONFIGURED` without starting a provider process. With zero available providers, every non-AI engine capability (`system.ping`, `query`, `action.run`, `extension.run`) MUST remain fully functional.

#### Scenario: Ask with no providers configured
- **WHEN** the configuration is missing or all providers are disabled and `ai.ask` is called
- **THEN** the engine replies with `AI_NOT_CONFIGURED` and emits no `ai.delta`/`ai.done`/`ai.error` notifications

#### Scenario: Ask targets an unavailable provider
- **WHEN** `ai.ask` names a provider that is disabled, unknown, or whose executable is missing
- **THEN** the engine replies with `AI_NOT_CONFIGURED` and does not spawn it

#### Scenario: Non-AI behavior is unaffected
- **WHEN** no provider is configured
- **THEN** `system.hello`, `system.ping`, `query`, `action.run`, and `extension.run` continue to work normally

### Requirement: AI requests are isolated and concurrent
The engine SHALL allow multiple `ai.ask` requests to run concurrently with independent provider processes and request ids. Deltas and terminal notifications MUST be correlated to their own `requestId` and MUST NOT interleave text between requests. Cancelling, timing out, or failing one request MUST NOT cancel, corrupt, or delay other in-flight requests or engine requests such as `system.ping` and `query`. After every terminal outcome (done, cancelled, timeout, or failure) the engine MUST reap the provider process group and remain alive.

#### Scenario: Concurrent asks stream independently
- **WHEN** two `ai.ask` requests run against slow fixture providers and emit text alternately
- **THEN** each `ai.delta` carries only its own request id and text, and each request receives exactly one terminal notification

#### Scenario: One cancel does not affect another request
- **WHEN** two `ai.ask` requests are in flight and one is cancelled
- **THEN** the cancelled request ends with `ai.done {cancelled: true}`, the other continues to its normal done outcome, and no orphan provider processes remain

#### Scenario: Engine stays responsive during AI streaming
- **WHEN** an `ai.ask` request is streaming from a slow provider
- **THEN** `system.ping` and `query` receive their responses without waiting for the AI stream to finish

### Requirement: AI bridge privacy and non-persistence
The AI bridge MUST NOT read credentials, API keys, or provider auth files, and MUST NOT store, persist, or log prompts, responses, provider stdout, or provider stderr content; transient in-memory handling required to send prompts and forward deltas is allowed. Child processes SHALL inherit the engine environment untouched so the user's tool keeps its own authentication. AI requests MUST NOT write conversation history or create AI-related database tables or files in this slice; configuration is read-only and is not created by the engine. Error notifications and diagnostics MAY include provider ids, request ids, error categories, exit status, or timeout values, but MUST NOT include prompt/response text or secrets.

#### Scenario: Prompt and response are not logged or persisted
- **WHEN** an `ai.ask` streams prompt and response text through a provider while engine stderr and the data directory are inspected
- **THEN** the prompt and response content do not appear in engine logs or persisted AI data, and no chat history is created

#### Scenario: Child environment is passed through untouched
- **WHEN** the engine launches a provider with an environment variable present in its own environment
- **THEN** the child receives that variable unchanged, and the engine does not copy or store it

### Requirement: AI error categories are explicit
The bridge SHALL distinguish configuration/selection problems from runtime provider failures and timeouts. Missing, disabled, unknown, or unavailable providers MUST surface as `AI_NOT_CONFIGURED`; provider invocation, protocol, output, authentication, or exit failures MUST surface as `AI_PROVIDER_FAILED`; exceeding the provider timeout MUST surface as `AI_TIMEOUT`. These error categories MUST NOT expose raw prompt/response content.

#### Scenario: Provider failure is distinct from not configured
- **WHEN** a configured and available provider fails during execution
- **THEN** the failure is reported as `AI_PROVIDER_FAILED`, not `AI_NOT_CONFIGURED`

#### Scenario: Timeout is distinct from provider failure
- **WHEN** a provider exceeds its timeout
- **THEN** the terminal error is reported as `AI_TIMEOUT`, not `AI_PROVIDER_FAILED`
