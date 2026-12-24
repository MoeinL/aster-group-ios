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

    var body: some Scene {
        WindowGroup {
            GroupHomeView(store: store, providers: providers, skills: skills, memories: memories)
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
        if let index = personas.firstIndex(where: { $0.id == persona.id }) { personas[index] = persona }
        else { personas.append(persona) }
        persist()
    }

    func remove(_ persona: Persona) {
        personas.removeAll { $0.id == persona.id }
        rooms.indices.forEach { rooms[$0].personaIDs.removeAll { $0 == persona.id } }
        persist()
    }

    func addRoom() {
        rooms.insert(GroupChat(title: "New group", personaIDs: personas.map(\.id)), at: 0)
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
