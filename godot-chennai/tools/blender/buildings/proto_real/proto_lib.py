"""Shared helpers for the "real Chennai" prototypes: atlas painting over CC0 photographs, a
triangle accumulator with UVs, and the GLB export. Extracted from ``build_proto_real.py`` (the
Anna Nagar house and the avenue shops, 27 Nov 2026) so the place prototypes
(``build_proto_places.py``: tea kadai, coffee mess, market, station, bus stand, park, bridge,
shore shrine, beach stalls) share one vocabulary.

Run inside Blender only (``blender -b --factory-startup --python <script>``); numpy ships with it.

Conventions (same as the first two prototypes):
* Blender metres: +X east, +Y north (the rear), the street along y = 0 to the south, +Z up. The
  glTF exporter (``export_yup``) turns that into Godot's x east, y up, +z towards the street.
* One 1024 px RGBA atlas per model, an 8 x 8 grid of 128 px cells; regions are named and UV boxes
  are asked for by name. The alpha channel is honoured by the review tools (alpha scissor), so
  railings, grills, leaves and hanging strips can be cut-outs.
* Geometry is quads (and a few n-gons) with flat normals; "LOD0" under 6,000 triangles per model
  (the hero landmark budget), fewer for small things.
* Nothing is a real business; boards carry colour blocks where letters go, never names.
"""
from __future__ import annotations

import math
import os
import random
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

_PHOTOS: dict[str, np.ndarray] = {}


def load_photo(name: str) -> np.ndarray:
    """A Poly Haven diffuse JPEG as float RGBA (H, W, 4), top row first (cached)."""
    if name not in _PHOTOS:
        img = bpy.data.images.load(str(SRC / f"{name}.jpg"), check_existing=True)
        w, h = img.size
        px = np.array(img.pixels[:], dtype=np.float32).reshape(h, w, 4)
        _PHOTOS[name] = px[::-1].copy()  # Blender stores bottom row first
    return _PHOTOS[name]


def fit(photo: np.ndarray, w: int, h: int, scale: float = 1.0, ox: float = 0.0, oy: float = 0.0) -> np.ndarray:
    """A w x h crop of the photo, tiled, resampled by nearest pixel (scale 1 = whole photo)."""
    ph, pw = photo.shape[:2]
    ys = ((np.arange(h) / h * scale + oy) % 1.0 * (ph - 1)).astype(int)
    xs = ((np.arange(w) / w * scale + ox) % 1.0 * (pw - 1)).astype(int)
    return photo[ys][:, xs].copy()


def tint(block: np.ndarray, rgb: tuple[float, float, float], amount: float = 1.0) -> np.ndarray:
    out = block.copy()
    lum = out[..., :3].mean(axis=2, keepdims=True)
    col = np.array(rgb, dtype=np.float32)
    out[..., :3] = out[..., :3] * (1 - amount) + lum * col * amount
    return out


def srgb(h: str) -> tuple[float, float, float]:
    h = h.lstrip("#")
    return tuple(int(h[i:i + 2], 16) / 255.0 for i in (0, 2, 4))


def flat(w: int, h: int, rgb, noise: float = 0.04, seed: int = 1, alpha: float = 1.0) -> np.ndarray:
    """A painted block of one colour with a little grain."""
    rng = np.random.default_rng(seed)
    t = np.ones((h, w, 4), dtype=np.float32)
    t[..., :3] = np.array(rgb, dtype=np.float32)
    t[..., :3] *= (1 - noise + rng.random((h, w, 1)) * 2 * noise)
    t[..., 3] = alpha
    return t


def clear(w: int, h: int) -> np.ndarray:
    """A fully transparent block, for cut-out textures (railings, leaves, strips)."""
    return np.zeros((h, w, 4), dtype=np.float32)


