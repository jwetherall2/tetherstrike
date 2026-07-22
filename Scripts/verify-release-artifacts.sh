#!/bin/zsh
set -euo pipefail

repo_root="${0:A:h:h}"
app_path="${repo_root}/dist/Tetherstrike.app"
dmg_path="${repo_root}/dist/Tetherstrike-1.0.0.dmg"
executable_path="${app_path}/Contents/MacOS/Tetherstrike"

if [[ ! -d "${app_path}" || ! -f "${dmg_path}" || ! -x "${executable_path}" ]]; then
    print -u2 "Release artifacts are missing. Run make release-dmg first."
    exit 2
fi

plutil -lint "${app_path}/Contents/Info.plist" >/dev/null
minimum_macos="$(plutil -extract LSMinimumSystemVersion raw -o - "${app_path}/Contents/Info.plist")"
if [[ "${minimum_macos}" != "14.0" ]]; then
    print -u2 "Unexpected minimum macOS version: ${minimum_macos}"
    exit 1
fi

lipo "${executable_path}" -verify_arch arm64 x86_64
codesign --verify --deep --strict --verbose=2 "${app_path}"
app_signature_details="$(codesign --display --verbose=4 "${app_path}" 2>&1)"
if [[ "${app_signature_details}" != *runtime* ]]; then
    print -u2 "Application signature is missing the hardened-runtime flag."
    exit 1
fi
codesign --verify --verbose=2 "${dmg_path}"

if [[ -n "${TETHERSTRIKE_SIGN_IDENTITY:-}" ]]; then
    dmg_signature_details="$(codesign --display --verbose=4 "${dmg_path}" 2>&1)"
    if [[ "${app_signature_details}" != *"Authority=Developer ID Application:"* || "${dmg_signature_details}" != *"Authority=Developer ID Application:"* ]]; then
        print -u2 "Developer ID verification failed for the signed release artifacts."
        exit 1
    fi
fi

unsafe_dependencies="$(otool -L "${executable_path}" | awk '/^[[:space:]]/ && ($1 ~ /^\// || $1 ~ /^@/) { print $1 }' | grep -Ev '^(/System/|/usr/|@loader_path/|@rpath/)' || true)"
if [[ -n "${unsafe_dependencies}" ]]; then
    print -u2 "Packaged executable contains unsafe runtime dependencies:"
    print -u2 -r -- "${unsafe_dependencies}"
    exit 1
fi

unsafe_rpaths="$(otool -l "${executable_path}" | awk '$1 == "cmd" && $2 == "LC_RPATH" { reading = 1; next } reading && $1 == "path" { print $2; reading = 0 }' | grep -Ev '^(/usr/lib/swift|@loader_path)$' || true)"
if [[ -n "${unsafe_rpaths}" ]]; then
    print -u2 "Packaged executable contains unsafe runtime search paths:"
    print -u2 -r -- "${unsafe_rpaths}"
    exit 1
fi

app_kib="$(du -sk "${app_path}" | awk '{ print $1 }')"
if (( app_kib >= 300 * 1024 )); then
    print -u2 "Application exceeds the 300 MB distribution target."
    exit 1
fi

hdiutil verify "${dmg_path}" >/dev/null
mount_root="$(mktemp -d "${TMPDIR:-/tmp}/tetherstrike-verify.XXXXXX")"
mounted=false
cleanup() {
    if [[ "${mounted}" == true ]]; then hdiutil detach "${mount_root}" >/dev/null 2>&1 || true; fi
    rm -rf "${mount_root}"
}
trap cleanup EXIT
hdiutil attach -nobrowse -readonly -mountpoint "${mount_root}" "${dmg_path}" >/dev/null
mounted=true

for expected_path in "Tetherstrike.app" "Applications" "INSTALL.txt" ".background/Tetherstrike.png"; do
    if [[ ! -e "${mount_root}/${expected_path}" ]]; then
        print -u2 "Mounted DMG is missing ${expected_path}."
        exit 1
    fi
done
mounted_executable="${mount_root}/Tetherstrike.app/Contents/MacOS/Tetherstrike"
lipo "${mounted_executable}" -verify_arch arm64 x86_64
codesign --verify --deep --strict --verbose=2 "${mount_root}/Tetherstrike.app"
hdiutil detach "${mount_root}" >/dev/null
mounted=false

print "PASS: macOS ${minimum_macos}+ hardened universal app and verified DMG layout; architectures $(lipo -archs "${executable_path}"), app $((app_kib / 1024)) MB"
