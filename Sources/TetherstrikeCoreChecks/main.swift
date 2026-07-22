import Foundation
@_spi(Testing) import TetherstrikeCore

struct CheckFailure: Error, CustomStringConvertible {
    let description: String
}

@inline(__always)
func require(_ condition: @autoclosure () -> Bool, _ message: String) throws {
    if !condition() { throw CheckFailure(description: message) }
}

func runChecks() throws {
    let content = try ContentLoader.bundled()
    try ContentValidator.validate(content)
    try require(content.waves.map(\.number) == Array(1...99), "waves are not continuous 1...99")
    try require(content.waves[48].bossID == "umbraRegent", "wave 49 boss is incorrect")
    try require(content.waves[98].bossID == "vectorHeart", "wave 99 boss is incorrect")
    try require(Set(content.enemies.values.map(\.family)).count == 11, "enemy family inventory is incomplete")
    try require(Set(content.waves.flatMap(\.spawnGroups).map(\.formation)) == content.formations, "campaign does not exercise every formation")
    try require(Set(content.waves.flatMap(\.spawnGroups).map(\.entryPath)) == content.paths, "campaign does not exercise every entry path")
    try require(Set(content.waves.flatMap(\.spawnGroups).map(\.weaponPattern)) == content.patterns, "campaign does not exercise every fire pattern")
    try require(Set(content.waves.flatMap(\.dropTable).map(\.kind)) == Set(PickupKind.allCases), "campaign does not exercise every pickup kind")

    var firstGenerator = SeededGenerator(seed: 42)
    var secondGenerator = SeededGenerator(seed: 42)
    for _ in 0..<2_000 { try require(firstGenerator.next() == secondGenerator.next(), "seeded generator diverged") }

    var firstDrops = try GameSimulation(catalog: content, checkpoint: .init(nextWave: 40, campaignSeed: 43))
    var secondDrops = try GameSimulation(catalog: content, checkpoint: .init(nextWave: 40, campaignSeed: 43))
    var observedDrops = Set<PickupKind>()
    for _ in 0..<2_000 {
        let first = firstDrops._testChooseDrop()
        let second = secondDrops._testChooseDrop()
        try require(first == second, "weighted drop selection is not deterministic")
        observedDrops.insert(first)
    }
    try require(observedDrops == Set(PickupKind.allCases), "weighted drop table did not produce every pickup kind")

    var atSixty = try GameSimulation(catalog: content, seed: 7)
    var atOneTwenty = try GameSimulation(catalog: content, seed: 7)
    var accumulatorA = 0.0
    var accumulatorB = 0.0
    for _ in 0..<600 { atSixty.advance(realTime: 1.0 / 60, accumulator: &accumulatorA, input: .init(moveAxis: 0.25, isFiring: true)) }
    for _ in 0..<1_200 { atOneTwenty.advance(realTime: 1.0 / 120, accumulator: &accumulatorB, input: .init(moveAxis: 0.25, isFiring: true)) }
    try require(atSixty.snapshot() == atOneTwenty.snapshot(), "fixed-step output depends on display rate")

    var movement = try GameSimulation(catalog: content, seed: 8)
    for _ in 0..<120 { movement.advance(input: .init(moveAxis: -1)) }
    try require(abs(movement.player.position.x - (Arena.minX + 28)) < 0.001, "left movement bound failed")

    let upgraded = Checkpoint(campaignSeed: 9, inventory: .init(), weaponTier: .quad)
    var shield = try GameSimulation(catalog: content, checkpoint: upgraded)
    shield._testInflictDamage(25)
    try require(shield.player.weaponTier == .triple, "damage did not degrade weapon tier")
    for _ in 0..<(2 * GameSimulation.ticksPerSecond - 1) { shield.advance(input: .init()) }
    try require(abs(shield.player.shield - 75) < 0.001, "shield recharged before two-second delay")
    shield.advance(input: .init())
    try require(shield.player.shield > 75, "shield did not begin 12-point-per-second regeneration")

    let checkpoint = Checkpoint(nextWave: 11, campaignSeed: 12, bankedScore: 4_200, inventory: .init(missiles: 4, bombs: 3), weaponTier: .twin)
    var death = try GameSimulation(catalog: content, checkpoint: checkpoint)
    death._testInflictDamage(100)
    try require(death.status == .destroyed, "zero shield did not destroy player")
    death.restoreCheckpoint()
    try require(death.currentWave == 11 && death.score == 4_200 && death.player.inventory == checkpoint.inventory, "checkpoint restore lost banked state")

    var claw = try GameSimulation(catalog: content, seed: 14)
    let x = claw.player.position.x
    claw._testInsertPickup(.missile, at: .init(x: x, y: Arena.playerY + 90))
    claw._testInsertPickup(.bomb, at: .init(x: x, y: Arena.playerY + 110))
    claw.advance(input: .init(deployClaw: true))
    for _ in 0..<120 { if claw.claw.isActive { claw.advance(input: .init()) } }
    try require(claw.player.inventory.missiles == 5 && claw.player.inventory.bombs == 2 && claw.pickups.count == 1, "claw did not capture exactly one pickup")

    var collision = try GameSimulation(catalog: content, seed: 15)
    collision._testInsertEnemy(definitionID: "needleScout", at: .init(x: 720, y: 400), health: 1)
    collision._testInsertEnemy(definitionID: "needleScout", at: .init(x: 720, y: 400), health: 1)
    collision._testInsertProjectile(owner: .player, kind: .primary, at: .init(x: 720, y: 400))
    collision.advance(input: .init())
    try require(collision.enemies.count == 1 && collision.combo == 1, "collision ordering was not stable")

    let bombStart = Checkpoint(campaignSeed: 16, inventory: .init(missiles: 0, bombs: 1))
    var bomb = try GameSimulation(catalog: content, checkpoint: bombStart)
    bomb._testInsertEnemy(definitionID: "needleScout", at: .init(x: 600, y: 500), health: 2)
    bomb._testInsertEnemy(definitionID: "bastionPod", at: .init(x: 800, y: 500), health: 26)
    bomb.advance(input: .init(detonateBomb: true))
    try require(!bomb.enemies.contains { $0.definitionID == "needleScout" }, "bomb did not destroy an ordinary enemy")
    try require(abs((bomb.enemies.first { $0.definitionID == "bastionPod" }?.health ?? 0) - 18) < 0.001, "bomb incorrectly destroyed or failed to damage a mini-boss")

    var homing = try GameSimulation(catalog: content, checkpoint: .init(nextWave: 3, campaignSeed: 17))
    for _ in 0..<500 {
        homing.advance(input: .init(moveAxis: -1))
        if homing.projectiles.contains(where: { $0.kind == .homingHostile }) { break }
    }
    guard let beforeHoming = homing.projectiles.first(where: { $0.kind == .homingHostile }) else {
        throw CheckFailure(description: "wave 3 did not emit homing fire")
    }
    homing.advance(input: .init(moveAxis: 1))
    guard let afterHoming = homing.projectiles.first(where: { $0.id == beforeHoming.id }) else {
        throw CheckFailure(description: "homing projectile vanished before steering check")
    }
    try require(afterHoming.velocity != beforeHoming.velocity, "homing fire did not steer toward the player")

    let legacy = Data("{\"schemaVersion\":1,\"campaigns\":{},\"scores\":{}}".utf8)
    let migrated = try SaveMigrator.decodeAndMigrate(legacy)
    try require(migrated.schemaVersion == 2 && migrated.scores[.rookie] == [], "save migration failed")
    do {
        _ = try SaveMigrator.decodeAndMigrate(Data("{\"schemaVersion\":999}".utf8))
        throw CheckFailure(description: "future schema was accepted")
    } catch SaveMigrationError.unsupportedFutureSchema(999) { }

    var scoreTable = SaveData()
    for value in 0..<12 { scoreTable.record(.init(score: value * 100, wave: value, completed: false), difficulty: .pilot) }
    try require(scoreTable.scores[.pilot]?.count == 10 && scoreTable.scores[.pilot]?.first?.score == 1_100, "top-ten score retention failed")

    let stress = try verifyProjectileStress(catalog: content)
    try require(stress.maximumMilliseconds < 33, "250-projectile stress tick exceeded 33 ms: \(stress.maximumMilliseconds) ms")
    print(String(format: "PASS: 250-projectile stress — %.3f ms average, %.3f ms maximum", stress.averageMilliseconds, stress.maximumMilliseconds))
}

