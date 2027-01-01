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
For an empty or whitespace-only query, the engine SHALL return an empty `items` list. For a non-empty query, it SHALL return applications whose titles fuzzy-match the query (case-insensitive, Unicode-safe), ranked deterministically by fuzzy score using the validated V0.1 rules: weak matches below 85% of the best match's score are suppressed, queries of 3+ characters also require a minimum absolute score of 60, and ties sort by score, title, and path. The result count MUST be capped at 20 by default and MUST honor a smaller `limit` when supplied. Extension commands MUST NOT be included.

#### Scenario: Empty query returns nothing
- **WHEN** the shell sends `query` with an empty or whitespace-only text
- **THEN** the engine returns `{items:[]}`

#### Scenario: Fuzzy title match
- **WHEN** the user types a partial title such as `term`
- **THEN** matching applications such as Terminal are returned in ranked order with their metadata and score

#### Scenario: Weak subsequence noise is suppressed
- **WHEN** the user types a 3+ character query such as `cam` that only weakly subsequence-matches a distant application title
- **THEN** that application is not returned while relevant matches remain

#### Scenario: Extension command match
- **WHEN** the user types a keyword or title that matched a Phase 0 extension command
- **THEN** the product query returns no extension command items and returns only matching applications (or `{items:[]}`)

#### Scenario: Case-insensitive matching
- **WHEN** the user types the same query in different letter cases
- **THEN** the set of matched applications is the same

#### Scenario: No matches
- **WHEN** the query matches no installed application
- **THEN** the engine returns `{items:[]}` without error

#### Scenario: Limit enforcement
- **WHEN** a query matches more applications than the requested limit or the default limit of 20
- **THEN** at most that many items are returned in ranked order

#### Scenario: Accented query does not fail
- **WHEN** the query contains accented or non-ASCII characters
- **THEN** the engine returns a valid ranked result list or an empty list without crashing or erroring

### Requirement: Query response contract
The engine SHALL return query results in the JSON-RPC result shape `{items:[...]}`. Every item MUST be an application item containing `id` as `app:<absolute-path>`, `kind` `"app"`, `title`, `subtitle`, `path`, numeric `score`, `actions` containing `"open"`, and `defaultAction` `"open"`. The response MUST NOT include binary data such as icons; icons are resolved by the shell from the item metadata or path.

#### Scenario: Query response shape
- **WHEN** the engine answers a successful query
- **THEN** every item contains `id`, `kind` `"app"`, `title`, `subtitle`, `path`, `score`, `actions`, and `defaultAction`, and no binary payload

#### Scenario: Extension item shape
- **WHEN** the engine answers a query on a machine with installed extensions from Phase 0 spikes
- **THEN** results contain only application items in the app item shape and no extension command items

### Requirement: Catalog freshness within the walking skeleton
The engine SHALL provide a usable catalog on startup and MUST not require external network access. For V0.1 the catalog is built on engine start; a missing or unreadable application root MUST NOT prevent the rest of the catalog from loading.

#### Scenario: Startup without one root
- **WHEN** `~/Applications` is absent at engine startup
- **THEN** apps from the other roots are still searchable and the engine remains healthy
