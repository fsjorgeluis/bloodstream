# app-search Specification

## Purpose
Defines how Bloodstream discovers installed applications and turns a typed query into a deterministic, ranked result list for the walking skeleton.

## Requirements

### Requirement: Application discovery scope
The engine SHALL discover `.app` bundles recursively under `/Applications`, `/System/Applications`, and `~/Applications`, including nested folders such as Utilities. It MUST skip symbolic links to avoid cycles, ignore missing scan roots without failing, and deduplicate results by canonical bundle path. Each app result MUST be identified by `id` `app:<absolute-path>`, `kind` `"app"`, title equal to the bundle filename without `.app`, subtitle equal to the parent folder name, absolute `path`, `actions` containing `"open"`, and `defaultAction` `"open"`.

#### Scenario: Discover installed apps
- **WHEN** the engine builds its app catalog on a machine with installed applications
- **THEN** it returns entries for the `.app` bundles in the three application roots with title, subtitle, path, `kind`, `actions`, and `defaultAction` populated

#### Scenario: Nested application folders
- **WHEN** an application lives in a nested folder such as Utilities
- **THEN** it is discovered and its subtitle reflects its parent folder

#### Scenario: Missing root or duplicate paths
- **WHEN** one scan root does not exist or a bundle is reachable by more than one path
- **THEN** the scan succeeds without error and the bundle appears once

### Requirement: Query behavior and ranking
For an empty or whitespace-only query, the engine SHALL return an empty `items` list. For a non-empty query, it SHALL return applications whose titles fuzzy-match the query (case-insensitive, Unicode-safe), ranked deterministically by fuzzy score with ties broken deterministically, and extension commands whose title or keywords match the query case-insensitively. App ranking MUST remain determined by the V0.1 fuzzy ranking rules. The combined result count MUST be capped at 20 by default and MUST honor a smaller `limit` when supplied. Extension command matching and ordering MUST be deterministic.

#### Scenario: Empty query returns nothing
- **WHEN** the shell sends `query` with an empty or whitespace-only text
- **THEN** the engine returns `{items:[]}`

#### Scenario: Fuzzy title match
- **WHEN** the user types a partial title such as `term`
- **THEN** matching applications such as Terminal are returned in ranked order with their metadata and score

#### Scenario: Extension command match
- **WHEN** the user types a keyword or title of an installed extension command
- **THEN** the matching extension command is returned along with any matching apps

#### Scenario: Case-insensitive matching
- **WHEN** the user types the same query in different letter cases
- **THEN** the set of matched applications and extension commands is the same

#### Scenario: No matches
- **WHEN** the query matches no installed application or extension command
- **THEN** the engine returns `{items:[]}` without error

#### Scenario: Limit enforcement
- **WHEN** a query matches more applications and extension commands than the requested limit or the default limit of 20
- **THEN** at most that many items are returned in total

#### Scenario: Accented query does not fail
- **WHEN** the query contains accented or non-ASCII characters
- **THEN** the engine returns a valid ranked result list or an empty list without crashing or erroring

### Requirement: Query response contract
The engine SHALL return query results in the JSON-RPC result shape `{items:[...]}`. App items MUST contain `id`, `kind`, `title`, `subtitle`, `path`, `score`, `actions`, and `defaultAction`, with `kind` `"app"`. Extension command items MUST contain `id` as `extension:<extensionId>:<commandId>`, `kind` `"extension"`, `title` equal to the command title, `subtitle` equal to the extension name, `path` equal to the extension folder path, numeric `score`, `actions` containing `"run"`, and `defaultAction` `"run"`. `score` MUST be numeric. The response MUST NOT include binary data such as icons; icons are resolved by the shell from the item metadata or path.

#### Scenario: Query response shape
- **WHEN** the engine answers a successful query
- **THEN** every item contains `id`, `kind`, `title`, `subtitle`, `path`, `score`, `actions`, and `defaultAction`, and no binary payload

#### Scenario: Extension item shape
- **WHEN** the engine answers a query that matches an extension command
- **THEN** that item has `kind` `"extension"`, an id of the form `extension:<extensionId>:<commandId>`, `actions` containing `"run"`, and `defaultAction` `"run"`

### Requirement: Catalog freshness within the walking skeleton
The engine SHALL provide a usable catalog on startup and MUST not require external network access. For V0.1 the catalog is built on engine start; a missing or unreadable application root MUST NOT prevent the rest of the catalog from loading.

#### Scenario: Startup without one root
- **WHEN** `~/Applications` is absent at engine startup
- **THEN** apps from the other roots are still searchable and the engine remains healthy
