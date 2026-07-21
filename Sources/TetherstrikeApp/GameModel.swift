import AppKit
import Combine
import TetherstrikeCore
import TetherstrikePresentation

enum AppScreen: Equatable {
    case disclaimer, title, newCampaign, scores, settings, credits, briefing(Sector), gameplay, ending(Difficulty, Int)
}

enum GameOverlay: Equatable {
    case tutorial(Int), paused, controllerDisconnected, checkpoint(Checkpoint), gameOver
}

@MainActor
final class GameModel: ObservableObject, GameSceneDriver {
    @Published var screen: AppScreen = .disclaimer
    @Published var overlay: GameOverlay?
    @Published var saveData = SaveData()
    @Published var startupError: String?
    @Published var saveNotice: String?
    @Published var currentSnapshot: GameSnapshot?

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

    init(store: SaveStore = SaveStore()) {
        self.store = store
        scene.driver = self
        do {
            let catalog = try ContentLoader.bundled()
            try ContentValidator.validate(catalog)
            self.catalog = catalog
        } catch {
            startupError = "Campaign content could not be loaded: \(error)"
        }
        do {
            switch try store.load() {
            case .fresh(let save), .loaded(let save): saveData = save
            case .recoveredFromBackup(let save):
                saveData = save
                saveNotice = "The primary save was damaged. Tetherstrike restored the last valid backup."
            }
        } catch {
            saveNotice = "The save could not be read. Progress is unchanged on disk; a new campaign can still be started."
        }
        input.onActiveControllerDisconnect = { [weak self] in self?.handleControllerDisconnect() }
        audio.apply(settings: settings)
        audio.playMusic("title-loop")
        observeApplicationLifecycle()
    }

    func acceptDisclaimer() { screen = .title }

    func startNewCampaign(_ difficulty: Difficulty) {
        guard let catalog else { return }
        selectedDifficulty = difficulty
        let seed = UInt64(Date().timeIntervalSince1970 * 1_000) ^ UInt64.random(in: 1...UInt64.max)
        let checkpoint = Checkpoint(campaignSeed: seed)
        do {
            simulation = try GameSimulation(catalog: catalog, difficulty: difficulty, seed: seed, checkpoint: checkpoint)
            saveData.campaigns[difficulty] = CampaignSlot(checkpoint: checkpoint)
            persistSave()
            currentSnapshot = simulation?.snapshot()
            tutorialStep = 0
            screen = .briefing(.frontierAlarm)
            overlay = nil
        } catch { startupError = "Campaign could not start: \(error)" }
    }

    func continueCampaign(_ difficulty: Difficulty? = nil) {
        let selected = difficulty ?? preferredContinueDifficulty()
        guard let catalog, let slot = saveData.campaigns[selected], !slot.completed else { screen = .newCampaign; return }
        selectedDifficulty = selected
        do {
            simulation = try GameSimulation(catalog: catalog, difficulty: selected, seed: slot.checkpoint.campaignSeed, checkpoint: slot.checkpoint)
            currentSnapshot = simulation?.snapshot()
            tutorialStep = slot.checkpoint.nextWave == 1 ? 0 : 3
            let sector = Sector.forWave(slot.checkpoint.nextWave)
            screen = [1, 17, 33, 50, 67, 84].contains(slot.checkpoint.nextWave) ? .briefing(sector) : .gameplay
            overlay = nil
            audio.playMusic(musicName(for: sector))
        } catch { startupError = "Campaign could not resume: \(error)" }
    }

    func beginBriefedWave() {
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
        if [17, 33, 50, 67, 84].contains(wave) { screen = .briefing(sector) }
    }

    func resumeAfterPause() {
        simulation?.setPaused(false)
        overlay = nil
        audio.resume()
        input.clearTransientState()
        scene.resetClock()
    }

    func retryBlock() {
        simulation?.restoreCheckpoint()
        currentSnapshot = simulation?.snapshot()
        overlay = nil
        screen = .gameplay
        scene.resetClock()
    }

