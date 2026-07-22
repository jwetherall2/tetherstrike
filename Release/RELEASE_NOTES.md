# Tetherstrike 1.0.0 release notes

## Highlights

- Complete original 99-wave offline campaign across six illustrated sectors.
- Rookie, Pilot, and Ace modes with separate local top-ten score tables.
- Difficulty-specific ending cards unlock after completion and remain visible from Scores.
- Four-tier primary weapon, missiles, bombs, regenerating shield, combo scoring, and the risk/reward tether-claw salvage mechanic.
- Eight standard enemy families, three rotating mini-boss families, and two major multi-phase bosses at waves 49 and 99.
- Keyboard, mouse, and Extended-profile gamepad input with primary/alternate remapping, paired A/D and arrow-key movement aliases, remappable analog-stick/D-pad directions, and disconnect pause handling.
- Immediate clamped pointer tracking and simulation-tick-latched keyboard, mouse, and gamepad taps for responsive controls.
- Immediate player presentation with fixed-step interpolation for enemies, projectiles, pickups, and the tether claw.
- Shape-accurate circular and axis-aligned collision bounds, strict enemy presentation validation, and combos that carry across wave transitions until damage.
- Checkpoint summaries freeze combat until dismissed, controller disconnect prompts remain visible, and completed campaign slots cannot be reopened accidentally.
- Focus and sleep interruptions pause cleanly, clear held keyboard/mouse state, and preserve higher-priority checkpoint or controller prompts.
- Audio output recovery preserves pause intent and cancels delayed starts, preventing music from restarting behind pause overlays after wake or device reconfiguration.
- Atomic checkpoint saves with migration, backup recovery, corrupt-primary preservation, and validation that prevents malformed data from entering the recovery backup.
- High-contrast projectiles, reduced flashing, adjustable screen shake, independent audio buses, fullscreen, and remembered window size.
- Original ImageGen artwork in compiled 1×/2× Retina atlases and original sample-free synthesized soundtrack/effects, produced specifically for Tetherstrike.

## Requirements

- macOS 14 or later.
- Apple silicon or 64-bit Intel Mac.
- Approximately 150 MB of free disk space.

## Save location

`~/Library/Application Support/Tetherstrike/save.json`

## Qualification status

Automated deterministic gameplay, campaign reachability, boss phase, persistence recovery, artwork review provenance, alpha, audio, snapshots, local stress checks, dependency/search-path audit, sanitizer runs, and 43 Swift tests pass. The prior candidate passed all five native macOS UI journeys; the current candidate's native rerun awaits an unlocked graphical login session. Signing, notarization, Gatekeeper verification, clean-account installation, physical gamepad validation, a manual full campaign, and M1-class performance qualification must be recorded in `Release/qualification.md` before public distribution.

The locally verified unsigned candidate was built from commit `a56ec5c027697b5a427689b655750ee15779d240`; its DMG SHA-256 is `ee85609d375b4020dcdc916ca6199b8f25ee98286e7dfa0c065af5a2167d9376`. This is not the final public checksum because signing and notarization change the artifact.

## Known limitations

- Offline single-player only; no cloud saves or online leaderboards.
- The working title requires final trademark clearance before public distribution.
