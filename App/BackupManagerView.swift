import Foundation
import SwiftUI
import UniformTypeIdentifiers
#if canImport(AsterGroupCore)
import AsterGroupCore
#endif

struct AsterBackupPayload: Codable {
    var formatVersion: Int = 1
    var createdAt: Date = .now
    var personas: [Persona]
    var rooms: [GroupChat]
    var skills: [InstalledSkill]
    var globalMemory: String
    var dailyMemory: Data?
    var roomMessages: [String: Data]

    static func capture() -> AsterBackupPayload {
        let defaults = UserDefaults.standard
        let personas = (try? JSONDecoder().decode([Persona].self, from: defaults.data(forKey: "aster.personas.v1") ?? Data())) ?? []
        let rooms = (try? JSONDecoder().decode([GroupChat].self, from: defaults.data(forKey: "aster.rooms.v1") ?? Data())) ?? []
        let skills = (try? JSONDecoder().decode([InstalledSkill].self, from: defaults.data(forKey: "aster.skills.v1") ?? Data())) ?? []
        let globalMemory = defaults.string(forKey: "aster.memory.global.v1") ?? ""
        let dailyMemory = defaults.data(forKey: "aster.memory.daily.v1")
        let messages = defaults.dictionaryRepresentation().reduce(into: [String: Data]()) { result, item in
            if item.key.hasPrefix("aster.room.messages."), let data = item.value as? Data { result[item.key] = data }
        }
        return AsterBackupPayload(personas: personas, rooms: rooms, skills: skills, globalMemory: globalMemory, dailyMemory: dailyMemory, roomMessages: messages)
    }

    func validate() throws {
        guard formatVersion == 1 else { throw BackupError.unsupportedVersion }
        guard personas.count <= 200, rooms.count <= 500, skills.count <= 500, roomMessages.count <= 5000 else { throw BackupError.tooManyItems }
        let personaIDs = personas.map(\.id)
        guard Set(personaIDs).count == personaIDs.count else { throw BackupError.duplicateIDs }
        let roomIDs = rooms.map(\.id)
        guard Set(roomIDs).count == roomIDs.count else { throw BackupError.duplicateIDs }
        if let dailyMemory {
            guard dailyMemory.count <= 10 * 1024 * 1024,
                  (try? JSONDecoder().decode([String: String].self, from: dailyMemory)) != nil else { throw BackupError.invalidMemory }
        }
        let known = Set(personaIDs)
        guard rooms.allSatisfy({ Set($0.personaIDs).isSubset(of: known) && $0.personaIDs.count <= 10 }) else { throw BackupError.invalidRoom }
        let knownRooms = Set(roomIDs.map { "aster.room.messages.\($0.uuidString)" })
        guard roomMessages.keys.allSatisfy({ knownRooms.contains($0) }) else { throw BackupError.invalidMessages }
        for (key, data) in roomMessages {
            guard key.hasPrefix("aster.room.messages."), data.count <= 20 * 1024 * 1024 else { throw BackupError.invalidMessages }
        }
    }

    func restore() throws {
        try validate()
        let defaults = UserDefaults.standard
        let encoder = JSONEncoder()
        defaults.set(try encoder.encode(personas), forKey: "aster.personas.v1")
        defaults.set(try encoder.encode(rooms), forKey: "aster.rooms.v1")
        defaults.set(try encoder.encode(skills), forKey: "aster.skills.v1")
        defaults.set(globalMemory, forKey: "aster.memory.global.v1")
        if let dailyMemory { defaults.set(dailyMemory, forKey: "aster.memory.daily.v1") }
        else { defaults.removeObject(forKey: "aster.memory.daily.v1") }
        for key in defaults.dictionaryRepresentation().keys where key.hasPrefix("aster.room.messages.") { defaults.removeObject(forKey: key) }
        roomMessages.forEach { defaults.set($0.value, forKey: $0.key) }
    }
}

struct AsterBackupDocument: FileDocument {
    static var readableContentTypes: [UTType] { [.json] }
    var payload: AsterBackupPayload

