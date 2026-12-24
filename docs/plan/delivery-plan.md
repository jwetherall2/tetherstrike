# Delivery plan

## Gate 0 — Development readiness

### Work

- Install the current full Xcode release and select it with `xcode-select`.
- Create the macOS app, core, presentation, unit-test, and UI-test targets.
- Establish Swift 6 warnings, deterministic test seeds, asset naming, and local build commands.
- Add placeholder Developer ID settings without storing credentials.

### Exit criteria

- A clean checkout builds and launches a native resizable macOS window.
- Unit and UI test targets run locally.
- The project builds without third-party dependencies or signing secrets.

## Gate 1 — Five-wave vertical slice

### Work

- Implement fixed-step simulation, horizontal movement, shield, primary tiers, missiles, bombs, claw, pickups, score, and pause.
- Implement input normalization for keyboard, mouse, and Game Controller.
- Build waves 1–5, one enemy from each initial behavior class, one mini-boss, checkpoint persistence, and the complete HUD using temporary art.
- Add the interactive wave-one tutorial, hold authored combat until its three control checks are complete, and add basic settings.

### Exit criteria

- Waves 1–5 are playable from title screen to checkpoint without debug controls.
- Death and relaunch restore the correct block-start checkpoint.
- The slice maintains 60 FPS and can be completed with keyboard/mouse and a gamepad.

## Gate 2 — Complete campaign systems

### Work

- Add all enemy families, formation paths, fire patterns, drop tables, three difficulty modifiers, combo rules, bosses, and completion state.
- Author and validate all 99 data-driven waves and six sector transitions.
- Complete save migration, backup recovery, local scores, remapping, disconnect handling, and ending flow.

### Exit criteria

- Automated content validation passes for waves 1–99.
- A deterministic headless simulation can clear every wave under scripted input/testing conditions.
- Both bosses enter every phase, can be defeated, and reach the correct checkpoint or ending.

## Gate 3 — Final content and polish

### Work

- Produce, clean, review, and integrate all original ImageGen artwork and texture atlases.
- Add the six briefings, opening, ending, final UI, app icon, soundtrack, and effects.
- Finish high-contrast projectiles, reduced flashing, screen shake, audio mixing, window persistence, fullscreen, credits, and legal notices.
- Tune waves on all three difficulties without changing their content layout.

### Exit criteria

- No placeholders, missing references, generated text errors, alpha defects, or unlicensed assets remain.
- All essential state is readable at 960×600 and in each accessibility mode.
- A full campaign completion is possible on Rookie, Pilot, and Ace.

## Gate 4 — Release qualification

### Automated validation

- Core unit tests: simulation timing, movement bounds, shield delay/regen, damage, weapon degradation, ordnance, claw geometry, drops, collision ordering, score, difficulty, checkpoints, and migration.
- Content tests: continuous wave identifiers, valid references and bounds, finite schedules, checkpoint placement, bosses at 49/99, and reachable completion.
- Integration tests: new game, pause, death, retry, checkpoint, quit, resume, malformed-save recovery, completion, and score recording.
- Snapshot tests: title, briefings, HUD states, pause, checkpoint, ending, 960×600, 1440×900, fullscreen Retina, and accessibility variants.

### Manual validation

- Complete at least one full campaign without developer shortcuts.
- Verify keyboard/mouse and one Extended-profile controller, including connection loss and reconnection.
- Run the 250-projectile stress scene on an M1-class or slower supported Mac.
- Test first launch, update installation, fresh save, migrated save, read-only/corrupt save conditions, fullscreen transitions, focus loss, sleep/wake, and audio-device change.

### Distribution

- Produce an Apple silicon Release archive with hardened runtime.
- Sign the app and DMG with Developer ID, submit using `notarytool`, staple the ticket, and verify with Gatekeeper.
- Test the downloaded/quarantined DMG on a clean supported Mac user account.
- Record the version, commit, archive checksum, notarization result, and known limitations in release notes.

## Definition of done

- All 99 waves, six sector briefings, three difficulties, two major bosses, checkpoint progression, local scores, settings, accessibility modes, and ending are complete.
- There are no crashes, progression blockers, placeholders, copied Galactix assets, signing warnings, or known save-corruption defects.
- Required automated tests pass, performance targets are met, and manual controller/campaign validation is recorded.
- The final DMG is signed, notarized, stapled, Gatekeeper-verified, and installable on macOS 14 or later.

## External prerequisites

- Full Xcode installation.
- An active Apple Developer membership and Developer ID Application credentials supplied outside the repository.
- At least one supported physical Extended-profile gamepad for release qualification.
- Final trademark clearance for **Tetherstrike** before public distribution.
