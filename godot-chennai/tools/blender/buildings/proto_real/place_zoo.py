"""A big city zoo's entrance and walking compound, 108 x 84 m, of the Vandalur kind: a compound wall
with a gateway on two green pylons under a name board, ticket booths either side of a paved plaza
with queue railings, a spine path into a rounded-rectangle walking loop through lawn and trees, shade
shelters with benches, a snack kiosk, and six pens round the loop: elephants (dry ditch with a moat
and a low wall), tigers (a four-and-a-half-metre mesh fence round boulders and a den), hippos (a
pool with a concrete rim), spotted deer (a lawn paddock), macaques (an island in a moat) and
crocodiles (a pond with a sand bank). Pen boards are colour blocks (the game writes the words). No
animals here (`PlaceAnimals` stands the CC0 models in the pens). Estimated from how such zoos
look; no real zoo plan, no names (the board's words come from the map).
Origin: the street-side west corner; the street is to the south (-Y); visitors come in through the
gate at x 45.8 .. 62.2, buy tickets at the booths and walk the loop anticlockwise or clockwise.
Atlas painted here from the CC0 photographs of `textures_src`."""
from __future__ import annotations

import math

import numpy as np

import proto_lib as L
from place_park import _loop, _tree, _bush
from proto_lib import Acc, Sheet, CELL, board, disc, fit, flat, grill, grime_bottom, grime_top, leaves, load_photo, railing, rect, srgb, streaks, stripes, tint

NAME = "proto_zoo"
W, D = 108.0, 84.0
SIZE = (W, D)
GATE_X0, GATE_X1 = 45.8, 62.2  # the gate's clear opening
# the walking loop's centre line: a rounded rectangle (kinds.json repeats this)
LOOP_X0, LOOP_X1, LOOP_Y0, LOOP_Y1, LOOP_R, LOOP_HALF = 30.0, 78.0, 26.0, 58.0, 5.0, 2.0
# the pens: name -> (x0, y0, x1, y1, side the visitors look from)
PENS = {
    "elephant": (2.0, 20.0, 24.0, 62.0, "e"),
    "tiger": (84.0, 38.0, 106.0, 62.0, "w"),
    "hippo": (84.0, 8.0, 106.0, 34.0, "w"),
    "deer": (26.0, 66.0, 56.0, 83.0, "s"),
    "monkey": (58.0, 66.0, 76.0, 83.0, "s"),
    "crocodile": (80.0, 66.0, 106.0, 83.0, "s"),
}
Z_LAWN, Z_PLAZA, Z_PATH, Z_PEN = 0.01, 0.05, 0.06, 0.03
ISLAND = (67.0, 75.0, 4.2, 0.5)  # the monkeys' island: x, y, radius, top
BANK = (86.0, 68.0, 100.0, 77.0, 0.12)  # the crocodiles' sand bank


def _corner(cx, cy, a0):
    return [(cx + LOOP_R * math.cos(math.radians(a0 + k * 22.5)), cy + LOOP_R * math.sin(math.radians(a0 + k * 22.5))) for k in range(5)]


def loop_path() -> list:
    pts = []
    for (cx, cy, a0) in ((LOOP_X1 - LOOP_R, LOOP_Y0 + LOOP_R, -90), (LOOP_X1 - LOOP_R, LOOP_Y1 - LOOP_R, 0),
                         (LOOP_X0 + LOOP_R, LOOP_Y1 - LOOP_R, 90), (LOOP_X0 + LOOP_R, LOOP_Y0 + LOOP_R, 180)):
        pts += _corner(cx, cy, a0)
    return pts


