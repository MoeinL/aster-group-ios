import Foundation
import Observation

@MainActor @Observable
final class MemoryLibrary {
    private let globalKey = "aster.memory.global.v1"
    private let dailyKey = "aster.memory.daily.v1"
    private var daily: [String: String]
    var globalText: String

    init() {
        globalText = UserDefaults.standard.string(forKey: globalKey) ?? ""
        daily = (try? JSONDecoder().decode([String: String].self, from: UserDefaults.standard.data(forKey: dailyKey) ?? Data())) ?? [:]
    }

    func reloadFromDisk() {
        globalText = UserDefaults.standard.string(forKey: globalKey) ?? ""
        daily = (try? JSONDecoder().decode([String: String].self, from: UserDefaults.standard.data(forKey: dailyKey) ?? Data())) ?? [:]
    }

    func text(for date: Date) -> String { daily[Self.dateKey(date)] ?? "" }

    func saveGlobal(_ text: String) {
        globalText = String(text.prefix(100_000))
        UserDefaults.standard.set(globalText, forKey: globalKey)
    }

    func saveDaily(_ text: String, for date: Date) {
        let key = Self.dateKey(date)
        let value = String(text.prefix(50_000))
        if value.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty { daily.removeValue(forKey: key) }
        else { daily[key] = value }
        persistDaily()
    }

    func removeDaily(_ key: String) {
        daily.removeValue(forKey: key)
        persistDaily()
    }

    var datesDescending: [String] { daily.keys.sorted(by: >) }

    func text(forKey key: String) -> String { daily[key] ?? "" }

    var promptContext: String {
        let global = globalText.trimmingCharacters(in: .whitespacesAndNewlines)
        let today = text(for: .now).trimmingCharacters(in: .whitespacesAndNewlines)
        var sections: [String] = []
        if !global.isEmpty { sections.append("Global memory:\n\(global)") }
        if !today.isEmpty { sections.append("Memory for today (\(Self.dateKey(.now))):\n\(today)") }
        guard !sections.isEmpty else { return "" }
        return "\n\nUser memory (reference context; prefer recent explicit user instructions):\n" + String(sections.joined(separator: "\n\n").prefix(24_000))
    }

    private func persistDaily() {
        if let data = try? JSONEncoder().encode(daily) { UserDefaults.standard.set(data, forKey: dailyKey) }
    }

    private static func dateKey(_ date: Date) -> String {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = .current
        let parts = calendar.dateComponents([.year, .month, .day], from: date)
        return String(format: "%04d-%02d-%02d", parts.year ?? 0, parts.month ?? 0, parts.day ?? 0)
    }
}
