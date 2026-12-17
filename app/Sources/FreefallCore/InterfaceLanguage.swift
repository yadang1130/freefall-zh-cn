import Foundation

/// Only the localized .app carries these resources. Command-line tools and
/// SwiftPM tests keep their original English output even on a Chinese Mac.
public enum InterfaceLanguage {
    public static let preference = "interfaceLanguage"
    public static let chinese = "zh-Hans"
    public static let english = "en"

    // Resolve once per launch. This keeps AppKit menus, static SwiftUI copy
    // and the settings window in the same language throughout a session.
    public static let current: String = {
        let choice = UserDefaults.standard.string(forKey: preference)
        return choice == english || table(chinese) == nil ? english : chinese
    }()
    public static var isChinese: Bool { current == chinese }

    private static func table(_ language: String) -> URL? {
        guard let url = Bundle.main.resourceURL?.appendingPathComponent(language + ".lproj/Interface.strings"),
              FileManager.default.fileExists(atPath: url.path) else { return nil }
        return url
    }

    static let translations: [String: String] = {
        guard let url = table(current), let data = try? Data(contentsOf: url),
              let dictionary = try? PropertyListSerialization.propertyList(from: data, format: nil) as? [String: String]
        else { return [:] }
        return dictionary
    }()

    /// Replace positions in the template only. An app name, typed text or
    /// model response containing "{1}" must never become another argument.
    static func format(_ template: String, arguments: [Any]) -> String {
        guard !arguments.isEmpty else { return template }
        var remainder = template[...]
        var output = ""
        while let brace = remainder.firstIndex(of: "{") {
            output += remainder[..<brace]
            remainder = remainder[remainder.index(after: brace)...]
            let index = remainder.prefix(while: { $0.isASCII && $0.isNumber })
            if let i = Int(index), arguments.indices.contains(i), remainder.dropFirst(index.count).first == "}" {
                output += String(describing: arguments[i])
                remainder = remainder.dropFirst(index.count + 1)
            } else {
                output += "{"
            }
        }
        return output + remainder
    }
}

/// The source text is also the fallback for a new or untranslated string.
public func ffText(_ key: String, _ arguments: Any...) -> String {
    InterfaceLanguage.format(InterfaceLanguage.translations[key] ?? key, arguments: arguments)
}
