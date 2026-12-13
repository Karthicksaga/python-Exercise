"""Mends the cast's clothes in the GLBs (the owner, 11 Dec 2026: "good character shapes"):

- a skirt's waist (saree, lungi, veshti, kurta) stood off the body like a hoop: its top is drawn in to
  the body, and the end of a saree over the shoulder is kept outside the skirt;
- below the knee a long skirt hung from the hips, so the shin swung out through it at every step: it
  now goes with the shins;
- a sock showed through the trouser leg, and a shirt's tail through the trousers below the belt: what is
  under the cloth is drawn in.

    python tools/characters/fix_clothes.py            # report
    python tools/characters/fix_clothes.py --write    # rewrite the GLBs (then import)

Adults of the manifest only. It marks a mended mesh (`extras`) and leaves it alone afterwards. Needs
numpy only.
"""
import json
import os
import sys

import numpy as np

from close_arm_gaps import Glb, open_loops

HERE = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "..", "assets", "people")
MARK = "clothesMended"
SECTORS = 24
# Metres of air between the skirt's top and the body under it, and how far down the drawing-in goes.
AIR = 0.008
TAPER = 0.13
# A hoop is mended when it stands this far off.
LOOSE = 0.02
BUDGET = 10000
# Whose trousers stopped short of the shirt's hem (or the belt): one looked in over the waistband.
WAISTS = ("it-professional-f", "young-woman", "tourist", "electrician", "young-man")
WAIST_MARK = "waistMended"


def pieces(P, I):
    """A number per vertex: which connected piece of cloth it belongs to."""
    _, inv = np.unique(np.round(P, 4), axis=0, return_inverse=True)
    inv = inv.ravel()
    par = np.arange(inv.max() + 1)

    def top(x):
        while par[x] != x:
            par[x] = par[par[x]]
            x = par[x]
        return x

    for t in inv[I]:
        a = top(t[0])
        for q in t[1:]:
            b = top(q)
            if a != b:
                par[b] = a
    return np.array([top(x) for x in inv])


def polar(P, zc):
    return np.arctan2(P[:, 2] - zc, P[:, 0]), np.hypot(P[:, 0], P[:, 2] - zc)


def outline(P, zc, share):
    """The radius round (0, zc) in each sector, gaps filled from the neighbours."""
    a, r = polar(P, zc)
    k = ((a + np.pi) / (2 * np.pi) * SECTORS).astype(int) % SECTORS
    out = np.array([np.quantile(r[k == s], share) if (k == s).any() else np.nan for s in range(SECTORS)])
    ok = ~np.isnan(out)
    if ok.sum() < SECTORS // 2:
        return None
    x = np.arange(SECTORS)
    return np.interp(x, np.concatenate([x[ok] - SECTORS, x[ok], x[ok] + SECTORS]), np.tile(out[ok], 3))


def at(out, a):
    x = ((a + np.pi) / (2 * np.pi)) * SECTORS - 0.5
    lo = np.floor(x).astype(int)
    f = x - lo
    return out[lo % SECTORS] * (1 - f) + out[(lo + 1) % SECTORS] * f


# Whose arms show through the sleeves of their shirt.
SLEEVES = ("construction-worker", "baker", "jogger", "cyclist")
# Whose legs show through their trousers.
TROUSERS = ("delivery-rider",)


