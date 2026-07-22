import Foundation
import XCTest
@_spi(Testing) @testable import TetherstrikeCore

final class CoreTests: XCTestCase {
    private func catalog() throws -> ContentCatalog { try ContentLoader.bundled() }

    func testBundledContentCoversAllNinetyNineWaves() throws {
        let content = try catalog()
        XCTAssertNoThrow(try ContentValidator.validate(content))
        XCTAssertEqual(content.waves.map(\.number), Array(1...99))
        XCTAssertEqual(content.waves.first { $0.number == 49 }?.bossID, "umbraRegent")
        XCTAssertEqual(content.waves.first { $0.number == 99 }?.bossID, "vectorHeart")
        XCTAssertEqual(Set(content.enemies.values.map(\.family)).count, 11)
    }

    func testDifficultyContract() {
        XCTAssertEqual(Difficulty.rookie.projectileSpeedMultiplier, 0.85)
        XCTAssertEqual(Difficulty.rookie.damageMultiplier, 0.75)
        XCTAssertEqual(Difficulty.pilot.scoreMultiplier, 1)
        XCTAssertEqual(Difficulty.ace.projectileSpeedMultiplier, 1.2)
        XCTAssertEqual(Difficulty.ace.damageMultiplier, 1.25)
        XCTAssertEqual(Difficulty.ace.scoreMultiplier, 1.5)
    }

    func testSeededGeneratorIsRepeatable() {
        var left = SeededGenerator(seed: 42)
        var right = SeededGenerator(seed: 42)
        XCTAssertEqual((0..<1_000).map { _ in left.next() }, (0..<1_000).map { _ in right.next() })
    }

    func testWeightedDropsAreDeterministicAndCoverEveryKind() throws {
        let content = try catalog()
        let checkpoint = Checkpoint(nextWave: 40, campaignSeed: 43)
        var left = try GameSimulation(catalog: content, checkpoint: checkpoint)
        var right = try GameSimulation(catalog: content, checkpoint: checkpoint)
        var observed = Set<PickupKind>()
        for _ in 0..<2_000 {
            let first = left._testChooseDrop()
            XCTAssertEqual(first, right._testChooseDrop())
            observed.insert(first)
        }
        XCTAssertEqual(observed, Set(PickupKind.allCases))
    }

    func testFixedStepAccumulatorIsDisplayRateIndependent() throws {
        let content = try catalog()
        var atSixty = try GameSimulation(catalog: content, seed: 7)
        var atOneTwenty = try GameSimulation(catalog: content, seed: 7)
        var accumulatorA = 0.0
        var accumulatorB = 0.0
        for _ in 0..<600 { atSixty.advance(realTime: 1.0 / 60, accumulator: &accumulatorA, input: .init(moveAxis: 0.25, isFiring: true)) }
        for _ in 0..<1_200 { atOneTwenty.advance(realTime: 1.0 / 120, accumulator: &accumulatorB, input: .init(moveAxis: 0.25, isFiring: true)) }
        XCTAssertEqual(atSixty.snapshot(), atOneTwenty.snapshot())
    }

    func testInputAndRealTimeBoundariesRejectNonFiniteValues() throws {
        let frame = InputFrame(moveAxis: .nan, pointerTargetX: .infinity)
        XCTAssertEqual(frame.moveAxis, 0)
        XCTAssertNil(frame.pointerTargetX)
        XCTAssertEqual(PlayerState(shield: .nan).shield, 100)

        var game = try GameSimulation(catalog: catalog(), seed: 0xF1A17E)
        var accumulator = Double.nan
        XCTAssertEqual(game.advance(realTime: .nan, accumulator: &accumulator, input: .init()), 0)
        XCTAssertEqual(accumulator, 0)
        XCTAssertEqual(game.tick, 0)
    }

    func testRealTimeAdvanceReportsWhenInputWasConsumed() throws {
        let content = try catalog()
        var game = try GameSimulation(catalog: content, seed: 0x1A7C)
        var accumulator = 0.0
        XCTAssertEqual(game.advance(realTime: 1.0 / 120, accumulator: &accumulator, input: .init(isFiring: true)), 0)
        XCTAssertTrue(game.projectiles.isEmpty)
        XCTAssertEqual(game.advance(realTime: 1.0 / 120, accumulator: &accumulator, input: .init(isFiring: true)), 1)
        XCTAssertFalse(game.projectiles.isEmpty)
    }

    func testMovementClampsToArena() throws {
        var game = try GameSimulation(catalog: catalog(), seed: 8)
        for _ in 0..<1_000 { game.advance(input: .init(moveAxis: -1)) }
        XCTAssertEqual(game.player.position.x, Arena.minX + 28, accuracy: 0.001)
        game.restoreCheckpoint()
        for _ in 0..<1_000 { game.advance(input: .init(moveAxis: 1)) }
        XCTAssertEqual(game.player.position.x, Arena.maxX - 28, accuracy: 0.001)
    }

