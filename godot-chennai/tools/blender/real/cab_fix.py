"""Measured driver's cabs for the owner's lorries (6 Dec 2026 bug list item 1).

    python -I tools/blender/real/cab_fix.py [ids...]     # plain Python, no Blender; default: every id in CABS

`promote_real.py` estimated each raw model's `seat_driver` from the donor's seat scaled to the body: on
truck_a (a cab-over flatbed) that put the driver on the flat bed 2.1 m behind the cab, and truck_b (a photo
scan) was oriented with its cab at the +z end, so the game drove it backwards. The cab of each was then
measured by ray probes through the shipped LOD0 mesh (vertical rays for the cushion, floor and liner, rays
along z for the windscreen and the seat back, a plane fit through the steering wheel's triangles):

- truck_a: cab z -3.26..-1.80; cushion top y 1.03-1.07 at z -2.50..-2.25 (driver's side x 0.25..0.56),
  seat back z -2.15, liner 1.78, roof 1.98 (deflector to 2.39), footwell floor 0.62-0.74 at z -2.8..-2.6;
  the steering wheel's centre (0.387, 1.178, -2.71), radius 0.15, its column (0, 0.84, 0.54).
- truck_b (after the turn): cab z -2.75..-1.50, roof 2.30, seat blobs 1.52-1.61 at z -2.2..-1.8, the cab's
  back wall z -1.53..-1.46, windscreen z -2.65..-2.45; the scan has no readable steering wheel, so its hub
  is the goods carrier's offset from the hips (0.23 up, 0.38 ahead) on a truck's flatter column.

Writes the GLB nodes (`seat_driver`, `steering`, `grip_steer_l/_r`, the lamps and `marker_front` of a turned
model) and the manifest fields (seat hip, steering hub and axis, pose foot, entry point, and for a turned
model the collision centre and front marker). `turn_180` is idempotent (the GLB's asset extras record it).
"""
from __future__ import annotations

import json
import struct
import sys
from pathlib import Path

ROOT = Path(__file__).resolve().parents[3]
GAME = ROOT / "assets" / "vehicles"

# id -> the cab as measured (game frame: +Y up, front -Z, +X right, metres)
CABS: dict = {
    "truck_a": {
        # The model's own wheel (centre y 1.178) is only 0.14 m over the cushion (a real lorry's is
        # 0.3-0.4 m): with the palms on it the driver hunched over it and the driver's view looked at his
        # own shoulders. The hips sit 4 cm into the cushion and the hub (and the driver's-view wheel the
        # cockpit prop draws there) is the goods carrier's 0.23 m over and 0.40 m ahead of the hips,
        # 0.13 m over the model's wheel and on its column.
        "hip": [0.39, 1.08, -2.30],
        "hub": [0.387, 1.31, -2.70],
        "axis": [0.0, 0.841, 0.541],
        "grip_radius": 0.15,
        "foot": [0.12, -0.38, -0.45],
        "entry_z": -2.35,
    },
    "truck_b": {
        "turn": True,
        "hip": [0.5, 1.58, -1.92],
        "hub": [0.5, 1.81, -2.30],
        "axis": [0.0, 0.766, 0.643],
        "grip_radius": 0.19,
        "foot": [0.12, -0.45, -0.5],
        "entry_z": -2.0,
        # the scan's windows are photographed reflections (light grey): painted as dark glass like the
        # other owner models' baked windows, so they read as glass and the driver's view can open them
        # (`CabinCut` cuts dark glass). Boxes in the turned game frame, the face's outward normal.
        "glass": [
            {"min": [-0.95, 1.58, -2.80], "max": [0.95, 2.24, -2.30], "normal": [0.0, 0.35, -1.0]},
            {"min": [0.80, 1.58, -2.50], "max": [1.15, 2.14, -1.62], "normal": [1.0, 0.0, 0.0]},
            {"min": [-1.15, 1.58, -2.50], "max": [-0.80, 2.14, -1.62], "normal": [-1.0, 0.0, 0.0]},
            # what the scanner saw through the windows (seats, wheel and dashboard fused into blobs between
            # the windscreen and the cab's back wall): inside dark glass, cut away in the driver's view
            {"min": [-0.95, 1.40, -2.45], "max": [0.95, 2.22, -1.56]},
        ],
    },
    # The three low coupes: the estimated hips (z -0.13) were under the sloping windscreen, where the roof
    # is 0.92-1.0 m high, so the driver's head and the view's eyes were above the roof line (found by
    # tests/unit/test_driver_view.gd, 6 Dec 2026). Vertical rays at x 0.40: the windscreen rises from the
    # cowl (z -0.5, y 0.74-0.82) to the header (z +0.2); the flat roof behind it is 1.15 (sport_coupe),
    # 1.23 (super_gt), 1.19 (sport_coupe_b) from z +0.3 to +0.8; the floor 0.07-0.13. The hips go behind
    # the header, as the scripted coupe's (z +0.3), low enough that the head (eyes 0.64 m over the hips,
    # its top 0.12 m over them) stays under that roof; the hub 0.21 m over and 0.36 m ahead of them.
    "sport_coupe": {"hip": [0.414, 0.37, 0.38], "hub": [0.435, 0.58, 0.02], "axis": [0.0, 0.42, 0.91], "grip_radius": 0.17},
    "super_gt": {"hip": [0.411, 0.44, 0.38], "hub": [0.432, 0.65, 0.02], "axis": [0.0, 0.42, 0.91], "grip_radius": 0.17},
    "sport_coupe_b": {"hip": [0.415, 0.41, 0.38], "hub": [0.435, 0.62, 0.02], "axis": [0.0, 0.42, 0.91], "grip_radius": 0.17},
}

