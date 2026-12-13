"""Skins the cast's long cloth so it stays one piece of cloth in every move (owner, 12 Dec 2026: "walking animation
and character shapes always collide"; the sheets showed sarees and veshtis split into two trouser legs, the hem
torn open between the feet at a stride, and ragged sleeve and shirt edges).

- **Skirts** (saree, veshti, lungi, and kurtas, tunics and coats over the thighs): `fix_skirts.py` gave each half
  to its own leg, whole down to the hem, with an 18 cm strip between them that both pulled at. At a stride the
  strip tore (edges 5-8 times their length) and the cloth showed as two trouser legs. Now the whole width blends
  from one leg to the other (the middle with both thighs, the sides mostly with their own), the hips keep a
  share all the way down, and the shins take only part of the hem: one tube that sways with the legs.
- **Ragged edges**: neighbouring cloth points skinned to very different bones shear apart in a move (a sleeve's
  hem, a shirt's edge at the belt). Weights are smoothed along the cloth where they jump, a few rounds, points
  sewn to the skin (collars, cuffs) left as they are.

    python tools/characters/cloth_weights.py [--write] [--ids=a,b] [--force]

Writes assets/people/*.glb (near and far body); each file once (extras.clothWeights) unless --force. Run after
fix_clothes.py, fix_skirts.py and hide_under.py. Needs numpy only. Measure with tests/tools/cloth_fit.gd.
"""
import json
import os
import subprocess
import sys

import numpy as np

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from close_arm_gaps import Glb  # noqa: E402
from fix_clothes import HERE, pieces  # noqa: E402

MARK = "clothWeights"
# The hips' share left in a long skirt's lower part, and the most the shins take at the hem.
HIPS_LOW = 0.0
SHIN_HEM = 1.0
# Across the skirt the weight goes from one leg to the other over this share of its half width (each side of
# the middle): the shins stay covered at the sides, and the stretch at a stride is spread over the front and back.
EDGE = 1.0
# How far a long skirt's hem goes with both shins alike rather than the nearer one (1: a tube round both; below 0:
# more with the nearer one than the even blend). At 0.2 the shins came 4-6 cm out of the cloth walking and 7-23 cm
# running; at 0, 2-3 cm walking (13 Dec 2026, `test_character_matrix`, at most 1.5 cm).
TUBE = -0.15
# The share of a long skirt's hem that stays with the hips (damps its swing).
HEM_HIPS = 0.0
# How much less the middle of a long skirt goes with the shins.
CENTRE_CUT = 0.0
# How far below the hip joint a skirt goes over from the hips to the legs, metres.
DROP = 0.24
# Cloth within this of what is under it moves as that does, fading out by FIT_FAR, metres.
FIT = True
FIT_NEAR = 0.012
FIT_FAR = 0.03
# What a kurta covers is drawn in this far towards the thigh, metres.
UNDER_IN = 0.015
# Bring back the shins' skin under long skirts: no (12-13 Dec sheets: the calves came out through the back of the
# saree and veshti in every stride; without them the cloth's own surface is what one sees).
SHINS_BACK = False
# Triangle budgets of the people's meshes (tests/people/test_people.gd).
BUDGET = 10000
BUDGET_LOD1 = 3500
# How far up from a kurta's hem what is under it comes to move as the kurta does, metres.
FOLLOW = 0.12
# How far the neck's skin is carried down under the neckline, metres.
NECK_DOWN = 0.025
# Weight smoothing: rounds, and the jump per metre of cloth above which a point is smoothed.
ROUNDS = 6
JUMP = 12.0
LEGS = ("Hips", "LeftUpLeg", "RightUpLeg", "LeftLeg", "RightLeg")


def smooth(x):
    x = np.clip(x, 0.0, 1.0)
    return x * x * (3 - 2 * x)


def dense(J, W, n):
    """Per vertex, a weight per joint."""
    out = np.zeros((len(J), n))
    for s in range(J.shape[1]):
        np.add.at(out, (np.arange(len(J)), J[:, s].astype(int)), W[:, s])
    t = out.sum(1, keepdims=True)
    return out / np.maximum(t, 1e-9)


