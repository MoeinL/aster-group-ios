import Foundation
import Security

enum ChatProtocol: String, Codable, CaseIterable, Identifiable {
    case openAI = "OpenAI-compatible"
    case anthropic = "Anthropic Messages"
    case gemini = "Gemini"
    var id: String { rawValue }
}

struct ProviderTurn: Sendable {
    let role: String
    let content: String
}

struct ProviderSettings: Codable, Equatable {
    var protocolKind: ChatProtocol = .openAI
    var baseURL = "https://api.openai.com/v1/chat/completions"
    var model = "gpt-4o-mini"
    var fallbackModels = ""
    var fallbackAcrossProfiles = false
    var apiKey = ""

    enum CodingKeys: String, CodingKey { case protocolKind, baseURL, model, fallbackModels, fallbackAcrossProfiles, apiKey }
    init() {}
    init(from decoder: Decoder) throws {
        let values = try decoder.container(keyedBy: CodingKeys.self)
        protocolKind = try values.decodeIfPresent(ChatProtocol.self, forKey: .protocolKind) ?? .openAI
        baseURL = try values.decodeIfPresent(String.self, forKey: .baseURL) ?? "https://api.openai.com/v1/chat/completions"
        model = try values.decodeIfPresent(String.self, forKey: .model) ?? "gpt-4o-mini"
        fallbackModels = try values.decodeIfPresent(String.self, forKey: .fallbackModels) ?? ""
        fallbackAcrossProfiles = try values.decodeIfPresent(Bool.self, forKey: .fallbackAcrossProfiles) ?? false
        apiKey = try values.decodeIfPresent(String.self, forKey: .apiKey) ?? ""
    }
}

struct ProviderConnection: Codable, Equatable, Identifiable {
    var id: String = UUID().uuidString
    var name: String
    var settings: ProviderSettings
}

@MainActor @Observable
final class ProviderLibrary {
    private let profilesKey = "aster.provider.profiles.v2"
    private let legacySettingsKey = "aster.provider.settings.v1"
    private let legacyKeychainService = "com.moein.aster-group.provider"
    private var storedProfiles: [ProviderConnection]
    var activeProfileID: String

    var profiles: [ProviderConnection] { storedProfiles }
    var settings: ProviderSettings {
        get { storedProfiles.first(where: { $0.id == activeProfileID })?.settings ?? ProviderSettings() }
        set {
            guard let index = storedProfiles.firstIndex(where: { $0.id == activeProfileID }) else { return }
            storedProfiles[index].settings = newValue
        }
    }
    var activeProfileName: String {
        get { storedProfiles.first(where: { $0.id == activeProfileID })?.name ?? "Provider" }
        set {
            guard let index = storedProfiles.firstIndex(where: { $0.id == activeProfileID }) else { return }
            storedProfiles[index].name = newValue
        }
    }

    init() {
        // Initialize stored properties before reading instance configuration keys.
        self.storedProfiles = []
        self.activeProfileID = ""
        let defaults = UserDefaults.standard
        let decoded: [ProviderConnection]? = {
            guard let data = defaults.data(forKey: profilesKey),
                  let profiles = try? JSONDecoder().decode([ProviderConnection].self, from: data), !profiles.isEmpty else { return nil }
            return profiles
        }()
        var loaded: [ProviderConnection]
        let active: String
        let migrated: Bool
        if let decoded {
            loaded = decoded.map { profile in
                var copy = profile
                copy.settings.apiKey = Self.readKey(service: Self.keyService(profile.id)) ?? ""
                return copy
            }
            let savedID = defaults.string(forKey: "aster.provider.active.v2")
            active = loaded.first(where: { $0.id == savedID })?.id ?? loaded[0].id
            migrated = false
        } else {
            var initial = (try? JSONDecoder().decode(ProviderSettings.self, from: defaults.data(forKey: legacySettingsKey) ?? Data())) ?? ProviderSettings()
            initial.apiKey = Self.readKey(service: legacyKeychainService) ?? initial.apiKey
            let profile = ProviderConnection(name: "Default", settings: initial)
            loaded = [profile]
            active = profile.id
            migrated = true
        }
        self.storedProfiles = loaded
        self.activeProfileID = active
        if migrated { save() }
    }

    func addProfile() {
        let profile = ProviderConnection(name: "Provider \(storedProfiles.count + 1)", settings: ProviderSettings())
        storedProfiles.append(profile)
        activeProfileID = profile.id
        save()
    }

