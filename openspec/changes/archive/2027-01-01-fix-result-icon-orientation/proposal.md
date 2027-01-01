## Why

Application result rows currently draw their icons vertically inverted because the row view uses flipped coordinates while `NSImage.draw(in:)` ignores the flipped context. The launcher UI also ships concept banners whose result rows omit app icons, so they no longer represent the real panel.

## What Changes

- Draw app result icons upright in the flipped `ResultRowView` without changing row geometry, colors, spacing, or theme tokens.
- Add a focused rendering regression test using an asymmetric two-tone icon to assert the icon's top and bottom render in the correct orientation.
- Replace the dark and light README banner assets with copies that include real app icons (Terminal, Calculator, Notes) in the result rows, keeping the existing banner dimensions and composition.

## Capabilities

### New Capabilities

### Modified Capabilities
- `launcher-panel`: clarify that result-row app icons render upright in their natural orientation.

## Impact

- Shell: `apps/macos/Sources/Panel/PanelComponents.swift`, `apps/macos/Tests/BloodstreamTests/ResultRowRenderingTests.swift`.
- Assets: `docs/assets/banner.png`, `docs/assets/banner_light.png` (README references unchanged).
- No engine, RPC, protocol, schema, dependency, or settings changes.
