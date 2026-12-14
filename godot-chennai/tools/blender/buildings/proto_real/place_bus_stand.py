"""A suburban bus terminus of the Chengalpattu kind, 40 x 24 m: a yellow concrete gateway arch
on two square pylons with a curved lattice between them, a long passenger shelter (flat slab on
round columns, a fascia with bay numbers, concrete benches, railings between bays, a yellow-black
kerb along the bays), an enquiry block with a sheet lean-to roof, a blue bilingual name board, a
time-table board, a drinking-water tank and dustbins, on an asphalt apron with bay markings. No
buses (the game has them). Estimated from photographs of such stands; no real place, no names.
Origin: the street-side west corner; the street is to the south (-Y); buses enter through the arch."""
from __future__ import annotations

import math

import numpy as np

import proto_lib as L
from proto_lib import Acc, Sheet, CELL, board, disc, fit, flat, grill, grime_bottom, grime_top, load_photo, railing, rect, srgb, streaks, stripes, tint

NAME = "proto_bus_stand"
SIZE = (40.0, 24.0)
COLLISIONS = [
    ("COL_pylon_w", 7.5, 0.5, 0.0, 8.5, 1.5, 9.0),
    ("COL_pylon_e", 15.5, 0.5, 0.0, 16.5, 1.5, 9.0),
    ("COL_enquiry", 1.0, 14.0, 0.0, 7.0, 19.0, 3.4),
    ("COL_kerb", 7.0, 13.6, 0.0, 35.5, 14.0, 0.3),
    ("COL_compound_n", 0.0, 23.8, 0.0, 40.0, 24.0, 1.6),
    ("COL_compound_e", 39.8, 0.0, 0.0, 40.0, 24.0, 1.6),
    ("COL_compound_w", 0.0, 2.0, 0.0, 0.2, 24.0, 1.6),
]


