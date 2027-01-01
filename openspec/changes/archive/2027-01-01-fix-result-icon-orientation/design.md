## Context

`ResultRowView` is flipped so row layout and text coordinates match the panel's top-down anatomy. Its icon draw call used `NSImage.draw(in:from:operation:fraction:)`, which does not honor a flipped graphics context and therefore draws the image vertically mirrored. The fix stays inside the existing row component and keeps all metrics, theme tokens, and icon caching untouched.

## Decisions

- Use `NSImage.draw(in:from:operation:fraction:respectFlipped:hints:)` with `respectFlipped: true` so AppKit maps the icon to the row's flipped coordinate system while preserving the existing 28 pt icon rect.
- Add a rendering regression test in `ResultRowRenderingTests` that configures `ResultRowView` with a red-over-blue icon and inspects rendered pixels of the row's cached bitmap. The test fails with the old draw call and passes with `respectFlipped: true`.
- Generate replacement banner assets from the existing 1600x400 banners at `.local/visual/`, adding real macOS icons from `NSWorkspace` to the Terminal, Calculator, and Notes rows and shifting row text to preserve the real icon-gap layout.

## Risks

- None expected: row geometry, icon size, typography, and theme colors are unchanged; only image orientation and documentation banner pixels change.
