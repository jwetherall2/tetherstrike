import AppKit
import Darwin
import Foundation
import SpriteKit
@_spi(Testing) import TetherstrikeCore
import TetherstrikePresentation

struct SnapshotFailure: Error, CustomStringConvertible {
    let description: String
}

func residentMemoryBytes() throws -> UInt64 {
    var info = mach_task_basic_info()
    var count = mach_msg_type_number_t(MemoryLayout<mach_task_basic_info_data_t>.size / MemoryLayout<natural_t>.size)
    let result = withUnsafeMutablePointer(to: &info) { pointer in
        pointer.withMemoryRebound(to: integer_t.self, capacity: Int(count)) {
            task_info(mach_task_self_, task_flavor_t(MACH_TASK_BASIC_INFO), $0, &count)
        }
    }
    guard result == KERN_SUCCESS else {
        throw SnapshotFailure(description: "could not read the presentation process memory footprint")
    }
    return info.resident_size
}

@MainActor
final class StaticDriver: GameSceneDriver {
    var currentSnapshot: GameSnapshot?
    var presentationSettings: PresentationSettings
    var events: [GameEvent]

    init(snapshot: GameSnapshot, settings: PresentationSettings = .init(), events: [GameEvent] = []) {
        currentSnapshot = snapshot
        presentationSettings = settings
        self.events = events
    }

    func advance(deltaTime: TimeInterval) { }
    func drainPresentationEvents() -> [GameEvent] {
        defer { events.removeAll() }
        return events
    }
}

@MainActor
func writeSnapshot(
    name: String,
    size: CGSize,
    driver: StaticDriver,
    secondSnapshot: GameSnapshot? = nil,
    secondEvents: [GameEvent] = [],
    output: URL
) throws -> Double {
    let view = SKView(frame: .init(origin: .zero, size: size))
    view.preferredFramesPerSecond = 60
    let scene = TetherstrikeScene()
    scene.driver = driver
    view.presentScene(scene)
    scene.update(0)
    if let secondSnapshot { driver.currentSnapshot = secondSnapshot }
    driver.events.append(contentsOf: secondEvents)
    scene.update(1.0 / 60.0)
    let start = Date.timeIntervalSinceReferenceDate
    guard let texture = view.texture(from: scene) else {
        throw SnapshotFailure(description: "SpriteKit could not rasterize \(name)")
    }
    let image = texture.cgImage()
    let elapsed = (Date.timeIntervalSinceReferenceDate - start) * 1_000
    guard let bitmap = NSBitmapImageRep(
        bitmapDataPlanes: nil, pixelsWide: Int(size.width), pixelsHigh: Int(size.height),
        bitsPerSample: 8, samplesPerPixel: 4, hasAlpha: true, isPlanar: false,
        colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0
    ) else { throw SnapshotFailure(description: "could not allocate \(name)") }
    NSGraphicsContext.saveGraphicsState()
    NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: bitmap)
    NSGraphicsContext.current?.imageInterpolation = .high
    NSImage(cgImage: image, size: .init(width: image.width, height: image.height)).draw(in: .init(origin: .zero, size: size))
    NSGraphicsContext.restoreGraphicsState()
    guard let png = bitmap.representation(using: .png, properties: [:]) else {
        throw SnapshotFailure(description: "could not encode \(name)")
    }
    let url = output.appendingPathComponent("\(name).png")
    try png.write(to: url, options: .atomic)
    guard let verify = NSBitmapImageRep(data: png) else { throw SnapshotFailure(description: "could not decode \(name)") }
    if verify.pixelsWide != Int(size.width) || verify.pixelsHigh != Int(size.height) { throw SnapshotFailure(description: "\(name) has wrong dimensions") }
    if png.count < 20_000 { throw SnapshotFailure(description: "\(name) appears blank or incomplete") }
    return elapsed
}

@MainActor
func measurePresentationUpdates(
    size: CGSize,
    driver: StaticDriver,
    warmupFrames: Int = 30,
    measuredFrames: Int = 600
) throws -> (averageMilliseconds: Double, percentile99Milliseconds: Double, maximumMilliseconds: Double, residentBytes: UInt64) {
    let view = SKView(frame: .init(origin: .zero, size: size))
    view.preferredFramesPerSecond = 60
    let scene = TetherstrikeScene()
    scene.driver = driver
    view.presentScene(scene)
    scene.update(0)
    for frame in 1...warmupFrames { scene.update(Double(frame) / 60) }

    var durations: [Double] = []
    durations.reserveCapacity(measuredFrames)
    for frame in 1...measuredFrames {
        let start = Date.timeIntervalSinceReferenceDate
        scene.update(Double(warmupFrames + frame) / 60)
        durations.append((Date.timeIntervalSinceReferenceDate - start) * 1_000)
    }
    guard !durations.isEmpty else { throw SnapshotFailure(description: "presentation timing produced no samples") }
    let sorted = durations.sorted()
    let percentileIndex = min(sorted.count - 1, Int((Double(sorted.count) * 0.99).rounded(.up)) - 1)
    return (
        durations.reduce(0, +) / Double(durations.count),
        sorted[percentileIndex],
        sorted.last ?? 0,
        try residentMemoryBytes()
    )
}

