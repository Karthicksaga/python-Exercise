"""Marina beach: a row of fish stalls on the Loop Road side of the sand (as at Pattinapakkam and
Nochikuppam), about 14 x 6 m. Four sellers' low wooden tables with aluminium trays of seer fish
(whole and in steaks), pomfret, prawns, crabs and sardines, blue and red plastic tubs, white
thermocol ice boxes and a digital scale, shaded by beach umbrellas and a blue tarpaulin on bamboo
poles; at the east end a fish-fry stall: a steel tray of masala-red fish on the counter, a kadai of
oil on a stove, plastic stools and a blue water drum. Estimated look; no real seller, boards are
colour blocks. Origin: the landward (road-side) west corner; the sea is to the north (+Y)."""
from __future__ import annotations

import math

import numpy as np

import proto_lib as L
from proto_lib import Acc, Sheet, CELL, disc, fit, flat, load_photo, rect, srgb, streaks, tint
from place_marina_corn import beam, disc_top, ellipse, floor_sand, obox, poly, put_basics, put_stools, shell, stool, stroke, tarp_block, umbrella
from place_beach_stalls import stall_roof

NAME = "proto_marina_fish_stalls"
SIZE = (14.0, 6.0)
STALL_W = 2.5
TABLE_TOP = 0.55
LOW_STOOL = 0.3
FRY_TOP = 0.9
# What each of the four stalls lays out: (left tray, right tray, tub).
STALLS = [("seer_fish", "pomfret", "crab"), ("prawn", "sardine", "prawn"), ("seer_fish", "crab", "sardine"), ("pomfret", "prawn", "crab")]
COLLISIONS = [("COL_table_%d" % i, 0.6 + i * STALL_W, 2.0, 0.0, 2.4 + i * STALL_W, 2.9, TABLE_TOP) for i in range(4)] + [
    ("COL_fry_counter", 10.6, 2.0, 0.0, 12.6, 2.8, FRY_TOP),
    ("COL_drum", 13.2, 3.5, 0.0, 13.8, 4.1, 0.9),
]


def stall_x(i: int) -> float:
    return 0.4 + i * STALL_W


# ------------------------------------------------------------------ fish painting


def fish(t: np.ndarray, cx: float, cy: float, length: float, width: float, ang: float, back, belly, fin=None, spots: int = 0, seed: int = 0) -> None:
    """A whole fish lying on its side: a body (dark back, pale belly), a forked tail, an eye."""
    c, s_ = math.cos(ang), math.sin(ang)
    h, w = t.shape[:2]
    asp = w / h

    def at(u, v):  # u along the fish (head +), v across (belly +), in fractions of the width
        return (cx + (u * c - v * s_), cy + (u * s_ + v * c) * asp)
    fin = fin or tuple(x * 0.7 for x in back)
    tail = [at(-length * 0.45, 0), at(-length * 0.62, -width * 0.55), at(-length * 0.56, 0), at(-length * 0.62, width * 0.55)]
    poly(t, tail, fin)
    ellipse(t, cx, cy, length * 0.5, width * 0.5, ang, back, 0.45, belly=belly)
    rng = np.random.default_rng(seed)
    for _ in range(spots):
        u, v = (rng.random() - 0.5) * length * 0.7, (rng.random() - 0.7) * width * 0.4
        px, py = at(u, v)
        disc(t, px, py, width * 0.06, tuple(x * 0.55 for x in back), 0.0)
    ex, ey = at(length * 0.36, -width * 0.06)
    disc(t, ex, ey, width * 0.09, (0.9, 0.88, 0.8), 0.0)
    disc(t, ex, ey, width * 0.05, (0.05, 0.05, 0.06), 0.0)
    gx, gy = at(length * 0.26, 0)
    stroke(t, [at(length * 0.26, -width * 0.3), at(length * 0.24, width * 0.3)], width * 0.03, tuple(x * 0.6 for x in back))