def sparse(D, slots):
    """The strongest `slots` joints of each row, renormalised."""
    J = np.argsort(-D, axis=1)[:, :slots]
    W = np.take_along_axis(D, J, 1)
    W /= np.maximum(W.sum(1, keepdims=True), 1e-9)
    return J, W


def skirts(P, I, c, bone, names):
    """The skirt pieces: [(mask, long)]."""
    hip, knee = bone["LeftUpLeg"][1], bone["LeftLeg"][1]
    out = []
    for k in np.unique(c[np.unique(I)]):
        m = c == k
        q = P[m]
        lo, hi = q.min(0), q.max(0)
        if len(q) < 30 or lo[0] > -0.12 or hi[0] < 0.12 or hi[1] > hip + 0.25 or lo[1] > hip - 0.1:
            continue
        # A closed hem across the middle (trousers have two openings, an apron no back).
        if not (np.abs(q[q[:, 1] < lo[1] + 0.05][:, 0]) < 0.06).any() or hi[2] - lo[2] < 0.2:
            continue
        out.append((m, lo[1] < knee - 0.15))
    return out


def skirt_weights(P, m, long, bone, at, D):
    hip, knee = bone["LeftUpLeg"][1], bone["LeftLeg"][1]
    side = np.sign(bone["LeftUpLeg"][0])
    q = P[m]
    idx = np.where(m)[0]
    for n, i in enumerate(idx):
        x, y, _ = q[n]
        t = float(smooth((hip + 0.04 - y) / DROP))
        if t <= 0.0:
            continue
        band = q[np.abs(q[:, 1] - y) < 0.03]
        half = max(float(np.abs(band[:, 0]).max()), 0.05)
        left = float(smooth((side * x / (EDGE * half) + 1.0) / 2.0))
        low = float(smooth((knee - y) / 0.3)) if long else 0.0
        # Down the shins a long skirt goes with both legs alike, a tube round them both: hem points split to the
        # nearer leg spread the hem flat across the ground in a running stride and trailed it behind the back foot.
        left = 0.5 + (left - 0.5) * (1.0 - TUBE * low)
        shin = (SHIN_HEM if long else 0.0) * float(smooth((knee + 0.02 - y) / 0.3))
        # The middle, between the legs, less with the shins (they part further than the thighs).
        shin *= 1.0 - CENTRE_CUT * (1.0 - abs(2.0 * left - 1.0))
        rest = (HIPS_LOW + (HEM_HIPS - HIPS_LOW) * low) if long else 0.1
        w = {"Hips": 1 - t + t * rest}
        legs = t * (1 - rest)
        w["LeftUpLeg"] = legs * left * (1 - shin)
        w["RightUpLeg"] = legs * (1 - left) * (1 - shin)
        w["LeftLeg"] = legs * left * shin
        w["RightLeg"] = legs * (1 - left) * shin
        row = np.zeros(D.shape[1])
        for b, v in w.items():
            row[at[b]] = v
        # Above the drop the old weights fade out.
        D[i] = D[i] * (1 - t) + row * t if t < 1 else row


def edges_of(P, I):
    """Unique edges of the welded mesh (vertex pairs) and their rest lengths; and the welded id per vertex."""
    _, w = np.unique(np.round(P, 4), axis=0, return_inverse=True)
    w = w.ravel()
    e = np.vstack([I[:, [0, 1]], I[:, [1, 2]], I[:, [2, 0]]])
    e = np.sort(e, axis=1)
    e = np.unique(e, axis=0)
    e = e[w[e[:, 0]] != w[e[:, 1]]]
    return e, np.linalg.norm(P[e[:, 0]] - P[e[:, 1]], axis=1), w


