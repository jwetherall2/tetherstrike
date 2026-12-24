#!/bin/zsh
set -euo pipefail

repo_root="${0:A:h:h}"
app_path="${TETHERSTRIKE_APP_PATH:-${repo_root}/dist/Tetherstrike.app}"
dmg_path="${TETHERSTRIKE_DMG_PATH:-${repo_root}/dist/Tetherstrike-1.0.0.dmg}"
executable_path="${app_path}/Contents/MacOS/Tetherstrike"

fail() {
    print -u2 -r -- "$1"
    exit 1
}

verify_plist_value() {
    local key="$1"
    local expected="$2"
    local actual
    actual="$(plutil -extract "${key}" raw -o - "${app_path}/Contents/Info.plist")"
    if [[ "${actual}" != "${expected}" ]]; then
        fail "Unexpected ${key} in packaged Info.plist: ${actual}"
    fi
}

verify_arm64_only() {
    local architectures
    architectures="$(lipo -archs "$1")"
    if [[ "${architectures}" != "arm64" ]]; then
        fail "Expected an arm64-only executable, found: ${architectures}"
    fi
}

verify_tree() {
    local source_path="$1"
    local packaged_path="$2"
    local label="$3"
    if [[ ! -d "${packaged_path}" ]] || ! diff -qr "${source_path}" "${packaged_path}" >/dev/null; then
        fail "Packaged ${label} does not exactly match the qualified source tree."
    fi
}

if [[ ! -d "${app_path}" || ! -f "${dmg_path}" || ! -x "${executable_path}" ]]; then
    print -u2 "Release artifacts are missing. Run make release-dmg first."
    exit 2
fi

plutil -lint "${app_path}/Contents/Info.plist" >/dev/null
verify_plist_value CFBundleIdentifier game.tetherstrike.macos
verify_plist_value CFBundleExecutable Tetherstrike
verify_plist_value CFBundlePackageType APPL
verify_plist_value CFBundleShortVersionString 1.0.0
verify_plist_value CFBundleVersion 1
verify_plist_value LSApplicationCategoryType public.app-category.arcade-games
verify_plist_value LSMinimumSystemVersion 14.0
verify_plist_value NSHighResolutionCapable true
minimum_macos="14.0"