    func testPointerMovementTracksImmediatelyAndClampsToArena() throws {
        var game = try GameSimulation(catalog: catalog(), seed: 81)
        let targetX = Arena.maxX - 160

        game.advance(input: .init(pointerTargetX: targetX))
        XCTAssertEqual(game.player.position.x, targetX, accuracy: 0.001)

        game.advance(input: .init(pointerTargetX: Arena.minX - 100))
        XCTAssertEqual(game.player.position.x, Arena.minX + 28, accuracy: 0.001)

        game.advance(input: .init(pointerTargetX: Arena.maxX + 100))
        XCTAssertEqual(game.player.position.x, Arena.maxX - 28, accuracy: 0.001)
    }

    func testDamageDegradesWeaponAndShieldRechargesAfterDelay() throws {
        let start = Checkpoint(campaignSeed: 9, inventory: .init(), weaponTier: .quad)
        var game = try GameSimulation(catalog: catalog(), checkpoint: start)
        game._testInflictDamage(25)
        XCTAssertEqual(game.player.weaponTier, .triple)
        XCTAssertEqual(game.player.shield, 75)
        for _ in 0..<(2 * GameSimulation.ticksPerSecond - 1) { game.advance(input: .init()) }
        XCTAssertEqual(game.player.shield, 75, accuracy: 0.001)
        game.advance(input: .init())
        XCTAssertGreaterThan(game.player.shield, 75)
    }

    func testShieldRechargeRestartsFromLatestAcceptedHitAtTwelvePointsPerSecond() throws {
        var game = try GameSimulation(catalog: catalog(), seed: 0x5A1E1D)
        game._testInflictDamage(10)
        for _ in 0..<GameSimulation.damageGateTicks {
            game._testClearHostileProjectiles()
            game.advance(input: .init())
        }
        game._testInflictDamage(10)
        XCTAssertEqual(game.player.shield, 80, accuracy: 0.001)

        for _ in 0..<(2 * GameSimulation.ticksPerSecond - 1) {
            game._testClearHostileProjectiles()
            game.advance(input: .init())
        }
        XCTAssertEqual(game.player.shield, 80, accuracy: 0.001)

        game._testClearHostileProjectiles()
        game.advance(input: .init())
        XCTAssertEqual(game.player.shield, 80.2, accuracy: 0.001)
        for _ in 0..<GameSimulation.ticksPerSecond {
            game._testClearHostileProjectiles()
            game.advance(input: .init())
        }
        XCTAssertEqual(game.player.shield, 92.2, accuracy: 0.001)
    }

    func testBaseTierHitDoesNotDegradeBelowSingle() throws {
        var game = try GameSimulation(catalog: catalog(), seed: 10)
        game._testInflictDamage(10)
        XCTAssertEqual(game.player.weaponTier, .single)
        XCTAssertEqual(game.player.shield, 90)
    }

    func testOverlappingVolleyAppliesOneHitDuringDamageGate() throws {
        let start = Checkpoint(campaignSeed: 101, weaponTier: .quad)
        var game = try GameSimulation(catalog: catalog(), checkpoint: start)
        for _ in 0..<3 {
            game._testInsertProjectile(owner: .enemy, kind: .hostile, at: game.player.position, damage: 12)
        }
        game.advance(input: .init())
        XCTAssertEqual(game.player.shield, 88)
        XCTAssertEqual(game.player.weaponTier, .triple)
        for _ in 0..<GameSimulation.damageGateTicks { game.advance(input: .init()) }
        game._testInflictDamage(12)
        XCTAssertEqual(game.player.shield, 76)
        XCTAssertEqual(game.player.weaponTier, .twin)
    }

    func testZeroShieldDestroysAndCheckpointRestoresBankedState() throws {
        let start = Checkpoint(nextWave: 11, campaignSeed: 12, bankedScore: 4_200, inventory: .init(missiles: 4, bombs: 3), weaponTier: .twin)
        var game = try GameSimulation(catalog: catalog(), checkpoint: start)
        game._testInflictDamage(100)
        XCTAssertEqual(game.status, .destroyed)
        game.restoreCheckpoint()
        XCTAssertEqual(game.status, .playing)
        XCTAssertEqual(game.currentWave, 11)
        XCTAssertEqual(game.score, 4_200)
        XCTAssertEqual(game.player.weaponTier, .twin)
        XCTAssertEqual(game.player.inventory, start.inventory)
    }

    func testCheckpointRestoreMatchesFreshSimulationAndDiscardsStaleEvents() throws {
        let checkpoint = Checkpoint(
            nextWave: 11,
            campaignSeed: 0xC1EA4,
            bankedScore: 8_400,
            inventory: .init(missiles: 6, bombs: 4),
            weaponTier: .triple
        )
        let content = try catalog()
        var restored = try GameSimulation(catalog: content, difficulty: .ace, checkpoint: checkpoint)
        for _ in 0..<240 { restored.advance(input: .init(moveAxis: -0.7, isFiring: true)) }
        restored._testInflictDamage(24)
        restored.setPaused(true)

        restored.restoreCheckpoint()
        var fresh = try GameSimulation(catalog: content, difficulty: .ace, checkpoint: checkpoint)
        XCTAssertEqual(restored.snapshot(), fresh.snapshot())
        XCTAssertEqual(restored.drainEvents(), [.blockRestored(checkpoint)])

        for _ in 0..<360 {
            let input = InputFrame(moveAxis: 0.35, isFiring: true)
            restored.advance(input: input)
            fresh.advance(input: input)
        }
        XCTAssertEqual(restored.snapshot(), fresh.snapshot())
        XCTAssertEqual(restored.drainEvents(), fresh.drainEvents())
    }

