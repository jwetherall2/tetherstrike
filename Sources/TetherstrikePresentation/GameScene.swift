import SpriteKit
import TetherstrikeCore

@MainActor
public protocol GameSceneDriver: AnyObject {
    var currentSnapshot: GameSnapshot? { get }
    var presentationSettings: PresentationSettings { get }
    var renderInterpolationAlpha: Double { get }
    func advance(deltaTime: TimeInterval)
    func drainPresentationEvents() -> [GameEvent]
}

public extension GameSceneDriver {
    var renderInterpolationAlpha: Double { 1 }
}

enum PrimaryWeaponFeedback {
    static func muzzleOffsets(for tier: WeaponTier) -> [CGFloat] {
        switch tier {
        case .single: [0]
        case .twin: [-14, 14]
        case .triple: [-18, 0, 18]
        case .quad: [-24, -8, 8, 24]
        }
    }
}

enum CheckpointLedgerPresentation {
    static func note(wave: Int, score: Int, bankedScore: Int) -> String {
        guard score > bankedScore else { return "✓ NO SCORE EXPOSED" }
        guard let nextRelayWave = Checkpoint.nextDesignedStartWave(after: wave) else {
            return "◇ FINAL SCORE PENDING"
        }
        let wavesRemaining = nextRelayWave - wave
        return wavesRemaining == 1 ? "△ BANKS ON CLEAR" : "△ RELAY IN \(wavesRemaining) WAVES"
    }
}

enum BossStatusPresentation {
    static func label(for snapshot: GameSnapshot) -> String {
        guard let healthFraction = snapshot.hud.bossHealthFraction else { return "" }
        let phase = max(0, snapshot.enemies.first(where: { $0.bossID != nil })?.bossPhase ?? 0) + 1
        let healthPercent = Int((min(max(healthFraction, 0), 1) * 100).rounded(.down))
        return "BOSS  PHASE \(phase)  \(healthPercent)%"
    }
}

enum InboundFirePresentation {
    enum Level: Int, Equatable {
        case clear
        case tracking
        case closing
        case dodge
    }

    struct Status: Equatable {
        let count: Int
        let level: Level

        var label: String {
            let state = switch level {
            case .clear: "✓ CLEAR"
            case .tracking: "◇ TRACKING"
            case .closing: "△ CLOSING"
            case .dodge: "! DODGE"
            }
            return "FIRE  \(min(count, 999))  \(state)"
        }
    }

    static func status(for snapshot: GameSnapshot) -> Status {
        var count = 0
        var level = Level.clear
        for projectile in snapshot.projectiles where projectile.owner == .enemy {
            count += 1
            if level == .clear { level = .tracking }
            if level == .dodge { continue }
            let relative = snapshot.player.position - projectile.position
            let velocity = projectile.velocity
            let speedSquared = velocity.magnitudeSquared
            guard relative.x.isFinite, relative.y.isFinite,
                  speedSquared.isFinite, speedSquared > 0.000_001,
                  projectile.radius.isFinite
            else { continue }

            let secondsToClosestApproach = (relative.x * velocity.x + relative.y * velocity.y) / speedSquared
            guard secondsToClosestApproach >= 0, secondsToClosestApproach <= 1.6 else { continue }
            let closestPoint = projectile.position + velocity * secondsToClosestApproach
            let corridor = max(0, projectile.radius) + 23 + 28
            guard closestPoint.distanceSquared(to: snapshot.player.position) <= corridor * corridor else { continue }

            level = secondsToClosestApproach <= 0.65 ? .dodge : .closing
        }
        return .init(count: count, level: level)
    }
}

enum PrimaryDamagePresentation {
    static func message(previous: WeaponTier?, current: WeaponTier) -> String? {
        guard let previous, current.rawValue < previous.rawValue else { return nil }
        return "PRIMARY T\(previous.rawValue) → T\(current.rawValue)"
    }
}

enum ChainDamagePresentation {
    static func message(previous: Int?, current: Int) -> String? {
        guard let previous, previous > 1, current <= 1 else { return nil }
        return "CHAIN ×\(previous) LOST"
    }
}

@MainActor
public final class TetherstrikeScene: SKScene {
    public weak var driver: (any GameSceneDriver)?
    private let renderer = SnapshotRenderer()
    private var lastUpdateTime: TimeInterval?

    public override init(size: CGSize = .init(width: 1_440, height: 900)) {
        super.init(size: size)
        scaleMode = .aspectFit
        backgroundColor = .black
        anchorPoint = .zero
    }

    @available(*, unavailable)
    required init?(coder aDecoder: NSCoder) { fatalError("init(coder:) is unavailable") }

    public override func didMove(to view: SKView) {
        renderer.install(in: self)
        view.ignoresSiblingOrder = true
        view.shouldCullNonVisibleNodes = true
    }

    public override func update(_ currentTime: TimeInterval) {
        let delta = lastUpdateTime.map { min(max(currentTime - $0, 0), 0.25) } ?? 0
        lastUpdateTime = currentTime
        driver?.advance(deltaTime: delta)
        guard let driver, let snapshot = driver.currentSnapshot else { return }
        renderer.settings = driver.presentationSettings
        renderer.render(snapshot: snapshot, interpolationAlpha: driver.renderInterpolationAlpha, events: driver.drainPresentationEvents(), in: self)
    }

    public func resetClock() { lastUpdateTime = nil; renderer.resetInterpolation() }
    public func preload(sector: Sector) { renderer.preload(sector: sector) }
}

@MainActor
private final class SnapshotRenderer {
    var settings = PresentationSettings()
    private let combatCrop = SKCropNode()
    private let world = SKNode()
    private let effects = SKNode()
    private let hud = SKNode()
    private let player = SKSpriteNode()
    private let playerThrust = SKSpriteNode()
    private let shield = SKSpriteNode()
    private let clawLine = SKShapeNode()
    private let clawHead = SKSpriteNode()
    private var clawLinks: [SKSpriteNode] = []
    private let shieldMeterFill = SKShapeNode()
    private let campaignMeterFill = SKShapeNode()
    private let tetherMeterFill = SKShapeNode()
    private let riskMeterFill = SKShapeNode()
    private var weaponTierPips: [SKShapeNode] = []
    private var threatPips: [SKShapeNode] = []
    private var missileStockPips: [SKShapeNode] = []
    private var bombStockPips: [SKShapeNode] = []
    private var inboundFirePips: [SKShapeNode] = []
    private let tetherIndicator = SKShapeNode(circleOfRadius: 5)
    private let bossMeterBackground = SKShapeNode()
    private let bossMeterFill = SKShapeNode()
    private let leftAlertEdge = SKShapeNode()
    private let rightAlertEdge = SKShapeNode()
    private let backgroundCrop = SKCropNode()
    private var backgroundLayers: [SKSpriteNode] = []
    private var renderedSector: Sector?
    private var enemyNodes: [EntityID: SKSpriteNode] = [:]
    private var projectileNodes: [EntityID: SKSpriteNode] = [:]
    private var pickupNodes: [EntityID: SKSpriteNode] = [:]
    private var enemyPool: [SKSpriteNode] = []
    private var projectilePool: [SKSpriteNode] = []
    private var pickupPool: [SKSpriteNode] = []
    private var enemyFireUntilTick: [EntityID: Int] = [:]
    private var textureCache: [String: SKTexture] = [:]
    private var atlasCache: [String: SKTextureAtlas] = [:]
    private var labels: [String: SKLabelNode] = [:]
    private var hitUntilTick = -1
    private var previousSnapshot: GameSnapshot?
    private var previousInboundFireLevel: InboundFirePresentation.Level?
    private var installed = false

    func install(in scene: SKScene) {
        guard !installed else { return }
        installed = true
        let combatMask = SKShapeNode(rect: .init(x: Arena.minX, y: Arena.minY, width: Arena.maxX - Arena.minX, height: Arena.maxY - Arena.minY))
        combatMask.fillColor = .white
        combatCrop.maskNode = combatMask
        scene.addChild(combatCrop)
        combatCrop.addChild(world)
        combatCrop.addChild(effects)
        scene.addChild(hud)
        makeBackdrop(in: world)
        makeConsoles(in: hud)
        configurePlayer()
        world.addChild(playerThrust)
        world.addChild(player)
        world.addChild(shield)
        clawLine.strokeColor = .cyan
        clawLine.lineWidth = 5
        clawLine.glowWidth = 2
        clawLine.zPosition = 18
        world.addChild(clawLine)
        clawHead.texture = texture(named: "claw-head")
        clawHead.size = .init(width: 44, height: 44)
        clawHead.zPosition = 19
        clawHead.isHidden = true
        world.addChild(clawHead)
    }

