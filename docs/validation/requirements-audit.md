# Gates 0–4 requirement audit

Date: 2026-07-24

This is the requirement-by-requirement trace for the approved product specification, technical design, art/content plan, and delivery plan. `Pass` means the repository contains implementation plus deterministic or inspected evidence. `Pass locally` means the credential-free artifact is qualified but is not public-release ready. `External` identifies evidence that cannot be completed on the current host or without release inputs. The qualified commit and artifact checksum remain recorded in `Release/qualification.md`.

## Product, scope, and player experience

| Requirement | Status | Implementation and evidence |
| --- | --- | --- |
| Original offline single-player spiritual successor; no copied Galactix expression | Pass | Original fiction, names, code, UI, audio, and 26 reviewed ImageGen groups; resource and release validators reject prohibited legacy filenames and require complete reviewed provenance. No network framework, entitlement, service, telemetry, commerce, or third-party runtime dependency is present. |
| Native macOS 14+ universal app | Pass locally | SwiftUI/AppKit/SpriteKit app; packaging and `make release-verify` require macOS 14 metadata and both arm64/x86_64 slices. Developer ID distribution remains external. |
| Fixed 16:10 arena with side-console HUD | Pass | `Arena` is 1440×900 and the gameplay canvas uses aspect-fit letterboxing. Full-height bounded panels use the left rail for vessel condition, primary tier, tether state, and checkpoint-risk accounting, and the right for sector progress, threat, score, trajectory-aware hostile fire, combo, and ordnance. Presentation tests cover dynamic rail state, 960×600, 1440×900, tall-window fitting, HUD containment, and Retina fullscreen fixtures. |
| Five-wave session cadence, wave-49 mid boss, wave-99 final boss | Pass | JSON content, checkpoint rules, and content validation enforce the designed phase-one/phase-two cadence and exact boss identities. Continuous and independent-wave campaign checks reach all transitions. |
| Install, complete, resume, understand the tether, and encounter no placeholder content | Pass locally / external install | Title-to-ending routes, checkpoint recovery, and exact bundle-content verification pass. The wave-one movement/fire/tether tutorial freezes combat at tick zero while prompts are read, identifies the current keyboard, pointer, or gamepad route from live bindings, survives interruption/resume, then delivers the final tether action into the unchanged authored wave. Signed/quarantined clean-account installation remains external. |
| Working title release clearance | External | Final trademark clearance for “Tetherstrike” is still required before publication. |

## Gameplay rules

| Requirement | Status | Implementation and evidence |
| --- | --- | --- |
| Horizontal-only movement clamped to the combat arena | Pass | Core keyboard/axis and direct pointer paths clamp to ship-safe arena bounds; unit and app-model tests cover both. |
| 100 shield; two-second latest-hit delay; 12 points/second regeneration | Pass | Integer-tick implementation and exact boundary/restart tests. |
| 0.5-second accepted-hit damage gate | Pass | Thirty-tick gate and overlapping-volley regression prevent multiple tier loss. |
| Zero shield destroys and restores the block checkpoint | Pass | Destruction/retry integration plus clean checkpoint reconstruction test; retry now resets tick, IDs, input edges, pause state, RNG, scratch state, score, and loadout to the same state as a fresh checkpoint launch. |
| Hits degrade one tier above base and never below base | Pass | Direct tier/base-tier tests. |
| Unlimited four-tier primary fire | Pass | Single/twin/triple/quad projectile patterns and fire cadence are implemented and exercised. The existing tiered fire event drives one brief muzzle trace per authoritative barrel offset; deterministic presentation coverage verifies exact counts/geometry, arena containment, active removal actions, high contrast, and reduced-flash dimming. |
| Inventory missiles seek a valid target | Pass | Edge consumption, no-target preservation, nearest-target selection, and steering tests. |
| Bomb clears hostile shots, destroys ordinary enemies, and damages bosses/mini-bosses | Pass | Owner filtering and ordinary/mini-boss/boss damage contracts are deterministic. |
| Four pickup types | Pass | Weighted deterministic drops cover weapon, missile, bomb, and shield; application and inventory caps are tested. |
| Straight moving tether; first pickup only; max-length retract; non-combat | Pass | Core geometry covers movement while deployed, first capture, delayed pickup application, maximum length, no enemy damage, and no projectile blocking. Tether snapshot verifies presentation. |
| Pickups rise and expire at the top | Pass | Core update/expiry regression. |
| Data-defined score, combo, capture/no-hit bonuses, and difficulty multiplier | Pass | Enemy/boss score metadata, combo carry/reset, pickup bonus, no-hit bonus, damage suppression, and all multipliers have exact tests. Overflow saturates safely. |
| Persist only banked checkpoint score | Pass | Death/quit discard unbanked score; checkpoints bank score and loadout; save integration verifies relaunch. |
| Hostile shots cannot accumulate indefinitely | Pass | Deterministic eight-second lifetime test and zero-retry continuous campaigns. |
| Hostile-fire pressure is actionable without arena clutter | Pass | An allocation-free presentation pass combines exact hostile-shot count with closest-approach time and collision-corridor distance to produce `✓ CLEAR`, `◇ TRACKING`, `△ CLOSING`, or `! DODGE`. Three gauge pips and escalation-only mission-rail feedback remain contained at 960×600; friendly shots and wide near misses cannot trigger false pressure. |

