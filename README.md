# Tetherstrike

Tetherstrike is an original offline fixed-screen arcade shooter for macOS 14+. The approved product and engineering specification lives in [`docs/plan/README.md`](docs/plan/README.md).

## Local development

Requirements for command-line core work:

- macOS 14 or later
- Swift 6

Full application, XCTest/UI test, archive, signing, and notarization work additionally requires the current full Xcode release selected with `xcode-select`.

```sh
make build
make check
```

`make check` validates deterministic simulation behavior, persistence migration, all content references, the five-wave checkpoint slice, and scripted-input reachability for every wave from 1 through 99. With full Xcode installed, `make xcode-test` runs both the SwiftPM XCTest suite and the native macOS UI-test journeys.

The package has three shipping modules:

- `TetherstrikeCore`: pure Swift deterministic rules and JSON content.
- `TetherstrikePresentation`: SpriteKit rendering and effects.
- `TetherstrikeApp`: SwiftUI/AppKit shell, input, persistence, and AVFoundation audio.

No third-party runtime dependencies, network services, signing credentials, or licensed samples are used.

## Release and contribution flow

The current public release is [Tetherstrike 1.0.0](https://github.com/jwetherall2/tetherstrike/releases/tag/v1.0.0).

For future work, create a feature branch from `main`, commit locally, push the branch, and open a draft pull request before merging. That keeps the published `main` branch clean and makes reviewable changes easier to track.