    init(payload: AsterBackupPayload = AsterBackupPayload.capture()) { self.payload = payload }
    init(configuration: ReadConfiguration) throws {
        guard let data = configuration.file.regularFileContents, data.count <= 100 * 1024 * 1024 else { throw BackupError.invalidFile }
        payload = try JSONDecoder().decode(AsterBackupPayload.self, from: data)
        try payload.validate()
    }
    func fileWrapper(configuration: WriteConfiguration) throws -> FileWrapper {
        try payload.validate()
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        return FileWrapper(regularFileWithContents: try encoder.encode(payload))
    }
}

enum BackupError: LocalizedError {
    case unsupportedVersion, tooManyItems, duplicateIDs, invalidRoom, invalidMessages, invalidMemory, invalidFile
    var errorDescription: String? {
        switch self {
        case .unsupportedVersion: return "This backup format version is not supported."
        case .tooManyItems: return "This backup contains an unusually large number of items."
        case .duplicateIDs: return "The backup contains duplicate identifiers."
        case .invalidRoom: return "A room references missing personas or exceeds ten participants."
        case .invalidMessages: return "The backup contains invalid or oversized room data."
        case .invalidMemory: return "The backup contains invalid or oversized memory data."
        case .invalidFile: return "The selected backup file is empty or invalid."
        }
    }
}

struct BackupManagerView: View {
    @Environment(\.dismiss) private var dismiss
    @Bindable var store: PersonaLibrary
    @Bindable var skills: SkillLibrary
    @Bindable var memories: MemoryLibrary
    @State private var document = AsterBackupDocument()
    @State private var exporting = false
    @State private var importing = false
    @State private var pendingRestore: AsterBackupPayload?
    @State private var alertText: String?

    var body: some View {
        NavigationStack {
            Form {
                Section("BACKUP") {
                    Button { document = AsterBackupDocument(); exporting = true } label: {
                        Label("Export backup file", systemImage: "square.and.arrow.up")
                    }
                    Text("Includes personas, rooms, messages, skills, and memories. Provider settings and API keys are not included.")
                        .font(.footnote).foregroundStyle(.secondary)
                }
                Section("RESTORE") {
                    Button { importing = true } label: { Label("Choose backup file", systemImage: "square.and.arrow.down") }
                    Text("Restore replaces current personas, rooms, messages, and skills. A confirmation appears before changes are applied.")
                        .font(.footnote).foregroundStyle(.secondary)
                }
            }
            .navigationTitle("Backup & Restore")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .cancellationAction) { Button("Close") { dismiss() } } }
            .fileExporter(isPresented: $exporting, document: document, contentType: .json, defaultFilename: "aster-group-backup") { result in
                if case .failure(let error) = result { alertText = error.localizedDescription }
            }
            .fileImporter(isPresented: $importing, allowedContentTypes: [.json]) { result in
                do {
                    let url = try result.get()
                    let granted = url.startAccessingSecurityScopedResource()
                    defer { if granted { url.stopAccessingSecurityScopedResource() } }
                    let resource = try url.resourceValues(forKeys: [.fileSizeKey])
                    guard let size = resource.fileSize, size <= 100 * 1024 * 1024 else { throw BackupError.invalidFile }
                    let data = try Data(contentsOf: url)
                    let backup = try JSONDecoder().decode(AsterBackupPayload.self, from: data)
                    try backup.validate()
                    pendingRestore = backup
                } catch { alertText = error.localizedDescription }
            }
            .confirmationDialog("Replace current local data?", isPresented: Binding(get: { pendingRestore != nil }, set: { if !$0 { pendingRestore = nil } }), titleVisibility: .visible) {
                Button("Replace with backup", role: .destructive) {
                    do {
                        try pendingRestore?.restore()
                        store.reloadFromDisk()
                        skills.reloadFromDisk()
                        memories.reloadFromDisk()
                        pendingRestore = nil
                        alertText = "Backup restored. Provider API keys were not changed."
                    } catch { alertText = error.localizedDescription; pendingRestore = nil }
                }
                Button("Cancel", role: .cancel) { pendingRestore = nil }
            } message: { Text("This overwrites the app’s current local rooms, personas, message history, and skills. This cannot be automatically undone.") }
            .alert("Backup & Restore", isPresented: Binding(get: { alertText != nil }, set: { if !$0 { alertText = nil } })) {
                Button("OK", role: .cancel) { alertText = nil }
            } message: { Text(alertText ?? "") }
        }
    }
}
