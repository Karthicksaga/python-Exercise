"""Marina beach: a mini giant wheel (raatinam) set up on the sand, about 7 m tall, in a 10 x 9 m patch.
Two red steel A-frames carry an axle along X; the wheel (two yellow rims, blue spokes, eight cross
bars) turns on it and eight open-top mesh cradles (red, yellow, blue) hang from the cross bars, each
with a plank bench for two. A motor box drives a pulley on the axle by a belt; a rope barrier on
stakes keeps people out of the cradles' path, with a gap at the front by the ticket table (a cloth
table under a beach umbrella). Estimated from how the Marina's hand-built wheels look; no real
operator, no names. Origin: the landward west corner; the sea is to the north (+Y).

Moving parts (``proto_lib.build`` with a dict): ``SPIN_wheel`` turns about the axle (Blender X, Godot
X) through the hub; ``HANG_cradle_<i>`` hang from the cross bars (pivot = the bar, the cradle below)
and are parented to the wheel: the game counter-turns them so the cradles stay level. Everything is
built at rest: cradle 0 at the bottom, then every 45 degrees round (towards the sea first, rising)."""
from __future__ import annotations

import math

import numpy as np

import proto_lib as L
from proto_lib import Acc, Sheet, CELL, disc, fit, flat, load_photo, rect, srgb, streaks, tint
from place_marina_corn import beam, floor_sand, poly, put_basics, shell, umbrella, xcyl

NAME = "proto_marina_wheel"
SIZE = (10.0, 9.0)
HUB = (5.0, 4.6, 4.05)   # the axle's middle
R = 2.75                 # hub to the cross bars the cradles hang from
RIM_X = (4.42, 5.58)     # the two rims' planes
COUNT = 8
# A cradle, relative to its pivot (the cross bar): floor, bench, walls (metres).
CR_HALF_X, CR_HALF_Y = 0.46, 0.42
CR_FLOOR = -1.2          # underside of the floor
CR_FLOOR_TOP = -1.15
CR_WALL_TOP = -0.48
BENCH_TOP = -0.76
BENCH_Y = (0.12, 0.38)
COLLISIONS = [
    ("COL_frame_w", 3.95, 2.3, 0.0, 4.25, 6.9, 4.2),
    ("COL_frame_e", 5.75, 2.3, 0.0, 6.05, 6.9, 4.2),
    ("COL_motor", 7.55, 5.15, 0.0, 8.65, 6.05, 0.8),
    ("COL_ticket", 6.55, 0.3, 0.0, 7.65, 0.8, 0.8),
]


def hanger(i: int) -> tuple[float, float, float]:
    """Cross bar i at rest: 0 at the bottom, then round towards the sea and up."""
    phi = -math.pi / 2 + i * math.tau / COUNT
    return (HUB[0], HUB[1] + R * math.cos(phi), HUB[2] + R * math.sin(phi))


