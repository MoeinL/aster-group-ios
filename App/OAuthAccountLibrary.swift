import Foundation
import AuthenticationServices
import Security
import CryptoKit
import UIKit

struct OAuthAccount: Codable, Identifiable, Equatable {
    var id: String
    var providerName: String
    var displayName: String
    var tokenType: String
    var expiresAt: Date?
    var scopes: [String]
}

struct OAuthToken: Codable, Sendable {
    var accessToken: String
    var refreshToken: String?
    var tokenType: String
    var expiresAt: Date?
}

struct OAuthProviderConfiguration: Codable, Identifiable, Equatable {
    var id: String = UUID().uuidString
    var name: String
    var authorizationURL: URL
    var tokenURL: URL
    var clientID: String
    var scopes: [String]
    var callbackScheme: String
    var authorizationParameters: [String: String] = [:]
    var tokenParameters: [String: String] = [:]

    enum CodingKeys: String, CodingKey { case id, name, authorizationURL, tokenURL, clientID, scopes, callbackScheme, authorizationParameters, tokenParameters }
    init(id: String = UUID().uuidString, name: String, authorizationURL: URL, tokenURL: URL, clientID: String, scopes: [String], callbackScheme: String, authorizationParameters: [String: String] = [:], tokenParameters: [String: String] = [:]) {
        self.id = id; self.name = name; self.authorizationURL = authorizationURL; self.tokenURL = tokenURL
        self.clientID = clientID; self.scopes = scopes; self.callbackScheme = callbackScheme
        self.authorizationParameters = authorizationParameters; self.tokenParameters = tokenParameters
    }
    init(from decoder: Decoder) throws {
        let values = try decoder.container(keyedBy: CodingKeys.self)
        id = try values.decodeIfPresent(String.self, forKey: .id) ?? UUID().uuidString
        name = try values.decode(String.self, forKey: .name)
        authorizationURL = try values.decode(URL.self, forKey: .authorizationURL)
        tokenURL = try values.decode(URL.self, forKey: .tokenURL)
        clientID = try values.decode(String.self, forKey: .clientID)
        scopes = try values.decodeIfPresent([String].self, forKey: .scopes) ?? []
        callbackScheme = try values.decode(String.self, forKey: .callbackScheme)
        authorizationParameters = try values.decodeIfPresent([String: String].self, forKey: .authorizationParameters) ?? [:]
        tokenParameters = try values.decodeIfPresent([String: String].self, forKey: .tokenParameters) ?? [:]
    }
}

enum OAuthError: LocalizedError {
    case invalidConfiguration, cancelled, callbackMissing, stateMismatch, providerDenied(String), tokenExchangeFailed, invalidTokenResponse, tokenUnavailable
    var errorDescription: String? {
        switch self {
        case .invalidConfiguration: return "OAuth configuration is incomplete or invalid."
        case .cancelled: return "Sign-in was cancelled."
        case .callbackMissing: return "The sign-in callback did not contain an authorization code."
        case .stateMismatch: return "OAuth state validation failed. Sign-in was rejected."
        case .providerDenied(let reason): return "The provider denied sign-in: \(reason)"
        case .tokenExchangeFailed: return "The provider rejected the authorization code."
        case .invalidTokenResponse: return "The provider returned an invalid token response."
        case .tokenUnavailable: return "No valid access token is available. Sign in again."
        }
    }
}

@MainActor @Observable
final class OAuthAccountLibrary: NSObject, ASWebAuthenticationPresentationContextProviding {
    private let accountsKey = "aster.oauth.accounts.v1"
    private let configsKey = "aster.oauth.configurations.v1"
    private let keychainService = "com.moein.aster-group.oauth"
    private(set) var accounts: [OAuthAccount]
    private(set) var configurations: [OAuthProviderConfiguration]
    private var sessions: [UUID: ASWebAuthenticationSession] = [:]

    override init() {
        let defaults = UserDefaults.standard
        accounts = (try? JSONDecoder().decode([OAuthAccount].self, from: defaults.data(forKey: accountsKey) ?? Data())) ?? []
        configurations = (try? JSONDecoder().decode([OAuthProviderConfiguration].self, from: defaults.data(forKey: configsKey) ?? Data())) ?? []
        super.init()
    }

    func saveConfiguration(_ configuration: OAuthProviderConfiguration) throws {
        guard !configuration.name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty,
              !configuration.clientID.isEmpty, !configuration.callbackScheme.isEmpty,
              ["https"].contains(configuration.authorizationURL.scheme?.lowercased() ?? ""),
              configuration.tokenURL.scheme?.lowercased() == "https" else { throw OAuthError.invalidConfiguration }
        if let index = configurations.firstIndex(where: { $0.id == configuration.id }) { configurations[index] = configuration }
        else { configurations.append(configuration) }
        persistConfigurations()
    }

    func removeConfiguration(_ configuration: OAuthProviderConfiguration) {
        configurations.removeAll { $0.id == configuration.id }
        persistConfigurations()
    }

