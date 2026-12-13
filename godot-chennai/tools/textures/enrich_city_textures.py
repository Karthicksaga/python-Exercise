#!/usr/bin/env python3
"""Adds fine detail to the city textures baked by `tools/bake_city_textures.gd` (decision G-1920).

The bake paints the ground, facade and roof atlases at 256, 256 and 128 px per tile. This
post-pass keeps every atlas layout, so no UV or shader changes, and:

- ground.png (same size): tileable grain and blotches, aggregate stones on asphalt, tar seal
  patches, grime in paving joints, dry and lush patches in grass, pebbles in sand and earth. Every
  tile keeps its average colour, so the vertex colours and the far look stay as they were.
- facade.png and facade_glow.png: twice the size (4096 x 512), so walls stay sharp up close, with
  a fine plaster grain on the plain wall only. The glow atlas is scaled the same way, so lit
  windows still line up.
- roof_tiles.png: four times the size (512 x 512), each clay tile curved and grained; the white
  band of every course stays pure white (`CityAtlas.ROOF_PLAIN`).

Original work (CC0): only numbers and noise, no photograph. Deterministic. The files carry a
`city-enriched` PNG text chunk, and the script refuses to run twice on the same picture; run it
again after a new bake:

    python3 tools/textures/enrich_city_textures.py            # from godot-chennai/
"""
from __future__ import annotations

import argparse
import sys
from pathlib import Path

import numpy as np
from PIL import Image, PngImagePlugin

DIR = Path(__file__).resolve().parents[2] / "assets" / "city" / "textures"
MARK = "city-enriched"
TILE = 256

# Ground atlas tiles (`CityAtlas`): 0..7 the base layers, 8.. the road detail layers 20..32.
ASPHALT = {0, 8, 13, 16, 20}
JOINTED = {1, 9, 10, 19}
GRASS = {2}
SOIL = {3, 7, 11, 17}
WATER = {4, 18}
PAINT = {5, 6, 12, 14, 15}


def periodic_noise(rng: np.random.Generator, size: int, scale: float) -> np.ndarray:
    """Tileable noise in -1..1: white noise low-passed in the frequency domain (wraps exactly)."""
    white = rng.standard_normal((size, size))
    f = np.fft.fftfreq(size)
    fy, fx = np.meshgrid(f, f, indexing="ij")
    kernel = np.exp(-(fx * fx + fy * fy) * (scale * scale) * 2.0 * np.pi * np.pi)
    out = np.real(np.fft.ifft2(np.fft.fft2(white) * kernel))
    out -= out.mean()
    peak = np.abs(out).max()
    return out / peak if peak > 0 else out


def streak_noise(rng: np.random.Generator, size: int, sx: float, sy: float) -> np.ndarray:
    """Tileable noise stretched along y (grass blades), -1..1."""
    white = rng.standard_normal((size, size))
    f = np.fft.fftfreq(size)
    fy, fx = np.meshgrid(f, f, indexing="ij")
    kernel = np.exp(-((fx * sx) ** 2 + (fy * sy) ** 2) * 2.0 * np.pi * np.pi)
    out = np.real(np.fft.ifft2(np.fft.fft2(white) * kernel))
    out -= out.mean()
    return out / max(np.abs(out).max(), 1e-9)


def stamp_dots(rng: np.random.Generator, img: np.ndarray, count: int, radius: tuple[float, float], shade: tuple[float, float]) -> None:
    """Small round stones or specks, wrapped at the tile edges, shading by a factor."""
    size = img.shape[0]
    for _ in range(count):
        cy, cx = rng.uniform(0, size, 2)
        r = rng.uniform(*radius)
        k = rng.uniform(*shade)
        span = int(np.ceil(r)) + 1
        for dy in range(-span, span + 1):
            for dx in range(-span, span + 1):
                d = np.hypot(dy, dx)
                if d > r:
                    continue
                w = 1.0 - (d / r) ** 2
                y, x = int(cy + dy) % size, int(cx + dx) % size
                img[y, x] *= 1.0 + (k - 1.0) * w


