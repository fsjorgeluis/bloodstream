## ADDED Requirements

### Requirement: Calculator item in query response
The `query` JSON-RPC result SHALL remain `{items:[...]}` and MAY include a calculator item alongside app items without adding a new RPC method or error code. Calculator items MUST use the same envelope fields as app items so existing clients can decode the list, with the following complete contract:

- **Successful calculator item**: `id` is a deterministic string `calc:<normalized-expression>`, `kind` is `"calculator"`, `status` is `"ok"`, `title` is the engine's canonical plain result string (the same value as `copyValue`; the shell applies locale-aware display formatting), `subtitle` is the canonical normalized expression string per the calculator canonical-serialization requirement (lowercase function names, no whitespace, explicit `*` for implicit multiplication, canonical number literals, `%`/`°` attached), `path` is the empty string `""`, `score` is numeric `0`, `copyValue` is the canonical plain result string, `actions` is `["copy"]`, and `defaultAction` is `"copy"`.
- **Calculator error item**: `id` is a deterministic string `calc:error:<normalized-input>` where `<normalized-input>` is the canonical serialization of the lowered token stream (for example `calc:error:2+*3`), `kind` is `"calculator"`, `status` is `"error"`, `title` and `subtitle` carry a human-readable clean error reason, `path` is `""`, `score` is numeric `0`, `actions` is `[]`, and `defaultAction` is `""`; `copyValue` MUST be omitted.
- **App items**: retain their existing shape unchanged (`kind:"app"`, `path`, numeric `score`, `actions:["open"]`, `defaultAction:"open"`); `status` and `copyValue` MUST be omitted for app items.
- **Status values**: the only calculator `status` values are the literal strings `"ok"` and `"error"`; app items do not carry the field.
- The engine MUST NOT perform clipboard operations; the shell owns any clipboard write.

#### Scenario: Successful calculator response shape
- **WHEN** the shell sends `query` with `text: "2+2"`
- **THEN** the first item has `id` `"calc:2+2"`, `kind` `"calculator"`, `status` `"ok"`, `title` `"4"`, `subtitle` `"2+2"`, `path` `""`, `score` `0`, `copyValue` `"4"`, `actions` `["copy"]`, and `defaultAction` `"copy"`, followed by any app items

#### Scenario: Calculator error response shape
- **WHEN** the shell sends `query` with a calculator-like failing input such as `1/0` or `2+*3`
- **THEN** the calculator item has `id` `"calc:error:1/0"` or `"calc:error:2+*3"`, `kind` `"calculator"`, `status` `"error"`, a clean readable `title`/`subtitle`, `path` `""`, `score` `0`, no `copyValue` field, `actions` `[]`, and `defaultAction` `""`

#### Scenario: Phrase and function canonical id/subtitle
- **WHEN** the shell sends `query` with `cuanto es 2 mas 2`, `square root of 81`, `20% de 150`, or `sin(30 grados)`
- **THEN** the calculator item has `id`/`subtitle` `calc:2+2`/`2+2`, `calc:sqrt(81)`/`sqrt(81)`, `calc:20%*150`/`20%*150`, and `calc:sin(30°)`/`sin(30°)` respectively

#### Scenario: Incomplete input has no calculator item
- **WHEN** the shell sends `query` with an incomplete calculator-like input such as `2+`, `sin(`, `(2+3`, or `2++`
- **THEN** the response contains no calculator item and app results follow the ordinary app-search behavior

#### Scenario: App item shape is preserved
- **WHEN** the shell sends a query that returns apps alongside or without a calculator item
- **THEN** every app item keeps its existing fields, `kind` `"app"`, `actions` `["open"]`, and `defaultAction` `"open"`, and omits `status` and `copyValue`

#### Scenario: Clipboard remains a shell concern
- **WHEN** the engine returns a successful calculator item
- **THEN** the engine response only describes the value and action; the shell performs any clipboard write through macOS APIs
