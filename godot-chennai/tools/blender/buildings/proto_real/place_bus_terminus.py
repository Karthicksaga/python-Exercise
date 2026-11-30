"""A big city bus terminus, 96 x 60 m, of the kind Chennai's mofussil (long-distance) and suburban
termini are: a wide gateway portal on two pylons with a name board across it, a walled concrete apron
with ten bus bays marked on it, a long raised passenger platform under one continuous flat canopy
(bay-number plates on its fascia, concrete benches, dustbins, a railing between the bays), and a
two-storey administration and ticket block along the back with a porch over the booking hall, a
time-table board and a rooftop water tank. No buses here (`PlaceProps` stands some in the bays, the
game has the models). Estimated from photographs of such termini; no real place, no names (the
board's words come from the map).
Origin: the street-side west corner; the street is to the south (-Y); buses come in through the gate,
swing round and nose in to the platform (the bays run north-south, their noses at y = 37.7).
Same atlas as the bus stand (`place_bus_stand.paint`)."""
from __future__ import annotations

import math

import place_bus_stand as stand
from proto_lib import Acc, Sheet

NAME = "proto_bus_terminus"


class Plan:
    """One size of terminus: `bays` bays of 8 m across a W x D m compound, buses in bays 24 m deep (the
    compact one 16 m) from the street side up to the platform, the booking block behind it."""

    def __init__(self, bays: int, depth: float, bay_depth: float, gate_half: float, admin_depth: float) -> None:
        self.bays = bays
        self.bay_w = 8.0
        self.W = bays * 8.0 + 16.0
        self.D = depth
        self.platform_y1 = depth - admin_depth - 4.0
        self.platform_y0 = self.platform_y1 - 7.0
        self.bay_y0 = self.platform_y0 - bay_depth
        self.bay_x0 = 8.0
        self.admin_y0 = self.platform_y1 + 2.0
        self.admin_y1 = depth - 2.0
        self.gate = (self.W / 2 - gate_half, self.W / 2 + gate_half)

    def collisions(self) -> list:
        g, W, D = self.gate, self.W, self.D
        return [
            ("COL_pylon_w", g[0] - 0.9, 0.4, 0.0, g[0] + 0.9, 1.6, 12.0),
            ("COL_pylon_e", g[1] - 0.9, 0.4, 0.0, g[1] + 0.9, 1.6, 12.0),
            ("COL_admin", 6.0, self.admin_y0, 0.0, W - 6.0, self.admin_y1, 7.4),
            ("COL_kerb", 6.0, self.platform_y0 - 0.4, 0.0, W - 6.0, self.platform_y0, 0.3),
            ("COL_compound_n", 0.0, D - 0.2, 0.0, W, D, 1.8),
            ("COL_compound_e", W - 0.2, 0.0, 0.0, W, D, 1.8),
            ("COL_compound_w", 0.0, 2.0, 0.0, 0.2, D, 1.8),
        ]


# The full terminus (10 bays, 96 x 60 m) and the compact one for crowded plots (6 bays, 64 x 42 m).
FULL = Plan(10, 60.0, 24.0, 10.0, 11.0)
SMALL = Plan(6, 42.0, 16.0, 6.5, 9.0)
SIZE = (FULL.W, FULL.D)
COLLISIONS = FULL.collisions()


def paint(s: Sheet) -> None:
    stand.paint(s)


def build(s: Sheet, mat) -> Acc:
    return build_plan(s, mat, FULL)


