import SpriteKit
import XCTest
@_spi(Testing) import TetherstrikeCore
@testable import TetherstrikePresentation

final class PresentationTests: XCTestCase {
    func testLogicalCanvasContract() {
        XCTAssertEqual(TetherstrikePresentationModule.logicalCanvasSize.width, 1_440)
        XCTAssertEqual(TetherstrikePresentationModule.logicalCanvasSize.height, 900)
        XCTAssertEqual(TetherstrikePresentationModule.logicalCanvasSize.width / TetherstrikePresentationModule.logicalCanvasSize.height, 1.6)
    }

    func testAccessibilitySettingsClampScreenShake() {
        XCTAssertEqual(PresentationSettings(screenShake: -1).screenShake, 0)
        XCTAssertEqual(PresentationSettings(screenShake: 2).screenShake, 1)
        XCTAssertEqual(PresentationSettings(screenShake: .nan).screenShake, 0.65)
    }

    func testRenderInterpolationClampsAndBlendsFixedStepSnapshots() {
        XCTAssertEqual(PresentationInterpolation.scalar(previous: 10, current: 20, alpha: -1), 10)
        XCTAssertEqual(PresentationInterpolation.scalar(previous: 10, current: 20, alpha: 0.25), 12.5)
        XCTAssertEqual(PresentationInterpolation.scalar(previous: 10, current: 20, alpha: 2), 20)
        XCTAssertEqual(PresentationInterpolation.scalar(previous: 10, current: 20, alpha: .nan), 20)
        XCTAssertEqual(
            PresentationInterpolation.vector(previous: .init(x: 0, y: 20), current: .init(x: 100, y: 40), alpha: 0.5),
            .init(x: 50, y: 30)
        )
    }

    func testCheckpointLedgerReportsExposureAndRelayProximity() {
        XCTAssertEqual(
            CheckpointLedgerPresentation.note(wave: 84, score: 1_000, bankedScore: 1_000),
            "✓ NO SCORE EXPOSED"
        )
        XCTAssertEqual(
            CheckpointLedgerPresentation.note(wave: 81, score: 1_475, bankedScore: 1_000),
            "△ RELAY IN 4 WAVES"
        )
        XCTAssertEqual(
            CheckpointLedgerPresentation.note(wave: 84, score: 1_475, bankedScore: 1_000),
            "△ BANKS ON CLEAR"
        )
        XCTAssertEqual(
            CheckpointLedgerPresentation.note(wave: 99, score: 1_475, bankedScore: 1_000),
            "◇ FINAL SCORE PENDING"
        )
    }

    @MainActor
    func testBossStatusKeepsAuthoritativePhaseVisible() throws {
        var game = try GameSimulation(
            catalog: ContentLoader.bundled(),
            difficulty: .ace,
            checkpoint: .init(nextWave: 49, campaignSeed: 0x42_4F_53_53)
        )
        for _ in 0..<100 { game.advance(input: .init()) }
        var snapshot = game.snapshot()
        let bossIndex = try XCTUnwrap(snapshot.enemies.firstIndex(where: { $0.bossID != nil }))
        snapshot.enemies[bossIndex].bossPhase = 1
        snapshot.hud.bossHealthFraction = 0.48

        XCTAssertEqual(BossStatusPresentation.label(for: snapshot), "BOSS  PHASE 2  48%")
        XCTAssertEqual(BossStatusPresentation.label(for: try GameSimulation(catalog: ContentLoader.bundled()).snapshot()), "")

        let driver = HUDLayoutDriver(snapshot: snapshot)
        let view = SKView(frame: .init(x: 0, y: 0, width: 960, height: 600))
        let scene = TetherstrikeScene()
        scene.driver = driver
        view.presentScene(scene)
        scene.update(0)
        let bossLabel = try label("boss", in: scene)
        XCTAssertEqual(bossLabel.text, "BOSS  PHASE 2  48%")
        XCTAssertTrue(
            CGRect(x: Arena.minX, y: Arena.minY, width: Arena.maxX - Arena.minX, height: Arena.maxY - Arena.minY)
                .contains(bossLabel.calculateAccumulatedFrame())
        )
    }

    @MainActor
    func testEssentialHUDLabelsStayInsideConsoleFrames() throws {
        var game = try GameSimulation(catalog: ContentLoader.bundled(), difficulty: .pilot, seed: 0x48_55_44)
        for _ in 0..<40 { game.advance(input: .init(isFiring: true)) }
        let driver = HUDLayoutDriver(snapshot: game.snapshot())
        let view = SKView(frame: .init(x: 0, y: 0, width: 960, height: 600))
        let scene = TetherstrikeScene()
        scene.driver = driver
        view.presentScene(scene)
        scene.update(0)

        let leftConsole = CGRect(x: 18, y: 26, width: 198, height: 848)
        let rightConsole = CGRect(x: 1_224, y: 26, width: 198, height: 848)
        for key in ["leftHeader", "shield", "shieldStatus", "primaryCaption", "weapon", "tetherCaption", "tether", "ledgerCaption", "banked", "atRisk", "ledgerNote"] {
            let label = try XCTUnwrap(scene.childNode(withName: "//hud-label-\(key)"))
            XCTAssertTrue(leftConsole.contains(label.calculateAccumulatedFrame()), "\(key) escaped the left console")
        }
        for key in ["rightHeader", "sector", "wave", "sectorProgress", "difficulty", "scoreCaption", "score", "hostiles", "inbound", "combo", "comboState", "ordnanceCaption", "missiles", "bombs"] {
            let label = try XCTUnwrap(scene.childNode(withName: "//hud-label-\(key)"))
            XCTAssertTrue(rightConsole.contains(label.calculateAccumulatedFrame()), "\(key) escaped the right console")
        }
        for tier in 1...4 {
            let pip = try XCTUnwrap(scene.childNode(withName: "//hud-weapon-pip-\(tier)"))
            XCTAssertTrue(leftConsole.contains(pip.calculateAccumulatedFrame()), "weapon tier \(tier) escaped the left console")
        }
        for level in 1...3 {
            let pip = try XCTUnwrap(scene.childNode(withName: "//hud-threat-pip-\(level)"))
            XCTAssertTrue(rightConsole.contains(pip.calculateAccumulatedFrame()), "threat level \(level) escaped the right console")
        }
        for stock in 1...5 {
            for kind in ["missile", "bomb"] {
                let pip = try XCTUnwrap(scene.childNode(withName: "//hud-\(kind)-pip-\(stock)"))
                XCTAssertTrue(rightConsole.contains(pip.calculateAccumulatedFrame()), "\(kind) stock \(stock) escaped the right console")
            }
        }
    }

