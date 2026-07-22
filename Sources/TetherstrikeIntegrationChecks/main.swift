import Foundation
@_spi(Testing) import TetherstrikeCore
import TetherstrikeAppSupport

struct IntegrationFailure: Error, CustomStringConvertible {
    let description: String
}

@inline(__always)
func require(_ condition: @autoclosure () -> Bool, _ message: String) throws {
    if !condition() { throw IntegrationFailure(description: message) }
}

func loadedSave(from result: SaveLoadResult) -> SaveData {
    switch result {
    case .fresh(let save), .loaded(let save), .recoveredFromBackup(let save), .recoveredFromInterruptedWrite(let save): save
    }
}

func clearCurrentWave(_ game: inout GameSimulation, tickLimit: Int = 20_000) throws {
    let initialWave = game.currentWave
    for _ in 0..<tickLimit {
        game.advance(input: .init(isFiring: true))
        for enemy in game.enemies {
            game._testInsertProjectile(owner: .player, kind: .primary, at: enemy.position, damage: 8)
        }
        _ = game.drainEvents()
        if game.status == .completed || game.currentWave > initialWave { return }
    }
    throw IntegrationFailure(description: "wave \(initialWave) did not clear in integration harness")
}

func runIntegrationChecks() throws {
    let manager = FileManager.default
    let directory = manager.temporaryDirectory.appendingPathComponent("TetherstrikeIntegration-\(UUID().uuidString)", isDirectory: true)
    defer {
        try? manager.setAttributes([.posixPermissions: 0o700], ofItemAtPath: directory.path)
        try? manager.removeItem(at: directory)
    }
    let store = SaveStore(directory: directory)
    if case .fresh(let fresh) = try store.load() {
        try require(fresh == SaveData(), "fresh save defaults are invalid")
    } else { throw IntegrationFailure(description: "missing save did not produce a fresh result") }

    let originalDate = Date(timeIntervalSince1970: 1_753_200_000)
    var first = SaveData()
    first.campaigns[.pilot] = CampaignSlot(checkpoint: .init(nextWave: 1, campaignSeed: 0xA11CE))
    first.record(.init(score: 1_000, wave: 5, completed: false, date: originalDate), difficulty: .pilot)
    try store.save(first)
    let roundTrip = loadedSave(from: try store.load())
    try require(roundTrip == first, "ISO-8601 save round trip changed data")
    try require(!manager.fileExists(atPath: directory.appendingPathComponent("save.backup.pending.json").path), "completed first save retained a staged backup")

    let rotationFailureDirectory = directory.appendingPathComponent("backup-rotation-failure", isDirectory: true)
    let rotationFailureStore = SaveStore(directory: rotationFailureDirectory)
    try rotationFailureStore.save(first)
    let obstructedBackupStage = rotationFailureDirectory.appendingPathComponent("save.backup.pending.json")
    try Data("immutable-obstruction".utf8).write(to: obstructedBackupStage)
    try manager.setAttributes([.immutable: true], ofItemAtPath: obstructedBackupStage.path)
    defer { try? manager.setAttributes([.immutable: false], ofItemAtPath: obstructedBackupStage.path) }
    var rotationAttempt = first
    rotationAttempt.campaigns[.pilot] = CampaignSlot(checkpoint: .init(nextWave: 6, campaignSeed: 0xA11CE, bankedScore: 4_000))
    do {
        try rotationFailureStore.save(rotationAttempt)
        throw IntegrationFailure(description: "obstructed backup rotation unexpectedly committed")
    } catch let error as IntegrationFailure {
        throw error
    } catch { }
    try manager.setAttributes([.immutable: false], ofItemAtPath: obstructedBackupStage.path)
    let primaryAfterRotationFailure = loadedSave(from: try rotationFailureStore.load())
    try require(primaryAfterRotationFailure == first, "backup rotation failure changed the valid primary")
    let preservedBackupData = try Data(contentsOf: rotationFailureStore.backupURL)
    let preservedBackupDirectory = directory.appendingPathComponent("preserved-backup-after-rotation-failure", isDirectory: true)
    try manager.createDirectory(at: preservedBackupDirectory, withIntermediateDirectories: true)
    let preservedBackupStore = SaveStore(directory: preservedBackupDirectory)
    try preservedBackupData.write(to: preservedBackupStore.primaryURL)
    let preservedBackup = loadedSave(from: try preservedBackupStore.load())
    try require(preservedBackup == first, "backup rotation failure discarded the last valid backup")

    let backupOnlyDirectory = directory.appendingPathComponent("backup-only", isDirectory: true)
    try manager.createDirectory(at: backupOnlyDirectory, withIntermediateDirectories: true)
    let backupOnlyStore = SaveStore(directory: backupOnlyDirectory)
    try manager.copyItem(at: store.backupURL, to: backupOnlyStore.backupURL)
    guard case .recoveredFromBackup(let backupOnlyRecovery) = try backupOnlyStore.load() else {
        throw IntegrationFailure(description: "backup without a primary was treated as a fresh save")
    }
    try require(backupOnlyRecovery == first, "backup-only recovery returned unexpected data")
    let reconstructedPrimary = loadedSave(from: try backupOnlyStore.load())
    try require(reconstructedPrimary == first, "backup-only recovery did not reconstruct the primary")

    let pendingOnlyDirectory = directory.appendingPathComponent("pending-only", isDirectory: true)
    try manager.createDirectory(at: pendingOnlyDirectory, withIntermediateDirectories: true)
    let pendingOnlyStore = SaveStore(directory: pendingOnlyDirectory)
    try manager.copyItem(at: store.primaryURL, to: pendingOnlyDirectory.appendingPathComponent("save.pending.json"))
    guard case .recoveredFromInterruptedWrite(let pendingOnlyRecovery) = try pendingOnlyStore.load() else {
        throw IntegrationFailure(description: "validated pending save was not recovered after an interrupted first write")
    }
    try require(pendingOnlyRecovery == first, "pending-only recovery returned unexpected data")
    let reconstructedPendingPrimary = loadedSave(from: try pendingOnlyStore.load())
    try require(reconstructedPendingPrimary == first, "pending-only recovery did not reconstruct the primary")

    let corruptWithPendingDirectory = directory.appendingPathComponent("corrupt-with-pending", isDirectory: true)
    try manager.createDirectory(at: corruptWithPendingDirectory, withIntermediateDirectories: true)
    let corruptWithPendingStore = SaveStore(directory: corruptWithPendingDirectory)
    try Data("broken-primary".utf8).write(to: corruptWithPendingStore.primaryURL)
    try manager.copyItem(at: store.primaryURL, to: corruptWithPendingDirectory.appendingPathComponent("save.pending.json"))
    guard case .recoveredFromInterruptedWrite(let pendingRecovery) = try corruptWithPendingStore.load() else {
        throw IntegrationFailure(description: "validated pending save did not recover a corrupt primary without backup")
    }
    try require(pendingRecovery == first, "corrupt-primary pending recovery returned unexpected data")
    let preservedInterruptedPrimary = try Data(contentsOf: corruptWithPendingStore.corruptURL)
    try require(preservedInterruptedPrimary == Data("broken-primary".utf8), "pending recovery did not preserve the corrupt primary")

    let fullyInterruptedDirectory = directory.appendingPathComponent("corrupt-primary-backup-with-pending", isDirectory: true)
    try manager.createDirectory(at: fullyInterruptedDirectory, withIntermediateDirectories: true)
    let fullyInterruptedStore = SaveStore(directory: fullyInterruptedDirectory)
    let damagedPrimary = Data("damaged-primary".utf8)
    try damagedPrimary.write(to: fullyInterruptedStore.primaryURL)
    try Data("damaged-backup".utf8).write(to: fullyInterruptedStore.backupURL)
    try manager.copyItem(at: store.primaryURL, to: fullyInterruptedDirectory.appendingPathComponent("save.pending.json"))
    guard case .recoveredFromInterruptedWrite(let fullyInterruptedRecovery) = try fullyInterruptedStore.load() else {
        throw IntegrationFailure(description: "validated pending save did not supersede an invalid primary and backup")
    }
    try require(fullyInterruptedRecovery == first, "invalid-primary-and-backup recovery returned unexpected data")
    let preservedFullyInterruptedPrimary = try Data(contentsOf: fullyInterruptedStore.corruptURL)
    try require(preservedFullyInterruptedPrimary == damagedPrimary, "fully interrupted recovery did not preserve the corrupt primary")
    let rebuiltPrimary = loadedSave(from: try fullyInterruptedStore.load())
    try require(rebuiltPrimary == first, "fully interrupted recovery did not rebuild the primary")
    let rebuiltBackupDirectory = directory.appendingPathComponent("rebuilt-backup", isDirectory: true)
    try manager.createDirectory(at: rebuiltBackupDirectory, withIntermediateDirectories: true)
    let rebuiltBackupStore = SaveStore(directory: rebuiltBackupDirectory)
    try manager.copyItem(at: fullyInterruptedStore.backupURL, to: rebuiltBackupStore.primaryURL)
    let rebuiltBackup = loadedSave(from: try rebuiltBackupStore.load())
    try require(rebuiltBackup == first, "fully interrupted recovery did not rebuild a valid backup")

    var second = first
    second.campaigns[.pilot] = CampaignSlot(checkpoint: .init(nextWave: 6, campaignSeed: 0xA11CE, bankedScore: 9_000, inventory: .init(missiles: 4, bombs: 3), weaponTier: .twin))
    try store.save(second)
    try Data("not-json".utf8).write(to: store.primaryURL)
    guard case .recoveredFromBackup(let recovered) = try store.load() else {
        throw IntegrationFailure(description: "corrupt primary did not use its backup")
    }
    try require(recovered == first, "backup recovery did not return the previous valid save")
    try require(manager.fileExists(atPath: directory.appendingPathComponent("save.corrupt.json").path), "corrupt primary was not preserved")
    let restoredPrimary = loadedSave(from: try store.load())
    try require(restoredPrimary == first, "recovered primary was not restored")

    try store.save(second)
    try Data("still-not-json".utf8).write(to: store.primaryURL)
    try manager.setAttributes([.posixPermissions: 0o500], ofItemAtPath: directory.path)
    guard case .recoveredFromBackup(let readOnlyRecovery) = try store.load() else {
        throw IntegrationFailure(description: "read-only corrupt save did not fall back to backup")
    }
    try require(readOnlyRecovery == first, "read-only backup returned unexpected data")
    try manager.setAttributes([.posixPermissions: 0o700], ofItemAtPath: directory.path)

    let malformedDirectory = directory.appendingPathComponent("malformed", isDirectory: true)
    try manager.createDirectory(at: malformedDirectory, withIntermediateDirectories: true)
    let malformedStore = SaveStore(directory: malformedDirectory)
    try Data("{".utf8).write(to: malformedStore.primaryURL)
    do {
        _ = try malformedStore.load()
        throw IntegrationFailure(description: "malformed save without backup was accepted")
    } catch is DecodingError { }
    let malformedData = try Data(contentsOf: malformedStore.primaryURL)
    try require(malformedData == Data("{".utf8), "malformed primary was overwritten")

    let semanticDirectory = directory.appendingPathComponent("semantic-corruption", isDirectory: true)
    let semanticStore = SaveStore(directory: semanticDirectory)
    try semanticStore.save(first)
    let invalidProgress = SaveData(campaigns: [
        .pilot: CampaignSlot(checkpoint: .init(nextWave: 100, campaignSeed: 0xBAD)),
    ])
    do {
        try semanticStore.save(invalidProgress)
        throw IntegrationFailure(description: "save store accepted semantically invalid progress")
    } catch let error as IntegrationFailure {
        throw error
    } catch { }
    let primaryAfterRejectedProgress = loadedSave(from: try semanticStore.load())
    try require(primaryAfterRejectedProgress == first, "rejected progress modified the valid primary")
    let invalidProgressData = try JSONEncoder().encode(invalidProgress)
    try invalidProgressData.write(to: semanticStore.primaryURL)
    guard case .recoveredFromBackup(let semanticRecovery) = try semanticStore.load() else {
        throw IntegrationFailure(description: "semantically corrupt primary did not use its backup")
    }
    try require(semanticRecovery == first, "semantic corruption recovery returned unexpected data")
    let preservedInvalidProgress = try Data(contentsOf: semanticStore.corruptURL)
    try require(preservedInvalidProgress == invalidProgressData, "semantically corrupt primary was not preserved")

    var replacement = SaveData()
    replacement.campaigns[.ace] = CampaignSlot(checkpoint: .init(nextWave: 11, campaignSeed: 0xC0FFEE, bankedScore: 12_345))
    try malformedStore.save(replacement)
    let replacedPrimary = loadedSave(from: try malformedStore.load())
    try require(replacedPrimary == replacement, "valid save did not replace malformed primary")
    let preservedMalformedData = try Data(contentsOf: malformedStore.corruptURL)
    try require(preservedMalformedData == Data("{".utf8), "malformed primary was not preserved separately")
    let backupVerificationDirectory = directory.appendingPathComponent("backup-verification", isDirectory: true)
    try manager.createDirectory(at: backupVerificationDirectory, withIntermediateDirectories: true)
    let replacementBackup = SaveStore(directory: backupVerificationDirectory)
    try manager.copyItem(at: malformedStore.backupURL, to: replacementBackup.primaryURL)
    let backupAfterReplacement = loadedSave(from: try replacementBackup.load())
    try require(backupAfterReplacement == replacement, "backup was poisoned while replacing malformed primary")

    let readOnlyWriteDirectory = directory.appendingPathComponent("read-only-write", isDirectory: true)
    try manager.createDirectory(at: readOnlyWriteDirectory, withIntermediateDirectories: true)
    try manager.setAttributes([.posixPermissions: 0o500], ofItemAtPath: readOnlyWriteDirectory.path)
    do {
        try SaveStore(directory: readOnlyWriteDirectory).save(replacement)
        throw IntegrationFailure(description: "read-only directory accepted a save")
    } catch let error as IntegrationFailure {
        throw error
    } catch { }
    try manager.setAttributes([.posixPermissions: 0o700], ofItemAtPath: readOnlyWriteDirectory.path)

    let catalog = try ContentLoader.bundled()
    let newCheckpoint = Checkpoint(campaignSeed: 0xCAFE)
    var newGame = try GameSimulation(catalog: catalog, difficulty: .pilot, checkpoint: newCheckpoint)
    newGame.setPaused(true)
    let pausedTick = newGame.tick
    newGame.advance(input: .init(isFiring: true))
    try require(newGame.tick == pausedTick, "pause advanced the simulation")
    newGame.setPaused(false)
    newGame._testInflictDamage(100)
    try require(newGame.status == .destroyed, "destruction flow did not trigger")
    newGame.restoreCheckpoint()
    try require(newGame.currentWave == 1 && newGame.status == .playing, "retry did not restore the new-game checkpoint")

    let blockStart = Checkpoint(nextWave: 5, campaignSeed: 0xB10C, bankedScore: 1_500, inventory: .init(missiles: 3, bombs: 2), weaponTier: .twin)
    var checkpointGame = try GameSimulation(catalog: catalog, difficulty: .pilot, checkpoint: blockStart)
    try clearCurrentWave(&checkpointGame)
    try require(checkpointGame.currentWave == 6 && checkpointGame.checkpoint.nextWave == 6, "wave-five checkpoint was not banked")
    try require(checkpointGame.combo > 0, "undamaged wave transition incorrectly reset the kill combo")
    checkpointGame._testInflictDamage(1)
    try require(checkpointGame.combo == 0, "accepted damage did not reset the carried combo")
    var checkpointSave = SaveData(campaigns: [.pilot: CampaignSlot(checkpoint: checkpointGame.checkpoint)])
    try store.save(checkpointSave)
    let resumedData = loadedSave(from: try store.load())
    let resumedCheckpoint = try resumedData.campaigns[.pilot].map(\.checkpoint).unwrap("saved checkpoint is absent")
    let resumedGame = try GameSimulation(catalog: catalog, difficulty: .pilot, checkpoint: resumedCheckpoint)
    try require(resumedGame.currentWave == 6 && resumedGame.score == checkpointGame.bankedScore, "quit and resume changed checkpoint state")

    let endingStart = Checkpoint(nextWave: 99, campaignSeed: 0xF1A1, inventory: .init(missiles: 9, bombs: 5), weaponTier: .quad)
    var endingGame = try GameSimulation(catalog: catalog, difficulty: .rookie, checkpoint: endingStart)
    try clearCurrentWave(&endingGame)
    try require(endingGame.status == .completed, "wave 99 did not reach completion")
    let endingScore = endingGame.bankedScore
    checkpointSave.campaigns[.rookie] = CampaignSlot(checkpoint: endingGame.checkpoint, completed: true)
    checkpointSave.completionFlags.insert(.rookie)
    checkpointSave.record(.init(score: endingScore, wave: 99, completed: true, date: originalDate), difficulty: .rookie)
    try store.save(checkpointSave)
    let completed = loadedSave(from: try store.load())
    try require(completed.completionFlags.contains(.rookie), "completion flag was not persisted")
    try require(completed.campaigns[.rookie]?.completed == true, "completed campaign slot was not persisted")
    try require(completed.scores[.rookie]?.first?.score == endingScore, "completion score was not persisted")

    let completedSlot = CampaignSlot(checkpoint: endingGame.checkpoint, completed: true)
    let preservedCompletion = CampaignSavePolicy.slotWhenLeavingCampaign(
        checkpoint: endingGame.checkpoint,
        status: .playing,
        existing: completedSlot
    )
    try require(preservedCompletion.completed, "leaving the ending flow reopened a completed campaign")
    let newlyCompleted = CampaignSavePolicy.slotWhenLeavingCampaign(
        checkpoint: endingGame.checkpoint,
        status: .completed,
        existing: nil
    )
    try require(newlyCompleted.completed, "completed simulation was not stored as completed")

    print("PASS: new game, pause, death, retry, checkpoint, quit, resume, atomic backup rotation, interrupted/corrupt-backup/malformed/read-only save recovery and replacement, completion, and score recording")
}

extension Optional {
    func unwrap(_ message: String) throws -> Wrapped {
        guard let self else { throw IntegrationFailure(description: message) }
        return self
    }
}

do {
    try runIntegrationChecks()
} catch {
    fputs("FAIL: \(error)\n", stderr)
    exit(1)
}
