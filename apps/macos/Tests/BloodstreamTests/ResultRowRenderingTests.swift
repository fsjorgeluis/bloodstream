import XCTest
import AppKit
@testable import Bloodstream

final class ResultRowRenderingTests: XCTestCase {
    private func twoToneIcon() -> NSImage {
        let size = NSSize(width: PanelMetrics.iconSize, height: PanelMetrics.iconSize)
        return NSImage(size: size, flipped: false) { rect in
            NSColor(srgbRed: 1, green: 0, blue: 0, alpha: 1).setFill()
            NSRect(x: 0, y: rect.height / 2, width: rect.width, height: rect.height / 2).fill()
            NSColor(srgbRed: 0, green: 0, blue: 1, alpha: 1).setFill()
            NSRect(x: 0, y: 0, width: rect.width, height: rect.height / 2).fill()
            return true
        }
    }

    func testResultRowDrawsIconUprightInFlippedRow() throws {
        let theme = PanelTheme(appearance: .light)
        let rowHeight = PanelMetrics.rowHeight
        let row = ResultRowView(frame: NSRect(x: 0, y: 0, width: 240, height: rowHeight))
        let app = AppResult(
            id: "app",
            kind: "app",
            title: "Test",
            subtitle: "Subtitle",
            path: "/tmp/Test.app",
            score: 1,
            actions: ["open"],
            defaultAction: "open",
            status: nil,
            copyValue: nil
        )
        row.configure(with: app, displayTitle: "Test", icon: twoToneIcon(), theme: theme, isSelected: false)
        row.layoutSubtreeIfNeeded()

        let rep = try XCTUnwrap(row.bitmapImageRepForCachingDisplay(in: row.bounds))
        row.cacheDisplay(in: row.bounds, to: rep)

        let scaleX = CGFloat(rep.pixelsWide) / row.bounds.width
        let scaleY = CGFloat(rep.pixelsHigh) / row.bounds.height
        let iconMinX = PanelMetrics.selectionFillInsetHorizontal + PanelMetrics.rowContentInset
        let iconMinY = (rowHeight - PanelMetrics.iconSize) / 2
        let centerX = Int((iconMinX + PanelMetrics.iconSize / 2) * scaleX)
        let topY = Int((iconMinY + 5) * scaleY)
        let bottomY = Int((iconMinY + PanelMetrics.iconSize - 5) * scaleY)

        let top = try XCTUnwrap(rep.colorAt(x: centerX, y: topY)?.usingColorSpace(.sRGB))
        let bottom = try XCTUnwrap(rep.colorAt(x: centerX, y: bottomY)?.usingColorSpace(.sRGB))

        XCTAssertGreaterThan(top.redComponent, top.blueComponent, "Icon top half must render upright (red)")
        XCTAssertGreaterThan(bottom.blueComponent, bottom.redComponent, "Icon bottom half must render upright (blue)")
    }
}
