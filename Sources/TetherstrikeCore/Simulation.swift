import Foundation

public typealias EntityID = Int

public struct PlayerState: Codable, Equatable, Sendable {
    public var position: Vector2
    public var shield: Double
    public var weaponTier: WeaponTier
    public var inventory: Inventory
    public var lastHitTick: Int?
    public var alive: Bool

    public init(
        position: Vector2 = .init(x: (Arena.minX + Arena.maxX) / 2, y: Arena.playerY),
        shield: Double = 100,
        weaponTier: WeaponTier = .single,
        inventory: Inventory = .init(),
        lastHitTick: Int? = nil,
        alive: Bool = true
    ) {
        self.position = position
        self.shield = shield.isFinite ? min(max(shield, 0), 100) : 100
        self.weaponTier = weaponTier
        self.inventory = inventory
        self.lastHitTick = lastHitTick
        self.alive = alive
    }
}

public struct EnemyState: Codable, Equatable, Sendable, Identifiable {
    public var id: EntityID
    public var definitionID: String
    public var presentationID: String
    public var isMiniBoss: Bool
    public var position: Vector2
    public var health: Double
    public var maxHealth: Double
    public var spawnTick: Int
    public var path: String
    public var pattern: String
    public var formationIndex: Int
    public var bossID: String?
    public var bossPhase: Int
}

public struct ProjectileState: Codable, Equatable, Sendable, Identifiable {
    public var id: EntityID
    public var owner: ProjectileOwner
    public var kind: ProjectileKind
    public var spawnTick: Int
    public var position: Vector2
    public var velocity: Vector2
    public var radius: Double
    public var damage: Double
    public var targetID: EntityID?
}

public struct PickupState: Codable, Equatable, Sendable, Identifiable {
    public var id: EntityID
    public var kind: PickupKind
    public var position: Vector2
}

public enum ClawPhase: String, Codable, Sendable { case idle, extending, retracting }

public struct ClawState: Codable, Equatable, Sendable {
    public var phase: ClawPhase
    public var headY: Double
    public var capturedKind: PickupKind?
    public init(phase: ClawPhase = .idle, headY: Double = Arena.playerY, capturedKind: PickupKind? = nil) {
        self.phase = phase; self.headY = headY; self.capturedKind = capturedKind
    }
    public var isActive: Bool { phase != .idle }
}

public struct HUDSnapshot: Codable, Equatable, Sendable {
    public var shield: Double
    public var weaponTier: WeaponTier
    public var missiles: Int
    public var bombs: Int
    public var score: Int
    public var bankedScore: Int
    public var combo: Int
    public var wave: Int
    public var difficulty: Difficulty
    public var bossHealthFraction: Double?
}

public struct GameSnapshot: Codable, Equatable, Sendable {
    public var tick: Int
    public var player: PlayerState
    public var enemies: [EnemyState]
    public var projectiles: [ProjectileState]
    public var pickups: [PickupState]
    public var claw: ClawState
    public var hud: HUDSnapshot
    public var paused: Bool
    public var campaignCompleted: Bool
}

public enum GameEvent: Equatable, Sendable {
    case primaryFired(tier: WeaponTier)
    case missileFired
    case bombDetonated
    case clawExtended
    case clawCaptured(PickupKind)
    case shieldHit(amount: Double)
    case shieldRechargeStarted
    case enemyFired(id: EntityID, presentationID: String)
    case enemyDestroyed(id: EntityID, presentationID: String)
    case bossPhaseChanged(id: String, phase: Int)
    case pickupSpawned(PickupKind)
    case pickupCollected(PickupKind)
    case waveCompleted(Int)
    case checkpoint(Checkpoint)
    case playerDestroyed
    case blockRestored(Checkpoint)
    case campaignCompleted(score: Int)
    case pauseChanged(Bool)
}

public enum SimulationStatus: Equatable, Sendable {
    case playing, destroyed, completed
}

public struct GameSimulation: Sendable {
    public static let ticksPerSecond = 60
    public static let fixedTimeStep = 1.0 / Double(ticksPerSecond)
    public static let damageGateTicks = 30
    public static let enemyProjectileLifetimeTicks = 8 * ticksPerSecond

