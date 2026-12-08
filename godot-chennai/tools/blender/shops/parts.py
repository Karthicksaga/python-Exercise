"""Things several shops share, built from ``geo`` primitives (Godot axes). ``lod`` 0 is the near
model, 1 the far one: fewer sides, no small items, mounds only."""
from __future__ import annotations

import math

import geo
import layout as L
from geo import TAU, Acc

# where goods may not go: the keeper's floor box and the walk to it from the gap beside the counter
KEEPER = ((-0.4, 0.4), (0.03, 1.8), (-1.45, -0.85))
WALK = (((0.4, 1.52), (0.06, 1.7), (-1.45, -0.85)), ((1.15, 1.50), (0.06, 1.7), (-0.85, -0.02)))
TOP = 0.95  # counter top


def heap_cell(cell):
    """The painted heap of that colour for the flesh of a mound, basket or sack."""
    if cell and cell.startswith("sw:") and cell[3:] in L.HEAPS:
        return f"heap_{cell[3:]}"
    return cell


def shelf(a: Acc, x0, x1, z0, z1, levels, board="wood", post="wood_dark", height=None, lod=0):
    """Open shelving: boards at ``levels`` on four posts."""
    h = height or max(levels) + 0.02
    for y in levels:
        a.box(x0, x1, y - 0.03, y, z0, z1, board, "ftu" if lod == 0 else "ft")
    for x in (x0, x1 - 0.035):
        a.box(x, x + 0.035, 0, h, z1 - 0.035, z1, post, "flr")
        if lod == 0:
            a.box(x, x + 0.035, 0, h, z0, z0 + 0.035, post, "flr")


def table(a: Acc, x, z, w, d, h, top="wood", leg="wood_dark", ry=0.0, lod=0):
    a.push((x, 0, z), ry)
    a.box(-w / 2, w / 2, h - 0.04, h, -d / 2, d / 2, top, "fblrt")
    for sx in (-1, 1):
        for sz in (-1, 1) if lod == 0 else (1,):
            cx, cz = sx * (w / 2 - 0.05), sz * (d / 2 - 0.05)
            a.box(cx - 0.025, cx + 0.025, 0, h - 0.04, cz - 0.025, cz + 0.025, leg, "fblr")
    a.pop()


def crate(a: Acc, x, y, z, w, h, d, colour="blue", ry=0.0, tilt=0.0, fill=None, lod=0):
    """A moulded plastic crate; ``fill`` paints a floor of goods inside, near the rim."""
    cell = f"crate_{colour}"
    a.push((x, y, z), ry, tilt)
    a.box(-w / 2, w / 2, 0, h, -d / 2, d / 2, cell, "fblr")
    if lod == 0:  # the inside walls
        t = 0.015
        iw, idp = w / 2 - t, d / 2 - t
        a.quad((iw, 0.02, idp), (-iw, 0.02, idp), (-iw, h, idp), (iw, h, idp), cell)
        a.quad((-iw, 0.02, -idp), (iw, 0.02, -idp), (iw, h, -idp), (-iw, h, -idp), cell)
        a.quad((-iw, 0.02, idp), (-iw, 0.02, -idp), (-iw, h, -idp), (-iw, h, idp), cell)
        a.quad((iw, 0.02, -idp), (iw, 0.02, idp), (iw, h, idp), (iw, h, -idp), cell)
        for xa, xb, za, zb in ((-w / 2, w / 2, idp, d / 2), (-w / 2, w / 2, -d / 2, -idp), (-w / 2, -iw, -idp, idp), (iw, w / 2, -idp, idp)):
            a.box(xa, xb, h - 0.001, h, za, zb, f"sw:{colour}", "t")
    fy = h * 0.72 if fill else 0.02
    a.quad((-w / 2 + 0.014, fy, d / 2 - 0.014), (w / 2 - 0.014, fy, d / 2 - 0.014), (w / 2 - 0.014, fy, -d / 2 + 0.014), (-w / 2 + 0.014, fy, -d / 2 + 0.014), heap_cell(fill) or cell)
    a.pop()