def even_out(P, I, D, keep):
    """Smooths weights along the cloth where they jump, `keep` points held."""
    e, L, w = edges_of(P, I)
    n = 0
    for _ in range(ROUNDS):
        jump = np.abs(D[e[:, 0]] - D[e[:, 1]]).sum(1) / np.maximum(L, 0.003)
        hot = jump > JUMP
        if not hot.any():
            break
        bad = np.zeros(len(P), bool)
        bad[e[hot].ravel()] = True
        bad &= ~keep
        # Each bad point: the mean of itself and its neighbours (welded copies share the result).
        acc = D.copy()
        cnt = np.ones(len(P))
        for a, b in ((0, 1), (1, 0)):
            np.add.at(acc, e[:, a], D[e[:, b]])
            np.add.at(cnt, e[:, a], 1)
        new = acc / cnt[:, None]
        D[bad] = new[bad]
        # Welded copies alike.
        for k in np.unique(w[bad]):
            s = np.where(w == k)[0]
            if len(s) > 1:
                D[s] = D[s].mean(0)
        n += int(bad.sum())
    return n


def original(path):
    """The GLB as last committed (before fix_clothes, fix_skirts and hide_under), or None."""
    rel = os.path.relpath(os.path.abspath(path), os.path.join(HERE, "..", "..", "..")).replace(os.sep, "/")
    try:
        raw = subprocess.run(["git", "show", "HEAD:" + rel], cwd=os.path.join(HERE, "..", ".."), capture_output=True, check=True).stdout
    except (subprocess.CalledProcessError, OSError):
        return None
    tmp = path + ".head.tmp"
    open(tmp, "wb").write(raw)
    try:
        return Glb(tmp)
    finally:
        os.remove(tmp)


def shins_back(g, nd, old, bone, names, skirted):
    """Brings back the shins' skin under a long skirt that hide_under.py took away (with the skirt now on the shins,
    a shin that comes out at the hem showed the cut top of an empty leg)."""
    if old is None or not skirted:
        return []
    knee = bone["LeftLeg"][1]
    on = [n for n in old.j["nodes"] if n.get("name") == nd["name"]]
    if not on:
        return []
    done = []
    for p, q in zip(g.j["meshes"][nd["mesh"]]["primitives"], old.j["meshes"][on[0]["mesh"]]["primitives"]):
        if g.j["materials"][p["material"]]["name"] != "Skin":
            continue
        P = g.read(p["attributes"]["POSITION"])
        if len(old.read(q["attributes"]["POSITION"])) > len(P):
            continue
        now = g.read(p["indices"]).ravel().astype(int).reshape(-1, 3)
        was = old.read(q["indices"]).ravel().astype(int).reshape(-1, 3)
        have = {tuple(sorted(t)) for t in now.tolist()}
        add = [t for t in was.tolist() if tuple(sorted(t)) not in have and (P[t][:, 1] < knee + 0.03).all()]
        if add:
            raw = g.read(p["indices"])
            g.new[p["indices"]] = np.vstack([now, np.array(add)]).reshape(-1, 1).astype(raw.dtype)
            done.append("%s %d shin triangles back" % (nd["name"], len(add)))
    return done


def fitted(P, Nn, D, movable, c, under_P, under_D, under_piece=None):
    """Cloth that lies on something (skin, or another garment under it) moves as that does: the pallu as the
    blouse under it, a belt as the trousers, a collar as the neck. Within `FIT_NEAR` of what is under it a cloth point
    takes its weights, fading out by `FIT_FAR`. `movable`: the points that may change (skirts hang, and what goes
    with the head is left alone). `under_piece`: the pieces of `under_P` when it is this cloth (a piece is never
    under itself). Returns how many points changed."""
    n = 0
    src = under_D.copy()
    for i in np.where(movable)[0]:
        d = np.linalg.norm(under_P - P[i], axis=1)
        if under_piece is not None:
            d[under_piece == c[i]] = np.inf
        k = np.argsort(d)[:6]
        k = k[d[k] < FIT_FAR]
        # Under it: on the inner side of the cloth.
        k = k[((under_P[k] - P[i]) @ Nn[i]) < 0.002]
        if not len(k):
            continue
        dist = float(d[k].min())
        f = float(smooth((FIT_FAR - dist) / (FIT_FAR - FIT_NEAR)))
        w = 1.0 / np.maximum(d[k], 0.002)
        D[i] = D[i] * (1 - f) + (src[k] * w[:, None]).sum(0) / w.sum() * f
        n += 1
    return n


