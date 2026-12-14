"""A granite shore shrine INSPIRED BY the Pallava temples of Mahabalipuram: an estimate of the type
(a stepped pyramidal vimana on a stone platform by the sea), not a replica or survey of the Shore
Temple or any monument. 40 x 36 m of sandy ground: a 16 m square platform 1 m high with steps and
balustrade blocks on its east and west sides, a main vimana (7 m sanctum walls, five tightly
shrinking tiers, each a deep eave slab with a dark underside, a moulded course and a set-back tier
wall carrying corner pavilions and a long central pavilion), a heavy octagonal cupola and a short
bronze-dark spike, a smaller two-tier shrine of the same language behind it, a low compound wall
carrying a row of seated bulls 1.6 m apart, paved approaches from the east and west, a boulder,
fallen blocks and two casuarinas. Stone: dark grey-brown granite with 0.5 m block coursing, salt-pale
weathering above and damp below, fine lichen speckle; relief (pilaster strips, shallow niches) is
painted at low contrast. Origin: the south-west corner; the sea is assumed to the east (+X)."""
from __future__ import annotations

import math

import numpy as np

import proto_lib as L
from proto_lib import Acc, Sheet, CELL, fit, flat, grime_bottom, leaves, load_photo, rect, srgb, tint

NAME = "proto_shore_shrine"
SIZE = (40.0, 36.0)
MX, MY, SX, SY = 23.5, 16.0, 16.0, 16.0   # centres of the main vimana and the small shrine
COLLISIONS = [("COL_platform", 13.0, 8.0, 0.0, 29.0, 24.0, 1.0), ("COL_main", 19.2, 11.7, 1.0, 27.8, 20.3, 20.0),
              ("COL_small", 13.8, 13.8, 1.0, 18.2, 18.2, 10.5), ("COL_wall_s", 9.0, 4.0, 0.0, 33.0, 4.5, 1.9),
              ("COL_wall_n", 9.0, 27.5, 0.0, 33.0, 28.0, 1.9), ("COL_wall_w1", 9.0, 4.0, 0.0, 9.5, 14.0, 1.9),
              ("COL_wall_w2", 9.0, 18.0, 0.0, 9.5, 28.0, 1.9), ("COL_wall_e1", 32.5, 4.0, 0.0, 33.0, 14.0, 1.9),
              ("COL_wall_e2", 32.5, 18.0, 0.0, 33.0, 28.0, 1.9), ("COL_boulder", 33.0, 28.5, 0.0, 39.5, 34.0, 2.4)]

STONE = srgb("#6f6558")
PALE = (0.8, 0.77, 0.7)
DARK = (0.16, 0.14, 0.12)
LICHEN = (0.56, 0.58, 0.4)


def _stone(photo, w, h, scale=0.7, ox=0.0, oy=0.0, bright=1.0):
    g = tint(fit(photo, w, h, scale, ox, oy), STONE, 0.8)
    g[..., :3] = np.clip(g[..., :3] * 1.35 * bright, 0, 1)
    return g


def _coursing(g: np.ndarray, metres_w: float, metres_h: float, seed: int = 1, block=1.0) -> None:
    """Horizontal joints every 0.5 m, staggered vertical joints every `block` m, low contrast."""
    rows = max(1, int(round(metres_h / 0.5)))
    cols = max(1, int(round(metres_w / block)))
    for r in range(1, rows):
        y = r / rows
        rect(g, 0, y - 0.004, 1, y + 0.004, DARK, 0.55)
        rect(g, 0, y + 0.004, 1, y + 0.009, PALE, 0.18)
    for r in range(rows):
        off = 0.5 if r % 2 else 0.0
        for c in range(cols):
            x = ((c + off) / cols) % 1.0
            rect(g, max(0, x - 0.003), r / rows, min(1, x + 0.003), (r + 1) / rows, DARK, 0.5)


def _weather(g: np.ndarray, pale: float = 0.22, damp: float = 0.35, speckle: float = 0.003, seed: int = 2) -> None:
    h, w = g.shape[:2]
    rows = np.arange(h) / h
    k = np.clip(1 - rows / 0.45, 0, 1)[:, None, None] * pale
    g[..., :3] = g[..., :3] * (1 - k) + np.array(PALE) * k
    grime_bottom(g, damp, 0.3)
    rng = np.random.default_rng(seed)
    dots = rng.random((h, w)) < speckle
    g[dots, :3] = np.array(LICHEN, dtype=np.float32) * (0.8 + 0.4 * rng.random((int(dots.sum()), 1)))


