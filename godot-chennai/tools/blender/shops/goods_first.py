"""The first ten shop kinds. Each is ``kind(a, src, lod)``: fill the accumulator ``a`` (Godot axes,
origin at the middle of the bay's opening on the facade line) from the model source ``src``.
``lod`` 0 is the near model, 1 the far one."""
from __future__ import annotations

import math

import geo
import parts as P
from geo import TAU
from parts import TOP

# skin patches inside the photoscans' diffuses (u0, v0, u1, v1)
APPLE = (0.6, 0.1, 0.85, 0.35)
LEMON = (0.15, 0.35, 0.5, 0.7)
LIME = (0.08, 0.36, 0.26, 0.54)
MOSAMBI = (0.68, 0.43, 0.84, 0.55)
POMEGRANATE = (0.1, 0.45, 0.45, 0.6)
ONION = (0.08, 0.55, 0.35, 0.88)
SWEET_POTATO = (0.1, 0.5, 0.4, 0.9)
GINGER = (0.58, 0.14, 0.74, 0.28)


def apple(size=0.04):
    return P.ball("m:food_apple_01:food_apple_01", size, size * 0.92, size, 6, 2, APPLE)


def pomegranate(size=0.046):
    return P.ball("m:food_pomegranate_01:food_pomegranate_01", size, size * 0.95, size, 6, 2, POMEGRANATE)


def lime(size=0.028):
    return P.ball("m:food_lime_01:food_lime_01", size, size, size, 5, 2, LIME)


def lemon(size=0.03):
    return P.ball("m:lemon:lemon", size * 1.25, size, size, 5, 2, LEMON)


def mosambi(size=0.042):
    return P.ball("m:food_lime_01:food_lime_01", size, size, size, 6, 2, MOSAMBI)


def onion(size=0.036):
    return P.ball("m:yellow_onion:yellow_onion", size, size * 0.9, size, 6, 2, ONION)


def sweet_potato(size=0.035):
    return P.ball("m:sweet_potato:sweet_potato", size * 2.0, size, size, 6, 2, SWEET_POTATO, 0.3)


def ginger(size=0.03):
    return P.ball("m:food_ginger_01:food_ginger_01", size * 1.7, size * 0.7, size, 5, 2, GINGER, 0.6)


def tomato(size=0.033):
    return P.ball("tomato", size, size * 0.85, size, 6, 2, (0.0, 0.1, 0.4, 0.6))


def brinjal(size=0.03):
    return P.ball("brinjal", size, size * 2.1, size, 5, 3, (0.0, 0.0, 0.45, 1.0), 1.5)


def banana_hand(a, src, x, y, z, yaw, lod):
    """A hand of bananas hanging from its crown at height ``y``."""
    if lod:
        a.blob((x, y - 0.12, z), 0.085, 0.13, 0.075, "m:bananas:bananas", 5, 3, (0.2, 0.2, 0.5, 0.5))
        return
    m = src.model("bananas", 160, (2,))  # the whole bunch, crown up
    k = 0.3 / max(m.size)
    a.model(m, (x, y - m.size[2] * k, z), yaw, k, math.pi / 2)


def fruit(a, src, lod):
    # hands of bananas on a rod's strings across the front
    a.tube([(-1.55, 2.27, -0.02), (1.55, 2.27, -0.02)], 0.012, 4, "wood_dark")
    for i, x in enumerate((-1.36, -1.08, -0.8, 0.74, 1.02)):
        drop = (2.12, 1.97, 2.1, 2.2)[i % 4]
        P.hanging(a, x, -0.02, 2.27, drop - 0.01, "sw:tan")
        banana_hand(a, src, x, drop, -0.02, i * 2.3, lod)
        if i == 1:
            banana_hand(a, src, x + 0.02, drop + 0.15, -0.03, i * 2.3 + 2.2, lod)

    # the stepped display at the back: three sloped boards of fruit
    for x, item, size, cell, frac in ((-1.02, apple(0.043), 0.086, "sw:red", None), (0.0, pomegranate(), 0.094, "sw:maroon", None),
                                      (1.02, mosambi(0.044), 0.09, "sw:lime", None)):
        a.push((x, 1.02, -2.2), 0.0, 0.45)
        a.box(-0.49, 0.49, -0.04, 0.0, -0.42, 0.42, "wood", "fblrtu")
        a.box(-0.49, 0.49, 0.0, 0.06, 0.40, 0.42, "wood_dark", "fbt")
        P.mound(a, 0, 0, -0.02, 0.45, 0.37, 0.11, size * 1.15, item, cell, int(x * 10) + 40, lod, back=True)
        a.pop()
    P.table(a, 0.0, -2.2, 3.0, 0.8, 0.8, "wood_dark", lod=lod)
    P.shelf(a, -1.55, 1.55, -2.69, -2.36, (1.68,), lod=lod, height=1.68)
    for i, (colour, item, size, cell) in enumerate((("green", lime(0.035), 0.07, "sw:green"), ("red", apple(), 0.08, "sw:red"),
                                                     ("blue", lemon(0.036), 0.08, "sw:yellow"), ("red", pomegranate(), 0.09, "sw:maroon"),
                                                     ("blue", mosambi(), 0.085, "sw:lime"))):
        x = -1.24 + i * 0.62
        P.crate(a, x, 1.68, -2.52, 0.5, 0.2, 0.32, colour, lod=lod, fill=cell)
        P.mound(a, x, 1.8, -2.52, 0.22, 0.13, 0.11, size * 1.25, item, cell, 60 + i, 1 if i % 2 else lod, back=True)

    # on the counter
    for x, r, item, size, cell in ((-1.0, 0.2, lime(), 0.056, "sw:lime"), (-0.52, 0.22, apple(), 0.08, "sw:red"), (0.0, 0.2, lemon(), 0.07, "sw:yellow")):
        P.basket(a, x, TOP, -0.42, r, 0.11, fill=cell, lod=lod)
        P.mound(a, x, TOP + 0.075, -0.42, r * 0.85, r * 0.85, 0.11, size * 1.18, item, cell, int(x * 20) + 80, lod)
    P.scale_pan(a, 0.78, TOP, -0.42, lod=lod)

    # crates on the footpath, tipped towards the buyer
    for i, (x, colour, item, size, cell) in enumerate(((-1.3, "red", pomegranate(), 0.096, "sw:maroon"), (-0.76, "blue", mosambi(), 0.088, "sw:lime"),
                                                       (0.76, "green", apple(0.043), 0.088, "sw:red"), (1.3, "red", lemon(0.033), 0.076, "sw:yellow"))):
        P.crate(a, x, 0.0, 0.42, 0.5, 0.24, 0.36, colour, lod=lod)
        a.push((x, 0.245, 0.42), 0.0, 0.2)
        P.crate(a, 0, 0.0, 0, 0.5, 0.17, 0.36, colour, lod=lod, fill=cell)
        P.mound(a, 0, 0.1, 0, 0.22, 0.15, 0.12, size * 1.14, item, cell, 100 + i, lod)
        a.pop()
    P.basket(a, -1.2, 0.0, -1.7, 0.27, 0.32, fill="sw:orange", lod=lod)
    P.mound(a, -1.2, 0.23, -1.7, 0.23, 0.23, 0.13, 0.095, mosambi(0.048), "sw:lime", 9, 1)