do {
    try runChecks()
    let catalog = try ContentLoader.bundled()
    let fullCampaignValidation = CommandLine.arguments.contains("--campaign")
    let target = fullCampaignValidation ? 99 : 5
    print("PASS: deterministic core, content 1...99, gameplay rules, migration, and scores")
    for difficulty in Difficulty.allCases {
        if fullCampaignValidation {
            let continuous = try verifyContinuousCampaign(catalog: catalog, difficulty: difficulty)
            try require(continuous.completed, "continuous default-loadout campaign did not complete on \(difficulty.displayName)")
            try require(continuous.checkpoints == 20, "continuous campaign reached \(continuous.checkpoints) checkpoint transitions instead of 20 on \(difficulty.displayName)")
            try require(continuous.deaths == 0, "continuous campaign required \(continuous.deaths) checkpoint retries on \(difficulty.displayName)")
            print("PASS: \(difficulty.displayName) continuous default-loadout campaign completed in \(continuous.ticks) ticks with \(continuous.deaths) checkpoint retries")
        }
        let report = fullCampaignValidation
            ? try verifyEveryWave(catalog: catalog, difficulty: difficulty)
            : try verifyScriptedCampaign(catalog: catalog, difficulty: difficulty, through: target)
        if fullCampaignValidation {
            try require(report.bossPhases["umbraRegent"] == Set([1, 2]), "Umbra Regent did not enter every later phase on \(difficulty.displayName)")
            try require(report.bossPhases["vectorHeart"] == Set([1, 2, 3]), "Vector Heart did not enter every later phase on \(difficulty.displayName)")
            try require(report.completed, "wave 99 did not reach completion on \(difficulty.displayName)")
        }
        print("PASS: \(difficulty.displayName) scripted input validated through wave \(target) in \(report.ticks) ticks with \(report.deaths) checkpoint retries")
    }
} catch {
    fputs("FAIL: \(error)\n", stderr)
    exit(1)
}
