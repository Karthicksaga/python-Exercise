"""Marina beach: the fun stalls on the sand, about 14 x 8 m. A balloon shooting stall (a 3 x 2 m board
of coloured balloons pinned on dark cloth under a yellow tarpaulin on bamboo poles, a counter with
three air guns lying on it, a tube lamp and a bulb), a ring-toss table of prizes behind a rope
line, and a toy seller's pole hung with diamond kites, balloons and pinwheels; plastic stools
round about. Estimated look; no real stall, boards are colour blocks. Origin: the landward west
corner; the sea is to the north (+Y)."""
from __future__ import annotations

import math

import numpy as np

import proto_lib as L
from proto_lib import Acc, Sheet, CELL, disc, fit, flat, load_photo, rect, srgb, streaks, tint
from place_marina_corn import beam, disc_top, ellipse, floor_sand, obox, poly, put_basics, put_stools, stool, stroke, tarp_block, xcyl
from place_beach_stalls import stall_roof

NAME = "proto_marina_games"
SIZE = (14.0, 8.0)
COLLISIONS = [
    ("COL_counter", 1.0, 3.4, 0.0, 4.0, 3.9, 0.95),
    ("COL_board", 0.9, 5.9, 0.0, 4.1, 6.1, 2.7),
    ("COL_ring_table", 6.5, 4.0, 0.0, 8.5, 5.2, 0.55),
    ("COL_kite_pole", 11.7, 4.4, 0.0, 11.9, 4.6, 3.6),
]
BALLOON_COLS = [(0.85, 0.1, 0.12), (0.95, 0.8, 0.1), (0.15, 0.45, 0.9), (0.2, 0.7, 0.25), (0.95, 0.45, 0.1),
                (0.85, 0.2, 0.6), (0.95, 0.95, 0.95), (0.55, 0.2, 0.75)]


