## ADDED Requirements

### Requirement: Calculator result precedence in query
When the query text is recognized as a complete calculator expression or supported deterministic math phrase, the engine SHALL return a leading calculator result item before the application results. The existing application discovery, fuzzy ranking, suppression rules, tie order, and limit behavior MUST remain unchanged for the app results; the total `items` count including the calculator item MUST still honor the requested/default limit. When the query is not calculator-like, the response MUST be identical to the existing app-search behavior.

#### Scenario: Calculator result leads app results
- **WHEN** the user enters a complete expression such as `2+2`
- **THEN** the first item has calculator kind and the remaining items are app results in their normal ranked order

#### Scenario: Non-calculator query unchanged
- **WHEN** the user enters an app-search query such as `term` or `calc`
- **THEN** no calculator item is present and the app results match the existing ranking behavior

#### Scenario: Empty query unchanged
- **WHEN** the query is empty or whitespace-only
- **THEN** the engine returns an empty items list

#### Scenario: Limit still applies to the total list
- **WHEN** a calculator result is present and the caller supplies `limit` 1
- **THEN** the response contains only the single leading calculator item

## MODIFIED Requirements

### Requirement: Query behavior and ranking
For an empty or whitespace-only query, the engine SHALL return an empty `items` list. For a non-empty query, it SHALL return applications whose titles fuzzy-match the query (case-insensitive, Unicode-safe), ranked deterministically by fuzzy score using the validated V0.1 rules: weak matches below 85% of the best match's score are suppressed, queries of 3+ characters also require a minimum absolute score of 60, and ties sort by score, title, and path. When the query is calculator-like, a leading calculator item MAY precede the ranked application results as defined by the calculator result precedence requirement; application ranking and suppression rules MUST NOT change. The total result count MUST be capped at 20 by default and MUST honor a smaller `limit` when supplied. Extension commands MUST NOT be included.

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
- **THEN** the product query returns no extension command items and returns only matching applications (or a leading calculator item plus matching applications, or `{items:[]}`)

#### Scenario: Case-insensitive matching
- **WHEN** the user types the same query in different letter cases
- **THEN** the set of matched applications is the same

#### Scenario: No matches
- **WHEN** the query matches no installed application and is not a calculator input
- **THEN** the engine returns `{items:[]}` without error

#### Scenario: Calculator-like query with app matches
- **WHEN** the query is a complete calculator expression or supported math phrase
- **THEN** a calculator item is first and the application results follow with the same ranking rules as non-calculator queries, within the same total limit

#### Scenario: Limit enforcement
- **WHEN** a query matches more applications than the requested limit or the default limit of 20
- **THEN** at most that many items are returned in ranked order, counting any leading calculator item

#### Scenario: Accented query does not fail
- **WHEN** the query contains accented or non-ASCII characters
- **THEN** the engine returns a valid ranked result list or an empty list without crashing or erroring

### Requirement: Query response contract
The engine SHALL return query results in the JSON-RPC result shape `{items:[...]}`. Every application item MUST contain `id` as `app:<absolute-path>`, `kind` `"app"`, `title`, `subtitle`, `path`, numeric `score`, `actions` containing `"open"`, and `defaultAction` `"open"`. Calculator items MAY additionally appear as defined by the calculator item query-response contract, with `kind` `"calculator"` and their own actions/default action; they are not application items. The response MUST NOT include binary data such as icons; icons are resolved by the shell from the item metadata or path.

#### Scenario: Query response shape
- **WHEN** the engine answers a successful non-calculator query
- **THEN** every item contains `id`, `kind` `"app"`, `title`, `subtitle`, `path`, `score`, `actions`, and `defaultAction`, and no binary payload

#### Scenario: Query response shape with calculator item
- **WHEN** the engine answers a successful calculator-like query
- **THEN** the leading calculator item has the calculator item contract shape and every remaining item is an application item with the existing app item shape and no binary payload

#### Scenario: Extension item shape
- **WHEN** the engine answers a query on a machine with installed extensions from Phase 0 spikes
- **THEN** non-calculator results contain only application items in the app item shape and no extension command items