def paint(s: Sheet) -> None:
    rock = load_photo("dark_rock_02")
    boulder = load_photo("rock_boulder_dry")
    granite = load_photo("granite_wall")
    sand = load_photo("coast_sand_01")
    bark = load_photo("bark_brown_02")
    # plain granite, 2 x 2 m per repeat
    g = _stone(rock, 2 * CELL, 2 * CELL, 0.7)
    _coursing(g, 2.0, 2.0, 1)
    _weather(g, 0.2, 0.35, 0.003, 3)
    s.put("granite", 0, 0, 2, 2, g)
    # the sanctum wall, 2 m wide x 7 m tall per repeat: plinth mouldings, one pilaster strip, two
    # shallow niches, a capital band; all low contrast
    w, h = 2 * CELL, 4 * CELL
    sc = _stone(rock, w, h, 0.7, 0.3, 0.2)
    _coursing(sc, 2.0, 7.0, 4)
    _weather(sc, 0.16, 0.3, 0.002, 5)
    for (v0, v1, col, a) in ((0.87, 0.89, PALE, 0.3), (0.9, 0.915, DARK, 0.45), (0.93, 0.95, PALE, 0.25), (0.96, 1.0, DARK, 0.3)):
        rect(sc, 0, v0, 1, v1, col, a)
    rect(sc, 0.43, 0.12, 0.57, 0.87, PALE, 0.12)         # pilaster strip
    rect(sc, 0.43, 0.12, 0.437, 0.87, DARK, 0.35)
    rect(sc, 0.563, 0.12, 0.57, 0.87, DARK, 0.35)
    rect(sc, 0.41, 0.09, 0.59, 0.125, PALE, 0.2)         # capital
    rect(sc, 0.0, 0.05, 1.0, 0.085, PALE, 0.12)          # a continuous band under the eave
    for x0 in (0.09, 0.66):                              # shallow niches
        rect(sc, x0, 0.22, x0 + 0.25, 0.84, DARK, 0.22)
        rect(sc, x0 + 0.04, 0.27, x0 + 0.21, 0.82, PALE, 0.08)
        rect(sc, x0 - 0.01, 0.19, x0 + 0.26, 0.225, PALE, 0.15)
    s.put("sanctum", 2, 0, 2, 4, sc)
    # tier wall, 2 x 1 m: two pilaster strips, a shallow niche between
    tw = _stone(rock, 2 * CELL, CELL, 0.5, 0.5, 0.6)
    _coursing(tw, 2.0, 1.0, 6)
    _weather(tw, 0.18, 0.25, 0.002, 7)
    for x0 in (0.18, 0.74):
        rect(tw, x0, 0.08, x0 + 0.08, 0.95, PALE, 0.12)
        rect(tw, x0, 0.08, x0 + 0.006, 0.95, DARK, 0.3)
    rect(tw, 0.38, 0.2, 0.62, 0.92, DARK, 0.2)
    s.put("tierwall", 5, 4, 2, 1, tw)
    # eave slab edge: a light fillet, a dark groove; its underside; a plain moulded course
    es = _stone(rock, 2 * CELL, CELL, 0.5, 0.1, 0.8)
    rect(es, 0, 0.0, 1, 0.3, PALE, 0.2)
    rect(es, 0, 0.55, 1, 0.68, DARK, 0.45)
    rect(es, 0, 0.9, 1, 1.0, DARK, 0.3)
    s.put("eave_side", 4, 0, 2, 1, es)
    eu = flat(CELL, CELL, tuple(c * 0.42 for c in STONE), 0.06, 8)
    s.put("eave_under", 6, 0, 1, 1, eu)
    md = _stone(rock, 2 * CELL, CELL, 0.5, 0.6, 0.1)
    rect(md, 0, 0.08, 1, 0.3, PALE, 0.22)
    rect(md, 0, 0.42, 1, 0.55, DARK, 0.45)
    rect(md, 0, 0.62, 1, 0.82, PALE, 0.14)
    s.put("moulding", 4, 1, 2, 1, md)
    # pavilion faces, cupola ribs, the spike
    pv = _stone(rock, CELL, CELL, 0.4, 0.2, 0.4)
    rect(pv, 0, 0.0, 1, 0.16, PALE, 0.2)
    rect(pv, 0.38, 0.42, 0.62, 0.95, DARK, 0.55)
    rect(pv, 0.1, 0.25, 0.9, 0.3, DARK, 0.25)
    s.put("pavilion", 6, 1, 1, 1, pv)
    cp = _stone(rock, CELL, CELL, 0.4, 0.7, 0.7)
    for k in range(8):
        rect(cp, k / 8, 0, k / 8 + 0.012, 1, DARK, 0.3)
        rect(cp, k / 8 + 0.05, 0, k / 8 + 0.08, 1, PALE, 0.1)
    s.put("cupola", 7, 0, 1, 1, cp)
    fn = flat(CELL, CELL, srgb("#3a2d20"), 0.06, 9)
    rect(fn, 0.4, 0, 0.5, 1, (0.6, 0.45, 0.25), 0.3)
    s.put("finial", 7, 1, 1, 1, fn)
    # paving (lighter slabs), sand, the boulder
    pvg = tint(fit(granite, 2 * CELL, 2 * CELL, 0.8, 0.2, 0.6), srgb("#9d9381"), 0.65)
    pvg[..., :3] = np.clip(pvg[..., :3] * 1.2, 0, 1)
    for k in range(1, 4):
        rect(pvg, k / 4 - 0.003, 0, k / 4 + 0.003, 1, DARK, 0.45)
        rect(pvg, 0, k / 4 - 0.003, 1, k / 4 + 0.003, DARK, 0.45)
    s.put("paving", 0, 2, 2, 2, pvg)
    s.put("sand", 4, 2, 2, 2, tint(fit(sand, 2 * CELL, 2 * CELL, 1.0), srgb("#dcc69b"), 0.4))
    rk = tint(fit(boulder, 2 * CELL, 2 * CELL, 1.0), srgb("#7f7260"), 0.8)
    rk[..., :3] *= 0.7
    s.put("rock", 6, 2, 2, 2, rk)
    # casuarina needles and bark, the doorway, the bulls (darker granite)
    nd = L.clear(2 * CELL, 2 * CELL)
    leaves(nd, 21, ((0.16, 0.22, 0.14), (0.22, 0.3, 0.18), (0.3, 0.36, 0.22), (0.36, 0.4, 0.26)), 260)
    s.put("needles", 0, 4, 2, 2, nd)
    s.put("bark", 2, 4, 1, 1, tint(fit(bark, CELL, CELL, 0.6), srgb("#4e4238"), 0.5))
    door = flat(CELL, CELL, (0.07, 0.06, 0.05), 0.05, 10)
    for k in range(6):
        rect(door, 0.1, 0.1 + k * 0.14, 0.9, 0.12 + k * 0.14, (0.3, 0.26, 0.22), 0.8)
        rect(door, 0.1 + k * 0.14, 0.1, 0.12 + k * 0.14, 0.9, (0.3, 0.26, 0.22), 0.8)
    s.put("door", 3, 4, 1, 1, door)
    bl = _stone(rock, CELL, CELL, 0.4, 0.8, 0.3, bright=0.78)
    _weather(bl, 0.1, 0.2, 0.002, 11)
    s.put("bull", 4, 4, 1, 1, bl)


