import AppKit
import Combine
import TetherstrikeCore
import TetherstrikePresentation

enum KeyboardKey: String, Codable, CaseIterable, Identifiable, Sendable {
    case a, d, leftArrow, rightArrow, space, leftShift, x, c, escape, returnKey, z, v
    var id: String { rawValue }
    var displayName: String {
        switch self {
        case .a: "A"; case .d: "D"; case .leftArrow: "←"; case .rightArrow: "→"
        case .space: "Space"; case .leftShift: "Shift"; case .x: "X"; case .c: "C"
        case .escape: "Escape"; case .returnKey: "Return"; case .z: "Z"; case .v: "V"
        }
    }
    var keyCodes: Set<UInt16> {
        switch self {
        case .a: [0]; case .d: [2]; case .leftArrow: [123]; case .rightArrow: [124]
        case .space: [49]; case .leftShift: [56, 60]; case .x: [7]; case .c: [8]
        case .escape: [53]; case .returnKey: [36, 76]; case .z: [6]; case .v: [9]
        }
    }
}

enum GamepadButton: String, Codable, CaseIterable, Identifiable, Sendable {
    case leftStickLeft, leftStickRight, dPadLeft, dPadRight
    case a, b, x, y, leftShoulder, rightShoulder, menu
    var id: String { rawValue }
    var displayName: String {
        switch self {
        case .leftStickLeft: "Left Stick ←"
        case .leftStickRight: "Left Stick →"
        case .dPadLeft: "D-Pad ←"
        case .dPadRight: "D-Pad →"
        case .a: "A"
        case .b: "B"
        case .x: "X"
        case .y: "Y"
        case .leftShoulder: "Left Shoulder"
        case .rightShoulder: "Right Shoulder"
        case .menu: "Menu"
        }
    }
}

struct InputBindings: Codable, Equatable, Sendable {
    var keyboard: [GameAction: KeyboardKey]
    var keyboardAlternates: [GameAction: KeyboardKey]
    var gamepad: [GameAction: GamepadButton]
    var gamepadAlternates: [GameAction: GamepadButton]

    init(
        keyboard: [GameAction: KeyboardKey],
        keyboardAlternates: [GameAction: KeyboardKey] = [:],
        gamepad: [GameAction: GamepadButton],
        gamepadAlternates: [GameAction: GamepadButton] = [:]
    ) {
        self.keyboard = keyboard
        self.keyboardAlternates = keyboardAlternates
        self.gamepad = gamepad
        self.gamepadAlternates = gamepadAlternates
    }

    private enum CodingKeys: String, CodingKey { case keyboard, keyboardAlternates, gamepad, gamepadAlternates }

    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        keyboard = try container.decode([GameAction: KeyboardKey].self, forKey: .keyboard)
        gamepad = try container.decode([GameAction: GamepadButton].self, forKey: .gamepad)
        if let decoded = try container.decodeIfPresent([GameAction: KeyboardKey].self, forKey: .keyboardAlternates) {
            keyboardAlternates = decoded
        } else {
            keyboardAlternates = [:]
            if keyboard[.moveLeft] == .a { keyboardAlternates[.moveLeft] = .leftArrow }
            if keyboard[.moveRight] == .d { keyboardAlternates[.moveRight] = .rightArrow }
        }
        if let decoded = try container.decodeIfPresent([GameAction: GamepadButton].self, forKey: .gamepadAlternates) {
            gamepadAlternates = decoded
        } else if gamepad == Self.legacyDefaultGamepad {
            gamepad = Self.defaultGamepad
            gamepadAlternates = Self.defaultGamepadAlternates
        } else {
            gamepadAlternates = [:]
        }
        for action in GameAction.allCases {
            if keyboard[action] == nil { keyboard[action] = Self.defaultKeyboard[action] }
            if gamepad[action] == nil { gamepad[action] = Self.defaultGamepad[action] }
        }
    }

    private static let legacyDefaultGamepad: [GameAction: GamepadButton] = [
        .moveLeft: .leftShoulder, .moveRight: .rightShoulder,
        .fire: .a, .claw: .x, .missile: .y, .bomb: .b, .pause: .menu,
    ]
    private static let defaultGamepad: [GameAction: GamepadButton] = [
        .moveLeft: .leftStickLeft, .moveRight: .leftStickRight,
        .fire: .a, .claw: .x, .missile: .y, .bomb: .b, .pause: .menu,
    ]
    private static let defaultGamepadAlternates: [GameAction: GamepadButton] = [
        .moveLeft: .dPadLeft, .moveRight: .dPadRight,
    ]
    private static let defaultKeyboard: [GameAction: KeyboardKey] = [
        .moveLeft: .a, .moveRight: .d, .fire: .space, .claw: .leftShift, .missile: .x, .bomb: .c, .pause: .escape,
    ]
    private static let defaultKeyboardAlternates: [GameAction: KeyboardKey] = [
        .moveLeft: .leftArrow, .moveRight: .rightArrow,
    ]

    static let defaults = InputBindings(
        keyboard: defaultKeyboard,
        keyboardAlternates: defaultKeyboardAlternates,
        gamepad: defaultGamepad,
        gamepadAlternates: defaultGamepadAlternates
    )
}