def tray_ground(rgb=(0.3, 0.33, 0.36), seed: int = 0) -> np.ndarray:
    """The wet bottom of a heap (dark, so the fish read against it) with a little crushed ice."""
    t = flat(CELL, CELL, rgb, 0.08, seed)
    rng = np.random.default_rng(seed)
    for _ in range(25):
        disc(t, rng.random(), rng.random(), 0.01 + rng.random() * 0.015, (0.93, 0.95, 0.97), 0.0)
    return t


def paint_fish(kind: str, seed: int) -> np.ndarray:
    t = tray_ground(seed=seed)
    rng = np.random.default_rng(seed)
    if kind == "seer_fish":
        # long silvery fish with fine dark bars, and a row of pink steaks
        for k in range(5):
            fish(t, 0.5 + (rng.random() - 0.5) * 0.1, 0.12 + k * 0.13, 0.86, 0.15, (rng.random() - 0.5) * 0.15,
                 (0.22, 0.32, 0.46), (0.82, 0.85, 0.88), spots=16, seed=seed + k)
        for k in range(5):
            x = 0.12 + k * 0.19
            disc(t, x, 0.86, 0.085, (0.3, 0.36, 0.44), 0.2)
            disc(t, x, 0.86, 0.07, (0.95, 0.66, 0.62), 0.3)
            disc(t, x, 0.86, 0.014, (0.9, 0.9, 0.85), 0.0)
    elif kind == "pomfret":
        for j in range(3):
            for i in range(3):
                fish(t, 0.18 + i * 0.32, 0.18 + j * 0.32, 0.36, 0.28, 0.3 * (rng.random() - 0.5), (0.62, 0.64, 0.68), (0.95, 0.95, 0.94),
                     fin=(0.42, 0.44, 0.46), spots=10, seed=seed + i + j * 3)
    elif kind == "prawn":
        for _ in range(60):
            cx, cy, r = rng.random(), rng.random(), 0.05 + rng.random() * 0.02
            a0 = rng.random() * math.tau
            col = (0.92, 0.55 + rng.random() * 0.12, 0.45)
            pts = [(cx + r * math.cos(a0 + k * 0.45), cy + r * math.sin(a0 + k * 0.45)) for k in range(8)]
            for k, p in enumerate(pts):
                disc(t, p[0], p[1], 0.022 * (1 - k / 11), col, 0.4)
            disc(t, pts[0][0], pts[0][1], 0.008, (0.1, 0.1, 0.1), 0.0)
    elif kind == "crab":
        for _ in range(9):
            cx, cy = 0.12 + rng.random() * 0.76, 0.12 + rng.random() * 0.76
            col = (0.25, 0.42, 0.45) if rng.random() < 0.6 else (0.72, 0.38, 0.18)
            leg = tuple(x * 0.75 for x in col)
            for k in range(4):
                for side in (-1, 1):
                    a = side * (0.5 + k * 0.32) + (math.pi if side < 0 else 0)
                    stroke(t, [(cx, cy), (cx + 0.13 * math.cos(a), cy + 0.11 * math.sin(a)), (cx + 0.15 * math.cos(a + side * 0.4), cy + 0.15 * math.sin(a + side * 0.4))], 0.01, leg)
            for side in (-1, 1):
                disc(t, cx + side * 0.08, cy - 0.09, 0.035, tuple(x * 1.1 for x in col), 0.4)
            ellipse(t, cx, cy, 0.09, 0.06, 0.0, col, 0.5)
    elif kind == "sardine":
        for j in range(9):
            for i in range(4):
                fish(t, 0.13 + i * 0.25 + (j % 2) * 0.05, 0.06 + j * 0.11, 0.26, 0.08, 0.1 * (rng.random() - 0.5),
                     (0.12, 0.28, 0.42), (0.85, 0.88, 0.9), seed=seed + i + j * 4)
    elif kind == "fish_fry":
        t[..., :3] = np.array((0.7, 0.72, 0.74), dtype=np.float32)
        for j in range(4):
            for i in range(3):
                fish(t, 0.18 + i * 0.32, 0.13 + j * 0.24, 0.34, 0.11 + (i % 2) * 0.05, 0.2 * (rng.random() - 0.5),
                     (0.62, 0.16, 0.06), (0.78, 0.28, 0.08), fin=(0.45, 0.12, 0.05), spots=8, seed=seed + i + j * 3)
        for _ in range(8):
            disc(t, rng.random(), rng.random(), 0.02, (0.2, 0.55, 0.15), 0.0)   # curry leaves
            disc(t, rng.random(), rng.random(), 0.025, (0.95, 0.9, 0.6), 0.2)   # onion rings / lemon
    return t


