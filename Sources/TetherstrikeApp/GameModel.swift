import AppKit
import Combine
import TetherstrikeAppSupport
import TetherstrikeCore
import TetherstrikePresentation

enum AppScreen: Equatable {
    case disclaimer, title, newCampaign, scores, settings, credits, briefing(Sector), gameplay, ending(Difficulty, Int)
}

enum GameOverlay: Equatable {
    case tutorial(Int), paused, controllerDisconnected, checkpoint(Checkpoint), gameOver
}

struct ContinueCampaignSummary: Equatable {
    let difficulty: Difficulty
    let nextWave: Int

    var titleValue: String {
        "\(difficulty.displayName.uppercased()) / W\(String(format: "%02d", nextWave))"
    }
}

enum GameplayInputPolicy {
    static func allowsInput(while overlay: GameOverlay?) -> Bool {
        guard let overlay else { return true }
        if case .tutorial = overlay { return true }
        return false
    }
}

@MainActor
final class GameModel: ObservableObject, GameSceneDriver {
    @Published var screen: AppScreen = .disclaimer
    @Published var overlay: GameOverlay?
    @Published var saveData = SaveData()
    @Published var startupError: String?
    @Published var saveNotice: String?
    var currentSnapshot: GameSnapshot?

    let settings = AppSettings()
    let input = InputCoordinator()
    let scene = TetherstrikeScene()
    private let audio = AudioService()
    private let store: SaveStore
    private var catalog: ContentCatalog?
    private var simulation: GameSimulation?
    private var accumulator: TimeInterval = 0
    private var presentationEvents: [GameEvent] = []
    private var selectedDifficulty: Difficulty = .pilot
    private var tutorialStep = 0

    var presentationSettings: PresentationSettings { settings.presentation }
    var renderInterpolationAlpha: Double { min(max(accumulator / GameSimulation.fixedTimeStep, 0), 1) }
    var audioPlaybackIntent: AudioPlaybackIntent { audio.playbackIntent }
    var lastPlayedEffectName: String? { audio.lastEffectName }

    init(store: SaveStore? = nil) {
        #if DEBUG
        if let override = ProcessInfo.processInfo.environment["TETHERSTRIKE_SAVE_DIRECTORY"] {
            self.store = SaveStore(directory: URL(fileURLWithPath: override, isDirectory: true))
            settings.fullscreen = false
            settings.highContrastProjectiles = false
            settings.reducedFlashing = false
        } else {
            self.store = store ?? SaveStore()
        }
        #else
        self.store = store ?? SaveStore()
        #endif
        scene.driver = self
        do {
            let catalog = try ContentLoader.bundled()
            try ContentValidator.validate(catalog)
            self.catalog = catalog
            try validateRuntimeResources()
        } catch {
            startupError = "Campaign content could not be loaded: \(error)"
        }
        do {
            switch try self.store.load() {
            case .fresh(let save), .loaded(let save): saveData = save
            case .recoveredFromBackup(let save):
                saveData = save
                saveNotice = "The primary save was damaged. Tetherstrike restored the last valid backup."
            case .recoveredFromInterruptedWrite(let save):
                saveData = save
                saveNotice = "Tetherstrike recovered progress from an interrupted save operation."
            }
        } catch {
            saveNotice = "The save could not be read. Progress is unchanged on disk; a new campaign can still be started."
        }
        input.restoreActiveProfile(named: saveData.lastUsedInputProfile)
        input.onActiveControllerDisconnect = { [weak self] in self?.handleControllerDisconnect() }
        settings.onChange = { [weak self] in
            guard let self else { return }
            self.audio.apply(settings: self.settings)
        }
        audio.apply(settings: settings)
        audio.playMusic("title-loop")
        observeApplicationLifecycle()
        #if DEBUG
        applyUITestFixture()
        #endif
    }

    func acceptDisclaimer() { screen = .title }

    func startNewCampaign(_ difficulty: Difficulty) {
        guard let catalog else { return }
        input.clearTransientState()
        selectedDifficulty = difficulty
        let seed = UInt64(Date().timeIntervalSince1970 * 1_000) ^ UInt64.random(in: 1...UInt64.max)
        let checkpoint = Checkpoint(campaignSeed: seed)
        do {
            simulation = try GameSimulation(catalog: catalog, difficulty: difficulty, seed: seed, checkpoint: checkpoint)
            accumulator = 0
            saveData.campaigns[difficulty] = CampaignSlot(checkpoint: checkpoint)
            persistSave()
            currentSnapshot = simulation?.snapshot()
            tutorialStep = 0
            screen = .briefing(.frontierAlarm)
            scene.preload(sector: .frontierAlarm)
            overlay = nil
        } catch { startupError = "Campaign could not start: \(error)" }
    }