    public private(set) var tick = 0
    public private(set) var waveTick = 0
    public private(set) var currentWave: Int
    public private(set) var difficulty: Difficulty
    public private(set) var player: PlayerState
    public private(set) var enemies: [EnemyState] = []
    public private(set) var projectiles: [ProjectileState] = []
    public private(set) var pickups: [PickupState] = []
    public private(set) var claw = ClawState()
    public private(set) var score: Int
    public private(set) var bankedScore: Int
    public private(set) var combo = 0
    public private(set) var paused = false
    public private(set) var status: SimulationStatus = .playing
    public private(set) var checkpoint: Checkpoint

    private let catalog: ContentCatalog
    private var rng: SeededGenerator
    private var nextEntityID = 1
    private var spawnedCounts: [Int: Int] = [:]
    private var bossSpawned = false
    private var lastPrimaryTick = -10_000
    private var lastMissileInput = false
    private var lastBombInput = false
    private var lastClawInput = false
    private var lastPauseInput = false
    private var waveTookDamage = false
    private var rechargingLastTick = false
    private var pendingEvents: [GameEvent] = []
    private var removedProjectileIDs: [EntityID] = []
    private var destroyedEnemyScratch: [EnemyState] = []

    public init(catalog: ContentCatalog, difficulty: Difficulty = .pilot, seed: UInt64 = 0x544554484552, checkpoint: Checkpoint? = nil) throws {
        try ContentValidator.validate(catalog)
        self.catalog = catalog
        self.difficulty = difficulty
        let initial = checkpoint ?? Checkpoint(campaignSeed: seed)
        guard initial.isWithinGameplayBounds else { throw ProgressValidationError.invalidCampaign(difficulty) }
        self.checkpoint = initial
        self.currentWave = initial.nextWave
        self.score = initial.bankedScore
        self.bankedScore = initial.bankedScore
        self.player = PlayerState(weaponTier: initial.weaponTier, inventory: initial.inventory)
        self.rng = SeededGenerator(seed: initial.campaignSeed ^ UInt64(initial.nextWave))
    }

    public var currentDefinition: WaveDefinition { catalog.waves[currentWave - 1] }

    public mutating func advance(input: InputFrame) {
        handlePause(input)
        guard !paused, status == .playing else { return }
        tick += 1
        waveTick += 1

        movePlayer(axis: input.moveAxis, pointerTargetX: input.pointerTargetX)
        updateShield()
        updateClaw(input: input)
        updateWeapons(input: input)
        spawnScheduledContent()
        updateEnemies()
        updateProjectiles()
        updatePickups()
        resolveCollisions()
        removeOffscreenEntities()
        completeWaveIfNeeded()

        lastMissileInput = input.launchMissile
        lastBombInput = input.detonateBomb
        lastClawInput = input.deployClaw
    }

    @discardableResult
    public mutating func advance(realTime: TimeInterval, accumulator: inout TimeInterval, input: InputFrame, maxSteps: Int = 8) -> Int {
        if !accumulator.isFinite || accumulator < 0 { accumulator = 0 }
        let boundedRealTime = realTime.isFinite ? min(max(realTime, 0), 0.25) : 0
        accumulator += boundedRealTime
        var steps = 0
        while accumulator >= Self.fixedTimeStep && steps < maxSteps {
            advance(input: input)
            accumulator -= Self.fixedTimeStep
            steps += 1
        }
        if steps == maxSteps { accumulator = min(accumulator, Self.fixedTimeStep) }
        return steps
    }

    public mutating func drainEvents() -> [GameEvent] {
        defer { pendingEvents.removeAll(keepingCapacity: true) }
        return pendingEvents
    }

    public func snapshot() -> GameSnapshot {
        let boss = enemies.first { $0.bossID != nil }
        return GameSnapshot(
            tick: tick,
            player: player,
            enemies: enemies,
            projectiles: projectiles,
            pickups: pickups,
            claw: claw,
            hud: HUDSnapshot(
                shield: player.shield,
                weaponTier: player.weaponTier,
                missiles: player.inventory.missiles,
                bombs: player.inventory.bombs,
                score: score,
                bankedScore: bankedScore,
                combo: combo,
                wave: currentWave,
                difficulty: difficulty,
                bossHealthFraction: boss.map { max(0, $0.health / $0.maxHealth) }
            ),
            paused: paused,
            campaignCompleted: status == .completed
        )
    }

