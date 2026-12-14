"""Marina beach: a corn-roasting stand and a sundal cart among plastic stools, about 10 x 7 m of sand.
A wooden stand with a steel brazier of glowing charcoal and a palm-leaf fan, cobs on the stand and
more hung on a string between two bamboo poles, a push cart with a glass case of murukku and steel
sundal vessels under a bulb, and a cluster of red, green and blue plastic stools as in the night
photographs of the Marina. Estimated look; no real vendor, boards are colour blocks.
Origin: the landward (promenade-side) west corner; the sea is to the north (+Y).

This module also holds the small helpers the other ``place_marina_*`` scripts share (cut-out
painting with polygons and ellipses, oriented beams, horizontal cylinders, both-sided shells,
plastic stools, beach umbrellas): the folder's build script imports every ``place_*.py`` as a
place, so a helper module of its own would need a NAME."""
from __future__ import annotations

import math

import numpy as np
from mathutils import Vector

import proto_lib as L
from proto_lib import Acc, Sheet, CELL, board, disc, fit, flat, load_photo, rect, srgb, streaks, tint

NAME = "proto_marina_corn"
SIZE = (10.0, 7.0)
COLLISIONS = [
    ("COL_stand", 1.0, 2.5, 0.0, 2.4, 3.2, 0.9),
    ("COL_cart", 5.0, 3.0, 0.0, 6.9, 3.9, 1.3),
]

# ------------------------------------------------------------------ shared painting helpers


def poly_mask(h: int, w: int, pts) -> np.ndarray:
    """Pixels inside a polygon given in fractions of the block (x of width, y of height)."""
    ys, xs = np.mgrid[0:h, 0:w]
    X = (xs + 0.5) / w
    Y = (ys + 0.5) / h
    inside = np.zeros((h, w), dtype=bool)
    n = len(pts)
    for i in range(n):
        x1, y1 = pts[i]
        x2, y2 = pts[(i + 1) % n]
        if y1 == y2:
            continue
        cond = (y1 > Y) != (y2 > Y)
        xint = (x2 - x1) * (Y - y1) / (y2 - y1) + x1
        inside ^= cond & (X < xint)
    return inside


def poly(t: np.ndarray, pts, rgb, a: float = 1.0, alpha: float | None = None) -> None:
    m = poly_mask(t.shape[0], t.shape[1], pts)
    col = np.array(rgb, dtype=np.float32)
    t[m, :3] = t[m, :3] * (1 - a) + col * a
    if alpha is not None:
        t[m, 3] = alpha


def ellipse(t: np.ndarray, cx: float, cy: float, rx: float, ry: float, ang: float, rgb, shade: float = 0.0,
            alpha: float | None = None, belly=None) -> None:
    """A rotated ellipse (centre in block fractions, radii in fractions of the width, so round on a
    square block). `shade` darkens one long side and lights the other (a fish's back and belly);
    `belly` paints the lower half of the minor axis in another colour."""
    h, w = t.shape[:2]
    X, Y = cx * w, cy * h
    RX, RY = max(1.0, rx * w), max(1.0, ry * w)
    rr = int(max(RX, RY)) + 2
    x0, x1 = max(0, int(X - rr)), min(w, int(X + rr))
    y0, y1 = max(0, int(Y - rr)), min(h, int(Y + rr))
    if x1 <= x0 or y1 <= y0:
        return
    ys, xs = np.mgrid[y0:y1, x0:x1]
    dx, dy = xs + 0.5 - X, ys + 0.5 - Y
    c, s = math.cos(ang), math.sin(ang)
    u = (dx * c + dy * s) / RX
    v = (-dx * s + dy * c) / RY
    mask = u * u + v * v <= 1.0
    col = np.ones((y1 - y0, x1 - x0, 3), dtype=np.float32) * np.array(rgb, dtype=np.float32)
    if belly is not None:
        col = np.where((v > 0.15)[..., None], np.array(belly, dtype=np.float32), col)
    light = (1.0 - shade * np.clip(-v * 0.6 + 0.2, 0, 1) + shade * 0.4 * np.clip(1 - np.abs(v) * 2.5, 0, 1))[..., None]
    sub = t[y0:y1, x0:x1]
    sub[..., :3] = np.where(mask[..., None], np.clip(col * light, 0, 1), sub[..., :3])
    if alpha is not None:
        sub[..., 3] = np.where(mask, alpha, sub[..., 3])


