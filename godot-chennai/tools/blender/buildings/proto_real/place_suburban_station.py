"""A Chennai suburban railway station of the Putlur / Tirusulam / Chengalpattu kind, shortened to
48 m: one platform 48 x 8 m a metre high with a red-and-white edge wall, yellow tactile line and
red-oxide strip; a 24 m sheet-roofed shelter on steel columns; concrete benches; yellow name boards
on pillars (three rows of blocks: Tamil, English, Hindi); a small cream station building with a
red-oxide dado, a booking-window grill and a tiled lean-to roof; a mesh-sided footbridge with two
stairs over a track pair on ballast; two OHE portal masts with contact and catenary wires; a
cream-and-orange picket fence; two neem trees. Estimated from photographs of such stations; no
real station, no names.
Origin: the street-side west corner; the street is to the south (-Y), the tracks run east-west
along the north side."""
from __future__ import annotations

import numpy as np

import proto_lib as L
from proto_lib import Acc, Sheet, CELL, board, fit, flat, grill, grime_bottom, grime_top, leaves, load_photo, railing, rect, srgb, streaks, tint

NAME = "proto_suburban_station"
SIZE = (48.0, 27.0)
COLLISIONS = [
    ("COL_platform", 0.0, 6.0, 0.0, 48.0, 14.0, 1.0),
    ("COL_building", 20.0, 1.0, 0.0, 28.0, 6.0, 3.7),
    ("COL_fob", 39.0, 9.0, 7.3, 41.5, 27.0, 7.6),
]


