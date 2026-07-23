# Product specification

## Product goal

Create a polished native macOS arcade shooter that captures the risk/reward rhythm of Galactix's claw mechanic while presenting wholly original fiction, ships, enemies, audiovisuals, and interface design.

Success means a player can install the signed app, complete all 99 waves using keyboard/mouse or a gamepad, resume from persistent checkpoints, understand the claw within the opening tutorial, and finish the campaign without encountering unfinished content or placeholder assets.

## Player experience

- Working title: **Tetherstrike**, pending release-stage trademark clearance.
- Audience: players who enjoy compact score-driven shooters, retro mechanics, and modern presentation.
- Mode: offline single-player only.
- Presentation: fixed 16:10 playfield with a central combat arena and integrated side-console HUD.
- Session shape: five-wave blocks suited to short play sessions, building toward a mid-campaign boss at wave 49 and final boss at wave 99.

## Core loop

1. Move left and right along the lower combat lane.
2. Destroy formations and diving attackers with unlimited primary fire, limited missiles, and limited bombs.
3. Dodge projectiles while preserving the regenerating shield and accumulated weapon tier.
4. Position beneath upward-floating drops and deploy the claw to retrieve them before they leave the screen.
5. Clear the current wave, bank progress at block checkpoints, and continue through increasingly demanding patterns.

## Player systems

### Movement and damage

- Movement is horizontal only and clamped to the central combat arena.
- The ship begins with a 100-point shield. Recharging starts two seconds after the latest hit at 12 points per second.
- An accepted hit opens a 0.5-second damage gate so overlapping bullets from one volley cannot remove multiple weapon tiers in the same instant.
- Reaching zero shield destroys the ship and restarts the current checkpoint block.
- Any hit removes one primary-weapon tier above the base tier. Hits at the base tier only damage the shield.

### Weapons

- Primary fire has unlimited ammunition and four cumulative tiers: single, twin, triple, and quad shot.
- Missiles consume one inventory unit, seek a valid target, and deal concentrated damage.
- Bombs consume one inventory unit, clear hostile projectiles, destroy ordinary enemies, and damage bosses and mini-bosses.
- Pickups provide one weapon tier, missile stock, bomb stock, or shield restoration.

### Claw

- Pressing the claw action starts a straight vertical extension from the player's current horizontal position.
- The player can continue moving while the claw is active.
- The claw retracts after capturing the first pickup or reaching maximum length; it does not damage enemies or block projectiles.
- Pickups travel upward and disappear at the top of the arena, making collection an intentional positioning risk.

### Score

- Enemies and bosses have data-defined base values.
- Consecutive kills build a combo; taking damage or restarting a block resets it.
- Claw captures and no-hit wave clears award bonuses.
- The selected difficulty multiplier is applied to the final awarded value.
- Only banked checkpoint score is persisted. Score earned after the last checkpoint is discarded on death or quitting, preventing replay farming.

## Campaign structure

| Sector | Waves | Purpose |
| --- | ---: | --- |
| Frontier Alarm | 1–16 | Tutorialized formations and direct fire |
| Shattered Relay | 17–32 | Spread patterns, chargers, and faster drops |
| Umbra Gate | 33–49 | Homing pressure and the mid-campaign boss |
| Enemy Interior | 50–66 | Upgraded enemy bodies and mixed formations |
| Furnace Reach | 67–83 | Area denial, escorts, and dense crossfire |
| Last Vector | 84–99 | Mastery tests and the final multi-phase boss |

- Show a skippable opening briefing and concise illustrated briefings at waves 1, 17, 33, 50, 67, and 84.
- Phase one uses blocks 1–5 through 41–45, followed by the boss lead-in at 46–49.
- Phase two resets the cadence with blocks 50–54 through 95–99.
- Ordinary five-wave blocks progress through direct fire, spread fire, homing fire, mixed formation, and mini-boss pressure. Wave 49 replaces the ordinary block ending with the mid-campaign boss; wave 99 replaces it with the final boss.
- Content consists of eight standard enemy families, three rotating mini-boss families, and two major multi-phase bosses. Sector variants change silhouettes, weapons, formations, and timing rather than only recoloring enemies.

## Progression and difficulty

- Autosave at the end of each designed block and immediately after wave 49.
- A checkpoint stores the next wave, banked score, weapon tier, missile and bomb inventory, and deterministic campaign seed.
- On destruction, restore the block-start checkpoint loadout and banked score. On quitting mid-block, resume from the same checkpoint.
- Completing wave 99 records the score, marks the difficulty complete, and unlocks its ending card; it does not add a separate New Game Plus mode.

| Difficulty | Projectile speed | Damage | Score multiplier |
| --- | ---: | ---: | ---: |
| Rookie | 85% | 75% | 0.75× |
| Pilot | 100% | 100% | 1.00× |
| Ace | 120% | 125% | 1.50× |

All difficulties use identical waves, bosses, story content, and drops.

## Controls