    @MainActor
    func testPanelSectionHeadingsAreVisibleAndScopedToExpectedConsoles() throws {
        let game = try GameSimulation(catalog: ContentLoader.bundled(), difficulty: .pilot, seed: 0x50_4C_41_4E)
        let driver = HUDLayoutDriver(snapshot: game.snapshot())
        let view = SKView(frame: .init(x: 0, y: 0, width: 960, height: 600))
        let scene = TetherstrikeScene()
        scene.driver = driver
        view.presentScene(scene)
        scene.update(0)

        let sections: [(key: String, frame: CGRect)] = [
            ("vessel", .init(x: 32, y: 678, width: 170, height: 164)),
            ("tactical", .init(x: 32, y: 388, width: 170, height: 270)),
            ("checkpoint", .init(x: 32, y: 70, width: 170, height: 298)),
            ("mission", .init(x: 1_238, y: 616, width: 170, height: 226)),
            ("score", .init(x: 1_238, y: 360, width: 170, height: 236)),
            ("ordnance", .init(x: 1_238, y: 70, width: 170, height: 270))
        ]
        let expectedNames: [String: String] = [
            "vessel": "VESSEL",
            "tactical": "TACTICAL",
            "checkpoint": "CHECKPOINT",
            "mission": "MISSION",
            "score": "SCORE",
            "ordnance": "ORDNANCE"
        ]
        for section in sections {
            let title = try XCTUnwrap(
                scene.childNode(withName: "//hud-\(section.key)-panel-title") as? SKLabelNode,
                "missing section title for \(section.key)"
            )
            XCTAssertEqual(title.text, expectedNames[section.key])
            XCTAssertEqual(title.fontName, "Menlo-Bold")
            XCTAssertTrue(section.frame.contains(title.calculateAccumulatedFrame()),
                          "\(section.key) section title escaped the section panel")
        }
    }

    @MainActor
    func testRailHUDSurfacesCampaignAndLiveSystemState() throws {
        let game = try GameSimulation(catalog: ContentLoader.bundled(), difficulty: .pilot, seed: 0x52_41_49_4C)
        var snapshot = game.snapshot()
        snapshot.hud.shield = 20
        snapshot.hud.weaponTier = .quad
        snapshot.hud.score = 1_475
        snapshot.hud.bankedScore = 1_000
        snapshot.hud.combo = 3
        snapshot.hud.wave = 84
        snapshot.hud.difficulty = .ace
        snapshot.claw = .init(phase: .retracting, headY: 400, capturedKind: .shield)

        let driver = HUDLayoutDriver(snapshot: snapshot)
        let view = SKView(frame: .init(x: 0, y: 0, width: 960, height: 600))
        let scene = TetherstrikeScene()
        scene.driver = driver
        view.presentScene(scene)
        scene.update(0)

        XCTAssertEqual(try label("shieldStatus", in: scene).text, "! CRITICAL")
        XCTAssertEqual(try label("tether", in: scene).text, "TETHER  LOCKED")
        XCTAssertEqual(try label("banked", in: scene).text, "BANKED  000001000")
        XCTAssertEqual(try label("atRisk", in: scene).text, "AT RISK 000000475")
        XCTAssertEqual(try label("sector", in: scene).text, "LAST VECTOR")
        XCTAssertEqual(try label("wave", in: scene).text, "WAVE  84 / 99")
        XCTAssertEqual(try label("difficulty", in: scene).text, "THREAT  ACE")
        XCTAssertEqual(try label("combo", in: scene).text, "COMBO  ×3")
        XCTAssertEqual(try label("comboState", in: scene).text, "CHAIN ACTIVE")
        XCTAssertEqual(try label("sectorProgress", in: scene).text, "SECTOR NODE  1 / 16")
        XCTAssertEqual(try label("ledgerNote", in: scene).text, "△ BANKS ON CLEAR")
        XCTAssertEqual(try label("inbound", in: scene).text, "FIRE  0  ✓ CLEAR")
    }

