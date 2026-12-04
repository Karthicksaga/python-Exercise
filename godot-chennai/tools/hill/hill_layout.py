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
    # The plain round the hill is at 0: keep the edge just under it so the seam hides.
    Y = np.where(edge < 3, -0.8, Y)
    return {"xs": xs, "zs": zs, "Y": Y.reshape(nz, nx), "road_dist": d0.reshape(nz, nx),
            "road_y": ry[near[:, 0]].reshape(nz, nx), "road_hw": rhw[near[:, 0]].reshape(nz, nx)}


def height_at(ter: dict, x: float, z: float) -> float:
    xs, zs, Y = ter["xs"], ter["zs"], ter["Y"]
    fx = (x - xs[0]) / GRID
    fz = (z - zs[0]) / GRID
    return float(map_coordinates(Y, [[fz], [fx]], order=1)[0])
