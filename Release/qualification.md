# Release qualification record

Version: 1.0.0 (build 1)

Unsigned release-candidate code commit: `ccedb7304cba4c27186477ac404bc910f95e6def`
Unsigned DMG SHA-256: `6f12327b8dca295885ebf42b702b025509cca2b4d2173eec0b79a06b0363edf9`

The checksum above identifies the locally verified unsigned candidate only. Developer ID signing and notarization alter the artifact; record the final public checksum after those steps.

## Automated checks

| Check | Status | Evidence |
| --- | --- | --- |
| Clean-checkout Swift 6 debug/release build | Pass | Fresh `git archive` of candidate `ccedb73`: `make check` and the Xcode 26.6 native Release build pass without third-party dependencies or signing secrets; the checked-in native UI target uses a privacy-isolated `/tmp` Derived Data path |
| Core/content/campaign | Pass | `make check`: waves 1–99 on Rookie, Pilot, Ace; all boss phases |
| Persistence integration | Pass | New, pause, death, retry, checkpoint, quit/resume, malformed/read-only recovery, completion-slot preservation, scores |
| Resource qualification | Pass | 26 approved ImageGen groups with prompts, source assets, taxonomy, and six-category review records; 128 runtime PNGs, seven compiled 1×/2× Retina atlases, 26 audio cues, 127.8 MB |
| Snapshot qualification | Pass | Six SpriteKit HUD/tether/boss/accessibility/stress rasters plus native title, all six briefings, focus-loss pause, checkpoint, ending, settings, and 3840×1620 fullscreen attachments generated and visually inspected |
| 250-projectile simulation/presentation stress | Pass on Apple M4 development host | Clean optimized run: 0.197 ms maximum simulation tick; 0.548 ms average, 3.323 ms p99, and 11.020 ms maximum SpriteKit synchronization update across 600 measured frames; M1-class hardware result remains required |
| Runtime footprint | Pass on Apple M4 development host | Native checkpoint fixture and unsigned Release launch measured approximately 70 MB RSS, below the 500 MB target |
| Universal binary | Pass | 135 MB app; `lipo` reports `x86_64 arm64` |
| Unsigned DMG construction/integrity | Pass | 127 MB UDZO image; `hdiutil verify` passed |
| Full XCTest/UI suite | Pass | 33 SwiftPM tests (3 interaction journeys skipped in the headless runner by design), then 4/4 native macOS UI tests with zero skips or failures; native journeys verify menu hover/keyboard input, arrow-key movement, focus-loss pause, checkpoint freeze, and disconnect-prompt persistence |

## Manual matrix

| Scenario | Status | Notes |
| --- | --- | --- |
| First launch, disclaimer, and title | Pass on development host | Native SwiftUI window inspected through accessibility tree and screenshots; production opening artwork and all copy present |
| 960×600 and 1440×900 gameplay snapshots | Pass | Offscreen SpriteKit rasters inspected; all essential HUD state readable and combat layer clipped to arena |
| Fullscreen Retina snapshots | Pass on development host | Reproducible native UI test enters fullscreen, captures a 3840×1620 Xcode attachment, and returns to the remembered windowed frame; layout and accessibility settings were visually inspected |
| Accessibility visual variants | Pass on development host | High-contrast/reduced-flash 960×600 gameplay raster inspected; native UI journey toggles both Settings controls and retains screenshot evidence |
| Retina atlases, ending card, and full Settings surface | Pass on development host | Native screenshots confirm atlas-backed gameplay, unlocked Pilot ending card, movement bindings on keyboard/gamepad, and explicit fullscreen selection |
| Full campaign without test hooks | Pending | Human qualification required |
| Keyboard and mouse campaign controls | Partial pass | Native UI journey verifies immediate mouse tracking/fire, right-click tether, keyboard missile/bomb consumption, simulation-tick input latching, pause/resume, menu keyboard navigation, and screenshot evidence; full-campaign play remains the human check |
| Extended-profile controller + disconnect/reconnect | Blocked | No controller detected on the development host; physical Extended-profile controller required |
| Focus loss, sleep/wake, audio-device change | Focus loss automated pass; remaining partial | Native UI journey activates Finder and verifies the game pauses before resuming; interruption handling clears transient input and the audio engine observes configuration/wake recovery. Sleep/wake and live device switching still require manual OS exercise |
| M1-class 250-projectile stress | Blocked | M1-class or slower supported Mac required |
| Fresh/migrated/read-only/corrupt saves | Automated pass; manual pending | Headless integration passes |
| Update install and clean-user quarantined DMG | Pending | Signed/notarized artifact required |

## Distribution

| Step | Status | Evidence |
| --- | --- | --- |
| Developer ID app signature/hardened runtime | Blocked | `security find-identity -p codesigning` reports zero valid identities on this host |
| Signed DMG | Blocked | No Developer ID signing identity is installed |
| Notary submission and staple | Blocked | Apple credentials/profile not supplied |
| Gatekeeper assessment | Blocked | Requires notarized artifact |
| Trademark clearance | Blocked | External legal prerequisite |

Do not publish while any distribution row remains blocked or pending.