    func continueCampaign(_ difficulty: Difficulty? = nil) {
        let selected = difficulty ?? preferredContinueDifficulty()
        guard let catalog, let slot = saveData.campaigns[selected], !slot.completed else { screen = .newCampaign; return }
        input.clearTransientState()
        selectedDifficulty = selected
        do {
            simulation = try GameSimulation(catalog: catalog, difficulty: selected, seed: slot.checkpoint.campaignSeed, checkpoint: slot.checkpoint)
            accumulator = 0
            currentSnapshot = simulation?.snapshot()
            tutorialStep = slot.checkpoint.nextWave == 1 ? 0 : 3
            let sector = Sector.forWave(slot.checkpoint.nextWave)
            screen = [1, 17, 33, 50, 67, 84].contains(slot.checkpoint.nextWave) ? .briefing(sector) : .gameplay
            scene.preload(sector: sector)
            overlay = nil
            audio.playMusic(musicName(for: sector))
        } catch { startupError = "Campaign could not resume: \(error)" }
    }

    func beginBriefedWave() {
        simulation?.setPaused(false)
        input.clearTransientState()
        screen = .gameplay
        if currentSnapshot?.hud.wave == 1, tutorialStep < 3 { overlay = .tutorial(tutorialStep) }
        else { overlay = nil }
        scene.resetClock()
        audio.playMusic(musicName(for: Sector.forWave(currentSnapshot?.hud.wave ?? 1)))
    }

    func dismissCheckpoint() {
        overlay = nil
        guard let wave = currentSnapshot?.hud.wave else { return }
        let sector = Sector.forWave(wave)
        if [17, 33, 50, 67, 84].contains(wave) {
            scene.preload(sector: sector)
            screen = .briefing(sector)
        } else {
            simulation?.setPaused(false)
            input.clearTransientState()
            scene.resetClock()
            audio.resume()
        }
    }

    func resumeAfterPause() {
        simulation?.setPaused(false)
        if isTutorialPending {
            // Tutorial suspension is owned by the app layer. Discard the paired
            // pause events so returning from focus loss, a user pause, or a
            // controller disconnect cannot replace the unfinished prompt.
            _ = simulation?.drainEvents()
            overlay = .tutorial(tutorialStep)
        } else {
            overlay = nil
        }
        audio.resume()
        input.clearTransientState()
        scene.resetClock()
    }

    func togglePause() {
        guard screen == .gameplay, simulation?.status == .playing else { return }
        if simulation?.paused == true {
            resumeAfterPause()
        } else {
            simulation?.setPaused(true)
            overlay = .paused
            audio.pause()
            input.clearTransientState()
        }
    }

    func retryBlock() {
        simulation?.restoreCheckpoint()
        accumulator = 0
        input.clearTransientState()
        currentSnapshot = simulation?.snapshot()
        overlay = nil
        screen = .gameplay
        scene.resetClock()
    }

    func quitToTitle() {
        if let simulation {
            saveData.campaigns[selectedDifficulty] = CampaignSavePolicy.slotWhenLeavingCampaign(
                checkpoint: simulation.checkpoint,
                status: simulation.status,
                existing: saveData.campaigns[selectedDifficulty]
            )
            if simulation.status == .destroyed {
                saveData.record(.init(score: simulation.bankedScore, wave: simulation.currentWave, completed: false), difficulty: selectedDifficulty)
            }
            persistSave()
        }
        input.clearTransientState()
        simulation = nil; currentSnapshot = nil; accumulator = 0; overlay = nil; screen = .title
        audio.playMusic("title-loop")
    }