## Campaign and progression

| Requirement | Status | Implementation and evidence |
| --- | --- | --- |
| 99 continuous authored waves in six specified sectors | Pass | Content validator requires exactly 1…99 and sector mapping; all references, bounds, finite schedules, and clear conditions pass. |
| Briefings at 1, 17, 33, 50, 67, and 84 | Pass | Six illustrated cards and connected transition logic; controller route and native fixtures cover entry/exit. |
| Direct/spread/homing/mixed/mini-boss pressure cadence | Pass | Every declared pattern, formation, path, and enemy is referenced; campaign checks exercise each. |
| Eight standard families, three rotating mini-boss families, two multi-phase bosses | Pass | Exact family counts, unique presentation IDs, runtime variants, and boss phase traversal are validated. Sector use changes family silhouettes, patterns, paths, formations, and timing rather than recoloring one enemy. |
| Autosave at designed blocks and immediately after wave 49 | Pass | Checkpoint placement is content-validated; integration and continuous campaign evidence cover all 20 transitions. |
| Checkpoint fields: next wave, seed, score, tier, missiles, bombs | Pass | Codable `Checkpoint`, semantic bounds, atomic persistence, retry and resume coverage. |
| Destruction and mid-block quit restore block start | Pass | Core/app/save integration covers both, including exact deterministic reconstruction. |
| Wave 99 records score/completion and unlocks per-difficulty ending card; no NG+ | Pass | Completion flow, top-ten record, flags, completed-slot preservation, ending, and Scores card are connected and tested. The minimum-size ending exposes the mission result, completed difficulty, and labeled nine-digit final score; its completion-only transition replaces the redundant arena explosion. |
| Rookie/Pilot/Ace exact modifiers with identical content | Pass | Exact 85/75/0.75, 100/100/1.0, and 120/125/1.5 contracts; all three run the same JSON campaign and clear continuously with zero retries. |

## Controls, screens, settings, and accessibility

