<p align="center">
  <picture>
    <source media="(prefers-color-scheme: dark)" srcset="docs/assets/banner.png">
    <source media="(prefers-color-scheme: light)" srcset="docs/assets/banner_light.png">
    <img src="docs/assets/banner_light.png" alt="Bloodstream — Your Mac, one keystroke away." width="100%">
  </picture>
</p>

[![CI](https://github.com/fsjorgeluis/bloodstream/actions/workflows/ci.yml/badge.svg?branch=main)](https://github.com/fsjorgeluis/bloodstream/actions/workflows/ci.yml) [![Latest release](https://img.shields.io/github/v/release/fsjorgeluis/bloodstream?include_prereleases&label=release)](https://github.com/fsjorgeluis/bloodstream/releases) [![License: MIT](https://img.shields.io/badge/License-MIT-yellow.svg)](LICENSE) ![Platform](https://img.shields.io/badge/platform-macOS%2015%2B%20Apple%20Silicon-lightgrey) [![Swift 6.4](https://img.shields.io/badge/Swift-6.4-F05138?logo=swift&logoColor=white)](https://www.swift.org/) [![Blood 0.0.30](https://img.shields.io/badge/Blood-0.0.30-8B0000)](https://blood-lang.org/) [![Lua 5.1](https://img.shields.io/badge/Lua-5.1-2C2D72?logo=lua&logoColor=white)](https://www.lua.org/)

# Bloodstream

**Your Mac, one keystroke away.**

Bloodstream is a fast, local-first launcher for macOS. Press a shortcut and a single panel gives
you your apps, commands, calculator, clipboard history, snippets, quicklinks, files, and safe
extensions — all from the keyboard, without switching context.

No account. No subscription. No telemetry.

> **Status:** Bloodstream is in early development (Phase 1 — launcher MVP). V1.2 adds a numeric
> calculator to the V1.1 local app launcher. V1.3 Settings, shortcut, appearance, Spotlight handoff,
> and login controls are in progress. Lua extensions, AI providers, and file search arrive in later
> slices. See the [roadmap](docs/ROADMAP.md) for current scope.

## Why Bloodstream

- **Instant by design.** A native macOS panel that appears in a keystroke and answers as you type.
  Built for real daily use, measured on every release instead of assumed.
- **A complete free core.** Apps, commands, calculator, clipboard history, snippets, quicklinks,
  file search, and extensions are part of the product.
- **Private by default.** No accounts, no cloud sync, no telemetry. Your data stays on your Mac.
- **AI on your terms.** Bring the AI tools you already use — OpenCode, Claude, Gemini, or any
  compatible command. AI is optional; without it, every other feature still works.
- **Extensions that are safe by design.** Small Lua extensions run with explicit permissions and
  clear limits, so one misbehaving script can never take down the launcher.

## What you can do

- **Launch anything.** Search apps and commands with fuzzy matching that learns from how you use
  them. Hit Enter and go.
- **Stay in flow.** Clipboard history, snippets, and quicklinks keep repeated text and favorite
  destinations one keystroke away.
- **Do quick math and system actions.** A calculator and everyday system commands built into the
  same panel.
- **Find your files.** Search file names from a local index without sending anything off-device.
- **Extend it your way.** Write small Lua extensions that add commands, views, storage, clipboard
  actions, and notifications — each with permissions you can see.
- **Ask AI when you want.** Stream a response or run a quick action through your own configured
  provider, with cancellation and no stored credentials.

## Built for the Mac

Bloodstream pairs a native Swift/AppKit shell with a portable Blood engine that handles indexing,
search, storage, extensions, and the AI bridge. The result is a launcher that feels at home on
macOS while keeping its core logic testable and fast.

## Roadmap

| Phase | Focus |
|-------|-------|
| **0** | Validate the technical foundations |
| **1** | Launcher MVP — apps, commands, calculator, ranking |
| **2** | Productivity — clipboard history, snippets, quicklinks, system actions |
| **3** | Lua extensions and an extension SDK |
| **4** | Optional AI through user-provided providers |
| **5** | File search and system integration |
| **6** | 1.0 — polish, accessibility, packaging, updates |

Full detail: [docs/ROADMAP.md](docs/ROADMAP.md).

## Documentation

- [docs/ROADMAP.md](docs/ROADMAP.md) — phases, hypotheses, and delivery milestones.
- [docs/FEATURES.md](docs/FEATURES.md) — the feature catalog and non-functional targets.
- [docs/DESIGN.md](docs/DESIGN.md) — architecture, protocol, data model, and extension API.
- [docs/UI_DESIGN.md](docs/UI_DESIGN.md) — visual language, tokens, panel anatomy, and UI copy.
- [docs/adr/README.md](docs/adr/README.md) — architecture decision records.

## Development (V1.2)

Requirements: macOS 15+ Apple Silicon. Product and build tool versions are tracked in
[`versions.json`](versions.json) and synchronized into the native manifests by
`scripts/sync_versions.sh`. Product code lives in `engine/` (single hexagonal Blood package) and
`apps/macos/` (SwiftPM shell).

```sh
# Synchronize version metadata after editing versions.json; verify without writing
scripts/sync_versions.sh
scripts/sync_versions.sh --check

# Build the release engine + shell, assemble and ad-hoc sign dist/Bloodstream.app, and open it
scripts/build_run.sh
# Build/assemble/sign without opening
scripts/build_run.sh --no-open

# Engine checks and tests
(cd engine && blood check && blood test)

# Shell release build and tests
(cd apps/macos && swift build -c release && swift test)

# Release engine RPC smoke (hello/ping/app query) and persistence/permissions check
scripts/smoke_rpc.sh
scripts/verify_state.sh
scripts/engine_contract_test.sh

# Release benchmarks: snapshot, app panel N=100, idle-app, soak (raw data in .local/bench/)
scripts/bench_v1_1.sh app
scripts/bench_v1_1.sh snapshot
```

GitHub Actions CI (`.github/workflows/ci.yml`) runs **only on pushes to `main`** (plus manual
dispatch), not on every PR commit. It checks version synchronization, reads the Blood pin from
the checked-out `engine/package.blood`, then on the standard macOS 15 arm64 runner runs engine
and Swift tests, builds/ad-hoc-signs
`Bloodstream.app`, verifies bundle identity/size, runs the RPC smoke/contract/state scripts, and
uploads the zipped app as a build artifact. Release runs only after a maintainer pushes a
matching `v<package.blood version>` tag whose commit is merged into `main`. It skips an already
published release, checks synchronization before building, and creates a prerelease for beta
versions. After the version change is merged and CI passes, run `scripts/tag_release.sh --dry-run`
to check clean/up-to-date `main`, synchronized version files, `CHANGELOG.md`, and tag absence;
then run `scripts/tag_release.sh` to create and push the annotated tag.

Local data lives in `~/Library/Application Support/Bloodstream/bloodstream.db` (directory
`0700`, database `0600`, product schema `version` `1`); tests and benchmarks override it with
`BLOODSTREAM_DATA_DIR`. If an old Phase 0 spike database (schema `2`) exists in the default data
dir, delete it or use `BLOODSTREAM_DATA_DIR` — the product engine rejects newer schemas with a
stderr diagnostic and non-zero exit. Phase 0 spike code remains local-only under `.local/spikes/`
and is not required for product builds.

## License

[MIT](LICENSE) © Jorge Fernández
