import Foundation

public protocol PersonaStore: Sendable {
    func all() async throws -> [Persona]
    func save(_ persona: Persona) async throws
    func delete(id: UUID) async throws
}

public actor InMemoryPersonaStore: PersonaStore {
    private var values: [UUID: Persona] = [:]
    public init(seed: [Persona] = []) {
        self.values = Dictionary(uniqueKeysWithValues: seed.map { ($0.id, $0) })
    }
    public func all() async throws -> [Persona] { values.values.sorted { $0.name.localizedCaseInsensitiveCompare($1.name) == .orderedAscending } }
    public func save(_ persona: Persona) async throws { values[persona.id] = persona }
    public func delete(id: UUID) async throws { values.removeValue(forKey: id) }
}

public struct GroupMentionParser: Sendable {
    public init() {}

    public func mentionedPersonaNames(in text: String) -> [String] {
        var result: [String] = []
        var current = ""
        var reading = false
        for scalar in text.unicodeScalars {
            if scalar == "@" {
                if !current.isEmpty { result.append(current); current = "" }
                reading = true
            } else if reading, scalar.properties.isWhitespace || scalar == "," || scalar == "，" || scalar == "." || scalar == "。" {
                if !current.isEmpty { result.append(current); current = "" }
                reading = false
            } else if reading {
                current.unicodeScalars.append(scalar)
            }
        }
        if !current.isEmpty { result.append(current) }
        return result
    }
}

public enum GroupDispatchPolicy: Sendable, Equatable {
    case all
    case namedOnly(Set<String>)

    public func selects(_ persona: Persona, mentions: [String]) -> Bool {
        switch self {
        case .all: return true
        case .namedOnly(let names): return names.contains(persona.name)
        }
    }
}
