#!/usr/bin/env python3
"""Prepare narrative, installer, and macOS icon deliverables from approved sources."""
from pathlib import Path
from PIL import Image

ROOT = Path(__file__).resolve().parents[1]
SOURCE = ROOT / "ArtSource" / "ImageGen"
ART = ROOT / "Resources" / "Art"
ICONSET = ROOT / "Resources" / "AppIcon.iconset"
APPICON = ROOT / "Resources" / "AppIcon.xcassets" / "AppIcon.appiconset"


def aspect_fill(source: Path, output: Path, size: tuple[int, int]) -> None:
    image = Image.open(source).convert("RGB")
    target_ratio = size[0] / size[1]
    ratio = image.width / image.height
    if ratio > target_ratio:
        width = round(image.height * target_ratio)
        left = (image.width - width) // 2
        image = image.crop((left, 0, left + width, image.height))
    else:
        height = round(image.width / target_ratio)
        top = (image.height - height) // 2
        image = image.crop((0, top, image.width, top + height))
    image.resize(size, Image.Resampling.LANCZOS).save(output, optimize=True)


ART.mkdir(parents=True, exist_ok=True)
aspect_fill(SOURCE / "opening-source.png", ART / "opening.png", (1440, 900))
aspect_fill(SOURCE / "ending-source.png", ART / "ending.png", (1440, 900))
aspect_fill(SOURCE / "dmg-background-source.png", ART / "dmg-background.png", (720, 480))

icon = Image.open(SOURCE / "app-icon-source.png").convert("RGBA")
side = min(icon.size)
icon = icon.crop(((icon.width - side) // 2, (icon.height - side) // 2, (icon.width + side) // 2, (icon.height + side) // 2))
pixels = icon.load()
for y in range(icon.height):
    for x in range(icon.width):
        red, green, blue, alpha = pixels[x, y]
        if red > 245 and green > 245 and blue > 245:
            pixels[x, y] = (red, green, blue, 0)
icon = icon.resize((1024, 1024), Image.Resampling.LANCZOS)
icon.save(ART / "app-icon-master.png", optimize=True)

ICONSET.mkdir(parents=True, exist_ok=True)
APPICON.mkdir(parents=True, exist_ok=True)
entries = [(16, "icon_16x16.png"), (32, "icon_16x16@2x.png"), (32, "icon_32x32.png"), (64, "icon_32x32@2x.png"),
           (128, "icon_128x128.png"), (256, "icon_128x128@2x.png"), (256, "icon_256x256.png"),
           (512, "icon_256x256@2x.png"), (512, "icon_512x512.png"), (1024, "icon_512x512@2x.png")]
for size, name in entries:
    resized = icon.resize((size, size), Image.Resampling.LANCZOS)
    resized.save(ICONSET / name, optimize=True)
    resized.save(APPICON / name, optimize=True)