# ------------------------------------------------------------------ geometry helpers (2 m texel scale)


def _guv(s: Sheet, h: float, name: str = "granite"):
    """The granite UV box for a face `h` metres tall: a 2 m repeat, or the lower part of it."""
    if h >= 1.95:
        return s.uv(name)
    return s.uv(name, 0.0, 1.0 - h / 2.0, 1.0, 1.0)


def _gwalls(a: Acc, s: Sheet, x0, y0, x1, y1, z0, z1, name: str = "granite", rep_h=None):
    """Four outward walls round a rectangle with 2 m texel repeats on every face."""
    h = z1 - z0
    uv = _guv(s, h, name) if rep_h is None else s.uv(name)
    rh = max(1, round(h / 2.0)) if rep_h is None else rep_h
    pts = [(x0, y0), (x1, y0), (x1, y1), (x0, y1)]
    for i in range(4):
        p, q = pts[i], pts[(i + 1) % 4]
        a.wall(p, q, z0, z1, uv, max(1, round(math.dist(p, q) / 2.0)), rh)


def _gbox(a: Acc, s: Sheet, x0, y0, z0, x1, y1, z1, name="granite", top="granite", under=False):
    _gwalls(a, s, x0, y0, x1, y1, z0, z1, name)
    a.floor(x0, y0, x1, y1, z1, s.uv(top), (max(1, round((x1 - x0) / 2)), max(1, round((y1 - y0) / 2))))
    if under:
        a.quad((x0, y1, z0), (x1, y1, z0), (x1, y0, z0), (x0, y0, z0), s.uv("eave_under"))


