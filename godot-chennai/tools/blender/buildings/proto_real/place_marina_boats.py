"""Marina beach: a fishing landing on the sand, about 16 x 10 m. Two fibreglass boats drawn up
bow to the sea (painted red below, white sides, blue and green bands at the gunwale, a blank pale
strip where the registration is painted, an old tyre capping the tall stem), a kattumaram of five
lashed logs with an upturned prow, heaps of green and orange nylon net with floats, oars, cane
baskets and fish crates, and a small open net-mending shed of palm thatch on casuarina poles with a
bench. Estimated look; no real boat or registration. Origin: the landward west corner; the sea is
to the north (+Y)."""
from __future__ import annotations

import math

import numpy as np

import proto_lib as L
from proto_lib import Acc, Sheet, CELL, crate, disc, fit, flat, load_photo, rect, srgb, streaks, tint
from place_marina_corn import beam, disc_top, ellipse, floor_sand, poly, put_basics, stroke

NAME = "proto_marina_boats"
SIZE = (16.0, 10.0)
BENCH_TOP = 0.42
SHED = (11.0, 1.4, 14.6, 4.4)    # the net shed's poles: x0, y0, x1, y1
COLLISIONS = [
    ("COL_boat_1", 2.2, 1.4, 0.0, 3.8, 9.0, 1.0),
    ("COL_boat_2", 5.4, 1.8, 0.0, 7.0, 9.4, 1.0),
    ("COL_raft", 8.6, 2.2, 0.0, 9.6, 8.4, 0.3),
    ("COL_bench", 11.6, 3.5, 0.0, 14.0, 3.9, BENCH_TOP),
]

# Hull stations from the stern (f = 0) to the bow (f = 1): half-beam, keel height, gunwale height.
HULL = [(0.0, 0.62, 0.30, 1.05), (0.08, 0.72, 0.12, 1.0), (0.25, 0.8, 0.04, 0.95), (0.5, 0.8, 0.02, 0.95),
        (0.7, 0.72, 0.06, 1.0), (0.85, 0.5, 0.22, 1.15), (0.94, 0.26, 0.55, 1.4), (1.0, 0.04, 1.05, 1.75)]


def paint_hull(bottom, side, band1, band2, seed: int) -> np.ndarray:
    """A hull side, u along the boat (stern 0 to bow 1), v from the gunwale (0) to the keel (1)."""
    t = flat(2 * CELL, CELL, side, 0.05, seed)
    rect(t, 0, 0, 1, 0.08, band1)
    rect(t, 0, 0.08, 1, 0.16, band2)
    rect(t, 0, 0.16, 1, 0.19, (0.15, 0.15, 0.15), 0.6)
    rect(t, 0, 0.62, 1, 1, bottom)
    rect(t, 0, 0.6, 1, 0.63, tuple(c * 0.6 for c in bottom))
    rect(t, 0.58, 0.32, 0.82, 0.44, (0.93, 0.86, 0.45))       # the registration strip, left blank
    rng = np.random.default_rng(seed)
    for _ in range(60):                                       # chipped paint and scrapes
        x, y = rng.random(), rng.random()
        rect(t, x, y, x + rng.random() * 0.06, y + 0.01, (0.55, 0.5, 0.45), 0.6)
    streaks(t, 0.3, 0.5, 0.6, (0.4, 0.25, 0.15), seed, 6)
    L.grime_bottom(t, 0.35, 0.3)
    return t


