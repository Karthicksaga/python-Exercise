"""Triangle accumulator and primitives for the shop assets, written in Godot coordinates:
+X right as seen from the street, +Y up, +Z towards the street. Faces are counter-clockwise seen
from outside. UVs are given as fractions of a named atlas cell (v = 0 at the top of the cell).
Pure Python: the Blender side (``build_shops.py``) turns an ``Acc`` into a mesh.
"""
from __future__ import annotations

import math
import random

import layout as L

TAU = math.tau


def add(a, b):
    return (a[0] + b[0], a[1] + b[1], a[2] + b[2])


def sub(a, b):
    return (a[0] - b[0], a[1] - b[1], a[2] - b[2])


def mul(a, s):
    return (a[0] * s, a[1] * s, a[2] * s)


def cross(a, b):
    return (a[1] * b[2] - a[2] * b[1], a[2] * b[0] - a[0] * b[2], a[0] * b[1] - a[1] * b[0])


def norm(a):
    n = math.sqrt(a[0] ** 2 + a[1] ** 2 + a[2] ** 2) or 1.0
    return (a[0] / n, a[1] / n, a[2] / n)


def rot(p, rx=0.0, ry=0.0, rz=0.0):
    """Rotate about X, then Z, then Y (radians): tilt first, heading last."""
    x, y, z = p
    c, s = math.cos(rx), math.sin(rx)
    y, z = y * c - z * s, y * s + z * c
    c, s = math.cos(rz), math.sin(rz)
    x, y = x * c - y * s, x * s + y * c
    c, s = math.cos(ry), math.sin(ry)
    x, z = x * c + z * s, -x * s + z * c
    return (x, y, z)


class Model:
    """A prepared photoscan: triangles in its own space (origin at the bottom centre)."""

    def __init__(self, verts, faces, size):
        self.verts = verts          # [(x, y, z)]
        self.faces = faces          # [([i, i, i], [(U, V), ...])] with final atlas UVs
        self.size = size            # (w, h, d)

    @property
    def tris(self):
        return len(self.faces)


