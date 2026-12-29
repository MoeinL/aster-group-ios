import SwiftUI
#if canImport(AsterGroupCore)
import AsterGroupCore
#endif

private struct RoomLine: Identifiable, Codable {
    var id: UUID = UUID()
    let personaID: UUID?
    var text: String
    let isUser: Bool
    var sourcePrompt: String?
    var errorMessage: String?
}

struct GroupRoomView: View {
    let room: GroupChat
    let personas: [Persona]
    @Bindable var providers: ProviderLibrary
    @Bindable var skills: SkillLibrary
    @Bindable var memories: MemoryLibrary
    @Bindable var modelGroups: ModelGroupLibrary
    @State private var lines: [RoomLine]
    @State private var draft = ""
    @State private var isReplying = false
    @State private var replyTask: Task<Void, Never>?
    @State private var alertText: String?
    @State private var exportDocument: ChatExportDocument?
    @State private var exporting = false
    @FocusState private var inputFocused: Bool

    init(room: GroupChat, personas: [Persona], providers: ProviderLibrary, skills: SkillLibrary, memories: MemoryLibrary, modelGroups: ModelGroupLibrary) {
        self.room = room; self.personas = personas; self.providers = providers; self.skills = skills; self.memories = memories; self.modelGroups = modelGroups
        let key = "aster.room.messages.\(room.id.uuidString)"
        _lines = State(initialValue: (try? JSONDecoder().decode([RoomLine].self, from: UserDefaults.standard.data(forKey: key) ?? Data())) ?? [])
    }

    private var roomPersonas: [Persona] { personas.filter { room.personaIDs.contains($0.id) } }
    private var storageKey: String { "aster.room.messages.\(room.id.uuidString)" }