    func advance(deltaTime: TimeInterval) {
        guard screen == .gameplay, simulation != nil else { return }
        let frame = input.frame(bindings: settings.bindings)
        let tutorialWasPending = isTutorialPending
        let tutorialCompleted = updateTutorial(with: frame)
        if tutorialWasPending, !tutorialCompleted {
            // Keep the authored wave at tick zero while the player reads and
            // acknowledges the onboarding prompts. This prevents the real
            // enemies from attacking before controls have been introduced.
            accumulator = 0
            input.consumePendingPresses()
            return
        }
        // Mutate the stored simulation in place. Copying it to a local value here would
        // force copy-on-write duplication of its entity arrays on every rendered frame.
        let consumedInputFrames = simulation?.advance(realTime: deltaTime, accumulator: &accumulator, input: frame) ?? 0
        if consumedInputFrames > 0 { input.consumePendingPresses() }
        let events = simulation?.drainEvents() ?? []
        guard let snapshot = simulation?.snapshot() else { return }
        currentSnapshot = snapshot
        if !snapshot.paused { updateGameplayMusic(snapshot) }
        process(events)
        presentationEvents.append(contentsOf: events)
    }

    func drainPresentationEvents() -> [GameEvent] {
        defer { presentationEvents.removeAll(keepingCapacity: true) }
        return presentationEvents
    }

    func scores(for difficulty: Difficulty) -> [HighScore] { saveData.scores[difficulty, default: []] }
    var continueSummary: ContinueCampaignSummary? {
        guard let difficulty = Difficulty.allCases.first(where: { saveData.campaigns[$0]?.completed == false }),
              let slot = saveData.campaigns[difficulty]
        else { return nil }
        return ContinueCampaignSummary(difficulty: difficulty, nextWave: slot.checkpoint.nextWave)
    }
    var canContinue: Bool { continueSummary != nil }
    func playMenuMove() { audio.playEffect("menu-move") }
    func playMenuSelect() { audio.playEffect("menu-select") }
    func confirmMenuAction(_ action: () -> Void) {
        playMenuSelect()
        action()
    }

    private func preferredContinueDifficulty() -> Difficulty {
        if let active = Difficulty.allCases.first(where: { saveData.campaigns[$0]?.completed == false }) { return active }
        return .pilot
    }

    @discardableResult
    private func updateTutorial(with input: InputFrame) -> Bool {
        guard isTutorialPending else { return false }
        let completed: Bool
        switch tutorialStep {
        case 0: completed = abs(input.moveAxis) > 0.2 || input.pointerTargetX != nil
        case 1: completed = input.isFiring
        default: completed = input.deployClaw
        }
        if completed {
            tutorialStep += 1
            overlay = tutorialStep < 3 ? .tutorial(tutorialStep) : nil
        }
        return tutorialStep == 3
    }

    private var isTutorialPending: Bool {
        currentSnapshot?.hud.wave == 1 && tutorialStep < 3
    }

    private func process(_ events: [GameEvent]) {
        for event in events {
            switch event {
            case .primaryFired(let tier): audio.playEffect("primary-\(tier.rawValue)")
            case .missileFired: audio.playEffect("missile")
            case .bombDetonated: audio.playEffect("bomb")
            case .clawExtended: audio.playEffect("claw-extend")
            case .clawCaptured: audio.playEffect("claw-capture")
            case .shieldHit: audio.playEffect("shield-hit")
            case .shieldRechargeStarted: audio.playEffect("shield-recharge")
            case .enemyDestroyed: audio.playEffect("explosion")
            case .bossPhaseChanged: audio.playEffect("alert")
            case .pickupCollected(let kind): audio.playEffect("pickup-\(kind.rawValue)")
            case .pauseChanged(let paused):
                if paused {
                    if overlay != .controllerDisconnected, !isCheckpointOverlay { overlay = .paused }
                } else {
                    overlay = nil
                }
                if paused { audio.pause() } else { audio.resume() }
            case .checkpoint(let checkpoint):
                simulation?.setPaused(true)
                input.clearTransientState()
                audio.pause()
                saveData.campaigns[selectedDifficulty] = CampaignSlot(checkpoint: checkpoint)
                persistSave()
                scene.preload(sector: Sector.forWave(checkpoint.nextWave))
                overlay = .checkpoint(checkpoint)
            case .playerDestroyed:
                overlay = .gameOver
                audio.playEffect("player-destroyed")
            case .waveCompleted(let wave) where [16, 32, 66, 83].contains(wave):
                if overlay == nil {
                    let sector = Sector.forWave(wave + 1)
                    scene.preload(sector: sector)
                    screen = .briefing(sector)
                }
            case .campaignCompleted(let score):
                let result = HighScore(score: score, wave: 99, completed: true)
                saveData.record(result, difficulty: selectedDifficulty)
                saveData.completionFlags.insert(selectedDifficulty)
                if let checkpoint = simulation?.checkpoint { saveData.campaigns[selectedDifficulty] = CampaignSlot(checkpoint: checkpoint, completed: true) }
                persistSave()
                screen = .ending(selectedDifficulty, score); overlay = nil
                audio.playMusic("ending-cue")
            default: break
            }
        }
    }