def stroke(t: np.ndarray, pts, r: float, rgb, alpha: float | None = None, shade: float = 0.0) -> None:
    """A thick line through the points (discs of radius r, a fraction of the width)."""
    h, w = t.shape[:2]
    for (ax, ay), (bx, by) in zip(pts[:-1], pts[1:]):
        steps = max(2, int(math.hypot((bx - ax) * w, (by - ay) * h) / max(1.0, r * w * 0.5)))
        for k in range(steps + 1):
            f = k / steps
            disc(t, ax + (bx - ax) * f, ay + (by - ay) * f, r, rgb, shade, alpha=alpha)


def paint_stool(rgb) -> np.ndarray:
    """A moulded plastic stool's side, wrapped once round it: a solid rim on top, then four legs with
    arched openings between them (cut-outs). The top 18 % is solid and doubles as the seat's colour."""
    t = flat(CELL, CELL, rgb, 0.04, int(rgb[0] * 100 + rgb[1] * 10))
    rect(t, 0, 0, 1, 0.18, tuple(min(1.0, c * 1.12) for c in rgb))
    rect(t, 0, 0.16, 1, 0.2, tuple(c * 0.7 for c in rgb))
    for k in range(4):
        x0 = k * 0.25 + 0.06
        x1 = x0 + 0.13
        poly(t, [(x0, 1.0), (x1, 1.0), (x1, 0.42), ((x0 + x1) / 2, 0.3), (x0, 0.42)], (0, 0, 0), alpha=0.0)
    return t


def put_stools(s: Sheet, cx: int, cy: int) -> None:
    """Three stool colours in three cells in a row from (cx, cy)."""
    for i, (nm, hexa) in enumerate((("stool_red", "#c8261e"), ("stool_green", "#3fae3a"), ("stool_blue", "#2253b8"))):
        s.put(nm, cx + i, cy, 1, 1, paint_stool(srgb(hexa)))


def tarp_block(w: int, h: int, rgb, seed: int) -> np.ndarray:
    """A woven tarpaulin with fold lines and a hem."""
    t = flat(w, h, rgb, 0.05, seed)
    rng = np.random.default_rng(seed)
    for _ in range(6):
        x = rng.random()
        rect(t, x - 0.006, 0, x + 0.006, 1, tuple(min(1, c * 1.25) for c in rgb), 0.7)
    for _ in range(4):
        y = rng.random()
        rect(t, 0, y - 0.006, 1, y + 0.006, tuple(c * 0.8 for c in rgb), 0.6)
    rect(t, 0, 0, 1, 0.04, tuple(c * 0.6 for c in rgb), 0.9)
    return t


def put_basics(s: Sheet, sand_cell=(0, 0), pole_cell=(2, 0), steel_cell=(3, 0)) -> None:
    """Beach sand (2 x 2 cells), a casuarina/bamboo pole and brushed steel (one cell each)."""
    sand = load_photo("coast_sand_01")
    light = tint(fit(sand, 2 * CELL, 2 * CELL, 1.0), srgb("#e6d3aa"), 0.6)
    light[..., :3] = np.clip(light[..., :3] * 1.45, 0, 1)
    s.put("sand", sand_cell[0], sand_cell[1], 2, 2, light)
    bamboo = load_photo("bamboo_wall")
    pole = tint(fit(bamboo, CELL, CELL, 0.35, 0.2), srgb("#b49a6a"), 0.7)
    s.put("pole", pole_cell[0], pole_cell[1], 1, 1, pole)
    metal = load_photo("metal_plate")
    steel = tint(fit(metal, CELL, CELL, 0.5), srgb("#d8dadc"), 0.5)
    steel[..., :3] = np.clip(steel[..., :3] * 1.9, 0, 1)
    s.put("steel", steel_cell[0], steel_cell[1], 1, 1, steel)


# ------------------------------------------------------------------ shared geometry helpers