def basket(a: Acc, x, y, z, r, h, n=10, fill=None, lod=0):
    """A round wicker basket; the rim is at ``h``."""
    n = n if lod == 0 else 6
    profile = [(r * 0.72, 0.0), (r * 0.93, h * 0.55), (r, h)]
    if lod == 0:
        profile += [(r * 1.05, h + 0.018), (r * 0.94, h + 0.006), (r * 0.86, h * 0.62)]
    a.lathe((x, y, z), profile, n, "wicker", cap0=False, cap1=False)
    a.lathe((x, y + h * 0.66, z), [(r * 0.89, 0.0), (r * 0.5, 0.02)], n, heap_cell(fill) or "wood_dark", cap1=True)


def sack(a: Acc, x, z, r, h, fill, y=0.0, n=10, lod=0):
    """An open gunny sack with its rim rolled down, filled with ``fill``."""
    n = n if lod == 0 else 6
    profile = [(r * 0.82, 0.0), (r * 1.06, h * 0.3), (r * 0.92, h * 0.86), (r * 0.98, h), (r * 0.86, h * 0.98)]
    a.lathe((x, y, z), profile if lod == 0 else profile[:4], n, "hessian", cap1=False)
    a.lathe((x, y + h * 0.9, z), [(r * 0.92, 0.0), (r * 0.55, h * 0.1), (r * 0.1, h * 0.14)], n, heap_cell(fill), cap1=True)


def mound(a: Acc, x, y, z, rx, rz, h, size, item, cell, seed=1, lod=0, n=8, back=False):
    """A heap: a dome of ``cell`` carrying ``item(a, point, k, rng)`` on every spot of a hex grid."""
    cell = heap_cell(cell)
    r = geo.rng(seed)
    r.back = back
    m = n if lod == 0 else 6
    base = h * 0.85 if lod else h * 0.55
    rings = [[(x + rx * k * math.cos(-TAU * i / m), y + base * hk, z + rz * k * math.sin(-TAU * i / m)) for i in range(m)]
             for k, hk in ((1.0, 0.0), (0.7, 0.7), (0.25, 1.0))]
    a.loft(rings, cell, cap1=True)
    if lod:
        return
    step = size * 1.2
    rows = int(rz / (step * 0.87)) + 1
    k = 0
    for j in range(-rows, rows + 1):
        pz = j * step * 0.87
        cols = int(rx / step) + 1
        for i in range(-cols, cols + 1):
            px = i * step + (j % 2) * step / 2
            q = (px / max(rx - size * 0.3, 0.01)) ** 2 + (pz / max(rz - size * 0.3, 0.01)) ** 2
            if q > 1.0:
                continue
            py = y + h * (1.0 - 0.8 * q) - size * 0.3 + r.uniform(-0.1, 0.1) * size
            item(a, (x + px + r.uniform(-0.1, 0.1) * size, max(y + size * 0.3, py), z + pz + r.uniform(-0.1, 0.1) * size), k, r)
            k += 1


def ball(cell, rx, ry=None, rz=None, n=5, rings=2, frac=(0, 0, 1, 1), tilt=0.3):
    """An ``item`` for ``mound``: a small round thing with a random heading and lean."""
    def item(a, p, k, r):
        a.dome(p, rx * 1.28, (ry or rx) * 1.16, (rz or rx) * 1.28, cell, 5, frac, yaw=r.uniform(0, TAU), tilt=r.uniform(-tilt, tilt))
    return item


