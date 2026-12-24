import SwiftUI
import UniformTypeIdentifiers

struct SkillManagerView: View {
    @Environment(\.dismiss) private var dismiss
    @Bindable var library: SkillLibrary
    @State private var isImporting = false
    @State private var errorText: String?
    @State private var statusText: String?

    var body: some View {
        NavigationStack {
            List {
                Section {
                    if library.skills.isEmpty {
                        ContentUnavailableView("No skills yet", systemImage: "puzzlepiece.extension", description: Text("Import Markdown skill files to give personas reusable instructions."))
                            .listRowBackground(Color.clear)
                    }
                    ForEach(library.skills) { skill in
                        VStack(alignment: .leading, spacing: 7) {
                            Toggle(isOn: Binding(get: { skill.enabled }, set: { library.setEnabled($0, for: skill.id) })) {
                                VStack(alignment: .leading, spacing: 3) {
                                    Text(skill.name).font(.headline)
                                    Text(skill.markdown).font(.caption).foregroundStyle(.secondary).lineLimit(2)
                                }
                            }
                        }.padding(.vertical, 4)
                        .swipeActions {
                            Button(role: .destructive) { library.remove(skill.id) } label: { Label("Delete", systemImage: "trash") }
                        }
                    }
                } footer: {
                    Text("Enabled skill text is added to persona requests. Only import skill files you trust; instructions can affect model behavior.")
                }
            }
            .navigationTitle("Skills")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Close") { dismiss() } }
                ToolbarItem(placement: .primaryAction) { Button { isImporting = true } label: { Label("Import", systemImage: "square.and.arrow.down") } }
            }
            .fileImporter(isPresented: $isImporting, allowedContentTypes: [.plainText, UTType(filenameExtension: "md") ?? .plainText], allowsMultipleSelection: true, onCompletion: handleImport)
            .alert(errorText == nil ? "Import complete" : "Skill import", isPresented: Binding(get: { errorText != nil || statusText != nil }, set: { if !$0 { errorText = nil; statusText = nil } })) {
                Button("OK", role: .cancel) { errorText = nil; statusText = nil }
            } message: { Text(errorText ?? statusText ?? "") }
        }
    }

    private func handleImport(_ result: Result<[URL], Error>) {
        switch result {
        case .failure(let error): errorText = error.localizedDescription
        case .success(let urls):
            var imported = 0
            var failures: [String] = []
            for url in urls {
                let granted = url.startAccessingSecurityScopedResource()
                defer { if granted { url.stopAccessingSecurityScopedResource() } }
                do {
                    try library.importMarkdown(name: url.lastPathComponent, data: Data(contentsOf: url))
                    imported += 1
                } catch { failures.append(error.localizedDescription) }
            }
            if failures.isEmpty { statusText = "Imported \(imported) skill(s)." }
            else { errorText = "Imported \(imported).\n" + failures.joined(separator: "\n") }
        }
    }
}
