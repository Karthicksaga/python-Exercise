"""Promote built owner-supplied vehicles from assets/real/vehicles/ into the game's assets/vehicles/.

    python -I tools/blender/real/promote_real.py [ids...]          # plain Python, no Blender

The pipeline (owner_models.py -> vehicles.py) writes a manifest in the Sketchfab-batch schema; the game reads the
schema of docs/vehicles.md ("The manifest"). This converts one into the other: the GLBs are copied, LOD distances
become min/max_distance_m, `physics_proposed` becomes `physics` (wheels from the model; the handling numbers, seats,
pose and entry of the model's donor type, `physics_from` in its CONF), the collision box gets `half_extents`, the
licence line is the short generic one. Cars have no door nodes (the doors are not separate meshes), so `doors` is empty
and the entry keeps the donor's "hinged" door (no node to swing: only the boarding timing and sounds).
"""
from __future__ import annotations

import json
import shutil
import sys
from pathlib import Path

ROOT = Path(__file__).resolve().parents[3]
import os
REAL = Path(os.environ.get("REAL_DIR", str(ROOT / "assets" / "real" / "vehicles")))
GAME = ROOT / "assets" / "vehicles"

LICENCE = ("Sketchfab free download, owner-supplied (the owner confirmed it is free to use; exact author and licence text not "
           "recorded). Debranded (maker badges, lettering, plates and sponsor marks removed), reduced, atlased and re-textured by "
           "tools/blender/real/owner_models.py")

# id -> (donor manifest in assets/vehicles, label)
MODELS = {
    "police_suv": ("sedan", "Police SUV"),
    "hatch_a": ("sedan", "Compact sedan A"),
    "hatch_b": ("hatchback", "Hatchback B"),
    "sedan_b": ("sedan", "Sedan B"),
    "sport_coupe_b": ("coupe", "Sport coupe B"),
    "compact_coupe": ("coupe", "Compact coupe"),
    "widebody_coupe": ("coupe", "Widebody coupe"),
    "auto_chennai": ("auto_rickshaw", "Chennai auto"),
    "super_gt": ("coupe", "Super GT"),
    "electric_suv": ("suv", "Electric SUV"),
    "truck_a": ("goods_carrier", "Flatbed truck"),
    "truck_b": ("goods_carrier", "Cargo truck"),
    "mini_hatch": ("hatchback", "Mini hatchback"),
    "sport_coupe": ("coupe", "Sport coupe"),
    "sport_bike": ("legacy/motorbike", "Sport bike"),
    "cruiser_bike": ("legacy/motorbike", "Cruiser bike"),
    "green_bike": ("legacy/motorbike", "Trail bike"),
}


# the third LOD of the truck has 96-triangle wheels that float 5 cm above the ground: only two LODs are shipped
MAX_LODS = {"truck_a": 2, "truck_b": 1, "sport_bike": 1, "cruiser_bike": 2}
# a wheel that sinks 3 mm too far below the ground (model_checks tolerance is 3 cm): its node is lifted by this much (m)
LIFT_WHEEL = {"hatch_b": ("wheel_fl", 0.004)}


GRIPS_AT: dict = {}  # id -> {node: [x, y, z]}, filled from each model's seat in main()


def lift_wheel(path: Path, node: str, dy: float) -> None:
    import struct
    b = path.read_bytes()
    jl = struct.unpack("<I", b[12:16])[0]
    j = json.loads(b[20:20 + jl])
    for n in j["nodes"]:
        if n.get("name") == node:
            n["translation"][1] += dy
    js = json.dumps(j, separators=(",", ":")).encode()
    js += b" " * (-len(js) % 4)
    rest = b[20 + jl:]
    path.write_bytes(b"glTF" + struct.pack("<II", 2, 12 + 8 + len(js) + len(rest)) + struct.pack("<I", len(js)) + b"JSON" + js + rest)


