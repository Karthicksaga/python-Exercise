"""Paint ``assets/shops/shop_atlas.png``: the shared albedo atlas of every shop asset.

    python -I tools/blender/shops/build_atlas.py D:/tmp-build/shops-src

(the argument is the folder ``fetch_polyhaven.py`` filled). Needs Pillow and numpy. Model cells are
the Poly Haven 1k diffuse with the ambient occlusion of its ARM map multiplied in, downsampled;
printed words, labels and stickers are painted out (``CLEAN``). The other cells are cut from the
CC0 photographs already in the project (``assets/buildings/proto_real/textures_src``), from Poly
Haven fabric photographs, or painted here. The layout is ``layout.py``.
"""
from __future__ import annotations

import json
import sys
from pathlib import Path

HERE = Path(__file__).resolve().parent
sys.path.insert(0, str(HERE))  # -I leaves the script's folder out; it is the project's own folder
sys.dont_write_bytecode = True

import numpy as np  # noqa: E402
from PIL import Image, ImageDraw, ImageFilter  # noqa: E402

import layout as L  # noqa: E402

ROOT = HERE.parents[2]
PHOTOS = ROOT / "assets" / "buildings" / "proto_real" / "textures_src"
OUT = ROOT / "assets" / "shops" / "shop_atlas.png"

# printed words, logos and stickers of the source diffuses, as fractions (x0, y0, x1, y1)
CLEAN = {
    "medical_box": [(0.17, 0.62, 0.285, 0.87)],
    "boombox": [(0.0, 0.09, 0.42, 0.16), (0.52, 0.36, 0.67, 0.52), (0.71, 0.49, 0.85, 0.67), (0.69, 0.74, 0.84, 0.89)],
    "small_lpg_tank": [(0.61, 0.21, 0.77, 0.33), (0.57, 0.72, 0.80, 0.87)],
    "television_02": [(0.10, 0.31, 0.22, 0.38)],
    "plastic_jerrycan": [(0.06, 0.50, 0.28, 0.64), (0.40, 0.80, 0.52, 0.94), (0.11, 0.15, 0.40, 0.29)],
    "plastic_thermos": [(0.73, 0.84, 1.0, 1.0)],
    "cardboard_box_01": [(0.10, 0.05, 0.56, 0.37)],
    "spray_paint_bottles": [(0.0, 0.43, 0.765, 0.93, "#d6d6d2")],
    "stationery_supplies": [(0.36, 0.07, 0.50, 0.13), (0.22, 0.12, 0.40, 0.18), (0.19, 0.34, 0.37, 0.40), (0.945, 0.35, 0.995, 0.50), (0.84, 0.83, 0.91, 0.97)],
    "tire_pump": [(0.545, 0.50, 0.645, 0.96), (0.77, 0.0, 0.84, 0.10)],
    "measuring_tape_01": [(0.53, 0.23, 0.72, 0.43)],
    "adjustable_wrench": [(0.32, 0.19, 0.56, 0.25)],
    "pipe_wrench": [(0.04, 0.02, 0.10, 0.40), (0.30, 0.02, 0.36, 0.40)],
    "small_oil_can_01": [(0.52, 0.14, 0.61, 0.24)],
    "BarberShopChair_01": [(0.32, 0.05, 0.70, 0.18)],
    "book_encyclopedia_set_01": [(0.58, 0.0, 1.0, 0.15, "blur")],
    "metal_tool_chest": [(0.25, 0.28, 0.32, 0.43)],
}

RNG = np.random.default_rng(1208)


def hexf(h: str) -> np.ndarray:
    return np.array([int(h[i:i + 2], 16) for i in (1, 3, 5)], dtype=np.float32) / 255.0


def load(path: Path, size: int) -> np.ndarray:
    return np.asarray(Image.open(path).convert("RGB").resize((size, size), Image.LANCZOS), dtype=np.float32) / 255.0


def photo(name: str, size: int, crop: float = 1.0, ox: float = 0.0, oy: float = 0.0) -> np.ndarray:
    img = Image.open(PHOTOS / f"{name}.jpg").convert("RGB")
    w, h = img.size
    box = (int(ox * w), int(oy * h), int(ox * w + crop * w), int(oy * h + crop * h))
    return np.asarray(img.crop(box).resize((size, size), Image.LANCZOS), dtype=np.float32) / 255.0


def tint(a: np.ndarray, colour: str, amount: float = 1.0, gain: float = 1.0) -> np.ndarray:
    lum = a.mean(axis=2, keepdims=True)
    lum = lum / max(float(lum.mean()), 1e-3)
    return np.clip((a * (1 - amount) + lum * hexf(colour) * amount) * gain, 0, 1)


def noise(size: int, grain: int, seed: int) -> np.ndarray:
    r = np.random.default_rng(seed)
    small = (r.random((grain, grain)) * 255).astype(np.uint8)
    return np.asarray(Image.fromarray(small).resize((size, size), Image.BICUBIC), dtype=np.float32)[..., None] / 255.0