    @MainActor
    func testInboundFireConsolePredictsPressureWithoutChangingSimulation() throws {
        var game = try GameSimulation(catalog: ContentLoader.bundled(), difficulty: .pilot, seed: 0x46_49_52_45)
        game._testInsertProjectile(
            owner: .player,
            kind: .primary,
            at: game.player.position + .init(y: 120),
            velocity: .init(y: 400)
        )
        XCTAssertEqual(
            InboundFirePresentation.status(for: game.snapshot()),
            .init(count: 0, level: .clear)
        )

        game._testInsertProjectile(
            owner: .enemy,
            kind: .hostileNeedle,
            at: game.player.position + .init(y: 600),
            velocity: .init(y: -300)
        )
        let tracking = game.snapshot()
        XCTAssertEqual(
            InboundFirePresentation.status(for: tracking),
            .init(count: 1, level: .tracking)
        )
        XCTAssertEqual(InboundFirePresentation.status(for: tracking).label, "FIRE  1  ◇ TRACKING")

        var passingWide = tracking
        let passingWideIndex = try XCTUnwrap(passingWide.projectiles.firstIndex { $0.owner == .enemy })
        passingWide.projectiles[passingWideIndex].position = passingWide.player.position + .init(x: 240, y: 120)
        XCTAssertEqual(
            InboundFirePresentation.status(for: passingWide),
            .init(count: 1, level: .tracking),
            "a nearby shot outside the collision corridor must not create a false dodge warning"
        )

        var closing = tracking
        let hostileIndex = try XCTUnwrap(closing.projectiles.firstIndex { $0.owner == .enemy })
        closing.projectiles[hostileIndex].position = closing.player.position + .init(y: 300)
        XCTAssertEqual(
            InboundFirePresentation.status(for: closing),
            .init(count: 1, level: .closing)
        )

        var dodge = closing
        dodge.projectiles[hostileIndex].position = dodge.player.position + .init(y: 120)
        XCTAssertEqual(
            InboundFirePresentation.status(for: dodge),
            .init(count: 1, level: .dodge)
        )
        XCTAssertEqual(InboundFirePresentation.status(for: dodge).label, "FIRE  1  ! DODGE")

        let driver = HUDLayoutDriver(snapshot: tracking)
        let view = SKView(frame: .init(x: 0, y: 0, width: 960, height: 600))
        let scene = TetherstrikeScene()
        scene.driver = driver
        view.presentScene(scene)
        scene.update(0)
        driver.currentSnapshot = closing
        scene.update(1.0 / 60.0)

        let status = try label("inbound", in: scene)
        XCTAssertEqual(status.text, "FIRE  1  △ CLOSING")
        XCTAssertTrue(status.hasActions())
        XCTAssertTrue(CGRect(x: 1_238, y: 360, width: 170, height: 236).contains(status.calculateAccumulatedFrame()))
        let edge = try XCTUnwrap(scene.childNode(withName: "//hud-right-alert-edge") as? SKShapeNode)
        XCTAssertTrue(edge.hasActions())
        for index in 1...3 {
            let pip = try XCTUnwrap(scene.childNode(withName: "//hud-inbound-pip-\(index)") as? SKShapeNode)
            XCTAssertTrue(CGRect(x: 1_238, y: 360, width: 170, height: 236).contains(pip.calculateAccumulatedFrame()))
            if index <= 2 {
                let fill = try XCTUnwrap(pip.fillColor.usingColorSpace(.sRGB))
                XCTAssertGreaterThan(fill.redComponent, 0.95)
                XCTAssertGreaterThan(fill.greenComponent, 0.75)
            }
        }

        let reducedDriver = HUDLayoutDriver(snapshot: tracking)
        reducedDriver.presentationSettings = .init(highContrastProjectiles: true, reducedFlashing: true, screenShake: 0)
        let reducedView = SKView(frame: .init(x: 0, y: 0, width: 960, height: 600))
        let reducedScene = TetherstrikeScene()
        reducedScene.driver = reducedDriver
        reducedView.presentScene(reducedScene)
        reducedScene.update(0)
        reducedDriver.currentSnapshot = dodge
        reducedScene.update(1.0 / 60.0)

        XCTAssertEqual(try label("inbound", in: reducedScene).text, "FIRE  1  ! DODGE")
        XCTAssertFalse(try label("inbound", in: reducedScene).hasActions())
        let reducedEdge = try XCTUnwrap(reducedScene.childNode(withName: "//hud-right-alert-edge") as? SKShapeNode)
        XCTAssertTrue(reducedEdge.hasActions())
        XCTAssertLessThanOrEqual(reducedEdge.alpha, 0.461)
    }

    @MainActor
    func testRailHUDDistinguishesRechargeAndStockWithoutColorAlone() throws {
        let game = try GameSimulation(catalog: ContentLoader.bundled(), difficulty: .pilot, seed: 0x53_54_41_54)
        var snapshot = game.snapshot()
        snapshot.tick = 180
        snapshot.player.lastHitTick = 0
        snapshot.player.shield = 58
        snapshot.hud.shield = 58
        snapshot.hud.missiles = 2
        snapshot.hud.bombs = 1

        let driver = HUDLayoutDriver(snapshot: snapshot)
        let view = SKView(frame: .init(x: 0, y: 0, width: 960, height: 600))
        let scene = TetherstrikeScene()
        scene.driver = driver
        view.presentScene(scene)
        scene.update(0)

        XCTAssertEqual(try label("shieldStatus", in: scene).text, "↟ RECHARGING")
        XCTAssertEqual(try label("missiles", in: scene).text, "MISSILES  2")
        XCTAssertEqual(try label("bombs", in: scene).text, "BOMBS  1")
        let missileActive = try XCTUnwrap(scene.childNode(withName: "//hud-missile-pip-2") as? SKShapeNode)
        let missileInactive = try XCTUnwrap(scene.childNode(withName: "//hud-missile-pip-3") as? SKShapeNode)
        let bombActive = try XCTUnwrap(scene.childNode(withName: "//hud-bomb-pip-1") as? SKShapeNode)
        let bombInactive = try XCTUnwrap(scene.childNode(withName: "//hud-bomb-pip-2") as? SKShapeNode)
        XCTAssertGreaterThan(missileActive.fillColor.alphaComponent, missileInactive.fillColor.alphaComponent)
        XCTAssertGreaterThan(bombActive.fillColor.alphaComponent, bombInactive.fillColor.alphaComponent)
    }

    @MainActor
    func testScoreIncreaseCreatesBoundedTextCelebrationInTelemetryRail() throws {
        let game = try GameSimulation(catalog: ContentLoader.bundled(), difficulty: .pilot, seed: 0x53_43_4F_52_45)
        var snapshot = game.snapshot()
        let driver = HUDLayoutDriver(snapshot: snapshot)
        let view = SKView(frame: .init(x: 0, y: 0, width: 960, height: 600))
        let scene = TetherstrikeScene()
        scene.driver = driver
        view.presentScene(scene)
        scene.update(0)

        snapshot.tick += 1
        snapshot.hud.score = 1_250
        snapshot.hud.combo = 4
        driver.currentSnapshot = snapshot
        scene.update(1.0 / 60.0)

        let celebration = try XCTUnwrap(scene.childNode(withName: "//hud-score-delta") as? SKLabelNode)
        XCTAssertEqual(celebration.text, "+1250  ×4 CHAIN")
        XCTAssertTrue(CGRect(x: 1_224, y: 26, width: 198, height: 848).contains(celebration.calculateAccumulatedFrame()))
        XCTAssertTrue(celebration.hasActions())
        XCTAssertTrue(try label("score", in: scene).hasActions())
    }