class Acc:
    def __init__(self):
        self.verts: list = []
        self.faces: list = []   # (indices, [(U, V)])
        self._stack: list = []
        self.soft: set[int] = set()   # vertices of round things: shaded smooth across any edge

    # ---------------------------------------------------------- transforms
    def push(self, pos=(0, 0, 0), ry=0.0, rx=0.0, rz=0.0):
        self._stack.append((pos, rx, ry, rz))

    def pop(self):
        self._stack.pop()

    def _world(self, p):
        for pos, rx, ry, rz in reversed(self._stack):
            p = add(rot(p, rx, ry, rz), pos)
        return p

    # ---------------------------------------------------------- basics
    def v(self, p) -> int:
        self.verts.append(self._world(p))
        return len(self.verts) - 1

    def face(self, idx, uvs):
        self.faces.append((list(idx), list(uvs)))

    @property
    def tris(self) -> int:
        return sum(len(i) - 2 for i, _ in self.faces)

    def quad(self, p0, p1, p2, p3, cell, frac=(0.0, 0.0, 1.0, 1.0), turn=0, both=False):
        """p0 bottom-left, p1 bottom-right, p2 top-right, p3 top-left, seen from the front."""
        u0, v0, u1, v1 = frac
        uv = [L.uv(cell, u0, v1), L.uv(cell, u1, v1), L.uv(cell, u1, v0), L.uv(cell, u0, v0)]
        uv = uv[turn:] + uv[:turn]
        i = [self.v(p) for p in (p0, p1, p2, p3)]
        self.face(i, uv)
        if both:
            j = [self.v(p) for p in (p0, p1, p2, p3)]
            self.face(j[::-1], uv[::-1])

    def tri(self, p0, p1, p2, cell, uv3=((0, 1), (1, 1), (0.5, 0)), both=False):
        uv = [L.uv(cell, *t) for t in uv3]
        self.face([self.v(p) for p in (p0, p1, p2)], uv)
        if both:
            self.face([self.v(p) for p in (p2, p1, p0)], uv[::-1])

    def grid(self, origin, du, dv, nu, nv, cell, frac=(0.0, 0.0, 1.0, 1.0), offset=None, both=False, repeat=True):
        """A subdivided plane from ``origin`` along ``du`` (right) and ``dv`` (up). With ``repeat``
        every quad shows the whole cell part (tiling); else the cell is stretched over the plane."""
        u0, v0, u1, v1 = frac
        for j in range(nv):
            for i in range(nu):
                def at(a, b):
                    p = add(origin, add(mul(du, a / nu), mul(dv, b / nv)))
                    return add(p, offset(a / nu, b / nv)) if offset else p
                if repeat:
                    f = frac
                else:
                    f = (u0 + (u1 - u0) * i / nu, v0 + (v1 - v0) * (nv - j - 1) / nv,
                         u0 + (u1 - u0) * (i + 1) / nu, v0 + (v1 - v0) * (nv - j) / nv)
                self.quad(at(i, j), at(i + 1, j), at(i + 1, j + 1), at(i, j + 1), cell, f, both=both)

    def box(self, x0, x1, y0, y1, z0, z1, cell, faces="fblrtu", frac=(0, 0, 1, 1), top=None, front=None):
        """faces: f(+z) b(-z) l(-x) r(+x) t(+y) u(-y)."""
        P = {
            "f": ((x0, y0, z1), (x1, y0, z1), (x1, y1, z1), (x0, y1, z1)),
            "b": ((x1, y0, z0), (x0, y0, z0), (x0, y1, z0), (x1, y1, z0)),
            "l": ((x0, y0, z0), (x0, y0, z1), (x0, y1, z1), (x0, y1, z0)),
            "r": ((x1, y0, z1), (x1, y0, z0), (x1, y1, z0), (x1, y1, z1)),
            "t": ((x0, y1, z1), (x1, y1, z1), (x1, y1, z0), (x0, y1, z0)),
            "u": ((x0, y0, z0), (x1, y0, z0), (x1, y0, z1), (x0, y0, z1)),
        }
        for k in faces:
            c = cell
            if k == "t" and top:
                c = top
            if k == "f" and front:
                c = front
            self.quad(*P[k], c, frac)

    def cbox(self, x, y, z, w, h, d, cell, faces="fblrt", ry=0.0, **kw):
        """A box standing on (x, y, z), turned by ry."""
        self.push((x, y, z), ry)
        self.box(-w / 2, w / 2, 0, h, -d / 2, d / 2, cell, faces, **kw)
        self.pop()

    def loft(self, rings, cell, closed=True, frac=(0, 0, 1, 1), cap0=False, cap1=False, cap_cell=None):
        """Quads between successive rings (equal point counts); shared vertices, so it shades
        smooth. Rings run counter-clockwise seen from the far end of the loft (the last ring).
        u runs across the rings (along the loft), v round them."""
        n = len(rings[0])
        u0, v0, u1, v1 = frac
        idx = [[self.v(p) for p in ring] for ring in rings]
        m = n if closed else n - 1
        for r in range(len(rings) - 1):
            a, b = idx[r], idx[r + 1]
            ua = u0 + (u1 - u0) * r / (len(rings) - 1)
            ub = u0 + (u1 - u0) * (r + 1) / (len(rings) - 1)
            for i in range(m):
                k = (i + 1) % n
                va = v0 + (v1 - v0) * i / m
                vb = v0 + (v1 - v0) * (i + 1) / m
                self.face([a[i], a[k], b[k], b[i]], [L.uv(cell, ua, va), L.uv(cell, ua, vb), L.uv(cell, ub, vb), L.uv(cell, ub, va)])
        for flag, ring, reverse in ((cap0, rings[0], True), (cap1, rings[-1], False)):
            if flag:
                ids = [self.v(p) for p in ring]
                uv = [L.uv(cap_cell or cell, 0.5 + 0.45 * math.cos(TAU * i / n), 0.5 + 0.45 * math.sin(TAU * i / n)) for i in range(n)]
                if reverse:
                    ids, uv = ids[::-1], uv[::-1]
                self.face(ids, uv)

    def lathe(self, centre, profile, n, cell, cap0=False, cap1=True, cap_cell=None, frac=(0, 0, 1, 1), squash=1.0):
        """Revolve [(radius, height), ...] (bottom to top) about the vertical through ``centre``."""
        cx, cy, cz = centre
        rings = [[(cx + r * math.cos(-TAU * i / n), cy + y, cz + r * squash * math.sin(-TAU * i / n)) for i in range(n)] for r, y in profile]
        # u round the pot, v down it: swap the loft's (along, round) by mapping per face here
        idx = [[self.v(p) for p in ring] for ring in rings]
        u0, v0, u1, v1 = frac
        hs = [p[1] for p in profile]
        lo, hi = min(hs), max(hs)
        for r in range(len(rings) - 1):
            a, b = idx[r], idx[r + 1]
            va = v1 - (v1 - v0) * (hs[r] - lo) / max(1e-6, hi - lo)
            vb = v1 - (v1 - v0) * (hs[r + 1] - lo) / max(1e-6, hi - lo)
            for i in range(n):
                k = (i + 1) % n
                ua = u0 + (u1 - u0) * i / n
                ub = u0 + (u1 - u0) * (i + 1) / n
                self.face([a[i], a[k], b[k], b[i]], [L.uv(cell, ua, va), L.uv(cell, ub, va), L.uv(cell, ub, vb), L.uv(cell, ua, vb)])
        for flag, ring, reverse in ((cap0, rings[0], True), (cap1, rings[-1], False)):
            if flag:
                ids = [self.v(p) for p in ring]
                uv = [L.uv(cap_cell or cell, 0.5 + 0.45 * math.cos(TAU * i / n), 0.5 + 0.45 * math.sin(TAU * i / n)) for i in range(n)]
                if reverse:
                    ids, uv = ids[::-1], uv[::-1]
                self.face(ids, uv)

    def cyl(self, x, y, z, r, h, n, cell, cap_cell=None, cap1=True, cap0=False):
        self.lathe((x, y, z), [(r, 0), (r, h)], n, cell, cap0=cap0, cap1=cap1, cap_cell=cap_cell)

    def tube(self, path, radius, n, cell, caps=False, frac=(0, 0, 1, 1)):
        rings = []
        for i, p in enumerate(path):
            a = path[max(0, i - 1)]
            b = path[min(len(path) - 1, i + 1)]
            t = norm(sub(b, a))
            side = norm(cross(t, (0, 1, 0) if abs(t[1]) < 0.95 else (1, 0, 0)))
            up = cross(side, t)
            r = radius[i] if isinstance(radius, (list, tuple)) else radius
            rings.append([add(p, add(mul(side, r * math.cos(TAU * k / n)), mul(up, -r * math.sin(TAU * k / n)))) for k in range(n)])
        self.loft(rings, cell, frac=frac, cap0=caps, cap1=caps)

    def blob(self, centre, rx, ry, rz, cell, n=6, rings=4, frac=(0, 0, 1, 1), yaw=0.0, tilt=0.0):
        """A low-poly rounded thing (fruit, bun, bead): ``n`` round, ``rings`` bands."""
        profile = [(math.sin(math.pi * k / rings), -math.cos(math.pi * k / rings)) for k in range(1, rings)]
        self.push(centre, yaw, tilt)
        pts = [[(rx * r * math.cos(-TAU * i / n), ry * y, rz * r * math.sin(-TAU * i / n)) for i in range(n)] for r, y in profile]
        idx = [[self.v(p) for p in ring] for ring in pts]
        south, north = self.v((0, -ry, 0)), self.v((0, ry, 0))
        self.soft.update(i for ring in idx for i in ring)
        self.soft.update((south, north))
        u0, v0, u1, v1 = frac

        def uv(i, k):
            return L.uv(cell, u0 + (u1 - u0) * i / n, v1 - (v1 - v0) * k / rings)
        for i in range(n):
            j = (i + 1) % n
            self.face([south, idx[0][j], idx[0][i]], [uv(i + 0.5, 0), uv(i + 1, 1), uv(i, 1)])
            self.face([idx[-1][i], idx[-1][j], north], [uv(i, rings - 1), uv(i + 1, rings - 1), uv(i + 0.5, rings)])
            for r in range(len(idx) - 1):
                self.face([idx[r][i], idx[r][j], idx[r + 1][j], idx[r + 1][i]], [uv(i, r + 1), uv(i + 1, r + 1), uv(i + 1, r + 2), uv(i, r + 2)])
        self.pop()

    def dome(self, centre, rx, ry, rz, cell, n=5, frac=(0, 0, 1, 1), yaw=0.0, tilt=0.0):
        """A fruit in a heap: a rounded cap open underneath (15 triangles at n = 5)."""
        self.push(centre, yaw, tilt)
        start = len(self.verts)
        rings = [[(rx * k * math.cos(-TAU * i / n), ry * y, rz * k * math.sin(-TAU * i / n)) for i in range(n)] for k, y in ((1.0, -0.2), (0.76, 0.66))]
        idx = [[self.v(p) for p in ring] for ring in rings]
        top = self.v((0, ry, 0))
        u0, v0, u1, v1 = frac

        def uv(i, h):
            return L.uv(cell, u0 + (u1 - u0) * i / n, v1 - (v1 - v0) * h)
        for i in range(n):
            j = (i + 1) % n
            self.face([idx[0][i], idx[0][j], idx[1][j], idx[1][i]], [uv(i, 0.0), uv(i + 1, 0.0), uv(i + 1, 0.65), uv(i, 0.65)])
            self.face([idx[1][i], idx[1][j], top], [uv(i, 0.65), uv(i + 1, 0.65), uv(i + 0.5, 1.0)])
        self.soft.update(range(start, len(self.verts)))
        self.pop()

    def model(self, m: Model, pos, yaw=0.0, scale=1.0, tilt=0.0, roll=0.0):
        if isinstance(scale, (int, float)):
            scale = (scale, scale, scale)
        self.push(pos, yaw, tilt, roll)
        base = len(self.verts)
        for p in m.verts:
            self.v((p[0] * scale[0], p[1] * scale[1], p[2] * scale[2]))
        for idx, uvs in m.faces:
            self.face([base + i for i in idx], uvs)
        self.pop()

    def bounds(self):
        xs, ys, zs = zip(*self.verts)
        return (min(xs), min(ys), min(zs)), (max(xs), max(ys), max(zs))


