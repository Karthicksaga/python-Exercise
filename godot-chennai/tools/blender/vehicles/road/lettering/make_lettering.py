"""
Side lettering for the Tamil Nadu government buses (G-1913), drawn with Pillow:

    python3 godot-chennai/tools/blender/vehicles/road/lettering/make_lettering.py

Writes `tn_arasu.png` next to this script: 512 x 128 RGBA, two rows of the words
"தமிழ்நாடு அரசு" ("Government of Tamil Nadu"), the way the state's buses carry them on their sides.
Row 0 (top) is white with a thin dark edge, for dark or strong body colours (blue, red, pink);
row 1 (bottom) is dark brown, for the cream city bus. `buses.py` maps each row onto a decal quad
on both sides of a bus. Words only: no emblem, no corporation name or logo.

Needs Pillow built with libraqm (Tamil shaping: the vowel signs and the conjuncts). The font is
Noto Sans Tamil Bold from `assets/city/noto-sans-tamil-categories.woff2` (SIL OFL 1.1, already in
the repo); the PNG is a rendering of it, so it carries the same licence.
"""
import os

from PIL import Image, ImageDraw, ImageFilter, ImageFont, features

HERE = os.path.dirname(os.path.abspath(__file__))
ROOT = os.path.abspath(os.path.join(HERE, "..", "..", "..", "..", ".."))
FONT = os.path.join(ROOT, "assets", "city", "noto-sans-tamil-categories.woff2")
WORDS = "தமிழ்நாடு அரசு"
W, ROW = 512, 64
INKS = [(255, 255, 255), (64, 22, 8)]


def row(ink, edge):
    assert features.check("raqm"), "Pillow needs libraqm to shape Tamil"
    size = 80
    while True:
        font = ImageFont.truetype(FONT, size, layout_engine=ImageFont.Layout.RAQM)
        x0, y0, x1, y1 = font.getbbox(WORDS)
        if x1 - x0 <= W - 16 and y1 - y0 <= ROW - 8:
            break
        size -= 1
    mask = Image.new("L", (W, ROW), 0)
    ImageDraw.Draw(mask).text(((W - (x1 - x0)) / 2 - x0, (ROW - (y1 - y0)) / 2 - y0), WORDS, font=font, fill=255)
    rgba = Image.new("RGBA", (W, ROW), (*ink, 0))
    if edge:
        # A 2 px dark edge so the white words read on light skies of paint too.
        grown = mask.filter(ImageFilter.MaxFilter(5))
        rgba.paste(Image.new("RGBA", (W, ROW), (20, 20, 24, 255)), (0, 0), grown)
    rgba.paste(Image.new("RGBA", (W, ROW), (*ink, 255)), (0, 0), mask)
    # Straight (not premultiplied) colour under transparent texels, so filtering at the edges stays clean.
    px = rgba.load()
    for y in range(ROW):
        for x in range(W):
            r, g, b, a = px[x, y]
            if a == 0:
                px[x, y] = (20, 20, 24, 0) if edge else (*ink, 0)
    return rgba


def main():
    out = Image.new("RGBA", (W, 2 * ROW))
    out.paste(row(INKS[0], True), (0, 0))
    out.paste(row(INKS[1], False), (0, ROW))
    path = os.path.join(HERE, "tn_arasu.png")
    out.save(path, optimize=True)
    print("wrote", os.path.relpath(path, ROOT))


if __name__ == "__main__":
    main()