| Action | Keyboard | Mouse + keyboard | Extended gamepad |
| --- | --- | --- | --- |
| Move | A/D or arrows | Pointer horizontal position | Left stick or D-pad |
| Primary fire | Space | Left button | A |
| Claw | Shift | Right button | X |
| Missile | X | X | Y |
| Bomb | C | C | B |
| Pause | Escape | Escape | Menu |

- All gameplay actions are remappable.
- The game pauses and prompts when the active controller disconnects.
- Mouse input maps directly to the pointer's clamped horizontal position in the combat arena and does not require pointer capture.
- In menus and overlays, the left stick or D-pad moves the visible selection, A confirms, and B cancels or returns. A/B edges handled by a menu are consumed until release so they cannot also trigger gameplay actions after a transition; unhandled gameplay input remains active.

## Screens and presentation

- Opening disclaimer and reduced-flashing reminder. The first-run surface presents reduced flash, adjustable shake, and high-contrast projectiles as separate text-and-symbol safety instruments, identifies their Settings routes, and contains a shield-marked originality/offline notice with readable legal copy at 960×600 and larger 16:10 sizes; none of these meanings may depend on accent color alone.
- Title screen: Continue, New Campaign, Scores, Settings, Credits, Quit.
- When an unfinished checkpoint exists, Continue is the initial title selection and the title telemetry names its difficulty and next wave; New Campaign must not retain default focus in this returning-player state.
- Title-menu pills visibly highlight on pointer hover or keyboard selection; Up/Down (and Left/Right) move selection, while Return or Space confirms it.
- Difficulty selection and a concise interactive wave-one tutorial. Wave-one combat remains frozen while the player reads and acknowledges the movement, fire, and tether prompts, then begins from its authored initial state when the systems check completes. Each prompt identifies the active keyboard, pointer, or gamepad route and resolves its command copy from the current primary/alternate bindings; pointer guidance names its click action plus the live keyboard fallback instead of listing stale defaults or every possible device.
- Tutorial progress remains visible as explicit completed, active, and queued stages. Pause retains compact live sortie telemetry for informed resume/settings/exit decisions, including banked/exposed score and a core-schedule-derived next-relay status that distinguishes safe, exposed, banking-on-clear, and final-score states. Pause, checkpoint, controller interruption, and game over use one semantic metric-instrument grammar: every value has a text label and role-specific symbol, while a bounded accent rail and stronger value hierarchy distinguish protected, exposed, route, ready, unavailable, vessel, loadout, and ordnance state without relying on color. Controller interruption distinguishes the unavailable device from ready fallback inputs in text and symbols. Tutorial and interruption cards preserve their authored 960×600 footprint at minimum size, then scale proportionally to a bounded 125% maximum as both window dimensions grow so their hierarchy remains deliberate without overwhelming the underlying arena.
- Sector briefing, gameplay HUD, pause overlay, checkpoint summary, game-over/retry prompt, ending, and credits.
- Checkpoint and game-over summaries must express their outcome sequence with text and symbols as well as accent color: block clear/persistence/next-node readiness after banking, and vessel loss/bank preservation/retry readiness after destruction. Game over retains the lost wave with banked score and an explicitly labeled `DISCARDED` amount; it must not describe already-lost exposure as still `AT RISK`.
- Each sector briefing treats its illustration as a tactical sensor surface, with a restrained scan grid, vector-lock reticle, numbered node, acquisition state, scan sequence, and sector code contained inside the image plate at 960×600. This telemetry is contextual, non-interactive, and must not obscure the illustration or duplicate gameplay HUD state. The qualified minimum composition remains unchanged, then the illustration, command console, spacing, padding, corner treatment, and title scale together through a bounded two-axis layout to a deliberate 1440×900 ceiling; extra height alone or width alone must not distort the balance.
- Local top-ten scores are separated by difficulty.
- Every major screen uses the same authored command-interface grammar: atmospheric backdrop, eyebrow and heading, bordered console surfaces, concise telemetry chips, explicit state lights, and one visually dominant next action.
- Credits use that same hierarchy as a legible production record: structured responsibility groups, explicit artwork/audio provenance, and a contained originality notice must remain readable at 960×600 and balanced at larger 16:10 sizes.
- Gameplay side rails are functional cockpit consoles rather than decoration. The left prioritizes vessel health, primary/tether state, and banked-versus-exposed score; when score is exposed, its checkpoint ledger reports the exact wave distance to the next relay, switches to an explicit `BANKS ON CLEAR` commitment on the final pre-relay wave, and distinguishes wave-99 final-score resolution. The right prioritizes mission progress, live threats/combo, and ordnance. Hostile-fire telemetry combines the authoritative projectile count with a trajectory-derived `CLEAR / TRACKING / CLOSING / DODGE` state and three-stage gauge; only escalation into a predicted close approach pulses the mission rail, with a bounded non-scaling reduced-flash path. Contextual edge pulses and callouts communicate changes without duplicating the arena. Accepted shield damage exposes its exact numeric delta transiently inside the vessel panel beside the authoritative remaining value; when that hit also degrades the weapon, the primary array states the exact tier transition in its own spare band. If the same accepted hit breaks an active score chain, the telemetry console transiently replaces its stable/active line with the exact prior multiplier and `LOST`; inactive chains, base-tier weapons, and fatal-hit recovery add no irrelevant messages. Recharge onset reinforces the persistent symbolic state through that panel's edge, status, and meter instead of repeating it over the playfield. Tether capture keeps pickup identity beneath the authoritative locked state in the retrieval panel, while the arena retains only a compact spatial flare at the interpolated claw-head position. Pickup application reports the exact gain or cap state in the rail that owns the affected resource: primary/shield on the left and missiles/bombs on the right, with only that rail pulsing and no arena copy.
- Impact, shield recharge/damage, missile, bomb, tether capture, pickup, player destruction, wave-clear, and boss-phase feedback must remain brief, reduced-flash aware, and subordinate to projectile/enemy readability. The boss health stack keeps the authoritative phase number visible beside health after transition feedback fades. Wave-clear and boss-phase announcements use distinct text-and-symbol command banners below the boss silhouette/health stack; reduced flashing removes their scale and positional motion, shortens the hold, and strengthens the outline. Reduced-flash recharge preserves explicit text and a bounded console-edge cue but omits the additional status/meter animation. Reduced-flash tether capture preserves text plus the spatial lock point while removing additive blending, reducing expansion/opacity, and omitting the extra tether-label pulse. Reduced-flash pickup application preserves high-contrast text and the bounded owning-rail edge cue while omitting scale emphasis on the authoritative resource label. Player destruction retains the authored four-frame breakup in normal mode; reduced flashing replaces frame cycling with one subdued alpha-blended terminal silhouette, lowers the vessel-rail edge and shake response, and keeps the persistent `✕ OFFLINE` text without label scaling or arena copy. Reduced-flash ordnance feedback removes glow, lowers intensity, and bounds large-area expansion; repeated hit/destruction feedback also reduces additive blending, particle count, travel, and opacity while preserving shape-level confirmation. High contrast strengthens effect silhouette without relying on accent color.
- Wave 99 completion belongs to the ending surface after persistence and score recording. That surface must show an unclipped mission-result label, completed difficulty, explicit `FINAL SCORE`, and one dominant continuation action at the 960×600 minimum. Its proven minimum composition remains unchanged, then the panel and hero artwork expand through a bounded two-axis layout to a deliberate 1440×900 ceiling so the campaign payoff does not become undersized in larger windows. Normal presentation may use one brief, completion-specific signal sweep; reduced flashing must remove the bright moving band and retain only a short dark fade. SpriteKit must not create an arena celebration after the gameplay screen has already been replaced.
- Primary muzzle feedback scales to the active weapon tier, aligns with the authoritative barrel/projectile geometry, stays inside the combat arena, and remains a brief accessibility-aware confirmation rather than a second weapon-status display.
- Score changes acknowledge exact value and chain state inside the telemetry rail rather than over the combat arena. Screen transitions animate only a non-interactive wash over the newly selected screen, never overlapping two command subscribers, and use shorter/dimmer timing when reduced flashing is enabled.
- Shared non-gameplay backdrops may use one slow, low-opacity scanner sweep to keep static command surfaces alive. It must stop in gameplay and deterministic capture modes, and either the in-game reduced-flashing setting or the macOS Reduce Motion preference must suppress the movement and bright transition sweep.
- Pointer, keyboard, and controller activation of each primary journey action uses the same concise confirmation sound; navigation changes use the established move cue without sounding continuously during sliders.

