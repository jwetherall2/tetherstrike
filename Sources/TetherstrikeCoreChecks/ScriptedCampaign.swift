import Foundation
@_spi(Testing) import TetherstrikeCore

struct CampaignVerificationReport {
    var difficulty: Difficulty
    var finalWave: Int
    var completed: Bool
    var ticks: Int
    var deaths: Int
    var checkpoints: Int
    var bossPhases: [String: Set<Int>]
}

func verifyScriptedCampaign(
    catalog: ContentCatalog,
    difficulty: Difficulty,
    startingAt startWave: Int = 1,
    through targetWave: Int,
    startingLoadout suppliedLoadout: Checkpoint? = nil,
    usesPointerMovement: Bool = false,
    tickLimit: Int = 120_000
) throws -> CampaignVerificationReport {
    let startingLoadout = suppliedLoadout ?? Checkpoint(
        nextWave: startWave,
        campaignSeed: 0xCAFE_BABE ^ UInt64(startWave),
        inventory: .init(missiles: 9, bombs: 5),
        weaponTier: .quad
    )
    guard startingLoadout.nextWave == startWave else {
        throw CheckFailure(description: "scripted campaign loadout starts at wave \(startingLoadout.nextWave), expected \(startWave)")
    }
    var game = try GameSimulation(catalog: catalog, difficulty: difficulty, checkpoint: startingLoadout)
    var totalTicks = 0
    var deaths = 0
    var checkpoints = 0
    var bossPhases: [String: Set<Int>] = [:]
    var priorCheckpointWave = startWave
    var retryVariant = 0
    var targetEnemyID: EntityID?
    let maxTicks = tickLimit

    while totalTicks < maxTicks {
        if game.status == .completed { return .init(difficulty: difficulty, finalWave: 99, completed: true, ticks: totalTicks, deaths: deaths, checkpoints: checkpoints, bossPhases: bossPhases) }
        if game.currentWave > targetWave { return .init(difficulty: difficulty, finalWave: game.currentWave, completed: false, ticks: totalTicks, deaths: deaths, checkpoints: checkpoints, bossPhases: bossPhases) }
        if game.status == .destroyed {
            deaths += 1
            retryVariant += 1
            if deaths > 500 {
                throw CheckFailure(description: "scripted pilot exceeded 500 legitimate checkpoint retries at wave \(game.currentWave) from checkpoint \(game.checkpoint.nextWave)")
            }
            game.restoreCheckpoint()
            continue
        }

        let snapshot = game.snapshot()
        if targetEnemyID.flatMap({ id in snapshot.enemies.first(where: { $0.id == id }) }) == nil {
            targetEnemyID = snapshot.enemies.min(by: { $0.position.y < $1.position.y })?.id
        }
        var targetX = targetEnemyID.flatMap { id in snapshot.enemies.first(where: { $0.id == id })?.position.x } ?? 720

        if let pickup = snapshot.pickups.min(by: { $0.position.y < $1.position.y }), pickup.position.y < Arena.maxY - 60 {
            targetX = pickup.position.x
        }

        let hostile = snapshot.projectiles.filter { $0.owner == .enemy }
        targetX = safestReachableX(
            snapshot: snapshot,
            preferredX: targetX,
            retryVariant: retryVariant,
            movesDirectly: usesPointerMovement
        )
        let delta = targetX - snapshot.player.position.x
        let axis = abs(delta) < 7 ? 0 : (delta > 0 ? 1.0 : -1.0)
        let canClaw = !snapshot.claw.isActive && snapshot.pickups.contains { abs($0.position.x - snapshot.player.position.x) < 28 && $0.position.y > snapshot.player.position.y + 45 }
        let bossActive = snapshot.hud.bossHealthFraction != nil
        let hostileCount = hostile.count
        let priorityTargetActive = bossActive || snapshot.enemies.contains(where: \.isMiniBoss)
        let useMissile = snapshot.hud.missiles > 0 && priorityTargetActive && totalTicks.isMultiple(of: 75)
        let useBomb = snapshot.hud.bombs > 0 && (hostileCount >= 10 || snapshot.hud.shield < 65 || (bossActive && snapshot.hud.bossHealthFraction ?? 1 < 0.45)) && totalTicks.isMultiple(of: 31)
        game.advance(input: .init(
            moveAxis: usesPointerMovement ? 0 : axis,
            pointerTargetX: usesPointerMovement ? targetX : nil,
            isFiring: true,
            deployClaw: canClaw,
            launchMissile: useMissile,
            detonateBomb: useBomb
        ))
        totalTicks += 1
        for event in game.drainEvents() {
            if case .bossPhaseChanged(let id, let phase) = event {
                bossPhases[id, default: []].insert(phase)
            }
        }

        if game.checkpoint.nextWave != priorCheckpointWave {
            checkpoints += 1
            priorCheckpointWave = game.checkpoint.nextWave
            retryVariant = 0
        }
    }
    let final = game.snapshot()
    let sample = final.enemies.prefix(8).map {
        "\($0.id):\($0.definitionID)@\(Int($0.position.x)),\(Int($0.position.y)) hp=\($0.health)"
    }.joined(separator: ";")
    throw CheckFailure(description: "scripted pilot timed out at wave \(game.currentWave) after \(totalTicks) ticks; waveTick=\(game.waveTick), deaths=\(deaths), enemies=\(final.enemies.count), projectiles=\(final.projectiles.count), shield=\(final.player.shield), playerX=\(final.player.position.x), enemySample=\(sample)")
}

