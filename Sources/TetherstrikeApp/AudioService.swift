import AVFoundation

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
    private var currentMusic: String?
    private var pendingMusicStart: DispatchWorkItem?

    override init() {
        super.init()
        engine.attach(musicMixer); engine.attach(effectsMixer); engine.attach(musicPlayer)
        engine.connect(musicPlayer, to: musicMixer, format: nil)
        engine.connect(musicMixer, to: engine.mainMixerNode, format: nil)
        engine.connect(effectsMixer, to: engine.mainMixerNode, format: nil)
        for _ in 0..<16 {
            let player = AVAudioPlayerNode(); engine.attach(player); engine.connect(player, to: effectsMixer, format: nil); effectPlayers.append(player)
        }
        try? engine.start()
        for name in Self.effectNames { _ = effectBuffer(named: name) }
        NotificationCenter.default.addObserver(self, selector: #selector(engineConfigurationChanged(_:)), name: .AVAudioEngineConfigurationChange, object: engine)
    }

    deinit { NotificationCenter.default.removeObserver(self) }

    func apply(settings: AppSettings) {
        engine.mainMixerNode.outputVolume = Float(settings.masterVolume)
        musicMixer.outputVolume = Float(settings.musicVolume)
        effectsMixer.outputVolume = Float(settings.effectsVolume)
    }

    func playEffect(_ name: String) {
        guard outputIsReady, let buffer = effectBuffer(named: name), let player = effectPlayers.first(where: { !$0.isPlaying }) ?? effectPlayers.first else { return }
        player.stop(); player.scheduleBuffer(buffer); player.play()
    }

    func playMusic(_ name: String) {
        if currentMusic == name {
            if !musicPlayer.isPlaying { startMusicWhenOutputIsReady(name) }
            return
        }
        guard let file = audioFile(named: name) else { return }
        currentMusic = name; musicPlayer.stop()
        musicPlayer.scheduleFile(file, at: nil, completionCallbackType: .dataPlayedBack) { [weak self] _ in
            Task { @MainActor in
                guard let self, self.currentMusic == name else { return }
                self.currentMusic = nil; self.playMusic(name)
            }
        }
        startMusicWhenOutputIsReady(name)
    }

    func pause() { musicPlayer.pause() }
    func resume() { if let currentMusic { startMusicWhenOutputIsReady(currentMusic) } }
    func stopMusic() { pendingMusicStart?.cancel(); pendingMusicStart = nil; currentMusic = nil; musicPlayer.stop() }

    func recoverOutput() {
        let music = currentMusic
        pendingMusicStart?.cancel(); pendingMusicStart = nil
        musicPlayer.stop(); engine.stop()
        try? engine.start()
        currentMusic = nil
        if let music { playMusic(music) }
    }

    @objc private func engineConfigurationChanged(_ notification: Notification) { recoverOutput() }

    private var outputIsReady: Bool { engine.isRunning && engine.outputNode.lastRenderTime != nil }

    private func startMusicWhenOutputIsReady(_ name: String) {
        pendingMusicStart?.cancel()
        guard currentMusic == name else { return }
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
