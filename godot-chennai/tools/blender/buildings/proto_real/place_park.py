"""A corner of a Chennai municipal park (the Semmozhi Poonga / Tower Park kind), 36 x 30 m: a dwarf
wall with a cast-iron railing and a pedestrian gate under a small yellow arch with a bilingual name
board (colour blocks, no name), a paved walking loop edged in brick through patchy lawn, a round
pond with a granite coping and a low fountain, a timber pergola under climbers, cast-iron benches, a
play corner on sand (slide, swings, see-saw), lamp posts, a big rain-tree-like tree and smaller
neem-like ones, bushes, a flower bed, a dustbin and a drinking-water tap. Estimated from how these
parks look; no real park. Origin: the street-side west corner, the street to the south (-Y)."""
from __future__ import annotations

import math

import numpy as np

import proto_lib as L
from proto_lib import Acc, Sheet, CELL, board, disc, fit, flat, grime_bottom, leaves, load_photo, produce, railing, rect, srgb, tint

NAME = "proto_park"
SIZE = (36.0, 30.0)
COLLISIONS = [("COL_wall_s", 0.0, 0.0, 0.0, 15.5, 0.35, 1.7), ("COL_wall_s2", 19.5, 0.0, 0.0, 36.0, 0.35, 1.7),
              ("COL_wall_w", 0.0, 0.0, 0.0, 0.35, 30.0, 1.7), ("COL_pond", 19.0, 13.0, 0.0, 29.0, 23.0, 0.5),
              ("COL_pergola", 5.0, 19.0, 0.0, 11.0, 22.0, 2.8)]


def dense_leaves(t: np.ndarray, seed: int, greens) -> None:
    """A solid mass of leaves (bushes, climbers), no holes."""
    rng = np.random.default_rng(seed)
    t[..., :3] = np.array(greens[0], dtype=np.float32) * 0.6
    t[..., 3] = 1.0
    for _ in range(420):
        disc(t, rng.random(), rng.random(), 0.035 + rng.random() * 0.045, greens[rng.integers(len(greens))], 0.5)


