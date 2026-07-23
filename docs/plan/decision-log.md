# Decision log

This file records settled choices so implementation does not depend on conversation history. Change a decision only through an explicit product revision and update the affected specifications at the same time.

| Date | Decision | Rationale |
| --- | --- | --- |
| 2026-07-21 | Build an original spiritual successor, not a branded Galactix remake. | Preserve the distinctive mechanics while avoiding copied protected expression and distribution risk. |
| 2026-07-21 | Use the working title **Tetherstrike**. | The name foregrounds the retrieval mechanic; final trademark clearance remains a release prerequisite. |
| 2026-07-21 | Ship a faithful 99-wave campaign. | Retains the requested long-form structure and the original's mid/final boss cadence. |
| 2026-07-21 | Restrict player movement to a horizontal lane. | Keeps claw positioning and timing central rather than turning the game into a conventional free-movement shooter. |
| 2026-07-21 | Use five-wave checkpoints. | Supports short macOS play sessions while retaining arcade tension inside each block. |
| 2026-07-21 | Ship Rookie, Pilot, and Ace difficulty presets with identical content. | Broadens accessibility without fragmenting campaign authoring or unlocks. |
| 2026-07-21 | Use concise illustrated sector briefings, without voice-over. | Adds identity and pacing without interrupting arcade play or expanding audio scope excessively. |
| 2026-07-21 | Adopt the neo-retro ImageGen mockup as the art direction. | It makes the claw readable, modernizes the side-console composition, and remains visually distinct from the original. |
| 2026-07-21 | Target a signed standalone macOS release. | Deliver a normal downloadable Mac app without taking on App Store packaging or commerce requirements. |
| 2026-07-22 | Use Swift 6, SwiftUI/AppKit, and SpriteKit with a pure-Swift deterministic core. | Provides a native Mac experience, Metal-backed 2D rendering, and testable gameplay rules without external engines. |
| 2026-07-22 | Target macOS 14+ with a universal arm64/x86_64 archive. | Covers contemporary supported Macs while keeping framework and controller behavior consistent. |
| 2026-07-22 | Gate repeated damage for 0.5 seconds after an accepted hit. | Continuous default-loadout qualification exposed overlapping volleys that could strip several weapon tiers before a player could react; the gate preserves individual hit consequences while removing that progression blocker. |
| 2026-07-22 | Give hostile projectiles an eight-second deterministic lifetime. | Continuous default-loadout qualification exposed missed homing shots orbiting indefinitely, eventually creating thousands of authoritative projectiles and blocking campaign progression; normal shots cross the arena well inside this bound. |
| 2026-07-22 | Keep version 1 offline and single-player. | Focuses the project on a complete campaign, artwork, polish, and dependable distribution. |
| 2026-07-23 | Use a single code-native command-interface system across the complete journey and treat both gameplay rails as live cockpit consoles. | Gives title-to-credits continuity, makes minimum-size hierarchy deliberate, and turns reserved rail space into non-color vessel, checkpoint, mission, threat, combo, and ordnance feedback without crowding the combat arena. |
| 2026-07-23 | Animate screen changes with a presentation-only wash over the new screen, not overlapping outgoing and incoming views. | Preserves authored transition motion and reduced-flash timing without leaving two screens subscribed to the same keyboard/controller command stream. |
| 2026-07-23 | Keep tutorial progress and decision-relevant sortie/input state visible on modal interruption surfaces. | Tutorial, pause, and controller-loss moments should feel like authored cockpit states, preserve orientation, and communicate fallback routes without depending on color or forcing the player to remember hidden HUD values. |
| 2026-07-23 | Refine the six existing sector illustrations as code-native tactical sensor plates instead of generating more artwork. | Scan telemetry uses intentional negative space, gives every briefing a consistent operational purpose, preserves qualified asset provenance, and stays readable at the minimum window size without competing with the illustration. |
| 2026-07-24 | Use one slow scanner sweep as the shared non-gameplay ambient motion layer. | A restrained code-native pass keeps title-to-credits surfaces alive without adding assets or per-screen noise; gameplay, deterministic capture, reduced flashing, and macOS Reduce Motion provide explicit stop boundaries. |
| 2026-07-24 | Present checkpoint and destruction as explicit three-step outcome traces. | Text plus distinct symbols makes persistence and recovery consequences immediately legible without relying on accent color, while preserving the compact modal hierarchy and avoiding duplicate combat HUD clutter. |
| 2026-07-24 | Drive primary muzzle feedback from the existing tiered fire event and the simulation's exact barrel offsets. | Code-native traces make every weapon upgrade immediately tangible without new art, duplicate HUD state, or simulation changes, and provide explicit high-contrast and reduced-flash variants. |
| 2026-07-24 | Apply one shared accessibility policy to all player-weapon effects. | Missile and bomb feedback should preserve their distinct flare/ring geometry, but high contrast must strengthen silhouette and reduced flashing must remove glow, reduce intensity, and bound large-area expansion without changing combat rules. |
