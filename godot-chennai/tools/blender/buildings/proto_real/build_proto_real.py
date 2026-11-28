"""Two prototype "real Chennai" buildings, textured by photo materials instead of flat colours.

    blender -b --factory-startup --python tools/blender/buildings/proto_real/build_proto_real.py

Prototype only (27 Nov 2026, owner's request: buildings that read as Chennai, not boxes). It is
not in the building pack and not a landmark yet: it exists to be looked at in the renderer and on
one plot by the start, and to decide whether the pack should move from vertex colours to photo
atlases. What it draws:

* ``proto_anna_nagar_house``: a 1990s two-storey independent house of Anna Nagar on a 14 x 22 m plot:
  compound wall with a steel gate and name-plate pillar, a car porch under a concrete slab, a
  front verandah with a parapet and square columns, chajja sunshades over every window, steel
  window grills, a staircase tower rising to the terrace, a black overhead tank on a stand, AC
  units, a parapet with a pierced (jaali) band, cream lime-washed plaster with an ochre plinth and
  damp staining low on the walls.
* ``proto_avenue_shops``: a three-storey shop-cum-apartment block of the avenues: four ground-floor
  shops with rolling shutters (two down, two half open), hand-painted boards above them (generic
  words only, no names), a first-floor balcony run with grills and clothes lines, flats above with
  chajjas and grills, an external staircase bay, two water tanks, a hoarding frame and dish on
  the roof, rust streaks under the tank, exposed brick on the side wall.

Materials: CC0 diffuse photographs from Poly Haven (``assets/buildings/proto_real/textures_src``,
see its README) composed into ONE 1024 px atlas per building with the overlays (grime gradients,
grills, boards, shutters) painted on top. Everything else is estimated from how these streets look;
nothing here is a real house or shop. Geometry targets: LOD0 under 6,000 triangles each.

Coordinates in Blender: +X east, +Y north (rear), -Y the street, +Z up; the glTF exporter turns it
into Godot's +X east, +Y up, -Z north.
"""
from __future__ import annotations

import math
import os
import random
import sys
from pathlib import Path

import bmesh
import bpy
import numpy as np
from mathutils import Vector

HERE = Path(__file__).resolve().parent
ROOT = HERE.parents[3]  # godot-chennai/
OUT = ROOT / "assets" / "buildings" / "proto_real"
SRC = OUT / "textures_src"
ATLAS = 1024
CELL = 128  # atlas cells: an 8 x 8 grid

# ------------------------------------------------------------------ atlas painting


def load_photo(name: str) -> np.ndarray:
    """A Poly Haven diffuse JPEG as float RGBA (H, W, 4), top row first."""
    img = bpy.data.images.load(str(SRC / f"{name}.jpg"), check_existing=True)
    w, h = img.size
    px = np.array(img.pixels[:], dtype=np.float32).reshape(h, w, 4)
    return px[::-1]  # Blender stores bottom row first


def fit(photo: np.ndarray, w: int, h: int, scale: float = 1.0, ox: float = 0.0, oy: float = 0.0) -> np.ndarray:
    """A w x h crop of the photo, tiled, resampled by nearest pixel (scale 1 = whole photo)."""
    ph, pw = photo.shape[:2]
    ys = ((np.arange(h) / h * scale + oy) % 1.0 * (ph - 1)).astype(int)
    xs = ((np.arange(w) / w * scale + ox) % 1.0 * (pw - 1)).astype(int)
    return photo[ys][:, xs]


def tint(block: np.ndarray, rgb: tuple[float, float, float], amount: float = 1.0) -> np.ndarray:
    out = block.copy()
    lum = out[..., :3].mean(axis=2, keepdims=True)
    col = np.array(rgb, dtype=np.float32)
    out[..., :3] = out[..., :3] * (1 - amount) + lum * col * amount
    return out


def srgb(h: str) -> tuple[float, float, float]:
    h = h.lstrip("#")
    return tuple(int(h[i:i + 2], 16) / 255.0 for i in (0, 2, 4))


class Sheet:
    def __init__(self) -> None:
        self.px = np.zeros((ATLAS, ATLAS, 4), dtype=np.float32)
        self.px[..., 3] = 1.0
        self.regions: dict[str, tuple[int, int, int, int]] = {}

    def put(self, name: str, cx: int, cy: int, cw: int, ch: int, block: np.ndarray) -> None:
        x0, y0 = cx * CELL, cy * CELL
        w, h = cw * CELL, ch * CELL
        self.px[y0:y0 + h, x0:x0 + w] = block[:h, :w]
        self.regions[name] = (x0, y0, w, h)

    def view(self, name: str) -> np.ndarray:
        x0, y0, w, h = self.regions[name]
        return self.px[y0:y0 + h, x0:x0 + w]

    def uv(self, name: str, u0: float, v0: float, u1: float, v1: float) -> tuple[float, float, float, float]:
        """UV box of a part of a region; v measured from the top of the region (image rows)."""
        x0, y0, w, h = self.regions[name]
        return ((x0 + u0 * w) / ATLAS, 1.0 - (y0 + v1 * h) / ATLAS, (x0 + u1 * w) / ATLAS, 1.0 - (y0 + v0 * h) / ATLAS)

    def save(self, path: Path) -> None:
        img = bpy.data.images.new(path.stem, ATLAS, ATLAS, alpha=True)
        img.pixels = self.px[::-1].ravel().tolist()
        img.filepath_raw = str(path)
        img.file_format = "PNG"
        img.save()


def rect(t: np.ndarray, x0: float, y0: float, x1: float, y1: float, rgb: tuple[float, float, float], a: float = 1.0) -> None:
    h, w = t.shape[:2]
    X0, X1 = int(x0 * w), max(int(x0 * w) + 1, int(x1 * w))
    Y0, Y1 = int(y0 * h), max(int(y0 * h) + 1, int(y1 * h))
    col = np.array(rgb, dtype=np.float32)
    t[Y0:Y1, X0:X1, :3] = t[Y0:Y1, X0:X1, :3] * (1 - a) + col * a