def add_nodes(path: Path, nodes: dict) -> None:
    """Append empty nodes (name -> [x, y, z], glTF frame) to the GLB's scene; replaces a node of the same name."""
    import struct
    b = path.read_bytes()
    jl = struct.unpack("<I", b[12:16])[0]
    j = json.loads(b[20:20 + jl])
    assert not any(n.get("name") in nodes for n in j["nodes"]), "the model already has these nodes"
    for name, t in nodes.items():
        j["nodes"].append({"name": name, "translation": [round(x, 4) for x in t]})
        j["scenes"][0]["nodes"].append(len(j["nodes"]) - 1)
    js = json.dumps(j, separators=(",", ":")).encode()
    js += b" " * (-len(js) % 4)
    rest = b[20 + jl:]
    path.write_bytes(b"glTF" + struct.pack("<II", 2, 12 + 8 + len(js) + len(rest)) + struct.pack("<I", len(js)) + b"JSON" + js + rest)


def convert_bike(mid: str, real: dict, donor: dict, label: str) -> dict:
    """A two-wheeler: the donor motorbike's handling, pose, entry and carrier; wheels, size, seat, grips (on the
    handlebar hub) and collision measured on this model."""
    lods = []
    for i, l in enumerate(real["lods"]):
        e = {"file": l["file"], "triangles": l["triangles"]}
        if i > 0:
            e["min_distance_m"] = 34
        e["max_distance_m"] = 28 if i == 0 and len(real["lods"]) > 1 else 300
        lods.append(e)
    c = real["collision"][0]
    sx, sy, sz = c["size"]
    hub = real["steering"]["hub"]
    gx = round(min(0.33, real["size_m"]["width"] / 2 - 0.03), 3)
    out = {k: v for k, v in donor.items() if k not in ("ported", "size_note", "body_size_m", "notes")}
    out.update({
        "name": mid, "label": label, "kind": "bike",
        "source": "tools/blender/real/owner_models.py (owner-supplied Sketchfab model, remeshed and baked to a proxy)",
        "licence": LICENCE,
        "size_m": real["size_m"],
        "lods": lods,
        "wheels": [{k: w[k] for k in ("node", "centre", "radius", "steers", "driven")} for w in real["wheels"]],
        "seats": [{"node": None, "name": "seat_driver", "hip": real["seats"][0]["hip"], "role": "driver"}],
        "grips": [{"node": None, "name": "grip_l", "position": [-gx, round(hub[1] + 0.05, 3), round(hub[2], 3)]},
                  {"node": None, "name": "grip_r", "position": [gx, round(hub[1] + 0.05, 3), round(hub[2], 3)]}],
        "collision": [{"shape": "box", "centre": c["centre"], "half_extents": [round(sx / 2, 3), round(sy / 2, 3), round(sz / 2, 3)]}],
        "physics": {**{k: v for k, v in donor["physics"].items() if k not in ("wheels", "rideHeight", "halfExtents")},
                    "wheels": real["physics_proposed"]["wheels"], "rideHeight": real["physics_proposed"]["rideHeight"],
                    "halfExtents": [round(sx / 2, 3), round(sy / 2, 3), round(sz / 2, 3)]},
        "notes": "Handling numbers are the donor motorbike's; wheels, size, seat, grips and collision are measured on this model.",
    })
    return out