    func signIn(configuration: OAuthProviderConfiguration) async -> Result<OAuthAccount, Error> {
        do {
            let verifier = try Self.randomURLSafeString(byteCount: 48)
            let state = try Self.randomURLSafeString(byteCount: 32)
            guard let callback = try await authorizationCallback(configuration: configuration, verifier: verifier, state: state) else { throw OAuthError.cancelled }
            let items = URLComponents(url: callback, resolvingAgainstBaseURL: false)?.queryItems ?? []
            if let denial = items.first(where: { $0.name == "error" })?.value {
                throw OAuthError.providerDenied(items.first(where: { $0.name == "error_description" })?.value ?? denial)
            }
            guard items.first(where: { $0.name == "state" })?.value == state else { throw OAuthError.stateMismatch }
            guard let code = items.first(where: { $0.name == "code" })?.value else { throw OAuthError.callbackMissing }
            let token = try await exchange(code: code, verifier: verifier, configuration: configuration)
            let account = OAuthAccount(id: UUID().uuidString, providerName: configuration.name, displayName: configuration.name, tokenType: token.tokenType, expiresAt: token.expiresAt, scopes: configuration.scopes)
            guard saveToken(token, accountID: account.id) else { throw OAuthError.tokenUnavailable }
            if let previous = accounts.first(where: { $0.providerName == configuration.name }) { deleteToken(accountID: previous.id) }
            accounts.removeAll { $0.providerName == configuration.name }
            accounts.append(account)
            persistAccounts()
            return .success(account)
        } catch { return .failure(error) }
    }

    func remove(_ account: OAuthAccount) {
        accounts.removeAll { $0.id == account.id }
        deleteToken(accountID: account.id)
        persistAccounts()
    }

    func validToken(for account: OAuthAccount) async throws -> OAuthToken {
        guard let current = readToken(accountID: account.id) else { throw OAuthError.tokenUnavailable }
        if current.expiresAt == nil || current.expiresAt! > Date().addingTimeInterval(60) { return current }
        guard let refresh = current.refreshToken,
              let config = configurations.first(where: { $0.name == account.providerName }) else { throw OAuthError.tokenUnavailable }
        let updated = try await refreshToken(refresh, configuration: config, previous: current)
        guard saveToken(updated, accountID: account.id) else { throw OAuthError.tokenUnavailable }
        if let index = accounts.firstIndex(where: { $0.id == account.id }) { accounts[index].expiresAt = updated.expiresAt; persistAccounts() }
        return updated
    }

    func presentationAnchor(for session: ASWebAuthenticationSession) -> ASPresentationAnchor {
        UIApplication.shared.connectedScenes
            .compactMap { $0 as? UIWindowScene }
            .flatMap(\.windows)
            .first(where: \.isKeyWindow) ?? ASPresentationAnchor()
    }

    private func authorizationCallback(configuration: OAuthProviderConfiguration, verifier: String, state: String) async throws -> URL? {
        guard var components = URLComponents(url: configuration.authorizationURL, resolvingAgainstBaseURL: false) else { throw OAuthError.invalidConfiguration }
        let callback = "\(configuration.callbackScheme)://oauth/callback"
        let challenge = Data(SHA256.hash(data: Data(verifier.utf8))).base64URLEncodedString()
        let reserved = Set(["client_id", "response_type", "scope", "redirect_uri", "state", "code_challenge", "code_challenge_method"])
        var items = (components.queryItems ?? []).filter { !reserved.contains($0.name) }
        items += configuration.authorizationParameters.filter { !reserved.contains($0.key) }.map { URLQueryItem(name: $0.key, value: $0.value) }
        items += [URLQueryItem(name: "client_id", value: configuration.clientID), URLQueryItem(name: "response_type", value: "code"), URLQueryItem(name: "scope", value: configuration.scopes.joined(separator: " ")), URLQueryItem(name: "redirect_uri", value: callback), URLQueryItem(name: "state", value: state), URLQueryItem(name: "code_challenge", value: challenge), URLQueryItem(name: "code_challenge_method", value: "S256")]
        components.queryItems = items
        guard let url = components.url else { throw OAuthError.invalidConfiguration }
        return try await withCheckedThrowingContinuation { continuation in
            let id = UUID()
            let session = ASWebAuthenticationSession(url: url, callbackURLScheme: configuration.callbackScheme) { [weak self] callback, error in
                Task { @MainActor in
                    self?.sessions.removeValue(forKey: id)
                    if let error { continuation.resume(throwing: error) }
                    else { continuation.resume(returning: callback) }
                }
            }
            session.presentationContextProvider = self
            session.prefersEphemeralWebBrowserSession = false
            sessions[id] = session
            if !session.start() {
                sessions.removeValue(forKey: id)
                continuation.resume(throwing: OAuthError.cancelled)
            }
        }
    }

