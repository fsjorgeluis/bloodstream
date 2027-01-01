import Foundation

/// Centralized English UI copy and accessibility labels (docs/UI_DESIGN.md §5).
enum PanelStrings {
    static let searchPlaceholder = "Search applications…"
    static let searchAccessibilityLabel = "Search applications"

    static let noResultsBody = "Try a different name."
    static func noResultsTitle(for query: String) -> String {
        "No applications match “\(query)”"
    }
    static func noResultsAccessibilityLabel(for query: String) -> String {
        "\(noResultsTitle(for: query)). \(noResultsBody)"
    }

    static let engineErrorTitle = "Engine unavailable"
    static let engineErrorBody = "Bloodstream can’t reach its search engine. It will retry automatically."
    static var engineErrorAccessibilityLabel: String {
        "\(engineErrorTitle). \(engineErrorBody)"
    }

    static let footerNavigateLabel = "Navigate"
    static let footerOpenLabel = "Open"
    static let footerCopyLabel = "Copy"
    static let footerCloseLabel = "Close"
    static let footerNavigateKeyGlyph = "↑↓"
    static let footerOpenKeyGlyph = "↵"
    static let footerCloseKeyGlyph = "Esc"
    static let footerNavigateAccessibilityLabel = "Navigate, Up Arrow Down Arrow"
    static let footerOpenAccessibilityLabel = "Open, Return"
    static let footerCopyAccessibilityLabel = "Copy result, Return"
    static let footerCloseAccessibilityLabel = "Close, Escape"

    static let resultsAccessibilityLabel = "Results"

    static func rowAccessibilityLabel(title: String, subtitle: String) -> String {
        let trimmedSubtitle = subtitle.trimmingCharacters(in: .whitespacesAndNewlines)
        if trimmedSubtitle.isEmpty {
            return "\(title), application"
        }
        return "\(title), \(trimmedSubtitle), application"
    }

    static func calculatorRowAccessibilityLabel(status: String?, title: String, expression: String) -> String {
        if status == "error" {
            return "Calculator error: \(title)"
        }
        return "Calculator result: \(title), expression \(expression)"
    }
}
