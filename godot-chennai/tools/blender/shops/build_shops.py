"""Build the shop assets in ``assets/shops/``: ``kit.glb``, ``goods_<kind>.glb``,
``petrol_bunk.glb``, ``jerrycan.glb`` and ``shops_manifest.json``.

    python -I tools/blender/shops/fetch_polyhaven.py D:/tmp-build/shops-src
    python -I tools/blender/shops/build_atlas.py D:/tmp-build/shops-src
    blender --background --factory-startup --python tools/blender/shops/build_shops.py -- D:/tmp-build/shops-src [name ...]

Names are ``kit``, ``petrol_bunk``, ``jerrycan`` or a shop kind; none means all of them. All GLBs
carry UVs into ``shop_atlas.png`` and one material slot ``shop_atlas``; no image is embedded.
Coordinates after export (Godot): +Y up, +Z towards the street, X along the wall; the origin of a
shop is the middle of the bay's opening on the facade line, of the petrol bunk the middle of its
forecourt.
"""
from __future__ import annotations

import json
import math
import sys
from pathlib import Path

HERE = Path(__file__).resolve().parent
sys.path.insert(0, str(HERE))
sys.dont_write_bytecode = True

import geo  # noqa: E402
import layout as L  # noqa: E402
import parts as P  # noqa: E402
import prep  # noqa: E402
from geo import TAU, Acc  # noqa: E402
import goods_first  # noqa: E402
import goods_second  # noqa: E402

ROOT = HERE.parents[2]
OUT = ROOT / "assets" / "shops"
KINDS = {**goods_first.KINDS, **goods_second.KINDS}
NEAR_BUDGET, FAR_BUDGET, KIT_BUDGET = 5000, 900, 1200
NO_COUNTER = ("carrom", "salon")  # shops that read better without the kit's counter
PHOTOGRAPHS = ("worn_planks", "painted_metal_shutter", "hessian_380", "corrugated_iron_02", "metal_plate",
               "terracotta_floor_tiles", "concrete_floor_worn_001", "white_plaster_02", "dirty_concrete",
               "leafy_grass", "bamboo_wall", "red_laterite_soil_stones")
FABRICS = ("floral_jacquard", "quatrefoil_jacquard_fabric", "gingham_check", "rough_linen", "fabric_pattern_05",
           "fabric_pattern_07", "crepe_satin")


# ------------------------------------------------------------------ the shop kit