def paint(s: Sheet) -> None:
    put_basics(s)
    metal = load_photo("metal_plate")

    def painted(hexa: str, seed: int) -> np.ndarray:
        """Brush-painted steel: the colour, a little grain, chipped spots showing dark metal, rust runs."""
        t = flat(CELL, CELL, srgb(hexa), 0.06, seed)
        rng = np.random.default_rng(seed)
        for _ in range(18):
            disc(t, rng.random(), rng.random(), 0.01 + rng.random() * 0.02, (0.25, 0.2, 0.17), 0.0)
        streaks(t, 0.5, 0.8, 0.5, (0.45, 0.22, 0.1), seed, 3)
        return t
    s.put("frame_red", 4, 0, 1, 1, painted("#b8231c", 1))
    s.put("rim_yellow", 5, 0, 1, 1, painted("#e0b01c", 2))
    s.put("spoke_blue", 6, 0, 1, 1, painted("#2357b0", 3))
    s.put("dark", 7, 0, 1, 1, flat(CELL, CELL, (0.12, 0.12, 0.13), 0.06, 4))
    # cradle walls: a welded steel mesh (cut-out) in a frame, three colours
    for i, (nm, hexa) in enumerate((("mesh_red", "#c42a1f"), ("mesh_yellow", "#e3b51f"), ("mesh_blue", "#2a5fc0"))):
        t = L.clear(CELL, CELL)
        col = srgb(hexa)
        for k in range(9):
            x = (k + 0.5) / 9
            rect(t, x - 0.012, 0, x + 0.012, 1, col, alpha=1.0)
        for k in range(5):
            y = (k + 0.5) / 5
            rect(t, 0, y - 0.012, 1, y + 0.012, col, alpha=1.0)
        rect(t, 0, 0, 1, 0.07, col, alpha=1.0)
        rect(t, 0, 0.93, 1, 1, col, alpha=1.0)
        rect(t, 0, 0, 0.05, 1, col, alpha=1.0)
        rect(t, 0.95, 0, 1, 1, col, alpha=1.0)
        rect(t, 0.08, 0.6, 0.92, 0.88, col, alpha=1.0)   # a painted sheet at the bottom (feet)
        rect(t, 0.15, 0.68, 0.85, 0.8, (0.95, 0.92, 0.85), 0.6)  # its pale stripe
        s.put(nm, 2 + i, 2, 1, 1, t)
    planks = load_photo("worn_planks")
    s.put("plank", 5, 2, 1, 1, tint(fit(planks, CELL, CELL, 0.5), srgb("#9a7650"), 0.5))
    floor = tint(fit(metal, CELL, CELL, 0.6), srgb("#6f7378"), 0.6)
    for k in range(6):
        rect(floor, 0, k / 6, 1, k / 6 + 0.02, (0.35, 0.35, 0.36), 0.7)   # chequer-plate ribs
    s.put("cr_floor", 6, 2, 1, 1, floor)
    # the motor box: green sheet with vents, an exhaust soot stain
    motor = flat(CELL, CELL, srgb("#3f7a3a"), 0.05, 5)
    for k in range(6):
        rect(motor, 0.15, 0.2 + k * 0.08, 0.85, 0.24 + k * 0.08, (0.12, 0.2, 0.12), 0.9)
    streaks(motor, 0.8, 0.2, 0.6, (0.1, 0.1, 0.1), 5, 4)
    s.put("motor", 7, 2, 1, 1, motor)
    # rope, a red-and-white barrier stake, the ticket cloth, the umbrella's stripes
    s.put("rope", 0, 3, 1, 1, tint(fit(load_photo("hessian_380"), CELL, CELL, 0.3), srgb("#d9c79a"), 0.6))
    stake = flat(CELL, CELL, (0.92, 0.9, 0.86), 0.03, 6)
    for k in range(4):
        rect(stake, 0, k * 0.25, 1, k * 0.25 + 0.125, srgb("#c42a1f"))
    s.put("stake", 1, 3, 1, 1, stake)
    cloth = flat(CELL, CELL, srgb("#1e6a5a"), 0.05, 7)
    rect(cloth, 0, 0.82, 1, 0.9, srgb("#e6c34a"), 0.9)
    L.board(cloth, 0.08, 0.1, 0.92, 0.5, srgb("#f2efe6"), srgb("#b3261e"), 2, 61, rows=2)
    s.put("ticket", 2, 3, 1, 1, cloth)
    umb = flat(CELL, CELL, (0.95, 0.95, 0.92), 0.03, 8)
    for k in range(8):
        if k % 2 == 0:
            rect(umb, k / 8, 0, (k + 1) / 8, 1, srgb("#d23a2a"))
    s.put("umbrella", 3, 3, 1, 1, umb)
    # bulbs along the rims (a painted strip: the wheel is lit at night)
    bulbs = flat(CELL, CELL, srgb("#e0b01c"), 0.05, 9)
    for k in range(4):
        disc(bulbs, (k + 0.5) / 4, 0.5, 0.09, (1.0, 0.97, 0.8), 0.15)
    s.put("rim_bulbs", 4, 3, 1, 1, bulbs)
    belt = flat(CELL, CELL, (0.08, 0.08, 0.08), 0.05, 10)
    s.put("belt", 5, 3, 1, 1, belt)
    cash = flat(CELL, CELL, srgb("#3a3a3a"), 0.05, 11)
    rect(cash, 0.1, 0.1, 0.9, 0.3, srgb("#c9a35a"), 0.9)
    s.put("cash", 6, 3, 1, 1, cash)
    s.put("sand_dark", 0, 4, 2, 1, tint(fit(load_photo("coast_sand_01"), 2 * CELL, CELL, 0.6, 0.3), srgb("#c9b488"), 0.6))


