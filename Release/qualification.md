# Release qualification record

Version: 1.0.0 (build 1)

## Automated checks

| Check | Status | Evidence |
| --- | --- | --- |
| Swift 6 debug/release build | Pass | `swift build`; `swift build -c release` |
| Core/content/campaign | Pass | `make check`: waves 1–99 on Rookie, Pilot, Ace; all boss phases |
| Persistence integration | Pass | New, pause, death, retry, checkpoint, quit/resume, malformed/read-only recovery, completion, scores |
| Resource qualification | Pass | 26 approved ImageGen groups, 128 PNGs, 26 audio cues, 86.5 MB |
| SpriteKit snapshot qualification | Pass | HUD, boss, accessibility, 960×600, 1440×900, and 250-projectile rasters generated and visually inspected |
| 250-projectile simulation stress | Pass on Apple M4 development host | Optimized 600-tick run; M1-class hardware result remains required |
| Universal binary | Pass | 93 MB app; `lipo` reports `x86_64 arm64` |
| Unsigned DMG construction/integrity | Pass | 85 MB UDZO image; `hdiutil verify` passed |
| Full XCTest/UI suite | Blocked | Full Xcode is not installed/selected on this host |

## Manual matrix

| Scenario | Status | Notes |
| --- | --- | --- |
| First launch, disclaimer, and title | Pass on development host | Native SwiftUI window inspected through accessibility tree and screenshots; production opening artwork and all copy present |
| 960×600 and 1440×900 gameplay snapshots | Pass | Offscreen SpriteKit rasters inspected; all essential HUD state readable and combat layer clipped to arena |
| Fullscreen Retina snapshots | Pending | Full-Xcode UI runner/manual pass required |
| Accessibility visual variants | Partial pass | High-contrast/reduced-flash 960×600 gameplay raster inspected; live Settings interaction remains pending |
| Full campaign without test hooks | Pending | Human qualification required |
| Keyboard and mouse campaign controls | Pending | Human qualification required |
| Extended-profile controller + disconnect/reconnect | Blocked | Physical controller required |
| Focus loss, sleep/wake, audio-device change | Pending | Manual hardware/OS exercise required |
| M1-class 250-projectile stress | Blocked | M1-class or slower supported Mac required |
| Fresh/migrated/read-only/corrupt saves | Automated pass; manual pending | Headless integration passes |
| Update install and clean-user quarantined DMG | Pending | Signed/notarized artifact required |

## Distribution

| Step | Status | Evidence |
| --- | --- | --- |
| Developer ID app signature/hardened runtime | Blocked | Signing identity not supplied |
| Signed DMG | Blocked | Signing identity not supplied |
| Notary submission and staple | Blocked | Apple credentials/profile not supplied |
| Gatekeeper assessment | Blocked | Requires notarized artifact |
| Trademark clearance | Blocked | External legal prerequisite |

Do not publish while any distribution row remains blocked or pending.