class Sheet:
    def __init__(self) -> None:
        self.px = np.zeros((ATLAS, ATLAS, 4), dtype=np.float32)
        self.px[..., 3] = 1.0
        self.regions: dict[str, tuple[int, int, int, int]] = {}

    def put(self, name: str, cx: int, cy: int, cw: int, ch: int, block: np.ndarray) -> None:
        x0, y0 = cx * CELL, cy * CELL
        w, h = cw * CELL, ch * CELL
        assert x0 + w <= ATLAS and y0 + h <= ATLAS, f"{name} off the atlas"
        for other, (ox, oy, ow, oh) in self.regions.items():
            if x0 < ox + ow and ox < x0 + w and y0 < oy + oh and oy < y0 + h:
                raise ValueError(f"atlas region {name} overlaps {other}")
        self.px[y0:y0 + h, x0:x0 + w] = block[:h, :w]
        self.regions[name] = (x0, y0, w, h)

    def view(self, name: str) -> np.ndarray:
        x0, y0, w, h = self.regions[name]
        return self.px[y0:y0 + h, x0:x0 + w]

    def uv(self, name: str, u0: float = 0.0, v0: float = 0.0, u1: float = 1.0, v1: float = 1.0) -> tuple[float, float, float, float]:
        """UV box of a part of a region; v measured from the top of the region (image rows).
        Shrunk by half a texel so bilinear filtering never bleeds the neighbour cell."""
        x0, y0, w, h = self.regions[name]
        e = 0.75 / ATLAS
        return ((x0 + u0 * w) / ATLAS + e, 1.0 - (y0 + v1 * h) / ATLAS + e, (x0 + u1 * w) / ATLAS - e, 1.0 - (y0 + v0 * h) / ATLAS - e)

    def save(self, path: Path) -> None:
        img = bpy.data.images.new(path.stem, ATLAS, ATLAS, alpha=True)
        img.pixels = self.px[::-1].ravel().tolist()
        img.filepath_raw = str(path)
        img.file_format = "PNG"
        img.save()


def rect(t: np.ndarray, x0: float, y0: float, x1: float, y1: float, rgb, a: float = 1.0, alpha: float | None = None) -> None:
    """Paint a rectangle (fractions of the block) in rgb, blended by `a`; `alpha` sets the alpha channel."""
    h, w = t.shape[:2]
    X0, X1 = int(x0 * w), max(int(x0 * w) + 1, int(x1 * w))
    Y0, Y1 = int(y0 * h), max(int(y0 * h) + 1, int(y1 * h))
    col = np.array(rgb, dtype=np.float32)
    t[Y0:Y1, X0:X1, :3] = t[Y0:Y1, X0:X1, :3] * (1 - a) + col * a
    if alpha is not None:
        t[Y0:Y1, X0:X1, 3] = alpha


def disc(t: np.ndarray, cx: float, cy: float, r: float, rgb, shade: float = 0.0, alpha: float | None = None, seed: int = 0) -> None:
    """A filled circle (fractions of the block's width for x and r, height for y); `shade` > 0
    darkens the lower right so it reads as a round thing (a fruit, a pot, a lamp)."""
    h, w = t.shape[:2]
    R = max(1.0, r * w)
    X, Y = cx * w, cy * h
    x0, x1 = max(0, int(X - R - 1)), min(w, int(X + R + 2))
    y0, y1 = max(0, int(Y - R - 1)), min(h, int(Y + R + 2))
    if x1 <= x0 or y1 <= y0:
        return
    ys, xs = np.mgrid[y0:y1, x0:x1]
    d = np.sqrt((xs + 0.5 - X) ** 2 + (ys + 0.5 - Y) ** 2) / R
    mask = d <= 1.0
    col = np.array(rgb, dtype=np.float32)[None, None, :]
    light = 1.0 - shade * np.clip((xs - X) / R * 0.5 + (ys - Y) / R * 0.5 + 0.3, 0, 1)[..., None]
    light = light + shade * 0.35 * np.clip(1 - d * 1.6, 0, 1)[..., None]
    sub = t[y0:y1, x0:x1]
    sub[..., :3] = np.where(mask[..., None], col * light, sub[..., :3])
    if alpha is not None:
        sub[..., 3] = np.where(mask, alpha, sub[..., 3])


def grime_bottom(t: np.ndarray, strength: float = 0.45, height: float = 0.35) -> None:
    """Damp and dust darkening rising from the bottom of a wall block (the Chennai plinth stain)."""
    h = t.shape[0]
    rows = np.arange(h) / h
    k = np.clip((rows - (1 - height)) / height, 0, 1) ** 1.6 * strength
    noise = np.random.default_rng(3).random(t.shape[1]) * 0.35 + 0.65
    t[..., :3] *= (1 - k[:, None, None] * noise[None, :, None])


def grime_top(t: np.ndarray, strength: float = 0.3, height: float = 0.25) -> None:
    """Soot and rain darkening hanging from the top edge (under a roof or a slab)."""
    h = t.shape[0]
    rows = 1 - np.arange(h) / h
    k = np.clip((rows - (1 - height)) / height, 0, 1) ** 1.4 * strength
    noise = np.random.default_rng(7).random(t.shape[1]) * 0.35 + 0.65
    t[..., :3] *= (1 - k[:, None, None] * noise[None, :, None])


def streaks(t: np.ndarray, x: float, width: float, length: float, rgb, seed: int = 1, count: int = 5) -> None:
    """Rust or water streaks hanging down from a point."""
    rng = np.random.default_rng(seed)
    h, w = t.shape[:2]
    for s in range(count):
        xs = int((x + (rng.random() - 0.5) * width) * w)
        ln = int(length * h * (0.5 + rng.random() * 0.5))
        for y in range(ln):
            a = (1 - y / ln) * 0.6
            t[y, max(0, xs - 1):xs + 2, :3] = t[y, max(0, xs - 1):xs + 2, :3] * (1 - a) + np.array(rgb) * a