def grime_bottom(t: np.ndarray, strength: float = 0.45, height: float = 0.35) -> None:
    """Damp and dust darkening rising from the bottom of a wall block (the Chennai plinth stain)."""
    h = t.shape[0]
    rows = np.arange(h) / h
    k = np.clip((rows - (1 - height)) / height, 0, 1) ** 1.6 * strength
    noise = np.random.default_rng(3).random(t.shape[1]) * 0.35 + 0.65
    t[..., :3] *= (1 - k[:, None, None] * noise[None, :, None])


def streaks(t: np.ndarray, x: float, width: float, length: float, rgb: tuple[float, float, float], seed: int = 1) -> None:
    """Rust or water streaks hanging down from a point."""
    rng = np.random.default_rng(seed)
    h, w = t.shape[:2]
    for s in range(5):
        xs = int((x + (rng.random() - 0.5) * width) * w)
        ln = int(length * h * (0.5 + rng.random() * 0.5))
        for y in range(ln):
            a = (1 - y / ln) * 0.6
            t[y, max(0, xs - 1):xs + 2, :3] = t[y, max(0, xs - 1):xs + 2, :3] * (1 - a) + np.array(rgb) * a


def grill(t: np.ndarray, x0: float, y0: float, x1: float, y1: float, bars: int = 5, rgb=(0.12, 0.12, 0.13)) -> None:
    """A window: dark glass behind a sill, a steel grill of vertical bars and a diamond."""
    rect(t, x0, y0, x1, y1, (0.10, 0.11, 0.12))
    rect(t, x0, y0, x1, y1 - (y1 - y0) * 0.35, (0.22, 0.26, 0.30), 0.55)  # sky in the upper glass
    for i in range(1, bars):
        x = x0 + (x1 - x0) * i / bars
        rect(t, x - 0.004, y0, x + 0.004, y1, rgb)
    rect(t, x0, y0 + (y1 - y0) * 0.5 - 0.004, x1, y0 + (y1 - y0) * 0.5 + 0.004, rgb)
    rect(t, x0 - 0.01, y1, x1 + 0.01, y1 + 0.03, (0.75, 0.72, 0.66))  # sill


def shutter(t: np.ndarray, x0: float, y0: float, x1: float, y1: float, open_share: float, base: np.ndarray, rgb) -> None:
    """A rolling shutter: slats from the top; below `open_share` of its height the dark shop inside."""
    h, w = t.shape[:2]
    rect(t, x0, y0, x1, y1, (0.05, 0.05, 0.06))
    closed_to = y0 + (y1 - y0) * (1 - open_share)
    Y0, Y1 = int(y0 * h), int(closed_to * h)
    X0, X1 = int(x0 * w), int(x1 * w)
    block = tint(fit(base, X1 - X0, max(1, Y1 - Y0), 0.6), rgb, 0.85)
    t[Y0:Y1, X0:X1] = block
    for y in range(Y0, Y1, 6):
        t[y:y + 1, X0:X1, :3] *= 0.72
    rect(t, x0, closed_to - 0.012, x1, closed_to, (0.25, 0.25, 0.26))


def board(t: np.ndarray, x0: float, y0: float, x1: float, y1: float, bg, fg, words: int, seed: int) -> None:
    """A hand-painted shop board: a coloured field, a border and blocks where the letters go
    (no readable text: the game adds Tamil-first words itself if ever)."""
    rect(t, x0, y0, x1, y1, bg)
    rect(t, x0 + 0.006, y0 + 0.02, x1 - 0.006, y1 - 0.02, fg, 0.0)
    rect(t, x0, y0, x1, y0 + 0.012, fg, 0.9)
    rect(t, x0, y1 - 0.012, x1, y1, fg, 0.9)
    rng = np.random.default_rng(seed)
    cx = x0 + 0.03
    for _ in range(words):
        wd = 0.05 + rng.random() * 0.07
        rect(t, cx, y0 + (y1 - y0) * 0.3, min(x1 - 0.02, cx + wd), y0 + (y1 - y0) * 0.72, fg, 0.95)
        cx += wd + 0.025
        if cx > x1 - 0.06:
            break


