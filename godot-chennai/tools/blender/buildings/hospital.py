"""Builds the Chennai-style hospital compound (decision G-1350) and its manifest.

Run (heavy slot):
    blender --background --python tools/blender/buildings/hospital.py -- <polyhaven_dir> [<preview.png>]

<polyhaven_dir> holds the three CC0 Poly Haven models, one folder each with its 1k glTF:
wheelchair_01, painted_wooden_bench, potted_plant_04 (assets/LICENSES.md). Their textures are
sampled into vertex colours and their meshes reduced, so the compound is one mesh with one
vertex-colour material. Everything else is original geometry made here. No emblem of any
organisation: the medical plus is teal, never red.

Output (assets/buildings/hospital/): hospital_lod0.glb, hospital_lod1.glb, hospital_lod2.glb,
hospital_ground.glb (the paving and markings, a mesh of its own so it casts no shadow: a flat
slab that shadows itself shows stripes under a low sun) and
hospital.json (solid boxes, board faces, triangle counts, LOD distances).

All coordinates here are the game's site frame: +X along the road, +Y up, +Z to the road; the
origin is the middle of the front wall's road face; the compound runs to z = -34.
"""

import json
import math
import os
import sys

import bpy
from mathutils import Matrix, Vector

ROOT = os.path.abspath(os.path.join(os.path.dirname(__file__), "..", "..", ".."))
OUT = os.path.join(ROOT, "assets", "buildings", "hospital")

FRONT = 36.0
DEPTH = 34.0
GATE = 9.0

PLASTER = 0xEBDFC0
PLASTER_SHADE = 0xD6C7A4
TRIM = 0x8E3F2E
PLINTH = 0x6A5E52
CONCRETE = 0xB9B3A6
PAVING = 0xA7A196
PAVING_DARK = 0x918C83
GLASS = 0x2E404C
FRAME = 0xE8E6DF
DOOR = 0x1F3138
GRILLE = 0x3D4449
TEAL = 0x0F7A74
WHITE = 0xF2F2EE
BLACK = 0x1B1D20
TYRE = 0x151515
STEEL = 0x9AA1A6
YELLOW = 0xE0B02C
AMBER = 0xE08A1E
BLUE = 0x2458C8
GREEN = 0x4F6B34
SOIL = 0x6B4B35
MATTRESS = 0x4E7F86
TAIL = 0x9B2A1C


def linear(c):
    return c / 12.92 if c <= 0.04045 else ((c + 0.055) / 1.055) ** 2.4


def rgb(h):
    return ((h >> 16 & 255) / 255.0, (h >> 8 & 255) / 255.0, (h & 255) / 255.0)


class Mesh:
    """Triangles with one colour (sRGB) per corner."""

    def __init__(self):
        self.verts = []
        self.faces = []
        self.cols = []

    def poly(self, pts, colour):
        c = rgb(colour) if isinstance(colour, int) else colour
        n = len(self.verts)
        self.verts.extend(pts)
        for i in range(1, len(pts) - 1):
            self.faces.append((n, n + i, n + i + 1))
            self.cols.append((c, c, c))

    def tri(self, pts, cols):
        n = len(self.verts)
        self.verts.extend(pts)
        self.faces.append((n, n + 1, n + 2))
        self.cols.append(tuple(cols))

    def box(self, x0, y0, z0, x1, y1, z1, colour, bottom=False, skip=""):
        """Axis box; faces wound outwards. `skip`: any of 'FBLRT' not built."""
        p = lambda x, y, z: Vector((x, y, z))
        if "F" not in skip:
            self.poly([p(x0, y0, z1), p(x1, y0, z1), p(x1, y1, z1), p(x0, y1, z1)], colour)
        if "B" not in skip:
            self.poly([p(x1, y0, z0), p(x0, y0, z0), p(x0, y1, z0), p(x1, y1, z0)], colour)
        if "L" not in skip:
            self.poly([p(x0, y0, z0), p(x0, y0, z1), p(x0, y1, z1), p(x0, y1, z0)], colour)
        if "R" not in skip:
            self.poly([p(x1, y0, z1), p(x1, y0, z0), p(x1, y1, z0), p(x1, y1, z1)], colour)
        if "T" not in skip:
            self.poly([p(x0, y1, z1), p(x1, y1, z1), p(x1, y1, z0), p(x0, y1, z0)], colour)
        if bottom:
            self.poly([p(x0, y0, z0), p(x1, y0, z0), p(x1, y0, z1), p(x0, y0, z1)], colour)

    def cyl(self, centre, axis, radius, length, sides, colour, caps=True):
        a = Vector(axis).normalized()
        u = a.orthogonal().normalized()
        w = a.cross(u)
        c = Vector(centre)
        lo, hi = [], []
        for i in range(sides):
            t = math.tau * i / sides
            r = u * math.cos(t) * radius + w * math.sin(t) * radius
            lo.append(c - a * length / 2 + r)
            hi.append(c + a * length / 2 + r)
        for i in range(sides):
            j = (i + 1) % sides
            self.poly([lo[i], lo[j], hi[j], hi[i]], colour)
        if caps:
            self.poly(hi, colour)
            self.poly(list(reversed(lo)), colour)

    def append(self, other, matrix):
        n = len(self.verts)
        self.verts.extend(matrix @ v for v in other.verts)
        self.faces.extend(tuple(i + n for i in f) for f in other.faces)
        self.cols.extend(other.cols)


