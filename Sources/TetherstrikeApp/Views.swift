import SwiftUI
import TetherstrikeCore

enum InterfaceMotion {
    static func usesReducedPresentation(reducedFlashing: Bool, systemReducedMotion: Bool) -> Bool {
        reducedFlashing || systemReducedMotion
    }

    static func screenTransitionDuration(reducedFlashing: Bool, campaignCompleted: Bool = false) -> Double {
        if campaignCompleted { return reducedFlashing ? 0.14 : 0.42 }
        return reducedFlashing ? 0.12 : 0.28
    }

    static func screenTransitionOpacity(reducedFlashing: Bool, campaignCompleted: Bool = false) -> Double {
        if campaignCompleted { return reducedFlashing ? 0.24 : 0.50 }
        return reducedFlashing ? 0.22 : 0.44
    }

    static func ambientSweepDuration(reducedFlashing: Bool, systemReducedMotion: Bool) -> Double? {
        guard !reducedFlashing, !systemReducedMotion else { return nil }
        return 18
    }
}

struct RootView: View {
    @ObservedObject var model: GameModel
    @Environment(\.accessibilityReduceMotion) private var systemReducedMotion
    private let interfaceMotionEnabled: Bool
    @State private var transitionOpacity = 0.0
    @State private var transitionProgress = 1.2
    @State private var campaignCompletionTransition = false

    init(model: GameModel, interfaceMotionEnabled: Bool = true) {
        self.model = model
        self.interfaceMotionEnabled = interfaceMotionEnabled
    }

    var body: some View {
        ZStack {
            InterfaceBackdrop(
                artwork: backdropArtwork,
                motionEnabled: interfaceMotionEnabled && model.screen != .gameplay,
                reducedFlashing: model.settings.reducedFlashing
            )
            Group {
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
            }
            ScreenTransitionWash(
                opacity: transitionOpacity,
                progress: transitionProgress,
                reducedFlashing: reducedPresentation,
                campaignCompletion: campaignCompletionTransition
            )
            if let error = model.startupError { NoticeOverlay(title: "Content Error", message: error, input: model.input, dismiss: { model.startupError = nil }) }
            else if let notice = model.saveNotice { NoticeOverlay(title: "Save Notice", message: notice, input: model.input, dismiss: { model.saveNotice = nil }) }
        }
        .frame(minWidth: 960, minHeight: 600)
        .foregroundStyle(.white)
        .tint(.cyan)
        .environment(\.colorScheme, .dark)
        .onChange(of: model.screen) { _, newScreen in
            guard interfaceMotionEnabled else {
                transitionOpacity = 0
                transitionProgress = 1.2
                campaignCompletionTransition = false
                return
            }
            if case .ending = newScreen {
                campaignCompletionTransition = true
            } else {
                campaignCompletionTransition = false
            }
            transitionOpacity = InterfaceMotion.screenTransitionOpacity(
                reducedFlashing: reducedPresentation,
                campaignCompleted: campaignCompletionTransition
            )
            transitionProgress = -0.2
            withAnimation(.easeOut(duration: InterfaceMotion.screenTransitionDuration(
                reducedFlashing: reducedPresentation,
                campaignCompleted: campaignCompletionTransition
            ))) {
                transitionOpacity = 0
                transitionProgress = 1.2
            }
        }
    }

    private var reducedPresentation: Bool {
        InterfaceMotion.usesReducedPresentation(
            reducedFlashing: model.settings.reducedFlashing,
            systemReducedMotion: systemReducedMotion
        )
    }

    private var backdropArtwork: String? {
        switch model.screen {
        case .title, .disclaimer, .newCampaign, .scores, .settings, .credits: "opening"
        case .ending: "ending"
        case .briefing, .gameplay: nil
        }
    }
}

struct ScreenTransitionWash: View {
    let opacity: Double
    let progress: Double
    let reducedFlashing: Bool
    let campaignCompletion: Bool

    var body: some View {
        GeometryReader { proxy in
            ZStack {
                Color.black.opacity(opacity)
                if !reducedFlashing {
                    LinearGradient(
                        colors: campaignCompletion
                            ? [.clear, .cyan.opacity(opacity * 0.62), .white.opacity(opacity * 0.68), .orange.opacity(opacity * 0.5), .clear]
                            : [.clear, .cyan.opacity(opacity * 0.55), .orange.opacity(opacity * 0.34), .clear],
                        startPoint: .leading,
                        endPoint: .trailing
                    )
                    .frame(width: campaignCompletion ? 240 : 170)
                    .rotationEffect(.degrees(-8))
                    .offset(x: (proxy.size.width + 340) * progress - proxy.size.width * 0.5)
                    .blendMode(campaignCompletion ? .screen : .normal)
                }
            }
        }
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }
}

enum LaunchSafetyOption: CaseIterable {
    case flashing
    case shake
    case projectiles

    var label: String {
        switch self {
        case .flashing: "FLASH"
        case .shake: "SHAKE"
        case .projectiles: "PROJECTILES"
        }
    }

    var capability: String {
        switch self {
        case .flashing: "REDUCE"
        case .shake: "0–100%"
        case .projectiles: "HIGH CONTRAST"
        }
    }

    var systemImage: String {
        switch self {
        case .flashing: "bolt.slash.fill"
        case .shake: "waveform.path.ecg"
        case .projectiles: "scope"
        }
    }
}

private struct DisclaimerView: View {
    @ObservedObject var model: GameModel
    var body: some View {
        Panel(title: "Before Launch", eyebrow: "FLIGHT SAFETY / FIRST RUN") {
            ViewThatFits(in: .horizontal) {
                HStack(spacing: 24) {
                    launchArtwork.frame(width: 360, height: 270)
                    launchCopy.frame(maxWidth: 400)
                }
                VStack(alignment: .leading, spacing: 20) {
                    launchArtwork.frame(width: 360, height: 270)
                    launchCopy
                }
            }
        }
        .onReceive(model.input.menuCommands) { command in
            guard model.startupError == nil, model.saveNotice == nil else { return }
            if command == .confirm {
                model.input.consumeMenuCommand(command)
                model.confirmMenuAction { model.acceptDisclaimer() }
            }
        }
    }

    private var launchArtwork: some View {
        ProjectArtwork(name: "opening")
            .clipShape(RoundedRectangle(cornerRadius: 18))
            .overlay(alignment: .topLeading) {
                TelemetryChip(label: "VISUAL SYSTEM", value: "NEO-RETRO / 01")
                    .padding(14)
            }
            .overlay(RoundedRectangle(cornerRadius: 18).stroke(.cyan.opacity(0.45), lineWidth: 1))
    }

    private var launchCopy: some View {
        VStack(alignment: .leading, spacing: 12) {
            Label("Motion & flash advisory", systemImage: "waveform.path.ecg")
                .font(.headline)
                .foregroundStyle(.orange)
            Text("Tetherstrike contains rapid motion, flashing effects, and screen shake.")
                .foregroundStyle(.white.opacity(0.88))
            safetyControls
            originalityNotice
            Button("Continue") { model.confirmMenuAction { model.acceptDisclaimer() } }
                .buttonStyle(CommandButtonStyle(prominent: true))
                .keyboardShortcut(.defaultAction)
        }
    }

    private var safetyControls: some View {
        VStack(spacing: 0) {
            HStack {
                Text("SAFETY CONTROLS")
                Spacer()
                Text("TITLE + PAUSE SETTINGS")
                    .foregroundStyle(.cyan.opacity(0.82))
            }
            .font(.system(size: 9, weight: .black, design: .monospaced))
            .tracking(0.8)
            .foregroundStyle(.white.opacity(0.66))
            .padding(.horizontal, 11)
            .padding(.vertical, 8)

            ForEach(LaunchSafetyOption.allCases, id: \.self) { option in
                HStack(spacing: 9) {
                    Image(systemName: option.systemImage)
                        .frame(width: 15)
                        .foregroundStyle(.cyan)
                    Text(option.label)
                        .font(.caption2.monospaced().weight(.bold))
                        .foregroundStyle(.white.opacity(0.72))
                    Spacer()
                    Text(option.capability)
                        .font(.caption.monospaced().weight(.black))
                        .foregroundStyle(.white)
                }
                .padding(.horizontal, 11)
                .frame(height: 28)
                .overlay(alignment: .top) {
                    Rectangle().fill(.cyan.opacity(0.13)).frame(height: 1)
                }
                .accessibilityElement(children: .combine)
            }
        }
        .background(.black.opacity(0.32), in: RoundedRectangle(cornerRadius: 9))
        .overlay(RoundedRectangle(cornerRadius: 9).stroke(.cyan.opacity(0.24), lineWidth: 1))
    }

    private var originalityNotice: some View {
        HStack(alignment: .top, spacing: 10) {
            Image(systemName: "checkmark.shield.fill")
                .foregroundStyle(.cyan)
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 3) {
                Text("ORIGINAL WORK / OFFLINE")
                    .font(.caption.monospaced().weight(.black))
                    .foregroundStyle(.white)
                Text("No network services. Not affiliated with any earlier arcade shooter or its rights holders.")
                    .font(.callout)
                    .foregroundStyle(.white.opacity(0.78))
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        .padding(10)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(.black.opacity(0.28), in: RoundedRectangle(cornerRadius: 9))
        .overlay(RoundedRectangle(cornerRadius: 9).stroke(.cyan.opacity(0.2), lineWidth: 1))
        .accessibilityElement(children: .combine)
    }
}

enum TitleMenuItem: CaseIterable, Hashable {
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

enum TitleMenuSelectionPolicy {
    static func initialItem(canContinue: Bool) -> TitleMenuItem {
        canContinue ? .continueCampaign : .newCampaign
    }
}

private struct TitleView: View {
    @ObservedObject var model: GameModel
    @State private var selectedItem: TitleMenuItem = .newCampaign
    @FocusState private var menuFocused: Bool

    init(model: GameModel) {
        self.model = model
        _selectedItem = State(initialValue: TitleMenuSelectionPolicy.initialItem(canContinue: model.canContinue))
    }

