"""A Marina-beach row of three food stalls on sand, about 20 x 10 m: casuarina poles carrying blue
and yellow tarpaulins, a bajji counter with a wok on a stove, a sundal cart on two wheels with a
glass case, a tender-coconut heap with a table of glasses, two A-frame menu boards (colour blocks,
no names), red plastic chairs round steel tables, a string of bulbs, cane baskets, blue water cans,
a concrete lamp post, all on a patch of beach sand. Estimated from how the Marina's stalls look;
no real stall, no names. Origin: the promenade-side west corner; the promenade is to the south (-Y)."""
from __future__ import annotations

import math

import numpy as np

import proto_lib as L
from proto_lib import Acc, Sheet, CELL, board, disc, fit, flat, grime_bottom, load_photo, produce, rect, srgb, streaks, tint

NAME = "proto_beach_stalls"
SIZE = (20.0, 10.0)
COLLISIONS = [
    ("COL_stall_a", 1.0, 4.0, 0.0, 7.0, 4.9, 1.0),
    ("COL_cart", 8.6, 4.2, 0.0, 10.6, 5.2, 1.6),
    ("COL_stall_c", 14.0, 4.0, 0.0, 19.0, 4.9, 1.0),
    ("COL_post", 12.9, 1.4, 0.0, 13.3, 1.8, 7.0),
]


def tarp(w: int, h: int, rgb, seed: int) -> np.ndarray:
    """A tarpaulin: woven plastic with lighter fold lines and sun fading."""
    t = flat(w, h, rgb, 0.05, seed)
    rng = np.random.default_rng(seed)
    for _ in range(6):
        x = rng.random()
        rect(t, x - 0.006, 0, x + 0.006, 1, tuple(min(1, c * 1.25) for c in rgb), 0.7)
    for _ in range(4):
        y = rng.random()
        rect(t, 0, y - 0.006, 1, y + 0.006, tuple(c * 0.8 for c in rgb), 0.6)
    rect(t, 0, 0, 1, 0.04, (0.95, 0.9, 0.3) if rgb[2] > rgb[0] else (0.2, 0.3, 0.6), 0.9)  # the hem of the other colour
    return t