def drop_small(acc, budget: int, keep: float = 0.0) -> None:
    """Drop the smallest separate pieces (screws, strings, glasses, lids) until ``acc`` (an ``Acc``
    or a ``Model``) fits the budget; pieces worth most surface for their triangles stay. ``keep``
    spares every piece at least that large (a share of the largest), whatever the budget."""
    parent = list(range(len(acc.verts)))

    def root(i):
        while parent[i] != i:
            parent[i] = parent[parent[i]]
            i = parent[i]
        return i
    for idx, _ in acc.faces:
        for i in idx[1:]:
            parent[root(i)] = root(idx[0])
    pieces: dict[int, list] = {}
    for face in acc.faces:
        pieces.setdefault(root(face[0][0]), []).append(face)

    def area(faces):
        pts = [acc.verts[i] for idx, _ in faces for i in idx]
        d = [max(p[k] for p in pts) - min(p[k] for p in pts) for k in range(3)]
        return d[0] * d[1] + d[1] * d[2] + d[0] * d[2]

    def worth(faces):
        return area(faces) / math.sqrt(sum(len(i) - 2 for i, _ in faces))
    spared = keep * max(area(f) for f in pieces.values()) if keep else float("inf")
    total = sum(len(i) - 2 for i, _ in acc.faces)
    drop = set()
    for faces in sorted(pieces.values(), key=worth)[:-1]:  # the best piece always stays
        if total <= budget:
            break
        if area(faces) >= spared:
            continue
        total -= sum(len(i) - 2 for i, _ in faces)
        drop.update(id(f) for f in faces)
    kept = [f for f in acc.faces if id(f) not in drop]
    used = sorted({i for idx, _ in kept for i in idx})
    new = {old: k for k, old in enumerate(used)}
    acc.verts = [acc.verts[i] for i in used]
    acc.faces = [([new[i] for i in idx], uv) for idx, uv in kept]
    if hasattr(acc, "soft"):
        acc.soft = {new[i] for i in acc.soft if i in new}


def rng(seed: int) -> random.Random:
    return random.Random(seed)