def collisions() -> list:
    out = [
        ("COL_pylon_w", GATE_X0 - 1.8, 0.4, 0.0, GATE_X0, 2.2, 9.0),
        ("COL_pylon_e", GATE_X1, 0.4, 0.0, GATE_X1 + 1.8, 2.2, 9.0),
        ("COL_wall_sw", 0.0, 0.0, 0.0, GATE_X0 - 1.8, 0.4, 2.2),
        ("COL_wall_se", GATE_X1 + 1.8, 0.0, 0.0, W, 0.4, 2.2),
        ("COL_wall_w", 0.0, 0.4, 0.0, 0.4, D, 2.2),
        ("COL_wall_e", W - 0.4, 0.4, 0.0, W, D, 2.2),
        ("COL_wall_n", 0.4, D - 0.4, 0.0, W - 0.4, D, 2.2),
        ("COL_kiosk", 52.0, 41.0, 0.0, 55.0, 43.5, 2.5),
    ]
    for bx in (34.0, 40.0, 65.0, 71.0):
        out.append((f"COL_booth_{int(bx)}", bx, 6.0, 0.0, bx + 3.0, 8.6, 2.8))
    for name, (x0, y0, x1, y1, view) in PENS.items():
        for side, (a, b, c, d) in {"s": (x0, y0 - 0.1, x1, y0 + 0.1), "n": (x0, y1 - 0.1, x1, y1 + 0.1),
                                    "w": (x0 - 0.1, y0, x0 + 0.1, y1), "e": (x1 - 0.1, y0, x1 + 0.1, y1)}.items():
            if side == view:
                a, b, c, d = {"s": (x0, y0, x1, y0 + 0.4), "n": (x0, y1 - 0.4, x1, y1), "w": (x0, y0, x0 + 0.4, y1), "e": (x1 - 0.4, y0, x1, y1)}[side]
                out.append((f"COL_{name}_{side}", a, b, 0.0, c, d, 1.0))
            else:
                out.append((f"COL_{name}_{side}", a, b, 0.0, c, d, 2.0))
    out.append(("COL_pool", 88.0, 8.0, 0.0, 104.0, 23.0, 0.45))
    return out


COLLISIONS = collisions()


def _cut(t, texture, bg, line, step=0.1):
    """A chain-link cut-out: a diamond mesh of thin lines on a transparent block."""
    h, w = t.shape[:2]
    t[..., 3] = 0.0
    n = int(1 / step)
    ys, xs = np.mgrid[0:h, 0:w]
    u, v = xs / w * n, ys / h * n
    d1 = np.abs(((u + v) % 1.0) - 0.5) < 0.07
    d2 = np.abs(((u - v) % 1.0) - 0.5) < 0.07
    on = d1 | d2
    t[on, :3] = line
    t[on, 3] = 1.0
    rect(t, 0, 0, 1, 0.025, bg, alpha=1.0)
    rect(t, 0, 0.975, 1, 1, bg, alpha=1.0)


