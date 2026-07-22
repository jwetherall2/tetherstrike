# Release qualification record

Version: 1.0.0 (build 1)

Local release-candidate code commit: `af07b0cd2febee627b9ea2132ab8916f7fe6d707`
Local DMG SHA-256: `57940ac50bd9127ff26f9fb47d4f08d599ab21e7ad72d8ee79d5cd889b95b380`

The checksum above identifies the locally verified ad-hoc-signed candidate only. Developer ID signing and notarization alter the artifact; record the final public checksum after those steps.

## Automated checks

| Check | Status | Evidence |
| --- | --- | --- |
| Clean-checkout Swift 6 debug/release build | Pass | Fresh `git archive` of candidate `af07b0c`: `make check`, universal `make release-dmg`, and the automatic mounted-artifact verifier pass; the Xcode 26.6 native Release build and analysis also pass without signing secrets; the checked-in native UI target compiles for testing in its privacy-isolated `/tmp` Derived Data path |
| Xcode Release analysis | Pass | `xcodebuild analyze` completes successfully for the native Release scheme with no analyzer findings. |
| Core/content/campaign | Pass | `make check`: one continuous default-loadout pointer campaign clears waves 1–99 with all 20 checkpoint transitions and zero retries on Rookie, Pilot, and Ace; independent-wave qualification also clears every wave and every boss phase. Unit coverage proves the no-hit wave bonus, damage suppression of that bonus, mid-block score discard, and checkpoint banking of score, weapon tier, and ordnance. Hostile shots have a tested eight-second deterministic lifetime, preventing missed homing fire from accumulating indefinitely; overflowing spawn schedules, drop weights, content scores, and runtime score awards are safely rejected or saturated. |
| Persistence integration | Pass | New, pause, death, retry, checkpoint, quit/resume, validated interrupted-write promotion, valid-pending recovery past simultaneous primary/backup corruption, damaged-primary preservation, backup reconstruction, malformed/read-only recovery, semantic and structural corruption rejection, designed-checkpoint enforcement, duplicate score-ID rejection, unknown-difficulty rejection, backup-only startup reconstruction, malformed-primary replacement without backup poisoning, completion-slot preservation, scores |
| Resource qualification | Pass | 26 approved ImageGen groups with prompts, source assets, taxonomy, and six-category review records; 128 runtime PNGs, seven compiled 1×/2× Retina atlases, 26 audio cues, 127.8 MB; enemy, mini-boss, and boss rendering metadata flows from validated content definitions |
| Snapshot qualification | Pass | Six SpriteKit HUD/tether/boss/accessibility/stress rasters plus native title, all six briefings, focus-loss pause, checkpoint, ending, settings, save notices, and 3840×1620 fullscreen attachments generated and visually inspected |
| 250-projectile simulation/presentation stress | Pass on Apple M4 development host | Clean-archive optimized run: 0.006 ms maximum simulation tick; 0.365 ms average, 0.440 ms p99, and 0.958 ms maximum SpriteKit synchronization update across 600 measured frames; M1-class hardware result remains required |
| Runtime footprint | Pass on Apple M4 development host | Native checkpoint fixture and ad-hoc-signed Release launch measured approximately 70 MB RSS, below the 500 MB target |
| Universal binary | Pass | 135 MB sealed app; `lipo` reports `x86_64 arm64`. Both arm64 and packaged x86_64 executables remain running after startup, with no loader or resource error output. |
| Runtime dependency and search-path audit | Pass | SwiftPM reports no external dependencies; `otool` reports only Apple system libraries/frameworks, `/usr/lib/swift`, and the bundle-local loader path. Packaging removes and rejects Xcode developer-directory `LC_RPATH` entries. |
| Local DMG construction/integrity | Pass | Ad-hoc-signed 127 MB UDZO image; `make release-verify` validates the app and DMG seals, hardened-runtime flag, macOS 14 target, both architectures, dependency/search paths, sub-300 MB size, image checksum, read-only mount, mounted-app seal, Applications link, install guide, and production background |
| Full XCTest/UI suite | Headless pass; native rerun pending unlocked GUI session | 63 SwiftPM tests pass (4 interaction journeys skipped in the headless runner by design), including exact no-hit scoring and checkpoint-banking rules, bounded missed homing shots, continuous AppKit mouse-move delivery, a real `GameModel` one-fixed-step mouse response, direct pointer tracking, last-active keyboard/mouse/controller handoff, profile persistence, disconnect prompting policy, modal gameplay-input gating, sparse binding repair, exclusive remapped pause controls, latched Game Controller Menu presses, relaunch window-size persistence, native 16:10 canvas fitting in a tall host, minimum-size HUD label containment, content-driven presentation metadata, overflow handling, and strict save validation. Hardware audio output is intentionally suppressed only inside XCTest bundles so locked/headless runs cannot fail on a missing Core Audio I/O cycle. The prior `856b6ff` candidate passed 5/5 native macOS UI tests with zero skips or failures; the current candidate rerun cannot activate any application while the macOS login session is locked, and the unchanged prior commit reproduces the same XCTest activation failure in that session. |
| Memory and concurrency sanitizers | Pass | All 63 Swift tests pass independently with AddressSanitizer and ThreadSanitizer, including score banking, projectile lifetime, continuous mouse input, last-active input handoff, persisted input profile, real app-level pointer response, canvas fitting, and HUD containment. AddressSanitizer also clears the continuous default-loadout and independent-wave campaigns on all three difficulties plus the complete persistence integration journey; no sanitizer findings were reported. |