# --- The Poly Haven props -------------------------------------------------------------------------

def load_prop(folder, name, target_tris, size_axis, size):
    """A CC0 model as a vertex-coloured Mesh in the site frame, feet on y = 0, `size` metres
    along `size_axis` (0 x, 1 y, 2 z)."""
    bpy.ops.wm.read_factory_settings(use_empty=True)
    bpy.ops.import_scene.gltf(filepath=os.path.join(folder, name, name + "_1k.gltf"))
    objs = [o for o in bpy.context.scene.objects if o.type == "MESH"]
    out = Mesh()
    total = sum(sum(len(p.vertices) - 2 for p in o.data.polygons) for o in objs)
    for o in objs:
        if total > target_tris:
            m = o.modifiers.new("d", "DECIMATE")
            m.ratio = target_tris / total
        dg = bpy.context.evaluated_depsgraph_get()
        ev = o.evaluated_get(dg)
        me = ev.to_mesh()
        me.calc_loop_triangles()
        uv = me.uv_layers.active
        images = []
        for mat in me.materials:
            images.append(_base_colour(mat))
        world = o.matrix_world
        for lt in me.loop_triangles:
            pts, cols = [], []
            img = images[lt.material_index] if images else None
            uvs = [uv.data[i].uv for i in lt.loops] if uv else []
            mid = (uvs[0] + uvs[1] + uvs[2]) / 3 if uv else None
            for k in range(3):
                v = world @ me.vertices[lt.vertices[k]].co
                pts.append(Vector((v.x, v.z, -v.y)))  # Blender Z-up back to the site frame
                if img is None or not uv:
                    cols.append((0.55, 0.55, 0.55))
                else:
                    # Pulled towards the triangle's middle: seams in the atlas are not sampled.
                    cols.append(_sample(img, uvs[k] * 0.7 + mid * 0.3))
            out.tri(pts, cols)
        ev.to_mesh_clear()
    lo = Vector([min(v[i] for v in out.verts) for i in range(3)])
    hi = Vector([max(v[i] for v in out.verts) for i in range(3)])
    s = size / (hi[size_axis] - lo[size_axis])
    base = Vector(((lo.x + hi.x) / 2, lo.y, (lo.z + hi.z) / 2))
    out.verts = [(v - base) * s for v in out.verts]
    out.size = (hi - lo) * s
    return out


def _base_colour(mat):
    for node in mat.node_tree.nodes:
        if node.type == "BSDF_PRINCIPLED":
            link = node.inputs["Base Color"].links
            if link and link[0].from_node.type == "TEX_IMAGE":
                img = link[0].from_node.image
                return (img.size[0], img.size[1], list(img.pixels), img.channels)
    return None


def _sample(img, uv):
    w, h, px, ch = img
    x = int((uv.x % 1.0) * (w - 1))
    y = int((uv.y % 1.0) * (h - 1))
    i = (y * w + x) * ch
    return (px[i], px[i + 1], px[i + 2])


# --- The compound ---------------------------------------------------------------------------------

solids = []


def solid(x0, y0, z0, x1, y1, z1):
    solids.append([round((x0 + x1) / 2, 3), round((y0 + y1) / 2, 3), round((z0 + z1) / 2, 3),
                   round(x1 - x0, 3), round(y1 - y0, 3), round(z1 - z0, 3)])


