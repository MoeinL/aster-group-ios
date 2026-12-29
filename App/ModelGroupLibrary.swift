import Foundation
import SwiftUI
import Observation

struct ModelGroup: Codable, Identifiable, Equatable {
    var id: String = UUID().uuidString
    var name: String
    var providerIDs: [String]
    var isEnabled: Bool = true
}

@MainActor @Observable
final class ModelGroupLibrary {
    private let storageKey = "aster.model-groups.v1"
    private(set) var groups: [ModelGroup]

    init() {
        groups = (try? JSONDecoder().decode([ModelGroup].self, from: UserDefaults.standard.data(forKey: storageKey) ?? Data())) ?? []
    }

    func reloadFromDisk() { groups = (try? JSONDecoder().decode([ModelGroup].self, from: UserDefaults.standard.data(forKey: storageKey) ?? Data())) ?? [] }
    func save(_ group: ModelGroup) {
        if let index = groups.firstIndex(where: { $0.id == group.id }) { groups[index] = group } else { groups.append(group) }
        persist()
    }
    func remove(_ group: ModelGroup) { groups.removeAll { $0.id == group.id }; persist() }
    private func persist() { if let data = try? JSONEncoder().encode(groups) { UserDefaults.standard.set(data, forKey: storageKey) } }
}

struct ModelGroupManagerView: View {
    @Environment(\.dismiss) private var dismiss
    @Bindable var library: ModelGroupLibrary
    @Bindable var providers: ProviderLibrary
    @State private var editing: ModelGroup?
    @State private var showingEditor = false

    var body: some View {
        NavigationStack {
            List {
                ForEach(library.groups) { group in
                    Button { editing = group; showingEditor = true } label: {
                        VStack(alignment: .leading, spacing: 4) {
                            Label(group.name, systemImage: group.isEnabled ? "square.stack.3d.up.fill" : "pause.circle")
                                .foregroundStyle(.primary)
                            Text("\(group.providerIDs.count) provider(s) · ordered fallback")
                                .font(.caption).foregroundStyle(.secondary)
                        }.padding(.vertical, 4)
                    }.buttonStyle(.plain)
                    .swipeActions { Button(role: .destructive) { library.remove(group) } label: { Label("Delete", systemImage: "trash") } }
                }
                Button { editing = nil; showingEditor = true } label: { Label("Add model group", systemImage: "plus.circle.fill") }
            }
            .navigationTitle("Model groups")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .cancellationAction) { Button("Close") { dismiss() } } }
            .sheet(isPresented: $showingEditor) { ModelGroupEditor(group: editing, providers: providers) { library.save($0) } }
        }
    }
}

private struct ModelGroupEditor: View {
    @Environment(\.dismiss) private var dismiss
    @Bindable var providers: ProviderLibrary
    @State private var name: String
    @State private var selected: [String]
    @State private var enabled: Bool
    private let existing: ModelGroup?
    private let onSave: (ModelGroup) -> Void

    init(group: ModelGroup?, providers: ProviderLibrary, onSave: @escaping (ModelGroup) -> Void) {
        existing = group; self.providers = providers; self.onSave = onSave
        _name = State(initialValue: group?.name ?? "New group")
        _selected = State(initialValue: group?.providerIDs ?? providers.profiles.map(\.id))
        _enabled = State(initialValue: group?.isEnabled ?? true)
    }
    var body: some View {
        NavigationStack {
            Form {
                TextField("Group name", text: $name)
                Toggle("Enabled", isOn: $enabled)
                Section("ORDERED PROVIDERS") {
                    ForEach(providers.profiles) { profile in
                        Toggle(profile.name, isOn: Binding(get: { selected.contains(profile.id) }, set: { on in
                            if on { if !selected.contains(profile.id) { selected.append(profile.id) } }
                            else { selected.removeAll { $0 == profile.id } }
                        }))
                    }
                    Text("Providers are tried in the order shown in Provider settings. The first available one handles the request.")
                        .font(.footnote).foregroundStyle(.secondary)
                }
            }
            .navigationTitle(existing == nil ? "New model group" : "Edit model group")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) { Button("Save") {
                    let trimmed = name.trimmingCharacters(in: .whitespacesAndNewlines)
                    guard !trimmed.isEmpty, !selected.isEmpty else { return }
                    onSave(ModelGroup(id: existing?.id ?? UUID().uuidString, name: trimmed, providerIDs: selected, isEnabled: enabled)); dismiss()
                }.disabled(name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty || selected.isEmpty) }
            }
        }
    }
}