def under_back(g, p, old_p, P, I, c, kurta, bone, side):
    """Under a kurta, tunic or coat: brings back what hide_under.py took away (one saw through the side slits into
    an empty body), drawn in towards the thigh so it stays under in a stride. Returns (new indices, points moved)."""
    hem = P[kurta][:, 1].min()
    hip = bone["LeftUpLeg"][1]
    add = []
    if old_p is not None:
        was = old_p.ravel().astype(int).reshape(-1, 3)
        have = {tuple(sorted(t)) for t in I.tolist()}
        add = [t for t in was.tolist() if tuple(sorted(t)) not in have and not kurta[t].any() and (P[t][:, 1] < hip + 0.08).all()]
    I2 = np.vstack([I, np.array(add, int).reshape(-1, 3)]) if add else I
    used = np.zeros(len(P), bool)
    used[I2.ravel()] = True
    moved = 0
    for i in np.where(used & ~kurta & (P[:, 1] > hem - 0.02) & (P[:, 1] < hip + 0.08) & (np.abs(P[:, 0]) < 0.3))[0]:
        s = "Left" if np.sign(P[i, 0]) == side else "Right"
        a, b = bone[s + "UpLeg"], bone[s + "Leg"]
        way = (b - a) / np.linalg.norm(b - a)
        on = a + np.dot(P[i] - a, way) * way
        out = P[i] - on
        r = np.linalg.norm(out)
        f = float(smooth((P[i, 1] - hem + 0.02) / 0.08))
        cut = min(UNDER_IN * f, 0.35 * r)
        if cut > 1e-4 and r > 1e-6:
            P[i] = on + out * (r - cut) / r
            moved += 1
    return I2, len(add), moved


def under_follows(P, I, D, kurta, bone):
    """What is under a kurta moves as the kurta does above its hem (fading in over `FOLLOW` up from the hem), so a
    thigh swinging forward no longer pushes the leggings out through the front panel. Returns how many points."""
    hem = P[kurta][:, 1].min()
    hip = bone["LeftUpLeg"][1]
    used = np.zeros(len(P), bool)
    used[I.ravel()] = True
    k_at = np.where(kurta & used)[0]
    n = 0
    for i in np.where(used & ~kurta & (P[:, 1] > hem) & (P[:, 1] < hip + 0.08) & (np.abs(P[:, 0]) < 0.3))[0]:
        f = float(smooth((P[i, 1] - hem) / FOLLOW))
        if f <= 0:
            continue
        d = np.linalg.norm(P[k_at] - P[i], axis=1)
        k = k_at[np.argsort(d)[:4]]
        w = 1.0 / np.maximum(np.linalg.norm(P[k] - P[i], axis=1), 0.002)
        D[i] = D[i] * (1 - f) + (D[k] * w[:, None]).sum(0) / w.sum() * f
        n += 1
    return n


