# macOS app — Swift shell

Native macOS shell for Bloodstream. It owns everything that touches macOS and the panel UI, and
talks to the Blood engine over JSON-RPC 2.0 / NDJSON on stdio (ADR-0004).

The shell is a driving adapter outside the engine. It is **not** fully hexagonal (ADR-0008): keep
light module boundaries and add protocol seams only where tests need them.

## Layout

```
apps/macos/
  Package.swift     # executable Bloodstream + BloodstreamTests (settings from root versions.json)
  Sources/
    main.swift
    App/            # AppDelegate, lifecycle, composition root, menu bar item
    EngineClient/   # engine process supervision + JSON-RPC transport + DTOs
    Panel/          # non-activating NSPanel, visual tokens, search field, results list, flow bar
    Hotkey/         # global hotkey registration
    Clipboard/      # (Phase 2) NSPasteboard watcher and filtering
    Settings/       # (Phase 1/6) preferences window and persistence
    Permissions/    # (Phase 5/6) Accessibility / Full Disk Access checks and onboarding helpers
    Views/          # (Phase 3) renders declarative views from extensions (ui.render)
  Tests/BloodstreamTests/  # XCTest targets
  Resources/Info.plist     # product bundle identity and metadata
  Resources/AppIcon.icns   # app icon generated from docs/assets/icon.png
```

Visual language, tokens, panel anatomy, UI copy, and appearance preferences are defined in
[docs/UI_DESIGN.md](../../docs/UI_DESIGN.md) ("pulse / stream"); the panel consumes those tokens
from `Panel/PanelTheme.swift`, `Panel/PanelMetrics.swift`, and `Panel/PanelStrings.swift`.

## Commands

Run from `apps/macos/`:

```sh
swift build -c release
swift test
```

Build/run the product bundle from the repository root with `scripts/build_run.sh`
(`--no-open` builds and signs without launching). Tests cover `EngineClient` against fake
transports and the app-only panel/session model; `PanelThemeTests` cover token resolution.

`Updater/` is added in Phase 6 (own ad-hoc updater; see ROADMAP V6.3). `AI/` provider settings live
under `Settings/` until the Phase 4 UI grows enough to split.

## Conventions

- **Dependency direction:** `App` wires everything; `Panel`, `Views`, `Settings`, `Clipboard`, and
  `Hotkey` never launch the engine directly — they go through `EngineClient`.
- **Only `EngineClient`** knows JSON-RPC, framing, request ids, and engine restart. DTOs live
  there and are mapped to UI state types at the boundary.
- **No business logic in views.** Ranking, calculator, clipboard retention, extension state, and
  AI requests belong to the engine.
- **macOS-only work stays here:** `NSWorkspace`, `NSPasteboard`, `NSPanel`, `RegisterEventHotKey`,
  TCC permissions, icons, opening/revealing files.
- **No binaries over RPC.** Icons/images come from `NSWorkspace` or files referenced by path/hash.
- **Testing:** `EngineClient` against a fake transport; clipboard filtering tests (ignored
  concealed/transient/auto-generated types); panel lifecycle and hotkey tests.
- **Packaging:** builds are ad-hoc signed; Developer ID signing and notarization are deferred (see
  ROADMAP V6.3).