def juice_jar(a, x, y, z, colour, lod):
    n = 10 if lod == 0 else 5
    a.cyl(x, y, z, 0.105, 0.035, n, "steel")
    a.lathe((x, y + 0.035, z), [(0.095, 0.0), (0.11, 0.06), (0.11, 0.25), (0.085, 0.29)], n, f"sw:{colour}", cap1=False)
    a.lathe((x, y + 0.325, z), [(0.09, 0.0), (0.095, 0.045), (0.02, 0.07)], n, "steel", cap1=True)
    if lod == 0:  # the light on the glass
        a.quad((x - 0.06, y + 0.09, z + 0.106), (x - 0.035, y + 0.09, z + 0.112), (x - 0.035, y + 0.28, z + 0.112), (x - 0.06, y + 0.28, z + 0.106), "sw:lamp")


def juice(a, src, lod):
    for i, colour in enumerate(("juice_orange", "juice_red", "juice_green", "juice_yellow", "juice_pink")):
        juice_jar(a, -1.12 + i * 0.27, TOP, -0.46, colour, lod)
    for i in range(10 if lod == 0 else 0):
        P.glass(a, -0.1 + (i % 5) * 0.075 + 0.2, TOP, -0.25 - (i // 5) * 0.075, "sw:juice_orange" if i in (0, 6) else "sw:glass")
    jug = src.model("metal_jug", 160 if lod == 0 else 24)
    a.model(jug, (0.72, TOP, -0.5), 0.8, 0.24 / jug.size[1])
    P.basket(a, 0.9, TOP, -0.35, 0.17, 0.08, fill="sw:yellow", lod=lod)
    P.mound(a, 0.9, TOP + 0.05, -0.35, 0.15, 0.15, 0.09, 0.062, lemon(0.027), "sw:yellow", 3, lod)

    # the juicer table behind, left of the keeper
    P.table(a, -1.05, -1.9, 0.95, 0.55, 0.85, "steel", "steel", lod=lod)
    n = 10 if lod == 0 else 5
    a.box(-1.3, -1.02, 0.85, 1.12, -2.02, -1.78, "steel", "fblrt")
    a.lathe((-1.16, 1.12, -1.9), [(0.07, 0.0), (0.1, 0.12), (0.115, 0.14)], n, "steel", cap1=True, cap_cell="sw:charcoal")
    a.tube([(-1.02, 0.97, -1.86), (-0.9, 0.95, -1.82), (-0.86, 0.9, -1.8)], 0.022, 5, "steel")
    P.steel_pot(a, -0.78, 0.85, -1.88, 0.1, 0.2, n)

    # back shelves: fruit and spare jars
    P.shelf(a, -1.55, 1.55, -2.69, -2.38, (1.05, 1.55, 2.05), lod=lod)
    a.box(-1.55, 1.55, 0.0, 1.02, -2.4, -2.38, "ply_paint", "f", frac=(0, 0, 1, 1))
    for i in range(9):
        x = -1.35 + i * 0.34
        if i % 3 == 1:
            P.jar(a, x, 1.05, -2.53, 0.11, 0.3, ("jar_candy", "jar_mix", "jar_biscuit")[i % 3], lod=lod)
        else:
            P.mound(a, x, 1.05, -2.53, 0.14, 0.12, 0.17, 0.085, mosambi() if i % 2 else apple(), "sw:lime" if i % 2 else "sw:red", 20 + i, lod)
        P.jar(a, x, 1.55, -2.53, 0.1, 0.3, ("jar_candy", "jar_biscuit", "jar_mix")[(i + 1) % 3], "sw:white" if i % 2 else "sw:red", lod=lod)
    for i in range(5):
        x = -1.2 + i * 0.6
        a.cbox(x, 2.05, -2.54, 0.3, 0.18, 0.22, "cartons", frac=(0.0, 0.25 * (i % 4), 0.5, 0.25 * (i % 4) + 0.25))

    # nets of sweet limes hung at the right
    for k, x in enumerate((1.2, 1.43)):
        P.hanging(a, x, -0.06, 2.3, 1.86, "sw:green")
        for j in range(4 if lod == 0 else 2):
            y = 2.17 - j * 0.1 - k * 0.03
            for s in (-1, 1):
                a.blob((x + s * 0.037, y - (0.03 if s > 0 else 0), -0.06), 0.045, 0.045, 0.045, "m:food_lime_01:food_lime_01", 6, 3, MOSAMBI, yaw=j)

    # sugarcane stood up at the left of the front, a crate of limes at the right
    r = geo.rng(5)
    for i in range(11 if lod == 0 else 4):
        x = -1.46 + (i % 4) * 0.055 + r.uniform(-0.015, 0.015)
        z = 0.12 + (i // 4) * 0.055
        top = (x - 0.02 + r.uniform(-0.05, 0.05), 2.0 + r.uniform(-0.12, 0.2), z - 0.08)
        a.tube([(x, 0.0, z + 0.12), top], 0.021, 5 if lod == 0 else 4, "cane", caps=True)
        if lod == 0 and i % 3 == 0:
            for s in (-1, 1):
                a.tri(top, (top[0] + s * 0.13, top[1] + 0.12, top[2]), (top[0] + s * 0.02, top[1] + 0.16, top[2]), "leaf", both=True)
    a.box(-1.56, -1.28, 0.5, 0.54, 0.05, 0.2, "sw:blue", "ftlr")
    P.crate(a, 1.25, 0.0, 0.4, 0.5, 0.26, 0.38, "green", fill="sw:yellow", lod=lod)
    P.mound(a, 1.25, 0.18, 0.4, 0.22, 0.16, 0.13, 0.08, lemon(0.036), "sw:yellow", 11, lod)
    P.crate(a, 0.72, 0.0, 0.34, 0.42, 0.24, 0.34, "blue", fill="sw:lime", lod=lod)
    P.mound(a, 0.72, 0.17, 0.34, 0.18, 0.14, 0.13, 0.09, mosambi(), "sw:lime", 12, lod)


def greens_bundle(a, x, y, z, yaw, lod, k=1.0):
    """A tied bunch of greens: leaves fanning from the stalks."""
    a.push((x, y, z), yaw)
    a.tube([(0, 0.02, 0.09 * k), (0, 0.035, -0.02 * k)], 0.018 * k, 4, "drumstick")
    n = 5 if lod == 0 else 2
    for i in range(n):
        t = (i - (n - 1) / 2) * 0.45
        dx, dz = math.sin(t) * 0.16 * k, -math.cos(t) * 0.16 * k
        lift = 0.05 + 0.02 * (i % 2)
        a.quad((-0.012, 0.035, -0.01), (dx - 0.04 * k, lift, dz + 0.01), (dx, lift + 0.01, dz - 0.04 * k), (dx + 0.045 * k, lift, dz + 0.02), "greens", both=True)
    a.pop()


def drumsticks(a, x, y, z, n, lod, length=0.46):
    r = geo.rng(8)
    for i in range(n if lod == 0 else 3):
        ox = r.uniform(-0.05, 0.05)
        oy = 0.012 + (i // 4) * 0.018
        a.tube([(x + ox, y + oy, z - length / 2), (x + ox + r.uniform(-0.03, 0.03), y + oy + 0.005, z + length / 2)], 0.01, 4, "drumstick", caps=True)


def vegetables(a, src, lod):
    for x, r, item, size, cell, seed in ((-1.05, 0.21, tomato(), 0.066, "sw:red", 1), (-0.6, 0.2, brinjal(), 0.07, "sw:purple", 2),
                                         (-0.17, 0.19, lemon(0.027), 0.062, "sw:yellow", 3)):
        P.basket(a, x, TOP, -0.42, r, 0.1, fill=cell, lod=lod)
        P.mound(a, x, TOP + 0.07, -0.42, r * 0.85, r * 0.85, 0.11, size * 1.22, item, cell, seed, lod)
    drumsticks(a, 0.18, TOP, -0.42, 12, lod, 0.55)
    for i in range(6 if lod == 0 else 2):
        greens_bundle(a, 0.42 + (i % 3) * 0.13, TOP + (i // 3) * 0.04, -0.4 - (i // 3) * 0.03, (i % 3 - 1) * 0.15, lod)
    P.scale_pan(a, 0.9, TOP, -0.45, lod=lod)

    # the sloped stand at the back
    P.table(a, 0.0, -2.2, 3.05, 0.82, 0.78, "wood_dark", lod=lod)
    kinds = ((onion(), 0.074, "sw:maroon"), (tomato(), 0.066, "sw:red"), (sweet_potato(0.03), 0.09, "sw:maroon"), (brinjal(), 0.072, "sw:purple"))
    for i, (item, size, cell) in enumerate(kinds):
        x = -1.14 + i * 0.76
        a.push((x, 0.98, -2.2), 0.0, 0.42)
        a.box(-0.36, 0.36, -0.03, 0.0, -0.42, 0.42, "wood", "fblrtu")
        a.box(-0.36, 0.36, 0.0, 0.07, 0.39, 0.42, "wood_dark", "fbt")
        a.box(0.34, 0.36, 0.0, 0.07, -0.42, 0.39, "wood_dark", "lrt")
        P.mound(a, 0, 0, -0.02, 0.33, 0.36, 0.1, size * 1.55, item, cell, 30 + i, lod, back=True)
        a.pop()
    P.shelf(a, -1.55, 1.55, -2.69, -2.38, (1.72,), lod=lod, height=1.72)
    for i in range(4):
        x = -1.1 + i * 0.73
        P.basket(a, x, 1.72, -2.53, 0.19, 0.17, fill=("sw:green", "sw:red", "sw:orange", "sw:lime")[i], lod=lod)
        for j in range(2 if lod == 0 else 1):
            greens_bundle(a, x - 0.05 + j * 0.08, 1.86, -2.5, (j - 1) * 0.5, lod, 0.9)
    for i in range(5 if lod == 0 else 2):  # bunches hung from the shelf's edge
        x = -1.3 + i * 0.52
        a.push((x, 1.68, -2.36), 0.0, -1.35)
        greens_bundle(a, 0, 0, 0, 0, lod, 1.2)
        a.pop()

    # sacks and crates on the footpath
    for x, z, fill, item, size, seed in ((-1.32, 0.3, "sw:maroon", onion(0.04), 0.082, 4), (-0.9, 0.5, "sw:tan", ginger(), 0.075, 5)):
        P.sack(a, x, z, 0.22, 0.46, fill, lod=lod)
        P.mound(a, x, 0.42, z, 0.18, 0.18, 0.1, size * 1.15, item, fill, seed, lod)
    P.crate(a, 1.3, 0.0, 0.4, 0.52, 0.24, 0.38, "blue", fill="hessian", lod=lod)
    P.mound(a, 1.3, 0.17, 0.4, 0.23, 0.16, 0.13, 0.082, tomato(0.036), "sw:red", 6, lod)
    P.crate(a, 0.77, 0.0, 0.42, 0.46, 0.24, 0.36, "green", fill="hessian", lod=lod)
    P.mound(a, 0.77, 0.17, 0.42, 0.2, 0.15, 0.12, 0.095, sweet_potato(0.028), "sw:maroon", 7, lod)
    P.basket(a, -1.17, 0.0, -1.35, 0.24, 0.25, fill="sw:maroon", lod=lod)
    P.mound(a, -1.17, 0.17, -1.35, 0.21, 0.21, 0.13, 0.08, onion(0.04), "sw:maroon", 8, 1 if lod else 0)
    P.sack(a, 1.3, -1.9, 0.23, 0.55, "sw:tan", lod=lod)


def a_fish(a, x, y, z, yaw, length, cell, lod=0, flat=1.0, side=1):
    """A fish lying on its side: lofted body, forked tail and a fin. ``flat`` > 1 is deeper bodied."""
    L_ = length
    n = 6 if lod == 0 else 4
    profile = ((0.0, 0.08, 0.05), (0.09, 0.55, 0.45), (0.26, 0.95, 0.9), (0.46, 1.0, 1.0), (0.66, 0.7, 0.7), (0.84, 0.28, 0.3))
    if lod:
        profile = (profile[0], profile[3], profile[5])
    h, w = L_ * 0.135 * flat, L_ * 0.058
    a.push((x, y + w, z), yaw)
    a.push((0, 0, 0), 0.0, side * 1.12)  # on the flank, the dark back still in sight
    rings = [[((t - 0.5) * L_, h * kh * math.cos(TAU * i / n), w * kw * math.sin(TAU * i / n)) for i in range(n)] for t, kh, kw in profile]
    a.loft(rings, cell, frac=(0.0, 0.0, 0.9, 1.0), cap0=False, cap1=True)
    root = (0.31 * L_, 0.0, 0.0)
    for s in (1, -1):  # a deep forked tail
        a.tri(root, (0.56 * L_, s * h * 1.25, 0), (0.44 * L_, s * h * 0.04, 0), cell, ((0.93, 0.05), (1.0, 0.0), (0.97, 0.12)), both=True)
    if lod == 0:
        a.tri((-0.1 * L_, h * 0.95, 0), (0.16 * L_, h * 0.75, 0), (0.08 * L_, h * 1.35, 0), cell, ((0.55, 0.02), (0.75, 0.05), (0.7, 0.12)), both=True)
        a.tri((-0.2 * L_, -h * 0.3, w * 1.02), (-0.03 * L_, -h * 0.55, w * 1.15), (-0.06 * L_, -h * 0.25, w * 1.1), "sw:grey", both=True)
    a.pop()
    a.pop()


def fish_row(a, x, y, z, w, n, length, cell, yaw, lod, flat=1.0, seed=1):
    r = geo.rng(seed)
    for i in range(n if lod == 0 else max(2, n // 3)):
        count = n if lod == 0 else max(2, n // 3)
        fx = x - w / 2 + (i + 0.5) * w / count + r.uniform(-0.012, 0.012)
        a_fish(a, fx, y + (i % 2) * 0.012, z + r.uniform(-0.025, 0.025), yaw + r.uniform(-0.18, 0.18), length, cell, lod, flat, 1 if i % 3 else -1)


def ice(a, x, y, z, rx, rz, lod):
    P.mound(a, x, y, z, rx, rz, 0.035, 0.07, P.ball("ice", 0.022, 0.018, 0.022, 4, 2, (0.1, 0.1, 0.6, 0.6), 1.0), "ice", int(abs(x * 7 + z * 13) * 10), lod, n=8)


def fish(a, src, lod):
    # trays on the counter
    for x, cell, length, n, flat, seed in ((-0.98, "fish_silver", 0.4, 7, 1.0, 1), (-0.4, "fish_red", 0.4, 6, 1.2, 2), (0.18, "fish_silver", 0.3, 4, 2.2, 3)):
        P.tray(a, x, TOP, -0.42, 0.56, 0.46, 0.05, "ice")
        ice(a, x, TOP, -0.42, 0.22, 0.18, 1)
        fish_row(a, x, TOP + 0.03, -0.42, 0.5, n, length, cell, math.pi / 2, lod, flat, seed)
    P.scale_pan(a, 0.82, TOP, -0.43, lod=lod)

    # low steel tables on the footpath with iced trays
    for s, cell, length, n, flat in ((-1, "fish_silver", 0.32, 9, 1.0), (1, "fish_red", 0.42, 7, 1.15)):
        x = s * 1.12
        P.table(a, x, 0.42, 0.84, 0.6, 0.55, "steel", "steel", lod=lod)
        a.push((x, 0.58, 0.42), 0.0, 0.14)
        P.tray(a, 0, 0, 0, 0.8, 0.56, 0.055, "ice")
        ice(a, 0, 0.0, 0, 0.34, 0.23, 1)
        fish_row(a, 0, 0.055, 0, 0.7, n, length, cell, math.pi / 2, lod, flat, 10 + s)
        a.pop()

    # crates of ice and fish, a steel table and a blue drum behind
    P.crate(a, -1.2, 0.0, -1.25, 0.56, 0.3, 0.4, "blue", ry=0.15, fill="ice", lod=lod)
    fish_row(a, -1.2, 0.235, -1.25, 0.46, 5, 0.26, "fish_silver", math.pi / 2, lod, 1.0, 20)
    P.table(a, -0.55, -2.25, 1.85, 0.7, 0.82, "steel", "steel", lod=lod)
    for i, (x, cell) in enumerate(((-1.1, "fish_red"), (-0.25, "fish_silver"))):
        P.tray(a, x, 0.82, -2.25, 0.74, 0.56, 0.06, "ice")
        fish_row(a, x, 0.85, -2.25, 0.66, 5, 0.36 - i * 0.06, cell, math.pi / 2, lod, 1.0 + i * 0.6, 30 + i)
    for i in range(3):
        P.crate(a, 1.18, i * 0.27, -2.25, 0.58, 0.27, 0.42, ("red", "blue", "blue")[i], ry=0.06 * (i - 1), fill="ice" if i == 2 else None, lod=lod)
    n = 12 if lod == 0 else 6
    a.lathe((0.68, 0.0, -2.38), [(0.24, 0.0), (0.27, 0.15), (0.27, 0.62), (0.24, 0.72), (0.25, 0.76)], n, "sw:blue", cap1=True, cap_cell="sw:charcoal")
    a.grid((-1.58, 0.0, -2.69), (3.16, 0, 0), (0, 1.25, 0), 3, 1, "tiles")  # a washable tiled wall
    P.shelf(a, -1.55, -0.2, -2.69, -2.45, (1.62,), "steel", "steel", lod=lod, height=1.62)
    for i in range(3):
        P.steel_pot(a, -1.3 + i * 0.42, 1.62, -2.57, 0.11, 0.2, 8 if lod == 0 else 5, lid=False)
    P.hanging(a, 0.9, -2.55, 2.4, 1.75)
    a.cyl(0.9, 1.62, -2.55, 0.15, 0.13, 8, "steel")


def snacks(a, src, lod):
    cells = ("jar_mix", "jar_murukku", "jar_biscuit", "jar_candy")
    for i in range(6):
        P.jar(a, -1.14 + i * 0.255, TOP, -0.52 + (i % 2) * 0.03, 0.115, 0.31, cells[i % 4], "sw:red" if i % 2 else "sw:white", lod=lod)
    P.tray(a, 0.62, TOP, -0.34, 0.5, 0.34, 0.035, "sweets")
    if lod == 0:
        for j in range(3):
            for i in range(4 - j % 2):
                a.blob((0.44 + i * 0.07 + (j % 2) * 0.035, TOP + 0.036, -0.43 + j * 0.065), 0.034, 0.032, 0.034, "sweets", 6, 3, (0.03, 0.03, 0.09, 0.09))
        P.tray(a, -0.9, TOP, -0.24, 0.46, 0.16, 0.03, "sweets")
    P.scale_pan(a, 0.98, TOP, -0.5, lod=lod)

    # a stepped stand of jars at the back
    for step, (y, z) in enumerate(((0.8, -2.0), (1.15, -2.28), (1.5, -2.56))):
        a.box(-1.55, 1.55, y - 0.035, y, z - 0.14, z + 0.14, "wood", "ftlr")
        a.box(-1.55, 1.55, 0.0 if step == 0 else y - 0.35, y - 0.035, z + 0.12, z + 0.14, "ply_paint", "f")
        for i in range(11):
            P.jar(a, -1.38 + i * 0.275, y, z, 0.12, 0.32 if step else 0.29, cells[(i + step) % 4], "sw:red" if (i + step) % 3 else "sw:silver",
                  n=7, lod=lod or (1 if step == 2 and i % 2 else 0))
    P.shelf(a, -1.55, 1.55, -2.69, -2.5, (2.08,), lod=lod, height=2.08)
    for i in range(10):
        a.cbox(-1.38 + i * 0.305, 2.08, -2.6, 0.24, 0.2 + 0.04 * (i % 3), 0.1, "packets", frac=(0.25 * (i % 4), 0.25 * (i % 3), 0.25 * (i % 4) + 0.25, 0.25 * (i % 3) + 0.25))

    # strings of packets down the front's sides
    r = geo.rng(4)
    for k, x in enumerate((-1.45, -1.28, 1.24, 1.43)):
        P.hanging(a, x, -0.04, 2.3, 1.2 if x < 0 else 1.74, "sw:silver")
        for j in range((8 if x < 0 else 3) if lod == 0 else (4 if x < 0 else 1)):
            y = 2.12 - j * (0.125 if lod == 0 else 0.25)
            h = 0.12 if lod == 0 else 0.24
            f = (0.25 * ((k + j) % 4), 0.25 * (k % 4), 0.25 * ((k + j) % 4) + 0.25, 0.25 * (k % 4) + 0.25)
            tilt = r.uniform(-0.02, 0.02)
            a.quad((x - 0.07, y - h + tilt, -0.03), (x + 0.07, y - h - tilt, -0.03), (x + 0.07, y - tilt, -0.035), (x - 0.07, y + tilt, -0.035), "packets", f, both=True)

    # a small glass-jar table at the left of the front
    P.table(a, -1.2, 0.3, 0.6, 0.4, 0.72, lod=lod)
    for i in range(3):
        P.jar(a, -1.38 + i * 0.19, 0.72, 0.3, 0.09, 0.26, cells[(i + 1) % 4], lod=lod)
    P.crate(a, 1.3, 0.0, 0.3, 0.44, 0.3, 0.34, "red", fill="packets", lod=lod)


def tea(a, src, lod):
    n = 12 if lod == 0 else 6
    # the boiler at the left end of the counter
    a.lathe((-1.02, TOP, -0.44), [(0.15, 0.0), (0.17, 0.03), (0.17, 0.06)], n, "sw:charcoal", cap1=True)
    a.lathe((-1.02, TOP + 0.06, -0.44), [(0.145, 0.0), (0.16, 0.05), (0.16, 0.4), (0.13, 0.45), (0.05, 0.5), (0.03, 0.53)], n, "steel", cap1=True)
    a.lathe((-1.02, TOP + 0.36, -0.44), [(0.164, 0.0), (0.164, 0.045)], n, "sw:gold", cap1=False)
    a.blob((-1.02, TOP + 0.61, -0.44), 0.035, 0.03, 0.035, "sw:gold", 6, 3)
    a.tube([(-1.02, TOP + 0.14, -0.29), (-1.02, TOP + 0.13, -0.23), (-1.02, TOP + 0.08, -0.215)], 0.014, 5, "sw:gold", caps=True)
    pot1 = src.model("brass_pot_01", 150 if lod == 0 else 30)
    pot2 = src.model("brass_pot_02", 150 if lod == 0 else 30)
    a.model(pot1, (-0.66, TOP, -0.46), 0.4, 0.24 / max(pot1.size))
    a.model(pot2, (-0.37, TOP, -0.5), 1.4, 0.24 / max(pot2.size))
    for i in range(12 if lod == 0 else 0):
        P.glass(a, -0.62 + (i % 6) * 0.08, TOP, -0.2 - (i // 6) * 0.08, "tea" if i in (1, 2, 8) else "sw:glass")
    for i, cell in enumerate(("jar_biscuit", "jar_candy", "jar_biscuit")):
        P.jar(a, 0.17 + i * 0.25, TOP, -0.47, 0.11, 0.28, cell, lod=lod)
    thermos = src.model("plastic_thermos", 100 if lod == 0 else 24)
    a.model(thermos, (0.95, TOP, -0.45), -0.3, 0.36 / thermos.size[1])
    P.tray(a, 0.42, TOP, -0.22, 0.46, 0.14, 0.03, "sweets")

    # the stove table behind, the gas cylinder under it
    P.table(a, -1.08, -1.82, 0.9, 0.55, 0.82, "steel", "steel", lod=lod)
    gas = src.model("small_lpg_tank", 220 if lod == 0 else 40)
    a.model(gas, (-0.82, 0.0, -1.8), 0.5, 0.52 / gas.size[1])
    a.box(-1.45, -1.05, 0.82, 0.9, -1.98, -1.68, "sw:charcoal", "fblrt")
    a.cyl(-1.25, 0.9, -1.82, 0.09, 0.025, 8, "sw:black")
    P.steel_pot(a, -1.25, 0.925, -1.82, 0.14, 0.2, n)
    a.model(pot1, (-0.84, 0.82, -1.82), 2.0, 0.2 / max(pot1.size))

    # back shelves: tins, jars, cups
    P.shelf(a, -0.5, 1.55, -2.69, -2.4, (0.95, 1.42, 1.9), lod=lod)
    a.box(-0.5, 1.55, 0.0, 0.92, -2.42, -2.4, "ply_paint", "f")
    for i in range(8):
        P.jar(a, -0.34 + i * 0.25, 0.95, -2.55, 0.11, 0.3, ("jar_biscuit", "jar_mix", "jar_murukku")[i % 3], lod=lod or (i % 2))
        a.cbox(-0.34 + i * 0.25, 1.42, -2.55, 0.2, 0.24, 0.16, "cartons", frac=(0.25 * (i % 4), 0.5, 0.25 * (i % 4) + 0.25, 0.75))
    for i in range(6):
        P.steel_pot(a, -0.3 + i * 0.35, 1.9, -2.55, 0.1, 0.17, 8 if lod == 0 else 5)
    a.model(thermos, (-0.9, 0.0, -2.4), 0.3, 0.4 / thermos.size[1])
    P.crate(a, -1.35, 0.0, -2.4, 0.4, 0.3, 0.34, "red", lod=lod)

    # the bench and a chair on the footpath
    P.bench(a, -1.02, 0.46, 1.05, 0.06, lod=lod)
    chair = src.model("plastic_monobloc_chair_01", 380 if lod == 0 else 140)
    a.model(chair, (1.08, 0.0, 0.44), -0.45, 0.76 / chair.size[1])


def jerry_rows(a, src, x, z, n, lod):
    can = src.model("plastic_jerrycan", 120 if lod == 0 else 24)
    for i in range(n):
        a.model(can, (x + i * 0.2, 0.0, z), 1.57 + 0.1 * i, 0.36 / can.size[1])


def grocery(a, src, lod):
    rack = src.model("steel_frame_shelves_01", 340 if lod == 0 else 60)
    sx, sy, sz = 1.5 / rack.size[0], 2.25 / rack.size[1], 0.42 / rack.size[2]
    for x in (-0.78, 0.78):
        a.model(rack, (x, 0.0, -2.46), 0.0, (sx, sy, sz))
    box = src.model("cardboard_box_01", 36 if lod == 0 else 12)
    tin = src.model("oil_tin", 70 if lod == 0 else 12)
    r = geo.rng(12)
    # goods on boards at fixed heights (the rack carries them; thin boards guarantee nothing floats)
    for level, y in enumerate((0.62, 1.12, 1.62, 2.06)):
        a.box(-1.52, 1.52, y - 0.025, y, -2.68, -2.28, "wood", "ftu")
        x = -1.45
        while x < 1.4:
            kind = (level + int((x + 2) * 3)) % 4
            if kind == 0:
                w = 0.26
                P.jar(a, x + w / 2, y, -2.46, 0.11, 0.27, ("jar_mix", "jar_candy", "jar_biscuit")[level % 3], lod=lod)
            elif kind == 1:
                w = 0.34
                for j in range(2):
                    a.cbox(x + 0.08 + j * 0.17, y, -2.43, 0.15, 0.2 + 0.05 * r.random(), 0.12, "packets",
                           frac=(0.25 * j, 0.25 * (level % 4), 0.25 * j + 0.25, 0.25 * (level % 4) + 0.25))
            elif kind == 2:
                w = 0.3
                a.cbox(x + 0.15, y, -2.46, 0.27, 0.24, 0.26, "cartons", frac=(0.25 * (level % 4), 0.0, 0.25 * (level % 4) + 0.25, 0.25))
            else:
                w = 0.34
                if level == 0 and lod == 0:
                    a.model(box, (x + 0.17, y, -2.46), r.uniform(-0.2, 0.2), 0.3 / max(box.size))
                else:
                    for j in range(2):
                        a.model(tin, (x + 0.08 + j * 0.17, y, -2.44), r.uniform(-0.3, 0.3), 0.27 / tin.size[1])
            x += w + 0.02
    # a side rack on the left wall
    for y in (0.5, 1.0, 1.5, 1.95):
        a.box(-1.58, -1.24, y - 0.025, y, -2.2, -0.95, "wood", "fbrtu")
        for i in range(4):
            z = -2.02 + i * 0.31
            if (i + int(y * 2)) % 2:
                a.cbox(-1.42, y, z, 0.24, 0.24, 0.26, "cartons", frac=(0.25 * i, 0.75, 0.25 * i + 0.25, 1.0))
            else:
                P.jar(a, -1.41, y, z, 0.11, 0.28, "jar_mix" if i % 2 else "jar_candy", lod=lod)
    for z in (-2.2, -0.98):
        a.box(-1.28, -1.24, 0.0, 1.95, z, z + 0.03, "wood_dark", "fbr")

    # on the counter
    for i, cell in enumerate(("jar_candy", "jar_biscuit", "jar_mix")):
        P.jar(a, -1.1 + i * 0.25, TOP, -0.48, 0.11, 0.28, cell, lod=lod)
    P.scale_pan(a, 0.1, TOP, -0.42, lod=lod)
    for i in range(3):
        a.cbox(0.55, TOP + i * 0.075, -0.45, 0.4, 0.075, 0.24, "packets", ry=0.08 * (i - 1), frac=(0.25 * i, 0.25, 0.25 * i + 0.25, 0.5))
    a.model(tin, (0.92, TOP, -0.4), 0.2, 0.28 / tin.size[1])

    # strings of sachets at the left
    for k, x in enumerate((-1.45, -1.28)):
        P.hanging(a, x, -0.04, 2.3, 1.45, "sw:silver")
        for j in range(6 if lod == 0 else 3):
            y = 2.14 - j * (0.13 if lod == 0 else 0.26)
            a.quad((x - 0.065, y - 0.12, -0.03), (x + 0.065, y - 0.12, -0.03), (x + 0.065, y, -0.035), (x - 0.065, y, -0.035), "packets",
                   (0.25 * (j % 4), 0.25 * k, 0.25 * (j % 4) + 0.25, 0.25 * k + 0.25), both=True)

    # open sacks and cans on the footpath, filled sacks beside them
    for x, z, fill in ((-1.34, 0.3, "sw:milk"), (-0.92, 0.42, "sw:orange"), (-0.52, 0.28, "sw:maroon")):
        P.sack(a, x, z, 0.19, 0.46, fill, lod=lod)
    bag = src.model("cement_bag", 120 if lod == 0 else 30)
    k = 0.62 / max(bag.size)
    for i in range(3):
        a.model(bag, (1.16, i * bag.size[1] * k * 0.92, 0.38), 1.57 + 0.12 * (i - 1), k)
    jerry_rows(a, src, 0.55, 0.4, 2, lod)
    for i in range(2):
        a.model(tin, (1.2 + i * 0.1, 3 * bag.size[1] * k * 0.92 - 0.01, 0.36), 0.4 * i, 0.22 / tin.size[1])


def plus_sign(a, x, y, z, s):
    """A plain teal plus on a white disc (never a red cross)."""
    ring = [(x + s * math.cos(TAU * i / 14), y + s * math.sin(TAU * i / 14), z) for i in range(14)]
    centre = (x, y, z)
    for i in range(14):
        a.tri(centre, ring[i], ring[(i + 1) % 14], "sw:white")
    for w, h in ((0.18, 0.62), (0.62, 0.18)):
        a.box(x - w * s, x + w * s, y - h * s, y + h * s, z, z + 0.008, "sw:teal", "f")


def med_row(a, x0, x1, y, z, depth, lod, seed):
    r = geo.rng(seed)
    x = x0
    while x < x1 - 0.1:
        w = r.uniform(0.14, 0.26) if lod == 0 else 0.55
        w = min(w, x1 - x)
        h = r.uniform(0.12, 0.24)
        u, v = r.randrange(4), r.randrange(4)
        frac = (0.2 * u, 0.25 * v, 0.2 * u + 0.2 * (1 if lod == 0 else 2), 0.25 * v + 0.25)
        a.box(x + 0.008, x + w - 0.008, y, y + h, z - depth / 2, z + depth / 2, "medboxes", "fblrt", frac=frac)
        x += w


def medical(a, src, lod):
    # the white glazed cupboards across the back
    for x0, x1 in ((-1.55, -0.52), (-0.5, 0.52), (0.54, 1.56)):
        for y in (0.5, 0.92, 1.3, 1.66):
            a.box(x0, x1, y - 0.025, y, -2.68, -2.36, "sw:white", "ftu")
            med_row(a, x0 + 0.03, x1 - 0.03, y, -2.5, 0.14, lod, int(y * 100 + x0 * 10))
        for x in (x0, x1 - 0.03):
            a.box(x, x + 0.03, 0.0, 1.98, -2.68, -2.34, "sw:white", "flr")
        a.box(x0, x1, 0.0, 0.47, -2.38, -2.36, "sw:teal_l", "f")
        a.box(x0, x1, 1.98, 2.02, -2.68, -2.34, "sw:white", "ftu")
        if lod == 0:
            a.box((x0 + x1) / 2 - 0.012, (x0 + x1) / 2 + 0.012, 0.47, 1.98, -2.36, -2.345, "steel", "flr")
    plus_sign(a, 0.0, 2.22, -2.68, 0.2)
    # a wooden show shelf on the left wall
    show = src.model("wooden_display_shelves_01", 340 if lod == 0 else 60)
    k = min(1.2 / show.size[0], 1.5 / show.size[1])
    a.model(show, (-1.38, 0.0, -1.55), math.pi / 2, (k, k, 0.34 / show.size[2]))
    for y in (0.75, 1.2):
        a.box(-1.56, -1.24, y - 0.02, y, -2.05, -1.05, "wood", "frtu")
        for i in range(4):
            a.cbox(-1.4, y, -1.9 + i * 0.25, 0.14, 0.16 + 0.03 * (i % 2), 0.19, "medboxes", frac=(0.2 * i, 0.25, 0.2 * i + 0.2, 0.5))

    # the glass show case on the counter: a steel frame with two shelves of boxes
    x0, x1, z0, z1 = -1.2, 0.1, -0.62, -0.2
    for x in (x0, x1):
        for z in (z0, z1):
            a.box(x - 0.012, x + 0.012, TOP, TOP + 0.36, z - 0.012, z + 0.012, "steel", "fblr")
    for z in (z0, z1):
        a.box(x0, x1, TOP + 0.35, TOP + 0.37, z - 0.012, z + 0.012, "steel", "fbtu")
    for x in (x0, x1):
        a.box(x - 0.012, x + 0.012, TOP + 0.35, TOP + 0.37, z0, z1, "steel", "lrtu")
    a.box(x0, x1, TOP + 0.17, TOP + 0.185, z0, z1, "sw:glass", "ftu")
    med_row(a, x0 + 0.02, x1 - 0.02, TOP, -0.38, 0.22, lod, 1)
    med_row(a, x0 + 0.02, x1 - 0.02, TOP + 0.185, -0.42, 0.2, lod, 2)
    if lod == 0:
        for i in range(2):  # the light on the pane
            a.quad((x0 + 0.1 + i * 0.7, TOP + 0.03, z1 + 0.014), (x0 + 0.13 + i * 0.7, TOP + 0.03, z1 + 0.014),
                   (x0 + 0.3 + i * 0.7, TOP + 0.33, z1 + 0.014), (x0 + 0.27 + i * 0.7, TOP + 0.33, z1 + 0.014), "sw:lamp")
    kit = src.model("medical_box", 150 if lod == 0 else 24)
    a.model(kit, (0.4, TOP, -0.44), 0.15, 0.34 / max(kit.size))
    P.jar(a, 0.74, TOP, -0.45, 0.09, 0.24, "jar_candy", "sw:teal", lod=lod)
    P.jar(a, 0.96, TOP, -0.45, 0.09, 0.24, "jar_biscuit", "sw:white", lod=lod)
    plus_sign(a, -1.42, 2.05, -0.06, 0.14)


def phone(a, x, y, z, k, lean, lod):
    """A phone leaning back on its stand, the lit screen towards the street."""
    a.push((x, y, z), 0.0, -lean)
    a.box(-0.043, 0.043, 0.0, 0.17, -0.012, 0.0, "sw:black", "fblrt" if lod == 0 else "f")
    u, v = k % 4, (k // 4) % 2
    a.quad((-0.037, 0.008, 0.001), (0.037, 0.008, 0.001), (0.037, 0.162, 0.001), (-0.037, 0.162, 0.001), "phones",
           (0.25 * u + 0.035, 0.5 * v + 0.05, 0.25 * u + 0.215, 0.5 * v + 0.95))
    a.pop()


def mobile(a, src, lod):
    # the display case on the counter: frame, glass shelf, two rows of phones
    x0, x1, z0, z1 = -1.24, 0.5, -0.64, -0.16
    a.box(x0, x1, TOP, TOP + 0.012, z0, z1, "sw:white", "ft")
    for x in (x0, (x0 + x1) / 2, x1):
        for z in (z0, z1):
            a.box(x - 0.01, x + 0.01, TOP, TOP + 0.3, z - 0.01, z + 0.01, "steel", "fblr")
    for z in (z0, z1):
        a.box(x0, x1, TOP + 0.29, TOP + 0.31, z - 0.01, z + 0.01, "steel", "fbtu")
    for x in (x0, x1):
        a.box(x - 0.01, x + 0.01, TOP + 0.29, TOP + 0.31, z0, z1, "steel", "lrtu")
    for row, z in enumerate((-0.26, -0.48)):
        for i in range(12 if lod == 0 else 6):
            x = x0 + 0.09 + i * (0.142 if lod == 0 else 0.284)
            phone(a, x, TOP + 0.012 + row * 0.07, z, i + row * 3, 0.5, lod)
        if row:
            a.box(x0 + 0.03, x1 - 0.03, TOP, TOP + 0.08, z - 0.1, z - 0.02, "sw:white", "ft")
    for i in range(3):
        a.cbox(0.72, TOP + i * 0.06, -0.45, 0.2, 0.06, 0.11, "sw:white" if i % 2 == 0 else "sw:charcoal", ry=0.12 * (i - 1))
    P.basket(a, 0.95, TOP, -0.35, 0.13, 0.07, fill="sw:charcoal", lod=lod)

    # back shelves: boxes, a television, a radio set
    tv = src.model("television_02", 150 if lod == 0 else 50)
    radio = src.model("boombox", 260 if lod == 0 else 40)
    P.shelf(a, -1.55, 1.55, -2.69, -2.3, (0.9, 1.45, 1.98), "sw:white", "steel", lod=lod)
    a.box(-1.55, 1.55, 0.0, 0.87, -2.32, -2.3, "ply_paint", "f")
    a.model(tv, (-1.05, 0.9, -2.48), 0.1, 0.46 / tv.size[1])
    a.model(radio, (0.0, 0.9, -2.48), 0.0, 0.62 / radio.size[0])
    a.model(tv, (1.05, 1.45, -2.48), -0.1, 0.42 / tv.size[1])
    a.model(radio, (-0.7, 1.45, -2.48), 0.15, 0.5 / radio.size[0])
    for y, spots in ((0.9, (0.55, 0.8, 1.05, 1.3)), (1.45, (-0.15, 0.1, 0.35, 0.6, -1.35)), (1.98, (-1.35, -1.05, -0.75, -0.45, -0.15, 0.15, 0.45, 0.75, 1.05, 1.35))):
        for i, x in enumerate(spots):
            f = (0.25 * (i % 4), 0.25 * (int(y) % 4), 0.25 * (i % 4) + 0.25, 0.25 * (int(y) % 4) + 0.25)
            a.cbox(x, y, -2.46, 0.2, 0.22 + 0.07 * (i % 3), 0.12, "packets" if i % 3 else "medboxes", frac=f)

    # a lit wall panel of covers on the left
    a.box(-1.595, -1.57, 0.9, 2.0, -2.0, -0.95, "sw:white", "r")
    for j in range(4 if lod == 0 else 2):
        for i in range(5 if lod == 0 else 3):
            z = -1.12 - i * (0.2 if lod == 0 else 0.34)
            y = 1.0 + j * (0.25 if lod == 0 else 0.5)
            u, v = (i + j) % 4, j % 2
            a.quad((-1.565, y, z), (-1.565, y, z - 0.1), (-1.565, y + 0.18, z - 0.1), (-1.565, y + 0.18, z), "phones",
                   (0.25 * u + 0.035, 0.5 * v + 0.05, 0.25 * u + 0.215, 0.5 * v + 0.95))

    # chargers and cables hung at the front's sides
    for k, x in enumerate((-1.45, -1.3, 1.26, 1.43)):
        P.hanging(a, x, -0.05, 2.3, 2.1, "sw:silver")
        colour = "sw:black" if k % 2 else "sw:white"
        for j in range((3 if x < 0 else 2) if lod == 0 else 1):
            y = 2.06 - j * 0.2
            a.box(x - 0.035, x + 0.035, y, y + 0.06, -0.065, -0.035, colour, "fblrtu")
            loop = [(x + 0.05 * math.sin(TAU * t / 8), y - 0.07 + 0.075 * math.cos(TAU * t / 8), -0.05 + 0.004 * t / 8) for t in range(9)]
            a.tube(loop if lod == 0 else loop[::2], 0.006, 3, colour)


def carrom_table(a, x, z, ry, lod):
    a.push((x, 0, z), ry)
    y = 0.72
    s, f = 0.37, 0.45  # playing surface and frame half widths
    a.quad((-s, y, s), (s, y, s), (s, y, -s), (-s, y, -s), "carrom")
    a.box(-s, s, y - 0.025, y, -s, s, "wood_dark", "fblru")
    for x0, x1, z0, z1 in ((-f, f, s, f), (-f, f, -f, -s), (-f, -s, -s, s), (s, f, -s, s)):
        a.box(x0, x1, y - 0.035, y + 0.032, z0, z1, "wood_dark", "fblrtu")
    if lod == 0:
        coins = [(0.0, 0.0, "sw:red")]
        for i in range(6):
            t = TAU * i / 6
            coins.append((0.034 * math.cos(t), 0.034 * math.sin(t), "sw:milk" if i % 2 else "sw:black"))
        r = geo.rng(int(x * 100) + 500)
        for i in range(10):
            coins.append((r.uniform(-0.3, 0.3), r.uniform(-0.3, 0.3), "sw:milk" if i % 2 else "sw:black"))
        for cx, cz, colour in coins:
            a.cyl(cx, y, cz, 0.0165, 0.01, 8, colour)
        a.cyl(0.08, y, 0.29, 0.026, 0.012, 10, "sw:sky")
    # the stand: four splayed legs and two braces
    for sx in (-1, 1):
        for sz in (-1, 1):
            a.tube([(sx * 0.37, 0.0, sz * 0.37), (sx * 0.28, y - 0.03, sz * 0.28)], 0.025, 4, "wood", caps=False)
    for sz in (-1, 1):
        a.box(-0.33, 0.33, 0.24, 0.28, sz * 0.335 - 0.02, sz * 0.335 + 0.02, "wood", "fbtu")
    a.pop()


def carrom(a, src, lod):
    carrom_table(a, -0.98, -0.72, 0.1, lod)
    carrom_table(a, 0.92, -2.05, -0.14, lod)
    chair = src.model("plastic_monobloc_chair_01", 300 if lod == 0 else 80)
    k = 0.8 / chair.size[1]
    a.model(chair, (-1.14, 0.0, -1.55), 0.35, k)
    a.model(chair, (-0.2, 0.0, -2.15), 0.9, k)
    for x, z, colour in ((-1.3, 0.0, "sw:blue"), (-0.62, -0.08, "sw:red"), (1.35, -1.55, "sw:red"), (0.3, -2.4, "sw:blue")):
        P.stool(a, x, z - 0.02, 0.45, colour, lod)
    P.bench(a, -0.75, -2.45, 1.2, lod=lod)
    # a lamp low over each table, a blank black score board, a shelf with a water can
    for x, z in ((-0.98, -0.72), (0.92, -2.05)):
        P.hanging(a, x, z, 2.45, 2.02)
        n = 10 if lod == 0 else 5
        a.lathe((x, 1.9, z), [(0.17, 0.0), (0.04, 0.13)], n, "sw:green", cap1=True)
        a.lathe((x, 1.9, z), [(0.04, 0.12), (0.165, 0.0)], n, "sw:lamp", cap1=False)
    a.box(0.15, 1.25, 1.35, 1.95, -2.69, -2.665, "wood", "fblrtu")
    a.box(0.2, 1.2, 1.4, 1.9, -2.665, -2.66, "sw:charcoal", "f")
    if lod == 0:
        for j in range(4):
            a.box(0.28, 0.28 + 0.35 + 0.1 * (j % 2), 1.78 - j * 0.1, 1.795 - j * 0.1, -2.66, -2.658, "sw:grey", "f")
            for i in range(3 - j % 2):
                a.box(0.85 + i * 0.08, 0.87 + i * 0.08, 1.76 - j * 0.1, 1.82 - j * 0.1, -2.66, -2.658, "sw:silver", "f")
    P.shelf(a, -1.55, -0.7, -2.69, -2.5, (1.6,), lod=lod, height=1.6)
    for i in range(3):
        P.glass(a, -1.4 + i * 0.11, 1.6, -2.6)
    P.steel_pot(a, -0.92, 1.6, -2.6, 0.1, 0.2, 8 if lod == 0 else 5)


KINDS = {
    "fruit": fruit, "juice": juice, "vegetables": vegetables, "fish": fish, "snacks": snacks, "tea": tea,
    "grocery": grocery, "medical": medical, "mobile": mobile, "carrom": carrom,
}
