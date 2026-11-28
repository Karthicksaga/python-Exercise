"""A wholesale vegetable market shed of the Koyambedu kind, 30 x 16 m: a concrete frame of tall
square columns, a three-ridge sawtooth roof in sheet with pale north-light strips, open sides; two
rows of stalls facing a 4 m aisle, each with a concrete counter, a painted board, heaps of produce,
stacked sacks and plastic crates, banana bunches on a bar, hanging bulbs under enamel shades; a
hand cart at the entrance; outside, a tarpaulin over coconut heaps on the west and a flower corner
on the east. Estimated from photographs of such sheds; no real market, no names.
Origin: the street-side west corner; the street is to the south (-Y)."""
from __future__ import annotations

import math

import numpy as np

import proto_lib as L
from proto_lib import Acc, Sheet, CELL, board, crate, disc, fit, flat, grime_bottom, grime_top, load_photo, produce, rect, srgb, streaks, tint

NAME = "proto_market_shed"
SIZE = (38.0, 17.0)  # x -4..34 (tarpaulin and flower corner outside the 30 m shed), y -1..16
COLLISIONS = [
    ("COL_south_stalls", 0.5, 0.6, 0.0, 29.5, 5.6, 1.0),
    ("COL_north_stalls", 0.5, 10.4, 0.0, 29.5, 15.4, 1.0),
    ("COL_cart", 12.5, -0.9, 0.0, 14.5, 0.1, 1.0),
    ("COL_flowers", 30.6, 2.0, 0.0, 33.6, 7.5, 0.8),
    ("COL_coconuts", -3.8, 2.5, 0.0, -0.4, 8.0, 0.9),
]

PRODUCE = ["tomato", "onion", "brinjal", "cabbage", "lemon", "greens", "potato", "banana", "coconut", "marigold", "jasmine", "rose"]


