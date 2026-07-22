import SwiftUI
import TetherstrikeCore

struct RootView: View {
    @ObservedObject var model: GameModel

    var body: some View {
        ZStack {
            LinearGradient(colors: [Color(red: 0.015, green: 0.02, blue: 0.08), Color(red: 0.06, green: 0.015, blue: 0.09)], startPoint: .top, endPoint: .bottom)
                .ignoresSafeArea()
            switch model.screen {
            case .disclaimer: DisclaimerView(model: model)
            case .title: TitleView(model: model)
            case .newCampaign: DifficultyView(model: model)
            case .scores: ScoresView(model: model)
            case .settings: SettingsView(model: model)
            case .credits: CreditsView(model: model)
            case .briefing(let sector): BriefingView(model: model, sector: sector)
            case .gameplay: GameplayView(model: model)
            case .ending(let difficulty, let score): EndingView(model: model, difficulty: difficulty, score: score)
            }
            if let error = model.startupError { NoticeOverlay(title: "Content Error", message: error, dismiss: { model.startupError = nil }) }
            else if let notice = model.saveNotice { NoticeOverlay(title: "Save Notice", message: notice, dismiss: { model.saveNotice = nil }) }
        }
        .frame(minWidth: 960, minHeight: 600)
        .foregroundStyle(.white)
        .tint(.cyan)
    }
}

private struct DisclaimerView: View {
    @ObservedObject var model: GameModel
    var body: some View {
        Panel(title: "Before Launch") {
            ProjectArtwork(name: "opening").frame(width: 560, height: 250).clipShape(RoundedRectangle(cornerRadius: 16))
            Text("Tetherstrike contains rapid motion, flashing effects, and screen shake. You can reduce flashing, disable shake, and enable high-contrast projectiles in Settings at any time.")
                .multilineTextAlignment(.center).frame(maxWidth: 580)
            Text("Tetherstrike is an original work and is not affiliated with any earlier arcade shooter or its rights holders.")
                .font(.callout).foregroundStyle(.secondary).multilineTextAlignment(.center).frame(maxWidth: 580)
            Button("Continue") { model.acceptDisclaimer() }.keyboardShortcut(.defaultAction)
        }
    }
}

private struct TitleView: View {
    @ObservedObject var model: GameModel
    var body: some View {
        ZStack {
            ProjectArtwork(name: "opening").ignoresSafeArea().overlay(.black.opacity(0.48))
            VStack(spacing: 22) {
            Spacer()
            Text("TETHERSTRIKE").font(.system(size: 68, weight: .black, design: .monospaced)).foregroundStyle(.cyan).shadow(color: .purple, radius: 18)
            Text("RECLAIM THE LAST VECTOR").font(.headline).tracking(5).foregroundStyle(.orange)
            Spacer().frame(height: 20)
            if model.canContinue { MenuButton("Continue", model: model) { model.continueCampaign() } }
            MenuButton("New Campaign", model: model) { model.screen = .newCampaign }
            MenuButton("Scores", model: model) { model.screen = .scores }
            MenuButton("Settings", model: model) { model.screen = .settings }
            MenuButton("Credits", model: model) { model.screen = .credits }
            MenuButton("Quit", model: model) { NSApplication.shared.terminate(nil) }
            Spacer()
            Text("Version 1.0.0 • Offline single-player").font(.caption).foregroundStyle(.secondary)
            }.padding(32)
        }
    }
}

private struct DifficultyView: View {
    @ObservedObject var model: GameModel
    var body: some View {
        Panel(title: "Select Difficulty") {
            HStack(spacing: 22) {
                DifficultyCard(name: "Rookie", detail: "Slower fire • 75% damage • 0.75× score", color: .green) { model.startNewCampaign(.rookie) }
                DifficultyCard(name: "Pilot", detail: "Standard threat • 1.00× score", color: .cyan) { model.startNewCampaign(.pilot) }
                DifficultyCard(name: "Ace", detail: "Faster fire • 125% damage • 1.50× score", color: .orange) { model.startNewCampaign(.ace) }
            }
            Button("Back") { model.screen = .title }
        }
    }
}

