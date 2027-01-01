## 1. Icon orientation fix

- [x] 1.1 Update `ResultRowView` icon drawing in `apps/macos/Sources/Panel/PanelComponents.swift` to respect the flipped row context while keeping existing metrics and theme treatment.
- [x] 1.2 Add `apps/macos/Tests/BloodstreamTests/ResultRowRenderingTests.swift` with an asymmetric two-tone icon regression test; confirm it fails with the old draw call and passes with the fix.

## 2. Banner assets and verification

- [x] 2.1 Replace `docs/assets/banner.png` and `docs/assets/banner_light.png` with banners showing real app icons in the result rows, preserving 1600x400 dimensions and README references.
- [x] 2.2 Run `cd apps/macos && swift test` (all tests green) and `openspec validate fix-result-icon-orientation --strict`.
