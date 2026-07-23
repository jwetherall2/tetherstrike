# Tetherstrike 1.0.0 release notes

## Highlights

- Complete original 99-wave offline campaign across six illustrated sectors.
- The opening movement, fire, and tether tutorial now holds wave-one combat at its authored initial state while the player reads; the real wave begins only after the systems check, preventing enemies from damaging a first-time player during onboarding.
- Rookie, Pilot, and Ace modes with separate local top-ten score tables.
- Difficulty-specific ending cards unlock after completion and remain visible from Scores.
- Four-tier primary weapon, missiles, bombs, regenerating shield, combo scoring, and the risk/reward tether-claw salvage mechanic.
- Deterministic regressions verify the latest-hit two-second shield delay and exact 12-point-per-second recharge, live difficulty-scaled hostile fire, nearest-valid-target missile steering, hostile-only bomb clearing, moving/non-combat tether geometry, and top-edge pickup expiry.
- Eight standard enemy families, three rotating mini-boss families, and two major multi-phase bosses at waves 49 and 99.
- Keyboard, mouse, and Extended-profile gamepad input with primary/alternate remapping, paired A/D and arrow-key movement aliases, remappable analog-stick/D-pad directions, directly captured Menu/Pause presses, and disconnect pause handling.
- Complete controller-only menu and overlay traversal with edge-latched stick/D-pad selection, visible difficulty and action highlighting, A confirm, B cancel/back, modal notice isolation, and campaign-critical coverage from disclaimer through ending and credits. A/B presses handled by a menu remain consumed until release so confirming or cancelling cannot also fire a weapon or bomb after gameplay resumes, while unhandled gameplay input remains live.
- Immediate clamped pointer tracking, explicit last-active keyboard/mouse/controller ownership, clean device handoff without stale-position snap-back, and simulation-tick-latched keyboard, mouse, and gamepad taps for responsive controls. Controller disconnects interrupt play only while the controller is the active device, and campaign saves retain the actual last-used profile.
- The gameplay window explicitly accepts continuous mouse-move events and polls the live cursor once per simulation frame, bypassing queued/coalesced AppKit movement events that could make the ship visibly trail the mouse. Unchanged cursor samples do not steal control from the keyboard. Canvas focus changes occur only on activation or click; the stored simulation mutates without per-frame entity-array copies, audio levels update only when settings change, and frame snapshots bypass whole-view SwiftUI publication. Pause, checkpoint, disconnect, and game-over overlays also block background gameplay input.
- Fixed-step interpolation for the player, enemies, projectiles, pickups, and the tether claw, with non-finite frame timing safely discarded.
- Shape-accurate circular and axis-aligned collision bounds, strict enemy presentation validation, and combos that carry across wave transitions until damage.
- No-hit wave bonuses, mid-block score discard, and checkpoint banking of score, weapon tier, missiles, and bombs have direct deterministic regression coverage.
- Missed hostile shots expire after eight deterministic simulation seconds, preventing homing fire from orbiting indefinitely and accumulating across long waves.
- Checkpoint summaries freeze combat until dismissed, controller disconnect prompts remain visible, and completed campaign slots cannot be reopened accidentally.
- Focus and sleep interruptions pause cleanly on every screen, suppress held keyboard, mouse, and controller state until physical release, and preserve higher-priority checkpoint or controller prompts. Non-gameplay music resumes on activation, while gameplay never resumes without an explicit command.
- Audio output recovery preserves pause intent and cancels delayed starts, preventing music from restarting behind pause overlays after wake or device reconfiguration.
- AVAudioEngine configuration and controller connection notifications safely enter the main actor even when macOS or GameController delivers them from framework-owned queues, preventing strict-concurrency executor traps.
- Atomic checkpoint saves with migration, synchronized sibling staging for non-destructive backup rotation, interrupted-write promotion, backup-only reconstruction, corrupt-primary preservation, and valid-pending recovery even when both primary and backup are damaged. A failed backup rotation leaves both the valid primary and previous backup intact. Designed-checkpoint enforcement, unique score identifiers, and strict structural/semantic validation prevent malformed data from entering the recovery backup or silently erasing progress.
- Content arithmetic is overflow-checked and runtime score awards saturate safely, preventing malformed content or extreme scores from trapping the process.
- Duplicate content identifiers and non-finite gameplay bounds are reported as recoverable validation failures instead of reaching dictionary construction or simulation math.
- Checkpoint retry reconstructs the same tick, entity-ID, RNG, input-edge, pause, score, and loadout state as a fresh launch of that checkpoint, and discards stale one-shot events.
- Content-defined enemy artwork identifiers and mini-boss classification flow through simulation snapshots and presentation, with release validation for every required runtime variant.
- High-contrast projectiles, reduced flashing, adjustable screen shake, independent audio buses, fullscreen, and remembered window size.
- Every settings value and keyboard/gamepad remap has relaunch coverage; malformed bindings and non-finite numeric preferences recover safe defaults, and save recovery cannot overwrite the independent settings domain. At the 960×600 minimum, the Settings heading and visible scroll treatment explicitly direct players to the keyboard and gamepad binding panels below the system controls.
- A unified authored command-interface system now carries the player from first-launch advisory through title, difficulty, score archive, briefings, tutorial, gameplay overlays, settings, ending, and credits, with deliberate heading/action hierarchy and responsive 960×600 composition.
- All six illustrated sector briefings now read as tactical sensor plates: a restrained scan grid, central vector lock, numbered sector node, acquisition status, and top/bottom instrument bands turn the artwork's negative space into useful mission context. The overlay remains decorative and non-interactive, preserves the original qualified artwork, and is independently captured for every sector at 960×600.
- Full-height gameplay cockpit consoles replace empty side rails: the vessel rail reports symbolic shield condition/recharge, four-stage primary array, tether travel/state, banked score, and score at risk; the mission rail reports sector node, 1–99 progress, threat pips, score, hostiles, inbound fire, combo state, and visible ordnance stock. Contextual rail pulses, impact sparks, shield/tether/weapon callouts, and wave/boss announcements add feedback without obscuring combat. Automated dynamic-state and containment checks cover the 960×600 minimum alongside 16:10 tall-window fitting and reduced-flash behavior.
- Score increases now acknowledge their exact value and active chain inside the telemetry rail, replacing an older silent number change without adding combat-arena clutter. Screen changes use a 280 ms non-interactive wash that shortens to 120 ms and removes its bright sweep under reduced flashing; the old view is never retained, preserving controller command isolation. Primary actions across the complete journey emit the established confirmation sound consistently.
- Non-gameplay screens now carry a restrained 18-second scanner sweep through the shared grid and artwork backdrop, adding continuous low-frequency motion without competing with text or controls. Gameplay disables the SwiftUI sweep entirely, while either the in-game reduced-flashing option or macOS Reduce Motion removes the ambient movement and selects the shorter, dimmer screen transition.
- Tutorial prompts now retain a three-stage `DONE / ACTIVE / QUEUED` systems-check strip. Pause preserves wave, shield, primary, ordnance, banked score, and score-at-risk context while combat is held, and the controller-disconnect modal explicitly distinguishes the lost controller from ready keyboard and pointer routes without relying on color.
- Original ImageGen artwork in compiled 1×/2× Retina atlases and original sample-free synthesized soundtrack/effects, produced specifically for Tetherstrike.
- Release verification byte-compares packaged campaign data, art, audio, icons, and texture atlases with qualified source, requires empty entitlements and a single runtime executable, and rejects unexpected DMG payload.

