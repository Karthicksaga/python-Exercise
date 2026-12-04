"""Builds Kurinji Hill in Blender by script (G-890): the terrain, the ghat road with its 14 hairpin
bends, parapets, W-beam guard rails and chevron boards on the bends, hairpin number plates, the view
point at the top and boulders; writes `assets/hill/kurinji_hill.glb`, the chevron texture and the
game's data file `data/hill/kurinji_hill.json` (with the tree spots: the game plants its own tree kit
there). The road surface, its paint and the cut faces carry UVs into the city's ground atlas, so the
game draws them with the streets' asphalt, paint and laterite.

Run with Blender 5.x (or the `bpy` module, which is Blender as a Python package):
    blender -b -P tools/hill/build_hill.py
    python3 tools/hill/build_hill.py          # where `import bpy` works (pip install bpy)
Needs numpy, scipy and Pillow in that Python. Deterministic: the same files every run.
"""
from __future__ import annotations

import json
import math
import os
import sys

import numpy as np

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import hill_layout as H  # noqa: E402

import bpy  # noqa: E402  (first: the bpy module provides bmesh)
import bmesh  # noqa: E402

ROOT = os.path.abspath(os.path.join(os.path.dirname(__file__), "..", ".."))
OUT_GLB = os.path.join(ROOT, "assets", "hill", "kurinji_hill.glb")
OUT_JSON = os.path.join(ROOT, "data", "hill", "kurinji_hill.json")
OUT_TEX = os.path.join(ROOT, "assets", "hill")
RNG = np.random.default_rng(890)



def to_b(x: float, y: float, z: float) -> tuple[float, float, float]:
    """Hill local (x east, y up, z south) to Blender (x, y north, z up); glTF export maps it back."""
    return (x, -z, y)


def clear_scene() -> None:
    bpy.ops.wm.read_factory_settings(use_empty=True)


def material(name: str, colour: tuple[float, float, float, float], vertex_colours: bool = False):
    m = bpy.data.materials.new(name)
    m.use_nodes = True
    bsdf = m.node_tree.nodes.get("Principled BSDF")
    bsdf.inputs["Base Color"].default_value = colour
    bsdf.inputs["Roughness"].default_value = 0.95
    if vertex_colours:
        attr = m.node_tree.nodes.new("ShaderNodeVertexColor")
        attr.layer_name = "Col"
        m.node_tree.links.new(attr.outputs["Color"], bsdf.inputs["Base Color"])
    return m


def mesh_object(name: str, verts, faces, mats=(), face_mats=None, colours=None, uvs=None):
    me = bpy.data.meshes.new(name)
    me.from_pydata([tuple(v) for v in verts], [], [tuple(f) for f in faces])
    me.validate(clean_customdata=False)
    if colours is not None:
        ca = me.color_attributes.new("Col", "FLOAT_COLOR", "POINT")
        flat = np.ones((len(verts), 4), np.float32)
        colours = np.asarray(colours, np.float32)
        flat[:, :colours.shape[1]] = colours
        ca.data.foreach_set("color", flat.ravel())
    if uvs is not None:
        uv = me.uv_layers.new(name="UVMap")
        loop_uv = np.array([uvs[li] for poly in me.polygons for li in poly.vertices], np.float32)
        uv.data.foreach_set("uv", loop_uv.ravel())
    for m in mats:
        me.materials.append(m)
    if face_mats is not None:
        me.polygons.foreach_set("material_index", np.asarray(face_mats, np.int32))
    me.update()
    ob = bpy.data.objects.new(name, me)
    bpy.context.scene.collection.objects.link(ob)
    return ob


# --------------------------------------------------------------------------- textures
def write_textures() -> None:
    from PIL import Image, ImageDraw

    os.makedirs(OUT_TEX, exist_ok=True)
    c = Image.new("RGB", (64, 64), (236, 186, 24))
    dc = ImageDraw.Draw(c)
    dc.polygon([(16, 6), (40, 32), (16, 58), (28, 58), (52, 32), (28, 6)], fill=(20, 20, 20))
    c.save(os.path.join(OUT_TEX, "chevron.png"))


# --------------------------------------------------------------------------- terrain
def terrain_colours(ter: dict) -> np.ndarray:
    """Per vertex the weights of the city's ground tiles that `hill_terrain.gdshader` mixes (not a
    colour): red = laterite (the fresh cuts, fills and verges), green = bare rock, blue = forest floor
    (else the scrub of the lower slopes)."""
    Y = ter["Y"]
    gz, gx = np.gradient(Y, H.GRID)
    slope = np.degrees(np.arctan(np.hypot(gx, gz)))
    dist = ter["road_dist"]
    above = Y - ter["road_y"]
    top = max(1.0, float(Y.max()))
    noise = np.random.default_rng(3).normal(0, 1, Y.shape)
    from scipy.ndimage import gaussian_filter

    noise = gaussian_filter(noise, 3) * 6
    forest = np.clip(Y / top * 1.4 + noise * 0.05, 0, 1)
    steep = np.clip((slope - 32) / 18, 0, 1)
    forest = np.clip(forest + steep * 0.35, 0, 1)
    # Bare laterite only on the fresh cut just above the road and the fill just below it; the face
    # between the bends is scrub and forest (Kolli's slopes are wooded), with rock where it is steepest.
    cut = (above > 0.3) & (above < 6.0 + 3.0 * (noise > 0)) & (dist < ter["road_hw"] + 10)
    fill = (above < -0.3) & (above > -5.0) & (dist < ter["road_hw"] + 6)
    lat = np.where(cut, 0.35 + 0.65 * steep, 0.0)
    lat = np.where(fill, np.maximum(lat, 0.5 * steep), lat)
    lat = np.where(dist < ter["road_hw"] + SHOULDER_DRAWN, 1.0, lat)
    rocky = np.clip((slope - 52) / 12, 0, 1) * (noise > 1.5) * (dist > ter["road_hw"] + 8)
    return np.clip(np.stack([lat, rocky, forest], -1), 0, 1).reshape(-1, 3)


# The verge drawn in laterite beside the road; the rest of the layout's flat shoulder
# (`hill_layout.SHOULDER`) is scrub.
SHOULDER_DRAWN = 1.6


