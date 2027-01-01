## Context

Blood and SwiftPM require native manifests. ADR-0011 governs product versions and toolchain upgrades.

## Goals / Non-Goals

Preserve direct builds and current versions. Exclude automatic upgrades, protocol and SQLite counters, historical evidence and dependency resolution.

## Decisions

- Commit root `versions.json` with product, blood, swift.{version,tools,language}, xcode and macos. Swift compiler and Xcode record verified environments only. Keep tools and language mode independent.
- Use Python standard library in `scripts/sync_versions.sh`. Validate all inputs and target matches before writing. Commit synchronized native values so direct builds need no setup. Strip the beta suffix for the short version and remove dots from that result for the build. Read expectations dynamically in scripts and use synthetic fixtures where possible.
- Run read-only `--check` before CI builds and tagging. Both workflows read Blood from the checked-out package after checkout. Test pin extraction against the old tag without requiring JSON there. Historical workflows remain unchanged.
- Remove the main trigger from Release to avoid rebuilding prior tags. Keep the ancestry and parity checks. Skip published tags early and fail on lookup errors other than absence.

## Risks / Trade-offs

A tag pushed before merge gets no automatic retry on merge. Keep the clean, up-to-date main guard in the manual tagging script.