def paint(s: Sheet) -> None:
    grass, leafy = load_photo("sparse_grass"), load_photo("leafy_grass")
    pavers, laterite, sand = load_photo("concrete_pavers_02"), load_photo("red_laterite_soil_stones"), load_photo("coast_sand_01")
    granite, boulder, stucco = load_photo("granite_wall"), load_photo("rock_boulder_dry"), load_photo("white_stucco")
    plaster = load_photo("plastered_wall_04")
    iron, planks, bark = load_photo("worn_corrugated_iron"), load_photo("worn_planks"), load_photo("bark_brown_02")
    concrete, metal = load_photo("concrete_wall_008"), load_photo("metal_plate")
    lawn = tint(fit(leafy, 2 * CELL, 2 * CELL, 1.0), srgb("#a8bf62"), 0.55)
    lawn[..., :3] = np.clip(lawn[..., :3] * 1.15, 0, 1)
    s.put("lawn", 0, 0, 2, 2, lawn)
    plaza = tint(fit(pavers, 2 * CELL, 2 * CELL, 1.0), srgb("#cbbfae"), 0.55)
    s.put("paving", 2, 0, 2, 2, plaza)
    path = tint(fit(pavers, 2 * CELL, CELL, 0.7), srgb("#b98f74"), 0.65)
    rect(path, 0, 0, 1, 0.05, srgb("#7a4a38"), 0.7)
    rect(path, 0, 0.95, 1, 1, srgb("#7a4a38"), 0.7)
    s.put("path", 4, 0, 2, 1, path)
    dirt = tint(fit(laterite, 2 * CELL, CELL, 0.9), srgb("#a2754f"), 0.7)
    s.put("dirt", 6, 0, 2, 1, dirt)
    water = flat(CELL, CELL, srgb("#2c5a53"), 0.05, 41)
    rng = np.random.default_rng(42)
    for _ in range(70):
        x, y = rng.random(), rng.random()
        rect(water, x, y, min(1, x + 0.05 + rng.random() * 0.1), min(1, y + 0.012), (0.78, 0.88, 0.84), 0.3)
    s.put("water", 4, 1, 1, 1, water)
    stone = tint(fit(granite, CELL, CELL, 0.6), srgb("#9c968a"), 0.6)
    grime_bottom(stone, 0.4, 0.5)
    s.put("stone", 5, 1, 1, 1, stone)
    s.put("rock", 6, 1, 1, 1, tint(fit(boulder, CELL, CELL, 0.7), srgb("#8f877a"), 0.6))
    s.put("sand", 7, 1, 1, 1, tint(fit(sand, CELL, CELL, 0.8), srgb("#dcc79d"), 0.45))
    # compound wall: cream wash, green dado, grime; gate pylons and beam in the zoo's green and cream
    wall = tint(fit(stucco, 2 * CELL, 2 * CELL, 1.0), srgb("#ece4cf"), 0.75)
    rect(wall, 0, 0.7, 1, 1, srgb("#2f7a46"), 0.85)
    rect(wall, 0, 0.68, 1, 0.71, srgb("#f3eee0"), 0.9)
    grime_bottom(wall, 0.45, 0.3)
    streaks(wall, 0.5, 0.9, 0.5, (0.45, 0.42, 0.34), 43, 6)
    s.put("wall", 0, 2, 2, 2, wall)
    gate = tint(fit(plaster, 2 * CELL, 2 * CELL, 1.0), srgb("#3e8a55"), 0.7)
    rect(gate, 0, 0.0, 1, 0.08, srgb("#f0e6c2"), 0.9)
    rect(gate, 0, 0.42, 1, 0.46, srgb("#f0e6c2"), 0.9)
    grime_bottom(gate, 0.4, 0.2)
    grime_top(gate, 0.25, 0.12)
    s.put("gate", 2, 2, 2, 2, gate)
    name = flat(2 * CELL, CELL, srgb("#1f6b3c"), 0.03, 44)
    board(name, 0.02, 0.05, 0.98, 0.95, srgb("#1f6b3c"), (0.97, 0.97, 0.93), 4, 45, rows=2)
    disc(name, 0.075, 0.5, 0.045, (0.96, 0.8, 0.3), 0.3)
    s.put("name", 4, 2, 2, 1, name)
    tickets = flat(2 * CELL, CELL, srgb("#e8b83a"), 0.03, 46)
    board(tickets, 0.02, 0.08, 0.98, 0.92, srgb("#e8b83a"), srgb("#20201c"), 3, 47, rows=1)
    s.put("tickets", 6, 2, 2, 1, tickets)
    sheet = tint(fit(iron, 2 * CELL, CELL, 0.9), srgb("#8e9a8f"), 0.55)
    streaks(sheet, 0.5, 0.95, 0.8, (0.5, 0.26, 0.1), 48, 8)
    s.put("sheet", 4, 3, 2, 1, sheet)
    mesh = L.clear(2 * CELL, CELL)
    _cut(mesh, None, srgb("#4e5a50"), (0.5, 0.54, 0.52))
    s.put("mesh", 6, 3, 2, 1, mesh)
    rail = L.clear(2 * CELL, CELL)
    railing(rail, 14, (0.16, 0.2, 0.17), 0.012, (0.0, 0.5, 0.92), 0.06)
    s.put("railing", 0, 4, 2, 1, rail)
    s.put("timber", 2, 4, 1, 1, tint(fit(planks, CELL, CELL, 0.5), srgb("#6e4a2c"), 0.7))
    bench = tint(fit(concrete, CELL, CELL, 0.5), srgb("#b8b2a6"), 0.8)
    rect(bench, 0, 0, 1, 0.1, srgb("#2f7a46"), 0.8)
    s.put("bench", 3, 4, 1, 1, bench)
    binc = flat(CELL, CELL, srgb("#2f7a46"), 0.05, 49)
    rect(binc, 0, 0.88, 1, 1, (0.1, 0.1, 0.1))
    grime_bottom(binc, 0.4, 0.3)
    s.put("bin", 4, 4, 1, 1, binc)
    steel = tint(fit(metal, CELL, CELL, 0.5), srgb("#d0d3d6"), 0.5)
    steel[..., :3] = np.clip(steel[..., :3] * 1.8, 0, 1)
    s.put("steel", 5, 4, 1, 1, steel)
    s.put("bark", 6, 4, 1, 1, tint(fit(bark, CELL, CELL, 0.6), srgb("#6b5a48"), 0.4))
    kerb = flat(2 * CELL, CELL, srgb("#e6c447"), 0.05, 50)
    stripes(kerb, 8, srgb("#e6c447"), (0.1, 0.1, 0.1), vertical=True)
    s.put("kerb", 7, 4, 1, 1, fit(kerb, CELL, CELL, 0.5))
    big = L.clear(2 * CELL, 2 * CELL)
    leaves(big, 51, ((0.2, 0.4, 0.14), (0.3, 0.52, 0.18), (0.42, 0.62, 0.22), (0.55, 0.68, 0.26)), 150)
    s.put("leaves_big", 0, 5, 2, 2, big)
    neem = L.clear(2 * CELL, 2 * CELL)
    leaves(neem, 52, ((0.1, 0.26, 0.1), (0.15, 0.36, 0.13), (0.22, 0.45, 0.16), (0.3, 0.5, 0.2)), 230)
    s.put("leaves_neem", 2, 5, 2, 2, neem)
    sign = flat(2 * CELL, CELL, srgb("#6a4a2a"), 0.05, 53)
    board(sign, 0.03, 0.08, 0.97, 0.92, srgb("#6a4a2a"), (0.96, 0.94, 0.86), 3, 54, rows=2)
    s.put("sign", 4, 5, 2, 1, sign)
    booth = tint(fit(plaster, 2 * CELL, CELL, 1.0), srgb("#ece4cf"), 0.8)
    rect(booth, 0, 0.72, 1, 1, srgb("#2f7a46"), 0.85)
    grime_bottom(booth, 0.4, 0.3)
    grill(booth, 0.18, 0.22, 0.52, 0.55, 5)
    rect(booth, 0.15, 0.55, 0.55, 0.61, (0.75, 0.72, 0.66))
    rect(booth, 0.66, 0.2, 0.92, 0.72, srgb("#2f5d3a"))
    s.put("booth", 6, 5, 2, 1, booth)
    conc = tint(fit(concrete, 2 * CELL, CELL, 0.8), srgb("#cbbfa8"), 0.7)
    grime_bottom(conc, 0.45, 0.5)
    s.put("concrete", 4, 6, 2, 1, conc)
    s.put("lamp", 6, 6, 1, 1, flat(CELL, CELL, (0.98, 0.97, 0.9), 0.02, 55))
    s.put("den", 7, 6, 1, 1, flat(CELL, CELL, (0.1, 0.09, 0.08), 0.1, 56))