def two_sided_cards(g, p, names, hair, room):
    """A strip of cloth with nothing behind it (a saree's pallu end down the back, a towel on the shoulder) was
    drawn from one side only: from the other one looked through it. Its triangles are added again facing the other
    way. Returns how many triangles were added."""
    from close_arm_gaps import open_loops
    A = p["attributes"]
    P = g.read(A["POSITION"])
    raw = g.read(p["indices"])
    I = raw.ravel().astype(int).reshape(-1, 3)
    c = pieces(P, I)
    _, weld = np.unique(np.round(P, 4), axis=0, return_inverse=True)
    weld = weld.ravel()
    # Triangles already there both ways round (a second run adds nothing).
    have = {tuple(np.roll(t, -int(np.argmin(t)))) for t in weld[I].tolist()}
    cards = []
    for k in np.unique(c[np.unique(I)]):
        m = c == k
        tri = I[m[I].all(1)]
        # (not hair: it hangs from the head, `hair` the points that moved with it before any mending here)
        if not 20 <= len(tri) <= 400 or hair[m[:len(hair)]].any():
            continue
        loops = open_loops(P, tri)
        if len(loops) != 1:
            continue
        rim = {weld[a] for a, _ in loops[0]}
        if len(rim) < 0.6 * len(np.unique(weld[tri.ravel()])):
            continue
        flipped = [t for t in tri.tolist() if tuple(np.roll(weld[t][::-1], -int(np.argmin(weld[t][::-1])))) not in have]
        if flipped:
            cards.append(np.array(flipped))
    # Smallest first, as many as the triangle budget leaves room for (`room`).
    cards.sort(key=len)
    keep, n = [], 0
    for c in cards:
        if n + len(c) <= room:
            keep.append(c)
            n += len(c)
    cards = keep
    if not cards:
        return 0
    tri = np.vstack(cards)
    used = np.unique(tri.ravel())
    base = len(P)
    remap = {int(v): base + n for n, v in enumerate(used)}
    flip = -g.read(A["NORMAL"])[used].astype(float)
    for key, acc in A.items():
        old = g.read(acc)
        add = old[used].copy()
        if key == "NORMAL":
            add = flip
        elif key == "POSITION":
            # A millimetre out on its own side, so each side is the one met first from there.
            add = add + flip * 0.001
        elif key == "TANGENT":
            add[:, :3] = -add[:, :3]
        g.new[acc] = np.vstack([old, add.astype(old.dtype)])
    back = np.array([[remap[int(t[0])], remap[int(t[2])], remap[int(t[1])]] for t in tri])
    allI = np.vstack([I, back])
    g.new[p["indices"]] = allI.reshape(-1, 1).astype(np.uint32 if allI.max() > 65535 else raw.dtype)
    return len(back)


def neck_down(g, p, bone):
    """The skin of the neck ended above the neckline of the blouse or shirt on some people (one saw through the
    gap from the side): its lower edge is carried on down the slope of the neck by `NECK_DOWN`, under the cloth.
    Returns how many points moved (0 when there is no such edge)."""
    from close_arm_gaps import open_loops
    A = p["attributes"]
    P = g.read(A["POSITION"]).copy()
    I = g.read(p["indices"]).ravel().astype(int).reshape(-1, 3)
    neck = bone["Neck"]
    _, weld = np.unique(np.round(P, 4), axis=0, return_inverse=True)
    weld = weld.ravel()
    moved = 0
    for ring in open_loops(P, I):
        pts = np.array([a for a, _ in ring])
        q = P[pts]
        mid = q.mean(0)
        r = np.linalg.norm((q - mid)[:, [0, 2]], axis=1)
        if len(pts) < 16 or abs(mid[0]) > 0.05 or not neck[1] - 0.12 < mid[1] < neck[1] + 0.02 or not 0.035 < r.mean() < 0.12:
            continue
        on = set(weld[pts].tolist())
        step = {}
        for t in I:
            for a in range(3):
                for b in range(3):
                    va, vb = t[a], t[b]
                    if weld[va] in on and weld[vb] not in on and P[vb, 1] > P[va, 1]:
                        w = weld[va]
                        if w not in step or P[vb, 1] > P[step[w], 1]:
                            step[w] = vb
        for w, up in step.items():
            idx = np.where(weld == w)[0]
            v = P[idx[0]]
            d = v - P[up]
            d /= max(np.linalg.norm(d), 1e-9)
            P[idx] = v + d * NECK_DOWN
            moved += len(idx)
    if moved:
        g.new[A["POSITION"]] = P.astype(np.float32)
    return moved


