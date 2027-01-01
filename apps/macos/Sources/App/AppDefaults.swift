import Foundation

/// Runtime preference store. Normal launches use the app's standard defaults domain; E2E
/// launches point at an isolated suite supplied by the harness so tests never touch real state.
enum AppDefaults {
    static let e2eSuiteEnvironmentKey = "BLOODSTREAM_E2E_DEFAULTS_SUITE"
    static let e2eSuitePrefix = "com.bloodstream.e2e."

    static func resolve(environment: [String: String] = ProcessInfo.processInfo.environment) -> UserDefaults {
        isolated(environment: environment) ?? .standard
    }

    static func isolated(environment: [String: String] = ProcessInfo.processInfo.environment) -> UserDefaults? {
        guard let suite = environment[e2eSuiteEnvironmentKey],
              suite.hasPrefix(e2eSuitePrefix),
              suite.count > e2eSuitePrefix.count else { return nil }
        return UserDefaults(suiteName: suite)
    }
}

/// Validates the temporary-only environment contract for E2E launches before any engine or
/// driver starts. A missing/unsafe value aborts E2E startup instead of falling back to real state.
enum E2EIsolation {
    static let dataDirKey = "BLOODSTREAM_DATA_DIR"
    static let outDirKey = "BLOODSTREAM_E2E_OUT"
    static let appDirsKey = "BLOODSTREAM_E2E_APP_DIRS"
    static let fixtureAppKey = "BLOODSTREAM_E2E_FIXTURE_APP"
    static let fixtureMarkerKey = "BLOODSTREAM_E2E_FIXTURE_MARKER"

    static func validationError(
        environment: [String: String],
        temporaryDirectory: URL = FileManager.default.temporaryDirectory
    ) -> String? {
        let tempRoot = temporaryDirectory.standardizedFileURL.resolvingSymlinksInPath().path
        let tempPrefix = tempRoot.hasSuffix("/") ? tempRoot : tempRoot + "/"

        func isTemporary(_ path: String) -> Bool {
            guard !path.isEmpty else { return false }
            let resolved = URL(fileURLWithPath: path).standardizedFileURL.resolvingSymlinksInPath().path
            return resolved.hasPrefix(tempPrefix) && resolved != tempRoot
        }

        guard let dataDir = environment[dataDirKey], isTemporary(dataDir) else {
            return "\(dataDirKey) must point inside a temporary directory"
        }
        guard let outDir = environment[outDirKey], isTemporary(outDir) else {
            return "\(outDirKey) must point inside a temporary directory"
        }
        guard let suite = environment[AppDefaults.e2eSuiteEnvironmentKey], !suite.isEmpty,
              AppDefaults.isolated(environment: environment) != nil else {
            return "\(AppDefaults.e2eSuiteEnvironmentKey) must name a run-specific \(AppDefaults.e2eSuitePrefix)* defaults suite"
        }
        if let appDirs = environment[appDirsKey], !appDirs.isEmpty {
            for part in appDirs.split(separator: ":", omittingEmptySubsequences: true) where !isTemporary(String(part)) {
                return "\(appDirsKey) entries must point inside temporary directories"
            }
        }
        for key in [fixtureAppKey, fixtureMarkerKey] {
            if let value = environment[key], !value.isEmpty, !isTemporary(value) {
                return "\(key) must point inside a temporary directory"
            }
        }
        return nil
    }
}
