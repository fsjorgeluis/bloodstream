import Foundation

enum PanelContentState: Equatable {
    case emptyQuery
    case results
    case noResults(query: String)
    case engineUnavailable
}

enum PanelFlowBarState: Equatable {
    case results
    case calculatorResult
    case calculatorError
    case emptyQuery
    case noResults
    case engineError
}

enum SelectedResultAction: Equatable {
    case copy(String)
    case run(id: String, action: String)
    case none

    static func resolve(_ result: AppResult) -> SelectedResultAction {
        if result.kind == "calculator" {
            guard result.status == "ok", let copyValue = result.copyValue else { return .none }
            return .copy(copyValue)
        }
        return .run(id: result.id, action: result.defaultAction.isEmpty ? "open" : result.defaultAction)
    }
}

struct FlowBarHint: Equatable {
    let keyGlyph: String
    let label: String
    let accessibilityLabel: String
    let isEnabled: Bool
}

enum FlowBarModel {
    static func hints(for state: PanelFlowBarState) -> [FlowBarHint] {
        let navigateEnabled = state != .engineError
        let openEnabled = state == .results || state == .calculatorResult
        let key = state == .calculatorResult ? PanelStrings.footerCopyLabel : PanelStrings.footerOpenLabel
        let keyAccessibility = state == .calculatorResult ? PanelStrings.footerCopyAccessibilityLabel : PanelStrings.footerOpenAccessibilityLabel
        return [
            FlowBarHint(
                keyGlyph: PanelStrings.footerNavigateKeyGlyph,
                label: PanelStrings.footerNavigateLabel,
                accessibilityLabel: PanelStrings.footerNavigateAccessibilityLabel,
                isEnabled: navigateEnabled
            ),
            FlowBarHint(
                keyGlyph: PanelStrings.footerOpenKeyGlyph,
                label: key,
                accessibilityLabel: keyAccessibility,
                isEnabled: openEnabled
            ),
            FlowBarHint(
                keyGlyph: PanelStrings.footerCloseKeyGlyph,
                label: PanelStrings.footerCloseLabel,
                accessibilityLabel: PanelStrings.footerCloseAccessibilityLabel,
                isEnabled: true
            ),
        ]
    }
}

struct PanelPresentation: Equatable {
    let content: PanelContentState
    let flowBar: PanelFlowBarState
    let hasListArea: Bool
    let enterEnabled: Bool

    var showsResults: Bool {
        if case .results = content { return true }
        return false
    }

    var showsNoResults: Bool {
        if case .noResults = content { return true }
        return false
    }

    var showsEngineError: Bool {
        content == .engineUnavailable
    }

    static func make(session: QuerySession, engineUnavailable: Bool) -> PanelPresentation {
        if engineUnavailable {
            return PanelPresentation(
                content: .engineUnavailable,
                flowBar: .engineError,
                hasListArea: true,
                enterEnabled: false
            )
        }
        switch session.displayState {
        case .blank:
            return PanelPresentation(
                content: .emptyQuery,
                flowBar: .emptyQuery,
                hasListArea: false,
                enterEnabled: false
            )
        case .noResults:
            return PanelPresentation(
                content: .noResults(query: session.trimmedQuery),
                flowBar: .noResults,
                hasListArea: true,
                enterEnabled: false
            )
        case .results:
            return PanelPresentation(
                content: .results,
                flowBar: .results,
                hasListArea: true,
                enterEnabled: true
            )
        }
    }
}