def grill(t: np.ndarray, x0: float, y0: float, x1: float, y1: float, bars: int = 5, rgb=(0.12, 0.12, 0.13)) -> None:
    """A window: dark glass behind a sill, a steel grill of vertical bars and a cross bar."""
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


def board(t: np.ndarray, x0: float, y0: float, x1: float, y1: float, bg, fg, words: int, seed: int, rows: int = 1) -> None:
    """A hand-painted board: a coloured field, a border and blocks where the letters go (no
    readable text: the game adds Tamil-first words itself if ever). `rows` 2 gives the Tamil line
    above and a shorter English line below, as Chennai boards are laid out."""
    rect(t, x0, y0, x1, y1, bg)
    rect(t, x0, y0, x1, y0 + 0.012, fg, 0.9)
    rect(t, x0, y1 - 0.012, x1, y1, fg, 0.9)
    rng = np.random.default_rng(seed)
    hh = y1 - y0
    bands = [(0.3, 0.72)] if rows == 1 else [(0.14, 0.52), (0.62, 0.86)]
    for bi, (b0, b1) in enumerate(bands):
        cx = x0 + 0.03
        for _ in range(words + bi):
            wd = (0.05 + rng.random() * 0.07) * (1.0 if bi == 0 else 0.7)
            rect(t, cx, y0 + hh * b0, min(x1 - 0.02, cx + wd), y0 + hh * b1, fg, 0.95)
            cx += wd + 0.02
            if cx > x1 - 0.06:
                break


def checker(t: np.ndarray, nx: int, ny: int, c1, c2) -> None:
    h, w = t.shape[:2]
    for j in range(ny):
        for i in range(nx):
            rect(t, i / nx, j / ny, (i + 1) / nx, (j + 1) / ny, c1 if (i + j) % 2 == 0 else c2)


def railing(t: np.ndarray, bars: int, rgb, bar_w: float = 0.012, rails: tuple[float, ...] = (0.0, 0.92), rail_h: float = 0.06) -> None:
    """A cut-out railing: vertical bars and horizontal rails on a transparent block."""
    t[..., 3] = 0.0
    for i in range(bars):
        x = (i + 0.5) / bars
        rect(t, x - bar_w / 2, 0, x + bar_w / 2, 1, rgb, alpha=1.0)
    for r in rails:
        rect(t, 0, r, 1, min(1.0, r + rail_h), rgb, alpha=1.0)


def balusters(t: np.ndarray, n: int, rgb=(0.93, 0.92, 0.88)) -> None:
    """A white concrete balustrade (the Napier Bridge kind): fat vase balusters under a coping."""
    t[..., 3] = 0.0
    rect(t, 0, 0, 1, 0.14, rgb, alpha=1.0)
    rect(t, 0, 0.88, 1, 1.0, rgb, alpha=1.0)
    dark = tuple(c * 0.72 for c in rgb)
    for i in range(n):
        x = (i + 0.5) / n
        rect(t, x - 0.016, 0.14, x + 0.016, 0.88, rgb, alpha=1.0)
        rect(t, x - 0.03, 0.3, x + 0.03, 0.62, rgb, alpha=1.0)
        rect(t, x - 0.03, 0.3, x - 0.024, 0.62, dark, alpha=1.0)
        rect(t, x - 0.026, 0.62, x + 0.026, 0.68, rgb, alpha=1.0)


def leaves(t: np.ndarray, seed: int, greens=((0.16, 0.34, 0.12), (0.24, 0.46, 0.16), (0.33, 0.55, 0.2), (0.45, 0.6, 0.22)), count: int = 160) -> None:
    """A cut-out tree canopy: clusters of leaf discs on a transparent block, open at the edges."""
    t[...] = 0.0
    rng = np.random.default_rng(seed)
    for k in range(count):
        a = rng.random() * math.tau
        d = rng.random() ** 0.6 * 0.42
        cx, cy = 0.5 + math.cos(a) * d, 0.5 + math.sin(a) * d * 0.9
        disc(t, cx, cy, 0.05 + rng.random() * 0.06, greens[min(len(greens) - 1, int(d / 0.42 * len(greens)))], 0.4, alpha=1.0)
    # thin the edge so it is ragged, not a ball
    h, w = t.shape[:2]
    ys, xs = np.mgrid[0:h, 0:w]
    d = np.sqrt(((xs / w - 0.5) / 0.5) ** 2 + ((ys / h - 0.5) / 0.46) ** 2)
    holes = rng.random((h, w)) < np.clip((d - 0.55) * 1.4, 0, 1)
    t[holes, 3] = 0.0


