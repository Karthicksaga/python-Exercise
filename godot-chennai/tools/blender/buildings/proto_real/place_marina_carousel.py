"""Marina beach: a merry-go-round (raatinam) on the sand, about 6 m across, in a 9 x 9.5 m patch.
A round plank platform turns on a low base ring; a centre mast in a drum of painted mirror panels
carries a red-and-white striped cone canopy with a scalloped valance; eight painted wooden horses
(two-sided cut-outs, dark, white, sky blue and chestnut with saddle cloths in blue, red and green
and silver manes, as in the night photographs) ride up and down brass poles, and two small benches
sit nearer the mast. A motor box drives the platform's rim by a belt; a low painted picket fence
rings it, open at the front by the ticket stand. Estimated look; no real operator, no names.
Origin: the landward west corner; the sea is to the north (+Y).

Moving parts: ``SPIN_carousel`` (platform, mast, canopy, poles, benches) turns about up through the
platform's centre at its top; ``BOB_horse_<i>`` (pivot = the saddle's top) are parented to it and
slide up and down their poles in the game. Static ``LOD0``: the sand, the base ring, the motor,
the fence and the ticket stand."""
from __future__ import annotations

import math

import numpy as np

import proto_lib as L
from proto_lib import Acc, Sheet, CELL, disc, fit, flat, load_photo, rect, srgb, streaks, tint
from place_marina_corn import beam, disc_top, ellipse, floor_sand, obox, poly, put_basics, shell, stool, put_stools, stroke, umbrella, xcyl

NAME = "proto_marina_carousel"
SIZE = (9.0, 9.5)
C = (4.5, 5.0)
PT = 0.35          # the platform's top
R_PLAT = 3.0
R_HORSE = 2.35
SADDLE = 1.25      # saddle top at rest (model frame)
R_BENCH = 1.35
BENCH_TOP = 0.42   # above the platform
HORSES = 8
BENCH_ANGLES = (math.radians(112.5), math.radians(292.5))
R_FENCE = 4.0
COLLISIONS = [
    ("COL_base", C[0] - 3.1, C[1] - 3.1, 0.0, C[0] + 3.1, C[1] + 3.1, PT),
    ("COL_motor", 7.7, 4.65, 0.0, 8.4, 5.35, 0.65),
    ("COL_ticket", 0.7, 0.9, 0.0, 1.7, 1.4, 0.8),
]


def horse_at(i: int) -> tuple[float, float, float, float]:
    """Horse i: its pole's (x, y), the angle round the mast and the saddle's height at rest."""
    t = i * math.tau / HORSES
    return (C[0] + R_HORSE * math.cos(t), C[1] + R_HORSE * math.sin(t), t, SADDLE)