def paint(s: Sheet) -> None:
    grass = load_photo("sparse_grass")
    pavers = load_photo("concrete_pavers_02")
    stucco = load_photo("white_stucco")
    yellow = load_photo("yellow_plaster_02")
    granite = load_photo("granite_wall")
    planks = load_photo("worn_planks")
    bark = load_photo("bark_brown_02")
    sand = load_photo("coast_sand_01")
    brick = load_photo("red_brick_03")
    metal = load_photo("metal_plate")
    concrete = load_photo("dirty_concrete")
    # ground: patchy lawn, pavers, sand, brick edging
    lawn = tint(fit(grass, 2 * CELL, 2 * CELL, 1.0), srgb("#b3bf6a"), 0.5)
    lawn[..., :3] = np.clip(lawn[..., :3] * 1.2, 0, 1)
    s.put("lawn", 0, 0, 2, 2, lawn)
    s.put("pavers", 2, 0, 2, 2, tint(fit(pavers, 2 * CELL, 2 * CELL, 1.0), srgb("#c9bfae"), 0.5))
    s.put("sand", 0, 3, 1, 1, tint(fit(sand, CELL, CELL, 0.8), srgb("#d9c39a"), 0.4))
    s.put("brick", 1, 3, 1, 1, tint(fit(brick, CELL, CELL, 0.5), srgb("#a8563a"), 0.5))
    # dwarf wall: cream wash, red-oxide plinth, grime; cast-iron railing cut-out; gate
    wall = tint(fit(stucco, 2 * CELL, CELL, 1.0), srgb("#ebe3cf"), 0.75)
    rect(wall, 0, 0.75, 1, 1, srgb("#8c3f2c"), 0.85)
    grime_bottom(wall, 0.4, 0.3)
    s.put("wall", 4, 0, 2, 1, wall)
    rail = L.clear(2 * CELL, CELL)
    railing(rail, 16, (0.12, 0.2, 0.14), 0.012, (0.0, 0.88), 0.06)
    for i in range(16):  # spear heads
        x = (i + 0.5) / 16
        rect(rail, x - 0.02, 0.0, x + 0.02, 0.07, (0.12, 0.2, 0.14), alpha=1.0)
    s.put("railing", 6, 0, 2, 1, rail)
    gate = L.clear(CELL, CELL)
    railing(gate, 9, (0.1, 0.18, 0.12), 0.03, (0.05, 0.5, 0.9), 0.05)
    s.put("gate", 2, 6, 1, 1, gate)
    # arch: yellow painted plaster; board: blue with white blocks, two lines
    arch = tint(fit(yellow, CELL, CELL, 0.7), srgb("#e2b84a"), 0.7)
    s.put("arch", 4, 1, 1, 1, arch)
    bd = flat(2 * CELL, CELL, srgb("#1d4f9c"), 0.03, 4)
    board(bd, 0.02, 0.08, 0.98, 0.92, srgb("#1d4f9c"), (0.97, 0.97, 0.95), 2, 31, rows=2)
    s.put("board", 5, 1, 2, 1, bd)
    # cast iron (benches, lamp posts), granite coping, pond water, timber, bark
    iron = flat(CELL, CELL, (0.14, 0.15, 0.16), 0.08, 5)
    s.put("iron", 7, 1, 1, 1, iron)
    coping = tint(fit(granite, CELL, CELL, 0.6), srgb("#9a9488"), 0.6)
    grime_bottom(coping, 0.4, 0.5)
    s.put("coping", 0, 2, 1, 1, coping)
    water = flat(CELL, CELL, srgb("#3d6b5a"), 0.05, 6)
    rng = np.random.default_rng(8)
    for _ in range(60):
        x, y = rng.random(), rng.random()
        rect(water, x, y, min(1, x + 0.05 + rng.random() * 0.1), min(1, y + 0.012), (0.75, 0.85, 0.8), 0.35)
    s.put("water", 1, 2, 1, 1, water)
    s.put("timber", 2, 2, 1, 1, tint(fit(planks, CELL, CELL, 0.5), srgb("#6e4a2c"), 0.7))
    s.put("bark", 7, 2, 1, 1, tint(fit(bark, CELL, CELL, 0.6), srgb("#6b5a48"), 0.4))
    # canopies: rain tree (light, open), neem (darker, denser); bush mass; climber
    big = L.clear(2 * CELL, 2 * CELL)
    leaves(big, 11, ((0.2, 0.4, 0.14), (0.3, 0.52, 0.18), (0.42, 0.62, 0.22), (0.55, 0.68, 0.26)), 150)
    s.put("leaves_big", 3, 2, 2, 2, big)
    neem = L.clear(2 * CELL, 2 * CELL)
    leaves(neem, 12, ((0.1, 0.26, 0.1), (0.15, 0.36, 0.13), (0.22, 0.45, 0.16), (0.3, 0.5, 0.2)), 230)
    s.put("leaves_neem", 5, 2, 2, 2, neem)
    bush = L.clear(2 * CELL, 2 * CELL)
    dense_leaves(bush, 13, ((0.14, 0.32, 0.12), (0.2, 0.42, 0.15), (0.3, 0.5, 0.2), (0.5, 0.55, 0.22)))
    s.put("bush", 3, 4, 2, 2, bush)
    # paints for the play things, steel chute, concrete, lamp, bin, fountain jet, flowers
    s.put("paint_red", 2, 3, 1, 1, flat(CELL, CELL, srgb("#c0392b"), 0.05, 14))
    s.put("paint_yellow", 0, 4, 1, 1, flat(CELL, CELL, srgb("#e9b949"), 0.05, 15))
    s.put("paint_blue", 1, 4, 1, 1, flat(CELL, CELL, srgb("#2a63b5"), 0.05, 16))
    steel = tint(fit(metal, CELL, CELL, 0.5), srgb("#d8dadc"), 0.5)
    steel[..., :3] = np.clip(steel[..., :3] * 1.9, 0, 1)
    s.put("steel", 2, 4, 1, 1, steel)
    conc = tint(fit(concrete, 2 * CELL, CELL, 0.8), srgb("#cbbfa8"), 0.7)
    grime_bottom(conc, 0.45, 0.5)
    s.put("concrete", 5, 4, 2, 1, conc)
    lamp = flat(CELL, CELL, (0.98, 0.97, 0.9), 0.02, 17)
    s.put("lamp", 7, 4, 1, 1, lamp)
    binp = flat(CELL, CELL, srgb("#2f7a3a"), 0.05, 18)
    rect(binp, 0, 0.0, 1, 0.1, (0.15, 0.4, 0.2))
    s.put("bin", 0, 5, 1, 1, binp)
    jet = L.clear(CELL, 2 * CELL)
    rng = np.random.default_rng(19)
    for _ in range(900):
        y = rng.random()
        w = 0.08 + (1 - y) * 0.3
        x = 0.5 + (rng.random() - 0.5) * w * 2
        disc(jet, x, y, 0.012 + rng.random() * 0.012, (0.85, 0.93, 0.97), 0.0, alpha=1.0)
    s.put("jet", 1, 5, 1, 2, jet)
    flowers = flat(CELL, CELL, (0, 0, 0))
    produce(flowers, "marigold", 21)
    s.put("flowers", 2, 5, 1, 1, flowers)
    s.put("plaster", 3, 6, 2, 1, tint(fit(stucco, 2 * CELL, CELL, 1.0, 0.3), srgb("#f1ead8"), 0.7))