def _eave(a: Acc, s: Sheet, cx, cy, half_wall, z, thick, proj):
    """A deep eave slab round a tier: moulded edge, granite top, dark underside. Returns its top."""
    h = half_wall + proj
    x0, y0, x1, y1 = cx - h, cy - h, cx + h, cy + h
    pts = [(x0, y0), (x1, y0), (x1, y1), (x0, y1)]
    for i in range(4):
        p, q = pts[i], pts[(i + 1) % 4]
        a.wall(p, q, z, z + thick, s.uv("eave_side"), max(1, round(math.dist(p, q) / 2.0)), 1)
    a.floor(x0, y0, x1, y1, z + thick, s.uv("granite"), (max(1, round(2 * h / 2)), max(1, round(2 * h / 2))))
    a.quad((x0, y1, z), (x1, y1, z), (x1, y0, z), (x0, y0, z), s.uv("eave_under"), (max(1, round(h)), max(1, round(h))))
    return z + thick


def _moulding(a: Acc, s: Sheet, cx, cy, half, z, h):
    x0, y0, x1, y1 = cx - half, cy - half, cx + half, cy + half
    pts = [(x0, y0), (x1, y0), (x1, y1), (x0, y1)]
    for i in range(4):
        p, q = pts[i], pts[(i + 1) % 4]
        a.wall(p, q, z, z + h, s.uv("moulding"), max(1, round(math.dist(p, q) / 2.0)), 1)
    a.floor(x0, y0, x1, y1, z + h, s.uv("granite"), (max(1, round(half)), max(1, round(half))))
    return z + h


def _pavilions(a: Acc, s: Sheet, cx, cy, eave_half, wall_half, z, k, sala_len):
    """Corner pavilions (karnakuta) and a long central one (sala) per side, standing on the eave."""
    pav = s.uv("pavilion")
    gran = s.uv("granite")
    d = eave_half - 0.08                       # outer face of the pavilions
    inner = max(wall_half + 0.05, d - k)       # they lean against the tier wall
    for sx in (-1, 1):
        for sy in (-1, 1):
            x0, x1 = sorted((cx + sx * d, cx + sx * inner))
            y0, y1 = sorted((cy + sy * d, cy + sy * inner))
            a.box(x0, y0, z, x1, y1, z + k * 0.75, pav, gran)
            a.heap((x0 + x1) / 2, (y0 + y1) / 2, z + k * 0.75, (x1 - x0) / 2, (y1 - y0) / 2, k * 0.45, gran, 6, 1)
    hl = sala_len / 2
    for (x0, y0, x1, y1, along) in (
        (cx - hl, cy - d, cx + hl, cy - inner, "x"), (cx - hl, cy + inner, cx + hl, cy + d, "x"),
        (cx - d, cy - hl, cx - inner, cy + hl, "y"), (cx + inner, cy - hl, cx + d, cy + hl, "y"),
    ):
        a.box(x0, y0, z, x1, y1, z + k * 0.7, pav, gran, rep_w=max(1, round(sala_len / 1.2)))
        a.gable(x0 - 0.03, y0 - 0.03, x1 + 0.03, y1 + 0.03, z + k * 0.7, z + k * 1.15, gran, along, (1, 1), ends=True, end_uv=pav)