# dark glass, sRGB (luminance 0.07: under CabinCut.DARK 0.108)
GLASS_RGB = (16, 19, 22)

# a turned model's wheel nodes: the old front-left is now at the rear right, and so on
WHEEL_SWAP = {"wheel_fl": "wheel_rr", "wheel_fr": "wheel_rl", "wheel_rl": "wheel_fr", "wheel_rr": "wheel_fl"}


def _read(path: Path) -> tuple[dict, bytes]:
    b = path.read_bytes()
    jl = struct.unpack("<I", b[12:16])[0]
    return json.loads(b[20:20 + jl]), b[20 + jl:]


def _write(path: Path, j: dict, rest: bytes) -> None:
    js = json.dumps(j, separators=(",", ":")).encode()
    js += b" " * (-len(js) % 4)
    path.write_bytes(b"glTF" + struct.pack("<II", 2, 12 + 8 + len(js) + len(rest)) + struct.pack("<I", len(js)) + b"JSON" + js + rest)


def _bin_chunk(rest: bytes) -> tuple[int, bytearray]:
    """(offset of the BIN data inside `rest`, its bytes)."""
    bl = struct.unpack("<I", rest[0:4])[0]
    return 8, bytearray(rest[8:8 + bl])


def turn_180(path: Path) -> bool:
    """Turns a GLB half a turn about +Y (x and z negated): every node's local translation and rotation are
    conjugated, every POSITION / NORMAL / TANGENT negates x and z (a rotation: the winding stays). Wheel
    nodes swap names so front stays front. Returns False when the file was already turned."""
    j, rest = _read(path)
    extras = j.setdefault("asset", {}).setdefault("extras", {})
    if extras.get("turned_180"):
        return False
    off, binb = _bin_chunk(rest)
    done: set = set()
    for mesh in j.get("meshes", []):
        for pr in mesh["primitives"]:
            for attr in ("POSITION", "NORMAL", "TANGENT"):
                ai = pr["attributes"].get(attr)
                if ai is None or ai in done:
                    continue
                done.add(ai)
                a = j["accessors"][ai]
                assert a["componentType"] == 5126, "float vertex data only"
                bv = j["bufferViews"][a["bufferView"]]
                n = 4 if a["type"] == "VEC4" else 3
                stride = bv.get("byteStride", 0) or 4 * n
                start = bv.get("byteOffset", 0) + a.get("byteOffset", 0)
                for k in range(a["count"]):
                    p = start + k * stride
                    x, y, z = struct.unpack_from("<fff", binb, p)
                    struct.pack_into("<fff", binb, p, -x, y, -z)
                if "min" in a and "max" in a:
                    mn, mx = a["min"], a["max"]
                    a["min"] = [-mx[0], mn[1], -mx[2]] + mn[3:]
                    a["max"] = [-mn[0], mx[1], -mn[2]] + mx[3:]
    for node in j["nodes"]:
        if "translation" in node:
            t = node["translation"]
            node["translation"] = [-t[0], t[1], -t[2]]
        if "rotation" in node:
            q = node["rotation"]
            node["rotation"] = [-q[0], q[1], -q[2], q[3]]
        assert "matrix" not in node, "matrix nodes are not handled"
        name = node.get("name", "")
        if name in WHEEL_SWAP:
            node["name"] = WHEEL_SWAP[name]
    extras["turned_180"] = True
    rest = rest[:off] + bytes(binb) + rest[off + len(binb):]
    _write(path, j, rest)
    return True