def produce(t: np.ndarray, kind: str, seed: int = 1) -> None:
    """A heap texture of vegetables or fruit: many shaded discs, dense, on a dark basket ground."""
    rng = np.random.default_rng(seed)
    palettes = {
        "tomato": [(0.82, 0.14, 0.08), (0.9, 0.22, 0.1), (0.75, 0.35, 0.08)],
        "onion": [(0.62, 0.3, 0.4), (0.7, 0.42, 0.5), (0.55, 0.25, 0.32)],
        "lemon": [(0.92, 0.82, 0.15), (0.85, 0.75, 0.1), (0.7, 0.8, 0.2)],
        "orange": [(0.95, 0.5, 0.08), (0.9, 0.42, 0.05)],
        "apple": [(0.72, 0.1, 0.1), (0.8, 0.18, 0.14), (0.6, 0.12, 0.1)],
        "cabbage": [(0.62, 0.72, 0.42), (0.7, 0.78, 0.5), (0.5, 0.62, 0.35)],
        "brinjal": [(0.3, 0.08, 0.35), (0.4, 0.12, 0.45), (0.22, 0.06, 0.26)],
        "greens": [(0.15, 0.38, 0.1), (0.2, 0.46, 0.14), (0.1, 0.3, 0.08)],
        "potato": [(0.68, 0.5, 0.3), (0.6, 0.42, 0.24), (0.74, 0.58, 0.36)],
        "banana": [(0.9, 0.78, 0.2), (0.82, 0.7, 0.15), (0.6, 0.7, 0.2)],
        "coconut": [(0.55, 0.38, 0.2), (0.62, 0.45, 0.25), (0.48, 0.32, 0.16)],
        "marigold": [(0.98, 0.6, 0.05), (0.95, 0.75, 0.1), (0.9, 0.45, 0.05)],
        "jasmine": [(0.96, 0.95, 0.9), (0.9, 0.9, 0.84)],
        "rose": [(0.85, 0.08, 0.2), (0.9, 0.2, 0.35), (0.95, 0.4, 0.55)],
        "chilli": [(0.2, 0.45, 0.12), (0.25, 0.55, 0.15)],
    }
    cols = palettes[kind]
    size = {"cabbage": 0.085, "coconut": 0.08, "potato": 0.05, "tomato": 0.05, "apple": 0.055, "orange": 0.055, "lemon": 0.045,
            "onion": 0.045, "brinjal": 0.05, "greens": 0.07, "banana": 0.04, "marigold": 0.04, "jasmine": 0.025, "rose": 0.045, "chilli": 0.03}[kind]
    t[..., :3] = np.array((0.22, 0.14, 0.07), dtype=np.float32)
    t[..., 3] = 1.0
    n = int(2.2 / (size * size * 10))
    for _ in range(n):
        disc(t, rng.random(), rng.random(), size * (0.8 + rng.random() * 0.4), cols[rng.integers(len(cols))], 0.55)


def crate(t: np.ndarray, rgb) -> None:
    """A plastic market crate side: slats with dark slots and a thick rim."""
    t[..., :3] = np.array(rgb, dtype=np.float32) * 0.55
    t[..., 3] = 1.0
    rect(t, 0, 0, 1, 0.14, rgb)
    rect(t, 0, 0.86, 1, 1, rgb)
    rect(t, 0, 0, 0.06, 1, rgb)
    rect(t, 0.94, 0, 1, 1, rgb)
    for j in range(5):
        y = 0.18 + j * 0.135
        rect(t, 0.06, y, 0.94, y + 0.06, rgb)
    for i in range(1, 6):
        x = i / 6
        rect(t, x - 0.012, 0.14, x + 0.012, 0.86, rgb)


def sachet_strips(t: np.ndarray, columns: int, seed: int = 2) -> None:
    """Hanging snack sachets on strings: columns of small bright packets on a transparent block."""
    t[...] = 0.0
    rng = np.random.default_rng(seed)
    bright = [(0.9, 0.15, 0.1), (0.95, 0.75, 0.1), (0.15, 0.5, 0.2), (0.2, 0.3, 0.7), (0.85, 0.4, 0.1), (0.6, 0.1, 0.4)]
    for i in range(columns):
        x = (i + 0.5) / columns
        rect(t, x - 0.003, 0, x + 0.003, 1, (0.8, 0.8, 0.78), alpha=1.0)
        for j in range(7):
            y = 0.02 + j * 0.135 + rng.random() * 0.02
            c = bright[rng.integers(len(bright))]
            rect(t, x - 0.045, y, x + 0.045, y + 0.1, c, alpha=1.0)
            rect(t, x - 0.03, y + 0.03, x + 0.03, y + 0.05, (1, 1, 1), 0.8)


