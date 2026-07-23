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
            if let error = model.startupError { NoticeOverlay(title: "Content Error", message: error, input: model.input, dismiss: { model.startupError = nil }) }
            else if let notice = model.saveNotice { NoticeOverlay(title: "Save Notice", message: notice, input: model.input, dismiss: { model.saveNotice = nil }) }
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
        .onReceive(model.input.menuCommands) { command in
            guard model.startupError == nil, model.saveNotice == nil else { return }
            if command == .confirm {
                model.input.consumeMenuCommand(command)
                model.acceptDisclaimer()
            }
        }
    }
}

private enum TitleMenuItem: CaseIterable, Hashable {
    case continueCampaign, newCampaign, scores, settings, credits, quit

    var accessibilityIdentifier: String {
        switch self {
        case .continueCampaign: "title-menu-continue"
        case .newCampaign: "title-menu-new-campaign"
        case .scores: "title-menu-scores"
        case .settings: "title-menu-settings"
        case .credits: "title-menu-credits"
        case .quit: "title-menu-quit"
        }
    }
}

private struct TitleView: View {
    @ObservedObject var model: GameModel
    @State private var selectedItem: TitleMenuItem = .newCampaign
    @FocusState private var menuFocused: Bool

    var body: some View {
        ZStack {
            ProjectArtwork(name: "opening").ignoresSafeArea().overlay(.black.opacity(0.48))
            VStack(spacing: 22) {
                Spacer()
                Text("TETHERSTRIKE").font(.system(size: 68, weight: .black, design: .monospaced)).foregroundStyle(.cyan).shadow(color: .purple, radius: 18)
                Text("RECLAIM THE LAST VECTOR").font(.headline).tracking(5).foregroundStyle(.orange)
                Spacer().frame(height: 20)
                if model.canContinue { titleButton("Continue", item: .continueCampaign) }
                titleButton("New Campaign", item: .newCampaign)
                titleButton("Scores", item: .scores)
                titleButton("Settings", item: .settings)
                titleButton("Credits", item: .credits)
                titleButton("Quit", item: .quit)
                Spacer()
                Text("↑/↓ or D-Pad Select  •  Return/Space or A Confirm").font(.caption.bold()).foregroundStyle(.white.opacity(0.78))
                Text("Version 1.0.0 • Offline single-player").font(.caption).foregroundStyle(.secondary)
            }.padding(32)
        }
        .focusable()
        .focused($menuFocused)
        .onAppear {
            selectedItem = availableItems.first ?? .newCampaign
            DispatchQueue.main.async { menuFocused = true }
        }
        .onChange(of: model.canContinue) { _, _ in
            if !availableItems.contains(selectedItem) { selectedItem = availableItems.first ?? .newCampaign }
        }
        .onMoveCommand { direction in
            switch direction {
            case .up, .left: moveSelection(by: -1)
            case .down, .right: moveSelection(by: 1)
            default: break
            }
        }
        .onKeyPress(.return) {
            activate(selectedItem)
            return .handled
        }
        .onKeyPress(.space) {
            activate(selectedItem)
            return .handled
        }
        .onReceive(model.input.menuCommands) { command in
            guard model.startupError == nil, model.saveNotice == nil else { return }
            switch command {
            case .previous: moveSelection(by: -1)
            case .next: moveSelection(by: 1)
            case .confirm:
                model.input.consumeMenuCommand(command)
                activate(selectedItem)
            case .cancel: break
            }
        }
    }

    private var availableItems: [TitleMenuItem] {
        TitleMenuItem.allCases.filter { $0 != .continueCampaign || model.canContinue }
    }

    private func titleButton(_ title: String, item: TitleMenuItem) -> some View {
        MenuButton(
            title: title,
            accessibilityIdentifier: item.accessibilityIdentifier,
            isSelected: selectedItem == item,
            onSelect: { select(item) },
            action: { activate(item) }
        )
    }

    private func select(_ item: TitleMenuItem) {
        guard selectedItem != item else { return }
        selectedItem = item
        menuFocused = true
        model.playMenuMove()
    }

    private func moveSelection(by offset: Int) {
        let items = availableItems
        guard !items.isEmpty else { return }
        let current = items.firstIndex(of: selectedItem) ?? 0
        select(items[(current + offset + items.count) % items.count])
    }