    public mutating func restoreCheckpoint() {
        tick = 0
        currentWave = checkpoint.nextWave
        score = checkpoint.bankedScore
        bankedScore = checkpoint.bankedScore
        player = PlayerState(weaponTier: checkpoint.weaponTier, inventory: checkpoint.inventory)
        rng = SeededGenerator(seed: checkpoint.campaignSeed ^ UInt64(checkpoint.nextWave))
        nextEntityID = 1
        lastPrimaryTick = -10_000
        lastMissileInput = false
        lastBombInput = false
        lastClawInput = false
        lastPauseInput = false
        rechargingLastTick = false
        resetWaveState()
        paused = false
        status = .playing
        pendingEvents.removeAll(keepingCapacity: true)
        pendingEvents.append(.blockRestored(checkpoint))
    }

    public mutating func setPaused(_ value: Bool) {
        guard paused != value else { return }
        paused = value
        pendingEvents.append(.pauseChanged(value))
    }

    private mutating func handlePause(_ input: InputFrame) {
        if input.pause && !lastPauseInput { setPaused(!paused) }
        lastPauseInput = input.pause
    }

    private mutating func movePlayer(axis: Double, pointerTargetX: Double?) {
        let minimumX = Arena.minX + 28
        let maximumX = Arena.maxX - 28
        if let pointerTargetX {
            player.position.x = min(max(pointerTargetX, minimumX), maximumX)
        } else {
            let speed = 500.0
            player.position.x = min(max(player.position.x + axis * speed * Self.fixedTimeStep, minimumX), maximumX)
        }
    }

    private mutating func updateShield() {
        guard player.alive, player.shield < 100, let lastHit = player.lastHitTick else { rechargingLastTick = false; return }
        let recharging = tick - lastHit >= 2 * Self.ticksPerSecond
        if recharging {
            if !rechargingLastTick { pendingEvents.append(.shieldRechargeStarted) }
            player.shield = min(100, player.shield + 12 * Self.fixedTimeStep)
        }
        rechargingLastTick = recharging
    }

    private mutating func updateClaw(input: InputFrame) {
        if input.deployClaw && !lastClawInput && claw.phase == .idle {
            claw.phase = .extending
            claw.headY = player.position.y + 28
            pendingEvents.append(.clawExtended)
        }
        switch claw.phase {
        case .idle: claw.headY = player.position.y
        case .extending:
            claw.headY += 700 * Self.fixedTimeStep
            if claw.headY >= Arena.maxY - 18 { claw.phase = .retracting }
        case .retracting:
            claw.headY -= 900 * Self.fixedTimeStep
            if claw.headY <= player.position.y + 22 {
                if let kind = claw.capturedKind { applyPickup(kind) }
                claw = ClawState(headY: player.position.y)
            }
        }
    }