## Manual matrix

| Scenario | Status | Notes |
| --- | --- | --- |
| First launch, disclaimer, and title | Pass on development host | Native SwiftUI window inspected through accessibility tree and screenshots; production opening artwork and all copy present |
| 960×600 and 1440×900 gameplay snapshots | Pass | Offscreen SpriteKit rasters inspected; all essential HUD state is readable, missiles and bombs occupy separately bounded minimum-size rows, and the combat layer is clipped to the arena. Native hosting coverage independently verifies that a tall window fits the 16:10 gameplay canvas without distortion or overflow. |
| Fullscreen Retina snapshots | Prior candidate pass; current rerun pending unlocked GUI session | Native UI test enters fullscreen, captures a 3840×1620 Xcode attachment, and returns to the remembered windowed frame; candidate `0da2aeb` additionally has unit coverage for persistence through relaunch and visible-screen fitting |
| Accessibility visual variants | Pass on development host | High-contrast/reduced-flash 960×600 gameplay raster inspected; native UI journey toggles both Settings controls and retains screenshot evidence |
| Retina atlases, ending card, and full Settings surface | Pass on development host | Native screenshots confirm atlas-backed gameplay, unlocked Pilot ending card, movement bindings on keyboard/gamepad, and explicit fullscreen selection |
| Full campaign without test hooks | Pending | Human qualification required |
| Keyboard and mouse campaign controls | Partial pass | Native UI journey verifies immediate mouse tracking/fire, right-click tether, keyboard missile/bomb consumption, simulation-tick input latching, pause/resume, menu keyboard navigation, and screenshot evidence. The gameplay window explicitly accepts continuous mouse-move events; the canvas requests focus only when gameplay becomes active or is clicked; modal overlays block background input; the stored simulation mutates in place without per-frame entity-array copies; audio levels update only when settings change; and frame snapshots no longer trigger whole-view SwiftUI updates. Unit coverage additionally drives pointer input through the real `GameModel` in one fixed step and verifies continuous AppKit delivery, direct placement, stale-pointer clearing, overlay input policy, and fully remapped pause behavior; full-campaign play remains the human check. |
| Extended-profile controller + disconnect/reconnect | Blocked | Pure input tests pass for analog stick magnitude, D-pad movement, arbitrary action remaps, alternate bindings, quick-tap latching (including Menu/Pause), persistence, exact legacy-default migration, and last-active-device handoff. A disconnect prompt is now eligible only while the controller is actually the last active device; keyboard or mouse takeover suppresses an unrelated later controller interruption and persists the correct profile. The physical-input profile captures Menu directly rather than relying on an unrelated extended-gamepad change; native UI checks the displayed stick/D-pad defaults. No controller is detected on the development host, so physical disconnect/reconnect validation still requires hardware. |
| Focus loss, sleep/wake, audio-device change | Focus loss automated pass; remaining partial | Native UI journey activates Finder and verifies the game pauses before resuming; interruption handling clears transient input, cancels delayed audio starts, and the engine rebuild preserves paused/playing intent across configuration and wake recovery. Sleep/wake and live device switching still require manual OS exercise. |
| M1-class 250-projectile stress | Blocked | M1-class or slower supported Mac required |
| Fresh/migrated/read-only/corrupt saves | Headless and native automated pass; disposable-account manual pending | Native launches verify backup restoration and notice, unchanged malformed primary, schema-1 rewrite to schema 2, and a read-only warning without disk mutation |
| Update install and clean-user quarantined DMG | Pending | Signed/notarized artifact required |

## Distribution

| Step | Status | Evidence |
| --- | --- | --- |
| Hardened runtime and bundle sealing | Pass locally | Credential-free packaging applies and verifies an ad-hoc app signature with `flags=0x10002(adhoc,runtime)`, an empty entitlement set, sealed resources, and a valid ad-hoc DMG signature; notarization preflight rejects this qualification signature before upload |
| Developer ID app signature | Blocked | `security find-identity -p codesigning` reports zero valid identities on this host |
| Signed DMG | Blocked | No Developer ID signing identity is installed |
| Notary submission and staple | Blocked | Apple credentials/profile not supplied |
| Gatekeeper assessment | Blocked | Requires notarized artifact |
| Trademark clearance | Blocked | External legal prerequisite |

Do not publish while any distribution row remains blocked or pending.