def keep_mean(new: np.ndarray, old: np.ndarray) -> np.ndarray:
    """Scales each channel so the tile's average colour is the same as before."""
    out = new.copy()
    for c in range(3):
        m = new[..., c].mean()
        if m > 1e-6:
            out[..., c] *= old[..., c].mean() / m
    return out


def enrich_ground_tile(t: int, tile: np.ndarray, rng: np.random.Generator) -> np.ndarray:
    img = tile.astype(np.float64)
    lum = img.mean(axis=2)
    big = periodic_noise(rng, TILE, 22.0)
    mid = periodic_noise(rng, TILE, 6.0)
    fine = periodic_noise(rng, TILE, 0.8)
    if t in ASPHALT:
        img *= (1.0 + 0.06 * big + 0.035 * mid + 0.05 * fine)[..., None]
        seal = periodic_noise(rng, TILE, 14.0)
        img *= np.where(seal > 0.55, 0.9, 1.0)[..., None]
        stamp_dots(rng, img, 260, (0.6, 1.6), (1.15, 1.35))
        stamp_dots(rng, img, 160, (0.6, 1.4), (0.7, 0.85))
    elif t in JOINTED:
        img *= (1.0 + 0.05 * big + 0.03 * mid + 0.045 * fine)[..., None]
        local = np.real(np.fft.ifft2(np.fft.fft2(lum) * np.fft.fft2(_box(TILE, 9))))
        joint = lum < local - 18.0
        grime = np.real(np.fft.ifft2(np.fft.fft2(joint.astype(float)) * np.fft.fft2(_box(TILE, 3))))
        img *= (1.0 - 0.22 * np.clip(grime * 2.0, 0.0, 1.0))[..., None]
        stamp_dots(rng, img, 40, (1.0, 3.0), (0.86, 0.94))
    elif t in GRASS:
        blades = streak_noise(rng, TILE, 0.6, 3.5)
        dry = np.clip(big, 0.0, 1.0)
        img *= (1.0 + 0.1 * blades + 0.04 * fine)[..., None]
        img[..., 0] *= 1.0 + 0.22 * dry
        img[..., 1] *= 1.0 + 0.06 * dry
        img *= (1.0 - 0.12 * np.clip(-big, 0.0, 1.0))[..., None]
    elif t in SOIL:
        img *= (1.0 + 0.07 * big + 0.04 * mid + 0.06 * fine)[..., None]
        stamp_dots(rng, img, 120, (0.7, 2.2), (0.75, 0.9))
        stamp_dots(rng, img, 80, (0.6, 1.5), (1.1, 1.22))
    elif t in WATER:
        img *= (1.0 + 0.03 * big + 0.02 * fine)[..., None]
    elif t in PAINT:
        img *= (1.0 + 0.025 * mid + 0.03 * fine)[..., None]
    return np.clip(keep_mean(img, tile.astype(np.float64)), 0, 255)


def _box(size: int, r: int) -> np.ndarray:
    k = np.zeros((size, size))
    for dy in range(-r, r + 1):
        for dx in range(-r, r + 1):
            k[dy % size, dx % size] = 1.0
    return k / k.sum()


def enrich_ground(src: np.ndarray) -> np.ndarray:
    out = src.astype(np.float64).copy()
    tiles = src.shape[1] // TILE
    for t in range(tiles):
        rng = np.random.default_rng(1920_000 + t)
        sl = slice(t * TILE, (t + 1) * TILE)
        out[:, sl] = enrich_ground_tile(t, src[:, sl], rng)
    return out