    private func persistSave() {
        saveData.lastUsedInputProfile = input.activeProfile.rawValue
        do { try store.save(saveData) }
        catch { saveNotice = "Progress could not be saved: \(error.localizedDescription)" }
    }

    private var isCheckpointOverlay: Bool {
        if case .checkpoint = overlay { return true }
        return false
    }

    private func handleControllerDisconnect() {
        guard screen == .gameplay else { return }
        simulation?.setPaused(true)
        overlay = .controllerDisconnected
        audio.pause()
    }

    private func observeApplicationLifecycle() {
        NotificationCenter.default.addObserver(forName: NSApplication.didResignActiveNotification, object: nil, queue: .main) { [weak self] _ in
            Task { @MainActor in self?.pauseForInterruption() }
        }
        NotificationCenter.default.addObserver(forName: NSApplication.didBecomeActiveNotification, object: nil, queue: .main) { [weak self] _ in
            Task { @MainActor in self?.resumeNonGameplayAudioAfterInterruption() }
        }
        NSWorkspace.shared.notificationCenter.addObserver(forName: NSWorkspace.willSleepNotification, object: nil, queue: .main) { [weak self] _ in
            Task { @MainActor in self?.pauseForInterruption() }
        }
        NSWorkspace.shared.notificationCenter.addObserver(forName: NSWorkspace.didWakeNotification, object: nil, queue: .main) { [weak self] _ in
            Task { @MainActor in
                self?.audio.recoverOutput()
                self?.resumeNonGameplayAudioAfterInterruption()
            }
        }
    }

    private func pauseForInterruption() {
        audio.pause()
        guard screen == .gameplay, simulation?.status == .playing else { return }
        simulation?.setPaused(true)
        if overlay != .controllerDisconnected, !isCheckpointOverlay { overlay = .paused }
        input.clearTransientState()
        scene.resetClock()
    }

    private func resumeNonGameplayAudioAfterInterruption() {
        if screen == .gameplay || (screen == .settings && currentSnapshot != nil) { return }
        audio.resume()
    }

    private func musicName(for sector: Sector) -> String {
        switch sector { case .frontierAlarm, .enemyInterior: "combat-one"; case .shatteredRelay, .furnaceReach: "combat-two"; case .umbraGate, .lastVector: "combat-three" }
    }

    private func updateGameplayMusic(_ snapshot: GameSnapshot) {
        if snapshot.hud.bossHealthFraction != nil {
            audio.playMusic(snapshot.hud.wave == 49 ? "boss-one" : "boss-two")
        } else {
            audio.playMusic(musicName(for: Sector.forWave(snapshot.hud.wave)))
        }
    }

    private func validateRuntimeResources() throws {
        guard let catalog else { return }
        let enemyArt = catalog.enemies.values.flatMap { enemy in
            [enemy.presentationID, "\(enemy.presentationID)-fire", "\(enemy.presentationID)-damaged", "\(enemy.presentationID)-destroy"]
        }
        let bossArt = catalog.bosses.values.flatMap { boss in
            [boss.presentationID]
                + (2...boss.phases.count).map { "\(boss.presentationID)-phase-\($0)" }
                + ["\(boss.presentationID)-damaged", "\(boss.presentationID)-destroy"]
        }
        let art = [
            "opening", "ending", "player-tier-1", "player-tier-2", "player-tier-3", "player-tier-4", "player-thrust-1", "player-thrust-2", "player-hit", "player-shield",
            "player-destroy-1", "player-destroy-2", "player-destroy-3", "player-destroy-4", "claw-head", "claw-link", "effect-explosion", "effect-debris",
            "pickup-weapon", "pickup-missile", "pickup-bomb", "pickup-shield", "projectile-primary-1", "projectile-primary-2", "projectile-primary-3", "projectile-missile",
            "projectile-hostile-orb", "projectile-hostile-needle", "projectile-hostile-spread", "projectile-hostile-homing",
        ] + enemyArt + bossArt + Sector.allCases.flatMap { sector -> [String] in
            let prefix: String
            switch sector {
            case .frontierAlarm: prefix = "sector-frontier-alarm"
            case .shatteredRelay: prefix = "sector-shattered-relay"
            case .umbraGate: prefix = "sector-umbra-gate"
            case .enemyInterior: prefix = "sector-enemy-interior"
            case .furnaceReach: prefix = "sector-furnace-reach"
            case .lastVector: prefix = "sector-last-vector"
            }
            return ["\(prefix)-far", "\(prefix)-middle", "\(prefix)-near", "\(prefix)-briefing"]
        }
        let audio = ["title-loop", "combat-one", "combat-two", "combat-three", "boss-one", "boss-two", "ending-cue", "primary-1", "primary-2", "primary-3", "primary-4", "missile", "bomb", "claw-extend", "claw-capture", "pickup-weapon", "pickup-missile", "pickup-bomb", "pickup-shield", "shield-hit", "shield-recharge", "explosion", "player-destroyed", "alert", "menu-move", "menu-select"]
        for name in art where resourceURL(name: name, extension: "png", folder: "Art") == nil { throw RuntimeResourceError.missing("Art/\(name).png") }
        for name in audio where resourceURL(name: name, extension: "wav", folder: "Audio") == nil { throw RuntimeResourceError.missing("Audio/\(name).wav") }
    }