def cradle(s: Sheet, i: int) -> Acc:
    """Cradle i built where it hangs at rest (model frame); its pivot is hanger(i)."""
    a = Acc()
    px, py, pz = hanger(i)
    hx, hy = CR_HALF_X, CR_HALF_Y
    mesh = s.uv(("mesh_red", "mesh_yellow", "mesh_blue")[i % 3])
    fr = s.uv(("frame_red", "rim_yellow", "spoke_blue")[i % 3])
    # the floor plate, its rim, the four mesh walls (both sides) and a top rail all round
    a.box(px - hx, py - hy, pz + CR_FLOOR, px + hx, py + hy, pz + CR_FLOOR_TOP, fr, s.uv("cr_floor"), bottom=True)
    z0, z1 = pz + CR_FLOOR_TOP, pz + CR_WALL_TOP
    corners = [(px - hx, py - hy), (px + hx, py - hy), (px + hx, py + hy), (px - hx, py + hy)]
    for k in range(4):
        a.panel(corners[k], corners[(k + 1) % 4], z0, z1, mesh)
        (ax, ay), (bx, by) = corners[k], corners[(k + 1) % 4]
        beam(a, (ax, ay, z1), (bx, by, z1), 0.022, fr)
        beam(a, (ax, ay, z0), (ax, ay, z1), 0.02, fr, (1, 0, 0), caps=False)
    # the bench across the sea side, two seats wide
    a.box(px - hx + 0.04, py + BENCH_Y[0], pz + BENCH_TOP - 0.05, px + hx - 0.04, py + BENCH_Y[1], pz + BENCH_TOP, s.uv("plank"), bottom=True)
    a.box(px - hx + 0.06, py + BENCH_Y[0] + 0.05, z0, px - hx + 0.1, py + BENCH_Y[1] - 0.05, pz + BENCH_TOP - 0.05, fr, top=False)
    a.box(px + hx - 0.1, py + BENCH_Y[0] + 0.05, z0, px + hx - 0.06, py + BENCH_Y[1] - 0.05, pz + BENCH_TOP - 0.05, fr, top=False)
    # two hanger straps from the side walls' tops up to the bar, and a sleeve round the bar
    for sx in (px - hx + 0.02, px + hx - 0.02):
        beam(a, (sx, py, z1), (sx, py, pz - 0.05), 0.025, fr, (1, 0, 0))
        beam(a, (sx, py - 0.08, pz - 0.05), (sx, py + 0.08, pz - 0.05), 0.03, fr, (0, 0, 1))
    return a


def wheel(s: Sheet) -> Acc:
    a = Acc()
    hx, hy, hz = HUB
    rim, spoke, dark = s.uv("rim_yellow"), s.uv("spoke_blue"), s.uv("dark")
    n_rim = 16
    rim_r = R + 0.06
    for x in RIM_X:
        pts = [(x, hy + rim_r * math.cos(-math.pi / 2 + k * math.tau / n_rim), hz + rim_r * math.sin(-math.pi / 2 + k * math.tau / n_rim)) for k in range(n_rim)]
        for k in range(n_rim):
            beam(a, pts[k], pts[(k + 1) % n_rim], 0.045, s.uv("rim_bulbs") if k % 2 else rim, (1, 0, 0), caps=False)
        for i in range(COUNT):
            _, cy, cz = hanger(i)
            beam(a, (x, hy, hz), (x, cy + (cy - hy) * 0.03, cz + (cz - hz) * 0.03), 0.032, spoke, (1, 0, 0), caps=False)
        # an inner ring half way out braces the spokes
        inner = [(x, hy + R * 0.5 * math.cos(-math.pi / 2 + k * math.tau / COUNT), hz + R * 0.5 * math.sin(-math.pi / 2 + k * math.tau / COUNT)) for k in range(COUNT)]
        for k in range(COUNT):
            beam(a, inner[k], inner[(k + 1) % COUNT], 0.025, rim, (1, 0, 0), caps=False)
    # the cross bars the cradles hang from (a little past each rim)
    for i in range(COUNT):
        _, cy, cz = hanger(i)
        xcyl(a, RIM_X[0] - 0.06, RIM_X[1] + 0.06, cy, cz, 0.035, dark, 6)
    # the hub drum, the axle (it turns with the wheel in its bearings) and the drive pulley
    xcyl(a, RIM_X[0] - 0.08, RIM_X[1] + 0.08, hy, hz, 0.22, spoke, 10, cap_uv=dark)
    xcyl(a, 3.9, 6.45, hy, hz, 0.06, dark, 8)
    xcyl(a, 6.25, 6.37, hy, hz, 0.32, dark, 12)
    return a