## Requirements

- macOS 14 or later.
- Apple silicon or 64-bit Intel Mac.
- Approximately 150 MB of free disk space.

## Save location

`~/Library/Application Support/Tetherstrike/save.json`

## Qualification status

Automated deterministic gameplay, campaign reachability, boss phase, persistence recovery, artwork review provenance, alpha, audio, 28 presentation captures, local stress checks, dependency/search-path audit, sanitizer runs, and 101 Swift tests pass. Qualification completes one continuous default-loadout campaign with every checkpoint and zero retries on all three difficulties, in addition to validating every wave independently. The suite verifies tutorial-safe wave startup; all six minimum-size tactical briefing plates; exact shield, difficulty, missile, bomb, tether, and pickup rules; deterministic checkpoint reconstruction; controller-only campaign-critical menu traversal and until-release input isolation across every device; complete settings/remapping and active-profile persistence/restoration; safe malformed-preference/content/save recovery; independent audio mixer levels; journey-wide menu feedback; bounded reduced-flash/system-reduced-motion transitions and ambient motion; rail-contained score celebrations; focus-wide audio pause and explicit gameplay resume; actor-safe audio/controller framework callbacks; workspace sleep input clearing and wake-without-resume; score/checkpoint rules; atomic backup rotation with failure preservation; live per-frame cursor sampling; active-device handoff; 16:10 canvas fitting; minimum-size journey/rail containment; bounded hostile shots; and a live 250-projectile presentation footprint below 500 MB. Credential-free packaging seals the app and DMG ad hoc, verifies the hardened-runtime flag and mounted artifact layout, and rejects non-Developer-ID artifacts before notarization. The native Release build and analysis pass. Current-candidate native UI replay remains pending because the development Mac is locked; the same five journeys passed on the preceding candidate. Developer ID signing, notarization, Gatekeeper verification, clean-account installation, physical gamepad validation, a manual full campaign, M1-class performance qualification, and that native replay must be recorded in `Release/qualification.md` before public distribution.

The locally verified ad-hoc-signed candidate was built from commit `7995b8a28247df34d6ff1acbd1e35b069a0a582e`; its workspace DMG SHA-256 is `75ce8b5d8f11d9fb6826fb9c88c865a4a33543e7d0d32d565004e5371f8d06e6`. This is not the final public checksum because Developer ID signing and notarization change the artifact.

## Known limitations

- Offline single-player only; no cloud saves or online leaderboards.
- The working title requires final trademark clearance before public distribution.