    private func resourceURL(name: String, extension fileExtension: String, folder: String) -> URL? {
        if let url = Bundle.main.url(forResource: name, withExtension: fileExtension, subdirectory: folder) { return url }
        let development = URL(fileURLWithPath: FileManager.default.currentDirectoryPath).appendingPathComponent("Resources/\(folder)/\(name).\(fileExtension)")
        return FileManager.default.fileExists(atPath: development.path) ? development : nil
    }

    #if DEBUG
    private func applyUITestFixture() {
        guard let fixture = ProcessInfo.processInfo.environment["TETHERSTRIKE_UI_FIXTURE"] else { return }
        switch fixture {
        case "ending":
            screen = .ending(.pilot, 987_654)
        case "scores-unlocked":
            saveData.completionFlags.insert(.pilot)
            saveData.record(.init(score: 987_654, wave: 99, completed: true), difficulty: .pilot)
            screen = .scores
        case "checkpoint":
            guard let catalog else { return }
            let checkpoint = Checkpoint(nextWave: 50, campaignSeed: 0x51A7, bankedScore: 123_450, inventory: .init(missiles: 7, bombs: 4), weaponTier: .quad)
            simulation = try? GameSimulation(catalog: catalog, difficulty: .pilot, checkpoint: checkpoint)
            currentSnapshot = simulation?.snapshot()
            screen = .gameplay
            process([.checkpoint(checkpoint)])
        case "pause":
            guard let catalog else { return }
            let checkpoint = Checkpoint(nextWave: 84, campaignSeed: 0x51A8, bankedScore: 456_700, inventory: .init(missiles: 5, bombs: 3), weaponTier: .triple)
            simulation = try? GameSimulation(catalog: catalog, difficulty: .ace, checkpoint: checkpoint)
            simulation?.setPaused(true)
            currentSnapshot = simulation?.snapshot()
            screen = .gameplay
            overlay = .paused
            audio.pause()
        case "controller-disconnected":
            guard let catalog else { return }
            let checkpoint = Checkpoint(nextWave: 17, campaignSeed: 0x51A9, bankedScore: 78_900, inventory: .init(missiles: 4, bombs: 2), weaponTier: .twin)
            simulation = try? GameSimulation(catalog: catalog, difficulty: .pilot, checkpoint: checkpoint)
            simulation?.setPaused(true)
            currentSnapshot = simulation?.snapshot()
            screen = .gameplay
            overlay = .controllerDisconnected
            audio.pause()
        case "briefing-frontier-alarm": screen = .briefing(.frontierAlarm)
        case "briefing-shattered-relay": screen = .briefing(.shatteredRelay)
        case "briefing-umbra-gate": screen = .briefing(.umbraGate)
        case "briefing-enemy-interior": screen = .briefing(.enemyInterior)
        case "briefing-furnace-reach": screen = .briefing(.furnaceReach)
        case "briefing-last-vector": screen = .briefing(.lastVector)
        default: break
        }
    }
    #endif
}

private enum RuntimeResourceError: Error, CustomStringConvertible {
    case missing(String)
    var description: String { switch self { case .missing(let path): "Missing required release resource \(path)" } }
}
