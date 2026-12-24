# Technical design

## Platform and toolchain

- Native macOS application targeting macOS 14 or later.
- Apple silicon (arm64) only; Intel Macs are not supported.
- Swift 6 language mode with the current stable Xcode release available at implementation time.
- SwiftUI application shell, AppKit-backed `SKView`, SpriteKit rendering, Game Controller input, and AVFoundation audio.
- No third-party runtime or package dependencies.

Full Xcode is a prerequisite for the application and UI-test targets. Xcode 26.6 is installed and selected on the current development machine; the shared `Tetherstrike-UI` scheme builds the native app and runs the macOS interaction journeys.

## Architecture

### TetherstrikeCore

A pure-Swift target containing deterministic game rules. It owns:

- Fixed-step simulation and seeded random generation.
- Player, enemies, projectiles, pickups, bosses, and collision primitives.
- Weapons, shield, claw, scoring, combo, wave progression, and checkpoint state.
- Content decoding and validation.

It must not import SpriteKit, AppKit, SwiftUI, or AVFoundation. This keeps gameplay testable without a window or GPU.

### TetherstrikePresentation

A SpriteKit-facing target containing:

- Entity-to-node synchronization, texture atlases, animation, particles, backgrounds, HUD, and transitions.
- Camera and logical-canvas scaling.
- Mapping simulation events to effects, screen shake, and audio cues.

SpriteKit physics is not authoritative. Rendering interpolates between fixed simulation snapshots and never mutates game rules.

### TetherstrikeApp

The macOS application target containing:

- SwiftUI menus, settings, scores, briefings, credits, and application lifecycle.
- `NSViewRepresentable` wrapper around a focusable `SKView`.
- Keyboard, mouse, and Game Controller adapters.
- Save, settings, audio, window, archive, and release services.

`TetherstrikeAppSupport` is an implementation-only module used to compile the app-owned atomic save service into both the application and the headless integration checker. It does not define a fourth runtime layer or move persistence policy out of `TetherstrikeApp`; it isolates Foundation file I/O so malformed, backup, and read-only conditions can be verified without launching a window.

The `TetherstrikeCoreChecks`, `TetherstrikeIntegrationChecks`, `TetherstrikeResourceChecks`, and `TetherstrikeSnapshotChecks` executables are qualification tools and are not copied into the distributed app. They provide a Command Line Tools-compatible validation path. The XCTest targets also run through SwiftPM, while the native `TetherstrikeUITests` target in `Tetherstrike.xcodeproj` launches the application for accessibility-driven journeys and screenshot evidence.

## Runtime data flow

1. Input adapters normalize current device state into one `InputFrame` per simulation tick.
   Controller menu commands are edge-latched independently; A/B commands consumed by a menu remain suppressed from gameplay until the physical button is released.
2. The core advances at a fixed 60 Hz using an accumulator independent of display refresh rate.
3. The core emits a `GameSnapshot` and typed one-shot events such as hit, pickup, explosion, checkpoint, and wave completion.
4. Presentation interpolates render positions and consumes events once.
5. The app saves only after a checkpoint, settings change, high-score update, or clean campaign completion.

Pausing stops simulation advancement while leaving menu animation and device monitoring active.

## Core data contracts

The following types are internal interfaces shared between targets and are `Sendable` where practical:

- `Difficulty`: `rookie`, `pilot`, or `ace`, with projectile-speed, damage, and score multipliers.
- `GameAction`: move axis, fire, claw, missile, bomb, and pause.
- `InputFrame`: normalized action state for one tick.
- `WaveDefinition`: wave number, sector, background, clear condition, spawn groups, drop table, and optional boss identifier.
- `SpawnGroup`: start tick, enemy identifier, count, interval, formation, entry path, and weapon pattern.
- `EnemyDefinition`: collision shape, health, movement, weapons, score, drop eligibility, and presentation identifier.
- `GameSnapshot`: immutable render-facing state for active entities and HUD values.
- `Checkpoint`: next wave, campaign seed, banked score, inventory, and weapon tier.
- `SaveData`: schema version, campaign slots by difficulty, local scores, completion flags, and last-used input profile.

Wave and enemy definitions live as version-controlled JSON resources. Load-time validation fails fast in development and reports a recoverable content error in release builds.

## Content validation rules

- Wave identifiers are unique and cover every integer from 1 through 99.
- Sector and background identifiers resolve.
- All referenced enemies, formations, paths, patterns, bosses, and drops exist.
- Spawn positions and paths remain inside configured safety bounds.
- Every non-boss wave has a reachable clear condition and finite spawn schedule.
- Wave 49 references the mid-campaign boss and wave 99 references the final boss.
- Every checkpoint has a subsequent playable wave except the completed-game record.

## Simulation and collision

- Use integer ticks and deterministic seeded random streams for gameplay-affecting behavior.
- Use simple circle and axis-aligned box collision primitives in the core.
- Separate collision categories for player, enemy, friendly projectile, hostile projectile, pickup, and claw.
- Resolve collisions in a stable entity-identifier order to keep tests and replays reproducible.
- Expire hostile projectiles after eight simulation seconds. This deterministic lifetime prevents missed homing shots from orbiting indefinitely while leaving normal arena-crossing shots unaffected.
- Cap or pool presentation nodes and audio voices, but do not silently drop authoritative gameplay entities.

## Rendering and layout

- Logical canvas: 1440×900 with `.aspectFit` scaling and black letterboxing outside 16:10.
- Minimum window: 960×600; default: 1440×900; support native fullscreen and Retina output.
- The central arena uses fixed logical bounds; decorative side consoles can adapt within the canvas but never change gameplay coordinates.
- Supply 1× and 2× texture atlases. Preload the next sector during briefing or checkpoint screens.
- Reduced-flashing mode substitutes opacity pulses and outline changes for white-frame hit flashes.

## Persistence

- Store versioned JSON atomically under the app's Application Support directory.
- Keep settings in `UserDefaults`; keep campaigns and scores in the save document.
- Write to a temporary sibling, synchronize, then replace the previous save.
- Retain the last valid save as a backup. If the primary cannot decode, restore the backup and preserve settings.
- Mid-block simulation state is deliberately not saved; resume always restores the last banked checkpoint.

## Audio

- Use AVFoundation with separate music and effects mixer buses.
- Preload short effects into a bounded voice pool and stream longer music loops.
- Pause music cleanly on focus loss or user pause; respect master, music, and effects settings immediately.

## Performance targets

- Sustain 60 simulation and presentation frames per second at 1440×900 on an Apple M1-class Mac.
- Stress scenario: at least 250 active projectiles plus ordinary enemies and effects, with no simulation frame above 33 ms.
- Avoid allocations in the steady-state simulation loop; use bounded pools for common presentation objects.
- Target a distributable size below 300 MB and steady-state memory below 500 MB.

## Distribution

- Use the hardened runtime and the minimum entitlements required for the app.
- Archive as an Apple silicon macOS app and sign with a Developer ID Application certificate.
- Package in a signed DMG, submit with `notarytool`, staple the returned ticket, and verify the app and DMG with Gatekeeper tooling.
- Do not put signing credentials, notary credentials, team identifiers, or certificate material in the repository.