def paint(s: Sheet) -> None:
    asphalt = load_photo("asphalt_02")
    plaster = load_photo("yellow_plaster_02")
    plaster2 = load_photo("plastered_wall_04")
    concrete = load_photo("concrete_wall_008")
    white = load_photo("white_stucco")
    iron = load_photo("worn_corrugated_iron")
    metal = load_photo("metal_plate")
    # apron: dark asphalt with oil stains and tyre polish
    ap = tint(fit(asphalt, 2 * CELL, 2 * CELL, 1.0), srgb("#5a5955"), 0.7)
    rng = np.random.default_rng(21)
    for _ in range(5):
        cx, cy = rng.random(), rng.random()
        rect(ap, cx - 0.08, cy - 0.05, cx + 0.08, cy + 0.05, (0.2, 0.19, 0.18), 0.3)
    s.put("apron", 0, 0, 2, 2, ap)
    # the arch: yellow distemper over plaster, rain streaks and black grime under every ledge
    yel = tint(fit(plaster, 2 * CELL, 2 * CELL, 1.0), srgb("#e6bd4f"), 0.8)
    yel[..., :3] = np.clip(yel[..., :3] * 1.75, 0, 1)
    streaks(yel, 0.5, 0.9, 0.4, (0.45, 0.36, 0.16), 22, 6)
    grime_top(yel, 0.3, 0.12)
    grime_bottom(yel, 0.4, 0.2)
    s.put("yellow", 2, 0, 2, 2, yel)
    # shelter slab and beams: grey concrete, grimy edge; round columns: cream above, oxide below
    conc = tint(fit(concrete, 2 * CELL, CELL, 0.9), srgb("#c4beb2"), 0.75)
    grime_top(conc, 0.25, 0.3)
    s.put("concrete", 4, 0, 2, 1, conc)
    colm = tint(fit(plaster2, CELL, 2 * CELL, 1.0), srgb("#e6dcc6"), 0.8)
    rect(colm, 0, 0.62, 1, 1, srgb("#8d4432"), 0.85)
    rect(colm, 0, 0.6, 1, 0.63, srgb("#f0ebe0"), 0.9)
    grime_bottom(colm, 0.45, 0.2)
    s.put("colm", 6, 0, 1, 2, colm)
    # fascia: cream band, blue bay-number plates with white blocks, a red stripe
    fas = tint(fit(plaster2, 2 * CELL, CELL, 0.6), srgb("#ebe3d0"), 0.85)
    rect(fas, 0, 0.0, 1, 0.08, srgb("#b23a2a"), 0.9)
    rect(fas, 0.4, 0.2, 0.6, 0.8, srgb("#1d4f9a"))
    rect(fas, 0.45, 0.32, 0.55, 0.68, (0.97, 0.97, 0.95), 0.95)
    grime_top(fas, 0.2, 0.15)
    s.put("fascia", 4, 1, 2, 1, fas)
    # yellow-black kerb, bay-edge marking, bench, railing cut-out
    kerb = flat(2 * CELL, CELL, srgb("#e6c447"), 0.05, 23)
    stripes(kerb, 8, srgb("#e6c447"), (0.1, 0.1, 0.1), vertical=True)
    grime_bottom(kerb, 0.4, 0.4)
    s.put("kerb", 7, 0, 1, 1, fit(kerb, CELL, CELL, 0.5))
    mark = flat(CELL, CELL, (0.92, 0.92, 0.88), 0.05, 24)
    mark[..., :3] *= 0.9
    s.put("marking", 7, 1, 1, 1, mark)
    bench = tint(fit(concrete, CELL, CELL, 0.5), srgb("#b8b2a6"), 0.8)
    rect(bench, 0, 0, 1, 0.1, srgb("#8d4432"), 0.8)
    s.put("bench", 0, 2, 1, 1, bench)
    rail = L.clear(CELL, CELL)
    railing(rail, 7, (0.45, 0.47, 0.5), 0.02, (0.02, 0.5, 0.9), 0.05)
    s.put("railing", 1, 2, 1, 1, rail)
    # enquiry block: cream walls with a red-oxide dado; a bay with the counter window and a door
    wall = tint(fit(plaster2, 2 * CELL, 2 * CELL, 1.0), srgb("#e4dcc5"), 0.8)
    rect(wall, 0, 0.68, 1, 1, srgb("#8d4432"), 0.85)
    rect(wall, 0, 0.66, 1, 0.69, srgb("#f0ebe0"), 0.9)
    grime_bottom(wall, 0.4, 0.2)
    grime_top(wall, 0.2, 0.15)
    s.put("wall", 2, 2, 2, 2, wall)
    bay = wall.copy()
    grill(bay, 0.1, 0.3, 0.45, 0.6, 5)
    rect(bay, 0.08, 0.6, 0.47, 0.66, (0.75, 0.72, 0.66))  # the counter ledge
    rect(bay, 0.1, 0.16, 0.45, 0.27, srgb("#1d4f9a"))     # ENQUIRY plate (blocks)
    rect(bay, 0.13, 0.19, 0.3, 0.24, (0.97, 0.97, 0.95), 0.95)
    rect(bay, 0.33, 0.19, 0.42, 0.24, (0.97, 0.97, 0.95), 0.95)
    rect(bay, 0.62, 0.28, 0.88, 1.0, srgb("#2f5d3a"))     # green steel door
    for i in range(1, 5):
        rect(bay, 0.62 + i * 0.052 - 0.003, 0.28, 0.62 + i * 0.052 + 0.003, 1.0, (0.12, 0.25, 0.16))
    rect(bay, 0.6, 0.26, 0.9, 0.28, (0.75, 0.72, 0.66))
    s.put("bay", 4, 2, 2, 2, bay)
    # sheet roof, blue name board (two block lines), time-table board, tank, bin, compound wall
    sheet = tint(fit(iron, 2 * CELL, CELL, 0.9), srgb("#9a9ea2"), 0.55)
    streaks(sheet, 0.5, 0.95, 0.8, (0.5, 0.26, 0.1), 25, 8)
    s.put("sheet", 6, 2, 2, 1, sheet)
    name = flat(2 * CELL, CELL, srgb("#1f4fa0"), 0.03, 26)
    board(name, 0.02, 0.04, 0.98, 0.96, srgb("#1f4fa0"), (0.97, 0.97, 0.95), 4, 27, rows=2)
    rect(name, 0.03, 0.2, 0.13, 0.8, (0.95, 0.9, 0.5), 0.9)  # the emblem patch
    s.put("name", 6, 3, 2, 1, name)
    tt = flat(CELL, CELL, (0.94, 0.93, 0.88), 0.03, 28)
    rect(tt, 0, 0, 1, 0.12, srgb("#1f4fa0"))
    for j in range(9):
        rect(tt, 0.05, 0.18 + j * 0.09, 0.95, 0.182 + j * 0.09, (0.3, 0.3, 0.32))
        rect(tt, 0.08, 0.2 + j * 0.09, 0.4 + (j % 3) * 0.1, 0.25 + j * 0.09, (0.15, 0.15, 0.2), 0.8)
        rect(tt, 0.75, 0.2 + j * 0.09, 0.9, 0.25 + j * 0.09, (0.6, 0.1, 0.1), 0.8)
    s.put("timetable", 0, 3, 1, 1, tt)
    steel = tint(fit(metal, CELL, CELL, 0.5), srgb("#d0d3d6"), 0.5)
    steel[..., :3] = np.clip(steel[..., :3] * 1.8, 0, 1)
    s.put("steel", 1, 3, 1, 1, steel)
    binc = flat(CELL, CELL, srgb("#2f7a46"), 0.05, 29)
    rect(binc, 0, 0.88, 1, 1, (0.1, 0.1, 0.1))
    grime_bottom(binc, 0.4, 0.3)
    s.put("bin", 0, 4, 1, 1, binc)
    comp = tint(fit(white, 2 * CELL, CELL, 1.0), srgb("#ebe6d8"), 0.7)
    rect(comp, 0, 0.0, 1, 0.07, srgb("#b23a2a"), 0.9)
    grime_bottom(comp, 0.55, 0.4)
    streaks(comp, 0.5, 0.9, 0.5, (0.4, 0.38, 0.32), 30, 6)
    s.put("compound", 1, 4, 2, 1, comp)
    # the arch lattice bars (yellow, plain) and a lamp
    latt = flat(CELL, CELL, srgb("#e8c257"), 0.05, 31)
    grime_bottom(latt, 0.25, 0.3)
    s.put("lattice", 3, 4, 1, 1, latt)
    # pavement slabs and a laterite verge outside the apron
    pav = tint(fit(load_photo("concrete_pavers_02"), 2 * CELL, CELL, 1.0), srgb("#b9b1a2"), 0.75)
    s.put("pavement", 4, 4, 2, 1, pav)
    s.put("verge", 6, 4, 2, 1, tint(fit(load_photo("red_laterite_soil_stones"), 2 * CELL, CELL, 0.9), srgb("#9a7a58"), 0.7))
    s.put("floor", 0, 5, 1, 1, tint(fit(load_photo("concrete_floor_worn_001"), CELL, CELL, 0.8), srgb("#8e4a36"), 0.75))
    tank = steel.copy()
    rect(tank, 0.1, 0.1, 0.9, 0.2, (0.2, 0.4, 0.8), 0.8)
    s.put("tank", 1, 5, 1, 1, tank)


