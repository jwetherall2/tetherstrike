# Manual release qualification

Use this run sheet for the Gate 4 checks that cannot be established by deterministic or native UI automation. Record results in `Release/qualification.md`; do not mark a row passed from this blank template alone.

## Safety and evidence

- Test the exact candidate commit and checksum named in `Release/qualification.md`.
- Use a disposable macOS user account for save corruption, permissions, quarantine, and installation tests. Never modify a real player save for qualification.
- Run `make qualification-report` before testing and retain the generated report with the release evidence.
- Record macOS version, Mac model, controller model, input method, result, and any issue or screenshot for every scenario.

## Full campaign and controls

- [ ] Start a fresh Rookie campaign without launch fixtures, test hooks, or developer shortcuts.
- [ ] Exercise keyboard movement, pointer movement, primary fire, tether, missile, bomb, and pause.
- [ ] Quit after the first five-wave checkpoint, relaunch, and confirm the banked wave, score, weapon tier, missiles, and bombs resume correctly.
- [ ] Complete wave 49 and confirm every Umbra Regent phase, the immediate checkpoint, and the next sector briefing.
- [ ] Complete wave 99 and confirm every Vector Heart phase, ending screen, completed score entry, and unlocked Rookie ending card.
- [ ] Record final score, total play time, crashes, progression blockers, and any presentation/audio defect.

## Extended-profile controller

- [ ] Connect a physical Extended-profile controller and confirm Settings reports it connected.
- [ ] Verify left stick, D-pad, A, X, Y, B, and Menu with the default bindings.
- [ ] Remap every gamepad action once and verify the remapped controls in gameplay.
- [ ] Disconnect the active controller during gameplay and confirm the game pauses with the disconnect prompt.
- [ ] Reconnect it, continue, and finish at least one five-wave block without keyboard or mouse gameplay input.

## Lifecycle, display, and audio

- [ ] Resize to 960×600 and 1440×900 and confirm essential HUD text and shapes remain readable.
- [ ] Enter and exit fullscreen twice and confirm the prior window size returns after exit and after relaunch.
- [ ] Switch focus to another app during gameplay and confirm simulation and music pause; return and resume.
- [ ] Put the Mac to sleep during paused gameplay, wake it, and confirm input, rendering, and audio recover.
- [ ] Change the default audio output device during title music and during combat; confirm music/effects recover without a crash or duplicate playback.

## Save and installation scenarios

Perform these only in a disposable macOS account, backing up and restoring the entire `~/Library/Application Support/Tetherstrike` directory between cases.

- [ ] Fresh account: launch with no Application Support directory and create the first checkpoint save.
- [ ] Migrated save: place a valid schema-version-1 save in the directory, launch, and confirm it loads and is rewritten as the current schema after the next save.
- [ ] Corrupt primary with valid backup: corrupt only `save.json`, retain `save.backup.json`, launch, and confirm the recovery notice, restored progress, and preserved `save.corrupt.json`.
- [ ] Corrupt primary without backup: launch and confirm the error is recoverable and the malformed file is not overwritten.
- [ ] Read-only directory: remove write permission, launch and play, confirm a save warning without progress loss or crash, then restore permissions.
- [ ] Update install: install over a previous signed build and confirm settings, checkpoint, scores, and completion flags remain.
- [ ] Clean quarantined install: download the notarized DMG in a clean account, drag to Applications, launch normally, and confirm Gatekeeper shows no warning.

## M1-class performance

On an Apple M1-class or slower supported Mac checked out at the candidate commit:

```sh
make quick-check
```

- [ ] Record the printed 250-projectile average and maximum simulation-tick times.
- [ ] Confirm the maximum remains below 33 ms.
- [ ] Run the Release app at 1440×900 through a dense wave and record whether presentation holds 60 FPS without sustained hitching.

## Distribution handoff

- [ ] Confirm final trademark clearance for **Tetherstrike**.
- [ ] Install the Developer ID Application identity and a `notarytool` keychain profile outside the repository.
- [ ] Run `make notarize-release`, retain the notary result, and record the final signed DMG checksum.
- [ ] Confirm `codesign`, stapler validation, `spctl`, and `hdiutil verify` all pass before publication.