def kit() -> dict[str, Acc]:
    c = Acc()  # the counter: painted plywood with two glazed show panels, a dark wood top
    x0, x1, z0, z1 = -1.3, 1.1, -0.72, -0.14
    c.box(x0 + 0.04, x1 - 0.04, 0.0, 0.09, z0 + 0.04, z1 - 0.05, "sw:charcoal", "fblr")
    c.box(x0, x1, 0.09, 0.9, z0, z1, "ply_paint", "blru")
    third = (x1 - x0) / 3
    for i, cell in enumerate(("glasscase", "glasscase", "ply_paint")):
        a0, a1 = x0 + third * i, x0 + third * (i + 1)
        c.quad((a0, 0.09, z1), (a1, 0.09, z1), (a1, 0.9, z1), (a0, 0.9, z1), cell)
    c.box(x0 - 0.025, x1 + 0.025, 0.9, 0.95, z0 - 0.02, z1 + 0.035, "wood_dark", "fblrtu")
    for x in (x0, x0 + third, x0 + 2 * third, x1):
        c.box(x - 0.018, x + 0.018, 0.09, 0.9, z1, z1 + 0.012, "wood_dark", "flr")
    c.box(x0, x1, 0.09, 0.13, z1, z1 + 0.014, "steel", "ftu")

    s = Acc()  # the rolled shutter: drum, hanging lip, two guide rails
    n = 10
    rings = [[(x, 2.37 + 0.074 * math.cos(TAU * i / n), 0.025 + 0.074 * math.sin(TAU * i / n)) for i in range(n)] for x in (-1.55, 1.55)]
    s.loft(rings, "shutter", cap0=True, cap1=True, cap_cell="sw:charcoal")
    s.quad((-1.55, 2.25, 0.07), (1.55, 2.25, 0.07), (1.55, 2.34, 0.09), (-1.55, 2.34, 0.09), "shutter", (0, 0, 1, 0.2), both=True)
    s.box(-1.55, 1.55, 2.235, 2.255, 0.055, 0.085, "sw:charcoal", "fbu")
    for x in (-1.6, 1.545):
        s.box(x, x + 0.055, 0.0, 2.45, -0.03, 0.045, "steel", "fblr")

    w = Acc()  # a sagging striped tarpaulin on two iron arms
    def sag(u, v):
        return (0.0, -0.055 * math.sin(math.pi * u) * math.sin(math.pi * v) - 0.022 * math.sin(math.pi * 4 * u) ** 2 * math.sin(math.pi * v), 0.0)
    w.grid((-1.6, 2.1, 1.2), (3.2, 0, 0), (0, 0.3, -1.15), 8, 4, "tarp", offset=sag, repeat=False)
    top = len(w.faces)
    for idx, uvs in w.faces[:top]:  # the underside, seen from the footpath
        base = len(w.verts)
        w.verts += [(w.verts[i][0], w.verts[i][1] - 0.004, w.verts[i][2]) for i in idx]
        w.faces.append((list(range(base + len(idx) - 1, base - 1, -1)), uvs[::-1]))
    for i in range(8):  # a scalloped valance along the front edge
        a0, a1 = -1.6 + 0.4 * i, -1.6 + 0.4 * (i + 1)
        f = (0.125 * i, 0.0, 0.125 * (i + 1), 0.3)
        w.quad((a0, 2.035, 1.2), (a1, 2.035, 1.2), (a1, 2.1, 1.2), (a0, 2.1, 1.2), "tarp", f, both=True)
        w.tri((a0, 2.035, 1.2), (a0 + 0.2, 1.99, 1.2), (a1, 2.035, 1.2), "tarp", ((0.125 * i, 0.3), (0.125 * i + 0.06, 0.42), (0.125 * i + 0.125, 0.3)), both=True)
    for x in (-1.57, 1.57):
        w.tube([(x, 2.09, 1.18), (x, 2.38, 0.05)], 0.012, 4, "sw:charcoal")
        w.tube([(x, 2.09, 1.17), (x, 2.12, 0.05)], 0.01, 4, "sw:charcoal")
    w.tube([(-1.6, 2.092, 1.19), (1.6, 2.092, 1.19)], 0.012, 4, "sw:charcoal")

    t = Acc()  # a tube light on its batten under the shutter
    t.box(-0.62, 0.62, 2.235, 2.28, -0.18, -0.1, "sw:white", "fblrtu")
    t.tube([(-0.6, 2.215, -0.14), (0.6, 2.215, -0.14)], 0.019, 6, "sw:lamp", caps=True)
    for x in (-0.6, 0.575):
        t.box(x, x + 0.025, 2.19, 2.24, -0.165, -0.115, "sw:silver", "fblru")
    for x in (-0.5, 0.5):
        t.box(x - 0.006, x + 0.006, 2.28, 2.45, -0.146, -0.134, "sw:silver", "fblr")

    f = Acc()
    f.grid((-1.6, 0.006, 0.0), (3.2, 0, 0), (0, 0, -2.7), 3, 3, "floor_red")

    r = Acc()  # plastered walls and ceiling
    r.grid((-1.6, 0.0, -2.7), (3.2, 0, 0), (0, 2.45, 0), 2, 1, "wall_back")
    r.grid((-1.6, 0.0, 0.0), (0, 0, -2.7), (0, 2.45, 0), 2, 1, "wall_side")
    r.grid((1.6, 0.0, -2.7), (0, 0, 2.7), (0, 2.45, 0), 2, 1, "wall_side")
    r.quad((-1.6, 2.45, -2.7), (1.6, 2.45, -2.7), (1.6, 2.45, 0.0), (-1.6, 2.45, 0.0), "wall_back", (0, 0, 1, 0.4))
    return {"counter": c, "shutter_roll": s, "awning": w, "tube_light": t, "floor": f, "walls_in": r}


# ------------------------------------------------------------------ the petrol bunk

CANOPY_HALF = (6.0, 4.0)
COLUMNS = ((-4.6, -2.6), (4.6, -2.6), (-4.6, 2.6), (4.6, 2.6))
ISLANDS = ((0.0, 0.0, 1.45), (0.0, 0.0, -1.45))


