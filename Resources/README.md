# Runtime resource conventions

Production resource identifiers use lower-case ASCII kebab-case and a type prefix where ambiguity is possible:

- gameplay sprites: `player-interceptor`, `enemy-*`, `mini-*`, `boss-*`
- pickups and effects: `pickup-*`, `projectile-*`, `effect-*`
- environments: `sector-<number>-<layer>`
- narrative: `briefing-<sector>`, `opening`, `ending`
- audio: descriptive kebab-case such as `combat-one.wav` and `shield-hit.wav`

ImageGen source files and exact prompts belong in `ArtSource/ImageGen/manifest.json`. Clean alpha assets belong in `Resources/Art/`. Runtime code must not refer directly to source generations.
