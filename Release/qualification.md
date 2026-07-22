# Release qualification record

Version: 1.0.0 (build 1)

Unsigned release-candidate code commit: `f2e16f99d073ede0181f046be42d03ad449c8e16`
Unsigned DMG SHA-256: `7c1778fedade5f49c895a1f38c1d4b4ed4e24c3ec61e756b639d98dfe39a3e2b`

The checksum above identifies the locally verified unsigned candidate only. Developer ID signing and notarization alter the artifact; record the final public checksum after those steps.

## Automated checks

| Check | Status | Evidence |
| --- | --- | --- |
| Swift 6 debug/release build | Pass | `swift build`; `swift build -c release`; Xcode 26.6 native Release target |
| Core/content/campaign | Pass | `make check`: waves 1–99 on Rookie, Pilot, Ace; all boss phases |
| Persistence integration | Pass | New, pause, death, retry, checkpoint, quit/resume, malformed/read-only recovery, completion, scores |
| Resource qualification | Pass | 26 approved ImageGen groups, 128 source/runtime PNGs, seven compiled 1×/2× Retina atlases, 26 audio cues, 127.8 MB |
| SpriteKit snapshot qualification | Pass | HUD, boss, accessibility, 960×600, 1440×900, and 250-projectile rasters generated and visually inspected |
| 250-projectile simulation stress | Pass on Apple M4 development host | Optimized 600-tick run; M1-class hardware result remains required |
| Runtime footprint | Pass on Apple M4 development host | Native checkpoint fixture and unsigned Release launch measured approximately 70 MB RSS, below the 500 MB target |
| Universal binary | Pass | 134 MB app; `lipo` reports `x86_64 arm64` |
| Unsigned DMG construction/integrity | Pass | 127 MB UDZO image; `hdiutil verify` passed |
| Full XCTest/UI suite | Pass | `make xcode-test`: 24 SwiftPM tests (2 interaction journeys skipped in the headless runner by design), then 3/3 native macOS UI tests with zero skips or failures |

## Manual matrix

| Scenario | Status | Notes |
| --- | --- | --- |
| First launch, disclaimer, and title | Pass on development host | Native SwiftUI window inspected through accessibility tree and screenshots; production opening artwork and all copy present |
| 960×600 and 1440×900 gameplay snapshots | Pass | Offscreen SpriteKit rasters inspected; all essential HUD state readable and combat layer clipped to arena |
| Fullscreen Retina snapshots | Pass on development host | Native fullscreen transition produced a 3840×1620 Xcode attachment; layout and accessibility settings were visually inspected |
| Accessibility visual variants | Pass on development host | High-contrast/reduced-flash 960×600 gameplay raster inspected; native UI journey toggles both Settings controls and retains screenshot evidence |
| Retina atlases, ending card, and full Settings surface | Pass on development host | Native screenshots confirm atlas-backed gameplay, unlocked Pilot ending card, movement bindings on keyboard/gamepad, and explicit fullscreen selection |
| Full campaign without test hooks | Pending | Human qualification required |
| Keyboard and mouse campaign controls | Partial pass | Isolated live run confirmed keyboard movement and pause/resume; native UI journey verifies held mouse movement/fire, right-click tether, keyboard missile/bomb consumption, and screenshot evidence; full-campaign play remains the human check |
| Extended-profile controller + disconnect/reconnect | Blocked | No controller detected on the development host; physical Extended-profile controller required |
| Focus loss, sleep/wake, audio-device change | Partial pass | Native focus-loss pause and resume observed; sleep/wake and live audio-device switching still require manual hardware/OS exercise |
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
