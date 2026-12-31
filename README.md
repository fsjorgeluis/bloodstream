# Bloodstream

**Your Mac, one keystroke away.**

Bloodstream is a fast, local-first launcher for macOS. Press a shortcut and a single panel gives
you your apps, commands, calculator, clipboard history, snippets, quicklinks, files, and safe
extensions — all from the keyboard, without switching context.

No account. No subscription. No telemetry.

> **Status:** Bloodstream is in early development (Phase 0 — technical validation). There is no
> installable build yet. See the [roadmap](docs/ROADMAP.md) for what is coming next.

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
| **6** | 1.0 — polish, accessibility, signing, updates |

Full detail: [docs/ROADMAP.md](docs/ROADMAP.md).

## Documentation

- [docs/ROADMAP.md](docs/ROADMAP.md) — phases, hypotheses, and delivery milestones.
- [docs/FEATURES.md](docs/FEATURES.md) — the feature catalog and non-functional targets.
- [docs/DESIGN.md](docs/DESIGN.md) — architecture, protocol, data model, and extension API.
- [docs/adr/README.md](docs/adr/README.md) — architecture decision records.

## License

[MIT](LICENSE) © Jorge Fernández
