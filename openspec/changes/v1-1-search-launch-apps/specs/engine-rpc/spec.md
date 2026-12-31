## MODIFIED Requirements

### Requirement: Sidecar startup and protocol handshake
The shell SHALL launch the Blood engine as a child process from next to its own executable and exchange JSON-RPC 2.0 messages with one UTF-8 JSON object per line over stdin/stdout. The first request MUST be `system.hello` with the shell's protocol version, and the engine MUST reply with the protocol version, product engine version (`2026.1231.0-beta.0` for this slice), and Blood version (`0.0.26`). The shell MUST validate the major protocol version and show a visible error if the engine is unavailable, incompatible, or the handshake fails.

#### Scenario: Successful startup handshake
- **WHEN** the shell launches the engine and sends `system.hello` with a matching major protocol version
- **THEN** the engine replies with protocol `1`, engine version `2026.1231.0-beta.0`, and Blood version `0.0.26`, and querying can proceed

#### Scenario: Protocol mismatch
- **WHEN** the engine replies with a different major protocol version or the engine cannot start
- **THEN** the shell shows a visible error and does not present a misleading working state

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

## ADDED Requirements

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

## REMOVED Requirements

### Requirement: Protocol methods for the walking skeleton
**Reason**: Superseded by the product RPC method surface with the same four methods, explicit clamping/limits, and product version reporting; the spike wording referenced only the walking skeleton.
**Migration**: Use the product RPC method surface requirement; `system.hello`, `system.ping`, `query`, and `action.run` keep compatible request/response shapes with product version strings.

### Requirement: Extension command execution over RPC
**Reason**: V1.1 product scope excludes Lua extensions; extension RPC was validated only in the Phase 0 disposable spike.
**Migration**: Deferred to Phase 3 (V3.1/V3.2). Until then the product engine returns `-32601` for `extension.run`; the spike implementation stays local-only under `.local/spikes/`.

### Requirement: AI provider listing over RPC
**Reason**: V1.1 product scope excludes AI providers; AI RPC was validated only in the Phase 0 disposable spike.
**Migration**: Deferred to Phase 4 (V4.1/V4.2). Until then the product engine returns `-32601` for `ai.providers.list`; the spike implementation stays local-only under `.local/spikes/`.

### Requirement: AI ask streaming over RPC
**Reason**: V1.1 product scope excludes AI providers.
**Migration**: Deferred to Phase 4 (V4.1/V4.2); product `ai.ask` returns `-32601` until then.

### Requirement: AI cancellation over RPC
**Reason**: V1.1 product scope excludes AI providers.
**Migration**: Deferred to Phase 4 (V4.1/V4.2); product `ai.cancel` returns `-32601` until then.

### Requirement: AI RPC concurrency and stdout purity
**Reason**: V1.1 product scope excludes AI providers; stdout purity for product methods remains covered by the stdout and stderr separation requirement.
**Migration**: Deferred to Phase 4 (V4.1/V4.2) with the product AI adapter slice.

### Requirement: Engine shutdown cancels in-flight AI requests and provider enumeration
**Reason**: V1.1 product scope excludes AI providers.
**Migration**: Deferred to Phase 4 (V4.1/V4.2) with the product AI adapter slice.

### Requirement: AI application error codes
**Reason**: V1.1 product scope excludes AI providers; `engineVersion` now uses the product calendar version `2026.1231.0-beta.0` instead of `0.3.0-spike`.
**Migration**: Product methods use `-32601` for unknown `ai.*` methods; AI error codes `-32020`–`-32022` return with Phase 4.
