## ADDED Requirements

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