def paint_house(sheet: Sheet) -> None:
    plaster = load_photo("plastered_wall_02")
    white = load_photo("white_plaster_02")
    concrete = load_photo("dirty_concrete")
    tiles = load_photo("clay_roof_tiles_02")
    planks = load_photo("worn_planks")
    rust = load_photo("rusty_metal_sheet")
    cream = srgb("#efe3c4")
    ochre = srgb("#b8792f")
    # wall: cream lime wash, grime at the plinth (2 x 2 cells, tiles vertically per storey)
    wall = tint(fit(plaster, 2 * CELL, 2 * CELL, 1.0), cream, 0.8)
    grime_bottom(wall, 0.4, 0.3)
    sheet.put("wall", 0, 0, 2, 2, wall)
    # wall with a window and grill (storey-high bay)
    bay = tint(fit(plaster, 2 * CELL, 2 * CELL, 1.0, 0.3), cream, 0.8)
    rect(bay, 0.18, 0.22, 0.82, 0.30, (0.62, 0.60, 0.56))          # chajja shadow line
    grill(bay, 0.24, 0.30, 0.76, 0.68, 4)
    grime_bottom(bay, 0.35, 0.25)
    sheet.put("bay", 2, 0, 2, 2, bay)
    # plinth: ochre oxide band, stained
    plinth = tint(fit(concrete, 2 * CELL, CELL, 1.0), ochre, 0.85)
    grime_bottom(plinth, 0.5, 0.6)
    sheet.put("plinth", 4, 0, 2, 1, plinth)
    # concrete: slabs, chajjas, columns, parapet
    conc = tint(fit(concrete, 2 * CELL, CELL, 0.8), srgb("#cfc9bd"), 0.7)
    sheet.put("concrete", 4, 1, 2, 1, conc)
    # terrace floor: red oxide tiles, and a weathered flat roof
    terrace = tint(fit(concrete, 2 * CELL, 2 * CELL, 1.3), srgb("#9a4a35"), 0.75)
    for i in range(1, 8):
        rect(terrace, i / 8 - 0.003, 0, i / 8 + 0.003, 1, (0.55, 0.3, 0.22))
        rect(terrace, 0, i / 8 - 0.003, 1, i / 8 + 0.003, (0.55, 0.3, 0.22))
    sheet.put("terrace", 6, 0, 2, 2, terrace)
    # compound wall: white wash over plaster, mossy at the foot, with a band
    cw = tint(fit(white, 2 * CELL, CELL, 1.0), srgb("#f1ece0"), 0.7)
    grime_bottom(cw, 0.55, 0.45)
    rect(cw, 0, 0.0, 1, 0.08, srgb("#a86a3a"))
    sheet.put("compound", 0, 2, 2, 1, cw)
    # gate: steel sheet, two leaves, painted green, rust at the foot
    gate = tint(fit(rust, 2 * CELL, CELL, 0.7), srgb("#2f6d4b"), 0.8)
    for i in range(1, 12):
        rect(gate, i / 12 - 0.003, 0, i / 12 + 0.003, 1, (0.15, 0.3, 0.22))
    rect(gate, 0.495, 0, 0.505, 1, (0.1, 0.1, 0.1))
    grime_bottom(gate, 0.6, 0.35)
    sheet.put("gate", 2, 2, 2, 1, gate)
    # jaali parapet band: cream with a pierced diamond pattern
    jaali = tint(fit(plaster, 2 * CELL, CELL, 0.6), cream, 0.9)
    for i in range(10):
        rect(jaali, i / 10 + 0.03, 0.3, i / 10 + 0.07, 0.7, (0.12, 0.12, 0.12))
    sheet.put("jaali", 4, 2, 2, 1, jaali)
    # tank: black plastic; door: teak planks; tile: a tiled porch roof
    tank = np.zeros((CELL, CELL, 4), dtype=np.float32)
    tank[..., :3] = 0.08
    tank[..., 3] = 1
    for i in range(1, 6):
        rect(tank, 0, i / 6 - 0.01, 1, i / 6 + 0.01, (0.03, 0.03, 0.03))
    sheet.put("tank", 6, 2, 1, 1, tank)
    sheet.put("door", 7, 2, 1, 1, tint(fit(planks, CELL, CELL, 0.5), srgb("#6b3c1f"), 0.75))
    sheet.put("tiles", 0, 3, 2, 1, tint(fit(tiles, 2 * CELL, CELL, 1.0), srgb("#b9593a"), 0.5))
    # ac unit and name plate
    ac = tint(fit(white, CELL, CELL, 0.4), srgb("#e4e2dc"), 0.9)
    for i in range(1, 9):
        rect(ac, 0.1, 0.25 + i * 0.05, 0.9, 0.26 + i * 0.05, (0.6, 0.6, 0.6))
    sheet.put("ac", 2, 3, 1, 1, ac)
    plate = tint(fit(concrete, CELL, CELL, 0.5), srgb("#1b1d22"), 0.9)
    rect(plate, 0.15, 0.4, 0.85, 0.48, (0.85, 0.75, 0.4), 0.9)
    rect(plate, 0.25, 0.56, 0.75, 0.62, (0.85, 0.75, 0.4), 0.9)
    sheet.put("plate", 3, 3, 1, 1, plate)
    sheet.put("concrete_dark", 4, 3, 2, 1, tint(fit(concrete, 2 * CELL, CELL, 0.9, 0.5), srgb("#8f8a80"), 0.8))