def build_terrain(ter: dict, mats: dict):
    xs, zs, Y = ter["xs"], ter["zs"], ter["Y"]
    nz, nx = Y.shape
    X, Z = np.meshgrid(xs, zs)
    verts = np.stack([X.ravel(), -Z.ravel(), Y.ravel()], 1)
    idx = np.arange(nz * nx).reshape(nz, nx)
    under = (ter["road_dist"] < ter["road_hw"] - 0.3).ravel()
    a, b, c, d = idx[:-1, :-1].ravel(), idx[:-1, 1:].ravel(), idx[1:, 1:].ravel(), idx[1:, :-1].ravel()
    keep = ~(under[a] & under[b] & under[c] & under[d])
    # Blender faces wind counter-clockwise seen from +Z (up); z rows run south, Blender y north.
    faces = np.stack([a, d, c, b], 1)[keep]
    ob = mesh_object("terrain", verts, faces, [mats["terrain"]], colours=terrain_colours(ter))
    # Simplify the far slopes; keep the road's edges exact (Blender's collapse decimation limited
    # to a vertex group).
    vg = ob.vertex_groups.new(name="far")
    far = np.where((ter["road_dist"] > ter["road_hw"] + 7).ravel())[0]
    vg.add([int(i) for i in far], 1.0, "REPLACE")
    mod = ob.modifiers.new("decimate", "DECIMATE")
    mod.decimate_type = "COLLAPSE"
    mod.ratio = 0.22
    mod.vertex_group = "far"
    mod.vertex_group_factor = 1.0
    bpy.context.view_layer.objects.active = ob
    bpy.ops.object.modifier_apply(modifier="decimate")
    ob.data.polygons.foreach_set("use_smooth", [True] * len(ob.data.polygons))
    ob.data.update()
    return ob


# --------------------------------------------------------------------------- road
# The city's ground atlas (`ground.gdshader`, `CityAtlas`): the layer rides in u as layer * 1024, the
# repeats below it, so the ghat road is drawn with the same asphalt, paint and laterite as the streets.
LAYER_U = 1024.0
ASPHALT = 0  # CityAtlas.GROUND_ASPHALT
PAINT = 5  # CityAtlas.GROUND_PAINT
LATERITE = 23  # CityAtlas.GROUND_LATERITE
PAVING = 1  # CityAtlas.GROUND_PAVING
ASPHALT_REPEAT = 9.0  # metres a repeat, as GroundMeshes draws a road
UV_SHIFT = 1000.0  # keeps the repeats positive inside the hill


def ground_uv(layer: int, u: float, v: float) -> tuple[float, float]:
    """A ground-atlas UV; glTF turns v over (v' = 1 - v), which only shifts the repeat."""
    return (layer * LAYER_U + u, v)


def build_road(road: H.Road, mats: dict):
    verts, faces, fm, uvs = [], [], [], []
    n = len(road.s)
    right = np.stack([-road.heading[:, 1], road.heading[:, 0]], 1)  # n(u) = the right-hand side
    rows = []
    for i in range(n):
        p, r, hw, y = road.xz[i], right[i], road.hw[i], road.y[i]
        row = []
        # Skirts have their own vertices (laterite), the surface its own (asphalt).
        for off, dy, kind in ((-hw - 0.35, -1.4, "skirt"), (-hw, 0.0, "skirt"), (-hw, 0.0, "road"), (hw, 0.0, "road"),
                              (hw, 0.0, "skirt"), (hw + 0.35, -1.4, "skirt")):
            q = p + r * off
            row.append(len(verts))
            verts.append(to_b(q[0], y + dy, q[1]))
            if kind == "road":
                uvs.append(ground_uv(ASPHALT, (q[0] + UV_SHIFT) / ASPHALT_REPEAT, (q[1] + UV_SHIFT) / ASPHALT_REPEAT))
            else:
                uvs.append(ground_uv(LATERITE, road.s[i] / 6.0, -dy / 6.0))
        rows.append(row)
    for i in range(n - 1):
        a, b = rows[i], rows[i + 1]
        bend = road.hairpin[i] > 0 or road.hairpin[i + 1] > 0
        # Left skirt, surface, right skirt (counter-clockwise from above: right is +n).
        faces.append((a[0], a[1], b[1], b[0]))
        fm.append(2)
        faces.append((a[2], a[3], b[3], b[2]))
        fm.append(1 if bend else 0)
        faces.append((a[4], a[5], b[5], b[4]))
        fm.append(2)
    ob = mesh_object("road", verts, faces, [mats["road"], mats["road_bend"], mats["skirt"]], fm, uvs=uvs)
    # Make sure the surface faces point up.
    bm = bmesh.new()
    bm.from_mesh(ob.data)
    for f in bm.faces:
        if f.material_index != 2 and f.normal.z < 0:
            f.normal_flip()
    bm.to_mesh(ob.data)
    bm.free()
    ob.data.polygons.foreach_set("use_smooth", [True] * len(ob.data.polygons))
    ob.data.update()
    return ob


# Road paint as the city paints it (GroundMeshes: 0.15 m lines, dashes 3.2 m every 9 m).
PAINT_WIDTH = 0.15
DASH, DASH_PITCH = 3.2, 9.0
PAINT_LIFT = 0.03