def ground(m):
    h = FRONT / 2
    m.box(-h, 0.0, -DEPTH, h, 0.025, 0.0, PAVING, skip="FBLR")
    # The drive from the gate to the porch and the ambulance bay beside it.
    m.box(-GATE / 2 + 0.4, 0.0, -17.0, GATE / 2 - 0.4, 0.032, 0.6, PAVING_DARK, skip="FBLR")
    for x in (7.4, 15.6):
        m.box(x - 0.08, 0.0, -17.5, x + 0.08, 0.04, -6.0, YELLOW, skip="FBLR")
    m.box(7.4, 0.0, -6.08, 15.6, 0.04, -5.92, YELLOW, skip="FBLR")
    # Garden strips along the front wall, either side of the gate.
    for x0, x1 in ((-17.4, -7.0), (7.0, 17.4)):
        m.box(x0, 0.0, -2.3, x1, 0.18, -0.5, CONCRETE)
        m.box(x0 + 0.12, 0.18, -2.18, x1 - 0.12, 0.2, -0.62, GREEN, skip="FBLR")


def walls(m, lod):
    h = FRONT / 2
    t = 0.25
    wh = 1.8
    g = GATE / 2
    runs = [(-h, -t, -g, 0.0), (g, -t, h, 0.0), (-h, -DEPTH, -h + t, -t), (h - t, -DEPTH, h, -t),
            (-h + t, -DEPTH, h - t, -DEPTH + t)]
    for x0, z0, x1, z1 in runs:
        m.box(x0, 0.0, z0, x1, wh, z1, PLASTER)
        if lod < 2:
            m.box(x0 - 0.02, 0.0, z0 - 0.02, x1 + 0.02, 0.35, z1 + 0.02, PLINTH, skip="T")
            m.box(x0 - 0.04, wh, z0 - 0.04, x1 + 0.04, wh + 0.1, z1 + 0.04, TRIM)
        solid(x0, 0.0, z0, x1, wh, z1)
    # Gate pillars carrying the name arch (the ambulance passes under: 4.1 m clear).
    for x in (-g - 0.35, g + 0.35):
        m.box(x - 0.4, 0.0, -0.55, x + 0.4, 5.5, 0.25, PLASTER_SHADE)
        m.box(x - 0.48, 5.5, -0.63, x + 0.48, 5.68, 0.33, TRIM)
        if lod < 2:
            m.box(x - 0.43, 0.0, -0.58, x + 0.43, 0.6, 0.28, PLINTH, skip="T")
        solid(x - 0.4, 0.0, -0.55, x + 0.4, 5.5, 0.25)
    m.box(-g, 4.1, -0.28, g, 5.45, -0.02, TEAL, bottom=True)
    if lod == 0:
        # Piers along the wall and the two grille leaves of the gate, swung open into the yard.
        x = -h + 0.2
        while x < h:
            if abs(x) > g + 1.2:
                m.box(x - 0.2, 0.0, -0.33, x + 0.2, wh + 0.22, 0.08, PLASTER_SHADE)
            x += 3.4
        for side in (-1.0, 1.0):
            hinge = side * (g - 0.1)
            leaf = g - 0.2
            a = math.radians(84)
            leaf_mesh = Mesh()
            for y in (0.2, 1.75):
                leaf_mesh.box(0, y - 0.05, -0.03, leaf, y + 0.05, 0.03, GRILLE, bottom=True)
            for k in range(13):
                bx = k * (leaf - 0.05) / 12
                leaf_mesh.box(bx, 0.15, -0.02, bx + 0.05, 1.8, 0.02, GRILLE)
            direction = Vector((-side * math.cos(a), 0.0, -math.sin(a)))
            basis = Matrix((direction, Vector((0, 1, 0)), direction.cross(Vector((0, 1, 0))))).transposed()
            m.append(leaf_mesh, Matrix.Translation((hinge, 0.0, -0.45)) @ basis.to_4x4())