def build_plan(s: Sheet, mat, P: Plan) -> Acc:
    a = Acc()
    W, D = P.W, P.D
    BAYS, BAY_W, BAY_X0, BAY_Y0 = P.bays, P.bay_w, P.bay_x0, P.bay_y0
    PLATFORM_Y0, PLATFORM_Y1, ADMIN_Y0, ADMIN_Y1, GATE_X = P.platform_y0, P.platform_y1, P.admin_y0, P.admin_y1, P.gate
    yellow, conc, latt = s.uv("yellow"), s.uv("concrete"), s.uv("lattice")
    steel, comp = s.uv("steel"), s.uv("compound")
    # the apron, the verge outside the south edge, the platform's pavement
    a.floor(0, 0, W, D, 0.01, s.uv("apron"), (16, 10))
    a.floor(-3, -4, W + 3, 0, 0.0, s.uv("verge"), (20, 1))
    a.floor(6.0, PLATFORM_Y0, W - 6.0, PLATFORM_Y1, 0.16, s.uv("pavement"), (max(2, int(W / 4)), 2))
    a.box(6.0, PLATFORM_Y0 - 0.05, 0.0, W - 6.0, PLATFORM_Y0 + 0.05, 0.16, s.uv("kerb"), rep_w=int(W * 0.6))  # platform edge
    a.box(6.0, PLATFORM_Y0 - 0.4, 0.0, W - 6.0, PLATFORM_Y0, 0.3, s.uv("kerb"), rep_w=int(W * 0.58))            # yellow-black kerb
    # bay markings: a white line between bays and a stop line, plus the wide in-and-out lane lines
    for i in range(BAYS + 1):
        x = BAY_X0 + i * BAY_W
        a.floor(x - 0.08, BAY_Y0, x + 0.08, PLATFORM_Y0 - 0.5, 0.02, s.uv("marking"))
    a.floor(BAY_X0, BAY_Y0, BAY_X0 + BAYS * BAY_W, BAY_Y0 + 0.15, 0.02, s.uv("marking"), (12, 1))
    a.floor(2.0, 5.0, W - 2.0, 5.15, 0.02, s.uv("marking"), (14, 1))
    # the gateway portal: two pylons with plinths and fins, a deep fascia beam between them with the
    # name board, a lattice parapet
    for px in GATE_X:
        a.box(px - 0.8, 0.5, 0.0, px + 0.8, 1.5, 11.8, yellow, top=False, rep_h=3)
        a.box(px - 1.0, 0.35, 11.75, px + 1.0, 1.65, 12.0, yellow)
        a.box(px - 0.8, 0.3, 0.0, px + 0.8, 1.7, 0.6, yellow)             # plinth
        d = 1 if px > W / 2 else -1
        for z in (6.2, 7.4, 8.6):
            x0, x1 = px + d * 0.8, px + d * 3.2
            a.box(min(x0, x1), 0.7, z, max(x0, x1), 1.3, z + 0.3, yellow)
    a.box(GATE_X[0] + 0.8, 0.45, 7.4, GATE_X[1] - 0.8, 1.55, 9.2, yellow, rep_w=8)
    a.box(GATE_X[0] + 0.8, 0.55, 9.2, GATE_X[1] - 0.8, 1.45, 9.6, latt, rep_w=8)
    # the name board above the beam, between the pylons, readable from both sides
    a.panel((GATE_X[0] + 1.0, 1.0), (GATE_X[1] - 1.0, 1.0), 9.8, 11.2, s.uv("name"))
    # the passenger platform's canopy: a continuous slab on round columns, fascia on all four sides,
    # a bay-number plate over each bay on the south fascia
    cx0, cx1, cy0, cy1, zs = 4.0, W - 4.0, PLATFORM_Y0 - 1.3, PLATFORM_Y1 + 0.4, 4.2
    a.box(cx0, cy0, zs, cx1, cy1, zs + 0.3, conc, bottom=True, rep_w=24)
    a.box(cx0, cy0, zs - 0.7, cx1, cy0 + 0.05, zs, s.uv("fascia"), rep_w=BAYS)
    a.box(cx0, cy1 - 0.05, zs - 0.7, cx1, cy1, zs, s.uv("fascia"), rep_w=14)
    a.box(cx0, cy0, zs - 0.7, cx0 + 0.05, cy1, zs, s.uv("fascia"), rep_w=3)
    a.box(cx1 - 0.05, cy0, zs - 0.7, cx1, cy1, zs, s.uv("fascia"), rep_w=3)
    colm = s.uv("colm")
    n_col = max(4, int(W / 6.5))
    for i in range(n_col):
        x = cx0 + 1.0 + i * (cx1 - cx0 - 2.0) / (n_col - 1)
        for y in (PLATFORM_Y0 + 0.9, PLATFORM_Y1 - 0.9):
            a.cylinder(x, y, 0.16, zs, 0.27, colm, 8, top=False)
    # benches along the platform's middle in four-bay-long runs, railings between the bays, bins
    for i in range(BAYS):
        x0 = BAY_X0 + i * BAY_W
        a.box(x0 + 1.4, PLATFORM_Y0 + 2.6, 0.16, x0 + 6.6, PLATFORM_Y0 + 3.1, 0.6, s.uv("bench"), rep_w=3)
        a.box(x0 + 1.4, PLATFORM_Y0 + 4.2, 0.16, x0 + 6.6, PLATFORM_Y0 + 4.7, 0.6, s.uv("bench"), rep_w=3)
        if i > 0:
            a.panel((x0, PLATFORM_Y0 + 0.6), (x0, PLATFORM_Y0 + 2.2), 0.16, 1.1, s.uv("railing"), 2, 1)
    for i in range(max(2, BAYS // 3)):
        a.cylinder(BAY_X0 + 4.0 + i * 20.0, PLATFORM_Y0 + 6.2, 0.16, 0.9, 0.28, s.uv("bin"), 8)
    # the administration and booking block: two storeys, a flat roof with a parapet, windows along
    # both floors on the platform side, a projecting porch over the booking hall, boards
    ax0, ax1 = 6.0, W - 6.0
    a.box(ax0 - 0.2, ADMIN_Y0 - 0.2, 0.0, ax1 + 0.2, ADMIN_Y1 + 0.2, 0.16, conc)
    for z0, z1 in ((0.16, 3.6), (3.7, 7.1)):
        a.wall((ax0, ADMIN_Y0), (ax1, ADMIN_Y0), z0, z1, s.uv("bay"), 14, 1)            # platform face: windows
        a.wall((ax1, ADMIN_Y0), (ax1, ADMIN_Y1), z0, z1, s.uv("wall"), 4, 1)
        a.wall((ax1, ADMIN_Y1), (ax0, ADMIN_Y1), z0, z1, s.uv("wall"), 14, 1)
        a.wall((ax0, ADMIN_Y1), (ax0, ADMIN_Y0), z0, z1, s.uv("wall"), 4, 1)
    a.box(ax0 - 0.2, ADMIN_Y0 - 0.2, 3.6, ax1 + 0.2, ADMIN_Y1 + 0.2, 3.75, conc, bottom=True, rep_w=20)   # first-floor slab
    a.box(ax0 - 0.2, ADMIN_Y0 - 0.2, 7.1, ax1 + 0.2, ADMIN_Y1 + 0.2, 7.3, conc, bottom=True, rep_w=20)   # roof
    a.box(ax0 - 0.2, ADMIN_Y0 - 0.2, 7.3, ax1 + 0.2, ADMIN_Y0 - 0.05, 7.9, s.uv("fascia"), rep_w=12)     # parapet
    a.box(ax0 - 0.2, ADMIN_Y1 + 0.05, 7.3, ax1 + 0.2, ADMIN_Y1 + 0.2, 7.9, comp, rep_w=12)
    # booking-hall porch (middle), deeper canopy on two columns, the hall's own name board
    px0, px1 = W / 2 - 8.0, W / 2 + 8.0
    a.box(px0, ADMIN_Y0 - 3.0, 3.7, px1, ADMIN_Y0, 3.95, conc, bottom=True, rep_w=5)
    a.box(px0, ADMIN_Y0 - 3.0, 3.0, px1, ADMIN_Y0 - 2.95, 3.7, s.uv("fascia"), rep_w=4)
    for x in (px0 + 0.6, px1 - 0.6):
        a.cylinder(x, ADMIN_Y0 - 2.6, 0.16, 3.7, 0.25, colm, 8, top=False)
    a.panel((px0 + 1.0, ADMIN_Y0 - 3.05), (px1 - 1.0, ADMIN_Y0 - 3.05), 4.05, 5.4, s.uv("name"))
    if W > 80:
        a.panel((ax0 + 6.0, ADMIN_Y0 - 0.02), (ax0 + 12.5, ADMIN_Y0 - 0.02), 1.0, 2.3, s.uv("timetable"))
        a.panel((ax1 - 12.5, ADMIN_Y0 - 0.02), (ax1 - 6.0, ADMIN_Y0 - 0.02), 1.0, 2.3, s.uv("timetable"))
    # rooftop water tanks on a stand
    for tx in (14.0, W - 16.0):
        a.box(tx, ADMIN_Y1 - 4.0, 7.3, tx + 1.2, ADMIN_Y1 - 2.8, 8.2, conc)
        a.box(tx - 0.05, ADMIN_Y1 - 4.05, 8.2, tx + 1.25, ADMIN_Y1 - 2.75, 9.4, s.uv("tank"), steel)
    # tea and snack kiosks at both ends of the apron: a box with a lean-to sheet roof
    for kx in (10.0, W - 14.0):
        a.box(kx, 8.0, 0.0, kx + 4.0, 11.0, 2.4, s.uv("wall"), rep_w=2)
        a.lean_to(kx - 0.5, 7.4, kx + 4.5, 11.4, 2.4, 3.0, s.uv("sheet"), "n", (2, 2), under=True)
        a.panel((kx + 0.4, 7.35), (kx + 3.6, 7.35), 2.5, 3.3, s.uv("name"))
    # the compound walls (north, east, west beyond the gate) with piers, tall lamp masts
    a.box(0.0, D - 0.2, 0.0, W, D, 1.8, comp, rep_w=int(W / 3))
    a.box(W - 0.2, 0.0, 0.0, W, D, 1.8, comp, rep_w=int(D / 3))
    a.box(0.0, 2.0, 0.0, 0.2, D, 1.8, comp, rep_w=int(D / 3))
    for i in range(int(W / 6) + 1):
        a.box(i * 6.0 - 0.15, D - 0.3, 0.0, i * 6.0 + 0.15, D + 0.1, 2.05, comp)
    for lx in [12.0 + k * 24.0 for k in range(int((W - 12.0) / 24.0) + 1)]:
        ly = BAY_Y0 + 6.0
        a.pole(lx, ly, 0.0, 11.0, 0.13, steel, top=True)
        a.box(lx - 0.8, ly - 0.2, 10.6, lx + 0.8, ly + 0.2, 10.85, steel)
    return a