    private mutating func updateWeapons(input: InputFrame) {
        let fireInterval: Int
        switch player.weaponTier { case .single: fireInterval = 12; case .twin: fireInterval = 10; case .triple: fireInterval = 8; case .quad: fireInterval = 7 }
        if input.isFiring && tick - lastPrimaryTick >= fireInterval {
            lastPrimaryTick = tick
            let offsets: [Double]
            switch player.weaponTier {
            case .single: offsets = [0]
            case .twin: offsets = [-14, 14]
            case .triple: offsets = [-18, 0, 18]
            case .quad: offsets = [-24, -8, 8, 24]
            }
            for (index, offset) in offsets.enumerated() {
                let horizontal = player.weaponTier >= .triple ? Double(index) - Double(offsets.count - 1) / 2 : 0
                projectiles.append(makeProjectile(owner: .player, kind: .primary, position: player.position + .init(x: offset, y: 28), velocity: .init(x: horizontal * 22, y: 820), radius: 5, damage: 1))
            }
            pendingEvents.append(.primaryFired(tier: player.weaponTier))
        }

        if input.launchMissile && !lastMissileInput && player.inventory.missiles > 0, let target = nearestEnemy(to: player.position) {
            player.inventory.missiles -= 1
            var missile = makeProjectile(owner: .player, kind: .missile, position: player.position + .init(y: 30), velocity: .init(y: 460), radius: 9, damage: 12)
            missile.targetID = target.id
            projectiles.append(missile)
            pendingEvents.append(.missileFired)
        }

        if input.detonateBomb && !lastBombInput && player.inventory.bombs > 0 {
            player.inventory.bombs -= 1
            projectiles.removeAll { $0.owner == .enemy }
            for index in enemies.indices {
                if enemies[index].bossID != nil {
                    enemies[index].health -= max(20, enemies[index].maxHealth * 0.08)
                } else if catalog.enemies[enemies[index].definitionID]?.isMiniBoss == true {
                    enemies[index].health -= max(8, enemies[index].maxHealth * 0.25)
                } else {
                    enemies[index].health -= 10_000
                }
            }
            pendingEvents.append(.bombDetonated)
            resolveDestroyedEnemies()
        }
    }

    private mutating func spawnScheduledContent() {
        for (groupIndex, group) in currentDefinition.spawnGroups.enumerated() {
            let spawned = spawnedCounts[groupIndex, default: 0]
            guard spawned < group.count else { continue }
            let dueTick = group.startTick + spawned * group.intervalTicks
            if waveTick >= dueTick, let definition = catalog.enemies[group.enemyID] {
                let position = spawnPosition(group: group, index: spawned)
                enemies.append(EnemyState(
                    id: takeID(), definitionID: definition.id, presentationID: definition.presentationID, isMiniBoss: definition.isMiniBoss, position: position,
                    health: definition.health, maxHealth: definition.health,
                    spawnTick: waveTick, path: group.entryPath, pattern: group.weaponPattern,
                    formationIndex: spawned, bossID: nil, bossPhase: 0
                ))
                spawnedCounts[groupIndex] = spawned + 1
            }
        }
        if !bossSpawned, let bossID = currentDefinition.bossID, let boss = catalog.bosses[bossID], waveTick >= 90 {
            bossSpawned = true
            enemies.append(EnemyState(
                id: takeID(), definitionID: bossID, presentationID: boss.presentationID, isMiniBoss: false, position: .init(x: 720, y: 720),
                health: boss.health, maxHealth: boss.health, spawnTick: waveTick,
                path: boss.phases[0].movement, pattern: boss.phases[0].weaponPattern,
                formationIndex: 0, bossID: bossID, bossPhase: 0
            ))
        }
    }

    private func spawnPosition(group: SpawnGroup, index: Int) -> Vector2 {
        let columns = max(1, min(group.count, 8))
        let spacing = 92.0
        let row = index / columns
        let column = index % columns
        let width = Double(columns - 1) * spacing
        var x = 720 - width / 2 + Double(column) * spacing
        var y = Arena.maxY + 30 + Double(row) * 74
        switch group.formation {
        case "vee":
            y += Double(abs(column - columns / 2)) * 28
        case "diamond":
            x += row.isMultiple(of: 2) ? 0 : spacing / 2
            y += Double(abs(column - columns / 2)) * 16
        case "staggered":
            x += row.isMultiple(of: 2) ? -spacing / 3 : spacing / 3
            y += column.isMultiple(of: 2) ? 0 : 34
        case "escort":
            let lane = index % 5
            x = 720 + [-230.0, -115, 0, 115, 230][lane]
            y += Double(abs(lane - 2)) * 24
        case "ring":
            let angle = Double(index) / Double(max(group.count, 1)) * Double.pi * 2
            x = 720 + cos(angle) * 300
            y += 105 + sin(angle) * 74
        case "cross":
            let offsets = [Vector2(x: 0, y: 0), .init(x: -120, y: 0), .init(x: 120, y: 0), .init(x: 0, y: 90), .init(x: 0, y: 180)]
            let offset = offsets[index % offsets.count]
            x = 720 + offset.x + Double(index / offsets.count) * 34 - Double(group.count / offsets.count) * 17
            y += offset.y
        default: break
        }
        if group.entryPath == "diveLeft" { x = Arena.maxX - 50 }
        if group.entryPath == "diveRight" { x = Arena.minX + 50 }
        x = min(max(x, Arena.minX + 30), Arena.maxX - 30)
        return .init(x: x, y: y)
    }