def _bench(a: Acc, s: Sheet, x, y, along="x", flip=False) -> None:
    """A 1.8 m concrete bench, seat top 0.45, a back rail up to 0.9 on the north (along x) or east (along y)
    side, on the south or west side when `flip` (so the sitter faces the other way)."""
    u = s.uv("bench")
    k = -1.0 if flip else 1.0
    if along == "x":
        a.box(x - 0.9, y - 0.25, 0.0, x + 0.9, y + 0.25, 0.45, u, rep_w=2)
        a.box(x - 0.9, min(y + 0.2 * k, y + 0.3 * k), 0.45, x + 0.9, max(y + 0.2 * k, y + 0.3 * k), 0.9, u, rep_w=2)
    else:
        a.box(x - 0.25, y - 0.9, 0.0, x + 0.25, y + 0.9, 0.45, u, rep_w=2)
        a.box(min(x + 0.2 * k, x + 0.3 * k), y - 0.9, 0.45, max(x + 0.2 * k, x + 0.3 * k), y + 0.9, 0.9, u, rep_w=2)


def _posts(a: Acc, s: Sheet, p, q, h, every=4.0) -> None:
    n = max(1, round(math.dist(p, q) / every))
    for i in range(n + 1):
        x, y = p[0] + (q[0] - p[0]) * i / n, p[1] + (q[1] - p[1]) * i / n
        a.box(x - 0.09, y - 0.09, 0.0, x + 0.09, y + 0.09, h + 0.2, s.uv("steel"))