    func removeActiveProfile() {
        guard storedProfiles.count > 1, let index = storedProfiles.firstIndex(where: { $0.id == activeProfileID }) else { return }
        let removed = storedProfiles.remove(at: index)
        Self.deleteKey(service: Self.keyService(removed.id))
        activeProfileID = storedProfiles[0].id
        save()
    }

    func save() {
        let clean = storedProfiles.map { profile -> ProviderConnection in
            var copy = profile
            copy.settings.apiKey = ""
            Self.writeKey(profile.settings.apiKey, service: Self.keyService(profile.id))
            return copy
        }
        if let data = try? JSONEncoder().encode(clean) { UserDefaults.standard.set(data, forKey: profilesKey) }
        UserDefaults.standard.set(activeProfileID, forKey: "aster.provider.active.v2")
    }

    private static func keyService(_ id: String) -> String { "com.moein.aster-group.provider.\(id)" }

    func stream(prompt: String, persona: Persona, history: [ProviderTurn], skillContext: String, modelGroups: ModelGroupLibrary) -> AsyncThrowingStream<String, Error> {
        let selectedGroup = modelGroups.groups.first(where: { $0.id == persona.modelGroupID && $0.isEnabled })
        let groupProfiles = selectedGroup?.providerIDs.compactMap { id in storedProfiles.first(where: { $0.id == id }) } ?? []
        let selectedProfile = groupProfiles.first ?? storedProfiles.first(where: { $0.id == persona.providerID }) ?? storedProfiles.first(where: { $0.id == activeProfileID })
        let baseConfig = selectedProfile?.settings ?? ProviderSettings()
        var profileCandidates = groupProfiles.isEmpty ? (selectedProfile.map { [$0] } ?? []) : groupProfiles
        if baseConfig.fallbackAcrossProfiles && groupProfiles.isEmpty {
            profileCandidates += storedProfiles.filter { $0.id != selectedProfile?.id && !$0.settings.apiKey.isEmpty }
        }
        let system = "\(persona.soul)\n\nMemory:\n\(persona.memory)\n\nUser context:\n\(persona.userProfile)\(skillContext)"
        let turns = history.isEmpty ? [ProviderTurn(role: "user", content: prompt)] : history
        return AsyncThrowingStream { continuation in
            let task = Task {
                do {
                    var lastError: Error = ProviderError.missingKey
                    for profile in profileCandidates {
                        let config = profile.settings
                        guard !config.apiKey.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else {
                            lastError = ProviderError.missingKey
                            continue
                        }
                        let models = ([config.model] + config.fallbackModels.split(whereSeparator: \.isNewline).map { String($0).trimmingCharacters(in: .whitespaces) }).filter { !$0.isEmpty }
                        guard !models.isEmpty else { lastError = ProviderError.emptyModel; continue }
                        for model in models {
                            for attempt in 0...2 {
                                do {
                                    try await Self.performStream(config: config, model: model, system: system, turns: turns) { continuation.yield($0) }
                                    continuation.finish()
                                    return
                                } catch {
                                    if Task.isCancelled { throw CancellationError() }
                                    if let failure = error as? ProviderStreamFailure, failure.didEmitText { throw failure.underlying }
                                    let actual = (error as? ProviderStreamFailure)?.underlying ?? error
                                    lastError = actual
                                    guard attempt < 2, Self.isTransient(actual) else { break }
                                    try await Task.sleep(for: .milliseconds(700 * (attempt + 1)))
                                }
                            }
                        }
                    }
                    throw lastError
                } catch { continuation.finish(throwing: error) }
            }
            continuation.onTermination = { _ in task.cancel() }
        }
    }

    private nonisolated static func isTransient(_ error: Error) -> Bool {
        if let failure = error as? ProviderStreamFailure { return isTransient(failure.underlying) }
        if let provider = error as? ProviderError, case .httpStatus(let code) = provider {
            return code == 408 || code == 409 || code == 425 || code == 429 || (500...599).contains(code)
        }
        guard let urlError = error as? URLError else { return false }
        return [.timedOut, .cannotConnectToHost, .networkConnectionLost, .notConnectedToInternet, .dnsLookupFailed, .cannotFindHost].contains(urlError.code)
    }

