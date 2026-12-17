import Foundation
import FreefallCore

enum CustomProviderAPI {
    enum Failure: LocalizedError {
        case invalidURL
        case invalidResponse
        case request(String)

        var errorDescription: String? {
            switch self {
            case .invalidURL: return ffText("The API address is invalid.")
            case .invalidResponse: return ffText("The provider returned an unreadable response.")
            case .request(let message): return message
            }
        }
    }

    static func models(for profile: CustomProviderProfile, key: String?) async throws -> [String] {
        let request = try makeRequest(profile: profile, suffix: "/models", key: key, method: "GET")
        let (data, response) = try await URLSession(configuration: .ephemeral).data(for: request)
        try check(response: response, data: data, key: key)
        guard let root = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
              let rows = root["data"] as? [[String: Any]] else { throw Failure.invalidResponse }
        let values = rows.compactMap { $0["id"] as? String }
        return Array(Set(values)).sorted()
    }

    static func test(_ profile: CustomProviderProfile, key: String?) async throws {
        var request = try makeRequest(profile: profile,
                                      suffix: profile.apiFormat == .responses ? "/responses" : "/chat/completions",
                                      key: key, method: "POST")
        let body: [String: Any]
        switch profile.apiFormat {
        case .chatCompletions:
            body = ["model": profile.normalizedModel,
                    "messages": [["role": "user", "content": "Reply with OK." ]],
                    "stream": false, "max_tokens": 8]
        case .responses:
            body = ["model": profile.normalizedModel, "input": "Reply with OK.",
                    "stream": false, "store": false, "max_output_tokens": 8]
        }
        request.httpBody = try JSONSerialization.data(withJSONObject: body)
        let (data, response) = try await URLSession(configuration: .ephemeral).data(for: request)
        try check(response: response, data: data, key: key)
    }

    private static func makeRequest(profile: CustomProviderProfile, suffix: String, key: String?, method: String) throws -> URLRequest {
        guard let url = URL(string: profile.normalizedBaseURL + suffix) else { throw Failure.invalidURL }
        var request = URLRequest(url: url, cachePolicy: .reloadIgnoringLocalCacheData, timeoutInterval: 25)
        request.httpMethod = method
        request.setValue("application/json", forHTTPHeaderField: "Accept")
        if method == "POST" { request.setValue("application/json", forHTTPHeaderField: "Content-Type") }
        if let key, !key.isEmpty { request.setValue("Bearer \(key)", forHTTPHeaderField: "Authorization") }
        return request
    }

    private static func check(response: URLResponse, data: Data, key: String?) throws {
        guard let http = response as? HTTPURLResponse else { throw Failure.invalidResponse }
        guard (200..<300).contains(http.statusCode) else {
            let raw = String(data: data, encoding: .utf8) ?? ""
            let safe = BrainLaunch.redact(raw, secrets: key.map { [$0] } ?? [])
            let detail = safe.trimmingCharacters(in: .whitespacesAndNewlines)
            throw Failure.request(ffText("API request failed with HTTP {0}{1}", http.statusCode,
                                         detail.isEmpty ? "." : ": " + String(detail.prefix(220))))
        }
    }
}