    @MainActor
    func testPrimaryFireCreatesTierAccurateBoundedMuzzleFeedback() throws {
        XCTAssertEqual(PrimaryWeaponFeedback.muzzleOffsets(for: .single), [0])
        XCTAssertEqual(PrimaryWeaponFeedback.muzzleOffsets(for: .twin), [-14, 14])
        XCTAssertEqual(PrimaryWeaponFeedback.muzzleOffsets(for: .triple), [-18, 0, 18])
        XCTAssertEqual(PrimaryWeaponFeedback.muzzleOffsets(for: .quad), [-24, -8, 8, 24])

        let game = try GameSimulation(catalog: ContentLoader.bundled(), difficulty: .pilot, seed: 0x4D_55_5A_5A)
        var snapshot = game.snapshot()
        snapshot.player.weaponTier = .quad
        snapshot.hud.weaponTier = .quad
        let driver = HUDLayoutDriver(snapshot: snapshot, events: [.primaryFired(tier: .quad)])
        driver.presentationSettings = .init(highContrastProjectiles: true, reducedFlashing: true, screenShake: 0)
        let view = SKView(frame: .init(x: 0, y: 0, width: 960, height: 600))
        let scene = TetherstrikeScene()
        scene.driver = driver
        view.presentScene(scene)
        scene.update(0)

        let flashes = scene["//primary-muzzle-flash"]
        XCTAssertEqual(flashes.count, 4)
        XCTAssertEqual(flashes.map(\.position.x).sorted(), [696, 712, 728, 744])
        for flash in flashes {
            XCTAssertTrue(CGRect(x: Arena.minX, y: Arena.minY, width: Arena.maxX - Arena.minX, height: Arena.maxY - Arena.minY).contains(flash.calculateAccumulatedFrame()))
            XCTAssertTrue(flash.hasActions())
            XCTAssertLessThanOrEqual(flash.alpha, 0.48)
        }
    }

    @MainActor
    func testOrdnanceFeedbackHonorsHighContrastAndReducedFlashing() throws {
        let game = try GameSimulation(catalog: ContentLoader.bundled(), difficulty: .pilot, seed: 0x4F_52_44_4E)
        let driver = HUDLayoutDriver(snapshot: game.snapshot(), events: [.missileFired, .bombDetonated])
        driver.presentationSettings = .init(highContrastProjectiles: true, reducedFlashing: true, screenShake: 0)
        let view = SKView(frame: .init(x: 0, y: 0, width: 960, height: 600))
        let scene = TetherstrikeScene()
        scene.driver = driver
        view.presentScene(scene)
        scene.update(0)

        let flare = try XCTUnwrap(scene.childNode(withName: "//missile-launch-flare") as? SKShapeNode)
        XCTAssertTrue(flare.hasActions())
        XCTAssertEqual(flare.glowWidth, 0)
        XCTAssertLessThanOrEqual(flare.alpha, 0.48)
        let flareFill = try XCTUnwrap(flare.fillColor.usingColorSpace(.sRGB))
        XCTAssertGreaterThan(flareFill.redComponent, 0.95)
        XCTAssertGreaterThan(flareFill.greenComponent, 0.95)
        XCTAssertGreaterThan(flareFill.blueComponent, 0.95)
        let flareStroke = try XCTUnwrap(flare.strokeColor.usingColorSpace(.sRGB))
        XCTAssertGreaterThan(flareStroke.redComponent, 0.95)
        XCTAssertGreaterThan(flareStroke.greenComponent, 0.5)
        XCTAssertLessThan(flareStroke.blueComponent, 0.25)

        let ring = try XCTUnwrap(scene.childNode(withName: "//bomb-detonation-ring") as? SKShapeNode)
        XCTAssertTrue(ring.hasActions())
        XCTAssertEqual(ring.glowWidth, 0)
        XCTAssertEqual(ring.lineWidth, 4)
        XCTAssertLessThanOrEqual(ring.alpha, 0.341)
        let ringStroke = try XCTUnwrap(ring.strokeColor.usingColorSpace(.sRGB))
        XCTAssertGreaterThan(ringStroke.redComponent, 0.95)
        XCTAssertGreaterThan(ringStroke.greenComponent, 0.95)
        XCTAssertGreaterThan(ringStroke.blueComponent, 0.95)
        for effect in [flare, ring] {
            XCTAssertTrue(CGRect(x: Arena.minX, y: Arena.minY, width: Arena.maxX - Arena.minX, height: Arena.maxY - Arena.minY).contains(effect.position))
        }
    }