    private mutating func updateEnemies() {
        for index in enemies.indices {
            let age = Double(waveTick - enemies[index].spawnTick) * Self.fixedTimeStep
            if let bossID = enemies[index].bossID, let boss = catalog.bosses[bossID] {
                let fraction = max(0, enemies[index].health / enemies[index].maxHealth)
                var newPhase = 0
                for (phase, definition) in boss.phases.enumerated() where fraction <= definition.healthFraction { newPhase = phase }
                if newPhase != enemies[index].bossPhase {
                    enemies[index].bossPhase = newPhase
                    enemies[index].path = boss.phases[newPhase].movement
                    enemies[index].pattern = boss.phases[newPhase].weaponPattern
                    pendingEvents.append(.bossPhaseChanged(id: bossID, phase: newPhase))
                }
                enemies[index].position.x = 720 + sin(age * (0.7 + Double(newPhase) * 0.2)) * (250 + Double(newPhase) * 45)
                enemies[index].position.y = 690 + cos(age * 0.8) * 40
                let interval = boss.phases[newPhase].fireIntervalTicks
                if (waveTick - enemies[index].spawnTick) % interval == 0 { fireEnemy(index: index, speed: 330 + Double(newPhase) * 50) }
                continue
            }

            guard let definition = catalog.enemies[enemies[index].definitionID] else { continue }
            let settleY = 690 - Double(enemies[index].formationIndex / 8) * 68
            if enemies[index].position.y > settleY {
                enemies[index].position.y -= definition.movementSpeed * Self.fixedTimeStep
            } else {
                switch enemies[index].path {
                case "sine": enemies[index].position.x += sin(age * 2.3) * 1.8
                case "diveLeft":
                    enemies[index].position.x -= definition.movementSpeed * 0.65 * Self.fixedTimeStep
                    enemies[index].position.y -= definition.movementSpeed * 0.45 * Self.fixedTimeStep
                case "diveRight":
                    enemies[index].position.x += definition.movementSpeed * 0.65 * Self.fixedTimeStep
                    enemies[index].position.y -= definition.movementSpeed * 0.45 * Self.fixedTimeStep
                case "sweep": enemies[index].position.x = 720 + sin(age * 1.2 + Double(enemies[index].formationIndex)) * 390
                case "orbit":
                    enemies[index].position.x = 720 + cos(age + Double(enemies[index].formationIndex)) * 260
                    enemies[index].position.y = 600 + sin(age + Double(enemies[index].formationIndex)) * 90
                default: enemies[index].position.x += sin(age + Double(enemies[index].formationIndex)) * 0.6
                }
            }
            if enemies[index].position.x < Arena.minX + 20 { enemies[index].position.x = Arena.maxX - 20 }
            if enemies[index].position.x > Arena.maxX - 20 { enemies[index].position.x = Arena.minX + 20 }
            if enemies[index].position.y < 250 { enemies[index].position.y = settleY }
            if (waveTick - enemies[index].spawnTick) % definition.fireIntervalTicks == 0 { fireEnemy(index: index, speed: definition.projectileSpeed) }
        }
    }