    func render(snapshot: GameSnapshot, interpolationAlpha: Double, events: [GameEvent], in scene: SKScene) {
        let prior = previousSnapshot
        let previousEnemies = Dictionary(uniqueKeysWithValues: (prior?.enemies ?? []).map { ($0.id, $0.position) })
        let previousEnemyHealth = Dictionary(uniqueKeysWithValues: (prior?.enemies ?? []).map { ($0.id, $0.health) })
        let previousProjectiles = Dictionary(uniqueKeysWithValues: (prior?.projectiles ?? []).map { ($0.id, $0.position) })
        let previousPickups = Dictionary(uniqueKeysWithValues: (prior?.pickups ?? []).map { ($0.id, $0.position) })
        let renderedPlayerPosition = interpolated(previous: prior?.player.position, current: snapshot.player.position, alpha: interpolationAlpha)
        player.position = point(renderedPlayerPosition)
        playerThrust.position = .init(x: player.position.x, y: player.position.y - 27)
        playerThrust.texture = croppedTexture(named: (snapshot.tick / 6).isMultiple(of: 2) ? "player-thrust-1" : "player-thrust-2", bottomFraction: 0.30)
        playerThrust.alpha = snapshot.player.alive ? 0.94 : 0
        player.alpha = snapshot.player.alive ? 1 : 0
        shield.position = player.position
        shield.alpha = snapshot.player.alive && snapshot.player.shield > 0 ? CGFloat(0.12 + snapshot.player.shield / 100 * 0.25) : 0
        updateBackground(wave: snapshot.hud.wave, tick: snapshot.tick)
        let renderedClawHeadY = prior.map {
            PresentationInterpolation.scalar(previous: $0.claw.headY, current: snapshot.claw.headY, alpha: interpolationAlpha)
        } ?? snapshot.claw.headY
        consume(
            events,
            tick: snapshot.tick,
            tetherHeadPosition: .init(x: renderedPlayerPosition.x, y: renderedClawHeadY),
            previousSnapshot: prior,
            currentSnapshot: snapshot,
            scene: scene
        )
        player.texture = texture(named: snapshot.tick <= hitUntilTick ? "player-hit" : "player-tier-\(snapshot.player.weaponTier.rawValue)")
        renderEnemies(snapshot.enemies, previousPositions: previousEnemies, previousHealth: previousEnemyHealth, interpolationAlpha: interpolationAlpha, tick: snapshot.tick)
        renderProjectiles(snapshot.projectiles, previousPositions: previousProjectiles, interpolationAlpha: interpolationAlpha)
        renderPickups(snapshot.pickups, previousPositions: previousPickups, interpolationAlpha: interpolationAlpha)
        renderClaw(snapshot.claw, previous: prior?.claw, playerX: renderedPlayerPosition.x, interpolationAlpha: interpolationAlpha)
        if let prior, snapshot.hud.score > prior.hud.score {
            makeScoreCelebration(delta: snapshot.hud.score - prior.hud.score, combo: snapshot.hud.combo)
        }
        renderHUD(snapshot)
        previousSnapshot = snapshot
    }

    func resetInterpolation() {
        previousSnapshot = nil
        previousInboundFireLevel = nil
    }

    private func configurePlayer() {
        playerThrust.size = .init(width: 58, height: 24)
        playerThrust.zPosition = 19
        playerThrust.blendMode = .add
        player.size = .init(width: 58, height: 72)
        player.color = .white
        player.colorBlendFactor = 0
        player.texture = texture(named: "player-tier-1")
        player.zPosition = 20
        shield.texture = texture(named: "player-shield")
        shield.size = .init(width: 78, height: 96)
        shield.zPosition = 21
    }

    private func renderEnemies(_ enemies: [EnemyState], previousPositions: [EntityID: Vector2], previousHealth: [EntityID: Double], interpolationAlpha: Double, tick: Int) {
        let live = Set(enemies.map(\.id))
        for id in enemyNodes.keys where !live.contains(id) {
            guard let node = enemyNodes.removeValue(forKey: id) else { continue }
            enemyFireUntilTick.removeValue(forKey: id)
            recycle(node, into: &enemyPool)
        }
        for enemy in enemies {
            let node = enemyNodes[enemy.id] ?? {
                let node = acquire(from: &enemyPool)
                node.size = enemy.bossID == nil ? (enemy.isMiniBoss ? .init(width: 108, height: 108) : .init(width: 62, height: 62)) : .init(width: 190, height: 160)
                node.texture = texture(named: enemy.presentationID)
                node.zPosition = 14
                world.addChild(node)
                enemyNodes[enemy.id] = node
                return node
            }()
            node.position = point(interpolated(previous: previousPositions[enemy.id], current: enemy.position, alpha: interpolationAlpha))
            if let oldHealth = previousHealth[enemy.id], enemy.health < oldHealth {
                makeImpactSpark(at: node.position, boss: enemy.bossID != nil || enemy.isMiniBoss)
            }
            let fraction = max(0, enemy.health / enemy.maxHealth)
            if enemy.bossID != nil {
                let phaseName = enemy.bossPhase == 0 ? enemy.presentationID : "\(enemy.presentationID)-phase-\(enemy.bossPhase + 1)"
                node.texture = texture(named: fraction < 0.18 ? "\(enemy.presentationID)-damaged" : phaseName) ?? node.texture
            } else if fraction < 0.35, let damaged = texture(named: "\(enemy.presentationID)-damaged") {
                node.texture = damaged
            } else if tick <= enemyFireUntilTick[enemy.id, default: -1], let firing = texture(named: "\(enemy.presentationID)-fire") {
                node.texture = firing
            } else {
                node.texture = texture(named: enemy.presentationID) ?? node.texture
            }
            node.color = fraction < 0.35 ? .systemRed : .white
            node.colorBlendFactor = fraction < 0.35 ? 0.45 : 0
        }
    }

    private func renderProjectiles(_ projectiles: [ProjectileState], previousPositions: [EntityID: Vector2], interpolationAlpha: Double) {
        let live = Set(projectiles.map(\.id))
        for id in projectileNodes.keys where !live.contains(id) {
            guard let node = projectileNodes.removeValue(forKey: id) else { continue }
            recycle(node, into: &projectilePool)
        }
        for projectile in projectiles {
            let node = projectileNodes[projectile.id] ?? {
                let name: String
                switch (projectile.owner, projectile.kind) {
                case (.player, .missile): name = "projectile-missile"
                case (.player, _): name = "projectile-primary-\((projectile.id % 3) + 1)"
                case (.enemy, .homingHostile): name = "projectile-hostile-homing"
                case (.enemy, .hostileNeedle): name = "projectile-hostile-needle"
                case (.enemy, .hostileSpread): name = "projectile-hostile-spread"
                case (.enemy, _): name = "projectile-hostile-orb"
                }
                let node = acquire(from: &projectilePool)
                node.texture = texture(named: name)
                let diameter = max(16, projectile.radius * 3.2)
                node.size = .init(width: diameter, height: diameter)
                node.zPosition = 24
                world.addChild(node)
                projectileNodes[projectile.id] = node
                return node
            }()
            node.position = point(interpolated(previous: previousPositions[projectile.id], current: projectile.position, alpha: interpolationAlpha))
            node.color = projectile.owner == .player ? .cyan : .systemYellow
            node.colorBlendFactor = settings.highContrastProjectiles ? 0.72 : 0
            node.setScale(settings.highContrastProjectiles ? 1.18 : 1)
            node.blendMode = settings.highContrastProjectiles ? .screen : .alpha
        }
    }

    private func renderPickups(_ pickups: [PickupState], previousPositions: [EntityID: Vector2], interpolationAlpha: Double) {
        let live = Set(pickups.map(\.id))
        for id in pickupNodes.keys where !live.contains(id) {
            guard let node = pickupNodes.removeValue(forKey: id) else { continue }
            recycle(node, into: &pickupPool)
        }
        for pickup in pickups {
            let node = pickupNodes[pickup.id] ?? {
                let node = acquire(from: &pickupPool)
                node.texture = texture(named: "pickup-\(pickup.kind.rawValue)")
                node.size = .init(width: 48, height: 48)
                node.zPosition = 16
                world.addChild(node)
                pickupNodes[pickup.id] = node
                return node
            }()
            node.position = point(interpolated(previous: previousPositions[pickup.id], current: pickup.position, alpha: interpolationAlpha))
            node.zRotation += 0.02
        }
    }

    private func renderClaw(_ claw: ClawState, previous: ClawState?, playerX: Double, interpolationAlpha: Double) {
        guard claw.isActive else {
            clawLine.path = nil; clawHead.isHidden = true
            clawLinks.forEach { $0.isHidden = true }
            return
        }
        let headY = previous.map {
            PresentationInterpolation.scalar(previous: $0.headY, current: claw.headY, alpha: interpolationAlpha)
        } ?? claw.headY
        let path = CGMutablePath()
        let startY = Arena.playerY + 28
        path.move(to: .init(x: playerX, y: startY))
        path.addLine(to: .init(x: playerX, y: headY))
        clawLine.path = path
        let length = max(0, headY - startY)
        let linkCount = max(0, Int(length / 24))
        while clawLinks.count < linkCount {
            let link = SKSpriteNode(texture: texture(named: "claw-link"))
            link.size = .init(width: 30, height: 30)
            link.zRotation = .pi / 2
            link.zPosition = 18.5
            world.addChild(link)
            clawLinks.append(link)
        }
        for (index, link) in clawLinks.enumerated() {
            link.isHidden = index >= linkCount
            if index < linkCount { link.position = .init(x: playerX, y: startY + Double(index + 1) * 24) }
        }
        clawHead.isHidden = false
        clawHead.position = .init(x: playerX, y: headY)
    }