def _vimana(a: Acc, s: Sheet, cx, cy, base_w, base_h, tiers, z0, griva_r, griva_h, cup_r, cup_h, spike_h):
    """Sanctum storey, then per tier (wall width, wall height, pavilion size, sala length): eave,
    moulded course, set-back wall with pavilions on the eave; neck, octagonal cupola, spike."""
    hw = base_w / 2
    _gwalls(a, s, cx - hw, cy - hw, cx + hw, cy + hw, z0, z0 + base_h, "sanctum", rep_h=1)
    z = z0 + base_h
    proj = 0.65 if base_w > 6 else 0.5
    thick = 0.32 if base_w > 6 else 0.26
    z = _eave(a, s, cx, cy, hw, z, thick, proj)
    eave_half = hw + proj
    z = _moulding(a, s, cx, cy, hw + 0.12, z, 0.3)
    prev_eave = eave_half
    for i, (w, wh, k, sala) in enumerate(tiers):
        h = w / 2
        zt = z
        _gwalls(a, s, cx - h, cy - h, cx + h, cy + h, zt, zt + wh, "tierwall", rep_h=1)
        _pavilions(a, s, cx, cy, prev_eave, h, zt, k, sala)
        z = zt + wh
        z = _eave(a, s, cx, cy, h, z, thick * 0.85, proj * 0.8)
        prev_eave = h + proj * 0.8
        z = _moulding(a, s, cx, cy, h + 0.1, z, 0.22)
    # neck (griva), heavy octagonal cupola, cap, bronze-dark spike
    a.cylinder(cx, cy, z, z + griva_h, griva_r, s.uv("cupola"), 8)
    z += griva_h
    a.cylinder(cx, cy, z, z + cup_h * 0.55, cup_r, s.uv("cupola"), 8, r_top=cup_r * 0.82)
    z += cup_h * 0.55
    a.cylinder(cx, cy, z, z + cup_h * 0.35, cup_r * 0.82, s.uv("cupola"), 8, r_top=cup_r * 0.35)
    z += cup_h * 0.35
    a.cylinder(cx, cy, z, z + cup_h * 0.1, cup_r * 0.35, s.uv("granite"), 8, r_top=cup_r * 0.18)
    z += cup_h * 0.1
    a.cylinder(cx, cy, z, z + spike_h * 0.25, 0.14, s.uv("finial"), 6)
    a.cone(cx, cy, z + spike_h * 0.25, z + spike_h, 0.11, s.uv("finial"), 6)
    return z + spike_h


def _tree(a: Acc, x, y, trunk_h, trunk_r, canopy_r, canopy_h, bark_uv, leaf_uv):
    a.cylinder(x, y, 0.0, trunk_h, trunk_r, bark_uv, 6, top=False, r_top=trunk_r * 0.6)
    zc = trunk_h - canopy_h * 0.3
    for ang in (0.0, math.pi / 3, 2 * math.pi / 3):
        dx, dy = math.cos(ang) * canopy_r, math.sin(ang) * canopy_r
        a.panel((x - dx, y - dy), (x + dx, y + dy), zc, zc + canopy_h, leaf_uv)
        a.panel((x + 0.6 - dx * 0.6, y + 0.4 - dy * 0.6), (x + 0.6 + dx * 0.6, y + 0.4 + dy * 0.6), zc - canopy_h * 0.45, zc + canopy_h * 0.15, leaf_uv)
    for f, rr in ((0.3, 0.6), (0.65, 0.45)):
        z = zc + canopy_h * f
        r = canopy_r * rr
        a.quad((x - r, y - r, z), (x + r, y - r, z), (x + r, y + r, z), (x - r, y + r, z), leaf_uv)
        a.quad((x - r, y + r, z - 0.01), (x + r, y + r, z - 0.01), (x + r, y - r, z - 0.01), (x - r, y - r, z - 0.01), leaf_uv)


def _bull(a: Acc, s: Sheet, x, y, z, along_x: bool):
    """A seated bull: a body block, a hump, a head; slightly darker than the wall."""
    uv = s.uv("bull")
    if along_x:
        a.box(x - 0.42, y - 0.2, z, x + 0.42, y + 0.2, z + 0.3, uv)
        a.heap(x - 0.12, y, z + 0.3, 0.28, 0.19, 0.26, uv, 6, 1)
        a.box(x + 0.26, y - 0.13, z + 0.3, x + 0.52, y + 0.13, z + 0.64, uv)  # head on the body
    else:
        a.box(x - 0.2, y - 0.42, z, x + 0.2, y + 0.42, z + 0.3, uv)
        a.heap(x, y - 0.12, z + 0.3, 0.19, 0.28, 0.26, uv, 6, 1)
        a.box(x - 0.13, y + 0.26, z + 0.3, x + 0.13, y + 0.52, z + 0.64, uv)