def build(s: Sheet, mat) -> Acc:
    a = Acc()
    W, D = 40.0, 24.0
    yellow, conc, latt = s.uv("yellow"), s.uv("concrete"), s.uv("lattice")
    # apron, pavement in front of the shelter and the enquiry block, verge outside the south edge
    a.floor(0, 0, W, D, 0.01, s.uv("apron"), (8, 5))
    a.floor(-3, -4, W + 3, 0, 0.0, s.uv("verge"), (10, 1))
    a.floor(5.5, 14.0, 36.0, 20.5, 0.16, s.uv("pavement"), (12, 3))
    a.box(5.5, 13.95, 0.0, 36.0, 14.05, 0.16, s.uv("kerb"), rep_w=30)       # platform edge
    a.box(7.0, 13.5, 0.0, 35.5, 13.95, 0.3, s.uv("kerb"), rep_w=28)         # yellow-black kerb
    # bay markings: white lines on the apron, one per bay, and a long stop line
    for i in range(6):
        x = 7.0 + i * 5.0
        a.floor(x - 0.08, 7.0, x + 0.08, 13.4, 0.02, s.uv("marking"))
    a.floor(7.0, 7.0, 35.0, 7.15, 0.02, s.uv("marking"), (6, 1))
    # the gateway arch on the street edge: two pylons, three fins each side, two curved ribs
    # joined by a lattice of verticals
    for px in (8.0, 16.0):
        a.box(px - 0.5, 0.5, 0.0, px + 0.5, 1.5, 9.0, yellow, top=False, rep_h=3)
        a.box(px - 0.65, 0.35, 8.95, px + 0.65, 1.65, 9.15, yellow)
        a.box(px - 0.5, 0.3, -0.0, px + 0.5, 1.7, 0.6, yellow)             # plinth
        for k, z in enumerate((6.2, 7.2, 8.2)):
            d = 1 if px > 12 else -1
            x0 = px + d * 0.5
            x1 = px + d * 2.4
            a.box(min(x0, x1), 0.7, z, max(x0, x1), 1.3, z + 0.3, yellow)
    n = 12
    arc = []
    for i in range(n + 1):
        t = i / n
        x = 8.5 + 7.0 * t
        z = 7.0 + 2.2 * math.sin(math.pi * t)
        arc.append((x, 1.0, z))
    lower = [(x, y, z - 1.6) for (x, y, z) in arc]
    a.sweep(arc, 0.3, 0.17, latt, caps=False, rep_len=1)
    a.sweep(lower, 0.3, 0.17, latt, caps=False, rep_len=1)
    for i in range(1, n, 2):
        x, _, z = arc[i]
        a.box(x - 0.12, 0.8, z - 1.6, x + 0.12, 1.2, z, latt)
    a.box(8.5, 0.82, 6.9, 15.5, 1.18, 7.1, latt)                           # the horizontal chord
    a.panel((8.6, 0.6), (15.4, 0.6), 5.5, 6.7, s.uv("name"))               # the name board across the gate
    for px in (8.7, 15.3):
        a.pole(px, 0.6, 5.3, 6.9, 0.04, s.uv("steel"), top=False)
    # passenger shelter: slab on round columns, a fascia all round, benches and railings per bay
    sx0, sx1, sy0, sy1 = 5.0, 35.0, 14.3, 20.3
    zs = 3.6
    a.box(sx0 - 0.6, sy0 - 0.9, zs, sx1 + 0.6, sy1 + 0.4, zs + 0.3, conc, bottom=True, rep_w=10)
    a.box(sx0 - 0.6, sy0 - 0.9, zs - 0.6, sx1 + 0.6, sy0 - 0.85, zs, s.uv("fascia"), rep_w=6)
    a.box(sx0 - 0.6, sy1 + 0.35, zs - 0.6, sx1 + 0.6, sy1 + 0.4, zs, s.uv("fascia"), rep_w=6)
    a.box(sx0 - 0.6, sy0 - 0.9, zs - 0.6, sx0 - 0.55, sy1 + 0.4, zs, s.uv("fascia"), rep_w=3)
    a.box(sx1 + 0.55, sy0 - 0.9, zs - 0.6, sx1 + 0.6, sy1 + 0.4, zs, s.uv("fascia"), rep_w=3)
    colm = s.uv("colm")
    for i in range(7):
        x = sx0 + i * 5.0
        for y in (sy0, sy1):
            a.cylinder(x, y, 0.16, zs, 0.25, colm, 8, top=False)
    for i in range(6):
        x0 = sx0 + i * 5.0
        a.box(x0 + 1.0, sy0 + 2.2, 0.16, x0 + 4.0, sy0 + 2.7, 0.6, s.uv("bench"), rep_w=2)
        a.box(x0 + 1.0, sy0 + 3.6, 0.16, x0 + 4.0, sy0 + 4.1, 0.6, s.uv("bench"), rep_w=2)
        if i > 0:
            a.panel((x0, sy0 + 0.4), (x0, sy0 + 5.6), 0.16, 1.1, s.uv("railing"), 4, 1)
    a.box(sx0 + 0.3, sy1 - 0.1, 0.16, sx1 - 0.3, sy1, 1.0, s.uv("railing"), rep_w=24)  # rear railing wall
    for i in range(3):
        x = sx0 + 2.5 + i * 12.0
        a.cylinder(x, sy0 + 5.2, 0.16, 0.9, 0.28, s.uv("bin"), 8)
    # the enquiry and ticket block west of the shelter, with its lean-to sheet roof
    ex0, ex1, ey0, ey1 = 1.0, 7.0, 14.0, 19.0
    a.box(ex0 - 0.2, ey0 - 0.2, 0.0, ex1 + 0.2, ey1 + 0.2, 0.16, s.uv("concrete"))
    a.floor(ex0, ey0, ex1, ey1, 0.17, s.uv("floor"), (3, 2))
    a.wall((ex0, ey0), (ex1, ey0), 0.16, 3.2, s.uv("bay"), 1, 1)                 # street face: window, door
    a.wall((ex1, ey0), (ex1, ey1), 0.16, 3.2, s.uv("wall"), 2, 1)
    a.wall((ex1, ey1), (ex0, ey1), 0.16, 3.2, s.uv("wall"), 2, 1)
    a.wall((ex0, ey1), (ex0, ey0), 0.16, 3.2, s.uv("wall"), 2, 1)
    a.box(ex0 - 0.1, ey0 - 0.1, 3.2, ex1 + 0.1, ey1 + 0.1, 3.35, conc, bottom=True)
    a.lean_to(ex0 - 0.6, ey0 - 0.9, ex1 + 0.4, ey1 + 0.3, 3.3, 3.9, s.uv("sheet"), "n", (3, 2), under=True)
    a.panel((ex0 + 0.2, ey0 - 0.7), (ex1 - 0.2, ey0 - 0.7), 3.6, 4.6, s.uv("name"))     # the name board
    for px in (ex0 + 0.3, ex1 - 0.3):
        a.pole(px, ey0 - 0.7, 3.3, 4.7, 0.04, s.uv("steel"), top=False)
    a.panel((ex1 + 0.02, ey0 + 1.0), (ex1 + 0.02, ey0 + 2.2), 1.2, 2.4, s.uv("timetable"))
    # drinking-water tank on a stand beside the block, a chained steel tumbler shelf
    a.box(ex1 + 0.6, ey0 + 3.2, 0.16, ex1 + 1.4, ey0 + 3.9, 0.9, conc)
    a.box(ex1 + 0.55, ey0 + 3.15, 0.9, ex1 + 1.45, ey0 + 3.95, 1.7, s.uv("tank"), s.uv("steel"))
    a.cylinder(ex1 + 1.0, ey0 + 3.55, 1.7, 1.85, 0.1, s.uv("steel"), 6)
    # compound walls on the north and east, and the west beyond the gate, with piers
    comp = s.uv("compound")
    a.box(0.0, D - 0.2, 0.0, W, D, 1.6, comp, rep_w=16)
    a.box(W - 0.2, 0.0, 0.0, W, D, 1.6, comp, rep_w=10)
    a.box(0.0, 2.0, 0.0, 0.2, D, 1.6, comp, rep_w=9)
    for i in range(9):
        a.box(i * 5.0 - 0.15, D - 0.3, 0.0, i * 5.0 + 0.15, D + 0.1, 1.85, comp)
    # a tall lamp mast in the apron and two lamps on the compound wall
    a.pole(31.0, 5.0, 0.0, 10.0, 0.12, s.uv("steel"), top=True)
    a.box(30.3, 4.8, 9.6, 31.7, 5.2, 9.8, s.uv("steel"))
    return a