def _loop(pts, half_w, z, a: Acc, uv, rep_per_m=0.45):
    """A mitred strip of constant width round a closed polyline, lying flat at height z."""
    n = len(pts)
    left = []
    for i in range(n):
        p0, p1, p2 = pts[i - 1], pts[i], pts[(i + 1) % n]
        d1 = (p1[0] - p0[0], p1[1] - p0[1])
        d2 = (p2[0] - p1[0], p2[1] - p1[1])
        l1 = math.hypot(*d1) or 1
        l2 = math.hypot(*d2) or 1
        n1 = (-d1[1] / l1, d1[0] / l1)
        n2 = (-d2[1] / l2, d2[0] / l2)
        m = (n1[0] + n2[0], n1[1] + n2[1])
        lm = math.hypot(*m) or 1
        m = (m[0] / lm, m[1] / lm)
        k = 1.0 / max(0.35, m[0] * n1[0] + m[1] * n1[1])
        left.append((m[0] * k, m[1] * k))
    for i in range(n):
        j = (i + 1) % n
        pi, pj, li, lj = pts[i], pts[j], left[i], left[j]
        length = math.dist(pi, pj)
        A = (pi[0] + li[0] * half_w, pi[1] + li[1] * half_w, z)
        B = (pi[0] - li[0] * half_w, pi[1] - li[1] * half_w, z)
        C = (pj[0] - lj[0] * half_w, pj[1] - lj[1] * half_w, z)
        D = (pj[0] + lj[0] * half_w, pj[1] + lj[1] * half_w, z)
        a.quad(A, B, C, D, uv, (1, max(1, round(length * rep_per_m))))
    return left


def _ring(a: Acc, cx, cy, r_in, r_out, z0, z1, side_uv, top_uv, n=20):
    ang = [i / n * math.tau for i in range(n)]
    o = [(cx + r_out * math.cos(t), cy + r_out * math.sin(t)) for t in ang]
    i_ = [(cx + r_in * math.cos(t), cy + r_in * math.sin(t)) for t in ang]
    u0, v0, u1, v1 = side_uv
    for k in range(n):
        j = (k + 1) % n
        a.quad((o[k][0], o[k][1], z0), (o[j][0], o[j][1], z0), (o[j][0], o[j][1], z1), (o[k][0], o[k][1], z1), side_uv)
        a.quad((i_[j][0], i_[j][1], z0), (i_[k][0], i_[k][1], z0), (i_[k][0], i_[k][1], z1), (i_[j][0], i_[j][1], z1), side_uv)
        a.quad((i_[k][0], i_[k][1], z1), (o[k][0], o[k][1], z1), (o[j][0], o[j][1], z1), (i_[j][0], i_[j][1], z1), top_uv)
    return i_


