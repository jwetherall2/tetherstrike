#!/bin/zsh
set -euo pipefail

repo_root="${0:A:h:h}"
timestamp="$(date -u +%Y%m%dT%H%M%SZ)"
output_path="${1:-${repo_root}/dist/qualification-report-${timestamp}.md}"
output_path="${output_path:A}"

if [[ -e "${output_path}" ]]; then
    print -u2 "Refusing to overwrite existing report: ${output_path}"
    exit 2
fi

mkdir -p "${output_path:h}"
temporary_report="$(mktemp "${TMPDIR:-/tmp}/tetherstrike-qualification.XXXXXX")"
trap 'rm -f "${temporary_report}"' EXIT

candidate_app="${repo_root}/dist/Tetherstrike.app"
candidate_dmg="${repo_root}/dist/Tetherstrike-1.0.0.dmg"
qualification_record="${repo_root}/Release/qualification.md"
recorded_commit="$(sed -n 's/^Local release-candidate code commit: `\([^`]*\)`.*/\1/p' "${qualification_record}")"
recorded_checksum="$(sed -n 's/^Local DMG SHA-256: `\([^`]*\)`.*/\1/p' "${qualification_record}")"
if [[ -z "${recorded_commit}" ]]; then
    recorded_commit="$(sed -n 's/^Unsigned release-candidate code commit: `\([^`]*\)`.*/\1/p' "${qualification_record}")"
fi
if [[ -z "${recorded_checksum}" ]]; then
    recorded_checksum="$(sed -n 's/^Unsigned DMG SHA-256: `\([^`]*\)`.*/\1/p' "${qualification_record}")"
fi
head_commit="$(git -C "${repo_root}" rev-parse HEAD)"
if [[ -z "$(git -C "${repo_root}" status --porcelain)" ]]; then
    worktree_state="clean"
else
    worktree_state="dirty"
fi

if [[ -f "${candidate_dmg}" ]]; then
    actual_checksum="$(shasum -a 256 "${candidate_dmg}" | awk '{print $1}')"
    if [[ "${actual_checksum}" == "${recorded_checksum}" ]]; then checksum_state="matches qualification record"; else checksum_state="DOES NOT MATCH qualification record"; fi
    if hdiutil verify "${candidate_dmg}" >/dev/null 2>&1; then dmg_integrity="pass"; else dmg_integrity="FAIL"; fi
else
    actual_checksum="missing"
    checksum_state="candidate DMG missing"
    dmg_integrity="not run"
fi

if [[ -d "${candidate_app}" ]]; then
    app_architectures="$(lipo -archs "${candidate_app}/Contents/MacOS/Tetherstrike" 2>/dev/null || print unknown)"
    minimum_macos="$(plutil -extract LSMinimumSystemVersion raw -o - "${candidate_app}/Contents/Info.plist" 2>/dev/null || print unknown)"
    bundle_version="$(plutil -extract CFBundleShortVersionString raw -o - "${candidate_app}/Contents/Info.plist" 2>/dev/null || print unknown) ($(plutil -extract CFBundleVersion raw -o - "${candidate_app}/Contents/Info.plist" 2>/dev/null || print unknown))"
    signature_details="$(codesign --display --verbose=4 "${candidate_app}" 2>&1 || true)"
    if codesign --verify --deep --strict "${candidate_app}" >/dev/null 2>&1; then
        if [[ "${signature_details}" == *"Authority=Developer ID Application:"* ]]; then
            signature_state="valid Developer ID Application"
        elif [[ "${signature_details}" == *"Signature=adhoc"* ]]; then
            signature_state="valid ad hoc qualification signature"
        else
            signature_state="valid non-Developer ID signature"
        fi
    else
        signature_state="unsigned or invalid"
    fi
    if [[ "${signature_details}" == *runtime* ]]; then hardened_runtime_state="enabled"; else hardened_runtime_state="MISSING"; fi
else
    app_architectures="missing"
    minimum_macos="unknown"
    bundle_version="unknown"
    signature_state="candidate app missing"
    hardened_runtime_state="not checked"
fi

identity_summary="$(security find-identity -v -p codesigning 2>/dev/null | tail -1 | sed 's/^[[:space:]]*//')"
if [[ -n "${TETHERSTRIKE_NOTARY_PROFILE:-}" ]]; then notary_state="configured in this shell (profile name withheld)"; else notary_state="not configured in this shell"; fi

{
    print -r -- "# Tetherstrike qualification evidence"
    print
    print -r -- "Generated: $(date -u '+%Y-%m-%d %H:%M:%S UTC')"
    print
    print -r -- "## Candidate"
    print
    print -r -- "- Recorded candidate commit: \`${recorded_commit:-missing}\`"
    print -r -- "- Repository HEAD: \`${head_commit}\`"
    print -r -- "- Worktree: ${worktree_state}"
    print -r -- "- Bundle version: ${bundle_version}"
    print -r -- "- Minimum macOS: ${minimum_macos}"
    print -r -- "- Architectures: ${app_architectures}"
    print -r -- "- App signature: ${signature_state}"
    print -r -- "- Hardened runtime: ${hardened_runtime_state}"
    print -r -- "- Recorded DMG SHA-256: \`${recorded_checksum:-missing}\`"
    print -r -- "- Actual DMG SHA-256: \`${actual_checksum}\` — ${checksum_state}"
    print -r -- "- DMG integrity: ${dmg_integrity}"
    print
    print -r -- "## Development host"
    print
    print -r -- '```text'
    sw_vers
    system_profiler SPHardwareDataType 2>/dev/null | awk '/Model Name:|Model Identifier:|Chip:|Processor Name:|Processor Speed:|Memory:/{sub(/^[[:space:]]*/, ""); print}'
    xcodebuild -version
    xcrun swift --version 2>&1
    print -r -- '```'
    print
    print -r -- "## External capabilities"
    print
    print -r -- "- Code-signing identities: ${identity_summary:-unavailable}"
    print -r -- "- Notary profile: ${notary_state}"
    print
    print -r -- "## Game controllers"
    print
    print -r -- '```text'
    xcrun swift "${repo_root}/Scripts/report-controllers.swift" 2>&1
    print -r -- '```'
    print
    print -r -- "## Manual result references"
    print
    print -r -- "Record completed scenarios in \`Release/qualification.md\` using \`Release/MANUAL_QUALIFICATION.md\`."
} > "${temporary_report}"

mv "${temporary_report}" "${output_path}"
trap - EXIT
print -r -- "Qualification report: ${output_path}"
