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

func verifyScriptedCampaign(catalog: ContentCatalog, difficulty: Difficulty, startingAt startWave: Int = 1, through targetWave: Int, tickLimit: Int = 120_000) throws -> CampaignVerificationReport {
    let startingLoadout = Checkpoint(nextWave: startWave, campaignSeed: 0xCAFE_BABE ^ UInt64(startWave), inventory: .init(missiles: 9, bombs: 5), weaponTier: .quad)
    var game = try GameSimulation(catalog: catalog, difficulty: difficulty, checkpoint: startingLoadout)
    var totalTicks = 0
    var deaths = 0
    var checkpoints = 0
    var bossPhases: [String: Set<Int>] = [:]
    var priorCheckpointWave = startWave
    var retryVariant = 0
    let maxTicks = tickLimit

    while totalTicks < maxTicks {
        if game.status == .completed { return .init(difficulty: difficulty, finalWave: 99, completed: true, ticks: totalTicks, deaths: deaths, checkpoints: checkpoints, bossPhases: bossPhases) }
        if game.currentWave > targetWave { return .init(difficulty: difficulty, finalWave: game.currentWave, completed: false, ticks: totalTicks, deaths: deaths, checkpoints: checkpoints, bossPhases: bossPhases) }
        if game.status == .destroyed {
            deaths += 1
            retryVariant += 1
            if deaths > 500 { throw CheckFailure(description: "scripted pilot exceeded 500 legitimate checkpoint retries") }
            game.restoreCheckpoint()
            continue
        }

        let snapshot = game.snapshot()
        var targetX = snapshot.enemies.min(by: { $0.position.y < $1.position.y })?.position.x ?? 720

        if let pickup = snapshot.pickups.min(by: { $0.position.y < $1.position.y }), pickup.position.y < Arena.maxY - 60 {
            targetX = pickup.position.x
        }

        let hostile = snapshot.projectiles.filter { $0.owner == .enemy }
        targetX = safestReachableX(snapshot: snapshot, preferredX: targetX, retryVariant: retryVariant)
        let delta = targetX - snapshot.player.position.x
        let axis = abs(delta) < 7 ? 0 : (delta > 0 ? 1.0 : -1.0)
        let canClaw = !snapshot.claw.isActive && snapshot.pickups.contains { abs($0.position.x - snapshot.player.position.x) < 28 && $0.position.y > snapshot.player.position.y + 45 }
        let bossActive = snapshot.hud.bossHealthFraction != nil
        let hostileCount = hostile.count
        let useMissile = snapshot.hud.missiles > 0 && !snapshot.enemies.isEmpty && totalTicks.isMultiple(of: 75)
        let useBomb = snapshot.hud.bombs > 0 && (hostileCount >= 16 || snapshot.hud.shield < 38 || (bossActive && snapshot.hud.bossHealthFraction ?? 1 < 0.45)) && totalTicks.isMultiple(of: 31)
        game.advance(input: .init(moveAxis: axis, isFiring: true, deployClaw: canClaw, launchMissile: useMissile, detonateBomb: useBomb))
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
    let sample: String
    if let enemy = final.enemies.first {
        sample = "\(enemy.definitionID)@\(enemy.position.x),\(enemy.position.y) hp=\(enemy.health)"
    } else { sample = "none" }
    throw CheckFailure(description: "scripted pilot timed out at wave \(game.currentWave) after \(totalTicks) ticks; waveTick=\(game.waveTick), deaths=\(deaths), enemies=\(final.enemies.count), projectiles=\(final.projectiles.count), shield=\(final.player.shield), playerX=\(final.player.position.x), enemySample=\(sample)")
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

private func safestReachableX(snapshot: GameSnapshot, preferredX: Double, retryVariant: Int) -> Double {
    let playerX = snapshot.player.position.x
    let hostile = snapshot.projectiles.filter { $0.owner == .enemy && $0.velocity.y < -1 && $0.position.y > Arena.playerY - 20 }
    let candidates = stride(from: Arena.minX + 35, through: Arena.maxX - 35, by: 55).map { $0 }
    var bestX = min(max(preferredX, Arena.minX + 35), Arena.maxX - 35)
    var bestScore = Double.greatestFiniteMagnitude
    for candidate in candidates {
        var score = abs(candidate - preferredX) * 0.012 + abs(candidate - playerX) * 0.002
        for projectile in hostile {
            let crossingTime = (Arena.playerY - projectile.position.y) / projectile.velocity.y
            guard crossingTime >= 0, crossingTime <= 2.2 else { continue }
            let impactX = projectile.position.x + projectile.velocity.x * crossingTime
            let travel = min(abs(candidate - playerX), 500 * crossingTime)
            let reachableX = playerX + (candidate >= playerX ? travel : -travel)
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
