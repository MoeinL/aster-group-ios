import SwiftUI
#if canImport(AsterGroupCore)
import AsterGroupCore
#endif

struct GroupHomeView: View {
    @Bindable var store: PersonaLibrary
    @Bindable var providers: ProviderLibrary
    @Bindable var skills: SkillLibrary
    @Bindable var memories: MemoryLibrary
    @Bindable var modelGroups: ModelGroupLibrary
    @Bindable var browser: BrowserLibrary
    @Bindable var terminal: TerminalSession
    @Bindable var oauth: OAuthAccountLibrary
    @Bindable var mounts: MountLibrary
    @State private var showingPersonaEditor = false
    @State private var showingProviderSettings = false
    @State private var showingSkills = false
    @State private var showingMemory = false
    @State private var showingBackup = false
    @State private var showingModelGroups = false
    @State private var showingBrowser = false
    @State private var showingTerminal = false
    @State private var showingOAuth = false
    @State private var showingMounts = false
    @State private var editingRoom: GroupChat?
    @State private var editingPersona: Persona?
    @State private var selectedRoom: GroupChat?

    var body: some View {
        NavigationStack {
            List {
                Section {
                    ForEach(store.rooms) { room in
                        Button { selectedRoom = room } label: {
                            HStack(spacing: 14) {
                                Image(systemName: "person.3.fill")
                                    .font(.title3).foregroundStyle(.white)
                                    .frame(width: 48, height: 48)
                                    .background(LinearGradient(colors: [.indigo, .purple], startPoint: .topLeading, endPoint: .bottomTrailing), in: RoundedRectangle(cornerRadius: 15))
                                VStack(alignment: .leading, spacing: 4) {
                                    Text(room.title).font(.headline).foregroundStyle(.primary)
                                    Text("\(room.personaIDs.count) personas · Group chat")
                                        .font(.caption).foregroundStyle(.secondary)
                                }
                                Spacer()
                                Image(systemName: "chevron.right").font(.caption.weight(.semibold)).foregroundStyle(.tertiary)
                            }.padding(.vertical, 5)
                        }.buttonStyle(.plain)
                        .contextMenu {
                            Button { editingRoom = room; showingRoomEditor = true } label: { Label("Edit room", systemImage: "pencil") }
                            Button(role: .destructive) { store.deleteRoom(room) } label: { Label("Delete room", systemImage: "trash") }
                        }
                    }
                } header: { Text("GROUP CHATS") }

                Section {
                    ForEach(store.personas) { persona in
                        Button {
                            editingPersona = persona
                            showingPersonaEditor = true
                        } label: {
                            HStack(spacing: 12) {
                                Image(systemName: persona.avatar).font(.title2).foregroundStyle(.indigo)
                                    .frame(width: 42, height: 42).background(.indigo.opacity(0.1), in: Circle())
                                VStack(alignment: .leading, spacing: 3) {
                                    Text(persona.name).font(.subheadline.weight(.semibold)).foregroundStyle(.primary)
                                    Text(persona.soul.isEmpty ? "Add a persona description" : persona.soul)
                                        .font(.caption).foregroundStyle(.secondary).lineLimit(1)
                                }
                                Spacer()
                                Image(systemName: "slider.horizontal.3").font(.caption).foregroundStyle(.tertiary)
                            }.padding(.vertical, 3)
                        }.buttonStyle(.plain)
                        .swipeActions {
                            Button(role: .destructive) { store.remove(persona) } label: { Label("Delete", systemImage: "trash") }
                        }
                    }
                    Button { editingPersona = nil; showingPersonaEditor = true } label: {
                        Label(store.personas.count >= 10 ? "Persona limit reached" : "Add persona", systemImage: "plus.circle.fill").foregroundStyle(.indigo)
                    }.disabled(store.personas.count >= 10)
                } header: { Text("PERSONAS · \(store.personas.count)/10") }

                Section {
                    Button { showingProviderSettings = true } label: {
                        Label("Provider connections", systemImage: "point.3.connected.trianglepath.dotted")
                    }
                    Button { showingSkills = true } label: { Label("Skills & tools · \(skills.skills.count)", systemImage: "puzzlepiece.extension") }
                    Button { showingBackup = true } label: { Label("Backup & restore", systemImage: "externaldrive") }
                    Button { showingMemory = true } label: { Label("Memory", systemImage: "brain.head.profile") }
                    Button { showingModelGroups = true } label: { Label("Model groups · \(modelGroups.groups.count)", systemImage: "square.stack.3d.up") }
                    Button { showingBrowser = true } label: { Label("Browser", systemImage: "safari") }
                    Button { showingTerminal = true } label: { Label("Terminal", systemImage: "terminal") }
                    Button { showingOAuth = true } label: { Label("OAuth accounts · \(oauth.accounts.count)", systemImage: "person.badge.key") }
                    Button { showingMounts = true } label: { Label("Folder mounts · \(mounts.folders.count)", systemImage: "folder.badge.plus") }
                } header: { Text("SETTINGS") }
            }
            .listStyle(.insetGrouped)
            .navigationTitle("Aster Group")
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button {
                        editingRoom = nil
                        showingRoomEditor = true
                    } label: { Image(systemName: "plus.bubble.fill") }
                        .accessibilityLabel("New group chat")
                }
            }
            .sheet(isPresented: $showingRoomEditor) {
                RoomEditorSheet(room: editingRoom, personas: store.personas) { store.saveRoom($0) }
            }
            .sheet(isPresented: $showingPersonaEditor) {
                PersonaEditorSheet(persona: editingPersona, providers: providers, modelGroups: modelGroups) { store.save($0) }
            }
            .sheet(isPresented: $showingMemory) {
                MemoryManagerView(library: memories)
            }
            .sheet(isPresented: $showingMounts) {
                MountManagerView(library: mounts)
            }
            .sheet(isPresented: $showingOAuth) {
                OAuthAccountsView(library: oauth)
            }
            .sheet(isPresented: $showingTerminal) {
                TerminalView(session: terminal)
            }
            .sheet(isPresented: $showingBrowser) {
                BrowserView(library: browser)
            }
            .sheet(isPresented: $showingModelGroups) {
                ModelGroupManagerView(library: modelGroups, providers: providers)
            }
            .sheet(isPresented: $showingBackup) {
                BackupManagerView(store: store, skills: skills, memories: memories)
            }
            .sheet(isPresented: $showingSkills) {
                SkillManagerView(library: skills)
            }
            .sheet(isPresented: $showingProviderSettings) {
                ProviderSettingsView(providers: providers)
            }
            .sheet(item: $selectedRoom) { room in
                NavigationStack { GroupRoomView(room: room, personas: store.personas, providers: providers, skills: skills, memories: memories, modelGroups: modelGroups) }
            }
        }
    }
}