def paint(s: Sheet) -> None:
    put_basics(s)
    put_stools(s, 4, 0)
    rng = np.random.default_rng(5)
    # the balloon board: rows of shiny balloons pinned on dark cloth, a few burst (just the knot)
    bb = flat(3 * CELL, 2 * CELL, (0.08, 0.07, 0.1), 0.05, 2)
    rect(bb, 0, 0, 1, 0.04, srgb("#c8281e"))
    rect(bb, 0, 0.96, 1, 1, srgb("#c8281e"))
    for j in range(7):
        for i in range(14):
            cx = (i + 0.5 + (j % 2) * 0.5) / 14.5
            cy = 0.1 + j * 0.13
            if rng.random() < 0.12:
                disc(bb, cx, cy + 0.04, 0.006, (0.8, 0.8, 0.8), 0.0)
                continue
            col = BALLOON_COLS[rng.integers(len(BALLOON_COLS))]
            ellipse(bb, cx, cy, 0.024, 0.029, math.pi / 2, col, 0.35)
            disc(bb, cx - 0.008, cy - 0.025, 0.006, tuple(min(1, c * 0.5 + 0.55) for c in col), 0.0)   # the shine
    s.put("balloons", 0, 2, 3, 2, bb)
    cloth = flat(CELL, CELL, (0.1, 0.09, 0.12), 0.06, 3)
    s.put("cloth", 7, 0, 1, 1, cloth)
    s.put("tarp_yellow", 3, 2, 2, 1, tarp_block(2 * CELL, CELL, srgb("#e2b632"), 4))
    s.put("tarp_blue", 3, 3, 2, 1, tarp_block(2 * CELL, CELL, srgb("#2b5fb0"), 5))
    planks = load_photo("worn_planks")
    s.put("wood", 5, 2, 1, 1, tint(fit(planks, CELL, CELL, 0.5), srgb("#8a6a48"), 0.6))
    front = flat(2 * CELL, CELL, srgb("#1e4f8f"), 0.05, 6)
    L.board(front, 0.05, 0.12, 0.95, 0.5, srgb("#f4d23c"), srgb("#c8281e"), 3, 81, rows=2)
    for k in range(5):
        disc(front, 0.12 + k * 0.19, 0.72, 0.06, BALLOON_COLS[k], 0.3)
    rect(front, 0, 0.9, 1, 1, (0.12, 0.12, 0.12))
    s.put("front", 6, 2, 2, 1, front)
    gun = flat(CELL, CELL, (0.12, 0.12, 0.13), 0.04, 7)
    rect(gun, 0, 0.5, 1, 1, (0.45, 0.28, 0.14))     # the lower half: the wooden stock
    s.put("gun", 5, 3, 1, 1, gun)
    lamp = flat(CELL, CELL, (1.0, 0.98, 0.9), 0.02, 8)
    s.put("lamp", 6, 3, 1, 1, lamp)
    s.put("rope", 7, 3, 1, 1, tint(fit(load_photo("hessian_380"), CELL, CELL, 0.3), srgb("#d9c79a"), 0.6))
    # ring-toss: the table cloth, prize boxes, plastic rings
    tc = flat(CELL, CELL, srgb("#c8281e"), 0.05, 9)
    for k in range(8):
        rect(tc, k / 8, 0, k / 8 + 0.06, 1, srgb("#f0e8d0"), 0.9)
    s.put("table_cloth", 0, 4, 1, 1, tc)
    prizes = flat(CELL, CELL, (0.9, 0.9, 0.88), 0.03, 10)
    for i in range(4):
        rect(prizes, i * 0.25, 0, i * 0.25 + 0.25, 1, BALLOON_COLS[(i * 3) % 8])
        rect(prizes, i * 0.25 + 0.04, 0.2, i * 0.25 + 0.21, 0.5, (0.98, 0.97, 0.92), 0.9)
        disc(prizes, i * 0.25 + 0.125, 0.35, 0.05, BALLOON_COLS[(i * 3 + 2) % 8], 0.3)
    s.put("prizes", 1, 4, 1, 1, prizes)
    rings = flat(CELL, CELL, (0.95, 0.7, 0.1), 0.04, 11)
    for k in range(6):
        rect(rings, 0, k / 6, 1, k / 6 + 0.08, (0.9, 0.2, 0.3) if k % 2 else (0.2, 0.6, 0.9))
    s.put("rings", 2, 4, 1, 1, rings)
    # kites (diamonds with a cross spar and a tail, cut-out), a balloon bunch, pinwheels
    kites = L.clear(2 * CELL, CELL)
    for k in range(4):
        cx = (k + 0.5) / 4
        c1, c2 = BALLOON_COLS[k * 2 % 8], BALLOON_COLS[(k * 2 + 3) % 8]
        poly(kites, [(cx, 0.04), (cx + 0.1, 0.4), (cx, 0.8), (cx - 0.1, 0.4)], c1, alpha=1.0)
        poly(kites, [(cx, 0.04), (cx + 0.1, 0.4), (cx, 0.4)], c2, alpha=1.0)
        poly(kites, [(cx, 0.4), (cx - 0.1, 0.4), (cx, 0.8)], c2, alpha=1.0)
        stroke(kites, [(cx, 0.04), (cx, 0.8)], 0.004, (0.3, 0.2, 0.1), alpha=1.0)
        stroke(kites, [(cx - 0.1, 0.4), (cx + 0.1, 0.4)], 0.004, (0.3, 0.2, 0.1), alpha=1.0)
        stroke(kites, [(cx, 0.8), (cx + 0.02, 0.88), (cx - 0.02, 0.96)], 0.006, c2, alpha=1.0)
    s.put("kites", 3, 4, 2, 1, kites)
    bunch = L.clear(CELL, 2 * CELL)
    for k in range(16):
        bx, by = 0.5 + (rng.random() - 0.5) * 0.7, 0.08 + rng.random() * 0.32
        stroke(bunch, [(bx, by), (0.5, 0.92)], 0.006, (0.85, 0.85, 0.85), alpha=1.0)
    for k in range(16):
        bx, by = 0.5 + (rng.random() - 0.5) * 0.7, 0.08 + rng.random() * 0.32
        col = BALLOON_COLS[k % 8]
        ellipse(bunch, bx, by, 0.11, 0.13, math.pi / 2, col, 0.3, alpha=1.0)
        disc(bunch, bx - 0.035, by - 0.04, 0.025, tuple(min(1, c * 0.5 + 0.55) for c in col), 0.0, alpha=1.0)
    s.put("bunch", 5, 4, 1, 2, bunch)
    pin = L.clear(CELL, CELL)
    for k in range(4):
        t0 = k * math.pi / 2
        poly(pin, [(0.5, 0.5), (0.5 + 0.45 * math.cos(t0), 0.5 + 0.45 * math.sin(t0)), (0.5 + 0.3 * math.cos(t0 + 0.9), 0.5 + 0.3 * math.sin(t0 + 0.9))], BALLOON_COLS[k * 2], alpha=1.0)
    disc(pin, 0.5, 0.5, 0.05, (0.95, 0.95, 0.9), 0.0, alpha=1.0)
    s.put("pinwheel", 6, 4, 1, 1, pin)
    s.put("sand_dark", 0, 5, 2, 1, tint(fit(load_photo("coast_sand_01"), 2 * CELL, CELL, 0.6, 0.3), srgb("#c9b488"), 0.6))
    s.put("dark", 2, 5, 1, 1, flat(CELL, CELL, (0.12, 0.12, 0.13), 0.06, 12))