def canopy(lod=0) -> Acc:
    a = Acc()
    hx, hz = CANOPY_HALF
    a.quad((-hx, 5.0, -hz), (hx, 5.0, -hz), (hx, 5.0, hz), (-hx, 5.0, hz), "sw:white")  # underside
    a.quad((-hx, 5.7, hz), (hx, 5.7, hz), (hx, 5.7, -hz), (-hx, 5.7, -hz), "tin")
    # the fascia: cream, a teal band under it, a thin steel drip edge; blank for the game's board
    for y0, y1, cell, out in ((5.0, 5.22, "sw:teal", 0.012), (5.22, 5.7, "sw:cream", 0.0)):
        a.box(-hx - out, hx + out, y0, y1, -hz - out, hz + out, cell, "fblr" if lod else "fblrt")
    if lod == 0:
        a.box(-hx - 0.03, hx + 0.03, 5.68, 5.74, -hz - 0.03, hz + 0.03, "steel", "fblr")
        for x in (-3.6, 0.0, 3.6):  # light panels
            for z in (-1.8, 1.8):
                a.box(x - 0.55, x + 0.55, 4.955, 5.0, z - 0.3, z + 0.3, "sw:silver", "fblr")
                a.quad((x - 0.5, 4.954, z - 0.25), (x + 0.5, 4.954, z - 0.25), (x + 0.5, 4.954, z + 0.25), (x - 0.5, 4.954, z + 0.25), "sw:lamp")
    for x, z in COLUMNS:
        a.box(x - 0.16, x + 0.16, 0.0, 5.0, z - 0.16, z + 0.16, "sw:white", "fblr")
        a.box(x - 0.175, x + 0.175, 0.0, 1.1, z - 0.175, z + 0.175, "sw:teal", "fblr" if lod else "fblrt")
        if lod == 0:
            a.box(x - 0.18, x + 0.18, 1.1, 1.18, z - 0.18, z + 0.18, "sw:cream", "fblrtu")
            sx = 1 if x < 0 else -1  # a red fire bucket's bracket on the inner side
            for k in range(2):
                a.lathe((x + sx * 0.27, 0.62, z - 0.12 + k * 0.24), [(0.07, 0.0), (0.1, 0.22)], 8, "sw:red", cap1=True, cap_cell="soil")
            a.box(x + sx * 0.17, x + sx * 0.37, 0.86, 0.9, z - 0.24, z + 0.24, "sw:charcoal", "fblrtu")
    return a


def pump(lod=0) -> Acc:
    """One dispenser, 0.9 x 0.5 x 1.9 m, serving both faces, a nozzle on each side."""
    a = Acc()
    a.box(-0.42, 0.42, 0.0, 0.14, -0.25, 0.25, "sw:charcoal", "fblrt")
    a.box(-0.34, 0.34, 0.14, 1.18, -0.2, 0.2, "sw:white", "fblr")
    a.box(-0.35, 0.35, 1.18, 1.26, -0.21, 0.21, "sw:teal", "fblrtu")
    for x in (-0.33, 0.29):
        a.box(x, x + 0.04, 1.26, 1.4, -0.12, 0.12, "steel", "fblr")
    a.box(-0.36, 0.36, 1.4, 1.84, -0.19, 0.19, "sw:white", "fblru")
    a.box(-0.38, 0.38, 1.84, 1.9, -0.22, 0.22, "sw:teal", "fblrtu")
    for z, d in ((0.19, 1), (-0.19, -1)):  # blank display glass, keypad and a lower grille, both faces
        zf = z + d * 0.004
        def panel(x0, x1, y0, y1, cell, zz):
            if d > 0:
                a.quad((x0, y0, zz), (x1, y0, zz), (x1, y1, zz), (x0, y1, zz), cell)
            else:
                a.quad((x1, y0, zz), (x0, y0, zz), (x0, y1, zz), (x1, y1, zz), cell)
        panel(-0.27, 0.27, 1.47, 1.76, "sw:charcoal", zf)
        for k in range(3):
            panel(-0.23, 0.23, 1.68 - k * 0.075, 1.73 - k * 0.075, "sw:black", z + d * 0.006)
        panel(-0.22, 0.22, 0.28, 0.74, "shutter", z + d * 0.012)
        panel(-0.12, 0.12, 0.86, 1.08, "sw:charcoal", z + d * 0.012)
        panel(-0.34, 0.34, 0.14, 0.22, "sw:teal", z + d * 0.011)
    for s in (-1, 1):  # nozzle holster, nozzle and hose
        a.box(min(s * 0.34, s * 0.4), max(s * 0.34, s * 0.4), 0.82, 1.1, -0.09, 0.09, "sw:charcoal", "fblrtu")
        a.box(min(s * 0.4, s * 0.445), max(s * 0.4, s * 0.445), 0.9, 1.07, -0.035, 0.035, "sw:black", "fblrtu")
        a.tube([(s * 0.43, 1.04, 0.0), (s * 0.5, 1.1, 0.0), (s * 0.5, 1.2, 0.0)], 0.014, 5, "steel", caps=True)
        hose = [(s * 0.43, 0.9, 0.0), (s * 0.47, 0.6, 0.02), (s * 0.46, 0.34, 0.06), (s * 0.42, 0.24, 0.1),
                (s * 0.38, 0.35, 0.13), (s * 0.37, 0.8, 0.13), (s * 0.36, 1.36, 0.1), (s * 0.31, 1.42, 0.06)]
        a.tube(hose if lod == 0 else hose[::2] + hose[-1:], 0.017, 6 if lod == 0 else 3, "rubber")
    return a