private struct PersonaEditorSheet: View {
    @Environment(\.dismiss) private var dismiss
    @Bindable var providers: ProviderLibrary
    @Bindable var modelGroups: ModelGroupLibrary
    @State private var name: String
    @State private var avatar: String
    @State private var soul: String
    @State private var memory: String
    @State private var userProfile: String
    @State private var providerID: String
    @State private var modelGroupID: String
    private let existing: Persona?
    private let onSave: (Persona) -> Void

    init(persona: Persona?, providers: ProviderLibrary, modelGroups: ModelGroupLibrary, onSave: @escaping (Persona) -> Void) {
        self.providers = providers
        self.modelGroups = modelGroups
        existing = persona; self.onSave = onSave
        _name = State(initialValue: persona?.name ?? "")
        _avatar = State(initialValue: persona?.avatar ?? "sparkles")
        _soul = State(initialValue: persona?.soul ?? "")
        _memory = State(initialValue: persona?.memory ?? "")
        _userProfile = State(initialValue: persona?.userProfile ?? "")
        _providerID = State(initialValue: persona?.providerID ?? "")
        _modelGroupID = State(initialValue: persona?.modelGroupID ?? "")
    }

    var body: some View {
        NavigationStack {
            Form {
                Section("IDENTITY") {
                    TextField("Persona name", text: $name)
                    TextField("SF Symbol", text: $avatar)
                        .textInputAutocapitalization(.never)
                    Picker("Provider profile", selection: $providerID) {
                        Text("Use active default").tag("")
                        ForEach(providers.profiles) { profile in Text(profile.name).tag(profile.id) }
                    }
                    Picker("Model group", selection: $modelGroupID) {
                        Text("No model group").tag("")
                        ForEach(modelGroups.groups.filter(\.isEnabled)) { group in Text(group.name).tag(group.id) }
                    }
                }
                Section {
                    editor("SOUL", hint: "Role, expertise, voice, and response rules", text: $soul)
                    editor("MEMORY", hint: "Facts this persona should remember", text: $memory)
                    editor("USER", hint: "What this persona knows about you", text: $userProfile)
                } header: { Text("PERSONA CONTEXT") }
                Section {
                    Text("Each persona keeps independent context. Secrets and provider credentials belong in secure settings, never in these text fields.")
                        .font(.footnote).foregroundStyle(.secondary)
                }
            }
            .navigationTitle(existing == nil ? "New persona" : "Edit persona")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Save") {
                        let trimmed = name.trimmingCharacters(in: .whitespacesAndNewlines)
                        guard !trimmed.isEmpty else { return }
                        onSave(Persona(id: existing?.id ?? UUID(), name: trimmed, avatar: avatar.isEmpty ? "sparkles" : avatar, soul: soul, memory: memory, userProfile: userProfile, providerID: providerID.isEmpty ? nil : providerID, modelGroupID: modelGroupID.isEmpty ? nil : modelGroupID))
                        dismiss()
                    }.disabled(name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                }
            }
        }
    }

    private func editor(_ title: String, hint: String, text: Binding<String>) -> some View {
        VStack(alignment: .leading, spacing: 7) {
            Text(title).font(.caption.weight(.bold)).foregroundStyle(.indigo)
            TextEditor(text: text).frame(minHeight: 115).overlay(alignment: .topLeading) {
                if text.wrappedValue.isEmpty { Text(hint).font(.subheadline).foregroundStyle(.tertiary).padding(.top, 8).padding(.leading, 5).allowsHitTesting(false) }
            }
        }.padding(.vertical, 4)
    }
}