def jar(a: Acc, x, y, z, r, h, cell, lid="sw:red", n=8, lod=0):
    """A shop's glass jar with a screw lid."""
    n = n if lod == 0 else 5
    if lod == 0:
        a.lathe((x, y, z), [(r * 0.92, 0.0), (r, h * 0.08), (r, h * 0.72), (r * 0.7, h * 0.86)], n, cell, cap1=False)
        a.lathe((x, y + h * 0.86, z), [(r * 0.76, 0.0), (r * 0.76, h * 0.14)], n, lid, cap1=True)
    else:
        a.lathe((x, y, z), [(r, 0.0), (r, h * 0.85)], n, cell, cap1=True, cap_cell=lid)


def glass(a: Acc, x, y, z, drink="sw:glass", r=0.03, h=0.095, n=6):
    a.lathe((x, y, z), [(r * 0.78, 0.0), (r, h)], n, "sw:glass", cap1=True, cap_cell=drink)


def tray(a: Acc, x, y, z, w, d, h=0.035, fill="steel", ry=0.0):
    """A shallow steel tray with sloped sides; ``fill`` is what covers its floor."""
    a.push((x, y, z), ry)
    outer = [(-w / 2, h, d / 2), (w / 2, h, d / 2), (w / 2, h, -d / 2), (-w / 2, h, -d / 2)]
    inner = [(-w / 2 + 0.025, 0.004, d / 2 - 0.025), (w / 2 - 0.025, 0.004, d / 2 - 0.025),
             (w / 2 - 0.025, 0.004, -d / 2 + 0.025), (-w / 2 + 0.025, 0.004, -d / 2 + 0.025)]
    for i in range(4):
        j = (i + 1) % 4
        a.quad(outer[i], outer[j], inner[j], inner[i], "steel", both=True)
    a.quad(inner[0], inner[1], inner[2], inner[3], fill)
    a.pop()


def scale_pan(a: Acc, x, y, z, ry=0.0, lod=0):
    """An electronic weighing scale: body, steel pan, a dark display on the keeper's and buyer's sides."""
    a.push((x, y, z), ry)
    a.box(-0.16, 0.16, 0, 0.09, -0.14, 0.14, "sw:white", "fblrt")
    a.box(-0.1, 0.1, 0.02, 0.07, 0.14, 0.142, "sw:charcoal", "f")
    if lod == 0:
        a.cyl(0, 0.09, 0, 0.025, 0.03, 6, "steel", cap1=False)
    a.box(-0.17, 0.17, 0.12, 0.135, -0.15, 0.15, "steel", "fblrtu")
    a.pop()


def hanging(a: Acc, x, z, top, bottom, cell="sw:black", r=0.004):
    a.tube([(x, top, z), (x, bottom, z)], r, 3, cell)


def bench(a: Acc, x, z, w, ry=0.0, h=0.45, lod=0):
    """A plain plank bench, as outside any tea stall."""
    a.push((x, 0, z), ry)
    a.box(-w / 2, w / 2, h - 0.045, h, -0.14, 0.14, "wood", "fblrtu")
    for sx in (-w / 2 + 0.07, w / 2 - 0.11):
        a.box(sx, sx + 0.04, 0.0, h - 0.045, -0.12, 0.12, "wood_dark", "fblr")
    if lod == 0:
        a.box(-w / 2 + 0.11, w / 2 - 0.11, 0.16, 0.2, -0.02, 0.02, "wood_dark", "fbtu")
    a.pop()


def stool(a: Acc, x, z, h=0.45, colour="sw:red", lod=0):
    """A moulded plastic stool."""
    n = 8 if lod == 0 else 4
    a.lathe((x, 0, z), [(0.17, 0.0), (0.12, h - 0.05), (0.16, h - 0.03), (0.15, h)], n, colour, cap1=True)


def steel_pot(a: Acc, x, y, z, r, h, n=10, cell="steel", lid=True):
    a.lathe((x, y, z), [(r * 0.75, 0.0), (r, h * 0.25), (r, h * 0.8), (r * 0.82, h * 0.92), (r * 0.9, h)], n, cell, cap1=lid, cap_cell=cell)
    if lid:
        a.blob((x, y + h + 0.012, z), 0.018, 0.018, 0.018, "sw:black", 5, 2)
