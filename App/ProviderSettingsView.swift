import SwiftUI

struct ProviderSettingsView: View {
    @Environment(\.dismiss) private var dismiss
    @Bindable var providers: ProviderLibrary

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

    var body: some View {
        NavigationStack {
            Form {
                Section("MODEL PROVIDER") {
                    Picker("Protocol", selection: $providers.settings.protocolKind) {
                        ForEach(ChatProtocol.allCases) { kind in Text(kind.rawValue).tag(kind) }
                    }
                    TextField(endpointPlaceholder, text: $providers.settings.baseURL)
                        .keyboardType(.URL).textInputAutocapitalization(.never).autocorrectionDisabled()
                    TextField("Model", text: $providers.settings.model)
                        .textInputAutocapitalization(.never).autocorrectionDisabled()
                    TextField("Fallback models (one per line)", text: $providers.settings.fallbackModels, axis: .vertical)
                        .lineLimit(1...4).textInputAutocapitalization(.never).autocorrectionDisabled()
                    SecureField("API key", text: $providers.settings.apiKey)
                        .textInputAutocapitalization(.never).autocorrectionDisabled()
                }
                Section {
                    Label("API key is stored in iOS Keychain", systemImage: "lock.shield")
                        .font(.footnote).foregroundStyle(.secondary)
                    Text(protocolNote).font(.footnote).foregroundStyle(.secondary)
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
