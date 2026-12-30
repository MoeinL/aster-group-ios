import SwiftUI

struct OAuthAccountsView: View {
    @Environment(\.dismiss) private var dismiss
    @Bindable var library: OAuthAccountLibrary
    @State private var message: String?
    let configurations: [OAuthProviderConfiguration]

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
                    ForEach(configurations) { configuration in
                        Button { signIn(configuration) } label: { Label("Sign in with \(configuration.name)", systemImage: "person.badge.key") }
                    }
                    if configurations.isEmpty { Text("Add an OAuth provider configuration in the project before signing in.").font(.footnote).foregroundStyle(.secondary) }
                }
                Section { Text("OAuth tokens are stored in iOS Keychain. They are not included in backups or exported files.").font(.footnote).foregroundStyle(.secondary) }
            }
            .navigationTitle("OAuth accounts")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .cancellationAction) { Button("Close") { dismiss() } } }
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