    @MainActor
    func testReducedFlashingBoundsRepeatedImpactAndDestructionEffects() throws {
        var game = try GameSimulation(catalog: ContentLoader.bundled(), difficulty: .pilot, seed: 0x49_4D_50_43)
        for _ in 0..<180 { game.advance(input: .init()) }
        let baseline = game.snapshot()
        let target = try XCTUnwrap(baseline.enemies.first)
        let driver = HUDLayoutDriver(snapshot: baseline)
        driver.presentationSettings = .init(highContrastProjectiles: true, reducedFlashing: true, screenShake: 0)
        let view = SKView(frame: .init(x: 0, y: 0, width: 960, height: 600))
        let scene = TetherstrikeScene()
        scene.driver = driver
        view.presentScene(scene)
        scene.update(0)

        var damaged = baseline
        damaged.tick += 1
        let targetIndex = try XCTUnwrap(damaged.enemies.firstIndex(where: { $0.id == target.id }))
        damaged.enemies[targetIndex].health = max(0, damaged.enemies[targetIndex].health - 0.5)
        driver.currentSnapshot = damaged
        scene.update(1.0 / 60.0)

        let impactRing = try XCTUnwrap(scene.childNode(withName: "//impact-ring") as? SKShapeNode)
        XCTAssertTrue(impactRing.hasActions())
        XCTAssertEqual(impactRing.glowWidth, 0)
        XCTAssertLessThanOrEqual(impactRing.alpha, 0.421)
        let impactShards = scene["//impact-shard"]
        XCTAssertEqual(impactShards.count, target.bossID == nil && !target.isMiniBoss ? 1 : 2)
        XCTAssertTrue(impactShards.allSatisfy { $0.hasActions() && $0.alpha <= 0.381 })

        var destroyed = damaged
        destroyed.tick += 1
        destroyed.enemies.removeAll { $0.id == target.id }
        driver.events = [.enemyDestroyed(id: target.id, presentationID: target.presentationID)]
        driver.currentSnapshot = destroyed
        scene.update(2.0 / 60.0)

        let blast = try XCTUnwrap(scene.childNode(withName: "//explosion-blast") as? SKSpriteNode)
        XCTAssertTrue(blast.hasActions())
        XCTAssertEqual(blast.blendMode, .alpha)
        XCTAssertLessThanOrEqual(blast.alpha, 0.421)
        let debris = try XCTUnwrap(scene.childNode(withName: "//explosion-debris") as? SKSpriteNode)
        XCTAssertTrue(debris.hasActions())
        XCTAssertLessThanOrEqual(debris.alpha, 0.481)
        let sparks = scene["//explosion-spark"]
        XCTAssertEqual(sparks.count, 4)
        XCTAssertTrue(sparks.allSatisfy { $0.hasActions() && $0.alpha <= 0.401 })
    }

    @MainActor
    func testPlayerDestructionUsesRailOwnedReducedFlashState() throws {
        let game = try GameSimulation(catalog: ContentLoader.bundled(), difficulty: .pilot, seed: 0x4C_4F_53_53)
        let baseline = game.snapshot()

        func render(reducedFlashing: Bool) throws -> TetherstrikeScene {
            let driver = HUDLayoutDriver(snapshot: baseline)
            driver.presentationSettings = .init(
                highContrastProjectiles: true,
                reducedFlashing: reducedFlashing,
                screenShake: 0
            )
            let view = SKView(frame: .init(x: 0, y: 0, width: 960, height: 600))
            let scene = TetherstrikeScene()
            scene.driver = driver
            view.presentScene(scene)
            scene.update(0)

            var destroyed = baseline
            destroyed.tick += 1
            destroyed.player.alive = false
            destroyed.player.shield = 0
            destroyed.hud.shield = 0
            driver.currentSnapshot = destroyed
            driver.events = [.playerDestroyed]
            scene.update(1.0 / 60.0)
            return scene
        }

        let normalScene = try render(reducedFlashing: false)
        XCTAssertNotNil(normalScene.childNode(withName: "//player-destruction-animated"))
        XCTAssertNil(normalScene.childNode(withName: "//player-destruction-static"))
        XCTAssertEqual(try label("shieldStatus", in: normalScene).text, "✕ OFFLINE")
        XCTAssertTrue(try label("shieldStatus", in: normalScene).hasActions())

        let reducedScene = try render(reducedFlashing: true)
        let silhouette = try XCTUnwrap(reducedScene.childNode(withName: "//player-destruction-static") as? SKSpriteNode)
        XCTAssertNil(reducedScene.childNode(withName: "//player-destruction-animated"))
        XCTAssertEqual(silhouette.blendMode, .alpha)
        XCTAssertLessThanOrEqual(silhouette.alpha, 0.581)
        XCTAssertTrue(silhouette.hasActions())
        XCTAssertEqual(try label("shieldStatus", in: reducedScene).text, "✕ OFFLINE")
        XCTAssertFalse(try label("shieldStatus", in: reducedScene).hasActions())
        let edge = try XCTUnwrap(reducedScene.childNode(withName: "//hud-left-alert-edge") as? SKShapeNode)
        XCTAssertTrue(edge.hasActions())
        XCTAssertLessThanOrEqual(edge.alpha, 0.461)
        XCTAssertNil(reducedScene.childNode(withName: "//arena-callout"))
    }

    @MainActor
    func testCampaignCompletionLeavesCelebrationToEndingTransition() throws {
        let game = try GameSimulation(catalog: ContentLoader.bundled(), difficulty: .pilot, seed: 0x45_4E_44)
        let driver = HUDLayoutDriver(snapshot: game.snapshot(), events: [.campaignCompleted(score: 987_650)])
        let view = SKView(frame: .init(x: 0, y: 0, width: 960, height: 600))
        let scene = TetherstrikeScene()
        scene.driver = driver
        view.presentScene(scene)
        scene.update(0)

        XCTAssertNil(scene.childNode(withName: "//explosion-blast"))
        XCTAssertNil(scene.childNode(withName: "//explosion-debris"))
        XCTAssertTrue(scene["//explosion-spark"].isEmpty)
    }