    private func activate(_ item: TitleMenuItem) {
        guard availableItems.contains(item) else { return }
        model.playMenuSelect()
        switch item {
        case .continueCampaign: model.continueCampaign()
        case .newCampaign: model.screen = .newCampaign
        case .scores: model.screen = .scores
        case .settings: model.screen = .settings
        case .credits: model.screen = .credits
        case .quit: NSApplication.shared.terminate(nil)
        }
    }
}

private struct DifficultyView: View {
    @ObservedObject var model: GameModel
    @State private var selection = Difficulty.pilot
    @FocusState private var menuFocused: Bool
    var body: some View {
        Panel(title: "Select Difficulty") {
            HStack(spacing: 22) {
                DifficultyCard(name: "Rookie", detail: "Slower fire • 75% damage • 0.75× score", color: .green, isSelected: selection == .rookie, onSelect: { select(.rookie) }) { start(.rookie) }
                DifficultyCard(name: "Pilot", detail: "Standard threat • 1.00× score", color: .cyan, isSelected: selection == .pilot, onSelect: { select(.pilot) }) { start(.pilot) }
                DifficultyCard(name: "Ace", detail: "Faster fire • 125% damage • 1.50× score", color: .orange, isSelected: selection == .ace, onSelect: { select(.ace) }) { start(.ace) }
            }
            Button("Back") { model.screen = .title }
            Text("←/→ or D-Pad Select  •  Return/Space or A Confirm  •  B Back").font(.caption).foregroundStyle(.secondary)
        }
        .focusable()
        .focused($menuFocused)
        .onAppear { DispatchQueue.main.async { menuFocused = true } }
        .onMoveCommand { direction in
            switch direction {
            case .up, .left: moveSelection(by: -1)
            case .down, .right: moveSelection(by: 1)
            default: break
            }
        }
        .onKeyPress(.return) { start(selection); return .handled }
        .onKeyPress(.space) { start(selection); return .handled }
        .onReceive(model.input.menuCommands) { command in
            guard model.startupError == nil, model.saveNotice == nil else { return }
            switch command {
            case .previous: moveSelection(by: -1)
            case .next: moveSelection(by: 1)
            case .confirm:
                model.input.consumeMenuCommand(command)
                start(selection)
            case .cancel:
                model.input.consumeMenuCommand(command)
                model.screen = .title
            }
        }
    }
    private func select(_ difficulty: Difficulty) {
        guard difficulty != selection else { return }
        selection = difficulty
        menuFocused = true
        model.playMenuMove()
    }
    private func moveSelection(by offset: Int) {
        let choices = Difficulty.allCases
        let current = choices.firstIndex(of: selection) ?? 1
        select(choices[(current + offset + choices.count) % choices.count])
    }
    private func start(_ difficulty: Difficulty) {
        model.playMenuSelect()
        model.startNewCampaign(difficulty)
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
        .onReceive(model.input.menuCommands) { command in
            guard model.startupError == nil, model.saveNotice == nil else { return }
            if command == .confirm {
                model.input.consumeMenuCommand(command)
                model.beginBriefedWave()
            } else if command == .cancel {
                model.input.consumeMenuCommand(command)
                model.quitToTitle()
            }
        }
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
            GameCanvas(
                scene: model.scene,
                input: model.input,
                inputEnabled: GameplayInputPolicy.allowsInput(while: model.overlay)
            )
                .aspectRatio(16 / 10, contentMode: .fit)
                .background(.black)
            if let overlay = model.overlay { GameOverlayView(model: model, overlay: overlay) }
#if DEBUG
            Text("Simulation tick \(model.currentSnapshot?.tick ?? -1)")
                .font(.system(size: 1))
                .foregroundStyle(.clear)
                .frame(width: 1, height: 1)
                .accessibilityIdentifier("simulation-tick")
#endif
        }.background(.black)
    }

}