def solid(size: int, colour: str, grain: float = 0.05, seed: int = 3) -> np.ndarray:
    a = np.ones((size, size, 3), dtype=np.float32) * hexf(colour)
    return np.clip(a * (1 - grain + 2 * grain * noise(size, size // 2, seed)), 0, 1)


def to_img(a: np.ndarray) -> Image.Image:
    return Image.fromarray((np.clip(a, 0, 1) * 255 + 0.5).astype(np.uint8))


def arr(i: Image.Image) -> np.ndarray:
    return np.asarray(i.convert("RGB"), dtype=np.float32) / 255.0


def rgb(h: str) -> tuple[int, int, int]:
    return tuple(int(h[i:i + 2], 16) for i in (1, 3, 5))


# ------------------------------------------------------------------ model cells

def model_cell(root: Path, asset: str, image: str, size: int) -> np.ndarray:
    folder = root / asset / "textures"
    diff_path = folder / f"{image}_diff_1k.jpg"
    if not diff_path.exists():
        diff_path = folder / f"{image}_diff_1k.png"
    full = Image.open(diff_path)
    alpha = np.asarray(full.convert("RGBA").resize((1024, 1024)), dtype=np.float32)[..., 3:] / 255.0
    a = arr(full.convert("RGB").resize((1024, 1024), Image.LANCZOS)).copy()
    a *= 0.25 + 0.75 * alpha  # cut-outs read as shadow in the opaque material
    for x0, y0, x1, y1, *how in CLEAN.get(asset, []):
        X0, Y0, X1, Y1 = int(x0 * 1024), int(y0 * 1024), int(x1 * 1024), int(y1 * 1024)
        if how == ["blur"]:
            a[Y0:Y1, X0:X1] = arr(to_img(a[Y0:Y1, X0:X1]).filter(ImageFilter.GaussianBlur(7)))
            continue
        if how:
            a[Y0:Y1, X0:X1] = hexf(how[0]) * (0.96 + 0.08 * noise(1024, 256, 9)[Y0:Y1, X0:X1])
            continue
        ring = np.concatenate([a[max(0, Y0 - 8):Y0, X0:X1].reshape(-1, 3), a[Y1:Y1 + 8, X0:X1].reshape(-1, 3),
                               a[Y0:Y1, max(0, X0 - 8):X0].reshape(-1, 3), a[Y0:Y1, X1:X1 + 8].reshape(-1, 3)])
        colour = np.median(ring, axis=0)
        a[Y0:Y1, X0:X1] = colour * (0.96 + 0.08 * noise(1024, 256, 9)[Y0:Y1, X0:X1])
    arm = folder / f"{image}_arm_1k.jpg"
    if not arm.exists():
        arm = folder / f"{asset}_arm_1k.jpg"
    if arm.exists():
        m = load(arm, 1024)
        ao = m[..., 0:1]
        a *= 0.2 + 0.8 * ao
        a *= 1.0 + 0.25 * np.clip((m[..., 2:3] - 0.5) * 2, 0, 1)  # metals read flat without reflections
    if asset == "cement_bag":
        a = tint(photo("hessian_380", 1024), "#b59a6a") * (0.3 + 0.7 * load(arm, 1024)[..., 0:1])
    if asset == "medical_box":  # green case to the game's teal
        green = (a[..., 1] > a[..., 0] * 1.25) & (a[..., 1] > a[..., 2] * 0.95)
        v = a[green].mean(axis=1, keepdims=True)
        a[green] = np.clip(v / 0.2 * hexf("#1f7f78"), 0, 1)
    if asset == "oil_tin":  # a painted edible-oil tin, gold coloured, no label
        a = tint(a, "#b8913a", 0.85, 2.1)
    if asset == "metal_jerrycan":  # a clean red can
        a = np.clip(a * np.array([1.05, 0.75, 0.75], dtype=np.float32) * 1.1, 0, 1)
    gain = {"food_apple_01": 1.25, "food_pomegranate_01": 1.25, "lemon": 1.3, "food_lime_01": 1.25, "yellow_onion": 1.2, "sweet_potato": 1.15}
    a = np.clip(a * gain.get(asset, 1.0), 0, 1)
    return arr(to_img(a).resize((size, size), Image.LANCZOS))


# ------------------------------------------------------------------ painted cells

def fish(kind: str, size: int) -> np.ndarray:
    """u along the body (head left), v round it: top and bottom rows are the back, middle the belly."""
    v = (np.arange(size) + 0.5) / size
    side = np.abs(v - 0.5) * 2  # 1 at the back, 0 at the belly
    stops = [(0.0, "#d9d8d0"), (0.3, "#aab4ba"), (0.55, "#6f7f8a"), (0.8, "#36474f"), (1.0, "#1b272d")]
    if kind == "fish_red":
        stops = [(0.0, "#e7d6c8"), (0.35, "#dc9c86"), (0.62, "#c35a48"), (0.82, "#8e3328"), (1.0, "#5b221d")]
    col = np.stack([np.interp(side, [s for s, _ in stops], [hexf(c)[k] for _, c in stops]) for k in range(3)], axis=1)
    a = np.repeat(col[:, None, :], size, axis=1).astype(np.float32)
    img = to_img(a)
    d = ImageDraw.Draw(img, "RGBA")
    step = size // 32
    for j in range(0, size // step + 1):
        for i in range(int(size * 0.24) // step, size // step):
            x, y = i * step + (j % 2) * step // 2, j * step
            d.arc([x - step // 2, y - step // 2, x + step // 2, y + step // 2], 300, 60, fill=(40, 50, 60, 70), width=1)
            d.arc([x - step // 2 - 1, y - step // 2, x + step // 2 - 1, y + step // 2], 310, 50, fill=(255, 255, 255, 60), width=1)
    for centre in (0.30, 0.70):  # one flank each
        y = int(centre * size)
        d.line([(int(size * 0.22), y), (int(size * 0.9), y)], fill=(70, 80, 90, 90), width=1)
        x, ey = int(size * 0.10), int((0.22 if centre < 0.5 else 0.78) * size)
        r = int(size * 0.035)
        d.ellipse([x - r, ey - r, x + r, ey + r], fill=(215, 205, 150, 255))
        d.ellipse([x - r // 2 - 1, ey - r // 2 - 1, x + r // 2 + 1, ey + r // 2 + 1], fill=(10, 10, 12, 255))
        d.arc([int(size * 0.06), ey - int(size * 0.12), int(size * 0.23), ey + int(size * 0.20)], 290, 70, fill=(60, 55, 55, 170), width=2)
    d.line([(0, int(size * 0.34)), (int(size * 0.07), int(size * 0.40))], fill=(50, 40, 40, 160), width=2)
    d.line([(0, int(size * 0.66)), (int(size * 0.07), int(size * 0.60))], fill=(50, 40, 40, 160), width=2)
    d.rectangle([int(size * 0.92), 0, size, size], fill=(60, 66, 70, 110))
    a = arr(img)
    wet = photo("metal_plate", size, 0.5)
    a *= 0.82 + 0.36 * wet.mean(axis=2, keepdims=True) / max(float(wet.mean()), 1e-3) * 0.5
    a += np.clip(noise(size, 48, 21) - 0.72, 0, 1) * 0.5 * (1 - side[:, None, None])
    return np.clip(a, 0, 1)


def carrom(size: int) -> np.ndarray:
    base = tint(photo("worn_planks", size, 0.7), "#d9bd86", 0.85)
    base = base * 0.35 + hexf("#dcc08a") * 0.65
    img = to_img(base)
    d = ImageDraw.Draw(img)
    s = size
    ink, red = rgb("#3a2418"), rgb("#9a2f22")

    def circle(cx, cy, r, **kw):
        d.ellipse([(cx - r) * s, (cy - r) * s, (cx + r) * s, (cy + r) * s], **kw)
    for cx, cy in ((0.07, 0.07), (0.93, 0.07), (0.07, 0.93), (0.93, 0.93)):
        circle(cx, cy, 0.06, fill=rgb("#120c08"), outline=rgb("#6b4526"), width=3)
    for k in (0.17, 0.215):  # base lines on the four sides
        d.line([(0.23 * s, k * s), (0.77 * s, k * s)], fill=ink, width=2)
        d.line([(0.23 * s, (1 - k) * s), (0.77 * s, (1 - k) * s)], fill=ink, width=2)
        d.line([(k * s, 0.23 * s), (k * s, 0.77 * s)], fill=ink, width=2)
        d.line([((1 - k) * s, 0.23 * s), ((1 - k) * s, 0.77 * s)], fill=ink, width=2)
    for a, b in ((0.23, 0.1925), (0.77, 0.1925), (0.23, 0.8075), (0.77, 0.8075)):
        circle(a, b, 0.025, fill=red)
        circle(b, a, 0.025, fill=red)
    circle(0.5, 0.5, 0.15, outline=ink, width=3)
    circle(0.5, 0.5, 0.125, outline=red, width=2)
    circle(0.5, 0.5, 0.032, fill=red, outline=ink)
    for dx, dy in ((1, 1), (-1, 1), (1, -1), (-1, -1)):
        d.line([((0.5 + dx * 0.19) * s, (0.5 + dy * 0.19) * s), ((0.5 + dx * 0.37) * s, (0.5 + dy * 0.37) * s)], fill=ink, width=2)
        circle(0.5 + dx * 0.19, 0.5 + dy * 0.19, 0.012, fill=ink)
    return arr(img)


def tiles(size: int, nx: int, ny: int, back: str, draw) -> np.ndarray:
    img = Image.new("RGB", (size, size), rgb(back))
    d = ImageDraw.Draw(img, "RGBA")
    r = np.random.default_rng(nx * 100 + ny)
    w, h = size / nx, size / ny
    for j in range(ny):
        for i in range(nx):
            draw(d, r, i * w, j * h, w, h)
    return arr(img)


def pick(r, options):
    return rgb(options[int(r.integers(len(options)))])


def books(size: int) -> np.ndarray:
    img = Image.new("RGB", (size, size), (40, 28, 20))
    d = ImageDraw.Draw(img)
    r = np.random.default_rng(7)
    x = 0
    while x < size:
        w = int(r.integers(9, 22))
        c = pick(r, ["#6e2430", "#23406a", "#2f5a3a", "#a87b2c", "#4a3a2a", "#8a8070", "#a23d2a", "#d8ccb0"])
        top = int(r.integers(0, size // 7))
        d.rectangle([x, top, x + w - 2, size], fill=c)
        for k in (0.2, 0.78):
            d.rectangle([x, top + int((size - top) * k), x + w - 2, top + int((size - top) * k) + 3], fill=(190, 160, 90))
        x += w
    return np.clip(arr(img) * (0.85 + 0.3 * noise(size, 64, 5)), 0, 1)


def sweets(size: int) -> np.ndarray:
    """Four quarters: laddus, silvered diamonds, coils, yellow squares."""
    h = size // 2
    img = Image.new("RGB", (size, size), (150, 152, 150))
    d = ImageDraw.Draw(img)
    for j in range(5):
        for i in range(5):
            x, y = i * h / 5 + 2, j * h / 5 + 2
            d.ellipse([x, y, x + h / 5 - 4, y + h / 5 - 4], fill=(214, 132, 30))
            d.ellipse([x + 4, y + 3, x + 12, y + 10], fill=(238, 170, 60))
            X = h + x
            c = h / 10
            d.polygon([(X + c, y), (X + 2 * c - 3, y + c), (X + c, y + 2 * c - 4), (X - 1, y + c)], fill=(222, 214, 190))
            Y = h + y
            for k in range(3):
                d.ellipse([x + k * 3, Y + k * 3, x + h / 5 - 4 - k * 3, Y + h / 5 - 4 - k * 3], outline=(224, 110, 22), width=2)
            d.rectangle([X, Y, X + h / 5 - 5, Y + h / 5 - 5], fill=(216, 168, 62))
            d.rectangle([X + 2, Y + 2, X + h / 5 - 8, Y + 6], fill=(236, 196, 96))
    return np.clip(arr(img) * (0.85 + 0.3 * noise(size, 128, 12)), 0, 1)


def glass_streaks(a: np.ndarray) -> np.ndarray:
    size = a.shape[0]
    x = (np.arange(size) + 0.5) / size
    shine = (np.exp(-((x - 0.18) / 0.035) ** 2) * 0.45 + np.exp(-((x - 0.68) / 0.015) ** 2) * 0.3
             + np.exp(-((x - 0.43) / 0.01) ** 2) * 0.15)
    return np.clip(a + shine[None, :, None] * (1 - a), 0, 1)


def jar(size: int, back: str, colours: list[str], shape: str) -> np.ndarray:
    def draw(d, r, x, y, w, h):
        c = pick(r, colours)
        ox, oy = r.random() * 5 - 2, r.random() * 5 - 2
        if shape == "round":
            d.ellipse([x + ox, y + oy, x + ox + w * 1.1, y + oy + h * 1.1], fill=c, outline=(60, 35, 10))
        elif shape == "coil":
            d.ellipse([x + ox, y + oy, x + ox + w * 1.2, y + oy + h * 1.2], outline=c, width=3)
        else:
            d.line([(x + ox, y + oy), (x + ox + (r.random() - 0.5) * w * 3, y + oy + (r.random() - 0.3) * h * 2)], fill=c, width=3)
    n = 20 if shape == "line" else 9
    return glass_streaks(tiles(size, n, n, back, draw))


def packets(size: int) -> np.ndarray:
    """Sixteen plain printed pouches, each its own way: bands, a window, a corner; no words."""
    def draw(d, r, x, y, w, h):
        colours = ["#b8402e", "#d99426", "#2f7a52", "#2d5d9c", "#7a3f72", "#c9b23a", "#d8d2c2", "#1f7f78"]
        d.rectangle([x + 2, y + 2, x + w - 3, y + h - 3], fill=pick(r, colours))
        d.rectangle([x + 2, y + 2, x + w - 3, y + 5], fill=(205, 208, 212))
        second, style = pick(r, colours), int(r.integers(4))
        if style == 0:
            d.rectangle([x + 2, y + h * 0.5, x + w - 3, y + h * 0.72], fill=second)
        elif style == 1:
            d.rounded_rectangle([x + w * 0.2, y + h * 0.45, x + w * 0.8, y + h * 0.82], 3, fill=(214, 168, 84))
        elif style == 2:
            d.polygon([(x + 2, y + h - 3), (x + w - 3, y + h * 0.35), (x + w - 3, y + h - 3)], fill=second)
        else:
            for k in range(3):
                d.line([(x + 4, y + h * (0.3 + 0.17 * k)), (x + w - 5, y + h * (0.22 + 0.17 * k))], fill=second, width=2)
        d.line([(x + 5, y + 7), (x + 8, y + h - 7)], fill=(255, 255, 255, 90), width=2)
    return np.clip(tiles(size, 4, 4, "#3a3530", draw) * (0.88 + 0.22 * noise(size, 16, 60)), 0, 1)


def magazines(size: int) -> np.ndarray:
    """Sixteen magazine covers: a soft picture and a plain masthead bar, no words, no faces."""
    def draw(d, r, x, y, w, h):
        skies = ["#7fa8c8", "#d8a070", "#8a6a98", "#5a8a6a", "#c8c0a8", "#a85048"]
        lands = ["#3f6a38", "#8a6a3a", "#2d4a6a", "#6a3030", "#b89850"]
        d.rectangle([x + 1, y + 1, x + w - 2, y + h - 2], fill=pick(r, skies))
        d.polygon([(x + 1, y + h * 0.7), (x + w * 0.35, y + h * 0.45), (x + w * 0.65, y + h * 0.68), (x + w - 2, y + h * 0.5),
                   (x + w - 2, y + h - 2), (x + 1, y + h - 2)], fill=pick(r, lands))
        d.ellipse([x + w * 0.55, y + h * 0.28, x + w * 0.72, y + h * 0.42], fill=(236, 222, 170))
        d.rectangle([x + 3, y + 4, x + w * r.uniform(0.6, 0.92), y + 9], fill=pick(r, ["#f0ece0", "#e8b828", "#c83828"]))
        d.rectangle([x + 3, y + h - 8, x + w * r.uniform(0.35, 0.6), y + h - 6], fill=(240, 236, 224))
    soft = to_img(tiles(size, 4, 4, "#e8e4da", draw)).filter(ImageFilter.GaussianBlur(0.7))
    return np.clip(arr(soft) * (0.9 + 0.18 * noise(size, 24, 61)), 0, 1)


def medboxes(size: int) -> np.ndarray:
    def draw(d, r, x, y, w, h):
        d.rectangle([x + 1, y + 2, x + w - 2, y + h - 2], fill=pick(r, ["#eef0ec", "#e6e9e4", "#dfe8ea", "#f2eee2"]))
        c = pick(r, ["#1f7f78", "#3f8fb0", "#7fc1b5", "#d98a3a", "#6c7fb8"])
        top = y + h * (0.55 if r.random() < 0.5 else 0.12)
        d.rectangle([x + 1, top, x + w - 2, top + h * 0.22], fill=c)
    return tiles(size, 5, 4, "#6e6a62", draw)


def cartons(size: int) -> np.ndarray:
    def draw(d, r, x, y, w, h):
        c = pick(r, ["#b08a5a", "#c29c68", "#2d5d9c", "#d8d2c2", "#a83226", "#1f7f78", "#d9a326"])
        d.rectangle([x + 2, y + 2, x + w - 3, y + h - 2], fill=c)
        d.rectangle([x + 2, y + h * 0.42, x + w - 3, y + h * 0.58], fill=(228, 222, 204, 170))
    return tiles(size, 4, 4, "#4a3c2c", draw)


def phones(size: int) -> np.ndarray:
    """Eight lit screens (4 x 2), plain wallpapers with a few soft tiles: no words, no icons of anyone."""
    img = Image.new("RGB", (size, size), (14, 15, 17))
    pairs = [("#2f6fd0", "#8ad0e8"), ("#d0662f", "#f0c070"), ("#5a2f90", "#d07ab0"), ("#1f7f78", "#a8e0c0")]
    w, h = size // 4, size // 2
    for k in range(8):
        top, bottom = (hexf(c) for c in pairs[(k + k // 4) % 4])
        t = np.linspace(0, 1, h - 12)[:, None, None]
        panel = to_img(np.repeat(top * (1 - t) + bottom * t, w - 8, axis=1))
        d = ImageDraw.Draw(panel, "RGBA")
        for i in range(6):
            x, y = 3 + (i % 3) * (w - 12) // 3, h - 28 + (i // 3) * -9
            d.rounded_rectangle([x, y, x + 5, y + 5], 2, fill=(255, 255, 255, 150))
        img.paste(panel, ((k % 4) * w + 4, (k // 4) * h + 6))
    return arr(img)


def flowers(size: int, back: str, petals: list[str], step: int) -> np.ndarray:
    img = Image.new("RGB", (size, size), rgb(back))
    d = ImageDraw.Draw(img)
    r = np.random.default_rng(size + step)
    for _ in range(size * size // (step * step) * 3):
        x, y = r.integers(-4, size), r.integers(-4, size)
        s = r.integers(step // 2 + 2, step + 3)
        d.ellipse([x, y, x + s, y + s * r.uniform(0.6, 1.0)], fill=pick(r, petals))
    return arr(img)


def glass_case(size: int) -> np.ndarray:
    """The front of a showcase counter: a wooden frame, two panes, dim shelves of goods behind."""
    img = Image.new("RGB", (size, size), (40, 46, 46))
    d = ImageDraw.Draw(img)
    r = np.random.default_rng(31)
    for row in (0.40, 0.72):
        y = int(row * size)
        x = 8
        while x < size - 20:
            w, h = int(r.integers(12, 28)), int(r.integers(18, 44))
            c = np.array(pick(r, ["#8a5a40", "#a08850", "#57705c", "#52687e", "#a8a294", "#7a6a58"])) * 0.55
            d.rectangle([x, y - h, x + w - 3, y], fill=tuple(int(v) for v in c))
            x += w
        d.rectangle([0, y, size, y + 4], fill=(150, 168, 170))
    a = arr(img.filter(ImageFilter.GaussianBlur(1.4))) * (0.8 + 0.4 * noise(size, 48, 32))
    xx, yy = np.meshgrid(np.arange(size), np.arange(size))
    for offset, width, strength in ((70, 14, 0.10), (190, 4, 0.14), (330, 22, 0.06)):
        a += (np.abs(xx + yy * 0.6 - offset) < width)[..., None] * strength
    frame = tint(photo("worn_planks", size, 0.5), "#6b4526", 0.8)
    mask = np.zeros((size, size), dtype=bool)
    mask[:14] = mask[-34:] = True
    mask[:, :10] = mask[:, -10:] = mask[:, size // 2 - 5:size // 2 + 5] = True
    a[mask] = frame[mask]
    return np.clip(a, 0, 1)


def painted(key: str, size: int, root: Path) -> np.ndarray:
    if key == "sw":
        a = np.zeros((size, size, 3), dtype=np.float32)
        step = size // 8
        for i, h in enumerate(L.SWATCHES.values()):
            y, x = (i // 8) * step, (i % 8) * step
            a[y:y + step, x:x + step] = hexf(h)
        return np.clip(a * (0.96 + 0.08 * noise(size, 96, 2)), 0, 1)
    if key == "wood":
        return tint(photo("worn_planks", size), "#a8784a", 0.55, 1.05)
    if key == "wood_dark":
        return tint(photo("worn_planks", size, 0.8), "#5a3820", 0.75)
    if key == "ply_paint":  # painted plywood front, teal with scuffs
        a = tint(photo("painted_metal_shutter", size, 0.35, 0.1, 0.1), "#4d8f88", 0.9)
        a = a * 0.4 + solid(size, "#4d8f88", 0.07) * 0.6
        a[int(size * 0.80):] *= 0.72
        a[:6] *= 0.6
        for x in (0, size // 2, size - 3):
            a[:, x:x + 3] *= 0.7
        return np.clip(a * (0.85 + 0.3 * noise(size, 12, 4)), 0, 1)
    if key == "steel":
        a = photo("metal_plate", size, 0.4).mean(axis=2, keepdims=True)
        grain = noise(size, size // 2, 8)
        grain = np.asarray(to_img(np.repeat(grain, 3, axis=2)).filter(ImageFilter.BoxBlur(0)).resize((size // 8, size)).resize((size, size)), dtype=np.float32)[..., :1] / 255.0
        y = np.linspace(0, 1, size)[:, None, None]
        return np.clip(np.ones((size, size, 3), dtype=np.float32) * (0.56 + 0.2 * np.sin(y * 5.5) + 0.25 * (a - a.mean()) + 0.12 * (grain - 0.5)) * np.array([0.98, 1.0, 1.03], dtype=np.float32), 0, 1)
    if key == "tin":
        return tint(photo("corrugated_iron_02", size), "#b7bcc0", 0.5, 1.05)
    if key == "shutter":
        return tint(photo("painted_metal_shutter", size), "#8a9298", 0.6)
    if key == "floor_red":
        return tint(photo("terracotta_floor_tiles", size), "#9a4a34", 0.45)
    if key == "floor_con":
        return photo("concrete_floor_worn_001", size)
    if key in ("wall_back", "wall_side"):
        base = tint(photo("white_plaster_02", size), "#e4d6b4" if key == "wall_back" else "#b4cdbc", 0.92, 1.0)
        v = np.linspace(0, 1, size)[:, None, None]
        grime = np.clip((v - 0.55) * 2.2, 0, 1) * (0.5 + noise(size, 20, 6))
        base *= 1 - 0.28 * np.clip(grime, 0, 1) * np.array([0.8, 0.95, 1.1], dtype=np.float32)
        base *= 0.93 + 0.1 * noise(size, 6, 14)
        return np.clip(base, 0, 1)
    if key == "hessian":
        return tint(photo("hessian_380", size, 0.5), "#b3935f", 0.85)
    if key == "tarp":  # sun-faded blue and cream stripes over a woven photo
        weave = photo("hessian_380", size, 0.6).mean(axis=2, keepdims=True)
        weave = weave / weave.mean()
        x = np.arange(size) / size
        stripe = (np.floor(x * 8) % 2 == 0)[None, :, None]
        col = np.where(stripe, hexf("#4f86b4"), hexf("#c9cdc4"))
        a = col * (0.8 + 0.2 * weave) * (0.82 + 0.3 * noise(size, 9, 17))
        return np.clip(a.astype(np.float32), 0, 1)
    if key == "apron":
        a = tint(photo("concrete_floor_worn_001", size), "#9b988f", 0.5, 1.05)
        for cx, cy, rad, k in ((0.3, 0.4, 0.09, 0.55), (0.68, 0.55, 0.13, 0.5), (0.55, 0.2, 0.05, 0.6), (0.2, 0.75, 0.07, 0.65)):
            yy, xx = np.mgrid[0:size, 0:size] / size
            dist = np.sqrt((xx - cx) ** 2 + (yy - cy) ** 2)[..., None] + (noise(size, 24, int(cx * 100)) - 0.5) * 0.08
            a = a * (1 - (1 - k) * np.clip((rad - dist) / 0.04, 0, 1))
        return np.clip(a, 0, 1).astype(np.float32)
    if key == "concrete":
        return tint(photo("dirty_concrete", size), "#b5b1a8", 0.4)
    if key in ("fish_silver", "fish_red"):
        return fish(key, size)
    if key == "carrom":
        return carrom(size)
    if key == "glasscase":
        return glass_case(size)
    if key == "books":
        return books(size)
    if key == "sweets":
        return sweets(size)
    if key == "ice":  # crushed ice: many small bright and bluish facets
        img = Image.new("RGB", (size, size), (190, 208, 218))
        d = ImageDraw.Draw(img)
        r = np.random.default_rng(40)
        for _ in range(420):
            x, y, s = r.integers(0, size), r.integers(0, size), r.integers(3, 9)
            pts = [(x + s * np.cos(t) * r.uniform(0.5, 1.2), y + s * np.sin(t) * r.uniform(0.5, 1.2)) for t in np.linspace(0, 6.28, 6)[:-1]]
            d.polygon(pts, fill=pick(r, ["#eef5f8", "#ffffff", "#cfdfe8", "#b4cbd8", "#e2eef2"]))
        return arr(img)
    if key == "tiles":  # glazed white wall tiles with grey grout
        img = to_img(solid(size, "#dcdfd8", 0.03, 56))
        d = ImageDraw.Draw(img)
        for k in range(7):
            d.line([(0, k * size / 6), (size, k * size / 6)], fill=(128, 126, 118), width=1)
            d.line([(k * size / 6, 0), (k * size / 6, size)], fill=(128, 126, 118), width=1)
        return np.clip(arr(img) * (0.86 + 0.22 * noise(size, 7, 57)), 0, 1)
    if key == "tomato":
        a = solid(size, "#b92c1c", 0.06, 41)
        a += np.clip(noise(size, 5, 42) - 0.55, 0, 1) * np.array([0.5, 0.35, 0.0], dtype=np.float32)
        yy, xx = np.mgrid[0:size, 0:size] / size
        a += np.exp(-(((xx % 0.25) - 0.09) ** 2 + ((yy % 0.5) - 0.12) ** 2) / 0.0004)[..., None] * 0.45
        return np.clip(a, 0, 1).astype(np.float32)
    if key == "brinjal":
        a = solid(size, "#4a2050", 0.08, 43)
        x = np.arange(size) / size
        a += (np.exp(-((x % 0.5 - 0.15) / 0.02) ** 2) * 0.3)[None, :, None]
        a[:size // 8] = hexf("#4f6b2c")
        return np.clip(a, 0, 1).astype(np.float32)
    if key == "greens":
        a = tint(photo("leafy_grass", size, 0.5), "#4d8a2a", 0.75, 1.15)
        return a
    if key == "leaf":
        return tint(photo("leafy_grass", size, 0.35, 0.3, 0.3), "#2f6a2c", 0.8, 0.95)
    if key == "drumstick":
        x = np.arange(size) / size
        a = solid(size, "#5d7a2c", 0.1, 44) * (0.8 + 0.35 * np.abs(np.sin(x * 40)))[None, :, None]
        return np.clip(a, 0, 1).astype(np.float32)
    if key == "phones":
        return phones(size)
    if key == "jar_mix":
        return jar(size, "#9a6a22", ["#d8a030", "#e8c060", "#b06a18", "#c8b050", "#7a8a30"], "line")
    if key == "jar_murukku":
        return jar(size, "#7a4a18", ["#e0a850", "#d09038", "#f0c068"], "coil")
    if key == "jar_biscuit":
        return jar(size, "#8a5a28", ["#d9a868", "#c99250", "#e8bc80"], "round")
    if key == "jar_candy":
        return jar(size, "#7a5050", ["#c83038", "#e8a020", "#3a8a48", "#d86898", "#e8d848"], "round")
    if key == "packets":
        return packets(size)
    if key == "magazines":
        return magazines(size)
    if key == "medboxes":
        return medboxes(size)
    if key == "cartons":
        return cartons(size)
    if key == "marigold":
        return flowers(size, "#a8520c", ["#f09010", "#f8b018", "#e87808", "#fcc828"], 8)
    if key == "jasmine":
        return flowers(size, "#a8ac80", ["#f4f2e4", "#fffdf2", "#e6e8cc", "#f8f4dc"], 7)
    if key == "cane":
        v = np.arange(size) / size
        a = tint(photo("bamboo_wall", size, 0.3), "#8a8a3a", 0.8)
        a *= np.where(((v * 5) % 1 < 0.06)[None, :, None], 0.5, 1.0)
        a *= (1 - 0.35 * np.clip(noise(size, 8, 45) - 0.5, 0, 1) * 2 * np.array([0.0, 0.8, 0.2], dtype=np.float32))
        return np.clip(a, 0, 1).astype(np.float32)
    if key == "kerb":
        x = np.arange(size) / size
        col = np.where((np.floor(x * 4) % 2 == 0)[None, :, None], hexf("#d9b021"), hexf("#1b1b1a"))
        a = col * (0.8 + 0.35 * noise(size, 24, 46)) * (0.9 + 0.2 * photo("dirty_concrete", size))
        return np.clip(a, 0, 1).astype(np.float32)
    if key == "soil":
        return photo("red_laterite_soil_stones", size, 0.4)
    if key == "rubber":
        return np.clip(solid(size, "#232426", 0.18, 47), 0, 1)
    if key == "tea":
        return np.clip(solid(size, "#a9713c", 0.06, 48) + np.clip(noise(size, 40, 49) - 0.6, 0, 1) * 0.6, 0, 1)
    if key == "bread":
        a = solid(size, "#b9782e", 0.1, 50)
        v = np.linspace(0, 1, size)[:, None, None]
        a = a * (1 - v * 0.6) + hexf("#e8c88a") * v * 0.6
        return np.clip(a * (0.85 + 0.3 * noise(size, 20, 51)), 0, 1).astype(np.float32)
    if key == "mirror":
        yy, xx = np.mgrid[0:size, 0:size] / size
        a = hexf("#5f6e74")[None, None, :] + (0.25 * (1 - yy))[..., None] + (0.22 * np.exp(-((xx + yy * 0.5 - 0.45) / 0.08) ** 2))[..., None]
        return np.clip(a, 0, 1).astype(np.float32)
    if key.startswith("heap_"):  # a close-packed pile seen from above, in one swatch colour
        base = hexf(L.SWATCHES[key[5:]])
        img = to_img(np.ones((size, size, 3), dtype=np.float32) * base * 0.45)
        d = ImageDraw.Draw(img)
        r = np.random.default_rng(len(key) * 31 + ord(key[5]))
        step = size / 9
        for j in range(11):
            for i in range(11):
                x = i * step + (j % 2) * step / 2 + r.uniform(-2, 2) - step
                y = j * step * 0.87 + r.uniform(-2, 2) - step
                shade = r.uniform(0.82, 1.12)
                for k, grow in ((0, 1.08), (1, 0.8), (2, 0.42)):
                    c = np.clip(base * shade * (0.8 + 0.2 * k), 0, 1)
                    o, w = k * step * 0.1, step * grow
                    d.ellipse([x + o, y + o * 0.7, x + o + w, y + o * 0.7 + w], fill=tuple(int(v * 255) for v in c))
        return arr(img)
    if key.startswith("crate_"):  # moulded plastic with slots, one wall of a crate
        colour = {"crate_red": "#a8382c", "crate_blue": "#2d5d9c", "crate_green": "#2f7a4a"}[key]
        img = to_img(solid(size, colour, 0.05, 52))
        d = ImageDraw.Draw(img)
        dark = tuple(int(c * 0.28) for c in rgb(colour))
        light = tuple(min(255, int(c * 1.3)) for c in rgb(colour))
        w = size / 7
        for i in range(7):
            for y0, y1 in ((0.2, 0.52), (0.62, 0.86)):
                d.rounded_rectangle([i * w + 3, y0 * size, (i + 1) * w - 3, y1 * size], 4, fill=dark)
        d.rectangle([0, 0, size, size * 0.1], fill=light)
        d.rectangle([0, size * 0.92, size, size], fill=light)
        return np.clip(arr(img) * (0.82 + 0.3 * noise(size, 10, 53)), 0, 1)
    if key == "wicker":
        img = to_img(solid(size, "#5a3d1e", 0.1, 54))
        d = ImageDraw.Draw(img)
        w, h = size / 12, size / 14
        for j in range(14):
            for i in range(13):
                x = i * w + (j % 2) * w / 2 - w / 2
                d.rounded_rectangle([x + 1, j * h + 1, x + w - 1, (j + 1) * h - 1], 4, fill=(172, 128, 72))
                d.line([(x + 3, j * h + 2), (x + w - 3, j * h + 2)], fill=(214, 176, 112), width=1)
        return np.clip(arr(img) * (0.75 + 0.45 * noise(size, 14, 55)), 0, 1)
    fabrics = {"fab_jacquard": ("floral_jacquard", "#a83250"), "fab_quatrefoil": ("quatrefoil_jacquard_fabric", "#2d6a8c"),
               "fab_gingham": ("gingham_check", None), "fab_linen": ("rough_linen", "#c9a23a"),
               "fab_pattern5": ("fabric_pattern_05", None), "fab_pattern7": ("fabric_pattern_07", None),
               "fab_satin": ("crepe_satin", "#2f7040")}
    if key in fabrics:
        asset, colour = fabrics[key]
        path = root / asset / "diff.jpg"
        a = load(path, size) if path.exists() else photo("hessian_380", size)
        return tint(a, colour, 0.9) if colour else a
    raise KeyError(key)


def main() -> None:
    root = Path(sys.argv[1])
    atlas = Image.new("RGB", (L.ATLAS, L.ATLAS), (90, 86, 80))
    missing: list[str] = []
    for key, (x, y, size, _h) in L.CELLS.items():
        inner = size - 2 * L.PAD
        if key.startswith("m:"):
            _m, asset, image = key.split(":")
            if not (root / asset / "info.json").exists():
                missing.append(asset)  # not downloaded yet: the cell stays grey
                continue
            cell = model_cell(root, asset, image, inner)
        else:
            cell = painted(key, inner, root)
        padded = np.pad(cell, ((L.PAD, L.PAD), (L.PAD, L.PAD), (0, 0)), mode="edge")
        atlas.paste(to_img(padded), (x, y))
    OUT.parent.mkdir(parents=True, exist_ok=True)
    atlas.save(OUT, optimize=True)
    print("atlas", OUT, OUT.stat().st_size, "bytes,", len(L.CELLS), "cells, missing:", missing)


if __name__ == "__main__":
    main()