def island(lod=0) -> Acc:
    a = Acc()
    hx, hz, h = 1.75, 0.5, 0.15
    a.box(-hx, 0.0, 0.0, h, -hz, hz, "kerb", "fbl")
    a.box(0.0, hx, 0.0, h, -hz, hz, "kerb", "fbr")
    a.quad((-hx, h, hz), (hx, h, hz), (hx, h, -hz), (-hx, h, -hz), "concrete")
    if lod == 0:
        for x in (-1.68, 1.68):  # guard hoops at the ends
            a.tube([(x, h, -0.34), (x, 0.8, -0.34), (x, 0.9, -0.24), (x, 0.9, 0.24), (x, 0.8, 0.34), (x, h, 0.34)], 0.03, 8, "sw:yellow")
    return a


def kiosk(lod=0) -> Acc:
    """The cashier's room at the back of the forecourt: 4 x 3 x 3 m, its window to the road."""
    a = Acc()
    x0, x1, z0, z1 = -2.0, 2.0, -6.9, -3.9
    a.box(x0, x1, 0.03, 2.75, z0, z1, "wall_back", "fblr")
    a.box(x0 - 0.15, x1 + 0.15, 2.75, 2.82, z0 - 0.1, z1 + 0.35, "concrete", "fblrtu")
    a.box(x0 - 0.01, x1 + 0.01, 2.82, 3.0, z0 - 0.01, z1 + 0.01, "sw:cream", "fblrt")
    a.box(x0 - 0.012, x1 + 0.012, 2.4, 2.6, z0 - 0.012, z1 + 0.012, "sw:teal", "fblr")
    # window of three panes and the door
    f = z1 + 0.012
    a.quad((-1.8, 1.0, f), (0.6, 1.0, f), (0.6, 2.2, f), (-1.8, 2.2, f), "mirror")
    a.quad((0.85, 0.05, f), (1.75, 0.05, f), (1.75, 2.2, f), (0.85, 2.2, f), "mirror")
    if lod == 0:
        for x in (-1.84, -1.02, -0.22, 0.58, 0.81, 1.73):
            a.box(x, x + 0.055, 1.0 if x < 0.7 else 0.05, 2.2, z1, z1 + 0.03, "steel", "flr")
        for y, xa, xb in ((0.94, -1.84, 0.64), (2.2, -1.84, 0.64), (2.2, 0.81, 1.79), (1.1, 0.81, 1.79)):
            a.box(xa, xb, y, y + 0.06, z1, z1 + 0.035, "steel", "ftu")
        a.box(-1.84, 0.64, 0.9, 0.95, z1, z1 + 0.14, "concrete", "flrtu")
        a.box(-0.7, -0.5, 0.97, 1.08, z1 + 0.01, z1 + 0.04, "sw:black", "fblrtu")
        a.box(0.7, 2.0, 0.0, 0.05, z1, z1 + 0.5, "concrete", "flrt")
        a.box(x1, x1 + 0.28, 1.9, 2.25, z0 + 0.6, z0 + 1.4, "sw:white", "fbrtu")  # an air cooler's box
    return a


