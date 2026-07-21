#!/usr/bin/env python3
"""Create 16:10 far/middle/near parallax layers from approved environment art."""
import argparse
from pathlib import Path
from PIL import Image, ImageChops, ImageEnhance, ImageFilter

parser = argparse.ArgumentParser()
parser.add_argument("--input", type=Path, required=True)
parser.add_argument("--output-prefix", type=Path, required=True)
args = parser.parse_args()

image = Image.open(args.input).convert("RGB")
target_ratio = 16 / 10
if image.width / image.height > target_ratio:
    width = round(image.height * target_ratio)
    left = (image.width - width) // 2
    image = image.crop((left, 0, left + width, image.height))
else:
    height = round(image.width / target_ratio)
    top = (image.height - height) // 2
    image = image.crop((0, top, image.width, top + height))
image = image.resize((1440, 900), Image.Resampling.LANCZOS)

far = ImageEnhance.Brightness(image.filter(ImageFilter.GaussianBlur(2.2))).enhance(0.62).convert("RGBA")
soft = image.filter(ImageFilter.GaussianBlur(10))
difference = ImageChops.difference(image, soft).convert("L").point(lambda p: min(210, p * 3))
middle = image.copy().convert("RGBA")
middle.putalpha(difference)

brightness = image.convert("L")
near_alpha = brightness.point(lambda p: 0 if p < 92 else min(170, (p - 92) * 3))
near = ImageEnhance.Contrast(image).enhance(1.15).convert("RGBA")
near.putalpha(near_alpha)

args.output_prefix.parent.mkdir(parents=True, exist_ok=True)
far.save(f"{args.output_prefix}-far.png", optimize=True)
middle.save(f"{args.output_prefix}-middle.png", optimize=True)
near.save(f"{args.output_prefix}-near.png", optimize=True)
image.resize((1024, 640), Image.Resampling.LANCZOS).save(f"{args.output_prefix}-briefing.png", optimize=True)
