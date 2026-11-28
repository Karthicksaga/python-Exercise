"""A bow-string girder road bridge in the manner of the Napier Bridge over the Cooum: six spans of
23 m (138 m), an 18 m deck with two carriageways, a median and footpaths, two arched ribs per span
in the black-and-white chequer the real bridge has worn since 2022, hangers, chequered pedestals
and tie beams, white concrete balustrades, black-and-white kerbs, double-arm lamps on the median,
pier walls with a dark water line. Proportions estimated from photographs; not a survey of the
real bridge.
Origin: the south-west corner of the deck at water level; the bridge runs east (+X); the deck top
is 5 m above the origin plane, which the review tool fills as ground (read it as the river)."""
from __future__ import annotations

import math

import numpy as np
from mathutils import Vector

import proto_lib as L
from proto_lib import Acc, Sheet, CELL, balusters, checker, fit, flat, grime_bottom, load_photo, rect, srgb, streaks, stripes, tint

NAME = "proto_bowstring_bridge"
SPAN = 23.0
SPANS = 6
LEN = SPAN * SPANS
W = 18.0
ZT = 5.0   # deck top
ZB = 3.8   # deck underside
RISE = 6.0
SIZE = (LEN, W)
COLLISIONS = [("COL_deck", 0.0, 0.0, 0.0, LEN, W, ZT + 0.3)]


def paint(s: Sheet) -> None:
    asphalt = load_photo("asphalt_02")
    pavers = load_photo("concrete_pavers_02")
    conc = load_photo("concrete_wall_006")
    pier = load_photo("concrete_wall_008")
    white = srgb("#ebe8df")
    black = srgb("#17171a")
    ch = flat(CELL, CELL, white, 0.02, 1)
    checker(ch, 3, 2, white, black)
    ch[..., :3] *= (0.92 + 0.08 * np.random.default_rng(2).random((CELL, CELL, 1)))
    s.put("chequer", 0, 0, 1, 1, ch)
    s.put("white", 1, 0, 1, 1, flat(CELL, CELL, white, 0.03, 3))
    bal = L.clear(2 * CELL, CELL)
    balusters(bal, 8, white)
    s.put("balustrade", 2, 0, 2, 1, bal)
    asp = tint(fit(asphalt, 2 * CELL, 2 * CELL, 1.0), srgb("#4b4b4d"), 0.5)
    rect(asp, 0.1, 0.49, 0.58, 0.515, (0.92, 0.92, 0.86), 0.9)  # dashed lane line
    s.put("asphalt", 4, 0, 2, 2, asp)
    s.put("pavers", 6, 0, 2, 1, tint(fit(pavers, 2 * CELL, CELL, 1.0), srgb("#c4bdae"), 0.6))
    kerb = flat(2 * CELL, CELL, white, 0.04, 4)
    stripes(kerb, 4, black, white, vertical=True)
    grime_bottom(kerb, 0.35, 0.3)
    s.put("kerb", 6, 1, 2, 1, kerb)
    fas = tint(fit(conc, 2 * CELL, CELL, 0.8), srgb("#b9b5ac"), 0.7)
    streaks(fas, 0.5, 0.95, 0.9, (0.4, 0.38, 0.33), 5, 9)
    s.put("fascia", 0, 1, 2, 1, fas)
    pw = tint(fit(pier, 2 * CELL, 2 * CELL, 1.0), srgb("#aba79e"), 0.7)
    grime_bottom(pw, 0.8, 0.45)
    rect(pw, 0, 0.86, 1, 1, (0.16, 0.22, 0.17), 0.85)
    rect(pw, 0, 0.84, 1, 0.87, (0.35, 0.33, 0.25), 0.7)  # water line, green-black
    streaks(pw, 0.5, 0.95, 0.7, (0.5, 0.48, 0.42), 6, 8)
    s.put("pier", 2, 1, 2, 2, pw)
    steel = flat(CELL, CELL, srgb("#6c6f73"), 0.05, 6)
    s.put("steel", 0, 2, 1, 1, steel)
    lamp = flat(CELL, CELL, white, 0.03, 7)
    rect(lamp, 0.1, 0.3, 0.9, 0.7, (1.0, 0.96, 0.82))
    s.put("lamp", 1, 2, 1, 1, lamp)
    s.put("concrete", 4, 2, 2, 1, tint(fit(conc, 2 * CELL, CELL, 0.9, 0.4), srgb("#c6c1b6"), 0.7))


def _sweep(a: Acc, points, half_w: float, half_h: float, uv, reps: int) -> None:
    """A rectangular tube along a polyline, every face mapped `reps` times per segment (so a small
    chequer tile can repeat along a long rib)."""
    P = [Vector(p) for p in points]
    n = len(P)
    up = Vector((0, 0, 1))
    frames = []
    for i in range(n):
        t = (P[min(n - 1, i + 1)] - P[max(0, i - 1)]).normalized()
        sd = t.cross(up)
        if sd.length < 1e-4:
            sd = Vector((1, 0, 0))
        sd.normalize()
        m = sd.cross(t).normalized()
        frames.append((sd, m))
    for i in range(n - 1):
        (s0, m0), (s1, m1) = frames[i], frames[i + 1]
        a0, a1 = P[i], P[i + 1]
        r = (reps, 1)
        a.quad(a0 + m0 * half_h - s0 * half_w, a0 + m0 * half_h + s0 * half_w, a1 + m1 * half_h + s1 * half_w, a1 + m1 * half_h - s1 * half_w, uv, r)
        a.quad(a0 - m0 * half_h + s0 * half_w, a0 - m0 * half_h - s0 * half_w, a1 - m1 * half_h - s1 * half_w, a1 - m1 * half_h + s1 * half_w, uv, r)
        a.quad(a0 + s0 * half_w + m0 * half_h, a0 + s0 * half_w - m0 * half_h, a1 + s1 * half_w - m1 * half_h, a1 + s1 * half_w + m1 * half_h, uv, r)
        a.quad(a0 - s0 * half_w - m0 * half_h, a0 - s0 * half_w + m0 * half_h, a1 - s1 * half_w + m1 * half_h, a1 - s1 * half_w - m1 * half_h, uv, r)


