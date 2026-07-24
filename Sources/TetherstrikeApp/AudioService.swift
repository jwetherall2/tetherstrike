import AVFoundation

struct AudioPlaybackIntent: Equatable, Sendable {
    private(set) var track: String?
    private(set) var wantsPlayback = false

    mutating func select(_ name: String) -> Bool {
        let changed = track != name
        track = name
        wantsPlayback = true
        return changed
    }

    mutating func pause() { wantsPlayback = false }
    mutating func resume() { if track != nil { wantsPlayback = true } }
    mutating func stop() { track = nil; wantsPlayback = false }
}

struct AudioMixLevels: Equatable, Sendable {
    var master: Float
    var music: Float
    var effects: Float
}

@MainActor
final class AudioService: NSObject {
    private static let effectNames = [
        "primary-1", "primary-2", "primary-3", "primary-4", "missile", "bomb",
        "claw-extend", "claw-capture", "pickup-weapon", "pickup-missile", "pickup-bomb",
        "pickup-shield", "shield-hit", "shield-recharge", "explosion", "player-destroyed",
        "alert", "menu-move", "menu-select",
    ]
    private var engine: AVAudioEngine? = nil
    private var musicMixer: AVAudioMixerNode? = nil
    private var effectsMixer: AVAudioMixerNode? = nil
    private var musicPlayer: AVAudioPlayerNode? = nil
    private var effectPlayers: [AVAudioPlayerNode] = []
    private var files: [String: AVAudioFile] = [:]
    private var effectBuffers: [String: AVAudioPCMBuffer] = [:]
    private(set) var playbackIntent = AudioPlaybackIntent()
    private(set) var lastEffectName: String?
    private var pendingMusicStart: DispatchWorkItem?
    private let suppressHardwareOutput: Bool
    private var configuredMixLevels = AudioMixLevels(master: 1, music: 1, effects: 1)

