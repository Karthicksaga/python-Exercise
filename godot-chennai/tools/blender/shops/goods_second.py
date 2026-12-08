"""The second tier of shop kinds, in the same form as ``goods_first``: ``kind(a, src, lod)``."""
from __future__ import annotations

import math

import geo
import parts as P
from geo import TAU
from parts import TOP


def fit(m, longest):
    return longest / max(m.size)


def upright(a, src, asset, tris, pos, longest, roll=0.0):
    """A flat tool hung on a wall, its face to the street, whatever way it was scanned."""
    m = src.model(asset, tris)
    k = fit(m, longest)
    if m.size[1] < m.size[2]:  # lying flat: stand it up (its length along z becomes height)
        a.model(m, pos, 0.0, k, math.pi / 2, roll)
    else:
        a.model(m, (pos[0], pos[1] - m.size[1] * k / 2, pos[2]), 0.0 if m.size[0] >= m.size[2] else math.pi / 2, k)


def lying(a, src, asset, tris, pos, longest, yaw=0.0):
    m = src.model(asset, tris)
    k = fit(m, longest)
    a.model(m, pos, yaw, k)


# ------------------------------------------------------------------ bakery

def loaf(a, x, y, z, length, lod, yaw=0.0):
    a.push((x, y, z), yaw)
    h, w = 0.095, 0.065
    section = ((-w, 0.0), (w, 0.0), (w, h * 0.6), (w * 0.55, h), (-w * 0.55, h), (-w, h * 0.6))
    rings = [[(t, py, -pz) for pz, py in section] for t in (-length / 2, length / 2)]
    a.loft(rings, "bread", cap0=True, cap1=True)
    a.pop()


def glass_case(a, x0, x1, z0, z1, y, h, shelf_y=None, lod=0):
    """A frame-only showcase (the shared material is opaque, so the panes are left out)."""
    for x in (x0, x1):
        for z in (z0, z1):
            a.box(x - 0.012, x + 0.012, y, y + h, z - 0.012, z + 0.012, "steel", "fblr")
    for z in (z0, z1):
        a.box(x0, x1, y + h - 0.01, y + h + 0.012, z - 0.012, z + 0.012, "steel", "fbtu")
    for x in (x0, x1):
        a.box(x - 0.012, x + 0.012, y + h - 0.01, y + h + 0.012, z0, z1, "steel", "lrtu")
    a.box(x0, x1, y, y + 0.01, z0, z1, "sw:white", "ft")
    if shelf_y:
        a.box(x0, x1, shelf_y - 0.012, shelf_y, z0, z1, "sw:glass", "ftu")
    if lod == 0:
        for k in (0.12, 0.62):
            xa = x0 + (x1 - x0) * k
            a.quad((xa, y + 0.03, z1 + 0.014), (xa + 0.025, y + 0.03, z1 + 0.014), (xa + 0.2, y + h - 0.04, z1 + 0.014), (xa + 0.175, y + h - 0.04, z1 + 0.014), "sw:lamp")


def bakery(a, src, lod):
    bun = src.model("hamburger_buns", 44 if lod == 0 else 12, (0,))
    cro = src.model("croissant", 70 if lod == 0 else 12)
    cake1 = src.model("strawberry_chocolate_cake", 260 if lod == 0 else 30)
    cake2 = src.model("carrot_cake", 220 if lod == 0 else 30)
    glass_case(a, -1.24, 0.62, -0.64, -0.17, TOP, 0.4, TOP + 0.2, lod)
    for i in range(10 if lod == 0 else 4):
        a.model(bun, (-1.13 + i * (0.12 if lod == 0 else 0.3), TOP + 0.01, -0.3), i * 0.7, fit(bun, 0.11))
        a.model(cro, (-1.13 + i * (0.12 if lod == 0 else 0.3), TOP + 0.01, -0.5), 1.2 + i * 0.2, fit(cro, 0.13))
    for i, (m, x) in enumerate(((cake1, -1.0), (cake2, -0.62), (cake1, -0.24), (cake2, 0.14), (cake1, 0.45))):
        a.cyl(x, TOP + 0.2, -0.42, 0.14, 0.012, 8, "sw:white")
        a.model(m, (x, TOP + 0.212, -0.42), i, fit(m, 0.25))
    P.jar(a, 0.82, TOP, -0.46, 0.11, 0.3, "jar_biscuit", lod=lod)
    P.jar(a, 1.0, TOP, -0.3, 0.085, 0.24, "jar_candy", lod=lod)
    # bread racks at the back
    P.shelf(a, -1.55, 1.55, -2.69, -2.3, (0.6, 1.05, 1.5, 1.95), lod=lod)
    r = geo.rng(3)
    for i in range(8):
        x = -1.33 + i * 0.38
        loaf(a, x, 1.05, -2.48, 0.3, lod, math.pi / 2 + r.uniform(-0.1, 0.1))
        if i % 2 == 0:
            loaf(a, x + 0.02, 1.145, -2.5, 0.26, lod, math.pi / 2)
        P.tray(a, x, 1.5, -2.47, 0.34, 0.3, 0.04, "bread")
        for j in range(3 if lod == 0 else 1):
            a.model(bun, (x - 0.09 + j * 0.09, 1.52, -2.46 + (j % 2) * 0.05), j * 2.0, fit(bun, 0.11))
        if i % 3 == 2:
            P.jar(a, x, 1.95, -2.5, 0.12, 0.3, "jar_biscuit", lod=lod)
        else:
            a.cbox(x, 1.95, -2.5, 0.28, 0.16, 0.28, "sw:white" if i % 2 else "sw:pink")
            a.box(x - 0.141, x + 0.141, 2.0, 2.03, -2.36, -2.358, "sw:gold", "f")
        loaf(a, x, 0.6, -2.46, 0.28, lod, math.pi / 2)
    # a side rack of packed bread and puffs on the left
    for y in (0.55, 1.0, 1.45):
        a.box(-1.58, -1.22, y - 0.025, y, -2.15, -0.95, "wood", "fbrtu")
        for i in range(4):
            if (i + int(y * 3)) % 2:
                loaf(a, -1.4, y, -1.95 + i * 0.29, 0.26, lod, math.pi / 2)
            else:
                a.cbox(-1.4, y, -1.95 + i * 0.29, 0.22, 0.15, 0.22, "packets", frac=(0.25 * i, 0.0, 0.25 * i + 0.25, 0.25))
    for z in (-2.15, -0.98):
        a.box(-1.26, -1.22, 0.0, 1.45, z, z + 0.03, "wood_dark", "fbr")
    P.table(a, 1.22, 0.32, 0.56, 0.42, 0.7, lod=lod)
    for i in range(3):
        for j in range(3 - i):
            loaf(a, 1.22 - 0.13 + (j + i * 0.5) * 0.14, 0.7 + i * 0.095, 0.32, 0.28, lod, math.pi / 2)