| Requirement | Status | Implementation and evidence |
| --- | --- | --- |
| Default keyboard/mouse/controller mapping | Pass in automation | A/D + arrows, pointer, Space/left click, Shift/right click, X, C, Escape, stick/D-pad, A/X/Y/B/Menu are normalized and covered. Physical controller exercise is external. |
| Every gameplay action is remappable | Pass | Primary/alternate keyboard and gamepad binding surfaces cover all `GameAction` cases; persistence, legacy migration, sparse recovery, and arbitrary remaps have tests. Tutorial command policy reads those same current primary/alternate bindings instead of restating defaults. |
| Pause and prompt when the active controller disconnects | Pass in automation / external hardware | Last-active-device arbitration and disconnect prompt route are tested; physical disconnect/reconnect remains external. |
| Pointer maps directly without capture | Pass | Continuous AppKit tracking plus live per-frame cursor sampling, arena mapping, one-step response, and stale-pointer ownership tests. |
| Menu stick/D-pad selection, A confirm, B cancel, visible highlight | Pass | Edge-latched navigation and complete controller-only campaign-critical screen traversal. |
| Menu-handled A/B cannot leak into gameplay; unhandled gameplay input remains live | Pass | Source-specific suppression persists until physical release. Transition clearing now applies the same release boundary to held/repeated controller, keyboard, and mouse state while preserving legitimate quick-tap latching. |
| Disclaimer/reduced-flashing reminder and complete title menu | Pass | Disclaimer, Continue, New Campaign, Scores, Settings, Credits, Quit and legal copy are present; keyboard, pointer, and controller selection routes are covered. |
| Difficulty, tutorial, briefings, HUD, pause, checkpoint, game over, ending, credits | Pass | All screens and overlays share an authored backdrop, heading, console, telemetry, action, and status-light system. Thirty deterministic SwiftUI captures cover every major journey state, including isolated 960×600 renders of all six tactical briefing plates, plus 1440×900 title, Pause, and Game Over evidence; sixteen SpriteKit captures include dedicated minimum-size inbound-fire, primary, ordnance, reduced-flash enemy/player destruction, shield-recharge, tether-capture, pickup-application, and boss-phase feedback frames. A returning-title capture verifies Continue focus, six-command containment, and difficulty/wave resume context; 1440×900 difficulty and score captures extend responsive opening evidence. Dedicated 960×600 and 1440×900 Settings captures verify the arrow-marked binding-deck route does not cover controls. Dedicated 960×600 and 1440×900 credits captures verify the structured production record, provenance, originality notice, and responsive containment. The ending captures prove the result/score overlay is unclipped at 960×600 and the transition has a deliberate mid-sweep frame. Checkpoint and game-over captures prove contained text-and-symbol outcome traces; the game-over fixture retains wave 04 and distinguishes `BANKED 000100000` from `DISCARDED 000047500`. Controller tests cover routes, modal input isolation, and non-overlapping screen transitions. Primary actions use consistent confirmation audio. Tutorial pacing retains its twenty-second no-advance and interruption-restoration regressions. |
| Interruption decisions remain readable without color | Pass | Pause, checkpoint, controller-disconnected, and game-over metrics use distinct role symbols plus text, larger white values, semantic bezels, and bounded leading rails for navigation, vessel, loadout, ordnance, protected/exposed score, route, unavailable, and ready states. Deterministic role coverage and inspected 960×600/1440×900 captures verify hierarchy, containment, and responsive balance without duplicating gameplay HUD information. |
| Native settings controls remain readable on the dark command surface | Pass | The root interface explicitly supplies a dark control environment, so bridged macOS toggles, sliders, and keyboard/gamepad pickers render coherent chrome and light selected values. The disconnected-controller state pairs an alert symbol with explicit amber text and independently readable fallback guidance. Refreshed 960×600/1440×900 captures were inspected, and a deterministic minimum-size raster test enforces readable luminance in both binding readouts. |
| Tutorial instructions remain accurate after remapping and device handoff | Pass | The 960×600 move frame names the keyboard route and both current directional pairs; fire/tether frames show pointer-plus-key guidance after live pointer takeover; a dedicated 1440×900 frame verifies larger-window balance. Pure policy tests cover custom keyboard/gamepad primaries and alternates, and the preceding native journey asserted keyboard movement/fire followed by pointer tether copy. Current host automation timed out before launch. The screenshot helper forces 1× pixel allocation so Retina host state cannot invalidate named dimensions. |
| Pause preserves actionable sortie risk | Pass | The minimum-size Pause frame retains wave, shield, primary, ordnance, banked score, and exposed score, and now adds `RELAY W06 / 2 WAVES` from the same core checkpoint schedule as the gameplay ledger. Deterministic policy coverage includes no-exposure, ordinary countdown, banks-on-clear, final-score-pending, and final-secured states. |
| Top ten separated by difficulty | Pass | `SaveData.record` sorts/truncates independently; UI picker and completion card are present. |
| High contrast, reduced flashing, shake 0–100% | Pass | Presentation settings clamp malformed values; snapshots and effects paths cover variants. High contrast uses white-first primary/missile/bomb/tether-lock silhouettes, pickup-application text, and major-announcement outlines; reduced flashing retains exact shield-loss and actual primary-tier-transition text without authoritative weapon-label scaling, shortens and dims emitter traces, removes ordnance/impact glow, retains explicit shield-recharge text and its bounded rail-edge cue while omitting extra status/meter animation, preserves tether pickup identity and exact lock position while removing additive blending and tether-label pulsing, preserves exact pickup outcome text and the owning-rail edge cue while omitting authoritative-label scaling, replaces player-destruction frame cycling with one subdued alpha silhouette while lowering shake/edge response and omitting offline-label scale, replaces major-announcement scale/translation with a shorter static hold/fade, lowers and bounds the bomb ring, cuts repeated impact and explosion particle counts/travel, and switches blast textures away from additive rendering. Campaign completion uses a distinct 420 ms bounded signal sweep normally and a 140 ms dark fade with no bright moving band under reduced presentation. The shared non-gameplay scanner sweep stops and the screen wash becomes shorter/dimmer under either in-game reduced flashing or macOS Reduce Motion; gameplay and deterministic capture also disable the ambient motion. Essential projectile ownership uses distinct textures/shapes. |
| Accepted-hit consequence feedback | Pass | The minimum-size reduced-flash fixture pairs exact shield loss and actual primary-tier degradation in the vessel rail with `CHAIN ×6 LOST` replacing the telemetry status row. Deterministic coverage verifies base-tier/inactive/fatal silence, left/right console containment, bounded timing/opacity, omitted authoritative-label scale, and no arena duplication. |
| Independent master/music/effects volume | Pass | Separate mixer buses, immediate settings callback, persistence, and exact mixer-level tests. |
| Windowed/fullscreen and remembered size | Pass in deterministic automation / current native replay pending | Persisted fullscreen/size, visible-screen fitting, 960×600 minimum, and aspect-fit behavior pass. The preceding candidate entered fullscreen, verified expansion, and captured the 3840×1620 frame before locked-Space coordinates blocked exit; current host automation timed out before launch. |
| Essential state conveyed beyond color | Pass | Shield uses a meter, number, explicit nominal/damaged/critical/offline/recharging symbol-text, a transient exact `SHIELD -N` accepted-damage trace, and rail-owned recharge transition feedback with no duplicate arena copy; an accepted hit that actually degrades the weapon simultaneously states `PRIMARY Tn → Tn-1` in the primary array, while base-tier hits remain quiet; tether uses text plus a travel gauge, explicit `LOCKED` state, and transient `SALVAGE  TYPE` identity beside a spatial claw-head flare; pickup application names the affected system and exact gain or cap state in its owning rail; wave clear and boss phase changes use distinct `✓`/`◇` symbols, titles, and outcome subtitles, while the persistent boss health stack retains explicit `PHASE N` text; threat and ordnance use numbers/labels plus pips; hostile fire uses exact count, `✓ / ◇ / △ / !` pressure states, and a three-stage gauge; checkpoint exposure includes the wave distance to relay, explicit banking-on-clear copy, and a distinct final-score state; sector progress, combo state, and each score/chain celebration are textual. Checkpoint persistence and game-over recovery each use an ordered three-step text-and-symbol trace, with the lost wave retained after destruction. Projectiles and pickups retain distinct artwork and silhouettes. Minimum-size containment and accessibility snapshots pass. |
| Non-goals remain excluded | Pass | No multiplayer, online services, Game Center, cloud, telemetry, IAP, DLC, editor, App Store path, voice-over, branching narrative, alternate ship, roguelite, or procedural campaign feature is present. |

