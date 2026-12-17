import Foundation

/// A user configured OpenAI compatible endpoint. Secrets live in the login
/// Keychain under `keyAccount`, never in this value or UserDefaults.
public struct CustomProviderProfile: Codable, Equatable, Identifiable, Sendable {
    public enum APIFormat: String, Codable, CaseIterable, Identifiable, Sendable {
        case chatCompletions = "chat-completions"
        case responses

        public var id: String { rawValue }
        public var title: String {
            switch self {
            case .chatCompletions: return "Chat Completions"
            case .responses: return "Responses"
            }
        }
    }

    public var id: UUID
    public var name: String
    public var baseURL: String
    public var defaultModel: String
    public var apiFormat: APIFormat

    public init(id: UUID = UUID(), name: String = "Custom Provider", baseURL: String = "",
                defaultModel: String = "", apiFormat: APIFormat = .chatCompletions) {
        self.id = id
        self.name = name
        self.baseURL = baseURL
        self.defaultModel = defaultModel
        self.apiFormat = apiFormat
    }

    public var keyAccount: String {
        "FREEFALL_CUSTOM_API_\(id.uuidString.replacingOccurrences(of: "-", with: "").uppercased())_API_KEY"
    }

    public var normalizedBaseURL: String {
        baseURL.trimmingCharacters(in: .whitespacesAndNewlines)
            .trimmingCharacters(in: CharacterSet(charactersIn: "/"))
    }

    public var normalizedName: String { name.trimmingCharacters(in: .whitespacesAndNewlines) }
    public var normalizedModel: String { defaultModel.trimmingCharacters(in: .whitespacesAndNewlines) }

    public func validationError(occupiedNames: [String]) -> String? {
        guard !normalizedName.isEmpty else { return ffText("Enter a provider name.") }
        guard !occupiedNames.contains(where: { $0.caseInsensitiveCompare(normalizedName) == .orderedSame }) else {
            return ffText("That provider name is already in use.")
        }
        guard !normalizedModel.isEmpty else { return ffText("Enter a model name.") }
        guard let components = URLComponents(string: normalizedBaseURL),
              let scheme = components.scheme?.lowercased(), let host = components.host, !host.isEmpty,
              components.user == nil, components.password == nil,
              components.query == nil, components.fragment == nil,
              ["http", "https"].contains(scheme) else {
            return ffText("Enter a valid API base URL, such as https://api.example.com/v1.")
        }
        if scheme == "http" && !Disclosure.isLoopback(host: host) {
            return ffText("Use HTTPS for a provider outside this Mac.")
        }
        return nil
    }

    public func provider() -> BrainLaunch.Provider {
        BrainLaunch.Provider(name: normalizedName, vendor: "openai-compatible", keyAccount: keyAccount,
                             defaultModel: normalizedModel, keyHint: "Custom OpenAI-compatible API")
    }
}

/// UserDefaults storage for endpoint metadata. Keeping this small registry in
/// its own file makes it easy for an upstream update to preserve or reapply.
public enum CustomProviderStore {
    private static let storageKey = "freefall.customProviders.v1"

    public static func profiles(defaults: UserDefaults = .standard) -> [CustomProviderProfile] {
        guard let data = defaults.data(forKey: storageKey),
              let value = try? JSONDecoder().decode([CustomProviderProfile].self, from: data) else { return [] }
        return value
    }

    public static func save(_ profiles: [CustomProviderProfile], defaults: UserDefaults = .standard) {
        guard let data = try? JSONEncoder().encode(profiles) else { return }
        defaults.set(data, forKey: storageKey)
    }

    public static func profile(named name: String, defaults: UserDefaults = .standard) -> CustomProviderProfile? {
        profiles(defaults: defaults).first { $0.normalizedName.caseInsensitiveCompare(name) == .orderedSame }
    }

    public static func profile(id: UUID, defaults: UserDefaults = .standard) -> CustomProviderProfile? {
        profiles(defaults: defaults).first { $0.id == id }
    }
}
