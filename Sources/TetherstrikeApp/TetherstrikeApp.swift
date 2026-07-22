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
    func makeCoordinator() -> Coordinator { Coordinator(settings: settings) }
    func makeNSView(context: Context) -> NSView {
        let view = WindowProbeView()
        view.onWindow = { window in context.coordinator.configure(window) }
        return view
    }
    func updateNSView(_ view: NSView, context: Context) {
        guard let window = view.window else { return }
        context.coordinator.configure(window)
        window.minSize = .init(width: 960, height: 600)
        window.title = "Tetherstrike"
        window.collectionBehavior.insert(.fullScreenPrimary)
        let isFullscreen = window.styleMask.contains(.fullScreen)
        if settings.fullscreen != isFullscreen { window.toggleFullScreen(nil) }
    }

    @MainActor final class Coordinator: NSObject {
        private let settings: AppSettings
        private weak var window: NSWindow?
        init(settings: AppSettings) {
            self.settings = settings
            super.init()
        }
        func configure(_ window: NSWindow) {
            guard self.window !== window else { return }
            NotificationCenter.default.removeObserver(self)
            self.window = window
            let defaults = UserDefaults.standard
            let width = defaults.double(forKey: "windowWidth")
            let height = defaults.double(forKey: "windowHeight")
            if width >= 960, height >= 600 {
                let visible = window.screen?.visibleFrame.size ?? NSScreen.main?.visibleFrame.size ?? .init(width: 1_440, height: 900)
                window.setContentSize(.init(width: min(width, visible.width), height: min(height, visible.height)))
            }
            NotificationCenter.default.addObserver(self, selector: #selector(windowDidEndLiveResize(_:)), name: NSWindow.didEndLiveResizeNotification, object: window)
            NotificationCenter.default.addObserver(self, selector: #selector(windowDidEnterFullScreen(_:)), name: NSWindow.didEnterFullScreenNotification, object: window)
            NotificationCenter.default.addObserver(self, selector: #selector(windowDidExitFullScreen(_:)), name: NSWindow.didExitFullScreenNotification, object: window)
        }

        @objc private func windowDidEndLiveResize(_ notification: Notification) {
            guard let resized = notification.object as? NSWindow else { return }
            UserDefaults.standard.set(resized.contentLayoutRect.width, forKey: "windowWidth")
            UserDefaults.standard.set(resized.contentLayoutRect.height, forKey: "windowHeight")
        }

        @objc private func windowDidEnterFullScreen(_ notification: Notification) { settings.fullscreen = true }
        @objc private func windowDidExitFullScreen(_ notification: Notification) { settings.fullscreen = false }
    }
}

@MainActor private final class WindowProbeView: NSView {
    var onWindow: ((NSWindow) -> Void)?
    override func viewDidMoveToWindow() {
        super.viewDidMoveToWindow()
        if let window { onWindow?(window) }
    }
}