    func testMissileAndBombConsumeInventoryOnEdges() throws {
        let start = Checkpoint(campaignSeed: 13, inventory: .init(missiles: 2, bombs: 2))
        var game = try GameSimulation(catalog: catalog(), checkpoint: start)
        game._testInsertEnemy(definitionID: "needleScout", at: .init(x: 720, y: 500))
        game.advance(input: .init(launchMissile: true, detonateBomb: true))
        XCTAssertEqual(game.player.inventory.missiles, 1)
        XCTAssertEqual(game.player.inventory.bombs, 1)
        game.advance(input: .init(launchMissile: true, detonateBomb: true))
        XCTAssertEqual(game.player.inventory.missiles, 1)
        XCTAssertEqual(game.player.inventory.bombs, 1)
    }

    func testMissileRequiresAndSeeksNearestValidTarget() throws {
        let start = Checkpoint(campaignSeed: 0xA1551E, inventory: .init(missiles: 2, bombs: 0))
        var game = try GameSimulation(catalog: catalog(), checkpoint: start)

        game.advance(input: .init(launchMissile: true))
        XCTAssertEqual(game.player.inventory.missiles, 2)
        XCTAssertFalse(game.projectiles.contains { $0.kind == .missile })

        game.advance(input: .init())
        game._testInsertEnemy(definitionID: "needleScout", at: .init(x: 920, y: 500), health: 100)
        game._testInsertEnemy(definitionID: "needleScout", at: .init(x: 480, y: 650), health: 100)
        let expectedTarget = try XCTUnwrap(game.enemies.min {
            $0.position.distanceSquared(to: game.player.position) < $1.position.distanceSquared(to: game.player.position)
        })

        game.advance(input: .init(launchMissile: true))

        let missile = try XCTUnwrap(game.projectiles.first { $0.kind == .missile })
        XCTAssertEqual(game.player.inventory.missiles, 1)
        XCTAssertEqual(missile.targetID, expectedTarget.id)
        XCTAssertEqual(missile.damage, 12, accuracy: 0.001)
        XCTAssertGreaterThan(missile.velocity.x, 0)
    }

    func testBombClearsOnlyHostileProjectiles() throws {
        let start = Checkpoint(campaignSeed: 0xB0AB, inventory: .init(missiles: 0, bombs: 1))
        var game = try GameSimulation(catalog: catalog(), checkpoint: start)
        game._testInsertProjectile(owner: .enemy, kind: .hostileSpread, at: .init(x: 400, y: 500))
        game._testInsertProjectile(owner: .player, kind: .primary, at: .init(x: 500, y: 300))

        game.advance(input: .init(detonateBomb: true))

        XCTAssertEqual(game.player.inventory.bombs, 0)
        XCTAssertFalse(game.projectiles.contains { $0.owner == .enemy })
        XCTAssertTrue(game.projectiles.contains { $0.owner == .player })
    }

    func testBombDestroysOrdinaryEnemyButOnlyDamagesMiniBoss() throws {
        let start = Checkpoint(campaignSeed: 131, inventory: .init(missiles: 0, bombs: 1))
        var game = try GameSimulation(catalog: catalog(), checkpoint: start)
        game._testInsertEnemy(definitionID: "needleScout", at: .init(x: 600, y: 500), health: 2)
        game._testInsertEnemy(definitionID: "bastionPod", at: .init(x: 800, y: 500), health: 26)
        game.advance(input: .init(detonateBomb: true))
        XCTAssertFalse(game.enemies.contains { $0.definitionID == "needleScout" })
        let miniBoss = try XCTUnwrap(game.enemies.first { $0.definitionID == "bastionPod" })
        XCTAssertEqual(miniBoss.health, 18, accuracy: 0.001)
    }

    func testHomingProjectileCurvesTowardPlayer() throws {
        let content = try catalog()
        let checkpoint = Checkpoint(nextWave: 3, campaignSeed: 132)
        var game = try GameSimulation(catalog: content, checkpoint: checkpoint)
        for _ in 0..<400 {
            game.advance(input: .init(moveAxis: -1))
            if game.projectiles.contains(where: { $0.kind == .homingHostile }) { break }
        }
        guard let before = game.projectiles.first(where: { $0.kind == .homingHostile }) else {
            return XCTFail("wave 3 did not produce homing fire")
        }
        game.advance(input: .init(moveAxis: 1))
        let after = try XCTUnwrap(game.projectiles.first { $0.id == before.id })
        XCTAssertNotEqual(after.velocity, before.velocity)
    }

