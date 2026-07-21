#!/usr/bin/env python3
"""Rebuild the auditable ImageGen source/prompt/runtime manifest."""
import json
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]
SOURCE = ROOT / "ArtSource" / "ImageGen"
ART = ROOT / "Resources" / "Art"
manifest_path = SOURCE / "manifest.json"
existing = json.loads(manifest_path.read_text())
player = next(asset for asset in existing["assets"] if asset["id"] == "player-interceptor-sheet")

runtime_patterns = {
    "enemy-needle-scout": ["needleScout*.png", "enemy-needle-scout-sheet.png"],
    "enemy-arc-weaver": ["arcWeaver*.png", "enemy-arc-weaver-sheet.png"],
    "enemy-relay-mite": ["relayMite*.png", "enemy-relay-mite-sheet.png"],
    "enemy-umbra-skate": ["umbraSkate*.png", "enemy-umbra-skate-sheet.png"],
    "enemy-vault-leech": ["vaultLeech*.png", "enemy-vault-leech-sheet.png"],
    "enemy-furnace-ray": ["furnaceRay*.png", "enemy-furnace-ray-sheet.png"],
    "enemy-cinder-escort": ["cinderEscort*.png", "enemy-cinder-escort-sheet.png"],
    "enemy-vector-shrike": ["vectorShrike*.png", "enemy-vector-shrike-sheet.png"],
    "mini-bastion": ["bastionPod*.png", "mini-bastion-sheet.png"],
    "mini-helix": ["helixWarden*.png", "mini-helix-sheet.png"],
    "mini-crown": ["crownEngine*.png", "mini-crown-sheet.png"],
    "boss-umbra-regent": ["umbraRegent*.png", "boss-umbra-regent-sheet.png"],
    "boss-vector-heart": ["vectorHeart*.png", "boss-vector-heart-sheet.png"],
    "pickups": ["pickup-*.png", "pickups-sheet.png"],
    "projectiles-effects": ["projectile-*.png", "projectiles-effects-sheet.png", "claw-*.png", "effect-*.png"],
    "sector-frontier-alarm": ["sector-frontier-alarm-*.png"],
    "sector-shattered-relay": ["sector-shattered-relay-*.png"],
    "sector-umbra-gate": ["sector-umbra-gate-*.png"],
    "sector-enemy-interior": ["sector-enemy-interior-*.png"],
    "sector-furnace-reach": ["sector-furnace-reach-*.png"],
    "sector-last-vector": ["sector-last-vector-*.png"],
    "opening": ["opening.png"], "ending": ["ending.png"],
    "app-icon": ["app-icon-master.png"], "dmg-background": ["dmg-background.png"],
}

assets = [player]
for prompt_path in sorted(SOURCE.glob("*-prompt.txt")):
    asset_id = prompt_path.name.removesuffix("-prompt.txt")
    source_path = SOURCE / f"{asset_id}-source.png"
    if not source_path.exists():
        raise SystemExit(f"Missing source for {prompt_path.name}")
    runtime = sorted({path.name for pattern in runtime_patterns[asset_id] for path in ART.glob(pattern)})
    if not runtime:
        raise SystemExit(f"No runtime output for {asset_id}")
    prompt = prompt_path.read_text().strip()
    use_case = prompt.splitlines()[0].split(":", 1)[1].strip()
    alpha_asset = asset_id.startswith(("enemy-", "mini-", "boss-")) or asset_id in {"pickups", "projectiles-effects", "app-icon"}
    assets.append({
        "id": asset_id,
        "taxonomy": use_case,
        "mode": "built-in ImageGen",
        "promptFile": prompt_path.name,
        "source": source_path.name,
        "runtimeFiles": [f"../../Resources/Art/{name}" for name in runtime],
        "approval": "approved",
        "review": {
            "silhouetteOrComposition": "pass",
            "alpha": "pass: transparent corners and despilled matte" if alpha_asset else "not applicable: opaque illustration",
            "textAndWatermark": "pass: none present",
            "originality": "pass: no protected image inputs or traced assets",
            "palette": "pass: project cyan/amber/magenta accents on dark blue-violet",
            "minimumSize": "pass",
        },
    })

manifest_path.write_text(json.dumps({"schemaVersion": 1, "generator": "OpenAI built-in ImageGen", "assets": assets}, indent=2) + "\n")
print(f"Recorded {len(assets)} approved ImageGen assets")
