# lua-extensions Specification

## Purpose
Defines how Bloodstream loads sandboxed Lua extensions, exposes their commands in search, enforces permissioned host functions and resource limits, and persists per-extension storage.

## Requirements

### Requirement: Extension manifest discovery and validation
The engine SHALL load extensions from a configured extensions directory, where each extension is a folder containing a `manifest.json` with `id`, `name`, `version`, `runtime`, `permissions`, and `commands`. Each command SHALL declare `id`, `title`, `keywords`, and `entry` (the Lua file relative to the extension folder). Invalid manifests, unsupported runtimes, and duplicate extension ids MUST be skipped with a diagnostic on stderr without preventing other extensions or the app search from working. A missing extensions directory MUST be treated as zero installed extensions.

#### Scenario: Load valid fixture extensions
- **WHEN** the engine starts with the V0.2 fixture extensions directory
- **THEN** each valid extension and its declared commands are available for execution and search

#### Scenario: Malformed manifest is isolated
- **WHEN** one extension folder has malformed JSON, a missing required field, or an unsupported runtime
- **THEN** that extension is skipped with a stderr diagnostic, other valid extensions still load, and app search keeps working

#### Scenario: Missing extensions directory
- **WHEN** the configured extensions directory does not exist
- **THEN** the engine starts normally with zero extension commands and no error to the shell

### Requirement: Extension commands are searchable
The engine SHALL include extension command items in non-empty `query` results when the query matches a command's title or keywords case-insensitively. Extension command items SHALL use `id` `extension:<extensionId>:<commandId>`, `kind` `"extension"`, `title` equal to the command title, `subtitle` equal to the extension name, `path` equal to the extension folder path, numeric `score`, `actions` containing `"run"`, and `defaultAction` `"run"`. Matching extension commands MUST participate in the same result limit as apps, empty queries MUST still return no items, and app results and their existing ranking MUST remain available.

#### Scenario: Find an extension command by keyword
- **WHEN** the user types a keyword declared by a fixture command, such as `hello`
- **THEN** the result list includes that extension command item with its extension metadata and default action `run`

#### Scenario: Find an extension command by title case-insensitively
- **WHEN** the user types the command title in a different letter case
- **THEN** the matching extension command is returned

#### Scenario: App search still works alongside extensions
- **WHEN** the user types `term`
- **THEN** the installed app results are still returned and ranked as before

#### Scenario: Limit applies to combined results
- **WHEN** a query matches more apps and extension commands than the requested limit or the default of 20
- **THEN** the response contains at most that many items in total

### Requirement: Host API and permission enforcement
Extensions SHALL access host capabilities only through the `bs` namespace exposed by the engine: `bs.log(text)`, `bs.storage.get(key)`, `bs.storage.set(key, value)`, `bs.clipboard.write(text)`, and `bs.ui.toast(text)`. `bs.log` SHALL require no permission and MUST write only to engine stderr, never stdout. `bs.storage.get` and `bs.storage.set` SHALL require the `storage` permission and operate on string keys and values scoped to the calling extension's id; `get` SHALL return the stored string or `nil`. `bs.clipboard.write` SHALL require `clipboard.write` and `bs.ui.toast` SHALL require `ui`; both SHALL record ordered effects in the run result instead of touching macOS APIs from the engine. Calling a host function without its declared permission MUST fail with `EXT_PERMISSION_DENIED` and MUST NOT mutate storage, emit an effect, or perform the action; the failure SHALL be catchable by Lua `pcall`. In V0.2, fixture manifests are treated as already granted for their declared permissions, and this consent limitation MUST be documented.

#### Scenario: Allowed storage operations
- **WHEN** an extension declaring `storage` calls `bs.storage.set("count", "1")` and then `bs.storage.get("count")`
- **THEN** `get` returns `"1"` and the value is persisted for that extension

#### Scenario: Permission denied for storage
- **WHEN** an extension that does not declare `storage` calls `bs.storage.set` or `bs.storage.get`
- **THEN** the host returns `EXT_PERMISSION_DENIED`, the storage is unchanged, and the script can catch the error or surface it as a failed run

