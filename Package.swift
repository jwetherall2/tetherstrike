// swift-tools-version: 6.2

import PackageDescription

let package = Package(
    name: "Tetherstrike",
    platforms: [.macOS(.v14)],
    products: [
        .library(name: "TetherstrikeCore", targets: ["TetherstrikeCore"]),
        .library(name: "TetherstrikePresentation", targets: ["TetherstrikePresentation"]),
        .library(name: "TetherstrikeAppSupport", targets: ["TetherstrikeAppSupport"]),
        .executable(name: "Tetherstrike", targets: ["TetherstrikeApp"]),
        .executable(name: "TetherstrikeCoreChecks", targets: ["TetherstrikeCoreChecks"]),
        .executable(name: "TetherstrikeIntegrationChecks", targets: ["TetherstrikeIntegrationChecks"]),
        .executable(name: "TetherstrikeResourceChecks", targets: ["TetherstrikeResourceChecks"]),
        .executable(name: "TetherstrikeSnapshotChecks", targets: ["TetherstrikeSnapshotChecks"]),
    ],
    targets: [
        .target(
            name: "TetherstrikeCore",
            resources: [.process("Resources")],
            swiftSettings: [.swiftLanguageMode(.v6)]
        ),
        .target(
            name: "TetherstrikePresentation",
            dependencies: ["TetherstrikeCore"],
            swiftSettings: [.swiftLanguageMode(.v6)]
        ),
        .target(
            name: "TetherstrikeAppSupport",
            dependencies: ["TetherstrikeCore"],
            swiftSettings: [.swiftLanguageMode(.v6)]
        ),
        .executableTarget(
            name: "TetherstrikeApp",
            dependencies: ["TetherstrikeCore", "TetherstrikePresentation", "TetherstrikeAppSupport"],
            swiftSettings: [.swiftLanguageMode(.v6)]
        ),
        .executableTarget(
            name: "TetherstrikeCoreChecks",
            dependencies: ["TetherstrikeCore"],
            swiftSettings: [.swiftLanguageMode(.v6)]
        ),
        .executableTarget(
            name: "TetherstrikeIntegrationChecks",
            dependencies: ["TetherstrikeCore", "TetherstrikeAppSupport"],
            swiftSettings: [.swiftLanguageMode(.v6)]
        ),
        .executableTarget(
            name: "TetherstrikeResourceChecks",
            swiftSettings: [.swiftLanguageMode(.v6)]
        ),
        .executableTarget(
            name: "TetherstrikeSnapshotChecks",
            dependencies: ["TetherstrikeCore", "TetherstrikePresentation"],
            swiftSettings: [.swiftLanguageMode(.v6)]
        ),
        .testTarget(
            name: "TetherstrikeCoreTests",
            dependencies: ["TetherstrikeCore"],
            swiftSettings: [.swiftLanguageMode(.v6)]
        ),
        .testTarget(
            name: "TetherstrikePresentationTests",
            dependencies: ["TetherstrikePresentation", "TetherstrikeCore"],
            swiftSettings: [.swiftLanguageMode(.v6)]
        ),
        .testTarget(
            name: "TetherstrikeAppTests",
            dependencies: ["TetherstrikeApp"],
            swiftSettings: [.swiftLanguageMode(.v6)]
        ),
        .testTarget(
            name: "TetherstrikeUITests",
            dependencies: ["TetherstrikeCore"],
            swiftSettings: [.swiftLanguageMode(.v6)]
        ),
    ],
    swiftLanguageModes: [.v6]
)
