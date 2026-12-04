"""Kurinji Hill layout (G-890): the ghat road's centre line, its heights and widths, and the hill's
terrain heights, in the hill's local metres (+X east, +Z south, +Y up, origin at the hill's centre on
the ground). Pure numpy/scipy, so `test_hill_layout.py` checks it without Blender; `build_hill.py`
turns it into meshes.

The road climbs the hill's south face in 15 legs joined by 14 hairpin bends, the way the Kolli Hills
ghat road climbs its escarpment: straights at 8 %, hairpins flatter (4.5 %) and widened so a bus can
turn, a level stretch at the foot where it leaves the Medavakkam-Mambakkam road and a level pad at the
top (the view point). The hill is invented; its ridges and gullies come from real SRTM heights of
the Kolli Hills' south face (`reference/kolli_south_face.json`), scaled down.
"""
from __future__ import annotations

import json
import math
import os
from dataclasses import dataclass, field

import numpy as np
from scipy.ndimage import gaussian_filter, map_coordinates
from scipy.spatial import cKDTree

HERE = os.path.dirname(os.path.abspath(__file__))

# Placement: world metres (TD-2: +X east, -Z north) of the local origin, and the area the hill
# may cover (all OSM forest, no buildings or roads inside: chunks 87..92 x 342..348).
WORLD_ORIGIN = (-5945.0, 28950.0)
HALF = (615.0, 570.0)  # half sizes in x and z
# Where the foot road leaves the mapped primary road (world -5268, 29400), local.
JUNCTION = (677.0, 450.0)

HAIRPINS = 14
LEG_SPAN = 240.0  # x distance between hairpin centres
LEG_STEP = 32.0  # z distance (uphill, -z) between consecutive hairpins
FIRST_Z = 400.0  # z of the first hairpin centre
HAIRPIN_R = 15.0  # centre-line radius
SUMMIT = (-60.0, -60.0)
SUMMIT_PAD_R = 17.0

GRADE_STRAIGHT = 0.08
GRADE_HAIRPIN = 0.045
LEVEL_FOOT = 230.0  # metres of level road from the junction (the plain)
LEVEL_TOP = 30.0
LANE = 3.5
HALF_WIDTH = 4.25  # two lanes and shoulders
HAIRPIN_WIDEN = 1.75  # extra half width round a hairpin

STEP = 1.0  # centre-line sampling, metres
GRID = 3.0  # terrain grid spacing, metres
CUT_SLOPE = 1.6  # rise per metre of a laterite cut above the road
FILL_SLOPE = 1.15  # fall per metre of a fill bank below the road
# The cut starts this far beyond the road's edge (a drain and shoulder): far enough that no terrain
# triangle reaching over the road's edge (a 3 m cell's diagonal is 4.24 m) can rise above the road.
SHOULDER = 4.8
# Terrain under the road stands this far below it, so the two never fight for the same pixels far
# off (the road's skirts hide the step at its edges).
ROAD_SINK = 0.6


# Thendral Falls (G-894): beside hairpin 6, on the open face east of the bends. A paved bay leaves the
# hairpin's outer edge; beyond it a pool under a rock cliff, the water dropping from the cliff's lip,
# a stream above it coming down the gully and the overflow running on down the slope. Like the
# roadside falls of the Kolli Hills' ghat road (Agaya Gangai is the famous one there).
FALLS_HAIRPIN = 6
FALLS_POOL = (184.0, 244.0)  # pool centre, local x z
FALLS_POOL_R = (11.0, 8.0)  # pool radii in x and z
FALLS_DROP = 15.0  # cliff lip above the pool's water
FALLS_BAY_END = 166.0  # the paved bay runs from the hairpin's edge to this x
FALLS_BAY_Z = (235.0, 253.0)
FALLS_CLIFF_ARC = (200.0, 340.0)  # degrees round the pool (0 east, 90 south): the north side
FALLS_LEAN = 0.18  # the cliff leans back this far per metre of height