def build_markings(road: H.Road, mats: dict):
    """White edge lines and a dashed centre line; solid through the hairpins (no overtaking)."""
    verts, faces, uvs = [], [], []
    right = np.stack([-road.heading[:, 1], road.heading[:, 0]], 1)
    uv = ground_uv(PAINT, 0.5, 0.5)

    def quad(i0: int, i1: int, off_of) -> None:
        base = len(verts)
        for i in (i0, i1):
            p, r, y = road.xz[i], right[i], road.y[i] + PAINT_LIFT
            o = off_of(i)
            for d in (o - PAINT_WIDTH / 2, o + PAINT_WIDTH / 2):
                q = p + r * d
                verts.append(to_b(q[0], y, q[1]))
                uvs.append(uv)
        faces.append((base, base + 1, base + 3, base + 2))

    n = len(road.s)
    sx, sz = H.SUMMIT
    for i in range(n - 1):
        if math.hypot(road.xz[i + 1][0] - sx, road.xz[i + 1][1] - sz) < H.SUMMIT_PAD_R + 1.0:
            break  # the paint ends where the view point's paving begins
        for side in (-1, 1):
            quad(i, i + 1, lambda k, side=side: side * (road.hw[k] - 0.35))
        bend = road.hairpin[i] > 0 or road.hairpin[i + 1] > 0
        on_dash = (road.s[i] % DASH_PITCH) < DASH
        if bend or on_dash:
            quad(i, i + 1, lambda k: 0.0)
    ob = mesh_object("markings", verts, faces, [mats["paint"]], uvs=uvs)
    bm = bmesh.new()
    bm.from_mesh(ob.data)
    for f in bm.faces:
        if f.normal.z < 0:
            f.normal_flip()
    bm.to_mesh(ob.data)
    bm.free()
    ob.data.update()
    return ob


def side_drop(ter: dict, p: np.ndarray, r: np.ndarray, hw: float, y: float, side: int) -> float:
    q = p + r * side * (hw + 5.0)
    return y - H.height_at(ter, q[0], q[1])


