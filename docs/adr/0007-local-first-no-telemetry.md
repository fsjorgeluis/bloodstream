# ADR-0007 — Local-first: no accounts, no cloud, no telemetry

- **Status:** Accepted
- **Date:** 2026-12-30
- **Phase:** 1+
- **Related:** [DESIGN.md §9](../DESIGN.md#9-permissions-and-security), [FEATURES.md](../FEATURES.md)

## Context

The project wants to avoid recurring subscriptions and let people use the AI tools they already
have. A launcher also sees sensitive data: clipboard, files, search history, AI context. Many
launchers are closed-source and offer cloud features (sync, organizations, paid AI credits).

Bloodstream does not need a backend to work: AI runs through the provider configured by the user,
and extensions are local Lua scripts.

## Decision

- **No own backend, no accounts, no sign-in, no cloud sync.**
- **No telemetry or analytics**; no automatic update checks (the updater runs only on request or
  with explicit opt-in).
- **Local data only:** `~/Library/Application Support/Bloodstream/` with `0700` directory
  permissions and `0600` files; blobs keyed by hash; configurable retention and a full "delete all
  data" action in Settings.
- **No network by default:** traffic happens only when a visible action triggers it (a request to
  the user's configured AI provider, HTTP from an extension with `net.http` permission and an
  allowlisted domain, opt-in updater).
- **Filtered clipboard:** items marked confidential/transient by macOS are ignored; the user can
  pause capture; data never leaves the machine.
- **Extensions have no system access** without explicit permissions granted by the user.
- **AI privacy:** Bloodstream never stores provider credentials; the context sent to the AI is
  shown to the user before sending.

## Alternatives considered

| Alternative | Why not |
|-------------|---------|
| Backend with accounts (even free) | Maintenance cost, security surface, and contradicts the goal of avoiding subscription services. |
| Optional sync via iCloud/file | Not needed for v1; manual export/import can be added in Phase 6 without a backend. |
| Opt-in anonymous telemetry | Does not offset the complexity and distrust it creates for this kind of app; Phase 0 metrics are local. |
| Own database encryption in v1 | Blood's cryptography is unaudited; macOS disks are already encrypted with FileVault. Revisit post-1.0 with an audited library if there is demand. |

## Consequences

- **Positive:** privacy by design, no recurring costs, no secrets to leak, easier to audit, aligns
  with "use the AI tools I already have".
- **Negative:** no cross-device sync, organizations, or team features; no analytics means
  usage/failure metrics rely on voluntary reports.
- **Things to keep in mind:** clearly document in the README what is stored and where; provide a
  "delete all data" button; keep the updater opt-in and transparent.

## Validation

Security/privacy review at the end of each phase: verify there is no unexplained outbound traffic
(`nettop`/firewall), no sensitive content in logs, correct directory permissions, and that "delete
data" removes database, blobs, and caches.
