# Release procedure

The public build requires a Developer ID Application identity and a `notarytool`
keychain profile. Keep both outside this repository.

Without a signing identity, `make release-dmg` still applies an ad-hoc signature
to the app and DMG and verifies the app's hardened-runtime flag. This local
qualification path exercises bundle sealing and entitlements but is not a
substitute for Developer ID signing, notarization, stapling, or Gatekeeper
acceptance. The notarization script rejects an ad-hoc candidate before upload.

## Qualification

From a clean checkout on the release commit:

```sh
make check
make xcode-test
```

Complete and record every applicable row in `Release/qualification.md`. Do not
publish while that record contains a pending or blocked distribution step.
Use `Release/MANUAL_QUALIFICATION.md` for the human, controller, lifecycle,
save-condition, clean-install, and M1-class checks. Run `make
qualification-report` on each test host to capture candidate, hardware,
controller, signing-readiness, architecture, and checksum evidence without
recording credential values.

## Build, sign, and notarize

Set the signing identity exactly as it appears in Keychain Access and the name
of an existing `notarytool store-credentials` profile:

```sh
export TETHERSTRIKE_SIGN_IDENTITY='Developer ID Application: Example (TEAMID)'
export TETHERSTRIKE_NOTARY_PROFILE='tetherstrike-notary'
make notarize-release
```

`make notarize-release` always rebuilds the Apple silicon app before constructing
the DMG, then verifies the signature, submits the DMG, staples both artifacts,
and runs Gatekeeper assessment. The scripts never read or store raw Apple
credentials.

## Final evidence

Verify the exact downloadable artifact and record its result:

```sh
hdiutil verify dist/Tetherstrike-1.0.0.dmg
shasum -a 256 dist/Tetherstrike-1.0.0.dmg
lipo -archs dist/Tetherstrike.app/Contents/MacOS/Tetherstrike
make release-verify
```

Install the downloaded/quarantined DMG in a clean supported macOS user account,
launch it, create a fresh save, and update `Release/qualification.md` and
`Release/RELEASE_NOTES.md` with the final commit, checksum, notary result, and
any known limitation.
