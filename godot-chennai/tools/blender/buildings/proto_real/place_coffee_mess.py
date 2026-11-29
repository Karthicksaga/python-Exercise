"""A Mylapore-style mess / coffee bar on a 9 x 11 m plot: one storey of cream lime wash with a green
oil-paint dado, a Madras-terrace flat roof behind a parapet, a tiled lean-to over the front verandah
on two square columns, the whole front open behind collapsible steel grill gates pushed to both
sides, a long two-line board (colour blocks where the Tamil and English words go), and an interior
you can walk into: red-oxide floor, steel tables and chairs, a cashier counter by the door with the
tumbler-and-dabara stack, a wash basin with a mirror, a tube light, two ceiling fans, a menu board,
framed pictures, a water drum. Estimated from how these eateries look; no real mess, no names.
Origin: the street-side west corner; the street is to the south (-Y)."""
from __future__ import annotations

import numpy as np

import proto_lib as L
from proto_lib import Acc, Sheet, CELL, board, disc, fit, flat, grill, grime_bottom, grime_top, load_photo, rect, srgb, streaks, tint

NAME = "proto_coffee_mess"
SIZE = (9.0, 11.0)
# the three walls and the front piers, so the player can walk in
COLLISIONS = [
    ("COL_west", 0.3, 2.2, 0.0, 0.55, 10.7, 4.3),
    ("COL_east", 8.45, 2.2, 0.0, 8.7, 10.7, 4.3),
    ("COL_north", 0.3, 10.45, 0.0, 8.7, 10.7, 4.3),
    ("COL_pier_w", 0.3, 2.2, 0.0, 1.0, 2.5, 4.3),
    ("COL_pier_e", 7.9, 2.2, 0.0, 8.7, 2.5, 4.3),
    ("COL_counter", 6.3, 2.6, 0.0, 7.8, 3.3, 1.05),
]

CREAM = srgb("#efe3c6")
GREEN = srgb("#2f6b4a")
OXIDE = srgb("#b86a4e")


def lattice(t: np.ndarray, pitch: int = 14, thick: int = 2, rgb=(0.14, 0.15, 0.17)) -> None:
    """A collapsible-gate scissor lattice as a cut-out: two families of diagonals plus rails."""
    h, w = t.shape[:2]
    t[...] = 0.0
    ys, xs = np.mgrid[0:h, 0:w]
    m = ((xs + ys) % pitch < thick) | ((xs - ys) % pitch < thick)
    t[m, :3] = np.array(rgb, dtype=np.float32)
    t[m, 3] = 1.0
    rect(t, 0, 0, 1, 0.05, rgb, alpha=1.0)
    rect(t, 0, 0.95, 1, 1, rgb, alpha=1.0)
    for x in (0.0, 0.5, 1.0):
        rect(t, max(0, x - 0.012), 0, min(1, x + 0.012), 1, rgb, alpha=1.0)


