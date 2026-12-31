import Foundation
import Observation

struct MountedFolder: Codable, Identifiable, Equatable {
    var id: String
    var name: String
    var bookmark: Data
}

struct MountedEntry: Identifiable, Equatable {
    var id: String { relativePath }
    var name: String
    var relativePath: String
    var isDirectory: Bool
    var fileSize: Int64?
}

enum MountError: LocalizedError {
    case permissionExpired, invalidBookmark, tooLarge, notText
    var errorDescription: String? {
        switch self {
        case .permissionExpired: return "Folder access expired. Remove the mount and choose the folder again."
        case .invalidBookmark: return "The saved folder reference is invalid."
        case .tooLarge: return "This file is too large to preview."
        case .notText: return "This file does not appear to be UTF-8 text."
        }
    }
}

@MainActor @Observable
final class MountLibrary {
    private let storageKey = "aster.mounts.folders.v1"
    private(set) var folders: [MountedFolder]
    init() { folders = (try? JSONDecoder().decode([MountedFolder].self, from: UserDefaults.standard.data(forKey: storageKey) ?? Data())) ?? [] }

    func add(url: URL) throws {
        let access = url.startAccessingSecurityScopedResource()
        defer { if access { url.stopAccessingSecurityScopedResource() } }
        let bookmark = try url.bookmarkData()
        let item = MountedFolder(id: UUID().uuidString, name: url.lastPathComponent, bookmark: bookmark)
        folders.append(item); persist()
    }

    func remove(_ folder: MountedFolder) { folders.removeAll { $0.id == folder.id }; persist() }

    func list(_ folder: MountedFolder, relativePath: String) throws -> [MountedEntry] {
        let root = try resolve(folder)
        defer { root.stopAccessingSecurityScopedResource() }
        let target = relativePath.isEmpty ? root.url : root.url.appendingPathComponent(relativePath, isDirectory: true)
        let values = try FileManager.default.contentsOfDirectory(at: target, includingPropertiesForKeys: [.isDirectoryKey, .fileSizeKey], options: [.skipsHiddenFiles])
        return try values.map { url in
            let info = try url.resourceValues(forKeys: [.isDirectoryKey, .fileSizeKey])
            let relative = relativePath.isEmpty ? url.lastPathComponent : relativePath + "/" + url.lastPathComponent
            return MountedEntry(name: url.lastPathComponent, relativePath: relative, isDirectory: info.isDirectory ?? false, fileSize: info.fileSize.map(Int64.init))
        }.sorted { lhs, rhs in lhs.isDirectory != rhs.isDirectory ? lhs.isDirectory : lhs.name.localizedCaseInsensitiveCompare(rhs.name) == .orderedAscending }
    }

    func writeText(_ text: String, relativePath: String, in folder: MountedFolder) throws {
        let root = try resolve(folder)
        defer { root.stopAccessingSecurityScopedResource() }
        let base = root.url.standardizedFileURL
        let url = base.appendingPathComponent(relativePath).standardizedFileURL
        guard url.path.hasPrefix(base.path + "/"), !relativePath.split(separator: "/").contains("..") else { throw MountError.invalidBookmark }
        try text.write(to: url, atomically: true, encoding: .utf8)
    }

    func createDirectory(_ name: String, relativePath: String, in folder: MountedFolder) throws {
        let root = try resolve(folder)
        defer { root.stopAccessingSecurityScopedResource() }
        let base = root.url.standardizedFileURL
        let path = relativePath.isEmpty ? name : relativePath + "/" + name
        let url = base.appendingPathComponent(path).standardizedFileURL
        guard url.path.hasPrefix(base.path + "/"), !path.split(separator: "/").contains("..") else { throw MountError.invalidBookmark }
        try FileManager.default.createDirectory(at: url, withIntermediateDirectories: false)
    }

    func readText(_ entry: MountedEntry, in folder: MountedFolder) throws -> String {
        let root = try resolve(folder)
        defer { root.stopAccessingSecurityScopedResource() }
        let base = root.url.standardizedFileURL
        let url = base.appendingPathComponent(entry.relativePath).standardizedFileURL
        guard url.path.hasPrefix(base.path + "/") else { throw MountError.invalidBookmark }
        let size = try url.resourceValues(forKeys: [.fileSizeKey]).fileSize ?? 0
        guard size <= 2_000_000 else { throw MountError.tooLarge }
        guard let text = try? String(contentsOf: url, encoding: .utf8) else { throw MountError.notText }
        return text
    }

    private func resolve(_ folder: MountedFolder) throws -> (url: URL, stopAccessingSecurityScopedResource: () -> Void) {
        var stale = false
        let url = try URL(resolvingBookmarkData: folder.bookmark, options: [], relativeTo: nil, bookmarkDataIsStale: &stale)
        guard !stale else { throw MountError.permissionExpired }
        guard url.startAccessingSecurityScopedResource() else { throw MountError.permissionExpired }
        return (url, { url.stopAccessingSecurityScopedResource() })
    }

    private func persist() { if let data = try? JSONEncoder().encode(folders) { UserDefaults.standard.set(data, forKey: storageKey) } }
}
