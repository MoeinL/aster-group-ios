import Foundation
import Security

struct ProviderSettings: Codable, Equatable {
    var baseURL = "https://api.openai.com/v1/chat/completions"
    var model = "gpt-4o-mini"
    var apiKey = ""
}

@MainActor @Observable
final class ProviderLibrary {
    private let settingsKey = "aster.provider.settings.v1"
    private let keychainService = "com.moein.aster-group.provider"
    var settings: ProviderSettings
    var lastError: String?

    init() {
        if let data = UserDefaults.standard.data(forKey: settingsKey), let saved = try? JSONDecoder().decode(ProviderSettings.self, from: data) { settings = saved }
        else { settings = ProviderSettings() }
        settings.apiKey = Self.readKey(service: keychainService) ?? ""
    }

    func save() {
        let key = settings.apiKey
        var persisted = settings
        persisted.apiKey = ""
        if let data = try? JSONEncoder().encode(persisted) { UserDefaults.standard.set(data, forKey: settingsKey) }
        Self.writeKey(key, service: keychainService)
    }

    func stream(prompt: String, persona: Persona) -> AsyncThrowingStream<String, Error> {
        let endpoint = settings.baseURL
        let model = settings.model
        let key = settings.apiKey
        let messages: [[String: String]] = [
            ["role": "system", "content": "\(persona.soul)\n\nMemory:\n\(persona.memory)\n\nUser context:\n\(persona.userProfile)"],
            ["role": "user", "content": prompt]
        ]
        return AsyncThrowingStream { continuation in
            let task = Task {
                do {
                    guard let url = URL(string: endpoint), ["https", "http"].contains(url.scheme?.lowercased() ?? "") else { throw ProviderError.invalidEndpoint }
                    guard !key.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else { throw ProviderError.missingKey }
                    var request = URLRequest(url: url, timeoutInterval: 180)
                    request.httpMethod = "POST"
                    request.setValue("application/json", forHTTPHeaderField: "Content-Type")
                    request.setValue("Bearer \(key)", forHTTPHeaderField: "Authorization")
                    request.httpBody = try JSONSerialization.data(withJSONObject: ["model": model, "messages": messages, "stream": true])
                    let (bytes, response) = try await URLSession.shared.bytes(for: request)
                    guard let http = response as? HTTPURLResponse else { throw ProviderError.badResponse }
                    guard (200..<300).contains(http.statusCode) else { throw ProviderError.httpStatus(http.statusCode) }
                    for try await line in bytes.lines {
                        if Task.isCancelled { break }
                        guard line.hasPrefix("data:") else { continue }
                        let payload = String(line.dropFirst(5)).trimmingCharacters(in: .whitespaces)
                        if payload == "[DONE]" { break }
                        guard let data = payload.data(using: .utf8),
                              let root = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
                              let choices = root["choices"] as? [[String: Any]],
                              let delta = choices.first?["delta"] as? [String: Any],
                              let content = delta["content"] as? String else { continue }
                        continuation.yield(content)
                    }
                    continuation.finish()
                } catch { continuation.finish(throwing: error) }
            }
            continuation.onTermination = { _ in task.cancel() }
        }
    }

    private static func readKey(service: String) -> String? {
        let query: [String: Any] = [kSecClass as String: kSecClassGenericPassword, kSecAttrService as String: service, kSecAttrAccount as String: "api-key", kSecReturnData as String: true, kSecMatchLimit as String: kSecMatchLimitOne]
        var result: CFTypeRef?
        guard SecItemCopyMatching(query as CFDictionary, &result) == errSecSuccess, let data = result as? Data else { return nil }
        return String(data: data, encoding: .utf8)
    }

    private static func writeKey(_ key: String, service: String) {
        let query: [String: Any] = [kSecClass as String: kSecClassGenericPassword, kSecAttrService as String: service, kSecAttrAccount as String: "api-key"]
        SecItemDelete(query as CFDictionary)
        guard !key.isEmpty else { return }
        var item = query
        item[kSecValueData as String] = Data(key.utf8)
        item[kSecAttrAccessible as String] = kSecAttrAccessibleAfterFirstUnlockThisDeviceOnly
        SecItemAdd(item as CFDictionary, nil)
    }
}

enum ProviderError: LocalizedError {
    case invalidEndpoint, missingKey, badResponse, httpStatus(Int)
    var errorDescription: String? {
        switch self {
        case .invalidEndpoint: return "Enter a valid HTTP(S) chat-completions endpoint."
        case .missingKey: return "Add your provider API key in Provider settings."
        case .badResponse: return "The provider returned an invalid response."
        case .httpStatus(let code): return "Provider request failed (HTTP \(code)). Check endpoint, model, and credentials."
        }
    }
}