@dataclass
class Falls:
    water_y: float  # the pool's surface
    floor_y: float  # the bay's paving
    pool: tuple  # (x, z, rx, rz)
    lip: tuple  # (x, y, z): where the water leaves the cliff
    cliff: np.ndarray  # (k, 2): the cliff's foot line, west to east round the pool's north side
    stream_up: np.ndarray  # (k, 3): the stream above the lip, lip first
    stream_down: np.ndarray  # (k, 3): the overflow below the pool, pool first
    relax: tuple  # (x, y, z): the flat rock by the pool where a visitor sits
    mouth: tuple  # (x0, z0, x1, z1): the bay's mouth on the hairpin (no rail there)


def falls_layout(road: "Road") -> Falls:
    h = road.hairpins[FALLS_HAIRPIN - 1]
    floor = float(h["y"]) - 0.02
    water = floor - 0.5
    px, pz = FALLS_POOL
    rx, rz = FALLS_POOL_R
    # The cliff: round the pool's north side, a little out from the water, leaning back as it rises;
    # the lip is at its top, so the water falls clear in front of the rock into the pool's north end.
    ang = np.linspace(math.radians(FALLS_CLIFF_ARC[0]), math.radians(FALLS_CLIFF_ARC[1]), 15)
    cliff = np.stack([px + np.cos(ang) * (rx + 1.5), pz + np.sin(ang) * (rz + 1.5)], 1)
    lip = (px + 1.0, water + FALLS_DROP, pz - rz - 1.5 - FALLS_LEAN * (FALLS_DROP + 1.2))
    up = [(lip[0], lip[1], lip[2])]
    for k in range(1, 9):
        up.append((lip[0] + 1.5 * math.sin(k * 0.9), lip[1] + 2.2 * k, lip[2] - 3.5 * k))
    down = [(px - 2.0, water, pz + rz)]
    for k in range(1, 13):
        down.append((px - 2.0 + 3.0 * math.sin(k * 0.7), water - 1.9 * k, pz + rz + 3.5 * k))
    relax = (px - rx + 1.0, water + 0.6, pz + 3.0)
    hx, hz = h["centre"]
    edge = hx + HAIRPIN_R + HALF_WIDTH + HAIRPIN_WIDEN
    return Falls(water, floor, (px, pz, rx, rz), lip, cliff, np.array(up), np.array(down), relax,
                 (edge - 6.0, FALLS_BAY_Z[0], FALLS_BAY_END + 2.0, FALLS_BAY_Z[1]))


def falls_mask(X: np.ndarray, Z: np.ndarray, f: Falls) -> np.ndarray:
    """Where the falls' bay, pool and cliff stand (no trees, no rocks)."""
    px, pz, rx, rz = f.pool
    pool = ((X - px) / (rx + 6)) ** 2 + ((Z - pz) / (rz + 6)) ** 2 < 1
    bay = (X > f.mouth[0]) & (X < FALLS_BAY_END + 4) & (Z > FALLS_BAY_Z[0] - 3) & (Z < FALLS_BAY_Z[1] + 3)
    behind = (np.abs(X - px) < rx + 6) & (Z < pz) & (Z > pz - rz - 14)
    return pool | bay | behind