def window(m, x, y, z, face, lod, w=1.5, h=1.7):
    """A window on a wall whose outward direction is `face` (+1: +Z, -1: -Z)."""
    def slab(x0, y0, x1, y1, d0, d1, colour):
        za, zb = sorted((z + face * d0, z + face * d1))
        m.box(x0, y0, za, x1, y1, zb, colour, skip="B" if face > 0 else "F")
    slab(x - w / 2, y, x + w / 2, y + h, 0.0, 0.03, GLASS)
    if lod == 0:
        slab(x - 0.035, y, x + 0.035, y + h, 0.03, 0.06, FRAME)
        slab(x - w / 2, y + h * 0.66, x + w / 2, y + h * 0.66 + 0.07, 0.03, 0.06, FRAME)
        slab(x - w / 2 - 0.08, y - 0.1, x + w / 2 + 0.08, y, 0.0, 0.14, FRAME)
        # The concrete sunshade over it.
        slab(x - w / 2 - 0.2, y + h + 0.12, x + w / 2 + 0.2, y + h + 0.22, 0.0, 0.55, CONCRETE)


def side_window(m, x, y, z, face, lod):
    xa, xb = sorted((x, x + face * 0.03))
    m.box(xa, y, z - 0.65, xb, y + 1.6, z + 0.65, GLASS, skip="L" if face > 0 else "R")
    if lod == 0:
        xa, xb = sorted((x, x + face * 0.5))
        m.box(xa, y + 1.72, z - 0.85, xb, y + 1.82, z + 0.85, CONCRETE, bottom=True)


def plus(m, x, y, z, size, face=1.0):
    """The teal medical plus on a white plate (not the protected red emblem)."""
    s = size / 2
    d = lambda a: tuple(sorted((z, z + face * a)))
    m.box(x - s * 1.25, y - s * 1.25, d(0.06)[0], x + s * 1.25, y + s * 1.25, d(0.06)[1], WHITE)
    a = s / 3
    for bx, by in ((a, s), (s, a)):
        m.box(x - bx, y - by, d(0.1)[0], x + bx, y + by, d(0.1)[1], TEAL)