@MainActor
final class AppSettings: ObservableObject {
    var onChange: (() -> Void)?
    @Published var highContrastProjectiles = false { didSet { persist() } }
    @Published var reducedFlashing = false { didSet { persist() } }
    @Published var screenShake = 0.65 { didSet { persist() } }
    @Published var masterVolume = 0.85 { didSet { persist() } }
    @Published var musicVolume = 0.65 { didSet { persist() } }
    @Published var effectsVolume = 0.8 { didSet { persist() } }
    @Published var fullscreen = false { didSet { persist() } }
    @Published var bindings = InputBindings.defaults { didSet { persist() } }

    private let defaults: UserDefaults
    private var loading = true
    private enum Key {
        static let highContrast = "highContrastProjectiles"
        static let reducedFlashing = "reducedFlashing"
        static let screenShake = "screenShake"
        static let master = "masterVolume"
        static let music = "musicVolume"
        static let effects = "effectsVolume"
        static let fullscreen = "fullscreen"
        static let bindings = "inputBindings"
        static let windowWidth = "windowWidth"
        static let windowHeight = "windowHeight"
    }

    init(defaults: UserDefaults? = nil) {
        let store = defaults ?? Self.processDefaults()
        self.defaults = store
        highContrastProjectiles = store.bool(forKey: Key.highContrast)
        reducedFlashing = store.bool(forKey: Key.reducedFlashing)
        screenShake = Self.clamp(store.object(forKey: Key.screenShake) as? Double ?? 0.65, fallback: 0.65)
        masterVolume = Self.clamp(store.object(forKey: Key.master) as? Double ?? 0.85, fallback: 0.85)
        musicVolume = Self.clamp(store.object(forKey: Key.music) as? Double ?? 0.65, fallback: 0.65)
        effectsVolume = Self.clamp(store.object(forKey: Key.effects) as? Double ?? 0.8, fallback: 0.8)
        fullscreen = store.bool(forKey: Key.fullscreen)
        if let data = store.data(forKey: Key.bindings), let decoded = try? JSONDecoder().decode(InputBindings.self, from: data) { bindings = decoded }
        loading = false
    }

    var presentation: PresentationSettings {
        .init(highContrastProjectiles: highContrastProjectiles, reducedFlashing: reducedFlashing, screenShake: screenShake)
    }

    func resetBindings() { bindings = .defaults }

    func rememberWindowSize(_ size: CGSize) {
        guard size.width.isFinite, size.height.isFinite, size.width >= 960, size.height >= 600 else { return }
        defaults.set(size.width, forKey: Key.windowWidth)
        defaults.set(size.height, forKey: Key.windowHeight)
    }

    func rememberedWindowSize(fitting visibleSize: CGSize) -> CGSize? {
        let width = defaults.double(forKey: Key.windowWidth)
        let height = defaults.double(forKey: Key.windowHeight)
        guard width.isFinite, height.isFinite, width >= 960, height >= 600 else { return nil }
        return CGSize(width: min(width, visibleSize.width), height: min(height, visibleSize.height))
    }

    private static func clamp(_ value: Double, fallback: Double) -> Double {
        value.isFinite ? min(max(value, 0), 1) : fallback
    }
    private static func processDefaults() -> UserDefaults {
        guard let suite = ProcessInfo.processInfo.environment["TETHERSTRIKE_SETTINGS_SUITE"], !suite.isEmpty else {
            return .standard
        }
        return UserDefaults(suiteName: suite) ?? .standard
    }

    private func persist() {
        guard !loading else { return }
        defaults.set(highContrastProjectiles, forKey: Key.highContrast)
        defaults.set(reducedFlashing, forKey: Key.reducedFlashing)
        defaults.set(screenShake, forKey: Key.screenShake)
        defaults.set(masterVolume, forKey: Key.master)
        defaults.set(musicVolume, forKey: Key.music)
        defaults.set(effectsVolume, forKey: Key.effects)
        defaults.set(fullscreen, forKey: Key.fullscreen)
        defaults.set(try? JSONEncoder().encode(bindings), forKey: Key.bindings)
        onChange?()
    }
}