    var body: some View {
        VStack(spacing: 0) {
            ScrollViewReader { proxy in
                ScrollView {
                    LazyVStack(spacing: 16) {
                        if lines.isEmpty { welcome }
                        ForEach(lines) { line in
                            MessageBubble(line: line, persona: roomPersonas.first { $0.id == line.personaID }) { retry(line) }.id(line.id)
                        }
                    }.padding(.horizontal, 16).padding(.vertical, 20)
                }
                .onChange(of: lines.count) { _, _ in
                    saveLines()
                    if let last = lines.last { withAnimation { proxy.scrollTo(last.id, anchor: .bottom) } }
                }
                .onChange(of: lines.map(\.text)) { _, _ in saveLines() }
            }
            composer
        }
        .background(Color(uiColor: .systemGroupedBackground))
        .navigationTitle(room.title).navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                Menu {
                    Button {
                        exportDocument = ChatExportDocument(text: exportText())
                        exporting = true
                    } label: { Label("Export transcript", systemImage: "square.and.arrow.up") }
                    Divider()
                    ForEach(roomPersonas) { persona in Label(persona.name, systemImage: persona.avatar) }
                } label: { Image(systemName: "person.2") }.accessibilityLabel("Room actions")
            }
        }
        .alert("Chat request", isPresented: Binding(get: { alertText != nil }, set: { if !$0 { alertText = nil } })) {
            Button("OK", role: .cancel) { alertText = nil }
        } message: { Text(alertText ?? "") }
        .fileExporter(isPresented: $exporting, document: exportDocument, contentType: .plainText, defaultFilename: "\(room.title)-transcript") { result in
            if case .failure(let error) = result { alertText = error.localizedDescription }
        }
        .onDisappear { replyTask?.cancel() }
    }

    private var welcome: some View {
        VStack(spacing: 14) {
            Image(systemName: "bubble.left.and.bubble.right.fill").font(.system(size: 35)).foregroundStyle(.indigo)
            Text("A room for ideas").font(.title3.weight(.semibold))
            Text("Send a message to invite everyone, or mention a persona by name.\nExample: @Architect review this plan")
                .font(.subheadline).foregroundStyle(.secondary).multilineTextAlignment(.center)
            HStack(spacing: 6) {
                ForEach(roomPersonas) { persona in
                    Label(persona.name, systemImage: persona.avatar).font(.caption2.weight(.medium))
                        .padding(.horizontal, 9).padding(.vertical, 6).background(.indigo.opacity(0.09), in: Capsule())
                }
            }.padding(.top, 3)
            Text("Open Provider connections to add an API endpoint, model, and key.").font(.caption2).foregroundStyle(.tertiary).padding(.top, 7)
        }.frame(maxWidth: .infinity).padding(.top, 70).padding(.horizontal, 24)
    }

    private var composer: some View {
        HStack(alignment: .bottom, spacing: 10) {
            TextField("Message the group…", text: $draft, axis: .vertical)
                .lineLimit(1...5).focused($inputFocused).padding(.horizontal, 14).padding(.vertical, 11)
                .background(Color(uiColor: .secondarySystemGroupedBackground), in: RoundedRectangle(cornerRadius: 22))
                .submitLabel(.send).onSubmit(send)
            Button { isReplying ? replyTask?.cancel() : send() } label: {
                Image(systemName: isReplying ? "stop.fill" : "arrow.up").font(.system(size: 15, weight: .bold)).foregroundStyle(.white)
                    .frame(width: 42, height: 42).background(isReplying ? Color.red : Color.indigo, in: Circle())
            }.disabled(!isReplying && draft.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                .accessibilityLabel(isReplying ? "Stop generating" : "Send message")
        }.padding(.horizontal, 14).padding(.vertical, 10).background(.ultraThinMaterial)
    }

    private func send() {
        let text = draft.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !text.isEmpty, !isReplying else { return }
        draft = ""
        lines.append(RoomLine(personaID: nil, text: text, isUser: true, sourcePrompt: nil, errorMessage: nil)); saveLines()
        let selected = GroupChatCoordinator().selectedPersonas(roomPersonas, for: text)
        guard !selected.isEmpty else { alertText = "No room persona matched that @mention."; return }
        isReplying = true
        let history = lines.map { line -> ProviderTurn in
            if line.isUser { return ProviderTurn(role: "user", content: line.text) }
            let speaker = roomPersonas.first(where: { $0.id == line.personaID })?.name ?? "Persona"
            return ProviderTurn(role: "assistant", content: "[\(speaker)] \(line.text)")
        }.filter { !$0.content.isEmpty }
        replyTask = Task { @MainActor in
            await withTaskGroup(of: Void.self) { group in
                for persona in selected {
                    let lineID = UUID()
                    let stream = providers.stream(prompt: text, persona: persona, history: history, skillContext: memories.promptContext + skills.promptContext, modelGroups: modelGroups)
                    lines.append(RoomLine(id: lineID, personaID: persona.id, text: "", isUser: false, sourcePrompt: text, errorMessage: nil))
                    group.addTask {
                        do {
                            for try await chunk in stream {
                                guard !Task.isCancelled else { break }
                                await MainActor.run {
                                    guard let index = lines.firstIndex(where: { $0.id == lineID }) else { return }
                                    lines[index].text += chunk
                                }
                            }
                        } catch is CancellationError {
                        } catch {
                            await MainActor.run {
                                guard let index = lines.firstIndex(where: { $0.id == lineID }) else { return }
                                lines[index].errorMessage = error.localizedDescription
                                lines[index].text = "Request failed: \(error.localizedDescription)"
                            }
                        }
                    }
                }
            }
            if Task.isCancelled {
                for index in lines.indices where !lines[index].isUser && lines[index].text.isEmpty { lines[index].text = "Generation stopped." }
            }
            saveLines()
            isReplying = false
        }
    }

    private func retry(_ line: RoomLine) {
        guard !isReplying, let personaID = line.personaID, let prompt = line.sourcePrompt,
              let persona = roomPersonas.first(where: { $0.id == personaID }) else { return }
        guard let index = lines.firstIndex(where: { $0.id == line.id }) else { return }
        lines[index].text = ""
        lines[index].errorMessage = nil
        isReplying = true
        let history = lines.filter { $0.id != line.id }.map { item -> ProviderTurn in
            if item.isUser { return ProviderTurn(role: "user", content: item.text) }
            let speaker = roomPersonas.first(where: { $0.id == item.personaID })?.name ?? "Persona"
            return ProviderTurn(role: "assistant", content: "[\(speaker)] \(item.text)")
        }.filter { !$0.content.isEmpty }
        replyTask = Task { @MainActor in
            do {
                for try await chunk in providers.stream(prompt: prompt, persona: persona, history: history, skillContext: memories.promptContext + skills.promptContext, modelGroups: modelGroups) {
                    guard !Task.isCancelled else { break }
                    if let current = lines.firstIndex(where: { $0.id == line.id }) { lines[current].text += chunk }
                }
            } catch {
                if let current = lines.firstIndex(where: { $0.id == line.id }) {
                    lines[current].errorMessage = error.localizedDescription
                    lines[current].text = "Request failed: \(error.localizedDescription)"
                }
            }
            saveLines()
            isReplying = false
        }
    }

    private func exportText() -> String {
        lines.map { line in
            let name = line.isUser ? "You" : (roomPersonas.first(where: { $0.id == line.personaID })?.name ?? "Persona")
            return "[\(name)]\n\(line.text)"
        }.joined(separator: "\n\n")
    }

    private func saveLines() {
        if let data = try? JSONEncoder().encode(lines) { UserDefaults.standard.set(data, forKey: storageKey) }
    }
}

private struct MessageBubble: View {
    let line: RoomLine
    let persona: Persona?
    let onRetry: () -> Void
    var body: some View {
        HStack(alignment: .top, spacing: 9) {
            if !line.isUser {
                Image(systemName: persona?.avatar ?? "sparkles").font(.caption.weight(.semibold)).foregroundStyle(.indigo)
                    .frame(width: 28, height: 28).background(.indigo.opacity(0.1), in: Circle())
            } else { Spacer(minLength: 38) }
            VStack(alignment: line.isUser ? .trailing : .leading, spacing: 4) {
                if !line.isUser, let persona { Text(persona.name).font(.caption2.weight(.semibold)).foregroundStyle(.secondary) }
                Text(line.text.isEmpty ? "…" : line.text).font(.body).foregroundStyle(line.isUser ? .white : .primary)
                    .padding(.horizontal, 13).padding(.vertical, 10)
                    .background(line.isUser ? Color.indigo : (line.errorMessage == nil ? Color(uiColor: .secondarySystemGroupedBackground) : Color.red.opacity(0.12)), in: RoundedRectangle(cornerRadius: 17))
                if line.errorMessage != nil {
                    Button(action: onRetry) { Label("Retry", systemImage: "arrow.clockwise").font(.caption.weight(.semibold)) }
                        .buttonStyle(.borderless).foregroundStyle(.red)
                }
            }
            if !line.isUser { Spacer(minLength: 30) }
        }.frame(maxWidth: .infinity, alignment: line.isUser ? .trailing : .leading)
    }
}