def mend(g, nd, sleeves=False, legs=False):
    done = []
    sk = g.j["skins"][nd["skin"]]
    names = [g.j["nodes"][k]["name"].split("mixamorig")[-1].lstrip("_:") for k in sk["joints"]]
    ibm = g.read(sk["inverseBindMatrices"]).reshape(-1, 4, 4).transpose(0, 2, 1)
    bone = {n: np.linalg.inv(m)[:3, 3] for n, m in zip(names, ibm)}
    knee, ankle = bone["LeftLeg"][1], bone["LeftFoot"][1]
    parts = []
    for p in g.j["meshes"][nd["mesh"]]["primitives"]:
        P = g.read(p["attributes"]["POSITION"]).copy()
        I = g.read(p["indices"]).ravel().astype(int).reshape(-1, 3)
        parts.append([p, P, I, pieces(P, I), g.j["materials"][p["material"]]["name"] == "Outfit"])
    moved = set()
    cloth = [x for x in parts if x[4]]
    skirts, trousers, aprons = [], [], []
    for x in cloth:
        _, P, I, c, _ = x
        for k in np.unique(c):
            q = P[c == k]
            lo, hi = q.min(0), q.max(0)
            if len(q) < 30 or lo[0] > -0.12 or hi[0] < 0.12:
                continue
            hem = q[q[:, 1] < lo[1] + 0.04]
            if (np.abs(hem[:, 0]) < 0.05).any():
                a, _ = polar(hem, float(lo[2] + hi[2]) / 2)
                # An apron or an open coat goes only part of the way round.
                wraps = len(np.unique(((a + np.pi) / (2 * np.pi) * 12).astype(int) % 12)) >= 11
                if not wraps and hi[1] > bone["LeftUpLeg"][1] and lo[2] > -0.08:
                    aprons.append((x, c == k))
                if wraps and lo[1] < bone["LeftUpLeg"][1] - 0.1 and hi[1] - lo[1] > 0.15 and hi[1] < bone["Spine1"][1] + 0.02:
                    skirts.append((x, c == k))
            elif lo[1] < knee:
                trousers.append((x, c == k))
    for x, m in skirts:
        P = x[1]
        q = P[m]
        top = q[:, 1].max()
        zc = float((q[q[:, 1] > top - 0.02][:, 2].max() + q[q[:, 1] > top - 0.02][:, 2].min()) / 2)
        near = []
        for y in parts:
            o = y[1][~m] if y is x else y[1]
            near.append(o[(o[:, 1] > top - 0.01) & (o[:, 1] < top + 0.07) & (np.abs(o[:, 0]) < 0.25)])
        body = outline(np.vstack(near), zc, 0.85) if len(np.vstack(near)) else None
        if body is None:
            continue
        a, r = polar(q, zc)
        off = r - at(body, a)
        rim = q[:, 1] > top - 0.02
        gap = float(np.quantile(off[rim], 0.8))
        if gap > LOOSE:
            f = np.clip((q[:, 1] - (top - TAPER)) / TAPER, 0, 1)
            f = f * f * (3 - 2 * f)
            want = np.minimum(r, at(body, a) + AIR + 0.03 * (1 - f))
            s = (r + (want - r) * f) / np.maximum(r, 1e-6)
            q[:, 0] *= s
            q[:, 2] = zc + (q[:, 2] - zc) * s
            P[m] = q
            moved.add(id(x))
            done.append("waist %.0f cm in" % (gap * 100))
        # Trousers worn under it, and under the top above it, stay under.
        if trousers and q[:, 1].min() > knee - 0.2:
            tops = []
            for y in cloth:
                for k in np.unique(y[3]):
                    o = y[3] == k
                    if any(y is t and (o & u).any() for t, u in trousers) or (y is x and (o & m).any()):
                        continue
                    v = y[1][o]
                    if v[:, 1].max() > top + 0.2:
                        tops.append(v[v[:, 1] < top + 0.15])
            over = np.vstack([q] + tops)
            n = 0
            for y, under in trousers:
                for i in np.where(under & (y[1][:, 1] > q[:, 1].min() + 0.02))[0]:
                    w = y[1][i]
                    band = over[np.abs(over[:, 1] - w[1]) < 0.05]
                    ring = outline(band, zc, 0.25) if len(band) >= 8 else None
                    if ring is None:
                        continue
                    aa, rr = polar(w[None], zc)
                    most = at(ring, aa)[0] - 0.02
                    if rr[0] > most:
                        y[1][i, 0] *= most / rr[0]
                        y[1][i, 2] = zc + (w[2] - zc) * most / rr[0]
                        moved.add(id(y))
                        n += 1
            if n:
                done.append("%d points of the trousers in" % n)
            # Where the side slit of the top above still shows them, they are its colour.
            if tops:
                y0 = [y for y in cloth if any(y[1][y[3] == k][:, 1].max() > top + 0.2 for k in np.unique(y[3]))][0]
                tex = y0[0]["attributes"]["TEXCOORD_0"]
                uv0 = g.read(tex)
                names_top = np.where((y0[1][:, 1] > top + 0.02) & (y0[1][:, 1] < top + 0.2) & ~(m if y0 is x else np.zeros(len(y0[1]), bool))
                                     & ~np.any([u for t, u in trousers if t is y0] or [np.zeros(len(y0[1]), bool)], axis=0) & (np.abs(y0[1][:, 0]) < 0.24))[0]
                wide_enough = {k for k in np.unique(y0[3]) if np.ptp(y0[1][y0[3] == k][:, 0]) > 0.25}
                names_top = np.array([i for i in names_top if y0[3][i] in wide_enough], int)
                for y, under in trousers:
                    if y is not y0 or not len(names_top):
                        continue
                    uv = uv0.copy()
                    spot = names_top[0]
                    tri = y[2][np.isin(y[2], names_top).all(1)]
                    if len(tri):
                        spot = tri[len(tri) // 2][0]
                    uv[np.where(under & (y[1][:, 1] > top - 0.06))[0]] = uv0[spot]
                    g.new[tex] = uv
                # Bare skin there becomes cloth.
                for y in parts:
                    if y[4] or not len(names_top):
                        continue
                    ok = (np.abs(y[1][:, 0]) < 0.25) & (y[1][:, 1] > top - 0.1) & (y[1][:, 1] < top + 0.14)
                    tris = y[2][ok[y[2]].all(1)]
                    if not len(tris):
                        continue
                    used, new = np.unique(tris, return_inverse=True)
                    A, B = y0[0]["attributes"], y[0]["attributes"]
                    base = len(g.read(A["POSITION"]))
                    cloth_uv = g.read(tex)[names_top[0]].copy()
                    for key, acc in A.items():
                        add = g.read(B[key])[used].astype(g.read(acc).dtype)
                        if key == "TEXCOORD_0":
                            add[:] = cloth_uv
                        old = y0[1].astype(np.float32) if key == "POSITION" else g.read(acc)
                        g.new[acc] = np.vstack([old, add])
                    idx = g.read(y0[0]["indices"])
                    wide = np.uint32 if base + len(used) > 65535 else idx.dtype
                    g.new[y0[0]["indices"]] = np.vstack([idx, (new.reshape(-1, 1) + base).astype(wide)])
                    left = y[2][~ok[y[2]].all(1)]
                    skin_idx = g.read(y[0]["indices"])
                    g.new[y[0]["indices"]] = left.reshape(-1, 1).astype(skin_idx.dtype)
                    done.append("%d skin triangles clothed" % len(tris))
        # Anything else hanging over the skirt stays outside it.
        n = 0
        for y in cloth if q[:, 1].min() < knee - 0.15 else []:
            for k in np.unique(y[3]):
                o = (y[3] == k) & ~(m if y is x else np.zeros(len(y[1]), bool))
                v = y[1][o]
                if len(v) < 8 or v[:, 1].min() > top - 0.05 or v[:, 1].max() < top + 0.1 or v[:, 1].min() < knee:
                    continue
                low = o & (y[1][:, 1] < top + 0.01)
                for i in np.where(low)[0]:
                    w = y[1][i]
                    band = q[np.abs(q[:, 1] - w[1]) < 0.06]
                    if len(band) < 8 or w[2] > zc:
                        continue
                    ring = outline(band, zc, 0.9)
                    if ring is None:
                        continue
                    aa, rr = polar(w[None], zc)
                    need = at(ring, aa)[0] + 0.015
                    if need - 0.12 < rr[0] < need:
                        y[1][i, 0] *= need / rr[0]
                        y[1][i, 2] = zc + (w[2] - zc) * need / rr[0]
                        n += 1
                        moved.add(id(y))
        if n:
            done.append("%d points out of the skirt" % n)
        # A long skirt goes with the shins.
        hem = q[:, 1].min()
        if hem < knee - 0.15:
            A = x[0]["attributes"]
            J, W = g.read(A["JOINTS_0"]), g.read(A["WEIGHTS_0"]).copy()
            W0 = W.astype(float)
            W0 /= np.maximum(W0.sum(1, keepdims=True), 1e-9)
            for i in np.where(m)[0]:
                t = np.clip((knee + 0.05 - P[i, 1]) / (knee + 0.05 - hem), 0, 1)
                if t <= 0:
                    continue
                shin = [s for s in range(4) if names[J[i, s]].endswith("Leg") and "Up" not in names[J[i, s]] and W0[i, s] > 0]
                if not shin:
                    continue
                give = 0.0
                for s in range(4):
                    if s in shin:
                        continue
                    cut = W0[i, s] * t * (0.7 if names[J[i, s]] == "Hips" else 0.5)
                    W0[i, s] -= cut
                    give += cut
                total = sum(W0[i, s] for s in shin)
                for s in shin:
                    W0[i, s] += give * W0[i, s] / total
            g.new[A["WEIGHTS_0"]] = W0.astype(W.dtype) if W.dtype.kind == "f" else np.round(W0 * np.iinfo(W.dtype).max).astype(W.dtype)
            done.append("hem with the shins")
    # Shorts: up under the shirt, and down over the bare thigh (a hole showed between them).
    for x in cloth:
        for k in np.unique(x[3]):
            m = x[3] == k
            q = x[1][m]
            lo, hi = q.min(0), q.max(0)
            if len(q) < 100 or not (knee + 0.2 < lo[1] < bone["LeftUpLeg"][1]) or hi[1] > bone["Spine1"][1] + 0.05 or lo[0] > -0.12 or hi[0] < 0.12:
                continue
            shirts = [y[1][(y[3] == c) & ~(m if y is x else np.zeros(len(y[1]), bool))] for y in cloth for c in np.unique(y[3])]
            shirts = [v for v in shirts if len(v) > 100 and v[:, 1].max() > bone["Spine2"][1] and v[:, 1].min() < hi[1]]
            bare = [y for y in parts if not y[4]]
            if not shirts or not any((np.abs(y[1][:, 1] - knee) < 0.1).any() for y in bare):
                continue
            hem = min(v[:, 1].min() for v in shirts)
            zc = float(lo[2] + hi[2]) / 2
            f = np.clip((q[:, 1] - hem) / 0.03, 0, 1) * 0.1
            q[:, 0] *= 1 - f
            q[:, 2] = zc + (q[:, 2] - zc) * (1 - f)
            rim = {e for ring in open_loops(x[1], x[2][m[x[2]].all(1)]) for pair in ring for e in pair}
            spot = {tuple(np.round(x[1][i], 4)) for i in rim if x[1][i, 1] < lo[1] + 0.12}
            for n, i in enumerate(np.where(m)[0]):
                if tuple(np.round(x[1][i], 4)) in spot:
                    q[n, 1] -= 0.06
            x[1][m] = q
            moved.add(id(x))
            done.append("shorts")
    # An apron hangs in front of what is under it, and not pinched in at the waist.
    for x, m in aprons:
        P = x[1]
        n = 0
        i = np.where(m)[0]
        rows = np.round(P[i, 1], 2)
        ring = [i[rows == y] for y in np.unique(rows) if (rows == y).sum() >= 8]
        for low, mid, high in zip(ring, ring[1:], ring[2:]):
            at_angle = []
            for o in (low, high):
                a = np.arctan2(P[o, 0], P[o, 2] + 0.05)
                k = np.argsort(a)
                at_angle.append((a[k], np.hypot(P[o, 0], P[o, 2] + 0.05)[k]))
            a = np.arctan2(P[mid, 0], P[mid, 2] + 0.05)
            r = np.hypot(P[mid, 0], P[mid, 2] + 0.05)
            want = sum(np.interp(a, *v) for v in at_angle) / 2
            in_ = r < want - 0.02
            if in_.sum() >= 4:
                # The whole ring, by its place along the row (the pinch moved the angles too).
                pos = np.linspace(0, 1, len(mid))
                k = mid[np.argsort(a)]
                for ax in (0, 2):
                    P[k, ax] = sum(np.interp(pos, np.linspace(0, 1, len(o)), P[o[np.argsort(np.arctan2(P[o, 0], P[o, 2] + 0.05))], ax]) for o in (low, high)) / 2
                n += len(mid)
        under = np.vstack([y[1][~m] if y is x else y[1] for y in cloth])
        for i in np.where(m)[0]:
            w = P[i]
            by = under[(np.abs(under[:, 0] - w[0]) < 0.05) & (np.abs(under[:, 1] - w[1]) < 0.05)]
            if len(by) and w[2] > 0.06 and w[2] < by[:, 2].max() + 0.012:
                P[i, 2] = by[:, 2].max() + 0.012
                n += 1
        if n:
            moved.add(id(x))
            done.append("%d points of the apron out" % n)
    # A short sleeve covers the arm in it.
    for side in ("Left", "Right"):
        if not sleeves:
            break
        a, b = bone[side + "Arm"], bone[side + "ForeArm"]
        way = b - a
        def place(P):
            t = (P - a) @ way / (way @ way)
            return t, np.linalg.norm(P - a - t[:, None] * way, axis=1)
        t_cloth = []
        for x in cloth:
            t, r = place(x[1])
            t_cloth.append(t[(t > 0.2) & (t < 1.0) & (r < 0.13)])
        hem = float(np.quantile(np.concatenate(t_cloth), 0.97))
        for x in parts:
            if x[4]:
                continue
            t, r = place(x[1])
            # Its upper end reaches into the sleeve all round (it stopped short, and one looked in).
            rim = {e for ring in open_loops(x[1], x[2]) for pair in ring for e in pair}
            spots = {tuple(np.round(x[1][k], 4)) for k in rim if hem - 0.2 < t[k] < hem + 0.4 and r[k] < 0.13}
            for k in [k for k in range(len(x[1])) if tuple(np.round(x[1][k], 4)) in spots]:
                out = x[1][k] - a - t[k] * way
                x[1][k] = a + (hem - 0.25) * way + out * min(1.0, 0.04 / max(r[k], 1e-6))
            t, r = place(x[1])
            i = np.where((t > 0.1) & (t < hem - 0.06) & (r < 0.13))[0]
            if len(i):
                on = a + t[i][:, None] * way
                x[1][i] += (on - x[1][i]) * 0.35
                moved.add(id(x))
                done.append("%d points of the %s arm into its sleeve" % (len(i), side.lower()))
    # Trousers cover the legs in them.
    for side in ("Left", "Right"):
        for a, b in (("UpLeg", "Leg"), ("Leg", "Foot")):
            if not legs:
                continue
            a, b = bone[side + a], bone[side + b]
            way = b - a
            for x in parts:
                if x[4]:
                    continue
                t = (x[1] - a) @ way / (way @ way)
                on = a + t[:, None] * way
                i = np.where((t > 0.3) & (t < 1.0) & (x[1][:, 1] > ankle + 0.12) & (np.linalg.norm(x[1] - on, axis=1) < 0.13))[0]
                if len(i):
                    x[1][i] += (on[i] - x[1][i]) * 0.3
                    moved.add(id(x))
                    done.append("%d points of the %s leg into the trousers" % (len(i), side.lower()))
    # A belt lies on the body.
    for x in cloth:
        for k in np.unique(x[3]):
            m = x[3] == k
            q = x[1][m]
            lo, hi = q.min(0), q.max(0)
            if len(q) < 60 or hi[1] - lo[1] > 0.08 or lo[0] > -0.12 or hi[0] < 0.12 or not knee < lo[1] < bone["Spine1"][1]:
                continue
            zc = float(lo[2] + hi[2]) / 2
            near = [y[1][o & (np.abs(y[1][:, 1] - (lo[1] + hi[1]) / 2) < 0.03) & (np.abs(y[1][:, 0]) < 0.25)]
                    for y in parts for o in [~m if y is x else np.ones(len(y[1]), bool)]]
            body = outline(np.vstack(near), zc, 0.8)
            if body is None:
                continue
            a, r = polar(q, zc)
            gap = float(np.quantile(r - at(body, a), 0.8))
            if gap > 0.012:
                f = np.minimum(1, (at(body, a) + 0.007) / np.maximum(r, 1e-6))
                q[:, 0] *= f
                q[:, 2] = zc + (q[:, 2] - zc) * f
                x[1][m] = q
                moved.add(id(x))
                done.append("belt %.0f cm in" % (gap * 100))
    for x, m in trousers:
        P = x[1]
        q = P[m]
        for side, sx in (("Left", 1), ("Right", -1)):
            leg = q[(q[:, 0] * sx > 0) & (q[:, 1] < knee)]
            if len(leg) < 12:
                continue
            hem = np.quantile(leg[:, 1], 0.1)
            up = (bone[side + "Leg"] - bone[side + "Foot"])
            n = 0
            for y in parts:
                for k in np.unique(y[3]):
                    o = y[3] == k
                    v = y[1][o]
                    if (y is x and m[o].any()) or v[:, 1].max() > knee or (v[:, 0] * sx).min() < 0 or v[:, 1].max() < hem + 0.02:
                        continue
                    i = np.where(o & (y[1][:, 1] > hem))[0]
                    if not len(i):
                        continue
                    f = (y[1][i, 1] - bone[side + "Foot"][1]) / up[1]
                    mid = bone[side + "Foot"] + up * f[:, None]
                    by = 0.45 * np.clip((y[1][i, 1] - hem) / 0.03, 0, 1)
                    for ax in (0, 2):
                        y[1][i, ax] += (mid[:, ax] - y[1][i, ax]) * by
                    n += len(i)
                    moved.add(id(y))
            if n:
                done.append("%s sock in" % side.lower())
    for x in parts:
        if id(x) in moved:
            now = g.read(x[0]["attributes"]["POSITION"]).copy()
            now[:len(x[1])] = x[1]
            g.new[x[0]["attributes"]["POSITION"]] = now.astype(np.float32)
    return done


def waist(g, nd):
    """Draws the trousers' top rim up under the shirt and the belt above it."""
    prims = [p for p in g.j["meshes"][nd["mesh"]]["primitives"] if g.j["materials"][p["material"]]["name"] == "Outfit"]
    for p in prims:
        P = g.read(p["attributes"]["POSITION"]).copy()
        I = g.read(p["indices"]).ravel().astype(int).reshape(-1, 3)
        c = pieces(P, I)
        for k in np.unique(c):
            m = c == k
            q = P[m]
            lo, hi = q.min(0), q.max(0)
            if len(q) < 200 or lo[1] > 0.2 or not 0.8 < hi[1] < 1.2:
                continue
            loops = open_loops(P, I[m[I].all(1)])
            rim = {tuple(np.round(P[i], 4)) for ring in loops for pair in ring for i in pair if P[i, 1] > hi[1] - 0.09}
            on = [i for i in np.where(m)[0] if tuple(np.round(P[i], 4)) in rim]
            over = [P[c == n] for n in np.unique(c) if n != k]
            over = [v for v in over if len(v) > 60 and np.ptp(v[:, 0]) > 0.3 and v[:, 1].min() > hi[1] - 0.06 and v[:, 1].min() < hi[1] + 0.02]
            up = max(v[:, 1].min() for v in over) + 0.03
            zc = float(lo[2] + hi[2]) / 2
            for i in on:
                P[i] = (P[i, 0] * 0.92, max(P[i, 1], up), zc + (P[i, 2] - zc) * 0.92)
            g.new[p["attributes"]["POSITION"]] = P.astype(np.float32)
            return "%d points of the waistband up to %.2f m" % (len(on), up)
    return ""


def within_budget(g, nd):
    """Takes triangles over the near model's 10,000 off the socks, high up under the trousers."""
    over = sum(len(g.read(p["indices"])) // 3 for p in g.j["meshes"][nd["mesh"]]["primitives"]) - BUDGET
    for p in g.j["meshes"][nd["mesh"]]["primitives"]:
        if over <= 0 or nd["name"] != "Body" or g.j["materials"][p["material"]]["name"] != "Outfit":
            continue
        P = g.read(p["attributes"]["POSITION"])
        raw = g.read(p["indices"])
        I = raw.ravel().astype(int).reshape(-1, 3)
        c = pieces(P, I)
        hidden = []
        for k in np.unique(c):
            q = P[c == k][:, 1]
            if q.min() > 0.02 and 0.15 < q.max() < 0.3:
                hidden += [(P[t][:, 1].min(), n) for n, t in enumerate(I) if c[t[0]] == k and P[t][:, 1].min() > 0.1]
        gone = [n for _, n in sorted(hidden, reverse=True)[:over]]
        g.new[p["indices"]] = np.delete(I, gone, 0).reshape(-1, 1).astype(raw.dtype)
        return len(gone)
    return 0


def main():
    people = json.load(open(os.path.join(HERE, "people.json"), encoding="utf8"))
    people = people["people"] if isinstance(people, dict) else people
    n = 0
    for e in people:
        path = os.path.join(HERE, os.path.basename(e["file"]))
        g = Glb(path)
        cut = sum(within_budget(g, nd) for nd in g.j["nodes"] if "mesh" in nd)
        if cut:
            print(e["id"], "%d triangles of sock off" % cut)
            if "--write" in sys.argv:
                g.save(path)
        if e["id"] in WAISTS and not g.j.get("extras", {}).get(WAIST_MARK):
            print(e["id"], [waist(g, nd) for nd in g.j["nodes"] if "mesh" in nd and "skin" in nd])
            if "--write" in sys.argv:
                g.j.setdefault("extras", {})[WAIST_MARK] = True
                g.save(path)
        if g.j.get("extras", {}).get(MARK):
            continue
        done = []
        for nd in g.j["nodes"]:
            if "mesh" in nd and "skin" in nd:
                done += ["%s: %s" % (nd["name"], d) for d in mend(g, nd, e["id"] in SLEEVES, e["id"] in TROUSERS)]
        if done:
            n += 1
            print(e["id"], "; ".join(done))
            if "--write" in sys.argv:
                g.j.setdefault("extras", {})[MARK] = True
                g.save(path)
    print("%d people %s" % (n, "mended" if "--write" in sys.argv else "to mend"))


if __name__ == "__main__":
    main()
