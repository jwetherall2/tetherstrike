#!/bin/zsh
set -euo pipefail

repo_root="${0:A:h:h}"
app_path="${repo_root}/dist/Tetherstrike.app"
dmg_path="${repo_root}/dist/Tetherstrike-1.0.0.dmg"

if [[ -z "${TETHERSTRIKE_NOTARY_PROFILE:-}" ]]; then
    print -u2 "Set TETHERSTRIKE_NOTARY_PROFILE to a notarytool keychain profile name."
    exit 2
fi
if [[ ! -d "${app_path}" || ! -f "${dmg_path}" ]]; then
    print -u2 "Build the signed app and DMG before notarization."
    exit 2
fi

codesign --verify --deep --strict --verbose=2 "${app_path}"
app_signature_details="$(codesign --display --verbose=4 "${app_path}" 2>&1)"
if [[ "${app_signature_details}" != *"Authority=Developer ID Application:"* ]]; then
    print -u2 "The app is not signed with a Developer ID Application identity. Rebuild with TETHERSTRIKE_SIGN_IDENTITY set."
    exit 2
fi
dmg_signature_details="$(codesign --display --verbose=4 "${dmg_path}" 2>&1)"
if [[ "${dmg_signature_details}" != *"Authority=Developer ID Application:"* ]]; then
    print -u2 "The DMG is not signed with a Developer ID Application identity. Rebuild with TETHERSTRIKE_SIGN_IDENTITY set."
    exit 2
fi
xcrun notarytool submit "${dmg_path}" --keychain-profile "${TETHERSTRIKE_NOTARY_PROFILE}" --wait
xcrun stapler staple "${app_path}"
xcrun stapler staple "${dmg_path}"
xcrun stapler validate "${app_path}"
xcrun stapler validate "${dmg_path}"
spctl --assess --type execute --verbose=4 "${app_path}"
spctl --assess --type open --context context:primary-signature --verbose=4 "${dmg_path}"
print "Notarization, stapling, and Gatekeeper verification passed."
