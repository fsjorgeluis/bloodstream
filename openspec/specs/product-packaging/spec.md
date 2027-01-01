# product-packaging Specification

## Purpose
Defines how the product Bloodstream.app is built, assembled, versioned, and signed from the
repository's product paths so a clean checkout can produce a runnable launcher bundle.

## Requirements

### Requirement: Product app bundle from product sources
A clean checkout SHALL build the product `Bloodstream.app` from `engine/` and `apps/macos/`
without reading anything under `.local/`. The build MUST compile the Blood engine and Swift shell
in release configuration, assemble `Bloodstream.app` with the shell executable at
`Contents/MacOS/Bloodstream` and the engine executable `bloodstream-engine` in the same
directory, write the product `Info.plist` from `apps/macos/Resources/`, ad-hoc sign the bundle,
and verify the signature. A development entry script under `scripts/` MUST support building
without opening the app when requested.

#### Scenario: Clean-checkout product build
- **WHEN** a developer runs the product build script from a clean checkout with Blood `0.0.30` and the Swift 6.4 toolchain and `.local/` absent
- **THEN** the script builds both executables in release configuration, assembles and ad-hoc signs `Bloodstream.app`, and the signature verification succeeds

#### Scenario: Bundle layout and identity
- **WHEN** the assembled bundle is inspected
- **THEN** `Contents/MacOS/` contains both `Bloodstream` and `bloodstream-engine`, and `Info.plist` declares bundle identifier `com.bloodstream.app`, `LSUIElement` true, and minimum system version `15.0`

#### Scenario: Build without opening
- **WHEN** the build script is invoked with `--no-open`
- **THEN** it produces the signed bundle and does not launch `Bloodstream.app`

### Requirement: Calendar product versioning
The product version SHALL use UTC calendar versions compatible with semver syntax: stable
`YYYY.MDD.P` and beta `YYYY.MDD.P-beta.N`, where `MDD` is the UTC month without leading zeroes
followed by the zero-padded UTC day (for example `2026.303.0` for March 3 and `2026.1231.0` for
December 31), `P` starts at `0` and increments for additional releases on the same UTC day, and
`N` is the beta number. The product beta version for this slice MUST be `2026.1231.0-beta.0`.
`CFBundleShortVersionString` MUST contain only the numeric `YYYY.MDD.P` portion, valid as one to
three period-separated integers; the full beta version MUST be used in `CHANGELOG.md`, release
tags, and the engine's `system.hello` `engineVersion`. The SQLite `schema_version` MUST remain an
independent integer migration counter and MUST NOT use calendar versions.

#### Scenario: Slice beta version
- **WHEN** the V1.1 product bundle and engine are built
- **THEN** `CFBundleShortVersionString` is `2026.1231.0`, `engineVersion` reported by `system.hello` is `2026.1231.0-beta.0`, and `protocol` remains `1`

#### Scenario: Date formatting constraints
- **WHEN** a future version is formed for a UTC date
- **THEN** the middle slot uses the month without leading zeroes plus the two-digit day, never a leading-zero month or four period-separated segments

#### Scenario: App size budget
- **WHEN** the release `Bloodstream.app` bundle is measured on the reference machine
- **THEN** its size is ≤ 20 MB excluding index and cache and the measurement is recorded with machine and build metadata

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
