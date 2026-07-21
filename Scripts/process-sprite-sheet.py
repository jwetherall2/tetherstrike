#!/usr/bin/env python3
"""Split an alpha sprite sheet into consistently aligned runtime frames.

Requires Pillow only at production time; it is not a game runtime dependency.
"""

from __future__ import annotations

import argparse
from pathlib import Path
from PIL import Image


def parse_size(value: str) -> tuple[int, int]:
    width, height = value.lower().split("x", 1)
    return int(width), int(height)


def main() -> None:
    parser = argparse.ArgumentParser()
    parser.add_argument("--input", required=True, type=Path)
    parser.add_argument("--output-dir", required=True, type=Path)
    parser.add_argument("--columns", required=True, type=int)
    parser.add_argument("--rows", required=True, type=int)
    parser.add_argument("--canvas", default="256x256", type=parse_size)
    parser.add_argument("--names", required=True, help="Comma-separated names in row-major order")
    args = parser.parse_args()

    image = Image.open(args.input).convert("RGBA")
    names = [name.strip() for name in args.names.split(",") if name.strip()]
    if len(names) != args.columns * args.rows:
        raise SystemExit(f"Expected {args.columns * args.rows} names, received {len(names)}")
    canvas_width, canvas_height = args.canvas
    args.output_dir.mkdir(parents=True, exist_ok=True)

    for index, name in enumerate(names):
        column = index % args.columns
        row = index // args.columns
        left = round(column * image.width / args.columns)
        right = round((column + 1) * image.width / args.columns)
        top = round(row * image.height / args.rows)
        bottom = round((row + 1) * image.height / args.rows)
        cell = image.crop((left, top, right, bottom))
        cell_width, cell_height = cell.size
        scale = min(canvas_width / cell_width, canvas_height / cell_height)
        resized = cell.resize((round(cell_width * scale), round(cell_height * scale)), Image.Resampling.LANCZOS)
        output = Image.new("RGBA", (canvas_width, canvas_height), (0, 0, 0, 0))
        output.alpha_composite(resized, ((canvas_width - resized.width) // 2, (canvas_height - resized.height) // 2))
        output.save(args.output_dir / f"{name}.png", optimize=True)


if __name__ == "__main__":
    main()
