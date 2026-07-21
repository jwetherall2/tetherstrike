import Foundation
import TetherstrikeCore

enum SaveLoadResult: Sendable {
    case fresh(SaveData)
    case loaded(SaveData)
    case recoveredFromBackup(SaveData)
}

struct SaveStore: Sendable {
    let directory: URL
    var primaryURL: URL { directory.appendingPathComponent("save.json") }
    var backupURL: URL { directory.appendingPathComponent("save.backup.json") }
    private var temporaryURL: URL { directory.appendingPathComponent("save.pending.json") }

    init(directory: URL? = nil) {
        if let directory { self.directory = directory }
        else {
            let base = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first!
            self.directory = base.appendingPathComponent("Tetherstrike", isDirectory: true)
        }
    }

    func load() throws -> SaveLoadResult {
        let manager = FileManager.default
        guard manager.fileExists(atPath: primaryURL.path) else { return .fresh(SaveData()) }
        do {
            return .loaded(try SaveMigrator.decodeAndMigrate(Data(contentsOf: primaryURL)))
        } catch {
            guard manager.fileExists(atPath: backupURL.path) else { throw error }
            let backup = try SaveMigrator.decodeAndMigrate(Data(contentsOf: backupURL))
            return .recoveredFromBackup(backup)
        }
    }

    func save(_ save: SaveData) throws {
        let manager = FileManager.default
        try manager.createDirectory(at: directory, withIntermediateDirectories: true)
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys, .withoutEscapingSlashes]
        encoder.dateEncodingStrategy = .iso8601
        let data = try encoder.encode(save)

        try? manager.removeItem(at: temporaryURL)
        guard manager.createFile(atPath: temporaryURL.path, contents: nil) else { throw CocoaError(.fileWriteUnknown) }
        let handle = try FileHandle(forWritingTo: temporaryURL)
        try handle.write(contentsOf: data)
        try handle.synchronize()
        try handle.close()

        _ = try SaveMigrator.decodeAndMigrate(Data(contentsOf: temporaryURL))
        if manager.fileExists(atPath: primaryURL.path) {
            try? manager.removeItem(at: backupURL)
            try manager.copyItem(at: primaryURL, to: backupURL)
            _ = try manager.replaceItemAt(primaryURL, withItemAt: temporaryURL)
        } else {
            try manager.moveItem(at: temporaryURL, to: primaryURL)
            try manager.copyItem(at: primaryURL, to: backupURL)
        }
    }
}