    private func renderHUD(_ snapshot: GameSnapshot) {
        let data = snapshot.hud
        labels["shield"]?.text = "SHIELD  \(Int(data.shield.rounded()))"
        labels["weapon"]?.text = "WEAPON  \(data.weaponTier.rawValue)"
        labels["score"]?.text = String(format: "SCORE  %09lld", Int64(data.score))
        labels["wave"]?.text = "WAVE  \(data.wave) / 99"
        labels["missiles"]?.text = "MISSILES  \(data.missiles)"
        labels["bombs"]?.text = "BOMBS  \(data.bombs)"
        labels["combo"]?.text = "COMBO  ×\(max(data.combo, 1))"
        labels["boss"]?.text = BossStatusPresentation.label(for: snapshot)
        let isRecharging = data.shield < 100 && snapshot.player.lastHitTick.map { snapshot.tick - $0 >= 120 } == true
        let shieldStatus: String
        let shieldStatusColor: SKColor
        if isRecharging {
            shieldStatus = "↟ RECHARGING"
            shieldStatusColor = .cyan
        } else {
            shieldStatus = switch data.shield {
            case ...0: "✕ OFFLINE"
            case ..<25: "! CRITICAL"
            case ..<60: "△ DAMAGED"
            default: "✓ NOMINAL"
            }
            shieldStatusColor = switch data.shield {
            case ...0: .systemPink
            case ..<25: .systemRed
            case ..<60: .systemYellow
            default: .systemGreen
            }
        }
        labels["shieldStatus"]?.text = shieldStatus
        labels["shieldStatus"]?.fontColor = shieldStatusColor
        let tetherState = switch snapshot.claw.phase {
        case .idle: "READY"
        case .extending: "DEPLOYED"
        case .retracting: snapshot.claw.capturedKind == nil ? "RETURNING" : "LOCKED"
        }
        labels["tether"]?.text = "TETHER  \(tetherState)"
        tetherIndicator.fillColor = snapshot.claw.phase == .idle ? .systemGreen : .systemYellow
        labels["banked"]?.text = String(format: "BANKED  %09lld", Int64(data.bankedScore))
        labels["atRisk"]?.text = String(format: "AT RISK %09lld", Int64(max(0, data.score - data.bankedScore)))
        labels["sector"]?.text = Sector.forWave(data.wave).title.uppercased()
        labels["difficulty"]?.text = "THREAT  \(data.difficulty.displayName.uppercased())"
        labels["hostiles"]?.text = "HOSTILES  \(snapshot.enemies.count)"
        let inboundFire = InboundFirePresentation.status(for: snapshot)
        labels["inbound"]?.text = inboundFire.label
        let inboundColor: SKColor = switch inboundFire.level {
        case .clear: .systemGreen
        case .tracking: .white
        case .closing: .systemYellow
        case .dodge: .systemRed
        }
        labels["inbound"]?.fontColor = inboundColor.withAlphaComponent(inboundFire.level == .tracking ? 0.72 : 0.9)
        for (index, pip) in inboundFirePips.enumerated() {
            let active = index < inboundFire.level.rawValue
            pip.fillColor = active ? inboundColor : .black.withAlphaComponent(0.72)
            pip.strokeColor = active ? inboundColor : .cyan.withAlphaComponent(0.2)
        }
        if let previousInboundFireLevel,
           inboundFire.level.rawValue > previousInboundFireLevel.rawValue,
           inboundFire.level.rawValue >= InboundFirePresentation.Level.closing.rawValue {
            pulseRail(rightAlertEdge, color: inboundColor)
            if !settings.reducedFlashing {
                labels["inbound"]?.removeAllActions()
                labels["inbound"]?.run(.sequence([
                    .scale(to: 1.08, duration: 0.07),
                    .scale(to: 1, duration: 0.14),
                ]))
            }
        }
        previousInboundFireLevel = inboundFire.level
        let sectorStart = switch Sector.forWave(data.wave) {
        case .frontierAlarm: 1
        case .shatteredRelay: 17
        case .umbraGate: 33
        case .enemyInterior: 50
        case .furnaceReach: 67
        case .lastVector: 84
        }
        let sectorEnd = switch Sector.forWave(data.wave) {
        case .frontierAlarm: 16
        case .shatteredRelay: 32
        case .umbraGate: 49
        case .enemyInterior: 66
        case .furnaceReach: 83
        case .lastVector: 99
        }
        labels["sectorProgress"]?.text = "SECTOR NODE  \(data.wave - sectorStart + 1) / \(sectorEnd - sectorStart + 1)"
        labels["ledgerNote"]?.text = CheckpointLedgerPresentation.note(
            wave: data.wave,
            score: data.score,
            bankedScore: data.bankedScore
        )
        labels["ledgerNote"]?.fontColor = data.score > data.bankedScore
            ? .systemYellow.withAlphaComponent(0.78)
            : .cyan.withAlphaComponent(0.62)
        labels["comboState"]?.text = data.combo > 1 ? "CHAIN ACTIVE" : "CHAIN STABLE"

        for (index, pip) in weaponTierPips.enumerated() {
            let active = index < data.weaponTier.rawValue
            pip.fillColor = active ? .cyan : .black.withAlphaComponent(0.72)
            pip.strokeColor = active ? .cyan : .cyan.withAlphaComponent(0.28)
        }
        let threatLevel = switch data.difficulty { case .rookie: 1; case .pilot: 2; case .ace: 3 }
        for (index, pip) in threatPips.enumerated() {
            let active = index < threatLevel
            pip.fillColor = active ? .systemYellow : .black.withAlphaComponent(0.72)
            pip.strokeColor = active ? .systemYellow : .systemYellow.withAlphaComponent(0.24)
        }
        for (index, pip) in missileStockPips.enumerated() {
            let active = index < min(data.missiles, missileStockPips.count)
            pip.fillColor = active ? .cyan : .black.withAlphaComponent(0.72)
            pip.strokeColor = active ? .cyan : .cyan.withAlphaComponent(0.22)
        }
        for (index, pip) in bombStockPips.enumerated() {
            let active = index < min(data.bombs, bombStockPips.count)
            pip.fillColor = active ? .systemOrange : .black.withAlphaComponent(0.72)
            pip.strokeColor = active ? .systemOrange : .systemOrange.withAlphaComponent(0.22)
        }
        let shieldWidth = 132 * min(max(data.shield / 100, 0), 1)
        shieldMeterFill.path = CGPath(roundedRect: .init(x: 52, y: 732, width: shieldWidth, height: 12), cornerWidth: 6, cornerHeight: 6, transform: nil)
        shieldMeterFill.fillColor = data.shield < 25 ? .systemRed : (data.shield < 60 ? .systemYellow : .cyan)
        let campaignWidth = 132 * min(max(Double(data.wave) / 99, 0), 1)
        campaignMeterFill.path = CGPath(roundedRect: .init(x: 1_258, y: 681, width: campaignWidth, height: 8), cornerWidth: 4, cornerHeight: 4, transform: nil)
        let tetherFraction = snapshot.claw.isActive ? min(max((snapshot.claw.headY - Arena.playerY) / (Arena.maxY - Arena.playerY), 0), 1) : 0
        tetherMeterFill.path = CGPath(roundedRect: .init(x: 47, y: 409, width: 5, height: 112 * tetherFraction), cornerWidth: 2.5, cornerHeight: 2.5, transform: nil)
        let atRisk = max(0, data.score - data.bankedScore)
        let riskFraction = data.score > 0 ? min(max(Double(atRisk) / Double(data.score), 0), 1) : 0
        riskMeterFill.path = CGPath(roundedRect: .init(x: 52, y: 177, width: 132 * riskFraction, height: 6), cornerWidth: 3, cornerHeight: 3, transform: nil)
        if let fraction = data.bossHealthFraction {
            bossMeterBackground.isHidden = false
            bossMeterFill.isHidden = false
            bossMeterFill.path = CGPath(roundedRect: .init(x: 590, y: 760, width: 260 * min(max(fraction, 0), 1), height: 10), cornerWidth: 5, cornerHeight: 5, transform: nil)
        } else {
            bossMeterBackground.isHidden = true
            bossMeterFill.isHidden = true
        }
    }

    private func consume(
        _ events: [GameEvent],
        tick: Int,
        tetherHeadPosition: CGPoint,
        previousSnapshot: GameSnapshot?,
        currentSnapshot: GameSnapshot,
        scene: SKScene
    ) {
        for event in events {
            switch event {
            case .primaryFired(let tier):
                makePrimaryMuzzleFlash(tier: tier)
            case .shieldHit(let amount):
                hitUntilTick = tick + 8
                pulseRail(leftAlertEdge, color: .systemRed)
                makeShieldDamageFeedback(amount: amount)
                makePrimaryDowngradeFeedback(previous: previousSnapshot, current: currentSnapshot)
                makeChainBreakFeedback(previous: previousSnapshot, current: currentSnapshot)
                if settings.reducedFlashing {
                    player.run(.sequence([.fadeAlpha(to: 0.45, duration: 0.06), .fadeAlpha(to: 1, duration: 0.12)]))
                } else {
                    let flash = SKSpriteNode(color: .white, size: scene.size)
                    flash.position = .init(x: scene.size.width / 2, y: scene.size.height / 2)
                    flash.alpha = 0.22; flash.zPosition = 100
                    effects.addChild(flash)
                    flash.run(.sequence([.fadeOut(withDuration: 0.08), .removeFromParent()]))
                }
                shake(scene: scene, amount: 9)
            case .shieldRechargeStarted:
                pulseRail(leftAlertEdge, color: .cyan)
                makeShieldRechargeFeedback()
            case .bombDetonated:
                pulseRail(rightAlertEdge, color: .systemOrange)
                makeBombDetonation()
                shake(scene: scene, amount: 16)
            case .missileFired:
                makeMissileLaunch()
            case .clawExtended:
                pulseRail(leftAlertEdge, color: .systemYellow)
            case .enemyFired(let id, _):
                enemyFireUntilTick[id] = tick + 7
            case .clawCaptured(let kind):
                pulseRail(leftAlertEdge, color: .cyan)
                makeTetherCaptureFeedback(kind: kind, at: tetherHeadPosition)
            case .pickupCollected(let kind):
                makePickupFeedback(kind: kind, previous: previousSnapshot, current: currentSnapshot)
            case .enemyDestroyed(let id, let presentationID):
                if let position = enemyNodes[id]?.position {
                    makeDestructionSprite(named: "\(presentationID)-destroy", at: position, size: enemyNodes[id]?.size ?? .init(width: 72, height: 72))
                    makeExplosion(at: position)
                }
            case .playerDestroyed:
                pulseRail(leftAlertEdge, color: .systemPink)
                makePlayerDestructionFeedback(at: player.position)
                shake(scene: scene, amount: settings.reducedFlashing ? 8 : 18)
            case .bossPhaseChanged(_, let phase):
                pulseRail(rightAlertEdge, color: .systemPink)
                makeMajorAnnouncement(
                    "BOSS PHASE \(phase + 1)",
                    symbol: "◇",
                    subtitle: "PATTERN SHIFT",
                    color: .systemPink
                )
                shake(scene: scene, amount: 7)
            case .waveCompleted(let wave):
                pulseRail(rightAlertEdge, color: .cyan)
                makeMajorAnnouncement(
                    "WAVE \(wave) CLEAR",
                    symbol: "✓",
                    subtitle: "NODE SECURED",
                    color: .cyan
                )
            case .checkpoint:
                pulseRail(leftAlertEdge, color: .systemGreen)
                pulseRail(rightAlertEdge, color: .systemGreen)
            default: break
            }
        }
    }

