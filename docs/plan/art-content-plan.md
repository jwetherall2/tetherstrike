# Art and content plan

## Direction

The approved direction is premium neo-retro 2D artwork: crisp painted sprites with selective pixel texture, strong silhouettes, restrained bloom, and limited cyan, amber, and magenta accents against near-black blue-violet space.

The side-console HUD evokes physical spacecraft instrumentation without copying the original game's frames. Combat readability takes precedence over decorative detail. Enemy projectiles, friendly projectiles, pickups, and the claw must remain distinguishable at the minimum 960×600 window size.

![Gameplay direction](assets/gameplay-concept.png)

The mockup is a composition and mood target. Its individual generated ships and UI elements are not automatically production assets.

## Production asset inventory

### Ships and gameplay

- One player interceptor with four visually additive weapon-tier configurations, thrust animation, shield state, hit state, and destruction sequence.
- Eight standard enemy families with idle/thrust, weapon, damaged, and destruction states.
- Three mini-boss families with modular sector variants.
- Mid-campaign and final bosses, each with multiple readable phases and damage states.
- Four pickups: weapon, missile, bomb, and shield.
- Friendly and hostile projectile set, claw segments and head, shield effect, explosions, debris, sparks, and capture effects.

### Environments and narrative

- Six sector environments, each delivered as three parallax layers plus sparse ambient elements.
- Six illustrated briefing cards, one opening image, and one ending image.
- Briefing artwork remains the dominant tactical sensor plate at every supported size: preserve the qualified 960×600 crop and telemetry clearance, then scale the existing plate and paired command console together to a bounded 1440×900 composition instead of generating replacement art or stretching one axis independently.
- Backgrounds remain dark and low-frequency behind the projectile plane.

### Interface and release art

- Left and right HUD console frames, meters, inventory icons, wave/score typography treatment, combo and alert states.
- Use the full rail height for readable instrumentation: vessel condition, primary tier, tether state, and checkpoint-risk accounting on the left; sector progress, threat, run telemetry, and grouped ordnance on the right. Keep the combat arena visually dominant and avoid static control hints that can disagree with remapped bindings.
- Title treatment, menus, difficulty badges, control glyphs, pause and checkpoint overlays, score table, credits, and accessibility previews.
- macOS app icon supplied through the required icon sizes and a DMG background.

## ImageGen workflow

- Use built-in ImageGen mode, one call per distinct asset or coherent sprite sheet. Do not use a single multi-subject image as a substitute for separate production assets.
- Treat any original Galactix screenshots solely as broad gameplay-structure references. Do not provide them as style references for production art and do not store them in the repository.
- Generate isolated opaque sprites on a perfectly flat chroma-key background with no shadows, reflections, floor plane, watermark, or use of the key color inside the subject.
- Remove the key locally using the imagegen skill's installed matte/despill helper, inspect at pixel level, and retry with a one-pixel edge contraction if a fringe remains.
- Save source generations under `ArtSource/ImageGen/`, approved cleaned images under `Resources/Art/`, and packed runtime atlases under the asset catalog. Preserve prompts beside source outputs in a manifest.
- Generate at least twice the intended Retina display size, clean and crop non-destructively, then downsample with consistent sharpening.
- Review every asset for silhouette, alpha, unintended text, visual similarity to protected assets, palette compliance, and legibility at game scale.

## Gameplay concept prompt

The approved mockup was created with built-in ImageGen using the following production brief:

> Create an original modern spiritual-successor screen inspired only by the broad gameplay structure of a fixed-screen vertical space shooter: player fighter at bottom, enemy formations and diving attackers above, bright projectiles, and a collectible retrieved by a visible mechanical energy claw. Do not copy any exact sprite, ship silhouette, UI frame, logo, typography, or composition detail from the references. Use a deep blue-violet starfield, a compact white-and-copper player interceptor, biomechanical alien craft, controlled cyan/amber/magenta accents, crisp hand-painted sprites with selective pixel texture, restrained side instrumentation, and a practical shippable HUD. Show the claw mechanic unmistakably. Avoid photorealism, cockpit perspective, excessive bloom, unreadable text, trademarks, and watermarks.

Future asset prompts must inherit the originality, readability, palette, and no-watermark constraints while describing only the asset being generated.

## Audio direction

- Original synthesized arcade score with one title loop, three rotating combat loops, two boss loops, and one ending cue.
- Original effects for primary tiers, missile, bomb, claw extension/capture, pickups, shield impact/recharge, explosions, alerts, and menus.
- Render music and effects to bundled files from a documented project-local synthesis process; do not use unlicensed samples or imitate the original soundtrack.
- No voice-over in version 1. Briefings use text, illustration, and short interface stingers.

## Art acceptance criteria

- No placeholder assets remain in a release archive.
- Sprites have clean alpha, consistent lighting, sufficient padding, and no chroma spill.
- Player, enemy, projectile, pickup, and claw silhouettes remain identifiable at 960×600.
- Reduced-flashing and high-contrast projectile modes work without requiring replacement artwork.
- All generated source files have recorded prompts and approval state.
- Briefing illustrations, their code-native sensor overlays, and adjacent command copy remain contained and compositionally balanced at 960×600, 1200×750, and the bounded 1440×900 ceiling.
- The final package contains no original Galactix files, names, UI, story, music, or traced artwork.
