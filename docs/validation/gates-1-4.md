# Gates 1–4 validation record

Date: 2026-07-23

Qualified code candidate: `7995b8a28247df34d6ff1acbd1e35b069a0a582e`

Host: Mac16,10 (Apple M4), macOS 26.5.2

Toolchain: Xcode 26.6 (build 17F113), Swift 6.3.3

## Gate 1 — Five-wave vertical slice

| Requirement | Result | Evidence |
| --- | --- | --- |
| Complete five-wave play path | Pass | The native title, campaign creation, briefing, gameplay, pause, death/retry, checkpoint, and title-return routes are connected without debug controls. Waves 1–5 are part of the same validated data-driven campaign used for all 99 waves. |
| Core combat and HUD | Pass | Fixed-step movement; latest-hit shield delay and exact recharge rate; live difficulty-scaled projectile speed/damage; four primary tiers; valid-target missile seeking; bomb projectile filtering; moving, non-combat tether geometry; pickup expiry; scoring; pause; tutorial-safe wave startup; and the complete SpriteKit HUD are covered by unit, presentation, snapshot, and integration checks. The interactive tutorial freezes the authored wave until all three control checks complete, then sends the final tether action into tick one. |
| Keyboard, mouse, and controller normalization | Pass in deterministic automation | Keyboard bindings and remapping, continuous AppKit tracking, per-simulation-frame live cursor sampling beyond queued/coalesced events, fixed-step pointer response, unchanged-pointer keyboard ownership, quick-tap latching, controller state normalization, pause latching, edge-latched stick/D-pad menu traversal, A confirm, B cancel, visible selection, complete controller-only campaign-critical screen traversal, modal notice isolation, handled menu-button suppression until release without blocking unhandled gameplay input, transition-wide held-input suppression until physical release, explicit last-active-device handoff, validated/restored profile selection, actor-safe connection notifications, disconnect handling, gameplay-input modal gating, and transition-safe menu subscription ownership are covered by the 99-test suite. Current native UI replay is separately blocked by the locked host. |
| Checkpoint persistence | Pass | Death/retry, relaunch, designed block-start checkpoints, exact mid-block score discard, score/loadout banking, synchronized/validated sibling staging for atomic backup rotation, immutable-obstruction proof that rotation failure preserves the valid primary and prior backup, interrupted writes, backup recovery, synchronized-pending recovery past simultaneous primary/backup corruption, damaged-primary preservation, rebuilt recovery backups, corruption rejection, and score preservation pass automated coverage. |
| Slice performance | Pass on development host | The optimized stress fixture remains below the 60 FPS frame budget on the Apple M4 qualification host. |

## Gate 2 — Complete campaign systems

| Requirement | Result | Evidence |
| --- | --- | --- |
| Complete authored campaign | Pass | Content validation accepts 99 continuous wave identifiers, six sector transitions, eight standard enemy families, three mini-boss families, and two major bosses; references, schedules, bounds, drop tables, checkpoint placement, and completion links are valid. |
| Deterministic campaign reachability | Pass | `TetherstrikeCoreChecks --campaign` completes one continuous default-loadout pointer campaign through waves 1–99 and all 20 checkpoint transitions with zero retries on Rookie, Pilot, and Ace, then independently validates every wave and boss phase. The continuous audit also caught and now guards against missed homing shots persisting indefinitely. |
| Boss progression | Pass | Automated checks enter every phase of the wave-49 and wave-99 bosses, defeat both, and validate the resulting checkpoint or ending state. |
| Complete progression systems | Pass | Difficulty modifiers, formation paths, fire patterns, bounded hostile-projectile lifetimes, combo/score rules, weapon degradation, completion state, local scores, save migration/recovery, remapping, controller disconnect handling, and ending flow have automated coverage. |

## Gate 3 — Final content and polish

