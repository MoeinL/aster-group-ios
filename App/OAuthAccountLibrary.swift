import Foundation
import AuthenticationServices
import Security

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

struct OAuthProviderConfiguration: Identifiable, Equatable {
    let id: String
    let name: String
    let authorizationURL: URL
    let tokenURL: URL
    let clientID: String
    let scopes: [String]
    let callbackScheme: String
}

enum OAuthError: LocalizedError {
    case invalidConfiguration, cancelled, callbackMissing, tokenExchangeFailed, invalidTokenResponse
    var errorDescription: String? {
        switch self {
        case .invalidConfiguration: return "OAuth configuration is incomplete or invalid."
        case .cancelled: return "Sign-in was cancelled."
        case .callbackMissing: return "The sign-in callback did not contain an authorization code."
        case .tokenExchangeFailed: return "The provider rejected the authorization code."
        case .invalidTokenResponse: return "The provider returned an invalid token response."
        }
    }
}

@MainActor @Observable
final class OAuthAccountLibrary: NSObject, ASWebAuthenticationPresentationContextProviding {
    private let accountsKey = "aster.oauth.accounts.v1"
    private let keychainService = "com.moein.aster-group.oauth"
    private(set) var accounts: [OAuthAccount]
    private var sessions: [UUID: ASWebAuthenticationSession] = [:]

    override init() {
        accounts = (try? JSONDecoder().decode([OAuthAccount].self, from: UserDefaults.standard.data(forKey: accountsKey) ?? Data())) ?? []
        super.init()
    }

    func signIn(configuration: OAuthProviderConfiguration) async -> Result<OAuthAccount, Error> {
        guard let callback = await authorizationCode(configuration: configuration) else { return .failure(OAuthError.cancelled) }
        guard let code = callback.queryItems?.first(where: { $0.name == "code" })?.value else { return .failure(OAuthError.callbackMissing) }
        do {
            let token = try await exchange(code: code, configuration: configuration)
            let account = OAuthAccount(id: UUID().uuidString, providerName: configuration.name, displayName: configuration.name, tokenType: token.tokenType, expiresAt: token.expiresAt, scopes: configuration.scopes)
            accounts.removeAll { $0.providerName == configuration.name }
            accounts.append(account)
            persist()
            saveToken(token, accountID: account.id)
            return .success(account)
        } catch { return .failure(error) }
    }

    func remove(_ account: OAuthAccount) {
        accounts.removeAll { $0.id == account.id }
        deleteToken(accountID: account.id)
        persist()
    }

    func token(for account: OAuthAccount) -> OAuthToken? { readToken(accountID: account.id) }

    func presentationAnchor(for session: ASWebAuthenticationSession) -> ASPresentationAnchor { ASPresentationAnchor() }

    private func authorizationCode(configuration: OAuthProviderConfiguration) async -> URL? {
        await withCheckedContinuation { continuation in
            var components = URLComponents(url: configuration.authorizationURL, resolvingAgainstBaseURL: false)
            var items = components?.queryItems ?? []
            items += [URLQueryItem(name: "client_id", value: configuration.clientID), URLQueryItem(name: "response_type", value: "code"), URLQueryItem(name: "scope", value: configuration.scopes.joined(separator: " ")), URLQueryItem(name: "redirect_uri", value: "\(configuration.callbackScheme)://oauth/callback")]
            components?.queryItems = items
            guard let url = components?.url else { continuation.resume(returning: nil); return }
            let id = UUID()
            let session = ASWebAuthenticationSession(url: url, callbackURLScheme: configuration.callbackScheme) { [weak self] callback, error in
                Task { @MainActor in
                    self?.sessions.removeValue(forKey: id)
                    continuation.resume(returning: callback)
                }
                _ = error
            }
            session.presentationContextProvider = self
            session.prefersEphemeralWebBrowserSession = false
            sessions[id] = session
            if !session.start() { sessions.removeValue(forKey: id); continuation.resume(returning: nil) }
        }
    }

    private func exchange(code: String, configuration: OAuthProviderConfiguration) async throws -> OAuthToken {
        var request = URLRequest(url: configuration.tokenURL, timeoutInterval: 30)
        request.httpMethod = "POST"
        request.setValue("application/x-www-form-urlencoded", forHTTPHeaderField: "Content-Type")
        let body = ["grant_type": "authorization_code", "code": code, "client_id": configuration.clientID, "redirect_uri": "\(configuration.callbackScheme)://oauth/callback"].map { "\($0.key)=\($0.value.addingPercentEncoding(withAllowedCharacters: .urlQueryAllowed) ?? $0.value)" }.joined(separator: "&")
        request.httpBody = Data(body.utf8)
        let (data, response) = try await URLSession.shared.data(for: request)
        guard let http = response as? HTTPURLResponse, (200..<300).contains(http.statusCode) else { throw OAuthError.tokenExchangeFailed }
        guard let root = try? JSONSerialization.jsonObject(with: data) as? [String: Any], let access = root["access_token"] as? String else { throw OAuthError.invalidTokenResponse }
        let type = root["token_type"] as? String ?? "Bearer"
        let refresh = root["refresh_token"] as? String
        let expires = (root["expires_in"] as? NSNumber).map { Date().addingTimeInterval($0.doubleValue) }
        return OAuthToken(accessToken: access, refreshToken: refresh, tokenType: type, expiresAt: expires)
    }

    private func persist() { if let data = try? JSONEncoder().encode(accounts) { UserDefaults.standard.set(data, forKey: accountsKey) } }
    private func key(accountID: String) -> String { "oauth.\(accountID)" }
    private func saveToken(_ token: OAuthToken, accountID: String) {
        guard let data = try? JSONEncoder().encode(token) else { return }
        let query: [String: Any] = [kSecClass as String: kSecClassGenericPassword, kSecAttrService as String: keychainService, kSecAttrAccount as String: key(accountID), kSecValueData as String: data, kSecAttrAccessible as String: kSecAttrAccessibleAfterFirstUnlockThisDeviceOnly]
        SecItemDelete([kSecClass as String: kSecClassGenericPassword, kSecAttrService as String: keychainService, kSecAttrAccount as String: key(accountID)] as CFDictionary)
        SecItemAdd(query as CFDictionary, nil)
    }
    private func readToken(accountID: String) -> OAuthToken? {
        let query: [String: Any] = [kSecClass as String: kSecClassGenericPassword, kSecAttrService as String: keychainService, kSecAttrAccount as String: key(accountID), kSecReturnData as String: true, kSecMatchLimit as String: kSecMatchLimitOne]
        var result: CFTypeRef?
        guard SecItemCopyMatching(query as CFDictionary, &result) == errSecSuccess, let data = result as? Data else { return nil }
        return try? JSONDecoder().decode(OAuthToken.self, from: data)
    }
    private func deleteToken(accountID: String) { SecItemDelete([kSecClass as String: kSecClassGenericPassword, kSecAttrService as String: keychainService, kSecAttrAccount as String: key(accountID)] as CFDictionary) }
}
