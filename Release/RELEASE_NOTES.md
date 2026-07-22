# Tetherstrike 1.0.0 release notes

## Highlights

- Complete original 99-wave offline campaign across six illustrated sectors.
- Rookie, Pilot, and Ace modes with separate local top-ten score tables.
- Difficulty-specific ending cards unlock after completion and remain visible from Scores.
- Four-tier primary weapon, missiles, bombs, regenerating shield, combo scoring, and the risk/reward tether-claw salvage mechanic.
- Eight standard enemy families, three rotating mini-boss families, and two major multi-phase bosses at waves 49 and 99.
- Keyboard, mouse, and Extended-profile gamepad input with primary/alternate remapping, paired A/D and arrow-key movement aliases, remappable analog-stick/D-pad directions, directly captured Menu/Pause presses, and disconnect pause handling.
- Immediate clamped pointer tracking, clean keyboard/controller-to-mouse handoff without stale-position snap-back, and simulation-tick-latched keyboard, mouse, and gamepad taps for responsive controls.
- The gameplay window explicitly accepts continuous mouse-move events. Canvas focus changes occur only on activation or click; the stored simulation mutates without per-frame entity-array copies, audio levels update only when settings change, and frame snapshots bypass whole-view SwiftUI publication. Pause, checkpoint, disconnect, and game-over overlays also block background gameplay input.
- Immediate player presentation with fixed-step interpolation for enemies, projectiles, pickups, and the tether claw.
- Shape-accurate circular and axis-aligned collision bounds, strict enemy presentation validation, and combos that carry across wave transitions until damage.
- Missed hostile shots expire after eight deterministic simulation seconds, preventing homing fire from orbiting indefinitely and accumulating across long waves.
- Checkpoint summaries freeze combat until dismissed, controller disconnect prompts remain visible, and completed campaign slots cannot be reopened accidentally.
- Focus and sleep interruptions pause cleanly, clear held keyboard/mouse state, and preserve higher-priority checkpoint or controller prompts.
- Audio output recovery preserves pause intent and cancels delayed starts, preventing music from restarting behind pause overlays after wake or device reconfiguration.
- Atomic checkpoint saves with migration, interrupted-write promotion, backup-only reconstruction, corrupt-primary preservation, designed-checkpoint enforcement, unique score identifiers, and strict structural/semantic validation that prevents malformed data from entering the recovery backup or silently erasing progress.
- Content arithmetic is overflow-checked and runtime score awards saturate safely, preventing malformed content or extreme scores from trapping the process.
- Content-defined enemy artwork identifiers and mini-boss classification flow through simulation snapshots and presentation, with release validation for every required runtime variant.
- High-contrast projectiles, reduced flashing, adjustable screen shake, independent audio buses, fullscreen, and remembered window size.
- Original ImageGen artwork in compiled 1×/2× Retina atlases and original sample-free synthesized soundtrack/effects, produced specifically for Tetherstrike.

## Requirements

- macOS 14 or later.
- Apple silicon or 64-bit Intel Mac.
- Approximately 150 MB of free disk space.

## Save location

`~/Library/Application Support/Tetherstrike/save.json`

## Qualification status

Automated deterministic gameplay, campaign reachability, boss phase, persistence recovery, artwork review provenance, alpha, audio, snapshots, local stress checks, dependency/search-path audit, sanitizer runs, and 56 Swift tests pass. Qualification now completes one continuous default-loadout campaign with every checkpoint and zero retries on all three difficulties, in addition to validating every wave independently. The suite verifies continuous AppKit mouse movement, moves the player to a mouse target through the real app model in one fixed simulation step, and prevents missed homing shots from persisting indefinitely. Credential-free packaging seals the app and DMG ad hoc, verifies the hardened-runtime flag and mounted artifact layout, and rejects non-Developer-ID artifacts before notarization. The prior candidate passed all five native macOS UI journeys; the current candidate's native rerun awaits an unlocked graphical login session. Developer ID signing, notarization, Gatekeeper verification, clean-account installation, physical gamepad validation, a manual full campaign, and M1-class performance qualification must be recorded in `Release/qualification.md` before public distribution.

The locally verified ad-hoc-signed candidate was built from commit `ba232fdac52f44d59732975dd94bc0b68d117a1f`; its DMG SHA-256 is `bc9840473fd85c447cef99e64618521e0de94a69b3aa7a1124b1f0c59fcbeb37`. This is not the final public checksum because Developer ID signing and notarization change the artifact.

## Known limitations

- Offline single-player only; no cloud saves or online leaderboards.
- The working title requires final trademark clearance before public distribution.
