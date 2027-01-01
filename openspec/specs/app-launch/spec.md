# app-launch Specification

## Purpose
Defines how Bloodstream opens or activates an application from a search result and persists minimal usage state locally across restarts.

## Requirements

### Requirement: Open action effect
When the shell sends `action.run` with an app result id and action `"open"`, the engine SHALL validate that the app path exists and return `{effect:{kind:"open", value:"<absolute-app-path>"}}`. The engine MUST NOT launch the app itself; the shell MUST perform the macOS open/activation action. Opening an already running app SHALL activate the existing instance rather than start a second copy. The shell MUST hide the panel before opening the app.

#### Scenario: Open a valid app
- **WHEN** the user selects an app result and presses `Enter`
- **THEN** the shell sends `action.run` with the result id and `"open"`, receives the open effect, hides the panel, and opens or activates the app

#### Scenario: Activating an existing app
- **WHEN** the selected app is already running
- **THEN** the app is brought to the front rather than launching a second instance

#### Scenario: Shell owns the macOS action
- **WHEN** `action.run` succeeds
- **THEN** the engine response only describes the effect and the shell executes the actual open/activation through macOS APIs

### Requirement: Missing app and invalid action errors
If the app path no longer exists or is invalid, the engine MUST return a JSON-RPC application error and MUST NOT record usage. An unknown action for a valid result MUST return `-32602` invalid params.

#### Scenario: App was removed after indexing
- **WHEN** the shell sends `action.run` for an app path that no longer exists
- **THEN** the engine returns an application error, no usage is recorded, and the shell stays responsive

#### Scenario: Unknown action
- **WHEN** the shell sends `action.run` with an action other than `"open"`
- **THEN** the engine returns `-32602` and does not record usage

### Requirement: Usage persistence in SQLite
On a successful open action, the engine SHALL record `(item_id, last_used, count)` in a local SQLite database under the Bloodstream application support directory (overridable by `BLOODSTREAM_DATA_DIR` for tests and benchmarks). The product database MUST initialize its `meta` table with integer `schema_version` `1` and contain only the `meta` and `usage` tables; calendar product versions MUST NOT be used as `schema_version`. The data directory MUST be created with `0700` permissions and database files with `0600` permissions. The record MUST survive engine kill/restart and app restart, and it MUST remain local with no network or telemetry. If an existing database declares a `schema_version` higher than supported, initialization MUST fail with a diagnostic on stderr and a non-zero engine exit without modifying that database; no migration from the disposable Phase 0 spike database is provided.

#### Scenario: Usage record is written
- **WHEN** a valid open action succeeds for an app result
- **THEN** the SQLite usage record for that app id has its `count` incremented and `last_used` updated

#### Scenario: Fresh product database schema
- **WHEN** the engine initializes an empty data directory
- **THEN** the database contains `meta` with `schema_version` `1` and the `usage` table

#### Scenario: Usage survives forced engine kill
- **WHEN** the engine is killed with `kill -9` and relaunched
- **THEN** the usage row is still present with the same count and timestamp

#### Scenario: Failed action does not record usage
- **WHEN** an open action fails because the app path is missing or the action is invalid
- **THEN** no usage row is created or modified

#### Scenario: Data directory permissions
- **WHEN** the engine initializes the data directory and database
- **THEN** the directory has `0700` permissions and the database file has `0600` permissions

#### Scenario: Unsupported newer schema is rejected
- **WHEN** the engine starts against a database whose `meta.schema_version` is greater than `1`
- **THEN** it exits non-zero with a stderr diagnostic, leaves the database unchanged, and the shell shows a visible error

### Requirement: Usage does not alter V0.1 search ordering
In V1.1 the engine SHALL record usage for restart and verification purposes, but query ordering MUST remain determined by `app-search` ranking only; usage-weighted ranking is deferred to V1.5.

#### Scenario: Ranking unchanged by usage
- **WHEN** an app has been opened several times and the same query is run again
- **THEN** the result order is still determined by the V0.1 fuzzy ranking rules
