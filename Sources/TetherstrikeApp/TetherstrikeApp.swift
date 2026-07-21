import AppKit
import SwiftUI

@main
struct TetherstrikeApp: App {
    @StateObject private var model = GameModel()

    var body: some Scene {
        WindowGroup("Tetherstrike") {
            RootView(model: model)
                .background(WindowConfigurator(settings: model.settings))
        }
        .defaultSize(width: 1_440, height: 900)
        .windowResizability(.contentMinSize)
        .commands {
            CommandGroup(replacing: .newItem) { }
            CommandMenu("Campaign") {
                Button("Pause / Resume") {
                    if model.overlay == .paused { model.resumeAfterPause() }
                    else { model.input.keyDown(53); DispatchQueue.main.async { model.input.keyUp(53) } }
                }.keyboardShortcut(.escape, modifiers: [])
                Button("Return to Title") { model.quitToTitle() }
            }
        }
    }
}

private struct WindowConfigurator: NSViewRepresentable {
    @ObservedObject var settings: AppSettings
    func makeNSView(context: Context) -> NSView { NSView() }
    func updateNSView(_ view: NSView, context: Context) {
        guard let window = view.window else { return }
        window.minSize = .init(width: 960, height: 600)
        window.title = "Tetherstrike"
        window.collectionBehavior.insert(.fullScreenPrimary)
        let isFullscreen = window.styleMask.contains(.fullScreen)
        if settings.fullscreen != isFullscreen { window.toggleFullScreen(nil) }
    }
}
