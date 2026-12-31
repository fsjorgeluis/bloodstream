# macOS app — Swift shell

Native macOS shell for Bloodstream. It owns everything that touches macOS and the panel UI, and
talks to the Blood engine over JSON-RPC 2.0 / NDJSON on stdio (ADR-0004).

The shell is a driving adapter outside the engine. It is **not** fully hexagonal (ADR-0008): keep
light module boundaries and add protocol seams only where tests need them.

## Layout

```
apps/macos/
  Sources/
    App/            # AppDelegate, lifecycle, composition root, menu bar item
    EngineClient/   # engine process supervision + JSON-RPC transport + DTOs
    Panel/          # non-activating NSPanel, input field, result list, keyboard navigation
    Hotkey/         # global hotkey registration
    Clipboard/      # NSPasteboard watcher and filtering
    Settings/       # preferences window and persistence
    Permissions/    # Accessibility / Full Disk Access checks and onboarding helpers
    Views/          # renders declarative views from extensions (ui.render)
  Tests/            # XCTest targets
  Resources/        # Info.plist, entitlements, assets
```

`Updater/` is added in Phase 6 (Sparkle). `AI/` provider settings live under `Settings/` until the
Phase 4 UI grows enough to split.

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
- **Packaging:** development builds are ad-hoc signed; Developer ID signing and notarization are
  Phase 6 work.
