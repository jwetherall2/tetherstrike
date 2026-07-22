#!/bin/zsh
set -euo pipefail

repo_root="${0:A:h:h}"
art_root="${repo_root}/Resources/Art"
output_root="${repo_root}/Resources/Atlases"
work_root="$(mktemp -d /tmp/tetherstrike-atlases.XXXXXX)"
trap 'rm -rf "${work_root}"' EXIT

mkdir -p "${work_root}/input/TetherstrikeGameplay.atlas" "${work_root}/compiled"

add_scaled_pair() {
    local source_path="$1"
    local input_directory="$2"
    local base_name="${source_path:t:r}"
    local width height one_x_width one_x_height
    width="$(sips -g pixelWidth "${source_path}" 2>/dev/null | awk '/pixelWidth/ {print $2}')"
    height="$(sips -g pixelHeight "${source_path}" 2>/dev/null | awk '/pixelHeight/ {print $2}')"
    one_x_width="$(( width / 2 ))"
    one_x_height="$(( height / 2 ))"
    cp "${source_path}" "${input_directory}/${base_name}@2x.png"
    sips -z "${one_x_height}" "${one_x_width}" "${source_path}" --out "${input_directory}/${base_name}.png" >/dev/null
}

for source_path in "${art_root}"/*.png; do
    file_name="${source_path:t}"
    case "${file_name}" in
        sector-*.png|opening.png|ending.png|dmg-background.png|app-icon-master.png|*-sheet*.png)
            continue
            ;;
    esac
    add_scaled_pair "${source_path}" "${work_root}/input/TetherstrikeGameplay.atlas"
done

for sector in frontier-alarm shattered-relay umbra-gate enemy-interior furnace-reach last-vector; do
    atlas_name="TetherstrikeSector-${sector}"
    atlas_input="${work_root}/input/${atlas_name}.atlas"
    mkdir -p "${atlas_input}"
    for layer in far middle near; do
        add_scaled_pair "${art_root}/sector-${sector}-${layer}.png" "${atlas_input}"
    done
done

for atlas_input in "${work_root}/input"/*.atlas; do
    xcrun TextureAtlas -g -s 2 "${atlas_input}" "${work_root}/compiled"
done

rm -rf "${output_root}"
mkdir -p "${output_root}"
cp -R "${work_root}/compiled"/*.atlasc "${output_root}/"
print "Built $(find "${output_root}" -maxdepth 1 -name '*.atlasc' | wc -l | tr -d ' ') Retina texture atlases in ${output_root}"