def _tree(a: Acc, x, y, trunk_h, trunk_r, canopy_r, canopy_h, bark_uv, leaf_uv, lean=(0.0, 0.0)):
    """A tree: six-sided trunk, three crossed cut-out panels and two small horizontal layers."""
    a.cylinder(x, y, 0.0, trunk_h, trunk_r, bark_uv, 6, top=False, r_top=trunk_r * 0.7)
    tx, ty = x + lean[0], y + lean[1]
    zc = trunk_h - canopy_h * 0.25
    for ang in (0.0, math.pi / 3, 2 * math.pi / 3):
        dx, dy = math.cos(ang) * canopy_r, math.sin(ang) * canopy_r
        a.panel((tx - dx, ty - dy), (tx + dx, ty + dy), zc, zc + canopy_h, leaf_uv)
    for f, rr in ((0.3, 0.62), (0.65, 0.5)):
        z = zc + canopy_h * f
        r = canopy_r * rr
        a.quad((tx - r, ty - r, z), (tx + r, ty - r, z), (tx + r, ty + r, z), (tx - r, ty + r, z), leaf_uv)
        a.quad((tx - r, ty + r, z - 0.01), (tx + r, ty + r, z - 0.01), (tx + r, ty - r, z - 0.01), (tx - r, ty - r, z - 0.01), leaf_uv)


def _bush(a: Acc, x, y, r, leaf_uv):
    for ang in (0.0, math.pi / 3, 2 * math.pi / 3):
        dx, dy = math.cos(ang) * r, math.sin(ang) * r
        a.panel((x - dx, y - dy), (x + dx, y + dy), 0.0, r * 1.6, leaf_uv)


def _bench(a: Acc, x, y, yaw, iron, timber):
    """A cast-iron park bench 1.8 m long, seat facing -y before `yaw` (radians about its centre)."""
    c, sn = math.cos(yaw), math.sin(yaw)

    def P(px, py):
        return (x + px * c - py * sn, y + px * sn + py * c)

    def bx(px0, py0, z0, px1, py1, z1, uv):
        # a yawed box via four walls and a top (walls take ground points)
        pts = [P(px0, py0), P(px1, py0), P(px1, py1), P(px0, py1)]
        for i in range(4):
            a.wall(pts[i], pts[(i + 1) % 4], z0, z1, uv)
        a.ngon([(p[0], p[1], z1) for p in pts], [(uv[0], uv[1]), (uv[2], uv[1]), (uv[2], uv[3]), (uv[0], uv[3])])

    for ex in (-0.85, 0.8):
        bx(ex, -0.25, 0.0, ex + 0.05, 0.25, 0.45, iron)          # leg frame
        bx(ex, 0.2, 0.45, ex + 0.05, 0.25, 0.9, iron)            # back upright
    for k in range(3):
        bx(-0.9, -0.25 + k * 0.17, 0.42, 0.9, -0.12 + k * 0.17, 0.47, timber)
    for k in range(2):
        bx(-0.9, 0.2, 0.55 + k * 0.17, 0.9, 0.25, 0.67 + k * 0.17, timber)


