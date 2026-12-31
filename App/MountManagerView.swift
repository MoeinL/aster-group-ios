import SwiftUI
import UniformTypeIdentifiers

struct MountManagerView: View {
    @Environment(\.dismiss) private var dismiss
    @Bindable var library: MountLibrary
    @State private var importing = false
    @State private var errorText: String?
    @State private var selectedFolder: MountedFolder?

    var body: some View {
        NavigationStack {
            List {
                if library.folders.isEmpty {
                    ContentUnavailableView("No folders mounted", systemImage: "folder.badge.plus", description: Text("Mount folders from the Files app to browse them inside Aster Group."))
                }
                ForEach(library.folders) { folder in
                    Button { selectedFolder = folder } label: {
                        Label(folder.name, systemImage: "folder.fill").foregroundStyle(.primary)
                    }
                    .swipeActions { Button(role: .destructive) { library.remove(folder) } label: { Label("Remove", systemImage: "trash") } }
                }
                Button { importing = true } label: { Label("Mount folder from Files", systemImage: "plus") }
            }
            .navigationTitle("Folder mounts")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .cancellationAction) { Button("Close") { dismiss() } } }
            .fileImporter(isPresented: $importing, allowedContentTypes: [.folder], allowsMultipleSelection: false) { result in
                do { try library.add(url: result.get()) }
                catch { errorText = error.localizedDescription }
            }
            .sheet(item: $selectedFolder) { folder in MountedFolderBrowser(folder: folder, library: library) }
            .alert("Folder mount", isPresented: Binding(get: { errorText != nil }, set: { if !$0 { errorText = nil } })) {
                Button("OK", role: .cancel) { errorText = nil }
            } message: { Text(errorText ?? "") }
        }
    }
}

private struct MountedFolderBrowser: View {
    @Environment(\.dismiss) private var dismiss
    let folder: MountedFolder
    @Bindable var library: MountLibrary
    @State private var path = ""
    @State private var entries: [MountedEntry] = []
    @State private var preview: String?
    @State private var previewTitle = "File"
    @State private var errorText: String?
    @State private var showingCreate = false
    @State private var newFileName = "notes.md"
    @State private var newFileText = ""

    var body: some View {
        NavigationStack {
            List {
                if !path.isEmpty { Button { goUp() } label: { Label("..", systemImage: "arrow.turn.up.left") } }
                ForEach(entries) { entry in
                    Button { open(entry) } label: {
                        HStack {
                            Label(entry.name, systemImage: entry.isDirectory ? "folder" : "doc.text")
                            Spacer()
                            if let bytes = entry.fileSize, !entry.isDirectory { Text(ByteCountFormatter.string(fromByteCount: bytes, countStyle: .file)).font(.caption).foregroundStyle(.secondary) }
                        }.foregroundStyle(.primary)
                    }
                }
                if entries.isEmpty { ContentUnavailableView("Empty folder", systemImage: "folder", description: Text(path.isEmpty ? folder.name : path)) }
            }
            .navigationTitle(path.isEmpty ? folder.name : URL(fileURLWithPath: path).lastPathComponent)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Close") { dismiss() } }
                ToolbarItem(placement: .primaryAction) {
                    Button { showingCreate = true } label: { Image(systemName: "plus") }.accessibilityLabel("Create text file")
                }
            }
            .onAppear(perform: reload)
            .sheet(isPresented: $showingCreate) {
                NavigationStack {
                    Form {
                        TextField("File name", text: $newFileName).textInputAutocapitalization(.never).autocorrectionDisabled()
                        Section("CONTENTS") { TextEditor(text: $newFileText).frame(minHeight: 220) }
                    }
                    .navigationTitle("New text file")
                    .navigationBarTitleDisplayMode(.inline)
                    .toolbar {
                        ToolbarItem(placement: .cancellationAction) { Button("Cancel") { showingCreate = false } }
                        ToolbarItem(placement: .confirmationAction) {
                            Button("Save") {
                                let name = newFileName.trimmingCharacters(in: .whitespacesAndNewlines)
                                guard !name.isEmpty, !name.contains("/"), name != ".", name != ".." else { errorText = "Enter a simple file name without slashes."; showingCreate = false; return }
                                let target = path.isEmpty ? name : path + "/" + name
                                do { try library.writeText(newFileText, relativePath: target, in: folder); showingCreate = false; newFileText = ""; reload() }
                                catch { errorText = error.localizedDescription; showingCreate = false }
                            }.disabled(newFileName.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                        }
                    }
                }
            }
            .sheet(isPresented: Binding(get: { preview != nil }, set: { if !$0 { preview = nil } })) {
                NavigationStack {
                    ScrollView { Text(preview ?? "").font(.system(.body, design: .monospaced)).textSelection(.enabled).frame(maxWidth: .infinity, alignment: .leading).padding() }
                        .navigationTitle(previewTitle).navigationBarTitleDisplayMode(.inline)
                        .toolbar { ToolbarItem(placement: .confirmationAction) { Button("Done") { preview = nil } } }
                }
            }
            .alert("Folder mount", isPresented: Binding(get: { errorText != nil }, set: { if !$0 { errorText = nil } })) {
                Button("OK", role: .cancel) { errorText = nil }
            } message: { Text(errorText ?? "") }
        }
    }

    private func reload() {
        do { entries = try library.list(folder, relativePath: path) }
        catch { errorText = error.localizedDescription }
    }
    private func open(_ entry: MountedEntry) {
        if entry.isDirectory { path = entry.relativePath; reload() }
        else {
            do { previewTitle = entry.name; preview = try library.readText(entry, in: folder) }
            catch { errorText = error.localizedDescription }
        }
    }
    private func goUp() {
        var parts = path.split(separator: "/").map(String.init)
        if !parts.isEmpty { parts.removeLast() }
        path = parts.joined(separator: "/"); reload()
    }
}