@MainActor
func runSnapshotChecks() throws {
    let catalog = try ContentLoader.bundled()
    let output = URL(fileURLWithPath: FileManager.default.currentDirectoryPath).appendingPathComponent("dist/snapshots", isDirectory: true)
    try FileManager.default.createDirectory(at: output, withIntermediateDirectories: true)

    var normal = try GameSimulation(catalog: catalog, difficulty: .pilot, seed: 0x5155)
    for _ in 0..<160 { normal.advance(input: .init(moveAxis: 0.3, isFiring: true)) }
    _ = normal.drainEvents()
    let normalDriver = StaticDriver(snapshot: normal.snapshot())
    let normalTime = try autoreleasepool {
        try writeSnapshot(name: "hud-1440x900", size: .init(width: 1_440, height: 900), driver: normalDriver, output: output)
    }
    _ = try autoreleasepool {
        try writeSnapshot(name: "hud-960x600", size: .init(width: 960, height: 600), driver: normalDriver, output: output)
    }

    var inboundFire = normal
    inboundFire._testClearHostileProjectiles()
    inboundFire._testInsertProjectile(
        owner: .enemy,
        kind: .hostileNeedle,
        at: inboundFire.player.position + .init(y: 600),
        velocity: .init(y: -300)
    )
    let inboundTracking = inboundFire.snapshot()
    var inboundDodge = inboundTracking
    guard let inboundIndex = inboundDodge.projectiles.firstIndex(where: { $0.owner == .enemy }) else {
        throw SnapshotFailure(description: "inbound-fire snapshot has no hostile projectile")
    }
    inboundDodge.projectiles[inboundIndex].position = inboundDodge.player.position + .init(y: 120)
    let inboundFireDriver = StaticDriver(snapshot: inboundTracking)
    _ = try autoreleasepool {
        try writeSnapshot(
            name: "inbound-fire-960x600",
            size: .init(width: 960, height: 600),
            driver: inboundFireDriver,
            secondSnapshot: inboundDodge,
            output: output
        )
    }

    var damageBefore = normal.snapshot()
    damageBefore.player.weaponTier = .quad
    damageBefore.hud.weaponTier = .quad
    damageBefore.player.shield = 100
    damageBefore.hud.shield = 100
    damageBefore.hud.combo = 6
    var damageAfter = damageBefore
    damageAfter.tick += 1
    damageAfter.player.weaponTier = .triple
    damageAfter.hud.weaponTier = .triple
    damageAfter.player.shield = 75
    damageAfter.hud.shield = 75
    damageAfter.hud.combo = 0
    let accessibleDriver = StaticDriver(
        snapshot: damageBefore,
        settings: .init(highContrastProjectiles: true, reducedFlashing: true, screenShake: 0)
    )
    _ = try autoreleasepool {
        try writeSnapshot(
            name: "accessibility-960x600",
            size: .init(width: 960, height: 600),
            driver: accessibleDriver,
            secondSnapshot: damageAfter,
            secondEvents: [.shieldHit(amount: 25)],
            output: output
        )
    }

    var rechargeSnapshot = normal.snapshot()
    rechargeSnapshot.tick = 180
    rechargeSnapshot.player.lastHitTick = 0
    rechargeSnapshot.player.shield = 58
    rechargeSnapshot.hud.shield = 58
    let rechargeDriver = StaticDriver(snapshot: rechargeSnapshot, events: [.shieldRechargeStarted])
    _ = try autoreleasepool {
        try writeSnapshot(name: "shield-recharge-960x600", size: .init(width: 960, height: 600), driver: rechargeDriver, output: output)
    }

    var tether = try GameSimulation(catalog: catalog, difficulty: .pilot, seed: 0xC1A0)
    tether._testInsertPickup(.weapon, at: .init(x: tether.player.position.x + 130, y: Arena.playerY + 280))
    tether.advance(input: .init(deployClaw: true))
    for _ in 0..<24 { tether.advance(input: .init()) }
    let tetherEvents = tether.drainEvents()
    guard tether.claw.isActive else { throw SnapshotFailure(description: "tether snapshot has no active tether") }
    let tetherDriver = StaticDriver(snapshot: tether.snapshot(), events: tetherEvents)
    _ = try autoreleasepool {
        try writeSnapshot(name: "tether-960x600", size: .init(width: 960, height: 600), driver: tetherDriver, output: output)
    }

    var tetherCapture = normal.snapshot()
    tetherCapture.claw = .init(phase: .retracting, headY: 520, capturedKind: .missile)
    let tetherCaptureDriver = StaticDriver(snapshot: tetherCapture, events: [.clawCaptured(.missile)])
    _ = try autoreleasepool {
        try writeSnapshot(name: "tether-capture-960x600", size: .init(width: 960, height: 600), driver: tetherCaptureDriver, output: output)
    }

    var railStatus = normal.snapshot()
    railStatus.hud.shield = 20
    railStatus.player.shield = 20
    railStatus.hud.weaponTier = .quad
    railStatus.player.weaponTier = .quad
    railStatus.hud.score = 147_500
    railStatus.hud.bankedScore = 100_000
    railStatus.hud.combo = 6
    railStatus.hud.wave = 84
    railStatus.hud.difficulty = .ace
    railStatus.player.inventory = .init(missiles: 2, bombs: 1)
    railStatus.hud.missiles = 2
    railStatus.hud.bombs = 1
    railStatus.claw = .init(phase: .retracting, headY: 470, capturedKind: .shield)
    var railBaseline = railStatus
    railBaseline.hud.score = 145_000
    railBaseline.hud.combo = 5
    let railStatusDriver = StaticDriver(snapshot: railBaseline)
    _ = try autoreleasepool {
        try writeSnapshot(name: "rail-status-960x600", size: .init(width: 960, height: 600), driver: railStatusDriver, secondSnapshot: railStatus, output: output)
    }

    var weaponFeedback = normal.snapshot()
    weaponFeedback.player.weaponTier = .quad
    weaponFeedback.hud.weaponTier = .quad
    let weaponFeedbackDriver = StaticDriver(snapshot: weaponFeedback, events: [.primaryFired(tier: .quad)])
    _ = try autoreleasepool {
        try writeSnapshot(
            name: "weapon-feedback-960x600",
            size: .init(width: 960, height: 600),
            driver: weaponFeedbackDriver,
            secondSnapshot: weaponFeedback,
            output: output
        )
    }

    let ordnanceFeedbackDriver = StaticDriver(
        snapshot: normal.snapshot(),
        events: [.missileFired, .bombDetonated]
    )
    _ = try autoreleasepool {
        try writeSnapshot(
            name: "ordnance-feedback-960x600",
            size: .init(width: 960, height: 600),
            driver: ordnanceFeedbackDriver,
            secondSnapshot: normal.snapshot(),
            output: output
        )
    }

    let destructionBaseline = normal.snapshot()
    guard let destructionTarget = destructionBaseline.enemies.first else {
        throw SnapshotFailure(description: "destruction feedback snapshot has no enemy target")
    }
    var destructionAfter = destructionBaseline
    destructionAfter.tick += 1
    destructionAfter.enemies.removeAll { $0.id == destructionTarget.id }
    let destructionFeedbackDriver = StaticDriver(
        snapshot: destructionBaseline,
        settings: .init(highContrastProjectiles: true, reducedFlashing: true, screenShake: 0)
    )
    _ = try autoreleasepool {
        try writeSnapshot(
            name: "destruction-feedback-960x600",
            size: .init(width: 960, height: 600),
            driver: destructionFeedbackDriver,
            secondSnapshot: destructionAfter,
            secondEvents: [.enemyDestroyed(id: destructionTarget.id, presentationID: destructionTarget.presentationID)],
            output: output
        )
    }

    var playerDestroyed = normal.snapshot()
    playerDestroyed.tick += 1
    playerDestroyed.player.alive = false
    playerDestroyed.player.shield = 0
    playerDestroyed.hud.shield = 0
    let playerDestructionDriver = StaticDriver(
        snapshot: normal.snapshot(),
        settings: .init(highContrastProjectiles: true, reducedFlashing: true, screenShake: 0)
    )
    _ = try autoreleasepool {
        try writeSnapshot(
            name: "player-destruction-960x600",
            size: .init(width: 960, height: 600),
            driver: playerDestructionDriver,
            secondSnapshot: playerDestroyed,
            secondEvents: [.playerDestroyed],
            output: output
        )
    }

    var boss = try GameSimulation(catalog: catalog, difficulty: .ace, checkpoint: .init(nextWave: 49, campaignSeed: 0xB055, inventory: .init(missiles: 9, bombs: 5), weaponTier: .quad))
    for _ in 0..<100 { boss.advance(input: .init()) }
    _ = boss.drainEvents()
    guard boss.snapshot().hud.bossHealthFraction != nil else { throw SnapshotFailure(description: "boss snapshot has no boss") }
    let bossDriver = StaticDriver(snapshot: boss.snapshot())
    _ = try autoreleasepool {
        try writeSnapshot(name: "boss-1440x900", size: .init(width: 1_440, height: 900), driver: bossDriver, output: output)
    }
    var phaseChangeSnapshot = boss.snapshot()
    guard let phaseBossIndex = phaseChangeSnapshot.enemies.firstIndex(where: { $0.bossID != nil }) else {
        throw SnapshotFailure(description: "boss phase snapshot has no boss")
    }
    phaseChangeSnapshot.enemies[phaseBossIndex].bossPhase = 1
    phaseChangeSnapshot.enemies[phaseBossIndex].health = phaseChangeSnapshot.enemies[phaseBossIndex].maxHealth * 0.48
    phaseChangeSnapshot.hud.bossHealthFraction = 0.48
    let phaseChangeDriver = StaticDriver(snapshot: phaseChangeSnapshot, events: [.bossPhaseChanged(id: "snapshot-boss", phase: 1)])
    _ = try autoreleasepool {
        try writeSnapshot(name: "boss-phase-960x600", size: .init(width: 960, height: 600), driver: phaseChangeDriver, output: output)
    }

    var pickupBefore = normal.snapshot()
    pickupBefore.player.weaponTier = .twin
    pickupBefore.hud.weaponTier = .twin
    var pickupAfter = pickupBefore
    pickupAfter.player.weaponTier = .triple
    pickupAfter.hud.weaponTier = .triple
    let pickupFeedbackDriver = StaticDriver(snapshot: pickupBefore)
    _ = try autoreleasepool {
        try writeSnapshot(
            name: "pickup-feedback-960x600",
            size: .init(width: 960, height: 600),
            driver: pickupFeedbackDriver,
            secondSnapshot: pickupAfter,
            secondEvents: [.pickupCollected(.weapon)],
            output: output
        )
    }

    var stress = try GameSimulation(catalog: catalog, difficulty: .ace, seed: 0x250)
    for index in 0..<250 {
        stress._testInsertProjectile(owner: .enemy, kind: index.isMultiple(of: 4) ? .homingHostile : .hostile, at: .init(x: Arena.minX + 40 + Double(index % 20) * 46, y: 220 + Double((index / 20) % 13) * 48), velocity: .zero, damage: 0)
    }
    guard stress.projectiles.count == 250 else { throw SnapshotFailure(description: "stress snapshot does not contain 250 projectiles") }
    let stressDriver = StaticDriver(snapshot: stress.snapshot(), settings: .init(highContrastProjectiles: true))
    let stressTime = try autoreleasepool {
        try writeSnapshot(name: "stress-250-1440x900", size: .init(width: 1_440, height: 900), driver: stressDriver, output: output)
    }
    let presentationDriver = StaticDriver(snapshot: stress.snapshot(), settings: .init(highContrastProjectiles: true))
    let presentationTiming = try autoreleasepool {
        try measurePresentationUpdates(
            size: .init(width: 1_440, height: 900),
            driver: presentationDriver
        )
    }
    // GPU-to-CPU texture readback is intentionally not the presentation-frame metric;
    // the core verifier separately enforces the 33 ms simulation budget.
    if stressTime > 500 { throw SnapshotFailure(description: String(format: "250-projectile raster readback appears stalled: %.2f ms", stressTime)) }
    if presentationTiming.averageMilliseconds >= 16.67 {
        throw SnapshotFailure(description: String(format: "250-projectile presentation updates cannot sustain 60 Hz: %.2f ms average", presentationTiming.averageMilliseconds))
    }
    if presentationTiming.percentile99Milliseconds >= 33 {
        throw SnapshotFailure(description: String(format: "250-projectile presentation update p99 exceeded 33 ms: %.2f ms", presentationTiming.percentile99Milliseconds))
    }
    let residentBytes = presentationTiming.residentBytes
    if residentBytes >= 500 * 1_024 * 1_024 {
        throw SnapshotFailure(description: String(format: "presentation qualification exceeded the 500 MB steady-state memory target: %.1f MB", Double(residentBytes) / 1_048_576))
    }

    print(String(format: "PASS: sixteen SpriteKit snapshots at 960×600/1440×900; normal %.2f ms, 250-projectile readback %.2f ms; presentation update %.3f ms average, %.3f ms p99, %.3f ms maximum; %.1f MB resident memory", normalTime, stressTime, presentationTiming.averageMilliseconds, presentationTiming.percentile99Milliseconds, presentationTiming.maximumMilliseconds, Double(residentBytes) / 1_048_576))
    print("Snapshots: \(output.path)")
}

do {
    try MainActor.assumeIsolated { try runSnapshotChecks() }
} catch {
    fputs("FAIL: \(error)\n", stderr)
    exit(1)
}