packaged_executables=("${app_path}/Contents/MacOS/"*(N))
if (( ${#packaged_executables[@]} != 1 )) || [[ "${packaged_executables[1]:t}" != "Tetherstrike" ]]; then
    fail "Application must contain only the Tetherstrike runtime executable."
fi

verify_arm64_only "${executable_path}"
codesign --verify --deep --strict --verbose=2 "${app_path}"
app_signature_details="$(codesign --display --verbose=4 "${app_path}" 2>&1)"
if [[ "${app_signature_details}" != *runtime* ]]; then
    fail "Application signature is missing the hardened-runtime flag."
fi
entitlements_json="$(codesign -d --xml --entitlements - "${app_path}" 2>/dev/null | plutil -convert json -o - -)"
if [[ "$(print -r -- "${entitlements_json}" | tr -d '[:space:]')" != "{}" ]]; then
    fail "Application contains unexpected entitlements: ${entitlements_json}"
fi
codesign --verify --verbose=2 "${dmg_path}"

if [[ -n "${TETHERSTRIKE_SIGN_IDENTITY:-}" ]]; then
    dmg_signature_details="$(codesign --display --verbose=4 "${dmg_path}" 2>&1)"
    if [[ "${app_signature_details}" != *"Authority=Developer ID Application:"* || "${dmg_signature_details}" != *"Authority=Developer ID Application:"* ]]; then
        fail "Developer ID verification failed for the signed release artifacts."
    fi
fi

verify_tree "${repo_root}/Resources/Art" "${app_path}/Contents/Resources/Art" "art resources"
verify_tree "${repo_root}/Resources/Audio" "${app_path}/Contents/Resources/Audio" "audio resources"
if ! cmp -s "${repo_root}/Resources/Art/AppIcon.icns" "${app_path}/Contents/Resources/AppIcon.icns"; then
    fail "Packaged application icon does not match the qualified source icon."
fi
source_atlases=("${repo_root}/Resources/Atlases/"*.atlasc(N))
packaged_atlases=("${app_path}/Contents/Resources/"*.atlasc(N))
if (( ${#source_atlases[@]} != 7 || ${#packaged_atlases[@]} != ${#source_atlases[@]} )); then
    fail "Packaged texture-atlas inventory is incomplete or unexpected."
fi
for source_atlas in "${source_atlases[@]}"; do
    verify_tree "${source_atlas}" "${app_path}/Contents/Resources/${source_atlas:t}" "texture atlas ${source_atlas:t}"
done
core_bundles=("${app_path}/Contents/Resources/"*TetherstrikeCore.bundle(N))
if (( ${#core_bundles[@]} != 1 )); then
    fail "Application must contain exactly one TetherstrikeCore resource bundle."
fi
# Newer Swift toolchains nest resources in Contents/Resources; older ones use a flat bundle.
core_content_dir="${core_bundles[1]}"
if [[ -d "${core_content_dir}/Contents/Resources" ]]; then
    core_content_dir="${core_content_dir}/Contents/Resources"
fi
for content_name in bosses enemies waves; do
    if ! cmp -s "${repo_root}/Sources/TetherstrikeCore/Resources/Content/${content_name}.json" "${core_content_dir}/${content_name}.json"; then
        fail "Packaged ${content_name}.json does not match the validated campaign content."
    fi
done

unsafe_dependencies="$(otool -L "${executable_path}" | awk '/^[[:space:]]/ && ($1 ~ /^\// || $1 ~ /^@/) { print $1 }' | grep -Ev '^(/System/|/usr/|@loader_path/|@rpath/)' || true)"
if [[ -n "${unsafe_dependencies}" ]]; then
    fail "Packaged executable contains unsafe runtime dependencies:\n${unsafe_dependencies}"
fi

unsafe_rpaths="$(otool -l "${executable_path}" | awk '$1 == "cmd" && $2 == "LC_RPATH" { reading = 1; next } reading && $1 == "path" { print $2; reading = 0 }' | grep -Ev '^(/usr/lib/swift|@loader_path)$' || true)"
if [[ -n "${unsafe_rpaths}" ]]; then
    fail "Packaged executable contains unsafe runtime search paths:\n${unsafe_rpaths}"
fi

app_kib="$(du -sk "${app_path}" | awk '{ print $1 }')"
if (( app_kib >= 300 * 1024 )); then
    fail "Application exceeds the 300 MB distribution target."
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
        fail "Mounted DMG is missing ${expected_path}."
    fi
done
mounted_entries=("${mount_root}/"*(DN))
if (( ${#mounted_entries[@]} != 4 )); then
    fail "Mounted DMG contains unexpected root-level payload."
fi
background_entries=("${mount_root}/.background/"*(DN))
if (( ${#background_entries[@]} != 1 )) || [[ "${background_entries[1]:t}" != "Tetherstrike.png" ]]; then
    fail "Mounted DMG contains unexpected background payload."
fi
if [[ ! -L "${mount_root}/Applications" || "$(readlink "${mount_root}/Applications")" != "/Applications" ]]; then
    fail "Mounted DMG Applications link does not target /Applications."
fi
if ! cmp -s "${repo_root}/Release/INSTALL.txt" "${mount_root}/INSTALL.txt"; then
    fail "Mounted install guide does not match the release source."
fi
if ! cmp -s "${repo_root}/Resources/Art/dmg-background.png" "${mount_root}/.background/Tetherstrike.png"; then
    fail "Mounted DMG background does not match the qualified source artwork."
fi
mounted_executable="${mount_root}/Tetherstrike.app/Contents/MacOS/Tetherstrike"
verify_arm64_only "${mounted_executable}"
codesign --verify --deep --strict --verbose=2 "${mount_root}/Tetherstrike.app"
if ! diff -qr "${app_path}" "${mount_root}/Tetherstrike.app" >/dev/null; then
    fail "Mounted application differs from the locally verified application bundle."
fi
hdiutil detach "${mount_root}" >/dev/null
mounted=false

print "PASS: macOS ${minimum_macos}+ hardened Apple silicon app and verified DMG layout; app $((app_kib / 1024)) MB"
