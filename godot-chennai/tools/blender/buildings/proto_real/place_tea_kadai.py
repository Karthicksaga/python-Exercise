"""A roadside tea kadai (petty shop), about 4 x 3 m: a sheet roof on a yellow angle-iron frame,
mint distemper walls, a steel counter with the tea urn, a copper samovar, a kettle, glass jars and a
case of buns, snack sachets and bananas hanging from the roof edge, a newspaper rack, a bench, a blue
drum and a gas cylinder. Estimated from how these stalls look; no real shop, no names.
Origin: the street-side west corner; the street is to the south (-Y); the kiosk sits back 0.6 m."""
from __future__ import annotations

import numpy as np

import proto_lib as L
from proto_lib import Acc, Sheet, CELL, board, disc, fit, flat, grime_bottom, grime_top, load_photo, produce, rect, sachet_strips, srgb, streaks, tint

NAME = "proto_tea_kadai"
SIZE = (6.8, 4.6)  # footprint in metres (x across, y deep) for placing it in the city
COLLISIONS = [("COL_kiosk", 0.3, 0.6, 0.0, 3.9, 3.0, 2.7), ("COL_bench", 4.1, 0.2, 0.0, 5.9, 0.7, 0.5)]




def paint(s: Sheet) -> None:
    plaster = load_photo("plastered_wall_02")
    concrete = load_photo("dirty_concrete")
    iron = load_photo("worn_corrugated_iron")
    metal = load_photo("metal_plate")
    planks = load_photo("worn_planks")
    floor = load_photo("concrete_floor_worn_001")
    mint = srgb("#d2e2cc")
    # walls: mint distemper, sooty under the roof, grimy at the foot
    wall = tint(fit(plaster, 2 * CELL, 2 * CELL, 1.0), mint, 0.8)
    grime_top(wall, 0.35, 0.2)
    grime_bottom(wall, 0.45, 0.3)
    s.put("wall", 0, 0, 2, 2, wall)
    # back wall seen through the front: shelves of bottles, tins and boxes under a tube light
    back = tint(fit(plaster, 2 * CELL, 2 * CELL, 1.0, 0.4), srgb("#a8bfae"), 0.8)
    back[..., :3] *= 0.75
    rng = np.random.default_rng(5)
    for j, y in enumerate((0.22, 0.42, 0.62, 0.82)):
        rect(back, 0.04, y + 0.1, 0.96, y + 0.125, (0.35, 0.22, 0.12))  # shelf board
        x = 0.06
        while x < 0.92:
            w = 0.03 + rng.random() * 0.05
            c = [(0.85, 0.3, 0.1), (0.95, 0.85, 0.3), (0.2, 0.5, 0.3), (0.85, 0.85, 0.8), (0.2, 0.3, 0.7), (0.6, 0.2, 0.2)][rng.integers(6)]
            rect(back, x, y + 0.1 - 0.06 - rng.random() * 0.04, x + w, y + 0.1, c)
            x += w + 0.012
    rect(back, 0.15, 0.08, 0.85, 0.1, (1.0, 1.0, 0.95))  # tube light
    rect(back, 0.1, 0.04, 0.9, 0.13, (1.0, 1.0, 0.9), 0.25)
    s.put("back", 2, 0, 2, 2, back)
    # stainless steel counter front with a dark kick plate and finger smudges
    counter = tint(fit(metal, 2 * CELL, CELL, 0.7), srgb("#cfd3d6"), 0.6)
    counter[..., :3] = np.clip(counter[..., :3] * 1.8, 0, 1)
    rect(counter, 0, 0.8, 1, 1, (0.12, 0.12, 0.12))
    for i in range(1, 4):
        rect(counter, i / 4 - 0.004, 0, i / 4 + 0.004, 0.8, (0.55, 0.57, 0.6))
    s.put("counter", 4, 0, 2, 1, counter)
    # sheet roof, rusty along the laps
    sheet = tint(fit(iron, 2 * CELL, CELL, 0.8), srgb("#8e9298"), 0.55)
    streaks(sheet, 0.3, 0.5, 0.9, (0.5, 0.25, 0.1), 3, 8)
    s.put("sheet", 4, 1, 2, 1, sheet)
    # painted angle-iron frame: yellow with rust at the welds; fascia board green with cream blocks
    frame = flat(CELL, CELL, srgb("#e4b436"), 0.06, 2)
    streaks(frame, 0.5, 0.9, 0.5, (0.45, 0.22, 0.08), 4, 4)
    s.put("frame", 6, 0, 1, 1, frame)
    fascia = flat(2 * CELL, CELL, srgb("#1f6b45"), 0.03, 3)
    board(fascia, 0.02, 0.1, 0.98, 0.9, srgb("#1f6b45"), srgb("#f3e5a8"), 3, 21, rows=2)
    s.put("fascia", 6, 1, 2, 1, fascia)
    # steel (urn, kettle), copper (samovar), glass jars
    steel = tint(fit(metal, CELL, CELL, 0.5), srgb("#d8dadc"), 0.5)
    steel[..., :3] = np.clip(steel[..., :3] * 1.9, 0, 1)
    rect(steel, 0.35, 0, 0.5, 1, (1, 1, 1), 0.25)
    s.put("steel", 7, 0, 1, 1, steel)
    copper = flat(CELL, CELL, srgb("#b5672e"), 0.08, 6)
    rect(copper, 0.3, 0, 0.42, 1, (0.95, 0.75, 0.5), 0.35)
    rect(copper, 0, 0.3, 1, 0.34, (0.5, 0.25, 0.1), 0.6)
    rect(copper, 0, 0.7, 1, 0.74, (0.5, 0.25, 0.1), 0.6)
    s.put("copper", 0, 2, 1, 1, copper)
    jar = flat(CELL, CELL, srgb("#caa24a"), 0.1, 7)
    rect(jar, 0, 0, 1, 0.18, (0.75, 0.1, 0.1))  # red lid
    rect(jar, 0.2, 0.22, 0.32, 0.95, (1, 1, 0.95), 0.4)  # glass highlight
    for i in range(12):
        disc(jar, 0.25 + (i % 4) * 0.18, 0.35 + (i // 4) * 0.2, 0.06, (0.9, 0.7, 0.3), 0.5)
    s.put("jar", 1, 2, 1, 1, jar)
    # hanging sachet strips, bananas, a newspaper rack
    sach = L.clear(2 * CELL, 2 * CELL)
    sachet_strips(sach, 5, 2)
    s.put("sachets", 2, 2, 2, 2, sach)
    ban = flat(CELL, CELL, (0, 0, 0))
    produce(ban, "banana", 3)
    s.put("banana", 4, 2, 1, 1, ban)
    news = L.clear(CELL, CELL)
    for i in range(4):
        rect(news, 0.05 + i * 0.24, 0.02, 0.24 + i * 0.24, 0.98, (0.9, 0.9, 0.86), alpha=1.0)
        for j in range(8):
            rect(news, 0.07 + i * 0.24, 0.1 + j * 0.1, 0.22 + i * 0.24, 0.12 + j * 0.1, (0.25, 0.25, 0.25), 0.8)
        rect(news, 0.06 + i * 0.24, 0.03, 0.23 + i * 0.24, 0.08, (0.8, 0.1, 0.1), 0.9)
    s.put("news", 5, 2, 1, 1, news)
    # bench wood, blue drum, red gas cylinder, concrete, red-oxide floor, menu board
    s.put("wood", 6, 2, 1, 1, tint(fit(planks, CELL, CELL, 0.5), srgb("#7a4a26"), 0.7))
    drum = flat(CELL, CELL, srgb("#1f4f9a"), 0.05, 8)
    rect(drum, 0, 0.3, 1, 0.34, (0.1, 0.25, 0.5))
    rect(drum, 0, 0.66, 1, 0.7, (0.1, 0.25, 0.5))
    s.put("drum", 7, 2, 1, 1, drum)
    gas = flat(CELL, CELL, srgb("#b5261c"), 0.05, 9)
    rect(gas, 0, 0, 1, 0.12, (0.5, 0.5, 0.5))
    grime_bottom(gas, 0.5, 0.4)
    s.put("gas", 0, 3, 1, 1, gas)
    conc = tint(fit(concrete, 2 * CELL, CELL, 0.8), srgb("#cbbfa8"), 0.7)
    grime_bottom(conc, 0.5, 0.5)
    s.put("concrete", 6, 3, 2, 1, conc)
    s.put("floor", 1, 3, 1, 1, tint(fit(floor, CELL, CELL, 0.8), srgb("#8e4a36"), 0.75))
    menu = flat(CELL, CELL, srgb("#f2efe4"), 0.03, 10)
    for j in range(7):
        rect(menu, 0.08, 0.1 + j * 0.12, 0.55 + (j % 3) * 0.08, 0.16 + j * 0.12, (0.15, 0.15, 0.2))
        rect(menu, 0.78, 0.1 + j * 0.12, 0.92, 0.16 + j * 0.12, (0.7, 0.1, 0.1))
    rect(menu, 0, 0, 1, 0.03, (0.1, 0.4, 0.2))
    rect(menu, 0, 0.97, 1, 1, (0.1, 0.4, 0.2))
    s.put("menu", 4, 3, 1, 1, menu)
    # a tube-light-lit glass case of buns and vadai: amber contents behind glass
    case = flat(CELL, CELL, srgb("#e8d9b0"), 0.05, 11)
    for i in range(3):
        for j in range(2):
            disc(case, 0.2 + i * 0.3, 0.3 + j * 0.4, 0.1, (0.78, 0.5, 0.2), 0.5)
    rect(case, 0.1, 0, 0.2, 1, (1, 1, 1), 0.35)
    rect(case, 0, 0.47, 1, 0.52, (0.5, 0.5, 0.5))
    s.put("case", 5, 3, 1, 1, case)


def build(s: Sheet, mat) -> Acc:
    a = Acc()
    conc = s.uv("concrete")
    wall, back = s.uv("wall"), s.uv("back")
    frame = s.uv("frame")
    x0, x1, y0, y1 = 0.3, 3.9, 0.6, 3.0
    # plinth and floor
    a.box(x0 - 0.1, y0 - 0.1, 0.0, x1 + 0.1, y1 + 0.1, 0.15, conc, s.uv("floor"))
    # three walls, 2.5 m, the front open above the counter
    a.wall((x1, y0), (x1, y1), 0.15, 2.5, wall)
    a.wall((x1, y1), (x0, y1), 0.15, 2.5, wall, 2, 1)
    a.wall((x0, y1), (x0, y0), 0.15, 2.5, wall)
    a.wall((x0 + 0.02, y1 - 0.02), (x1 - 0.02, y1 - 0.02), 0.15, 2.5, back)        # inside of the back wall
    a.wall((x0 + 0.02, y0 + 0.05), (x0 + 0.02, y1 - 0.02), 0.15, 2.5, wall)        # inside west
    a.wall((x1 - 0.02, y1 - 0.02), (x1 - 0.02, y0 + 0.05), 0.15, 2.5, wall)        # inside east
    # counter across the front: steel front, a formica top, a shelf of glasses under it
    a.box(x0, y0 - 0.05, 0.15, x1, y0 + 0.55, 1.0, s.uv("counter"), s.uv("steel"), rep_w=2)
    # the roof: a lean-to of sheets on an angle-iron frame, projecting 0.9 m over the pavement
    rx0, rx1, ry0, ry1 = x0 - 0.25, x1 + 0.25, y0 - 0.9, y1 + 0.15
    a.lean_to(rx0, ry0, rx1, ry1, 2.35, 2.75, s.uv("sheet"), "n", (3, 2), under=True)
    for px in (x0 - 0.05, x1 - 0.05):
        a.pole(px + 0.05, ry0 + 0.1, 0.0, 2.38, 0.04, frame)
    a.box(rx0, ry0 + 0.02, 2.2, rx1, ry0 + 0.08, 2.36, frame)                 # front angle
    a.wall((rx0 + 0.1, ry0 + 0.01), (rx1 - 0.1, ry0 + 0.01), 1.95, 2.3, s.uv("fascia"))  # board over the front
    a.box(rx0, ry1 - 0.08, 2.6, rx1, ry1, 2.76, frame)                         # rear angle
    # things on the counter: a steel urn with a cone lid, a copper samovar, a kettle, jars, a glass case
    a.cylinder(x0 + 0.5, y0 + 0.3, 1.0, 1.55, 0.24, s.uv("steel"), 10)
    a.cone(x0 + 0.5, y0 + 0.3, 1.55, 1.72, 0.26, s.uv("steel"), 10)
    a.cylinder(x0 + 1.25, y0 + 0.28, 1.0, 1.42, 0.2, s.uv("copper"), 10)
    a.cylinder(x0 + 1.25, y0 + 0.28, 1.42, 1.5, 0.22, s.uv("copper"), 10, r_top=0.08)
    a.cylinder(x0 + 1.25, y0 + 0.28, 1.5, 1.62, 0.04, s.uv("copper"), 6)
    a.cylinder(x0 + 1.75, y0 + 0.25, 1.0, 1.22, 0.14, s.uv("steel"), 8)         # kettle
    for i in range(4):
        a.cylinder(x0 + 2.15 + i * 0.3, y0 + 0.2, 1.0, 1.28, 0.11, s.uv("jar"), 8)
    a.box(x0 + 2.0, y0 + 0.38, 1.0, x0 + 3.3, y0 + 0.6, 1.45, s.uv("case"), s.uv("steel"))  # glass case of buns
    a.box(x0 + 3.35, y0 + 0.05, 1.0, x0 + 3.55, y0 + 0.25, 1.15, s.uv("steel"))             # a stack of glasses
    # hanging sachet strips from the roof edge, a banana bunch, a newspaper rack on the west post
    for hx in (x0 + 1.9, x0 + 2.75):
        a.panel((hx - 0.4, ry0 + 0.2), (hx + 0.4, ry0 + 0.2), 1.2, 2.15, s.uv("sachets"))
    a.panel((x0 + 0.9, ry0 + 0.25), (x0 + 1.6, ry0 + 0.25), 1.35, 2.15, s.uv("sachets", 0.1, 0, 0.9, 1))
    a.heap(x0 + 0.4, ry0 + 0.35, 1.55, 0.14, 0.12, 0.5, s.uv("banana"), 6, 2)      # bananas hanging (a bunch)
    a.panel((x0 - 0.3, ry0 + 0.1), (x0 - 0.3, ry0 + 0.9), 0.9, 1.9, s.uv("news"))
    a.panel((x1 + 0.3, ry0 + 0.6), (x1 + 0.3, ry0 + 0.12), 1.4, 1.95, s.uv("menu"))
    # outside: a wooden bench, a blue drum, a gas cylinder, a dustbin; a pavement slab
    a.box(4.1, 0.2, 0.42, 5.9, 0.7, 0.5, s.uv("wood"), rep_w=2)
    for bx in (4.2, 5.7):
        a.box(bx, 0.25, 0.0, bx + 0.1, 0.65, 0.42, s.uv("wood"))
    a.cylinder(x1 + 0.6, y1 - 0.5, 0.0, 0.9, 0.3, s.uv("drum"), 10)
    a.cylinder(x0 - 0.55, y1 - 0.6, 0.0, 0.7, 0.16, s.uv("gas"), 8)
    a.cylinder(x0 - 0.55, y1 - 0.6, 0.7, 0.8, 0.07, s.uv("steel"), 6)
    a.cylinder(x0 - 0.5, y0 - 0.6, 0.0, 0.55, 0.2, s.uv("drum"), 8)
    a.floor(-0.4, -1.2, 6.4, 3.4, 0.01, conc, (4, 2))
    return a