def _arch_z(t: float) -> float:
    return ZT + 1.0 + RISE * 4 * t * (1 - t)


def build(s: Sheet, mat) -> Acc:
    a = Acc()
    ch, white = s.uv("chequer"), s.uv("white")
    # piers (abutments at both ends) with the water line at their foot
    for k in range(SPANS + 1):
        x = k * SPAN
        a.box(x - 1.0, 0.6, 0.0, x + 1.0, W - 0.6, ZB + 0.02, s.uv("pier"), rep_w=3, rep_h=1)
    # deck slab: concrete fascia, asphalt carriageways, paved footpaths and median with striped kerbs
    a.box(0, 0, ZB, LEN, W, ZT, s.uv("fascia"), top=False, bottom=True, rep_w=30)
    a.floor(0, 2.5, LEN, 8.5, ZT, s.uv("asphalt"), (60, 1))
    a.floor(0, 9.5, LEN, 15.5, ZT, s.uv("asphalt"), (60, 1))
    kerb = s.uv("kerb")
    a.floor(0, 0, LEN, 2.5, ZT + 0.18, s.uv("pavers"), (46, 1))
    a.floor(0, 15.5, LEN, W, ZT + 0.18, s.uv("pavers"), (46, 1))
    a.wall((LEN, 2.5), (0, 2.5), ZT, ZT + 0.18, kerb, 46, 1)
    a.wall((0, 15.5), (LEN, 15.5), ZT, ZT + 0.18, kerb, 46, 1)
    a.floor(0, 8.5, LEN, 9.5, ZT + 0.3, s.uv("pavers"), (46, 1))
    a.wall((0, 8.5), (LEN, 8.5), ZT, ZT + 0.3, kerb, 46, 1)
    a.wall((LEN, 9.5), (0, 9.5), ZT, ZT + 0.3, kerb, 46, 1)
    a.wall((0, 8.5), (0, 9.5), ZT, ZT + 0.3, kerb)
    a.wall((LEN, 9.5), (LEN, 8.5), ZT, ZT + 0.3, kerb)
    # chequered tie beams along both outer edges, white balustrades along the footpaths
    a.wall((0, 0.0), (LEN, 0.0), ZT - 0.2, ZT + 1.0, ch, 110, 1)
    a.wall((LEN, 0.5), (0, 0.5), ZT + 0.18, ZT + 1.0, ch, 110, 1)
    a.wall((LEN, W), (0, W), ZT - 0.2, ZT + 1.0, ch, 110, 1)
    a.wall((0, W - 0.5), (LEN, W - 0.5), ZT + 0.18, ZT + 1.0, ch, 110, 1)
    a.floor(0, 0.0, LEN, 0.5, ZT + 1.0, white, (10, 1))
    a.floor(0, W - 0.5, LEN, W, ZT + 1.0, white, (10, 1))
    for y in (1.0, W - 1.0):
        a.panel((0, y), (LEN, y), ZT + 0.18, ZT + 1.15, s.uv("balustrade"), 46, 1)
    # arches: two chequered ribs per span, hangers, pedestals at the piers
    SEG = 10
    for k in range(SPANS):
        x0 = k * SPAN
        for y in (0.25, W - 0.25):
            pts = [(x0 + i / SEG * SPAN, y, _arch_z(i / SEG)) for i in range(SEG + 1)]
            _sweep(a, pts, 0.25, 0.4, ch, 2)
            for j in range(1, 10):
                t = j / 10
                xh = x0 + t * SPAN
                a.box(xh - 0.07, y - 0.07, ZT + 1.0, xh + 0.07, y + 0.07, _arch_z(t) - 0.35, white, top=False)
    for k in range(SPANS + 1):
        x = k * SPAN
        for y in (0.25, W - 0.25):
            a.box(x - 0.6, y - 0.45, ZT - 0.2, x + 0.6, y + 0.45, ZT + 1.6, ch)
    # double-arm lamp posts on the median at mid-span
    for k in range(SPANS):
        x = k * SPAN + SPAN / 2
        a.pole(x, 9.0, ZT + 0.3, ZT + 9.5, 0.09, s.uv("steel"))
        a.box(x - 0.05, 7.6, ZT + 9.2, x + 0.05, 10.4, ZT + 9.32, s.uv("steel"))
        a.box(x - 0.2, 7.3, ZT + 9.05, x + 0.2, 7.9, ZT + 9.25, s.uv("lamp"), bottom=True)
        a.box(x - 0.2, 10.1, ZT + 9.05, x + 0.2, 10.7, ZT + 9.25, s.uv("lamp"), bottom=True)
    return a