## Architecture, data, simulation, and rendering

| Requirement | Status | Implementation and evidence |
| --- | --- | --- |
| Swift 6 native three-layer architecture | Pass | `TetherstrikeCore` has no UI/audio imports; presentation and app responsibilities match the design. `TetherstrikeAppSupport` is limited to testable app-owned file I/O. |
| Fixed 60 Hz deterministic simulation and seeded RNG | Pass | Integer ticks, bounded real-time accumulator, finite input/time sanitization, seeded drop/campaign checks, and display-rate equality test. |
| Snapshot/event data flow; presentation never mutates rules | Pass | Immutable snapshots and one-shot events drive SpriteKit; Core owns all collisions and progression. |
| Menu command edge latching isolated from gameplay | Pass | Independent menu state and per-source until-release suppression. |
| Core data contracts and `Sendable` boundaries | Pass | Difficulty/actions/input/content/snapshot/checkpoint/save contracts are typed and Swift 6 strict-concurrency/sanitizer builds pass. AVAudioEngine and controller framework notifications explicitly enter `MainActor` from their delivery queues before accessing isolated state. |
| Version-controlled JSON and recoverable load failure | Pass | Three bundled documents; load/validation errors become a dismissible app content notice. |
| Unique IDs, complete references, safe bounds, finite schedules, boss/checkpoint rules | Pass | Validator now reports duplicate enemy/boss identifiers instead of allowing `Dictionary` construction to trap, rejects non-finite numeric bounds, overflow-checks schedule/drop arithmetic, and retains all prior campaign-reference checks. |
| Stable collision order and simple circle/AABB primitives | Pass | Monotonic entity IDs preserve array order; collision tests cover stable first-hit behavior and exact AABB edges. |
| Fixed hostile lifetime and no silently dropped gameplay entities | Pass | Eight-second expiry is authoritative; stress validation asserts all 250 injected projectiles survive normal ticks. |
| Aspect-fit 1440×900, 960×600 minimum, Retina atlases, next-sector preload | Pass | Scene/window contracts, seven 1×/2× atlases, sector preload calls, tall-window fit, and snapshot/resource checks. |
| Fixed-step interpolation | Pass | Player, enemies, projectiles, pickups, and tether interpolate with finite/clamped alpha; background/HUD use current authoritative state. |
| Reduced-flash replacement behavior | Pass | White hit-frame flash becomes an opacity pulse; shake is independently adjustable. |
| Bounded presentation pools and steady simulation storage | Pass | Sprite-node pools are capped; collision/removal scratch buffers retain capacity, projectile targeting avoids a per-tick dictionary, and ID-ordered snapshots avoid per-frame sorting. Stress timing and memory checks enforce the outcome. |