private struct GameOverlayView: View {
    @ObservedObject var model: GameModel
    let overlay: GameOverlay
    @State private var selectedAction = 0
    var body: some View {
        VStack(spacing: 16) {
            switch overlay {
            case .tutorial(let step):
                Text(["MOVE", "FIRE", "DEPLOY TETHER"][step]).font(.system(size: 28, weight: .black, design: .monospaced)).foregroundStyle(.cyan)
                Text(["Use A/D, arrows, pointer, stick, or D-pad.", "Press Space, left-click, or A.", "Press Shift, right-click, or X beneath rising salvage."][step])
                Text("Combat begins after the systems check.").font(.caption).foregroundStyle(.secondary)
            case .paused:
                Text("PAUSED").font(.largeTitle.bold()); overlayButton("Resume", index: 0) { model.resumeAfterPause() }; overlayButton("Settings", index: 1) { model.screen = .settings }; overlayButton("Return to Title", index: 2) { model.quitToTitle() }
            case .controllerDisconnected:
                Text("CONTROLLER DISCONNECTED").font(.title.bold()).foregroundStyle(.orange); Text("Reconnect an Extended-profile controller or continue with keyboard and mouse."); overlayButton("Continue", index: 0) { model.resumeAfterPause() }
            case .checkpoint(let checkpoint):
                Text("CHECKPOINT BANKED").font(.largeTitle.bold()).foregroundStyle(.cyan); Text("Wave \(checkpoint.nextWave) • Score \(checkpoint.bankedScore)"); overlayButton("Continue", index: 0) { model.dismissCheckpoint() }; overlayButton("Return to Title", index: 1) { model.quitToTitle() }
            case .gameOver:
                Text("SIGNAL LOST").font(.largeTitle.bold()).foregroundStyle(.pink); Text("Unbanked score has been discarded."); overlayButton("Retry Block", index: 0) { model.retryBlock() }; overlayButton("Return to Title", index: 1) { model.quitToTitle() }
            }
        }.multilineTextAlignment(.center).padding(32).frame(maxWidth: 540).background(.black.opacity(0.88), in: RoundedRectangle(cornerRadius: 20)).overlay(RoundedRectangle(cornerRadius: 20).stroke(.cyan.opacity(0.7), lineWidth: 2))
        .onChange(of: overlay) { _, _ in selectedAction = 0 }
        .onReceive(model.input.menuCommands) { command in
            guard model.startupError == nil, model.saveNotice == nil, actionCount > 0 else { return }
            switch command {
            case .previous: moveSelection(by: -1)
            case .next: moveSelection(by: 1)
            case .confirm:
                model.input.consumeMenuCommand(command)
                activate(selectedAction)
            case .cancel:
                model.input.consumeMenuCommand(command)
                activate(0)
            }
        }
    }
    private var actionCount: Int {
        switch overlay { case .tutorial: 0; case .paused: 3; case .controllerDisconnected: 1; case .checkpoint, .gameOver: 2 }
    }
    private func moveSelection(by offset: Int) {
        guard actionCount > 0 else { return }
        selectedAction = (selectedAction + offset + actionCount) % actionCount
        model.playMenuMove()
    }
    private func activate(_ index: Int) {
        model.playMenuSelect()
        switch overlay {
        case .tutorial: break
        case .paused:
            if index == 0 { model.resumeAfterPause() }
            else if index == 1 { model.screen = .settings }
            else { model.quitToTitle() }
        case .controllerDisconnected: model.resumeAfterPause()
        case .checkpoint: index == 0 ? model.dismissCheckpoint() : model.quitToTitle()
        case .gameOver: index == 0 ? model.retryBlock() : model.quitToTitle()
        }
    }
    private func overlayButton(_ title: String, index: Int, action: @escaping () -> Void) -> some View {
        Button(title) { model.playMenuSelect(); action() }
            .buttonStyle(OverlayMenuButtonStyle(highlighted: selectedAction == index))
            .accessibilityValue(selectedAction == index ? "Selected" : "Not selected")
            .onHover { hovering in
                if hovering, selectedAction != index { selectedAction = index; model.playMenuMove() }
            }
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
        .onReceive(model.input.menuCommands) { command in
            guard model.startupError == nil, model.saveNotice == nil else { return }
            if command == .previous { difficulty = Difficulty.allCases[(Difficulty.allCases.firstIndex(of: difficulty)! + 2) % 3] }
            else if command == .next { difficulty = Difficulty.allCases[(Difficulty.allCases.firstIndex(of: difficulty)! + 1) % 3] }
            else if command == .cancel {
                model.input.consumeMenuCommand(command)
                model.screen = .title
            }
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
                            HStack {
                                Picker("Primary", selection: keyboardBinding(action)) { ForEach(KeyboardKey.allCases) { Text($0.displayName).tag($0) } }
                                    .frame(width: 140)
                                Picker("Alternate", selection: keyboardAlternateBinding(action)) {
                                    Text("None").tag(nil as KeyboardKey?)
                                    ForEach(KeyboardKey.allCases) { Text($0.displayName).tag(Optional($0)) }
                                }
                                .frame(width: 140)
                            }
                        }
                    }
                    Button("Restore Defaults") { settings.resetBindings() }
                }
                GroupBox("Gamepad bindings") {
                    ForEach(GameAction.allCases, id: \.self) { action in
                        LabeledContent(actionLabel(action)) {
                            HStack {
                                Picker("Primary", selection: gamepadBinding(action)) {
                                    ForEach(GamepadButton.allCases) { Text($0.displayName).tag($0) }
                                }
                                .accessibilityIdentifier("gamepad-primary-\(action.rawValue)")
                                .frame(width: 170)
                                Picker("Alternate", selection: gamepadAlternateBinding(action)) {
                                    Text("None").tag(nil as GamepadButton?)
                                    ForEach(GamepadButton.allCases) { Text($0.displayName).tag(Optional($0)) }
                                }
                                .accessibilityIdentifier("gamepad-alternate-\(action.rawValue)")
                                .frame(width: 170)
                            }
                        }
                    }
                    Text(model.input.controllerConnected ? "Extended-profile controller connected" : "No Extended-profile controller connected").font(.caption).foregroundStyle(model.input.controllerConnected ? .green : .secondary)
                }
                HStack { Button("Back") { model.screen = model.currentSnapshot == nil ? .title : .gameplay }; Spacer() }
            }.frame(maxWidth: 720).padding(40)
        }
        .onReceive(model.input.menuCommands) { command in
            guard model.startupError == nil, model.saveNotice == nil else { return }
            if command == .cancel {
                model.input.consumeMenuCommand(command)
                model.screen = model.currentSnapshot == nil ? .title : .gameplay
            }
        }
    }
    private func keyboardBinding(_ action: GameAction) -> Binding<KeyboardKey> {
        Binding(get: { settings.bindings.keyboard[action] ?? InputBindings.defaults.keyboard[action] ?? .space }, set: { settings.bindings.keyboard[action] = $0 })
    }
    private func keyboardAlternateBinding(_ action: GameAction) -> Binding<KeyboardKey?> {
        Binding(get: { settings.bindings.keyboardAlternates[action] }, set: { settings.bindings.keyboardAlternates[action] = $0 })
    }
    private func gamepadBinding(_ action: GameAction) -> Binding<GamepadButton> {
        Binding(get: { settings.bindings.gamepad[action] ?? InputBindings.defaults.gamepad[action] ?? .a }, set: { settings.bindings.gamepad[action] = $0 })
    }
    private func gamepadAlternateBinding(_ action: GameAction) -> Binding<GamepadButton?> {
        Binding(get: { settings.bindings.gamepadAlternates[action] }, set: { settings.bindings.gamepadAlternates[action] = $0 })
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
        .onReceive(model.input.menuCommands) { command in
            guard model.startupError == nil, model.saveNotice == nil else { return }
            if command == .confirm || command == .cancel {
                model.input.consumeMenuCommand(command)
                model.screen = .title
            }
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
        .onReceive(model.input.menuCommands) { command in
            guard model.startupError == nil, model.saveNotice == nil else { return }
            if command == .confirm || command == .cancel {
                model.input.consumeMenuCommand(command)
                model.quitToTitle()
            }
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
    let title: String
    let accessibilityIdentifier: String
    let isSelected: Bool
    let onSelect: () -> Void
    let action: () -> Void

    var body: some View {
        Button(title, action: action)
            .buttonStyle(TitleMenuButtonStyle(highlighted: isSelected))
            .accessibilityIdentifier(accessibilityIdentifier)
            .accessibilityValue(isSelected ? "Selected" : "Not selected")
            .onHover { hovering in
                if hovering { onSelect() }
            }
    }
}

private struct TitleMenuButtonStyle: ButtonStyle {
    let highlighted: Bool

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.headline.weight(.semibold))
            .foregroundStyle(highlighted ? Color(red: 0.01, green: 0.05, blue: 0.12) : .white)
            .padding(.horizontal, 24)
            .frame(width: 250)
            .frame(minHeight: 44)
            .background(
                Capsule().fill(highlighted ? .white : .cyan.opacity(configuration.isPressed ? 0.62 : 0.86))
            )
            .overlay(
                Capsule().stroke(highlighted ? .cyan : .white.opacity(0.18), lineWidth: highlighted ? 3 : 1)
            )
            .shadow(color: highlighted ? .cyan.opacity(0.75) : .clear, radius: 12)
            .scaleEffect(configuration.isPressed ? 0.98 : (highlighted ? 1.04 : 1))
            .animation(.easeOut(duration: 0.12), value: highlighted)
            .animation(.easeOut(duration: 0.08), value: configuration.isPressed)
    }
}

