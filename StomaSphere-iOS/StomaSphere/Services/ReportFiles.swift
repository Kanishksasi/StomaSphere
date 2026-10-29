import Foundation

struct ReportFile: Identifiable { let id: UUID; let url: URL }
protocol ReportFileStorage {
    func make(_ data: Data) throws -> ReportFile
    func remove(_ file: ReportFile) throws
    func sweep(keeping files: [ReportFile]) throws
}
final class LocalReportFiles: ReportFileStorage {
    let root: URL
    private let manager = FileManager.default
    init(root: URL) throws {
        self.root = root.standardizedFileURL
        try manager.createDirectory(at: root, withIntermediateDirectories: true, attributes: [.protectionKey: FileProtectionType.complete])
        var directory = root; var values = URLResourceValues(); values.isExcludedFromBackup = true; try directory.setResourceValues(values)
    }
    func make(_ data: Data) throws -> ReportFile {
        guard data.count <= ReportContent.maxPDFBytes else { throw ReportError.invalidPDF }
        let id = UUID(), directory = root.appendingPathComponent(UUID().uuidString)
        let url = directory.appendingPathComponent("Report.pdf")
        do {
            try manager.createDirectory(at: directory, withIntermediateDirectories: false, attributes: [.protectionKey: FileProtectionType.complete])
            try data.write(to: url, options: [.atomic, .completeFileProtection]); return .init(id: id, url: url)
        } catch { try? manager.removeItem(at: directory); throw ReportError.storage }
    }
    func remove(_ file: ReportFile) throws { try removeDirectory(file.url.deletingLastPathComponent()) }
    private func removeDirectory(_ folder: URL) throws {
        guard folder.deletingLastPathComponent().standardizedFileURL.path == root.path, let uuid = UUID(uuidString: folder.lastPathComponent), uuid.uuidString == folder.lastPathComponent else { throw ReportError.storage }
        if manager.fileExists(atPath: folder.path) {
            guard try folder.resourceValues(forKeys: [.isSymbolicLinkKey]).isSymbolicLink != true else { throw ReportError.storage }
            try manager.removeItem(at: folder)
        }
    }
    func sweep(keeping files: [ReportFile]) throws {
        let kept = Set(files.map { $0.url.deletingLastPathComponent().standardizedFileURL.path })
        for folder in try manager.contentsOfDirectory(at: root, includingPropertiesForKeys: [.isDirectoryKey, .isSymbolicLinkKey]) {
            guard UUID(uuidString: folder.lastPathComponent)?.uuidString == folder.lastPathComponent, !kept.contains(folder.standardizedFileURL.path) else { continue }
            guard try folder.resourceValues(forKeys: [.isDirectoryKey]).isDirectory == true else { continue }
            try removeDirectory(folder)
        }
    }
}
