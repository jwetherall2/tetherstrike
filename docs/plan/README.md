# Tetherstrike planning index

Status: approved for implementation  
Last updated: 2026-07-23

This folder is the source of truth for the native macOS game currently known as **Tetherstrike**. Implementation changes that alter product behavior, content scope, architecture, or release criteria should update the relevant document in the same change.

## Documents

- [Product specification](product-spec.md) — player experience, mechanics, campaign, progression, controls, accessibility, and scope.
- [Technical design](technical-design.md) — platform targets, architecture, data contracts, persistence, performance, and distribution.
- [Art and content plan](art-content-plan.md) — visual direction, asset inventory, ImageGen workflow, mockup prompt, and audio direction.
- [Delivery plan](delivery-plan.md) — implementation gates, validation matrix, release prerequisites, and definition of done.
- [Decision log](decision-log.md) — settled product and engineering decisions with their rationale.

## Validation records

- [Gate 0 development readiness](../validation/gate-0.md)
- [Gates 1–4 implementation and local release qualification](../validation/gates-1-4.md)
- [Gates 0–4 requirement-by-requirement audit](../validation/requirements-audit.md)

## Approved concept

![Approved gameplay concept](assets/gameplay-concept.png)

The concept is a direction-setting mockup, not a shippable screenshot. Final assets must follow the originality and production requirements in the art plan.

## Product definition

Tetherstrike is an original, offline, single-player spiritual successor to the 1992 fixed-screen shooter Galactix. It preserves the broad mechanical ideas—horizontal movement, staged enemy waves, a regenerating shield, missiles, bombs, weapon upgrades, and a retractable claw for collecting upward-moving power-ups—without copying the original name, story, code, music, sprites, UI, or other expressive assets.

The first complete release is an Apple silicon macOS 14+ app distributed in a Developer ID-signed and notarized DMG. It contains a 99-wave campaign, three difficulty presets, keyboard/mouse/gamepad input, local saves and scores, original artwork and audio, accessibility settings, and no network services.

## External references

- [Galactix overview and mechanics — MobyGames](https://www.mobygames.com/game/737/galactix/)
- [Galactix wave and progression notes — RGB Classic Games](https://www.classicdosgames.com/game/Galactix.html)
- [SpriteKit — Apple Developer Documentation](https://developer.apple.com/documentation/SpriteKit)
- [Game Controller — Apple Developer Documentation](https://developer.apple.com/documentation/gamecontroller)
- [Notarizing macOS software — Apple Developer Documentation](https://developer.apple.com/documentation/security/notarizing-macos-software-before-distribution)
