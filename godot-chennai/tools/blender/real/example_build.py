"""Worked example of a batch build with common.py: the TATA-ACE-style mini goods carrier (pick L1).

    blender -b --factory-startup --python tools/blender/real/example_build.py -- D:/tmp-build/real/L1

Writes goods_mini.glb, goods_mini_lod1.glb, goods_mini_lod2.glb and goods_mini.json into the given
folder (never into assets/ from this example). Copy this file per batch and change the CONF block.
The badge and lettering coordinates were read off the texsheet:
    python -I tools/blender/real/common.py texsheet D:/chennai-asset-src/L1 D:/tmp-build/sheets/L1.png
"""
from __future__ import annotations

import json
import sys
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parent))
import common as c  # noqa: E402

CONF = {
    "pick": "L1",
    "id": "goods_mini",
    "kind": "goods_carrier",           # a row of budgets.json
    "length_m": 3.80,                  # real overall length of the class of vehicle
    "front_part": r"^Material_1$",     # the grille texture's material marks the front
    # Logos and lettering to erase: image name -> list of (x0, y0, x1, y1, mode) as fractions from top-left.
    "paint": {
        "Material_1_baseColor.jpeg": [(0.44, 0.33, 0.57, 0.60, "border"),   # maker's badge on the grille
                                      (0.10, 0.66, 0.32, 0.82, "smear"),    # maker's name, lower left
                                      (0.68, 0.64, 0.95, 0.82, "smear")],   # model name, lower right
        "Material_6_baseColor.jpeg": [(0.28, 0.15, 0.86, 0.85, "smear")],   # maker's name on the tailgate
    },
}


def main() -> None:
    out_dir = Path(sys.argv[sys.argv.index("--") + 1])
    budgets = json.loads((Path(__file__).resolve().parent / "budgets.json").read_text(encoding="utf-8"))
    b = budgets["kinds"][CONF["kind"]]
    c.reset()
    c.import_gltf(CONF["pick"])
    print("imported", c.tri_count(), "tris")
    for image, rects in CONF["paint"].items():
        for x0, y0, x1, y1, mode in rects:
            c.paint_rect(image, (x0, y0, x1, y1), mode=mode)
    c.apply_transforms()
    front = c.axis_towards(CONF["front_part"])
    print("front was", front)
    c.orient(front, kind="vehicle")
    c.scale_to(CONF["length_m"], "length")
    c.ground()
    c.apply_transforms()
    c.join(name="Body")
    c.weld()
    size = c.size_m()
    collision = [c.collision_box()]
    c.cap_textures(out_dir / "_tex", base_px=b["texture_px"], data_px=min(512, b["texture_px"]))
    lods = c.lod_chain(out_dir / CONF["id"], [b["lod0"], b["lod1"], b["lod2"] or b["lod1"] // 4], out_dir / "_tex")
    man = c.write_manifest(out_dir / f"{CONF['id']}.json", CONF["id"], CONF["pick"], CONF["kind"], size, lods, collision,
                           extra={"lod_distances_m": b["lod_distances_m"]})
    print("MANIFEST", json.dumps({k: man[k] for k in ("size_m", "collision", "credit_line")}))
    for l in man["lods"]:
        print("LOD", l["file"], l["triangles"], l["bytes"])


if __name__ == "__main__":
    main()
