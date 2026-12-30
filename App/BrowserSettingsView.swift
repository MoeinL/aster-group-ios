import SwiftUI
import WebKit

struct BrowserSettingsView: View {
    @Environment(\.dismiss) private var dismiss
    @Bindable var library: BrowserLibrary
    @State private var showingClearConfirmation = false
    @State private var message: String?

    var body: some View {
        NavigationStack {
            Form {
                Section("USER-AGENT") {
                    TextField("User-Agent", text: $library.userAgent, axis: .vertical)
                        .lineLimit(2...4).textInputAutocapitalization(.never).autocorrectionDisabled()
                    Button("Use default Safari identity") { library.userAgent = BrowserLibrary.defaultUserAgent }
                    Text("Leave this field empty to use the system WebKit User-Agent. Changes apply to new browser tabs.")
                        .font(.footnote).foregroundStyle(.secondary)
                }
                Section("COOKIES & WEBSITE DATA") {
                    Button("Clear cookies and website data", role: .destructive) { showingClearConfirmation = true }
                    Text("This clears cookies, caches, and website storage for the in-app browser only.")
                        .font(.footnote).foregroundStyle(.secondary)
                }
            }
            .navigationTitle("Browser settings")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .cancellationAction) { Button("Close") { dismiss() } } }
            .confirmationDialog("Clear browser data?", isPresented: $showingClearConfirmation, titleVisibility: .visible) {
                Button("Clear website data", role: .destructive) {
                    Task { await library.clearWebsiteData(); message = "Browser cookies and website data cleared." }
                }
                Button("Cancel", role: .cancel) {}
            } message: { Text("You will be signed out of websites in the in-app browser.") }
            .alert("Browser", isPresented: Binding(get: { message != nil }, set: { if !$0 { message = nil } })) {
                Button("OK", role: .cancel) { message = nil }
            } message: { Text(message ?? "") }
        }
    }
}