    func testEnemyProjectileLifetimeBoundsMissedHomingShots() throws {
        var game = try GameSimulation(catalog: catalog(), seed: 0xB0_0D)
        game._testInsertProjectile(
            owner: .enemy,
            kind: .homingHostile,
            at: .init(x: Arena.minX + 40, y: Arena.maxY - 40),
            velocity: .zero,
            damage: 0
        )
        let projectileID = try XCTUnwrap(game.projectiles.first?.id)

        for _ in 0..<(GameSimulation.enemyProjectileLifetimeTicks - 1) {
            game.advance(input: .init(pointerTargetX: Arena.maxX - 28))
        }
        XCTAssertTrue(game.projectiles.contains { $0.id == projectileID })

        game.advance(input: .init(pointerTargetX: Arena.maxX - 28))
        XCTAssertFalse(game.projectiles.contains { $0.id == projectileID })
    }

    func testEnemyWeaponPatternsEmitDistinctProjectileKindsAndFireEvents() throws {
        let content = try catalog()
        let cases: [(wave: Int, kind: ProjectileKind)] = [
            (1, .hostileNeedle),
            (2, .hostileSpread),
            (3, .homingHostile),
            (4, .hostile),
        ]

        for item in cases {
            var game = try GameSimulation(catalog: content, checkpoint: .init(nextWave: item.wave, campaignSeed: UInt64(200 + item.wave)))
            var observedFireEvent = false
            for _ in 0..<400 {
                game.advance(input: .init(moveAxis: -1))
                observedFireEvent = observedFireEvent || game.drainEvents().contains { event in
                    if case .enemyFired = event { true } else { false }
                }
                if game.projectiles.contains(where: { $0.kind == item.kind }) { break }
            }
            XCTAssertTrue(game.projectiles.contains(where: { $0.kind == item.kind }), "wave \(item.wave) did not emit \(item.kind)")
            XCTAssertTrue(observedFireEvent, "wave \(item.wave) did not emit an enemy-fire presentation event")
        }
    }

    func testLiveEnemyFireAppliesDifficultySpeedAndDamageMultipliers() throws {
        func firstHostileProjectile(on difficulty: Difficulty) throws -> ProjectileState {
            var game = try GameSimulation(catalog: try catalog(), difficulty: difficulty, seed: 0xD1FF1C017)
            for _ in 0..<500 {
                game.advance(input: .init(pointerTargetX: Arena.minX + 28))
                if let projectile = game.projectiles.first(where: { $0.owner == .enemy }) { return projectile }
            }
            return try XCTUnwrap(nil as ProjectileState?, "wave 1 did not produce hostile fire")
        }

        let rookie = try firstHostileProjectile(on: .rookie)
        let pilot = try firstHostileProjectile(on: .pilot)
        let ace = try firstHostileProjectile(on: .ace)
        let rookieSpeed = sqrt(rookie.velocity.magnitudeSquared)
        let pilotSpeed = sqrt(pilot.velocity.magnitudeSquared)
        let aceSpeed = sqrt(ace.velocity.magnitudeSquared)

        XCTAssertEqual(rookieSpeed / pilotSpeed, Difficulty.rookie.projectileSpeedMultiplier, accuracy: 0.001)
        XCTAssertEqual(aceSpeed / pilotSpeed, Difficulty.ace.projectileSpeedMultiplier, accuracy: 0.001)
        XCTAssertEqual(rookie.damage, 12 * Difficulty.rookie.damageMultiplier, accuracy: 0.001)
        XCTAssertEqual(pilot.damage, 12 * Difficulty.pilot.damageMultiplier, accuracy: 0.001)
        XCTAssertEqual(ace.damage, 12 * Difficulty.ace.damageMultiplier, accuracy: 0.001)
    }

    func testPresentationIdentifiersFlowFromContentIntoSnapshotsAndEvents() throws {
        var content = try catalog()
        var definition = try XCTUnwrap(content.enemies["needleScout"])
        definition.presentationID = "test-needle-visual"
        content.enemies[definition.id] = definition
        var game = try GameSimulation(catalog: content, seed: 0xA47)

        for _ in 0..<40 where game.enemies.isEmpty { game.advance(input: .init()) }
        XCTAssertEqual(game.enemies.first?.presentationID, "test-needle-visual")

        game._testInsertEnemy(definitionID: definition.id, at: .init(x: 720, y: 400), health: 1)
        let insertedID = try XCTUnwrap(game.enemies.last?.id)
        game._testInsertProjectile(owner: .player, kind: .primary, at: .init(x: 720, y: 400))
        game.advance(input: .init())
        XCTAssertTrue(game.drainEvents().contains { event in
            if case .enemyDestroyed(let id, let presentationID) = event {
                id == insertedID && presentationID == "test-needle-visual"
            } else { false }
        })
    }

    func testMiniBossClassificationFlowsFromContentIntoSnapshots() throws {
        var catalog = try ContentLoader.bundled()
        var definition = try XCTUnwrap(catalog.enemies["needleScout"])
        var formerMiniBoss = try XCTUnwrap(catalog.enemies["bastionPod"])
        swap(&definition.family, &formerMiniBoss.family)
        catalog.enemies[definition.id] = definition
        catalog.enemies[formerMiniBoss.id] = formerMiniBoss
        var game = try GameSimulation(catalog: catalog, difficulty: .pilot, seed: 29)

        game._testInsertEnemy(definitionID: definition.id, at: .init(x: 720, y: 500))

        XCTAssertTrue(try XCTUnwrap(game.snapshot().enemies.first).isMiniBoss)
    }

