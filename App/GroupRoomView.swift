import SwiftUI
import AsterGroupCore

private struct RoomLine: Identifiable {
    let id = UUID()
    let personaID: UUID?
    var text: String
    let isUser: Bool
}

struct GroupRoomView: View {
    let room: GroupChat
    let personas: [Persona]
    @State private var lines: [RoomLine] = []
    @State private var draft = ""
    @State private var isReplying = false
    @FocusState private var inputFocused: Bool

    private var roomPersonas: [Persona] { personas.filter { room.personaIDs.contains($0.id) } }

    var body: some View {
        VStack(spacing: 0) {
            ScrollViewReader { proxy in
                ScrollView {
                    LazyVStack(spacing: 16) {
                        if lines.isEmpty { welcome }
                        ForEach(lines) { line in
                            MessageBubble(line: line, persona: roomPersonas.first { $0.id == line.personaID })
                                .id(line.id)
                        }
                        if isReplying {
                            HStack(spacing: 8) { ProgressView().controlSize(.small); Text("Personas are responding…").font(.caption).foregroundStyle(.secondary) }
                                .frame(maxWidth: .infinity, alignment: .leading).padding(.leading, 8)
                        }
                    }.padding(.horizontal, 16).padding(.vertical, 20)
                }
                .onChange(of: lines.count) { _, _ in if let last = lines.last { withAnimation { proxy.scrollTo(last.id, anchor: .bottom) } } }
            }
            composer
        }
        .background(Color(uiColor: .systemGroupedBackground))
        .navigationTitle(room.title)
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                Menu {
                    ForEach(roomPersonas) { persona in Label(persona.name, systemImage: persona.avatar) }
                } label: { Image(systemName: "person.2") }
                .accessibilityLabel("Room personas")
            }
        }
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
            Text("API connection is not configured yet").font(.caption2).foregroundStyle(.tertiary).padding(.top, 7)
        }.frame(maxWidth: .infinity).padding(.top, 70).padding(.horizontal, 24)
    }

    private var composer: some View {
        HStack(alignment: .bottom, spacing: 10) {
            TextField("Message the group…", text: $draft, axis: .vertical)
                .lineLimit(1...5).focused($inputFocused).padding(.horizontal, 14).padding(.vertical, 11)
                .background(Color(uiColor: .secondarySystemGroupedBackground), in: RoundedRectangle(cornerRadius: 22))
                .submitLabel(.send).onSubmit(send)
            Button(action: send) {
                Image(systemName: "arrow.up").font(.system(size: 16, weight: .bold)).foregroundStyle(.white)
                    .frame(width: 42, height: 42).background(draft.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ? Color.gray : Color.indigo, in: Circle())
            }.disabled(draft.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty || isReplying).accessibilityLabel("Send message")
        }.padding(.horizontal, 14).padding(.vertical, 10).background(.ultraThinMaterial)
    }

    private func send() {
        let text = draft.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !text.isEmpty, !isReplying else { return }
        draft = ""
        lines.append(RoomLine(personaID: nil, text: text, isUser: true))
        let selected = GroupChatCoordinator().selectedPersonas(roomPersonas, for: text)
        guard !selected.isEmpty else {
            lines.append(RoomLine(personaID: nil, text: "No room persona matched that mention. Try one of the names shown above.", isUser: false))
            return
        }
        isReplying = true
        Task { @MainActor in
            try? await Task.sleep(for: .milliseconds(450))
            for persona in selected {
                let prefix = text.contains("@") ? "I’m \(persona.name). " : "\(persona.name) here. "
                lines.append(RoomLine(personaID: persona.id, text: prefix + "The group chat UI is ready. Connect a model provider to enable AI responses.", isUser: false))
            }
            isReplying = false
        }
    }
}

private struct MessageBubble: View {
    let line: RoomLine
    let persona: Persona?

    var body: some View {
        HStack(alignment: .top, spacing: 9) {
            if !line.isUser {
                Image(systemName: persona?.avatar ?? "sparkles").font(.caption.weight(.semibold)).foregroundStyle(.indigo)
                    .frame(width: 28, height: 28).background(.indigo.opacity(0.1), in: Circle())
            } else { Spacer(minLength: 38) }
            VStack(alignment: line.isUser ? .trailing : .leading, spacing: 4) {
                if !line.isUser, let persona { Text(persona.name).font(.caption2.weight(.semibold)).foregroundStyle(.secondary) }
                Text(line.text).font(.body).foregroundStyle(line.isUser ? .white : .primary)
                    .padding(.horizontal, 13).padding(.vertical, 10)
                    .background(line.isUser ? Color.indigo : Color(uiColor: .secondarySystemGroupedBackground), in: RoundedRectangle(cornerRadius: 17))
            }
            if !line.isUser { Spacer(minLength: 30) }
        }.frame(maxWidth: .infinity, alignment: line.isUser ? .trailing : .leading)
    }
}