## Persistence, lifecycle, audio, and integrity

| Requirement | Status | Implementation and evidence |
| --- | --- | --- |
| Versioned atomic JSON in Application Support | Pass | Sibling pending write, synchronize, semantic re-decode, atomic replacement, and version migration. |
| Settings in UserDefaults; saves/scores separate | Pass | Independent storage domains and recovery-isolation test. |
| Last valid backup and malformed-primary recovery | Pass | Non-destructive backup staging, corruption preservation, interrupted-write recovery, backup-only reconstruction, and read-only fallback checks. |
| Strict save semantics | Pass | Designed checkpoint, inventory, score, completion, unique score ID, known difficulty, future schema, and now known input-profile validation. |
| Last-used input profile persists and restores | Pass | Save writes actual active profile; launch restores keyboard/mouse or an available controller profile, with corruption rejected. |
| No mid-block simulation persistence | Pass | Quit policy writes only the simulation checkpoint. |
| Music/effects preload/stream and bounded effects voices | Pass | 16-player effects pool, preloaded short buffers, scheduled looping music files, and 26-cue resource validation. |
| Focus/user pause and audio-device recovery | Pass in automation / partial physical | Focus loss pauses music on every screen; non-gameplay music resumes on activation, while interrupted gameplay stays paused until explicit resume. Engine recovery preserves intent and avoids duplicate/delayed starts. A packaged hardware-output run exposed and then verified the fix for an off-main AVAudioEngine configuration callback; detached-executor regressions cover audio and controller notifications. Live device switching remains manual. |
| Sleep/wake safety | Pass in automation / partial physical | Sleep pauses, suppresses held inputs until release, resets the scene clock, recovers output, and never auto-resumes gameplay. Physical sleep remains manual. |

