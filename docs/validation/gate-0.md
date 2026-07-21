# Gate 0 validation record

Date: 2026-07-22  
Host: Apple M4, macOS 26.5  
Swift: 6.3.3  
Active developer directory: `/Library/Developer/CommandLineTools`

## Completed locally

- Swift 6 package declares core, presentation, app, unit-test, presentation-test, and UI-test targets.
- `swift build` compiles the native SwiftUI/AppKit, SpriteKit, Game Controller, AVFoundation, and pure-Swift modules without third-party dependencies.
- Deterministic content generation emits 99 version-controlled wave definitions, 11 ordinary/mini-boss families, and two major bosses.
- `swift run -c release TetherstrikeCoreChecks --campaign` validates the deterministic rule contracts and scripted-input reachability of waves 1–99.
- Debug/Release configuration, minimum macOS 14 target, hardened-runtime setting, empty entitlements, app metadata, and unsigned bundle script are present without credentials.

## Xcode-only checks pending external prerequisite

The installed Command Line Tools do not contain `xcodebuild`, XCTest, Swift Testing, Simulator/UI-test hosting, Interface Builder tooling, or Developer ID archive support. The XCTest sources are preserved but `swift test` cannot import XCTest until full Xcode is installed and selected. Required follow-up:

1. Install the current full Xcode release.
2. Run `sudo xcode-select --switch /Applications/Xcode.app/Contents/Developer`.
3. Run `make xcode-test`, launch the Swift package app scheme, and record window/UI results.

Signing, notarization, and physical-controller qualification remain separately credential/hardware dependent as listed in the delivery plan.
