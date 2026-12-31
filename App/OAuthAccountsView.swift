import SwiftUI

struct OAuthAccountsView: View {
    @Environment(\.dismiss) private var dismiss
    @Bindable var library: OAuthAccountLibrary
    @State private var showingConfigEditor = false
    @State private var configToEdit: OAuthProviderConfiguration?
    @State private var message: String?

    var body: some View {
        NavigationStack {
            List {
                Section("CONNECTED ACCOUNTS") {
                    if library.accounts.isEmpty { Text("No OAuth accounts connected.").foregroundStyle(.secondary) }
                    ForEach(library.accounts) { account in
                        HStack {
                            Label(account.providerName, systemImage: "person.crop.circle.badge.checkmark")
                            Spacer()
                            if let expiry = account.expiresAt { Text(expiry, style: .relative).font(.caption).foregroundStyle(.secondary) }
                        }
                        .swipeActions { Button(role: .destructive) { library.remove(account) } label: { Label("Remove", systemImage: "trash") } }
                    }
                }
                Section("SIGN IN") {
                    ForEach(library.configurations) { configuration in
                        Button { signIn(configuration) } label: { Label("Sign in with \(configuration.name)", systemImage: "person.badge.key") }
                            .swipeActions { Button { configToEdit = configuration; showingConfigEditor = true } label: { Label("Edit", systemImage: "pencil") } }
                            .contextMenu {
                                Button { configToEdit = configuration; showingConfigEditor = true } label: { Label("Edit", systemImage: "pencil") }
                                Button(role: .destructive) { library.removeConfiguration(configuration) } label: { Label("Delete configuration", systemImage: "trash") }
                            }
                    }
                    Button { configToEdit = nil; showingConfigEditor = true } label: { Label("Add OAuth provider", systemImage: "plus.circle") }
                    if library.configurations.isEmpty { Text("Add an OAuth provider configuration. Register the astergroup://oauth/callback redirect URI with that provider.").font(.footnote).foregroundStyle(.secondary) }
                }
                Section { Text("OAuth tokens are stored in iOS Keychain. They are not included in backups or exported files.").font(.footnote).foregroundStyle(.secondary) }
            }
            .navigationTitle("OAuth accounts")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .cancellationAction) { Button("Close") { dismiss() } } }
            .sheet(isPresented: $showingConfigEditor) {
                OAuthProviderEditor(configuration: configToEdit) { config in
                    do { try library.saveConfiguration(config) }
                    catch { message = error.localizedDescription }
                }
            }
            .alert("OAuth", isPresented: Binding(get: { message != nil }, set: { if !$0 { message = nil } })) {
                Button("OK", role: .cancel) { message = nil }
            } message: { Text(message ?? "") }
        }
    }

    private func signIn(_ configuration: OAuthProviderConfiguration) {
        Task {
            let result = await library.signIn(configuration: configuration)
            switch result {
            case .success(let account): message = "Connected: \(account.providerName)"
            case .failure(let error): message = error.localizedDescription
            }
        }
    }
}

private struct OAuthProviderEditor: View {
    @Environment(\.dismiss) private var dismiss
    @State private var name: String
    @State private var authorizationURL: String
    @State private var tokenURL: String
    @State private var clientID: String
    @State private var scopes: String
    @State private var extraAuthorizationParameters: String
    @State private var extraTokenParameters: String
    private let existing: OAuthProviderConfiguration?
    private let onSave: (OAuthProviderConfiguration) -> Void

    init(configuration: OAuthProviderConfiguration?, onSave: @escaping (OAuthProviderConfiguration) -> Void) {
        existing = configuration; self.onSave = onSave
        _name = State(initialValue: configuration?.name ?? "")
        _authorizationURL = State(initialValue: configuration?.authorizationURL.absoluteString ?? "")
        _tokenURL = State(initialValue: configuration?.tokenURL.absoluteString ?? "")
        _clientID = State(initialValue: configuration?.clientID ?? "")
        _scopes = State(initialValue: configuration?.scopes.joined(separator: " ") ?? "")
        _extraAuthorizationParameters = State(initialValue: configuration?.authorizationParameters.map { "\($0.key)=\($0.value)" }.sorted().joined(separator: "\n") ?? "")
        _extraTokenParameters = State(initialValue: configuration?.tokenParameters.map { "\($0.key)=\($0.value)" }.sorted().joined(separator: "\n") ?? "")
    }
    private func parseParameters(_ text: String) -> [String: String] {
        var result: [String: String] = [:]
        for line in text.split(whereSeparator: \.isNewline) {
            let parts = line.split(separator: "=", maxSplits: 1).map(String.init)
            if parts.count == 2 {
                let key = parts[0].trimmingCharacters(in: .whitespaces)
                if !key.isEmpty { result[key] = parts[1].trimmingCharacters(in: .whitespaces) }
            }
        }
        return result
    }

    var body: some View {
        NavigationStack {
            Form {
                Section("PUBLIC OAUTH CLIENT") {
                    TextField("Provider name", text: $name)
                    TextField("Authorization URL", text: $authorizationURL).keyboardType(.URL).textInputAutocapitalization(.never).autocorrectionDisabled()
                    TextField("Token URL", text: $tokenURL).keyboardType(.URL).textInputAutocapitalization(.never).autocorrectionDisabled()
                    TextField("Client ID", text: $clientID).textInputAutocapitalization(.never).autocorrectionDisabled()
                    TextField("Scopes (space separated)", text: $scopes).textInputAutocapitalization(.never).autocorrectionDisabled()
                    Text("Authorization parameters · key=value per line").font(.caption).foregroundStyle(.secondary)
                    TextEditor(text: $extraAuthorizationParameters).frame(minHeight: 70).font(.system(.footnote, design: .monospaced))
                    Text("Token parameters · key=value per line").font(.caption).foregroundStyle(.secondary)
                    TextEditor(text: $extraTokenParameters).frame(minHeight: 70).font(.system(.footnote, design: .monospaced))
                    LabeledContent("Redirect URI", value: "astergroup://oauth/callback")
                }
                Section { Text("This uses Authorization Code + PKCE; no client secret belongs in an iOS app. Register the redirect URI exactly with the provider. Some services require additional provider-specific parameters and are not compatible with generic OAuth.").font(.footnote).foregroundStyle(.secondary) }
            }
            .navigationTitle(existing == nil ? "Add OAuth provider" : "Edit OAuth provider")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Save") {
                        guard let auth = URL(string: authorizationURL), let token = URL(string: tokenURL) else { return }
                        onSave(OAuthProviderConfiguration(id: existing?.id ?? UUID().uuidString, name: name.trimmingCharacters(in: .whitespacesAndNewlines), authorizationURL: auth, tokenURL: token, clientID: clientID.trimmingCharacters(in: .whitespacesAndNewlines), scopes: scopes.split(whereSeparator: \.isWhitespace).map(String.init), callbackScheme: "astergroup", authorizationParameters: parseParameters(extraAuthorizationParameters), tokenParameters: parseParameters(extraTokenParameters)))
                        dismiss()
                    }
                    .disabled(name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty || clientID.isEmpty || URL(string: authorizationURL) == nil || URL(string: tokenURL) == nil)
                }
            }
        }
    }
}
