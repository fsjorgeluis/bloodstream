# ADR-0011 — Product versioning, single-package engine layout, and Blood toolchain pin

- **Status:** Accepted
- **Date:** 2027-01-01
- **Phase:** 1 (V1.1)
- **Related:** [ADR-0008](0008-hexagonal-architecture.md), [ADR-0009](0009-vertical-slices.md), supersedes [ADR-0010](0010-product-versioning-and-engine-layout.md), [DESIGN.md §3](../DESIGN.md#3-key-decisions), [DESIGN.md §5.1](../DESIGN.md#51-hexagonal-architecture-ports-and-adapters), [DESIGN.md §10](../DESIGN.md#10-performance-and-measurement)

## Context

V1.1 promotes the validated walking skeleton into the product paths `engine/` and
`apps/macos/`. ADR-0010 fixed three durable choices before the first product release: a
single Blood package layout, calendar-based product versioning compatible with Apple
bundle metadata, and an independent integer SQLite schema version. Those three decisions
remain valid and unchanged.

In addition, the product engine depends on a specific Blood compiler toolchain. Blood is
pre-1.0 (`0.0.x`), so minor/patch releases may change compiler behavior, internal cache or
migration formats, standard-library/package capabilities, and the `.Blood` package tags
(`bsqlite`, `fuzzy`) that track the compiler release. ADR-0010 also embedded the `0.0.26`
pin inside its accepted decision and consequences text, which cannot be edited without
breaking the ADR immutability rule, and would otherwise force a new ADR for every routine
compiler patch upgrade. Blood `0.0.30` is adopted as the pinned toolchain (`bsqlite` now
requires the local `.Random` capability; `.Blood` dependencies lock to `refs/tags/v0.0.30`).

## Decision

Supersede ADR-0010, carrying forward its architectural decisions unchanged and stating
how the Blood toolchain pin is governed.

### 1. Single Blood package with ring folders and namespaces

`engine/` is one Blood package (`engine/package.blood`, one `package.lock`):

- package name `bloodstream_engine`, toolchain `0.0.30`, entry
  `bloodstream_engine.app.main`, and only the dependencies the active slice uses (V1.1:
  `fuzzy` and `bsqlite`; `pkg/lua` returns with the product extension slice).
- folders mirror the hexagonal rings: `core/domain`, `core/ports`, `core/usecases`,
  `adapters/inbound/rpc`, `adapters/outbound/{index,search,sqlite}`, `app`, `tests`.
- namespaces mirror the folders: `bloodstream_engine.core.domain`,
  `bloodstream_engine.core.ports`, `bloodstream_engine.core.usecases`,
  `bloodstream_engine.adapters.inbound.rpc`,
  `bloodstream_engine.adapters.outbound.{index,search,sqlite}`, and
  `bloodstream_engine.app`. The dependency rule stays a review rule (`blood map --deps` /
  `blood lint` help); core imports no adapter, adapters depend on core, and only `app/` wires
  them.
- Splitting into a `workspace.blood` with separate packages and compile-time capability
  grants is deferred until engine scale justifies the manifests, locks, and grant wiring.
  Extensions remain runtime plugins loaded by an adapter behind a permission guard in Phase 3,
  never core imports.

### 2. Calendar product versioning

Product versions are semver-compatible UTC calendar versions:

- stable: `YYYY.MDD.P`;
- beta: `YYYY.MDD.P-beta.N`.

`MDD` is the UTC month without a leading zero followed by the zero-padded UTC day (`2026.303.0`
for March 3, `2026.1231.0` for December 31). `P` starts at `0` and increments for additional
releases on the same UTC day; `N` is the beta number. The V1.1 product version is
`2026.1231.0-beta.0`.

- `CFBundleShortVersionString` carries only the numeric `YYYY.MDD.P` (`2026.1231.0`) because
  Apple bundle versions require one to three period-separated integers; `CFBundleVersion` is a
  numeric build value (`202612310`).
- The full version `2026.1231.0-beta.0` is used in `engine/package.blood` `version`,
  `app.version()`, `system.hello` `engineVersion`, the CHANGELOG heading, and release tags.
- The JSON-RPC `protocol` version stays an independent integer (`1`).

### 3. Independent SQLite schema version

`meta.schema_version` is an integer migration counter, never a calendar version. The product
V1.1 schema starts at `1` with only `meta` and `usage`. Initialization rejects an existing
database whose `schema_version` is greater than the supported version with a stderr diagnostic
and non-zero exit, leaving the database unchanged. No migration from the disposable Phase 0
spike database (which wrote `schema_version` `2`) is provided; developers delete the old
database or use `BLOODSTREAM_DATA_DIR`.

### 4. Blood toolchain pin and upgrade rule

- The authoritative toolchain pin lives in `engine/package.blood` `toolchain` (`"0.0.30"` at
  the acceptance of this ADR). `engine/package.lock` tracks that toolchain: `.Blood`
  dependencies (`bsqlite`, `fuzzy`) lock to the matching `refs/tags/v<toolchain>` tag and
  commit via `blood pkg update` run with that compiler (`BLOOD_TOOLCHAIN=local` when invoking
  a side-by-side toolchain binary before `package.blood` is bumped, followed by `blood rewrite`
  and `blood load .`).
- `BLOOD_VERSION` in `engine/adapters/inbound/rpc/rpc.blood` is the single source of truth for
  `system.hello` `bloodVersion` (interpolated into the `handle_hello` response), and must match
  `toolchain` in `engine/package.blood`. CI and release workflows install the same version via
  `BLOOD_VERSION` in `.github/workflows/ci.yml` and `.github/workflows/release.yml`.
- `bsqlite` capability grants stay minimal and explicit: `caps: [.Clock, .Fs, .Random, .Stdio]`
  (`.Random` is local RNG for SQLite `random()`/`randomblob()`, never network access).
- Future Blood patch/minor upgrades are performed through explicit OpenSpec upgrade tasks
  that update `toolchain`, `package.lock`, `BLOOD_VERSION` and its test/script expectations,
  workflow `BLOOD_VERSION` env values, and current doc pins, verified by `blood check`,
  `blood test`, `swift test`, and the product build/verify scripts. Routine toolchain version
  bumps that leave sections 1–3 unchanged do **not** require a superseding ADR or edits to this
  ADR body; the version literals in sections 1 and 4 record the pin at acceptance time.

## Alternatives considered

| Alternative | Why not (or why not now) |
|-------------|--------------------------|
| Multi-package Blood workspace (`core`, `adapters`, `app`) with per-package caps | Enforces the dependency rule at compile time but adds manifests, locks, cross-package grants, and build friction for a ~1–2k line V1.1 engine; revisit only if drift appears. |
| Keep `0.x` versions or use four-segment dates | `0.x` does not communicate release cadence; four segments and leading-zero months violate semver/Apple bundle constraints. |
| Use calendar dates for `schema_version` | Conflates product releases with data migrations and breaks additive migration logic. |
| Migrate the disposable spike database automatically | The spike data is not product data; rejecting newer schemas is simpler and protects user data from silent mixing. |
| Edit ADR-0010's `0.0.26` strings in place on each upgrade | Violates the ADR immutability rule (accepted ADRs are only superseded, never rewritten). |
| Require a superseding ADR for every Blood patch bump | Creates ADR churn for routine compiler pin updates already tracked by OpenSpec tasks, `package.blood`, `package.lock`, and OpenSpec specs; reserve supersession for changes to layout, versioning, schema policy, or pin policy. |

## Consequences

- **Positive:** one manifest/lock keeps builds simple while ring folders/namespaces express the
  architecture; product versions are human-readable and semver/Apple compatible; SQLite
  migrations remain explicit integer steps; newer databases fail loudly instead of corrupting;
  the Blood compiler pin has one manifest source of truth and an explicit, auditable upgrade
  path that does not rewrite accepted ADR history.
- **Negative / costs:** the dependency rule is enforced by review rather than the compiler; each
  release day needs a new numeric bundle version; the old spike database must be deleted or
  overridden by developers moving to the product engine; Blood pre-1.0 upgrades still require
  dedicated OpenSpec changes to absorb breaking stdlib/package changes (such as new `bsqlite`
  capability requirements) and lockfile regeneration.
- **Things to keep in mind:** set `CFBundleShortVersionString` to the numeric `YYYY.MDD.P`
  portion and `CFBundleVersion` to the numeric build value; the full beta version stays in
  `engine/package.blood`, `system.hello`, `CHANGELOG.md`, and the release tag. Keep
  `package.lock` aligned with `toolchain` in `engine/package.blood` (and `BLOOD_VERSION` in
  `rpc.blood` and workflow env); do not add unused adapters or dependencies before their slice.
  Do not rewrite ADR-0010 or this ADR body on later pin bumps; supersede with a new ADR only if
  the decisions in sections 1–4 themselves change.

## Validation

- `(cd engine && blood check && blood test)` passes with namespaces matching the ring layout and
  no adapter imports in `core/`, with `engine/package.lock` locking `bsqlite` and `fuzzy` to the
  pinned Blood release tag/commit.
- `system.hello` reports protocol `1`, engine version `2026.1231.0-beta.0`, and `bloodVersion`
  equal to `BLOOD_VERSION` (`0.0.30` at acceptance); `scripts/build_run.sh --no-open` produces a
  bundle whose `Info.plist` reports `CFBundleShortVersionString` `2026.1231.0` and
  `CFBundleIdentifier` `com.bloodstream.app`, within the 20 MB app size budget, and passes
  `codesign --verify --deep --strict`.
- sqlite adapter tests and `scripts/verify_state.sh` verify fresh `schema_version` `1` with only
  `meta`/`usage`, persistence across `kill -9` restart, `0700`/`0600` permissions, and rejection
  of a newer schema without modifying the database.
- Supersede this ADR if the engine outgrows a single package, a release needs a different
  version/bundle mapping, schema-version policy changes, or toolchain pin policy changes.