    func quitToTitle() {
        if let simulation {
            saveData.campaigns[selectedDifficulty] = CampaignSlot(checkpoint: simulation.checkpoint)
            persistSave()
        }
        simulation = nil; currentSnapshot = nil; overlay = nil; screen = .title
        audio.playMusic("title-loop")
    }

    func advance(deltaTime: TimeInterval) {
        guard screen == .gameplay, var game = simulation else { return }
        audio.apply(settings: settings)
        let frame = input.frame(bindings: settings.bindings)
        updateTutorial(with: frame)
        game.advance(realTime: deltaTime, accumulator: &accumulator, input: frame)
        let events = game.drainEvents()
        simulation = game
        currentSnapshot = game.snapshot()
        process(events)
        presentationEvents.append(contentsOf: events)
    }

    func drainPresentationEvents() -> [GameEvent] {
        defer { presentationEvents.removeAll(keepingCapacity: true) }
        return presentationEvents
    }

    func scores(for difficulty: Difficulty) -> [HighScore] { saveData.scores[difficulty, default: []] }
    var canContinue: Bool { saveData.campaigns.values.contains { !$0.completed } }

    private func preferredContinueDifficulty() -> Difficulty {
        if let active = Difficulty.allCases.first(where: { saveData.campaigns[$0]?.completed == false }) { return active }
        return .pilot
    }

    private func updateTutorial(with input: InputFrame) {
        guard currentSnapshot?.hud.wave == 1, tutorialStep < 3 else { return }
        let completed: Bool
        switch tutorialStep {
        case 0: completed = abs(input.moveAxis) > 0.2
        case 1: completed = input.isFiring
        default: completed = input.deployClaw
        }
        if completed {
            tutorialStep += 1
            overlay = tutorialStep < 3 ? .tutorial(tutorialStep) : nil
        }
    }

    private func process(_ events: [GameEvent]) {
        for event in events {
            switch event {
            case .primaryFired: audio.playEffect("primary")
            case .missileFired: audio.playEffect("missile")
            case .bombDetonated: audio.playEffect("bomb")
            case .clawExtended: audio.playEffect("claw-extend")
            case .clawCaptured: audio.playEffect("claw-capture")
            case .shieldHit: audio.playEffect("shield-hit")
            case .enemyDestroyed: audio.playEffect("explosion")
            case .pickupCollected: audio.playEffect("pickup")
            case .pauseChanged(let paused):
                overlay = paused ? .paused : nil
                if paused { audio.pause() } else { audio.resume() }
            case .checkpoint(let checkpoint):
                saveData.campaigns[selectedDifficulty] = CampaignSlot(checkpoint: checkpoint)
                persistSave()
                overlay = .checkpoint(checkpoint)
            case .playerDestroyed:
                overlay = .gameOver
                audio.playEffect("player-destroyed")
            case .waveCompleted(let wave) where [16, 32, 49, 66, 83].contains(wave):
                if overlay == nil { screen = .briefing(Sector.forWave(wave + 1)) }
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
        do { try store.save(saveData) }
        catch { saveNotice = "Progress could not be saved: \(error.localizedDescription)" }
    }

    private func handleControllerDisconnect() {
        guard screen == .gameplay else { return }
        simulation?.setPaused(true)
        overlay = .controllerDisconnected
        audio.pause()
    }

    private func observeApplicationLifecycle() {
        NotificationCenter.default.addObserver(forName: NSApplication.didResignActiveNotification, object: nil, queue: .main) { [weak self] _ in
            Task { @MainActor in
                guard let self, self.screen == .gameplay else { return }
                self.simulation?.setPaused(true); self.overlay = .paused; self.audio.pause()
            }
        }
    }

    private func musicName(for sector: Sector) -> String {
        switch sector { case .frontierAlarm, .enemyInterior: "combat-one"; case .shatteredRelay, .furnaceReach: "combat-two"; case .umbraGate, .lastVector: "combat-three" }
    }
}