def paint(s: Sheet) -> None:
    plaster = load_photo("plastered_wall_02")
    white = load_photo("white_plaster_02")
    concrete = load_photo("dirty_concrete")
    tiles = load_photo("clay_roof_tiles_02")
    floor = load_photo("concrete_floor_worn_001")
    metal = load_photo("metal_plate")
    planks = load_photo("worn_planks")
    # outside wall: cream lime wash over a glossy green dado (the lower 1.1 m of a 3.15 m storey)
    wall = tint(fit(plaster, 2 * CELL, 2 * CELL, 1.0), CREAM, 0.8)
    grime_top(wall, 0.25, 0.15)
    rect(wall, 0, 0.65, 1, 1.0, GREEN, 0.92)
    rect(wall, 0, 0.65, 1, 0.67, (0.1, 0.1, 0.1), 0.5)
    grime_bottom(wall, 0.35, 0.2)
    s.put("wall", 0, 0, 2, 2, wall)
    # outside wall with a grilled window (side bays)
    bay = tint(fit(plaster, 2 * CELL, 2 * CELL, 1.0, 0.35), CREAM, 0.8)
    rect(bay, 0.16, 0.2, 0.84, 0.27, (0.6, 0.58, 0.52))
    grill(bay, 0.22, 0.27, 0.78, 0.62, 4)
    rect(bay, 0, 0.65, 1, 1.0, GREEN, 0.92)
    grime_bottom(bay, 0.3, 0.2)
    s.put("bay", 4, 5, 2, 2, bay)
    # inside wall: the same dado, a little greyer, with a tube light's glow near the top
    inside = tint(fit(plaster, 2 * CELL, 2 * CELL, 1.0, 0.2), srgb("#efe8d6"), 0.85)
    inside[..., :3] = np.clip(inside[..., :3] * 1.2, 0, 1)
    rect(inside, 0, 0.65, 1, 1.0, srgb("#2b5e44"), 0.92)
    rect(inside, 0, 0.65, 1, 0.67, (0.08, 0.08, 0.08), 0.5)
    grime_bottom(inside, 0.3, 0.12)
    s.put("inside", 2, 0, 2, 2, inside)
    # framed pictures on the inside wall: coloured prints in gold frames, a garland line (no faces)
    pics = tint(fit(white, 2 * CELL, CELL, 0.5), srgb("#e9e1cc"), 0.8)
    rng = np.random.default_rng(12)
    for i, (x0, w) in enumerate(((0.05, 0.18), (0.28, 0.14), (0.47, 0.2), (0.72, 0.16))):
        rect(pics, x0 - 0.012, 0.12, x0 + w + 0.012, 0.86, srgb("#b9892b"))
        base = [(0.75, 0.35, 0.15), (0.2, 0.3, 0.6), (0.6, 0.15, 0.2), (0.25, 0.5, 0.3)][i]
        rect(pics, x0, 0.16, x0 + w, 0.82, base)
        for k in range(6):
            disc(pics, x0 + w * rng.random(), 0.2 + 0.6 * rng.random(), 0.02 + 0.02 * rng.random(), (0.95, 0.8, 0.3), 0.4)
        rect(pics, x0 - 0.02, 0.86, x0 + w + 0.02, 0.9, (0.9, 0.55, 0.1), 0.9)  # marigold garland
    s.put("pictures", 4, 0, 2, 1, pics)
    # menu board (black with chalk blocks) and a mirror over the wash basin
    menu = flat(CELL, CELL, srgb("#1b1f1c"), 0.03, 4)
    rect(menu, 0, 0, 1, 0.04, srgb("#6b3a1d"))
    rect(menu, 0, 0.96, 1, 1, srgb("#6b3a1d"))
    rect(menu, 0.1, 0.08, 0.7, 0.16, srgb("#f0d070"), 0.9)
    for j in range(7):
        rect(menu, 0.08, 0.24 + j * 0.1, 0.48 + (j % 3) * 0.1, 0.29 + j * 0.1, (0.9, 0.9, 0.85), 0.85)
        rect(menu, 0.78, 0.24 + j * 0.1, 0.92, 0.29 + j * 0.1, (0.9, 0.9, 0.85), 0.85)
    s.put("menu", 6, 0, 1, 1, menu)
    mirror = flat(CELL, CELL, srgb("#8fa4ad"), 0.02, 5)
    rect(mirror, 0.15, 0, 0.35, 1, (1, 1, 1), 0.3)
    rect(mirror, 0, 0, 1, 0.06, (0.35, 0.3, 0.25))
    rect(mirror, 0, 0.94, 1, 1, (0.35, 0.3, 0.25))
    rect(mirror, 0, 0, 0.05, 1, (0.35, 0.3, 0.25))
    rect(mirror, 0.95, 0, 1, 1, (0.35, 0.3, 0.25))
    s.put("mirror", 7, 0, 1, 1, mirror)
    # the long board: yellow field, red Tamil line, green English line (blocks only)
    bd = flat(4 * CELL, CELL, srgb("#f2c93c"), 0.04, 6)
    board(bd, 0.01, 0.06, 0.99, 0.94, srgb("#f2c93c"), srgb("#b3261e"), 4, 31, rows=2)
    rect(bd, 0.02, 0.6, 0.98, 0.64, srgb("#1f6b45"), 0.0)
    grime_top(bd, 0.15, 0.15)
    s.put("board", 4, 1, 4, 1, bd)
    # collapsible gate lattice (cut-out)
    gate = L.clear(2 * CELL, 2 * CELL)
    lattice(gate, 16, 2)
    s.put("gate", 0, 2, 2, 2, gate)
    # red-oxide floor with the 1 ft grid of the trowel joints, worn by feet
    fl = tint(fit(floor, 2 * CELL, 2 * CELL, 0.9), OXIDE, 0.8)
    fl[..., :3] = np.clip(fl[..., :3] * 0.9 + np.array(OXIDE, dtype=np.float32) * 0.55, 0, 1)
    for i in range(1, 6):
        rect(fl, i / 6 - 0.003, 0, i / 6 + 0.003, 1, (0.5, 0.26, 0.18), 0.6)
        rect(fl, 0, i / 6 - 0.003, 1, i / 6 + 0.003, (0.5, 0.26, 0.18), 0.6)
    s.put("floor", 2, 2, 2, 2, fl)
    # concrete (slabs, columns, parapet), a darker one for the rear and the ceiling, the plinth
    conc = tint(fit(concrete, 2 * CELL, CELL, 0.8), srgb("#cfc6b4"), 0.7)
    s.put("concrete", 4, 2, 2, 1, conc)
    dark = tint(fit(concrete, 2 * CELL, CELL, 0.9, 0.5), srgb("#9a9388"), 0.8)
    grime_bottom(dark, 0.4, 0.5)
    s.put("concrete_dark", 6, 2, 2, 1, dark)
    ceiling = tint(fit(plaster, 2 * CELL, CELL, 0.7), srgb("#ece8dc"), 0.9)
    ceiling[..., :3] = np.clip(ceiling[..., :3] * 1.25, 0, 1)
    streaks(ceiling, 0.7, 0.3, 0.6, (0.45, 0.4, 0.35), 8, 3)
    s.put("ceiling", 0, 6, 2, 1, ceiling)
    plinth = tint(fit(concrete, 2 * CELL, CELL, 1.0), srgb("#a8602c"), 0.85)
    grime_bottom(plinth, 0.5, 0.6)
    s.put("plinth", 2, 4, 2, 1, plinth)
    # clay tiles for the lean-to, the terrace floor (lime-plastered, stained)
    s.put("tiles", 4, 3, 2, 1, tint(fit(tiles, 2 * CELL, CELL, 1.0), srgb("#b65a3a"), 0.5))
    terrace = tint(fit(concrete, 2 * CELL, CELL, 1.4), srgb("#b8b0a0"), 0.8)
    streaks(terrace, 0.5, 0.8, 0.9, (0.3, 0.3, 0.28), 9, 6)
    s.put("terrace", 0, 4, 2, 1, terrace)
    # steel (tables, basin, vessels) and teak (door, counter top)
    steel = tint(fit(metal, CELL, CELL, 0.5), srgb("#d8dadc"), 0.5)
    steel[..., :3] = np.clip(steel[..., :3] * 1.9, 0, 1)
    s.put("steel", 6, 3, 1, 1, steel)
    s.put("wood", 7, 3, 1, 1, tint(fit(planks, CELL, CELL, 0.5), srgb("#6b3c1f"), 0.75))
    # a blue drum, a fan blade (brown), a tube light, a chair (grey steel with a woven seat)
    drum = flat(CELL, CELL, srgb("#1f4f9a"), 0.05, 8)
    rect(drum, 0, 0.3, 1, 0.34, (0.1, 0.25, 0.5))
    rect(drum, 0, 0.66, 1, 0.7, (0.1, 0.25, 0.5))
    s.put("drum", 4, 4, 1, 1, drum)
    s.put("fan", 5, 4, 1, 1, flat(CELL, CELL, srgb("#6b4a2a"), 0.05, 9))
    tube = flat(CELL, CELL, (1.0, 1.0, 0.96), 0.0, 10)
    rect(tube, 0, 0, 1, 0.12, (0.8, 0.8, 0.8))
    s.put("tube", 6, 4, 1, 1, tube)
    chair = flat(CELL, CELL, srgb("#5a6660"), 0.05, 15)
    s.put("chair", 7, 4, 1, 1, chair)
    # cashier counter front: green formica with a steel edge, a cash drawer line
    ctr = flat(2 * CELL, CELL, srgb("#3a6f5a"), 0.05, 11)
    rect(ctr, 0, 0, 1, 0.08, (0.8, 0.82, 0.84))
    rect(ctr, 0, 0.88, 1, 1, (0.1, 0.1, 0.1))
    rect(ctr, 0.55, 0.3, 0.95, 0.6, (0.5, 0.36, 0.2))
    s.put("counter", 0, 5, 2, 1, ctr)
    # dabara and tumbler stack: steel with ring lines
    dab = tint(fit(metal, CELL, CELL, 0.3), srgb("#e0e2e4"), 0.6)
    dab[..., :3] = np.clip(dab[..., :3] * 2.0, 0, 1)
    for j in range(1, 8):
        rect(dab, 0, j / 8 - 0.008, 1, j / 8 + 0.008, (0.5, 0.52, 0.55))
    s.put("dabara", 2, 5, 1, 1, dab)
    # a glass sweet case: amber laddus and white rows behind glass
    case = flat(CELL, CELL, srgb("#e8dcc0"), 0.04, 12)
    for i in range(3):
        for j in range(2):
            disc(case, 0.2 + i * 0.3, 0.3 + j * 0.4, 0.1, (0.9, 0.6, 0.15) if j == 0 else (0.95, 0.9, 0.8), 0.5)
    rect(case, 0.1, 0, 0.2, 1, (1, 1, 1), 0.35)
    rect(case, 0, 0.47, 1, 0.52, (0.5, 0.5, 0.5))
    s.put("case", 3, 5, 1, 1, case)
    # a small hanging board (vertical, white on blue) and the curtain over the kitchen door
    small = flat(CELL, CELL, srgb("#1e4f8f"), 0.03, 13)
    for j in range(4):
        rect(small, 0.15, 0.12 + j * 0.2, 0.85 - (j % 2) * 0.2, 0.2 + j * 0.2, (0.95, 0.95, 0.9), 0.95)
    s.put("small", 2, 6, 1, 1, small)
    curtain = flat(CELL, CELL, srgb("#b8552f"), 0.08, 14)
    for i in range(1, 8):
        rect(curtain, i / 8 - 0.01, 0, i / 8 + 0.01, 1, (0.55, 0.25, 0.12), 0.7)
    rect(curtain, 0, 0.85, 1, 0.9, (0.9, 0.75, 0.3), 0.9)
    s.put("curtain", 3, 6, 1, 1, curtain)
    # table top: steel with a wet ring and a banana-leaf green rectangle
    top = flat(CELL, CELL, srgb("#c9cdd0"), 0.04, 16)
    rect(top, 0.12, 0.2, 0.45, 0.8, (0.25, 0.5, 0.2), 0.9)
    rect(top, 0.55, 0.2, 0.88, 0.8, (0.25, 0.5, 0.2), 0.9)
    disc(top, 0.5, 0.5, 0.06, (0.75, 0.78, 0.8), 0.3)
    s.put("top", 6, 6, 1, 1, top)
    cream = tint(fit(plaster, 2 * CELL, CELL, 1.0, 0.6), CREAM, 0.8)
    grime_top(cream, 0.2, 0.3)
    s.put("cream", 0, 7, 2, 1, cream)


