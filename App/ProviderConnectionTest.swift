import Foundation

extension ProviderLibrary {
    func testActiveConnection() async -> Result<String, Error> {
        let probe = Persona(name: "Connection test", soul: "Answer with exactly: connection-ok")
        do {
            var output = ""
            for try await chunk in stream(prompt: "Reply with exactly: connection-ok", persona: probe, history: [], skillContext: "", modelGroups: ModelGroupLibrary()) {
                output += chunk
                if output.count >= 160 { break }
            }
            return .success(output.isEmpty ? "Connected, but the provider returned no text." : output)
        } catch {
            return .failure(error)
        }
    }
}