    @MainActor
    func testShieldHitSurfacesBoundedShieldAndPrimaryConsequences() throws {
        let game = try GameSimulation(catalog: ContentLoader.bundled(), difficulty: .ace, seed: 0x53_48_4C_44)
        var before = game.snapshot()
        before.player.weaponTier = .quad
        before.hud.weaponTier = .quad
        before.hud.combo = 6
        var after = before
        after.tick += 1
        after.player.shield = 75
        after.hud.shield = 75
        after.player.weaponTier = .triple
        after.hud.weaponTier = .triple
        after.hud.combo = 0
        let driver = HUDLayoutDriver(snapshot: before)
        driver.presentationSettings = .init(highContrastProjectiles: true, reducedFlashing: true, screenShake: 0)
        let view = SKView(frame: .init(x: 0, y: 0, width: 960, height: 600))
        let scene = TetherstrikeScene()
        scene.driver = driver
        view.presentScene(scene)
        scene.update(0)
        driver.currentSnapshot = after
        driver.events = [.shieldHit(amount: 25)]
        scene.update(1.0 / 60.0)

        let feedback = try XCTUnwrap(scene.childNode(withName: "//hud-shield-delta") as? SKLabelNode)
        XCTAssertEqual(feedback.text, "SHIELD -25")
        XCTAssertTrue(feedback.hasActions())
        XCTAssertLessThanOrEqual(feedback.alpha, 0.681)
        XCTAssertTrue(CGRect(x: 32, y: 678, width: 170, height: 164).contains(feedback.calculateAccumulatedFrame()))
        let downgrade = try XCTUnwrap(scene.childNode(withName: "//hud-primary-downgrade") as? SKLabelNode)
        XCTAssertEqual(downgrade.text, "PRIMARY T4 → T3")
        XCTAssertTrue(downgrade.hasActions())
        XCTAssertLessThanOrEqual(downgrade.alpha, 0.681)
        XCTAssertTrue(CGRect(x: 32, y: 386, width: 170, height: 252).contains(downgrade.calculateAccumulatedFrame()))
        let chain = try XCTUnwrap(scene.childNode(withName: "//hud-chain-break") as? SKShapeNode)
        let chainLabel = try XCTUnwrap(chain.childNode(withName: "hud-chain-break-label") as? SKLabelNode)
        XCTAssertEqual(chainLabel.text, "CHAIN ×6 LOST")
        XCTAssertTrue(chain.hasActions())
        XCTAssertLessThanOrEqual(chain.alpha, 0.781)
        XCTAssertTrue(CGRect(x: 1_238, y: 360, width: 170, height: 236).contains(chain.calculateAccumulatedFrame()))
        XCTAssertFalse(try label("weapon", in: scene).hasActions())
        XCTAssertFalse(try label("combo", in: scene).hasActions())
        XCTAssertNil(scene.childNode(withName: "//arena-callout"))
        XCTAssertEqual(PrimaryDamagePresentation.message(previous: .quad, current: .triple), "PRIMARY T4 → T3")
        XCTAssertNil(PrimaryDamagePresentation.message(previous: .single, current: .single))
        XCTAssertNil(PrimaryDamagePresentation.message(previous: nil, current: .triple))
        XCTAssertEqual(ChainDamagePresentation.message(previous: 6, current: 0), "CHAIN ×6 LOST")
        XCTAssertNil(ChainDamagePresentation.message(previous: 1, current: 0))
        XCTAssertNil(ChainDamagePresentation.message(previous: 6, current: 2))
        XCTAssertNil(ChainDamagePresentation.message(previous: nil, current: 0))
    }

    @MainActor
    func testShieldRechargeUsesConsoleStateWithoutDuplicateArenaCopy() throws {
        let game = try GameSimulation(catalog: ContentLoader.bundled(), difficulty: .pilot, seed: 0x52_43_48_47)
        var snapshot = game.snapshot()
        snapshot.tick = 180
        snapshot.player.lastHitTick = 0
        snapshot.player.shield = 58
        snapshot.hud.shield = 58
        let driver = HUDLayoutDriver(snapshot: snapshot, events: [.shieldRechargeStarted])
        let view = SKView(frame: .init(x: 0, y: 0, width: 960, height: 600))
        let scene = TetherstrikeScene()
        scene.driver = driver
        view.presentScene(scene)
        scene.update(0)

        let status = try label("shieldStatus", in: scene)
        XCTAssertEqual(status.text, "↟ RECHARGING")
        XCTAssertTrue(status.hasActions())
        XCTAssertTrue(CGRect(x: 32, y: 678, width: 170, height: 164).contains(status.calculateAccumulatedFrame()))
        let edge = try XCTUnwrap(scene.childNode(withName: "//hud-left-alert-edge") as? SKShapeNode)
        XCTAssertTrue(edge.hasActions())
        XCTAssertTrue(try XCTUnwrap(scene.childNode(withName: "//hud-shield-meter-fill")).hasActions())
        XCTAssertFalse(scene["//arena-callout"].contains { $0 is SKLabelNode && ($0 as? SKLabelNode)?.text == "SHIELD RECHARGING" })

        let reducedDriver = HUDLayoutDriver(snapshot: snapshot, events: [.shieldRechargeStarted])
        reducedDriver.presentationSettings = .init(highContrastProjectiles: true, reducedFlashing: true, screenShake: 0)
        let reducedView = SKView(frame: .init(x: 0, y: 0, width: 960, height: 600))
        let reducedScene = TetherstrikeScene()
        reducedScene.driver = reducedDriver
        reducedView.presentScene(reducedScene)
        reducedScene.update(0)

        XCTAssertFalse(try label("shieldStatus", in: reducedScene).hasActions())
        XCTAssertFalse(try XCTUnwrap(reducedScene.childNode(withName: "//hud-shield-meter-fill")).hasActions())
        XCTAssertTrue(try XCTUnwrap(reducedScene.childNode(withName: "//hud-left-alert-edge")).hasActions())
        XCTAssertFalse(reducedScene["//arena-callout"].contains { $0 is SKLabelNode && ($0 as? SKLabelNode)?.text == "SHIELD RECHARGING" })
    }