def beam(a: Acc, p, q, hw: float, uv, ref=(0.0, 0.0, 1.0), hh: float | None = None, caps: bool = True) -> None:
    """A square (or hw x hh) bar from p to q, its sides squared to `ref` (any direction not along it)."""
    P, Q = Vector(p), Vector(q)
    d = Q - P
    if d.length < 1e-6:
        return
    d.normalize()
    r = Vector(ref)
    s = r - d * r.dot(d)
    if s.length < 1e-4:
        s = Vector((1, 0, 0)) - d * d.x
        if s.length < 1e-4:
            s = Vector((0, 1, 0)) - d * d.y
    s.normalize()
    m = d.cross(s).normalized()
    hh = hw if hh is None else hh
    S, M = s * hw, m * hh
    a.quad(P + S - M, P + S + M, Q + S + M, Q + S - M, uv)
    a.quad(P - S + M, P - S - M, Q - S - M, Q - S + M, uv)
    a.quad(P + M - S, Q + M - S, Q + M + S, P + M + S, uv)
    a.quad(P - M - S, P - M + S, Q - M + S, Q - M - S, uv)
    if caps:
        a.quad(Q - S - M, Q + S - M, Q + S + M, Q - S + M, uv)
        a.quad(P - S - M, P - S + M, P + S + M, P + S - M, uv)


def xcyl(a: Acc, x0: float, x1: float, cy: float, cz: float, r: float, uv, n: int = 8, caps: bool = True, cap_uv=None) -> None:
    """A cylinder lying along X (an axle, a hub, a drum on its side)."""
    u0, v0, u1, v1 = uv
    ang = [i / n * math.tau for i in range(n)]
    ring = [(cy + r * math.cos(t), cz + r * math.sin(t)) for t in ang]
    for i in range(n):
        j = (i + 1) % n
        ua, ub = u0 + (u1 - u0) * i / n, u0 + (u1 - u0) * (i + 1) / n
        a.ngon([(x1, ring[i][0], ring[i][1]), (x1, ring[j][0], ring[j][1]), (x0, ring[j][0], ring[j][1]), (x0, ring[i][0], ring[i][1])],
               [(ua, v0), (ub, v0), (ub, v1), (ua, v1)])
    if caps:
        c0, cv0, c1, cv1 = cap_uv or uv
        cuv = [(c0 + (c1 - c0) * (0.5 + 0.5 * math.cos(t)), cv0 + (cv1 - cv0) * (0.5 + 0.5 * math.sin(t))) for t in ang]
        a.ngon([(x1, p[0], p[1]) for p in ring], cuv)
        a.ngon([(x0, p[0], p[1]) for p in reversed(ring)], list(reversed(cuv)))


def shell(a: Acc, cx: float, cy: float, z0: float, z1: float, r0: float, r1: float, uv, n: int = 10, inner_uv=None) -> None:
    """A frustum's side seen from outside and (with `inner_uv`, or the same box) from inside: a
    tub, a canopy, a lamp shade."""
    a.cylinder(cx, cy, z0, z1, r0, uv, n, top=False, r_top=r1)
    iu = inner_uv or uv
    u0, v0, u1, v1 = iu
    ang = [i / n * math.tau for i in range(n)]
    for i in range(n):
        j = (i + 1) % n
        lo_i = (cx + r0 * math.cos(ang[i]), cy + r0 * math.sin(ang[i]), z0)
        lo_j = (cx + r0 * math.cos(ang[j]), cy + r0 * math.sin(ang[j]), z0)
        hi_i = (cx + r1 * math.cos(ang[i]), cy + r1 * math.sin(ang[i]), z1)
        hi_j = (cx + r1 * math.cos(ang[j]), cy + r1 * math.sin(ang[j]), z1)
        ua, ub = u0 + (u1 - u0) * i / n, u0 + (u1 - u0) * (i + 1) / n
        a.ngon([lo_j, lo_i, hi_i, hi_j], [(ub, v0), (ua, v0), (ua, v1), (ub, v1)])


def disc_top(a: Acc, cx: float, cy: float, z: float, r: float, uv, n: int = 10) -> None:
    """A flat round face looking up, the UV box mapped across it."""
    u0, v0, u1, v1 = uv
    ang = [i / n * math.tau for i in range(n)]
    a.ngon([(cx + r * math.cos(t), cy + r * math.sin(t), z) for t in ang],
           [(u0 + (u1 - u0) * (0.5 + 0.5 * math.cos(t)), v0 + (v1 - v0) * (0.5 + 0.5 * math.sin(t))) for t in ang])