    private nonisolated static func performStream(config: ProviderSettings, model: String, system: String, turns: [ProviderTurn], emit: @escaping @Sendable (String) -> Void) async throws {
        guard var components = URLComponents(string: config.baseURL), ["https", "http"].contains(components.scheme?.lowercased() ?? "") else { throw ProviderError.invalidEndpoint }
        if config.protocolKind == .gemini {
            components.path = "/v1beta/models/\(model):streamGenerateContent"
            var query = (components.queryItems ?? []).filter { $0.name != "key" && $0.name != "alt" }
            query.append(URLQueryItem(name: "alt", value: "sse"))
            query.append(URLQueryItem(name: "key", value: config.apiKey))
            components.queryItems = query
        }
        guard let url = components.url else { throw ProviderError.invalidEndpoint }
        var request = URLRequest(url: url, timeoutInterval: 180)
        request.httpMethod = "POST"
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        var body: [String: Any]
        let chatTurns = turns.map { ["role": $0.role, "content": $0.content] }
        let geminiTurns = turns.map { turn -> [String: Any] in
            ["role": turn.role == "assistant" ? "model" : "user", "parts": [["text": turn.content]]]
        }
        switch config.protocolKind {
        case .openAI:
            request.setValue("Bearer \(config.apiKey)", forHTTPHeaderField: "Authorization")
            body = ["model": model, "messages": [["role": "system", "content": system]] + chatTurns, "stream": true]
        case .anthropic:
            request.setValue(config.apiKey, forHTTPHeaderField: "x-api-key")
            request.setValue("2023-06-01", forHTTPHeaderField: "anthropic-version")
            body = ["model": model, "max_tokens": 4096, "system": system, "messages": chatTurns, "stream": true]
        case .gemini:
            body = ["systemInstruction": ["parts": [["text": system]]], "contents": geminiTurns, "generationConfig": ["candidateCount": 1]]
        }
        request.httpBody = try JSONSerialization.data(withJSONObject: body)
        var didEmitText = false
        do {
            let (bytes, response) = try await URLSession.shared.bytes(for: request)
            guard let http = response as? HTTPURLResponse else { throw ProviderError.badResponse }
            guard (200..<300).contains(http.statusCode) else { throw ProviderError.httpStatus(http.statusCode) }
            for try await line in bytes.lines {
                if Task.isCancelled { throw CancellationError() }
                guard line.hasPrefix("data:") else { continue }
                let payload = String(line.dropFirst(5)).trimmingCharacters(in: .whitespaces)
                if payload == "[DONE]" { break }
                guard let data = payload.data(using: .utf8),
                      let root = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
                      let text = text(from: root, protocolKind: config.protocolKind), !text.isEmpty else { continue }
                didEmitText = true
                emit(text)
            }
        } catch {
            throw ProviderStreamFailure(underlying: error, didEmitText: didEmitText)
        }
    }

    private nonisolated static func text(from root: [String: Any], protocolKind: ChatProtocol) -> String? {
        switch protocolKind {
        case .openAI:
            let choices = root["choices"] as? [[String: Any]]
            let delta = choices?.first?["delta"] as? [String: Any]
            return delta?["content"] as? String
        case .anthropic:
            guard root["type"] as? String == "content_block_delta" else { return nil }
            let delta = root["delta"] as? [String: Any]
            return delta?["text"] as? String
        case .gemini:
            guard let candidates = root["candidates"] as? [[String: Any]],
                  let content = candidates.first?["content"] as? [String: Any],
                  let parts = content["parts"] as? [[String: Any]] else { return nil }
            return parts.compactMap { $0["text"] as? String }.joined()
        }
    }

    private static func readKey(service: String) -> String? {
        let query: [String: Any] = [kSecClass as String: kSecClassGenericPassword, kSecAttrService as String: service, kSecAttrAccount as String: "api-key", kSecReturnData as String: true, kSecMatchLimit as String: kSecMatchLimitOne]
        var result: CFTypeRef?
        guard SecItemCopyMatching(query as CFDictionary, &result) == errSecSuccess, let data = result as? Data else { return nil }
        return String(data: data, encoding: .utf8)
    }

    private static func deleteKey(service: String) {
        let query: [String: Any] = [kSecClass as String: kSecClassGenericPassword, kSecAttrService as String: service, kSecAttrAccount as String: "api-key"]
        SecItemDelete(query as CFDictionary)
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

private struct ProviderStreamFailure: Error {
    let underlying: Error
    let didEmitText: Bool
}

enum ProviderError: LocalizedError {
    case invalidEndpoint, missingKey, badResponse, emptyModel, httpStatus(Int)
    var errorDescription: String? {
        switch self {
        case .invalidEndpoint: return "Enter a valid provider endpoint."
        case .missingKey: return "Add your provider API key in Provider settings."
        case .badResponse: return "The provider returned an invalid response."
        case .emptyModel: return "Set a primary model or at least one fallback model in provider settings."
        case .httpStatus(let code): return "Provider request failed (HTTP \(code)). Check endpoint, model, and credentials."
        }
    }
}