def paint_horse(body, belly, cloth, trim, mane) -> np.ndarray:
    """A carved wooden horse in profile, galloping towards +u (cut-out, square block). The saddle's
    top sits at (0.47, 0.364) of the block: the BOB pivot."""
    t = L.clear(2 * CELL, 2 * CELL)
    dark = tuple(c * 0.6 for c in body)
    # legs first (behind the body): far legs darker
    stroke(t, [(0.62, 0.52), (0.74, 0.66), (0.86, 0.6)], 0.035, dark, alpha=1.0)
    stroke(t, [(0.3, 0.55), (0.2, 0.7), (0.08, 0.76)], 0.035, dark, alpha=1.0)
    stroke(t, [(0.6, 0.55), (0.65, 0.76), (0.72, 0.86)], 0.04, body, alpha=1.0)
    stroke(t, [(0.32, 0.56), (0.3, 0.78), (0.24, 0.9)], 0.04, body, alpha=1.0)
    for (hx, hy) in ((0.86, 0.6), (0.08, 0.76), (0.72, 0.86), (0.24, 0.9)):
        disc(t, hx, hy, 0.035, trim, 0.2, alpha=1.0)   # painted hooves
    # tail
    stroke(t, [(0.22, 0.42), (0.12, 0.48), (0.07, 0.62)], 0.03, mane, alpha=1.0)
    # body, neck, head
    ellipse(t, 0.46, 0.46, 0.26, 0.12, 0.0, body, 0.35, alpha=1.0, belly=belly)
    poly(t, [(0.6, 0.4), (0.68, 0.2), (0.77, 0.13), (0.82, 0.28), (0.72, 0.52)], body, alpha=1.0)
    poly(t, [(0.72, 0.13), (0.79, 0.07), (0.85, 0.09), (0.97, 0.28), (0.93, 0.33), (0.85, 0.31), (0.75, 0.25)], body, alpha=1.0)
    poly(t, [(0.77, 0.1), (0.79, 0.02), (0.83, 0.09)], body, alpha=1.0)     # ear
    disc(t, 0.84, 0.17, 0.014, (0.05, 0.05, 0.05), 0.0, alpha=1.0)          # eye
    disc(t, 0.95, 0.29, 0.01, (0.1, 0.05, 0.05), 0.0, alpha=1.0)            # nostril
    # mane along the neck, a bridle and reins
    stroke(t, [(0.62, 0.36), (0.67, 0.22), (0.74, 0.12)], 0.028, mane, alpha=1.0)
    stroke(t, [(0.8, 0.12), (0.84, 0.27), (0.95, 0.27)], 0.008, trim, alpha=1.0)
    stroke(t, [(0.88, 0.27), (0.62, 0.38)], 0.006, trim, alpha=1.0)
    # the saddle cloth with a fringe, the saddle on it, a breast strap
    poly(t, [(0.37, 0.355), (0.57, 0.355), (0.58, 0.52), (0.36, 0.52)], cloth, alpha=1.0)
    rect(t, 0.36, 0.5, 0.58, 0.53, trim, alpha=1.0)
    for k in range(11):
        rect(t, 0.365 + k * 0.02, 0.53, 0.373 + k * 0.02, 0.56, mane, alpha=1.0)
    rect(t, 0.4, 0.33, 0.54, 0.37, (0.35, 0.2, 0.1), alpha=1.0)
    rect(t, 0.47, 0.37, 0.49, 0.52, (0.85, 0.75, 0.3), alpha=1.0)         # the stirrup strap
    stroke(t, [(0.6, 0.42), (0.66, 0.5)], 0.01, trim, alpha=1.0)
    return t