private struct BriefingView: View {
    @ObservedObject var model: GameModel
    let sector: Sector
    var body: some View {
        HStack(spacing: 48) {
            ProjectArtwork(name: briefingArtwork)
                .frame(width: 420, height: 420)
                .clipShape(RoundedRectangle(cornerRadius: 24))
            VStack(alignment: .leading, spacing: 18) {
                Text("SECTOR BRIEFING").font(.caption).tracking(5).foregroundStyle(.cyan)
                Text(sector.title).font(.system(size: 44, weight: .bold, design: .rounded))
                Text(briefingText).font(.title3).foregroundStyle(.secondary).frame(maxWidth: 430, alignment: .leading)
                Text("The tether retrieves rising salvage. Commit only when the lane is clear.").font(.headline).foregroundStyle(.orange)
                HStack { Button("Begin") { model.beginBriefedWave() }.keyboardShortcut(.defaultAction); Button("Return to Title") { model.quitToTitle() } }
            }
        }.padding(50)
    }
    private var briefingArtwork: String {
        switch sector {
        case .frontierAlarm: "sector-frontier-alarm-briefing"
        case .shatteredRelay: "sector-shattered-relay-briefing"
        case .umbraGate: "sector-umbra-gate-briefing"
        case .enemyInterior: "sector-enemy-interior-briefing"
        case .furnaceReach: "sector-furnace-reach-briefing"
        case .lastVector: "sector-last-vector-briefing"
        }
    }
    private var briefingText: String {
        switch sector {
        case .frontierAlarm: "A silent frontier array has begun transmitting impossible coordinates. Intercept the first formation and recover its signal keys."
        case .shatteredRelay: "The relay field is splintering. Spread formations are masking a route toward the source."
        case .umbraGate: "A gravity-dark aperture guards the inner route. The Regent waits beyond its crossfire."
        case .enemyInterior: "The gate collapses behind you. Reinforced bodies converge through the station’s living conduits."
        case .furnaceReach: "Heat blooms across every sensor. Escort wings are feeding a weapon core ahead."
        case .lastVector: "One firing solution remains. Break the final formations and sever the Vector Heart."
        }
    }
}

private struct GameplayView: View {
    @ObservedObject var model: GameModel
    var body: some View {
        ZStack {
            GameCanvas(scene: model.scene, input: model.input).aspectRatio(16 / 10, contentMode: .fit).background(.black)
            if let overlay = model.overlay { GameOverlayView(model: model, overlay: overlay) }
        }.background(.black)
    }
}

private struct GameOverlayView: View {
    @ObservedObject var model: GameModel
    let overlay: GameOverlay
    var body: some View {
        VStack(spacing: 16) {
            switch overlay {
            case .tutorial(let step):
                Text(["MOVE", "FIRE", "DEPLOY TETHER"][step]).font(.system(size: 28, weight: .black, design: .monospaced)).foregroundStyle(.cyan)
                Text(["Use A/D, arrows, pointer, stick, or D-pad.", "Press Space, left-click, or A.", "Press Shift, right-click, or X beneath rising salvage."][step])
            case .paused:
                Text("PAUSED").font(.largeTitle.bold()); Button("Resume") { model.resumeAfterPause() }.keyboardShortcut(.defaultAction); Button("Settings") { model.screen = .settings }; Button("Return to Title") { model.quitToTitle() }
            case .controllerDisconnected:
                Text("CONTROLLER DISCONNECTED").font(.title.bold()).foregroundStyle(.orange); Text("Reconnect an Extended-profile controller or continue with keyboard and mouse."); Button("Continue") { model.resumeAfterPause() }
            case .checkpoint(let checkpoint):
                Text("CHECKPOINT BANKED").font(.largeTitle.bold()).foregroundStyle(.cyan); Text("Wave \(checkpoint.nextWave) • Score \(checkpoint.bankedScore)"); Button("Continue") { model.dismissCheckpoint() }.keyboardShortcut(.defaultAction); Button("Return to Title") { model.quitToTitle() }
            case .gameOver:
                Text("SIGNAL LOST").font(.largeTitle.bold()).foregroundStyle(.pink); Text("Unbanked score has been discarded."); Button("Retry Block") { model.retryBlock() }.keyboardShortcut(.defaultAction); Button("Return to Title") { model.quitToTitle() }
            }
        }.multilineTextAlignment(.center).padding(32).frame(maxWidth: 540).background(.black.opacity(0.88), in: RoundedRectangle(cornerRadius: 20)).overlay(RoundedRectangle(cornerRadius: 20).stroke(.cyan.opacity(0.7), lineWidth: 2))
    }
}

