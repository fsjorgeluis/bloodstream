import XCTest
@testable import Bloodstream

final class LocalizationTests: XCTestCase {
    private func makeBundle(withLoctable loctable: [String: Any]) throws -> URL {
        let root = FileManager.default.temporaryDirectory.appendingPathComponent("bs-localization-\(UUID().uuidString)")
        let resources = root.appendingPathComponent("Contents/Resources", isDirectory: true)
        try FileManager.default.createDirectory(at: resources, withIntermediateDirectories: true)
        let data = try PropertyListSerialization.data(fromPropertyList: loctable, format: .binary, options: 0)
        try data.write(to: resources.appendingPathComponent("InfoPlist.loctable"))
        return root
    }

    func testLoctableResolvesCurrentPreferredLanguage() throws {
        let bundle = try makeBundle(withLoctable: [
            "es": ["CFBundleDisplayName": "Calculadora", "CFBundleName": "Calculadora"],
            "en": ["CFBundleDisplayName": "Calculator", "CFBundleName": "Calculator"],
        ])
        defer { try? FileManager.default.removeItem(at: bundle) }

        XCTAssertEqual(
            LocalizedAppName.resolve(bundlePath: bundle.path, fallback: "Calculator", preferredLanguages: ["es-VE"]),
            "Calculadora"
        )
        XCTAssertEqual(
            LocalizedAppName.resolve(bundlePath: bundle.path, fallback: "Calculator", preferredLanguages: ["en-US"]),
            "Calculator"
        )
    }

    func testSystemAppsUseSpanishLocalizedNames() throws {
        guard FileManager.default.fileExists(atPath: "/System/Applications/Calculator.app") else {
            throw XCTSkip("macOS system apps not available")
        }
        XCTAssertEqual(
            LocalizedAppName.resolve(
                bundlePath: "/System/Applications/Calculator.app",
                fallback: "Calculator",
                preferredLanguages: ["es-VE"]
            ),
            "Calculadora"
        )
        XCTAssertEqual(
            LocalizedAppName.resolve(
                bundlePath: "/System/Applications/Calendar.app",
                fallback: "Calendar",
                preferredLanguages: ["es-VE"]
            ),
            "Calendario"
        )
    }

    func testChineseScriptTagsMapToRegionLocalizations() throws {
        guard FileManager.default.fileExists(atPath: "/System/Applications/Calculator.app") else {
            throw XCTSkip("macOS system apps not available")
        }
        XCTAssertEqual(
            LocalizedAppName.resolve(
                bundlePath: "/System/Applications/Calculator.app",
                fallback: "Calculator",
                preferredLanguages: ["zh-Hans-CN"]
            ),
            "计算器"
        )
        XCTAssertEqual(
            LocalizedAppName.resolve(
                bundlePath: "/System/Applications/Calculator.app",
                fallback: "Calculator",
                preferredLanguages: ["zh-Hant-TW"]
            ),
            "計算機"
        )
        XCTAssertEqual(
            LocalizedAppName.resolve(
                bundlePath: "/System/Applications/Calculator.app",
                fallback: "Calculator",
                preferredLanguages: ["zh-Hans"]
            ),
            "计算器"
        )
        XCTAssertEqual(
            LocalizedAppName.resolve(
                bundlePath: "/System/Applications/Calculator.app",
                fallback: "Calculator",
                preferredLanguages: ["zh-Hant"]
            ),
            "計算機"
        )
    }

    func testStringsAndFallbackResolve() throws {
        let root = FileManager.default.temporaryDirectory.appendingPathComponent("bs-localization-strings-\(UUID().uuidString)")
        let resources = root.appendingPathComponent("Contents/Resources", isDirectory: true)
        let lproj = resources.appendingPathComponent("es.lproj", isDirectory: true)
        try FileManager.default.createDirectory(at: lproj, withIntermediateDirectories: true)
        try "\"CFBundleDisplayName\" = \"Calendario\";\n".write(
            to: lproj.appendingPathComponent("InfoPlist.strings"),
            atomically: true,
            encoding: .utf8
        )
        defer { try? FileManager.default.removeItem(at: root) }

        XCTAssertEqual(
            LocalizedAppName.resolve(bundlePath: root.path, fallback: "Calendar", preferredLanguages: ["es-VE"]),
            "Calendario"
        )
        XCTAssertEqual(
            LocalizedAppName.resolve(bundlePath: "/definitely/missing/App.app", fallback: "Fallback", preferredLanguages: ["es-VE"]),
            "Fallback"
        )
    }
}
