import Foundation

enum QueryDisplayState: Equatable {
    case blank
    case results
    case noResults
}

struct QueryUpdate: Equatable {
    let generation: Int
    let text: String
}

final class QuerySession {
    private(set) var generation: Int = 0
    private(set) var acceptedGeneration: Int = -1
    private(set) var currentText: String = ""
    private(set) var results: [AppResult] = []
    private(set) var displayState: QueryDisplayState = .blank

    var trimmedQuery: String {
        currentText.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    @discardableResult
    func textChanged(_ text: String) -> QueryUpdate? {
        currentText = text
        generation += 1
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else {
            results = []
            displayState = .blank
            return nil
        }
        return QueryUpdate(generation: generation, text: trimmed)
    }

    /// Request descriptor for reissuing the current query after an engine restart without
    /// consuming a new generation.
    func currentRequest() -> QueryUpdate? {
        let trimmed = currentText.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return nil }
        return QueryUpdate(generation: generation, text: trimmed)
    }

    @discardableResult
    func accept(generation responseGeneration: Int, items: [AppResult]) -> Bool {
        guard responseGeneration == generation else { return false }
        acceptedGeneration = responseGeneration
        results = items
        displayState = items.isEmpty ? .noResults : .results
        return true
    }
}

enum PanelSelection {
    static func clamped(current: Int, delta: Int, count: Int) -> Int? {
        guard count > 0 else { return nil }
        if current < 0 { return 0 }
        return max(0, min(count - 1, current + delta))
    }
}