    func testClawCapturesOnlyFirstPickupAndAppliesOnRetraction() throws {
        var game = try GameSimulation(catalog: catalog(), seed: 14)
        let x = game.player.position.x
        game._testInsertPickup(.missile, at: .init(x: x, y: Arena.playerY + 90))
        game._testInsertPickup(.bomb, at: .init(x: x, y: Arena.playerY + 110))
        game.advance(input: .init(deployClaw: true))
        for _ in 0..<120 where game.claw.isActive { game.advance(input: .init()) }
        XCTAssertEqual(game.player.inventory.missiles, 5)
        XCTAssertEqual(game.player.inventory.bombs, 2)
        XCTAssertEqual(game.pickups.count, 1)
        XCTAssertEqual(game.score, 250)
    }

    func testClawReachesMaximumLengthAndReturnsToIdle() throws {
        var game = try GameSimulation(catalog: catalog(), seed: 141)
        game.advance(input: .init(deployClaw: true))
        var maximumHeadY = game.claw.headY
        var reachedRetraction = game.claw.phase == .retracting
        for _ in 0..<240 where game.claw.isActive {
            game.advance(input: .init())
            maximumHeadY = max(maximumHeadY, game.claw.headY)
            reachedRetraction = reachedRetraction || game.claw.phase == .retracting
        }
        XCTAssertTrue(reachedRetraction)
        XCTAssertGreaterThanOrEqual(maximumHeadY, Arena.maxY - 18)
        XCTAssertLessThanOrEqual(maximumHeadY, Arena.maxY)
        XCTAssertEqual(game.claw.phase, .idle)
        XCTAssertEqual(game.claw.headY, game.player.position.y, accuracy: 0.001)
    }

    func testPlayerMovesActiveClawToCaptureAtCurrentHorizontalPosition() throws {
        var game = try GameSimulation(catalog: catalog(), seed: 0xC1A0)
        game.advance(input: .init(deployClaw: true))
        for _ in 0..<8 { game.advance(input: .init()) }
        let targetX = 940.0
        game._testInsertPickup(.shield, at: .init(x: targetX, y: game.claw.headY + 12))

        game.advance(input: .init(pointerTargetX: targetX))

        XCTAssertEqual(game.player.position.x, targetX, accuracy: 0.001)
        XCTAssertEqual(game.claw.phase, .retracting)
        XCTAssertEqual(game.claw.capturedKind, .shield)
    }

    func testActiveClawDoesNotDamageEnemiesOrBlockHostileProjectiles() throws {
        var game = try GameSimulation(catalog: catalog(), seed: 0xC1A1)
        game.advance(input: .init(deployClaw: true))
        for _ in 0..<10 { game.advance(input: .init()) }
        let nextHead = Vector2(x: game.player.position.x, y: game.claw.headY + 700 * GameSimulation.fixedTimeStep)
        game._testInsertEnemy(definitionID: "needleScout", at: nextHead, health: 20)
        game._testInsertProjectile(owner: .enemy, kind: .hostile, at: nextHead, velocity: .zero)
        let enemyID = try XCTUnwrap(game.enemies.last?.id)
        let projectileID = try XCTUnwrap(game.projectiles.last?.id)

        game.advance(input: .init())

        XCTAssertEqual(try XCTUnwrap(game.enemies.first { $0.id == enemyID }).health, 20, accuracy: 0.001)
        XCTAssertTrue(game.projectiles.contains { $0.id == projectileID })
    }

    func testUncapturedPickupLeavesAtTopOfArena() throws {
        var game = try GameSimulation(catalog: catalog(), seed: 0xD20F)
        game._testInsertPickup(.weapon, at: .init(x: 500, y: Arena.maxY + 29))

        game.advance(input: .init())

        XCTAssertTrue(game.pickups.isEmpty)
    }

    func testEnemyScoreUsesComboAndDifficultyMultipliers() throws {
        let content = try catalog()
        let definition = try XCTUnwrap(content.enemies["needleScout"])
        var pilot = try GameSimulation(catalog: content, difficulty: .pilot, seed: 142)
        pilot._testInsertEnemy(definitionID: definition.id, at: .init(x: 600, y: 400), health: 1)
        pilot._testInsertProjectile(owner: .player, kind: .primary, at: .init(x: 600, y: 400))
        pilot.advance(input: .init())
        let firstPilotAward = Int((Double(definition.score) * 1.05).rounded())
        XCTAssertEqual(pilot.combo, 1)
        XCTAssertEqual(pilot.score, firstPilotAward)

        pilot._testInsertEnemy(definitionID: definition.id, at: .init(x: 800, y: 400), health: 1)
        pilot._testInsertProjectile(owner: .player, kind: .primary, at: .init(x: 800, y: 400))
        pilot.advance(input: .init())
        XCTAssertEqual(pilot.combo, 2)
        XCTAssertEqual(pilot.score, firstPilotAward + Int((Double(definition.score) * 1.10).rounded()))

        var ace = try GameSimulation(catalog: content, difficulty: .ace, seed: 143)
        ace._testInsertEnemy(definitionID: definition.id, at: .init(x: 700, y: 400), health: 1)
        ace._testInsertProjectile(owner: .player, kind: .primary, at: .init(x: 700, y: 400))
        ace.advance(input: .init())
        XCTAssertEqual(ace.score, Int((Double(definition.score) * 1.05 * Difficulty.ace.scoreMultiplier).rounded()))
    }