def _pen(a: Acc, s: Sheet, x0, y0, x1, y1, view, fence_h, moat, floor_uv, wall_h=1.0) -> None:
    a.floor(x0, y0, x1, y1, Z_PEN, floor_uv, (max(1, round((x1 - x0) / 7)), max(1, round((y1 - y0) / 7))))
    runs = {"s": ((x0, y0), (x1, y0)), "n": ((x1, y1), (x0, y1)), "w": ((x0, y1), (x0, y0)), "e": ((x1, y0), (x1, y1))}
    mesh = s.uv("mesh")
    for side, (p, q) in runs.items():
        length = math.dist(p, q)
        if side == view:
            tx, ty = {"s": (0, 1), "n": (0, -1), "w": (1, 0), "e": (-1, 0)}[side]  # into the pen
            # the low wall along the visitors' edge, a railing on it, the moat inside it
            if side in "sn":
                ya, yb = (y0, y0 + 0.4) if side == "s" else (y1 - 0.4, y1)
                a.box(x0, ya, 0.0, x1, yb, wall_h, s.uv("stone"), rep_w=max(1, round(length / 3)))
                a.panel((x0, (ya + yb) / 2), (x1, (ya + yb) / 2), wall_h, wall_h + 0.8, s.uv("railing"), max(1, round(length / 2.5)), 1)
                if moat:
                    my0, my1 = (yb, yb + moat) if side == "s" else (ya - moat, ya)
                    a.floor(x0, my0, x1, my1, Z_PEN + 0.01, s.uv("water"), (max(1, round(length / 8)), 1))
            else:
                xa, xb = (x0, x0 + 0.4) if side == "w" else (x1 - 0.4, x1)
                a.box(xa, y0, 0.0, xb, y1, wall_h, s.uv("stone"), rep_w=max(1, round(length / 3)))
                a.panel(((xa + xb) / 2, y0), ((xa + xb) / 2, y1), wall_h, wall_h + 0.8, s.uv("railing"), max(1, round(length / 2.5)), 1)
                if moat:
                    mx0, mx1 = (xb, xb + moat) if side == "w" else (xa - moat, xa)
                    a.floor(mx0, y0, mx1, y1, Z_PEN + 0.01, s.uv("water"), (1, max(1, round(length / 8))))
        else:
            a.panel(p, q, 0.0, fence_h, mesh, max(1, round(length / 2.5)), max(1, round(fence_h / 2.0)))
            _posts(a, s, p, q, fence_h)


def _shelter(a: Acc, s: Sheet, x0, y0, w, d) -> None:
    for (px, py) in ((x0, y0), (x0 + w - 0.2, y0), (x0, y0 + d - 0.2), (x0 + w - 0.2, y0 + d - 0.2)):
        a.box(px, py, 0.0, px + 0.2, py + 0.2, 2.6, s.uv("timber"))
    a.gable(x0 - 0.5, y0 - 0.5, x0 + w + 0.5, y0 + d + 0.5, 2.6, 3.5, s.uv("sheet"), along="x", rep=(2, 1), ends=False, under=True)
    a.box(x0 - 0.1, y0 + d / 2 - 0.1, 2.5, x0 + w + 0.1, y0 + d / 2 + 0.1, 3.0, s.uv("timber"), top=False)