def paint(s: Sheet) -> None:
    put_basics(s)
    s.put("hull_1", 4, 0, 2, 1, paint_hull(srgb("#b4442a"), srgb("#ece6d6"), srgb("#2f6fd0"), srgb("#2e7a4a"), 3))
    s.put("hull_2", 6, 0, 2, 1, paint_hull(srgb("#2e5a9a"), srgb("#e8e2cf"), srgb("#c8281e"), srgb("#e0b030"), 4))
    inside = tint(fit(load_photo("dirty_concrete"), CELL, CELL, 0.5), srgb("#9fb4bd"), 0.6)
    s.put("hull_in", 4, 1, 1, 1, inside)
    s.put("wood", 5, 1, 1, 1, tint(fit(load_photo("worn_planks"), CELL, CELL, 0.5), srgb("#8a6a48"), 0.6))
    logs = tint(fit(load_photo("bark_brown_02"), CELL, CELL, 0.4), srgb("#a8957a"), 0.75)
    logs[..., :3] = np.clip(logs[..., :3] * 1.35, 0, 1)
    for k in range(6):
        rect(logs, 0, k / 6, 1, k / 6 + 0.01, (0.35, 0.3, 0.25), 0.5)  # weathered grain
    s.put("log", 6, 1, 1, 1, logs)
    s.put("rope", 7, 1, 1, 1, tint(fit(load_photo("hessian_380"), CELL, CELL, 0.3), srgb("#a8a878"), 0.6))
    tyre = flat(CELL, CELL, (0.08, 0.08, 0.08), 0.06, 5)
    for k in range(12):
        rect(tyre, k / 12, 0, k / 12 + 0.04, 1, (0.14, 0.14, 0.14))   # tread blocks
    s.put("tyre", 0, 2, 1, 1, tyre)
    top = flat(CELL, CELL, (0.1, 0.1, 0.1), 0.05, 6)
    disc(top, 0.5, 0.5, 0.48, (0.13, 0.13, 0.13), 0.1)
    disc(top, 0.5, 0.5, 0.25, (0.35, 0.3, 0.25), 0.2)                 # the hole, sand inside
    s.put("tyre_top", 1, 2, 1, 1, top)
    rng = np.random.default_rng(7)
    for k, (nm, base) in enumerate((("net_green", (0.22, 0.45, 0.38)), ("net_orange", (0.85, 0.45, 0.12)))):
        net = flat(CELL, CELL, tuple(c * 0.55 for c in base), 0.05, 8 + k)
        for _ in range(260):
            x, y = rng.random(), rng.random()
            stroke(net, [(x, y), (x + (rng.random() - 0.5) * 0.15, y + (rng.random() - 0.5) * 0.15)], 0.006, base)
        for _ in range(9):
            disc(net, rng.random(), rng.random(), 0.04, (0.95, 0.95, 0.92) if k else (0.95, 0.6, 0.1), 0.4)   # floats
        s.put(nm, 2 + k, 2, 1, 1, net)
    s.put("basket", 4, 2, 1, 1, tint(fit(load_photo("bamboo_wall"), CELL, CELL, 0.6), srgb("#c9a368"), 0.6))
    cr = flat(CELL, CELL, (0, 0, 0))
    crate(cr, srgb("#2f6fd0"))
    s.put("crate", 5, 2, 1, 1, cr)
    thatch = tint(fit(load_photo("thatch_roof_angled"), 2 * CELL, CELL, 0.6), srgb("#a88f5a"), 0.5)
    s.put("thatch", 6, 2, 2, 1, thatch)
    s.put("casuarina", 0, 3, 1, 1, tint(fit(load_photo("palm_bark"), CELL, CELL, 0.5), srgb("#9c8465"), 0.7))
    oar = flat(CELL, CELL, srgb("#a07a50"), 0.05, 10)
    rect(oar, 0, 0, 1, 0.3, srgb("#2f6fd0"))
    s.put("oar", 1, 3, 1, 1, oar)
    s.put("sand_wet", 2, 3, 2, 1, tint(fit(load_photo("coast_sand_01"), 2 * CELL, CELL, 0.6, 0.3), srgb("#b8a27a"), 0.6))
    s.put("dark", 4, 3, 1, 1, flat(CELL, CELL, (0.14, 0.14, 0.15), 0.06, 11))