    private func makePrimaryMuzzleFlash(tier: WeaponTier) {
        let reduced = settings.reducedFlashing
        let duration = reduced ? 0.06 : 0.11
        for offset in PrimaryWeaponFeedback.muzzleOffsets(for: tier) {
            let flare = SKShapeNode(rectOf: .init(width: 5, height: 18), cornerRadius: 2.5)
            flare.name = "primary-muzzle-flash"
            flare.position = .init(x: player.position.x + offset, y: player.position.y + 38)
            flare.fillColor = settings.highContrastProjectiles ? .white : .cyan
            flare.strokeColor = settings.highContrastProjectiles ? .cyan : .white
            flare.lineWidth = 1.5
            flare.glowWidth = reduced ? 0 : 2
            flare.alpha = reduced ? 0.48 : 0.92
            flare.blendMode = .add
            flare.zPosition = 75
            effects.addChild(flare)
            flare.run(.sequence([
                .group([
                    .moveBy(x: 0, y: reduced ? 5 : 12, duration: duration),
                    .scaleY(to: reduced ? 1.08 : 1.45, duration: duration),
                    .fadeOut(withDuration: duration),
                ]),
                .removeFromParent(),
            ]))
        }
    }

    private func makeMissileLaunch() {
        let reduced = settings.reducedFlashing
        let duration = reduced ? 0.08 : 0.16
        let flare = SKShapeNode(circleOfRadius: 7)
        flare.name = "missile-launch-flare"
        flare.position = .init(x: player.position.x, y: player.position.y + 34)
        flare.fillColor = settings.highContrastProjectiles ? .white : .systemOrange
        flare.strokeColor = settings.highContrastProjectiles ? .systemOrange : .white
        flare.lineWidth = 2
        flare.glowWidth = reduced ? 0 : 2
        flare.alpha = reduced ? 0.48 : 0.92
        flare.blendMode = .add
        flare.zPosition = 70
        effects.addChild(flare)
        flare.run(.sequence([
            .group([
                .moveBy(x: 0, y: reduced ? 5 : 12, duration: duration),
                .scale(to: reduced ? 1.35 : 2.6, duration: duration),
                .fadeOut(withDuration: duration),
            ]),
            .removeFromParent(),
        ]))
    }

    private func makeBombDetonation() {
        let reduced = settings.reducedFlashing
        let duration = reduced ? 0.18 : 0.35
        let ring = SKShapeNode(circleOfRadius: 20)
        ring.name = "bomb-detonation-ring"
        ring.position = player.position
        ring.fillColor = .clear
        ring.strokeColor = settings.highContrastProjectiles ? .white : .systemOrange
        ring.lineWidth = reduced ? 4 : 8
        ring.glowWidth = reduced ? 0 : 3
        ring.alpha = reduced ? 0.34 : 0.82
        ring.blendMode = .add
        ring.zPosition = 90
        effects.addChild(ring)
        ring.run(.sequence([
            .group([
                .scale(to: reduced ? 7 : 30, duration: duration),
                .fadeOut(withDuration: duration),
            ]),
            .removeFromParent(),
        ]))
    }

    private func makeBackdrop(in parent: SKNode) {
        let arena = SKShapeNode(rect: .init(x: Arena.minX, y: Arena.minY, width: Arena.maxX - Arena.minX, height: Arena.maxY - Arena.minY))
        arena.fillColor = SKColor(calibratedRed: 0.012, green: 0.018, blue: 0.07, alpha: 1)
        arena.strokeColor = SKColor(calibratedRed: 0.08, green: 0.5, blue: 0.62, alpha: 0.5)
        arena.lineWidth = 2
        arena.zPosition = -100
        parent.addChild(arena)
        let mask = SKShapeNode(rect: .init(x: Arena.minX, y: Arena.minY, width: Arena.maxX - Arena.minX, height: Arena.maxY - Arena.minY))
        mask.fillColor = .white
        backgroundCrop.maskNode = mask
        backgroundCrop.zPosition = -98
        parent.addChild(backgroundCrop)
        for index in 0..<3 {
            let layer = SKSpriteNode()
            layer.position = .init(x: 720, y: 450)
            layer.size = .init(width: 1_306, height: 816)
            layer.alpha = index == 0 ? 1 : (index == 1 ? 0.68 : 0.42)
            layer.blendMode = index == 0 ? .replace : .add
            backgroundCrop.addChild(layer)
            backgroundLayers.append(layer)
        }
        var generator = SeededGenerator(seed: 0x5354415253)
        for _ in 0..<150 {
            let star = SKShapeNode(circleOfRadius: generator.unitDouble() * 1.4 + 0.4)
            star.fillColor = generator.unitDouble() > 0.82 ? .systemIndigo : .white
            star.strokeColor = .clear
            star.alpha = generator.unitDouble() * 0.65 + 0.25
            star.position = .init(x: Arena.minX + generator.unitDouble() * (Arena.maxX - Arena.minX), y: Arena.minY + generator.unitDouble() * (Arena.maxY - Arena.minY))
            star.zPosition = -90
            parent.addChild(star)
        }
    }

    private func updateBackground(wave: Int, tick: Int) {
        let sector = Sector.forWave(wave)
        if sector != renderedSector {
            renderedSector = sector
            let prefix: String
            switch sector {
            case .frontierAlarm: prefix = "sector-frontier-alarm"
            case .shatteredRelay: prefix = "sector-shattered-relay"
            case .umbraGate: prefix = "sector-umbra-gate"
            case .enemyInterior: prefix = "sector-enemy-interior"
            case .furnaceReach: prefix = "sector-furnace-reach"
            case .lastVector: prefix = "sector-last-vector"
            }
            for (index, suffix) in ["far", "middle", "near"].enumerated() {
                backgroundLayers[index].texture = texture(named: "\(prefix)-\(suffix)")
            }
        }
        let time = Double(tick) / 60
        for (index, layer) in backgroundLayers.enumerated() {
            let amplitude = Double(index + 1) * 5
            layer.position.x = 720 + sin(time * (0.025 + Double(index) * 0.01)) * amplitude
            layer.position.y = 450 + cos(time * (0.018 + Double(index) * 0.008)) * amplitude * 0.5
        }
    }