def paint(s: Sheet) -> None:
    stucco = load_photo("white_stucco")
    conc = load_photo("dirty_concrete")
    floor = load_photo("concrete_floor_worn_001")
    iron = load_photo("worn_corrugated_iron")
    tiles = load_photo("clay_roof_tiles_02")
    rock = load_photo("dark_rock_02")
    laterite = load_photo("red_laterite_soil_stones")
    bark = load_photo("bark_brown_02")
    cream = srgb("#efe4c6")
    oxide = srgb("#8e3f2e")
    # plain wall: cream lime wash over a red-oxide dado
    wall = tint(fit(stucco, 2 * CELL, 2 * CELL, 1.0), cream, 0.8)
    rect(wall, 0, 0.7, 1, 1, oxide, 0.9)
    grime_bottom(wall, 0.35, 0.2)
    grime_top(wall, 0.2, 0.12)
    s.put("wall", 0, 0, 2, 2, wall)
    # street face of the building: booking window with a grill, a green door, a yellow board above
    front = tint(fit(stucco, 2 * CELL, 2 * CELL, 1.0, 0.3), cream, 0.8)
    rect(front, 0, 0.7, 1, 1, oxide, 0.9)
    board(front, 0.06, 0.06, 0.94, 0.24, srgb("#f0c33c"), (0.1, 0.1, 0.1), 3, 31, rows=2)
    grill(front, 0.12, 0.36, 0.4, 0.64, 4)
    rect(front, 0.1, 0.64, 0.42, 0.7, (0.5, 0.5, 0.48))  # counter ledge
    rect(front, 0.6, 0.3, 0.84, 0.99, srgb("#2f5f4b"))
    rect(front, 0.62, 0.33, 0.715, 0.62, srgb("#264d3d"))
    rect(front, 0.725, 0.33, 0.82, 0.62, srgb("#264d3d"))
    rect(front, 0.62, 0.66, 0.715, 0.96, srgb("#264d3d"))
    rect(front, 0.725, 0.66, 0.82, 0.96, srgb("#264d3d"))
    rect(front, 0.58, 0.28, 0.86, 0.3, (0.55, 0.52, 0.48))  # lintel
    grime_bottom(front, 0.3, 0.12)
    s.put("front", 2, 0, 2, 2, front)
    lv = L.clear(2 * CELL, 2 * CELL)
    leaves(lv, 11)
    s.put("leaves", 4, 0, 2, 2, lv)
    # platform surface, grey and worn
    pc = tint(fit(floor, 2 * CELL, CELL, 1.0), srgb("#b7b2a6"), 0.7)
    s.put("concrete", 6, 0, 2, 1, pc)
    # platform edge wall: red and white 1 m blocks, grime at the ballast
    edge = flat(2 * CELL, CELL, srgb("#e9e4d8"), 0.04, 4)
    rect(edge, 0, 0, 0.5, 1, srgb("#b7392a"))
    grime_bottom(edge, 0.5, 0.35)
    s.put("edge", 6, 1, 2, 1, edge)
    # asbestos-grey sheet roof, streaked
    sheet = tint(fit(iron, 2 * CELL, CELL, 0.8), srgb("#9b9c97"), 0.6)
    streaks(sheet, 0.3, 0.6, 0.9, (0.45, 0.3, 0.15), 3, 8)
    s.put("sheet", 0, 2, 2, 1, sheet)
    # yellow name board: three rows of blocks (Tamil, English, Hindi), a black frame
    nb = flat(2 * CELL, CELL, srgb("#e9c23a"), 0.03, 5)
    rect(nb, 0, 0, 1, 0.03, (0.08, 0.08, 0.08))
    rect(nb, 0, 0.97, 1, 1, (0.08, 0.08, 0.08))
    rng = np.random.default_rng(41)
    for (y0, y1, scale) in ((0.12, 0.36, 1.0), (0.44, 0.62, 0.8), (0.7, 0.88, 0.8)):
        cx = 0.08 + rng.random() * 0.05
        while cx < 0.85:
            wd = (0.05 + rng.random() * 0.06) * scale
            rect(nb, cx, y0, min(0.92, cx + wd), y1, (0.08, 0.08, 0.08))
            cx += wd + 0.018
    s.put("board", 2, 2, 2, 1, nb)
    s.put("tiles", 4, 2, 2, 1, tint(fit(tiles, 2 * CELL, CELL, 1.0), srgb("#b55a3c"), 0.5))
    # footbridge mesh: a dense grid of thin grey bars, transparent between
    mesh = L.clear(2 * CELL, CELL)
    railing(mesh, 30, (0.45, 0.46, 0.47), 0.005, (0.0, 0.32, 0.64, 0.95), 0.03)
    s.put("mesh", 6, 2, 2, 1, mesh)
    # picket fence: cream pickets with orange tips on two rails, transparent between
    pk = L.clear(2 * CELL, CELL)
    for i in range(12):
        x = (i + 0.5) / 12
        rect(pk, x - 0.022, 0.08, x + 0.022, 1.0, srgb("#e9dcc0"), alpha=1.0)
        rect(pk, x - 0.022, 0.08, x + 0.022, 0.26, srgb("#d9772c"), alpha=1.0)
        rect(pk, x - 0.012, 0.03, x + 0.012, 0.08, srgb("#d9772c"), alpha=1.0)
    rect(pk, 0, 0.34, 1, 0.4, srgb("#e9dcc0"), alpha=1.0)
    rect(pk, 0, 0.78, 1, 0.84, srgb("#e9dcc0"), alpha=1.0)
    grime_bottom(pk, 0.4, 0.2)
    s.put("picket", 0, 3, 2, 1, pk)
    # ballast with concrete sleepers (three per 2 m tile, across the tile)
    bal = tint(fit(rock, 2 * CELL, CELL, 1.4), srgb("#8a8378"), 0.65)
    for x in (1 / 6, 3 / 6, 5 / 6):
        rect(bal, x - 0.05, 0.06, x + 0.05, 0.94, (0.5, 0.49, 0.46))
        rect(bal, x - 0.05, 0.06, x + 0.05, 0.1, (0.45, 0.44, 0.42))
    s.put("ballast", 2, 3, 2, 1, bal)
    s.put("gravel", 4, 3, 1, 1, tint(fit(rock, CELL, CELL, 0.9), srgb("#8a8378"), 0.65))
    earth = tint(fit(laterite, 2 * CELL, CELL, 1.0), srgb("#c0865a"), 0.45)
    earth[..., :3] = np.clip(earth[..., :3] * 1.35, 0, 1)
    s.put("earth", 5, 3, 2, 1, earth)
    steel = flat(CELL, CELL, srgb("#6f7378"), 0.05, 6)
    streaks(steel, 0.5, 0.9, 0.6, (0.4, 0.22, 0.1), 7, 4)
    s.put("steel", 7, 3, 1, 1, steel)
    rail = flat(CELL, CELL, srgb("#5a4636"), 0.08, 8)
    rect(rail, 0, 0, 1, 0.3, (0.52, 0.5, 0.46))
    s.put("rail", 0, 4, 1, 1, rail)
    s.put("bark", 1, 4, 1, 1, tint(fit(bark, CELL, CELL, 0.6), srgb("#6b5742"), 0.5))
    bench = tint(fit(conc, CELL, CELL, 0.6), srgb("#cfc9bc"), 0.8)
    s.put("bench", 2, 4, 1, 1, bench)
    s.put("redoxide", 3, 4, 1, 1, tint(fit(floor, CELL, CELL, 0.8), srgb("#9a4a36"), 0.75))
    s.put("yellow", 4, 4, 1, 1, flat(CELL, CELL, srgb("#e4c43a"), 0.05, 9))
    s.put("grey", 5, 4, 1, 1, flat(CELL, CELL, srgb("#5c5f63"), 0.05, 10))
    lamp = flat(CELL, CELL, srgb("#ece9e0"), 0.03, 12)
    rect(lamp, 0.15, 0.35, 0.85, 0.65, (1.0, 0.97, 0.85))
    s.put("lamp", 6, 4, 1, 1, lamp)
    steps = flat(CELL, CELL, srgb("#a9a59b"), 0.05, 13)
    for i in range(3):
        rect(steps, i / 3, 0, i / 3 + 0.04, 1, (0.45, 0.44, 0.42))
        rect(steps, i / 3 + 0.04, 0, i / 3 + 0.1, 1, (0.78, 0.76, 0.72))
    s.put("steps", 7, 4, 1, 1, steps)
    wire = flat(CELL, CELL, srgb("#3a3630"), 0.05, 14)
    s.put("wire", 0, 5, 1, 1, wire)
    s.put("conc_dark", 1, 5, 2, 1, tint(fit(conc, 2 * CELL, CELL, 0.9, 0.5), srgb("#8f8a80"), 0.8))