def hull(a: Acc, s: Sheet, xc: float, y0: float, length: float, paint_name: str, lean: float = 0.0) -> None:
    """A fibreglass boat lying on the sand along +Y (stern at y0): its sides lofted through the
    stations of HULL, painted outside and pale inside, a rub rail, three thwarts, a transom, the
    stem post with a tyre on it."""
    out = s.uv(paint_name)
    u0, v0, u1, v1 = out
    iu = s.uv("hull_in")
    secs = []
    for (f, b, zk, zg) in HULL:
        y = y0 + f * length
        zc = zk + 0.22 * (zg - zk)
        pts = [(-b, zg), (-0.86 * b, zc), (0.0, zk), (0.86 * b, zc), (b, zg)]
        secs.append([(xc + px + lean * (pz - 0.5), y, pz) for (px, pz) in pts])
    vs = [0.0, 0.62, 1.0, 0.62, 0.0]     # paint height per profile point (gunwale 0, keel 1)
    for i in range(len(secs) - 1):
        fa, fb = HULL[i][0], HULL[i + 1][0]
        ua, ub = u0 + (u1 - u0) * fa, u0 + (u1 - u0) * fb
        for k in range(4):
            p, q = secs[i], secs[i + 1]
            va = v1 - (v1 - v0) * vs[k]
            vb = v1 - (v1 - v0) * vs[k + 1]
            # outside (normal away from the centre line) and inside
            a.ngon([p[k], q[k], q[k + 1], p[k + 1]], [(ua, va), (ub, va), (ub, vb), (ua, vb)])
            a.ngon([p[k + 1], q[k + 1], q[k], p[k]], [(iu[0], iu[1]), (iu[2], iu[1]), (iu[2], iu[3]), (iu[0], iu[3])])
    # the transom, both faces
    st = secs[0]
    tuv = [(u0 + 0.01, v1 - (v1 - v0) * vv) for vv in vs]
    a.ngon(list(reversed(st)), list(reversed(tuv)))
    a.ngon(list(st), [(iu[0], iu[1]), (iu[2], iu[1]), (iu[2], iu[3]), (iu[0], iu[3]), (iu[0], iu[1])])
    # rub rails along both gunwales
    wood = s.uv("wood")
    for side in (0, 4):
        for i in range(len(secs) - 1):
            beam(a, secs[i][side], secs[i + 1][side], 0.04, s.uv(paint_name, 0, 0, 1, 0.08), (0, 0, 1), caps=(i == 0))
    # thwarts across the hull
    for f in (0.3, 0.5, 0.68):
        y = y0 + f * length
        b = 0.78 if f < 0.65 else 0.72
        a.box(xc - b + 0.06, y - 0.1, 0.72, xc + b - 0.06, y + 0.1, 0.77, wood)
    # the stem post and the tyre on it
    bx, by = xc + lean * 1.25, y0 + length
    beam(a, (bx, by - 0.02, 1.6), (bx, by + 0.08, 2.0), 0.06, s.uv(paint_name, 0.9, 0, 1, 0.1), (1, 0, 0))
    a.cylinder(bx, by - 0.12, 1.86, 2.0, 0.24, s.uv("tyre"), 10, top=False)
    disc_top(a, bx, by - 0.12, 2.0, 0.24, s.uv("tyre_top"), 10)
    # a short post at the stern for the outboard's clamp
    a.box(xc - 0.18, y0 - 0.06, 0.95, xc + 0.18, y0 + 0.06, 1.12, wood)


def kattumaram(a: Acc, s: Sheet, xc: float, y0: float) -> None:
    """Five hewn logs lashed side by side, the middle three running up into a prow; three rope
    lashings, a loose coil of rope."""
    log, rope = s.uv("log"), s.uv("rope")
    for k, dx in enumerate((-0.4, -0.2, 0.0, 0.2, 0.4)):
        outer = abs(dx) > 0.3
        L_ = 5.3 if outer else 6.0
        pts = [(xc + dx, y0, 0.13), (xc + dx, y0 + 2.5, 0.12), (xc + dx * 0.95, y0 + 4.5, 0.13)]
        if outer:
            pts.append((xc + dx * 0.8, y0 + L_, 0.2))
        else:
            pts += [(xc + dx * 0.7, y0 + 5.3, 0.22), (xc + dx * 0.35, y0 + L_, 0.62 - abs(dx))]
        for p, q in zip(pts[:-1], pts[1:]):
            beam(a, p, q, 0.105, log, (0, 0, 1), hh=0.11, caps=True)
    for yy in (0.6, 2.8, 4.8):
        y = y0 + yy
        beam(a, (xc - 0.52, y, 0.02), (xc - 0.52, y, 0.26), 0.02, rope, (0, 1, 0))
        beam(a, (xc + 0.52, y, 0.02), (xc + 0.52, y, 0.26), 0.02, rope, (0, 1, 0))
        beam(a, (xc - 0.52, y, 0.26), (xc + 0.52, y, 0.26), 0.02, rope, (0, 1, 0))
    for k in range(10):
        t0, t1 = k / 10 * math.tau, (k + 1) / 10 * math.tau
        beam(a, (xc + 0.75 + 0.25 * math.cos(t0), y0 + 1.6 + 0.25 * math.sin(t0), 0.03),
             (xc + 0.75 + 0.25 * math.cos(t1), y0 + 1.6 + 0.25 * math.sin(t1), 0.03), 0.02, rope, (0, 0, 1), caps=False)