def stripes(t: np.ndarray, n: int, c1, c2, vertical: bool = False) -> None:
    for i in range(n):
        c = c1 if i % 2 == 0 else c2
        if vertical:
            rect(t, i / n, 0, (i + 1) / n, 1, c)
        else:
            rect(t, 0, i / n, 1, (i + 1) / n, c)


# ------------------------------------------------------------------ geometry


class Acc:
    """Faces with UVs, in one list, becoming one Blender mesh (flat shaded)."""

    def __init__(self) -> None:
        self.verts: list[tuple[float, float, float]] = []
        self.faces: list[tuple[int, ...]] = []
        self.uvs: list[tuple[tuple[float, float], ...]] = []
        self.tris = 0

    def ngon(self, pts, uvs) -> None:
        k = len(self.verts)
        self.verts += [tuple(p) for p in pts]
        self.faces.append(tuple(range(k, k + len(pts))))
        self.uvs.append(tuple(uvs))
        self.tris += len(pts) - 2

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
                self.ngon([p(fx0, fy0), p(fx1, fy0), p(fx1, fy1), p(fx0, fy1)], [(u0, v0), (u1, v0), (u1, v1), (u0, v1)])

    def tri(self, a, b, c, uv) -> None:
        u0, v0, u1, v1 = uv
        self.ngon([a, b, c], [(u0, v0), (u1, v0), ((u0 + u1) / 2, v1)])

    def box(self, x0, y0, z0, x1, y1, z1, side_uv, top_uv=None, bottom=False, rep_w=1.0, rep_h=1.0, top=True) -> None:
        """An axis-aligned box: four sides on `side_uv`, the top on `top_uv` (or the side's)."""
        top_uv = top_uv or side_uv
        self.quad((x0, y0, z0), (x1, y0, z0), (x1, y0, z1), (x0, y0, z1), side_uv, (rep_w, rep_h))  # south
        self.quad((x1, y1, z0), (x0, y1, z0), (x0, y1, z1), (x1, y1, z1), side_uv, (rep_w, rep_h))  # north
        self.quad((x1, y0, z0), (x1, y1, z0), (x1, y1, z1), (x1, y0, z1), side_uv, (rep_w, rep_h))  # east
        self.quad((x0, y1, z0), (x0, y0, z0), (x0, y0, z1), (x0, y1, z1), side_uv, (rep_w, rep_h))  # west
        if top:
            self.quad((x0, y0, z1), (x1, y0, z1), (x1, y1, z1), (x0, y1, z1), top_uv)
        if bottom:
            self.quad((x0, y1, z0), (x1, y1, z0), (x1, y0, z0), (x0, y0, z0), top_uv)

    def wall(self, a: tuple[float, float], b: tuple[float, float], z0: float, z1: float, uv, rep_w=1.0, rep_h=1.0) -> None:
        """A vertical quad from ground point a to b, facing the right-hand side of a->b (so a
        counter-clockwise ring of walls faces outward)."""
        self.quad((a[0], a[1], z0), (b[0], b[1], z0), (b[0], b[1], z1), (a[0], a[1], z1), uv, (rep_w, rep_h))

    def panel(self, a, b, z0, z1, uv, rep_w=1.0, rep_h=1.0) -> None:
        """A vertical quad drawn on both sides (a hanging cloth, a cut-out railing, a signboard)."""
        self.wall(a, b, z0, z1, uv, rep_w, rep_h)
        self.wall(b, a, z0, z1, uv, rep_w, rep_h)

    def floor(self, x0, y0, x1, y1, z, uv, rep=(1.0, 1.0)) -> None:
        self.quad((x0, y0, z), (x1, y0, z), (x1, y1, z), (x0, y1, z), uv, rep)

    def pole(self, x, y, z0, z1, r, uv, top=True) -> None:
        self.box(x - r, y - r, z0, x + r, y + r, z1, uv, top=top)

    def cylinder(self, cx, cy, z0, z1, r, uv, n=10, top=True, bottom=False, r_top=None, rep_h=1.0) -> None:
        """A vertical cylinder (or frustum when r_top differs), texture wrapped once around."""
        r1 = r if r_top is None else r_top
        u0, v0, u1, v1 = uv
        ang = [i / n * math.tau for i in range(n)]
        lo = [(cx + r * math.cos(a), cy + r * math.sin(a)) for a in ang]
        hi = [(cx + r1 * math.cos(a), cy + r1 * math.sin(a)) for a in ang]
        for i in range(n):
            j = (i + 1) % n
            ua, ub = u0 + (u1 - u0) * i / n, u0 + (u1 - u0) * (i + 1) / n
            self.quad((lo[i][0], lo[i][1], z0), (lo[j][0], lo[j][1], z0), (hi[j][0], hi[j][1], z1), (hi[i][0], hi[i][1], z1), (ua, v0, ub, v1), (1, rep_h))
        if top and r1 > 0:
            self.ngon([(p[0], p[1], z1) for p in hi], [(u0 + (u1 - u0) * (0.5 + 0.5 * math.cos(a)), v0 + (v1 - v0) * (0.5 + 0.5 * math.sin(a))) for a in ang])
        if bottom and r > 0:
            self.ngon([(p[0], p[1], z0) for p in reversed(lo)], [(u0 + (u1 - u0) * (0.5 + 0.5 * math.cos(a)), v0 + (v1 - v0) * (0.5 + 0.5 * math.sin(a))) for a in reversed(ang)])

    def cone(self, cx, cy, z0, z1, r, uv, n=10) -> None:
        self.cylinder(cx, cy, z0, z1, r, uv, n, top=False, r_top=0.0)

    def heap(self, cx, cy, z, rx, ry, h, uv, n=10, rings=2) -> None:
        """A rounded heap (half ellipsoid) of produce, sand or thatch, texture mapped round it."""
        u0, v0, u1, v1 = uv
        ang = [i / n * math.tau for i in range(n)]
        lat = [k / rings * (math.pi / 2) for k in range(rings + 1)]
        ring_pts = [[(cx + rx * math.cos(t) * math.cos(a), cy + ry * math.cos(t) * math.sin(a), z + h * math.sin(t)) for a in ang] for t in lat]
        for k in range(rings):
            lo, hi = ring_pts[k], ring_pts[k + 1]
            va, vb = v0 + (v1 - v0) * k / rings, v0 + (v1 - v0) * (k + 1) / rings
            for i in range(n):
                j = (i + 1) % n
                ua, ub = u0 + (u1 - u0) * i / n, u0 + (u1 - u0) * (i + 1) / n
                if k == rings - 1:
                    self.ngon([lo[i], lo[j], (cx, cy, z + h)], [(ua, va), (ub, va), ((ua + ub) / 2, vb)])
                else:
                    self.quad(lo[i], lo[j], hi[j], hi[i], (ua, va, ub, vb))

    def gable(self, x0, y0, x1, y1, z_eave, z_ridge, uv, along="x", rep=(1.0, 1.0), ends=True, end_uv=None, under=False) -> None:
        """A pitched roof over the rectangle, ridge along `along`, with triangular gable ends."""
        if along == "x":
            ym = (y0 + y1) / 2
            self.quad((x0, y0, z_eave), (x1, y0, z_eave), (x1, ym, z_ridge), (x0, ym, z_ridge), uv, rep)
            self.quad((x1, y1, z_eave), (x0, y1, z_eave), (x0, ym, z_ridge), (x1, ym, z_ridge), uv, rep)
            if under:
                self.quad((x1, y0, z_eave), (x0, y0, z_eave), (x0, ym, z_ridge), (x1, ym, z_ridge), uv, rep)
                self.quad((x0, y1, z_eave), (x1, y1, z_eave), (x1, ym, z_ridge), (x0, ym, z_ridge), uv, rep)
            if ends:
                e = end_uv or uv
                self.tri((x1, y0, z_eave), (x1, y1, z_eave), (x1, ym, z_ridge), e)
                self.tri((x0, y1, z_eave), (x0, y0, z_eave), (x0, ym, z_ridge), e)
        else:
            xm = (x0 + x1) / 2
            self.quad((x1, y0, z_eave), (x1, y1, z_eave), (xm, y1, z_ridge), (xm, y0, z_ridge), uv, rep)
            self.quad((x0, y1, z_eave), (x0, y0, z_eave), (xm, y0, z_ridge), (xm, y1, z_ridge), uv, rep)
            if under:
                self.quad((x1, y1, z_eave), (x1, y0, z_eave), (xm, y0, z_ridge), (xm, y1, z_ridge), uv, rep)
                self.quad((x0, y0, z_eave), (x0, y1, z_eave), (xm, y1, z_ridge), (xm, y0, z_ridge), uv, rep)
            if ends:
                e = end_uv or uv
                self.tri((x0, y0, z_eave), (x1, y0, z_eave), (xm, y0, z_ridge), e)
                self.tri((x1, y1, z_eave), (x0, y1, z_eave), (xm, y1, z_ridge), e)

    def lean_to(self, x0, y0, x1, y1, z_low, z_high, uv, high_side="n", rep=(1.0, 1.0), under=False) -> None:
        """A single-slope sheet roof over the rectangle, high at the named side (n/s/e/w)."""
        z = {"s": (z_high, z_high, z_low, z_low), "n": (z_low, z_low, z_high, z_high), "w": (z_high, z_low, z_low, z_high), "e": (z_low, z_high, z_high, z_low)}[high_side]
        pts = [(x0, y0, z[0]), (x1, y0, z[1]), (x1, y1, z[2]), (x0, y1, z[3])]
        self.quad(pts[0], pts[1], pts[2], pts[3], uv, rep)
        if under:
            self.quad(pts[3], pts[2], pts[1], pts[0], uv, rep)

    def sweep(self, points, half_w: float, half_h: float, uv, caps: bool = True, rep_len: float = 1.0) -> None:
        """A rectangular tube along a polyline (an arch rib, a curved pipe), `half_w` across,
        `half_h` up; the UV box covers one segment (or `rep_len` consecutive segments)."""
        P = [Vector(p) for p in points]
        n = len(P)
        up = Vector((0, 0, 1))
        frames = []
        for i in range(n):
            t = (P[min(n - 1, i + 1)] - P[max(0, i - 1)]).normalized()
            s = t.cross(up)
            if s.length < 1e-4:
                s = Vector((1, 0, 0))
            s.normalize()
            m = s.cross(t).normalized()
            frames.append((s, m))
        u0, v0, u1, v1 = uv
        # The UV box is mapped once per segment (`rep_len` segments share one repeat when > 1):
        # an atlas cell cannot wrap, so the texture cannot run continuously along the length.
        per = max(1, int(round(rep_len))) if rep_len >= 1 else 1
        for i in range(n - 1):
            (s0, m0), (s1, m1) = frames[i], frames[i + 1]
            a0, a1 = P[i], P[i + 1]
            k = i % per
            sub = (u0 + (u1 - u0) * k / per, v0, u0 + (u1 - u0) * (k + 1) / per, v1)
            self.quad(a0 + m0 * half_h - s0 * half_w, a0 + m0 * half_h + s0 * half_w, a1 + m1 * half_h + s1 * half_w, a1 + m1 * half_h - s1 * half_w, sub)  # top
            self.quad(a0 - m0 * half_h + s0 * half_w, a0 - m0 * half_h - s0 * half_w, a1 - m1 * half_h - s1 * half_w, a1 - m1 * half_h + s1 * half_w, sub)  # bottom
            self.quad(a0 + s0 * half_w + m0 * half_h, a0 + s0 * half_w - m0 * half_h, a1 + s1 * half_w - m1 * half_h, a1 + s1 * half_w + m1 * half_h, sub)  # +s side
            self.quad(a0 - s0 * half_w - m0 * half_h, a0 - s0 * half_w + m0 * half_h, a1 - s1 * half_w + m1 * half_h, a1 - s1 * half_w - m1 * half_h, sub)  # -s side
        if caps:
            s, m = frames[0]
            a = P[0]
            self.ngon([a - s * half_w - m * half_h, a - s * half_w + m * half_h, a + s * half_w + m * half_h, a + s * half_w - m * half_h], [(u0, v0), (u0, v1), (u1, v1), (u1, v0)])
            s, m = frames[-1]
            a = P[-1]
            self.ngon([a + s * half_w - m * half_h, a + s * half_w + m * half_h, a - s * half_w + m * half_h, a - s * half_w - m * half_h], [(u0, v0), (u0, v1), (u1, v1), (u1, v0)])

    def tree(self, x, y, trunk_h, trunk_r, canopy_r, canopy_h, bark_uv, leaf_uv, lean=(0.0, 0.0)) -> None:
        """A tree: a six-sided trunk and a cross of cut-out leaf panels, drawn on both sides."""
        self.cylinder(x, y, 0.0, trunk_h, trunk_r, bark_uv, 6, top=False, r_top=trunk_r * 0.7)
        tx, ty = x + lean[0], y + lean[1]
        zc = trunk_h - canopy_h * 0.25
        # three crossed cut-out panels; a second, smaller layer higher up gives it depth. No
        # horizontal plate: it read as a bright flat disc at eye level in the park prototype.
        for ang in (0.0, math.pi / 3, 2 * math.pi / 3):
            dx, dy = math.cos(ang) * canopy_r, math.sin(ang) * canopy_r
            self.panel((tx - dx, ty - dy), (tx + dx, ty + dy), zc, zc + canopy_h, leaf_uv)
        for ang in (math.pi / 6, math.pi / 2):
            dx, dy = math.cos(ang) * canopy_r * 0.65, math.sin(ang) * canopy_r * 0.65
            self.panel((tx - dx, ty - dy), (tx + dx, ty + dy), zc + canopy_h * 0.35, zc + canopy_h * 1.1, leaf_uv)

    def to_object(self, name: str, material: bpy.types.Material) -> bpy.types.Object:
        mesh = bpy.data.meshes.new(name)
        mesh.from_pydata(self.verts, [], self.faces)
        mesh.update()
        uv_layer = mesh.uv_layers.new(name="UVMap")
        for poly, poly_uv in zip(mesh.polygons, self.uvs):
            for li, uv in zip(poly.loop_indices, poly_uv):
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