def _accessor(j: dict, binb: bytes, i: int) -> list:
    a = j["accessors"][i]
    bv = j["bufferViews"][a["bufferView"]]
    fmt = {5126: "f", 5123: "H", 5125: "I", 5121: "B"}[a["componentType"]]
    n = {"SCALAR": 1, "VEC2": 2, "VEC3": 3, "VEC4": 4}[a["type"]]
    size = struct.calcsize("<" + fmt)
    stride = bv.get("byteStride", 0) or size * n
    start = bv.get("byteOffset", 0) + a.get("byteOffset", 0)
    return [struct.unpack_from("<" + fmt * n, binb, start + k * stride) for k in range(a["count"])]


def paint_glass(path: Path, boxes: list) -> bool:
    """Paints the atlas texels of the body's window triangles dark glass (`GLASS_RGB`): a triangle whose
    centre is inside a box and whose face normal is within 50 degrees of the box's normal (any, without one). The image is
    re-encoded and the binary chunk repacked. Idempotent (asset extras). Returns the triangles painted."""
    import io
    import math
    from PIL import Image, ImageDraw
    j, rest = _read(path)
    extras = j.setdefault("asset", {}).setdefault("extras", {})
    if extras.get("glass_painted"):
        return False
    off, binb = _bin_chunk(rest)
    img_i = j["images"][0]
    bv_img = j["bufferViews"][img_i["bufferView"]]
    raw = bytes(binb[bv_img.get("byteOffset", 0): bv_img.get("byteOffset", 0) + bv_img["byteLength"]])
    img = Image.open(io.BytesIO(raw)).convert("RGB")
    draw = ImageDraw.Draw(img)
    w, h = img.size
    painted = 0
    for node in j["nodes"]:
        if node.get("name") != "body" or "mesh" not in node:
            continue
        t = node.get("translation", [0.0, 0.0, 0.0])
        for pr in j["meshes"][node["mesh"]]["primitives"]:
            pos = _accessor(j, binb, pr["attributes"]["POSITION"])
            uv = _accessor(j, binb, pr["attributes"]["TEXCOORD_0"])
            idx = [k[0] for k in _accessor(j, binb, pr["indices"])]
            for f in range(0, len(idx), 3):
                a, b, c = (pos[idx[f]], pos[idx[f + 1]], pos[idx[f + 2]])
                ctr = [(a[k] + b[k] + c[k]) / 3.0 + t[k] for k in range(3)]
                e1 = [b[k] - a[k] for k in range(3)]
                e2 = [c[k] - a[k] for k in range(3)]
                n = [e1[1] * e2[2] - e1[2] * e2[1], e1[2] * e2[0] - e1[0] * e2[2], e1[0] * e2[1] - e1[1] * e2[0]]
                ln = math.sqrt(sum(x * x for x in n)) or 1.0
                for box in boxes:
                    if not all(box["min"][k] <= ctr[k] <= box["max"][k] for k in range(3)):
                        continue
                    bn = box.get("normal")
                    if bn is not None and sum(n[k] * bn[k] for k in range(3)) / (ln * math.sqrt(sum(x * x for x in bn))) < 0.64:
                        continue
                    pts = [(uv[i][0] * w, uv[i][1] * h) for i in (idx[f], idx[f + 1], idx[f + 2])]
                    draw.polygon(pts, fill=GLASS_RGB, outline=GLASS_RGB)
                    painted += 1
                    break
    out = io.BytesIO()
    img.save(out, format="JPEG", quality=92)
    new_img = out.getvalue()
    # repack: every buffer view in order, the image's replaced, each 4-byte aligned
    blob = bytearray()
    for bi, bv in enumerate(j["bufferViews"]):
        data = new_img if bi == img_i["bufferView"] else bytes(binb[bv.get("byteOffset", 0): bv.get("byteOffset", 0) + bv["byteLength"]])
        blob += b"\0" * (-len(blob) % 4)
        bv["byteOffset"] = len(blob)
        bv["byteLength"] = len(data)
        blob += data
    blob += b"\0" * (-len(blob) % 4)
    j["buffers"][0]["byteLength"] = len(blob)
    extras["glass_painted"] = painted
    _write(path, j, struct.pack("<I", len(blob)) + b"BIN\0" + bytes(blob))
    return painted


def body_z_range(path: Path) -> tuple[float, float]:
    """The body mesh's z extent (node translation plus the POSITION accessor's bounds)."""
    j, _rest = _read(path)
    lo, hi = float("inf"), float("-inf")
    for node in j["nodes"]:
        if node.get("name") != "body" or "mesh" not in node:
            continue
        tz = node.get("translation", [0, 0, 0])[2]
        for pr in j["meshes"][node["mesh"]]["primitives"]:
            a = j["accessors"][pr["attributes"]["POSITION"]]
            lo = min(lo, a["min"][2] + tz)
            hi = max(hi, a["max"][2] + tz)
    return lo, hi