def paint(s: Sheet) -> None:
    sand = load_photo("coast_sand_01")
    bark = load_photo("palm_bark")
    metal = load_photo("metal_plate")
    bamboo = load_photo("bamboo_wall")
    concrete = load_photo("dirty_concrete")
    hessian = load_photo("hessian_380")
    # ground: beach sand, trampled darker round the stalls
    light = tint(fit(sand, 2 * CELL, 2 * CELL, 1.0), srgb("#e6d3aa"), 0.6)
    light[..., :3] = np.clip(light[..., :3] * 1.45, 0, 1)
    s.put("sand", 0, 0, 2, 2, light)
    dark = tint(fit(sand, 2 * CELL, 2 * CELL, 1.0, 0.4), srgb("#d4bf94"), 0.6)
    dark[..., :3] = np.clip(dark[..., :3] * 1.25, 0, 1)
    s.put("sand_dark", 2, 0, 2, 2, dark)
    # tarpaulins
    s.put("tarp_blue", 4, 0, 2, 2, tarp(2 * CELL, 2 * CELL, srgb("#2b5fb0"), 3))
    s.put("tarp_yellow", 6, 0, 2, 1, tarp(2 * CELL, CELL, srgb("#d9b345"), 4))
    s.put("tarp_blue2", 6, 1, 2, 1, tarp(2 * CELL, CELL, srgb("#3d74c2"), 5))
    # poles (casuarina), steel, red plastic, concrete post
    pole = tint(fit(bark, CELL, CELL, 0.5), srgb("#9c8465"), 0.7)
    s.put("pole", 0, 2, 1, 1, pole)
    steel = tint(fit(metal, CELL, CELL, 0.5), srgb("#d8dadc"), 0.5)
    steel[..., :3] = np.clip(steel[..., :3] * 1.9, 0, 1)
    s.put("steel", 1, 2, 1, 1, steel)
    red = flat(CELL, CELL, srgb("#c8322a"), 0.05, 6)
    rect(red, 0.1, 0.3, 0.9, 0.34, (0.6, 0.12, 0.1), 0.6)
    rect(red, 0.1, 0.6, 0.9, 0.64, (0.6, 0.12, 0.1), 0.6)
    s.put("red", 2, 2, 1, 1, red)
    post = tint(fit(concrete, CELL, CELL, 0.5), srgb("#d6d0c3"), 0.8)
    post[..., :3] = np.clip(post[..., :3] * 1.3, 0, 1)
    grime_bottom(post, 0.4, 0.3)
    s.put("post", 3, 2, 1, 1, post)
    # the bajji counter front (painted sheet, blue, with a flame-red lower band) and the wok
    front = flat(2 * CELL, CELL, srgb("#2f6ea0"), 0.06, 7)
    rect(front, 0, 0.75, 1, 1, srgb("#3a3a3a"))
    streaks(front, 0.3, 0.6, 0.6, (0.1, 0.1, 0.1), 7, 4)
    rect(front, 0.1, 0.15, 0.6, 0.45, srgb("#f0d070"), 0.9)
    rect(front, 0.1, 0.5, 0.45, 0.65, srgb("#f0f0e8"), 0.9)
    s.put("front", 4, 2, 2, 1, front)
    wok = flat(CELL, CELL, srgb("#2a2622"), 0.06, 8)
    disc(wok, 0.5, 0.5, 0.42, (0.55, 0.35, 0.1), 0.2)     # hot oil
    disc(wok, 0.5, 0.5, 0.3, (0.75, 0.5, 0.15), 0.1)
    for i in range(7):
        disc(wok, 0.35 + (i % 3) * 0.15, 0.4 + (i // 3) * 0.12, 0.05, (0.85, 0.5, 0.15), 0.5)
    s.put("wok", 6, 2, 1, 1, wok)
    # bajji tray (fried things on newspaper), chilli/onion tray
    tray = flat(CELL, CELL, srgb("#d9d4c6"), 0.03, 9)
    for i in range(16):
        disc(tray, 0.12 + (i % 4) * 0.25, 0.14 + (i // 4) * 0.24, 0.09, (0.82, 0.5, 0.15), 0.55)
    s.put("tray", 7, 2, 1, 1, tray)
    onion = flat(CELL, CELL, (0, 0, 0))
    produce(onion, "onion", 10)
    s.put("onion", 0, 3, 1, 1, onion)
    chilli = flat(CELL, CELL, (0, 0, 0))
    produce(chilli, "chilli", 11)
    s.put("chilli", 1, 3, 1, 1, chilli)
    # the sundal cart: a teal painted body with a bilingual board, a glass case of steel vessels
    cart = flat(2 * CELL, CELL, srgb("#2a8a84"), 0.05, 12)
    board(cart, 0.05, 0.08, 0.95, 0.42, srgb("#2a8a84"), srgb("#f6e9b6"), 3, 41, rows=2)
    rect(cart, 0.0, 0.9, 1, 1, (0.15, 0.15, 0.15))
    streaks(cart, 0.8, 0.3, 0.5, (0.4, 0.2, 0.1), 12, 3)
    s.put("cart", 2, 3, 2, 1, cart)
    case = flat(CELL, CELL, srgb("#dfe6e4"), 0.03, 13)
    for i in range(3):
        rect(case, 0.08 + i * 0.3, 0.25, 0.3 + i * 0.3, 0.75, (0.72, 0.74, 0.76))
        rect(case, 0.08 + i * 0.3, 0.3, 0.3 + i * 0.3, 0.36, (0.85, 0.75, 0.35), 0.9)
    rect(case, 0.05, 0, 0.15, 1, (1, 1, 1), 0.35)
    s.put("case", 4, 3, 1, 1, case)
    # tender coconuts (a heap), cane basket weave, hessian sack, water can
    coco = flat(2 * CELL, 2 * CELL, (0.25, 0.18, 0.08), 0.05, 14)
    rng = np.random.default_rng(14)
    for _ in range(1700):
        g = rng.random()
        disc(coco, rng.random(), rng.random(), 0.011 + rng.random() * 0.006, (0.55 + 0.2 * g, 0.6 + 0.1 * g, 0.22 + 0.1 * g), 0.6)  # green tender coconuts
    s.put("coconut", 4, 5, 2, 2, coco)
    s.put("basket", 6, 3, 1, 1, tint(fit(bamboo, CELL, CELL, 0.6), srgb("#c9a368"), 0.6))
    s.put("sack", 7, 3, 1, 1, tint(fit(hessian, CELL, CELL, 0.8), srgb("#b89a6a"), 0.5))
    can = flat(CELL, CELL, srgb("#2d63c4"), 0.04, 15)
    rect(can, 0.3, 0, 0.42, 1, (0.6, 0.75, 1.0), 0.35)
    s.put("can", 0, 4, 1, 1, can)
    # two menu boards (yellow and white, colour blocks), a hand-painted price list
    m1 = flat(CELL, CELL, srgb("#f3cf3a"), 0.03, 16)
    rect(m1, 0, 0, 1, 0.16, srgb("#b3261e"))
    rect(m1, 0.1, 0.04, 0.7, 0.12, (0.98, 0.95, 0.85), 0.95)
    for j in range(6):
        rect(m1, 0.08, 0.24 + j * 0.12, 0.5 + (j % 2) * 0.15, 0.3 + j * 0.12, (0.15, 0.15, 0.2), 0.9)
        rect(m1, 0.78, 0.24 + j * 0.12, 0.92, 0.3 + j * 0.12, srgb("#b3261e"), 0.9)
        disc(m1, 0.65, 0.27 + j * 0.12, 0.035, (0.9, 0.5, 0.15), 0.5)
    s.put("menu1", 1, 4, 1, 1, m1)
    m2 = flat(CELL, CELL, srgb("#f1efe6"), 0.03, 17)
    rect(m2, 0, 0, 1, 0.16, srgb("#1e4f8f"))
    rect(m2, 0.1, 0.04, 0.6, 0.12, (0.98, 0.95, 0.85), 0.95)
    for j in range(6):
        rect(m2, 0.08, 0.24 + j * 0.12, 0.55 + (j % 3) * 0.1, 0.3 + j * 0.12, (0.15, 0.2, 0.4), 0.9)
        rect(m2, 0.78, 0.24 + j * 0.12, 0.92, 0.3 + j * 0.12, srgb("#1e4f8f"), 0.9)
    s.put("menu2", 2, 4, 1, 1, m2)
    # string of bulbs (cut-out): a sagging wire with bulbs
    bulbs = L.clear(2 * CELL, CELL)
    w = 2 * CELL
    for x in range(w):
        y = 0.25 + 0.3 * math.sin(math.pi * x / w)
        rect(bulbs, x / w, y, (x + 1) / w, y + 0.03, (0.15, 0.15, 0.15), alpha=1.0)
        if x % 24 == 12:
            rect(bulbs, x / w - 0.004, y + 0.03, x / w + 0.004, y + 0.1, (0.2, 0.2, 0.2), alpha=1.0)
            disc(bulbs, x / w, y + 0.17, 0.028, (1.0, 0.92, 0.6), 0.2, alpha=1.0)
    s.put("bulbs", 3, 4, 2, 1, bulbs)
    # a steel table top, a dark stove, a glass tumbler row
    top = tint(fit(metal, CELL, CELL, 0.4), srgb("#d4d7da"), 0.6)
    top[..., :3] = np.clip(top[..., :3] * 1.9, 0, 1)
    s.put("top", 5, 4, 1, 1, top)
    stove = flat(CELL, CELL, srgb("#3a3a3c"), 0.05, 18)
    rect(stove, 0.2, 0.2, 0.8, 0.5, (0.9, 0.4, 0.1), 0.8)
    s.put("stove", 6, 4, 1, 1, stove)
    glasses = flat(CELL, CELL, srgb("#cfd9dd"), 0.02, 19)
    for i in range(5):
        rect(glasses, 0.05 + i * 0.19, 0.2, 0.17 + i * 0.19, 0.9, (0.9, 0.95, 1.0), 0.8)
        rect(glasses, 0.05 + i * 0.19, 0.55, 0.17 + i * 0.19, 0.9, (0.95, 0.85, 0.55), 0.9)
    s.put("glasses", 7, 4, 1, 1, glasses)
    # a wheel (spoked), a rope-tied sack of charcoal, a back-cloth banner (coloured saree cloth)
    wheel = L.clear(CELL, CELL)
    disc(wheel, 0.5, 0.5, 0.48, (0.2, 0.2, 0.2), 0.0, alpha=1.0)
    disc(wheel, 0.5, 0.5, 0.4, (0.75, 0.6, 0.3), 0.0, alpha=1.0)
    for k in range(8):
        a = k / 8 * math.pi
        for r in np.linspace(-0.38, 0.38, 40):
            disc(wheel, 0.5 + r * math.cos(a), 0.5 + r * math.sin(a), 0.012, (0.35, 0.25, 0.12), 0.0, alpha=1.0)
    disc(wheel, 0.5, 0.5, 0.08, (0.3, 0.3, 0.3), 0.3, alpha=1.0)
    s.put("wheel", 0, 5, 1, 1, wheel)
    cloth = flat(2 * CELL, CELL, srgb("#b8336a"), 0.06, 20)
    for i in range(1, 10):
        rect(cloth, i / 10 - 0.006, 0, i / 10 + 0.006, 1, (0.95, 0.8, 0.3), 0.7)
    rect(cloth, 0, 0.85, 1, 1, (0.95, 0.8, 0.3), 0.9)
    s.put("cloth", 1, 5, 2, 1, cloth)


def chair(a: Acc, cx: float, cy: float, yaw: float, uv) -> None:
    """A moulded red plastic chair: seat, back, four splayed legs (as boxes)."""
    hw = 0.22
    c, s_ = math.cos(yaw), math.sin(yaw)

    def p(x, y):
        return (cx + x * c - y * s_, cy + x * s_ + y * c)
    # seat as a quad slab (two faces + edges via a thin box is cheaper axis-aligned; use quads)
    z0, z1 = 0.42, 0.46
    q = [p(-hw, -hw), p(hw, -hw), p(hw, hw), p(-hw, hw)]
    a.quad((*q[0], z1), (*q[1], z1), (*q[2], z1), (*q[3], z1), uv)
    a.quad((*q[3], z0), (*q[2], z0), (*q[1], z0), (*q[0], z0), uv)
    for i in range(4):
        a.wall(q[i], q[(i + 1) % 4], z0, z1, uv)
    # back: a panel at the rear edge (+y local), leaning back a little
    b0, b1 = p(-hw, hw), p(hw, hw)
    t0, t1 = p(-hw, hw + 0.08), p(hw, hw + 0.08)
    a.quad((*b0, z1), (*b1, z1), (*t1, 0.88), (*t0, 0.88), uv)
    a.quad((*t0, 0.88), (*t1, 0.88), (*b1, z1), (*b0, z1), uv)
    for lx, ly in ((-hw + 0.03, -hw + 0.03), (hw - 0.03, -hw + 0.03), (-hw + 0.03, hw - 0.03), (hw - 0.03, hw - 0.03)):
        q0, q1 = p(lx - 0.02, ly - 0.02), p(lx + 0.02, ly + 0.02)
        a.wall(p(lx - 0.02, ly - 0.02), p(lx + 0.02, ly - 0.02), 0.0, z0, uv)
        a.wall(p(lx + 0.02, ly + 0.02), p(lx - 0.02, ly + 0.02), 0.0, z0, uv)


def stall_roof(a: Acc, x0, y0, x1, y1, z_front, z_back, uv, s: Sheet, poles: int = 3) -> None:
    """Poles round a rectangle and a tarpaulin stretched over them, sagging a little, drawn both
    sides; the front edge lower so rain runs off towards the promenade."""
    pole = s.uv("pole")
    xs = [x0 + (x1 - x0) * i / (poles - 1) for i in range(poles)]
    for px in xs:
        a.cylinder(px, y0, 0.0, z_front + 0.25, 0.05, pole, 6, top=True)
        a.cylinder(px, y1, 0.0, z_back + 0.25, 0.05, pole, 6, top=True)
    # the sheet: two quads across (so it can sag in the middle)
    ym = (y0 + y1) / 2
    zm = (z_front + z_back) / 2 - 0.18
    a.quad((x0 - 0.3, y0 - 0.3, z_front), (x1 + 0.3, y0 - 0.3, z_front), (x1 + 0.3, ym, zm), (x0 - 0.3, ym, zm), uv, (2, 1))
    a.quad((x0 - 0.3, ym, zm), (x1 + 0.3, ym, zm), (x1 + 0.3, y1 + 0.3, z_back), (x0 - 0.3, y1 + 0.3, z_back), uv, (2, 1))
    a.quad((x0 - 0.3, ym, zm), (x1 + 0.3, ym, zm), (x1 + 0.3, y0 - 0.3, z_front), (x0 - 0.3, y0 - 0.3, z_front), uv, (2, 1))
    a.quad((x0 - 0.3, y1 + 0.3, z_back), (x1 + 0.3, y1 + 0.3, z_back), (x1 + 0.3, ym, zm), (x0 - 0.3, ym, zm), uv, (2, 1))
    # a ridge pole along the front and a guy rope at each corner
    a.box(x0 - 0.3, y0 - 0.04, z_front - 0.06, x1 + 0.3, y0 + 0.04, z_front, pole)
    a.box(x0 - 0.3, y1 - 0.04, z_back - 0.06, x1 + 0.3, y1 + 0.04, z_back, pole)


def build(s: Sheet, mat) -> Acc:
    a = Acc()
    steel, red, top = s.uv("steel"), s.uv("red"), s.uv("top")
    # the sand: a light patch with a trampled darker strip under the stalls
    a.floor(0.0, 0.0, 20.0, 10.0, 0.0, s.uv("sand"), (4, 2))
    a.floor(0.5, 2.5, 19.5, 7.5, 0.012, s.uv("sand_dark"), (4, 1))
    # ---- stall A (west): the bajji counter under a blue tarpaulin
    stall_roof(a, 1.2, 2.2, 6.8, 7.4, 2.35, 2.75, s.uv("tarp_blue"), s, 3)
    a.panel((1.0, 7.4), (7.0, 7.4), 0.0, 2.7, s.uv("tarp_blue2"), 2, 1)                # back cloth
    a.box(1.3, 4.1, 0.0, 4.3, 4.9, 0.95, s.uv("front"), top, rep_w=2)                   # counter
    a.cylinder(2.0, 4.5, 0.95, 1.1, 0.22, s.uv("stove"), 8)                             # stove
    a.cylinder(2.0, 4.5, 1.1, 1.3, 0.2, s.uv("wok"), 10, r_top=0.42)                    # wok
    a.box(2.6, 4.2, 0.95, 3.4, 4.8, 1.0, s.uv("tray"), s.uv("tray"))
    a.box(3.5, 4.2, 0.95, 4.1, 4.5, 1.0, s.uv("onion"), s.uv("onion"))
    a.box(3.5, 4.55, 0.95, 4.1, 4.85, 1.0, s.uv("chilli"), s.uv("chilli"))
    a.cylinder(1.0, 5.6, 0.0, 0.75, 0.3, s.uv("can"), 8)                                # a gas-less kerosene can and water cans
    for i in range(3):
        a.box(4.5 + i * 0.4, 7.0, 0.0, 4.8 + i * 0.4, 7.3, 0.45, s.uv("can"))
    # tables and red chairs under the tarpaulin
    for (tx, ty) in ((5.4, 4.0), (5.4, 6.0), (2.8, 6.2)):
        a.box(tx - 0.45, ty - 0.35, 0.72, tx + 0.45, ty + 0.35, 0.75, steel, top)
        for lx, ly in ((tx - 0.42, ty - 0.32), (tx + 0.38, ty - 0.32), (tx - 0.42, ty + 0.28), (tx + 0.38, ty + 0.28)):
            a.box(lx, ly, 0.0, lx + 0.04, ly + 0.04, 0.72, steel, top=False)
        chair(a, tx - 0.3, ty - 0.75, 0.0, red)
        chair(a, tx + 0.3, ty - 0.75, 0.15, red)
        chair(a, tx - 0.3, ty + 0.75, math.pi, red)
        chair(a, tx + 0.3, ty + 0.75, math.pi - 0.2, red)
    # ---- stall B (middle): the sundal cart under a yellow tarpaulin, baskets, a coal sack
    stall_roof(a, 8.0, 2.6, 12.4, 6.6, 2.25, 2.6, s.uv("tarp_yellow"), s, 2)
    cx0, cy0 = 8.7, 4.3
    a.box(cx0, cy0, 0.55, cx0 + 1.9, cy0 + 0.9, 1.25, s.uv("cart"), top)
    a.box(cx0 + 0.1, cy0 + 0.1, 1.25, cx0 + 1.1, cy0 + 0.8, 1.7, s.uv("case"), steel)
    for i in range(3):
        a.cylinder(cx0 + 1.3 + i * 0.25, cy0 + 0.45, 1.25, 1.45 + (i % 2) * 0.1, 0.11, steel, 8)
    a.cylinder(cx0 + 0.95, cy0 + 0.45, 1.7, 2.2, 0.03, steel, 6)                        # the lamp pole
    a.box(cx0 + 0.8, cy0 + 0.3, 2.2, cx0 + 1.1, cy0 + 0.6, 2.3, s.uv("glasses"))        # the lamp
    for wx in (cx0 + 0.45, cx0 + 1.45):
        a.panel((wx - 0.35, cy0 - 0.08), (wx + 0.35, cy0 - 0.08), 0.0, 0.7, s.uv("wheel"))
        a.panel((wx - 0.35, cy0 + 0.98), (wx + 0.35, cy0 + 0.98), 0.0, 0.7, s.uv("wheel"))
    a.box(cx0 + 0.7, cy0 - 0.9, 0.5, cx0 + 1.2, cy0, 0.56, s.uv("pole"))                 # the handle
    a.cylinder(11.6, 4.0, 0.0, 0.45, 0.32, s.uv("basket"), 8, r_top=0.4)
    a.heap(11.6, 4.0, 0.42, 0.36, 0.36, 0.14, s.uv("coconut", 0, 0, 0.3, 0.3), 8, 1)
    a.cylinder(11.6, 5.0, 0.0, 0.4, 0.3, s.uv("basket"), 8, r_top=0.38)
    a.heap(11.6, 5.0, 0.38, 0.34, 0.34, 0.16, s.uv("onion"), 8, 1)
    a.box(8.2, 5.8, 0.0, 8.9, 6.4, 0.55, s.uv("sack"))
    # ---- stall C (east): tender coconuts and juice under a blue tarpaulin
    stall_roof(a, 14.2, 2.4, 18.8, 7.0, 2.3, 2.7, s.uv("tarp_blue2"), s, 3)
    a.panel((14.0, 7.0), (19.0, 7.0), 0.0, 2.6, s.uv("cloth"), 2, 1)
    a.heap(15.3, 5.4, 0.0, 1.1, 1.0, 0.75, s.uv("coconut"), 16, 3)
    a.box(16.8, 4.2, 0.0, 18.6, 4.9, 0.9, s.uv("front"), top)
    a.box(17.0, 4.35, 0.9, 17.9, 4.75, 1.15, s.uv("glasses"), steel)
    a.cylinder(18.2, 4.55, 0.9, 1.3, 0.14, steel, 8)
    for i in range(2):
        a.box(17.5 + i * 0.6, 6.2, 0.0, 17.9 + i * 0.6, 6.6, 0.5, s.uv("can"))
    chair(a, 15.2, 3.3, -0.3, red)
    chair(a, 16.0, 3.1, 0.2, red)
    # ---- A-frame menu boards on the promenade side, a string of bulbs, a lamp post
    for (bx, by, uv) in ((3.6, 1.6, s.uv("menu1")), (16.2, 1.5, s.uv("menu2"))):
        a.quad((bx - 0.35, by - 0.22, 0.0), (bx + 0.35, by - 0.22, 0.0), (bx + 0.35, by, 1.1), (bx - 0.35, by, 1.1), uv)
        a.quad((bx + 0.35, by + 0.22, 0.0), (bx - 0.35, by + 0.22, 0.0), (bx - 0.35, by, 1.1), (bx + 0.35, by, 1.1), uv)
    a.panel((1.0, 2.15), (7.0, 2.15), 1.9, 2.4, s.uv("bulbs"), 3, 1)
    a.panel((14.0, 2.35), (19.0, 2.35), 1.9, 2.4, s.uv("bulbs"), 2, 1)
    a.box(12.98, 1.48, 0.0, 13.22, 1.72, 6.5, s.uv("post"))
    a.box(13.1, 1.55, 6.3, 13.15, 2.4, 6.5, s.uv("post"))
    a.box(13.05, 2.2, 6.2, 13.2, 2.5, 6.3, s.uv("glasses"))
    return a