def chair(a: Acc, cx: float, cy: float, facing: str, uv, legs_uv) -> None:
    """A steel chair 0.42 wide, seat at 0.45, back 0.9: seat, back, four legs."""
    hw = 0.21
    a.box(cx - hw, cy - hw, 0.43, cx + hw, cy + hw, 0.47, uv)
    for lx, ly in ((cx - hw + 0.02, cy - hw + 0.02), (cx + hw - 0.05, cy - hw + 0.02), (cx - hw + 0.02, cy + hw - 0.05), (cx + hw - 0.05, cy + hw - 0.05)):
        a.box(lx, ly, 0.0, lx + 0.03, ly + 0.03, 0.43, legs_uv, top=False)
    if facing == "n":    # back at the south edge
        a.box(cx - hw, cy - hw, 0.47, cx + hw, cy - hw + 0.03, 0.9, uv)
    elif facing == "s":
        a.box(cx - hw, cy + hw - 0.03, 0.47, cx + hw, cy + hw, 0.9, uv)
    elif facing == "e":
        a.box(cx - hw, cy - hw, 0.47, cx - hw + 0.03, cy + hw, 0.9, uv)
    else:
        a.box(cx + hw - 0.03, cy - hw, 0.47, cx + hw, cy + hw, 0.9, uv)


