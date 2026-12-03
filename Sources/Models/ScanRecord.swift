import Foundation
import SwiftUI

enum ScanKind: String, Codable, CaseIterable {
    case roomPlan = "RoomPlan"
    case lidarMesh = "LiDAR Mesh"

    var displayName: String {
        switch self {
        case .roomPlan: return "RoomPlan 房間模型"
        case .lidarMesh: return "LiDAR 3D 網格"
        }
    }

    var systemImage: String {
        switch self {
        case .roomPlan: return "cube.transparent"
        case .lidarMesh: return "point.3.connected.trianglepath.dotted"
        }
    }

    var badgeColor: Color {
        switch self {
        case .roomPlan: return .blue
        case .lidarMesh: return .teal
        }
    }
}

struct ScanRecord: Identifiable, Codable, Hashable {
    let id: UUID
    var name: String
    let kind: ScanKind
    let createdAt: Date
    let folderName: String
    var primaryPreviewFile: String
    var files: [String]
    var summaryText: String

    var folderURL: URL {
        ScanStore.scansRootDirectory.appendingPathComponent(folderName, isDirectory: true)
    }

    var primaryPreviewURL: URL {
        folderURL.appendingPathComponent(primaryPreviewFile)
    }

    var fileURLs: [URL] {
        files.map { folderURL.appendingPathComponent($0) }
            .filter { FileManager.default.fileExists(atPath: $0.path) }
    }

    var totalSizeBytes: Int64 {
        let fm = FileManager.default
        return fileURLs.reduce(0) { sum, url in
            let size = (try? fm.attributesOfItem(atPath: url.path)[.size] as? NSNumber)?.int64Value ?? 0
            return sum + size
        }
    }

    var formattedFileSize: String {
        ByteCountFormatter.string(fromByteCount: totalSizeBytes, countStyle: .file)
    }
}

@MainActor
final class ScanStore: ObservableObject {
    @Published private(set) var records: [ScanRecord] = []

    nonisolated static var scansRootDirectory: URL {
        let docs = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask)[0]
        return docs.appendingPathComponent("Scans", isDirectory: true)
    }

    private static let metadataFileName = "metadata.json"

    init() {
        ensureRootDirectory()
        reload()
    }

    func ensureRootDirectory() {
        try? FileManager.default.createDirectory(
            at: Self.scansRootDirectory,
            withIntermediateDirectories: true
        )
    }

    func createScanFolder(prefix: String) throws -> (folderName: String, folderURL: URL) {
        ensureRootDirectory()
        let formatter = DateFormatter()
        formatter.dateFormat = "yyyyMMdd_HHmmss"
        let timestamp = formatter.string(from: Date())
        let shortID = UUID().uuidString.prefix(4)
        let folderName = "\(prefix)_\(timestamp)_\(shortID)"
        let url = Self.scansRootDirectory.appendingPathComponent(folderName, isDirectory: true)
        try FileManager.default.createDirectory(at: url, withIntermediateDirectories: true)
        return (folderName, url)
    }

    func saveRecord(_ record: ScanRecord) throws {
        let metadataURL = record.folderURL.appendingPathComponent(Self.metadataFileName)
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        encoder.dateEncodingStrategy = .iso8601
        let data = try encoder.encode(record)
        try data.write(to: metadataURL, options: .atomic)
        reload()
    }

    func reload() {
        ensureRootDirectory()
        let fm = FileManager.default
        guard let folders = try? fm.contentsOfDirectory(
            at: Self.scansRootDirectory,
            includingPropertiesForKeys: [.isDirectoryKey],
            options: [.skipsHiddenFiles]
        ) else {
            records = []
            return
        }

        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601

        var loaded: [ScanRecord] = []
        for folder in folders {
            let metadataURL = folder.appendingPathComponent(Self.metadataFileName)
            guard let data = try? Data(contentsOf: metadataURL),
                  let record = try? decoder.decode(ScanRecord.self, from: data) else {
                continue
            }
            loaded.append(record)
        }
        records = loaded.sorted { $0.createdAt > $1.createdAt }
    }

    func delete(_ record: ScanRecord) {
        try? FileManager.default.removeItem(at: record.folderURL)
        reload()
    }
}