def carve_falls(X: np.ndarray, Z: np.ndarray, Y: np.ndarray, f: Falls) -> np.ndarray:
    """The bay flat at its paving, the pool's basin, the cliff's top behind it and the stream's bed."""
    px, pz, rx, rz = f.pool
    Y = Y.copy()
    # Behind the cliff (only within its arc): a shelf at the lip's height 6 m deep, then back to the
    # slope over 18 m. Inside the foot line, between the rock and the water, a strip at the shore.
    e = np.hypot((X - px) / (rx + 1.5), (Z - pz) / (rz + 1.5))
    ang = np.degrees(np.arctan2(Z - pz, X - px)) % 360.0
    arc = (ang > FALLS_CLIFF_ARC[0] - 6) & (ang < FALLS_CLIFF_ARC[1] + 6)
    out = (e - 1.0) * (rz + 1.5) - FALLS_LEAN * (f.lip[1] - f.water_y)  # metres beyond the cliff's top edge
    over = np.clip((out - 6.0) / 18.0, 0, 1)
    top = f.lip[1] - 0.3
    Y = np.where(arc & (e > 1.0) & (out >= 0.0) & (out < 24.0), np.maximum(Y, top * (1 - over) + Y * over), Y)
    # Under the leaning face the ground stays low, so every terrain triangle there is behind the rock.
    Y = np.where(arc & (e > 1.0) & (out < 0.0), f.water_y - 0.6, Y)
    # The pool's floor and the ground round it (the cliff mesh covers the step behind).
    basin = ((X - px) / rx) ** 2 + ((Z - pz) / rz) ** 2
    ring = np.clip((np.sqrt(basin) - 1.0) / 0.35, 0, 1)
    shore = f.water_y + 0.35
    inner = basin < 1.0
    Y = np.where(inner, f.water_y - 1.1 * (1 - basin) - 0.2, Y)
    near = (~inner) & (np.sqrt(basin) < 1.35)
    Y = np.where(near & ~(arc & (e <= 1.0)), shore * (1 - ring) + np.minimum(Y, shore + 1.5) * ring, Y)
    Y = np.where((~inner) & arc & (e <= 1.0), shore, Y)
    # The bay: flat at the paving, sunk under it (its own mesh is the surface).
    bay = (X > f.mouth[0]) & (X < FALLS_BAY_END + 2) & (Z > FALLS_BAY_Z[0]) & (Z < FALLS_BAY_Z[1])
    Y = np.where(bay, f.floor_y - ROAD_SINK, Y)
    # Between the bay and the pool: ground falling gently to the water's edge.
    gap = (X >= FALLS_BAY_END + 2) & (X < px - rx) & (Z > FALLS_BAY_Z[0] - 2) & (Z < FALLS_BAY_Z[1] + 2)
    t = np.clip((X - FALLS_BAY_END - 2) / max(1.0, px - rx - FALLS_BAY_END - 2), 0, 1)
    Y = np.where(gap & ~inner, (f.floor_y - 0.1) * (1 - t) + shore * t, Y)
    # The stream beds: a shallow channel under each ribbon of water.
    for line in (f.stream_up, f.stream_down):
        for a, b in zip(line[:-1], line[1:]):
            ab = np.array([b[0] - a[0], b[2] - a[2]])
            L2 = float(ab @ ab)
            u = np.clip(((X - a[0]) * ab[0] + (Z - a[2]) * ab[1]) / L2, 0, 1)
            d = np.hypot(X - (a[0] + ab[0] * u), Z - (a[2] + ab[1] * u))
            bed = a[1] + (b[1] - a[1]) * u - 0.35
            Y = np.where(d < 2.2, np.minimum(Y, bed + d * 0.25), Y)
    return Y


@dataclass
class Road:
    xz: np.ndarray  # (n, 2)
    y: np.ndarray  # (n,)
    s: np.ndarray  # distance along, metres
    hw: np.ndarray  # half width
    hairpin: np.ndarray  # hairpin number 1..14 on a bend, 0 elsewhere
    turn: np.ndarray  # +1 / -1 on a bend (sign of the turn), 0 elsewhere
    heading: np.ndarray  # (n, 2) unit direction
    hairpins: list = field(default_factory=list)  # dicts: number, centre, s_mid, turn


def _normal(u: np.ndarray) -> np.ndarray:
    # The left-hand normal in the (x, z) plane with cross(u, n) > 0 (cross = ux*nz - uz*nx).
    return np.array([-u[1], u[0]])


def _tangent(a: np.ndarray, ra: float, sa: int, b: np.ndarray, rb: float, sb: int) -> tuple[np.ndarray, np.ndarray, np.ndarray]:
    """The straight that leaves circle a (radius ra, turning sa) and meets circle b. Returns the two
    tangent points and the direction."""
    d = b - a
    k = sb * rb - sa * ra
    length = math.sqrt(max(1e-9, d @ d - k * k))
    theta = math.atan2(d[1], d[0]) - math.atan2(k, length)
    u = np.array([math.cos(theta), math.sin(theta)])
    n = _normal(u)
    return a - sa * ra * n, b - sb * rb * n, u


def _arc(c: np.ndarray, r: float, s: int, p0: np.ndarray, p1: np.ndarray) -> np.ndarray:
    a0 = math.atan2(p0[1] - c[1], p0[0] - c[0])
    a1 = math.atan2(p1[1] - c[1], p1[0] - c[0])
    sweep = a1 - a0
    if s > 0:
        while sweep <= 0:
            sweep += 2 * math.pi
    else:
        while sweep >= 0:
            sweep -= 2 * math.pi
    n = max(2, int(abs(sweep) * r / STEP) + 1)
    t = np.linspace(0, 1, n)
    ang = a0 + sweep * t
    return np.stack([c[0] + r * np.cos(ang), c[1] + r * np.sin(ang)], 1)


