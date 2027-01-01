import Foundation

struct VersionFile: Decodable {
    let product: String
    let blood: String
}

enum ProjectVersions {
    static let current: VersionFile = {
        let root = URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent()
            .deletingLastPathComponent()
            .deletingLastPathComponent()
            .deletingLastPathComponent()
            .deletingLastPathComponent()
        let url = root.appendingPathComponent("versions.json")
        do {
            return try JSONDecoder().decode(VersionFile.self, from: Data(contentsOf: url))
        } catch {
            fatalError("Unable to load versions.json: \(error)")
        }
    }()
}