def paint_shops(sheet: Sheet) -> None:
    plaster = load_photo("painted_plaster_wall")
    plaster2 = load_photo("plastered_wall_04")
    concrete = load_photo("concrete_wall_006")
    brick = load_photo("red_brick_03")
    shut = load_photo("painted_metal_shutter")
    rust = load_photo("rusty_metal_sheet")
    iron = load_photo("corrugated_iron_02")
    base_col = srgb("#d9d2b8")
    # upper wall: pale yellow distemper, grimy below each chajja
    wall = tint(fit(plaster, 2 * CELL, 2 * CELL, 1.0), base_col, 0.75)
    grime_bottom(wall, 0.3, 0.3)
    sheet.put("wall", 0, 0, 2, 2, wall)
    bay = tint(fit(plaster, 2 * CELL, 2 * CELL, 1.0, 0.4), base_col, 0.75)
    rect(bay, 0.1, 0.2, 0.9, 0.27, (0.55, 0.53, 0.48))
    grill(bay, 0.2, 0.27, 0.8, 0.7, 5)
    streaks(bay, 0.14, 0.04, 0.5, (0.35, 0.33, 0.3), 5)
    grime_bottom(bay, 0.3, 0.2)
    sheet.put("bay", 2, 0, 2, 2, bay)
    # four shop fronts, each 2 cells wide x 2 high: shutters in different states, boards above
    boards = [(srgb("#185e4e"), srgb("#f6e7a8"), 2, 11), (srgb("#a43824"), srgb("#f8f1dc"), 3, 12),
              (srgb("#1e5692"), srgb("#f1efe6"), 2, 13), (srgb("#c68a20"), srgb("#2b1d10"), 3, 14)]
    opens = [0.0, 0.55, 0.0, 0.8]
    shcol = [srgb("#8a9199"), srgb("#5f7a8e"), srgb("#9a8f6a"), srgb("#7a8a7f")]
    for k in range(4):
        front = tint(fit(plaster2, 2 * CELL, 2 * CELL, 0.9, k * 0.2), base_col, 0.6)
        board(front, 0.03, 0.04, 0.97, 0.26, boards[k][0], boards[k][1], boards[k][2], boards[k][3])
        shutter(front, 0.08, 0.3, 0.92, 0.98, opens[k], shut, shcol[k])
        if opens[k] > 0.3:
            rect(front, 0.1, 0.3 + 0.68 * (1 - opens[k]), 0.9, 0.98, (0.32, 0.22, 0.12), 0.85)  # goods and dark inside
            for i in range(6):
                rect(front, 0.12 + i * 0.13, 0.75, 0.2 + i * 0.13, 0.9, (0.75, 0.4 + i * 0.08, 0.2), 0.9)
        rect(front, 0.0, 0.27, 1.0, 0.3, (0.6, 0.58, 0.52))
        grime_bottom(front, 0.35, 0.12)
        sheet.put(f"shop{k}", (k % 4) * 2, 2 + (k // 4) * 2, 2, 2, front)
    # concrete: slabs, chajjas, columns; a darker weathered one for the side and rear
    sheet.put("concrete", 0, 4, 2, 1, tint(fit(concrete, 2 * CELL, CELL, 0.8), srgb("#c9c3b6"), 0.75))
    dark = tint(fit(concrete, 2 * CELL, CELL, 0.9, 0.5), srgb("#8c877d"), 0.85)
    grime_bottom(dark, 0.4, 0.5)
    sheet.put("concrete_dark", 2, 4, 2, 1, dark)
    # side wall: exposed brick, plaster patches, rust streaks under the tank
    side = tint(fit(brick, 2 * CELL, 2 * CELL, 1.2), srgb("#b06a4a"), 0.5)
    patch = tint(fit(plaster2, int(0.6 * 2 * CELL), int(0.5 * 2 * CELL), 0.7), base_col, 0.7)
    side[int(0.45 * 2 * CELL):int(0.95 * 2 * CELL), int(0.2 * 2 * CELL):int(0.8 * 2 * CELL)] = patch
    streaks(side, 0.5, 0.2, 0.9, (0.45, 0.22, 0.1), 9)
    grime_bottom(side, 0.5, 0.3)
    sheet.put("side", 4, 4, 2, 2, side)
    # balcony front: concrete with a painted grill of bars and some cloth hung over it
    bal = tint(fit(concrete, 2 * CELL, CELL, 0.9), srgb("#c2bcae"), 0.8)
    for i in range(1, 24):
        rect(bal, i / 24 - 0.003, 0.0, i / 24 + 0.003, 1.0, (0.12, 0.13, 0.15))
    rect(bal, 0.3, 0.05, 0.45, 0.6, srgb("#b23a4a"), 0.9)
    rect(bal, 0.62, 0.05, 0.7, 0.5, srgb("#3b67a6"), 0.9)
    sheet.put("balcony", 6, 4, 2, 1, bal)
    # tanks (black plastic), roof sheet, hoarding (blank panel), rust
    tank = np.zeros((CELL, CELL, 4), dtype=np.float32)
    tank[..., :3] = 0.07
    tank[..., 3] = 1
    for i in range(1, 6):
        rect(tank, 0, i / 6 - 0.01, 1, i / 6 + 0.01, (0.02, 0.02, 0.02))
    sheet.put("tank", 6, 5, 1, 1, tank)
    sheet.put("sheet", 7, 5, 1, 1, tint(fit(iron, CELL, CELL, 0.7), srgb("#8a8f94"), 0.6))
    hoard = tint(fit(plaster2, 2 * CELL, CELL, 0.5), srgb("#e9e4d6"), 0.9)
    rect(hoard, 0.05, 0.1, 0.95, 0.9, srgb("#d8dfe6"), 0.9)
    rect(hoard, 0.12, 0.3, 0.6, 0.45, srgb("#1e5692"), 0.9)
    rect(hoard, 0.12, 0.55, 0.45, 0.65, srgb("#a43824"), 0.9)
    sheet.put("hoarding", 0, 6, 2, 1, hoard)
    sheet.put("rust", 2, 6, 1, 1, tint(fit(rust, CELL, CELL, 0.7), srgb("#8a4a2a"), 0.5))
    sheet.put("terrace", 3, 6, 2, 1, tint(fit(concrete, 2 * CELL, CELL, 1.4), srgb("#a9a296"), 0.8))
    ac = tint(fit(plaster2, CELL, CELL, 0.4), srgb("#e0ded8"), 0.9)
    for i in range(1, 9):
        rect(ac, 0.1, 0.25 + i * 0.05, 0.9, 0.26 + i * 0.05, (0.55, 0.55, 0.55))
    sheet.put("ac", 5, 6, 1, 1, ac)


# ------------------------------------------------------------------ geometry


class Acc:
    """Triangles with UVs, in one list, becoming one Blender mesh."""

    def __init__(self) -> None:
        self.verts: list[tuple[float, float, float]] = []
        self.faces: list[tuple[int, int, int, int]] = []
        self.uvs: list[tuple[tuple[float, float], ...]] = []
        self.tris = 0

    def quad(self, a, b, c, d, uv: tuple[float, float, float, float], repeat: tuple[float, float] = (1.0, 1.0)) -> None:
        """A quad a-b-c-d (counter-clockwise seen from outside) mapped to the UV box. `repeat`
        (whole numbers) splits it into that many sub-quads across and up, each mapped to the whole
        box: an atlas region cannot be tiled by UVs beyond 1, so the geometry repeats instead."""
        ru, rv = max(1, int(round(repeat[0]))), max(1, int(round(repeat[1])))
        a, b, c, d = (Vector(a), Vector(b), Vector(c), Vector(d))
        u0, v0, u1, v1 = uv
        for j in range(rv):
            for i in range(ru):
                fx0, fx1 = i / ru, (i + 1) / ru
                fy0, fy1 = j / rv, (j + 1) / rv
                p = lambda fx, fy: tuple(a + (b - a) * fx + (d - a) * fy + ((c - b) - (d - a)) * fx * fy)
                k = len(self.verts)
                self.verts += [p(fx0, fy0), p(fx1, fy0), p(fx1, fy1), p(fx0, fy1)]
                self.faces.append((k, k + 1, k + 2, k + 3))
                self.uvs.append(((u0, v0), (u1, v0), (u1, v1), (u0, v1)))
                self.tris += 2

    def box(self, x0, y0, z0, x1, y1, z1, side_uv, top_uv=None, bottom=False, rep_w=1.0, rep_h=1.0) -> None:
        """An axis-aligned box: four sides on `side_uv`, the top on `top_uv` (or the side's)."""
        top_uv = top_uv or side_uv
        self.quad((x0, y0, z0), (x1, y0, z0), (x1, y0, z1), (x0, y0, z1), side_uv, (rep_w, rep_h))  # south
        self.quad((x1, y1, z0), (x0, y1, z0), (x0, y1, z1), (x1, y1, z1), side_uv, (rep_w, rep_h))  # north
        self.quad((x1, y0, z0), (x1, y1, z0), (x1, y1, z1), (x1, y0, z1), side_uv, (rep_w, rep_h))  # east
        self.quad((x0, y1, z0), (x0, y0, z0), (x0, y0, z1), (x0, y1, z1), side_uv, (rep_w, rep_h))  # west
        self.quad((x0, y0, z1), (x1, y0, z1), (x1, y1, z1), (x0, y1, z1), top_uv)
        if bottom:
            self.quad((x0, y1, z0), (x1, y1, z0), (x1, y0, z0), (x0, y0, z0), top_uv)

    def wall(self, a: tuple[float, float], b: tuple[float, float], z0: float, z1: float, uv, rep_w=1.0, rep_h=1.0) -> None:
        """A vertical quad from ground point a to b (outside on the left of a->b)."""
        self.quad((a[0], a[1], z0), (b[0], b[1], z0), (b[0], b[1], z1), (a[0], a[1], z1), uv, (rep_w, rep_h))

    def to_object(self, name: str, material: bpy.types.Material) -> bpy.types.Object:
        mesh = bpy.data.meshes.new(name)
        mesh.from_pydata(self.verts, [], self.faces)
        mesh.update()
        uv_layer = mesh.uv_layers.new(name="UVMap")
        for poly, quad_uv in zip(mesh.polygons, self.uvs):
            for li, uv in zip(poly.loop_indices, quad_uv):
                uv_layer.data[li].uv = uv
        mesh.materials.append(material)
        obj = bpy.data.objects.new(name, mesh)
        bpy.context.scene.collection.objects.link(obj)
        return obj


def ring_wall(acc: Acc, pts, z0, z1, uv, metres_per_repeat=2.0, storey=3.0):
    """Walls round a polygon (counter-clockwise from above = outside faces outward)."""
    n = len(pts)
    for i in range(n):
        a, b = pts[i], pts[(i + 1) % n]
        length = math.dist(a, b)
        acc.wall(a, b, z0, z1, uv, max(1, round(length / metres_per_repeat)), max(1, round((z1 - z0) / storey)))


def bays(acc: Acc, a, b, z0, z1, wall_uv, bay_uv, bay_w=2.6, pad=0.8):
    """A storey-high wall from a to b split into plain wall and window bays."""
    ax, ay = a
    bx, by = b
    length = math.dist(a, b)
    ux, uy = (bx - ax) / length, (by - ay) / length
    n = max(0, int((length - 2 * pad) // (bay_w + 0.8)))
    gap = (length - n * bay_w) / (n + 1) if n else length
    s = 0.0
    for k in range(n):
        s1 = s + gap
        acc.wall((ax + ux * s, ay + uy * s), (ax + ux * s1, ay + uy * s1), z0, z1, wall_uv, max(1, round(gap / 2)), 1)
        s2 = s1 + bay_w
        acc.wall((ax + ux * s1, ay + uy * s1), (ax + ux * s2, ay + uy * s2), z0, z1, bay_uv)
        # chajja over the bay: a thin slab sticking 0.55 m out (the ring is counter-clockwise from
        # above, so the outward normal is to the right of a->b)
        nx, ny = uy, -ux
        zc = z0 + (z1 - z0) * 0.78
        p0 = (ax + ux * (s1 - 0.15), ay + uy * (s1 - 0.15))
        p1 = (ax + ux * (s2 + 0.15), ay + uy * (s2 + 0.15))
        q0 = (p0[0] + nx * 0.55, p0[1] + ny * 0.55)
        q1 = (p1[0] + nx * 0.55, p1[1] + ny * 0.55)
        acc.quad((p1[0], p1[1], zc), (p0[0], p0[1], zc), (q0[0], q0[1], zc), (q1[0], q1[1], zc), CONC)                      # underside
        acc.quad((p0[0], p0[1], zc + 0.1), (p1[0], p1[1], zc + 0.1), (q1[0], q1[1], zc + 0.1), (q0[0], q0[1], zc + 0.1), CONC)  # top
        acc.quad((q0[0], q0[1], zc), (q1[0], q1[1], zc), (q1[0], q1[1], zc + 0.1), (q0[0], q0[1], zc + 0.1), CONC)          # front edge
        s = s2
    acc.wall((ax + ux * s, ay + uy * s), b, z0, z1, wall_uv, max(1, round((length - s) / 2)), 1)


CONC = (0, 0, 1, 1)  # set per building before geometry


def build_house(sheet: Sheet, mat) -> bpy.types.Object:
    global CONC
    W, D = 14.4, 22.4           # plot (east-west x north-south), the street on the south
    bw, bd = 9.6, 12.0          # house block
    bx0 = (W - bw) / 2 - 1.0    # set back from the east boundary, a drive on the west? keep the drive east
    bx0 = 1.2
    by0 = 7.0                   # garden and porch in front
    storey = 3.1
    wall, bay = sheet.uv("wall", 0, 0, 1, 1), sheet.uv("bay", 0, 0, 1, 1)
    CONC = sheet.uv("concrete", 0, 0, 1, 1)
    plinth = sheet.uv("plinth", 0, 0, 1, 1)
    acc = Acc()
    # plinth 0.6 m
    pts = [(bx0, by0), (bx0 + bw, by0), (bx0 + bw, by0 + bd), (bx0, by0 + bd)]
    ring_wall(acc, pts, 0.0, 0.6, plinth, 2.0, 1.0)
    # two storeys of walls with bays on the street (south) and east faces, plain elsewhere
    for f in range(2):
        z0, z1 = 0.6 + f * storey, 0.6 + (f + 1) * storey
        bays(acc, pts[0], pts[1], z0, z1, wall, bay)
        bays(acc, pts[1], pts[2], z0, z1, wall, bay, 2.4)
        acc.wall(pts[2], pts[3], z0, z1, wall, 5, 1)
        bays(acc, pts[3], pts[0], z0, z1, wall, bay, 2.4)
        # floor slab line
        acc.box(bx0 - 0.08, by0 - 0.08, z1 - 0.12, bx0 + bw + 0.08, by0 + bd + 0.08, z1 + 0.05, CONC)
    ztop = 0.6 + 2 * storey
    # terrace, parapet with the jaali band, staircase tower
    acc.quad((bx0, by0, ztop), (bx0 + bw, by0, ztop), (bx0 + bw, by0 + bd, ztop), (bx0, by0 + bd, ztop), sheet.uv("terrace", 0, 0, 1, 1), (3, 4))
    ring_wall(acc, [(bx0 - 0.1, by0 - 0.1), (bx0 + bw + 0.1, by0 - 0.1), (bx0 + bw + 0.1, by0 + bd + 0.1), (bx0 - 0.1, by0 + bd + 0.1)], ztop, ztop + 0.45, CONC, 3.0, 1.0)
    ring_wall(acc, [(bx0 - 0.1, by0 - 0.1), (bx0 + bw + 0.1, by0 - 0.1), (bx0 + bw + 0.1, by0 + bd + 0.1), (bx0 - 0.1, by0 + bd + 0.1)], ztop + 0.45, ztop + 0.9, sheet.uv("jaali", 0, 0, 1, 1), 1.0, 1.0)
    acc.box(bx0 - 0.1, by0 - 0.1, ztop + 0.9, bx0 + bw + 0.1, by0 + bd + 0.1, ztop + 1.0, CONC)
    acc.box(bx0 + bw - 3.2, by0 + bd - 3.0, ztop, bx0 + bw - 0.2, by0 + bd - 0.2, ztop + 2.6, wall, CONC, rep_w=1, rep_h=1)  # stair tower
    acc.box(bx0 + bw - 3.4, by0 + bd - 3.2, ztop + 2.6, bx0 + bw, by0 + bd, ztop + 2.75, CONC)
    # overhead tank on four legs
    acc.box(bx0 + 0.6, by0 + bd - 2.6, ztop, bx0 + 2.4, by0 + bd - 0.8, ztop + 0.9, CONC)  # stand slab-ish
    acc.box(bx0 + 0.7, by0 + bd - 2.5, ztop + 0.9, bx0 + 2.3, by0 + bd - 0.9, ztop + 2.1, sheet.uv("tank", 0, 0, 1, 1))
    # AC units on the east wall
    for z in (3.0, 6.0):
        acc.box(bx0 + bw, by0 + 3.0, z, bx0 + bw + 0.5, by0 + 3.9, z + 0.6, sheet.uv("ac", 0, 0, 1, 1), bottom=True)
    # front verandah: a slab on two square columns, a parapet, a teak door behind
    vx0, vx1, vd = bx0 + 2.4, bx0 + 7.2, 2.2
    acc.box(vx0, by0 - vd, 0.0, vx1, by0, 0.6, plinth)                                   # verandah plinth
    acc.quad((vx0, by0 - vd, 0.6), (vx1, by0 - vd, 0.6), (vx1, by0, 0.6), (vx0, by0, 0.6), sheet.uv("terrace", 0, 0, 1, 1), (2, 1))
    acc.box(vx0, by0 - vd, 0.6, vx1, by0 - vd + 0.15, 1.5, CONC)                         # low parapet
    for cx in (vx0 + 0.15, vx1 - 0.45):
        acc.box(cx, by0 - vd, 0.6, cx + 0.3, by0 - vd + 0.3, 0.6 + storey - 0.2, CONC)
    acc.box(vx0 - 0.3, by0 - vd - 0.4, 0.6 + storey - 0.2, vx1 + 0.3, by0, 0.6 + storey + 0.05, CONC, bottom=True)
    acc.wall((vx0 + 1.6, by0 + 0.01), (vx0 + 2.7, by0 + 0.01), 0.6, 2.75, sheet.uv("door", 0, 0, 1, 1))
    # car porch on the east side: slab on two columns, tiled lean-to over it
    px0, px1 = bx0 + bw + 0.1, W - 0.5
    acc.box(px1 - 0.3, by0 + 0.2, 0.0, px1, by0 + 0.5, 2.7, CONC)
    acc.box(px1 - 0.3, by0 + 5.0, 0.0, px1, by0 + 5.3, 2.7, CONC)
    acc.box(px0, by0 - 0.2, 2.7, px1 + 0.2, by0 + 5.6, 2.85, CONC, bottom=True)
    # sloping tile roof over the porch
    acc.quad((px0, by0 - 0.3, 3.5), (px1 + 0.3, by0 - 0.3, 2.95), (px1 + 0.3, by0 + 5.7, 2.95), (px0, by0 + 5.7, 3.5), sheet.uv("tiles", 0, 0, 1, 1), (3, 2))
    # compound wall 1.5 m with a pillar at each corner and the gate pillars, the steel gate on the drive
    comp = sheet.uv("compound", 0, 0, 1, 1)
    gx0, gx1 = px0 + 0.2, W - 0.4  # gate opening on the drive
    acc.box(0.0, 0.0, 0.0, gx0 - 0.3, 0.2, 1.5, comp, rep_w=5)
    acc.box(gx1 + 0.3, 0.0, 0.0, W, 0.2, 1.5, comp)
    acc.box(0.0, 0.0, 0.0, 0.2, D, 1.5, comp, rep_w=8)
    acc.box(W - 0.2, 0.0, 0.0, W, D, 1.5, comp, rep_w=8)
    acc.box(0.0, D - 0.2, 0.0, W, D, 1.8, comp, rep_w=5)
    for cx in (gx0 - 0.6, gx1 + 0.3):
        acc.box(cx, -0.1, 0.0, cx + 0.3 if cx > gx0 else gx0 - 0.3, 0.4, 1.9, CONC)
    acc.box(gx0 - 0.6, -0.05, 1.9, gx0 - 0.3, 0.35, 2.05, CONC)
    acc.wall((gx0 - 0.3, 0.05), (gx1 + 0.3, 0.05), 0.0, 1.4, sheet.uv("gate", 0, 0, 1, 1))
    acc.wall((gx1 + 0.3, -0.05), (gx0 - 0.3, -0.05), 0.0, 1.4, sheet.uv("gate", 0, 0, 1, 1))
    acc.wall((gx0 - 0.6, -0.11), (gx0 - 0.3, -0.11), 0.9, 1.5, sheet.uv("plate", 0, 0, 1, 1))
    # garden ground and the drive
    acc.quad((0.2, 0.2, 0.01), (W - 0.2, 0.2, 0.01), (W - 0.2, D - 0.2, 0.01), (0.2, D - 0.2, 0.01), sheet.uv("concrete_dark", 0, 0, 1, 1), (4, 6))
    obj = acc.to_object("LOD0", mat)
    print("house LOD0 triangles", acc.tris)
    return obj


def build_shops(sheet: Sheet, mat) -> bpy.types.Object:
    global CONC
    W, D = 12.0, 18.0
    storey = 3.3
    CONC = sheet.uv("concrete", 0, 0, 1, 1)
    wall, bay = sheet.uv("wall", 0, 0, 1, 1), sheet.uv("bay", 0, 0, 1, 1)
    acc = Acc()
    pts = [(0.0, 0.0), (W, 0.0), (W, D), (0.0, D)]
    # ground floor: four shops across the street face, side and rear plain concrete
    g = 3.6
    sw = W / 4
    for k in range(4):
        acc.wall((k * sw, 0.0), ((k + 1) * sw, 0.0), 0.0, g, sheet.uv(f"shop{k}", 0, 0, 1, 1))
    side = sheet.uv("side", 0, 0, 1, 1)
    dark = sheet.uv("concrete_dark", 0, 0, 1, 1)
    acc.wall(pts[1], pts[2], 0.0, g, dark, 5, 1)
    acc.wall(pts[2], pts[3], 0.0, g, dark, 4, 1)
    acc.wall(pts[3], pts[0], 0.0, g, dark, 5, 1)
    # ground floor slab projecting as a sunshade over the shops, carrying the boards' shadow
    acc.box(-0.2, -0.9, g, W + 0.2, D + 0.1, g + 0.25, CONC, bottom=True)
    # first floor: balcony run on the street face, bays on the sides
    z0, z1 = g + 0.25, g + 0.25 + storey
    acc.wall((0.0, 1.4), (W, 1.4), z0, z1, bay, 4, 1)  # recessed wall behind the balcony: windows
    acc.quad((0.0, 0.0, z0), (W, 0.0, z0), (W, 1.4, z0), (0.0, 1.4, z0), sheet.uv("terrace", 0, 0, 1, 1), (4, 1))
    acc.wall((0.0, 0.0), (W, 0.0), z0, z0 + 1.05, sheet.uv("balcony", 0, 0, 1, 1), 2, 1)   # grill parapet
    acc.wall((W, 0.0), (W, 1.4), z0, z0 + 1.05, CONC)
    acc.wall((0.0, 1.4), (0.0, 0.0), z0, z0 + 1.05, CONC)
    bays(acc, (W, 1.4), (W, D), z0, z1, side, bay, 2.4)
    acc.wall(pts[2], pts[3], z0, z1, dark, 4, 1)
    bays(acc, (0.0, D), (0.0, 1.4), z0, z1, side, bay, 2.4)
    acc.box(-0.1, -0.1, z1 - 0.12, W + 0.1, D + 0.1, z1 + 0.05, CONC)
    # second floor: flats with chajjas, full face
    z0, z1 = z1 + 0.05, z1 + 0.05 + storey
    bays(acc, pts[0], pts[1], z0, z1, wall, bay, 2.6)
    bays(acc, pts[1], pts[2], z0, z1, side, bay, 2.4)
    acc.wall(pts[2], pts[3], z0, z1, dark, 4, 1)
    bays(acc, pts[3], pts[0], z0, z1, side, bay, 2.4)
    ztop = z1
    acc.box(-0.1, -0.1, ztop - 0.12, W + 0.1, D + 0.1, ztop + 0.05, CONC)
    # roof: terrace, parapet, stair bay, two tanks, a hoarding frame, a dish, AC units
    acc.quad((0, 0, ztop + 0.05), (W, 0, ztop + 0.05), (W, D, ztop + 0.05), (0, D, ztop + 0.05), sheet.uv("terrace", 0, 0, 1, 1), (3, 4))
    ring_wall(acc, [(-0.1, -0.1), (W + 0.1, -0.1), (W + 0.1, D + 0.1), (-0.1, D + 0.1)], ztop + 0.05, ztop + 0.95, CONC, 3.0, 1.0)
    acc.box(W - 3.4, D - 3.4, ztop, W - 0.3, D - 0.3, ztop + 2.7, wall, CONC)
    acc.box(W - 3.6, D - 3.6, ztop + 2.7, W - 0.1, D - 0.1, ztop + 2.85, CONC)
    for tx in (0.8, 2.8):
        acc.box(tx, D - 2.6, ztop + 0.05, tx + 1.6, D - 1.0, ztop + 0.6, CONC)
        acc.box(tx + 0.1, D - 2.5, ztop + 0.6, tx + 1.5, D - 1.1, ztop + 1.7, sheet.uv("tank", 0, 0, 1, 1))
    # hoarding frame on the street parapet
    for hx in (1.0, W - 1.2):
        acc.box(hx, 0.2, ztop, hx + 0.2, 0.4, ztop + 4.2, sheet.uv("rust", 0, 0, 1, 1))
    acc.wall((0.8, 0.3), (W - 0.8, 0.3), ztop + 1.4, ztop + 4.0, sheet.uv("hoarding", 0, 0, 1, 1))
    acc.wall((W - 0.8, 0.25), (0.8, 0.25), ztop + 1.4, ztop + 4.0, sheet.uv("rust", 0, 0, 1, 1), 4, 1)
    # AC units on the east face and a dish
    for z in (g + 1.6, g + 0.3 + storey + 1.6):
        acc.box(W, 6.0, z, W + 0.5, 6.9, z + 0.6, sheet.uv("ac", 0, 0, 1, 1), bottom=True)
    acc.box(5.0, 8.0, ztop + 0.05, 5.9, 8.9, ztop + 1.1, sheet.uv("sheet", 0, 0, 1, 1))
    # the shop step and a pavement slab in front
    acc.box(-0.2, -1.0, 0.0, W + 0.2, 0.0, 0.3, dark)
    obj = acc.to_object("LOD0", mat)
    print("shops LOD0 triangles", acc.tris)
    return obj


# ------------------------------------------------------------------ export


def material_for(image_path: Path, name: str) -> bpy.types.Material:
    mat = bpy.data.materials.new(name)
    mat.use_nodes = True
    nodes = mat.node_tree.nodes
    bsdf = nodes["Principled BSDF"]
    bsdf.inputs["Roughness"].default_value = 0.9
    bsdf.inputs["Specular IOR Level"].default_value = 0.2
    tex = nodes.new("ShaderNodeTexImage")
    tex.image = bpy.data.images.load(str(image_path))
    tex.image.colorspace_settings.name = "sRGB"
    mat.node_tree.links.new(tex.outputs["Color"], bsdf.inputs["Base Color"])
    return mat


def collision_box(name: str, x0, y0, z0, x1, y1, z1) -> None:
    mesh = bpy.data.meshes.new(name)
    bm = bmesh.new()
    bmesh.ops.create_cube(bm, size=1.0)
    bm.to_mesh(mesh)
    bm.free()
    obj = bpy.data.objects.new(name, mesh)
    obj.location = ((x0 + x1) / 2, (y0 + y1) / 2, (z0 + z1) / 2)
    obj.scale = (x1 - x0, y1 - y0, z1 - z0)
    bpy.context.scene.collection.objects.link(obj)


def export(name: str) -> None:
    out = OUT / f"{name}.glb"
    bpy.ops.object.select_all(action="SELECT")
    # No image inside the GLB: the atlas PNG beside it is the texture (as hero landmarks do,
    # G-390), and Godot's runtime glTF loader refused the embedded JPEG anyway.
    bpy.ops.export_scene.gltf(filepath=str(out), export_format="GLB", export_yup=True, export_apply=True,
                              export_image_format="NONE", use_selection=True,
                              export_texcoords=True, export_normals=True, export_materials="EXPORT")
    print("MODEL", out, os.path.getsize(out), "bytes")


def reset() -> None:
    bpy.ops.wm.read_factory_settings(use_empty=True)
    random.seed(1)


def main() -> None:
    OUT.mkdir(parents=True, exist_ok=True)
    reset()
    sheet = Sheet()
    paint_house(sheet)
    sheet.save(OUT / "proto_anna_nagar_house_atlas.png")
    mat = material_for(OUT / "proto_anna_nagar_house_atlas.png", "ProtoHouse")
    build_house(sheet, mat)
    collision_box("COL_house", 1.2, 7.0, 0.0, 10.8, 19.0, 6.8)
    collision_box("COL_compound_s", 0.0, 0.0, 0.0, 14.4, 0.2, 1.5)
    collision_box("COL_compound_w", 0.0, 0.0, 0.0, 0.2, 22.4, 1.5)
    collision_box("COL_compound_e", 14.2, 0.0, 0.0, 14.4, 22.4, 1.5)
    collision_box("COL_compound_n", 0.0, 22.2, 0.0, 14.4, 22.4, 1.8)
    export("proto_anna_nagar_house")

    reset()
    sheet = Sheet()
    paint_shops(sheet)
    sheet.save(OUT / "proto_avenue_shops_atlas.png")
    mat = material_for(OUT / "proto_avenue_shops_atlas.png", "ProtoShops")
    build_shops(sheet, mat)
    collision_box("COL_block", 0.0, 0.0, 0.0, 12.0, 18.0, 10.7)
    export("proto_avenue_shops")


if __name__ == "__main__":
    main()