def same_place_same_weights(P, D):
    """Points at one place (a seam split for the texture) get one set of weights, or the seam opens in a move."""
    for shift in (0.0, 0.0001):
        _, w = np.unique(np.round((P + shift) / 0.0002), axis=0, return_inverse=True)
        w = w.ravel()
        sums = np.zeros((w.max() + 1, D.shape[1]))
        np.add.at(sums, w, D)
        cnt = np.bincount(w)
        D[:] = sums[w] / cnt[w][:, None]


def mend(g, nd, args, old=None):
    sk = g.j["skins"][nd["skin"]]
    names = [g.j["nodes"][k]["name"].split("mixamorig")[-1].lstrip("_:") for k in sk["joints"]]
    ibm = g.read(sk["inverseBindMatrices"]).reshape(-1, 4, 4).transpose(0, 2, 1)
    bone = {n: np.linalg.inv(mx)[:3, 3] for n, mx in zip(names, ibm)}
    at = {n: i for i, n in enumerate(names)}
    done = []
    skirted = False
    skin_P, skin_D = np.zeros((0, 3)), np.zeros((0, len(names)))
    for p in g.j["meshes"][nd["mesh"]]["primitives"]:
        if g.j["materials"][p["material"]]["name"] == "Skin":
            A = p["attributes"]
            used = np.unique(g.read(p["indices"]).ravel().astype(int))
            skin_P = g.read(A["POSITION"])[used].astype(float)
            skin_D = dense(g.read(A["JOINTS_0"])[used], g.read(A["WEIGHTS_0"])[used].astype(float), len(names))
    head = np.array([n in ("Head", "Neck", "HeadTop_End") for n in names])
    hair = {}
    for p in g.j["meshes"][nd["mesh"]]["primitives"]:
        if g.j["materials"][p["material"]]["name"] != "Outfit":
            continue
        A = p["attributes"]
        P = g.read(A["POSITION"])
        I = g.read(p["indices"]).ravel().astype(int).reshape(-1, 3)
        J, W = g.read(A["JOINTS_0"]), g.read(A["WEIGHTS_0"]).astype(float)
        D = dense(J, W, len(names))
        before = D.copy()
        hair[id(p)] = before[:, at["Head"]] > 0.2
        c = pieces(P, I)
        held = np.zeros(len(P), bool)
        old_p = None
        if old is not None:
            on = [n for n in old.j["nodes"] if n.get("name") == nd["name"]]
            q = [x for x in old.j["meshes"][on[0]["mesh"]]["primitives"] if old.j["materials"][x["material"]]["name"] == "Outfit"] if on else []
            if q and len(old.read(q[0]["attributes"]["POSITION"])) <= len(P):
                old_p = old.read(q[0]["indices"])
        for m, long in skirts(P, I, c, bone, names):
            skirted = skirted or long
            skirt_weights(P, m, long, bone, at, D)
            done.append("%s skirt%s %d points" % (nd["name"], " (long)" if long else "", m.sum()))
            if not long:
                P = P.copy()
                I2, added, moved = under_back(g, p, old_p, P, I, c, m, bone, np.sign(bone["LeftUpLeg"][0]))
                if added:
                    raw = g.read(p["indices"])
                    g.new[p["indices"]] = I2.reshape(-1, 1).astype(np.uint32 if I2.max() > 65535 else raw.dtype)
                    I = I2
                if moved:
                    g.new[A["POSITION"]] = P.astype(np.float32)
                done.append("%s under the kurta: %d triangles back, %d points in" % (nd["name"], added, moved))
                n = under_follows(P, I, D, m, bone)
                done.append("%s under the kurta: %d points go with it" % (nd["name"], n))
        if FIT and "--no-fit" not in args:
            Nn = g.read(A["NORMAL"]).astype(float)
            used = np.zeros(len(P), bool)
            used[I.ravel()] = True
            hanging = np.zeros(len(P), bool)
            for m, long in skirts(P, I, c, bone, names):
                hanging |= m
            movable = used & ~hanging & (D[:, head].sum(1) < 0.5)
            n1 = fitted(P, Nn, D, movable, c, skin_P, skin_D)
            idx = np.where(used)[0]
            n2 = fitted(P, Nn, D, movable, c, P[idx], D[idx], c[idx])
            done.append("%s %d points fitted to the skin, %d to the cloth under them" % (nd["name"], n1, n2))
        if "--no-even" not in args:
            n = even_out(P, I, D, held)
            if n:
                done.append("%s %d weights evened" % (nd["name"], n))
        same_place_same_weights(P, D)
        if np.abs(D - before).max() > 1e-6:
            J2, W2 = sparse(D, J.shape[1])
            g.new[A["JOINTS_0"]] = J2.astype(J.dtype)
            g.new[A["WEIGHTS_0"]] = W2.astype(np.float32)
    if SHINS_BACK:
        done += shins_back(g, nd, old, bone, names, skirted)
    for p in g.j["meshes"][nd["mesh"]]["primitives"]:
        if g.j["materials"][p["material"]]["name"] == "Skin":
            n = neck_down(g, p, bone)
            if n:
                done.append("%s neck skin %d points down" % (nd["name"], n))
    room = (BUDGET_LOD1 if nd["name"].endswith("_LOD1") else BUDGET) - triangles(g, nd)
    for p in g.j["meshes"][nd["mesh"]]["primitives"]:
        if g.j["materials"][p["material"]]["name"] == "Outfit":
            n = two_sided_cards(g, p, names, hair.get(id(p), np.zeros(0, bool)), room)
            room -= n
            if n:
                done.append("%s %d card triangles made two-sided" % (nd["name"], n))
    return done