def building(m, lod):
    storey = 3.5
    top = storey * 3
    x0, x1 = -15.0, 15.0
    z0, z1 = -33.0, -23.5
    cx, cz1, ctop = 6.0, -22.6, top + 1.7
    # The two wings and the central bay in front of them.
    m.box(x0, 0.0, z0, x1, top, z1, PLASTER, skip="T")
    m.box(x0 + 0.2, top, z0 + 0.2, x1 - 0.2, top + 0.02, z1 - 0.2, CONCRETE, skip="FBLR")
    m.box(-cx, 0.0, z1, cx, ctop, cz1, PLASTER, skip="BT")
    m.box(-cx, top, z1 - 2.0, cx, ctop, z1, PLASTER_SHADE, skip="TF")
    m.box(-cx - 0.2, ctop, z1 - 2.2, cx + 0.2, ctop + 0.22, cz1 + 0.2, TRIM, bottom=True)
    solid(x0, 0.0, z0, x1, top, z1)
    solid(-cx, 0.0, z1, cx, ctop, cz1)
    # Plinth, floor bands, parapet.
    if lod < 2:
        m.box(x0 - 0.06, 0.0, z0 - 0.06, x1 + 0.06, 0.5, z1 + 0.06, PLINTH, skip="T")
    for f in (1, 2, 3):
        y = storey * f
        m.box(x0 - 0.1, y - 0.14, z0 - 0.1, x1 + 0.1, y + 0.1, z1 + 0.1, TRIM, bottom=True)
        if lod < 2 and f < 3:
            m.box(-cx - 0.08, y - 0.14, z1, cx + 0.08, y + 0.1, cz1 + 0.08, TRIM, bottom=True, skip="B")
    for a, b, c, d in ((x0, z0, x1, z0 + 0.2), (x0, z1 - 0.2, -cx, z1), (cx, z1 - 0.2, x1, z1),
                       (x0, z0 + 0.2, x0 + 0.2, z1 - 0.2), (x1 - 0.2, z0 + 0.2, x1, z1 - 0.2)):
        m.box(a, top + 0.1, b, c, top + 1.0, d, PLASTER_SHADE)
    # Windows.
    if lod == 2:
        for f in range(3):
            y = 1.1 + storey * f
            for a, b in ((x0 + 0.8, -cx - 0.8), (cx + 0.8, x1 - 0.8)):
                m.box(a, y, z1, b, y + 1.5, z1 + 0.03, GLASS, skip="B")
            if f:
                m.box(-cx + 0.8, y, cz1, cx - 0.8, y + 1.5, cz1 + 0.03, GLASS, skip="B")
    else:
        for f in range(3):
            y = 1.05 + storey * f
            for k in range(4):
                for side in (-1.0, 1.0):
                    window(m, side * (cx + 1.15 + k * 2.25), y, z1, 1.0, lod)
            if f:
                for x in (-4.2, -1.9, 1.9, 4.2):
                    window(m, x, y, cz1, 1.0, lod)
            for k in range(10):
                window(m, x0 + 1.8 + k * 2.93, y, z0, -1.0, 1 if lod == 0 and f == 0 else lod)
            for z in (-30.8, -26.0):
                side_window(m, x0, y, z, -1.0, lod)
                side_window(m, x1, y, z, 1.0, lod)
    plus(m, 0.0, top + 0.75, cz1, 1.5)
    # The entrance: glass doors in a teal surround, up two steps.
    m.box(-2.1, 0.0, cz1, 2.1, 3.2, cz1 + 0.05, TEAL, skip="B")
    m.box(-1.8, 0.3, cz1 + 0.05, 1.8, 2.9, cz1 + 0.07, DOOR, skip="B")
    if lod == 0:
        for x in (-0.9, 0.0, 0.9):
            m.box(x - 0.03, 0.3, cz1 + 0.07, x + 0.03, 2.9, cz1 + 0.09, FRAME, skip="B")
        m.box(-1.8, 2.3, cz1 + 0.07, 1.8, 2.36, cz1 + 0.09, FRAME, skip="B")
    if lod < 2:
        m.box(-2.6, 0.0, cz1, 2.6, 0.3, cz1 + 0.7, CONCRETE, skip="B")
        m.box(-2.9, 0.0, cz1, 2.9, 0.15, cz1 + 1.1, CONCRETE, skip="B")
    # The porch: round columns and a flat roof with a deep fascia (the board hangs on it).
    pz = -16.6
    sides = 10 if lod == 0 else 6
    for x in (-5.4, 5.4):
        for z in (pz - 0.4, -20.0):
            m.cyl((x, 2.05, z), (0, 1, 0), 0.26, 4.1, sides, PLASTER_SHADE, caps=False)
            if lod == 0:
                m.box(x - 0.36, 0.0, z - 0.36, x + 0.36, 0.45, z + 0.36, PLINTH)
                m.box(x - 0.34, 3.95, z - 0.34, x + 0.34, 4.1, z + 0.34, TRIM)
            solid(x - 0.3, 0.0, z - 0.3, x + 0.3, 4.1, z + 0.3)
    m.box(-5.9, 4.1, cz1, 5.9, 4.4, pz, CONCRETE, bottom=True, skip="B")
    m.box(-5.9, 4.4, pz - 0.25, 5.9, 5.15, pz, PLASTER, skip="")
    for x0f, x1f in ((-5.9, -5.65), (5.65, 5.9)):
        m.box(x0f, 4.4, cz1, x1f, 5.15, pz - 0.25, PLASTER, skip="B")
    m.box(-6.0, 5.15, cz1, 6.0, 5.3, pz + 0.1, TRIM, skip="B")
    if lod < 2:
        plus(m, -5.0, 4.77, pz, 0.5)
        plus(m, 5.0, 4.77, pz, 0.5)
    # Roof: water tanks on a stand, the stair head room.
    for x in (-11.5, -9.3, 10.5):
        m.box(x - 0.9, top, -31.4, x + 0.9, top + 0.9, -29.6, CONCRETE)
        m.cyl((x, top + 1.65, -30.5), (0, 1, 0), 0.8, 1.5, 10 if lod == 0 else 6, BLACK)
    m.box(6.2, top, -32.4, 9.0, top + 2.3, -29.8, PLASTER_SHADE)
    if lod == 0:
        # Rain-water pipes and the wall-mounted air conditioners of the wards.
        for x in (x0 + 0.35, -cx - 0.25, cx + 0.25, x1 - 0.35):
            m.box(x - 0.06, 0.5, z1, x + 0.06, top, z1 + 0.12, GRILLE, skip="B")
        for x, y in ((-12.5, 3.0), (-8.0, 6.5), (8.0, 3.0), (12.5, 6.5), (10.25, 9.9)):
            m.box(x - 0.45, y, z1, x + 0.45, y + 0.42, z1 + 0.3, FRAME, bottom=True, skip="B")
            m.box(x - 0.3, y + 0.08, z1 + 0.3, x + 0.3, y + 0.34, z1 + 0.32, STEEL, skip="B")