    private mutating func fireEnemy(index: Int, speed: Double) {
        let enemy = enemies[index]
        let origin = enemy.position + .init(y: -22)
        let scaledSpeed = speed * difficulty.projectileSpeedMultiplier
        let towardPlayer = normalized(player.position - origin) * scaledSpeed
        let velocities: [Vector2]
        switch enemy.pattern {
        case "spread": velocities = [-0.28, 0, 0.28].map { rotate(towardPlayer, radians: $0) }
        case "burst": velocities = [-0.12, 0.12].map { rotate(towardPlayer, radians: $0) }
        case "crossfire": velocities = [.init(x: -scaledSpeed * 0.45, y: -scaledSpeed * 0.88), .init(x: scaledSpeed * 0.45, y: -scaledSpeed * 0.88)]
        case "radial": velocities = stride(from: 0.0, to: Double.pi * 2, by: Double.pi / 6).map { .init(x: cos($0) * scaledSpeed, y: sin($0) * scaledSpeed) }
        case "homing": velocities = [towardPlayer * 0.88]
        default: velocities = [towardPlayer]
        }
        let kind: ProjectileKind
        switch enemy.pattern {
        case "direct": kind = .hostileNeedle
        case "spread", "radial": kind = .hostileSpread
        case "homing": kind = .homingHostile
        default: kind = .hostile
        }
        for velocity in velocities {
            projectiles.append(makeProjectile(owner: .enemy, kind: kind, position: origin, velocity: velocity, radius: 7, damage: 12 * difficulty.damageMultiplier))
        }
        pendingEvents.append(.enemyFired(id: enemy.id, presentationID: enemy.presentationID))
    }

    private mutating func updateProjectiles() {
        for index in projectiles.indices {
            if projectiles[index].kind == .missile,
               let targetID = projectiles[index].targetID,
               let target = enemies.first(where: { $0.id == targetID })?.position {
                let desired = normalized(target - projectiles[index].position) * 540
                projectiles[index].velocity = projectiles[index].velocity * 0.84 + desired * 0.16
            } else if projectiles[index].kind == .homingHostile {
                let speed = sqrt(projectiles[index].velocity.magnitudeSquared)
                let desired = normalized(player.position - projectiles[index].position) * speed
                projectiles[index].velocity = projectiles[index].velocity * 0.975 + desired * 0.025
            }
            projectiles[index].position = projectiles[index].position + projectiles[index].velocity * Self.fixedTimeStep
        }
    }

    private mutating func updatePickups() {
        for index in pickups.indices { pickups[index].position.y += 72 * Self.fixedTimeStep }
    }

    private mutating func resolveCollisions() {
        removedProjectileIDs.removeAll(keepingCapacity: true)

        for projectile in projectiles where projectile.owner == .player {
            for enemyIndex in enemies.indices {
                let enemy = enemies[enemyIndex]
                let projectileCircle = Circle(center: projectile.position, radius: projectile.radius)
                let intersects: Bool
                if let bossID = enemy.bossID, let radius = catalog.bosses[bossID]?.collisionRadius {
                    intersects = projectileCircle.intersects(.init(center: enemy.position, radius: radius))
                } else if let shape = catalog.enemies[enemy.definitionID]?.collisionShape {
                    intersects = shape.intersects(projectileCircle, centeredAt: enemy.position)
                } else {
                    intersects = projectileCircle.intersects(.init(center: enemy.position, radius: 24))
                }
                if intersects {
                    enemies[enemyIndex].health -= projectile.damage
                    removedProjectileIDs.append(projectile.id)
                    break
                }
            }
        }

        projectiles.removeAll { removedProjectileIDs.contains($0.id) }
        resolveDestroyedEnemies()

        let playerCircle = Circle(center: player.position, radius: 23)
        for projectile in projectiles where projectile.owner == .enemy {
            if playerCircle.intersects(.init(center: projectile.position, radius: projectile.radius)) {
                removedProjectileIDs.append(projectile.id)
                takeDamage(projectile.damage)
            }
        }
        projectiles.removeAll { removedProjectileIDs.contains($0.id) }

        guard claw.phase == .extending, claw.capturedKind == nil else { return }
        let head = Circle(center: .init(x: player.position.x, y: claw.headY), radius: 22)
        if let pickup = pickups.first(where: { head.intersects(.init(center: $0.position, radius: 18)) }) {
            pickups.removeAll { $0.id == pickup.id }
            claw.capturedKind = pickup.kind
            claw.phase = .retracting
            pendingEvents.append(.clawCaptured(pickup.kind))
        }
    }

