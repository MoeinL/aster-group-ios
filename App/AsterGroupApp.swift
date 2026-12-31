import SwiftUI
import Observation
#if canImport(AsterGroupCore)
import AsterGroupCore
#endif

@main
struct AsterGroupApp: App {
    @State private var store = PersonaLibrary()
    @State private var providers = ProviderLibrary()
    @State private var skills = SkillLibrary()
    @State private var memories = MemoryLibrary()
    @State private var modelGroups = ModelGroupLibrary()
    @State private var browser = BrowserLibrary()
    @State private var terminal = TerminalSession()
    @State private var oauth = OAuthAccountLibrary()
    @State private var mounts = MountLibrary()

    var body: some Scene {
        WindowGroup {
            GroupHomeView(store: store, providers: providers, skills: skills, memories: memories, modelGroups: modelGroups, browser: browser, terminal: terminal, oauth: oauth, mounts: mounts)
                .preferredColorScheme(nil)
        }
    }
}

@MainActor @Observable
final class PersonaLibrary {
    var personas: [Persona] = []
    var rooms: [GroupChat] = []
    private let defaults = UserDefaults.standard
    private let personasKey = "aster.personas.v1"
    private let roomsKey = "aster.rooms.v1"

    init() {
        personas = (try? decode([Persona].self, key: personasKey)) ?? Self.starters
        rooms = (try? decode([GroupChat].self, key: roomsKey)) ?? []
        if rooms.isEmpty, !personas.isEmpty {
            rooms = [GroupChat(title: "Team room", personaIDs: personas.map(\.id))]
            persist()
        }
    }

    func reloadFromDisk() {
        personas = (try? decode([Persona].self, key: personasKey)) ?? []
        rooms = (try? decode([GroupChat].self, key: roomsKey)) ?? []
    }

    func save(_ persona: Persona) {
        if personas.firstIndex(where: { $0.id == persona.id }) == nil && personas.count >= 10 { return }
        if let index = personas.firstIndex(where: { $0.id == persona.id }) { personas[index] = persona }
        else { personas.append(persona) }
        persist()
    }

    func remove(_ persona: Persona) {
        personas.removeAll { $0.id == persona.id }
        rooms.indices.forEach { rooms[$0].personaIDs.removeAll { $0 == persona.id } }
        persist()
    }

    func saveRoom(_ room: GroupChat) {
        guard room.personaIDs.count <= 10 else { return }
        if let index = rooms.firstIndex(where: { $0.id == room.id }) { rooms[index] = room }
        else { rooms.insert(room, at: 0) }
        persist()
    }

    func deleteRoom(_ room: GroupChat) {
        rooms.removeAll { $0.id == room.id }
        defaults.removeObject(forKey: "aster.room.messages.\(room.id.uuidString)")
        persist()
    }

    private func persist() {
        if let data = try? JSONEncoder().encode(personas) { defaults.set(data, forKey: personasKey) }
        if let data = try? JSONEncoder().encode(rooms) { defaults.set(data, forKey: roomsKey) }
    }

    private func decode<T: Decodable>(_ type: T.Type, key: String) throws -> T {
        guard let data = defaults.data(forKey: key) else { throw CocoaError(.fileReadNoSuchFile) }
        return try JSONDecoder().decode(type, from: data)
    }

    static let starters = [
        Persona(name: "Architect", avatar: "building.2.crop.circle", soul: "You are a pragmatic software architect. Clarify constraints, compare options, and explain trade-offs."),
        Persona(name: "Builder", avatar: "hammer.circle", soul: "You are a careful implementation engineer. Prefer concrete, testable steps and readable code."),
        Persona(name: "Scout", avatar: "magnifyingglass.circle", soul: "You are a concise researcher. Separate verified facts from assumptions and surface useful sources.")
    ]
}