def ambulance(m, x, z, lod):
    """A white ambulance van, nose to the street (+Z): teal band and plus, blue beacons."""
    def body(side_pts, half, colour):
        # A prism along X from a side outline [(z, y)] (anticlockwise seen from +X).
        right = [Vector((x + half, y, z + zz)) for zz, y in side_pts]
        left = [Vector((x - half, y, z + zz)) for zz, y in side_pts]
        m.poly(list(reversed(right)), colour)
        m.poly(left, colour)
        for i in range(len(side_pts)):
            j = (i + 1) % len(side_pts)
            m.poly([right[i], right[j], left[j], left[i]], colour)

    # Side outline: z to the nose is positive.
    outline = [(2.55, 0.55), (2.55, 1.05), (2.3, 1.3), (1.85, 1.42), (1.25, 2.3), (0.9, 2.5),
               (-2.45, 2.5), (-2.55, 2.35), (-2.55, 0.55)]
    body(outline, 1.0, WHITE)
    wheel_sides = 12 if lod == 0 else 8
    for dx in (-0.92, 0.92):
        for dz in (-1.7, 1.65):
            m.cyl((x + dx, 0.38, z + dz), (1, 0, 0), 0.38, 0.26, wheel_sides, TYRE)
            if lod == 0:
                m.cyl((x + dx * 1.15, 0.38, z + dz), (1, 0, 0), 0.2, 0.03, 8, STEEL)
    if lod < 2:
        # Windscreen on the slope, cab windows, the teal band, the plus, lamps and beacons.
        m.poly([Vector((x - 0.88, 1.52, z + 1.82)), Vector((x + 0.88, 1.52, z + 1.82)),
                Vector((x + 0.88, 2.22, z + 1.34)), Vector((x - 0.88, 2.22, z + 1.34))], GLASS)
        for s in (-1.0, 1.0):
            xa, xb = sorted((x + s * 1.0, x + s * 1.015))
            m.box(xa, 1.5, z + 0.45, xb, 2.1, z + 1.25, GLASS)
            m.box(xa, 1.05, z - 2.5, xb, 1.32, z + 2.2, TEAL)
            for by, bz in ((0.34, 0.11), (0.11, 0.34)):
                m.box(xa - 0.004, 1.88 - by, z - 0.9 - bz, xb + 0.004, 1.88 + by, z - 0.9 + bz, TEAL)
        m.box(x - 0.88, 1.5, z - 2.57, x - 0.08, 2.05, z - 2.55, GLASS)
        m.box(x + 0.08, 1.5, z - 2.57, x + 0.88, 2.05, z - 2.55, GLASS)
        m.box(x - 0.8, 2.5, z + 0.35, x - 0.05, 2.66, z + 0.65, BLUE)
        m.box(x + 0.05, 2.5, z + 0.35, x + 0.8, 2.66, z + 0.65, AMBER)
        for s in (-1.0, 1.0):
            m.box(x + s * 0.62 - 0.18, 0.86, z + 2.55, x + s * 0.62 + 0.18, 1.04, z + 2.57, FRAME)
            m.box(x + s * 0.8 - 0.1, 0.9, z - 2.57, x + s * 0.8 + 0.1, 1.2, z - 2.55, TAIL)
        m.box(x - 1.02, 0.45, z + 2.4, x + 1.02, 0.68, z + 2.65, BLACK)
        m.box(x - 1.02, 0.45, z - 2.65, x + 1.02, 0.68, z - 2.4, BLACK)
    solid(x - 1.05, 0.0, z - 2.65, x + 1.05, 2.5, z + 2.65)


def trolley(m, x, z, lod):
    """A stretcher trolley, long along Z."""
    m.box(x - 0.34, 0.72, z - 0.95, x + 0.34, 0.82, z + 0.95, STEEL, bottom=True)
    m.box(x - 0.31, 0.82, z - 0.9, x + 0.31, 0.92, z + 0.9, MATTRESS)
    m.box(x - 0.26, 0.92, z - 0.86, x + 0.26, 0.99, z - 0.5, WHITE)
    for dx in (-0.28, 0.28):
        for dz in (-0.8, 0.8):
            m.box(x + dx - 0.025, 0.12, z + dz - 0.025, x + dx + 0.025, 0.72, z + dz + 0.025, STEEL)
            m.cyl((x + dx, 0.09, z + dz), (1, 0, 0), 0.09, 0.05, 8, TYRE)
    solid(x - 0.36, 0.0, z - 0.96, x + 0.36, 1.0, z + 0.96)


