# Tetherstrike 1.0.0 release notes

## Highlights

- Complete original 99-wave offline campaign across six illustrated sectors.
- Rookie, Pilot, and Ace modes with separate local top-ten score tables.
- Difficulty-specific ending cards unlock after completion and remain visible from Scores.
- Four-tier primary weapon, missiles, bombs, regenerating shield, combo scoring, and the risk/reward tether-claw salvage mechanic.
- Eight standard enemy families, three rotating mini-boss families, and two major multi-phase bosses at waves 49 and 99.
- Keyboard, mouse, and Extended-profile gamepad input with remapping and disconnect pause handling.
- Immediate clamped pointer tracking and frame-latched keyboard, mouse, and gamepad taps for responsive controls.
- Atomic checkpoint saves with migration, backup recovery, and corrupt-primary preservation.
- High-contrast projectiles, reduced flashing, adjustable screen shake, independent audio buses, fullscreen, and remembered window size.
- Original ImageGen artwork in compiled 1×/2× Retina atlases and original sample-free synthesized soundtrack/effects, produced specifically for Tetherstrike.

## Requirements

- macOS 14 or later.
- Apple silicon or 64-bit Intel Mac.
- Approximately 150 MB of free disk space.

## Save location

`~/Library/Application Support/Tetherstrike/save.json`

## Qualification status

Automated deterministic gameplay, campaign reachability, boss phase, persistence recovery, resource provenance, alpha, audio, native macOS UI journeys, snapshots, and local stress checks pass. Signing, notarization, Gatekeeper verification, clean-account installation, physical gamepad validation, a manual full campaign, and M1-class performance qualification must be recorded in `Release/qualification.md` before public distribution.

The locally verified unsigned candidate was built from commit `7ba6652ab6f2e695bb2ac343b93f2663ce9e52d1`; its DMG SHA-256 is `d5cf6dcb34539969ccd23510d826cd3f9534768c4de11d849563b815d243d306`. This is not the final public checksum because signing and notarization change the artifact.

## Known limitations

- Offline single-player only; no cloud saves or online leaderboards.
- The working title requires final trademark clearance before public distribution.