private struct DifficultyCard: View {
    let name: String; let detail: String; let color: Color; let isSelected: Bool; let onSelect: () -> Void; let action: () -> Void
    var body: some View {
        Button(action: action) {
            VStack(spacing: 14) {
                Image(systemName: "shield.lefthalf.filled").font(.system(size: 52)).foregroundStyle(color)
                Text(name).font(.title.bold())
                Text(detail).font(.caption).multilineTextAlignment(.center).frame(height: 36)
            }
            .padding()
            .frame(width: 220, height: 190)
            .background(isSelected ? color.opacity(0.24) : .white.opacity(0.06), in: RoundedRectangle(cornerRadius: 18))
            .overlay(RoundedRectangle(cornerRadius: 18).stroke(isSelected ? color : .clear, lineWidth: 3))
            .scaleEffect(isSelected ? 1.04 : 1)
        }
        .buttonStyle(.plain)
        .accessibilityIdentifier("difficulty-\(name.lowercased())")
        .accessibilityValue(isSelected ? "Selected" : "Not selected")
        .onHover { hovering in if hovering { onSelect() } }
    }
}

private struct OverlayMenuButtonStyle: ButtonStyle {
    let highlighted: Bool
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.headline)
            .foregroundStyle(highlighted ? Color(red: 0.01, green: 0.05, blue: 0.12) : .cyan)
            .frame(width: 220)
            .frame(minHeight: 36)
            .background(Capsule().fill(highlighted ? .white : .cyan.opacity(configuration.isPressed ? 0.22 : 0.08)))
            .overlay(Capsule().stroke(.cyan.opacity(highlighted ? 1 : 0.35), lineWidth: highlighted ? 2 : 1))
    }
}