| Requirement | Result | Evidence |
| --- | --- | --- |
| Original production artwork | Pass | The asset audit validates 26 approved ImageGen groups, 26 preserved source assets, preserved prompts for every group, six-category review records, 128 runtime PNGs, and seven compiled 1×/2× Retina atlases. No Galactix artwork is present. |
| Final presentation | Pass | First launch, title, difficulty, score archive, six briefings, tutorial, gameplay, pause, settings, checkpoint, game over, ending, and credits use one authored console language with strong heading/action hierarchy. Each briefing illustration now functions as a contained tactical sensor plate with scan grid, vector lock, acquisition state, numbered node, scan sequence, and sector code. A single low-opacity 18-second scanner sweep keeps non-gameplay backdrops alive without adding per-screen noise or entering gameplay. The gameplay rails act as live vessel/checkpoint and mission/telemetry consoles, with state gauges, edge feedback, impact sparks, weapon/tether callouts, rail-contained score/chain celebrations, phase/clear announcements, and content-driven enemy/boss rendering. Screen changes use a brief non-interactive wash, and every primary journey action now emits consistent confirmation audio. |
| Accessibility and display behavior | Pass in deterministic automation | High-contrast projectiles, reduced flashing, macOS Reduce Motion integration, finite screen-shake recovery, independent audio mixing/recovery intent, full settings and keyboard/gamepad remapping persistence, malformed-preference recovery, settings preservation through save recovery, sleep/wake pause safety, 21 readable SwiftUI journey captures at 960×600/1440×900, seven SpriteKit captures, isolated minimum-size coverage of all six briefing variants, explicit three-stage tutorial progress, pause telemetry, non-color fallback-input status, an explicit minimum-size Settings scroll route, separately bounded ordnance rows, non-color shield/tether/threat/stock status, native 16:10 canvas fitting in tall windows, and window-size persistence pass automated checks. Either reduced-motion path stops the ambient sweep and selects the shorter, dimmer transition; current native fullscreen replay remains pending host unlock. |
| No production placeholders or broken assets | Pass | Resource, naming, reference, alpha, audio, artwork-provenance, and snapshot validators pass in `make check`; runtime content totals 127.8 MB. Release verification additionally byte-compares all packaged art, audio, icon, atlas, and campaign-data resources with the qualified source trees. |

## Gate 4 — Release qualification

| Requirement | Result | Evidence |
| --- | --- | --- |
| Unit, content, integration, and snapshot validation | Pass | `swift test` passes 101 tests with zero failures; `make check` passes continuous and independent-wave campaigns, boss, persistence, art, audio, alpha, seven SpriteKit snapshots, dependency, and presentation checks. Deterministic coverage includes 21 SwiftUI journey captures with every sector briefing independently rendered at minimum size, normal/reduced-flash/system-reduced-motion presentation policy, score celebration containment, menu audio feedback, recharge, stock, risk, threat, sector, and tether communication. |
| Memory and concurrency sanitizers | Pass | All 101 tests pass independently under AddressSanitizer and ThreadSanitizer. AddressSanitizer also clears both campaign modes on all three difficulties and the persistence integration journey. |
| Xcode native build and UI journeys | Partial | Release build and static analysis pass without signing secrets. The current native UI rerun remains unavailable while `IOConsoleUsers` reports `CGSSessionScreenIsLocked=Yes`; Xcode previously built its app and runner but timed out enabling automation. The five journeys passed on the preceding candidate and must be replayed on `7995b8a` after unlock. |
| Clean-source reproducibility | Pass | A fresh `git archive` of candidate `7995b8a` passes 101 Swift tests, `make check`, Xcode Release build/analyze, `make release-dmg`, and the exact-content mounted-artifact verifier. |
| Universal hardened release artifact | Pass locally | The 136 MB macOS 14+ app contains `arm64` and `x86_64`, uses only approved system dependencies/search paths, has sealed resources, an empty entitlement dictionary, only the `Tetherstrike` runtime executable, and an ad-hoc signature with `flags=0x10002(adhoc,runtime)`. Direct current-package launches through both `arch -arm64` and `arch -x86_64` remained alive through observation without loader, resource, or audio-initialization errors; visible keyboard/mouse UI replay still awaits host unlock. |
| DMG construction and integrity | Pass locally | `make release-verify` validates the ad-hoc app and DMG signatures, hardened runtime, exact identity/version metadata, architecture, exact source-to-bundle resources, dependency/search paths, empty entitlements, size, image integrity, read-only mounted layout, byte-identical mounted app, exact Applications link/install guide/background, and a closed four-item root payload. Re-signed missing-resource/unexpected-entitlement fixtures and an extra-payload DMG fixture are rejected. The local DMG SHA-256 is `75ce8b5d8f11d9fb6826fb9c88c865a4a33543e7d0d32d565004e5371f8d06e6`. |
| Stress performance and memory | Pass on development host | The clean-archive 250-projectile fixture recorded a 0.004 ms maximum simulation tick. Its isolated live SpriteKit scene recorded 0.372 ms average, 0.439 ms p99, 0.498 ms maximum across 600 measured frames, and 134.4 MB resident memory on Apple M4; the verifier rejects a live stress scene at or above 500 MB. The final in-worktree run recorded a 0.004 ms maximum simulation tick, 0.371 ms average, 0.453 ms p99, 0.511 ms maximum, and 135.4 MB resident memory. |

## Public release inputs

Developer ID signing, notarization/stapling, Gatekeeper verification of a quarantined download, clean-account installation, physical Extended-profile controller validation, M1-class hardware qualification, and the recorded manual campaign remain external release-handoff activities. The credential-free notarization preflight deliberately rejects the local ad-hoc artifact before upload.