def build(s: Sheet, mat) -> Acc:
    a = Acc()
    floor_sand(a, s, *SIZE)
    a.floor(0.5, 6.5, 15.5, 10.0, 0.01, s.uv("sand_wet"), (5, 1))     # the damp sand towards the water
    hull(a, s, 3.0, 1.5, 7.4, "hull_1", 0.04)
    hull(a, s, 6.2, 1.9, 7.4, "hull_2", -0.05)
    kattumaram(a, s, 9.1, 2.3)
    # nets heaped on the sand with floats, a second smaller orange heap
    a.heap(12.0, 7.3, 0.0, 1.4, 1.0, 0.45, s.uv("net_green"), 12, 2)
    a.heap(13.9, 8.4, 0.0, 0.9, 0.7, 0.35, s.uv("net_orange"), 10, 2)
    a.heap(4.6, 0.75, 0.0, 0.6, 0.45, 0.25, s.uv("net_green"), 8, 1)
    # oars on the sand and leaning on a boat
    beam(a, (7.6, 1.2, 0.04), (8.1, 4.2, 0.04), 0.03, s.uv("oar"), (0, 0, 1), hh=0.02)
    beam(a, (7.9, 1.0, 0.04), (8.5, 3.9, 0.04), 0.03, s.uv("oar"), (0, 0, 1), hh=0.02)
    beam(a, (4.1, 3.3, 0.02), (3.78, 5.6, 0.98), 0.03, s.uv("oar"), (1, 0, 0), hh=0.02)
    # baskets and fish crates by the boats
    for (bx, by) in ((1.2, 2.2), (1.4, 3.0), (10.4, 6.2)):
        a.cylinder(bx, by, 0.0, 0.36, 0.28, s.uv("basket"), 8, top=False, r_top=0.33)
        disc_top(a, bx, by, 0.3, 0.3, s.uv("dark"), 8)
    for k in range(2):
        a.box(10.2 + k * 0.6, 4.9, 0.0, 10.75 + k * 0.6, 5.3, 0.32, s.uv("crate"))
    a.box(10.5, 4.95, 0.32, 11.05, 5.35, 0.64, s.uv("crate"))
    # the net-mending shed: four casuarina poles, a thatched gable roof, a bench
    x0, y0, x1, y1 = SHED
    cas, thatch = s.uv("casuarina"), s.uv("thatch")
    for (px, py) in ((x0, y0), (x1, y0), (x0, y1), (x1, y1)):
        a.cylinder(px, py, 0.0, 2.25, 0.07, cas, 6)
    for py in (y0, y1):
        beam(a, (x0 - 0.1, py, 2.2), (x1 + 0.1, py, 2.2), 0.05, cas, (0, 0, 1))
    a.cylinder((x0 + x1) / 2, (y0 + y1) / 2, 0.0, 2.95, 0.06, cas, 6)
    a.gable(x0 - 0.45, y0 - 0.5, x1 + 0.45, y1 + 0.5, 2.15, 2.95, thatch, "x", (2, 1), ends=True, under=True)
    a.box(11.6, 3.5, BENCH_TOP - 0.06, 14.0, 3.9, BENCH_TOP, s.uv("wood"))
    for bx in (11.75, 13.85):
        a.box(bx - 0.1, 3.55, 0.0, bx + 0.1, 3.85, BENCH_TOP - 0.06, s.uv("wood"))
    # a net spread over a line under the shed being mended, its end on the sand
    a.heap(14.0, 2.0, 0.0, 0.5, 0.45, 0.2, s.uv("net_orange"), 8, 1)
    return a
