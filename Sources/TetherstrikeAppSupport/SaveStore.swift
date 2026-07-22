import Foundation
import TetherstrikeCore

public enum SaveLoadResult: Sendable {
    case fresh(SaveData)
    case loaded(SaveData)
    case recoveredFromBackup(SaveData)
    case recoveredFromInterruptedWrite(SaveData)
}

public enum CampaignSavePolicy {
    public static func slotWhenLeavingCampaign(
        checkpoint: Checkpoint,
        status: SimulationStatus,
        existing: CampaignSlot?
    ) -> CampaignSlot {
        CampaignSlot(
            checkpoint: checkpoint,
            completed: status == .completed || existing?.completed == true
        )
    }
}

public struct SaveStore: Sendable {
    public let directory: URL
    public var primaryURL: URL { directory.appendingPathComponent("save.json") }
    public var backupURL: URL { directory.appendingPathComponent("save.backup.json") }
    public var corruptURL: URL { directory.appendingPathComponent("save.corrupt.json") }
    private var temporaryURL: URL { directory.appendingPathComponent("save.pending.json") }
    private var backupTemporaryURL: URL { directory.appendingPathComponent("save.backup.pending.json") }
    private var recoveryURL: URL { directory.appendingPathComponent("save.recovery.json") }

    public init(directory: URL? = nil) {
        if let directory { self.directory = directory }
        else {
            let base = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first!
            self.directory = base.appendingPathComponent("Tetherstrike", isDirectory: true)
        }
    }

    public func load() throws -> SaveLoadResult {
        let manager = FileManager.default
        guard manager.fileExists(atPath: primaryURL.path) else {
            if let pending = validPendingSave() {
                promotePending(manager: manager, preservePrimary: false)
                return .recoveredFromInterruptedWrite(pending)
            }
            guard manager.fileExists(atPath: backupURL.path) else { return .fresh(SaveData()) }
            let backup = try decode(Data(contentsOf: backupURL))
            try? manager.copyItem(at: backupURL, to: primaryURL)
            return .recoveredFromBackup(backup)
        }
        do {
            return .loaded(try decode(Data(contentsOf: primaryURL)))
        } catch let primaryError {
            if let backup = validBackupSave() {
                do {
                    try? manager.removeItem(at: corruptURL)
                    try manager.copyItem(at: primaryURL, to: corruptURL)
                    try? manager.removeItem(at: recoveryURL)
                    try manager.copyItem(at: backupURL, to: recoveryURL)
                    _ = try decode(Data(contentsOf: recoveryURL))
                    _ = try manager.replaceItemAt(primaryURL, withItemAt: recoveryURL)
                } catch {
                    // Read-only media can still continue from the validated backup.
                    try? manager.removeItem(at: recoveryURL)
                }
                return .recoveredFromBackup(backup)
            }
            if let pending = validPendingSave() {
                promotePending(manager: manager, preservePrimary: true)
                return .recoveredFromInterruptedWrite(pending)
            }
            throw primaryError
        }
    }

    public func save(_ save: SaveData) throws {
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

        _ = try decode(Data(contentsOf: temporaryURL))
        if manager.fileExists(atPath: primaryURL.path) {
            let existingData = try Data(contentsOf: primaryURL)
            if (try? decode(existingData)) != nil {
                try refreshBackup(from: primaryURL, manager: manager)
                _ = try manager.replaceItemAt(primaryURL, withItemAt: temporaryURL)
            } else {
                // Preserve an unreadable primary before atomically replacing it, and never
                // rotate malformed bytes into the recovery backup.
                try? manager.removeItem(at: corruptURL)
                try manager.copyItem(at: primaryURL, to: corruptURL)
                _ = try manager.replaceItemAt(primaryURL, withItemAt: temporaryURL)
                try refreshBackup(from: primaryURL, manager: manager)
            }
        } else {
            try manager.moveItem(at: temporaryURL, to: primaryURL)
            try refreshBackup(from: primaryURL, manager: manager)
        }
    }

    private func decode(_ data: Data) throws -> SaveData {
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        return try SaveMigrator.decodeAndMigrate(data, decoder: decoder)
    }

    private func validPendingSave() -> SaveData? {
        guard FileManager.default.fileExists(atPath: temporaryURL.path) else { return nil }
        return try? decode(Data(contentsOf: temporaryURL))
    }

    private func validBackupSave() -> SaveData? {
        guard FileManager.default.fileExists(atPath: backupURL.path) else { return nil }
        return try? decode(Data(contentsOf: backupURL))
    }

    private func refreshBackup(from sourceURL: URL, manager: FileManager) throws {
        try? manager.removeItem(at: backupTemporaryURL)
        try manager.copyItem(at: sourceURL, to: backupTemporaryURL)
        do {
            _ = try decode(Data(contentsOf: backupTemporaryURL))
            let handle = try FileHandle(forWritingTo: backupTemporaryURL)
            do {
                try handle.synchronize()
                try handle.close()
            } catch {
                try? handle.close()
                throw error
            }
            if manager.fileExists(atPath: backupURL.path) {
                _ = try manager.replaceItemAt(backupURL, withItemAt: backupTemporaryURL)
            } else {
                try manager.moveItem(at: backupTemporaryURL, to: backupURL)
            }
        } catch {
            try? manager.removeItem(at: backupTemporaryURL)
            throw error
        }
    }

    private func promotePending(manager: FileManager, preservePrimary: Bool) {
        do {
            if preservePrimary {
                try? manager.removeItem(at: corruptURL)
                try manager.copyItem(at: primaryURL, to: corruptURL)
                _ = try manager.replaceItemAt(primaryURL, withItemAt: temporaryURL)
            } else {
                try manager.moveItem(at: temporaryURL, to: primaryURL)
            }
            try refreshBackup(from: primaryURL, manager: manager)
        } catch {
            // A read-only location can still continue from the validated pending data.
        }
    }
}
