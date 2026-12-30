import SwiftUI
import Observation

struct TerminalLine: Identifiable, Codable, Equatable {
    let id: UUID
    let prompt: String?
    let text: String
    let isError: Bool
    init(prompt: String? = nil, text: String, isError: Bool = false) {
        self.id = UUID(); self.prompt = prompt; self.text = text; self.isError = isError
    }
}

@MainActor @Observable
final class TerminalSession {
    private let historyKey = "aster.terminal.lines.v1"
    var lines: [TerminalLine]
    var currentDirectory = "/var/mobile"

    init() {
        lines = (try? JSONDecoder().decode([TerminalLine].self, from: UserDefaults.standard.data(forKey: historyKey) ?? Data())) ?? [TerminalLine(text: "Aster Terminal · safe command shell", isError: false), TerminalLine(text: "Type help to see available commands.", isError: false)]
    }

    func execute(_ raw: String) {
        let command = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !command.isEmpty else { return }
        lines.append(TerminalLine(prompt: "aster$", text: command))
        let parts = command.split(separator: " ", maxSplits: 1).map(String.init)
        let name = parts.first ?? ""
        let argument = parts.count > 1 ? parts[1] : ""
        switch name {
        case "help":
            lines.append(TerminalLine(text: "Available: help, clear, pwd, echo <text>, whoami, date, version"))
        case "clear":
            lines.removeAll()
        case "pwd":
            lines.append(TerminalLine(text: currentDirectory))
        case "echo":
            lines.append(TerminalLine(text: argument))
        case "whoami":
            lines.append(TerminalLine(text: "mobile-user"))
        case "date":
            lines.append(TerminalLine(text: Date.now.formatted(date: .complete, time: .standard)))
        case "version":
            lines.append(TerminalLine(text: "Aster Terminal 0.1 · native command layer"))
        default:
            lines.append(TerminalLine(text: "Command not available in the safe shell: \(name)", isError: true))
        }
        persist()
    }

    func clearHistory() { lines.removeAll(); persist() }
    private func persist() { if let data = try? JSONEncoder().encode(lines) { UserDefaults.standard.set(data, forKey: historyKey) } }
}

struct TerminalView: View {
    @Environment(\.dismiss) private var dismiss
    @Bindable var session: TerminalSession
    @State private var command = ""
    @FocusState private var focused: Bool

    var body: some View {
        NavigationStack {
            VStack(spacing: 0) {
                ScrollViewReader { proxy in
                    ScrollView {
                        LazyVStack(alignment: .leading, spacing: 5) {
                            ForEach(session.lines) { line in
                                HStack(alignment: .top, spacing: 0) {
                                    if let prompt = line.prompt { Text(prompt + " ").foregroundStyle(.green) }
                                    Text(line.text).foregroundStyle(line.isError ? .red : .primary)
                                }.font(.system(.callout, design: .monospaced)).textSelection(.enabled).id(line.id)
                            }
                        }.frame(maxWidth: .infinity, alignment: .leading).padding(14)
                    }
                    .background(Color.black)
                    .foregroundStyle(.white)
                    .onChange(of: session.lines.count) { _, _ in if let last = session.lines.last { proxy.scrollTo(last.id, anchor: .bottom) } }
                }
                HStack(spacing: 8) {
                    Text("aster$").font(.system(.callout, design: .monospaced)).foregroundStyle(.green)
                    TextField("command", text: $command).font(.system(.callout, design: .monospaced)).foregroundStyle(.white).focused($focused).textInputAutocapitalization(.never).autocorrectionDisabled().submitLabel(.send).onSubmit(run)
                    Button(action: run) { Image(systemName: "arrow.up.circle.fill").foregroundStyle(.green) }.disabled(command.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                }.padding(12).background(Color.black)
            }
            .background(Color.black)
            .navigationTitle("Terminal")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Close") { dismiss() } }
                ToolbarItem(placement: .topBarTrailing) { Button { session.clearHistory() } label: { Image(systemName: "trash") }.accessibilityLabel("Clear terminal") }
            }
        }
        .preferredColorScheme(.dark)
    }

    private func run() {
        session.execute(command); command = ""; focused = true
    }
}