def booth(m, x, z, lod):
    """The watchman's booth inside the gate."""
    m.box(x - 0.9, 0.0, z - 0.9, x + 0.9, 2.5, z + 0.9, PLASTER)
    m.box(x - 1.15, 2.5, z - 1.15, x + 1.15, 2.66, z + 1.15, TRIM, bottom=True)
    m.box(x - 0.6, 1.1, z + 0.9, x + 0.6, 2.0, z + 0.92, GLASS, skip="B")
    m.box(x + 0.9, 0.0, z - 0.45, x + 0.92, 2.05, z + 0.35, DOOR, skip="L")
    solid(x - 0.9, 0.0, z - 0.9, x + 0.9, 2.5, z + 0.9)


def props(m, lod, kit):
    if lod < 2:
        ambulance(m, 11.5, -11.5, lod)
        trolley(m, 7.9, -19.2, lod)
        booth(m, -8.2, -2.0 - 1.6, lod)
    else:
        m.box(10.5, 0.3, -14.0, 12.5, 2.5, -9.0, WHITE)
        solid(10.45, 0.0, -14.15, 12.55, 2.5, -8.85)
    if lod > 0:
        return
    bench, chair, plant = kit
    # Waiting benches under a lean-to along the left wall, facing the forecourt.
    for z in (-8.0, -11.0, -14.0):
        m.append(bench, Matrix.Translation((-16.4, 0.0, z)) @ Matrix.Rotation(math.pi / 2, 4, "Y") @ Matrix.Scale(1.45, 4))
        solid(-16.8, 0.0, z - 0.85, -16.0, 0.8, z + 0.85)
    for z in (-6.2, -9.5, -12.5, -15.8):
        m.box(-15.3, 0.0, z - 0.05, -15.2, 2.55, z + 0.05, STEEL)
        solid(-15.32, 0.0, z - 0.07, -15.18, 2.55, z + 0.07)
    m.box(-17.75, 2.55, -16.2, -14.9, 2.65, -5.8, TEAL, bottom=True)
    # A wheelchair by the porch column, a second beside the benches.
    m.append(chair, Matrix.Translation((-6.4, 0.0, -17.6)) @ Matrix.Rotation(math.radians(35), 4, "Y"))
    solid(-6.85, 0.0, -18.05, -5.95, 1.0, -17.15)
    m.append(chair, Matrix.Translation((-15.9, 0.0, -17.6)) @ Matrix.Rotation(math.radians(95), 4, "Y"))
    solid(-16.4, 0.0, -18.1, -15.4, 1.0, -17.1)
    for x, z in ((-3.4, -21.9), (3.4, -21.9), (-5.8, -1.2), (5.8, -1.2), (-6.4, -15.8), (6.4, -15.8)):
        y = 0.18 if z > -2.0 else 0.0
        m.append(plant, Matrix.Translation((x, y, z)))
        solid(x - 0.25, 0.0, z - 0.25, x + 0.25, 0.7, z + 0.25)


def build(lod, kit):
    m = Mesh()
    solids.clear()
    walls(m, lod)
    building(m, lod)
    props(m, lod, kit)
    return m


def to_object(m, name):
    me = bpy.data.meshes.new(name)
    # The game's frame to Blender's Z-up: glTF export turns it back.
    me.from_pydata([(v.x, -v.z, v.y) for v in m.verts], [], m.faces)
    me.update()
    layer = me.color_attributes.new("Col", "BYTE_COLOR", "CORNER")
    for p in me.polygons:
        cols = m.cols[p.index]
        for k, li in enumerate(p.loop_indices):
            c = cols[k]
            layer.data[li].color_srgb = (c[0], c[1], c[2], 1.0)
    me.color_attributes.active_color = layer
    mat = bpy.data.materials.new("hospital_vertex")
    mat.use_nodes = True
    nodes = mat.node_tree.nodes
    attr = nodes.new("ShaderNodeVertexColor")
    attr.layer_name = "Col"
    bsdf = next(n for n in nodes if n.type == "BSDF_PRINCIPLED")
    mat.node_tree.links.new(attr.outputs["Color"], bsdf.inputs["Base Color"])
    bsdf.inputs["Roughness"].default_value = 0.9
    me.materials.append(mat)
    ob = bpy.data.objects.new(name, me)
    bpy.context.scene.collection.objects.link(ob)
    return ob