    private mutating func resolveDestroyedEnemies() {
        destroyedEnemyScratch.removeAll(keepingCapacity: true)
        for enemy in enemies where enemy.health <= 0 { destroyedEnemyScratch.append(enemy) }
        guard !destroyedEnemyScratch.isEmpty else { return }
        var destroyedIndex = 0
        while destroyedIndex < destroyedEnemyScratch.count {
            let enemy = destroyedEnemyScratch[destroyedIndex]
            combo += 1
            let definition = catalog.enemies[enemy.definitionID]
            let base = enemy.bossID.flatMap { catalog.bosses[$0]?.score } ?? definition?.score ?? 500
            let comboMultiplier = 1 + min(Double(combo), 20) * 0.05
            awardScore(Int((Double(base) * comboMultiplier * difficulty.scoreMultiplier).rounded()))
            pendingEvents.append(.enemyDestroyed(id: enemy.id, presentationID: enemy.presentationID))
            if enemy.bossID == nil, definition?.dropEligibility == true, rng.unitDouble() < dropChance(for: currentWave) {
                let kind = chooseDrop()
                pickups.append(PickupState(id: takeID(), kind: kind, position: enemy.position))
                pendingEvents.append(.pickupSpawned(kind))
            }
            destroyedIndex += 1
        }
        enemies.removeAll { $0.health <= 0 }
        destroyedEnemyScratch.removeAll(keepingCapacity: true)
    }

    private mutating func takeDamage(_ amount: Double) {
        guard player.alive else { return }
        if let lastHitTick = player.lastHitTick, tick - lastHitTick < Self.damageGateTicks { return }
        if player.weaponTier > .single { player.weaponTier.degrade() }
        player.shield = max(0, player.shield - amount)
        player.lastHitTick = tick
        combo = 0
        waveTookDamage = true
        pendingEvents.append(.shieldHit(amount: amount))
        if player.shield <= 0 {
            player.alive = false
            status = .destroyed
            pendingEvents.append(.playerDestroyed)
        }
    }

    private mutating func applyPickup(_ kind: PickupKind) {
        switch kind {
        case .weapon: player.weaponTier.upgrade()
        case .missile: player.inventory.missiles = min(Inventory.maximumMissiles, player.inventory.missiles + 2)
        case .bomb: player.inventory.bombs = min(Inventory.maximumBombs, player.inventory.bombs + 1)
        case .shield: player.shield = min(100, player.shield + 35)
        }
        awardScore(Int((250 * difficulty.scoreMultiplier).rounded()))
        pendingEvents.append(.pickupCollected(kind))
    }

    private mutating func completeWaveIfNeeded() {
        let allGroupsSpawned = currentDefinition.spawnGroups.enumerated().allSatisfy { spawnedCounts[$0.offset, default: 0] >= $0.element.count }
        let bossDone = currentDefinition.bossID == nil || (bossSpawned && !enemies.contains { $0.bossID != nil })
        guard allGroupsSpawned, bossDone, enemies.isEmpty else { return }

        if !waveTookDamage {
            awardScore(Int((1_000 * difficulty.scoreMultiplier).rounded()))
        }
        let completedWave = currentWave
        pendingEvents.append(.waveCompleted(completedWave))

        if completedWave == 99 {
            bankedScore = score
            checkpoint = Checkpoint(nextWave: 99, campaignSeed: checkpoint.campaignSeed, bankedScore: score, inventory: player.inventory, weaponTier: player.weaponTier)
            status = .completed
            pendingEvents.append(.campaignCompleted(score: score))
            return
        }

        if currentDefinition.checkpointAfter {
            bankedScore = score
            checkpoint = Checkpoint(nextWave: completedWave + 1, campaignSeed: checkpoint.campaignSeed, bankedScore: score, inventory: player.inventory, weaponTier: player.weaponTier)
            pendingEvents.append(.checkpoint(checkpoint))
        }
        currentWave += 1
        resetWaveState(keepPlayer: true)
    }

    private mutating func resetWaveState(keepPlayer: Bool = false) {
        waveTick = 0
        enemies.removeAll(keepingCapacity: true)
        projectiles.removeAll(keepingCapacity: true)
        pickups.removeAll(keepingCapacity: true)
        claw = ClawState(headY: Arena.playerY)
        spawnedCounts.removeAll(keepingCapacity: true)
        bossSpawned = false
        if !keepPlayer { combo = 0 }
        waveTookDamage = false
        if keepPlayer {
            player.position = .init(x: 720, y: Arena.playerY)
            player.lastHitTick = nil
        }
    }