    func testNoHitWaveClearAwardsBonusAndDamageSuppressesIt() throws {
        let content = try catalog()
        var clean = try GameSimulation(catalog: content, difficulty: .pilot, seed: 0xB0_1A)
        var damaged = try GameSimulation(catalog: content, difficulty: .pilot, seed: 0xB0_1A)
        damaged._testInflictDamage(1)

        let cleanEvents = try clearCurrentWave(&clean)
        let damagedEvents = try clearCurrentWave(&damaged)

        XCTAssertTrue(cleanEvents.contains(.waveCompleted(1)))
        XCTAssertTrue(damagedEvents.contains(.waveCompleted(1)))
        XCTAssertEqual(clean.currentWave, 2)
        XCTAssertEqual(damaged.currentWave, 2)
        XCTAssertEqual(clean.score - damaged.score, 1_000)
    }

    func testUnbankedWaveScoreIsDiscardedWhenCheckpointIsRestored() throws {
        let start = Checkpoint(campaignSeed: 0xBA_4C, bankedScore: 2_500)
        var game = try GameSimulation(catalog: catalog(), difficulty: .pilot, checkpoint: start)

        _ = try clearCurrentWave(&game)
        XCTAssertGreaterThan(game.score, start.bankedScore)
        XCTAssertEqual(game.bankedScore, start.bankedScore)
        XCTAssertEqual(game.checkpoint, start)

        game.restoreCheckpoint()
        XCTAssertEqual(game.currentWave, 1)
        XCTAssertEqual(game.score, start.bankedScore)
        XCTAssertEqual(game.bankedScore, start.bankedScore)
    }

    func testCheckpointWaveBanksScoreAndCarriesLoadout() throws {
        let start = Checkpoint(
            nextWave: 5,
            campaignSeed: 0xC4_5E,
            bankedScore: 4_000,
            inventory: .init(missiles: 6, bombs: 4),
            weaponTier: .triple
        )
        var game = try GameSimulation(catalog: catalog(), difficulty: .pilot, checkpoint: start)

        let events = try clearCurrentWave(&game)

        XCTAssertEqual(game.currentWave, 6)
        XCTAssertEqual(game.checkpoint.nextWave, 6)
        XCTAssertEqual(game.checkpoint.bankedScore, game.score)
        XCTAssertEqual(game.bankedScore, game.score)
        XCTAssertEqual(game.checkpoint.inventory, game.player.inventory)
        XCTAssertEqual(game.checkpoint.weaponTier, game.player.weaponTier)
        XCTAssertTrue(events.contains { event in
            if case .checkpoint(let checkpoint) = event { checkpoint == game.checkpoint }
            else { false }
        })
    }

    func testCollisionResolutionUsesStableEntityOrder() throws {
        var game = try GameSimulation(catalog: catalog(), seed: 15)
        game._testInsertEnemy(definitionID: "needleScout", at: .init(x: 720, y: 400), health: 1)
        game._testInsertEnemy(definitionID: "needleScout", at: .init(x: 720, y: 400), health: 1)
        game._testInsertProjectile(owner: .player, kind: .primary, at: .init(x: 720, y: 400))
        game.advance(input: .init())
        XCTAssertEqual(game.enemies.count, 1)
        XCTAssertEqual(game.combo, 1)
    }

    func testAxisAlignedBoxCollisionUsesItsActualEdges() {
        let box = AxisAlignedBox(center: .init(x: 100, y: 100), width: 80, height: 20)
        XCTAssertTrue(box.intersects(Circle(center: .init(x: 142, y: 100), radius: 3)))
        XCTAssertFalse(box.intersects(Circle(center: .init(x: 100, y: 114), radius: 3)))
        XCTAssertTrue(box.intersects(.init(center: .init(x: 139, y: 109), width: 4, height: 4)))
        XCTAssertFalse(box.intersects(.init(center: .init(x: 145, y: 115), width: 4, height: 4)))
    }

    func testContentValidationRejectsInvalidEnemyHitboxes() throws {
        var content = try catalog()
        var enemy = try XCTUnwrap(content.enemies["needleScout"])
        enemy.collisionShape = .box(width: -20, height: 40)
        content.enemies[enemy.id] = enemy
        XCTAssertThrowsError(try ContentValidator.validate(content)) { error in
            XCTAssertTrue(String(describing: error).contains("invalid collision shape"))
        }
    }