def forecourt(lod=0) -> Acc:
    a = Acc()
    hx, hz, y = 8.0, 7.0, 0.03
    n = 4 if lod == 0 else 1
    a.grid((-hx, y, hz), (2 * hx, 0, 0), (0, 0, -2 * hz), n, n, "apron")
    a.box(-hx, hx, 0.0, y, -hz, hz, "concrete", "fblr")
    if lod == 0:  # painted lane edges either side of the islands
        for z in (-2.9, 2.9):
            a.quad((-5.6, y + 0.004, z + 0.06), (5.6, y + 0.004, z + 0.06), (5.6, y + 0.004, z - 0.06), (-5.6, y + 0.004, z - 0.06), "sw:yellow")
    return a


def petrol_far() -> Acc:
    a = Acc()
    for part in (canopy(1), kiosk(1), forecourt(1)):
        base = len(a.verts)
        a.verts += part.verts
        a.faces += [([base + i for i in idx], uv) for idx, uv in part.faces]
    for x, y, z in ISLANDS:
        a.push((x, y, z))
        a.box(-1.75, 1.75, 0.0, 0.15, -0.5, 0.5, "kerb", "fblrt", top="concrete")
        for px in (-1.0, 1.0):
            a.box(px - 0.34, px + 0.34, 0.15, 1.4, -0.2, 0.2, "sw:white", "fblr")
            a.box(px - 0.37, px + 0.37, 1.55, 2.05, -0.2, 0.2, "sw:charcoal", "fblr")
            a.box(px - 0.38, px + 0.38, 2.0, 2.06, -0.22, 0.22, "sw:teal", "fblrt")
        a.pop()
    return a


def petrol_bunk() -> dict[str, Acc]:
    return {"canopy": canopy(), "pump": pump(), "island": island(), "kiosk": kiosk(), "forecourt": forecourt(), "far": petrol_far()}


def jerrycan(src: prep.Source) -> dict[str, Acc]:
    a = Acc()
    can = src.model("metal_jerrycan", 400)
    # a five litre can: 0.33 m tall (the scan is a twenty litre one)
    a.model(can, (0, 0, 0), 0.0, 0.33 / can.size[1])
    return {"can": a}


# ------------------------------------------------------------------ checks and output

def _overlaps(acc: Acc, box) -> int:
    """Triangles of ``acc`` whose bounds cross the box (a strict, cheap clearance test)."""
    hits = 0
    for idx, _ in acc.faces:
        pts = [acc.verts[i] for i in idx]
        if all(min(p[k] for p in pts) < box[k][1] - 1e-3 and max(p[k] for p in pts) > box[k][0] + 1e-3 for k in range(3)):
            hits += 1
    return hits


def check_goods(kind: str, parts: dict[str, Acc]) -> list[str]:
    notes = []
    for name, budget in (("near", NEAR_BUDGET), ("far", FAR_BUDGET)):
        a = parts[name]
        if a.tris > budget:
            notes.append(f"{kind}/{name}: {a.tris} triangles over {budget}")
        lo, hi = a.bounds()
        if lo[0] < -1.62 or hi[0] > 1.62 or lo[2] < -2.72 or hi[2] > 0.92 or lo[1] < -0.01 or hi[1] > 2.452:
            notes.append(f"{kind}/{name}: out of the bay {tuple(round(v, 2) for v in lo)} {tuple(round(v, 2) for v in hi)}")
        if _overlaps(a, P.KEEPER):
            notes.append(f"{kind}/{name}: {_overlaps(a, P.KEEPER)} triangles in the keeper's box")
        walk = sum(_overlaps(a, b) for b in P.WALK)
        if walk and kind not in NO_COUNTER:
            notes.append(f"{kind}/{name}: {walk} triangles on the walk line")
    return notes


