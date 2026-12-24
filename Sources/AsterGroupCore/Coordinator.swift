import Foundation

public struct ChatRequest: Sendable {
    public var messages: [ChatMessage]
    public var persona: Persona
    public var provider: ProviderProfile
    public init(messages: [ChatMessage], persona: Persona, provider: ProviderProfile) {
        self.messages = messages; self.persona = persona; self.provider = provider
    }
}

public protocol ChatTransport: Sendable {
    func stream(_ request: ChatRequest) -> AsyncThrowingStream<String, Error>
}

public struct GroupChatCoordinator: Sendable {
    public let parser: GroupMentionParser
    public init(parser: GroupMentionParser = .init()) { self.parser = parser }

    public func selectedPersonas(_ personas: [Persona], for text: String) -> [Persona] {
        let mentions = parser.mentionedPersonaNames(in: text)
        let policy: GroupDispatchPolicy = mentions.isEmpty ? .all : .namedOnly(Set(mentions))
        return personas.filter { policy.selects($0, mentions: mentions) }
    }

    public func streamReplies(requests: [ChatRequest], transport: ChatTransport) -> AsyncThrowingStream<(UUID, String), Error> {
        AsyncThrowingStream { continuation in
            let task = Task {
                await withTaskGroup(of: Void.self) { group in
                    for request in requests {
                        group.addTask {
                            do {
                                for try await chunk in transport.stream(request) {
                                    continuation.yield((request.persona.id, chunk))
                                }
                            } catch { continuation.finish(throwing: error) }
                        }
                    }
                }
                continuation.finish()
            }
            continuation.onTermination = { _ in task.cancel() }
        }
    }
}