def table(a: Acc, cx: float, cy: float, s: Sheet) -> None:
    """A 1.2 x 0.75 steel table with four chairs."""
    top, steel, ch = s.uv("top"), s.uv("steel"), s.uv("chair")
    a.box(cx - 0.6, cy - 0.375, 0.72, cx + 0.6, cy + 0.375, 0.76, steel, top)
    for lx, ly in ((cx - 0.55, cy - 0.33), (cx + 0.5, cy - 0.33), (cx - 0.55, cy + 0.28), (cx + 0.5, cy + 0.28)):
        a.box(lx, ly, 0.0, lx + 0.05, ly + 0.05, 0.72, steel, top=False)
    chair(a, cx - 0.3, cy - 0.75, "n", ch, steel)
    chair(a, cx + 0.3, cy - 0.75, "n", ch, steel)
    chair(a, cx - 0.3, cy + 0.75, "s", ch, steel)
    chair(a, cx + 0.3, cy + 0.75, "s", ch, steel)


def build(s: Sheet, mat) -> Acc:
    a = Acc()
    L.CONC = s.uv("concrete")
    conc, dark = s.uv("concrete"), s.uv("concrete_dark")
    wall, bay, inside = s.uv("wall"), s.uv("bay"), s.uv("inside")
    x0, x1, y0, y1 = 0.3, 8.7, 2.2, 10.7     # the walled block
    zf, zt = 0.45, 0.45 + 3.15              # floor and ceiling (lintel at 2.85 above the floor)
    pw = 0.7                                # front piers
    # plinth, floor inside and on the verandah, two steps down to the street
    a.box(x0 - 0.05, 0.8, 0.0, x1 + 0.05, y1 + 0.05, zf, s.uv("plinth"), s.uv("floor"), rep_w=4)
    a.floor(x0, y0, x1, y1, zf + 0.005, s.uv("floor"), (3, 3))
    a.floor(x0, 0.8, x1, y0, zf + 0.005, s.uv("floor"), (3, 1))
    a.box(x0 + 1.0, 0.45, 0.0, x1 - 1.0, 0.8, 0.3, dark, conc, rep_w=3)
    a.box(x0 + 1.2, 0.15, 0.0, x1 - 1.2, 0.45, 0.15, dark, conc, rep_w=3)
    # outside walls: west and east with window bays, north plain with a service door
    L.bays(a, (x1, y0), (x1, y1), zf, zt, wall, bay, 2.4)
    L.bays(a, (x0, y1), (x0, y0), zf, zt, wall, bay, 2.4)
    a.wall((x1, y1), (x0, y1), zf, zt, wall, 4, 1)
    a.wall((x0 + 5.0, y1 - 0.01), (x0 + 6.0, y1 - 0.01), zf, zf + 2.2, s.uv("wood"))
    # front: two piers, the lintel over the opening (3.6 m to the parapet), the board on it
    a.wall((x0, y0), (x0 + pw, y0), zf, zt, wall)
    a.wall((x1 - pw, y0), (x1, y0), zf, zt, wall)
    a.wall((x0 + pw, y0), (x1 - pw, y0), zf + 2.85, zt, conc, 3, 1)
    a.panel((x0 + 0.2, y0 - 0.3), (x1 - 0.2, y0 - 0.3), zf + 3.1, zf + 3.95, s.uv("board"))
    a.box(x0 + 0.15, y0 - 0.33, zf + 3.05, x1 - 0.15, y0 - 0.26, zf + 3.1, dark)
    a.box(x0 + 0.15, y0 - 0.33, zf + 3.95, x1 - 0.15, y0 - 0.26, zf + 4.0, dark)
    # inside faces: walls, piers, the lintel's inner face, the ceiling
    a.wall((x0 + 0.02, y0 + 0.02), (x0 + 0.02, y1 - 0.02), zf, zt, inside, 3, 1)
    a.wall((x1 - 0.02, y1 - 0.02), (x1 - 0.02, y0 + 0.02), zf, zt, inside, 3, 1)
    a.wall((x0 + 0.02, y1 - 0.02), (x1 - 0.02, y1 - 0.02), zf, zt, inside, 3, 1)
    a.wall((x0 + pw, y0 + 0.02), (x0 + 0.02, y0 + 0.02), zf, zt, inside)
    a.wall((x1 - 0.02, y0 + 0.02), (x1 - pw, y0 + 0.02), zf, zt, inside)
    a.wall((x1 - pw, y0 + 0.02), (x0 + pw, y0 + 0.02), zf + 2.85, zt, inside, 3, 1)
    a.wall((x0 + pw, y0), (x0 + pw, y0 + 0.02), zf, zf + 2.85, inside)   # pier reveals (thin)
    a.quad((x0 + pw, y0, zf + 2.85), (x1 - pw, y0, zf + 2.85), (x1 - pw, y0 + 0.02, zf + 2.85), (x0 + pw, y0 + 0.02, zf + 2.85), conc)
    a.quad((x0, y1, zt), (x1, y1, zt), (x1, y0, zt), (x0, y0, zt), s.uv("ceiling"), (3, 3))
    # pictures, menu board, small vertical board, curtain over the kitchen door at the back
    a.panel((x0 + 1.0, y1 - 0.06), (x0 + 4.2, y1 - 0.06), zf + 2.0, zf + 2.7, s.uv("pictures"))
    a.panel((x0 + 4.6, y1 - 0.06), (x0 + 5.8, y1 - 0.06), zf + 1.5, zf + 2.7, s.uv("menu"))
    a.panel((x0 + 6.4, y1 - 0.08), (x0 + 7.4, y1 - 0.08), zf, zf + 2.1, s.uv("curtain"))
    a.panel((x1 - 0.06, y0 + 1.2), (x1 - 0.06, y0 + 1.7), zf + 1.6, zf + 2.6, s.uv("small"))
    # the roof: slab, terrace, parapet, a staircase head and the overhead tank
    a.box(x0 - 0.15, y0 - 0.15, zt, x1 + 0.15, y1 + 0.15, zt + 0.18, conc, s.uv("terrace"), rep_w=4)
    L.ring_wall(a, [(x0 - 0.15, y0 - 0.15), (x1 + 0.15, y0 - 0.15), (x1 + 0.15, y1 + 0.15), (x0 - 0.15, y1 + 0.15)], zt + 0.18, zt + 0.8, s.uv("cream"), 3.0, 1.0)
    a.box(x0 - 0.2, y0 - 0.2, zt + 0.8, x1 + 0.2, y1 + 0.2, zt + 0.9, conc)
    a.box(x1 - 2.6, y1 - 2.4, zt + 0.18, x1 - 0.4, y1 - 0.4, zt + 2.3, s.uv("cream"), conc)
    a.box(x1 - 2.75, y1 - 2.55, zt + 2.3, x1 - 0.25, y1 - 0.25, zt + 2.42, conc)
    a.box(x0 + 0.6, y1 - 2.2, zt + 0.18, x0 + 2.0, y1 - 0.9, zt + 0.6, conc)
    a.cylinder(x0 + 1.3, y1 - 1.55, zt + 0.6, zt + 1.6, 0.6, s.uv("drum"), 10)
    # the verandah lean-to: clay tiles on a frame, two square columns, a fascia
    a.lean_to(x0 - 0.3, 0.5, x1 + 0.3, y0 + 0.05, zf + 2.3, zf + 2.95, s.uv("tiles"), "n", (4, 1), under=True)
    a.box(x0 - 0.3, 0.5, zf + 2.2, x1 + 0.3, 0.6, zf + 2.32, dark)
    for cx in (x0 + 0.9, x1 - 1.2):
        a.box(cx, 0.9, zf, cx + 0.3, 1.2, zf + 2.35, conc)
    # the collapsible gate pushed to both sides: two folded panels each side
    gate = s.uv("gate")
    for gx0, gx1 in ((x0 + pw, x0 + pw + 1.15), (x1 - pw - 1.15, x1 - pw)):
        a.panel((gx0, y0 + 0.06), (gx1, y0 + 0.06), zf, zf + 2.8, gate)
        a.panel((gx0 + 0.1, y0 + 0.2), (gx1 - 0.1, y0 + 0.2), zf, zf + 2.8, gate)
    a.box(x0 + pw, y0 + 0.02, zf + 2.8, x1 - pw, y0 + 0.26, zf + 2.85, dark)  # the gate's top rail
    # the room: cashier counter by the east door, tables, a wash basin with mirror on the west wall
    a.box(6.3, 2.6, zf, 7.8, 3.3, zf + 1.0, s.uv("counter"), s.uv("wood"))
    for i in range(3):
        a.cylinder(6.6 + i * 0.4, 2.95, zf + 1.0, zf + 1.25 + (i % 2) * 0.1, 0.09, s.uv("dabara"), 8)
    a.box(7.0, 2.7, zf + 1.0, 7.75, 3.2, zf + 1.45, s.uv("case"), s.uv("steel"))
    for ty in (4.6, 7.0, 9.2):
        table(a, 2.4, ty, s)
        table(a, 6.0, ty, s)
    a.box(x0 + 0.05, 9.4, zf + 0.75, x0 + 0.55, 10.1, zf + 0.9, s.uv("steel"))
    a.panel((x0 + 0.06, 9.3), (x0 + 0.06, 10.2), zf + 1.3, zf + 1.9, s.uv("mirror"))
    a.cylinder(x0 + 0.7, 2.9, zf, zf + 0.9, 0.3, s.uv("drum"), 10)
    # tube light on the back wall, two ceiling fans
    a.box(x0 + 2.5, y1 - 0.12, zt - 0.5, x0 + 3.7, y1 - 0.06, zt - 0.44, s.uv("tube"))
    for fx in (2.8, 5.8):
        a.cylinder(fx, 6.4, zt - 0.5, zt - 0.3, 0.12, s.uv("steel"), 8)
        a.box(fx - 0.65, 6.36, zt - 0.5, fx + 0.65, 6.44, zt - 0.48, s.uv("fan"), bottom=True)
        a.box(fx - 0.04, 5.75, zt - 0.5, fx + 0.04, 7.05, zt - 0.48, s.uv("fan"), bottom=True)
    # pavement slab and the kerb
    a.floor(-0.5, -1.2, 9.5, 0.8, 0.01, dark, (5, 1))
    return a