    var body: some View {
        GeometryReader { proxy in
            VStack(spacing: 0) {
                HStack(alignment: .center, spacing: max(36, proxy.size.width * 0.055)) {
                    VStack(alignment: .leading, spacing: 18) {
                        HStack(spacing: 8) {
                            StatusLight(color: .green)
                            Text("FRONTIER RELAY ONLINE")
                            Text("//")
                                .foregroundStyle(.secondary)
                            Text("FLIGHT DECK 07")
                        }
                        .font(.caption.monospaced().weight(.bold))
                        .foregroundStyle(.cyan.opacity(0.9))

                        Text("TETHER\nSTRIKE")
                            .font(.system(size: min(82, proxy.size.width * 0.066), weight: .black, design: .monospaced))
                            .tracking(-3)
                            .foregroundStyle(
                                LinearGradient(colors: [.white, .cyan], startPoint: .top, endPoint: .bottom)
                            )
                            .shadow(color: .cyan.opacity(0.55), radius: 18)
                            .minimumScaleFactor(0.72)
                            .lineSpacing(-12)
                        Rectangle()
                            .fill(LinearGradient(colors: [.orange, .orange.opacity(0)], startPoint: .leading, endPoint: .trailing))
                            .frame(maxWidth: 410, minHeight: 2, maxHeight: 2)
                        Text("RECLAIM THE LAST VECTOR")
                            .font(.headline.monospaced().weight(.heavy))
                            .tracking(4)
                            .foregroundStyle(.orange)
                            .minimumScaleFactor(0.8)
                        Text("Fixed-lane interceptor command")
                            .font(.callout)
                            .foregroundStyle(.white.opacity(0.68))

                        HStack(spacing: 10) {
                            TelemetryChip(label: "CAMPAIGN", value: "99 WAVES")
                            TelemetryChip(label: "STATUS", value: model.canContinue ? "SAVE READY" : "NEW SIGNAL")
                            if let summary = model.continueSummary {
                                TelemetryChip(label: "RESUME", value: summary.titleValue)
                            }
                        }
                    }
                    .frame(maxWidth: 560, alignment: .leading)

                    VStack(spacing: 10) {
                        HStack {
                            Text("COMMAND INDEX")
                            Spacer()
                            Text(String(format: "%02d", availableItems.count))
                        }
                        .font(.caption.monospaced().weight(.bold))
                        .foregroundStyle(.white.opacity(0.6))
                        .padding(.bottom, 6)
                        if model.canContinue { titleButton("Continue Campaign", item: .continueCampaign) }
                        titleButton("New Campaign", item: .newCampaign)
                        titleButton("Score Archive", item: .scores)
                        titleButton("Systems Settings", item: .settings)
                        titleButton("Credits & Legal", item: .credits)
                        titleButton("Quit to Desktop", item: .quit)
                    }
                    .padding(22)
                    .background(ConsoleSurface(accent: .cyan))
                    .frame(width: min(340, proxy.size.width * 0.34))
                }
                .frame(maxWidth: 1_160, maxHeight: .infinity)
                .padding(.horizontal, max(38, proxy.size.width * 0.06))
                .padding(.top, 30)

                ViewThatFits(in: .horizontal) {
                    HStack {
                        Text("↑/↓ OR D-PAD  SELECT")
                        Text("•")
                        Text("RETURN / SPACE OR A  CONFIRM")
                        Spacer()
                        Text("V1.0.0")
                        Text("OFFLINE / SINGLE PILOT")
                    }
                    VStack(alignment: .leading, spacing: 4) {
                        HStack(spacing: 8) {
                            Text("↑/↓ OR D-PAD  SELECT")
                            Text("•")
                            Text("RETURN / SPACE OR A  CONFIRM")
                        }
                        HStack(spacing: 8) {
                            Text("V1.0.0")
                            Text("•")
                            Text("OFFLINE / SINGLE PILOT")
                        }
                    }
                }
                .font(.caption2.monospaced().weight(.bold))
                .foregroundStyle(.white.opacity(0.67))
                .padding(.horizontal, 34)
                .frame(height: 42)
                .background(.black.opacity(0.55))
                .overlay(alignment: .top) { Rectangle().fill(.cyan.opacity(0.28)).frame(height: 1) }
            }
        }
        .focusable()
        .focused($menuFocused)
        .onAppear {
            selectedItem = TitleMenuSelectionPolicy.initialItem(canContinue: model.canContinue)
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
        Panel(title: "Select Difficulty", eyebrow: "CAMPAIGN CONFIGURATION / THREAT MODEL") {
            Text("All three threat models contain the complete 99-wave campaign. Only projectile velocity, incoming damage, and score yield change.")
                .font(.callout)
                .foregroundStyle(.white.opacity(0.72))
                .multilineTextAlignment(.center)
                .frame(maxWidth: 760)
            ViewThatFits(in: .horizontal) {
                HStack(spacing: 22) {
                    DifficultyCard(name: "Rookie", code: "THREAT 01", detail: "85% shot speed\n75% damage\n0.75× score", level: 1, color: .green, isSelected: selection == .rookie, onSelect: { select(.rookie) }) { start(.rookie) }
                    DifficultyCard(name: "Pilot", code: "THREAT 02", detail: "100% shot speed\n100% damage\n1.00× score", level: 2, color: .cyan, isSelected: selection == .pilot, onSelect: { select(.pilot) }) { start(.pilot) }
                    DifficultyCard(name: "Ace", code: "THREAT 03", detail: "120% shot speed\n125% damage\n1.50× score", level: 3, color: .orange, isSelected: selection == .ace, onSelect: { select(.ace) }) { start(.ace) }
                }
                VStack(spacing: 14) {
                    DifficultyCard(name: "Rookie", code: "THREAT 01", detail: "85% shot speed\n75% damage\n0.75× score", level: 1, color: .green, isSelected: selection == .rookie, onSelect: { select(.rookie) }) { start(.rookie) }
                    DifficultyCard(name: "Pilot", code: "THREAT 02", detail: "100% shot speed\n100% damage\n1.00× score", level: 2, color: .cyan, isSelected: selection == .pilot, onSelect: { select(.pilot) }) { start(.pilot) }
                    DifficultyCard(name: "Ace", code: "THREAT 03", detail: "120% shot speed\n125% damage\n1.50× score", level: 3, color: .orange, isSelected: selection == .ace, onSelect: { select(.ace) }) { start(.ace) }
                }
            }
            HStack(spacing: 14) {
                Button("Back") { model.confirmMenuAction { model.screen = .title } }
                    .buttonStyle(CommandButtonStyle())
                Text("←/→ OR D-PAD SELECT  •  RETURN / A CONFIRM  •  B BACK")
                    .font(.caption2.monospaced().weight(.semibold))
                    .foregroundStyle(.secondary)
            }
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
                model.confirmMenuAction { model.screen = .title }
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

struct BriefingResponsiveLayout: Equatable {
    let artworkWidth: CGFloat
    let artworkHeight: CGFloat
    let consoleWidth: CGFloat
    let consoleMinimumHeight: CGFloat
    let gap: CGFloat
    let horizontalPadding: CGFloat
    let verticalPadding: CGFloat
    let consolePadding: CGFloat
    let contentSpacing: CGFloat
    let titleSize: CGFloat
    let cornerRadius: CGFloat

    static func metrics(for size: CGSize) -> BriefingResponsiveLayout {
        guard size.width.isFinite, size.height.isFinite else { return minimum }
        let widthProgress = (size.width - 960) / 480
        let heightProgress = (size.height - 600) / 300
        let progress = min(max(min(widthProgress, heightProgress), 0), 1)
        return .init(
            artworkWidth: 412.8 + 187.2 * progress,
            artworkHeight: 520 + 160 * progress,
            consoleWidth: 428.8 + 131.2 * progress,
            consoleMinimumHeight: 460 + 100 * progress,
            gap: 38.4 + 17.6 * progress,
            horizontalPadding: 40 + 16 * progress,
            verticalPadding: 32 + 16 * progress,
            consolePadding: 28 + 8 * progress,
            contentSpacing: 18 + 4 * progress,
            titleSize: 43.2 + 12.8 * progress,
            cornerRadius: 24 + 4 * progress
        )
    }

    static let minimum = BriefingResponsiveLayout(
        artworkWidth: 412.8,
        artworkHeight: 520,
        consoleWidth: 428.8,
        consoleMinimumHeight: 460,
        gap: 38.4,
        horizontalPadding: 40,
        verticalPadding: 32,
        consolePadding: 28,
        contentSpacing: 18,
        titleSize: 43.2,
        cornerRadius: 24
    )
}

private struct BriefingView: View {
    @ObservedObject var model: GameModel
    let sector: Sector
    var body: some View {
        GeometryReader { proxy in
            let layout = BriefingResponsiveLayout.metrics(for: proxy.size)
            ViewThatFits(in: .horizontal) {
                HStack(spacing: layout.gap) {
                    GeometryReader { artworkProxy in
                        ZStack(alignment: .bottomLeading) {
                            ProjectArtwork(name: briefingArtwork)
                                .frame(width: artworkProxy.size.width, height: artworkProxy.size.height)
                                .clipped()
                            BriefingScanOverlay(scanIndex: scanIndex, designation: scanDesignation)
                            LinearGradient(colors: [.clear, .black.opacity(0.8)], startPoint: .center, endPoint: .bottom)
                            VStack(alignment: .leading, spacing: 5) {
                                Text("LONG-RANGE SENSOR PLATE")
                                Text(sectorCode)
                                    .foregroundStyle(.white)
                            }
                            .font(.caption2.monospaced().weight(.bold))
                            .foregroundStyle(.cyan)
                            .padding(18)
                        }
                        .frame(width: artworkProxy.size.width, height: artworkProxy.size.height)
                    }
                    .frame(width: layout.artworkWidth, height: layout.artworkHeight)
                    .clipShape(RoundedRectangle(cornerRadius: layout.cornerRadius))
                    .overlay(RoundedRectangle(cornerRadius: layout.cornerRadius).stroke(.cyan.opacity(0.5), lineWidth: 1.5))
                    .shadow(color: .cyan.opacity(0.12), radius: 24)

                    VStack(alignment: .leading, spacing: layout.contentSpacing) {
                        HStack(spacing: 9) {
                            StatusLight(color: .orange)
                            Text("SECTOR BRIEFING")
                            Text("// \(waveRange)")
                                .foregroundStyle(.white.opacity(0.46))
                        }
                        .font(.caption.monospaced().weight(.bold))
                        .tracking(3)
                        .foregroundStyle(.cyan)
                        Text(sector.title)
                            .font(.system(size: layout.titleSize, weight: .heavy, design: .rounded))
                            .minimumScaleFactor(0.8)
                        GlowDivider(color: .orange)
                        Text(briefingText)
                            .font(.title3)
                            .foregroundStyle(.white.opacity(0.82))
                            .fixedSize(horizontal: false, vertical: true)

                        ConsoleSection(title: "TACTICAL DIRECTIVE", icon: "scope", accent: .orange) {
                            Text("The tether retrieves rising salvage. Commit only when the lane is clear.")
                                .font(.headline)
                                .foregroundStyle(.orange)
                            Text(tacticalNote)
                                .font(.callout)
                                .foregroundStyle(.secondary)
                        }

                        HStack(spacing: 12) {
                            Button("Begin") { model.confirmMenuAction { model.beginBriefedWave() } }
                                .buttonStyle(CommandButtonStyle(prominent: true))
                                .keyboardShortcut(.defaultAction)
                            Button("Return to Title") { model.confirmMenuAction { model.quitToTitle() } }
                                .buttonStyle(CommandButtonStyle())
                        }
                    }
                    .padding(layout.consolePadding)
                    .frame(width: layout.consoleWidth, alignment: .leading)
                    .frame(minHeight: layout.consoleMinimumHeight, alignment: .leading)
                    .background(ConsoleSurface(accent: .cyan))
                }
                VStack(alignment: .leading, spacing: layout.gap) {
                    GeometryReader { artworkProxy in
                        ZStack(alignment: .bottomLeading) {
                            ProjectArtwork(name: briefingArtwork)
                                .frame(width: artworkProxy.size.width, height: artworkProxy.size.height)
                                .clipped()
                            BriefingScanOverlay(scanIndex: scanIndex, designation: scanDesignation)
                            LinearGradient(colors: [.clear, .black.opacity(0.8)], startPoint: .center, endPoint: .bottom)
                            VStack(alignment: .leading, spacing: 5) {
                                Text("LONG-RANGE SENSOR PLATE")
                                Text(sectorCode)
                                    .foregroundStyle(.white)
                            }
                            .font(.caption2.monospaced().weight(.bold))
                            .foregroundStyle(.cyan)
                            .padding(18)
                        }
                        .frame(width: artworkProxy.size.width, height: artworkProxy.size.height)
                    }
                    .frame(width: layout.artworkWidth, height: layout.artworkHeight)
                    .clipShape(RoundedRectangle(cornerRadius: layout.cornerRadius))
                    .overlay(RoundedRectangle(cornerRadius: layout.cornerRadius).stroke(.cyan.opacity(0.5), lineWidth: 1.5))
                    .shadow(color: .cyan.opacity(0.12), radius: 24)
                    VStack(alignment: .leading, spacing: layout.contentSpacing) {
                        HStack(spacing: 9) {
                            StatusLight(color: .orange)
                            Text("SECTOR BRIEFING")
                            Text("// \(waveRange)")
                                .foregroundStyle(.white.opacity(0.46))
                        }
                        .font(.caption.monospaced().weight(.bold))
                        .tracking(3)
                        .foregroundStyle(.cyan)
                        Text(sector.title)
                            .font(.system(size: layout.titleSize, weight: .heavy, design: .rounded))
                            .minimumScaleFactor(0.8)
                        GlowDivider(color: .orange)
                        Text(briefingText)
                            .font(.title3)
                            .foregroundStyle(.white.opacity(0.82))
                            .fixedSize(horizontal: false, vertical: true)

                        ConsoleSection(title: "TACTICAL DIRECTIVE", icon: "scope", accent: .orange) {
                            Text("The tether retrieves rising salvage. Commit only when the lane is clear.")
                                .font(.headline)
                                .foregroundStyle(.orange)
                            Text(tacticalNote)
                                .font(.callout)
                                .foregroundStyle(.secondary)
                        }

                        HStack(spacing: 12) {
                            Button("Begin") { model.confirmMenuAction { model.beginBriefedWave() } }
                                .buttonStyle(CommandButtonStyle(prominent: true))
                                .keyboardShortcut(.defaultAction)
                            Button("Return to Title") { model.confirmMenuAction { model.quitToTitle() } }
                                .buttonStyle(CommandButtonStyle())
                        }
                    }
                    .padding(layout.consolePadding)
                    .frame(width: layout.consoleWidth, alignment: .leading)
                    .frame(minHeight: layout.consoleMinimumHeight, alignment: .leading)
                    .background(ConsoleSurface(accent: .cyan))
                }
            }
            .frame(maxHeight: .infinity)
            .padding(.horizontal, layout.horizontalPadding)
            .padding(.vertical, layout.verticalPadding)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
        .onReceive(model.input.menuCommands) { command in
            guard model.startupError == nil, model.saveNotice == nil else { return }
            if command == .confirm {
                model.input.consumeMenuCommand(command)
                model.confirmMenuAction { model.beginBriefedWave() }
            } else if command == .cancel {
                model.input.consumeMenuCommand(command)
                model.confirmMenuAction { model.quitToTitle() }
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
    private var scanIndex: Int {
        switch sector {
        case .frontierAlarm: 1
        case .shatteredRelay: 2
        case .umbraGate: 3
        case .enemyInterior: 4
        case .furnaceReach: 5
        case .lastVector: 6
        }
    }
    private var scanDesignation: String {
        switch sector {
        case .frontierAlarm: "F-01"
        case .shatteredRelay: "S-17"
        case .umbraGate: "U-33"
        case .enemyInterior: "I-50"
        case .furnaceReach: "F-67"
        case .lastVector: "V-84"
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
    private var waveRange: String {
        switch sector {
        case .frontierAlarm: "WAVES 01–16"
        case .shatteredRelay: "WAVES 17–32"
        case .umbraGate: "WAVES 33–49"
        case .enemyInterior: "WAVES 50–66"
        case .furnaceReach: "WAVES 67–83"
        case .lastVector: "WAVES 84–99"
        }
    }
    private var sectorCode: String {
        switch sector {
        case .frontierAlarm: "RELAY F-01 / FRONTIER PERIMETER"
        case .shatteredRelay: "RELAY S-17 / DEBRIS CORRIDOR"
        case .umbraGate: "UMBRA APERTURE / REGENT SIGNATURE"
        case .enemyInterior: "INNER CONDUIT / SIGNAL DEPTH"
        case .furnaceReach: "THERMAL CORE / ESCORT SCREEN"
        case .lastVector: "FINAL VECTOR / HEART LOCK"
        }
    }
    private var tacticalNote: String {
        switch sector {
        case .frontierAlarm: "Calibrate movement, primary fire, and retrieval timing before the formation begins to adapt."
        case .shatteredRelay: "Spread fire closes safe lanes quickly; recover salvage between volleys, not during them."
        case .umbraGate: "Homing pressure punishes a static lane. Preserve ordnance for the Regent encounter."
        case .enemyInterior: "Reinforced hulls demand sustained fire and disciplined weapon-tier protection."
        case .furnaceReach: "Escort formations create crossfire. Bombs can reset a saturated projectile field."
        case .lastVector: "Every system is live. Bank nothing beyond the final checkpoint; finish the firing solution."
        }
    }
}

private struct BriefingScanOverlay: View {
    let scanIndex: Int
    let designation: String

    var body: some View {
        GeometryReader { proxy in
            ZStack {
                scanGrid(size: proxy.size)
                    .stroke(.cyan.opacity(0.09), lineWidth: 0.7)

                ZStack {
                    Circle()
                        .stroke(.cyan.opacity(0.38), lineWidth: 1)
                        .frame(width: 132, height: 132)
                    Circle()
                        .stroke(.cyan.opacity(0.22), lineWidth: 1)
                        .frame(width: 72, height: 72)
                    Rectangle()
                        .fill(.cyan.opacity(0.28))
                        .frame(width: 164, height: 1)
                    Rectangle()
                        .fill(.cyan.opacity(0.28))
                        .frame(width: 1, height: 164)
                    Circle()
                        .fill(.orange)
                        .frame(width: 7, height: 7)
                        .overlay(Circle().stroke(.orange.opacity(0.3), lineWidth: 5))
                    VStack(spacing: 3) {
                        Text("NODE \(designation)")
                        Text("ACQUIRED")
                            .foregroundStyle(.orange)
                    }
                    .font(.system(size: 8, weight: .black, design: .monospaced))
                    .tracking(1)
                    .foregroundStyle(.white.opacity(0.82))
                    .offset(y: 48)
                }
                .position(x: proxy.size.width * 0.5, y: proxy.size.height * 0.45)

                VStack {
                    HStack(spacing: 7) {
                        Image(systemName: "waveform.path.ecg")
                            .foregroundStyle(.orange)
                        Text(String(format: "SCAN %02d / 06", scanIndex))
                        Spacer()
                        Text("PASSIVE ARRAY // VECTOR LOCK")
                            .foregroundStyle(.white.opacity(0.58))
                    }
                    .font(.system(size: 8, weight: .black, design: .monospaced))
                    .tracking(1)
                    .foregroundStyle(.cyan)
                    .padding(.horizontal, 10)
                    .padding(.vertical, 8)
                    .background(.black.opacity(0.62), in: RoundedRectangle(cornerRadius: 6))
                    .padding(14)
                    Spacer()
                }
            }
        }
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }

    private func scanGrid(size: CGSize) -> Path {
        Path { path in
            for index in 1..<6 {
                let x = size.width * CGFloat(index) / 6
                path.move(to: CGPoint(x: x, y: 0))
                path.addLine(to: CGPoint(x: x, y: size.height))
            }
            for index in 1..<8 {
                let y = size.height * CGFloat(index) / 8
                path.move(to: CGPoint(x: 0, y: y))
                path.addLine(to: CGPoint(x: size.width, y: y))
            }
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

enum GameOverlayResponsiveLayout {
    static let minimumCanvas = CGSize(width: 960, height: 600)
    static let maximumContentScale: CGFloat = 1.25

    static func contentScale(for size: CGSize) -> CGFloat {
        guard size.width.isFinite, size.height.isFinite, size.width > 0, size.height > 0 else { return 1 }
        let availableScale = min(size.width / minimumCanvas.width, size.height / minimumCanvas.height)
        let proportionalScale = 1 + (max(1, availableScale) - 1) * 0.5
        return min(maximumContentScale, proportionalScale)
    }
}

private struct GameOverlayView: View {
    @ObservedObject var model: GameModel
    let overlay: GameOverlay
    @State private var selectedAction = 0
    var body: some View {
        GeometryReader { proxy in
            let contentScale = GameOverlayResponsiveLayout.contentScale(for: proxy.size)
            ZStack {
                if !isTutorial {
                    Color.black.opacity(0.54).ignoresSafeArea()
                        .transition(.opacity)
                }
                VStack {
                    if isTutorial { Spacer() }
                    VStack(spacing: 17) {
                    HStack(spacing: 8) {
                        StatusLight(color: overlayAccent)
                        Text(overlayEyebrow)
                    }
                    .font(.caption2.monospaced().weight(.bold))
                    .tracking(2)
                    .foregroundStyle(.white.opacity(0.62))
                    switch overlay {
                    case .tutorial(let step):
                        let prompt = TutorialInstructionPresentation.prompt(
                            step: step,
                            profile: model.input.activeProfile,
                            bindings: model.settings.bindings
                        )
                        VStack(spacing: 14) {
                            HStack(alignment: .center, spacing: 18) {
                                Text(String(format: "%02d", step + 1))
                                    .font(.system(size: 40, weight: .black, design: .monospaced))
                                    .foregroundStyle(.orange)
                                VStack(alignment: .leading, spacing: 6) {
                                    ViewThatFits(in: .horizontal) {
                                        HStack(spacing: 9) {
                                            Text(["MOVE", "FIRE", "DEPLOY TETHER"][step])
                                                .font(.system(size: 26, weight: .black, design: .monospaced))
                                                .foregroundStyle(.cyan)
                                            Spacer(minLength: 4)
                                            TutorialInputRouteBadge(prompt: prompt)
                                        }
                                        VStack(alignment: .leading, spacing: 6) {
                                            Text(["MOVE", "FIRE", "DEPLOY TETHER"][step])
                                                .font(.system(size: 26, weight: .black, design: .monospaced))
                                                .foregroundStyle(.cyan)
                                            TutorialInputRouteBadge(prompt: prompt)
                                        }
                                    }
                                    Text(prompt.command)
                                        .font(.callout.monospaced().weight(.black))
                                        .foregroundStyle(.white)
                                        .lineLimit(1)
                                        .minimumScaleFactor(0.68)
                                        .accessibilityIdentifier("tutorial-command")
                                    Text(prompt.detail)
                                        .font(.caption.weight(.medium))
                                        .foregroundStyle(.white.opacity(0.76))
                                    Text("Combat begins after the systems check.")
                                        .font(.caption)
                                        .foregroundStyle(.secondary)
                                }
                            }
                            TutorialProgressStrip(currentStep: step)
                        }
                    case .paused:
                        overlayTitle("PAUSED", subtitle: "Simulation held • weapons safe")
                        if let hud = model.currentSnapshot?.hud {
                            VStack(spacing: 8) {
                                ViewThatFits(in: .horizontal) {
                                    HStack(spacing: 8) {
                                        OverlayMetric(label: "WAVE", value: String(format: "%02d / 99", hud.wave), role: .navigation)
                                        OverlayMetric(label: "SHIELD", value: "\(Int(hud.shield.rounded()))%", role: .vessel)
                                        OverlayMetric(label: "PRIMARY", value: "T\(hud.weaponTier.rawValue)", role: .loadout)
                                        OverlayMetric(label: "ORDNANCE", value: "\(hud.missiles)M / \(hud.bombs)B", role: .ordnance)
                                    }
                                    VStack(spacing: 8) {
                                        HStack(spacing: 8) {
                                            OverlayMetric(label: "WAVE", value: String(format: "%02d / 99", hud.wave), role: .navigation)
                                            OverlayMetric(label: "SHIELD", value: "\(Int(hud.shield.rounded()))%", role: .vessel)
                                        }
                                        HStack(spacing: 8) {
                                            OverlayMetric(label: "PRIMARY", value: "T\(hud.weaponTier.rawValue)", role: .loadout)
                                            OverlayMetric(label: "ORDNANCE", value: "\(hud.missiles)M / \(hud.bombs)B", role: .ordnance)
                                        }
                                    }
                                }
                                ViewThatFits(in: .horizontal) {
                                    HStack(spacing: 8) {
                                        OverlayMetric(label: "BANKED", value: formatted(hud.bankedScore), role: .protected)
                                        OverlayMetric(label: "AT RISK", value: formatted(max(0, hud.score - hud.bankedScore)), role: .exposed)
                                        OverlayMetric(
                                            label: "RELAY",
                                            value: PauseRelayPresentation.status(
                                                wave: hud.wave,
                                                score: hud.score,
                                                bankedScore: hud.bankedScore
                                            ),
                                            role: .route
                                        )
                                    }
                                    VStack(spacing: 8) {
                                        HStack(spacing: 8) {
                                            OverlayMetric(label: "BANKED", value: formatted(hud.bankedScore), role: .protected)
                                            OverlayMetric(label: "AT RISK", value: formatted(max(0, hud.score - hud.bankedScore)), role: .exposed)
                                        }
                                        OverlayMetric(
                                            label: "RELAY",
                                            value: PauseRelayPresentation.status(
                                                wave: hud.wave,
                                                score: hud.score,
                                                bankedScore: hud.bankedScore
                                            ),
                                            role: .route
                                        )
                                    }
                                }
                            }
                            .accessibilityElement(children: .combine)
                        }
                        overlayButton("Resume", index: 0) { model.resumeAfterPause() }
                        overlayButton("Settings", index: 1) { model.screen = .settings }
                        overlayButton("Return to Title", index: 2) { model.quitToTitle() }
                    case .controllerDisconnected:
                        overlayTitle("CONTROLLER DISCONNECTED", subtitle: "Input link interrupted")
                        HStack(spacing: 8) {
                            OverlayMetric(label: "CONTROLLER", value: "LOST", role: .unavailable)
                            OverlayMetric(label: "KEYBOARD", value: "READY", role: .ready)
                            OverlayMetric(label: "POINTER", value: "READY", role: .ready)
                        }
                        .accessibilityElement(children: .combine)
                        Text("Reconnect an Extended-profile controller or continue with keyboard and mouse.")
                            .foregroundStyle(.white.opacity(0.74))
                        overlayButton("Continue with Active Input", index: 0) { model.resumeAfterPause() }
                    case .checkpoint(let checkpoint):
                        overlayTitle("CHECKPOINT BANKED", subtitle: "Relay checksum verified")
                        OverlayOutcomeTraceView(
                            steps: OverlayOutcomeTrace.checkpoint(nextWave: checkpoint.nextWave),
                            accent: overlayAccent,
                            accessibilityIdentifier: "checkpoint-outcome-trace"
                        )
                        ViewThatFits(in: .horizontal) {
                            HStack(spacing: 10) {
                                OverlayMetric(label: "NEXT WAVE", value: "\(checkpoint.nextWave)", role: .route)
                                OverlayMetric(label: "BANKED", value: formatted(checkpoint.bankedScore), role: .protected)
                                OverlayMetric(label: "PRIMARY", value: "T\(checkpoint.weaponTier.rawValue)", role: .loadout)
                                OverlayMetric(label: "ORDNANCE", value: "\(checkpoint.inventory.missiles)M / \(checkpoint.inventory.bombs)B", role: .ordnance)
                            }
                            VStack(spacing: 8) {
                                HStack(spacing: 10) {
                                    OverlayMetric(label: "NEXT WAVE", value: "\(checkpoint.nextWave)", role: .route)
                                    OverlayMetric(label: "BANKED", value: formatted(checkpoint.bankedScore), role: .protected)
                                }
                                HStack(spacing: 10) {
                                    OverlayMetric(label: "PRIMARY", value: "T\(checkpoint.weaponTier.rawValue)", role: .loadout)
                                    OverlayMetric(label: "ORDNANCE", value: "\(checkpoint.inventory.missiles)M / \(checkpoint.inventory.bombs)B", role: .ordnance)
                                }
                            }
                        }
                        overlayButton("Continue Sortie", index: 0) { model.dismissCheckpoint() }
                        overlayButton("Return to Title", index: 1) { model.quitToTitle() }
                    case .gameOver:
                        overlayTitle("SIGNAL LOST", subtitle: "Interceptor telemetry ended")
                        OverlayOutcomeTraceView(
                            steps: OverlayOutcomeTrace.gameOver,
                            accent: overlayAccent,
                            accessibilityIdentifier: "game-over-outcome-trace"
                        )
                        ViewThatFits(in: .horizontal) {
                            HStack(spacing: 10) {
                                OverlayMetric(label: "WAVE", value: String(format: "%02d / 99", model.currentSnapshot?.hud.wave ?? 1), role: .navigation)
                                OverlayMetric(label: "BANKED", value: formatted(model.currentSnapshot?.hud.bankedScore ?? 0), role: .protected)
                                OverlayMetric(
                                    label: "DISCARDED",
                                    value: formatted(GameOverTelemetry.discardedScore(
                                        score: model.currentSnapshot?.hud.score ?? 0,
                                        bankedScore: model.currentSnapshot?.hud.bankedScore ?? 0
                                    )),
                                    role: .unavailable
                                )
                            }
                            VStack(spacing: 8) {
                                HStack(spacing: 10) {
                                    OverlayMetric(label: "WAVE", value: String(format: "%02d / 99", model.currentSnapshot?.hud.wave ?? 1), role: .navigation)
                                    OverlayMetric(label: "BANKED", value: formatted(model.currentSnapshot?.hud.bankedScore ?? 0), role: .protected)
                                }
                                OverlayMetric(
                                    label: "DISCARDED",
                                    value: formatted(GameOverTelemetry.discardedScore(
                                        score: model.currentSnapshot?.hud.score ?? 0,
                                        bankedScore: model.currentSnapshot?.hud.bankedScore ?? 0
                                    )),
                                    role: .unavailable
                                )
                            }
                        }
                        Text("Unbanked score has been discarded. Your last relay checkpoint remains intact.")
                            .foregroundStyle(.white.opacity(0.72))
                        overlayButton("Retry Block", index: 0) { model.retryBlock() }
                        overlayButton("Return to Title", index: 1) { model.quitToTitle() }
                    }
                    }
                    .multilineTextAlignment(.center)
                    .padding(.horizontal, 30)
                    .padding(.vertical, isTutorial ? 20 : 28)
                    .frame(maxWidth: isTutorial ? 640 : 620)
                    .background(ConsoleSurface(accent: overlayAccent, opacity: 0.94))
                    .shadow(color: overlayAccent.opacity(0.2), radius: 30)
                    .scaleEffect(contentScale, anchor: isTutorial ? .bottom : .center)
                    .accessibilityIdentifier("game-overlay-card")
                    if isTutorial { Spacer().frame(height: 34) }
                }
                .padding(24)
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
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
    private var isTutorial: Bool { if case .tutorial = overlay { true } else { false } }
    private var overlayAccent: Color {
        switch overlay {
        case .tutorial, .checkpoint: .cyan
        case .paused: .cyan
        case .controllerDisconnected: .orange
        case .gameOver: .pink
        }
    }
    private var overlayEyebrow: String {
        switch overlay {
        case .tutorial: "PILOT ORIENTATION / SYSTEMS CHECK"
        case .paused: "FLIGHT STATE / MANUAL HOLD"
        case .controllerDisconnected: "INPUT BUS / LINK FAILURE"
        case .checkpoint: "RELAY STATE / PERSISTED"
        case .gameOver: "VESSEL STATE / OFFLINE"
        }
    }
    @ViewBuilder private func overlayTitle(_ title: String, subtitle: String) -> some View {
        Text(title)
            .font(.system(size: 34, weight: .black, design: .monospaced))
            .foregroundStyle(overlayAccent)
            .minimumScaleFactor(0.72)
        Text(subtitle.uppercased())
            .font(.caption.monospaced().weight(.bold))
            .tracking(2)
            .foregroundStyle(.white.opacity(0.55))
    }
    private func formatted(_ score: Int) -> String { String(format: "%09lld", Int64(score)) }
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
        Panel(title: "Score Archive", eyebrow: "LOCAL TELEMETRY / OFFLINE RECORDS") {
            Picker("Difficulty", selection: $difficulty) { ForEach(Difficulty.allCases, id: \.self) { Text($0.displayName.uppercased()).tag($0) } }
                .pickerStyle(.segmented)
                .frame(maxWidth: 520)
                .onChange(of: difficulty) { _, _ in model.playMenuMove() }
            Grid(alignment: .leading, horizontalSpacing: 34, verticalSpacing: 0) {
                GridRow { Text("RANK"); Text("SCORE"); Text("WAVE"); Text("RESULT") }
                    .font(.caption2.monospaced().weight(.bold))
                    .foregroundStyle(.cyan)
                    .padding(.vertical, 10)
                ForEach(Array(model.scores(for: difficulty).enumerated()), id: \.element.id) { index, score in
                    GridRow {
                        Text(String(format: "%02d", index + 1)).foregroundStyle(.white.opacity(0.54))
                        Text(String(format: "%09lld", Int64(score.score))).foregroundStyle(.cyan)
                        Text(String(format: "%02d / 99", score.wave))
                        Label(score.completed ? "COMPLETE" : "SIGNAL LOST", systemImage: score.completed ? "checkmark.seal.fill" : "waveform.path.ecg.rectangle")
                            .foregroundStyle(score.completed ? .green : .orange)
                    }
                    .font(.callout.monospaced().weight(.semibold))
                    .padding(.vertical, 9)
                }
                if model.scores(for: difficulty).isEmpty {
                    GridRow {
                        VStack(spacing: 8) {
                            Image(systemName: "waveform.slash").font(.title2).foregroundStyle(.cyan.opacity(0.55))
                            Text("No banked scores yet.").foregroundStyle(.secondary)
                        }
                        .frame(maxWidth: .infinity)
                        .padding(24)
                        .gridCellColumns(4)
                    }
                }
            }
            .padding(.horizontal, 20)
            .background(ConsoleSurface(accent: .cyan, opacity: 0.72))
            if model.saveData.completionFlags.contains(difficulty) {
                ConsoleSection(title: "Ending Card Unlocked", icon: "sparkles", accent: .orange) {
                    ViewThatFits(in: .horizontal) {
                        HStack(spacing: 20) {
                            ProjectArtwork(name: "ending")
                                .frame(width: 220, height: 110)
                                .clipShape(RoundedRectangle(cornerRadius: 12))
                            VStack(alignment: .leading, spacing: 8) {
                                Text("\(difficulty.displayName): The Last Vector")
                                    .font(.headline.monospaced())
                                    .foregroundStyle(.orange)
                                Text(endingCardText)
                                    .font(.callout)
                                    .foregroundStyle(.secondary)
                            }
                        }
                        VStack(alignment: .leading, spacing: 14) {
                            ProjectArtwork(name: "ending")
                                .frame(width: 220, height: 110)
                                .clipShape(RoundedRectangle(cornerRadius: 12))
                            VStack(alignment: .leading, spacing: 8) {
                                Text("\(difficulty.displayName): The Last Vector")
                                    .font(.headline.monospaced())
                                    .foregroundStyle(.orange)
                                Text(endingCardText)
                                    .font(.callout)
                                    .foregroundStyle(.secondary)
                            }
                        }
                    }
                }
                .accessibilityIdentifier("ending-card-\(difficulty.rawValue)")
            }
            Button("Return to Title") { model.confirmMenuAction { model.screen = .title } }
                .buttonStyle(CommandButtonStyle())
        }
        .onReceive(model.input.menuCommands) { command in
            guard model.startupError == nil, model.saveNotice == nil else { return }
            if command == .previous { difficulty = Difficulty.allCases[(Difficulty.allCases.firstIndex(of: difficulty)! + 2) % 3] }
            else if command == .next { difficulty = Difficulty.allCases[(Difficulty.allCases.firstIndex(of: difficulty)! + 1) % 3] }
            else if command == .cancel {
                model.input.consumeMenuCommand(command)
                model.confirmMenuAction { model.screen = .title }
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
            VStack(alignment: .leading, spacing: 20) {
                ZStack(alignment: .trailing) {
                    ScreenHeading(
                        eyebrow: "VESSEL CONFIGURATION / LOCAL PROFILE",
                        title: "Systems Settings",
                        detail: "Changes apply immediately and persist. Scroll for keyboard and gamepad bindings."
                    )
                    SettingsScrollCue()
                }

                LazyVGrid(columns: [GridItem(.adaptive(minimum: 390), spacing: 18, alignment: .top)], alignment: .leading, spacing: 18) {
                    ConsoleSection(title: "ACCESSIBILITY", icon: "eye", accent: .cyan) {
                        Toggle("High-contrast projectiles", isOn: $settings.highContrastProjectiles)
                        Toggle("Reduced flashing", isOn: $settings.reducedFlashing)
                        LabeledContent("Screen shake") {
                            Slider(value: $settings.screenShake, in: 0...1).frame(maxWidth: 220)
                            Text("\(Int(settings.screenShake * 100))%").monospacedDigit().frame(width: 42)
                        }
                    }
                    ConsoleSection(title: "AUDIO MIX", icon: "speaker.wave.2", accent: .orange) {
                        VolumeRow(name: "Master", value: $settings.masterVolume)
                        VolumeRow(name: "Music", value: $settings.musicVolume)
                        VolumeRow(name: "Effects", value: $settings.effectsVolume)
                    }
                    ConsoleSection(title: "DISPLAY", icon: "rectangle.inset.filled", accent: .cyan) {
                        Toggle("Fullscreen", isOn: $settings.fullscreen)
                        Text("Window size and fullscreen choice are remembered between launches.")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                    ConsoleSection(title: "INPUT LINK", icon: "gamecontroller", accent: model.input.controllerConnected ? .green : .orange) {
                        Label(
                            model.input.controllerConnected ? "Extended-profile controller connected" : "No Extended-profile controller connected",
                            systemImage: model.input.controllerConnected ? "checkmark.circle.fill" : "exclamationmark.circle"
                        )
                        .font(.callout.weight(.semibold))
                        .foregroundStyle(model.input.controllerConnected ? .green : .orange.opacity(0.9))
                        Text("Keyboard and mouse remain available at all times.")
                            .font(.caption)
                            .foregroundStyle(.white.opacity(0.68))
                    }
                }

                ConsoleSection(title: "KEYBOARD BINDINGS", icon: "keyboard", accent: .cyan) {
                    ForEach(GameAction.allCases, id: \.self) { action in
                        bindingRow(title: actionLabel(action)) {
                            Picker("Primary", selection: keyboardBinding(action)) { ForEach(KeyboardKey.allCases) { Text($0.displayName).tag($0) } }
                                .frame(width: 140)
                            Picker("Alternate", selection: keyboardAlternateBinding(action)) {
                                Text("None").tag(nil as KeyboardKey?)
                                ForEach(KeyboardKey.allCases) { Text($0.displayName).tag(Optional($0)) }
                            }
                            .frame(width: 140)
                        }
                    }
                    Button("Restore Defaults") { model.confirmMenuAction { settings.resetBindings() } }
                        .buttonStyle(CommandButtonStyle())
                }
                ConsoleSection(title: "GAMEPAD BINDINGS", icon: "gamecontroller.fill", accent: .orange) {
                    ForEach(GameAction.allCases, id: \.self) { action in
                        bindingRow(title: actionLabel(action)) {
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
                HStack {
                    Button(model.currentSnapshot == nil ? "Return to Title" : "Return to Sortie") {
                        model.confirmMenuAction { model.screen = model.currentSnapshot == nil ? .title : .gameplay }
                    }
                        .buttonStyle(CommandButtonStyle(prominent: true))
                    Spacer()
                    Text("SETTINGS STORE / VERIFIED")
                        .font(.caption2.monospaced().weight(.bold))
                        .foregroundStyle(.green.opacity(0.75))
                }
            }
            .frame(maxWidth: 1_020)
            .padding(.horizontal, 38)
            .padding(.vertical, 30)
            .frame(maxWidth: .infinity)
        }
        .scrollIndicators(.visible)
        .onReceive(model.input.menuCommands) { command in
            guard model.startupError == nil, model.saveNotice == nil else { return }
            if command == .cancel {
                model.input.consumeMenuCommand(command)
                model.confirmMenuAction { model.screen = model.currentSnapshot == nil ? .title : .gameplay }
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

    @ViewBuilder
    private func bindingRow<Content: View>(title: String, @ViewBuilder content: () -> Content) -> some View {
        LabeledContent(title) {
            ViewThatFits(in: .horizontal) {
                HStack {
                    content()
                }
                VStack(alignment: .leading, spacing: 8) {
                    content()
                }
            }
        }
    }
}

private struct SettingsScrollCue: View {
    var body: some View {
        HStack(spacing: 9) {
            Image(systemName: "arrow.up.arrow.down")
                .font(.caption.weight(.black))
                .foregroundStyle(.cyan)
            VStack(alignment: .leading, spacing: 2) {
                Text("BINDING DECK")
                    .font(.caption2.monospaced().weight(.black))
                    .tracking(1)
                    .foregroundStyle(.white.opacity(0.86))
                Text("SCROLLABLE  /  02–03")
                    .font(.system(size: 8, weight: .bold, design: .monospaced))
                    .tracking(0.7)
                    .foregroundStyle(.cyan)
            }
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 8)
        .background(.black.opacity(0.82), in: RoundedRectangle(cornerRadius: 8))
        .overlay(RoundedRectangle(cornerRadius: 8).stroke(.cyan.opacity(0.38)))
        .shadow(color: .cyan.opacity(0.12), radius: 12)
        .accessibilityElement(children: .combine)
        .accessibilityLabel("Binding deck, keyboard and gamepad configuration, scrollable")
        .accessibilityIdentifier("settings-scroll-cue")
    }
}

private struct CreditsView: View {
    @ObservedObject var model: GameModel
    var body: some View {
        Panel(title: "Credits & Legal", eyebrow: "PRODUCTION RECORD / ORIGINAL WORK") {
            HStack(alignment: .top, spacing: 26) {
                ProjectArtwork(name: "opening")
                    .frame(width: 310, height: 286)
                    .clipShape(RoundedRectangle(cornerRadius: 20))
                    .overlay(RoundedRectangle(cornerRadius: 20).stroke(.cyan.opacity(0.4)))
                    .overlay(alignment: .topLeading) {
                        TelemetryChip(label: "ARCHIVE PLATE", value: "ORIGINAL / 01")
                            .padding(14)
                    }
                    .overlay(alignment: .bottomLeading) {
                        Text("◉  FRONTIER PRODUCTION RECORD")
                            .font(.caption2.monospaced().weight(.black))
                            .tracking(0.8)
                            .foregroundStyle(.white.opacity(0.86))
                            .padding(.horizontal, 11)
                            .padding(.vertical, 8)
                            .background(.black.opacity(0.76), in: RoundedRectangle(cornerRadius: 7))
                            .padding(14)
                    }
                VStack(alignment: .leading, spacing: 16) {
                    ConsoleSection(title: "CREW MANIFEST", icon: "person.3.fill", accent: .cyan) {
                        HStack(alignment: .top, spacing: 18) {
                            creditRole(label: "FLIGHT SYSTEMS", value: "DESIGN\nENGINEERING")
                            Rectangle()
                                .fill(.cyan.opacity(0.22))
                                .frame(width: 1, height: 42)
                            creditRole(label: "SIGNAL SYSTEMS", value: "ART DIRECTION\nSYNTHESIS · PRODUCTION")
                        }
                        Text("Tetherstrike Team")
                            .font(.title3.weight(.bold))
                            .foregroundStyle(.cyan)
                    }
                    ConsoleSection(title: "PROVENANCE", icon: "checkmark.seal.fill", accent: .green) {
                        VStack(alignment: .leading, spacing: 10) {
                            ViewThatFits(in: .horizontal) {
                                HStack(spacing: 8) {
                                    statusChip(label: "ART", value: "ORIGINAL", accent: .green)
                                    statusChip(label: "AUDIO", value: "SYNTHESIZED", accent: .cyan)
                                    statusChip(label: "CHECK", value: "VERIFIED", accent: .yellow)
                                }
                                VStack(alignment: .leading, spacing: 8) {
                                    HStack(spacing: 8) {
                                        statusChip(label: "ART", value: "ORIGINAL", accent: .green)
                                        statusChip(label: "AUDIO", value: "SYNTHESIZED", accent: .cyan)
                                    }
                                    statusChip(label: "CHECK", value: "VERIFIED", accent: .yellow)
                                }
                            }
                            Text("Original generated artwork was produced specifically for Tetherstrike and reviewed under the project’s originality checklist. Audio is synthesized from project-local source recipes; no samples are used.")
                                .font(.callout)
                                .foregroundStyle(.white.opacity(0.74))
                                .lineSpacing(2)
                        }
                    }
                }
                .frame(maxWidth: 500)
            }
            HStack(alignment: .top, spacing: 12) {
                Image(systemName: "shield.checkered")
                    .font(.title3.weight(.bold))
                    .foregroundStyle(.cyan)
                VStack(alignment: .leading, spacing: 4) {
                    Text("ORIGINALITY NOTICE")
                        .font(.caption2.monospaced().weight(.black))
                        .tracking(1)
                        .foregroundStyle(.cyan)
                    Text("Tetherstrike is an independent original game. Product and company names mentioned in documentation remain the property of their respective owners. No third-party game artwork, code, music, story, names, or interface assets are included.")
                        .font(.caption)
                        .foregroundStyle(.white.opacity(0.72))
                        .lineSpacing(2)
                }
            }
            .padding(.horizontal, 15)
            .padding(.vertical, 12)
            .frame(maxWidth: 790, alignment: .leading)
            .background(ConsoleSurface(accent: .cyan, opacity: 0.54))
            Button("Return to Title") { model.confirmMenuAction { model.screen = .title } }
                .buttonStyle(CommandButtonStyle())
        }
        .onReceive(model.input.menuCommands) { command in
            guard model.startupError == nil, model.saveNotice == nil else { return }
            if command == .confirm || command == .cancel {
                model.input.consumeMenuCommand(command)
                model.confirmMenuAction { model.screen = .title }
            }
        }
    }

    private func creditRole(label: String, value: String) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(label)
                .font(.system(size: 8, weight: .bold, design: .monospaced))
                .tracking(0.8)
                .foregroundStyle(.white.opacity(0.5))
            Text(value)
                .font(.caption.monospaced().weight(.bold))
                .foregroundStyle(.white.opacity(0.86))
                .fixedSize(horizontal: false, vertical: true)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private func statusChip(label: String, value: String, accent: Color) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(label)
                .font(.system(size: 7, weight: .bold, design: .monospaced))
                .tracking(0.9)
                .foregroundStyle(accent.opacity(0.72))
            Text(value)
                .font(.system(size: 9, weight: .bold, design: .monospaced))
                .tracking(0.6)
                .foregroundStyle(.white.opacity(0.86))
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 8)
        .background(.black.opacity(0.5), in: RoundedRectangle(cornerRadius: 8))
        .overlay(RoundedRectangle(cornerRadius: 8).stroke(accent.opacity(0.22)))
    }
}

struct EndingResponsiveLayout: Equatable {
    let panelMaximumWidth: CGFloat
    let heroMaximumWidth: CGFloat
    let heroHeight: CGFloat

    static func metrics(for size: CGSize) -> EndingResponsiveLayout {
        guard size.width.isFinite, size.height.isFinite else { return minimum }
        let widthProgress = (size.width - 960) / 480
        let heightProgress = (size.height - 600) / 300
        let progress = min(max(min(widthProgress, heightProgress), 0), 1)
        return .init(
            panelMaximumWidth: 1_040 + 140 * progress,
            heroMaximumWidth: 760 + 140 * progress,
            heroHeight: 220 + 40 * progress
        )
    }

    static let minimum = EndingResponsiveLayout(
        panelMaximumWidth: 1_040,
        heroMaximumWidth: 760,
        heroHeight: 220
    )
}

private struct EndingView: View {
    @ObservedObject var model: GameModel
    let difficulty: Difficulty
    let score: Int
    var body: some View {
        GeometryReader { screen in
            let layout = EndingResponsiveLayout.metrics(for: screen.size)
            Panel(
                title: "The Last Vector Is Silent",
                eyebrow: "CAMPAIGN COMPLETE / FRONTIER SIGNAL RESTORED",
                maximumWidth: layout.panelMaximumWidth
            ) {
                GeometryReader { proxy in
                    ZStack(alignment: .bottomLeading) {
                        ProjectArtwork(name: "ending")
                            .frame(width: proxy.size.width, height: proxy.size.height)
                            .clipped()
                        LinearGradient(colors: [.clear, .black.opacity(0.9)], startPoint: .center, endPoint: .bottom)
                        HStack(alignment: .bottom) {
                            VStack(alignment: .leading, spacing: 5) {
                                Text("MISSION RESULT")
                                    .font(.caption2.monospaced().weight(.bold))
                                    .foregroundStyle(.cyan)
                                Text("\(difficulty.displayName.uppercased()) COMPLETE")
                                    .font(.title2.monospaced().weight(.black))
                            }
                            Spacer()
                            VStack(alignment: .trailing, spacing: 4) {
                                Text("FINAL SCORE")
                                    .font(.caption2.monospaced().weight(.bold))
                                    .foregroundStyle(.orange)
                                Text(String(format: "%09lld", Int64(score)))
                                    .font(.title.monospacedDigit().weight(.black))
                                    .foregroundStyle(.white)
                            }
                            .accessibilityElement(children: .combine)
                            .accessibilityIdentifier("ending-final-score")
                        }
                        .padding(22)
                        .frame(width: proxy.size.width)
                    }
                }
                .frame(maxWidth: layout.heroMaximumWidth)
                .frame(height: layout.heroHeight)
                .clipShape(RoundedRectangle(cornerRadius: 20))
                .overlay(RoundedRectangle(cornerRadius: 20).stroke(.cyan.opacity(0.5), lineWidth: 1.5))
                Text("The frontier lights return one by one. What began as a warning becomes a map home.")
                    .font(.title3)
                    .multilineTextAlignment(.center)
                    .frame(maxWidth: 620)
                ViewThatFits(in: .horizontal) {
                    HStack(spacing: 12) {
                        TelemetryChip(label: "WAVES CLEARED", value: "99 / 99")
                        TelemetryChip(label: "ENDING CARD", value: "UNLOCKED")
                        TelemetryChip(label: "ARCHIVE", value: "SAVED")
                    }
                    VStack(spacing: 12) {
                        HStack(spacing: 12) {
                            TelemetryChip(label: "WAVES CLEARED", value: "99 / 99")
                            TelemetryChip(label: "ENDING CARD", value: "UNLOCKED")
                        }
                        TelemetryChip(label: "ARCHIVE", value: "SAVED")
                    }
                }
                Button("Return to Title") { model.confirmMenuAction { model.quitToTitle() } }
                    .buttonStyle(CommandButtonStyle(prominent: true))
                    .keyboardShortcut(.defaultAction)
            }
        }
        .onReceive(model.input.menuCommands) { command in
            guard model.startupError == nil, model.saveNotice == nil else { return }
            if command == .confirm || command == .cancel {
                model.input.consumeMenuCommand(command)
                model.confirmMenuAction { model.quitToTitle() }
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
    let eyebrow: String
    let maximumWidth: CGFloat
    @ViewBuilder let content: Content
    init(
        title: String,
        eyebrow: String = "COMMAND INTERFACE",
        maximumWidth: CGFloat = 1_040,
        @ViewBuilder content: () -> Content
    ) {
        self.title = title
        self.eyebrow = eyebrow
        self.maximumWidth = maximumWidth
        self.content = content()
    }
    var body: some View {
        ScrollView {
            VStack(spacing: 18) {
                ScreenHeading(eyebrow: eyebrow, title: title)
                content
            }
            .padding(26)
            .frame(maxWidth: maximumWidth)
            .background(ConsoleSurface(accent: .cyan, opacity: 0.84))
            .padding(.horizontal, 30)
            .padding(.vertical, 18)
            .frame(maxWidth: .infinity)
        }
    }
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
        HStack(spacing: 12) {
            Text(highlighted ? "◆" : "◇")
                .foregroundStyle(highlighted ? .orange : .cyan.opacity(0.46))
            configuration.label
                .font(.callout.monospaced().weight(.bold))
            Spacer()
            if highlighted {
                Text("ENTER")
                    .font(.caption2.monospaced().weight(.black))
                    .foregroundStyle(.cyan)
            }
        }
            .foregroundStyle(highlighted ? .white : .white.opacity(0.72))
            .padding(.horizontal, 16)
            .frame(maxWidth: .infinity)
            .frame(minHeight: 42)
            .background(RoundedRectangle(cornerRadius: 8).fill(highlighted ? .cyan.opacity(0.18) : .white.opacity(configuration.isPressed ? 0.1 : 0.035)))
            .overlay(alignment: .leading) { Rectangle().fill(highlighted ? .orange : .clear).frame(width: 3).padding(.vertical, 6) }
            .overlay(RoundedRectangle(cornerRadius: 8).stroke(highlighted ? .cyan.opacity(0.78) : .white.opacity(0.1), lineWidth: highlighted ? 1.5 : 1))
            .shadow(color: highlighted ? .cyan.opacity(0.22) : .clear, radius: 10)
            .scaleEffect(configuration.isPressed ? 0.985 : 1)
            .animation(.easeOut(duration: 0.12), value: highlighted)
            .animation(.easeOut(duration: 0.08), value: configuration.isPressed)
    }
}

private struct DifficultyCard: View {
    let name: String; let code: String; let detail: String; let level: Int; let color: Color; let isSelected: Bool; let onSelect: () -> Void; let action: () -> Void
    var body: some View {
        Button(action: action) {
            VStack(alignment: .leading, spacing: 12) {
                HStack {
                    Text(code).font(.caption2.monospaced().weight(.black)).foregroundStyle(color)
                    Spacer()
                    HStack(spacing: 4) {
                        ForEach(1...3, id: \.self) { index in
                            Capsule().fill(index <= level ? color : .white.opacity(0.12)).frame(width: 18, height: 5)
                        }
                    }
                }
                Image(systemName: level == 1 ? "shield" : (level == 2 ? "shield.lefthalf.filled" : "shield.fill"))
                    .font(.system(size: 42, weight: .light)).foregroundStyle(color)
                Text(name.uppercased())
                    .font(.title2.monospaced().weight(.black))
                    .minimumScaleFactor(0.82)
                    .lineLimit(1)
                GlowDivider(color: color)
                Text(detail)
                    .font(.caption.monospaced())
                    .foregroundStyle(.white.opacity(0.72))
                    .lineSpacing(5)
                    .minimumScaleFactor(0.88)
                    .lineLimit(3)
                HStack {
                    Text(isSelected ? "SELECTED" : "STANDBY")
                    Spacer()
                    Image(systemName: isSelected ? "checkmark.circle.fill" : "circle")
                }
                .font(.caption2.monospaced().weight(.bold))
                .foregroundStyle(isSelected ? color : .secondary)
            }
            .padding(18)
            .frame(width: 244, height: 250, alignment: .leading)
            .background(ConsoleSurface(accent: color, opacity: isSelected ? 0.9 : 0.68))
            .overlay(RoundedRectangle(cornerRadius: 14).stroke(isSelected ? color : .clear, lineWidth: 2))
            .scaleEffect(isSelected ? 1.025 : 1)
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
            .font(.callout.monospaced().weight(.bold))
            .foregroundStyle(highlighted ? Color(red: 0.01, green: 0.05, blue: 0.12) : .cyan)
            .frame(maxWidth: 280)
            .frame(minHeight: 38)
            .background(RoundedRectangle(cornerRadius: 8).fill(highlighted ? .white : .cyan.opacity(configuration.isPressed ? 0.22 : 0.07)))
            .overlay(RoundedRectangle(cornerRadius: 8).stroke(.cyan.opacity(highlighted ? 1 : 0.35), lineWidth: highlighted ? 2 : 1))
    }
}

private struct VolumeRow: View {
    let name: String; @Binding var value: Double
    var body: some View { LabeledContent(name) { Slider(value: $value, in: 0...1).frame(maxWidth: 220); Text("\(Int(value * 100))%").monospacedDigit().frame(width: 42) } }
}

private struct InterfaceBackdrop: View {
    let artwork: String?
    let motionEnabled: Bool
    let reducedFlashing: Bool

    var body: some View {
        ZStack {
            LinearGradient(
                colors: [Color(red: 0.008, green: 0.016, blue: 0.052), Color(red: 0.045, green: 0.012, blue: 0.075)],
                startPoint: .topLeading,
                endPoint: .bottomTrailing
            )
            if let artwork {
                ProjectArtwork(name: artwork)
                    .ignoresSafeArea()
                    .opacity(0.42)
                    .overlay(
                        LinearGradient(
                            colors: [.black.opacity(0.18), .black.opacity(0.58), Color(red: 0.015, green: 0.01, blue: 0.05).opacity(0.72)],
                            startPoint: .topTrailing,
                            endPoint: .bottomLeading
                        )
                    )
            }
            Canvas { context, size in
                var grid = Path()
                let spacing: CGFloat = 48
                var x: CGFloat = 0
                while x <= size.width {
                    grid.move(to: .init(x: x, y: 0))
                    grid.addLine(to: .init(x: x, y: size.height))
                    x += spacing
                }
                var y: CGFloat = 0
                while y <= size.height {
                    grid.move(to: .init(x: 0, y: y))
                    grid.addLine(to: .init(x: size.width, y: y))
                    y += spacing
                }
                context.stroke(grid, with: .color(.cyan.opacity(0.035)), lineWidth: 0.5)
                var scanlines = Path()
                y = 2
                while y <= size.height {
                    scanlines.move(to: .init(x: 0, y: y))
                    scanlines.addLine(to: .init(x: size.width, y: y))
                    y += 5
                }
                context.stroke(scanlines, with: .color(.black.opacity(0.07)), lineWidth: 1)
            }
            .allowsHitTesting(false)
            AmbientInterfaceSweep(motionEnabled: motionEnabled, reducedFlashing: reducedFlashing)
            RadialGradient(colors: [.clear, .black.opacity(0.64)], center: .center, startRadius: 180, endRadius: 850)
                .ignoresSafeArea()
                .allowsHitTesting(false)
        }
        .ignoresSafeArea()
    }
}

private struct AmbientInterfaceSweep: View {
    let motionEnabled: Bool
    let reducedFlashing: Bool

    @Environment(\.accessibilityReduceMotion) private var systemReducedMotion
    @State private var progress: CGFloat = 0

    var body: some View {
        GeometryReader { proxy in
            ZStack {
                LinearGradient(
                    colors: [
                        .clear,
                        .cyan.opacity(reducedFlashing ? 0.012 : 0.026),
                        .white.opacity(reducedFlashing ? 0.008 : 0.018),
                        .orange.opacity(reducedFlashing ? 0.008 : 0.016),
                        .clear,
                    ],
                    startPoint: .leading,
                    endPoint: .trailing
                )
                .frame(width: max(120, proxy.size.width * 0.14), height: proxy.size.height * 1.24)
                .rotationEffect(.degrees(-8))
                .offset(x: progress * (proxy.size.width * 0.72 + 120))

                Rectangle()
                    .fill(.cyan.opacity(reducedFlashing ? 0.012 : 0.042))
                    .frame(width: 1, height: proxy.size.height * 1.12)
                    .rotationEffect(.degrees(-8))
                    .offset(x: progress * (proxy.size.width * 0.72 + 120))
            }
        }
        .allowsHitTesting(false)
        .accessibilityHidden(true)
        .onAppear(perform: restartMotion)
        .onChange(of: motionEnabled) { _, _ in restartMotion() }
        .onChange(of: reducedFlashing) { _, _ in restartMotion() }
        .onChange(of: systemReducedMotion) { _, _ in restartMotion() }
    }

    private func restartMotion() {
        var transaction = Transaction()
        transaction.disablesAnimations = true
        withTransaction(transaction) { progress = 0 }

        guard motionEnabled,
              let duration = InterfaceMotion.ambientSweepDuration(
                reducedFlashing: reducedFlashing,
                systemReducedMotion: systemReducedMotion
              ) else { return }

        withTransaction(transaction) { progress = -1 }
        withAnimation(.linear(duration: duration).repeatForever(autoreverses: false)) {
            progress = 1
        }
    }
}

private struct ScreenHeading: View {
    let eyebrow: String
    let title: String
    var detail: String? = nil

    var body: some View {
        VStack(spacing: 8) {
            HStack(spacing: 8) {
                StatusLight(color: .cyan)
                Text(eyebrow)
            }
            .font(.caption2.monospaced().weight(.bold))
            .tracking(2.5)
            .foregroundStyle(.cyan.opacity(0.82))
            Text(title)
                .font(.system(size: 36, weight: .heavy, design: .rounded))
                .multilineTextAlignment(.center)
            if let detail {
                Text(detail)
                    .font(.callout)
                    .foregroundStyle(.secondary)
                    .multilineTextAlignment(.center)
            }
            GlowDivider(color: .cyan).frame(maxWidth: 520)
        }
        .frame(maxWidth: .infinity)
    }
}

private struct ConsoleSurface: View {
    let accent: Color
    var opacity: Double = 0.82

    var body: some View {
        RoundedRectangle(cornerRadius: 14)
            .fill(
                LinearGradient(
                    colors: [Color(red: 0.018, green: 0.035, blue: 0.07).opacity(opacity), .black.opacity(opacity)],
                    startPoint: .topLeading,
                    endPoint: .bottomTrailing
                )
            )
            .overlay(RoundedRectangle(cornerRadius: 14).stroke(accent.opacity(0.34), lineWidth: 1))
            .overlay(alignment: .top) {
                LinearGradient(colors: [.clear, accent.opacity(0.78), .clear], startPoint: .leading, endPoint: .trailing)
                    .frame(height: 1)
                    .padding(.horizontal, 22)
            }
    }
}

private struct ConsoleSection<Content: View>: View {
    let title: String
    let icon: String
    let accent: Color
    @ViewBuilder let content: Content

    init(title: String, icon: String, accent: Color, @ViewBuilder content: () -> Content) {
        self.title = title
        self.icon = icon
        self.accent = accent
        self.content = content()
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(spacing: 9) {
                Image(systemName: icon)
                    .foregroundStyle(accent)
                Text(title)
                    .font(.caption.monospaced().weight(.black))
                    .tracking(1.2)
                Spacer()
                HStack(spacing: 3) {
                    ForEach(0..<3, id: \.self) { _ in Circle().fill(accent.opacity(0.62)).frame(width: 3, height: 3) }
                }
            }
            .foregroundStyle(.white.opacity(0.82))
            GlowDivider(color: accent)
            content
        }
        .padding(17)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(ConsoleSurface(accent: accent, opacity: 0.68))
    }
}

private struct TelemetryChip: View {
    let label: String
    let value: String

    var body: some View {
        VStack(alignment: .leading, spacing: 3) {
            Text(label)
                .font(.system(size: 8, weight: .bold, design: .monospaced))
                .tracking(1)
                .foregroundStyle(.white.opacity(0.5))
            Text(value)
                .font(.caption2.monospaced().weight(.black))
                .foregroundStyle(.cyan)
        }
        .padding(.horizontal, 11)
        .padding(.vertical, 8)
        .background(.black.opacity(0.72), in: RoundedRectangle(cornerRadius: 7))
        .overlay(RoundedRectangle(cornerRadius: 7).stroke(.cyan.opacity(0.28)))
    }
}

enum OverlayMetricRole: CaseIterable {
    case navigation
    case vessel
    case loadout
    case ordnance
    case protected
    case exposed
    case route
    case unavailable
    case ready

    var systemImage: String {
        switch self {
        case .navigation: "location.north.fill"
        case .vessel: "shield.fill"
        case .loadout: "scope"
        case .ordnance: "shippingbox.fill"
        case .protected: "lock.shield.fill"
        case .exposed: "exclamationmark.triangle.fill"
        case .route: "arrow.right.circle.fill"
        case .unavailable: "xmark.octagon.fill"
        case .ready: "checkmark.circle.fill"
        }
    }

    var isDecisionCritical: Bool {
        switch self {
        case .protected, .exposed, .route, .unavailable: true
        case .navigation, .vessel, .loadout, .ordnance, .ready: false
        }
    }

    var accent: Color {
        switch self {
        case .navigation, .vessel, .loadout, .route: .cyan
        case .ordnance, .exposed: .orange
        case .protected, .ready: .green
        case .unavailable: .pink
        }
    }
}

private struct OverlayMetric: View {
    let label: String
    let value: String
    let role: OverlayMetricRole

    var body: some View {
        ViewThatFits(in: .horizontal) {
            metricCard(
                labelFontSize: 8,
                valueFontSize: role.isDecisionCritical ? 13 : 12,
                spacing: 6,
                horizontalPadding: 13,
                verticalPadding: 10,
                minHeight: role.isDecisionCritical ? 52 : 49
            )
            metricCard(
                labelFontSize: 7,
                valueFontSize: role.isDecisionCritical ? 12 : 11,
                spacing: 5,
                horizontalPadding: 11,
                verticalPadding: 8,
                minHeight: role.isDecisionCritical ? 48 : 45
            )
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\(label), \(value)")
    }

    @ViewBuilder
    private func metricCard(
        labelFontSize: CGFloat,
        valueFontSize: CGFloat,
        spacing: CGFloat,
        horizontalPadding: CGFloat,
        verticalPadding: CGFloat,
        minHeight: CGFloat
    ) -> some View {
        VStack(alignment: .leading, spacing: spacing) {
            HStack(spacing: 5) {
                Image(systemName: role.systemImage)
                    .font(.system(size: 8, weight: .black))
                    .foregroundStyle(role.accent)
                Text(label)
                    .font(.system(size: labelFontSize, weight: .bold, design: .monospaced))
                    .tracking(0.45)
                    .foregroundStyle(.white.opacity(0.58))
                Spacer(minLength: 0)
            }
            Text(value)
                .font(.system(size: valueFontSize, weight: .black, design: .monospaced))
                .foregroundStyle(.white)
                .lineLimit(1)
                .minimumScaleFactor(0.66)
        }
        .padding(.horizontal, horizontalPadding)
        .padding(.vertical, verticalPadding)
        .frame(maxWidth: .infinity, minHeight: minHeight, alignment: .leading)
        .background(
            LinearGradient(
                colors: [role.accent.opacity(0.09), .white.opacity(0.035)],
                startPoint: .leading,
                endPoint: .trailing
            ),
            in: RoundedRectangle(cornerRadius: 7)
        )
        .overlay(alignment: .leading) {
            Capsule()
                .fill(role.accent.opacity(role.isDecisionCritical ? 0.9 : 0.58))
                .frame(width: 2.5)
                .padding(.vertical, 8)
        }
        .overlay(RoundedRectangle(cornerRadius: 7).stroke(role.accent.opacity(role.isDecisionCritical ? 0.3 : 0.16)))
    }
}

struct TutorialInstructionPrompt: Equatable {
    let route: String
    let systemImage: String
    let command: String
    let detail: String
}

enum TutorialInstructionPresentation {
    static func prompt(step: Int, profile: ActiveInputProfile, bindings: InputBindings) -> TutorialInstructionPrompt {
        let step = min(max(step, 0), 2)
        let detail = [
            "Move the interceptor across the flight lane.",
            "Fire the primary array.",
            "Deploy beneath rising salvage.",
        ][step]

        switch profile {
        case .keyboard:
            return TutorialInstructionPrompt(
                route: "KEYBOARD",
                systemImage: "keyboard",
                command: keyboardCommand(step: step, bindings: bindings),
                detail: detail
            )
        case .mouseKeyboard:
            return TutorialInstructionPrompt(
                route: "POINTER + KEYS",
                systemImage: "cursorarrow.motionlines",
                command: pointerCommand(step: step, bindings: bindings),
                detail: detail
            )
        case .extendedGamepad:
            return TutorialInstructionPrompt(
                route: "GAMEPAD",
                systemImage: "gamecontroller.fill",
                command: gamepadCommand(step: step, bindings: bindings),
                detail: detail
            )
        }
    }

    private static func keyboardCommand(step: Int, bindings: InputBindings) -> String {
        switch step {
        case 0:
            return joinedCommands([
                directionalPair(bindings.keyboard[.moveLeft], bindings.keyboard[.moveRight]),
                directionalPair(bindings.keyboardAlternates[.moveLeft], bindings.keyboardAlternates[.moveRight]),
            ])
        case 1: return actionCommand(.fire, primary: bindings.keyboard, alternate: bindings.keyboardAlternates)
        default: return actionCommand(.claw, primary: bindings.keyboard, alternate: bindings.keyboardAlternates)
        }
    }

    private static func pointerCommand(step: Int, bindings: InputBindings) -> String {
        switch step {
        case 0: return "MOVE POINTER"
        case 1: return joinedCommands(["LEFT CLICK", actionCommand(.fire, primary: bindings.keyboard, alternate: bindings.keyboardAlternates)])
        default: return joinedCommands(["RIGHT CLICK", actionCommand(.claw, primary: bindings.keyboard, alternate: bindings.keyboardAlternates)])
        }
    }

    private static func gamepadCommand(step: Int, bindings: InputBindings) -> String {
        switch step {
        case 0:
            return joinedCommands([
                directionalPair(bindings.gamepad[.moveLeft], bindings.gamepad[.moveRight]),
                directionalPair(bindings.gamepadAlternates[.moveLeft], bindings.gamepadAlternates[.moveRight]),
            ])
        case 1: return actionCommand(.fire, primary: bindings.gamepad, alternate: bindings.gamepadAlternates)
        default: return actionCommand(.claw, primary: bindings.gamepad, alternate: bindings.gamepadAlternates)
        }
    }

    private static func actionCommand<Value: CustomStringConvertible>(
        _ action: GameAction,
        primary: [GameAction: Value],
        alternate: [GameAction: Value]
    ) -> String {
        joinedCommands([primary[action]?.description.uppercased(), alternate[action]?.description.uppercased()])
    }

    private static func directionalPair<Value: CustomStringConvertible>(_ left: Value?, _ right: Value?) -> String? {
        let left = left?.description.uppercased()
        let right = right?.description.uppercased()
        switch (left, right) {
        case ("LEFT STICK ←", "LEFT STICK →"): return "LEFT STICK ← / →"
        case ("D-PAD ←", "D-PAD →"): return "D-PAD ← / →"
        case let (left?, right?): return "\(left) / \(right)"
        case let (left?, nil): return left
        case let (nil, right?): return right
        default: return nil
        }
    }

    private static func joinedCommands(_ commands: [String?]) -> String {
        var seen = Set<String>()
        let unique = commands.compactMap { command -> String? in
            guard let command, !command.isEmpty, seen.insert(command).inserted else { return nil }
            return command
        }
        return unique.isEmpty ? "UNBOUND" : unique.joined(separator: "  •  ")
    }
}

extension KeyboardKey: CustomStringConvertible {
    var description: String { displayName }
}

extension GamepadButton: CustomStringConvertible {
    var description: String { displayName }
}

private struct TutorialInputRouteBadge: View {
    let prompt: TutorialInstructionPrompt

    var body: some View {
        HStack(spacing: 5) {
            Image(systemName: prompt.systemImage)
                .accessibilityHidden(true)
            Text(prompt.route)
                .accessibilityLabel(prompt.route)
                .accessibilityIdentifier("tutorial-input-route")
        }
            .font(.system(size: 8, weight: .black, design: .monospaced))
            .tracking(0.7)
            .foregroundStyle(.orange)
            .lineLimit(1)
            .minimumScaleFactor(0.75)
            .padding(.horizontal, 8)
            .padding(.vertical, 5)
            .background(.orange.opacity(0.08), in: Capsule())
            .overlay(Capsule().stroke(.orange.opacity(0.38)))
    }
}

struct OverlayOutcomeStep: Equatable {
    let label: String
    let systemImage: String
}

enum PauseRelayPresentation {
    static func status(wave: Int, score: Int, bankedScore: Int) -> String {
        guard let nextRelayWave = Checkpoint.nextDesignedStartWave(after: wave) else {
            return score > bankedScore ? "FINAL / SCORE PENDING" : "FINAL / SECURED"
        }
        let nextNode = String(format: "W%02d", nextRelayWave)
        guard score > bankedScore else { return "\(nextNode) / NO EXPOSURE" }
        let wavesRemaining = nextRelayWave - wave
        return wavesRemaining == 1
            ? "\(nextNode) / BANKS ON CLEAR"
            : "\(nextNode) / \(wavesRemaining) WAVES"
    }
}

enum GameOverTelemetry {
    static func discardedScore(score: Int, bankedScore: Int) -> Int {
        max(0, score - bankedScore)
    }
}

enum OverlayOutcomeTrace {
    static func checkpoint(nextWave: Int) -> [OverlayOutcomeStep] {
        [
            .init(label: "BLOCK CLEAR", systemImage: "checkmark.circle.fill"),
            .init(label: "RELAY SEALED", systemImage: "lock.shield.fill"),
            .init(label: String(format: "NODE %02d ARMED", nextWave), systemImage: "arrow.right.circle.fill"),
        ]
    }

    static let gameOver: [OverlayOutcomeStep] = [
        .init(label: "VESSEL OFFLINE", systemImage: "xmark.octagon.fill"),
        .init(label: "BANK PRESERVED", systemImage: "lock.shield.fill"),
        .init(label: "RETRY READY", systemImage: "arrow.clockwise.circle.fill"),
    ]
}

private struct OverlayOutcomeTraceView: View {
    let steps: [OverlayOutcomeStep]
    let accent: Color
    let accessibilityIdentifier: String

    var body: some View {
        ViewThatFits(in: .horizontal) {
            HStack(spacing: 7) {
                ForEach(steps.indices, id: \.self) { index in
                    HStack(spacing: 6) {
                        Image(systemName: steps[index].systemImage)
                            .foregroundStyle(accent)
                        Text(steps[index].label)
                            .foregroundStyle(.white.opacity(0.82))
                            .lineLimit(1)
                            .minimumScaleFactor(0.78)
                    }
                    .font(.system(size: 9, weight: .black, design: .monospaced))
                    .tracking(0.55)
                    .frame(maxWidth: .infinity)

                    if index < steps.count - 1 {
                        Image(systemName: "chevron.right")
                            .font(.system(size: 8, weight: .black))
                            .foregroundStyle(.white.opacity(0.28))
                            .accessibilityHidden(true)
                    }
                }
            }
            VStack(spacing: 7) {
                ForEach(steps.indices, id: \.self) { index in
                    HStack(spacing: 6) {
                        Image(systemName: steps[index].systemImage)
                            .foregroundStyle(accent)
                        Text(steps[index].label)
                            .foregroundStyle(.white.opacity(0.82))
                            .lineLimit(1)
                            .minimumScaleFactor(0.78)
                        Spacer(minLength: 0)
                    }
                    .font(.system(size: 9, weight: .black, design: .monospaced))
                    .tracking(0.55)
                }
            }
        }
        .padding(.horizontal, 11)
        .padding(.vertical, 9)
        .background(.black.opacity(0.46), in: RoundedRectangle(cornerRadius: 7))
        .overlay(RoundedRectangle(cornerRadius: 7).stroke(accent.opacity(0.24)))
        .accessibilityElement(children: .combine)
        .accessibilityIdentifier(accessibilityIdentifier)
    }
}

private struct TutorialProgressStrip: View {
    let currentStep: Int
    private let labels = ["MOVE", "FIRE", "TETHER"]

    var body: some View {
        ViewThatFits(in: .horizontal) {
            HStack(spacing: 7) {
                ForEach(labels.indices, id: \.self) { index in
                    VStack(alignment: .leading, spacing: 3) {
                        HStack {
                            Text(String(format: "%02d", index + 1))
                                .foregroundStyle(stepColor(index))
                            Spacer()
                            Image(systemName: stepIcon(index))
                                .foregroundStyle(stepColor(index))
                        }
                        Text(labels[index])
                            .foregroundStyle(.white)
                        Text(stepState(index))
                            .foregroundStyle(stepColor(index).opacity(index == currentStep ? 1 : 0.72))
                    }
                    .font(.system(size: 9, weight: .black, design: .monospaced))
                    .tracking(0.7)
                    .padding(.horizontal, 10)
                    .padding(.vertical, 7)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .background(.black.opacity(index == currentStep ? 0.78 : 0.52), in: RoundedRectangle(cornerRadius: 7))
                    .overlay(RoundedRectangle(cornerRadius: 7).stroke(stepColor(index).opacity(index == currentStep ? 0.76 : 0.24)))
                    .accessibilityElement(children: .ignore)
                    .accessibilityLabel("\(labels[index]), \(stepState(index).lowercased())")
                }
            }
            VStack(spacing: 7) {
                ForEach(labels.indices, id: \.self) { index in
                    HStack(spacing: 8) {
                        Text(String(format: "%02d", index + 1))
                            .foregroundStyle(stepColor(index))
                        VStack(alignment: .leading, spacing: 2) {
                            Text(labels[index])
                                .foregroundStyle(.white)
                            Text(stepState(index))
                                .foregroundStyle(stepColor(index).opacity(index == currentStep ? 1 : 0.72))
                        }
                        Spacer(minLength: 0)
                        Image(systemName: stepIcon(index))
                            .foregroundStyle(stepColor(index))
                    }
                    .font(.system(size: 9, weight: .black, design: .monospaced))
                    .tracking(0.7)
                    .padding(.horizontal, 10)
                    .padding(.vertical, 7)
                    .background(.black.opacity(index == currentStep ? 0.78 : 0.52), in: RoundedRectangle(cornerRadius: 7))
                    .overlay(RoundedRectangle(cornerRadius: 7).stroke(stepColor(index).opacity(index == currentStep ? 0.76 : 0.24)))
                    .accessibilityElement(children: .ignore)
                    .accessibilityLabel("\(labels[index]), \(stepState(index).lowercased())")
                }
            }
        }
    }

    private func stepState(_ index: Int) -> String {
        if index < currentStep { return "DONE" }
        if index == currentStep { return "ACTIVE" }
        return "QUEUED"
    }

    private func stepIcon(_ index: Int) -> String {
        if index < currentStep { return "checkmark.circle.fill" }
        if index == currentStep { return "record.circle" }
        return "circle"
    }

    private func stepColor(_ index: Int) -> Color {
        if index < currentStep { return .green }
        if index == currentStep { return .orange }
        return .white.opacity(0.46)
    }
}

private struct StatusLight: View {
    let color: Color
    var body: some View {
        Circle()
            .fill(color)
            .frame(width: 7, height: 7)
            .overlay(Circle().stroke(color.opacity(0.32), lineWidth: 4))
            .accessibilityHidden(true)
    }
}

private struct GlowDivider: View {
    let color: Color
    var body: some View {
        Rectangle()
            .fill(LinearGradient(colors: [.clear, color.opacity(0.72), .clear], startPoint: .leading, endPoint: .trailing))
            .frame(height: 1)
    }
}

private struct CommandButtonStyle: ButtonStyle {
    var prominent = false

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.callout.monospaced().weight(.bold))
            .foregroundStyle(prominent ? Color(red: 0.01, green: 0.04, blue: 0.08) : .cyan)
            .padding(.horizontal, 18)
            .frame(minHeight: 38)
            .background(
                RoundedRectangle(cornerRadius: 8)
                    .fill(prominent ? .white.opacity(configuration.isPressed ? 0.76 : 0.96) : .cyan.opacity(configuration.isPressed ? 0.16 : 0.07))
            )
            .overlay(RoundedRectangle(cornerRadius: 8).stroke(.cyan.opacity(prominent ? 0.9 : 0.34), lineWidth: prominent ? 1.5 : 1))
            .shadow(color: prominent ? .cyan.opacity(0.22) : .clear, radius: 10)
            .scaleEffect(configuration.isPressed ? 0.98 : 1)
    }
}

private struct NoticeOverlay: View {
    let title: String; let message: String; let input: InputCoordinator; let dismiss: @MainActor @Sendable () -> Void
    var body: some View { ZStack {
        Color.black.opacity(0.62).ignoresSafeArea()
        VStack(spacing: 16) {
            HStack(spacing: 8) {
                StatusLight(color: .orange)
                Text("SYSTEM MESSAGE / ACKNOWLEDGEMENT REQUIRED")
            }
            .font(.caption2.monospaced().weight(.bold))
            .foregroundStyle(.orange)
            Text(title).font(.title.monospaced().weight(.black))
            GlowDivider(color: .orange)
            Text(message).foregroundStyle(.white.opacity(0.78)).multilineTextAlignment(.center)
            Button("OK", action: dismiss).buttonStyle(CommandButtonStyle(prominent: true)).keyboardShortcut(.defaultAction)
        }
        .padding(30)
        .frame(maxWidth: 540)
        .background(ConsoleSurface(accent: .orange, opacity: 0.96))
        .shadow(color: .orange.opacity(0.18), radius: 30)
        .padding(28)
    }.onReceive(input.menuCommands) { command in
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
