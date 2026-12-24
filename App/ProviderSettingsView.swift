import SwiftUI

struct ProviderSettingsView: View {
    @Environment(\.dismiss) private var dismiss
    @Bindable var providers: ProviderLibrary

    var body: some View {
        NavigationStack {
            Form {
                Section("OPENAI-COMPATIBLE API") {
                    TextField("Chat completions URL", text: $providers.settings.baseURL)
                        .keyboardType(.URL).textInputAutocapitalization(.never).autocorrectionDisabled()
                    TextField("Model", text: $providers.settings.model)
                        .textInputAutocapitalization(.never).autocorrectionDisabled()
                    SecureField("API key", text: $providers.settings.apiKey)
                        .textInputAutocapitalization(.never).autocorrectionDisabled()
                }
                Section {
                    Label("API key is stored in iOS Keychain", systemImage: "lock.shield")
                        .font(.footnote).foregroundStyle(.secondary)
                    Text("For custom providers, enter the full Chat Completions endpoint, such as https://your-host/v1/chat/completions. The key is not committed or stored in plain-text settings.")
                        .font(.footnote).foregroundStyle(.secondary)
                }
            }
            .navigationTitle("Provider")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Close") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) { Button("Save") { providers.save(); dismiss() } }
            }
        }
    }
}