    @MainActor
    func testTetherCaptureMovesSalvageIdentityIntoRetrievalConsole() throws {
        let game = try GameSimulation(catalog: ContentLoader.bundled(), difficulty: .pilot, seed: 0x54_45_54_48)
        var snapshot = game.snapshot()
        snapshot.claw = .init(phase: .retracting, headY: 520, capturedKind: .missile)
        let driver = HUDLayoutDriver(snapshot: snapshot, events: [.clawCaptured(.missile)])
        let view = SKView(frame: .init(x: 0, y: 0, width: 960, height: 600))
        let scene = TetherstrikeScene()
        scene.driver = driver
        view.presentScene(scene)
        scene.update(0)

        XCTAssertEqual(try label("tether", in: scene).text, "TETHER  LOCKED")
        XCTAssertTrue(try label("tether", in: scene).hasActions())
        let salvage = try XCTUnwrap(scene.childNode(withName: "//hud-tether-salvage") as? SKLabelNode)
        XCTAssertEqual(salvage.text, "SALVAGE  MISSILE")
        XCTAssertTrue(salvage.hasActions())
        XCTAssertTrue(CGRect(x: 32, y: 388, width: 170, height: 270).contains(salvage.calculateAccumulatedFrame()))
        let flare = try XCTUnwrap(scene.childNode(withName: "//tether-capture-flare") as? SKSpriteNode)
        XCTAssertEqual(flare.blendMode, .add)
        XCTAssertTrue(flare.hasActions())
        XCTAssertEqual(flare.position.x, snapshot.player.position.x, accuracy: 0.001)
        XCTAssertEqual(flare.position.y, snapshot.claw.headY, accuracy: 0.001)
        XCTAssertTrue(CGRect(x: Arena.minX, y: Arena.minY, width: Arena.maxX - Arena.minX, height: Arena.maxY - Arena.minY).contains(flare.calculateAccumulatedFrame()))
        XCTAssertFalse(scene["//arena-callout"].compactMap { $0 as? SKLabelNode }.contains { $0.text?.contains("SALVAGE LOCKED") == true })

        let reducedDriver = HUDLayoutDriver(snapshot: snapshot, events: [.clawCaptured(.missile)])
        reducedDriver.presentationSettings = .init(highContrastProjectiles: true, reducedFlashing: true, screenShake: 0)
        let reducedView = SKView(frame: .init(x: 0, y: 0, width: 960, height: 600))
        let reducedScene = TetherstrikeScene()
        reducedScene.driver = reducedDriver
        reducedView.presentScene(reducedScene)
        reducedScene.update(0)

        XCTAssertFalse(try label("tether", in: reducedScene).hasActions())
        let reducedSalvage = try XCTUnwrap(reducedScene.childNode(withName: "//hud-tether-salvage") as? SKLabelNode)
        XCTAssertEqual(reducedSalvage.text, "SALVAGE  MISSILE")
        XCTAssertLessThanOrEqual(reducedSalvage.alpha, 0.681)
        XCTAssertTrue(reducedSalvage.hasActions())
        let reducedFlare = try XCTUnwrap(reducedScene.childNode(withName: "//tether-capture-flare") as? SKSpriteNode)
        XCTAssertEqual(reducedFlare.blendMode, .alpha)
        XCTAssertLessThanOrEqual(reducedFlare.alpha, 0.421)
        XCTAssertTrue(reducedFlare.hasActions())
        let flareColor = try XCTUnwrap(reducedFlare.color.usingColorSpace(.sRGB))
        XCTAssertGreaterThan(flareColor.redComponent, 0.95)
        XCTAssertGreaterThan(flareColor.greenComponent, 0.95)
        XCTAssertGreaterThan(flareColor.blueComponent, 0.95)
        XCTAssertFalse(reducedScene["//arena-callout"].compactMap { $0 as? SKLabelNode }.contains { $0.text?.contains("SALVAGE LOCKED") == true })
    }

    @MainActor
    func testMajorAnnouncementsUseAuthoredAccessibleBannerTiming() throws {
        let game = try GameSimulation(catalog: ContentLoader.bundled(), difficulty: .ace, seed: 0x41_4E_4E_43)
        let snapshot = game.snapshot()
        let driver = HUDLayoutDriver(snapshot: snapshot, events: [.bossPhaseChanged(id: "test-boss", phase: 1)])
        let view = SKView(frame: .init(x: 0, y: 0, width: 960, height: 600))
        let scene = TetherstrikeScene()
        scene.driver = driver
        view.presentScene(scene)
        scene.update(0)

        let announcement = try XCTUnwrap(scene.childNode(withName: "//major-announcement"))
        let title = try XCTUnwrap(announcement.childNode(withName: "major-announcement-title") as? SKLabelNode)
        let subtitle = try XCTUnwrap(announcement.childNode(withName: "major-announcement-subtitle") as? SKLabelNode)
        XCTAssertEqual(title.text, "◇  BOSS PHASE 2")
        XCTAssertEqual(subtitle.text, "PATTERN SHIFT")
        XCTAssertEqual(announcement.xScale, 0.94, accuracy: 0.001)
        XCTAssertTrue(announcement.hasActions())
        XCTAssertTrue(CGRect(x: Arena.minX, y: Arena.minY, width: Arena.maxX - Arena.minX, height: Arena.maxY - Arena.minY).contains(announcement.calculateAccumulatedFrame()))
        XCTAssertFalse(scene["//arena-callout"].compactMap { $0 as? SKLabelNode }.contains { $0.text?.contains("BOSS PHASE") == true })

        let reducedDriver = HUDLayoutDriver(snapshot: snapshot, events: [.bossPhaseChanged(id: "test-boss", phase: 2)])
        reducedDriver.presentationSettings = .init(highContrastProjectiles: true, reducedFlashing: true, screenShake: 0)
        let reducedView = SKView(frame: .init(x: 0, y: 0, width: 960, height: 600))
        let reducedScene = TetherstrikeScene()
        reducedScene.driver = reducedDriver
        reducedView.presentScene(reducedScene)
        reducedScene.update(0)

        let reducedAnnouncement = try XCTUnwrap(reducedScene.childNode(withName: "//major-announcement"))
        XCTAssertEqual(reducedAnnouncement.xScale, 1, accuracy: 0.001)
        XCTAssertLessThanOrEqual(reducedAnnouncement.alpha, 0.781)
        XCTAssertTrue(reducedAnnouncement.hasActions())
        let reducedPlate = try XCTUnwrap(reducedAnnouncement.childNode(withName: "major-announcement-plate") as? SKShapeNode)
        XCTAssertEqual(reducedPlate.lineWidth, 1.5)
        let plateStroke = try XCTUnwrap(reducedPlate.strokeColor.usingColorSpace(.sRGB))
        XCTAssertGreaterThan(plateStroke.redComponent, 0.95)
        XCTAssertGreaterThan(plateStroke.greenComponent, 0.95)
        XCTAssertGreaterThan(plateStroke.blueComponent, 0.95)
        let reducedTitle = try XCTUnwrap(reducedAnnouncement.childNode(withName: "major-announcement-title") as? SKLabelNode)
        XCTAssertEqual(reducedTitle.text, "◇  BOSS PHASE 3")

        let waveDriver = HUDLayoutDriver(snapshot: snapshot, events: [.waveCompleted(49)])
        let waveView = SKView(frame: .init(x: 0, y: 0, width: 960, height: 600))
        let waveScene = TetherstrikeScene()
        waveScene.driver = waveDriver
        waveView.presentScene(waveScene)
        waveScene.update(0)
        let waveAnnouncement = try XCTUnwrap(waveScene.childNode(withName: "//major-announcement"))
        XCTAssertEqual((waveAnnouncement.childNode(withName: "major-announcement-title") as? SKLabelNode)?.text, "✓  WAVE 49 CLEAR")
        XCTAssertEqual((waveAnnouncement.childNode(withName: "major-announcement-subtitle") as? SKLabelNode)?.text, "NODE SECURED")
    }