def _stair(a: Acc, x_low: float, x_high: float, y0: float, y1: float, z_low: float, z_high: float, tread_uv, under_uv, mesh_uv) -> None:
    """A straight stair rising from x_low to x_high (eastwards), with mesh railings both sides."""
    n = max(1, round(x_high - x_low))
    a.quad((x_low, y0, z_low), (x_high, y0, z_high), (x_high, y1, z_high), (x_low, y1, z_low), tread_uv, (n, 1))
    a.quad((x_low, y1, z_low - 0.3), (x_high, y1, z_high - 0.3), (x_high, y0, z_high - 0.3), (x_low, y0, z_low - 0.3), under_uv, (n, 1))
    for y in (y0, y1):
        a.quad((x_low, y, z_low), (x_high, y, z_high), (x_high, y, z_high + 1.1), (x_low, y, z_low + 1.1), mesh_uv, (n // 2, 1))
        a.quad((x_high, y, z_high), (x_low, y, z_low), (x_low, y, z_low + 1.1), (x_high, y, z_high + 1.1), mesh_uv, (n // 2, 1))
        a.quad((x_low, y, z_low - 0.3), (x_high, y, z_high - 0.3), (x_high, y, z_high), (x_low, y, z_low), under_uv, (n, 1))
        a.quad((x_high, y, z_high - 0.3), (x_low, y, z_low - 0.3), (x_low, y, z_low), (x_high, y, z_high), under_uv, (n, 1))


def build(s: Sheet, mat) -> Acc:
    a = Acc()
    conc, earth, steel = s.uv("concrete"), s.uv("earth"), s.uv("steel")
    sheet, mesh, grey = s.uv("sheet"), s.uv("mesh"), s.uv("grey")
    W = 48.0
    # ground: laterite forecourt and the strip beyond the tracks; ballast bed
    a.floor(0, 0, W, 6, 0.0, earth, (8, 1))
    a.floor(0, 23.6, W, 27, 0.0, earth, (8, 1))
    a.floor(0, 14.0, W, 15.0, 0.2, s.uv("gravel"), (24, 1))
    a.floor(0, 15.0, W, 17.6, 0.2, s.uv("ballast"), (24, 1))
    a.floor(0, 17.6, W, 20.0, 0.2, s.uv("gravel"), (24, 1))
    a.floor(0, 20.0, W, 22.6, 0.2, s.uv("ballast"), (24, 1))
    a.floor(0, 22.6, W, 23.6, 0.2, s.uv("gravel"), (24, 1))
    a.wall((W, 23.6), (0, 23.6), 0.0, 0.2, s.uv("gravel"), 24, 1)
    for y in (16.3, 21.3):
        for dy in (-0.84, 0.84):
            a.box(0, y + dy - 0.035, 0.2, W, y + dy + 0.035, 0.36, s.uv("rail"), rep_w=12)
    # the platform: a metre high, red-and-white towards the track, grey top, yellow line, red strip
    a.wall((0, 6), (W, 6), 0.0, 1.0, s.uv("conc_dark"), 12, 1)
    a.wall((W, 14), (0, 14), 0.0, 1.0, s.uv("edge"), 24, 1)
    a.wall((0, 14), (0, 6), 0.0, 1.0, s.uv("conc_dark"), 2, 1)
    a.wall((W, 6), (W, 14), 0.0, 1.0, s.uv("conc_dark"), 2, 1)
    a.floor(0, 6, W, 13.0, 1.0, conc, (12, 1))
    a.floor(0, 13.0, W, 13.3, 1.004, s.uv("yellow"), (1, 1))
    a.floor(0, 13.3, W, 14.0, 1.0, s.uv("redoxide"), (16, 1))
    # the shelter: five steel columns in a row carrying a gable sheet roof with gutters
    for k in range(5):
        x = 12.4 + k * 5.8
        a.box(x - 0.13, 9.87, 1.0, x + 0.13, 10.13, 5.1, steel)
        a.box(x - 0.08, 7.2, 4.05, x + 0.08, 12.8, 4.3, steel)
        a.box(x - 0.08, 7.2, 4.3, x + 0.08, 7.5, 5.2, steel)
    a.gable(12.0, 6.9, 36.0, 13.1, 4.3, 5.3, sheet, "x", (10, 1), ends=True, under=True)
    for y in (6.9, 12.9):
        a.box(12.0, y - 0.05, 4.15, 36.0, y + 0.25, 4.35, steel, rep_w=4)
    # concrete benches under the shelter and two platform lamps
    for x in (15.0, 23.0, 31.0):
        a.box(x, 8.4, 1.4, x + 1.8, 8.85, 1.5, s.uv("bench"))
        a.box(x + 0.1, 8.45, 1.0, x + 0.25, 8.8, 1.4, s.uv("bench"))
        a.box(x + 1.55, 8.45, 1.0, x + 1.7, 8.8, 1.4, s.uv("bench"))
    for x in (4.0, 44.0):
        a.pole(x, 9.0, 1.0, 6.4, 0.07, steel)
        a.box(x - 0.06, 9.0, 6.2, x + 0.06, 9.9, 6.32, steel)
        a.box(x - 0.2, 9.6, 6.0, x + 0.2, 10.1, 6.2, s.uv("lamp"), bottom=True)
    # name boards on pillars near the track edge, read from both sides
    for x in (5.0, 40.0):
        for px in (x, x + 3.1):
            a.box(px - 0.1, 12.2, 1.0, px + 0.1, 12.4, 3.5, steel)
        a.panel((x + 0.1, 12.3), (x + 3.0, 12.3), 2.2, 3.4, s.uv("board"))
    # station building: cream walls, red-oxide dado, booking grill and door to the street, tiled lean-to
    bx0, bx1, by0, by1 = 20.0, 28.0, 1.0, 6.0
    a.wall((bx0, by0), (bx1, by0), 0.0, 3.15, s.uv("front"))
    a.wall((bx1, by0), (bx1, by1), 0.0, 3.15, s.uv("wall"), 2, 1)
    a.wall((bx1, by1), (bx0, by1), 0.0, 3.68, s.uv("wall"), 3, 1)
    a.wall((bx0, by1), (bx0, by0), 0.0, 3.15, s.uv("wall"), 2, 1)
    a.tri((bx1, by0, 3.15), (bx1, by1, 3.15), (bx1, by1, 3.68), s.uv("wall", 0, 0, 1, 0.3))
    a.tri((bx0, by1, 3.15), (bx0, by0, 3.15), (bx0, by1, 3.68), s.uv("wall", 0, 0, 1, 0.3))
    a.lean_to(bx0 - 0.6, by0 - 0.7, bx1 + 0.6, by1 + 0.2, 3.08, 3.78, s.uv("tiles"), "n", (4, 2), under=True)
    a.box(bx0 - 0.6, by0 - 0.7, 3.0, bx1 + 0.6, by0 - 0.55, 3.14, s.uv("conc_dark"))  # fascia board
    a.box(bx0 + 0.6, by1 - 1.6, 3.6, bx0 + 1.8, by1 - 0.4, 4.4, s.uv("grey"))         # water tank
    a.floor(bx0 - 1.5, 0.0, bx1 + 1.5, by0, 0.02, conc, (4, 1))                        # entrance apron
    for k in range(4):  # steps from the forecourt up to the platform beside the building
        a.box(28.4, 6.0 - 0.38 * (k + 1), 0.0, 30.8, 6.0, 0.25 * (k + 1), s.uv("conc_dark"))
    # footbridge: deck over both tracks, mesh sides, sheet roof, steel columns, stairs each end
    fx0, fx1 = 39.0, 41.5
    a.box(fx0, 9.0, 7.3, fx1, 27.0, 7.6, grey, rep_w=6)
    a.panel((fx0, 9.0), (fx0, 27.0), 7.6, 8.8, mesh, 9, 1)
    a.panel((fx1, 9.0), (fx1, 27.0), 7.6, 8.8, mesh, 9, 1)
    a.box(fx0 - 0.3, 8.9, 10.0, fx1 + 0.3, 27.1, 10.1, sheet, rep_w=6)
    for y in (9.2, 15.0, 20.9, 26.8):
        for x in (fx0 + 0.05, fx1 - 0.05):
            a.pole(x, y, 7.6, 10.0, 0.05, steel)
    for (y, z0) in ((9.4, 1.0), (18.8, 0.2), (26.7, 0.0)):
        for x in (fx0 + 0.2, fx1 - 0.2):
            a.box(x - 0.17, y - 0.17, z0, x + 0.17, y + 0.17, 7.3, steel, rep_h=2)
        a.box(fx0, y - 0.2, 6.9, fx1, y + 0.2, 7.3, steel)
    _stair(a, 28.5, fx0, 9.1, 11.4, 1.0, 7.3, s.uv("steps"), grey, mesh)
    _stair(a, 27.5, fx0, 24.6, 26.9, 0.0, 7.3, s.uv("steps"), grey, mesh)
    # OHE portals and wires over both tracks
    for x in (8.0, 44.0):
        for y in (14.6, 24.0):
            a.box(x - 0.14, y - 0.14, 0.0, x + 0.14, y + 0.14, 8.2, steel, rep_h=2)
        a.box(x - 0.2, 14.5, 7.4, x + 0.2, 24.1, 7.9, steel, rep_w=3)
    for y in (16.3, 21.3):
        a.box(0, y - 0.015, 5.55, W, y + 0.015, 5.58, s.uv("wire"), rep_w=1)
        a.box(0, y - 0.015, 6.75, W, y + 0.015, 6.78, s.uv("wire"), rep_w=1)
    # picket fence along the street with pillars, a gap at the building
    for (x0, x1) in ((0.0, 18.5), (29.5, W)):
        a.panel((x0, 0.5), (x1, 0.5), 0.0, 1.2, s.uv("picket"), round((x1 - x0) / 2), 1)
        n = round((x1 - x0) / 4.6)
        for k in range(n + 1):
            px = x0 + (x1 - x0) * k / n
            a.box(px - 0.15, 0.35, 0.0, px + 0.15, 0.65, 1.4, s.uv("bench"))
    # two neem trees in the forecourt, a dustbin on the platform
    a.tree(9.0, 3.4, 4.8, 0.3, 3.3, 4.2, s.uv("bark"), s.uv("leaves"))
    a.tree(38.5, 3.2, 5.4, 0.32, 3.6, 4.6, s.uv("bark"), s.uv("leaves"), (0.4, 0.3))
    a.cylinder(34.0, 8.3, 1.0, 1.75, 0.25, steel, 8)
    return a