def sources(src: prep.Source, assets: set[str]) -> list[dict]:
    return [{"id": i["id"], "title": i["name"], "authors": i["authors"], "url": i["url"], "licence": "CC0 1.0"}
            for i in (src.info(a) for a in sorted(assets))]


def main() -> None:
    argv = sys.argv[sys.argv.index("--") + 1:]
    src = prep.Source(Path(argv[0]))
    wanted = argv[1:] or ["kit", *KINDS, "petrol_bunk", "jerrycan"]
    OUT.mkdir(parents=True, exist_ok=True)
    manifest_path = OUT / "shops_manifest.json"
    manifest = json.loads(manifest_path.read_text(encoding="utf-8")) if manifest_path.exists() else {"files": {}}
    prep.clear_scene()
    material = prep.atlas_material(OUT / "shop_atlas.png")
    problems: list[str] = []
    for name in wanted:
        src.used = set()
        if name == "kit":
            parts, file = kit(), "kit.glb"
            if sum(a.tris for a in parts.values()) > KIT_BUDGET:
                problems.append("kit over budget")
        elif name == "petrol_bunk":
            parts, file = petrol_bunk(), "petrol_bunk.glb"
            fixed = sum(parts[k].tris for k in ("canopy", "kiosk", "forecourt", "island"))
            if fixed > 4500 or parts["pump"].tris > 900 or parts["far"].tris > 800:
                problems.append(f"petrol bunk over budget: {fixed}, pump {parts['pump'].tris}, far {parts['far'].tris}")
        elif name == "jerrycan":
            parts, file = jerrycan(src), "jerrycan.glb"
            if parts["can"].tris > 400:
                problems.append(f"jerrycan {parts['can'].tris}")
        else:
            near, far = Acc(), Acc()
            KINDS[name](near, src, 0)
            KINDS[name](far, src, 1)
            geo.drop_small(far, FAR_BUDGET)
            parts, file = {"near": near, "far": far}, f"goods_{name}.glb"
            problems += check_goods(name, parts)
        entry = {"nodes": prep.export(OUT / file, parts, material), "polyhaven_models": sources(src, src.used)}
        manifest["files"][file] = entry
        print("BUILT", file, {n: v["triangles"] for n, v in entry["nodes"].items()}, flush=True)

    manifest["atlas"] = {"file": "shop_atlas.png", "size": L.ATLAS, "padding": L.PAD,
                         "cells": {k: list(v) for k, v in L.CELLS.items()}}
    atlas_assets = {k.split(":")[1] for k in L.CELLS if k.startswith("m:")}
    manifest["polyhaven_models"] = sources(src, atlas_assets)  # every diffuse in the atlas, used by a GLB or not
    manifest["polyhaven_textures"] = [{"id": t, "url": f"https://polyhaven.com/a/{t}", "licence": "CC0 1.0"} for t in PHOTOGRAPHS]
    manifest["polyhaven_textures"] += [{"id": i["id"], "title": i["name"], "authors": i["authors"], "url": i["url"], "licence": "CC0 1.0"}
                                       for i in (src.info(f) for f in FABRICS if (src.root / f / "info.json").exists())]
    manifest["layout"] = {
        "kit": {"counter_top_y": 0.95, "counter_x": [-1.3, 1.1], "counter_z": [-0.72, -0.14], "keeper": [0.0, 0.0, -1.15],
                "walk_gap_x": [1.15, 1.5], "kinds_without_counter": list(NO_COUNTER)},
        "petrol_bunk": {"canopy_underside_y": 5.0, "fascia_y": [5.22, 5.7], "canopy_half_x_z": list(CANOPY_HALF),
                        "columns_x_z": [list(c) for c in COLUMNS], "island_positions": [list(p) for p in ISLANDS],
                        "pump_offsets_on_island": [[-1.0, 0.15, 0.0], [1.0, 0.15, 0.0]], "kiosk_x_z": [[-2.0, 2.0], [-6.9, -3.9]],
                        "pump_and_island_origin": "their own centre on the ground; place copies"},
    }
    manifest_path.write_text(json.dumps(manifest, indent=1) + "\n", encoding="utf-8", newline="\n")
    for p in problems:
        print("PROBLEM", p)
    print("DONE", len(problems), "problems")


if __name__ == "__main__":
    main()
