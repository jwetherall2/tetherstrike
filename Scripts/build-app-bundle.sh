#!/bin/zsh
set -euo pipefail

repo_root="${0:A:h:h}"
configuration="${TETHERSTRIKE_CONFIGURATION:-release}"
output_root="${TETHERSTRIKE_OUTPUT_ROOT:-${repo_root}/dist}"
app_path="${output_root}/Tetherstrike.app"

if ! xcrun --find swift >/dev/null 2>&1; then
    print -u2 "Swift toolchain not found. Install and select the current full Xcode release."
    exit 1
fi

cd "${repo_root}"
swift build -c "${configuration}" --arch arm64 --product Tetherstrike
arm_binary_dir="$(swift build -c "${configuration}" --arch arm64 --show-bin-path)"
swift build -c "${configuration}" --arch x86_64 --product Tetherstrike
x86_binary_dir="$(swift build -c "${configuration}" --arch x86_64 --show-bin-path)"
arm_binary_path="${arm_binary_dir}/Tetherstrike"
x86_binary_path="${x86_binary_dir}/Tetherstrike"

if [[ ! -x "${arm_binary_path}" || ! -x "${x86_binary_path}" ]]; then
    print -u2 "One or more architecture-specific executables were not produced."
    exit 1
fi

rm -rf "${app_path}"
mkdir -p "${app_path}/Contents/MacOS" "${app_path}/Contents/Resources"
lipo -create "${arm_binary_path}" "${x86_binary_path}" -output "${app_path}/Contents/MacOS/Tetherstrike"
lipo "${app_path}/Contents/MacOS/Tetherstrike" -verify_arch arm64 x86_64
developer_root="$(xcode-select -p)"
developer_rpaths=("${(@f)$(otool -l "${app_path}/Contents/MacOS/Tetherstrike" | awk '$1 == "cmd" && $2 == "LC_RPATH" { reading = 1; next } reading && $1 == "path" { print $2; reading = 0 }' | sort -u)}")
for rpath in "${developer_rpaths[@]}"; do
    if [[ -n "${rpath}" && "${rpath}" == "${developer_root}"/* ]]; then
        install_name_tool -delete_rpath "${rpath}" "${app_path}/Contents/MacOS/Tetherstrike"
    fi
done
if otool -l "${app_path}/Contents/MacOS/Tetherstrike" | grep -Fq "path ${developer_root}/"; then
    print -u2 "Packaged executable retains an Xcode developer-directory runtime search path."
    exit 1
fi
cp "${repo_root}/Config/Info.plist" "${app_path}/Contents/Info.plist"

for resource_bundle in "${arm_binary_dir}"/*.bundle(N); do
    cp -R "${resource_bundle}" "${app_path}/Contents/Resources/"
done
if [[ -d "${repo_root}/Resources/Art" ]]; then cp -R "${repo_root}/Resources/Art" "${app_path}/Contents/Resources/Art"; fi
if [[ -d "${repo_root}/Resources/Audio" ]]; then cp -R "${repo_root}/Resources/Audio" "${app_path}/Contents/Resources/Audio"; fi
for atlas in "${repo_root}/Resources/Atlases"/*.atlasc(N); do
    cp -R "${atlas}" "${app_path}/Contents/Resources/"
done
if [[ -f "${repo_root}/Resources/Art/AppIcon.icns" ]]; then cp "${repo_root}/Resources/Art/AppIcon.icns" "${app_path}/Contents/Resources/AppIcon.icns"; fi

plutil -lint "${app_path}/Contents/Info.plist"
dsymutil "${app_path}/Contents/MacOS/Tetherstrike" -o "${output_root}/Tetherstrike.app.dSYM"

if [[ -n "${TETHERSTRIKE_SIGN_IDENTITY:-}" ]]; then
    codesign --force --deep --options runtime --timestamp --entitlements "${repo_root}/Config/Tetherstrike.entitlements" --sign "${TETHERSTRIKE_SIGN_IDENTITY}" "${app_path}"
    print "Created Developer ID-signed hardened-runtime bundle."
else
    codesign --force --deep --options runtime --entitlements "${repo_root}/Config/Tetherstrike.entitlements" --sign - "${app_path}"
    print "Created ad-hoc-signed hardened-runtime qualification bundle. Set TETHERSTRIKE_SIGN_IDENTITY for release signing."
fi
codesign --verify --deep --strict --verbose=2 "${app_path}"
signature_details="$(codesign --display --verbose=4 "${app_path}" 2>&1)"
if [[ "${signature_details}" != *runtime* ]]; then
    print -u2 "Packaged application is missing the hardened-runtime signature flag."
    exit 1
fi

print "App bundle: ${app_path}"
print "Architectures: $(lipo -archs "${app_path}/Contents/MacOS/Tetherstrike")"