private struct ScoresView: View {
    @ObservedObject var model: GameModel
    @State private var difficulty = Difficulty.pilot
    var body: some View {
        Panel(title: "Local Scores") {
            Picker("Difficulty", selection: $difficulty) { ForEach(Difficulty.allCases, id: \.self) { Text($0.displayName).tag($0) } }.pickerStyle(.segmented).frame(width: 420)
            Grid(alignment: .leading, horizontalSpacing: 28, verticalSpacing: 10) {
                GridRow { Text("#"); Text("SCORE"); Text("WAVE"); Text("RESULT") }.font(.caption).foregroundStyle(.cyan)
                ForEach(Array(model.scores(for: difficulty).enumerated()), id: \.element.id) { index, score in
                    GridRow { Text("\(index + 1)"); Text("\(score.score)").monospacedDigit(); Text("\(score.wave)"); Text(score.completed ? "Complete" : "Lost") }
                }
                if model.scores(for: difficulty).isEmpty { GridRow { Text("No banked scores yet.").foregroundStyle(.secondary).gridCellColumns(4) } }
            }
            if model.saveData.completionFlags.contains(difficulty) {
                GroupBox("Ending Card Unlocked") {
                    HStack(spacing: 20) {
                        ProjectArtwork(name: "ending")
                            .frame(width: 220, height: 110)
                            .clipShape(RoundedRectangle(cornerRadius: 12))
                        VStack(alignment: .leading, spacing: 8) {
                            Text("\(difficulty.displayName): The Last Vector")
                                .font(.headline)
                                .foregroundStyle(.orange)
                            Text(endingCardText)
                                .font(.callout)
                                .foregroundStyle(.secondary)
                        }
                    }
                }
                .accessibilityIdentifier("ending-card-\(difficulty.rawValue)")
            }
            Button("Back") { model.screen = .title }
        }
    }
    private var endingCardText: String {
        switch difficulty {
        case .rookie: "The recovered route becomes a promise: every frontier light can return."
        case .pilot: "The silent vector becomes a map home for the scattered relay crews."
        case .ace: "The final signal records a flawless breach before the frontier answers."
        }
    }
}

private struct SettingsView: View {
    @ObservedObject var model: GameModel
    @ObservedObject private var settings: AppSettings
    init(model: GameModel) { self.model = model; self.settings = model.settings }
    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 18) {
                Text("Settings").font(.largeTitle.bold())
                GroupBox("Accessibility") {
                    Toggle("High-contrast projectiles", isOn: $settings.highContrastProjectiles)
                    Toggle("Reduced flashing", isOn: $settings.reducedFlashing)
                    LabeledContent("Screen shake") { Slider(value: $settings.screenShake, in: 0...1).frame(width: 280); Text("\(Int(settings.screenShake * 100))%") }
                }
                GroupBox("Audio") {
                    VolumeRow(name: "Master", value: $settings.masterVolume)
                    VolumeRow(name: "Music", value: $settings.musicVolume)
                    VolumeRow(name: "Effects", value: $settings.effectsVolume)
                }
                GroupBox("Display") {
                    Toggle("Fullscreen", isOn: $settings.fullscreen)
                    Text("Window size and fullscreen choice are remembered between launches.")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
                GroupBox("Keyboard bindings") {
                    ForEach(GameAction.allCases, id: \.self) { action in
                        LabeledContent(actionLabel(action)) {
                            Picker(actionLabel(action), selection: keyboardBinding(action)) { ForEach(KeyboardKey.allCases) { Text($0.displayName).tag($0) } }.labelsHidden().frame(width: 160)
                        }
                    }
                    Button("Restore Defaults") { settings.resetBindings() }
                }
                GroupBox("Gamepad bindings") {
                    ForEach(GameAction.allCases, id: \.self) { action in
                        LabeledContent(actionLabel(action)) {
                            Picker(actionLabel(action), selection: gamepadBinding(action)) { ForEach(GamepadButton.allCases) { Text($0.displayName).tag($0) } }.labelsHidden().frame(width: 160)
                        }
                    }
                    Text(model.input.controllerConnected ? "Extended-profile controller connected" : "No Extended-profile controller connected").font(.caption).foregroundStyle(model.input.controllerConnected ? .green : .secondary)
                }
                HStack { Button("Back") { model.screen = model.currentSnapshot == nil ? .title : .gameplay }; Spacer() }
            }.frame(maxWidth: 720).padding(40)
        }
    }
    private func keyboardBinding(_ action: GameAction) -> Binding<KeyboardKey> {
        Binding(get: { settings.bindings.keyboard[action] ?? InputBindings.defaults.keyboard[action] ?? .space }, set: { settings.bindings.keyboard[action] = $0 })
    }
    private func gamepadBinding(_ action: GameAction) -> Binding<GamepadButton> {
        Binding(get: { settings.bindings.gamepad[action] ?? InputBindings.defaults.gamepad[action] ?? .a }, set: { settings.bindings.gamepad[action] = $0 })
    }
}