#### Scenario: Clipboard write is an ordered shell effect
- **WHEN** an extension declaring `clipboard.write` calls `bs.clipboard.write("hello")`
- **THEN** the run result contains a `clipboard.write` effect with value `"hello"` in call order and the engine itself does not touch the pasteboard

#### Scenario: Toast is an ordered shell effect
- **WHEN** an extension declaring `ui` calls `bs.ui.toast("saved")`
- **THEN** the run result contains a `toast` effect with value `"saved"` in call order

#### Scenario: Denied clipboard or toast produces no effect
- **WHEN** an extension without `clipboard.write` or `ui` permission calls that host function
- **THEN** the run fails or catches `EXT_PERMISSION_DENIED` and no corresponding effect is added

#### Scenario: Log stays on stderr
- **WHEN** an extension calls `bs.log("trace line")`
- **THEN** the line appears on engine stderr and engine stdout remains valid JSON-RPC only

### Requirement: Sandboxed Lua subset and documented capabilities
Extension scripts SHALL execute in a sandbox with no OS, process, filesystem, network, or FFI access. `io`, `os`, `debug`, `package`, `require`, `dofile`, `loadfile`, `load`, and `loadstring` MUST NOT be available to scripts; attempts to use them MUST fail as Lua errors or missing values without affecting the engine. The supported Lua subset SHALL include core Lua 5.1 syntax, closures/upvalues, tail calls, varargs and multiple returns, `pcall`/`xpcall`, metatables except `__gc` and `__mode`, string patterns and formatting, `table`, `math`, and `bit`. Coroutines are not supported; extension authoring documentation SHALL state the supported subset, that coroutines are unavailable, that host functions are synchronous, and that asynchronous work is modeled as a loading view followed by a host event.

#### Scenario: Unpermitted sandbox globals are unavailable
- **WHEN** a fixture script attempts `os.execute`, `io.open`, or `require`
- **THEN** execution fails or the value is unavailable, no OS action occurs, and the engine stays alive

#### Scenario: Supported subset executes
- **WHEN** a fixture script uses `pcall`, metatables, closures, and string patterns
- **THEN** the script produces the expected result and the run succeeds

#### Scenario: Documentation records the restricted subset
- **WHEN** extension authoring documentation is reviewed
- **THEN** it documents the supported subset, unavailable coroutines, synchronous host functions, and the loading-plus-event async model

### Requirement: Resource limits and failure isolation
Every extension run SHALL be bounded by deterministic limits on execution steps, call depth, table count, and memory, plus a wall-clock deadline checked between host calls. A run that exceeds a limit or deadline MUST fail with `EXT_LIMIT_EXCEEDED` and its VM MUST be discarded; limit and deadline failures MUST NOT be catchable by Lua `pcall`/`xpcall`. A run that raises an uncaught Lua error MUST fail with `EXT_SCRIPT_ERROR` and its VM MUST also be discarded. An infinite loop MUST be cut without crashing or stalling the engine, and after a cut or script error the engine MUST keep answering queries and running other extension commands. Pure Lua bytecode execution MUST NOT rely on wall-clock preemption inside a single run.

#### Scenario: Infinite loop is cut
- **WHEN** a fixture command executes an infinite loop
- **THEN** the run fails with `EXT_LIMIT_EXCEEDED` within the configured step budget, the host stays alive, and a subsequent app query succeeds

#### Scenario: Step or memory limit is enforced
- **WHEN** a fixture exceeds the configured step, depth, table, or memory limit
- **THEN** the run fails with `EXT_LIMIT_EXCEEDED` and no partial effects are applied by the shell

#### Scenario: Runtime error is isolated
- **WHEN** a fixture command raises an uncaught Lua error
- **THEN** the run fails with `EXT_SCRIPT_ERROR`, the VM is discarded, and later commands still work

