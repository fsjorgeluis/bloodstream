import Foundation

/// Runtime preference store. Normal launches use the app's standard defaults domain; E2E
/// launches point at an isolated suite supplied by the harness so tests never touch real state.
enum AppDefaults {
    static let e2eSuiteEnvironmentKey = "BLOODSTREAM_E2E_DEFAULTS_SUITE"

    static func resolve(environment: [String: String] = ProcessInfo.processInfo.environment) -> UserDefaults {
        if let suite = environment[e2eSuiteEnvironmentKey], !suite.isEmpty,
           let isolated = UserDefaults(suiteName: suite) {
            return isolated
        }
        return .standard
    }
}