    private func makeConsoles(in parent: SKNode) {
        struct HUDPanelMetadata { let frame: CGRect; let title: String; let titleKey: String; let accent: SKColor; let secondaryAccent: SKColor }
        for frame in [CGRect(x: 18, y: 26, width: 198, height: 848), CGRect(x: 1_224, y: 26, width: 198, height: 848)] {
            let node = SKShapeNode(rect: frame, cornerRadius: 18)
            node.name = frame == CGRect(x: 18, y: 26, width: 198, height: 848) ? "hud-left-console-shell" : "hud-right-console-shell"
            node.fillColor = SKColor(calibratedRed: 0.012, green: 0.022, blue: 0.035, alpha: 0.98)
            node.strokeColor = SKColor(calibratedRed: 0.16, green: 0.55, blue: 0.65, alpha: 0.8)
            node.lineWidth = 3
            parent.addChild(node)
            let inner = SKShapeNode(rect: frame.insetBy(dx: 7, dy: 7), cornerRadius: 13)
            inner.fillColor = .clear
            inner.strokeColor = .cyan.withAlphaComponent(0.08)
            inner.lineWidth = 1
            inner.zPosition = 57
            parent.addChild(inner)
            for point in [
                CGPoint(x: frame.minX + 12, y: frame.minY + 12), CGPoint(x: frame.maxX - 12, y: frame.minY + 12),
                CGPoint(x: frame.minX + 12, y: frame.maxY - 12), CGPoint(x: frame.maxX - 12, y: frame.maxY - 12)
            ] {
                let fastener = SKShapeNode(circleOfRadius: 2.5)
                fastener.position = point
                fastener.fillColor = .black
                fastener.strokeColor = .cyan.withAlphaComponent(0.38)
                fastener.lineWidth = 1
                fastener.zPosition = 61
                parent.addChild(fastener)
            }
        }

        for x in [23.0, 1_417.0] {
            let edge = SKShapeNode(rect: .init(x: x, y: 82, width: 2, height: 736), cornerRadius: 1)
            edge.fillColor = .cyan.withAlphaComponent(0.22)
            edge.strokeColor = .clear
            edge.zPosition = 59
            parent.addChild(edge)
        }
        leftAlertEdge.path = CGPath(roundedRect: .init(x: 20, y: 28, width: 194, height: 844), cornerWidth: 16, cornerHeight: 16, transform: nil)
        leftAlertEdge.name = "hud-left-alert-edge"
        leftAlertEdge.fillColor = .clear; leftAlertEdge.strokeColor = .systemRed; leftAlertEdge.lineWidth = 5; leftAlertEdge.alpha = 0; leftAlertEdge.zPosition = 62
        parent.addChild(leftAlertEdge)
        rightAlertEdge.path = CGPath(roundedRect: .init(x: 1_226, y: 28, width: 194, height: 844), cornerWidth: 16, cornerHeight: 16, transform: nil)
        rightAlertEdge.name = "hud-right-alert-edge"
        rightAlertEdge.fillColor = .clear; rightAlertEdge.strokeColor = .systemOrange; rightAlertEdge.lineWidth = 5; rightAlertEdge.alpha = 0; rightAlertEdge.zPosition = 62
        parent.addChild(rightAlertEdge)

        for section in [
            HUDPanelMetadata(
                frame: .init(x: 32, y: 678, width: 170, height: 164),
                title: "VESSEL",
                titleKey: "vessel",
                accent: .systemCyan,
                secondaryAccent: .systemGreen
            ),
            HUDPanelMetadata(
                frame: .init(x: 32, y: 388, width: 170, height: 270),
                title: "TACTICAL",
                titleKey: "tactical",
                accent: .systemGreen,
                secondaryAccent: .systemTeal
            ),
            HUDPanelMetadata(
                frame: .init(x: 32, y: 70, width: 170, height: 298),
                title: "CHECKPOINT",
                titleKey: "checkpoint",
                accent: .systemYellow,
                secondaryAccent: .systemOrange
            ),
            HUDPanelMetadata(
                frame: .init(x: 1_238, y: 616, width: 170, height: 226),
                title: "MISSION",
                titleKey: "mission",
                accent: .systemOrange,
                secondaryAccent: .systemYellow
            ),
            HUDPanelMetadata(
                frame: .init(x: 1_238, y: 360, width: 170, height: 236),
                title: "SCORE",
                titleKey: "score",
                accent: .systemOrange,
                secondaryAccent: .systemPink
            ),
            HUDPanelMetadata(
                frame: .init(x: 1_238, y: 70, width: 170, height: 270),
                title: "ORDNANCE",
                titleKey: "ordnance",
                accent: .systemPink,
                secondaryAccent: .systemCyan
            )
        ] {
            addRailPanel(section.frame, title: section.title, titleKey: section.titleKey, accent: section.accent, secondaryAccent: section.secondaryAccent, to: parent)
        }

        addLabel("leftHeader", text: "VESSEL SYSTEMS", at: .init(x: 117, y: 813), alignment: .center, size: 13, color: .white)
        addLabel("shield", at: .init(x: 117, y: 766), alignment: .center)
        addLabel("shieldStatus", at: .init(x: 117, y: 704), alignment: .center, size: 12)

        addLabel("primaryCaption", text: "PRIMARY ARRAY", at: .init(x: 117, y: 626), alignment: .center, size: 12, color: .white)
        addLabel("weapon", at: .init(x: 117, y: 581), alignment: .center)
        for index in 0..<4 {
            let pip = SKShapeNode(rect: .init(x: 54 + Double(index) * 32, y: 538, width: 24, height: 10), cornerRadius: 3)
            pip.name = "hud-weapon-pip-\(index + 1)"
            pip.lineWidth = 1.5
            pip.zPosition = 60
            parent.addChild(pip)
            weaponTierPips.append(pip)
        }
        addLabel("tetherCaption", text: "RETRIEVAL LINK", at: .init(x: 117, y: 479), alignment: .center, size: 12, color: .white)
        addLabel("tether", at: .init(x: 125, y: 431), alignment: .center, size: 14)
        tetherIndicator.position = .init(x: 55, y: 438)
        tetherIndicator.strokeColor = .clear
        tetherIndicator.glowWidth = 1.5
        tetherIndicator.zPosition = 60
        parent.addChild(tetherIndicator)
        let tetherMeterBackground = SKShapeNode(rect: .init(x: 47, y: 409, width: 5, height: 112), cornerRadius: 2.5)
        tetherMeterBackground.fillColor = .black.withAlphaComponent(0.72); tetherMeterBackground.strokeColor = .cyan.withAlphaComponent(0.24); tetherMeterBackground.zPosition = 59
        parent.addChild(tetherMeterBackground)
        tetherMeterFill.fillColor = .systemYellow; tetherMeterFill.strokeColor = .clear; tetherMeterFill.zPosition = 60
        parent.addChild(tetherMeterFill)

        addLabel("ledgerCaption", text: "CHECKPOINT LEDGER", at: .init(x: 117, y: 330), alignment: .center, size: 12, color: .white)
        addLabel("banked", at: .init(x: 117, y: 273), alignment: .center, size: 14)
        addLabel("atRisk", at: .init(x: 117, y: 221), alignment: .center, size: 14, color: .systemYellow)
        addLabel("ledgerNote", text: "BANKS AT RELAY", at: .init(x: 117, y: 126), alignment: .center, size: 11, color: .cyan.withAlphaComponent(0.62))
        let riskMeterBackground = SKShapeNode(rect: .init(x: 52, y: 177, width: 132, height: 6), cornerRadius: 3)
        riskMeterBackground.fillColor = .black.withAlphaComponent(0.72); riskMeterBackground.strokeColor = .systemYellow.withAlphaComponent(0.25); riskMeterBackground.zPosition = 59
        parent.addChild(riskMeterBackground)
        riskMeterFill.fillColor = .systemYellow; riskMeterFill.strokeColor = .clear; riskMeterFill.zPosition = 60
        parent.addChild(riskMeterFill)

        addLabel("rightHeader", text: "MISSION", at: .init(x: 1_323, y: 813), alignment: .center, size: 13, color: .white)
        addLabel("sector", at: .init(x: 1_323, y: 769), alignment: .center, size: 14)
        addLabel("wave", at: .init(x: 1_323, y: 733), alignment: .center, size: 17)
        addLabel("sectorProgress", at: .init(x: 1_323, y: 703), alignment: .center, size: 11, color: .white.withAlphaComponent(0.68))
        addLabel("difficulty", at: .init(x: 1_323, y: 648), alignment: .center, size: 13, color: .systemYellow)
        for index in 0..<3 {
            let pip = SKShapeNode(rect: .init(x: 1_290 + Double(index) * 24, y: 627, width: 18, height: 5), cornerRadius: 2.5)
            pip.name = "hud-threat-pip-\(index + 1)"; pip.lineWidth = 1; pip.zPosition = 60
            parent.addChild(pip); threatPips.append(pip)
        }

        addLabel("scoreCaption", text: "RUN TELEMETRY", at: .init(x: 1_323, y: 565), alignment: .center, size: 12, color: .white)
        addLabel("score", at: .init(x: 1_323, y: 521), alignment: .center, size: 16)
        addLabel("hostiles", at: .init(x: 1_323, y: 478), alignment: .center, size: 14)
        addLabel("inbound", at: .init(x: 1_323, y: 452), alignment: .center, size: 11, color: .white.withAlphaComponent(0.72))
        for index in 0..<3 {
            let pip = SKShapeNode(rect: .init(x: 1_294 + Double(index) * 22, y: 432, width: 16, height: 4), cornerRadius: 2)
            pip.name = "hud-inbound-pip-\(index + 1)"; pip.lineWidth = 1; pip.zPosition = 60
            parent.addChild(pip); inboundFirePips.append(pip)
        }
        addLabel("combo", at: .init(x: 1_323, y: 407), alignment: .center, size: 16, color: .systemYellow)
        addLabel("comboState", at: .init(x: 1_323, y: 379), alignment: .center, size: 10, color: .systemYellow.withAlphaComponent(0.64))

        addLabel("ordnanceCaption", text: "ORDNANCE", at: .init(x: 1_323, y: 309), alignment: .center, size: 12, color: .white)
        addLabel("missiles", at: .init(x: 1_323, y: 209), alignment: .center, size: 16)
        addLabel("bombs", at: .init(x: 1_323, y: 133), alignment: .center, size: 16)
        addLabel("boss", at: .init(x: 720, y: 790), alignment: .center, size: 18)
        let shieldMeterBackground = SKShapeNode(rect: .init(x: 52, y: 732, width: 132, height: 12), cornerRadius: 6)
        shieldMeterBackground.fillColor = .black.withAlphaComponent(0.7); shieldMeterBackground.strokeColor = .cyan.withAlphaComponent(0.45); shieldMeterBackground.zPosition = 59
        hud.addChild(shieldMeterBackground)
        shieldMeterFill.name = "hud-shield-meter-fill"
        shieldMeterFill.fillColor = .cyan; shieldMeterFill.strokeColor = .clear; shieldMeterFill.zPosition = 60
        hud.addChild(shieldMeterFill)
        let campaignMeterBackground = SKShapeNode(rect: .init(x: 1_258, y: 681, width: 132, height: 8), cornerRadius: 4)
        campaignMeterBackground.fillColor = .black.withAlphaComponent(0.7); campaignMeterBackground.strokeColor = .cyan.withAlphaComponent(0.32); campaignMeterBackground.zPosition = 59
        hud.addChild(campaignMeterBackground)
        campaignMeterFill.fillColor = .cyan; campaignMeterFill.strokeColor = .clear; campaignMeterFill.zPosition = 60
        hud.addChild(campaignMeterFill)
        bossMeterBackground.path = CGPath(roundedRect: .init(x: 590, y: 760, width: 260, height: 10), cornerWidth: 5, cornerHeight: 5, transform: nil)
        bossMeterBackground.fillColor = .black.withAlphaComponent(0.72); bossMeterBackground.strokeColor = .systemPink.withAlphaComponent(0.5); bossMeterBackground.zPosition = 59
        hud.addChild(bossMeterBackground)
        bossMeterFill.fillColor = .systemPink; bossMeterFill.strokeColor = .clear; bossMeterFill.zPosition = 60
        hud.addChild(bossMeterFill)
        for (name, position) in [("pickup-missile", CGPoint(x: 1_323, y: 254)), ("pickup-bomb", CGPoint(x: 1_323, y: 178))] {
            let icon = SKSpriteNode(texture: texture(named: name))
            icon.position = position; icon.size = .init(width: 34, height: 34); icon.zPosition = 60
            hud.addChild(icon)
        }
        for index in 0..<5 {
            let missilePip = SKShapeNode(rect: .init(x: 1_278 + Double(index) * 20, y: 190, width: 14, height: 4), cornerRadius: 2)
            missilePip.name = "hud-missile-pip-\(index + 1)"; missilePip.lineWidth = 1; missilePip.zPosition = 60
            hud.addChild(missilePip); missileStockPips.append(missilePip)
            let bombPip = SKShapeNode(rect: .init(x: 1_278 + Double(index) * 20, y: 114, width: 14, height: 4), cornerRadius: 2)
            bombPip.name = "hud-bomb-pip-\(index + 1)"; bombPip.lineWidth = 1; bombPip.zPosition = 60
            hud.addChild(bombPip); bombStockPips.append(bombPip)
        }
    }