CONC = (0, 0, 1, 1)  # the concrete UV box, set per building before `bays` is used


def bays(acc: Acc, a, b, z0, z1, wall_uv, bay_uv, bay_w=2.6, pad=0.8, chajja=True):
    """A storey-high wall from a to b split into plain wall and window bays, a chajja over each."""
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
        if chajja:
            nx, ny = uy, -ux
            zc = z0 + (z1 - z0) * 0.78
            p0 = (ax + ux * (s1 - 0.15), ay + uy * (s1 - 0.15))
            p1 = (ax + ux * (s2 + 0.15), ay + uy * (s2 + 0.15))
            q0 = (p0[0] + nx * 0.55, p0[1] + ny * 0.55)
            q1 = (p1[0] + nx * 0.55, p1[1] + ny * 0.55)
            acc.quad((p1[0], p1[1], zc), (p0[0], p0[1], zc), (q0[0], q0[1], zc), (q1[0], q1[1], zc), CONC)
            acc.quad((p0[0], p0[1], zc + 0.1), (p1[0], p1[1], zc + 0.1), (q1[0], q1[1], zc + 0.1), (q0[0], q0[1], zc + 0.1), CONC)
            acc.quad((q0[0], q0[1], zc), (q1[0], q1[1], zc), (q1[0], q1[1], zc + 0.1), (q0[0], q0[1], zc + 0.1), CONC)
        s = s2
    acc.wall((ax + ux * s, ay + uy * s), b, z0, z1, wall_uv, max(1, round((length - s) / 2)), 1)