def glb_tris(path: Path) -> int:
    import struct
    b = path.read_bytes()
    jl = struct.unpack("<I", b[12:16])[0]
    j = json.loads(b[20:20 + jl])
    return sum(j["accessors"][pr["indices"]]["count"] // 3 for m in j["meshes"] for pr in m["primitives"] if "indices" in pr)


def with_lod1b(mid: str, real: dict) -> None:
    """A model whose pipeline LOD1 stalled gets the one made by owner_lod1.py (<id>_lod1b.glb beside its manifest)."""
    f = REAL / f"{mid}_lod1b.glb"
    if f.exists() and len(real["lods"]) == 1:
        real["lods"].append({"file": f"{mid}_lod1.glb", "triangles": glb_tris(f), "bytes": f.stat().st_size, "src": f.name})


def glb_node_names(path: Path) -> set:
    import struct
    b = path.read_bytes()
    jl = struct.unpack("<I", b[12:16])[0]
    return {n.get("name") for n in json.loads(b[20:20 + jl])["nodes"]}


def donor_empties(donor_id: str) -> dict:
    """The donor GLB's empty nodes (seats, grips, feet, exits, cargo, marker), name -> translation: a model with the
    same body plan as the donor (an auto-rickshaw) takes them as they are."""
    import struct
    b = (GAME / f"{donor_id}.glb").read_bytes()
    jl = struct.unpack("<I", b[12:16])[0]
    j = json.loads(b[20:20 + jl])
    return {n["name"]: n["translation"] for n in j["nodes"] if "mesh" not in n and "translation" in n}


def convert_auto(mid: str, real: dict, donor: dict, label: str) -> dict:
    """An auto-rickshaw: the donor's handling, pose, entry, seats and cargo; wheels, size, lods and collision measured."""
    lods = []
    for i, l in enumerate(real["lods"]):
        e = {"file": l["file"], "triangles": l["triangles"]}
        if i > 0:
            e["min_distance_m"] = 28
        e["max_distance_m"] = 28 if i == 0 and len(real["lods"]) > 1 else 300
        lods.append(e)
    c = real["collision"][0]
    sx, sy, sz = c["size"]
    out = {k: v for k, v in donor.items() if k not in ("notes", "paints", "paint_surface", "paint_family", "livery_family")}
    out.update({
        "name": mid, "label": label, "kind": "auto",
        "source": "tools/blender/real/owner_models.py (owner-supplied Sketchfab model, built through the Sketchfab pipeline)",
        "licence": LICENCE,
        "size_m": real["size_m"],
        "lods": lods,
        "wheels": [{k: w[k] for k in ("node", "centre", "radius", "steers", "driven")} for w in real["wheels"]],
        "steering": {k: v for k, v in real["steering"].items() if k != "mesh"},
        "collision": [{"shape": "box", "centre": c["centre"], "half_extents": [round(sx / 2, 3), round(sy / 2, 3), round(sz / 2, 3)]}],
        "physics": {**{k: v for k, v in donor["physics"].items() if k not in ("wheels", "rideHeight")},
                    "wheels": real["physics_proposed"]["wheels"], "rideHeight": real["physics_proposed"]["rideHeight"]},
        "notes": "Handling, seats, grips and cargo are the donor auto-rickshaw's (same body plan); wheels, size and collision are measured on this model. "
                 "The handlebar is part of the body (not a separate node).",
    })
    return out


def convert(mid: str) -> dict:
    real = json.loads((REAL / f"{mid}.json").read_text(encoding="utf-8"))
    donor_id, label = MODELS[mid]
    donor = json.loads((GAME / f"{donor_id}.json").read_text(encoding="utf-8"))
    real["lods"] = real["lods"][:MAX_LODS.get(mid, 9)]
    with_lod1b(mid, real)
    if real.get("kind") == "two_wheeler":
        return convert_bike(mid, real, donor, label)
    if donor.get("kind") == "auto":
        return convert_auto(mid, real, donor, label)
    dphys = donor["physics"]
    wheels = [{k: w[k] for k in ("node", "centre", "radius", "steers", "driven")} for w in real["wheels"]]
    phys_wheels = real["physics_proposed"]["wheels"]
    lods = []
    for i, l in enumerate(real["lods"]):
        e = {"file": l["file"], "triangles": l["triangles"]}
        if i > 0:
            e["min_distance_m"] = 28
        e["max_distance_m"] = 28 if i == 0 and len(real["lods"]) > 1 else 300
        lods.append(e)
    c = real["collision"][0]
    sx, sy, sz = c["size"]
    collision = [{"shape": "box", "centre": c["centre"], "half_extents": [round(sx / 2, 3), round(sy / 2, 3), round(sz / 2, 3)]}]
    seats = [dict(real["seats"][0])]
    seats[0].pop("estimated", None)
    seats[0]["door"] = None
    out = {
        "name": mid, "label": label, "kind": "car",
        "source": "tools/blender/real/owner_models.py (owner-supplied Sketchfab model, built through the Sketchfab pipeline)",
        "licence": LICENCE,
        "frame": real["frame"],
        "size_m": real["size_m"],
        "mass_kg": dphys["mass"],
        "lods": lods,
        "wheels": wheels,
        "steering": real["steering"],
        "doors": [],
        "seats": seats,
        "grips": [{"node": "grip_steer_l", "hand": "left"}, {"node": "grip_steer_r", "hand": "right"}],
        "anchors": [{"node": "marker_front", "at": real["anchors"]["marker_front"]}],
        "pose": donor["pose"],
        "entry": donor["entry"],
        "collision": collision,
        "physics": {**{k: v for k, v in dphys.items() if k not in ("wheels", "rideHeight")},
                    "wheels": phys_wheels, "rideHeight": real["physics_proposed"]["rideHeight"]},
        "notes": "Handling numbers are the donor type's (" + donor_id + "); wheels, size, seat and collision are measured on this model. "
                 "Built from a raw model: the doors are part of the body (no door nodes), the seat is estimated.",
    }
    # the driver hip, the pose and the entry point follow the donor's measured ones scaled to this model's width
    out["entry"] = dict(donor["entry"])
    out["entry"]["point"] = [round(real["size_m"]["width"] / 2 + 0.4, 2), donor["entry"]["point"][-2] if len(donor["entry"]["point"]) == 3 else 0.0, donor["entry"]["point"][-1]]
    if real.get("paint_surface"):
        out["paints"] = real.get("paints", [])
        out["paint_surface"] = real["paint_surface"]
    return out


def main() -> None:
    ids = sys.argv[1:] or list(MODELS)
    for mid in ids:
        real = json.loads((REAL / f"{mid}.json").read_text(encoding="utf-8"))
        hip = real["seats"][0].get("hip") or real["seats"][0].get("point")
        if real.get("kind") != "two_wheeler" and mid != "auto_chennai" and hip:
            GRIPS_AT[mid] = {"grip_steer_l": [hip[0] - 0.17, hip[1] + 0.30, hip[2] - 0.42],
                             "grip_steer_r": [hip[0] + 0.17, hip[1] + 0.30, hip[2] - 0.42]}
        real["lods"] = real["lods"][:MAX_LODS.get(mid, 9)]
        with_lod1b(mid, real)
        for l in real["lods"]:
            shutil.copyfile(REAL / l.get("src", l["file"]), GAME / l["file"])
            if mid == "auto_chennai" and l["file"] == f"{mid}.glb":
                add_nodes(GAME / l["file"], {k: v for k, v in donor_empties("auto_rickshaw").items() if k not in glb_node_names(GAME / l["file"])})
            if mid in GRIPS_AT and l["file"] == f"{mid}.glb":
                add_nodes(GAME / l["file"], GRIPS_AT[mid])
            if mid in LIFT_WHEEL and l["file"] == f"{mid}.glb":
                lift_wheel(GAME / l["file"], *LIFT_WHEEL[mid])
        m = convert(mid)
        (GAME / f"{mid}.json").write_text(json.dumps(m, indent=1, ensure_ascii=False) + "\n", encoding="utf-8", newline="\n")
        # the lorries' cabs are measured, not estimated (and truck_b is turned to face -Z): cab_fix.py
        import cab_fix
        if mid in cab_fix.CABS:
            cab_fix.fix(mid)
        print("promoted", mid, [l["triangles"] for l in real["lods"]])


if __name__ == "__main__":
    main()