## Accessibility and settings

- Remappable actions, high-contrast projectile mode, reduced flashing, and screen-shake intensity from off to full.
- Separate master, music, and effects volume controls.
- Windowed/fullscreen selection and remembered window size.
- At the 960×600 minimum and larger 16:10 sizes, scrollable configuration surfaces must use a persistent non-color heading cue to identify the keyboard/gamepad binding deck below the immediately visible system controls; the cue must not obscure interactive rows.
- The always-dark command interface must explicitly supply a dark control environment so native macOS toggles, sliders, and binding pickers retain readable chrome and light selected values in both packaged play and deterministic offscreen rendering. Disconnected-controller status uses an alert symbol and explicit text with a high-contrast amber treatment; fallback-input guidance remains independently legible.
- All essential state is conveyed by shape, symbol, number, or text as well as color; this includes shield condition/recharge, tether travel/state, difficulty threat, score exposure, sector progress, combo state, and ordnance stock.

## Explicit non-goals for version 1

- Multiplayer, online leaderboards, Game Center, cloud saves, telemetry, in-app purchases, downloadable content, a level editor, and Mac App Store packaging.
- Voice acting, branching narrative, alternate ships, roguelite upgrades, or procedural campaign generation.
- Reusing or tracing original Galactix names, fiction, artwork, code, music, dialogue, or interface assets.