def paint(s: Sheet) -> None:
    concrete = load_photo("concrete_wall_008")
    dirty = load_photo("dirty_concrete")
    floor_ph = load_photo("concrete_floor_worn_001")
    iron = load_photo("worn_corrugated_iron")
    hessian = load_photo("hessian_380")
    planks = load_photo("worn_planks")
    bamboo = load_photo("bamboo_wall")
    metal = load_photo("metal_plate")
    # columns: grey concrete, a red-oxide dado on the lower third, grime and splashes at the foot
    col = tint(fit(concrete, 2 * CELL, 2 * CELL, 1.0), srgb("#c6c0b4"), 0.75)
    rect(col, 0, 0.68, 1, 1, srgb("#8a4132"), 0.85)
    rect(col, 0, 0.66, 1, 0.69, srgb("#e8e2d4"), 0.9)
    grime_bottom(col, 0.5, 0.25)
    grime_top(col, 0.25, 0.15)
    s.put("column", 0, 0, 2, 2, col)
    # the wet floor: dark worn concrete with crushed leaves, a tomato, onion skins
    fl = tint(fit(floor_ph, 2 * CELL, 2 * CELL, 1.0), srgb("#8d8678"), 0.8)
    rng = np.random.default_rng(11)
    for _ in range(90):
        c = [(0.3, 0.42, 0.15), (0.45, 0.25, 0.3), (0.5, 0.15, 0.1), (0.55, 0.5, 0.3)][rng.integers(4)]
        disc(fl, rng.random(), rng.random(), 0.004 + rng.random() * 0.007, c, 0.2)
    for _ in range(6):
        cx, cy = rng.random(), rng.random()
        rect(fl, cx - 0.08, cy - 0.05, cx + 0.08, cy + 0.05, (0.3, 0.3, 0.32), 0.35)  # wet patches
    s.put("floor", 2, 0, 2, 2, fl)
    # roof sheets (grey, rust along the laps) and the pale north-light strips
    roof = tint(fit(iron, 2 * CELL, CELL, 1.0), srgb("#9a9c9e"), 0.55)
    streaks(roof, 0.5, 0.95, 0.9, (0.5, 0.26, 0.1), 5, 10)
    s.put("roof", 4, 0, 2, 1, roof)
    light = flat(2 * CELL, CELL, srgb("#dfe7ea"), 0.04, 12)
    for i in range(1, 12):
        rect(light, i / 12 - 0.004, 0, i / 12 + 0.004, 1, (0.55, 0.57, 0.58))
    rect(light, 0, 0, 1, 0.05, (0.5, 0.52, 0.52))
    rect(light, 0, 0.95, 1, 1, (0.5, 0.52, 0.52))
    s.put("light", 6, 0, 2, 1, light)
    # beam concrete (plain) and the counter front (concrete, grimy, a stall number plate)
    beam = tint(fit(load_photo("plastered_wall_04"), 2 * CELL, CELL, 0.9), srgb("#cbc5b8"), 0.7)
    grime_top(beam, 0.2, 0.3)
    s.put("beam", 4, 1, 2, 1, beam)
    counter = tint(fit(load_photo("plastered_wall_04"), 2 * CELL, CELL, 0.8, 0.3), srgb("#c4bcac"), 0.75)
    grime_bottom(counter, 0.5, 0.45)
    streaks(counter, 0.6, 0.6, 0.6, (0.35, 0.3, 0.25), 8, 6)
    rect(counter, 0.05, 0.18, 0.14, 0.4, (0.95, 0.93, 0.85))
    rect(counter, 0.065, 0.23, 0.135, 0.35, (0.1, 0.1, 0.12), 0.9)
    s.put("counter", 6, 1, 2, 1, counter)
    # four painted boards (Tamil line over an English line, as blocks), each with a number plate
    boards = [(srgb("#1c5c8a"), srgb("#f5f1e4"), 3, 31), (srgb("#b8352a"), srgb("#fbf3d8"), 2, 32),
              (srgb("#f0c23c"), srgb("#1e2a3a"), 3, 33), (srgb("#227a52"), srgb("#f6eec8"), 2, 34)]
    for k, (bg, fg, words, seed) in enumerate(boards):
        b = flat(2 * CELL, CELL, bg, 0.05, seed)
        board(b, 0.18, 0.04, 0.98, 0.96, bg, fg, words, seed, rows=2)
        rect(b, 0.03, 0.2, 0.15, 0.8, (0.96, 0.95, 0.9))
        rect(b, 0.05, 0.35, 0.13, 0.65, (0.12, 0.12, 0.15), 0.9)
        grime_top(b, 0.2, 0.2)
        s.put(f"board{k}", k * 2, 2, 2, 1, b)
    # produce heaps: 12 kinds in a row and a half
    for i, kind in enumerate(PRODUCE):
        t = flat(CELL, CELL, (0, 0, 0))
        heap_texture(t, kind, 40 + i)
        s.put(kind, i % 8, 3 + i // 8, 1, 1, t)
    # sacks, crates, tarpaulin, bamboo, steel, lamp shade, cart wood, tyre, scale
    sack = tint(fit(hessian, CELL, CELL, 0.6), srgb("#b89a66"), 0.6)
    rect(sack, 0.2, 0.3, 0.8, 0.36, (0.3, 0.25, 0.6), 0.6)  # a printed stripe
    rect(sack, 0, 0.0, 1, 0.08, (0.55, 0.45, 0.3))
    s.put("sack", 4, 4, 1, 1, sack)
    for k, (nm, col) in enumerate((("crate_r", srgb("#c8352a")), ("crate_g", srgb("#2d8a4a")), ("crate_b", srgb("#2a4fa8")))):
        t = flat(CELL, CELL, col)
        crate(t, col)
        s.put(nm, 5 + k, 4, 1, 1, t)
    tarp = flat(CELL, CELL, srgb("#2f5fb0"), 0.08, 50)
    for i in range(6):
        rect(tarp, 0, i / 6 - 0.004, 1, i / 6 + 0.004, (0.2, 0.4, 0.8), 0.6)
    rect(tarp, 0.3, 0.1, 0.7, 0.5, (0.85, 0.85, 0.8), 0.25)  # a sun-bleached patch
    s.put("tarp", 0, 5, 1, 1, tarp)
    s.put("bamboo", 1, 5, 1, 1, tint(fit(bamboo, CELL, CELL, 0.5), srgb("#b89a5a"), 0.6))
    steel = tint(fit(metal, CELL, CELL, 0.5), srgb("#d0d3d6"), 0.5)
    steel[..., :3] = np.clip(steel[..., :3] * 1.8, 0, 1)
    s.put("steel", 2, 5, 1, 1, steel)
    shade = flat(CELL, CELL, srgb("#2b6f4e"), 0.05, 51)
    rect(shade, 0, 0.85, 1, 1, (0.95, 0.93, 0.85))
    s.put("shade", 3, 5, 1, 1, shade)
    s.put("wood", 4, 5, 1, 1, tint(fit(planks, CELL, CELL, 0.6), srgb("#7f5a32"), 0.7))
    tyre = flat(CELL, CELL, (0.08, 0.08, 0.09), 0.06, 52)
    disc(tyre, 0.5, 0.5, 0.3, (0.35, 0.32, 0.28), 0.3)
    disc(tyre, 0.5, 0.5, 0.08, (0.15, 0.15, 0.15))
    s.put("tyre", 5, 5, 1, 1, tyre)
    scale = flat(CELL, CELL, srgb("#b42a22"), 0.05, 53)
    disc(scale, 0.5, 0.35, 0.22, (0.95, 0.95, 0.9))
    rect(scale, 0.47, 0.2, 0.53, 0.36, (0.1, 0.1, 0.1))
    s.put("scale", 6, 5, 1, 1, scale)
    bulb = flat(CELL, CELL, (1.0, 0.95, 0.75), 0.02, 54)
    s.put("bulb", 7, 5, 1, 1, bulb)
    # a hanging bar of bananas (cut-out comb silhouettes) and a wall of bagged goods behind stalls
    bananas = L.clear(CELL, CELL)
    for i in range(4):
        x = 0.14 + i * 0.24
        for j in range(5):
            disc(bananas, x + (j % 2) * 0.05, 0.18 + j * 0.16, 0.065, (0.88, 0.76, 0.22), 0.5, alpha=1.0)
        rect(bananas, x - 0.01, 0.0, x + 0.01, 0.2, (0.35, 0.3, 0.1), alpha=1.0)
    s.put("bananas", 0, 6, 1, 1, bananas)
    gunny = tint(fit(hessian, 2 * CELL, CELL, 0.9), srgb("#a88c5c"), 0.6)
    for i in range(6):
        rect(gunny, i / 6 + 0.01, 0.05, (i + 1) / 6 - 0.01, 0.48, (0.6, 0.5, 0.32), 0.5)
        rect(gunny, i / 6 + 0.01, 0.52, (i + 1) / 6 - 0.01, 0.95, (0.55, 0.45, 0.28), 0.5)
    grime_bottom(gunny, 0.4, 0.3)
    s.put("gunny", 1, 6, 2, 1, gunny)
    # the rear partition: concrete block wall, whitewashed, posters, grime
    part = tint(fit(dirty, 2 * CELL, CELL, 1.0, 0.6), srgb("#d8d2c4"), 0.75)
    rect(part, 0.1, 0.2, 0.3, 0.75, srgb("#d9b24a"), 0.9)
    rect(part, 0.34, 0.25, 0.5, 0.75, srgb("#2a4f9a"), 0.9)
    rect(part, 0.62, 0.3, 0.9, 0.7, srgb("#b8352a"), 0.9)
    grime_bottom(part, 0.5, 0.4)
    s.put("partition", 3, 6, 2, 1, part)
    # coconut thatch (the tarpaulin's neighbour) and a leaf-and-dirt verge outside
    s.put("thatch", 5, 6, 1, 1, tint(fit(load_photo("thatch_roof_angled"), CELL, CELL, 0.6), srgb("#b09a66"), 0.6))
    verge = tint(fit(load_photo("red_laterite_soil_stones"), 2 * CELL, CELL, 0.9), srgb("#9a7a58"), 0.7)
    s.put("verge", 6, 6, 2, 1, verge)


HEAP_COLOURS = {
    "tomato": [(0.82, 0.14, 0.08), (0.9, 0.22, 0.1), (0.75, 0.35, 0.08)],
    "onion": [(0.62, 0.3, 0.4), (0.7, 0.42, 0.5), (0.55, 0.25, 0.32)],
    "lemon": [(0.92, 0.82, 0.15), (0.85, 0.75, 0.1), (0.7, 0.8, 0.2)],
    "cabbage": [(0.62, 0.72, 0.42), (0.7, 0.78, 0.5), (0.5, 0.62, 0.35)],
    "brinjal": [(0.3, 0.08, 0.35), (0.4, 0.12, 0.45), (0.22, 0.06, 0.26)],
    "greens": [(0.15, 0.38, 0.1), (0.2, 0.46, 0.14), (0.1, 0.3, 0.08)],
    "potato": [(0.68, 0.5, 0.3), (0.6, 0.42, 0.24), (0.74, 0.58, 0.36)],
    "banana": [(0.9, 0.78, 0.2), (0.82, 0.7, 0.15), (0.6, 0.7, 0.2)],
    "coconut": [(0.55, 0.38, 0.2), (0.62, 0.45, 0.25), (0.48, 0.32, 0.16)],
    "marigold": [(0.98, 0.6, 0.05), (0.95, 0.75, 0.1), (0.9, 0.45, 0.05)],
    "jasmine": [(0.96, 0.95, 0.9), (0.9, 0.9, 0.84)],
    "rose": [(0.85, 0.08, 0.2), (0.9, 0.2, 0.35), (0.95, 0.4, 0.55)],
}
HEAP_SIZE = {"cabbage": 0.075, "coconut": 0.07, "potato": 0.04, "tomato": 0.04, "lemon": 0.035, "onion": 0.035,
             "brinjal": 0.045, "greens": 0.06, "banana": 0.035, "marigold": 0.03, "jasmine": 0.02, "rose": 0.035}


def heap_texture(t: np.ndarray, kind: str, seed: int) -> None:
    """Like proto_lib.produce but packed tight on a ground of the same colour family, so a heap
    reads as a mound of one vegetable rather than discs on a dark basket."""
    rng = np.random.default_rng(seed)
    cols = HEAP_COLOURS[kind]
    size = HEAP_SIZE[kind]
    t[..., :3] = np.array(cols[-1], dtype=np.float32) * 0.45
    t[..., 3] = 1.0
    n = int(4.5 / (size * size * 10))
    for _ in range(n):
        disc(t, rng.random(), rng.random(), size * (0.8 + rng.random() * 0.4), cols[rng.integers(len(cols))], 0.6)


def wheel(a: Acc, cx: float, cy: float, cz: float, r: float, w: float, uv, n: int = 8) -> None:
    """A wheel on an east-west axle (two octagons and a tread)."""
    ang = [i / n * math.tau for i in range(n)]
    e = [(cx - w / 2, cy + r * math.cos(t), cz + r * math.sin(t)) for t in ang]
    f = [(cx + w / 2, cy + r * math.cos(t), cz + r * math.sin(t)) for t in ang]
    u0, v0, u1, v1 = uv
    uvs = [(u0 + (u1 - u0) * (0.5 + 0.5 * math.cos(t)), v0 + (v1 - v0) * (0.5 + 0.5 * math.sin(t))) for t in ang]
    a.ngon(list(reversed(e)), list(reversed(uvs)))
    a.ngon(f, uvs)
    for i in range(n):
        j = (i + 1) % n
        a.quad(e[i], e[j], f[j], f[i], (u0, v0, u0 + (u1 - u0) * 0.1, v1))


def build(s: Sheet, mat) -> Acc:
    a = Acc()
    W, D = 30.0, 16.0
    col, beam = s.uv("column"), s.uv("beam")
    floor = s.uv("floor")
    # floor of the shed and a verge round it
    a.floor(0, 0, W, D, 0.02, floor, (6, 3))
    a.floor(-5, -1.5, W + 5, 0, 0.0, s.uv("verge"), (8, 1))
    a.floor(-5, 0, 0, D + 1, 0.0, s.uv("verge"), (1, 3))
    a.floor(W, 0, W + 5, D + 1, 0.0, s.uv("verge"), (1, 3))
    a.floor(0, D, W, D + 1, 0.0, s.uv("verge"), (6, 1))
    # columns: three rows (south edge, middle, north edge) at 5 m centres, 6 m to the eaves
    eave = 6.0
    for i in range(7):
        x = 0.25 + i * (W - 0.5) / 6
        for y in (0.3, D / 2, D - 0.3):
            a.box(x - 0.25, y - 0.25, 0.0, x + 0.25, y + 0.25, eave, col, top=False, rep_h=1)
    # long beams along the three column rows and cross beams under each roof valley
    for y in (0.3, D / 2, D - 0.3):
        a.box(-0.1, y - 0.2, eave - 0.45, W + 0.1, y + 0.2, eave, beam, rep_w=10)
    bay = D / 3
    for i in range(7):
        x = 0.25 + i * (W - 0.5) / 6
        a.box(x - 0.15, 0.0, eave - 0.4, x + 0.15, D, eave, beam, rep_w=1, rep_h=1)
    # sawtooth roof: each bay slopes up to the north, where a vertical strip of pale sheet
    # (the north light) drops back to the eaves
    roof, light = s.uv("roof"), s.uv("light")
    ridge = eave + 1.9
    for k in range(3):
        y0, y1 = k * bay, (k + 1) * bay
        if k == 2:
            y1 = D + 0.6
        ya = y0 - 0.6 if k == 0 else y0
        a.quad((-0.6, ya, eave), (W + 0.6, ya, eave), (W + 0.6, y1, ridge), (-0.6, y1, ridge), roof, (8, 2))
        a.quad((W + 0.6, ya, eave - 0.02), (-0.6, ya, eave - 0.02), (-0.6, y1, ridge - 0.02), (W + 0.6, y1, ridge - 0.02), roof, (8, 2))
        a.wall((W + 0.6, y1), (-0.6, y1), eave, ridge, light, 8, 1)
        a.wall((-0.6, y1 - 0.02), (W + 0.6, y1 - 0.02), eave, ridge, light, 8, 1)
        # gable triangles at the ends of each sawtooth
        a.tri((-0.6, ya, eave), (-0.6, y1, ridge), (-0.6, y1, eave), beam)
        a.tri((W + 0.6, y1, eave), (W + 0.6, y1, ridge), (W + 0.6, ya, eave), beam)
    # a low rear partition behind each stall row (block wall with posters) and gunny bags on it
    part, gunny = s.uv("partition"), s.uv("gunny")
    a.box(0.5, 0.55, 0.0, W - 0.5, 0.75, 1.3, part, rep_w=14)
    a.box(0.5, D - 0.75, 0.0, W - 0.5, D - 0.55, 1.3, part, rep_w=14)
    # stalls: seven per row, counters facing the aisle (y 6..10)
    counter = s.uv("counter")
    kinds = ["tomato", "onion", "brinjal", "cabbage", "lemon", "greens", "potato"]
    rng = np.random.default_rng(3)
    stall = 0
    for row, (yc0, yc1, back_y, face_south) in enumerate(((5.0, 5.9, 0.8, False), (10.1, 11.0, D - 0.8, True))):
        for i in range(7):
            x0 = 1.0 + i * 4.0
            x1 = x0 + 3.6
            a.box(x0, yc0, 0.0, x1, yc1, 0.85, counter, beam, rep_w=1)
            # board hung from the beam over the aisle edge
            bd = s.uv(f"board{stall % 4}")
            yb = yc1 + 0.2 if not face_south else yc0 - 0.2
            if face_south:
                a.panel((x1, yb), (x0, yb), 2.4, 3.2, bd)
            else:
                a.panel((x0, yb), (x1, yb), 2.4, 3.2, bd)
            for px in (x0 + 0.1, x1 - 0.1):
                a.pole(px, yb, 0.0, 3.3, 0.03, s.uv("steel"), top=False)
            # heaps of three kinds on the counter top
            kk = [kinds[(stall + j) % 7] for j in range(3)]
            for j, kind in enumerate(kk):
                hx = x0 + 0.65 + j * 1.15
                a.heap(hx, (yc0 + yc1) / 2, 0.85, 0.5 + rng.random() * 0.08, 0.4, 0.36, s.uv(kind), 10, 2)
            # sacks stacked behind the counter, crates in a column beside them
            ys = back_y + (1.2 if not face_south else -1.2)
            for j in range(2):
                sx = x0 + 0.2 + j * 1.0
                a.box(sx, ys - 0.35, 0.0, sx + 0.8, ys + 0.35, 0.45, s.uv("sack"), s.uv("sack"))
                a.box(sx + 0.05, ys - 0.3, 0.45, sx + 0.75, ys + 0.3, 0.85, s.uv("sack"), s.uv("sack"))
            cr = ["crate_r", "crate_g", "crate_b"][stall % 3]
            for j in range(3):
                a.box(x1 - 1.3, ys - 0.25, j * 0.32, x1 - 0.7, ys + 0.25, (j + 1) * 0.32 - 0.02, s.uv(cr), s.uv(cr if j < 2 else kinds[(stall + 1) % 7]))
            # every other stall hangs a bar of bananas; the rest set a scale on the counter
            if stall % 2 == 0:
                a.box(x0 + 0.3, yb - 0.02, 2.1, x1 - 0.3, yb + 0.02, 2.14, s.uv("steel"))
                a.panel((x0 + 0.3, yb), (x1 - 0.3, yb), 1.3, 2.1, s.uv("bananas"), 2, 1)
            else:
                a.box(x1 - 0.6, yc0 + 0.25, 0.85, x1 - 0.25, yc0 + 0.6, 1.15, s.uv("scale"), s.uv("steel"))
                a.box(x1 - 0.7, yc0 + 0.15, 1.15, x1 - 0.15, yc0 + 0.7, 1.19, s.uv("steel"))
            stall += 1
    # hanging bulbs along both aisle edges: a wire, a conical enamel shade and the bulb
    for y in (6.3, 9.7):
        a.box(0.5, y - 0.01, 3.9, W - 0.5, y + 0.01, 3.92, s.uv("steel"))
        for i in range(7):
            x = 2.8 + i * 4.0
            a.pole(x, y, 3.3, 3.9, 0.012, s.uv("steel"), top=False)
            a.cylinder(x, y, 3.05, 3.3, 0.22, s.uv("shade"), 8, top=True, r_top=0.03)
            a.cylinder(x, y, 2.98, 3.08, 0.05, s.uv("bulb"), 6, bottom=True)
    # the hand cart at the south entrance: a plank bed on two wheels, a heap of cabbages on it
    cx, cy = 13.5, -0.4
    a.box(cx - 0.9, cy - 0.5, 0.55, cx + 0.9, cy + 0.5, 0.65, s.uv("wood"))
    a.box(cx - 0.9, cy - 0.5, 0.65, cx - 0.84, cy + 0.5, 0.95, s.uv("wood"))
    a.box(cx + 0.84, cy - 0.5, 0.65, cx + 0.9, cy + 0.5, 0.95, s.uv("wood"))
    a.box(cx - 1.4, cy - 0.46, 0.55, cx - 0.9, cy - 0.42, 0.6, s.uv("wood"))
    a.box(cx - 1.4, cy + 0.42, 0.55, cx - 0.9, cy + 0.46, 0.6, s.uv("wood"))
    wheel(a, cx - 0.98, cy, 0.42, 0.42, 0.06, s.uv("tyre"))
    wheel(a, cx + 0.98, cy, 0.42, 0.42, 0.06, s.uv("tyre"))
    a.box(cx - 1.0, cy - 0.02, 0.4, cx + 1.0, cy + 0.02, 0.44, s.uv("steel"))
    a.heap(cx, cy, 0.65, 0.8, 0.45, 0.4, s.uv("cabbage"), 10, 2)
    # west: a tarpaulin on bamboo poles over coconut heaps and a thatch-topped shelter
    tarp = s.uv("tarp")
    a.quad((-4.2, 2.0, 3.1), (-0.3, 2.0, 3.4), (-0.3, 8.5, 3.4), (-4.2, 8.5, 3.1), tarp, (2, 3))
    a.quad((-0.3, 2.0, 3.08), (-4.2, 2.0, 2.78), (-4.2, 8.5, 2.78), (-0.3, 8.5, 3.08), tarp, (2, 3))
    for (px, py) in ((-4.0, 2.2), (-4.0, 8.3), (-0.5, 2.2), (-0.5, 8.3), (-4.0, 5.2)):
        a.pole(px, py, 0.0, 3.1 if px < -2 else 3.4, 0.04, s.uv("bamboo"), top=False)
    for j, py in enumerate((3.4, 5.3, 7.2)):
        a.heap(-2.2, py, 0.0, 1.3, 0.8, 0.9 + 0.1 * (j % 2), s.uv("coconut"), 10, 2)
    a.box(-3.6, 9.0, 0.0, -0.6, 9.9, 0.5, s.uv("sack"))
    a.heap(-2.1, 9.45, 0.5, 1.3, 0.4, 0.35, s.uv("coconut"), 8, 1)
    # east: the flower corner, crates in two tiers with marigold, jasmine and rose heaps, under a thatch
    flowers = ["marigold", "jasmine", "rose", "marigold", "rose", "jasmine"]
    for j, kind in enumerate(flowers):
        fx = W + 0.8 + (j % 2) * 1.3
        fy = 2.2 + (j // 2) * 1.6
        cr = ["crate_r", "crate_g", "crate_b"][j % 3]
        a.box(fx, fy, 0.0, fx + 1.1, fy + 1.1, 0.36, s.uv(cr), s.uv(kind))
        a.heap(fx + 0.55, fy + 0.55, 0.36, 0.5, 0.5, 0.3, s.uv(kind), 8, 1)
    for j in range(3):
        fx = W + 0.8 + 2.9
        fy = 2.2 + j * 1.6
        a.box(fx, fy, 0.0, fx + 1.1, fy + 1.1, 0.36, s.uv("crate_b"), s.uv("crate_b"))
        a.box(fx, fy, 0.36, fx + 1.1, fy + 1.1, 0.7, s.uv("crate_g"), s.uv(flowers[j]))
    a.quad((W + 0.3, 1.5, 2.6), (W + 4.6, 1.5, 2.3), (W + 4.6, 7.6, 2.3), (W + 0.3, 7.6, 2.6), s.uv("thatch"), (2, 3))
    a.quad((W + 4.6, 1.5, 2.28), (W + 0.3, 1.5, 2.58), (W + 0.3, 7.6, 2.58), (W + 4.6, 7.6, 2.28), s.uv("thatch"), (2, 3))
    for (px, py) in ((W + 4.4, 1.7), (W + 4.4, 7.4), (W + 0.5, 1.7), (W + 0.5, 7.4)):
        a.pole(px, py, 0.0, 2.3 if px > W + 2 else 2.6, 0.04, s.uv("bamboo"), top=False)
    return a