def obox(a: Acc, cx: float, cy: float, z0: float, z1: float, hl: float, hw: float, yaw: float, uv, top_uv=None, bottom: bool = False) -> None:
    """A box turned `yaw` about up: `hl` half-length along the yaw direction, `hw` half-width."""
    c, s_ = math.cos(yaw), math.sin(yaw)

    def p(x, y, z):
        return (cx + x * c - y * s_, cy + x * s_ + y * c, z)
    q = [(-hl, -hw), (hl, -hw), (hl, hw), (-hl, hw)]
    for i in range(4):
        (xa, ya), (xb, yb) = q[i], q[(i + 1) % 4]
        a.quad(p(xa, ya, z0), p(xb, yb, z0), p(xb, yb, z1), p(xa, ya, z1), uv)
    t = top_uv or uv
    a.quad(p(-hl, -hw, z1), p(hl, -hw, z1), p(hl, hw, z1), p(-hl, hw, z1), t)
    if bottom:
        a.quad(p(-hl, hw, z0), p(hl, hw, z0), p(hl, -hw, z0), p(-hl, -hw, z0), t)


def stool(a: Acc, s: Sheet, cx: float, cy: float, colour: str, h: float = 0.45) -> None:
    """A moulded plastic stool: a frustum with cut-out legs (seen from both sides) and a flat round
    seat whose top is `h` above the ground."""
    name = f"stool_{colour}"
    side = s.uv(name)
    shell(a, cx, cy, 0.0, h - 0.03, 0.2, 0.155, side, 8)
    a.cylinder(cx, cy, h - 0.03, h, 0.165, s.uv(name, 0, 0, 1, 0.16), 8, top=False)
    disc_top(a, cx, cy, h, 0.165, s.uv(name, 0.05, 0.02, 0.95, 0.14), 8)


def umbrella(a: Acc, x: float, y: float, h: float, r: float, canopy_uv, pole_uv, n: int = 8, drop: float = 0.55) -> None:
    """A beach umbrella: a pole and a shallow cone canopy drawn on both sides (apex at `h`)."""
    a.cylinder(x, y, 0.0, h + 0.12, 0.025, pole_uv, 6)
    shell(a, x, y, h - drop, h, r, 0.04, canopy_uv, n)
    for k in range(n):
        t = (k + 0.5) / n * math.tau
        beam(a, (x, y, h - 0.25), (x + r * 0.55 * math.cos(t), y + r * 0.55 * math.sin(t), h - drop * 0.62), 0.008, pole_uv, caps=False)


def floor_sand(a: Acc, s: Sheet, w: float, d: float) -> None:
    a.floor(0.0, 0.0, w, d, 0.0, s.uv("sand"), (max(1, round(w / 5)), max(1, round(d / 5))))


# ------------------------------------------------------------------ the corn stand