def build(s: Sheet, mat) -> Acc:
    a = Acc()
    W, D = SIZE
    lawn, pav = s.uv("lawn"), s.uv("pavers")
    conc, iron, timber = s.uv("concrete"), s.uv("iron"), s.uv("timber")
    # ground
    a.floor(0, 0, W, D, 0.02, lawn, (9, 7))
    # boundary: dwarf wall + railing on the south and west, pillars every 3 m, a gate at x 15.5..19.5
    def wall_run(p, q, horizontal: bool):
        length = math.dist(p, q)
        if horizontal:
            a.box(min(p[0], q[0]), p[1], 0.0, max(p[0], q[0]), p[1] + 0.3, 0.6, s.uv("wall"), conc, rep_w=max(1, round(length / 2.5)))
            a.panel((p[0], p[1] + 0.15), (q[0], p[1] + 0.15), 0.6, 1.6, s.uv("railing"), max(1, round(length / 2.0)), 1)
        else:
            a.box(p[0], min(p[1], q[1]), 0.0, p[0] + 0.3, max(p[1], q[1]), 0.6, s.uv("wall"), conc, rep_w=max(1, round(length / 2.5)))
            a.panel((p[0] + 0.15, p[1]), (p[0] + 0.15, q[1]), 0.6, 1.6, s.uv("railing"), max(1, round(length / 2.0)), 1)
    wall_run((0.3, 0.0), (15.5, 0.0), True)
    wall_run((19.5, 0.0), (W, 0.0), True)
    wall_run((0.0, 0.3), (0.0, D), False)
    for px in list(np.arange(0.0, 15.6, 3.1)) + list(np.arange(19.5, W - 0.2, 3.3)):
        a.box(px, -0.05, 0.0, px + 0.35, 0.35, 1.8, conc)
    for py in np.arange(3.0, D, 3.0):
        a.box(-0.05, py, 0.0, 0.35, py + 0.35, 1.8, conc)
    # gate: two tall pillars, a yellow arch (swept), the board hung under it, two gate leaves ajar
    for gx in (15.5, 19.1):
        a.box(gx, -0.1, 0.0, gx + 0.4, 0.4, 3.2, s.uv("arch"))
    arc = [(15.7 + 3.6 * k / 10, 0.15, 3.2 + 0.9 * math.sin(math.pi * k / 10)) for k in range(11)]
    a.sweep(arc, 0.22, 0.22, s.uv("arch"), rep_len=3)
    a.panel((16.0, 0.12), (19.0, 0.12), 2.35, 3.05, s.uv("board"))
    a.panel((15.9, 0.15), (17.1, 1.0), 0.05, 1.5, s.uv("gate"))
    a.panel((19.1, 0.15), (18.1, 0.9), 0.05, 1.5, s.uv("gate"))
    a.floor(15.5, -0.3, 19.5, 2.5, 0.05, pav, (2, 1))
    # the walking loop: a rounded rectangle, 2.4 m wide, brick edged; a spur from the gate
    cx0, cx1, cy0, cy1, r = 6.0, 30.0, 5.0, 25.0, 4.0
    loop = []
    for (cx, cy, a0) in ((cx1, cy0, -90), (cx1, cy1, 0), (cx0, cy1, 90), (cx0, cy0, 180)):
        for k in range(4):
            t = math.radians(a0 + 30 * k)
            loop.append((cx + r * math.cos(t), cy + r * math.sin(t)))
    _loop(loop, 1.2, 0.06, a, pav)
    _loop(loop, 1.32, 0.05, a, s.uv("brick"), 0.9)
    a.floor(16.6, 2.5, 18.4, 5.2, 0.06, pav, (1, 2))
    # pond with granite coping, water, a fountain base and jet
    px, py = 24.0, 18.0
    inner = _ring(a, px, py, 4.3, 4.9, 0.0, 0.45, s.uv("coping"), s.uv("coping"), 24)
    a.ngon([(p[0], p[1], 0.25) for p in inner], [(s.uv("water")[0] + (s.uv("water")[2] - s.uv("water")[0]) * (0.5 + 0.5 * (p[0] - px) / 4.3), s.uv("water")[1] + (s.uv("water")[3] - s.uv("water")[1]) * (0.5 + 0.5 * (p[1] - py) / 4.3)) for p in inner])
    a.cylinder(px, py, 0.25, 0.5, 0.6, s.uv("coping"), 10)
    for ang in (0.0, math.pi / 3, 2 * math.pi / 3):
        dx, dy = math.cos(ang) * 0.5, math.sin(ang) * 0.5
        a.panel((px - dx, py - dy), (px + dx, py + dy), 0.5, 2.6, s.uv("jet"))
    # pergola: 6 x 3 m, four posts, two beams, rafters, climber over and down one side
    gx0, gy0 = 5.0, 19.0
    for ppx in (gx0 + 0.1, gx0 + 5.7):
        for ppy in (gy0 + 0.1, gy0 + 2.7):
            a.box(ppx, ppy, 0.0, ppx + 0.2, ppy + 0.2, 2.5, timber)
    for ppy in (gy0, gy0 + 2.8):
        a.box(gx0 - 0.3, ppy, 2.5, gx0 + 6.3, ppy + 0.2, 2.75, timber, rep_w=3)
    for k in range(11):
        rx = gx0 - 0.2 + k * 0.62
        a.box(rx, gy0 - 0.3, 2.75, rx + 0.1, gy0 + 3.3, 2.9, timber)
    a.quad((gx0 - 0.4, gy0 - 0.4, 2.95), (gx0 + 6.4, gy0 - 0.4, 2.95), (gx0 + 6.4, gy0 + 3.4, 2.95), (gx0 - 0.4, gy0 + 3.4, 2.95), s.uv("leaves_neem"), (2, 1))
    a.quad((gx0 - 0.4, gy0 + 3.4, 2.94), (gx0 + 6.4, gy0 + 3.4, 2.94), (gx0 + 6.4, gy0 - 0.4, 2.94), (gx0 - 0.4, gy0 - 0.4, 2.94), s.uv("leaves_neem"), (2, 1))
    a.panel((gx0 - 0.3, gy0 + 3.1), (gx0 + 6.3, gy0 + 3.1), 1.3, 2.95, s.uv("leaves_neem"), 2, 1)
    a.floor(gx0 - 0.5, gy0 - 0.6, gx0 + 6.5, gy0 + 3.4, 0.05, pav, (3, 2))
    for k in range(2):
        _bench(a, gx0 + 1.6 + k * 2.8, gy0 + 1.4, 0.0, iron, timber)
    # benches along the loop facing in, a dustbin, the tap stand
    _bench(a, 18.0, cy0 - 1.9, 0.0, iron, timber)
    _bench(a, cx1 + r + 0.7, 15.0, math.pi / 2, iron, timber)
    _bench(a, 18.0, cy1 + r + 0.7, math.pi, iron, timber)
    a.cylinder(13.0, 4.1, 0.0, 0.85, 0.3, s.uv("bin"), 8)
    a.box(31.5, 3.0, 0.0, 32.4, 3.8, 0.95, conc)
    a.pole(31.95, 3.35, 0.95, 1.35, 0.03, s.uv("steel"))
    a.box(31.8, 3.35, 1.3, 32.3, 3.42, 1.36, s.uv("steel"))
    # play corner on sand: slide, two swings on an A frame, a see-saw
    sx, sy = 27.0, 4.5
    a.floor(sx - 1.0, sy - 1.0, sx + 8.0, sy + 6.0, 0.04, s.uv("sand"), (3, 2))
    # slide: ladder, platform, chute
    for lx in (sx + 0.2, sx + 0.8):
        a.pole(lx, sy + 0.2, 0.0, 2.2, 0.03, s.uv("paint_blue"))
    for k in range(6):
        a.box(sx + 0.2, sy + 0.17, 0.35 + k * 0.33, sx + 0.8, sy + 0.23, 0.4 + k * 0.33, s.uv("paint_blue"))
    a.box(sx + 0.1, sy + 0.2, 2.0, sx + 0.9, sy + 1.1, 2.1, s.uv("paint_red"))
    for lx in (sx + 0.15, sx + 0.85):
        a.pole(lx, sy + 1.05, 0.0, 2.1, 0.03, s.uv("paint_blue"))
    a.sweep([(sx + 0.5, sy + 1.1, 2.05), (sx + 0.5, sy + 2.6, 1.0), (sx + 0.5, sy + 3.6, 0.35)], 0.3, 0.05, s.uv("steel"), rep_len=2)
    a.sweep([(sx + 0.5, sy + 1.1, 2.25), (sx + 0.5, sy + 2.6, 1.2), (sx + 0.5, sy + 3.6, 0.55)], 0.34, 0.012, s.uv("paint_red"), caps=False)
    # swings: A frame of swept poles, a top bar, two seats on chains
    fx, fy = sx + 3.0, sy + 1.0
    for ex in (fx, fx + 3.0):
        a.sweep([(ex - 0.6, fy - 0.5, 0.0), (ex, fy + 0.5, 2.4)], 0.04, 0.04, s.uv("paint_yellow"))
        a.sweep([(ex - 0.6, fy + 1.5, 0.0), (ex, fy + 0.5, 2.4)], 0.04, 0.04, s.uv("paint_yellow"))
    a.sweep([(fx - 0.2, fy + 0.5, 2.4), (fx + 3.2, fy + 0.5, 2.4)], 0.05, 0.05, s.uv("paint_yellow"))
    for k in range(2):
        cxs = fx + 0.9 + k * 1.2
        for dx in (-0.2, 0.2):
            a.pole(cxs + dx, fy + 0.5, 0.55, 2.4, 0.012, iron)
        a.box(cxs - 0.25, fy + 0.38, 0.5, cxs + 0.25, fy + 0.62, 0.55, s.uv("paint_red"))
    # see-saw
    a.box(sx + 6.0, sy + 3.0, 0.0, sx + 6.3, sy + 3.3, 0.55, s.uv("paint_blue"))
    a.sweep([(sx + 6.15, sy + 1.6, 0.25), (sx + 6.15, sy + 4.7, 0.9)], 0.12, 0.03, s.uv("paint_yellow"))
    # lamp posts: pole, a curved arm, a lamp head
    for (lx, ly) in ((11.0, 2.0), (33.5, 20.0), (3.5, 26.0)):
        a.box(lx - 0.25, ly - 0.25, 0.0, lx + 0.25, ly + 0.25, 0.5, conc)
        a.pole(lx, ly, 0.5, 4.5, 0.06, iron)
        a.sweep([(lx, ly, 4.5), (lx + 0.5, ly, 4.85), (lx + 1.1, ly, 4.95)], 0.03, 0.03, iron)
        a.box(lx + 0.95, ly - 0.18, 4.75, lx + 1.45, ly + 0.18, 4.95, s.uv("lamp"), bottom=True)
    # flower bed by the gate: brick box with marigold heaps
    a.box(20.5, 1.0, 0.0, 26.0, 2.4, 0.3, s.uv("brick"), s.uv("sand"), rep_w=3)
    for k in range(5):
        a.heap(21.1 + k * 1.1, 1.7, 0.3, 0.55, 0.55, 0.4, s.uv("flowers"), 8, 2)
    # trees: one big rain-tree-like tree inside the loop, four neem-like ones
    _tree(a, 16.5, 15.5, 5.0, 0.5, 7.0, 6.0, s.uv("bark"), s.uv("leaves_big"), (0.5, 0.3))
    for (tx, ty, h, cr, ch) in ((3.0, 8.0, 4.0, 3.0, 4.2), (33.0, 26.0, 4.5, 3.4, 4.5), (9.0, 27.5, 3.8, 2.8, 3.8), (33.5, 11.0, 4.2, 3.2, 4.2)):
        _tree(a, tx, ty, h, 0.25, cr, ch, s.uv("bark"), s.uv("leaves_neem"))
    # bushes along the west wall and round the pond
    for (bxp, byp, br) in ((1.5, 5.0, 1.0), (1.6, 12.0, 1.2), (1.5, 17.0, 0.9), (20.0, 23.5, 1.1), (28.5, 12.5, 1.0), (12.0, 10.0, 1.3), (24.0, 27.5, 1.2), (8.0, 14.0, 0.9)):
        _bush(a, bxp, byp, br, s.uv("leaves_neem"))
    return a
