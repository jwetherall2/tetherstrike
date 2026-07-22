# Tetherstrike 1.0.0 release notes

## Highlights

- Complete original 99-wave offline campaign across six illustrated sectors.
- Rookie, Pilot, and Ace modes with separate local top-ten score tables.
- Difficulty-specific ending cards unlock after completion and remain visible from Scores.
- Four-tier primary weapon, missiles, bombs, regenerating shield, combo scoring, and the risk/reward tether-claw salvage mechanic.
- Deterministic regressions verify the latest-hit two-second shield delay and exact 12-point-per-second recharge, live difficulty-scaled hostile fire, nearest-valid-target missile steering, hostile-only bomb clearing, moving/non-combat tether geometry, and top-edge pickup expiry.
- Eight standard enemy families, three rotating mini-boss families, and two major multi-phase bosses at waves 49 and 99.
- Keyboard, mouse, and Extended-profile gamepad input with primary/alternate remapping, paired A/D and arrow-key movement aliases, remappable analog-stick/D-pad directions, directly captured Menu/Pause presses, and disconnect pause handling.
- Complete controller-only menu and overlay traversal with edge-latched stick/D-pad selection, visible difficulty and action highlighting, A confirm, B cancel/back, modal notice isolation, and campaign-critical coverage from disclaimer through ending and credits. A/B presses handled by a menu remain consumed until release so confirming or cancelling cannot also fire a weapon or bomb after gameplay resumes, while unhandled gameplay input remains live.
- Immediate clamped pointer tracking, explicit last-active keyboard/mouse/controller ownership, clean device handoff without stale-position snap-back, and simulation-tick-latched keyboard, mouse, and gamepad taps for responsive controls. Controller disconnects interrupt play only while the controller is the active device, and campaign saves retain the actual last-used profile.
- The gameplay window explicitly accepts continuous mouse-move events and polls the live cursor once per simulation frame, bypassing queued/coalesced AppKit movement events that could make the ship visibly trail the mouse. Unchanged cursor samples do not steal control from the keyboard. Canvas focus changes occur only on activation or click; the stored simulation mutates without per-frame entity-array copies, audio levels update only when settings change, and frame snapshots bypass whole-view SwiftUI publication. Pause, checkpoint, disconnect, and game-over overlays also block background gameplay input.
- Immediate player presentation with fixed-step interpolation for enemies, projectiles, pickups, and the tether claw.
- Shape-accurate circular and axis-aligned collision bounds, strict enemy presentation validation, and combos that carry across wave transitions until damage.
- No-hit wave bonuses, mid-block score discard, and checkpoint banking of score, weapon tier, missiles, and bombs have direct deterministic regression coverage.
- Missed hostile shots expire after eight deterministic simulation seconds, preventing homing fire from orbiting indefinitely and accumulating across long waves.
- Checkpoint summaries freeze combat until dismissed, controller disconnect prompts remain visible, and completed campaign slots cannot be reopened accidentally.
- Focus and sleep interruptions pause cleanly, clear held keyboard/mouse state, and preserve higher-priority checkpoint or controller prompts.
- Audio output recovery preserves pause intent and cancels delayed starts, preventing music from restarting behind pause overlays after wake or device reconfiguration.
- Atomic checkpoint saves with migration, synchronized sibling staging for non-destructive backup rotation, interrupted-write promotion, backup-only reconstruction, corrupt-primary preservation, and valid-pending recovery even when both primary and backup are damaged. A failed backup rotation leaves both the valid primary and previous backup intact. Designed-checkpoint enforcement, unique score identifiers, and strict structural/semantic validation prevent malformed data from entering the recovery backup or silently erasing progress.
- Content arithmetic is overflow-checked and runtime score awards saturate safely, preventing malformed content or extreme scores from trapping the process.
- Content-defined enemy artwork identifiers and mini-boss classification flow through simulation snapshots and presentation, with release validation for every required runtime variant.
- High-contrast projectiles, reduced flashing, adjustable screen shake, independent audio buses, fullscreen, and remembered window size.
- Every settings value and keyboard/gamepad remap has relaunch coverage; malformed bindings and non-finite numeric preferences recover safe defaults, and save recovery cannot overwrite the independent settings domain.
- Minimum-size HUD consoles keep missiles and bombs on separately bounded rows, with automated label-containment and 16:10 tall-window fitting checks.
- Original ImageGen artwork in compiled 1×/2× Retina atlases and original sample-free synthesized soundtrack/effects, produced specifically for Tetherstrike.
- Release verification byte-compares packaged campaign data, art, audio, icons, and texture atlases with qualified source, requires empty entitlements and a single runtime executable, and rejects unexpected DMG payload.

## Requirements

- macOS 14 or later.
- Apple silicon or 64-bit Intel Mac.
- Approximately 150 MB of free disk space.

## Save location

`~/Library/Application Support/Tetherstrike/save.json`

## Qualification status

Automated deterministic gameplay, campaign reachability, boss phase, persistence recovery, artwork review provenance, alpha, audio, snapshots, local stress checks, dependency/search-path audit, sanitizer runs, and 81 Swift tests pass. Qualification now completes one continuous default-loadout campaign with every checkpoint and zero retries on all three difficulties, in addition to validating every wave independently. The suite verifies exact shield, difficulty, missile, bomb, tether, and pickup rules; controller-only campaign-critical menu traversal and menu-edge isolation from gameplay; complete settings/remapping persistence; safe malformed-preference recovery; save/settings separation; independent audio mixer levels; paused output-recovery intent; workspace sleep input clearing and wake-without-resume; no-hit scoring and checkpoint banking rules; atomic backup rotation with failure preservation; synchronized-pending recovery past a simultaneously damaged primary and backup; live per-frame cursor sampling beyond queued/coalesced AppKit movement; unchanged-pointer keyboard ownership; one-step pointer response through the real app model; active-device handoff and persistence; 16:10 canvas fitting; minimum-size HUD containment; and bounded hostile shots. Credential-free packaging seals the app and DMG ad hoc, verifies the hardened-runtime flag and mounted artifact layout, and rejects non-Developer-ID artifacts before notarization. The native UI target builds for testing; the current host cannot enable macOS UI automation mode, while the prior candidate passed all five native journeys. Developer ID signing, notarization, Gatekeeper verification, clean-account installation, physical gamepad validation, a manual full campaign, and M1-class performance qualification must be recorded in `Release/qualification.md` before public distribution.

The locally verified ad-hoc-signed candidate was built from commit `ac8f061812337ff5a31f8074ac93dadb9ff0d80e`; its DMG SHA-256 is `0c31faa7d0b23c862fe9b0790f82cb9c617d1514a3b92e71b34d07ff7ad5aea5`. This is not the final public checksum because Developer ID signing and notarization change the artifact.

## Known limitations

- Offline single-player only; no cloud saves or online leaderboards.
- The working title requires final trademark clearance before public distribution.