def enrich_facade(src: Image.Image, grain: bool) -> np.ndarray:
    big = src.resize((src.width * 2, src.height * 2), Image.LANCZOS)
    img = np.asarray(big).astype(np.float64)
    if not grain:
        return np.clip(img, 0, 255)
    h, w = img.shape[:2]
    rng = np.random.default_rng(1920_500)
    noise = np.tile(periodic_noise(rng, h, 0.7), (1, w // h))
    blot = np.tile(periodic_noise(rng, h, 18.0), (1, w // h))
    hi = img.max(axis=2)
    lo = img.min(axis=2)
    plaster = np.clip((hi - 170.0) / 40.0, 0.0, 1.0) * np.clip(1.0 - (hi - lo) / 40.0, 0.0, 1.0)
    img *= (1.0 + plaster * (0.035 * noise + 0.02 * blot))[..., None]
    return np.clip(img, 0, 255)


def enrich_roof(src: Image.Image) -> np.ndarray:
    scale = 4
    g = np.asarray(src.convert("RGB")).astype(np.float64)
    white = (g.min(axis=2) >= 255).all(axis=1)
    big = np.asarray(src.convert("RGB").resize((src.width * scale, src.height * scale), Image.BICUBIC)).astype(np.float64)
    near = np.asarray(src.convert("RGB").resize((src.width * scale, src.height * scale), Image.NEAREST)).astype(np.float64)
    size = big.shape[0]
    rng = np.random.default_rng(1920_900)
    fine = periodic_noise(rng, size, 0.8)
    mid = periodic_noise(rng, size, 5.0)
    joints = near.mean(axis=2) < big.mean(axis=2) - 25.0
    img = np.where(joints[..., None], near, big)
    img *= (_tile_curve(g, scale) * (1.0 + 0.05 * fine + 0.03 * mid))[..., None]
    rows = np.repeat(white, scale)
    img[rows] = 255.0
    return np.clip(img, 0, 255)


def _tile_curve(g: np.ndarray, scale: int) -> np.ndarray:
    """Shading across each clay tile, from one vertical joint to the next in its own course."""
    lum = g.mean(axis=2)
    h, w = lum.shape
    out = np.ones((h * scale, w * scale))
    for y in range(h):
        row = lum[y]
        if row.min() >= 255:
            continue
        cut = [x for x in range(w) if row[x] < min(row[x - 1], row[(x + 1) % w]) - 20.0]
        if not cut:
            continue
        cuts = sorted(set(cut))
        xs = np.arange(w * scale) / scale
        phase = np.zeros(w * scale)
        for i, x0 in enumerate(cuts):
            x1 = cuts[(i + 1) % len(cuts)] + (w if i + 1 == len(cuts) else 0)
            for xi in range(int(x0 * scale), int(x1 * scale)):
                phase[xi % (w * scale)] = (xs[xi % (w * scale)] + (w if xi >= w * scale else 0) - x0) / max(x1 - x0, 1)
        out[y * scale:(y + 1) * scale] = 0.88 + 0.12 * np.sin(np.pi * np.clip(phase, 0.0, 1.0))
    return out


def save(arr: np.ndarray, path: Path) -> None:
    info = PngImagePlugin.PngInfo()
    info.add_text(MARK, "G-1920")
    Image.fromarray(np.round(arr).astype(np.uint8), "RGB").save(path, pnginfo=info, optimize=True)


def main() -> int:
    ap = argparse.ArgumentParser(description=__doc__.splitlines()[0])
    ap.add_argument("--dir", type=Path, default=DIR)
    args = ap.parse_args()
    names = ["ground.png", "facade.png", "facade_glow.png", "roof_tiles.png"]
    pics = {n: Image.open(args.dir / n) for n in names}
    done = [n for n, im in pics.items() if MARK in im.info]
    if done:
        print(f"already enriched: {', '.join(done)} (bake again first)", file=sys.stderr)
        return 1
    save(enrich_ground(np.asarray(pics["ground.png"].convert("RGB"))), args.dir / "ground.png")
    save(enrich_facade(pics["facade.png"].convert("RGB"), True), args.dir / "facade.png")
    save(enrich_facade(pics["facade_glow.png"].convert("RGB"), False), args.dir / "facade_glow.png")
    save(enrich_roof(pics["roof_tiles.png"]), args.dir / "roof_tiles.png")
    for n in names:
        im = Image.open(args.dir / n)
        print(f"{n}: {im.width} x {im.height}")
    return 0


if __name__ == "__main__":
    sys.exit(main())
