#!/bin/zsh
set -euo pipefail

repo_root="${0:A:h:h}"
configuration="${TETHERSTRIKE_CONFIGURATION:-release}"
output_root="${repo_root}/dist"
app_path="${output_root}/Tetherstrike.app"

if ! xcrun --find swift >/dev/null 2>&1; then
    print -u2 "Swift toolchain not found. Install and select the current full Xcode release."
    exit 1
fi

cd "${repo_root}"
swift build -c "${configuration}" --product Tetherstrike
binary_dir="$(swift build -c "${configuration}" --show-bin-path)"
binary_path="${binary_dir}/Tetherstrike"

if [[ ! -x "${binary_path}" ]]; then
    print -u2 "Built executable was not found at ${binary_path}."
    exit 1
fi

mkdir -p "${app_path}/Contents/MacOS" "${app_path}/Contents/Resources"
cp "${binary_path}" "${app_path}/Contents/MacOS/Tetherstrike"
cp "${repo_root}/Config/Info.plist" "${app_path}/Contents/Info.plist"

for resource_bundle in "${binary_dir}"/*.bundle(N); do
    cp -R "${resource_bundle}" "${app_path}/Contents/Resources/"
done
if [[ -d "${repo_root}/Resources/Art" ]]; then cp -R "${repo_root}/Resources/Art" "${app_path}/Contents/Resources/Art"; fi
if [[ -d "${repo_root}/Resources/Audio" ]]; then cp -R "${repo_root}/Resources/Audio" "${app_path}/Contents/Resources/Audio"; fi

plutil -lint "${app_path}/Contents/Info.plist"

if [[ -n "${TETHERSTRIKE_SIGN_IDENTITY:-}" ]]; then
    codesign --force --deep --options runtime --timestamp --entitlements "${repo_root}/Config/Tetherstrike.entitlements" --sign "${TETHERSTRIKE_SIGN_IDENTITY}" "${app_path}"
    codesign --verify --deep --strict --verbose=2 "${app_path}"
else
    print "Created unsigned development bundle. Set TETHERSTRIKE_SIGN_IDENTITY to a Developer ID Application identity for release signing."
fi

print "App bundle: ${app_path}"