def build(s: Sheet, mat) -> Acc:
    a = Acc()
    lawn, path, plaza = s.uv("lawn"), s.uv("path"), s.uv("paving")
    comp, gate, conc, steel = s.uv("wall"), s.uv("gate"), s.uv("concrete"), s.uv("steel")
    iron = s.uv("steel")
    # the ground: lawn all over, a laterite verge in front, the plaza, the spine and the loop
    a.floor(0, 0, W, D, Z_LAWN, lawn, (15, 12))
    a.floor(-3, -4, W + 3, 0, 0.0, s.uv("dirt"), (20, 1))
    a.floor(28.0, 0.0, 80.0, 16.0, Z_PLAZA, plaza, (7, 2))
    a.floor(51.0, 16.0, 57.0, LOOP_Y0 - LOOP_HALF + 0.2, Z_PATH, path, (1, 2))
    loop = loop_path()
    _loop(loop, LOOP_HALF, Z_PATH, a, path, 0.3)
    # the compound wall: south with the gate gap, west, east and north, with piers
    a.box(0.0, 0.0, 0.0, GATE_X0 - 1.8, 0.4, 2.2, comp, rep_w=int((GATE_X0 - 1.8) / 3))
    a.box(GATE_X1 + 1.8, 0.0, 0.0, W, 0.4, 2.2, comp, rep_w=int((W - GATE_X1 - 1.8) / 3))
    a.box(0.0, 0.4, 0.0, 0.4, D, 2.2, comp, rep_w=int(D / 3))
    a.box(W - 0.4, 0.4, 0.0, W, D, 2.2, comp, rep_w=int(D / 3))
    a.box(0.4, D - 0.4, 0.0, W - 0.4, D, 2.2, comp, rep_w=int(W / 3))
    for i in range(int(W / 6) + 1):
        a.box(i * 6.0 - 0.18, -0.05, 0.0, i * 6.0 + 0.18, 0.45, 2.45, comp) if not (GATE_X0 - 2.0 < i * 6.0 < GATE_X1 + 2.0) else None
    # the gateway: two pylons with plinths, a beam, the name board over it, and a low roof ledge
    for px0, px1 in ((GATE_X0 - 1.8, GATE_X0), (GATE_X1, GATE_X1 + 1.8)):
        a.box(px0, 0.4, 0.0, px1, 2.2, 8.6, gate, rep_h=3)
        a.box(px0 - 0.15, 0.25, 8.6, px1 + 0.15, 2.35, 8.9, gate)
        a.box(px0 - 0.15, 0.25, 0.0, px1 + 0.15, 2.35, 0.5, conc)
    a.box(GATE_X0, 0.5, 6.2, GATE_X1, 2.1, 7.6, gate, rep_w=8)
    a.panel((GATE_X0 + 0.3, 1.3), (GATE_X1 - 0.3, 1.3), 7.7, 9.2, s.uv("name"))
    for lx in (GATE_X0 - 5.0, GATE_X1 + 5.0):
        a.panel((lx - 2.0, 0.2), (lx + 2.0, 0.2), 2.2, 2.9, s.uv("railing"), 3, 1)
    # ticket booths: two either side of the gate, a lean-to roof, a counter window and a queue railing
    for bx in (34.0, 40.0, 65.0, 71.0):
        a.box(bx, 6.0, 0.0, bx + 3.0, 8.6, 2.8, s.uv("booth"), conc, rep_w=1)
        a.lean_to(bx - 0.3, 5.7, bx + 3.3, 8.9, 2.8, 3.25, s.uv("sheet"), "n", (2, 1), under=True)
    for (ax, bx) in ((34.0, 43.0), (65.0, 74.0)):
        a.panel((ax, 4.0), (bx, 4.0), 0.0, 1.1, s.uv("railing"), 3, 1)
        a.panel((ax, 4.0), (ax, 5.4), 0.0, 1.1, s.uv("railing"), 1, 1)
        a.panel((bx, 4.0), (bx, 5.4), 0.0, 1.1, s.uv("railing"), 1, 1)
        a.panel(((ax + bx) / 2 - 4.2, 5.9), ((ax + bx) / 2 + 4.2, 5.9), 3.3, 4.0, s.uv("tickets"))
    # the pens
    _pen(a, s, *PENS["elephant"][:4], "e", 3.0, 3.0, s.uv("dirt"))
    _pen(a, s, *PENS["tiger"][:4], "w", 4.5, 3.5, s.uv("dirt"))
    _pen(a, s, *PENS["hippo"][:4], "w", 2.5, 0.0, s.uv("dirt"))
    _pen(a, s, *PENS["deer"][:4], "s", 1.8, 0.0, lawn, 0.4)
    _pen(a, s, *PENS["monkey"][:4], "s", 3.0, 0.0, s.uv("water"))
    _pen(a, s, *PENS["crocodile"][:4], "s", 2.4, 0.0, s.uv("water"))
    # elephants: a mud wallow, a shade shed, two trees and a feeding log
    a.floor(8.0, 26.0, 15.0, 31.0, 0.045, s.uv("water"), (2, 1))
    _shelter(a, s, 4.0, 52.0, 6.0, 4.0)
    a.box(14.0, 46.0, 0.0, 17.0, 46.8, 0.7, s.uv("bark"), rep_w=2)
    _tree(a, 6.0, 40.0, 5.0, 0.4, 3.6, 4.0, s.uv("bark"), s.uv("leaves_big"))
    _tree(a, 17.0, 56.0, 5.5, 0.4, 3.8, 4.2, s.uv("bark"), s.uv("leaves_neem"))
    # tigers: boulders, a den with a dark mouth, a fallen log, scrub
    a.box(98.0, 56.0, Z_PEN, 105.0, 61.8, 2.4, s.uv("rock"), rep_w=3)
    a.box(99.0, 55.8, 0.0, 101.4, 56.05, 1.5, s.uv("den"))
    a.box(92.0, 46.0, Z_PEN, 94.4, 48.0, 0.8, s.uv("rock"))
    a.box(96.5, 41.0, Z_PEN, 99.0, 42.4, 1.1, s.uv("rock"))
    a.box(90.0, 50.0, 0.0, 94.0, 50.7, 0.5, s.uv("bark"), rep_w=2)
    for (bx, by, br) in ((104.0, 40.0, 1.1), (88.0, 58.0, 1.0), (100.0, 47.0, 0.9)):
        _bush(a, bx, by, br, s.uv("leaves_neem"))
    # hippos: the pool with its rim, a shade shed and a tree on the shore
    for (x0_, y0_, x1_, y1_) in ((88.0, 8.0, 104.0, 8.5), (88.0, 22.5, 104.0, 23.0), (88.0, 8.5, 88.5, 22.5), (103.5, 8.5, 104.0, 22.5)):
        a.box(x0_, y0_, 0.0, x1_, y1_, 0.45, s.uv("stone"), rep_w=3)
    a.floor(88.5, 8.5, 103.5, 22.5, 0.2, s.uv("water"), (3, 3))
    _shelter(a, s, 95.0, 27.0, 6.0, 4.0)
    _tree(a, 88.0, 31.0, 5.0, 0.4, 3.4, 4.0, s.uv("bark"), s.uv("leaves_big"))
    # deer: trees to shelter under, a hay trough
    for (tx, ty) in ((32.0, 77.0), (45.0, 79.0), (52.0, 71.0)):
        _tree(a, tx, ty, 4.5, 0.3, 3.2, 3.8, s.uv("bark"), s.uv("leaves_neem"))
    a.box(38.0, 69.0, 0.0, 41.0, 69.7, 0.45, s.uv("timber"), rep_w=2)
    # macaques: the island in the moat, rocks, a dead tree with branches, a tall climbing frame
    ix, iy, ir, itop = ISLAND
    a.cylinder(ix, iy, 0.0, itop, ir, s.uv("rock"), 14, top=False, bottom=False, r_top=ir * 0.9)
    a.ngon([(ix + ir * 0.9 * math.cos(t / 14 * math.tau), iy + ir * 0.9 * math.sin(t / 14 * math.tau), itop) for t in range(14)],
           [(s.uv("sand")[0] + (s.uv("sand")[2] - s.uv("sand")[0]) * (0.5 + 0.5 * math.cos(t / 14 * math.tau)), s.uv("sand")[1] + (s.uv("sand")[3] - s.uv("sand")[1]) * (0.5 + 0.5 * math.sin(t / 14 * math.tau))) for t in range(14)])
    a.cylinder(ix + 1.2, iy + 1.0, itop, itop + 4.2, 0.22, s.uv("bark"), 6, top=False, r_top=0.12)
    for ang, h, ln in ((0.3, 3.2, 1.6), (2.6, 2.4, 1.4), (4.4, 3.6, 1.8)):
        a.sweep([(ix + 1.2, iy + 1.0, itop + h), (ix + 1.2 + math.cos(ang) * ln, iy + 1.0 + math.sin(ang) * ln, itop + h + 0.6)], 0.07, 0.07, s.uv("bark"))
    a.box(ix - 2.8, iy - 1.8, itop, ix - 0.9, iy - 0.3, itop + 0.7, s.uv("rock"), rep_w=2)
    a.box(ix + 0.0, iy - 2.4, itop, ix + 1.4, iy - 1.2, itop + 0.5, s.uv("rock"))
    # crocodiles: a sand bank, a dead log, reeds
    bx0, by0, bx1, by1, bz = BANK
    a.box(bx0, by0, 0.0, bx1, by1, bz, s.uv("sand"), s.uv("sand"), rep_w=3)
    a.box(bx0 + 2.0, by1 - 1.2, bz, bx0 + 5.0, by1 - 0.7, bz + 0.4, s.uv("bark"), rep_w=2)
    for (rx, ry) in ((84.0, 72.0), (103.0, 70.0), (104.0, 78.0), (82.0, 80.0)):
        _bush(a, rx, ry, 0.9, s.uv("leaves_neem"))
    # inside the loop: two shelters with benches, the snack kiosk, bins
    _shelter(a, s, 36.0, 30.0, 8.0, 4.0)
    _bench(a, s, 38.0, 32.0)
    _bench(a, s, 42.0, 32.0)
    _shelter(a, s, 64.0, 48.0, 8.0, 4.0)
    _bench(a, s, 66.0, 50.0)
    _bench(a, s, 70.0, 50.0)
    a.box(52.0, 41.0, 0.0, 55.0, 43.5, 2.5, s.uv("booth"), conc)
    a.lean_to(51.6, 40.6, 55.4, 43.9, 2.5, 3.0, s.uv("sheet"), "n", (2, 1), under=True)
    a.panel((52.2, 40.95), (54.8, 40.95), 2.6, 3.2, s.uv("tickets"))
    # benches at the path edges, facing the pens
    _bench(a, s, 26.7, 34.0, "y")
    _bench(a, s, 26.7, 46.0, "y")
    _bench(a, s, 81.3, 48.0, "y", True)
    _bench(a, s, 81.3, 30.0, "y", True)
    _bench(a, s, 42.0, 61.3, "x", True)
    _bench(a, s, 66.0, 61.3, "x", True)
    for (bx, by) in ((29.0, 15.0), (79.0, 15.0), (51.0, 24.0), (57.5, 24.0), (30.0, 61.0), (78.0, 61.0)):
        a.cylinder(bx, by, 0.0, 0.85, 0.28, s.uv("bin"), 8)
    # pen boards on posts at the visitors' edge
    for (px, py, along) in ((25.6, 41.0, "y"), (82.9, 50.0, "y"), (82.9, 21.0, "y"), (41.0, 64.4, "x"), (67.0, 64.4, "x"), (93.0, 64.4, "x")):
        if along == "y":
            for dy in (-1.5, 1.5):
                a.box(px - 0.06, py + dy - 0.06, 0.0, px + 0.06, py + dy + 0.06, 1.8, s.uv("steel"))
            a.panel((px, py - 1.4), (px, py + 1.4), 1.0, 1.8, s.uv("sign"))
        else:
            for dx in (-1.5, 1.5):
                a.box(px + dx - 0.06, py - 0.06, 0.0, px + dx + 0.06, py + 0.06, 1.8, s.uv("steel"))
            a.panel((px - 1.4, py), (px + 1.4, py), 1.0, 1.8, s.uv("sign"))
    # trees on the lawns and along the loop, lamps
    for (tx, ty, h, cr, ch, kind) in ((34.0, 46.0, 5.0, 3.4, 4.2, "leaves_big"), (46.0, 52.0, 4.6, 3.2, 4.0, "leaves_neem"),
                                      (60.0, 32.0, 5.2, 3.6, 4.4, "leaves_big"), (72.0, 36.0, 4.4, 3.0, 3.8, "leaves_neem"),
                                      (50.0, 30.0, 4.5, 3.0, 3.8, "leaves_neem"), (58.0, 54.0, 5.0, 3.4, 4.2, "leaves_big"),
                                      (12.0, 10.0, 4.5, 3.2, 4.0, "leaves_neem"), (96.0, 4.0, 4.5, 3.2, 4.0, "leaves_big"),
                                      (22.0, 8.0, 4.0, 3.0, 3.6, "leaves_neem"), (6.0, 66.0, 4.5, 3.2, 4.0, "leaves_big"),
                                      (14.0, 74.0, 4.5, 3.2, 4.0, "leaves_neem")):
        if kind:
            _tree(a, tx, ty, h, 0.3, cr, ch, s.uv("bark"), s.uv(kind))
    for (lx, ly) in ((30.0, 3.0), (78.0, 3.0), (30.0, 14.0), (78.0, 14.0), (28.0, 25.0), (80.0, 25.0), (28.0, 59.0), (80.0, 59.0)):
        a.pole(lx, ly, 0.0, 4.6, 0.07, iron)
        a.box(lx - 0.3, ly - 0.2, 4.4, lx + 0.3, ly + 0.2, 4.7, s.uv("lamp"), bottom=True)
    return a