def main():
    args = sys.argv[sys.argv.index("--") + 1:]
    ph = args[0]
    preview = args[1] if len(args) > 1 else ""
    kit = (load_prop(ph, "painted_wooden_bench", 650, 0, 1.2),
           load_prop(ph, "wheelchair_01", 1400, 1, 1.0),
           load_prop(ph, "potted_plant_04", 500, 1, 0.75))
    bpy.ops.wm.read_factory_settings(use_empty=True)
    os.makedirs(OUT, exist_ok=True)
    tris = []
    main_solids = []
    paving = Mesh()
    ground(paving)
    paving_object = to_object(paving, "hospital_ground")
    export(paving_object, "hospital_ground")
    for lod in (0, 1, 2):
        m = build(lod, kit)
        if lod == 0:
            main_solids = list(solids)
        ob = to_object(m, "hospital_lod%d" % lod)
        export(ob, "hospital_lod%d" % lod)
        tris.append(len(m.faces))
        if lod == 0 and preview:
            render(preview)
        bpy.data.objects.remove(ob)
    manifest = {
        "triangles": tris,
        "ground_triangles": len(paving.faces),
        "lod_distances_m": [55.0, 140.0, 420.0],
        # Board faces, site frame: centre, width, height, facing (+1 to the road, -1 inwards), text.
        "boards": [
            {"at": [0.0, 4.775, -0.0], "size": [8.8, 1.25], "face": 1, "text": "name"},
            {"at": [0.0, 4.775, -0.30], "size": [8.8, 1.25], "face": -1, "text": "name"},
            {"at": [0.0, 4.775, -16.58], "size": [8.6, 0.68], "face": 1, "text": "emergency"},
        ],
        "emergency": {"ta": "அவசர சிகிச்சைப் பிரிவு", "en": "EMERGENCY"},
        "solids": main_solids,
    }
    with open(os.path.join(OUT, "hospital.json"), "w", encoding="utf-8") as f:
        json.dump(manifest, f, separators=(",", ":"), ensure_ascii=False)
    print("hospital: triangles", tris, "solids", len(main_solids))


def export(ob, name):
    bpy.ops.object.select_all(action="DESELECT")
    ob.select_set(True)
    bpy.context.view_layer.objects.active = ob
    bpy.ops.export_scene.gltf(filepath=os.path.join(OUT, name + ".glb"), export_format="GLB",
                              use_selection=True, export_vertex_color="ACTIVE", export_texcoords=False,
                              export_normals=True, export_animations=False)


def render(path):
    scene = bpy.context.scene
    cam = bpy.data.cameras.new("cam")
    cam.lens = 28
    ob = bpy.data.objects.new("cam", cam)
    scene.collection.objects.link(ob)
    sun = bpy.data.lights.new("sun", "SUN")
    sun.energy = 3.0
    so = bpy.data.objects.new("sun", sun)
    so.rotation_euler = (math.radians(50), 0, math.radians(25))
    scene.collection.objects.link(so)
    world = bpy.data.worlds.new("w")
    world.use_nodes = True
    world.node_tree.nodes["Background"].inputs[0].default_value = (0.5, 0.65, 0.85, 1)
    world.node_tree.nodes["Background"].inputs[1].default_value = 0.8
    scene.world = world
    scene.render.resolution_x = 1280
    scene.render.resolution_y = 720
    scene.view_settings.view_transform = "Standard"
    scene.camera = ob
    for i, (eye, look) in enumerate((((22, 17, 22), (0, 2, -16)), ((2, 2.0, -9), (-8, 2, -18)))):
        e = Vector((eye[0], -eye[2], eye[1]))
        t = Vector((look[0], -look[2], look[1]))
        ob.location = e
        ob.rotation_euler = (t - e).to_track_quat("-Z", "Y").to_euler()
        scene.render.filepath = path.replace(".png", "_%d.png" % i)
        bpy.ops.render.render(write_still=True)
    bpy.data.objects.remove(ob)
    bpy.data.objects.remove(so)


main()