def frame(s: Sheet) -> Acc:
    a = Acc()
    floor_sand(a, s, *SIZE)
    a.floor(3.3, 1.6, 6.7, 7.6, 0.01, s.uv("sand_dark"), (2, 3))      # trampled round the wheel
    hx, hy, hz = HUB
    red, dark, pole = s.uv("frame_red"), s.uv("dark"), s.uv("pole")
    for x in (4.1, 5.9):
        # A-frame: two legs from the bearing to the sand, a cross tie, a base rail on the sand
        for fy in (hy - 2.25, hy + 2.25):
            beam(a, (x, hy, hz + 0.05), (x, fy, 0.05), 0.06, red, (1, 0, 0))
        beam(a, (x, hy - 1.1, 2.05), (x, hy + 1.1, 2.05), 0.04, red, (1, 0, 0))
        beam(a, (x, hy - 1.68, 1.0), (x, hy + 1.68, 1.0), 0.04, red, (1, 0, 0))
        a.box(x - 0.08, hy - 2.45, 0.0, x + 0.08, hy + 2.45, 0.1, red)
        a.box(x - 0.11, hy - 0.13, hz - 0.13, x + 0.11, hy + 0.13, hz + 0.13, dark)     # the bearing block
        # a diagonal stay out to the side so the frame does not tip along the axle
        beam(a, (x, hy, hz - 0.4), (x + (x - hx) * 1.5, hy, 0.05), 0.035, red, (0, 1, 0))
    for fy in (hy - 2.25, hy + 2.25):
        a.box(4.0, fy - 0.08, 0.0, 6.0, fy + 0.08, 0.1, red)                             # ties along the sand
    # the motor on a plank base and the belt up to the axle's pulley
    a.box(7.5, 5.1, 0.0, 8.7, 6.1, 0.08, s.uv("plank"))
    a.box(7.6, 5.2, 0.08, 8.6, 6.0, 0.72, s.uv("motor"), dark)
    a.cylinder(8.45, 5.85, 0.72, 1.3, 0.035, dark, 6)                                   # exhaust
    xcyl(a, 7.45, 7.6, 5.6, 0.5, 0.14, dark, 10)                                         # motor pulley
    for dz in (-0.12, 0.12):
        beam(a, (7.5, 5.6, 0.5 + dz), (6.31, hy, hz + dz * 2.3), 0.02, s.uv("belt"), (0, 1, 0), caps=False)
    # a plank under the bottom cradle where riders step in
    a.box(4.35, 3.1, 0.0, 5.65, 4.05, 0.04, s.uv("plank"))
    # the rope barrier on stakes round the wheel, open at the front by the ticket table
    ring = [(3.0, 1.35), (3.0, 4.6), (3.0, 8.0), (7.1, 8.0), (7.1, 4.6), (7.1, 1.35), (5.7, 1.35)]
    for (x, y) in ring + [(4.3, 1.35)]:
        a.box(x - 0.04, y - 0.04, 0.0, x + 0.04, y + 0.04, 0.95, s.uv("stake"))
    for (p, q) in zip(ring[:-1], ring[1:]):
        beam(a, (p[0], p[1], 0.85), (q[0], q[1], 0.85), 0.012, s.uv("rope"), caps=False)
    beam(a, (4.3, 1.35, 0.85), (3.0, 1.35, 0.85), 0.012, s.uv("rope"), caps=False)
    # the ticket table: a cloth-covered table, a cash box, a stool behind, an umbrella over it
    a.box(6.6, 0.35, 0.0, 7.6, 0.75, 0.76, s.uv("ticket"), s.uv("plank"))
    a.box(6.8, 0.45, 0.76, 7.1, 0.65, 0.88, s.uv("cash"))
    umbrella(a, 7.75, 0.95, 2.35, 1.25, s.uv("umbrella"), pole, 8)
    return a


def build(s: Sheet, mat) -> dict:
    parts: dict = {"LOD0": frame(s), "SPIN_wheel": (wheel(s), HUB, None)}
    for i in range(COUNT):
        parts[f"HANG_cradle_{i}"] = (cradle(s, i), hanger(i), "SPIN_wheel")
    return parts