def paint(s: Sheet) -> None:
    put_basics(s)
    put_stools(s, 4, 0)
    s.put("brass", 7, 0, 1, 1, np.clip(tint(fit(load_photo("metal_plate"), CELL, CELL, 0.3), srgb("#d8b048"), 0.9) * np.array([1.6, 1.6, 1.6, 1.0], dtype=np.float32), 0, 1))
    horses = [
        ("horse_0", srgb("#2a2420"), srgb("#3a3430"), srgb("#2f6fd0"), srgb("#c0302a"), (0.82, 0.84, 0.88)),
        ("horse_1", srgb("#ece8de"), srgb("#d8d2c4"), srgb("#c0302a"), srgb("#2f6fd0"), (0.92, 0.75, 0.25)),
        ("horse_2", srgb("#5aa8e0"), srgb("#8cc4ea"), srgb("#d6406a"), srgb("#f0f0f0"), (0.86, 0.88, 0.92)),
        ("horse_3", srgb("#8a4a22"), srgb("#a8693a"), srgb("#2e8a3a"), srgb("#e0b030"), (0.95, 0.9, 0.8)),
    ]
    for k, (nm, body, belly, cloth, trim, mane) in enumerate(horses):
        s.put(nm, (k % 2) * 2, 2 + (k // 2) * 2, 2, 2, paint_horse(body, belly, cloth, trim, mane))
    # canopy: sixteen stripes, red and white; the valance: scalloped (cut-out) with a gold trim
    can = flat(2 * CELL, CELL, (0.96, 0.95, 0.9), 0.03, 3)
    for k in range(16):
        if k % 2 == 0:
            rect(can, k / 16, 0, (k + 1) / 16, 1, srgb("#c8281e"))
    rect(can, 0, 0.92, 1, 1, srgb("#e0b030"))
    s.put("canopy", 4, 2, 2, 1, can)
    val = L.clear(CELL, CELL)
    rect(val, 0, 0, 1, 0.55, srgb("#c8281e"), alpha=1.0)
    rect(val, 0, 0.05, 1, 0.12, srgb("#e0b030"), alpha=1.0)
    for k in range(4):
        disc(val, (k + 0.5) / 4, 0.55, 0.125, srgb("#c8281e"), 0.0, alpha=1.0)
        disc(val, (k + 0.5) / 4, 0.5, 0.06, srgb("#f0e8d0"), 0.0, alpha=1.0)
    s.put("valance", 6, 2, 1, 1, val)
    # the mast drum: panels of mirror glass in painted frames
    drum = flat(2 * CELL, CELL, srgb("#1f7a4a"), 0.04, 4)
    for k in range(6):
        x0 = k / 6 + 0.02
        rect(drum, x0, 0.1, x0 + 0.13, 0.9, srgb("#e0b030"))
        rect(drum, x0 + 0.015, 0.14, x0 + 0.115, 0.86, (0.72, 0.8, 0.86))
        rect(drum, x0 + 0.03, 0.18, x0 + 0.06, 0.6, (0.95, 0.97, 1.0), 0.7)
        disc(drum, x0 + 0.065, 0.5, 0.025, srgb("#c8281e"), 0.3)
    s.put("drum", 4, 3, 2, 1, drum)
    # the platform: parallel planks; its edge: a painted band
    planks = load_photo("worn_planks")
    top = tint(fit(planks, 2 * CELL, 2 * CELL, 0.7), srgb("#a07a50"), 0.5)
    for k in range(12):
        rect(top, 0, k / 12, 1, k / 12 + 0.006, (0.2, 0.14, 0.08), 0.8)
    s.put("deck", 4, 4, 2, 2, top)
    edge = flat(CELL, CELL, srgb("#e0b030"), 0.04, 5)
    for k in range(8):
        disc(edge, (k + 0.5) / 8, 0.5, 0.04, srgb("#c8281e"), 0.2)
    rect(edge, 0, 0, 1, 0.15, srgb("#c8281e"))
    rect(edge, 0, 0.85, 1, 1, srgb("#c8281e"))
    s.put("edge", 6, 3, 1, 1, edge)
    s.put("base", 7, 3, 1, 1, tint(fit(load_photo("dirty_concrete"), CELL, CELL, 0.5), srgb("#9a948a"), 0.6))
    # a picket fence (cut-out), white with a blue top rail
    fence = L.clear(CELL, CELL)
    L.railing(fence, 6, (0.94, 0.93, 0.9), 0.06, (0.18, 0.7), 0.06)
    rect(fence, 0, 0.1, 1, 0.18, srgb("#2f6fd0"), alpha=1.0)
    s.put("fence", 6, 4, 1, 1, fence)
    motor = flat(CELL, CELL, srgb("#2f6fd0"), 0.05, 6)
    for k in range(6):
        rect(motor, 0.15, 0.2 + k * 0.08, 0.85, 0.24 + k * 0.08, (0.1, 0.12, 0.2), 0.9)
    streaks(motor, 0.8, 0.2, 0.6, (0.1, 0.1, 0.1), 5, 4)
    s.put("motor", 7, 4, 1, 1, motor)
    s.put("dark", 6, 5, 1, 1, flat(CELL, CELL, (0.12, 0.12, 0.13), 0.06, 7))
    ticket = flat(CELL, CELL, srgb("#b8336a"), 0.05, 8)
    L.board(ticket, 0.08, 0.1, 0.92, 0.5, srgb("#f6e9b6"), srgb("#1e4f8f"), 2, 71, rows=2)
    s.put("ticket", 7, 5, 1, 1, ticket)
    umb = flat(CELL, CELL, (0.95, 0.85, 0.2), 0.03, 9)
    for k in range(8):
        if k % 2 == 0:
            rect(umb, k / 8, 0, (k + 1) / 8, 1, srgb("#2f6fd0"))
    s.put("umbrella", 0, 6, 1, 1, umb)
    bench = flat(CELL, CELL, srgb("#c8281e"), 0.04, 10)
    rect(bench, 0.05, 0.1, 0.95, 0.9, srgb("#e0b030"))
    rect(bench, 0.1, 0.2, 0.9, 0.8, srgb("#2f6fd0"))
    disc(bench, 0.5, 0.5, 0.2, srgb("#f0e8d0"), 0.2)
    s.put("bench", 1, 6, 1, 1, bench)
    s.put("sand_dark", 2, 6, 2, 1, tint(fit(load_photo("coast_sand_01"), 2 * CELL, CELL, 0.6, 0.3), srgb("#c9b488"), 0.6))


def horse_uv(s: Sheet, i: int):
    return s.uv(f"horse_{(i * 3) % 4}")


def horse(s: Sheet, i: int) -> Acc:
    """Horse i at rest (model frame): two cut-out profiles 0.12 m apart either side of its pole, a
    saddle block between them whose top is the pivot."""
    a = Acc()
    px, py, t, zs = horse_at(i)
    tx, ty = -math.sin(t), math.cos(t)         # the way the platform turns (counter-clockwise)
    rx, ry = math.cos(t), math.sin(t)
    u0, v0, u1, v1 = horse_uv(s, i)
    z0 = zs - 0.7
    z1 = zs + 0.4
    for off in (-0.06, 0.06):
        ax, ay = px + rx * off - tx * 0.6, py + ry * off - ty * 0.6
        bx, by = px + rx * off + tx * 0.6, py + ry * off + ty * 0.6
        a.quad((ax, ay, z0), (bx, by, z0), (bx, by, z1), (ax, ay, z1), (u0, v0, u1, v1))   # head at +t on both faces
        a.quad((bx, by, z0), (ax, ay, z0), (ax, ay, z1), (bx, by, z1), (u1, v0, u0, v1))
    obox(a, px - tx * 0.03, py - ty * 0.03, zs - 0.08, zs, 0.16, 0.085, math.atan2(ty, tx), s.uv("dark"), s.uv("dark"), bottom=True)
    # a footrest bar either side
    beam(a, (px - rx * 0.16 - tx * 0.03, py - ry * 0.16 - ty * 0.03, zs - 0.55), (px + rx * 0.16 - tx * 0.03, py + ry * 0.16 - ty * 0.03, zs - 0.55), 0.015, s.uv("brass"), (0, 0, 1))
    return a


def turning(s: Sheet) -> Acc:
    """Everything that turns but the horses, at rest, in the model frame."""
    a = Acc()
    cx, cy = C
    a.cylinder(cx, cy, PT - 0.15, PT, R_PLAT, s.uv("edge"), 24, top=False)
    disc_top(a, cx, cy, PT, R_PLAT, s.uv("deck"), 24)
    # the mast, the mirror drum round its foot and its cap
    a.cylinder(cx, cy, PT, 4.55, 0.12, s.uv("brass"), 8, top=False)
    a.cylinder(cx, cy, PT, 2.4, 0.55, s.uv("drum"), 12, top=False)
    a.cylinder(cx, cy, 2.4, 2.55, 0.62, s.uv("edge"), 12, top=True)
    # the canopy: a striped cone drawn inside and out, a gold finial, a scalloped valance
    shell(a, cx, cy, 3.3, 4.45, 3.35, 0.12, s.uv("canopy"), 16)
    a.cylinder(cx, cy, 4.45, 4.7, 0.12, s.uv("brass"), 8, top=False, r_top=0.0)
    for k in range(16):
        t0, t1 = k / 16 * math.tau, (k + 1) / 16 * math.tau
        p0 = (cx + 3.35 * math.cos(t0), cy + 3.35 * math.sin(t0))
        p1 = (cx + 3.35 * math.cos(t1), cy + 3.35 * math.sin(t1))
        a.panel(p1, p0, 2.92, 3.31, s.uv("valance"))
    # rafters under the canopy, from the mast to the rim
    for k in range(HORSES):
        t = (k + 0.5) * math.tau / HORSES
        beam(a, (cx + 0.12 * math.cos(t), cy + 0.12 * math.sin(t), 4.2), (cx + 3.3 * math.cos(t), cy + 3.3 * math.sin(t), 3.31), 0.03, s.uv("dark"), (0, 0, 1))
    # the brass poles the horses ride (through the saddle), from deck to canopy
    for i in range(HORSES):
        px, py, _, _ = horse_at(i)
        zc = 3.3 + (4.45 - 3.3) * (1 - R_HORSE / 3.35) + 0.02
        a.cylinder(px, py, PT, zc, 0.025, s.uv("brass"), 6, top=False)
    # two benches nearer the mast, facing the way it turns, a back on the outer side
    for t in BENCH_ANGLES:
        bx, by = cx + R_BENCH * math.cos(t), cy + R_BENCH * math.sin(t)
        yaw = t + math.pi / 2
        obox(a, bx, by, PT, PT + BENCH_TOP, 0.45, 0.2, yaw, s.uv("bench"), s.uv("deck", 0, 0, 0.3, 0.3))
        ox, oy = math.cos(t) * 0.22, math.sin(t) * 0.22
        obox(a, bx + ox, by + oy, PT, PT + 0.95, 0.47, 0.03, yaw, s.uv("bench"))
    return a


def ground(s: Sheet) -> Acc:
    a = Acc()
    floor_sand(a, s, *SIZE)
    cx, cy = C
    a.floor(0.6, 0.8, 8.4, 9.0, 0.01, s.uv("sand_dark"), (3, 1))
    a.cylinder(cx, cy, 0.0, PT - 0.15, 3.12, s.uv("base"), 24, top=True)
    # the motor beside the platform and the belt to its rim
    a.box(7.7, 4.65, 0.0, 8.4, 5.35, 0.62, s.uv("motor"), s.uv("dark"))
    xcyl(a, 7.6, 7.7, 5.0, 0.35, 0.11, s.uv("dark"), 10)
    for dz in (-0.05, 0.05):
        beam(a, (7.62, 5.0 + dz * 6, 0.3), (cx + R_PLAT + 0.01, cy + dz * 6, 0.27), 0.012, s.uv("dark"), (0, 0, 1), caps=False)
    # the picket fence round it, open at the front (south)
    n = 20
    for k in range(n):
        t0, t1 = k / n * math.tau, (k + 1) / n * math.tau
        mid = (t0 + t1) / 2
        if abs(math.atan2(math.sin(mid + math.pi / 2), math.cos(mid + math.pi / 2))) < 0.35:
            continue   # the gate
        p0 = (cx + R_FENCE * math.cos(t0), cy + R_FENCE * math.sin(t0))
        p1 = (cx + R_FENCE * math.cos(t1), cy + R_FENCE * math.sin(t1))
        a.panel(p0, p1, 0.0, 0.75, s.uv("fence"), 2, 1)
        a.box(p0[0] - 0.04, p0[1] - 0.04, 0.0, p0[0] + 0.04, p0[1] + 0.04, 0.85, s.uv("base"))
    # the ticket stand: a cloth-fronted table, a stool, an umbrella
    a.box(0.7, 0.9, 0.0, 1.7, 1.4, 0.76, s.uv("ticket"), s.uv("deck", 0, 0, 0.3, 0.3))
    stool(a, s, 1.2, 1.85, "blue")
    umbrella(a, 1.85, 1.6, 2.3, 1.2, s.uv("umbrella"), s.uv("pole"), 8)
    return a


def build(s: Sheet, mat) -> dict:
    parts: dict = {"LOD0": ground(s), "SPIN_carousel": (turning(s), (C[0], C[1], PT), None)}
    for i in range(HORSES):
        px, py, _, zs = horse_at(i)
        parts[f"BOB_horse_{i}"] = (horse(s, i), (px, py, zs), "SPIN_carousel")
    return parts