def triangles(g, nd):
    """Triangles of a mesh node as written (new index buffers included)."""
    return sum(len(g.read(p["indices"]).ravel()) // 3 for p in g.j["meshes"][nd["mesh"]]["primitives"])


def main():
    people = json.load(open(os.path.join(HERE, "people.json"), encoding="utf8"))["people"]
    # The game's own hero is read from `legacy/player.glb` (a copy of the Three.js game's file that
    # tools/sync_from_threejs.py keeps byte for byte, so never written) and written to `hero.glb`
    # (`PeopleManifest.DEFAULT_PLAYER`).
    jobs = [(e["id"], os.path.join(HERE, os.path.basename(e["file"])), None) for e in people]
    jobs.append(("hero", os.path.join(HERE, "legacy", "player.glb"), os.path.join(HERE, "hero.glb")))
    ids = [a[6:].split(",") for a in sys.argv if a.startswith("--ids=")]
    counts = {}
    for pid, path, to in jobs:
        if ids and pid not in ids[0]:
            continue
        if to is not None and os.path.exists(to) and Glb(to).j.get("extras", {}).get(MARK) and "--force" not in sys.argv:
            continue
        g = Glb(path)
        if g.j.get("extras", {}).get(MARK) and "--force" not in sys.argv:
            continue
        done = []
        old = original(path)
        for nd in g.j["nodes"]:
            if "mesh" in nd and "skin" in nd:
                done += mend(g, nd, sys.argv, old)
        print(pid, "; ".join(done), flush=True)
        if done and "--write" in sys.argv:
            g.j.setdefault("extras", {})[MARK] = True
            g.save(to or path)
    # The manifest's triangle counts follow the files (tests/people/test_people.gd).
    if "--write" in sys.argv:
        for pid, path, to in jobs:
            if to is None:
                g = Glb(path)
                counts[pid] = {nd["name"]: triangles(g, nd) for nd in g.j["nodes"] if "mesh" in nd}
        path = os.path.join(HERE, "people.json")
        text = open(path, encoding="utf8").read()
        doc = json.loads(text)
        for e in doc["people"]:
            for lod in e.get("lods", []):
                if lod.get("mesh") in counts.get(e["id"], {}):
                    lod["triangles"] = counts[e["id"]][lod["mesh"]]
        with open(path, "w", encoding="utf8", newline="\n") as f:
            f.write(json.dumps(doc, indent=2, ensure_ascii=False) + "\n")


if __name__ == "__main__":
    main()
