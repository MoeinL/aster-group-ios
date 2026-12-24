import Foundation

public struct Persona: Codable, Identifiable, Equatable, Sendable {
    public let id: UUID
    public var name: String
    public var avatar: String
    public var soul: String
    public var memory: String
    public var userProfile: String
    public var providerID: String?
    public var modelGroupID: String?

    public init(id: UUID = UUID(), name: String, avatar: String = "sparkles", soul: String = "", memory: String = "", userProfile: String = "", providerID: String? = nil, modelGroupID: String? = nil) {
        self.id = id; self.name = name; self.avatar = avatar
        self.soul = soul; self.memory = memory; self.userProfile = userProfile
        self.providerID = providerID; self.modelGroupID = modelGroupID
    }
}

public struct GroupChat: Codable, Identifiable, Equatable, Sendable {
    public let id: UUID
    public var title: String
    public var personaIDs: [UUID]
    public var createdAt: Date
    public var updatedAt: Date

    public init(id: UUID = UUID(), title: String = "New group", personaIDs: [UUID] = [], createdAt: Date = .now, updatedAt: Date = .now) {
        self.id = id; self.title = title; self.personaIDs = personaIDs
        self.createdAt = createdAt; self.updatedAt = updatedAt
    }
}

public enum MessageAuthor: Codable, Equatable, Sendable {
    case user
    case persona(UUID)
    case system
}

public struct ChatMessage: Codable, Identifiable, Equatable, Sendable {
    public let id: UUID
    public let author: MessageAuthor
    public var text: String
    public let createdAt: Date
    public var isStreaming: Bool

    public init(id: UUID = UUID(), author: MessageAuthor, text: String, createdAt: Date = .now, isStreaming: Bool = false) {
        self.id = id; self.author = author; self.text = text
        self.createdAt = createdAt; self.isStreaming = isStreaming
    }
}

public struct ProviderProfile: Codable, Identifiable, Equatable, Sendable {
    public let id: String
    public var name: String
    public var endpoint: URL
    public var protocolKind: ProtocolKind
    public var model: String
    public var isEnabled: Bool

    public enum ProtocolKind: String, Codable, Sendable { case openAICompatible, anthropic, gemini }

    public init(id: String = UUID().uuidString, name: String, endpoint: URL, protocolKind: ProtocolKind = .openAICompatible, model: String, isEnabled: Bool = true) {
        self.id = id; self.name = name; self.endpoint = endpoint
        self.protocolKind = protocolKind; self.model = model; self.isEnabled = isEnabled
    }
}
