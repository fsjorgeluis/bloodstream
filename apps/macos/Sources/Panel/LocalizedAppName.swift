import Foundation
import CoreServices

/// Resolves the user-visible application name using the same macOS bundle localization
/// resources the system uses (InfoPlist.loctable, InfoPlist.strings, Info.plist, and Finder
/// metadata as a final fallback). The engine keeps stable English/path-based titles for
/// indexing; the shell only localizes what is displayed and announced.
enum LocalizedAppName {
    private static let lock = NSLock()
    private static var cache: [String: String] = [:]

    static func displayTitle(forAppAtPath path: String, fallback: String) -> String {
        lock.lock()
        defer { lock.unlock() }
        if let cached = cache[path] {
            return cached
        }
        let resolved = resolve(bundlePath: path, fallback: fallback, preferredLanguages: Locale.preferredLanguages)
        cache[path] = resolved
        return resolved
    }

    static func clearCache() {
        lock.lock()
        cache.removeAll()
        lock.unlock()
    }

    static func resolve(
        bundlePath: String,
        fallback: String,
        preferredLanguages: [String] = Locale.preferredLanguages
    ) -> String {
        let bundleURL = URL(fileURLWithPath: bundlePath, isDirectory: true)
        let resources = bundleURL.appendingPathComponent("Contents/Resources", isDirectory: true)
        let candidates = languageCandidates(preferredLanguages)

        if let name = localizedNameFromLoctable(in: resources, candidates: candidates) {
            return name
        }
        if let name = localizedNameFromStrings(in: resources, candidates: candidates) {
            return name
        }
        if let name = localizedNameFromInfoPlist(bundleURL: bundleURL) {
            return name
        }
        if let item = MDItemCreate(kCFAllocatorDefault, bundlePath as CFString),
           let attribute = MDItemCopyAttribute(item, kMDItemDisplayName) as? String,
           !attribute.isEmpty {
            return attribute
        }
        return fallback
    }

    private static func languageCandidates(_ preferredLanguages: [String]) -> [String] {
        var candidates: [String] = []
        func add(_ value: String) {
            let normalized = value.replacingOccurrences(of: "-", with: "_")
            guard !normalized.isEmpty else { return }
            if !candidates.contains(where: { $0.lowercased() == normalized.lowercased() }) {
                candidates.append(normalized)
            }
        }

        for language in preferredLanguages {
            let normalized = language.replacingOccurrences(of: "-", with: "_")
            let parts = normalized.split(separator: "_").map(String.init)
            guard let base = parts.first, !base.isEmpty else { continue }
            add(normalized)

            var script: String?
            var region: String?
            for part in parts.dropFirst() {
                if part.count == 4 && part.allSatisfy({ $0.isLetter }) {
                    script = part
                } else if (part.count == 2 && part.allSatisfy({ $0.isLetter }))
                    || (part.count == 3 && part.allSatisfy({ $0.isNumber })) {
                    if region == nil { region = part }
                }
            }

            if let script {
                add("\(base)_\(script)")
                if let region { add("\(base)_\(region)") }
                switch script.lowercased() {
                case "hans":
                    for mapped in ["CN", "SG"] { add("\(base)_\(mapped)") }
                case "hant":
                    for mapped in ["TW", "HK", "MO"] { add("\(base)_\(mapped)") }
                default:
                    break
                }
            } else if let region {
                add("\(base)_\(region)")
            }
            add(base)
        }
        add("en")
        return candidates
    }

    private static func localizedName(from dictionary: [String: Any]) -> String? {
        if let name = dictionary["CFBundleDisplayName"] as? String, !name.isEmpty {
            return name
        }
        if let name = dictionary["CFBundleName"] as? String, !name.isEmpty {
            return name
        }
        return nil
    }

    private static func normalizedLanguageKey(_ key: String) -> String {
        key.replacingOccurrences(of: "-", with: "_").lowercased()
    }

    private static func localizedNameFromLoctable(in resources: URL, candidates: [String]) -> String? {
        let url = resources.appendingPathComponent("InfoPlist.loctable")
        guard let data = try? Data(contentsOf: url),
              let plist = try? PropertyListSerialization.propertyList(from: data, options: [], format: nil) as? [String: Any]
        else {
            return nil
        }
        for candidate in candidates {
            let wanted = candidate.lowercased()
            for (language, value) in plist {
                guard normalizedLanguageKey(language) == wanted,
                      let dictionary = value as? [String: Any],
                      let name = localizedName(from: dictionary)
                else {
                    continue
                }
                return name
            }
        }
        return nil
    }

    private static func localizedNameFromStrings(in resources: URL, candidates: [String]) -> String? {
        guard let entries = try? FileManager.default.contentsOfDirectory(at: resources, includingPropertiesForKeys: nil) else {
            return nil
        }
        let lprojDirs = entries.filter { $0.pathExtension == "lproj" }
        for candidate in candidates {
            let wanted = candidate.lowercased()
            for directory in lprojDirs {
                let directoryLanguage = directory.deletingPathExtension().lastPathComponent
                guard normalizedLanguageKey(directoryLanguage) == wanted else { continue }
                let url = directory.appendingPathComponent("InfoPlist.strings")
                guard let data = try? Data(contentsOf: url) else { continue }
                if let plist = try? PropertyListSerialization.propertyList(from: data, options: [], format: nil) as? [String: Any],
                   let name = localizedName(from: plist) {
                    return name
                }
                if let text = String(data: data, encoding: .utf8) ?? String(data: data, encoding: .utf16),
                   let name = localizedNameFromStringsText(text) {
                    return name
                }
            }
        }
        return nil
    }

    private static func localizedNameFromStringsText(_ text: String) -> String? {
        for line in text.components(separatedBy: .newlines) {
            let trimmed = line.trimmingCharacters(in: .whitespaces)
            guard trimmed.contains("=") else { continue }
            let parts = trimmed.split(separator: "=", maxSplits: 1).map { $0.trimmingCharacters(in: .whitespaces) }
            guard parts.count == 2 else { continue }
            let key = parts[0].trimmingCharacters(in: CharacterSet(charactersIn: "\""))
            guard key == "CFBundleDisplayName" || key == "CFBundleName" else { continue }
            let value = parts[1]
                .trimmingCharacters(in: CharacterSet(charactersIn: "\";"))
                .replacingOccurrences(of: "\\\"", with: "\"")
            if !value.isEmpty { return value }
        }
        return nil
    }

    private static func localizedNameFromInfoPlist(bundleURL: URL) -> String? {
        let url = bundleURL.appendingPathComponent("Contents/Info.plist")
        guard let data = try? Data(contentsOf: url),
              let plist = try? PropertyListSerialization.propertyList(from: data, options: [], format: nil) as? [String: Any],
              let name = localizedName(from: plist)
        else {
            return nil
        }
        return name
    }
}