#### Scenario: Host deadline is checked between host calls
- **WHEN** a run exceeds the wall-clock deadline at a host-call boundary
- **THEN** the host fails the run with `EXT_LIMIT_EXCEEDED` rather than continuing unbounded work

#### Scenario: Deadline failure cannot be swallowed by pcall
- **WHEN** a script wraps a host call that exceeds the wall-clock deadline in `pcall`
- **THEN** the run still fails with `EXT_LIMIT_EXCEEDED`, the VM is discarded, and no effects are applied

### Requirement: VM lifecycle and bounded residency
The engine SHALL keep one Lua VM per extension, created lazily on that extension's first command run and reused for later commands of the same extension while resident. Scripts of the same extension may observe each other's globals while the VM is resident; storage remains the durable state. A VM MUST be discarded after a script or limit error. Resident VMs MUST be bounded by a configured maximum count with LRU eviction and by an idle TTL; eviction or discard MUST release the VM so a later command recreates it and still works. The engine SHALL run periodic garbage collection on quiescent VMs and MUST remain bounded in memory and responsive after repeated runs, errors, and evictions.

#### Scenario: VM is reused across commands
- **WHEN** the same extension runs a command that sets a Lua global and later runs a command that reads it while its VM is still resident
- **THEN** the later command observes the global value

#### Scenario: Errors reset the VM
- **WHEN** a command fails with a script or limit error and the extension runs again
- **THEN** a fresh VM is created, the run succeeds, and the discarded VM's state is not visible

#### Scenario: Residency is bounded
- **WHEN** more extensions than the configured maximum are run or VMs remain idle past the TTL
- **THEN** least-recently-used or idle VMs are evicted and their later commands still succeed after recreation

#### Scenario: Storage survives eviction and restart
- **WHEN** a VM is evicted or the engine is killed and relaunched
- **THEN** the next `bs.storage.get` still returns the previously persisted value for that extension

### Requirement: Per-extension storage isolation and persistence
Extension storage SHALL be persisted in a local SQLite database under the Bloodstream data directory (overridable by `BLOODSTREAM_DATA_DIR` for tests), in an `ext_storage` table keyed by `(ext_id, key)` with string values. Directory and file permissions MUST follow the project local-data rules (`0700` directory, `0600` files). Values MUST be isolated by extension id: two extensions using the same key MUST NOT see each other's values. Stored values MUST survive engine kill/restart and app restart, and storage MUST remain local with no network or telemetry.

#### Scenario: Storage is isolated between extensions
- **WHEN** extension A and extension B both set the key `count` to different values
- **THEN** each extension reads back only its own value

#### Scenario: Storage survives engine kill
- **WHEN** an extension sets a value, the engine is killed with `kill -9` and relaunched, and the extension reads the key
- **THEN** the persisted value is still returned

#### Scenario: Storage permissions
- **WHEN** the engine initializes the storage database
- **THEN** the data directory has `0700` permissions and database files have `0600` permissions

#### Scenario: Storage backend failure fails the run cleanly
- **WHEN** `bs.storage.get` or `bs.storage.set` cannot access the SQLite storage backend, including when the script catches the host error with `pcall`
- **THEN** the run fails as an internal error with no partial effects and the VM is discarded

### Requirement: Extension execution latency budget
In a release build on the reference machine, a typical fixture extension command without network SHALL complete with p95 ≤ 5 ms when executed on a warm resident VM, and the measurement method plus sample size MUST be recorded in `bench/results/`. Cold VM creation and eviction/reload latency MUST also be measured and recorded separately as supporting data.

#### Scenario: Warm command benchmark meets budget
- **WHEN** the V0.2 benchmark runs a typical fixture command in a release build with N repetitions on the reference machine
- **THEN** warm-VM p95 latency is ≤ 5 ms and machine, macOS, Blood, build mode, and method are recorded

#### Scenario: Cold path is measured separately
- **WHEN** the V0.2 benchmark measures a command that requires creating a fresh VM
- **THEN** cold-VM latency is reported separately from the warm p95 budget
