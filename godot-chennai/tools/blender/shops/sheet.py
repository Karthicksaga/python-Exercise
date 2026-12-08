"""Compose the review renders of ``render_review.py`` into contact sheets.

    python -I tools/blender/shops/sheet.py <render_dir> <out.png> name [name ...]
"""
from __future__ import annotations

import sys
from pathlib import Path

from PIL import Image, ImageDraw


def main() -> None:
    folder, out, names = Path(sys.argv[1]), Path(sys.argv[2]), sys.argv[3:]
    shots = [(n, Image.open(folder / f"{n}.png").convert("RGB")) for n in names if (folder / f"{n}.png").exists()]
    cols = 3 if len(shots) > 4 else 2
    w, h = 600, 480
    rows = (len(shots) + cols - 1) // cols
    sheet = Image.new("RGB", (cols * w, rows * h), (40, 40, 40))
    draw = ImageDraw.Draw(sheet)
    for i, (name, shot) in enumerate(shots):
        shot.thumbnail((w, h), Image.LANCZOS)
        x, y = (i % cols) * w, (i // cols) * h
        sheet.paste(shot, (x, y))
        draw.rectangle([x, y, x + 8 + 7 * len(name), y + 16], fill=(0, 0, 0))
        draw.text((x + 4, y + 3), name, fill=(255, 255, 255))
    sheet.save(out)
    print(out, sheet.size)


if __name__ == "__main__":
    main()
