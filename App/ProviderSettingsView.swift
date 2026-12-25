import SwiftUI

struct ProviderSettingsView: View {
    @Environment(\.dismiss) private var dismiss
    @Bindable var providers: ProviderLibrary

    private func defaultEndpoint(for kind: ChatProtocol) -> String {
        switch kind {
        case .openAI: return "https://api.openai.com/v1/chat/completions"
        case .anthropic: return "https://api.anthropic.com/v1/messages"
        case .gemini: return "https://generativelanguage.googleapis.com"
        }
    }

    private var endpointPlaceholder: String {
        switch providers.settings.protocolKind {
        case .openAI: return "https://api.openai.com/v1/chat/completions"
        case .anthropic: return "https://api.anthropic.com/v1/messages"
        case .gemini: return "https://generativelanguage.googleapis.com"
        }
    }

    private var protocolNote: String {
        switch providers.settings.protocolKind {
        case .openAI: return "OpenAI-compatible Chat Completions streaming. Custom hosts should provide a compatible endpoint."
        case .anthropic: return "Anthropic Messages streaming. Use the Messages endpoint; the app supplies the required API headers."
        case .gemini: return "Gemini generateContent streaming. Enter the API base URL; the app constructs the model streaming endpoint."
        }
    }

    @State private var testMessage: String?
    @State private var isTesting = false

    var body: some View {
        NavigationStack {
            Form {
                Section("SAVED PROVIDERS") {
                    Picker("Configuration", selection: $providers.activeProfileID) {
                        ForEach(providers.profiles) { profile in Text(profile.name).tag(profile.id) }
                    }
                    TextField("Profile name", text: $providers.activeProfileName)
                    if providers.profiles.count > 1 {
                        Button("Delete this configuration", role: .destructive) { providers.removeActiveProfile() }
                    }
                }
                Section("MODEL PROVIDER") {
                    Picker("Protocol", selection: $providers.settings.protocolKind) {
                        ForEach(ChatProtocol.allCases) { kind in Text(kind.rawValue).tag(kind) }
                    }
                    .onChange(of: providers.settings.protocolKind) { _, newKind in
                        let knownDefaults = ["https://api.openai.com/v1/chat/completions", "https://api.anthropic.com/v1/messages", "https://generativelanguage.googleapis.com"]
                        if knownDefaults.contains(providers.settings.baseURL) {
                            providers.settings.baseURL = defaultEndpoint(for: newKind)
                        } else if providers.settings.baseURL.isEmpty {
                            providers.settings.baseURL = defaultEndpoint(for: newKind)
                        }
                    }
                    TextField(endpointPlaceholder, text: $providers.settings.baseURL)
                        .keyboardType(.URL).textInputAutocapitalization(.never).autocorrectionDisabled()
                    TextField("Model", text: $providers.settings.model)
                        .textInputAutocapitalization(.never).autocorrectionDisabled()
                    TextField("Fallback models (one per line)", text: $providers.settings.fallbackModels, axis: .vertical)
                        .lineLimit(1...4).textInputAutocapitalization(.never).autocorrectionDisabled()
                    Toggle("Try other saved providers if all models fail", isOn: $providers.settings.fallbackAcrossProfiles)
                    Button {
                        isTesting = true
                        Task {
                            let result = await providers.testActiveConnection()
                            isTesting = false
                            switch result {
                            case .success(let text): testMessage = "Success: \(text)"
                            case .failure(let error): testMessage = error.localizedDescription
                            }
                        }
                    } label: {
                        HStack { Text("Test connection"); Spacer(); if isTesting { ProgressView().controlSize(.small) } }
                    }.disabled(isTesting)

                    Label("API key is stored in iOS Keychain", systemImage: "lock.shield")
                        .font(.footnote).foregroundStyle(.secondary)
                    Text(protocolNote).font(.footnote).foregroundStyle(.secondary)
                    if let testMessage { Text(testMessage).font(.footnote).foregroundStyle(testMessage.hasPrefix("Success") ? .green : .red) }
                }
            }
            .navigationTitle("Provider")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Close") { dismiss() } }
                ToolbarItemGroup(placement: .confirmationAction) {
                    Button { providers.addProfile() } label: { Image(systemName: "plus") }.accessibilityLabel("Add provider profile")
                    Button("Save") { providers.save(); dismiss() }
                }
            }
        }
    }
}