    private func addRailPanel(
        _ frame: CGRect,
        title: String,
        titleKey: String,
        accent: SKColor,
        secondaryAccent: SKColor,
        to parent: SKNode
    ) {
        let panel = SKShapeNode(rect: frame, cornerRadius: 10)
        panel.name = "hud-\(titleKey)-panel"
        panel.fillColor = SKColor(calibratedRed: 0.018, green: 0.035, blue: 0.055, alpha: 0.88)
        panel.strokeColor = accent.withAlphaComponent(0.26)
        panel.lineWidth = 1.5
        panel.zPosition = 58
        parent.addChild(panel)
        let titleNode = SKLabelNode(fontNamed: "Menlo-Bold")
        titleNode.name = "hud-\(titleKey)-panel-title"
        titleNode.text = title
        titleNode.fontSize = 8
        titleNode.fontColor = accent.withAlphaComponent(0.88)
        titleNode.horizontalAlignmentMode = .left
        titleNode.verticalAlignmentMode = .center
        titleNode.position = CGPoint(x: frame.minX + 10, y: frame.maxY - 17)
        parent.addChild(titleNode)
        let titleCap = SKShapeNode(rect: .init(x: frame.minX + 10, y: frame.maxY - 26, width: 72, height: 1))
        titleCap.fillColor = secondaryAccent.withAlphaComponent(0.62)
        titleCap.strokeColor = .clear
        titleCap.zPosition = 60
        titleCap.name = "hud-\(titleKey)-panel-title-cap"
        parent.addChild(titleCap)
        let titleUnderline = SKShapeNode(rect: .init(x: frame.minX + 10, y: frame.maxY - 20, width: frame.width - 20, height: 0.8))
        titleUnderline.fillColor = accent.withAlphaComponent(0.8)
        titleUnderline.strokeColor = .clear
        titleUnderline.zPosition = 60
        titleUnderline.name = "hud-\(titleKey)-panel-title-underline"
        parent.addChild(titleUnderline)
        let titleAccent = SKShapeNode(
            rect: .init(x: frame.minX + frame.width - 8, y: frame.minY + 8, width: 3, height: frame.height - 16),
            cornerRadius: 1.6
        )
        titleAccent.name = "hud-\(titleKey)-panel-rail-accent"
        titleAccent.fillColor = accent.withAlphaComponent(0.3)
        titleAccent.strokeColor = .clear
        titleAccent.zPosition = 60
        parent.addChild(titleAccent)
        let headerRule = SKShapeNode(rect: .init(x: frame.minX + 14, y: frame.maxY - 42, width: frame.width - 28, height: 1))
        headerRule.fillColor = .cyan.withAlphaComponent(0.18)
        headerRule.strokeColor = .clear
        headerRule.zPosition = 59
        parent.addChild(headerRule)
        let panelDivider = SKShapeNode(rect: .init(x: frame.minX + 6, y: frame.maxY - 12, width: 2, height: 7), cornerRadius: 1.5)
        panelDivider.fillColor = secondaryAccent.withAlphaComponent(0.55)
        panelDivider.strokeColor = .clear
        panelDivider.zPosition = 60
        panelDivider.name = "hud-\(titleKey)-panel-divider"
        parent.addChild(panelDivider)
        let cornerMark = SKShapeNode(rect: .init(x: frame.minX + 7, y: frame.minY + 6, width: 3, height: 9), cornerRadius: 1.5)
        cornerMark.fillColor = accent.withAlphaComponent(0.7)
        cornerMark.strokeColor = .clear
        cornerMark.zPosition = 60
        cornerMark.name = "hud-\(titleKey)-panel-corner"
        parent.addChild(cornerMark)
        let panelBase = SKShapeNode(rect: .init(x: frame.minX + 9, y: frame.minY + 9, width: frame.width - 18, height: frame.height - 18), cornerRadius: 8)
        panelBase.fillColor = .clear
        panelBase.strokeColor = accent.withAlphaComponent(0.16)
        panelBase.lineWidth = 0.8
        panelBase.name = "hud-\(titleKey)-panel-glyph"
        panelBase.zPosition = 58
        parent.addChild(panelBase)
        let headerGlow = SKShapeNode(rect: .init(x: frame.minX + 10, y: frame.maxY - 34, width: frame.width - 20, height: 18), cornerRadius: 4)
        headerGlow.fillColor = SKColor(calibratedRed: 0.002, green: 0.018, blue: 0.03, alpha: 0.34)
        headerGlow.strokeColor = .clear
        headerGlow.zPosition = 57
        headerGlow.name = "hud-\(titleKey)-panel-header-glow"
        parent.addChild(headerGlow)
    }

    private func addLabel(
        _ key: String,
        text: String? = nil,
        at position: CGPoint,
        alignment: SKLabelHorizontalAlignmentMode,
        size: CGFloat = 20,
        color: SKColor = .cyan
    ) {
        let label = SKLabelNode(fontNamed: "Menlo-Bold")
        label.name = "hud-label-\(key)"
        label.text = text
        label.fontSize = size; label.fontColor = color; label.horizontalAlignmentMode = alignment; label.position = position; label.zPosition = 60
        hud.addChild(label); labels[key] = label
    }

    private func pulseRail(_ rail: SKShapeNode, color: SKColor) {
        rail.removeAllActions()
        rail.strokeColor = color
        rail.alpha = settings.reducedFlashing ? 0.46 : 0.82
        rail.run(.sequence([
            .fadeAlpha(to: settings.reducedFlashing ? 0.24 : 0.42, duration: 0.16),
            .fadeOut(withDuration: 0.42)
        ]))
    }

    private func makeScoreCelebration(delta: Int, combo: Int) {
        pulseRail(rightAlertEdge, color: .systemYellow)
        hud.childNode(withName: "hud-score-delta")?.removeFromParent()

        let deltaLabel = SKLabelNode(fontNamed: "Menlo-Bold")
        deltaLabel.name = "hud-score-delta"
        deltaLabel.text = combo > 1 ? "+\(delta)  ×\(combo) CHAIN" : "+\(delta)"
        deltaLabel.fontSize = 11
        deltaLabel.fontColor = .systemYellow
        deltaLabel.horizontalAlignmentMode = .center
        deltaLabel.verticalAlignmentMode = .center
        deltaLabel.position = .init(x: 1_323, y: 496)
        deltaLabel.zPosition = 94
        hud.addChild(deltaLabel)

        if settings.reducedFlashing {
            deltaLabel.run(.sequence([.wait(forDuration: 0.28), .fadeOut(withDuration: 0.32), .removeFromParent()]))
        } else {
            labels["score"]?.run(.sequence([.scale(to: 1.12, duration: 0.08), .scale(to: 1, duration: 0.16)]))
            deltaLabel.run(.sequence([
                .group([.moveBy(x: 0, y: 7, duration: 0.68), .sequence([.wait(forDuration: 0.28), .fadeOut(withDuration: 0.4)])]),
                .removeFromParent()
            ]))
        }
    }

    private func makeShieldDamageFeedback(amount: Double) {
        guard amount.isFinite else { return }
        hud.childNode(withName: "hud-shield-delta")?.removeFromParent()
        let magnitude = Int(min(max(amount, 0), 999).rounded())
        let label = SKLabelNode(fontNamed: "Menlo-Bold")
        label.name = "hud-shield-delta"
        label.text = "SHIELD -" + String(magnitude)
        label.fontSize = 11
        label.fontColor = .systemRed
        label.horizontalAlignmentMode = .center
        label.verticalAlignmentMode = .center
        label.position = .init(x: 117, y: 790)
        label.zPosition = 94
        label.alpha = settings.reducedFlashing ? 0.68 : 1
        hud.addChild(label)
        if settings.reducedFlashing {
            label.run(.sequence([.wait(forDuration: 0.2), .fadeOut(withDuration: 0.3), .removeFromParent()]))
        } else {
            labels["shield"]?.run(.sequence([.scale(to: 1.08, duration: 0.07), .scale(to: 1, duration: 0.14)]))
            label.run(.sequence([
                .group([.moveBy(x: 0, y: 4, duration: 0.55), .sequence([.wait(forDuration: 0.2), .fadeOut(withDuration: 0.35)])]),
                .removeFromParent(),
            ]))
        }
    }

    private func makePrimaryDowngradeFeedback(previous: GameSnapshot?, current: GameSnapshot) {
        guard let message = PrimaryDamagePresentation.message(
            previous: previous?.hud.weaponTier,
            current: current.hud.weaponTier
        ) else { return }
        hud.childNode(withName: "hud-primary-downgrade")?.removeFromParent()
        hud.childNode(withName: "hud-pickup-feedback")?.removeFromParent()
        let label = SKLabelNode(fontNamed: "Menlo-Bold")
        label.name = "hud-primary-downgrade"
        label.text = message
        label.fontSize = 11
        label.fontColor = .systemOrange
        label.horizontalAlignmentMode = .center
        label.verticalAlignmentMode = .center
        label.position = .init(x: 117, y: 510)
        label.zPosition = 94
        label.alpha = settings.reducedFlashing ? 0.68 : 1
        hud.addChild(label)
        if settings.reducedFlashing {
            label.run(.sequence([.wait(forDuration: 0.2), .fadeOut(withDuration: 0.3), .removeFromParent()]))
        } else {
            labels["weapon"]?.run(.sequence([.scale(to: 1.08, duration: 0.07), .scale(to: 1, duration: 0.14)]))
            label.run(.sequence([
                .group([.moveBy(x: 0, y: 4, duration: 0.55), .sequence([.wait(forDuration: 0.2), .fadeOut(withDuration: 0.35)])]),
                .removeFromParent(),
            ]))
        }
    }