    private mutating func removeOffscreenEntities() {
        projectiles.removeAll {
            $0.position.y < Arena.minY - 80
                || $0.position.y > Arena.maxY + 80
                || $0.position.x < Arena.minX - 100
                || $0.position.x > Arena.maxX + 100
                || ($0.owner == .enemy && tick - $0.spawnTick >= Self.enemyProjectileLifetimeTicks)
        }
        pickups.removeAll { $0.position.y > Arena.maxY + 30 }
    }

    private func nearestEnemy(to position: Vector2) -> EnemyState? {
        enemies.min { $0.position.distanceSquared(to: position) < $1.position.distanceSquared(to: position) }
    }

    private mutating func chooseDrop() -> PickupKind {
        let table = currentDefinition.dropTable.isEmpty ? PickupKind.allCases.map { DropWeight(kind: $0, weight: 1) } : currentDefinition.dropTable
        let total = table.reduce(0) { $0 + max(0, $1.weight) }
        guard total > 0 else { return .shield }
        var value = rng.integer(in: 0..<total)
        for item in table {
            if value < item.weight { return item.kind }
            value -= item.weight
        }
        return .shield
    }

    private func dropChance(for wave: Int) -> Double { min(0.12 + Double(wave) * 0.0008, 0.2) }

    private mutating func awardScore(_ amount: Int) {
        guard amount > 0 else { return }
        let result = score.addingReportingOverflow(amount)
        score = result.overflow ? Int.max : result.partialValue
    }

    private mutating func makeProjectile(owner: ProjectileOwner, kind: ProjectileKind, position: Vector2, velocity: Vector2, radius: Double, damage: Double) -> ProjectileState {
        ProjectileState(id: takeID(), owner: owner, kind: kind, spawnTick: tick, position: position, velocity: velocity, radius: radius, damage: damage, targetID: nil)
    }

    private mutating func takeID() -> EntityID {
        defer { nextEntityID += 1 }
        return nextEntityID
    }

    private func normalized(_ vector: Vector2) -> Vector2 {
        let magnitude = sqrt(max(vector.magnitudeSquared, 0.000_001))
        return vector * (1 / magnitude)
    }

    private func rotate(_ vector: Vector2, radians: Double) -> Vector2 {
        .init(x: vector.x * cos(radians) - vector.y * sin(radians), y: vector.x * sin(radians) + vector.y * cos(radians))
    }

    @_spi(Testing) public mutating func _testInflictDamage(_ amount: Double) { takeDamage(amount) }

    @_spi(Testing) public mutating func _testInsertPickup(_ kind: PickupKind, at position: Vector2) {
        pickups.append(PickupState(id: takeID(), kind: kind, position: position))
    }

    @_spi(Testing) public mutating func _testInsertEnemy(definitionID: String, at position: Vector2, health: Double = 1) {
        let presentationID = catalog.enemies[definitionID]?.presentationID ?? definitionID
        let isMiniBoss = catalog.enemies[definitionID]?.isMiniBoss ?? false
        enemies.append(EnemyState(id: takeID(), definitionID: definitionID, presentationID: presentationID, isMiniBoss: isMiniBoss, position: position, health: health, maxHealth: health, spawnTick: waveTick, path: "straight", pattern: "direct", formationIndex: 0, bossID: nil, bossPhase: 0))
    }

    @_spi(Testing) public mutating func _testInsertProjectile(owner: ProjectileOwner, kind: ProjectileKind, at position: Vector2, velocity: Vector2 = .zero, damage: Double = 1) {
        projectiles.append(makeProjectile(owner: owner, kind: kind, position: position, velocity: velocity, radius: 6, damage: damage))
    }

    @_spi(Testing) public mutating func _testClearHostileProjectiles() {
        projectiles.removeAll { $0.owner == .enemy }
    }

    @_spi(Testing) public mutating func _testChooseDrop() -> PickupKind { chooseDrop() }
}