    override init() {
        suppressHardwareOutput = ProcessInfo.processInfo.environment["XCTestConfigurationFilePath"] != nil
            || Bundle.allBundles.contains { $0.bundlePath.hasSuffix(".xctest") }
            || ProcessInfo.processInfo.environment["TETHERSTRIKE_DISABLE_HARDWARE_AUDIO"] == "1"
        super.init()
        guard !suppressHardwareOutput else {
            engine = nil
            musicMixer = nil
            effectsMixer = nil
            musicPlayer = nil
            NotificationCenter.default.addObserver(self, selector: #selector(engineConfigurationChanged(_:)), name: .AVAudioEngineConfigurationChange, object: nil)
            return
        }

        let liveEngine = AVAudioEngine()
        let liveMusicMixer = AVAudioMixerNode()
        let liveEffectsMixer = AVAudioMixerNode()
        let liveMusicPlayer = AVAudioPlayerNode()
        liveEngine.attach(liveMusicMixer)
        liveEngine.attach(liveEffectsMixer)
        liveEngine.attach(liveMusicPlayer)
        liveEngine.connect(liveMusicPlayer, to: liveMusicMixer, format: nil)
        liveEngine.connect(liveMusicMixer, to: liveEngine.mainMixerNode, format: nil)
        liveEngine.connect(liveEffectsMixer, to: liveEngine.mainMixerNode, format: nil)
        for _ in 0..<16 {
            let player = AVAudioPlayerNode()
            liveEngine.attach(player)
            liveEngine.connect(player, to: liveEffectsMixer, format: nil)
            effectPlayers.append(player)
        }
        engine = liveEngine
        musicMixer = liveMusicMixer
        effectsMixer = liveEffectsMixer
        musicPlayer = liveMusicPlayer
        if !suppressHardwareOutput {
            try? liveEngine.start()
            for name in Self.effectNames { _ = effectBuffer(named: name) }
        }
        NotificationCenter.default.addObserver(self, selector: #selector(engineConfigurationChanged(_:)), name: .AVAudioEngineConfigurationChange, object: liveEngine)
    }

    deinit { NotificationCenter.default.removeObserver(self) }

    func apply(settings: AppSettings) {
        configuredMixLevels = .init(
            master: Float(settings.masterVolume),
            music: Float(settings.musicVolume),
            effects: Float(settings.effectsVolume)
        )
        guard let engine, let musicMixer, let effectsMixer else { return }
        engine.mainMixerNode.outputVolume = Float(settings.masterVolume)
        musicMixer.outputVolume = Float(settings.musicVolume)
        effectsMixer.outputVolume = Float(settings.effectsVolume)
    }

    var mixLevels: AudioMixLevels {
        configuredMixLevels
    }

    func playEffect(_ name: String) {
        lastEffectName = name
        guard !suppressHardwareOutput, outputIsReady, let buffer = effectBuffer(named: name),
              let player = effectPlayers.first(where: { !$0.isPlaying }) ?? effectPlayers.first else { return }
        player.stop(); player.scheduleBuffer(buffer); player.play()
    }

    func playMusic(_ name: String) {
        if suppressHardwareOutput {
            _ = playbackIntent.select(name)
            return
        }
        guard let musicPlayer else {
            _ = playbackIntent.select(name)
            return
        }
        if playbackIntent.track == name {
            _ = playbackIntent.select(name)
            if !musicPlayer.isPlaying { startMusicWhenOutputIsReady(name) }
            return
        }
        guard let file = audioFile(named: name) else { return }
        _ = playbackIntent.select(name)
        scheduleMusicFile(file, named: name)
        startMusicWhenOutputIsReady(name)
    }

    func pause() {
        playbackIntent.pause()
        pendingMusicStart?.cancel(); pendingMusicStart = nil
        guard let musicPlayer else { return }
        musicPlayer.pause()
    }

    func resume() {
        playbackIntent.resume()
        if let track = playbackIntent.track { startMusicWhenOutputIsReady(track) }
    }

    func stopMusic() {
        pendingMusicStart?.cancel(); pendingMusicStart = nil
        playbackIntent.stop()
        guard let musicPlayer else { return }
        musicPlayer.stop()
    }

    func recoverOutput() {
        guard !suppressHardwareOutput else { return }
        guard let engine, let musicPlayer else { return }
        let music = playbackIntent.track
        pendingMusicStart?.cancel(); pendingMusicStart = nil
        musicPlayer.stop(); engine.stop()
        try? engine.start()
        if let music, let file = audioFile(named: music) {
            scheduleMusicFile(file, named: music)
            if playbackIntent.wantsPlayback { startMusicWhenOutputIsReady(music) }
        }
    }

    @objc nonisolated func engineConfigurationChanged(_ notification: Notification) {
        Task { @MainActor [weak self] in
            self?.recoverOutput()
        }
    }

    private var outputIsReady: Bool {
        guard let engine else { return false }
        return engine.isRunning && engine.outputNode.lastRenderTime != nil
    }

    private func startMusicWhenOutputIsReady(_ name: String) {
        pendingMusicStart?.cancel()
        guard !suppressHardwareOutput, playbackIntent.track == name, playbackIntent.wantsPlayback else { return }
        guard let engine else { return }
        if !engine.isRunning { try? engine.start() }
        if outputIsReady {
            pendingMusicStart = nil
            guard let musicPlayer else { return }
            musicPlayer.play()
            return
        }
        let work = DispatchWorkItem { [weak self] in
            Task { @MainActor in self?.startMusicWhenOutputIsReady(name) }
        }
        pendingMusicStart = work
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.25, execute: work)
    }

    private func scheduleMusicFile(_ file: AVAudioFile, named name: String) {
        guard let musicPlayer else { return }
        musicPlayer.stop()
        file.framePosition = 0
        musicPlayer.scheduleFile(file, at: nil, completionCallbackType: .dataPlayedBack) { [weak self] _ in
            Task { @MainActor in
                guard let self, self.playbackIntent.track == name, self.playbackIntent.wantsPlayback,
                      let file = self.audioFile(named: name) else { return }
                self.scheduleMusicFile(file, named: name)
                self.startMusicWhenOutputIsReady(name)
            }
        }
    }

    private func audioFile(named name: String) -> AVAudioFile? {
        if let file = files[name] { return file }
        let development = URL(fileURLWithPath: FileManager.default.currentDirectoryPath).appendingPathComponent("Resources/Audio/\(name).wav")
        let candidates = [Bundle.main.resourceURL?.appendingPathComponent("Audio/\(name).wav"), Bundle.main.url(forResource: name, withExtension: "wav", subdirectory: "Audio"), development]
        guard let url = candidates.compactMap({ $0 }).first(where: { FileManager.default.fileExists(atPath: $0.path) }), let file = try? AVAudioFile(forReading: url) else { return nil }
        files[name] = file; return file
    }

    private func effectBuffer(named name: String) -> AVAudioPCMBuffer? {
        if let buffer = effectBuffers[name] { return buffer }
        guard let file = audioFile(named: name),
              let buffer = AVAudioPCMBuffer(pcmFormat: file.processingFormat, frameCapacity: AVAudioFrameCount(file.length)) else { return nil }
        file.framePosition = 0
        do { try file.read(into: buffer) }
        catch { return nil }
        effectBuffers[name] = buffer
        return buffer
    }
}