private struct RoomEditorSheet: View {
    @Environment(\.dismiss) private var dismiss
    @State private var title: String
    @State private var selectedIDs: Set<UUID>
    private let existing: GroupChat?
    private let personas: [Persona]
    private let onSave: (GroupChat) -> Void

    init(room: GroupChat?, personas: [Persona], onSave: @escaping (GroupChat) -> Void) {
        existing = room
        self.personas = personas
        self.onSave = onSave
        _title = State(initialValue: room?.title ?? "New group")
        _selectedIDs = State(initialValue: Set(room?.personaIDs ?? Array(personas.prefix(10)).map(\.id)))
    }

    var body: some View {
        NavigationStack {
            Form {
                Section("ROOM") {
                    TextField("Room name", text: $title)
                    Text("Choose up to ten personas. They respond together unless you @mention a specific persona.")
                        .font(.footnote).foregroundStyle(.secondary)
                }
                Section("PARTICIPANTS · \(selectedIDs.count)/10") {
                    ForEach(personas) { persona in
                        Toggle(isOn: Binding(get: { selectedIDs.contains(persona.id) }, set: { enabled in
                            if enabled, selectedIDs.count < 10 { selectedIDs.insert(persona.id) }
                            else if !enabled { selectedIDs.remove(persona.id) }
                        })) {
                            Label(persona.name, systemImage: persona.avatar)
                        }.disabled(!selectedIDs.contains(persona.id) && selectedIDs.count >= 10)
                    }
                }
            }
            .navigationTitle(existing == nil ? "New group" : "Edit group")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Save") {
                        let name = title.trimmingCharacters(in: .whitespacesAndNewlines)
                        guard !name.isEmpty, !selectedIDs.isEmpty, selectedIDs.count <= 10 else { return }
                        onSave(GroupChat(id: existing?.id ?? UUID(), title: name, personaIDs: personas.filter { selectedIDs.contains($0.id) }.map(\.id), createdAt: existing?.createdAt ?? .now, updatedAt: .now))
                        dismiss()
                    }.disabled(title.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty || selectedIDs.isEmpty || selectedIDs.count > 10)
                }
            }
        }
    }
}
