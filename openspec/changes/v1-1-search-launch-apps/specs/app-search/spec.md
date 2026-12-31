## MODIFIED Requirements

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