# ------------------------------------------------------------------ textiles

FABRICS = ("fab_jacquard", "fab_quatrefoil", "fab_gingham", "fab_linen", "fab_pattern5", "fab_pattern7", "fab_satin")


def bolt(a, x, y, z, w, h, cell, lod):
    """A bolt of cloth lying on a shelf, its folded end to the street."""
    a.push((x, y, z))
    section = ((-w / 2, h * 0.2), (-w / 2 + h * 0.2, 0.0), (w / 2 - h * 0.2, 0.0), (w / 2, h * 0.2), (w / 2, h * 0.8),
               (w / 2 - h * 0.2, h), (-w / 2 + h * 0.2, h), (-w / 2, h * 0.8))
    if lod:
        section = section[1:3] + section[5:7]
    rings = [[(px, py, t) for px, py in section] for t in (-0.18, 0.18)]
    a.loft(rings, cell, cap1=True, frac=(0.0, 0.0, 0.5, 1.0))
    a.pop()


def drape(a, x, z, top, bottom, width, cell, lod, phase=0.0):
    nu, nv = (5, 4) if lod == 0 else (2, 1)
    a.grid((x - width / 2, bottom, z), (width, 0, 0), (0, top - bottom, 0), nu, nv, cell, repeat=False,
           offset=lambda u, v: (0.0, 0.0, 0.028 * math.sin(u * 9.0 + phase) * (1.0 - v * 0.7)), both=True)