    func testContentValidationRejectsDuplicateIdentifiersWithoutTrapping() throws {
        let content = try catalog()
        let enemies = Array(content.enemies.values)
        let bosses = Array(content.bosses.values)
        let duplicateEnemies = ContentCatalog(enemies: enemies + [try XCTUnwrap(enemies.first)], waves: content.waves, bosses: bosses)
        let duplicateBosses = ContentCatalog(enemies: enemies, waves: content.waves, bosses: bosses + [try XCTUnwrap(bosses.first)])

        XCTAssertThrowsError(try ContentValidator.validate(duplicateEnemies)) { error in
            XCTAssertTrue(String(describing: error).contains("Enemy identifiers must be unique"))
        }
        XCTAssertThrowsError(try ContentValidator.validate(duplicateBosses)) { error in
            XCTAssertTrue(String(describing: error).contains("Boss identifiers must be unique"))
        }
    }

    func testContentValidationRejectsNonFiniteGameplayBounds() throws {
        let content = try catalog()
        var enemies = Array(content.enemies.values)
        enemies[0].health = .infinity
        enemies[1].collisionShape = .box(width: .infinity, height: 20)
        var bosses = Array(content.bosses.values)
        bosses[0].collisionRadius = .infinity
        bosses[1].phases[1].healthFraction = .nan

        XCTAssertThrowsError(try ContentValidator.validate(ContentCatalog(enemies: enemies, waves: content.waves, bosses: bosses)))
    }

    func testContentValidationRejectsOverflowingSchedulesWeightsAndScores() throws {
        var scheduleContent = try catalog()
        var wave = scheduleContent.waves[0]
        var group = try XCTUnwrap(wave.spawnGroups.first)
        group.startTick = Int.max
        group.intervalTicks = Int.max
        group.count = 40
        wave.spawnGroups[0] = group
        scheduleContent.waves[0] = wave
        XCTAssertThrowsError(try ContentValidator.validate(scheduleContent)) { error in
            XCTAssertTrue(String(describing: error).contains("unbounded schedule"))
        }

        var weightContent = try catalog()
        var weightedWave = weightContent.waves[0]
        weightedWave.dropTable[0].weight = Int.max
        weightedWave.dropTable[1].weight = Int.max
        weightContent.waves[0] = weightedWave
        XCTAssertThrowsError(try ContentValidator.validate(weightContent)) { error in
            XCTAssertTrue(String(describing: error).contains("drop weights overflow"))
        }

        var scoreContent = try catalog()
        var enemy = try XCTUnwrap(scoreContent.enemies["needleScout"])
        enemy.score = Int.max
        scoreContent.enemies[enemy.id] = enemy
        XCTAssertThrowsError(try ContentValidator.validate(scoreContent))
    }

    func testScoreAwardsSaturateAtMaximumInteger() throws {
        let checkpoint = Checkpoint(campaignSeed: 0x5A7, bankedScore: Int.max)
        var game = try GameSimulation(catalog: catalog(), checkpoint: checkpoint)
        game._testInsertEnemy(definitionID: "needleScout", at: .init(x: 720, y: 400), health: 1)
        game._testInsertProjectile(owner: .player, kind: .primary, at: .init(x: 720, y: 400))

        game.advance(input: .init())

        XCTAssertEqual(game.score, Int.max)
    }

    func testPauseStopsSimulationTick() throws {
        var game = try GameSimulation(catalog: catalog(), seed: 16)
        game.advance(input: .init(pause: true))
        XCTAssertTrue(game.paused)
        let tick = game.tick
        for _ in 0..<30 { game.advance(input: .init()) }
        XCTAssertEqual(game.tick, tick)
        game.advance(input: .init(pause: true))
        XCTAssertFalse(game.paused)
    }

    func testScoreTopTenAndTieOrdering() {
        var save = SaveData()
        let base = Date(timeIntervalSince1970: 1_000)
        for index in 0..<12 { save.record(.init(score: index * 100, wave: index, completed: false, date: base.addingTimeInterval(Double(index))), difficulty: .pilot) }
        XCTAssertEqual(save.scores[.pilot]?.count, 10)
        XCTAssertEqual(save.scores[.pilot]?.first?.score, 1_100)
        XCTAssertEqual(save.scores[.pilot]?.last?.score, 200)
    }

    func testSaveMigrationAddsVersionTwoDefaults() throws {
        let legacy = Data("{\"schemaVersion\":1,\"campaigns\":{},\"scores\":{}}".utf8)
        let migrated = try SaveMigrator.decodeAndMigrate(legacy)
        XCTAssertEqual(migrated.schemaVersion, 2)
        XCTAssertEqual(migrated.scores[.rookie], [])
        XCTAssertEqual(migrated.scores[.pilot], [])
        XCTAssertEqual(migrated.scores[.ace], [])
    }

