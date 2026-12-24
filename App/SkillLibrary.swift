import Foundation
import Observation

struct InstalledSkill: Codable, Identifiable, Equatable {
    var id: String
    var name: String
    var markdown: String
    var enabled: Bool
    var importedAt: Date
}

enum SkillImportError: LocalizedError {
    case tooLarge(String), invalidUTF8(String), empty(String), duplicate(String)
    var errorDescription: String? {
        switch self {
        case .tooLarge(let name): return "\(name) is larger than 128 KB."
        case .invalidUTF8(let name): return "\(name) is not valid UTF-8 Markdown."
        case .empty(let name): return "\(name) is empty."
        case .duplicate(let name): return "A skill named \(name) is already installed."
        }
    }
}

@MainActor @Observable
final class SkillLibrary {
    private let storageKey = "aster.skills.v1"
    private(set) var skills: [InstalledSkill]

    init() {
        skills = (try? JSONDecoder().decode([InstalledSkill].self, from: UserDefaults.standard.data(forKey: storageKey) ?? Data())) ?? []
    }

    var promptContext: String {
        let active = skills.filter(\.enabled).prefix(10)
        guard !active.isEmpty else { return "" }
        let combined = "\n\nInstalled skills (follow only when relevant):\n" + active.map { "### \($0.name)\n\($0.markdown)" }.joined(separator: "\n\n")
        return String(combined.prefix(24_000))
    }

    func importMarkdown(name fileName: String, data: Data) throws {
        guard data.count <= 128 * 1024 else { throw SkillImportError.tooLarge(fileName) }
        guard let text = String(data: data, encoding: .utf8) else { throw SkillImportError.invalidUTF8(fileName) }
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { throw SkillImportError.empty(fileName) }
        let candidate = Self.frontmatterName(trimmed) ?? URL(fileURLWithPath: fileName).deletingPathExtension().lastPathComponent
        let safeName = candidate.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !safeName.isEmpty else { throw SkillImportError.empty(fileName) }
        guard !skills.contains(where: { $0.name.localizedCaseInsensitiveCompare(safeName) == .orderedSame }) else { throw SkillImportError.duplicate(safeName) }
        skills.append(InstalledSkill(id: UUID().uuidString, name: safeName, markdown: trimmed, enabled: true, importedAt: .now))
        persist()
    }

    func reloadFromDisk() {
        skills = (try? JSONDecoder().decode([InstalledSkill].self, from: UserDefaults.standard.data(forKey: storageKey) ?? Data())) ?? []
    }

    func setEnabled(_ enabled: Bool, for id: String) {
        guard let index = skills.firstIndex(where: { $0.id == id }) else { return }
        skills[index].enabled = enabled
        persist()
    }

    func remove(_ id: String) {
        skills.removeAll { $0.id == id }
        persist()
    }

    private func persist() {
        if let data = try? JSONEncoder().encode(skills) { UserDefaults.standard.set(data, forKey: storageKey) }
    }

    private static func frontmatterName(_ markdown: String) -> String? {
        let lines = markdown.components(separatedBy: .newlines)
        guard lines.first?.trimmingCharacters(in: .whitespaces) == "---" else { return nil }
        for line in lines.dropFirst().prefix(30) {
            if line.trimmingCharacters(in: .whitespaces) == "---" { break }
            let parts = line.split(separator: ":", maxSplits: 1).map(String.init)
            if parts.count == 2, parts[0].trimmingCharacters(in: .whitespaces) == "name" {
                return parts[1].trimmingCharacters(in: .whitespacesAndNewlines).trimmingCharacters(in: CharacterSet(charactersIn: "\"'"))
            }
        }
        return nil
    }
}