## Performance and packaging

| Requirement | Status | Implementation and evidence |
| --- | --- | --- |
| 60 Hz at 1440×900 | Pass on Apple M4 / external M1 | Optimized presentation stress enforces <16.67 ms average and <33 ms p99. M1-class-or-slower qualification remains external. |
| 250 projectiles, no simulation tick above 33 ms | Pass on Apple M4 / external M1 | `TetherstrikeCoreChecks` measures every stress tick and rejects any maximum ≥33 ms. |
| Steady-state memory below 500 MB | Pass on Apple M4 | Snapshot checker measures resident memory while the live 250-projectile SpriteKit scene is rendering and rejects ≥500 MB. Release qualification also retains native app RSS evidence. |
| App below 300 MB | Pass locally | Release verifier rejects a bundle at or above 300 MB. |
| No third-party runtime dependencies or unsafe search paths | Pass | Package manifest and `otool`/`LC_RPATH` verification. |
| Hardened runtime, minimum entitlements, universal archive | Pass locally | Ad-hoc qualification artifact has runtime flag, empty entitlements, two slices, sealed resources, and exactly one executable. |
| Exact production resources and closed DMG payload | Pass locally | Byte comparison covers art, audio, icon, atlases, and campaign JSON; mounted DMG contains only app, Applications link, install guide, and background. Mutation fixtures are rejected. |
| Developer ID app/DMG signing, notary, staple, Gatekeeper | External | Scripts and preflight exist; credentials and accepted notary result are absent. Ad-hoc artifact is deliberately rejected for notarization. |
| Quarantined clean-account install/update | External | Requires the final signed/notarized downloadable artifact and disposable user account. |

## Gate exits and definition of done

| Gate | Status | Remaining evidence |
| --- | --- | --- |
| Gate 0 — readiness | Pass | Native build/target/toolchain/dependency/signing-placeholder requirements are present. |
| Gate 1 — vertical slice | Pass in automation | Waves 1–5, combat, inputs, checkpoint/relaunch, HUD, safely frozen interactive tutorial, and stress route pass. Physical gamepad play is included in the external controller matrix. |
| Gate 2 — complete systems | Pass | 99-wave validation, deterministic reachability, all boss phases, save migration/recovery, scores, remapping, disconnect, and ending. |
| Gate 3 — content and polish | Pass locally | Production art/audio/UI/accessibility and all-difficulty campaign reachability pass; manual campaign remains Gate 4 evidence. |
| Gate 4 — automated/local artifact | Partial | Normal/ASan/TSan 122-test suites, AddressSanitizer campaign/integration checks, `make check`, 46 refreshed presentation captures, Xcode build/analyze, clean archive, release DMG, mounted verification, and direct arm64/x86_64 slice launches were rerun for candidate `be1a8c8`. Both full and focused current-candidate native UI attempts timed out enabling macOS automation before launch; direct Computer Use also stopped at the locked-Mac boundary without bypass. The preceding candidate’s partial native run remains the nearest interaction evidence. Replay all five contracts when host automation is available and the session is unlocked. |
| Gate 4 — manual/external | External | Manual no-hook campaign; physical Extended-profile controller; physical lifecycle/audio exercises; M1-class performance; signed/notarized/quarantined installation; trademark clearance. |
| Public definition of done | Not yet met | Do not publish while any external row above remains pending or blocked. |
