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
    private let engine = AVAudioEngine()
    private let musicMixer = AVAudioMixerNode()
    private let effectsMixer = AVAudioMixerNode()
    private let musicPlayer = AVAudioPlayerNode()
    private var effectPlayers: [AVAudioPlayerNode] = []
    private var files: [String: AVAudioFile] = [:]
    private var effectBuffers: [String: AVAudioPCMBuffer] = [:]
    private(set) var playbackIntent = AudioPlaybackIntent()
    private(set) var lastEffectName: String?
    private var pendingMusicStart: DispatchWorkItem?
    private let suppressHardwareOutput: Bool

    override init() {
        suppressHardwareOutput = ProcessInfo.processInfo.environment["XCTestConfigurationFilePath"] != nil
            || Bundle.allBundles.contains { $0.bundlePath.hasSuffix(".xctest") }
        super.init()
        engine.attach(musicMixer); engine.attach(effectsMixer); engine.attach(musicPlayer)
        engine.connect(musicPlayer, to: musicMixer, format: nil)
        engine.connect(musicMixer, to: engine.mainMixerNode, format: nil)
        engine.connect(effectsMixer, to: engine.mainMixerNode, format: nil)
        for _ in 0..<16 {
            let player = AVAudioPlayerNode(); engine.attach(player); engine.connect(player, to: effectsMixer, format: nil); effectPlayers.append(player)
        }
        if !suppressHardwareOutput {
            try? engine.start()
            for name in Self.effectNames { _ = effectBuffer(named: name) }
        }
        NotificationCenter.default.addObserver(self, selector: #selector(engineConfigurationChanged(_:)), name: .AVAudioEngineConfigurationChange, object: engine)
    }

    deinit { NotificationCenter.default.removeObserver(self) }

    func apply(settings: AppSettings) {
        engine.mainMixerNode.outputVolume = Float(settings.masterVolume)
        musicMixer.outputVolume = Float(settings.musicVolume)
        effectsMixer.outputVolume = Float(settings.effectsVolume)
    }

    var mixLevels: AudioMixLevels {
        .init(
            master: engine.mainMixerNode.outputVolume,
            music: musicMixer.outputVolume,
            effects: effectsMixer.outputVolume
        )
    }

    func playEffect(_ name: String) {
        lastEffectName = name
        guard !suppressHardwareOutput, outputIsReady, let buffer = effectBuffer(named: name), let player = effectPlayers.first(where: { !$0.isPlaying }) ?? effectPlayers.first else { return }
        player.stop(); player.scheduleBuffer(buffer); player.play()
    }

    func playMusic(_ name: String) {
        if suppressHardwareOutput {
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
        musicPlayer.pause()
    }

    func resume() {
        playbackIntent.resume()
        if let track = playbackIntent.track { startMusicWhenOutputIsReady(track) }
    }

    func stopMusic() {
        pendingMusicStart?.cancel(); pendingMusicStart = nil
        playbackIntent.stop()
        musicPlayer.stop()
    }

    func recoverOutput() {
        guard !suppressHardwareOutput else { return }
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

    private var outputIsReady: Bool { engine.isRunning && engine.outputNode.lastRenderTime != nil }

    private func startMusicWhenOutputIsReady(_ name: String) {
        pendingMusicStart?.cancel()
        guard !suppressHardwareOutput, playbackIntent.track == name, playbackIntent.wantsPlayback else { return }
        if !engine.isRunning { try? engine.start() }
        if outputIsReady {
            pendingMusicStart = nil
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