    @MainActor
    func testPickupApplicationReportsExactDeltaInOwningConsole() throws {
        let game = try GameSimulation(catalog: ContentLoader.bundled(), difficulty: .pilot, seed: 0x50_49_43_4B)
        var missileBefore = game.snapshot()
        missileBefore.player.inventory.missiles = 1
        missileBefore.hud.missiles = 1
        var missileAfter = missileBefore
        missileAfter.player.inventory.missiles = 3
        missileAfter.hud.missiles = 3
        let missileDriver = HUDLayoutDriver(snapshot: missileBefore)
        let missileView = SKView(frame: .init(x: 0, y: 0, width: 960, height: 600))
        let missileScene = TetherstrikeScene()
        missileScene.driver = missileDriver
        missileView.presentScene(missileScene)
        missileScene.update(0)
        missileDriver.currentSnapshot = missileAfter
        missileDriver.events = [.pickupCollected(.missile)]
        missileScene.update(1.0 / 60.0)

        let missileFeedback = try XCTUnwrap(missileScene.childNode(withName: "//hud-pickup-feedback") as? SKLabelNode)
        XCTAssertEqual(missileFeedback.text, "MISSILES +2")
        XCTAssertTrue(missileFeedback.hasActions())
        XCTAssertTrue(CGRect(x: 1_238, y: 70, width: 170, height: 270).contains(missileFeedback.calculateAccumulatedFrame()))
        XCTAssertTrue(try label("missiles", in: missileScene).hasActions())
        XCTAssertTrue(try XCTUnwrap(missileScene.childNode(withName: "//hud-right-alert-edge")).hasActions())
        XCTAssertFalse(missileScene["//arena-callout"].compactMap { $0 as? SKLabelNode }.contains { $0.text == "+ MISSILE" })

        var shieldBefore = game.snapshot()
        shieldBefore.player.shield = 50
        shieldBefore.hud.shield = 50
        var shieldAfter = shieldBefore
        shieldAfter.player.shield = 85
        shieldAfter.hud.shield = 85
        let shieldDriver = HUDLayoutDriver(snapshot: shieldBefore)
        shieldDriver.presentationSettings = .init(highContrastProjectiles: true, reducedFlashing: true, screenShake: 0)
        let shieldView = SKView(frame: .init(x: 0, y: 0, width: 960, height: 600))
        let shieldScene = TetherstrikeScene()
        shieldScene.driver = shieldDriver
        shieldView.presentScene(shieldScene)
        shieldScene.update(0)
        shieldDriver.currentSnapshot = shieldAfter
        shieldDriver.events = [.pickupCollected(.shield)]
        shieldScene.update(1.0 / 60.0)

        let shieldFeedback = try XCTUnwrap(shieldScene.childNode(withName: "//hud-pickup-feedback") as? SKLabelNode)
        XCTAssertEqual(shieldFeedback.text, "SHIELD +35")
        XCTAssertLessThanOrEqual(shieldFeedback.alpha, 0.681)
        XCTAssertTrue(CGRect(x: 32, y: 678, width: 170, height: 164).contains(shieldFeedback.calculateAccumulatedFrame()))
        XCTAssertFalse(try label("shield", in: shieldScene).hasActions())
        XCTAssertTrue(try XCTUnwrap(shieldScene.childNode(withName: "//hud-left-alert-edge")).hasActions())

        var weaponBefore = game.snapshot()
        weaponBefore.player.weaponTier = .quad
        weaponBefore.hud.weaponTier = .quad
        let weaponDriver = HUDLayoutDriver(snapshot: weaponBefore)
        let weaponView = SKView(frame: .init(x: 0, y: 0, width: 960, height: 600))
        let weaponScene = TetherstrikeScene()
        weaponScene.driver = weaponDriver
        weaponView.presentScene(weaponScene)
        weaponScene.update(0)
        weaponDriver.events = [.pickupCollected(.weapon)]
        weaponScene.update(1.0 / 60.0)
        XCTAssertEqual((weaponScene.childNode(withName: "//hud-pickup-feedback") as? SKLabelNode)?.text, "PRIMARY MAX")
    }

    @MainActor
    private func label(_ key: String, in scene: SKScene) throws -> SKLabelNode {
        try XCTUnwrap(scene.childNode(withName: "//hud-label-\(key)") as? SKLabelNode)
    }
}

@MainActor
private final class HUDLayoutDriver: GameSceneDriver {
    var currentSnapshot: GameSnapshot?
    var presentationSettings = PresentationSettings()
    var events: [GameEvent]

    init(snapshot: GameSnapshot, events: [GameEvent] = []) {
        currentSnapshot = snapshot
        self.events = events
    }
    func advance(deltaTime: TimeInterval) { }
    func drainPresentationEvents() -> [GameEvent] {
        defer { events.removeAll() }
        return events
    }
}
