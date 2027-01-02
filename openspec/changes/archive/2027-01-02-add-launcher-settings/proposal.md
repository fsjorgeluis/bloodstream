## Why

V1.3 lets people summon Bloodstream with their preferred shortcut and have it ready at login. The demo changes the shortcut live, adopts a custom Spotlight combination, adjusts appearance and verifies persistence after restart and login.

## What Changes

- Add accessible Settings from the menu bar and launcher, with immediate appearance, accent and transparency changes.
- Record, reset and recover shortcuts while preserving a working binding on failure.
- Investigate reversible Spotlight shortcut replacement. Offer a toggle only where proven reliable, otherwise guide the user through macOS settings.
- Show actual login item status and support silent startup. Searchable settings commands remain in V1.4.

## Capabilities

### New Capabilities

- `launcher-settings` — Preferences, shortcut recording, Spotlight handoff and login behavior.

### Modified Capabilities

- `launcher-panel` — Use the active shortcut and selected visual preferences while preserving defaults and focus.

## Impact

Swift shell and tests only. Preserve engine, schema, RPC and dependencies. Check H5 and RNF-01/02/04/05/06/09. Update README and docs/{ROADMAP,FEATURES,DESIGN,UI_DESIGN}.md for L-01, S-01, S-02 and the limited S-06 controls.