private struct CreditsView: View {
    @ObservedObject var model: GameModel
    var body: some View {
        Panel(title: "Credits & Legal") {
            Text("Design, engineering, art direction, synthesis, and production\nTetherstrike Team").multilineTextAlignment(.center)
            Text("Original generated artwork was produced specifically for Tetherstrike and reviewed under the project’s originality checklist. Original audio is synthesized from project-local source recipes; no samples are used.")
                .font(.callout).foregroundStyle(.secondary).multilineTextAlignment(.center).frame(maxWidth: 600)
            Text("Tetherstrike is an independent original game. Product and company names mentioned in documentation remain the property of their respective owners. No third-party game artwork, code, music, story, names, or interface assets are included.")
                .font(.caption).foregroundStyle(.secondary).multilineTextAlignment(.center).frame(maxWidth: 600)
            Button("Back") { model.screen = .title }
        }
    }
}

private struct EndingView: View {
    @ObservedObject var model: GameModel
    let difficulty: Difficulty
    let score: Int
    var body: some View {
        Panel(title: "The Last Vector Is Silent") {
            ProjectArtwork(name: "ending").frame(width: 520, height: 260).clipShape(RoundedRectangle(cornerRadius: 18))
            Text("The frontier lights return one by one. What began as a warning becomes a map home.").font(.title3).multilineTextAlignment(.center).frame(maxWidth: 560)
            Text("\(difficulty.displayName) complete • Score \(score)").font(.headline).foregroundStyle(.orange)
            Button("Return to Title") { model.quitToTitle() }.keyboardShortcut(.defaultAction)
        }
    }
}

private struct ProjectArtwork: View {
    let name: String
    var body: some View {
        if let image = loadImage() { Image(nsImage: image).resizable().scaledToFill() }
        else { Color.black.overlay(Text("Required artwork unavailable").foregroundStyle(.red)) }
    }
    private func loadImage() -> NSImage? {
        if let url = Bundle.main.url(forResource: name, withExtension: "png", subdirectory: "Art") { return NSImage(contentsOf: url) }
        let url = URL(fileURLWithPath: FileManager.default.currentDirectoryPath).appendingPathComponent("Resources/Art/\(name).png")
        return NSImage(contentsOf: url)
    }
}

private struct Panel<Content: View>: View {
    let title: String
    @ViewBuilder let content: Content
    init(title: String, @ViewBuilder content: () -> Content) { self.title = title; self.content = content() }
    var body: some View { VStack(spacing: 24) { Text(title).font(.largeTitle.bold()); content }.padding(42).background(.black.opacity(0.5), in: RoundedRectangle(cornerRadius: 24)).overlay(RoundedRectangle(cornerRadius: 24).stroke(.cyan.opacity(0.35))).padding() }
}

private struct MenuButton: View {
    let title: String; let model: GameModel; let action: () -> Void
    init(_ title: String, model: GameModel, action: @escaping () -> Void) { self.title = title; self.model = model; self.action = action }
    var body: some View {
        Button(title) { model.playMenuSelect(); action() }
            .buttonStyle(.borderedProminent).controlSize(.large).frame(width: 250)
            .onHover { if $0 { model.playMenuMove() } }
    }
}

private struct DifficultyCard: View {
    let name: String; let detail: String; let color: Color; let action: () -> Void
    var body: some View {
        Button(action: action) {
            VStack(spacing: 14) {
                Image(systemName: "shield.lefthalf.filled").font(.system(size: 52)).foregroundStyle(color)
                Text(name).font(.title.bold())
                Text(detail).font(.caption).multilineTextAlignment(.center).frame(height: 36)
            }
            .padding()
            .frame(width: 220, height: 190)
            .background(.white.opacity(0.06), in: RoundedRectangle(cornerRadius: 18))
        }
        .buttonStyle(.plain)
        .accessibilityIdentifier("difficulty-\(name.lowercased())")
    }
}

private struct VolumeRow: View {
    let name: String; @Binding var value: Double
    var body: some View { LabeledContent(name) { Slider(value: $value, in: 0...1).frame(width: 280); Text("\(Int(value * 100))%").monospacedDigit().frame(width: 42) } }
}

private struct NoticeOverlay: View {
    let title: String; let message: String; let dismiss: () -> Void
    var body: some View { VStack(spacing: 16) { Text(title).font(.title.bold()); Text(message).multilineTextAlignment(.center); Button("OK", action: dismiss).keyboardShortcut(.defaultAction) }.padding(30).frame(maxWidth: 520).background(.black, in: RoundedRectangle(cornerRadius: 20)).overlay(RoundedRectangle(cornerRadius: 20).stroke(.orange, lineWidth: 2)) }
}

private func actionLabel(_ action: GameAction) -> String {
    switch action { case .moveLeft: "Move left"; case .moveRight: "Move right"; case .fire: "Primary fire"; case .claw: "Tether claw"; case .missile: "Missile"; case .bomb: "Bomb"; case .pause: "Pause" }
}
