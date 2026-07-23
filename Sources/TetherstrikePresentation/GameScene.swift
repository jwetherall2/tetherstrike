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
    private var weaponTierPips: [SKShapeNode] = []
    private let tetherIndicator = SKShapeNode(circleOfRadius: 5)
    private let bossMeterBackground = SKShapeNode()
    private let bossMeterFill = SKShapeNode()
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
        let previousProjectiles = Dictionary(uniqueKeysWithValues: (prior?.projectiles ?? []).map { ($0.id, $0.position) })
        let previousPickups = Dictionary(uniqueKeysWithValues: (prior?.pickups ?? []).map { ($0.id, $0.position) })
        let renderedPlayerPosition = interpolated(previous: prior?.player.position, current: snapshot.player.position, alpha: interpolationAlpha)
        player.position = point(renderedPlayerPosition)
        playerThrust.position = .init(x: player.position.x, y: player.position.y - 27)
        playerThrust.texture = croppedTexture(named: (snapshot.tick / 6).isMultiple(of: 2) ? "player-thrust-1" : "player-thrust-2", bottomFraction: 0.30)
        playerThrust.alpha = snapshot.player.alive ? 0.94 : 0
        player.alpha = snapshot.player.alive ? 1 : 0
        shield.position = player.position
        shield.alpha = snapshot.player.alive && snapshot.player.shield > 0 ? CGFloat(0.10 + (100 - snapshot.player.shield) / 100 * 0.38) : 0
        updateBackground(wave: snapshot.hud.wave, tick: snapshot.tick)
        consume(events, tick: snapshot.tick, scene: scene)
        player.texture = texture(named: snapshot.tick <= hitUntilTick ? "player-hit" : "player-tier-\(snapshot.player.weaponTier.rawValue)")
        renderEnemies(snapshot.enemies, previousPositions: previousEnemies, interpolationAlpha: interpolationAlpha, tick: snapshot.tick)
        renderProjectiles(snapshot.projectiles, previousPositions: previousProjectiles, interpolationAlpha: interpolationAlpha)
        renderPickups(snapshot.pickups, previousPositions: previousPickups, interpolationAlpha: interpolationAlpha)
        renderClaw(snapshot.claw, previous: prior?.claw, playerX: renderedPlayerPosition.x, interpolationAlpha: interpolationAlpha)
        renderHUD(snapshot)
        previousSnapshot = snapshot
    }

    func resetInterpolation() { previousSnapshot = nil }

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

    private func renderEnemies(_ enemies: [EnemyState], previousPositions: [EntityID: Vector2], interpolationAlpha: Double, tick: Int) {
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
        labels["boss"]?.text = data.bossHealthFraction.map { "BOSS  \(Int($0 * 100))%" } ?? ""
        labels["shieldStatus"]?.text = switch data.shield {
        case ...0: "OFFLINE"
        case ..<25: "CRITICAL"
        case ..<60: "DAMAGED"
        default: "NOMINAL"
        }
        labels["shieldStatus"]?.fontColor = switch data.shield {
        case ...0: .systemPink
        case ..<25: .systemRed
        case ..<60: .systemYellow
        default: .systemGreen
        }
        let tetherState = switch snapshot.claw.phase {
        case .idle: "READY"
        case .extending: "DEPLOYED"
        case .retracting: snapshot.claw.capturedKind == nil ? "RETURNING" : "SALVAGE LOCKED"
        }
        labels["tether"]?.text = "TETHER  \(tetherState)"
        tetherIndicator.fillColor = snapshot.claw.phase == .idle ? .systemGreen : .systemYellow
        labels["banked"]?.text = String(format: "BANKED  %09lld", Int64(data.bankedScore))
        labels["atRisk"]?.text = String(format: "AT RISK %09lld", Int64(max(0, data.score - data.bankedScore)))
        labels["sector"]?.text = Sector.forWave(data.wave).title.uppercased()
        labels["difficulty"]?.text = "THREAT  \(data.difficulty.displayName.uppercased())"
        labels["hostiles"]?.text = "HOSTILES  \(snapshot.enemies.count)"

        for (index, pip) in weaponTierPips.enumerated() {
            let active = index < data.weaponTier.rawValue
            pip.fillColor = active ? .cyan : .black.withAlphaComponent(0.72)
            pip.strokeColor = active ? .cyan : .cyan.withAlphaComponent(0.28)
        }
        let shieldWidth = 132 * min(max(data.shield / 100, 0), 1)
        shieldMeterFill.path = CGPath(roundedRect: .init(x: 52, y: 732, width: shieldWidth, height: 12), cornerWidth: 6, cornerHeight: 6, transform: nil)
        let campaignWidth = 132 * min(max(Double(data.wave) / 99, 0), 1)
        campaignMeterFill.path = CGPath(roundedRect: .init(x: 1_258, y: 696, width: campaignWidth, height: 8), cornerWidth: 4, cornerHeight: 4, transform: nil)
        if let fraction = data.bossHealthFraction {
            bossMeterBackground.isHidden = false
            bossMeterFill.isHidden = false
            bossMeterFill.path = CGPath(roundedRect: .init(x: 590, y: 760, width: 260 * min(max(fraction, 0), 1), height: 10), cornerWidth: 5, cornerHeight: 5, transform: nil)
        } else {
            bossMeterBackground.isHidden = true
            bossMeterFill.isHidden = true
        }
    }

    private func consume(_ events: [GameEvent], tick: Int, scene: SKScene) {
        for event in events {
            switch event {
            case .shieldHit:
                hitUntilTick = tick + 8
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
            case .bombDetonated:
                let ring = SKShapeNode(circleOfRadius: 20)
                ring.position = player.position; ring.strokeColor = .systemOrange; ring.lineWidth = 8; ring.zPosition = 90
                effects.addChild(ring)
                ring.run(.sequence([.group([.scale(to: 30, duration: 0.35), .fadeOut(withDuration: 0.35)]), .removeFromParent()]))
                shake(scene: scene, amount: 16)
            case .enemyFired(let id, _):
                enemyFireUntilTick[id] = tick + 7
            case .clawCaptured:
                let capture = SKSpriteNode(texture: texture(named: "effect-explosion"))
                capture.position = clawHead.position; capture.size = .init(width: 46, height: 46)
                capture.color = .cyan; capture.colorBlendFactor = 0.75; capture.blendMode = .add; capture.zPosition = 74
                effects.addChild(capture)
                capture.run(.sequence([.group([.scale(to: 1.55, duration: 0.18), .fadeOut(withDuration: 0.22)]), .removeFromParent()]))
            case .enemyDestroyed(let id, let presentationID):
                if let position = enemyNodes[id]?.position {
                    makeDestructionSprite(named: "\(presentationID)-destroy", at: position, size: enemyNodes[id]?.size ?? .init(width: 72, height: 72))
                    makeExplosion(at: position)
                }
            case .playerDestroyed:
                let textures = (1...4).compactMap { texture(named: "player-destroy-\($0)") }
                let destruction = SKSpriteNode(texture: textures.first)
                destruction.position = player.position; destruction.size = .init(width: 78, height: 96); destruction.zPosition = 72
                effects.addChild(destruction)
                destruction.run(.sequence([.animate(with: textures, timePerFrame: 0.09), .fadeOut(withDuration: 0.18), .removeFromParent()]))
                shake(scene: scene, amount: 18)
            case .campaignCompleted:
                makeExplosion(at: .init(x: 720, y: 520), large: true)
            default: break
            }
        }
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
        for frame in [CGRect(x: 18, y: 26, width: 198, height: 848), CGRect(x: 1_224, y: 26, width: 198, height: 848)] {
            let node = SKShapeNode(rect: frame, cornerRadius: 18)
            node.fillColor = SKColor(calibratedWhite: 0.045, alpha: 0.96)
            node.strokeColor = SKColor(calibratedRed: 0.16, green: 0.55, blue: 0.65, alpha: 0.8)
            node.lineWidth = 3
            parent.addChild(node)
        }

        for frame in [
            CGRect(x: 32, y: 678, width: 170, height: 164),
            CGRect(x: 32, y: 388, width: 170, height: 270),
            CGRect(x: 32, y: 70, width: 170, height: 298),
            CGRect(x: 1_238, y: 616, width: 170, height: 226),
            CGRect(x: 1_238, y: 360, width: 170, height: 236),
            CGRect(x: 1_238, y: 70, width: 170, height: 270)
        ] {
            addRailPanel(frame, to: parent)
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

        addLabel("ledgerCaption", text: "CHECKPOINT LEDGER", at: .init(x: 117, y: 330), alignment: .center, size: 12, color: .white)
        addLabel("banked", at: .init(x: 117, y: 273), alignment: .center, size: 14)
        addLabel("atRisk", at: .init(x: 117, y: 221), alignment: .center, size: 14, color: .systemYellow)
        addLabel("ledgerNote", text: "BANKS AT RELAY", at: .init(x: 117, y: 126), alignment: .center, size: 11, color: .cyan.withAlphaComponent(0.62))

        addLabel("rightHeader", text: "MISSION", at: .init(x: 1_323, y: 813), alignment: .center, size: 13, color: .white)
        addLabel("sector", at: .init(x: 1_323, y: 769), alignment: .center, size: 14)
        addLabel("wave", at: .init(x: 1_323, y: 729), alignment: .center, size: 17)
        addLabel("difficulty", at: .init(x: 1_323, y: 648), alignment: .center, size: 13, color: .systemYellow)

        addLabel("scoreCaption", text: "RUN TELEMETRY", at: .init(x: 1_323, y: 565), alignment: .center, size: 12, color: .white)
        addLabel("score", at: .init(x: 1_323, y: 518), alignment: .center, size: 16)
        addLabel("hostiles", at: .init(x: 1_323, y: 463), alignment: .center, size: 14)
        addLabel("combo", at: .init(x: 1_323, y: 410), alignment: .center, size: 16, color: .systemYellow)

        addLabel("ordnanceCaption", text: "ORDNANCE", at: .init(x: 1_323, y: 309), alignment: .center, size: 12, color: .white)
        addLabel("missiles", at: .init(x: 1_323, y: 209), alignment: .center, size: 16)
        addLabel("bombs", at: .init(x: 1_323, y: 133), alignment: .center, size: 16)
        addLabel("boss", at: .init(x: 720, y: 790), alignment: .center, size: 18)
        let shieldMeterBackground = SKShapeNode(rect: .init(x: 52, y: 732, width: 132, height: 12), cornerRadius: 6)
        shieldMeterBackground.fillColor = .black.withAlphaComponent(0.7); shieldMeterBackground.strokeColor = .cyan.withAlphaComponent(0.45); shieldMeterBackground.zPosition = 59
        hud.addChild(shieldMeterBackground)
        shieldMeterFill.fillColor = .cyan; shieldMeterFill.strokeColor = .clear; shieldMeterFill.zPosition = 60
        hud.addChild(shieldMeterFill)
        let campaignMeterBackground = SKShapeNode(rect: .init(x: 1_258, y: 696, width: 132, height: 8), cornerRadius: 4)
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
    }

    private func addRailPanel(_ frame: CGRect, to parent: SKNode) {
        let panel = SKShapeNode(rect: frame, cornerRadius: 10)
        panel.fillColor = SKColor(calibratedRed: 0.018, green: 0.035, blue: 0.055, alpha: 0.88)
        panel.strokeColor = .cyan.withAlphaComponent(0.18)
        panel.lineWidth = 1.5
        panel.zPosition = 58
        parent.addChild(panel)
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

    private func makeExplosion(at position: CGPoint, large: Bool = false) {
        if let explosionTexture = texture(named: "effect-explosion") {
            let blast = SKSpriteNode(texture: explosionTexture)
            blast.position = position; blast.size = large ? .init(width: 220, height: 220) : .init(width: 82, height: 82)
            blast.zPosition = 70; blast.blendMode = .add
            effects.addChild(blast)
            blast.run(.sequence([.group([.scale(to: 1.35, duration: large ? 0.55 : 0.24), .fadeOut(withDuration: large ? 0.62 : 0.3)]), .removeFromParent()]))
        }
        if let debrisTexture = texture(named: "effect-debris") {
            let debris = SKSpriteNode(texture: debrisTexture)
            debris.position = position; debris.size = large ? .init(width: 180, height: 180) : .init(width: 68, height: 68)
            debris.zPosition = 69
            effects.addChild(debris)
            debris.run(.sequence([.group([.rotate(byAngle: .pi * 0.8, duration: large ? 0.75 : 0.38), .scale(to: 1.45, duration: large ? 0.75 : 0.38), .fadeOut(withDuration: large ? 0.75 : 0.38)]), .removeFromParent()]))
        }
        let count = large ? 42 : 14
        for index in 0..<count {
            let spark = SKShapeNode(circleOfRadius: large ? 5 : 3)
            spark.fillColor = index.isMultiple(of: 3) ? .white : .systemOrange
            spark.strokeColor = .clear; spark.position = position; spark.zPosition = 70
            effects.addChild(spark)
            let angle = Double(index) / Double(count) * Double.pi * 2
            let distance = CGFloat((large ? 220 : 65) + (index % 5) * 8)
            spark.run(.sequence([.group([.moveBy(x: cos(angle) * distance, y: sin(angle) * distance, duration: large ? 0.7 : 0.3), .fadeOut(withDuration: large ? 0.7 : 0.3)]), .removeFromParent()]))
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