    private func exchange(code: String, verifier: String, configuration: OAuthProviderConfiguration) async throws -> OAuthToken {
        var request = URLRequest(url: configuration.tokenURL, timeoutInterval: 30)
        request.httpMethod = "POST"
        request.setValue("application/x-www-form-urlencoded", forHTTPHeaderField: "Content-Type")
        let required = ["grant_type": "authorization_code", "code": code, "client_id": configuration.clientID, "redirect_uri": "\(configuration.callbackScheme)://oauth/callback", "code_verifier": verifier]
        request.httpBody = Self.formData(required.merging(configuration.tokenParameters) { original, _ in original })
        return try await decodeToken(request)
    }

    private func refreshToken(_ refresh: String, configuration: OAuthProviderConfiguration, previous: OAuthToken) async throws -> OAuthToken {
        var request = URLRequest(url: configuration.tokenURL, timeoutInterval: 30)
        request.httpMethod = "POST"
        request.setValue("application/x-www-form-urlencoded", forHTTPHeaderField: "Content-Type")
        let required = ["grant_type": "refresh_token", "refresh_token": refresh, "client_id": configuration.clientID]
        request.httpBody = Self.formData(required.merging(configuration.tokenParameters) { original, _ in original })
        let updated = try await decodeToken(request)
        return OAuthToken(accessToken: updated.accessToken, refreshToken: updated.refreshToken ?? refresh, tokenType: updated.tokenType, expiresAt: updated.expiresAt ?? previous.expiresAt)
    }

    private func decodeToken(_ request: URLRequest) async throws -> OAuthToken {
        let (data, response) = try await URLSession.shared.data(for: request)
        guard let http = response as? HTTPURLResponse, (200..<300).contains(http.statusCode) else { throw OAuthError.tokenExchangeFailed }
        guard let root = try? JSONSerialization.jsonObject(with: data) as? [String: Any], let access = root["access_token"] as? String else { throw OAuthError.invalidTokenResponse }
        let type = root["token_type"] as? String ?? "Bearer"
        let refresh = root["refresh_token"] as? String
        let expires = (root["expires_in"] as? NSNumber).map { Date().addingTimeInterval($0.doubleValue) }
        return OAuthToken(accessToken: access, refreshToken: refresh, tokenType: type, expiresAt: expires)
    }

    private static func formData(_ values: [String: String]) -> Data {
        var components = URLComponents()
        components.queryItems = values.keys.sorted().map { URLQueryItem(name: $0, value: values[$0]) }
        return Data((components.percentEncodedQuery ?? "").utf8)
    }
    private static func randomURLSafeString(byteCount: Int) throws -> String {
        var bytes = [UInt8](repeating: 0, count: byteCount)
        guard SecRandomCopyBytes(kSecRandomDefault, byteCount, &bytes) == errSecSuccess else { throw OAuthError.invalidConfiguration }
        return Data(bytes).base64URLEncodedString()
    }
    private func persistAccounts() { if let data = try? JSONEncoder().encode(accounts) { UserDefaults.standard.set(data, forKey: accountsKey) } }
    private func persistConfigurations() { if let data = try? JSONEncoder().encode(configurations) { UserDefaults.standard.set(data, forKey: configsKey) } }
    private func key(accountID: String) -> String { "oauth.\(accountID)" }
    private func saveToken(_ token: OAuthToken, accountID: String) -> Bool {
        guard let data = try? JSONEncoder().encode(token) else { return false }
        let accountKey = key(accountID: accountID)
        let query: [String: Any] = [kSecClass as String: kSecClassGenericPassword, kSecAttrService as String: keychainService, kSecAttrAccount as String: accountKey, kSecValueData as String: data, kSecAttrAccessible as String: kSecAttrAccessibleAfterFirstUnlockThisDeviceOnly]
        deleteToken(accountID: accountID)
        return SecItemAdd(query as CFDictionary, nil) == errSecSuccess
    }
    private func readToken(accountID: String) -> OAuthToken? {
        let query: [String: Any] = [kSecClass as String: kSecClassGenericPassword, kSecAttrService as String: keychainService, kSecAttrAccount as String: key(accountID), kSecReturnData as String: true, kSecMatchLimit as String: kSecMatchLimitOne]
        var result: CFTypeRef?
        guard SecItemCopyMatching(query as CFDictionary, &result) == errSecSuccess, let data = result as? Data else { return nil }
        return try? JSONDecoder().decode(OAuthToken.self, from: data)
    }
    private func deleteToken(accountID: String) { SecItemDelete([kSecClass as String: kSecClassGenericPassword, kSecAttrService as String: keychainService, kSecAttrAccount as String: key(accountID)] as CFDictionary) }
}

private extension Data {
    func base64URLEncodedString() -> String {
        base64EncodedString().replacingOccurrences(of: "+", with: "-").replacingOccurrences(of: "/", with: "_").replacingOccurrences(of: "=", with: "")
    }
}
