## ADDED Requirements

### Requirement: Shared build versions
A clean clone SHALL provide one tracked configuration for product, Blood, Swift compiler, tools and language mode, Xcode and minimum macOS versions.

#### Scenario: Repeatable synchronization
- **WHEN** a maintainer synchronizes the configured beta twice
- **THEN** shell and engine report `2026.1231.0-beta.0`, bundle short and build values are `2026.1231.0` and `202612310`, and the second run changes nothing

#### Scenario: Inconsistent checkout
- **WHEN** configuration is invalid or a managed value differs
- **THEN** CI and tag preparation fail with a diagnostic identifying the field or file without rewriting it

### Requirement: Manual release publication
Release SHALL run only on a pushed `v*` tag matching the checked-out product version with its commit reachable from main.

#### Scenario: Accumulated merges
- **WHEN** successive PRs merge into main with an already published version
- **THEN** CI runs without starting Release, creating tags or bumping versions

#### Scenario: Eligible tag
- **WHEN** a matching merged tag is pushed
- **THEN** an existing release is skipped before building, otherwise publication requires successful checks and build using the tagged package's Blood pin

#### Scenario: Ineligible tag
- **WHEN** the tag mismatches the package or its commit is outside main
- **THEN** validation fails before building or publishing