def set_nodes(path: Path, nodes: dict) -> None:
    """Sets each named empty's translation (adds it to the scene when missing)."""
    j, rest = _read(path)
    by_name = {n.get("name"): n for n in j["nodes"]}
    for name, t in nodes.items():
        t = [round(float(x), 4) for x in t]
        if name in by_name:
            by_name[name]["translation"] = t
        else:
            j["nodes"].append({"name": name, "translation": t})
            j["scenes"][0]["nodes"].append(len(j["nodes"]) - 1)
    _write(path, j, rest)


def _turned(path: Path) -> bool:
    j, _rest = _read(path)
    return bool(j.get("asset", {}).get("extras", {}).get("turned_180"))


def lamp_nodes(path: Path) -> dict:
    """A turned model's lamps and front marker back at the body's new front and rear ends (x and y kept)."""
    j, _rest = _read(path)
    front, rear = body_z_range(path)
    out = {}
    for n in j["nodes"]:
        name = n.get("name", "")
        t = n.get("translation")
        if t is None or "mesh" in n:
            continue
        if name.startswith(("light_head", "light_indicator_front")) or name == "marker_front":
            out[name] = [-t[0] if name != "marker_front" else t[0], t[1], front]
        elif name.startswith(("light_brake", "light_tail", "light_indicator_rear")):
            out[name] = [-t[0], t[1], rear]
    return out


def cab_nodes(cab: dict) -> dict:
    hub, r = cab["hub"], cab["grip_radius"]
    return {"seat_driver": cab["hip"], "steering": hub,
            "grip_steer_l": [hub[0] - r, hub[1], hub[2]], "grip_steer_r": [hub[0] + r, hub[1], hub[2]]}


def fix_manifest(mid: str, m: dict, turned: bool) -> dict:
    """The manifest's cab fields from CABS (the GLBs' nodes are written by fix()); `turned`: the GLBs were
    turned by this run, so the collision box turns with them (once)."""
    cab = CABS[mid]
    for s in m["seats"]:
        if s.get("role") == "driver":
            s["hip"] = list(cab["hip"])
    m["steering"]["hub"] = list(cab["hub"])
    m["steering"]["axis"] = list(cab["axis"])
    if "foot" in cab:
        m["pose"] = dict(m["pose"])
        m["pose"]["foot"] = list(cab["foot"])
    if "entry_z" in cab:
        m["entry"] = dict(m["entry"])
        m["entry"]["point"] = [m["entry"]["point"][0], 0.0, cab["entry_z"]]
    if cab.get("turn"):
        lo, _hi = body_z_range(GAME / f"{mid}.glb")
        for a in m.get("anchors", []):
            if a.get("node") == "marker_front":
                a["at"] = [a["at"][0], a["at"][1], round(lo, 3)]
    if turned:
        for c in m.get("collision", []):
            c["centre"] = [0.0 - c["centre"][0], c["centre"][1], 0.0 - c["centre"][2]]
    m["notes"] = m["notes"].replace("the seat is estimated.", "the cab (seat, steering wheel, grips, entry) is measured on the mesh by tools/blender/real/cab_fix.py.")
    return m


def fix(mid: str) -> None:
    cab = CABS[mid]
    mpath = GAME / f"{mid}.json"
    m = json.loads(mpath.read_text(encoding="utf-8"))
    turned_now = False
    for lod in m["lods"]:
        path = GAME / lod["file"]
        if cab.get("turn"):
            turned = turn_180(path)
            turned_now = turned_now or (turned and lod["file"] == f"{mid}.glb")
            print("turned" if turned else "already turned", path.name)
            if turned:
                set_nodes(path, lamp_nodes(path))
        if cab.get("glass"):
            print("glass triangles painted:", paint_glass(path, cab["glass"]), path.name)
        # every LOD that carries the seat's empties gets the measured ones (LOD0 always)
        j, _rest = _read(path)
        names = {n.get("name") for n in j["nodes"]}
        if lod["file"] == f"{mid}.glb" or "seat_driver" in names:
            set_nodes(path, {k: v for k, v in cab_nodes(cab).items() if lod["file"] == f"{mid}.glb" or k in names})
    m = fix_manifest(mid, m, turned_now)
    mpath.write_text(json.dumps(m, indent=1, ensure_ascii=False) + "\n", encoding="utf-8", newline="\n")
    print("cab fixed", mid)


def main() -> None:
    for mid in sys.argv[1:] or list(CABS):
        fix(mid)


if __name__ == "__main__":
    main()