    private func makeChainBreakFeedback(previous: GameSnapshot?, current: GameSnapshot) {
        guard current.player.alive,
              let message = ChainDamagePresentation.message(previous: previous?.hud.combo, current: current.hud.combo)
        else { return }
        pulseRail(rightAlertEdge, color: .systemOrange)
        hud.childNode(withName: "hud-chain-break")?.removeFromParent()

        let plate = SKShapeNode(rect: .init(x: 1_250, y: 363, width: 146, height: 31), cornerRadius: 4)
        plate.name = "hud-chain-break"
        plate.fillColor = SKColor(calibratedRed: 0.018, green: 0.035, blue: 0.055, alpha: 0.96)
        plate.strokeColor = .systemOrange.withAlphaComponent(settings.reducedFlashing ? 0.46 : 0.72)
        plate.lineWidth = 1
        plate.zPosition = 93
        plate.alpha = settings.reducedFlashing ? 0.78 : 1
        hud.addChild(plate)

        let label = SKLabelNode(fontNamed: "Menlo-Bold")
        label.name = "hud-chain-break-label"
        label.text = message
        label.fontSize = 11
        label.fontColor = .systemOrange
        label.horizontalAlignmentMode = .center
        label.verticalAlignmentMode = .center
        label.position = .init(x: 1_323, y: 379)
        label.zPosition = 1
        plate.addChild(label)

        if settings.reducedFlashing {
            plate.run(.sequence([.wait(forDuration: 0.2), .fadeOut(withDuration: 0.3), .removeFromParent()]))
        } else {
            labels["combo"]?.run(.sequence([.scale(to: 1.07, duration: 0.07), .scale(to: 1, duration: 0.14)]))
            plate.run(.sequence([
                .group([.moveBy(x: 0, y: 2, duration: 0.55), .sequence([.wait(forDuration: 0.2), .fadeOut(withDuration: 0.35)])]),
                .removeFromParent(),
            ]))
        }
    }

    private func makeShieldRechargeFeedback() {
        guard !settings.reducedFlashing else { return }
        labels["shieldStatus"]?.removeAllActions()
        labels["shieldStatus"]?.run(.sequence([
            .scale(to: 1.08, duration: 0.08),
            .scale(to: 1, duration: 0.16),
        ]))
        shieldMeterFill.removeAllActions()
        shieldMeterFill.run(.sequence([
            .fadeAlpha(to: 0.62, duration: 0.08),
            .fadeAlpha(to: 1, duration: 0.16),
        ]))
    }

    private func makeTetherCaptureFeedback(kind: PickupKind, at position: CGPoint) {
        let reduced = settings.reducedFlashing
        let capture = SKSpriteNode(texture: texture(named: "effect-explosion"))
        capture.name = "tether-capture-flare"
        capture.position = position
        capture.size = .init(width: 46, height: 46)
        capture.color = settings.highContrastProjectiles ? .white : .cyan
        capture.colorBlendFactor = settings.highContrastProjectiles ? 0.9 : 0.75
        capture.blendMode = reduced ? .alpha : .add
        capture.alpha = reduced ? 0.42 : 0.96
        capture.zPosition = 74
        effects.addChild(capture)
        let scale: CGFloat = reduced ? 1.12 : 1.55
        let scaleDuration = reduced ? 0.1 : 0.18
        let fadeDuration = reduced ? 0.14 : 0.22
        capture.run(.sequence([
            .group([.scale(to: scale, duration: scaleDuration), .fadeOut(withDuration: fadeDuration)]),
            .removeFromParent(),
        ]))

        hud.childNode(withName: "hud-tether-salvage")?.removeFromParent()
        let label = SKLabelNode(fontNamed: "Menlo-Bold")
        label.name = "hud-tether-salvage"
        label.text = "SALVAGE  \(kind.rawValue.uppercased())"
        label.fontSize = 11
        label.fontColor = settings.highContrastProjectiles ? .white : .cyan
        label.horizontalAlignmentMode = .center
        label.verticalAlignmentMode = .center
        label.position = .init(x: 117, y: 400)
        label.zPosition = 94
        label.alpha = reduced ? 0.68 : 1
        hud.addChild(label)
        if reduced {
            label.run(.sequence([.wait(forDuration: 0.28), .fadeOut(withDuration: 0.32), .removeFromParent()]))
        } else {
            labels["tether"]?.run(.sequence([.scale(to: 1.07, duration: 0.07), .scale(to: 1, duration: 0.14)]))
            label.run(.sequence([
                .group([.moveBy(x: 0, y: 4, duration: 0.6), .sequence([.wait(forDuration: 0.24), .fadeOut(withDuration: 0.36)])]),
                .removeFromParent(),
            ]))
        }
    }

    private func makePickupFeedback(kind: PickupKind, previous: GameSnapshot?, current: GameSnapshot) {
        let message: String
        let position: CGPoint
        let emphasizedLabel: String
        let rail: SKShapeNode
        switch kind {
        case .weapon:
            hud.childNode(withName: "hud-primary-downgrade")?.removeFromParent()
            let delta = previous.map { max(0, current.hud.weaponTier.rawValue - $0.hud.weaponTier.rawValue) }
            message = delta.map { $0 > 0 ? "PRIMARY +\($0)" : "PRIMARY MAX" } ?? "PRIMARY UPDATED"
            position = .init(x: 117, y: 510)
            emphasizedLabel = "weapon"
            rail = leftAlertEdge
        case .shield:
            let delta = previous.map { max(0, Int((current.hud.shield - $0.hud.shield).rounded())) }
            message = delta.map { $0 > 0 ? "SHIELD +\($0)" : "SHIELD FULL" } ?? "SHIELD RESTORED"
            position = .init(x: 117, y: 790)
            emphasizedLabel = "shield"
            rail = leftAlertEdge
        case .missile:
            let delta = previous.map { max(0, current.hud.missiles - $0.hud.missiles) }
            message = delta.map { $0 > 0 ? "MISSILES +\($0)" : "MISSILES FULL" } ?? "MISSILES LOADED"
            position = .init(x: 1_323, y: 285)
            emphasizedLabel = "missiles"
            rail = rightAlertEdge
        case .bomb:
            let delta = previous.map { max(0, current.hud.bombs - $0.hud.bombs) }
            message = delta.map { $0 > 0 ? "BOMBS +\($0)" : "BOMBS FULL" } ?? "BOMBS LOADED"
            position = .init(x: 1_323, y: 285)
            emphasizedLabel = "bombs"
            rail = rightAlertEdge
        }

        pulseRail(rail, color: .systemGreen)
        hud.childNode(withName: "hud-pickup-feedback")?.removeFromParent()
        let label = SKLabelNode(fontNamed: "Menlo-Bold")
        label.name = "hud-pickup-feedback"
        label.text = message
        label.fontSize = 11
        label.fontColor = settings.highContrastProjectiles ? .white : .systemGreen
        label.horizontalAlignmentMode = .center
        label.verticalAlignmentMode = .center
        label.position = position
        label.zPosition = 94
        label.alpha = settings.reducedFlashing ? 0.68 : 1
        hud.addChild(label)
        if settings.reducedFlashing {
            label.run(.sequence([.wait(forDuration: 0.28), .fadeOut(withDuration: 0.32), .removeFromParent()]))
        } else {
            labels[emphasizedLabel]?.run(.sequence([.scale(to: 1.08, duration: 0.07), .scale(to: 1, duration: 0.14)]))
            label.run(.sequence([
                .group([.moveBy(x: 0, y: 4, duration: 0.6), .sequence([.wait(forDuration: 0.24), .fadeOut(withDuration: 0.36)])]),
                .removeFromParent(),
            ]))
        }
    }

    private func makeImpactSpark(at position: CGPoint, boss: Bool) {
        let reduced = settings.reducedFlashing
        let ring = SKShapeNode(circleOfRadius: boss ? 11 : 7)
        ring.name = "impact-ring"
        ring.position = position
        ring.fillColor = .clear
        ring.strokeColor = .white
        ring.lineWidth = reduced ? 1.5 : (boss ? 3 : 2)
        ring.glowWidth = reduced ? 0 : 2
        ring.alpha = reduced ? 0.42 : 0.94
        ring.zPosition = 72
        effects.addChild(ring)
        let scale: CGFloat = reduced ? (boss ? 1.55 : 1.35) : (boss ? 2.2 : 1.75)
        let ringDuration = reduced ? 0.1 : 0.14
        ring.run(.sequence([
            .group([.scale(to: scale, duration: ringDuration), .fadeOut(withDuration: ringDuration)]),
            .removeFromParent()
        ]))
        let shardCount = reduced ? (boss ? 2 : 1) : (boss ? 5 : 3)
        for index in 0..<shardCount {
            let shard = SKShapeNode(rectOf: .init(width: 3, height: boss ? 13 : 8), cornerRadius: 1.5)
            shard.name = "impact-shard"
            shard.position = position
            shard.fillColor = index.isMultiple(of: 2) ? .cyan : .systemOrange
            shard.strokeColor = .clear
            shard.alpha = reduced ? 0.38 : 0.92
            shard.zRotation = Double(index) * (Double.pi * 2 / Double(shardCount))
            shard.zPosition = 72
            effects.addChild(shard)
            let angle = shard.zRotation
            let distance: CGFloat = reduced ? (boss ? 18 : 12) : (boss ? 34 : 22)
            let duration = reduced ? 0.1 : 0.18
            shard.run(.sequence([
                .group([.moveBy(x: cos(angle) * distance, y: sin(angle) * distance, duration: duration), .fadeOut(withDuration: duration)]),
                .removeFromParent()
            ]))
        }
    }

