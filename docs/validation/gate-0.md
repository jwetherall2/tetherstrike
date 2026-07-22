# Gate 0 validation record

Date: 2026-07-22

Host: Mac16,10 (Apple M4), macOS 26.5.2

Xcode: 26.6 (build 17F113)

Swift: 6.3.3

Active developer directory: `/Applications/Xcode.app/Contents/Developer`

## Completed locally

- Full Xcode is installed and selected; the shared native application and UI-test schemes build and run locally.
- Swift 6 package declares core, presentation, app, unit-test, presentation-test, and UI-test targets.
- Debug and optimized builds compile the native SwiftUI/AppKit, SpriteKit, Game Controller, AVFoundation, and pure-Swift modules without third-party dependencies.
- Deterministic content generation emits 99 version-controlled wave definitions, 11 ordinary/mini-boss families, and two major bosses.
- `swift run -c release TetherstrikeCoreChecks --campaign` validates the deterministic rule contracts and scripted-input reachability of waves 1–99.
- `make ui-test` passes all four native macOS interaction journeys, including title pointer/keyboard navigation, gameplay inputs, settings, all six briefings, ending/checkpoint fixtures, and fullscreen transitions.
- The native window is resizable from 960×600, defaults to 1440×900, and preserves its windowed size across fullscreen transitions.
- Release settings enable strict Swift concurrency and hardened runtime with an empty entitlement set; no credentials or team identifiers are stored in the repository.
- The release bundle script emits a macOS 14+ universal `arm64`/`x86_64` application with an ad-hoc hardened-runtime signature and a verified ad-hoc qualification DMG when Developer ID credentials are absent.

## External release handoff

Developer ID signing/notarization credentials and physical-controller hardware are deliberately external to the repository and remain release-handoff inputs as listed in the delivery plan.