def textiles(a, src, lod):
    r = geo.rng(9)
    for y in (0.35, 0.78, 1.21, 1.64, 2.07):
        a.box(-1.56, 1.56, y - 0.03, y, -2.69, -2.3, "wood", "ftu")
        x = -1.52
        k = int(y * 10)
        while x < 1.38:
            w = 0.19 + 0.08 * r.random()
            for j in range(2 if y < 2.0 else 1):
                bolt(a, x + w / 2, y + j * 0.12, -2.48, w, 0.115, FABRICS[(k + j * 3) % 7], lod)
            x += w + 0.015
            k += 1
    for x in (-1.58, -0.53, 0.52, 1.55):
        a.box(x, x + 0.03, 0.0, 2.2, -2.33, -2.3, "wood_dark", "flr")
    # folded saris on the counter, one opened over the edge
    for s in range(5):
        x = -1.08 + s * 0.4
        for j in range(4 - s % 2):
            a.cbox(x, TOP + j * 0.045, -0.43, 0.32, 0.043, 0.38, FABRICS[(s * 2 + j) % 7], ry=r.uniform(-0.07, 0.07), frac=(0, 0, 1, 0.8))
            if lod == 0:
                a.box(x - 0.15, x + 0.15, TOP + j * 0.045 + 0.016, TOP + j * 0.045 + 0.028, -0.239, -0.238, "sw:gold", "f")
    a.quad((-0.24, TOP + 0.002, -0.13), (0.14, TOP + 0.002, -0.13), (0.14, TOP + 0.004, -0.4), (-0.24, TOP + 0.004, -0.4), "fab_jacquard")
    a.quad((-0.24, 0.62, -0.075), (0.14, 0.62, -0.075), (0.14, TOP + 0.002, -0.095), (-0.24, TOP + 0.002, -0.095), "fab_jacquard", both=True)
    # lengths hung from a rod at the front's sides
    a.tube([(-1.56, 2.24, -0.04), (1.56, 2.24, -0.04)], 0.012, 4, "steel")
    for i, (x, bottom, cell) in enumerate(((-1.37, 0.9, "fab_jacquard"), (-1.0, 1.35, "fab_quatrefoil"), (-0.66, 1.78, "fab_linen"),
                                            (0.72, 1.82, "fab_satin"), (1.05, 1.8, "fab_pattern5"), (1.37, 1.74, "fab_gingham"))):
        drape(a, x, -0.04 - (i % 2) * 0.03, 2.24, bottom, 0.32, cell, lod, i * 1.7)
        a.box(x - 0.16, x + 0.16, bottom, bottom + 0.035, -0.012 - (i % 2) * 0.03, -0.01 - (i % 2) * 0.03, "sw:gold", "f")
    # a side shelf of folded stacks
    for y in (0.5, 1.05, 1.55):
        a.box(-1.58, -1.22, y - 0.025, y, -2.2, -0.95, "wood", "fbrtu")
        for i in range(3):
            for j in range(3 if lod == 0 else 1):
                a.cbox(-1.4, y + j * 0.055, -1.98 + i * 0.4, 0.3, 0.05 if lod == 0 else 0.16, 0.34, FABRICS[(i * 2 + j + int(y * 2)) % 7])
    for z in (-2.2, -0.98):
        a.box(-1.26, -1.22, 0.0, 1.55, z, z + 0.03, "wood_dark", "fbr")
    for i in range(4):
        bolt_x = 1.24 + (i % 2) * 0.2
        a.cyl(bolt_x, 0.0, 0.24 + (i // 2) * 0.2, 0.075, 0.95 - 0.1 * i, 8 if lod == 0 else 5, FABRICS[i + 1], cap_cell="sw:tan")


# ------------------------------------------------------------------ hardware

def tin_can(a, x, y, z, r, h, colour, lod):
    n = 10 if lod == 0 else 5
    a.cyl(x, y, z, r, h, n, "steel", cap_cell="steel")
    if lod == 0:
        a.lathe((x, y + h * 0.18, z), [(r + 0.002, 0.0), (r + 0.002, h * 0.62)], n, colour, cap1=False)


def coil(a, x, y, z, r, cell, lod, turns=3):
    n = 12 if lod == 0 else 6
    for k in range(turns if lod == 0 else 1):
        rr = r - k * 0.016
        a.tube([(x + rr * math.cos(TAU * i / n), y + rr * math.sin(TAU * i / n), z + k * 0.018) for i in range(n + 1)], 0.014, 4, cell)


def hardware(a, src, lod):
    # a pegboard of tools on the back wall
    a.box(-1.55, 0.15, 1.15, 2.3, -2.69, -2.665, "sw:cream", "fblrtu")
    tools = (("pipe_wrench", 260, 0.46), ("adjustable_wrench", 160, 0.34), ("combination_wrench", 90, 0.32), ("cross_pein_hammer", 120, 0.38),
             ("cross_pein_hammer", 130, 0.3), ("screwdrivers_02", 180, 0.3))
    for i in range(10):
        asset, tris, size = tools[i % 6]
        x, y = -1.38 + (i % 6) * 0.28, 2.0 - (i // 6) * 0.55
        if lod == 0:
            upright(a, src, asset, tris * 2 // 3 if i < 6 else tris // 3, (x, y, -2.64), size)
        else:
            a.box(x - 0.025, x + 0.025, y - size / 2, y + size / 2, -2.665, -2.65, "sw:charcoal", "f")
    for x, y in ((-1.1, 1.17), (-0.35, 1.72)):
        coil(a, x, y + 0.2, -2.64, 0.15, "rubber" if y < 1.5 else "sw:yellow", lod, 2)
    # paint tins and boxes on shelves
    P.shelf(a, 0.22, 1.56, -2.69, -2.38, (0.55, 1.0, 1.45, 1.9), "steel", "steel", lod=lod)
    colours = ("sw:blue", "sw:red", "sw:cream", "sw:teal", "sw:yellow", "sw:green")
    for level, y in enumerate((0.55, 1.0, 1.45)):
        for i in range(6):
            tin_can(a, 0.34 + i * 0.22, y, -2.53, 0.09, 0.2, colours[(i + level * 2) % 6], lod)
            if level == 0 and i % 2 == 0:
                tin_can(a, 0.34 + i * 0.22, y + 0.2, -2.53, 0.08, 0.17, colours[(i + 3) % 6], lod)
    for i in range(4):
        a.cbox(0.4 + i * 0.33, 1.9, -2.53, 0.29, 0.2, 0.24, "cartons", frac=(0.25 * i, 0.0, 0.25 * i + 0.25, 0.25))
    P.table(a, -0.72, -2.38, 1.6, 0.52, 0.85, "wood_dark", lod=lod)
    box = src.model("metal_toolbox", 300 if lod == 0 else 40)
    a.model(box, (-1.15, 0.85, -2.38), 0.1, fit(box, 0.5))
    if lod == 0:
        lying(a, src, "measuring_tape_01", 120, (-0.7, 0.85, -2.28), 0.11, 0.4)
        sprays = src.model("spray_paint_bottles", 240)
        a.model(sprays, (-0.3, 0.85, -2.38), 0.2, 0.25 / sprays.size[1])
    for i in range(3):
        a.cbox(-1.35 + i * 0.5, 0.0, -2.36, 0.42, 0.34, 0.36, "cartons", frac=(0.25 * i, 0.25, 0.25 * i + 0.25, 0.5))
    # counter: toolbox, tape, nails in tubs, sprays
    a.model(box, (-0.95, TOP, -0.45), -0.15, fit(box, 0.5))
    for i, colour in enumerate(("sw:charcoal", "sw:silver", "sw:brown", "sw:charcoal")):
        a.lathe((-0.45 + i * 0.24, TOP, -0.35), [(0.08, 0.0), (0.1, 0.1)], 8 if lod == 0 else 5, "sw:red" if i % 2 else "sw:blue", cap1=True, cap_cell=colour)
    if lod == 0:
        lying(a, src, "measuring_tape_01", 120, (0.62, TOP, -0.45), 0.12, -0.5)
        sprays = src.model("spray_paint_bottles", 240)
        a.model(sprays, (0.92, TOP, -0.48), -0.4, 0.24 / sprays.size[1])
    # the ladder against the left wall, pipes stood at the left of the front, cement at the right
    ladder = src.model("wooden_ladder", 240 if lod == 0 else 60)
    k = 1.95 / ladder.size[1]
    a.model(ladder, (-1.38, 0.0, -1.35), math.pi / 2, (min(k, 0.55 / ladder.size[0]), k, min(k, 0.3 / ladder.size[2])))
    for i in range(8 if lod == 0 else 4):
        x, z = -1.5 + (i % 4) * 0.075, 0.16 + (i // 4) * 0.075
        a.tube([(x, 0.0, z + 0.14), (x + 0.02, 2.02 + 0.05 * (i % 3), z - 0.08)], 0.028, 6 if lod == 0 else 4,
               "sw:white" if i % 3 else "sw:grey", caps=True)
    bag = src.model("cement_bag", 120 if lod == 0 else 30)
    k = 0.64 / max(bag.size)
    for i in range(4):
        a.model(bag, (1.18 + 0.02 * (i % 2), i * bag.size[1] * k * 0.92, 0.38), 1.57 + 0.1 * (i - 1.5), k)
    coil(a, 0.72, 0.18, 0.28, 0.16, "sw:blue", lod, 2)
    # buckets hung at the right of the front
    for i, colour in enumerate(("sw:red", "sw:blue", "sw:green")):
        x, y = 1.22 + i * 0.13, 2.02 - i % 2 * 0.2
        P.hanging(a, x, -0.05, 2.35, y + 0.14)
        a.lathe((x, y - 0.06, -0.05), [(0.065, 0.0), (0.09, 0.17)], 8 if lod == 0 else 5, colour, cap0=True, cap1=False)


# ------------------------------------------------------------------ salon

def bottle(a, x, y, z, colour, h=0.2, lod=0):
    n = 7 if lod == 0 else 4
    a.lathe((x, y, z), [(0.033, 0.0), (0.035, h * 0.65), (0.014, h * 0.78), (0.014, h * 0.85)], n, colour, cap1=False)
    a.lathe((x, y + h * 0.85, z), [(0.017, 0.0), (0.017, h * 0.15)], n, "sw:white", cap1=True)


def salon(a, src, lod):
    """Stands without the shop counter: the first chair is seen straight from the street."""
    chair = src.model("BarberShopChair_01", 950 if lod == 0 else 200)
    k = 1.15 / chair.size[1]
    a.model(chair, (-1.02, 0.0, -0.62), -math.pi / 2, k)
    a.model(chair, (0.95, 0.0, -1.85), math.pi, k)
    colours = ("sw:blue_l", "sw:pink", "sw:lime", "sw:milk", "sw:teal", "sw:orange", "sw:purple")
    # the first chair's mirror and shelf on the left wall
    a.box(-1.6, -1.575, 1.05, 2.05, -1.2, -0.25, "wood_dark", "frtub")
    a.quad((-1.573, 1.1, -0.3), (-1.573, 1.1, -1.15), (-1.573, 2.0, -1.15), (-1.573, 2.0, -0.3), "mirror")
    a.box(-1.59, -1.38, 0.9, 0.94, -1.3, -0.15, "wood", "fbrtu")
    a.box(-1.59, -1.42, 0.0, 0.9, -1.25, -0.2, "ply_paint", "fbr")
    for i in range(7 if lod == 0 else 3):
        bottle(a, -1.47, 0.94, -1.2 + i * (0.16 if lod == 0 else 0.4), colours[(i + 2) % 7], 0.15 + 0.04 * (i % 3), lod)
    # two mirrors on the back wall with a long shelf under them
    for x in (-0.85, 0.85):
        a.box(x - 0.52, x + 0.52, 1.12, 2.22, -2.69, -2.665, "wood_dark", "fblrtu")
        a.quad((x - 0.46, 1.18, -2.662), (x + 0.46, 1.18, -2.662), (x + 0.46, 2.16, -2.662), (x - 0.46, 2.16, -2.662), "mirror")
    a.box(-1.56, 1.56, 0.94, 0.99, -2.69, -2.42, "wood", "flrtu")
    a.box(-1.56, 1.56, 0.0, 0.94, -2.66, -2.46, "ply_paint", "f")
    for i in range(14 if lod == 0 else 7):
        x = -1.45 + i * (0.2 if lod == 0 else 0.4)
        bottle(a, x, 0.99, -2.54 + (i % 3) * 0.04, colours[i % 7], 0.16 + 0.04 * (i % 3), lod)
    for i in range(3):
        a.cbox(1.38, 0.99 + i * 0.045, -2.52, 0.24, 0.044, 0.18, "sw:white" if i % 2 else "sw:sky")
    P.steel_pot(a, -0.05, 0.99, -2.52, 0.09, 0.09, 10 if lod == 0 else 5, lid=False)
    # chairs for those waiting, a fan on the wall
    seat = src.model("plastic_monobloc_chair_01", 320 if lod == 0 else 140)
    k = 0.76 / seat.size[1]
    a.model(seat, (1.08, 0.0, 0.44), -0.5, k)
    a.model(seat, (-1.18, 0.0, -1.95), math.pi / 2, k)
    n = 10 if lod == 0 else 5
    for i in range(3):
        a.push((1.55, 1.9, -1.2), 0.0, i * TAU / 3)
        a.quad((-0.02, 0.0, -0.05), (-0.02, 0.0, 0.05), (-0.02, 0.17, 0.08), (-0.02, 0.17, -0.03), "sw:sky", both=True)
        a.pop()
    ring = [(1.52, 1.9 + 0.2 * math.sin(TAU * i / n), -1.2 + 0.2 * math.cos(TAU * i / n)) for i in range(n + 1)]
    a.tube(ring, 0.008, 4, "sw:silver")
    # the turning pole by the opening
    a.cyl(-1.46, 1.35, 0.08, 0.055, 0.6, 8 if lod == 0 else 5, "sw:white")
    for i in range(10 if lod == 0 else 0):
        y = 1.38 + i * 0.055
        a.lathe((-1.46, y, 0.08), [(0.057, 0.0), (0.057, 0.025)], 8, "sw:red" if i % 2 else "sw:blue", cap1=False)
    for y in (1.3, 1.95):
        a.cyl(-1.46, y, 0.08, 0.07, 0.05, 8 if lod == 0 else 5, "steel", cap0=True)


# ------------------------------------------------------------------ tailor

def sewing_machine(a, x, z, ry, lod):
    """A treadle machine: wooden top on a cast iron frame, flywheel, treadle, black head."""
    a.push((x, 0, z), ry)
    a.box(-0.46, 0.46, 0.73, 0.77, -0.24, 0.24, "wood_dark", "fblrtu")
    a.box(0.2, 0.42, 0.6, 0.73, -0.2, 0.22, "wood", "fblru")
    n = 5 if lod == 0 else 3
    for sx in (-0.36, 0.36):
        a.tube([(sx, 0.016, 0.22), (sx, 0.2, 0.12), (sx, 0.55, 0.17), (sx, 0.73, 0.2)], 0.016, n, "sw:black")
        a.tube([(sx, 0.016, -0.22), (sx, 0.2, -0.12), (sx, 0.55, -0.17), (sx, 0.73, -0.2)], 0.016, n, "sw:black")
        a.tube([(sx, 0.2, -0.12), (sx, 0.2, 0.12)], 0.012, n, "sw:black")
    a.tube([(-0.36, 0.2, 0.0), (0.36, 0.2, 0.0)], 0.012, n, "sw:black")
    a.box(-0.22, 0.18, 0.1, 0.125, -0.13, 0.15, "sw:charcoal", "fblrtu")
    m = 14 if lod == 0 else 6
    a.tube([(-0.39, 0.42 + 0.2 * math.sin(TAU * i / m), 0.2 * math.cos(TAU * i / m)) for i in range(m + 1)], 0.014, n, "sw:black")
    for i in range(3):
        t = TAU * i / 3
        a.tube([(-0.39, 0.42, 0.0), (-0.39, 0.42 + 0.19 * math.sin(t), 0.19 * math.cos(t))], 0.008, 3, "sw:black")
    # the head: pillar, arm, face plate, needle bar, hand wheel, a spool
    a.box(0.14, 0.22, 0.77, 0.99, -0.05, 0.05, "sw:black", "fblr")
    a.box(-0.24, 0.22, 0.95, 1.04, -0.05, 0.05, "sw:black", "fblrtu")
    a.box(-0.28, -0.2, 0.85, 1.04, -0.055, 0.055, "sw:black", "fblrtu")
    a.box(-0.25, 0.22, 0.77, 0.795, -0.08, 0.08, "sw:black", "fblrt")
    a.box(-0.245, -0.235, 0.795, 0.85, -0.005, 0.005, "steel", "fblr")
    a.box(-0.18, 0.12, 0.975, 1.0, 0.05, 0.053, "sw:gold", "f")
    a.tube([(0.22, 0.98, 0.0), (0.27, 0.98, 0.0)], 0.06, 10 if lod == 0 else 5, "sw:charcoal", caps=True)
    a.cyl(0.05, 1.04, 0.0, 0.022, 0.06, 6, "sw:red")
    # cloth running under the needle
    a.quad((-0.44, 0.776, 0.2), (0.02, 0.776, 0.2), (0.02, 0.776, -0.12), (-0.44, 0.776, -0.12), "fab_gingham")
    a.quad((-0.464, 0.55, 0.2), (-0.464, 0.55, -0.12), (-0.464, 0.776, -0.12), (-0.464, 0.776, 0.2), "fab_gingham", both=True)
    a.pop()


def shirt(a, x, y, z, cell, lod):
    """A shirt on its hanger, hung from ``y``, its front to the street."""
    top = y - 0.09
    body = ((-0.13, top - 0.52), (0.13, top - 0.52), (0.14, top), (-0.14, top))
    a.quad(*[(x + px, py, z) for px, py in body], cell, both=True)
    for s in (-1, 1):
        p = [(x + s * 0.14, top, z), (x + s * 0.205, top - 0.09, z), (x + s * 0.18, top - 0.27, z), (x + s * 0.132, top - 0.14, z)]
        if s > 0:
            p = p[::-1]
        a.quad(*p, cell, both=True)
    a.tri((x - 0.06, top, z + 0.003), (x, top - 0.06, z + 0.003), (x, top, z + 0.003), "sw:white", both=True)
    a.tri((x, top, z + 0.003), (x, top - 0.06, z + 0.003), (x + 0.06, top, z + 0.003), "sw:white", both=True)
    if lod == 0:
        a.box(x - 0.006, x + 0.006, top - 0.5, top - 0.06, z + 0.001, z + 0.004, "sw:white", "f")
        a.tube([(x - 0.13, top - 0.01, z), (x, top + 0.04, z), (x + 0.13, top - 0.01, z)], 0.007, 3, "wood")
        a.tube([(x, top + 0.04, z), (x, y, z)], 0.003, 3, "steel")


def tailor(a, src, lod):
    sewing_machine(a, -0.98, -1.88, 0.15, lod)
    sewing_machine(a, 0.88, -2.18, -0.12, lod)
    P.stool(a, -0.9, -2.32, 0.46, "sw:blue", lod)
    P.stool(a, 0.95, -2.52, 0.46, "sw:red", lod)
    # cloth waiting on a high shelf, finished shirts on a rail below it
    P.shelf(a, -1.55, 1.55, -2.69, -2.42, (2.02,), "wood", "wood_dark", lod=lod, height=2.02)
    for i in range(12):
        bolt(a, -1.38 + i * 0.25, 2.02, -2.51, 0.22, 0.1, FABRICS[i % 7], lod)
        if i % 2:
            bolt(a, -1.36 + i * 0.25, 2.12, -2.51, 0.2, 0.09, FABRICS[(i + 3) % 7], 1)
    a.tube([(-1.5, 1.8, -2.6), (1.5, 1.8, -2.6)], 0.012, 4, "steel")
    for i in range(7):
        shirt(a, -1.25 + i * 0.42, 1.8, -2.6 + (i % 2) * 0.03, FABRICS[(i * 3 + 2) % 7], lod)
    # shirts hung at the front's sides
    a.tube([(-1.56, 2.32, -0.05), (1.56, 2.32, -0.05)], 0.011, 4, "steel")
    for i, x in enumerate((-1.36, -0.9, 1.33)):
        shirt(a, x, 2.32, -0.05, FABRICS[(i * 2 + 4) % 7], lod)
    # counter: folded cloth, a tape, thread spools, a pin cushion
    for s in range(3):
        for j in range(3):
            a.cbox(-1.05 + s * 0.37, TOP + j * 0.04, -0.43, 0.3, 0.038, 0.34, FABRICS[(s * 2 + j + 1) % 7], ry=0.05 * (j - 1))
    if lod == 0:
        lying(a, src, "measuring_tape_01", 150, (0.16, TOP, -0.35), 0.12, 0.7)
        for i in range(12):
            a.cyl(0.45 + (i % 6) * 0.055, TOP, -0.38 - (i // 6) * 0.06, 0.02, 0.055, 6, ("sw:red", "sw:blue", "sw:green", "sw:yellow", "sw:white", "sw:pink")[(i + i // 6) % 6])
        a.blob((0.9, TOP + 0.03, -0.38), 0.045, 0.03, 0.045, "sw:maroon", 7, 3)
    # a side shelf of parcels
    for y in (0.5, 1.0):
        a.box(-1.58, -1.24, y - 0.025, y, -1.4, -0.92, "wood", "fbrtu")
        for i in range(2):
            a.cbox(-1.41, y, -1.28 + i * 0.24, 0.28, 0.1, 0.2, FABRICS[(i + int(y * 4)) % 7])


# ------------------------------------------------------------------ flowers

def garland(a, x, z, top, length, cell, bead, lod, loop=0.0):
    """A garland hung from ``top``: beads of petals on a string; ``loop`` > 0 makes a U of it."""
    step = bead * 1.9 if lod == 0 else bead * 5
    if loop:
        n = max(3, int((2 * length + loop) / step))
        pts = []
        for i in range(n + 1):
            t = math.pi * i / n
            pts.append((x - loop / 2 * math.cos(t), top - length * math.sin(t) ** 0.7, z))
    else:
        n = max(2, int(length / step))
        pts = [(x, top - i * length / n, z) for i in range(n + 1)]
    for i, p in enumerate(pts):
        if lod == 0:
            a.blob(p, bead * 1.3, bead * 1.1, bead * 1.3, cell, 4, 2, (0.1, 0.1, 0.6, 0.6), yaw=i * 1.3, tilt=0.4 * (i % 3 - 1))
        else:
            a.blob(p, bead * 1.2, bead * 2.5, bead * 1.2, cell, 4, 2)


def blooms(cell, size):
    return P.ball(cell, size, size * 0.7, size, 5, 2, (0.1, 0.1, 0.55, 0.55), 0.7)


def flowers(a, src, lod):
    a.tube([(-1.56, 2.3, -0.04), (1.56, 2.3, -0.04)], 0.012, 4, "wood")
    for i, x in enumerate((-1.45, -1.32, -1.19, -1.06)):
        garland(a, x, -0.04, 2.27, (0.78, 0.62, 0.7, 0.45)[i], "marigold" if i % 2 == 0 else "jasmine", 0.028 if i % 2 == 0 else 0.019, lod)
    for i, x in enumerate((1.2, 1.33, 1.45)):
        garland(a, x, -0.04, 2.27, (0.45, 0.54, 0.5)[i], "jasmine" if i == 1 else "marigold", 0.02 if i == 1 else 0.027, lod)
    for i, x in enumerate((-0.56, 0.0, 0.56)):
        garland(a, x, -0.04, 2.28, 0.24, "marigold" if i % 2 == 0 else "jasmine", 0.022 if i % 2 == 0 else 0.017, lod, 0.4)
    # counter: baskets of loose flowers and coiled jasmine
    for x, r, cell, size in ((-0.98, 0.21, "marigold", 0.034), (-0.5, 0.2, "jasmine", 0.026), (-0.04, 0.2, "sw:red", 0.034), (0.4, 0.18, "sw:pink", 0.032)):
        P.basket(a, x, TOP, -0.42, r, 0.09, fill=cell, lod=lod)
        P.mound(a, x, TOP + 0.065, -0.42, r * 0.86, r * 0.86, 0.09, size * 3.15, blooms(cell, size * 1.6), cell, int(x * 30) + 90, lod)
    for k in range(3):
        n = 10 if lod == 0 else 6
        a.tube([(0.84 + (0.13 - k * 0.035) * math.cos(TAU * i / n), TOP + 0.02 + k * 0.022, -0.42 + (0.13 - k * 0.035) * math.sin(TAU * i / n)) for i in range(n + 1)],
               0.017, 4, "jasmine")
    # footpath: big baskets on low stands, potted plants
    for x, cell, size in ((-1.2, "marigold", 0.038), (1.18, "jasmine", 0.032)):
        P.table(a, x, 0.4, 0.5, 0.5, 0.32, lod=lod)
        P.basket(a, x, 0.32, 0.4, 0.3, 0.15, fill=cell, lod=lod)
        P.mound(a, x, 0.43, 0.4, 0.26, 0.26, 0.12, size * 3.2, blooms(cell, size * 1.65), cell, 17, lod)
    plant = src.model("potted_plant_04", 180 if lod == 0 else 60)
    for x, z, h, yaw in ((-0.68, 0.34, 0.45, 0.0), (0.66, 0.4, 0.36, 2.0), (-1.2, -1.3, 0.7, 1.0)):
        a.model(plant, (x, 0.0, z), yaw, h / plant.size[1])
    # the back: buckets of cut stems and a shelf with finished garlands on trays
    r = geo.rng(13)
    for i, (x, cell) in enumerate(((-1.2, "sw:red"), (-0.55, "sw:yellow"), (0.1, "sw:pink"), (0.75, "sw:white"), (1.32, "sw:orange"))):
        n = 10 if lod == 0 else 5
        a.lathe((x, 0.0, -2.3), [(0.13, 0.0), (0.17, 0.4)], n, "sw:blue" if i % 2 else "sw:red", cap1=True, cap_cell="sw:charcoal")
        for j in range(4 if lod == 0 else 3):
            tx, tz = x + r.uniform(-0.2, 0.2), -2.3 + r.uniform(-0.12, 0.14)
            ty = 0.72 + r.uniform(-0.08, 0.2)
            a.tube([(x + (tx - x) * 0.3, 0.36, -2.3 + (tz + 2.3) * 0.3), (tx, ty, tz)], 0.006, 3, "leaf")
            a.blob((tx, ty + 0.02, tz), 0.045, 0.032, 0.045, cell, 5, 2)
            if j % 3 == 0:
                a.tri((x, 0.45, -2.2), (tx - 0.1, ty - 0.12, tz + 0.04), (tx + 0.02, ty - 0.18, tz + 0.05), "leaf", both=True)
    P.shelf(a, -1.55, 1.55, -2.69, -2.42, (1.35, 1.85), "wood", "wood_dark", lod=lod)
    for i in range(6):
        x = -1.28 + i * 0.51
        P.tray(a, x, 1.35, -2.55, 0.42, 0.24, 0.03, "greens")
        P.mound(a, x, 1.36, -2.55, 0.19, 0.1, 0.07, 0.075, blooms("marigold" if i % 2 else "jasmine", 0.036), "marigold" if i % 2 else "jasmine", i, 1)
        if i % 2 == 0:
            garland(a, x, -2.43, 1.84, 0.28, "marigold", 0.024, 1, 0.34)
        a.cbox(x, 1.85, -2.55, 0.34, 0.14, 0.2, "wicker")


# ------------------------------------------------------------------ books and stationery

def book_row(a, x0, x1, y, z, h, seed, lod):
    r = geo.rng(seed)
    x = x0
    while x < x1 - 0.05:
        w = min(x1 - x, r.uniform(0.14, 0.34) if lod == 0 else 0.7)
        bh = h * r.uniform(0.72, 1.0)
        u = r.uniform(0.0, 0.6)
        a.box(x, x + w, y, y + bh, z - 0.09, z + 0.09, "wood_dark", "lrt")
        a.quad((x, y, z + 0.09), (x + w, y, z + 0.09), (x + w, y + bh, z + 0.09), (x, y + bh, z + 0.09), "books", (u, 0.12, u + min(0.4, w), 1.0))
        x += w + (0.05 if r.random() < 0.25 else 0.004)


def books(a, src, lod):
    shelf = src.model("wooden_bookshelf_worn", 380 if lod == 0 else 60)
    for x in (-0.82, 0.82):
        a.model(shelf, (x, 0.0, -2.5), 0.0, (1.46 / shelf.size[0], 2.28 / shelf.size[1], 0.34 / shelf.size[2]))
    for y in (0.55, 0.98, 1.41, 1.84):
        a.box(-1.52, 1.52, y - 0.022, y, -2.56, -2.3, "wood_dark", "ftu")
        book_row(a, -1.48, -0.08, y, -2.42, 0.34, int(y * 100), lod)
        book_row(a, 0.08, 1.48, y, -2.42, 0.34, int(y * 100) + 7, lod)
    sets = src.model("book_encyclopedia_set_01", 600 if lod == 0 else 80)
    a.model(sets, (-0.92, TOP, -0.46), 0.05, fit(sets, 0.6))
    notes = src.model("office_notepads", 200 if lod == 0 else 30)
    a.model(notes, (-0.3, TOP, -0.4), 0.1, fit(notes, 0.45))
    things = src.model("stationery_supplies", 450 if lod == 0 else 40)
    a.model(things, (0.28, TOP, -0.4), 0.0, fit(things, 0.5))
    for k, x in enumerate((0.72, 0.94)):
        a.cyl(x, TOP, -0.45, 0.055, 0.1, 8 if lod == 0 else 5, "sw:teal" if k else "sw:red", cap_cell="sw:charcoal")
        for i in range(7 if lod == 0 else 0):
            t = TAU * i / 7
            a.tube([(x + 0.025 * math.cos(t), TOP + 0.08, -0.45 + 0.025 * math.sin(t)), (x + 0.05 * math.cos(t), TOP + 0.21, -0.45 + 0.05 * math.sin(t))],
                   0.006, 3, ("sw:blue", "sw:black", "sw:red", "sw:yellow")[i % 4], caps=True)
    # a side rack of exercise books
    for y in (0.5, 0.92, 1.34, 1.76):
        a.box(-1.58, -1.24, y - 0.025, y, -2.15, -0.95, "wood", "fbrtu")
        for i in range(4):
            for j in range((3 if i % 2 else 2) if lod == 0 else 1):
                a.cbox(-1.41, y + j * 0.05, -1.96 + i * 0.29, 0.26, 0.048 if lod == 0 else 0.13, 0.2, "cartons", ry=0.04 * (j - 1),
                       frac=(0.25 * ((i + j) % 4), 0.25 * (int(y * 2) % 4), 0.25 * ((i + j) % 4) + 0.25, 0.25 * (int(y * 2) % 4) + 0.2))
    for z in (-2.15, -0.98):
        a.box(-1.28, -1.24, 0.0, 1.76, z, z + 0.03, "wood_dark", "fbr")
    # magazines (plain covers) on a sloped stand outside and pegged at the front
    for x in (-1.18, 1.18):
        a.push((x, 0.55, 0.34), 0.0, 0.7)
        a.box(-0.34, 0.34, -0.02, 0.0, -0.3, 0.3, "wood", "fblrtu")
        for i in range(3):
            for j in range(2):
                f = (0.25 * i, 0.25 * j, 0.25 * i + 0.25, 0.25 * j + 0.25)
                a.quad((-0.32 + i * 0.22, 0.006, -0.02 + j * 0.29), (-0.12 + i * 0.22, 0.006, -0.02 + j * 0.29),
                       (-0.12 + i * 0.22, 0.006, -0.28 + j * 0.29), (-0.32 + i * 0.22, 0.006, -0.28 + j * 0.29), "magazines", f)
        a.pop()
        for sx in (-0.3, 0.3):
            a.box(x + sx - 0.015, x + sx + 0.015, 0.0, 0.52, 0.28, 0.31, "wood_dark", "fblr")
    a.tube([(-1.55, 2.2, -0.04), (1.55, 2.2, -0.04)], 0.005, 3, "sw:charcoal")
    for i, x in enumerate((-1.4, -1.14, -0.88, 0.74, 1.0, 1.36)):
        f = (0.25 * (i % 4), 0.25 * ((i + 1) % 4), 0.25 * (i % 4) + 0.25, 0.25 * ((i + 1) % 4) + 0.25)
        a.quad((x - 0.1, 1.92, -0.035), (x + 0.1, 1.92, -0.035), (x + 0.1, 2.2, -0.04), (x - 0.1, 2.2, -0.04), "magazines", f, both=True)


# ------------------------------------------------------------------ footwear

def sandal(a, x, y, z, colour, lod, yaw=0.0, length=0.25, strap="sw:black"):
    a.push((x, y, z), yaw)
    h = length / 2
    outline = ((0.028, h), (0.048, h * 0.45), (0.034, -h), (-0.034, -h), (-0.048, h * 0.45), (-0.028, h))
    if lod:
        outline = (outline[0], outline[2], outline[3], outline[5])
    pts = [(px, pz) for px, pz in outline]
    rings = [[(px, yy, pz) for px, pz in pts] for yy in (0.0, 0.022)]
    a.loft(rings, "rubber", cap1=True, cap_cell=colour)
    if lod == 0:
        for s in (-1, 1):
            a.quad((s * 0.002, 0.045, h * 0.5), (s * 0.042, 0.023, -h * 0.05), (s * 0.042, 0.023, h * 0.18), (s * 0.002, 0.045, h * 0.68), strap, both=True)
    a.pop()


def footwear(a, src, lod):
    soles = ("sw:brown", "sw:tan", "sw:black", "sw:maroon", "sw:blue", "sw:pink", "sw:charcoal", "sw:red")
    # sloped racks on the back wall
    for level, y in enumerate((0.55, 0.92, 1.29, 1.66)):
        a.push((0, y, -2.5), 0.0, 0.42)
        a.box(-1.55, 1.55, -0.02, 0.0, -0.16, 0.16, "wood", "ftu")
        a.box(-1.55, 1.55, 0.0, 0.025, 0.145, 0.16, "steel", "fbt")
        for i in range(9 if lod == 0 else 5):
            x = -1.37 + i * (0.342 if lod == 0 else 0.61)
            for s in (-1, 1):
                sandal(a, x + s * 0.055, 0.0, -0.005, soles[(i + level * 3) % 8], lod, 0.0, 0.24, soles[(i + level + 2) % 8])
        a.pop()
    for x in (-1.57, 0.0, 1.54):
        a.box(x, x + 0.03, 0.0, 1.85, -2.66, -2.62, "wood_dark", "flr")
    # shoe boxes stacked above and on the right
    for i in range(10):
        for j in range(2 if i % 3 else 1):
            a.cbox(-1.38 + i * 0.307, 1.95 + j * 0.13, -2.55, 0.29, 0.12, 0.24, "cartons",
                   frac=(0.25 * ((i + j) % 4), 0.25 * (i % 4), 0.25 * ((i + j) % 4) + 0.25, 0.25 * (i % 4) + 0.25))
    a.box(-1.55, 1.55, 1.915, 1.95, -2.69, -2.4, "wood", "ftu")
    for i in range(7):
        a.cbox(1.4, i * 0.13, -1.9, 0.3, 0.125, 0.5, "cartons", ry=0.05 * (i % 3 - 1), frac=(0.25 * (i % 4), 0.5, 0.25 * (i % 4) + 0.25, 0.75))
    # a side rack
    for y in (0.4, 0.78, 1.16, 1.54):
        a.box(-1.58, -1.26, y - 0.02, y, -2.2, -0.95, "wood", "fbrtu")
        for i in range(4 if lod == 0 else 2):
            z = -2.0 + i * (0.29 if lod == 0 else 0.6)
            for s in (-1, 1):
                sandal(a, -1.42, y, z + s * 0.055, soles[(i * 3 + int(y * 3)) % 8], lod, math.pi / 2)
    for z in (-2.2, -0.98):
        a.box(-1.29, -1.26, 0.0, 1.54, z, z + 0.03, "wood_dark", "fbr")
    # counter: a few good pairs on little stands
    for i in range(5):
        x = -1.05 + i * 0.44
        a.cbox(x, TOP, -0.42, 0.24, 0.05 + 0.05 * (i % 2), 0.2, "sw:white")
        for s in (-1, 1):
            sandal(a, x + s * 0.06, TOP + 0.05 + 0.05 * (i % 2), -0.42, soles[(i * 2 + 1) % 8], lod, s * 0.15, 0.22, soles[(i + 5) % 8])
    # footpath racks and hanging slippers
    for x in (-1.15, 1.15):
        for k, (y, z) in enumerate(((0.16, 0.52), (0.4, 0.34), (0.64, 0.16))):
            a.box(x - 0.38, x + 0.38, y - 0.02, y, z - 0.09, z + 0.12, "steel", "fblrtu")
            for i in range(3):
                for s in (-1, 1):
                    sandal(a, x - 0.24 + i * 0.24 + s * 0.055, y, z + 0.01, soles[(i + k * 3 + (x > 0)) % 8], lod, 0.0, 0.23, soles[(i + k + 4) % 8])
        for sx in (-0.37, 0.37):
            a.tube([(x + sx, 0.0, 0.56), (x + sx, 0.66, 0.1), (x + sx, 0.0, 0.1)], 0.012, 4, "sw:charcoal")
    for k, x in enumerate((-1.45, -1.28, 1.3, 1.45)):
        P.hanging(a, x, -0.04, 2.34, 1.82, "sw:white")
        for j in range(2):
            a.push((x, 2.1 - j * 0.28, -0.04), 0.0, math.pi / 2)
            sandal(a, 0, 0, 0, soles[(k * 2 + j) % 8], lod, 0.0, 0.23, soles[(k + j + 3) % 8])
            a.pop()


# ------------------------------------------------------------------ vehicle repair

def tyre(a, pos, diameter, flat=True, yaw=0.0, lod=0):
    """A worn tyre built as a ring: lying flat (``pos`` under its middle) to stack, or standing."""
    n = 11 if lod == 0 else 7
    r = diameter / 2
    width = diameter * 0.26
    section = ((r * 0.62, -0.38), (r * 0.84, -0.5), (r, -0.3), (r, 0.3), (r * 0.84, 0.5), (r * 0.62, 0.38))
    if lod:
        section = (section[0], section[2], section[3], section[5])
    a.push((pos[0], pos[1] + (width / 2 if flat else r), pos[2]), yaw)
    a.push((0, 0, 0), 0.0, 0.0 if flat else math.pi / 2)
    rings = [[(rr * math.cos(-TAU * i / n), t * width, rr * math.sin(-TAU * i / n)) for i in range(n)] for rr, t in section]
    rings.append(rings[0])
    start = len(a.verts)
    a.loft(rings, "rubber")
    a.soft.update(range(start, len(a.verts)))
    a.pop()
    a.pop()
    return width


def wheel_rim(a, x, y, z, r, lod):
    """A bare wheel rim standing against the street: two lips, a dished face, a hub."""
    n = 12 if lod == 0 else 7
    ring = lambda rr, dz: [(x + rr * math.cos(TAU * i / n), y + r + rr * math.sin(TAU * i / n), z + dz) for i in range(n)]
    a.loft([ring(r * 0.99, -0.06), ring(r, 0.05), ring(r * 0.84, 0.055), ring(r * 0.78, 0.0)], "steel")
    a.loft([ring(r * 0.78, 0.0), ring(r * 0.34, 0.03), ring(r * 0.16, 0.06)], "shutter", cap1=True, cap_cell="sw:charcoal")
    if lod == 0:
        for i in range(5):
            t = TAU * i / 5
            a.blob((x + r * 0.55 * math.cos(t), y + r + r * 0.55 * math.sin(t), z + 0.02), r * 0.13, r * 0.13, 0.015, "sw:black", 5, 2)


def repair(a, src, lod):
    y = 0.0
    for i in range(4):  # a stack outside at the left
        y += tyre(a, (-1.24 + 0.03 * (i % 2), y, 0.42), 0.62, True, i * 0.4, lod)
    y = 0.0
    for i in range(2):
        y += tyre(a, (-0.68, y, 0.27), 0.5, True, i * 0.5 + 0.2, lod)
    tyre(a, (1.22, 0.0, 0.2), 0.62, False, -0.2, lod)
    tyre(a, (1.25, 0.0, 0.47), 0.56, False, -0.35, lod)
    for i, x in enumerate((-1.1, -0.42, 0.26)):  # tyres hung high on the back wall
        tyre(a, (x, 1.7, -2.58), 0.56, False, 0.0, lod)
        P.hanging(a, x, -2.6, 2.4, 2.24, "sw:charcoal")
    wheel_rim(a, 0.8, 0.0, 0.18, 0.2, lod)
    wheel_rim(a, -0.05, 1.5, -2.6, 0.17, lod)
    # the work bench with a vice, an oil can and a pegboard of spanners over it
    P.table(a, -0.82, -2.3, 1.45, 0.66, 0.85, "steel", "sw:charcoal", lod=lod)
    vice = src.model("bench_vice_01", 220 if lod == 0 else 40)
    a.model(vice, (-1.28, 0.85, -2.12), 0.0, fit(vice, 0.34))
    can = src.model("small_oil_can_01", 180 if lod == 0 else 24)
    a.model(can, (-0.5, 0.85, -2.24), 0.7, 0.22 / can.size[1])
    for i in range(4):
        tin_can(a, -0.3 + i * 0.04 - (i % 2) * 0.2, 0.85, -2.46, 0.065, 0.14, ("sw:blue", "sw:red", "sw:green", "sw:yellow")[i], lod)
    a.box(-1.5, -0.15, 1.02, 1.38, -2.69, -2.665, "sw:cream", "fblrtu")
    if lod == 0:
        for i, (asset, tris, size) in enumerate((("combination_wrench", 90, 0.3), ("adjustable_wrench", 150, 0.28), ("pipe_wrench", 200, 0.34),
                                                  ("cross_pein_hammer", 110, 0.32))):
            upright(a, src, asset, tris, (-1.32 + i * 0.32, 1.2, -2.65), size)
    # the tool cart and chest, the pump, tubes and crates
    cart = src.model("tool_cart", 380 if lod == 0 else 80)
    a.model(cart, (-1.2, 0.0, -1.15), math.pi / 2, 0.82 / cart.size[1])
    chest = src.model("metal_tool_chest", 260 if lod == 0 else 50)
    a.model(chest, (0.72, 0.0, -2.4), 0.0, fit(chest, 0.7))
    P.shelf(a, 0.3, 1.55, -2.69, -2.4, (1.0, 1.45), "steel", "steel", lod=lod)
    for i in range(5):
        tin_can(a, 0.45 + i * 0.24, 1.45, -2.55, 0.085, 0.22, ("sw:teal", "sw:charcoal", "sw:red", "sw:cream", "sw:blue")[i], lod)
        if i % 2 == 0:
            a.cbox(0.45 + i * 0.24, 1.0, -2.55, 0.22, 0.16, 0.2, "cartons", frac=(0.25 * (i % 4), 0.0, 0.25 * (i % 4) + 0.25, 0.25))
    pump = src.model("tire_pump", 220 if lod == 0 else 40)
    a.model(pump, (0.68, 0.0, 0.56), -0.3, fit(pump, 0.62))
    P.crate(a, 1.3, 0.0, -1.85, 0.44, 0.28, 0.34, "red", fill="rubber", lod=lod)
    coil(a, 1.3, 0.46, -1.84, 0.15, "rubber", lod, 1)
    # counter: spares
    for i in range(4):
        a.cbox(-1.0 + i * 0.3, TOP, -0.45, 0.2, 0.09 + 0.03 * (i % 2), 0.2, "cartons", frac=(0.25 * i, 0.25, 0.25 * i + 0.25, 0.5))
    a.model(can, (0.3, TOP, -0.38), -0.5, 0.22 / can.size[1])
    for i in range(3):
        bottle(a, 0.6 + i * 0.12, TOP, -0.46, ("sw:charcoal", "sw:red", "sw:silver")[i], 0.26, lod)
    coil(a, 0.96, TOP + 0.14, -0.5, 0.12, "sw:black", lod, 2)


KINDS = {
    "bakery": bakery, "textiles": textiles, "hardware": hardware, "salon": salon, "tailor": tailor,
    "flowers": flowers, "books": books, "footwear": footwear, "repair": repair,
}