    private func makeMajorAnnouncement(
        _ text: String,
        symbol: String,
        subtitle: String,
        color: SKColor
    ) {
        effects.childNode(withName: "major-announcement")?.removeFromParent()
        let reduced = settings.reducedFlashing
        let announcement = SKNode()
        announcement.name = "major-announcement"
        announcement.position = .init(x: 720, y: 560)
        announcement.zPosition = 92
        announcement.alpha = reduced ? 0.78 : 0.96
        effects.addChild(announcement)

        let plate = SKShapeNode(rectOf: .init(width: 320, height: 62), cornerRadius: 8)
        plate.name = "major-announcement-plate"
        plate.fillColor = .black.withAlphaComponent(reduced ? 0.76 : 0.86)
        plate.strokeColor = settings.highContrastProjectiles ? .white : color
        plate.lineWidth = reduced ? 1.5 : 2
        plate.zPosition = 0
        announcement.addChild(plate)

        let title = SKLabelNode(fontNamed: "Menlo-Bold")
        title.name = "major-announcement-title"
        title.text = "\(symbol)  \(text)"
        title.fontSize = 20
        title.fontColor = .white
        title.horizontalAlignmentMode = .center
        title.verticalAlignmentMode = .center
        title.position = .init(x: 0, y: 9)
        title.zPosition = 1
        announcement.addChild(title)

        let detail = SKLabelNode(fontNamed: "Menlo-Bold")
        detail.name = "major-announcement-subtitle"
        detail.text = subtitle
        detail.fontSize = 10
        detail.fontColor = settings.highContrastProjectiles ? .white.withAlphaComponent(0.82) : color.withAlphaComponent(0.92)
        detail.horizontalAlignmentMode = .center
        detail.verticalAlignmentMode = .center
        detail.position = .init(x: 0, y: -16)
        detail.zPosition = 1
        announcement.addChild(detail)

        if reduced {
            announcement.run(.sequence([
                .wait(forDuration: 0.28),
                .fadeOut(withDuration: 0.32),
                .removeFromParent(),
            ]))
        } else {
            announcement.setScale(0.94)
            announcement.run(.sequence([
                .scale(to: 1, duration: 0.12),
                .wait(forDuration: 0.42),
                .group([.moveBy(x: 0, y: 6, duration: 0.3), .fadeOut(withDuration: 0.3)]),
                .removeFromParent(),
            ]))
        }
    }

    private func makeExplosion(at position: CGPoint, large: Bool = false) {
        let reduced = settings.reducedFlashing
        if let explosionTexture = texture(named: "effect-explosion") {
            let blast = SKSpriteNode(texture: explosionTexture)
            blast.name = "explosion-blast"
            blast.position = position; blast.size = large ? .init(width: 220, height: 220) : .init(width: 82, height: 82)
            blast.zPosition = 70
            blast.blendMode = reduced ? .alpha : .add
            blast.alpha = reduced ? 0.42 : 0.95
            effects.addChild(blast)
            let duration = reduced ? (large ? 0.32 : 0.16) : (large ? 0.62 : 0.3)
            blast.run(.sequence([.group([.scale(to: reduced ? 1.12 : 1.35, duration: duration), .fadeOut(withDuration: duration)]), .removeFromParent()]))
        }
        if let debrisTexture = texture(named: "effect-debris") {
            let debris = SKSpriteNode(texture: debrisTexture)
            debris.name = "explosion-debris"
            debris.position = position; debris.size = large ? .init(width: 180, height: 180) : .init(width: 68, height: 68)
            debris.zPosition = 69
            debris.alpha = reduced ? 0.48 : 0.92
            effects.addChild(debris)
            let duration = reduced ? (large ? 0.4 : 0.2) : (large ? 0.75 : 0.38)
            debris.run(.sequence([.group([.rotate(byAngle: .pi * (reduced ? 0.25 : 0.8), duration: duration), .scale(to: reduced ? 1.12 : 1.45, duration: duration), .fadeOut(withDuration: duration)]), .removeFromParent()]))
        }
        let count = reduced ? (large ? 12 : 4) : (large ? 42 : 14)
        for index in 0..<count {
            let spark = SKShapeNode(circleOfRadius: reduced ? (large ? 3 : 2) : (large ? 5 : 3))
            spark.name = "explosion-spark"
            spark.fillColor = index.isMultiple(of: 3) ? .white : .systemOrange
            spark.strokeColor = .clear; spark.position = position; spark.zPosition = 70
            spark.alpha = reduced ? 0.4 : 0.9
            effects.addChild(spark)
            let angle = Double(index) / Double(count) * Double.pi * 2
            let baseDistance = reduced ? (large ? 100 : 32) : (large ? 220 : 65)
            let distance = CGFloat(baseDistance + (index % 5) * (reduced ? 4 : 8))
            let duration = reduced ? (large ? 0.35 : 0.16) : (large ? 0.7 : 0.3)
            spark.run(.sequence([.group([.moveBy(x: cos(angle) * distance, y: sin(angle) * distance, duration: duration), .fadeOut(withDuration: duration)]), .removeFromParent()]))
        }
    }

    private func makePlayerDestructionFeedback(at position: CGPoint) {
        let textures = (1...4).compactMap { texture(named: "player-destroy-\($0)") }
        guard let texture = settings.reducedFlashing ? textures.last : textures.first else { return }
        let destruction = SKSpriteNode(texture: texture)
        destruction.name = settings.reducedFlashing ? "player-destruction-static" : "player-destruction-animated"
        destruction.position = position
        destruction.size = .init(width: 78, height: 96)
        destruction.zPosition = 72
        destruction.blendMode = .alpha
        destruction.alpha = settings.reducedFlashing ? 0.58 : 1
        effects.addChild(destruction)

        if settings.reducedFlashing {
            destruction.run(.sequence([
                .wait(forDuration: 0.08),
                .fadeOut(withDuration: 0.22),
                .removeFromParent(),
            ]))
        } else {
            destruction.run(.sequence([
                .animate(with: textures, timePerFrame: 0.09),
                .fadeOut(withDuration: 0.18),
                .removeFromParent(),
            ]))
            labels["shieldStatus"]?.removeAllActions()
            labels["shieldStatus"]?.run(.sequence([
                .scale(to: 1.08, duration: 0.08),
                .scale(to: 1, duration: 0.16),
            ]))
        }
    }

    private func makeDestructionSprite(named name: String, at position: CGPoint, size: CGSize) {
        guard let texture = texture(named: name) else { return }
        let node = SKSpriteNode(texture: texture)
        node.position = position; node.size = size; node.zPosition = 71
        effects.addChild(node)
        node.run(.sequence([.group([.scale(to: 1.25, duration: 0.2), .fadeOut(withDuration: 0.28)]), .removeFromParent()]))
    }

    private func shake(scene: SKScene, amount: CGFloat) {
        let scaled = amount * settings.screenShake
        guard scaled > 0 else { return }
        world.run(.sequence([.moveBy(x: scaled, y: -scaled * 0.5, duration: 0.025), .moveBy(x: -scaled * 1.5, y: scaled, duration: 0.035), .moveTo(x: 0, duration: 0.045), .moveTo(y: 0, duration: 0.045)]))
    }

    private func point(_ vector: Vector2) -> CGPoint { .init(x: vector.x, y: vector.y) }

    private func interpolated(previous: Vector2?, current: Vector2, alpha: Double) -> Vector2 {
        previous.map { PresentationInterpolation.vector(previous: $0, current: current, alpha: alpha) } ?? current
    }

    func preload(sector: Sector) {
        let prefix: String
        switch sector {
        case .frontierAlarm: prefix = "sector-frontier-alarm"
        case .shatteredRelay: prefix = "sector-shattered-relay"
        case .umbraGate: prefix = "sector-umbra-gate"
        case .enemyInterior: prefix = "sector-enemy-interior"
        case .furnaceReach: prefix = "sector-furnace-reach"
        case .lastVector: prefix = "sector-last-vector"
        }
        let atlasName = atlasName(for: "\(prefix)-far")
        if Bundle.main.url(forResource: atlasName, withExtension: "atlasc") != nil {
            let atlas = atlasCache[atlasName] ?? SKTextureAtlas(named: atlasName)
            atlasCache[atlasName] = atlas
            atlas.preload(completionHandler: {})
        } else {
            let textures = ["far", "middle", "near"].compactMap { texture(named: "\(prefix)-\($0)") }
            SKTexture.preload(textures, withCompletionHandler: {})
        }
    }

    private func acquire(from pool: inout [SKSpriteNode]) -> SKSpriteNode {
        let node = pool.popLast() ?? SKSpriteNode()
        node.removeAllActions()
        node.alpha = 1
        node.color = .white
        node.colorBlendFactor = 0
        node.zRotation = 0
        node.setScale(1)
        node.blendMode = .alpha
        return node
    }

    private func recycle(_ node: SKSpriteNode, into pool: inout [SKSpriteNode]) {
        node.removeFromParent()
        node.removeAllActions()
        node.texture = nil
        if pool.count < 320 { pool.append(node) }
    }

    private func texture(named name: String) -> SKTexture? {
        if let cached = textureCache[name] { return cached }
        let atlasName = atlasName(for: name)
        if Bundle.main.url(forResource: atlasName, withExtension: "atlasc") != nil {
            let atlas = atlasCache[atlasName] ?? SKTextureAtlas(named: atlasName)
            atlasCache[atlasName] = atlas
            if atlas.textureNames.contains(name) || atlas.textureNames.contains("\(name).png") {
                let loaded = atlas.textureNamed(name)
                textureCache[name] = loaded
                return loaded
            }
        }
        let developmentURL = URL(fileURLWithPath: FileManager.default.currentDirectoryPath)
            .appendingPathComponent("Resources/Art/\(name).png")
        guard let url = Bundle.main.url(forResource: name, withExtension: "png", subdirectory: "Art")
                ?? (FileManager.default.fileExists(atPath: developmentURL.path) ? developmentURL : nil) else { return nil }
        let loaded = SKTexture(imageNamed: url.path)
        textureCache[name] = loaded
        return loaded
    }

    private func croppedTexture(named name: String, bottomFraction: CGFloat) -> SKTexture? {
        let key = "\(name)#bottom-\(bottomFraction)"
        if let cached = textureCache[key] { return cached }
        guard let source = texture(named: name) else { return nil }
        let cropped = SKTexture(rect: .init(x: 0, y: 0, width: 1, height: bottomFraction), in: source)
        cropped.filteringMode = .linear
        textureCache[key] = cropped
        return cropped
    }

    private func atlasName(for textureName: String) -> String {
        let sectors = ["frontier-alarm", "shattered-relay", "umbra-gate", "enemy-interior", "furnace-reach", "last-vector"]
        if let sector = sectors.first(where: { textureName.hasPrefix("sector-\($0)-") }) {
            return "TetherstrikeSector-\(sector)"
        }
        return "TetherstrikeGameplay"
    }

}