def build(s: Sheet, mat) -> Acc:
    a = Acc()
    W, D = SIZE
    sand, paving = s.uv("sand"), s.uv("paving")
    a.floor(0, 0, W, D, 0.02, sand, (8, 7))
    # paved approaches from the east and the west edges to the steps
    a.floor(30.3, 14.6, W, 17.4, 0.05, paving, (3, 1))
    a.floor(0.0, 14.6, 11.7, 17.4, 0.05, paving, (3, 1))
    # the platform, its paved top, steps east and west with balustrade blocks
    px0, py0, px1, py1 = 13.0, 8.0, 29.0, 24.0
    _gwalls(a, s, px0, py0, px1, py1, 0.0, 1.0)
    a.floor(px0, py0, px1, py1, 1.0, paving, (8, 8))
    for side in (1, -1):
        edge = px1 if side > 0 else px0
        for k in range(3):
            d = 0.42 * (k + 1)
            zk = 1.0 - 0.33 * (k + 1) + 0.01
            x0, x1 = sorted((edge, edge + side * d))
            _gbox(a, s, x0, 14.0, 0.0, x1, 18.0, zk, top="paving")
        for by in (13.4, 18.0):
            x0, x1 = sorted((edge - side * 0.1, edge + side * 1.5))
            _gbox(a, s, x0, by, 0.0, x1, by + 0.6, 1.25)
            _gbox(a, s, x0, by, 1.25, x1, by + 0.6, 1.45, top="moulding")
    # main vimana and the small shrine behind it to the west
    _vimana(a, s, MX, MY, 8.6, 7.0, [(6.9, 1.05, 0.8, 2.4), (5.3, 0.95, 0.7, 1.9), (3.9, 0.85, 0.6, 1.4), (2.75, 0.75, 0.5, 1.0), (1.8, 0.65, 0.4, 0.7)],
            1.0, 1.1, 0.8, 1.9, 1.7, 0.9)
    _vimana(a, s, SX, SY, 4.4, 4.0, [(3.3, 0.8, 0.55, 1.3), (2.2, 0.7, 0.45, 0.9)], 1.0, 0.7, 0.55, 1.2, 1.15, 0.6)
    # sanctum doorways: the main one faces the sea (east), the small one west; stone lintels
    a.panel((MX + 4.31, MY - 0.8), (MX + 4.31, MY + 0.8), 1.0, 3.4, s.uv("door"))
    _gbox(a, s, MX + 4.25, MY - 1.15, 3.4, MX + 4.6, MY + 1.15, 3.75, top="moulding")
    a.panel((SX - 2.21, SY + 0.6), (SX - 2.21, SY - 0.6), 1.0, 2.7, s.uv("door"))
    _gbox(a, s, SX - 2.5, SY - 0.9, 2.7, SX - 2.15, SY + 0.9, 3.0, top="moulding")
    # compound wall 1.5 m with a coping and the row of seated bulls, gaps east and west
    wx0, wy0, wx1, wy1 = 9.0, 4.0, 33.0, 28.0
    runs = [((wx0, wy0), (wx1, wy0 + 0.5)), ((wx0, wy1 - 0.5), (wx1, wy1)),
            ((wx0, wy0), (wx0 + 0.5, 14.0)), ((wx0, 18.0), (wx0 + 0.5, wy1)),
            ((wx1 - 0.5, wy0), (wx1, 14.0)), ((wx1 - 0.5, 18.0), (wx1, wy1))]
    for (p, q) in runs:
        _gbox(a, s, p[0], p[1], 0.0, q[0], q[1], 1.5)
        _gbox(a, s, p[0] - 0.06, p[1] - 0.06, 1.5, q[0] + 0.06, q[1] + 0.06, 1.68, top="moulding")
    for bx in np.arange(wx0 + 0.8, wx1 - 0.4, 1.6):
        _bull(a, s, bx, wy0 + 0.25, 1.68, True)
        _bull(a, s, bx, wy1 - 0.25, 1.68, True)
    for by in np.arange(wy0 + 1.6, wy1 - 0.8, 1.6):
        if 13.6 < by < 18.4:
            continue
        _bull(a, s, wx0 + 0.25, by, 1.68, False)
        _bull(a, s, wx1 - 0.25, by, 1.68, False)
    for gy in (13.5, 18.0):   # gate posts east and west
        for gx in (wx0 - 0.1, wx1 - 0.5):
            _gbox(a, s, gx, gy, 0.0, gx + 0.6, gy + 0.5, 2.1, top="moulding")
    # the boulder, fallen blocks, two casuarinas
    a.heap(36.3, 31.2, 0.0, 3.2, 2.6, 2.4, s.uv("rock"), 10, 3)
    for (bx, by, bw, bd, bh) in ((4.0, 8.0, 1.4, 0.8, 0.6), (6.5, 24.0, 0.9, 0.9, 0.5), (35.0, 10.0, 1.8, 0.7, 0.4), (30.5, 2.0, 0.8, 1.2, 0.7)):
        _gbox(a, s, bx, by, 0.0, bx + bw, by + bd, bh)
    _tree(a, 4.0, 30.0, 7.0, 0.22, 2.4, 5.0, s.uv("bark"), s.uv("needles"))
    _tree(a, 37.0, 6.0, 6.2, 0.2, 2.1, 4.6, s.uv("bark"), s.uv("needles"))
    return a