    func testSimulationAndSaveMigrationRejectInvalidProgressBounds() throws {
        let content = try catalog()
        var negativeInventory = Inventory()
        negativeInventory.missiles = -1
        let invalidCheckpoints = [
            Checkpoint(nextWave: 0, campaignSeed: 1),
            Checkpoint(nextWave: 100, campaignSeed: 1),
            Checkpoint(campaignSeed: 1, bankedScore: -1),
            Checkpoint(campaignSeed: 1, inventory: negativeInventory),
            Checkpoint(campaignSeed: 1, inventory: .init(missiles: Inventory.maximumMissiles + 1, bombs: 0)),
            Checkpoint(campaignSeed: 1, inventory: .init(missiles: 0, bombs: Inventory.maximumBombs + 1)),
        ]

        for checkpoint in invalidCheckpoints {
            XCTAssertThrowsError(try GameSimulation(catalog: content, checkpoint: checkpoint))
            let save = SaveData(campaigns: [.pilot: CampaignSlot(checkpoint: checkpoint)])
            XCTAssertThrowsError(try SaveMigrator.decodeAndMigrate(JSONEncoder().encode(save)))
        }

        let prematurelyCompleted = SaveData(campaigns: [
            .pilot: CampaignSlot(checkpoint: .init(nextWave: 50, campaignSeed: 1), completed: true),
        ])
        XCTAssertThrowsError(try SaveMigrator.decodeAndMigrate(JSONEncoder().encode(prematurelyCompleted)))

        let nonCheckpointProgress = SaveData(campaigns: [
            .pilot: CampaignSlot(checkpoint: .init(nextWave: 2, campaignSeed: 1)),
        ])
        XCTAssertThrowsError(try SaveMigrator.decodeAndMigrate(JSONEncoder().encode(nonCheckpointProgress)))
        XCTAssertNoThrow(try GameSimulation(catalog: content, checkpoint: .init(nextWave: 2, campaignSeed: 1)), "test harnesses may still start any playable wave")

        let invalidScores = SaveData(scores: [
            .pilot: [HighScore(score: -1, wave: 5, completed: false)],
            .ace: [HighScore(score: 10, wave: 98, completed: true)],
        ])
        XCTAssertThrowsError(try SaveMigrator.decodeAndMigrate(JSONEncoder().encode(invalidScores)))

        let duplicateID = UUID()
        let duplicateScoreIDs = SaveData(scores: [
            .pilot: [
                HighScore(id: duplicateID, score: 100, wave: 2, completed: false),
                HighScore(id: duplicateID, score: 50, wave: 1, completed: false),
            ],
        ])
        XCTAssertThrowsError(try SaveMigrator.decodeAndMigrate(JSONEncoder().encode(duplicateScoreIDs)))
    }

    func testFutureSaveIsRejected() {
        let future = Data("{\"schemaVersion\":999}".utf8)
        XCTAssertThrowsError(try SaveMigrator.decodeAndMigrate(future)) { error in
            XCTAssertEqual(error as? SaveMigrationError, .unsupportedFutureSchema(999))
        }
    }

    func testMalformedSaveContainersAndUnknownDifficultyKeysAreRejected() {
        let malformedCampaigns = Data("{\"schemaVersion\":2,\"campaigns\":\"lost\",\"scores\":{}}".utf8)
        XCTAssertThrowsError(try SaveMigrator.decodeAndMigrate(malformedCampaigns))

        let unknownCampaign = Data("""
        {
          "schemaVersion": 2,
          "campaigns": {
            "nightmare": {
              "checkpoint": {
                "nextWave": 1,
                "campaignSeed": 1,
                "bankedScore": 0,
                "inventory": { "missiles": 3, "bombs": 2 },
                "weaponTier": 1
              },
              "completed": false
            }
          },
          "scores": {}
        }
        """.utf8)
        XCTAssertThrowsError(try SaveMigrator.decodeAndMigrate(unknownCampaign))

        let unknownScores = Data("{\"schemaVersion\":2,\"campaigns\":{},\"scores\":{\"nightmare\":[]}}".utf8)
        XCTAssertThrowsError(try SaveMigrator.decodeAndMigrate(unknownScores))

        let invalidSchema = Data("{\"schemaVersion\":0,\"campaigns\":{},\"scores\":{}}".utf8)
        XCTAssertThrowsError(try SaveMigrator.decodeAndMigrate(invalidSchema)) { error in
            XCTAssertEqual(error as? SaveMigrationError, .invalidSchema(0))
        }

        let invalidProfile = Data("{\"schemaVersion\":2,\"campaigns\":{},\"scores\":{},\"lastUsedInputProfile\":\"flightStick\"}".utf8)
        XCTAssertThrowsError(try SaveMigrator.decodeAndMigrate(invalidProfile)) { error in
            XCTAssertEqual(error as? ProgressValidationError, .invalidInputProfile("flightStick"))
        }
    }

    private func clearCurrentWave(_ game: inout GameSimulation, tickLimit: Int = 5_000) throws -> [GameEvent] {
        let startingWave = game.currentWave
        var events: [GameEvent] = []
        for _ in 0..<tickLimit {
            game._testClearHostileProjectiles()
            for enemy in game.enemies {
                game._testInsertProjectile(
                    owner: .player,
                    kind: .primary,
                    at: enemy.position,
                    damage: 1_000_000
                )
            }
            game.advance(input: .init(pointerTargetX: Arena.minX + 28))
            let drained = game.drainEvents()
            events.append(contentsOf: drained)
            if drained.contains(.waveCompleted(startingWave)) { return events }
            if game.status == .destroyed { XCTFail("wave-clear fixture destroyed the player") }
        }
        XCTFail("wave-clear fixture did not complete wave \(startingWave)")
        return events
    }
}