def build_edges(road: H.Road, ter: dict, mats: dict, falls: H.Falls | None = None) -> list[dict]:
    """Parapets on the drop side of straights (black and white, 2 m blocks), W-beam guard rails and
    chevron boards on the outside of every hairpin. Returns where the chevrons stand."""
    right = np.stack([-road.heading[:, 1], road.heading[:, 0]], 1)
    pv, pf, pc = [], [], []
    gv, gf = [], []
    cv, cf, cuv = [], [], []
    chevrons = []

    def box(vlist, flist, centre, along, side, up, half, colour=None, clist=None):
        o = len(vlist)
        for sx in (-1, 1):
            for sy in (-1, 1):
                for sz in (-1, 1):
                    q = centre + along * sx * half[0] + side * sy * half[1] + up * sz * half[2]
                    vlist.append(to_b(*q))
                    if clist is not None:
                        clist.append(colour)
        for f in ((0, 1, 3, 2), (4, 6, 7, 5), (0, 4, 5, 1), (2, 3, 7, 6), (1, 5, 7, 3), (0, 2, 6, 4)):
            flist.append(tuple(o + k for k in f))

    up = np.array([0.0, 1.0, 0.0])
    n = len(road.s)
    step = int(2.0 / H.STEP)
    block = 0
    for i in range(0, n - step, step):
        hp = road.hairpin[i]
        p, r, hw, y = road.xz[i], right[i], road.hw[i], road.y[i]
        p2 = road.xz[i + step]
        mid2 = (p + p2) / 2
        y2 = (y + road.y[i + step]) / 2
        a3 = np.array([p2[0] - p[0], 0.0, p2[1] - p[1]])
        seg = float(np.linalg.norm(a3))
        if seg < 1e-3:
            continue
        a3 /= seg
        r3 = np.array([r[0], 0.0, r[1]])
        if road.s[i] < H.LEVEL_FOOT - 40 or road.s[i] > road.s[-1] - 12:
            continue
        if hp > 0:
            outer = -int(road.turn[i])  # the bend's centre is on the turn's side
            off = hw + 0.45
            c = np.array([mid2[0], y2, mid2[1]]) + r3 * outer * off
            if falls is not None and falls.mouth[0] < c[0] < falls.mouth[2] and falls.mouth[1] < c[2] < falls.mouth[3]:
                continue  # the falls' bay opens here
            # W-beam: a rail at 0.55..0.9 m and a post.
            box(gv, gf, c + up * 0.72, a3, r3, up, (seg / 2 + 0.02, 0.06, 0.17))
            box(gv, gf, c + up * 0.45, a3, r3, up, (0.06, 0.06, 0.45))
            if (i // step) % 3 == 0:
                bc = c + r3 * outer * 0.5 + up * 1.35
                o = len(cv)
                for su, sv in ((-1, -1), (1, -1), (1, 1), (-1, 1)):
                    q = bc + r3 * su * 0.45 + up * sv * 0.38
                    cv.append(to_b(*q))
                    cuv.append(((su + 1) / 2, (sv + 1) / 2))
                cf.append((o, o + 1, o + 2, o + 3))
                box(gv, gf, c + r3 * outer * 0.5 + up * 0.6, a3, r3, up, (0.04, 0.04, 0.6))
                chevrons.append({"x": float(bc[0]), "y": float(bc[1]), "z": float(bc[2])})
            continue
        for side in (-1, 1):
            if side_drop(ter, p, r, hw, y, side) < 1.6:
                continue
            c = np.array([mid2[0], y2, mid2[1]]) + r3 * side * (hw + 0.3)
            colour = (0.92, 0.92, 0.9) if block % 2 == 0 else (0.06, 0.06, 0.06)
            box(pv, pf, c + up * 0.35, a3, r3, up, (seg / 2 * 0.98, 0.22, 0.38), colour, pc)
        block += 1
    mesh_object("parapet", pv, pf, [mats["parapet"]], colours=np.array(pc)[:, :3])
    mesh_object("guardrail", gv, gf, [mats["guardrail"]])
    mesh_object("chevrons", cv, cf, [mats["chevron"]], uvs=cuv)
    return chevrons


def plate_spots(road: H.Road) -> list[dict]:
    """A yellow plate before every hairpin for climbing traffic, on the left (India drives on the
    left), with its number; the game writes the text (`Tr`)."""
    right = np.stack([-road.heading[:, 1], road.heading[:, 0]], 1)
    out = []
    for h in road.hairpins:
        on = np.where(road.hairpin == h["number"])[0]
        if not len(on):
            continue
        i = max(0, on[0] - int(35 / H.STEP))
        p, r = road.xz[i], right[i]
        q = p - r * (road.hw[i] + 1.4)
        yaw = math.atan2(road.heading[i][0], road.heading[i][1])  # faces the climbing driver
        out.append({"number": h["number"], "x": float(q[0]), "y": float(road.y[i]), "z": float(q[1]), "yaw": yaw, "s": float(road.s[i])})
    return out


def build_plates(spots: list[dict], mats: dict):
    v, f = [], []
    for sp in spots:
        c = np.array([sp["x"], sp["y"], sp["z"]])
        yaw = sp["yaw"]
        fwd = np.array([math.sin(yaw), 0.0, math.cos(yaw)])
        side = np.array([fwd[2], 0.0, -fwd[0]])
        up = np.array([0.0, 1.0, 0.0])
        o = len(v)
        # Post and a 1.2 x 0.8 m plate facing back down the road.
        for q in (c + side * -0.05, c + side * 0.05):
            pass
        for su, sv in ((-1, 1.7), (1, 1.7), (1, 2.5), (-1, 2.5)):
            v.append(to_b(*(c + side * su * 0.6 + up * sv - fwd * 0.02)))
        f.append((o, o + 3, o + 2, o + 1))
        o = len(v)
        for su, sv in ((-0.05, 0), (0.05, 0), (0.05, 1.7), (-0.05, 1.7)):
            v.append(to_b(*(c + side * su + up * sv)))
        f.append((o, o + 1, o + 2, o + 3))
        f.append((o, o + 3, o + 2, o + 1))
    mesh_object("plates", v, f, [mats["plate"]])


def build_summit(road: H.Road, ter: dict, mats: dict) -> dict:
    sx, sz = H.SUMMIT
    y = float(road.y[-1])
    R = H.SUMMIT_PAD_R
    v, f = [to_b(sx, y + 0.02, sz)], []
    k = 40
    for j in range(k):
        a = 2 * math.pi * j / k
        v.append(to_b(sx + math.cos(a) * R, y + 0.02, sz + math.sin(a) * R))
    for j in range(k):
        f.append((0, 1 + j, 1 + (j + 1) % k))
    for j in range(k):  # a skirt down into the ground
        a = 2 * math.pi * j / k
        v.append(to_b(sx + math.cos(a) * (R + 0.4), y - 1.5, sz + math.sin(a) * (R + 0.4)))
    for j in range(k):
        f.append((1 + j, 1 + k + j, 1 + k + (j + 1) % k, 1 + (j + 1) % k))
    # The city's paving tile (CityAtlas.GROUND_PAVING), 3 m a repeat, as a footpath's.
    pad_uv = [ground_uv(PAVING, (b[0] + UV_SHIFT) / 3.0, (-b[1] + UV_SHIFT) / 3.0) for b in v]
    ob = mesh_object("pad", v, f, [mats["pad"]], uvs=pad_uv)
    bm = bmesh.new()
    bm.from_mesh(ob.data)
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
    for fc in bm.faces:
        if abs(fc.normal.z) > 0.5 and fc.normal.z < 0:
            fc.normal_flip()
    bm.to_mesh(ob.data)
    bm.free()
    # A railing round the far side of the pad (posts and two rails), and a small stone shelter.
    rv, rf = [], []
    up = np.array([0.0, 1.0, 0.0])

    def box(c, ax, ay, az, h):
        o = len(rv)
        for sxx in (-1, 1):
            for syy in (-1, 1):
                for szz in (-1, 1):
                    rv.append(to_b(*(c + ax * sxx * h[0] + ay * syy * h[1] + az * szz * h[2])))
        for fc in ((0, 1, 3, 2), (4, 6, 7, 5), (0, 4, 5, 1), (2, 3, 7, 6), (1, 5, 7, 3), (0, 2, 6, 4)):
            rf.append(tuple(o + kk for kk in fc))

    entry = math.atan2(road.xz[-12][1] - sz, road.xz[-12][0] - sx)
    m = 36
    for j in range(m):
        a0 = 2 * math.pi * j / m
        a1 = 2 * math.pi * (j + 1) / m
        if abs(math.remainder(a0 - entry, 2 * math.pi)) < 0.6:
            continue  # the road comes in here
        p0 = np.array([sx + math.cos(a0) * (R - 0.3), y, sz + math.sin(a0) * (R - 0.3)])
        p1 = np.array([sx + math.cos(a1) * (R - 0.3), y, sz + math.sin(a1) * (R - 0.3)])
        mid = (p0 + p1) / 2
        ax = (p1 - p0) / np.linalg.norm(p1 - p0)
        az = np.array([ax[2], 0.0, -ax[0]])
        box(p0 + up * 0.55, ax, up, az, (0.06, 0.55, 0.06))
        box(mid + up * 1.0, ax, up, az, (np.linalg.norm(p1 - p0) / 2, 0.04, 0.04))
        box(mid + up * 0.55, ax, up, az, (np.linalg.norm(p1 - p0) / 2, 0.04, 0.04))
    mesh_object("railing", rv, rf, [mats["guardrail"]])
    sv, sf = [], []
    shelter = np.array([sx - math.cos(entry) * 9.0, y, sz - math.sin(entry) * 9.0])
    rv, rf = sv, sf
    ex = np.array([1.0, 0, 0])
    ez = np.array([0, 0, 1.0])
    for dx in (-2.2, 2.2):
        for dz in (-1.6, 1.6):
            box(shelter + np.array([dx, 1.3, dz]), ex, up, ez, (0.18, 1.3, 0.18))
    box(shelter + np.array([0, 2.75, 0]), ex, up, ez, (2.8, 0.15, 2.2))
    box(shelter + np.array([0, 3.1, 0]), ex, up, ez, (2.2, 0.2, 1.6))
    box(shelter + np.array([0, 0.45, 1.3]), ex, up, ez, (2.0, 0.05, 0.25))  # a bench
    mesh_object("shelter", sv, sf, [mats["shelter"]])
    return {"x": sx, "y": y, "z": sz, "radius": R, "shelter": [float(shelter[0]), float(shelter[1]), float(shelter[2])]}


def build_rocks(ter: dict, mats: dict) -> None:
    Y = ter["Y"]
    gz, gx = np.gradient(Y, H.GRID)
    slope = np.degrees(np.arctan(np.hypot(gx, gz)))
    cand = np.argwhere((slope > 32) & (ter["road_dist"] > ter["road_hw"] + 6) & (Y > 3) & ~ter["falls_mask"])
    pick = cand[RNG.choice(len(cand), size=min(160, len(cand)), replace=False)]
    bm = bmesh.new()
    cols = []
    for (iz, ix) in pick:
        x, z = ter["xs"][ix], ter["zs"][iz]
        r = float(RNG.uniform(1.2, 3.2))
        res = bmesh.ops.create_icosphere(bm, subdivisions=1, radius=r)
        sq = RNG.uniform(0.55, 0.9)
        for vtx in res["verts"]:
            vtx.co.x *= RNG.uniform(0.8, 1.2)
            vtx.co.z *= sq
            vtx.co += __import__("mathutils").Vector(to_b(x, Y[iz, ix] + r * 0.25, z))
    me = bpy.data.meshes.new("rocks")
    bm.to_mesh(me)
    bm.free()
    ob = bpy.data.objects.new("rocks", me)
    bpy.context.scene.collection.objects.link(ob)
    me.materials.append(mats["rock"])
    for p in me.polygons:
        p.use_smooth = False


# --------------------------------------------------------------------------- Thendral Falls (G-894)
WATER_REPEAT = 4.0  # metres of falling or running water a texture repeat (the shader scrolls v)


def build_falls(road: H.Road, ter: dict, f: H.Falls, mats: dict) -> dict:
    """The bay off hairpin 6, the cliff, the falling water, the pool, the streams, a rope of floats
    and a stone bench. Returns the falls' block of the data file."""
    from scipy.spatial import cKDTree

    px, pz, rx, rz = f.pool
    h = road.hairpins[H.FALLS_HAIRPIN - 1]
    hx, hz = h["centre"]
    edge_r = H.HAIRPIN_R + H.HALF_WIDTH + H.HAIRPIN_WIDEN - 0.05
    kd = cKDTree(road.xz)
    # Bay: from the hairpin's outer edge to FALLS_BAY_END, paved like the road (city asphalt).
    v, fc, uv = [], [], []
    zs = np.linspace(H.FALLS_BAY_Z[0], H.FALLS_BAY_Z[1], 10)
    cols = 12
    rows = []
    for z in zs:
        dz = z - hz
        x0 = hx + math.sqrt(max(0.0, edge_r ** 2 - dz ** 2))
        row = []
        for k in range(cols):
            t = k / (cols - 1)
            x = x0 + (H.FALLS_BAY_END - x0) * t
            _, i = kd.query([x, z])
            w = min(1.0, max(0.0, (x - x0) / 5.0))
            y = float(road.y[i]) * (1 - w) + f.floor_y * w if k else float(road.y[i]) - 0.01
            row.append(len(v))
            v.append(to_b(x, y, z))
            uv.append(ground_uv(ASPHALT, (x + UV_SHIFT) / ASPHALT_REPEAT, (z + UV_SHIFT) / ASPHALT_REPEAT))
        rows.append(row)
    for a, b in zip(rows[:-1], rows[1:]):
        for k in range(cols - 1):
            fc.append((a[k], b[k], b[k + 1], a[k + 1]))
    ob = mesh_object("falls_bay", v, fc, [mats["road"]], uvs=uv)
    _faces_up(ob)
    # A kerb round the bay's far sides (the city's black-and-white kerb blocks, as the parapets).
    kv, kf, kc = [], [], []
    for (x0, z0, x1, z1) in ((H.FALLS_BAY_END - 0.2, H.FALLS_BAY_Z[0], H.FALLS_BAY_END - 0.2, H.FALLS_BAY_Z[1] - 4.0),):
        n = int(abs(z1 - z0) / 1.0)
        for j in range(n):
            za, zb = z0 + (z1 - z0) * j / n, z0 + (z1 - z0) * (j + 1) / n
            col = (0.92, 0.92, 0.9) if j % 2 == 0 else (0.06, 0.06, 0.06)
            o = len(kv)
            for (x, z) in ((x0 - 0.15, za), (x0 + 0.15, za), (x0 + 0.15, zb), (x0 - 0.15, zb)):
                kv.append(to_b(x, f.floor_y, z))
                kc.append(col)
            for (x, z) in ((x0 - 0.15, za), (x0 + 0.15, za), (x0 + 0.15, zb), (x0 - 0.15, zb)):
                kv.append(to_b(x, f.floor_y + 0.22, z))
                kc.append(col)
            for q in ((0, 1, 2, 3), (4, 7, 6, 5), (0, 4, 5, 1), (1, 5, 6, 2), (2, 6, 7, 3), (3, 7, 4, 0)):
                kf.append(tuple(o + k for k in q))
    mesh_object("falls_kerb", kv, kf, [mats["parapet"]], colours=np.array(kc))
    # Cliff: a rough rock wall on the foot line, leaning back a little, from under the water to the
    # lip's shelf. Vertex colours are the terrain shader's weights (all rock); UVs its repeats.
    cl = f.cliff
    heights = np.linspace(f.water_y - 1.2, f.lip[1] + 0.4, 9)
    cv, cf, cuv, cc = [], [], [], []
    along = np.concatenate([[0], np.cumsum(np.linalg.norm(np.diff(cl, axis=0), axis=1))])
    grid = []
    for j, (x, z) in enumerate(cl):
        out = np.array([x - px, z - pz])
        out /= np.linalg.norm(out)
        col = []
        for k, y in enumerate(heights):
            lean = (y - heights[0]) * H.FALLS_LEAN
            jit = RNG.normal(0, 0.45) if 0 < k < len(heights) - 1 else 0.0
            q = (x + out[0] * (lean + jit), y + (RNG.normal(0, 0.25) if 0 < k < len(heights) - 1 else 0.0), z + out[1] * (lean + jit))
            col.append(len(cv))
            cv.append(to_b(*q))
            cuv.append((along[j] / 6.0, (y - heights[0]) / 6.0))
            cc.append((0.0, 1.0, 0.0))
        grid.append(col)
    for a, b in zip(grid[:-1], grid[1:]):
        for k in range(len(heights) - 1):
            cf.append((a[k], a[k + 1], b[k + 1], b[k]))
    ob = mesh_object("falls_cliff", cv, cf, [mats["cliff"]], colours=np.array(cc), uvs=cuv)
    # Faces towards the pool.
    bm = bmesh.new()
    bm.from_mesh(ob.data)
    for fa in bm.faces:
        c = fa.calc_center_median()
        to_pool = __import__("mathutils").Vector((px - c.x, -pz - c.y, 0))
        if fa.normal.dot(to_pool) < 0:
            fa.normal_flip()
    bm.to_mesh(ob.data)
    bm.free()
    # The falling water: a main sheet from the lip curving out and down to the pool (4 m wide at the
    # top), and a thin strand beside it from a notch a little lower, as real falls split on the rock.
    lx, ly, lz = f.lip
    sv, sf, suv = [], [], []
    drop = ly - f.water_y
    n = 14
    reach = H.FALLS_LEAN * drop + 2.2
    for (ox, oy, w0, w1) in ((0.0, 0.0, 4.0, 5.2), (4.6, -1.2, 0.9, 1.5)):
        base = len(sv)
        d = drop + oy
        for k in range(n + 1):
            t = k / n
            y = ly + oy - d * t
            out = 0.4 + (H.FALLS_LEAN * d + 2.2) * t ** 1.6  # the water leaves the lip and arcs out
            width = w0 + (w1 - w0) * t
            for side in (-1, 1):
                sv.append(to_b(lx + ox + side * width / 2, y, lz + out))
                # v: the same scale on both sheets, so the shader's plunge band meets the pool.
                suv.append(((side + 1) / 2, (drop - (y - f.water_y)) / WATER_REPEAT))
        for k in range(n):
            a2 = base + 2 * k
            sf.append((a2, a2 + 1, a2 + 3, a2 + 2))
    # The plunge foam: a disc on the pool where the main sheet lands (UVs 0..1 across it).
    fx, fz, fr = lx, lz + 0.4 + reach, 4.8
    fv2, ff2, fuv2 = [to_b(fx, f.water_y + 0.04, fz)], [], [(0.5, 0.5)]
    for j in range(32):
        a2 = 2 * math.pi * j / 32
        fv2.append(to_b(fx + math.cos(a2) * fr, f.water_y + 0.04, fz + math.sin(a2) * fr * 0.8))
        fuv2.append((0.5 + math.cos(a2) * 0.5, 0.5 + math.sin(a2) * 0.5))
    for j in range(32):
        ff2.append((0, 1 + (j + 1) % 32, 1 + j))
    ob = mesh_object("falls_foam", fv2, ff2, [mats["water_foam"]], uvs=fuv2)
    _faces_up(ob)
    mesh_object("falls_sheet", sv, sf, [mats["water_fall"]], uvs=suv)
    # The pool: a disc at the water's level; vertex alpha 1 at the bank (the city water shader's shore).
    pv, pf, pc, puv = [(px, f.water_y, pz)], [], [(1.0, 1.0, 1.0, 0.0)], [((px + UV_SHIFT) / 8.0, (pz + UV_SHIFT) / 8.0)]
    k = 40
    for ring, a_shore in ((0.6, 0.35), (1.04, 1.0)):
        for j in range(k):
            a = 2 * math.pi * j / k
            x, z = px + math.cos(a) * rx * ring, pz + math.sin(a) * rz * ring
            pv.append(to_b(x, f.water_y, z) if False else (x, f.water_y, z))
            pc.append((1.0, 1.0, 1.0, a_shore))
            puv.append(((x + UV_SHIFT) / 8.0, (z + UV_SHIFT) / 8.0))
    pv = [to_b(*q) for q in pv]
    for j in range(k):
        pf.append((0, 1 + (j + 1) % k, 1 + j))
        pf.append((1 + j, 1 + (j + 1) % k, 1 + k + (j + 1) % k, 1 + k + j))
    ob = mesh_object("falls_pool", pv, pf, [mats["pool"]], colours=np.array(pc), uvs=puv)
    _faces_up(ob)
    # Streams: the one above the lip and the overflow below the pool, 2.2 m ribbons, v downstream.
    stv, stf, stuv = [], [], []
    for line, downstream in ((f.stream_up[::-1], True), (f.stream_down, True)):
        dist = 0.0
        prev = None
        base = len(stv)
        for j, (x, y, z) in enumerate(line):
            if prev is not None:
                dist += math.dist(prev, (x, y, z))
            prev = (x, y, z)
            nxt = line[min(j + 1, len(line) - 1)]
            prv = line[max(j - 1, 0)]
            d = np.array([nxt[0] - prv[0], nxt[2] - prv[2]])
            d /= max(1e-6, np.linalg.norm(d))
            r = np.array([-d[1], d[0]])
            gy = H.height_at(ter, x, z)
            for side in (-1, 1):
                stv.append(to_b(x + r[0] * side * 1.1, gy + 0.12, z + r[1] * side * 1.1))
                stuv.append(((side + 1) / 2, dist / WATER_REPEAT))
        for j in range(len(line) - 1):
            a = base + 2 * j
            stf.append((a, a + 1, a + 3, a + 2))
    ob = mesh_object("falls_streams", stv, stf, [mats["water_run"]], uvs=stuv)
    _faces_up(ob)
    # A rope of floats across the pool, short of the falls (yellow and red, vertex coloured).
    fv, ff, fcol = [], [], []
    rope_z = pz + 1.5
    for j in range(13):
        x = px - rx * 0.8 + j * (rx * 1.6 / 12)
        res_o = len(fv)
        for (dx, dy, dz) in ((0.3, 0, 0), (-0.3, 0, 0), (0, 0.3, 0), (0, -0.3, 0), (0, 0, 0.3), (0, 0, -0.3)):
            fv.append(to_b(x + dx, f.water_y + 0.1 + dy, rope_z + dz))
            fcol.append((0.95, 0.72, 0.1) if j % 2 else (0.85, 0.2, 0.15))
        for q in ((0, 2, 4), (2, 1, 4), (1, 3, 4), (3, 0, 4), (2, 0, 5), (1, 2, 5), (3, 1, 5), (0, 3, 5)):
            ff.append(tuple(res_o + k for k in q))
    mesh_object("falls_floats", fv, ff, [mats["parapet"]], colours=np.array(fcol))
    # Boulders round the pool's rim and at the cliff's foot (as the hill's other boulders).
    bm = bmesh.new()
    Vec = __import__("mathutils").Vector
    spots = []
    for k in range(16):
        a = math.radians(-20 + 220 * k / 15)  # the open side, east through south to west
        spots.append((px + math.cos(a) * (rx + RNG.uniform(0.6, 2.0)), pz + math.sin(a) * (rz + RNG.uniform(0.5, 1.8)), RNG.uniform(0.6, 1.4)))
    for k in range(9):
        x, z = cl[int(RNG.integers(0, len(cl)))]
        spots.append((x + (px - x) * 0.12, z + (pz - z) * 0.12, RNG.uniform(0.9, 1.8)))
    for (x, z, r) in spots:
        if math.hypot(x - f.relax[0], z - f.relax[2]) < 2.5:
            continue
        res = bmesh.ops.create_icosphere(bm, subdivisions=1, radius=r)
        sq = RNG.uniform(0.5, 0.8)
        for vtx in res["verts"]:
            vtx.co.x *= RNG.uniform(0.8, 1.25)
            vtx.co.z *= sq
            vtx.co += Vec(to_b(x, f.water_y + 0.35 + r * 0.15, z))
    me = bpy.data.meshes.new("falls_rocks")
    bm.to_mesh(me)
    bm.free()
    ob = bpy.data.objects.new("falls_rocks", me)
    bpy.context.scene.collection.objects.link(ob)
    me.materials.append(mats["rock"])
    # A stone bench by the water, facing the falls.
    bx, by_, bz = f.relax
    bv, bf = [], []
    for (cx, cz, hx_, hz_, hy) in ((bx, bz, 1.1, 0.35, 0.45),):
        o = len(bv)
        for sx in (-1, 1):
            for sy in (0, 1):
                for sz in (-1, 1):
                    bv.append(to_b(cx + sx * hx_, by_ - 0.6 + sy * (0.6 + hy), cz + sz * hz_))
        for q in ((0, 1, 3, 2), (4, 6, 7, 5), (0, 4, 5, 1), (2, 3, 7, 6), (1, 5, 7, 3), (0, 2, 6, 4)):
            bf.append(tuple(o + k for k in q))
    mesh_object("falls_bench", bv, bf, [mats["shelter"]])
    board = (H.FALLS_BAY_END - 3.0, f.floor_y + 2.2, H.FALLS_BAY_Z[1] + 1.0)
    return {
        "water_y": round(f.water_y, 2), "floor_y": round(f.floor_y, 2), "drop": round(drop, 2),
        "pool": [round(px, 2), round(pz, 2), round(rx, 2), round(rz, 2)],
        "lip": [round(lx, 2), round(ly, 2), round(lz, 2)],
        "relax": [round(bx, 2), round(by_ + 0.05, 2), round(bz, 2)],
        "board": [round(board[0], 2), round(board[1], 2), round(board[2], 2)],
        "mouth": [round(float(m), 2) for m in f.mouth],
    }


def _faces_up(ob) -> None:
    bm = bmesh.new()
    bm.from_mesh(ob.data)
    for fa in bm.faces:
        if fa.normal.z < 0:
            fa.normal_flip()
    bm.to_mesh(ob.data)
    bm.free()
    ob.data.update()


def tree_spots(ter: dict) -> list[list[float]]:
    Y = ter["Y"]
    gz, gx = np.gradient(Y, H.GRID)
    slope = np.degrees(np.arctan(np.hypot(gx, gz)))
    spots = []
    cell = 10.0  # G-895: a little denser than G-893's 11 m
    xs, zs = ter["xs"], ter["zs"]
    sy = H.height_at(ter, *H.SUMMIT)
    for z in np.arange(zs[0] + 10, zs[-1] - 10, cell):
        for x in np.arange(xs[0] + 10, xs[-1] - 10, cell):
            jx = x + RNG.uniform(-cell / 2, cell / 2)
            jz = z + RNG.uniform(-cell / 2, cell / 2)
            ix = int((jx - xs[0]) / H.GRID)
            iz = int((jz - zs[0]) / H.GRID)
            y = H.height_at(ter, jx, jz)
            if y < 2.0 or slope[iz, ix] > 56:
                continue
            if ter["road_dist"][iz, ix] < ter["road_hw"][iz, ix] + 5.0 or ter["falls_mask"][iz, ix]:
                continue
            if math.hypot(jx - H.SUMMIT[0], jz - H.SUMMIT[1]) < H.SUMMIT_PAD_R + 8:
                continue
            # The view point's view (G-895): the hilltop is open grassland (as the shola hills' tops are),
            # no crown (up to about 22 m for a banyan) rising over a line 12 degrees down from the eye at the railing.
            dv = math.hypot(jx - H.SUMMIT[0], jz - H.SUMMIT[1]) - H.SUMMIT_PAD_R
            if dv < 220.0 and y + 22.0 > sy + 1.7 - dv * math.tan(math.radians(12.0)):
                continue
            dense = 0.45 + 0.5 * min(1.0, y / 200.0)
            if RNG.uniform() > dense:
                continue
            kind = 1 if (y > 120 and RNG.uniform() < 0.45) else 0
            spots.append([round(float(jx), 2), round(y - 0.15, 2), round(float(jz), 2), round(float(RNG.uniform(0.8, 1.3)), 2), kind])
    return spots


def undergrowth_spots(ter: dict, trees: list[list[float]]) -> list[list[float]]:
    """Three places for scrub, grass, a bush or a flowering shrub round each tree, on the ground (the game
    picks the plant)."""
    out = []
    for t in trees:
        for _ in range(3):
            a = RNG.uniform(0, math.tau)
            r = RNG.uniform(1.8, 4.5)
            x, z = t[0] + math.cos(a) * r, t[2] + math.sin(a) * r
            ix = int((x - ter["xs"][0]) / H.GRID)
            iz = int((z - ter["zs"][0]) / H.GRID)
            if not (0 <= ix < len(ter["xs"]) and 0 <= iz < len(ter["zs"])):
                continue
            if ter["road_dist"][iz, ix] < ter["road_hw"][iz, ix] + 3.0 or ter["falls_mask"][iz, ix]:
                continue
            out.append([round(x, 2), round(H.height_at(ter, x, z) - 0.05, 2), round(z, 2), round(float(RNG.uniform(0.8, 1.3)), 2)])
    return out


def main() -> None:
    clear_scene()
    write_textures()
    road = H.build_road()
    ter = H.build_terrain(road)
    falls = H.falls_layout(road)
    FX, FZ = np.meshgrid(ter["xs"], ter["zs"])
    ter["falls_mask"] = H.falls_mask(FX, FZ, falls)
    mats = {
        "terrain": material("hill_terrain", (0.4, 0.45, 0.25, 1), True),
        "road": material("hill_road", (0.3, 0.3, 0.3, 1)),
        "road_bend": material("hill_road_bend", (0.3, 0.3, 0.3, 1)),
        "skirt": material("hill_skirt", (0.35, 0.2, 0.12, 1)),
        "pad": material("hill_pad", (0.42, 0.40, 0.37, 1)),
        "parapet": material("hill_parapet", (0.9, 0.9, 0.9, 1), True),
        "guardrail": material("hill_metal", (0.62, 0.64, 0.66, 1)),
        "chevron": material("hill_chevron", (0.92, 0.72, 0.1, 1)),
        "plate": material("hill_plate", (0.95, 0.78, 0.12, 1)),
        "shelter": material("hill_stone", (0.62, 0.56, 0.48, 1)),
        "rock": material("hill_rock", (0.40, 0.37, 0.34, 1)),
        "paint": material("hill_paint", (0.93, 0.93, 0.9, 1)),
        "cliff": material("hill_cliff", (0.4, 0.38, 0.35, 1), True),
        "water_fall": material("falls_water", (0.8, 0.9, 0.95, 1)),
        "water_run": material("falls_stream", (0.6, 0.75, 0.8, 1)),
        "water_foam": material("falls_foam", (0.9, 0.93, 0.93, 1)),
        "pool": material("falls_pool", (0.2, 0.4, 0.4, 1), True),
    }
    build_terrain(ter, mats)
    build_road(road, mats)
    build_markings(road, mats)
    chevrons = build_edges(road, ter, mats, falls)
    falls_data = build_falls(road, ter, falls, mats)
    plates = plate_spots(road)
    build_plates(plates, mats)
    summit = build_summit(road, ter, mats)
    build_rocks(ter, mats)
    trees = tree_spots(ter)
    under = undergrowth_spots(ter, trees)
    animals = H.animal_zones(road, ter, falls, tuple(summit["shelter"]))
    os.makedirs(os.path.dirname(OUT_GLB), exist_ok=True)
    bpy.ops.export_scene.gltf(filepath=OUT_GLB, export_format="GLB", export_apply=True, export_yup=True,
                              export_vertex_color="ACTIVE", export_all_vertex_colors=False, export_materials="EXPORT",
                              export_normals=True, export_texcoords=True, export_cameras=False, export_lights=False)
    step = 2
    pts = [[round(float(road.xz[i][0]), 2), round(float(road.y[i]), 2), round(float(road.xz[i][1]), 2), round(float(road.hw[i]), 2), int(road.hairpin[i])]
           for i in range(0, len(road.s), step)]
    if (len(road.s) - 1) % step:
        i = len(road.s) - 1
        pts.append([round(float(road.xz[i][0]), 2), round(float(road.y[i]), 2), round(float(road.xz[i][1]), 2), round(float(road.hw[i]), 2), int(road.hairpin[i])])
    data = {
        "format": 1,
        "comment": "Kurinji Hill (G-890), written by tools/hill/build_hill.py. Local metres: +X east, +Y up, +Z south; origin = world metres below.",
        "name_key": "hill.name",
        "model": "res://assets/hill/kurinji_hill.glb",
        "origin": {"x": H.WORLD_ORIGIN[0], "z": H.WORLD_ORIGIN[1]},
        "half": {"x": H.HALF[0], "z": H.HALF[1]},
        "junction": {"x": H.JUNCTION[0], "z": H.JUNCTION[1]},
        "reference": "Terrain detail from SRTM heights of the Kolli Hills' south face (public domain); the hill and its road are invented.",
        "lane_width": H.LANE,
        "grades": {"straight": H.GRADE_STRAIGHT, "hairpin": H.GRADE_HAIRPIN},
        "hairpin_radius": H.HAIRPIN_R,
        "length": round(float(road.s[-1]), 1),
        "top": round(float(road.y.max()), 2),
        "road": {"step": float(step * H.STEP), "fields": ["x", "y", "z", "half_width", "hairpin"], "points": pts},
        "hairpins": [{"number": h["number"], "s": round(h["s_mid"], 1), "y": round(h["y"], 2), "centre": [round(h["centre"][0], 2), round(h["centre"][1], 2)], "turn": h["turn"]} for h in road.hairpins],
        "plates": [{k: (round(v, 3) if isinstance(v, float) else v) for k, v in p.items()} for p in plates],
        "summit": {k: (round(v, 2) if isinstance(v, float) else v) for k, v in summit.items()},
        "trees": trees,
        "undergrowth": under,
        "falls": falls_data,
        "animals": animals,
    }
    os.makedirs(os.path.dirname(OUT_JSON), exist_ok=True)
    with open(OUT_JSON, "w") as f:
        json.dump(data, f, separators=(",", ":"))
    tri = sum(len(o.data.polygons) for o in bpy.data.objects if o.type == "MESH")
    print(f"[hill] road {road.s[-1]:.0f} m, top {road.y.max():.1f} m, {len(road.hairpins)} hairpins, {len(trees)} trees, {len(chevrons)} chevrons, {tri} faces")
    for o in bpy.data.objects:
        if o.type == "MESH":
            print(f"[hill]   {o.name}: {len(o.data.polygons)} faces")
    print(f"[hill] wrote {OUT_GLB} ({os.path.getsize(OUT_GLB) / 1e6:.2f} MB) and {OUT_JSON} ({os.path.getsize(OUT_JSON) / 1e3:.0f} kB)")


main()