private struct VolumeRow: View {
    let name: String; @Binding var value: Double
    var body: some View { LabeledContent(name) { Slider(value: $value, in: 0...1).frame(width: 280); Text("\(Int(value * 100))%").monospacedDigit().frame(width: 42) } }
}

private struct NoticeOverlay: View {
    let title: String; let message: String; let input: InputCoordinator; let dismiss: @MainActor @Sendable () -> Void
    var body: some View { VStack(spacing: 16) { Text(title).font(.title.bold()); Text(message).multilineTextAlignment(.center); Button("OK", action: dismiss).keyboardShortcut(.defaultAction) }.padding(30).frame(maxWidth: 520).background(.black, in: RoundedRectangle(cornerRadius: 20)).overlay(RoundedRectangle(cornerRadius: 20).stroke(.orange, lineWidth: 2)).onReceive(input.menuCommands) { command in
        guard command == .confirm || command == .cancel else { return }
        input.consumeMenuCommand(command)
        // Keep the modal state set until every subscriber has observed this command.
        // Otherwise SwiftUI may dismiss first and let the underlying screen consume
        // the same A/B edge, depending on subscription delivery order.
        DispatchQueue.main.async(execute: dismiss)
    } }
}

private func actionLabel(_ action: GameAction) -> String {
    switch action { case .moveLeft: "Move left"; case .moveRight: "Move right"; case .fire: "Primary fire"; case .claw: "Tether claw"; case .missile: "Missile"; case .bomb: "Bomb"; case .pause: "Pause" }
}