def paint(s: Sheet) -> None:
    put_basics(s)
    put_stools(s, 4, 0)
    planks = load_photo("worn_planks")
    wood = tint(fit(planks, CELL, CELL, 0.5), srgb("#8a6a48"), 0.6)
    s.put("wood", 7, 0, 1, 1, wood)
    # the brazier's charcoal: black lumps glowing orange-red, white ash at the rim
    coal = flat(CELL, CELL, (0.08, 0.06, 0.05), 0.08, 3)
    rng = np.random.default_rng(3)
    for _ in range(120):
        g = rng.random()
        disc(coal, rng.random(), rng.random(), 0.04 + rng.random() * 0.03,
             (0.95, 0.35 + 0.35 * g, 0.05) if g > 0.35 else (0.12, 0.1, 0.09), 0.5)
    disc(coal, 0.5, 0.5, 0.18, (1.0, 0.78, 0.3), 0.3)
    s.put("coal", 0, 2, 1, 1, coal)
    # a sooty steel bucket (the brazier) and a dented black iron grate
    bucket = tint(fit(load_photo("rusty_metal_sheet"), CELL, CELL, 0.5), srgb("#6b6660"), 0.7)
    L.grime_top(bucket, 0.6, 0.4)
    s.put("bucket", 1, 2, 1, 1, bucket)
    # corn: a cob on the stand (kernels in rows, charred spots), and hung cobs with their husk (cut-out)
    cob = flat(CELL, CELL, srgb("#e8c040"), 0.05, 5)
    for j in range(16):
        for i in range(10):
            disc(cob, (i + 0.5 + (j % 2) * 0.5) / 10, (j + 0.5) / 16, 0.04, (0.95, 0.78 + 0.05 * ((i + j) % 2), 0.25), 0.5)
    for _ in range(14):
        disc(cob, rng.random(), rng.random(), 0.04, (0.25, 0.15, 0.06), 0.2)
    s.put("cob", 2, 2, 1, 1, cob)
    hung = L.clear(CELL, CELL)
    rect(hung, 0.48, 0.0, 0.52, 0.12, (0.85, 0.82, 0.75), alpha=1.0)  # the string's knot
    poly(hung, [(0.5, 0.08), (0.2, 0.25), (0.08, 0.5), (0.25, 0.42), (0.38, 0.3)], (0.82, 0.78, 0.5), alpha=1.0)   # husk peeled back
    poly(hung, [(0.5, 0.08), (0.8, 0.25), (0.92, 0.5), (0.75, 0.42), (0.62, 0.3)], (0.76, 0.72, 0.45), alpha=1.0)
    ellipse(hung, 0.5, 0.58, 0.15, 0.38, 0.0, (0.95, 0.78, 0.22), 0.5, alpha=1.0)
    for j in range(10):
        rect(hung, 0.36, 0.25 + j * 0.065, 0.64, 0.255 + j * 0.065, (0.82, 0.62, 0.12), 0.6)
    s.put("hung_cob", 3, 2, 1, 1, hung)
    # a palm-leaf fan (cut-out)
    fan = L.clear(CELL, CELL)
    for k in range(13):
        t = math.pi * (0.1 + 0.8 * k / 12)
        stroke(fan, [(0.5, 0.75), (0.5 - 0.42 * math.cos(t), 0.75 - 0.6 * math.sin(t))], 0.035, (0.72, 0.62, 0.36), alpha=1.0)
    ellipse(fan, 0.5, 0.52, 0.4, 0.25, 0.0, (0.74, 0.64, 0.38), 0.2, alpha=1.0)
    rect(fan, 0.47, 0.7, 0.53, 1.0, (0.45, 0.3, 0.15), alpha=1.0)
    s.put("fan", 4, 2, 1, 1, fan)
    # the sundal cart: a teal body with a bilingual board, a glass case of murukku, steel vessels
    cart = flat(2 * CELL, CELL, srgb("#2a7f9a"), 0.05, 12)
    board(cart, 0.05, 0.1, 0.95, 0.45, srgb("#f4d23c"), srgb("#b3261e"), 3, 51, rows=2)
    rect(cart, 0.0, 0.9, 1, 1, (0.15, 0.15, 0.15))
    streaks(cart, 0.75, 0.3, 0.5, (0.35, 0.2, 0.1), 12, 3)
    s.put("cart", 5, 2, 2, 1, cart)
    case = flat(CELL, CELL, srgb("#dfe6e4"), 0.03, 13)
    for j in range(3):
        for i in range(5):
            ex, ey = 0.12 + i * 0.19, 0.32 + j * 0.22
            disc(case, ex, ey, 0.08, (0.78, 0.55, 0.25), 0.4)       # murukku coils
            disc(case, ex, ey, 0.05, (0.62, 0.42, 0.18), 0.2)
            disc(case, ex, ey, 0.02, (0.85, 0.85, 0.82), 0.0)
    rect(case, 0.0, 0.0, 0.04, 1, (1, 1, 1), 0.6)
    rect(case, 0.0, 0.0, 1, 0.08, (0.85, 0.87, 0.88), 0.8)
    s.put("case", 7, 2, 1, 1, case)
    sundal = flat(CELL, CELL, (0.55, 0.42, 0.18), 0.06, 14)
    for _ in range(500):
        disc(sundal, rng.random(), rng.random(), 0.025, (0.75 + rng.random() * 0.1, 0.62, 0.3), 0.6)  # chickpeas
    for _ in range(40):
        rect(sundal, (x := rng.random()), (y := rng.random()), x + 0.03, y + 0.008, (0.9, 0.9, 0.85), 0.8)  # coconut shavings
    s.put("sundal", 0, 3, 1, 1, sundal)
    wheel = L.clear(CELL, CELL)
    disc(wheel, 0.5, 0.5, 0.48, (0.18, 0.18, 0.18), 0.0, alpha=1.0)
    disc(wheel, 0.5, 0.5, 0.38, (0.0, 0.0, 0.0), 0.0, alpha=0.0)
    for k in range(6):
        t = k / 6 * math.pi
        stroke(wheel, [(0.5 - 0.4 * math.cos(t), 0.5 - 0.4 * math.sin(t)), (0.5 + 0.4 * math.cos(t), 0.5 + 0.4 * math.sin(t))], 0.018, (0.55, 0.55, 0.55), alpha=1.0)
    disc(wheel, 0.5, 0.5, 0.08, (0.4, 0.4, 0.4), 0.3, alpha=1.0)
    s.put("wheel", 1, 3, 1, 1, wheel)
    lamp = flat(CELL, CELL, (1.0, 0.95, 0.78), 0.02, 15)
    disc(lamp, 0.5, 0.5, 0.35, (1.0, 1.0, 0.92), 0.0)
    s.put("lamp", 2, 3, 1, 1, lamp)
    string = flat(CELL, CELL, (0.88, 0.86, 0.8), 0.06, 16)
    s.put("string", 3, 3, 1, 1, string)
    paper = flat(CELL, CELL, (0.86, 0.84, 0.78), 0.04, 17)   # newspaper cones and the stand's cloth
    for j in range(12):
        rect(paper, 0.05, 0.05 + j * 0.08, 0.95, 0.07 + j * 0.08, (0.3, 0.3, 0.3), 0.5)
    s.put("paper", 4, 3, 1, 1, paper)
    s.put("cloth", 5, 3, 1, 1, tarp_block(CELL, CELL, srgb("#b8336a"), 21))


