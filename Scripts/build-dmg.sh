#!/bin/zsh
set -euo pipefail

repo_root="${0:A:h:h}"
app_path="${repo_root}/dist/Tetherstrike.app"
dmg_path="${repo_root}/dist/Tetherstrike-1.0.0.dmg"
staging_root="$(mktemp -d "${TMPDIR:-/tmp}/tetherstrike-dmg.XXXXXX")"
trap 'rm -rf "${staging_root}"' EXIT

if [[ ! -d "${app_path}" ]]; then
    "${repo_root}/Scripts/build-app-bundle.sh"
fi

mkdir -p "${staging_root}/.background"
ditto "${app_path}" "${staging_root}/Tetherstrike.app"
ln -s /Applications "${staging_root}/Applications"
cp "${repo_root}/Resources/Art/dmg-background.png" "${staging_root}/.background/Tetherstrike.png"
cp "${repo_root}/Release/INSTALL.txt" "${staging_root}/INSTALL.txt"

rm -f "${dmg_path}"
hdiutil create -volname "Tetherstrike" -srcfolder "${staging_root}" -format UDZO -imagekey zlib-level=9 "${dmg_path}"

if [[ -n "${TETHERSTRIKE_SIGN_IDENTITY:-}" ]]; then
    codesign --force --timestamp --sign "${TETHERSTRIKE_SIGN_IDENTITY}" "${dmg_path}"
    print "Created Developer ID-signed DMG."
else
    codesign --force --sign - "${dmg_path}"
    print "Created ad-hoc-signed qualification DMG. Set TETHERSTRIKE_SIGN_IDENTITY for release signing."
fi
codesign --verify --verbose=2 "${dmg_path}"

shasum -a 256 "${dmg_path}" | tee "${dmg_path}.sha256"
print "DMG: ${dmg_path}"