func verifyContinuousCampaign(catalog: ContentCatalog, difficulty: Difficulty) throws -> CampaignVerificationReport {
    let startingLoadout = Checkpoint(campaignSeed: 0x5445_5448_4552 ^ UInt64(difficulty.scoreMultiplier * 100))
    return try verifyScriptedCampaign(
        catalog: catalog,
        difficulty: difficulty,
        through: 99,
        startingLoadout: startingLoadout,
        usesPointerMovement: true,
        tickLimit: 100_000
    )
}

func verifyEveryWave(catalog: ContentCatalog, difficulty: Difficulty) throws -> CampaignVerificationReport {
    var aggregate = CampaignVerificationReport(difficulty: difficulty, finalWave: 1, completed: false, ticks: 0, deaths: 0, checkpoints: 0, bossPhases: [:])
    for wave in 1...99 {
        let report = try verifyScriptedCampaign(catalog: catalog, difficulty: difficulty, startingAt: wave, through: wave)
        aggregate.finalWave = wave
        aggregate.completed = report.completed
        aggregate.ticks += report.ticks
        aggregate.deaths += report.deaths
        aggregate.checkpoints += report.checkpoints
        for (id, phases) in report.bossPhases { aggregate.bossPhases[id, default: []].formUnion(phases) }
    }
    return aggregate
}

func verifyProjectileStress(catalog: ContentCatalog, projectileCount: Int = 250, ticks: Int = 600) throws -> (averageMilliseconds: Double, maximumMilliseconds: Double) {
    var game = try GameSimulation(catalog: catalog, difficulty: .ace, seed: 0x5354_5245_5353)
    for index in 0..<projectileCount {
        let x = Arena.minX + 40 + Double(index % 20) * 46
        let y = 260 + Double((index / 20) % 13) * 42
        game._testInsertProjectile(owner: .enemy, kind: .hostile, at: .init(x: x, y: y), velocity: .zero, damage: 0)
    }
    guard game.projectiles.count == projectileCount else { throw CheckFailure(description: "stress fixture did not create \(projectileCount) projectiles") }
    var total = 0.0
    var maximum = 0.0
    for _ in 0..<ticks {
        let start = Date.timeIntervalSinceReferenceDate
        game.advance(input: .init(moveAxis: -1))
        _ = game.drainEvents()
        if game.projectiles.count < projectileCount { throw CheckFailure(description: "stress fixture dropped authoritative projectiles") }
        let elapsed = (Date.timeIntervalSinceReferenceDate - start) * 1_000
        total += elapsed
        maximum = max(maximum, elapsed)
    }
    return (total / Double(ticks), maximum)
}

private func safestReachableX(snapshot: GameSnapshot, preferredX: Double, retryVariant: Int, movesDirectly: Bool = false) -> Double {
    let playerX = snapshot.player.position.x
    let hostile = snapshot.projectiles.filter {
        $0.owner == .enemy && (!movesDirectly || abs($0.position.y - Arena.playerY) < 60)
    }
    let clampedPreferredX = min(max(preferredX, Arena.minX + 35), Arena.maxX - 35)
    let candidates = [clampedPreferredX] + stride(from: Arena.minX + 35, through: Arena.maxX - 35, by: 55).map { $0 }
    var bestX = min(max(preferredX, Arena.minX + 35), Arena.maxX - 35)
    var bestScore = Double.greatestFiniteMagnitude
    for candidate in candidates {
        var score = abs(candidate - preferredX) * 0.012 + abs(candidate - playerX) * 0.002
        for projectile in hostile {
            if movesDirectly {
                let predicted = projectile.position + projectile.velocity * (GameSimulation.fixedTimeStep * 2)
                let separation = sqrt(Vector2(x: predicted.x - candidate, y: predicted.y - Arena.playerY).magnitudeSquared)
                if separation < 40 {
                    score += (40 - separation) * (40 - separation) * 16
                }
                continue
            }
            let crossingTime = (Arena.playerY - projectile.position.y) / projectile.velocity.y
            guard crossingTime >= 0, crossingTime <= 2.2 else { continue }
            let impactX = projectile.position.x + projectile.velocity.x * crossingTime
            let travel = min(abs(candidate - playerX), 500 * crossingTime)
            let reachableX = movesDirectly ? candidate : playerX + (candidate >= playerX ? travel : -travel)
            let separation = abs(impactX - reachableX)
            if separation < 100 {
                let urgency = max(0.15, 2.3 - crossingTime)
                score += (100 - separation) * (100 - separation) * urgency
            }
        }
        if retryVariant.isMultiple(of: 2) { score += candidate * 0.000_01 } else { score += (Arena.maxX - candidate) * 0.000_01 }
        if score < bestScore { bestScore = score; bestX = candidate }
    }
    return bestX
}