def paint(s: Sheet) -> None:
    put_basics(s)
    put_stools(s, 4, 0)
    for k, kind in enumerate(("seer_fish", "pomfret", "prawn", "crab", "sardine", "fish_fry")):
        s.put(kind, k, 2, 1, 1, paint_fish(kind, 10 + k))
    planks = load_photo("worn_planks")
    s.put("wood", 7, 0, 1, 1, tint(fit(planks, CELL, CELL, 0.5), srgb("#7d6046"), 0.6))
    s.put("tub_blue", 6, 2, 1, 1, flat(CELL, CELL, srgb("#1f5fb8"), 0.04, 3))
    s.put("tub_red", 7, 2, 1, 1, flat(CELL, CELL, srgb("#c22a22"), 0.04, 4))
    water = flat(CELL, CELL, (0.3, 0.4, 0.45), 0.05, 5)
    rng = np.random.default_rng(5)
    for _ in range(12):
        disc(water, rng.random(), rng.random(), 0.05, (0.55, 0.62, 0.66), 0.0)
    s.put("water", 0, 3, 1, 1, water)
    ice = flat(CELL, CELL, (0.95, 0.95, 0.93), 0.06, 6)                # thermocol: grainy white
    for _ in range(300):
        disc(ice, rng.random(), rng.random(), 0.012, (0.86, 0.86, 0.84), 0.0)
    rect(ice, 0, 0, 1, 0.12, (0.85, 0.85, 0.82))
    rect(ice, 0, 0.12, 1, 0.14, (0.6, 0.6, 0.6), 0.6)
    s.put("icebox", 1, 3, 1, 1, ice)
    scale = flat(CELL, CELL, (0.92, 0.92, 0.9), 0.03, 7)
    rect(scale, 0.15, 0.3, 0.85, 0.6, (0.1, 0.15, 0.12))
    rect(scale, 0.25, 0.38, 0.75, 0.52, (0.3, 0.75, 0.4), 0.8)
    s.put("scale", 2, 3, 1, 1, scale)
    s.put("tarp_blue", 3, 3, 2, 1, tarp_block(2 * CELL, CELL, srgb("#2b5fb0"), 8))
    s.put("tarp_yellow", 5, 3, 2, 1, tarp_block(2 * CELL, CELL, srgb("#e2b632"), 9))
    umb = flat(CELL, CELL, (0.95, 0.95, 0.92), 0.03, 10)
    for k in range(8):
        if k % 2 == 0:
            rect(umb, k / 8, 0, (k + 1) / 8, 1, srgb("#2f6fd0"))
    s.put("umbrella", 7, 3, 1, 1, umb)
    umb2 = flat(CELL, CELL, srgb("#f0c020"), 0.03, 11)
    for k in range(8):
        if k % 2 == 0:
            rect(umb2, k / 8, 0, (k + 1) / 8, 1, srgb("#3a9a3a"))
    s.put("umbrella2", 0, 4, 1, 1, umb2)
    # the fry counter: a painted sheet front with a bilingual board; kadai oil; stove
    front = flat(2 * CELL, CELL, srgb("#b8231c"), 0.05, 12)
    L.board(front, 0.05, 0.1, 0.95, 0.48, srgb("#f6e9b6"), srgb("#1e4f8f"), 3, 91, rows=2)
    for k in range(4):
        L.disc(front, 0.15 + k * 0.23, 0.72, 0.07, (0.85, 0.35, 0.1), 0.4)
    rect(front, 0, 0.9, 1, 1, (0.12, 0.12, 0.12))
    streaks(front, 0.5, 0.8, 0.4, (0.1, 0.05, 0.03), 12, 5)
    s.put("fry_front", 1, 4, 2, 1, front)
    oil = flat(CELL, CELL, (0.18, 0.16, 0.14), 0.05, 13)
    disc(oil, 0.5, 0.5, 0.42, (0.55, 0.36, 0.1), 0.2)
    for k in range(5):
        disc(oil, 0.35 + (k % 3) * 0.15, 0.42 + (k // 3) * 0.16, 0.06, (0.62, 0.18, 0.06), 0.4)
    s.put("oil", 3, 4, 1, 1, oil)
    s.put("dark", 4, 4, 1, 1, flat(CELL, CELL, (0.16, 0.16, 0.17), 0.06, 14))
    drum = flat(CELL, CELL, srgb("#2253b8"), 0.04, 15)
    for y in (0.25, 0.75):
        rect(drum, 0, y - 0.03, 1, y + 0.03, srgb("#1a3f8c"))
    s.put("drum", 5, 4, 1, 1, drum)
    net = L.clear(CELL, CELL)
    for k in range(10):
        stroke(net, [(k / 10, 0), (k / 10 + 0.3, 1)], 0.006, (0.3, 0.55, 0.5), alpha=1.0)
        stroke(net, [(k / 10, 0), (k / 10 - 0.3, 1)], 0.006, (0.3, 0.55, 0.5), alpha=1.0)
    s.put("net_hang", 6, 4, 1, 1, net)
    s.put("sand_wet", 0, 5, 2, 1, tint(fit(load_photo("coast_sand_01"), 2 * CELL, CELL, 0.6, 0.3), srgb("#b8a27a"), 0.6))


def tray(a: Acc, s: Sheet, cx: float, cy: float, z: float, kind: str, r: float = 0.3) -> None:
    """A round aluminium tray with its fish heaped low (the top drawn flat with the fish painting)."""
    steel = s.uv("steel")
    a.cylinder(cx, cy, z, z + 0.05, r, steel, 10, top=False)
    a.cylinder(cx, cy, z + 0.03, z + 0.08, r - 0.02, s.uv(kind), 10, top=False, r_top=r - 0.07)
    disc_top(a, cx, cy, z + 0.08, r - 0.07, s.uv(kind), 10)


def tub(a: Acc, s: Sheet, cx: float, cy: float, colour: str, kind: str, h: float = 0.36) -> None:
    """A plastic tub on the sand, water and fish showing at the top."""
    uv = s.uv(f"tub_{colour}")
    shell(a, cx, cy, 0.0, h, 0.26, 0.32, uv, 10)
    disc_top(a, cx, cy, h - 0.06, 0.3, s.uv(kind), 10)
    a.cylinder(cx, cy, h - 0.02, h, 0.33, uv, 10, top=False)


def build(s: Sheet, mat) -> Acc:
    a = Acc()
    floor_sand(a, s, *SIZE)
    a.floor(0.3, 1.6, 13.9, 4.6, 0.01, s.uv("sand_wet"), (5, 1))
    pole, wood, steel = s.uv("pole"), s.uv("wood"), s.uv("steel")
    for i, (left, right, in_tub) in enumerate(STALLS):
        x0 = stall_x(i)
        # the low table: a plank top on four legs, two trays on it
        a.box(x0 + 0.2, 2.0, TABLE_TOP - 0.05, x0 + 2.0, 2.9, TABLE_TOP, wood, wood, bottom=True)
        for (lx, ly) in ((x0 + 0.25, 2.05), (x0 + 1.95, 2.05), (x0 + 0.25, 2.85), (x0 + 1.95, 2.85)):
            a.box(lx - 0.03, ly - 0.03, 0.0, lx + 0.03, ly + 0.03, TABLE_TOP - 0.05, wood, top=False)
        tray(a, s, x0 + 0.62, 2.45, TABLE_TOP, left)
        tray(a, s, x0 + 1.42, 2.45, TABLE_TOP, right)
        # a digital scale on alternate stalls, a tub and an ice box beside the table
        if i % 2 == 0:
            a.box(x0 + 1.75, 2.7, TABLE_TOP, x0 + 1.97, 2.88, TABLE_TOP + 0.07, s.uv("scale"), steel)
        tub(a, s, x0 + 0.35, 1.45, "blue" if i % 2 == 0 else "red", in_tub)
        a.box(x0 + 1.55, 3.3, 0.0, x0 + 2.15, 3.72, 0.4, s.uv("icebox"))
        a.box(x0 + 1.52, 3.27, 0.4, x0 + 2.18, 3.75, 0.46, s.uv("icebox"))
        # the seller's low stool behind the table
        a.box(x0 + 0.62, 3.3, 0.0, x0 + 0.98, 3.6, LOW_STOOL, wood)
        # shade: an umbrella over the first and third, a blue tarpaulin over the second and fourth
        if i % 2 == 0:
            umbrella(a, x0 + 1.25, 3.95, 2.45, 1.45, s.uv("umbrella" if i == 0 else "umbrella2"), pole, 8)
    stall_roof(a, stall_x(1) + 0.15, 1.8, stall_x(1) + 2.3, 4.2, 2.2, 2.5, s.uv("tarp_blue"), s, 2)
    stall_roof(a, stall_x(3) + 0.15, 1.8, stall_x(3) + 2.3, 4.2, 2.2, 2.5, s.uv("tarp_blue"), s, 2)
    # a net hung to dry on a line behind the stalls
    for x in (2.0, 6.0):
        a.cylinder(x, 4.9, 0.0, 1.9, 0.04, pole, 6)
    a.panel((2.0, 4.9), (6.0, 4.9), 0.6, 1.8, s.uv("net_hang"), 4, 1)
    # ---- the fish-fry stall at the east end
    stall_roof(a, 10.5, 1.6, 13.8, 4.4, 2.3, 2.6, s.uv("tarp_yellow"), s, 2)
    a.box(10.6, 2.0, 0.0, 12.6, 2.8, FRY_TOP, s.uv("fry_front"), steel)
    a.box(10.75, 2.1, FRY_TOP, 12.0, 2.7, FRY_TOP + 0.03, steel)
    a.box(10.8, 2.15, FRY_TOP + 0.03, 11.95, 2.65, FRY_TOP + 0.035, s.uv("fish_fry"))
    a.box(12.05, 2.2, FRY_TOP, 12.5, 2.6, FRY_TOP + 0.12, s.uv("dark"), s.uv("seer_fish"))   # raw fish waiting in a tray
    # the stove and kadai beside the counter
    a.box(12.75, 2.1, 0.0, 13.35, 2.7, 0.7, s.uv("dark"))
    shell(a, 13.05, 2.4, 0.7, 0.86, 0.12, 0.32, s.uv("dark"), 10)
    disc_top(a, 13.05, 2.4, 0.82, 0.29, s.uv("oil"), 10)
    a.box(12.8, 2.75, 0.0, 13.3, 3.05, 0.55, s.uv("tub_red"))                                  # gas cylinder cover
    # the blue water drum, plastic stools in front
    a.cylinder(13.5, 3.8, 0.0, 0.9, 0.3, s.uv("drum"), 10, top=True)
    for (sx, sy, c) in STOOLS:
        stool(a, s, sx, sy, c)
    return a


# (x, deep, colour): stools in front of the fry stall; `build_kinds.py` seats people on some.
STOOLS = [(10.9, 1.1, "red"), (11.6, 0.95, "green"), (12.3, 1.15, "blue"), (13.2, 1.3, "red")]
