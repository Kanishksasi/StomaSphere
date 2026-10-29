import Foundation

protocol PhotoFiles {
    func write(_ data: Data, name: String) throws
    func read(_ name: String) throws -> Data
    func remove(_ name: String) throws
    func managedNames() throws -> Set<String>
}
final class LocalPhotoFiles: PhotoFiles {
    let root: URL
    private let manager = FileManager.default
    init(root: URL) throws {
        self.root = root.standardizedFileURL
        try manager.createDirectory(at: root, withIntermediateDirectories: true, attributes: [.protectionKey: FileProtectionType.complete])
        var directory = root; var values = URLResourceValues(); values.isExcludedFromBackup = true; try directory.setResourceValues(values)
    }
    private func url(_ name: String) throws -> URL {
        guard PhotoRules.validFileName(name) else { throw PhotoError.invalidPath }
        let url = root.appendingPathComponent(name)
        if manager.fileExists(atPath: url.path), (try url.resourceValues(forKeys: [.isSymbolicLinkKey])).isSymbolicLink == true { throw PhotoError.invalidPath }
        return url
    }
    func write(_ data: Data, name: String) throws { try data.write(to: url(name), options: [.atomic, .completeFileProtection]) }
    func read(_ name: String) throws -> Data {
        let target = try url(name)
        let size = try target.resourceValues(forKeys: [.fileSizeKey]).fileSize ?? 0
        guard size <= PhotoContent.maxInputBytes else { throw PhotoError.imageTooLarge }
        return try Data(contentsOf: target)
    }
    func remove(_ name: String) throws { let target = try url(name); if manager.fileExists(atPath: target.path) { try manager.removeItem(at: target) } }
    func managedNames() throws -> Set<String> {
        let urls = try manager.contentsOfDirectory(at: root, includingPropertiesForKeys: [.isRegularFileKey, .isSymbolicLinkKey])
        return try Set(urls.filter { url in
            guard PhotoRules.validFileName(url.lastPathComponent) else { return false }
            let values = try url.resourceValues(forKeys: [.isRegularFileKey, .isSymbolicLinkKey])
            return values.isRegularFile == true && values.isSymbolicLink != true
        }.map(\.lastPathComponent))
    }
}
struct PhotoExport: Identifiable {
    let id: UUID
    let url: URL
    fileprivate init(id: UUID, url: URL) { self.id = id; self.url = url }
}
final class PhotoExports {
    let root: URL
    private let manager = FileManager.default
    init(root: URL) throws {
        self.root = root.standardizedFileURL
        try manager.createDirectory(at: root, withIntermediateDirectories: true, attributes: [.protectionKey: FileProtectionType.complete])
        var dir = root; var values = URLResourceValues(); values.isExcludedFromBackup = true; try dir.setResourceValues(values)
    }
    func make(data: Data) throws -> PhotoExport {
        let id = UUID(), folder = root.appendingPathComponent(UUID().uuidString)
        // The exported filename contains no profile, date, type, or notes.
        let target = folder.appendingPathComponent("Photo.jpg")
        do {
            try manager.createDirectory(at: folder, withIntermediateDirectories: false, attributes: [.protectionKey: FileProtectionType.complete])
            try data.write(to: target, options: [.atomic, .completeFileProtection])
            return PhotoExport(id: id, url: target)
        } catch { try? manager.removeItem(at: folder); throw error }
    }
    func remove(_ export: PhotoExport) throws { try removeFolder(export.url.deletingLastPathComponent()) }
    private func removeFolder(_ folder: URL) throws {
        guard folder.deletingLastPathComponent().standardizedFileURL.path == root.path, UUID(uuidString: folder.lastPathComponent) != nil else { throw PhotoError.invalidPath }
        if manager.fileExists(atPath: folder.path) {
            guard try folder.resourceValues(forKeys: [.isSymbolicLinkKey]).isSymbolicLink != true else { throw PhotoError.invalidPath }
            try manager.removeItem(at: folder)
        }
    }
    func sweep(keeping urls: Set<URL>) throws {
        let keep = Set(urls.map { $0.deletingLastPathComponent().standardizedFileURL.path })
        for folder in try manager.contentsOfDirectory(at: root, includingPropertiesForKeys: [.isDirectoryKey, .isSymbolicLinkKey]) where UUID(uuidString: folder.lastPathComponent) != nil && !keep.contains(folder.standardizedFileURL.path) { try removeFolder(folder) }
    }
}