def gun(a: Acc, s: Sheet, x: float, y: float, z: float, yaw: float) -> None:
    """An air rifle lying on the counter: a thin barrel and a wooden stock."""
    c, s_ = math.cos(yaw), math.sin(yaw)
    g = s.uv("gun", 0, 0, 1, 0.45)
    w = s.uv("gun", 0, 0.55, 1, 1)
    beam(a, (x, y, z + 0.03), (x + c * 0.55, y + s_ * 0.55, z + 0.03), 0.012, g, (0, 0, 1))
    beam(a, (x - c * 0.05, y - s_ * 0.05, z + 0.035), (x - c * 0.38, y - s_ * 0.38, z + 0.035), 0.035, w, (0, 0, 1), hh=0.035)


def build(s: Sheet, mat) -> Acc:
    a = Acc()
    floor_sand(a, s, *SIZE)
    a.floor(0.5, 2.4, 5.0, 7.0, 0.01, s.uv("sand_dark"), (2, 2))
    pole, wood, steel, dark = s.uv("pole"), s.uv("wood"), s.uv("steel"), s.uv("dark")
    # ---- the balloon shooting stall
    stall_roof(a, 0.8, 2.9, 4.2, 6.4, 2.45, 2.85, s.uv("tarp_yellow"), s, 3)
    a.wall((1.0, 6.0), (4.0, 6.0), 0.6, 2.6, s.uv("balloons"))                      # the board, facing the street
    a.wall((4.0, 6.06), (1.0, 6.06), 0.0, 2.65, s.uv("cloth"), 2, 1)                 # its back
    a.wall((1.0, 6.03), (4.0, 6.03), 0.0, 0.6, s.uv("cloth"), 2, 1)                  # cloth below it
    for x in (0.95, 4.05):
        a.box(x - 0.04, 5.98, 0.0, x + 0.04, 6.08, 2.7, pole)
    a.box(0.9, 5.98, 2.6, 4.1, 6.08, 2.68, pole)
    a.wall((0.8, 6.4), (0.8, 2.9), 0.0, 1.6, s.uv("tarp_blue"), 2, 1)               # side screens
    a.wall((4.2, 2.9), (4.2, 6.4), 0.0, 1.6, s.uv("tarp_blue"), 2, 1)
    a.box(1.0, 3.4, 0.0, 4.0, 3.9, 0.95, s.uv("front"), wood)                        # the counter
    for k, gx in enumerate((1.35, 2.25, 3.15)):
        gun(a, s, gx, 3.62 + (k % 2) * 0.08, 0.95, 0.12 * (k - 1))
    a.cylinder(3.75, 3.65, 0.95, 1.05, 0.08, s.uv("rings"), 8)                      # a tin of pellets
    # a tube light under the front of the roof, and a bulb hanging nearer the board
    a.box(1.4, 3.0, 2.28, 3.6, 3.06, 2.33, s.uv("lamp"))
    beam(a, (2.5, 5.2, 2.6), (2.5, 5.2, 2.15), 0.004, dark, caps=False)
    a.box(2.44, 5.14, 2.05, 2.56, 5.26, 2.15, s.uv("lamp"))
    stool(a, s, 3.6, 4.9, "red")                                                     # the operator's stool
    # ---- ring-toss: a cloth table of prizes on the sand, a rope line to throw from
    a.box(6.5, 4.0, 0.0, 8.5, 5.2, 0.55, s.uv("table_cloth"), s.uv("table_cloth"))
    for j in range(3):
        for i in range(5):
            px, py = 6.75 + i * 0.38, 4.2 + j * 0.38
            if (i + j) % 2:
                a.box(px - 0.08, py - 0.06, 0.55, px + 0.08, py + 0.06, 0.75 + 0.05 * (i % 3), s.uv("prizes"))
            else:
                a.cylinder(px, py, 0.55, 0.78, 0.05, s.uv("prizes"), 6)
    for k in range(4):
        a.cylinder(8.75, 4.4, 0.0 + k * 0.03, 0.03 + k * 0.03, 0.12, s.uv("rings"), 8)  # a stack of rings
    a.cylinder(8.75, 4.4, 0.0, 0.5, 0.012, pole, 4)
    for x in (6.0, 9.0):
        a.box(x - 0.03, 2.77, 0.0, x + 0.03, 2.83, 0.3, pole)
    beam(a, (6.0, 2.8, 0.25), (9.0, 2.8, 0.25), 0.01, s.uv("rope"), caps=False)
    # ---- the toy seller: a bamboo pole with a cross piece, kites, a balloon bunch, pinwheels
    a.cylinder(11.8, 4.5, 0.0, 3.5, 0.05, pole, 6)
    beam(a, (10.7, 4.5, 3.2), (12.9, 4.5, 3.2), 0.03, pole, (0, 0, 1))
    for k, kx in enumerate((10.85, 11.3, 12.3, 12.75)):
        zt = 3.15 - (k % 2) * 0.25
        a.panel((kx - 0.2, 4.5), (kx + 0.2, 4.5), zt - 0.9, zt, s.uv("kites", k / 4, 0, (k + 1) / 4, 1))
    a.panel((11.55, 4.0), (12.35, 4.6), 1.9, 3.5, s.uv("bunch"))
    a.panel((11.75, 4.75), (12.15, 3.85), 1.95, 3.45, s.uv("bunch"))
    for k in range(5):
        pz = 1.2 + k * 0.32
        a.panel((11.85, 4.38 - (k % 2) * 0.06), (12.2, 4.38 - (k % 2) * 0.06), pz, pz + 0.35, s.uv("pinwheel"))
    a.box(10.9, 4.9, 0.0, 11.5, 5.3, 0.4, wood)                                       # a crate of spare kites
    a.panel((10.95, 5.1), (11.45, 5.1), 0.35, 0.95, s.uv("kites", 0, 0, 0.25, 1))
    # ---- plastic stools left about
    for (sx, sy, c) in STOOLS:
        stool(a, s, sx, sy, c)
    return a


STOOLS = [(5.4, 1.4, "red"), (5.9, 1.9, "blue"), (9.8, 1.4, "green"), (10.4, 1.9, "red"), (9.6, 6.4, "blue"), (13.0, 2.0, "green")]
