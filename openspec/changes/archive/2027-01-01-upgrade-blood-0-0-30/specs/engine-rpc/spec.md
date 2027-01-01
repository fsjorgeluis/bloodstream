## MODIFIED Requirements

### Requirement: Sidecar startup and protocol handshake
The shell SHALL launch the Blood engine as a child process from next to its own executable and exchange JSON-RPC 2.0 messages with one UTF-8 JSON object per line over stdin/stdout. The first request MUST be `system.hello` with the shell's protocol version, and the engine MUST reply with the protocol version, product engine version (`2026.1231.0-beta.0` for this slice), and Blood version (`0.0.30`). The shell MUST validate the major protocol version and show a visible error if the engine is unavailable, incompatible, or the handshake fails.

#### Scenario: Successful startup handshake
- **WHEN** the shell launches the engine and sends `system.hello` with a matching major protocol version
- **THEN** the engine replies with protocol `1`, engine version `2026.1231.0-beta.0`, and Blood version `0.0.30`, and querying can proceed

#### Scenario: Protocol mismatch
- **WHEN** the engine replies with a different major protocol version or the engine cannot start
- **THEN** the shell shows a visible error and does not present a misleading working state