# ------------------------------------------------------------------ export


def material_for(image_path: Path, name: str) -> bpy.types.Material:
    mat = bpy.data.materials.new(name)
    mat.use_nodes = True
    nodes = mat.node_tree.nodes
    bsdf = next(n for n in nodes if n.type == "BSDF_PRINCIPLED")
    bsdf.inputs["Roughness"].default_value = 0.9
    bsdf.inputs["Specular IOR Level"].default_value = 0.2
    tex = nodes.new("ShaderNodeTexImage")
    tex.image = bpy.data.images.load(str(image_path))
    tex.image.colorspace_settings.name = "sRGB"
    mat.node_tree.links.new(tex.outputs["Color"], bsdf.inputs["Base Color"])
    mat.node_tree.links.new(tex.outputs["Alpha"], bsdf.inputs["Alpha"])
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


def build(name: str, paint, geometry, collisions=()) -> None:
    """Paint the atlas, build the mesh, add collision boxes and export `name`.glb + `_atlas.png`.
    `paint(sheet)` fills the atlas; `geometry(sheet, material) -> Acc` builds the model."""
    OUT.mkdir(parents=True, exist_ok=True)
    reset()
    sheet = Sheet()
    paint(sheet)
    atlas = OUT / f"{name}_atlas.png"
    sheet.save(atlas)
    mat = material_for(atlas, name)
    acc = geometry(sheet, mat)
    if isinstance(acc, Acc):
        acc.to_object("LOD0", mat)
        print(f"{name} LOD0 triangles {acc.tris}")
    elif isinstance(acc, dict):
        # Moving parts: {"LOD0": Acc, "SPIN_wheel": (Acc, pivot, parent), ...}. A part's vertices are
        # built in the model's frame like LOD0's; the object is placed at `pivot` (model frame, the
        # point it turns about) with its vertices moved to stay where they were, and parented to
        # `parent` (another part's name, or None for the root), so the game can turn the node.
        made: dict = {}
        for part, spec in acc.items():
            a, pivot, parent = (spec, (0.0, 0.0, 0.0), None) if isinstance(spec, Acc) else (tuple(spec) + (None,))[:3]
            px, py, pz = pivot
            a.verts = [(x - px, y - py, z - pz) for (x, y, z) in a.verts]
            obj = a.to_object(part, mat)
            obj.location = (px, py, pz)
            made[part] = (obj, pivot)
            print(f"{name} {part} triangles {a.tris}")
        for part, spec in acc.items():
            parent = None if isinstance(spec, Acc) else (tuple(spec) + (None,))[2]
            if parent:
                obj, (px, py, pz) = made[part]
                pobj, (qx, qy, qz) = made[parent]
                obj.parent = pobj
                obj.location = (px - qx, py - qy, pz - qz)
    for c in collisions:
        collision_box(*c)
    export(name)