def _line(p0: np.ndarray, p1: np.ndarray) -> np.ndarray:
    n = max(2, int(np.linalg.norm(p1 - p0) / STEP) + 1)
    t = np.linspace(0, 1, n)[:, None]
    return p0 + (p1 - p0) * t


def hairpin_centres() -> list[tuple[np.ndarray, int]]:
    out = []
    for i in range(1, HAIRPINS + 1):
        west = i % 2 == 1
        x = -LEG_SPAN / 2 if west else LEG_SPAN / 2
        z = FIRST_Z - (i - 1) * LEG_STEP
        # Heading west then east round a west bend turns +1 in this frame (see `_normal`).
        out.append((np.array([x, z]), 1 if west else -1))
    return out


def build_road() -> Road:
    centres = hairpin_centres()
    pieces: list[np.ndarray] = []
    flags: list[np.ndarray] = []
    turns: list[np.ndarray] = []
    junction = np.array(JUNCTION)
    summit = np.array(SUMMIT)
    prev_pt, prev_c, prev_r, prev_s = junction, junction, 0.0, 0
    hairpins = []
    for i, (c, s) in enumerate(centres):
        p0, p1, _ = _tangent(prev_c, prev_r, prev_s, c, HAIRPIN_R, s)
        if i > 0:
            arc = _arc(prev_c, HAIRPIN_R, prev_s, prev_pt, p0)
            pieces.append(arc[:-1])
            flags.append(np.full(len(arc) - 1, i))
            turns.append(np.full(len(arc) - 1, prev_s))
        seg = _line(p0, p1)
        pieces.append(seg[:-1])
        flags.append(np.zeros(len(seg) - 1, int))
        turns.append(np.zeros(len(seg) - 1, int))
        prev_pt, prev_c, prev_r, prev_s = p1, c, HAIRPIN_R, s
        hairpins.append({"number": i + 1, "centre": [float(c[0]), float(c[1])], "turn": s})
    p0, p1, _ = _tangent(prev_c, prev_r, prev_s, summit, 0.0, 0)
    arc = _arc(prev_c, HAIRPIN_R, prev_s, prev_pt, p0)
    pieces.append(arc[:-1])
    flags.append(np.full(len(arc) - 1, HAIRPINS))
    turns.append(np.full(len(arc) - 1, prev_s))
    seg = _line(p0, p1)
    pieces.append(seg)
    flags.append(np.zeros(len(seg), int))
    turns.append(np.zeros(len(seg), int))
    xz = np.concatenate(pieces)
    hp = np.concatenate(flags)
    tn = np.concatenate(turns)
    # Resample at an even STEP.
    seglen = np.linalg.norm(np.diff(xz, axis=0), axis=1)
    keep = np.concatenate([[True], seglen > 1e-6])
    xz, hp, tn = xz[keep], hp[keep], tn[keep]
    seglen = np.linalg.norm(np.diff(xz, axis=0), axis=1)
    s = np.concatenate([[0.0], np.cumsum(seglen)])
    total = s[-1]
    ss = np.arange(0.0, total, STEP)
    ss = np.append(ss, total)
    x = np.interp(ss, s, xz[:, 0])
    z = np.interp(ss, s, xz[:, 1])
    idx = np.clip(np.searchsorted(s, ss, side="right") - 1, 0, len(hp) - 1)
    hp, tn = hp[idx], tn[idx]
    xz = np.stack([x, z], 1)
    # Grade: level at the foot and the top, eased between straights and bends over ~24 m.
    g = np.where(hp > 0, GRADE_HAIRPIN, GRADE_STRAIGHT).astype(float)
    g[ss < LEVEL_FOOT] = 0.0
    g[ss > total - LEVEL_TOP] = 0.0
    k = int(24 / STEP)
    kern = np.ones(k) / k
    g = np.convolve(np.pad(g, (k // 2, k - k // 2 - 1), mode="edge"), kern, mode="valid")
    y = np.concatenate([[0.0], np.cumsum(g[:-1] * np.diff(ss))])
    # Widening round the bends, eased the same way.
    w = np.convolve(np.pad((hp > 0).astype(float), (k // 2, k - k // 2 - 1), mode="edge"), kern, mode="valid")
    hw = HALF_WIDTH + HAIRPIN_WIDEN * w
    head = np.gradient(xz, axis=0)
    head /= np.linalg.norm(head, axis=1, keepdims=True)
    for h in hairpins:
        on = np.where(hp == h["number"])[0]
        h["s_mid"] = float(ss[on[len(on) // 2]]) if len(on) else 0.0
        h["y"] = float(y[on[len(on) // 2]]) if len(on) else 0.0
    return Road(xz, y, ss, hw, hp, tn, head, hairpins)


def reference_detail() -> np.ndarray:
    """High-pass of the Kolli Hills patch (ridges and gullies, metres), as a 2D array (rows = z)."""
    with open(os.path.join(HERE, "reference", "kolli_south_face.json")) as f:
        ref = json.load(f)
    a = np.array(ref["rows_north_to_south"], float)
    return a - gaussian_filter(a, 3.5)


def build_terrain(road: Road) -> dict:
    """Terrain heights on a GRID-metre lattice covering the hill's area."""
    nx = int(round(2 * HALF[0] / GRID)) + 1
    nz = int(round(2 * HALF[1] / GRID)) + 1
    xs = np.linspace(-HALF[0], HALF[0], nx)
    zs = np.linspace(-HALF[1], HALF[1], nz)
    X, Z = np.meshgrid(xs, zs)  # rows = z
    P = np.stack([X.ravel(), Z.ravel()], 1)
    top = float(road.y.max())
    # Control points: the road (heights), a ring at the area's edge (just under the plain), a peak
    # behind the view point and a ridge falling away on both sides of it.
    ctrl_xy = [road.xz[::3]]
    ctrl_y = [road.y[::3]]
    # An irregular foot line (an ellipse with a few lobes) so the hill does not look like its box.
    ang = np.linspace(0, 2 * np.pi, 360, endpoint=False)
    wob = 1.0 + 0.06 * np.sin(3 * ang + 0.7) + 0.04 * np.sin(5 * ang + 2.1) + 0.03 * np.sin(9 * ang)
    ring = np.stack([np.cos(ang) * (HALF[0] - 45) * wob, np.sin(ang) * (HALF[1] - 40) * wob], 1)
    ring[:, 0] = np.clip(ring[:, 0], -HALF[0] + 6, HALF[0] - 6)
    ring[:, 1] = np.clip(ring[:, 1], -HALF[1] + 6, HALF[1] - 6)
    ring = np.concatenate([ring, ring * 1.04, ring * 1.1])
    ctrl_xy.append(ring)
    ctrl_y.append(np.full(len(ring), -4.0))
    peak = np.array([[-20.0, -150.0], [-120.0, -190.0], [90.0, -170.0], [-250.0, -120.0], [230.0, -110.0], [-30.0, -300.0]])
    ctrl_xy.append(peak)
    ctrl_y.append(np.array([top + 22, top - 5, top - 12, top - 70, top - 95, top - 120]))
    cxy = np.concatenate(ctrl_xy)
    cy = np.concatenate(ctrl_y)
    tree = cKDTree(cxy)
    d, i = tree.query(P, k=16)
    w = 1.0 / np.maximum(d, 1.0) ** 2.2
    T = (w * cy[i]).sum(1) / w.sum(1)
    T = gaussian_filter(T.reshape(nz, nx), 12.0 / GRID * 2)
    # Real ridges and gullies from the Kolli patch, scaled to this hill.
    det = reference_detail()
    rz = (Z - Z.min()) / (Z.max() - Z.min()) * (det.shape[0] * 0.55) + det.shape[0] * 0.2
    rx = (X - X.min()) / (X.max() - X.min()) * (det.shape[1] * 0.55) + det.shape[1] * 0.2
    D = map_coordinates(det, [rz, rx], order=1)
    # Road distance and the bench constraints (cut above, fill below).
    rtree = cKDTree(road.xz[::2])
    ry = road.y[::2]
    rhw = road.hw[::2]
    dist, near = rtree.query(P, k=48, distance_upper_bound=110.0)
    valid = np.isfinite(dist)
    near = np.where(valid, near, 0)
    e = rhw[near] + 0.6
    run = np.where(valid, np.maximum(0.0, dist - e), 1e9)
    cut_run = np.where(valid, np.maximum(0.0, dist - rhw[near] - SHOULDER), 1e9)
    U = np.where(valid, ry[near] + CUT_SLOPE * cut_run, 1e9).min(1)
    L = np.where(valid, ry[near] - FILL_SLOPE * run, -1e9).max(1)
    d0 = np.where(valid[:, 0], dist[:, 0], 1e9)
    edge = np.minimum.reduce([X.ravel() + HALF[0], HALF[0] - X.ravel(), Z.ravel() + HALF[1], HALF[1] - Z.ravel()])
    wd = np.clip((d0 - 18.0) / 50.0, 0, 1) * np.clip(edge / 90.0, 0, 1)
    Y = T.ravel() + D.ravel() * 0.32 * wd
    Y = np.where(edge < 8, np.minimum(Y, -0.6), Y)
    lo = np.minimum(L, U)
    hi = np.maximum(L, U)
    clash = L > U
    # Where a cut and the fill below the leg above meet, the cut wins: nothing stands over a road.
    Y = np.where(clash, U, np.clip(Y, lo, hi))
    on_road = d0 < (rhw[np.where(valid[:, 0], near[:, 0], 0)] + 0.4)
    Y = np.where(on_road, ry[near[:, 0]] - ROAD_SINK, Y)
    falls = falls_layout(road)
    # The falls never raise ground over a road's cut line (the bench rule above still holds).
    Y = np.where(on_road, Y, np.minimum(carve_falls(X.ravel(), Z.ravel(), Y, falls), np.maximum(U, Y)))
    # The plain round the hill is at 0: keep the edge just under it so the seam hides.
    Y = np.where(edge < 3, -0.8, Y)
    return {"xs": xs, "zs": zs, "Y": Y.reshape(nz, nx), "road_dist": d0.reshape(nz, nx),
            "road_y": ry[near[:, 0]].reshape(nz, nx), "road_hw": rhw[near[:, 0]].reshape(nz, nx)}


def height_at(ter: dict, x: float, z: float) -> float:
    xs, zs, Y = ter["xs"], ter["zs"], ter["Y"]
    fx = (x - xs[0]) / GRID
    fz = (z - zs[0]) / GRID
    return float(map_coordinates(Y, [[fz], [fx]], order=1)[0])


# Animals (G-895): the hill's herds wander inside zones, each a patch of gentle ground off the road with
# a small height grid so the game sets their feet on the slope. Terrain zones are found by search
# (the most gentle ground of their kind in a band of height); the falls bay and the view point's pad
# are flat paving. The herds are the city's own animals (assets/animals/real).
ZONE_STEP = 1.5  # height grid spacing, metres
ZONE_WALK = 3.0  # spacing of the places an animal may walk to, metres
ZONES = [
    # name, radius, height band (fraction of the top), max slope (rise per metre), herd
    ("meadow", 30.0, (0.0, 0.06), 0.18, [["zebu_bull", 1], ["cow_white", 2], ["buffalo", 1], ["goat_brown", 1], ["hen", 2], ["hen_brown", 2], ["street_dog", 1]]),
    ("glade", 22.0, (0.05, 0.3), 0.4, [["cow_white", 1], ["buffalo", 1], ["goat_white", 1]]),
    ("goat_slope", 22.0, (0.3, 0.85), 0.85, [["goat_brown", 2], ["goat_white", 2]]),
]


def _zone_heights(ter: dict, cx: float, cz: float, r: float) -> tuple[int, list[float]]:
    n = int(round(2 * r / ZONE_STEP)) + 1
    g = np.linspace(-r, r, n)
    GX, GZ = np.meshgrid(cx + g, cz + g)  # rows = z
    fx = (GX.ravel() - ter["xs"][0]) / GRID
    fz = (GZ.ravel() - ter["zs"][0]) / GRID
    h = map_coordinates(ter["Y"], [fz, fx], order=1)
    return n, [round(float(v), 2) for v in h]


def animal_zones(road: "Road", ter: dict, falls: Falls, shelter: tuple) -> list[dict]:
    """The herds' zones: name, centre, radius, height grid (rows of z, ZONE_STEP apart, [] when flat at
    `y`), the places they may walk to and the herd ([animal, count])."""
    xs, zs, Y = ter["xs"], ter["zs"], ter["Y"]
    gz, gx = np.gradient(Y, GRID)
    slope = np.hypot(gx, gz)
    X, Z = np.meshgrid(xs, zs)
    top = float(road.y.max())
    clear = ter["road_dist"] - ter["road_hw"]
    inside = (np.abs(X) < HALF[0] - 70) & (np.abs(Z) < HALF[1] - 70) & ~falls_mask(X, Z, falls)
    out: list[dict] = []
    taken: list[tuple[float, float]] = []
    for name, r, band, most, herd in ZONES:
        ok = inside & (clear > 10.0) & (slope < most) & (Y >= band[0] * top) & (Y <= band[1] * top)
        size = int(round(2 * r / GRID)) | 1
        dens = gaussian_filter(ok.astype(float), size / 4.0)
        for tx, tz in taken:
            dens[np.hypot(X - tx, Z - tz) < 120.0] = 0.0
        if name == "meadow":  # by the foot road, where a visitor first sees the hill
            dens *= np.exp(-np.hypot(X - JUNCTION[0], Z - JUNCTION[1]) / 350.0)
        dens[~ok] = 0.0
        iz, ix = np.unravel_index(int(np.argmax(dens)), dens.shape)
        cx, cz = float(X[iz, ix]), float(Z[iz, ix])
        taken.append((cx, cz))
        n, heights = _zone_heights(ter, cx, cz, r)
        walk = []
        for wz in np.arange(-r + 1.5, r, ZONE_WALK):
            for wx in np.arange(-r + 1.5, r, ZONE_WALK):
                if math.hypot(wx, wz) > r - 1.0:
                    continue
                jx = int(round((cx + wx - xs[0]) / GRID))
                jz = int(round((cz + wz - zs[0]) / GRID))
                if 0 <= jx < len(xs) and 0 <= jz < len(zs) and ok[jz, jx]:
                    walk.append([round(cx + wx, 2), round(cz + wz, 2)])
        out.append({"name": name, "centre": [round(cx, 2), round(cz, 2)], "radius": r, "y": round(float(Y[iz, ix]), 2),
                    "step": round(2 * r / (n - 1), 6), "n": n, "heights": heights, "walk": walk, "herd": herd})
    # The falls bay: street dogs about the paving between the hairpin and the pool.
    bx0, bx1 = falls.mouth[0] + 5.0, FALLS_BAY_END - 2.0
    bz0, bz1 = FALLS_BAY_Z[0] + 2.0, FALLS_BAY_Z[1] - 2.0
    walk = [[round(float(x), 2), round(float(z), 2)] for z in np.arange(bz0, bz1, 2.0) for x in np.arange(bx0, bx1, 2.0)]
    out.append({"name": "falls_bay", "centre": [round((bx0 + bx1) / 2, 2), round((bz0 + bz1) / 2, 2)], "radius": 0.0,
                "y": round(falls.floor_y, 2), "step": ZONE_STEP, "n": 0, "heights": [], "walk": walk,
                "herd": [["street_dog", 2]]})
    # The view point's pad: a pony for rides, a pet dog, cats by the shelter.
    sx, sz = SUMMIT
    walk = []
    for wz in np.arange(-SUMMIT_PAD_R, SUMMIT_PAD_R, 2.0):
        for wx in np.arange(-SUMMIT_PAD_R, SUMMIT_PAD_R, 2.0):
            if math.hypot(wx, wz) < SUMMIT_PAD_R - 3.5 and math.hypot(sx + wx - shelter[0], sz + wz - shelter[2]) > 4.5:
                walk.append([round(sx + wx, 2), round(sz + wz, 2)])
    out.append({"name": "view_point", "centre": [sx, sz], "radius": 0.0, "y": round(float(road.y[-1]), 2),
                "step": ZONE_STEP, "n": 0, "heights": [], "walk": walk,
                "herd": [["beach_pony", 1], ["pet_dog", 1], ["cat_ginger", 1], ["cat_black", 1]]})
    return out