def build(s: Sheet, mat) -> Acc:
    a = Acc()
    floor_sand(a, s, *SIZE)
    wood, pole, steel = s.uv("wood"), s.uv("pole"), s.uv("steel")
    # ---- the corn stand: a slatted wooden table on four splayed legs, braced low
    x0, y0, x1, y1 = 1.0, 2.5, 2.4, 3.2
    a.box(x0, y0, 0.78, x1, y1, 0.83, wood, wood, bottom=True)
    for (lx, ly) in ((x0 + 0.05, y0 + 0.05), (x1 - 0.05, y0 + 0.05), (x0 + 0.05, y1 - 0.05), (x1 - 0.05, y1 - 0.05)):
        a.box(lx - 0.035, ly - 0.035, 0.0, lx + 0.035, ly + 0.035, 0.78, wood, top=False)
    beam(a, (x0 + 0.05, y0 + 0.05, 0.25), (x1 - 0.05, y0 + 0.05, 0.25), 0.025, wood, (0, 0, 1))
    beam(a, (x0 + 0.05, y1 - 0.05, 0.25), (x1 - 0.05, y1 - 0.05, 0.25), 0.025, wood, (0, 0, 1))
    # the brazier: a sooty bucket on a ring, glowing charcoal heaped in it
    bx, by = 1.45, 2.85
    a.cylinder(bx, by, 0.83, 1.12, 0.17, s.uv("bucket"), 10, top=False, r_top=0.22)
    a.heap(bx, by, 1.09, 0.21, 0.21, 0.06, s.uv("coal"), 10, 1)
    beam(a, (bx - 0.24, by, 1.13), (bx + 0.24, by, 1.13), 0.008, steel)   # the grate's two bars
    beam(a, (bx - 0.24, by + 0.08, 1.13), (bx + 0.24, by + 0.08, 1.13), 0.008, steel)
    # cobs roasting on the grate and a few waiting on the stand
    for k in range(3):
        beam(a, (bx - 0.1 + k * 0.08, by - 0.12, 1.16), (bx - 0.07 + k * 0.08, by + 0.12, 1.16), 0.028, s.uv("cob"), (0, 0, 1))
    for k in range(5):
        cx = 1.85 + (k % 3) * 0.12
        cy = 2.65 + (k // 3) * 0.14
        beam(a, (cx, cy, 0.86), (cx + 0.06, cy + 0.2, 0.86), 0.03, s.uv("cob"), (0, 0, 1))
    # the fan leaning on the bucket, a stack of paper cones, a lime half-heap and a salt bowl
    a.panel((1.62, 2.58), (1.86, 2.52), 0.83, 1.15, s.uv("fan"))
    a.cylinder(2.25, 3.05, 0.83, 0.95, 0.05, s.uv("paper"), 6, r_top=0.03)
    a.cylinder(2.25, 2.62, 0.83, 0.88, 0.07, steel, 8)
    # bamboo poles and the hung cobs on a sagging string
    for px in (0.6, 3.1):
        a.cylinder(px, 3.55, 0.0, 2.5, 0.045, pole, 6)
    pts = [(0.6, 3.55, 2.32), (1.85, 3.55, 2.16), (3.1, 3.55, 2.32)]
    for p, q in zip(pts[:-1], pts[1:]):
        beam(a, p, q, 0.006, s.uv("string"), caps=False)
    for k in range(6):
        hx = 0.85 + k * 0.4
        f = (hx - 0.6) / 2.5
        zt = 2.32 - 0.16 * (1 - abs(2 * f - 1))
        a.panel((hx - 0.08, 3.55), (hx + 0.08, 3.55), zt - 0.42, zt, s.uv("hung_cob"))
        a.panel((hx, 3.47), (hx, 3.63), zt - 0.42, zt, s.uv("hung_cob"))
    # a cloth tied behind (the vendor's back screen)
    a.panel((0.6, 3.6), (3.1, 3.6), 0.0, 0.9, s.uv("cloth"), 2, 1)
    # a bulb on a pole over the stand
    a.cylinder(2.55, 2.45, 0.0, 2.3, 0.03, pole, 6)
    beam(a, (2.55, 2.45, 2.25), (2.05, 2.75, 2.25), 0.015, pole)
    a.box(1.98, 2.68, 2.0, 2.12, 2.82, 2.18, s.uv("lamp"))
    # ---- the sundal cart: body on two cycle wheels, a glass case, steel vessels, a lamp
    cx0, cy0 = 5.0, 3.0
    a.box(cx0, cy0, 0.55, cx0 + 1.9, cy0 + 0.9, 1.2, s.uv("cart"), wood, bottom=True)
    a.box(cx0 + 0.1, cy0 + 0.12, 1.2, cx0 + 0.9, cy0 + 0.78, 1.55, s.uv("case"), steel)
    for i, rr in enumerate((0.14, 0.12, 0.12)):
        vx = cx0 + 1.15 + i * 0.25
        a.cylinder(vx, cy0 + 0.45, 1.2, 1.36 + (i % 2) * 0.06, rr, steel, 8, top=False)
        a.heap(vx, cy0 + 0.45, 1.34 + (i % 2) * 0.06, rr * 0.92, rr * 0.92, 0.05, s.uv("sundal"), 8, 1)
    a.cylinder(cx0 + 0.95, cy0 + 0.45, 1.55, 2.25, 0.025, steel, 6)
    a.box(cx0 + 0.82, cy0 + 0.32, 2.12, cx0 + 1.08, cy0 + 0.58, 2.22, s.uv("lamp"))
    for wx in (cx0 + 0.45, cx0 + 1.45):
        a.panel((wx - 0.32, cy0 - 0.06), (wx + 0.32, cy0 - 0.06), 0.0, 0.64, s.uv("wheel"))
        a.panel((wx - 0.32, cy0 + 0.96), (wx + 0.32, cy0 + 0.96), 0.0, 0.64, s.uv("wheel"))
    xcyl(a, cx0 + 0.45 - 0.02, cx0 + 0.45 + 0.02, cy0 - 0.06, 0.32, 0.03, steel, 6)
    beam(a, (cx0 - 0.6, cy0 + 0.25, 0.62), (cx0, cy0 + 0.25, 0.7), 0.025, wood)     # the handles
    beam(a, (cx0 - 0.6, cy0 + 0.65, 0.62), (cx0, cy0 + 0.65, 0.7), 0.025, wood)
    a.box(cx0 + 0.5, cy0 + 0.1, 0.0, cx0 + 0.56, cy0 + 0.16, 0.55, wood, top=False)   # the stand leg
    # ---- plastic stools, red, green and blue, as they are left on the sand round the stalls
    for (sx, sy, c) in STOOLS:
        stool(a, s, sx, sy, c)
    return a


# (x, deep, colour): the stools; `build_kinds.py` seats people on some of them (tops 0.45).
STOOLS = [(1.2, 1.3, "red"), (1.9, 1.15, "green"), (2.7, 1.45, "blue"), (3.6, 1.0, "red"), (3.3, 2.2, "green"),
          (4.6, 1.6, "blue"), (5.5, 1.2, "red"), (6.4, 1.5, "green"), (7.3, 1.2, "blue"), (7.6, 2.3, "red"),
          (8.4, 1.6, "green"), (8.9, 2.6, "blue"), (4.2, 2.6, "red")]
