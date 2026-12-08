"""Download the CC0 Poly Haven sources of the shop assets, each into its own folder.

    python -I tools/blender/shops/fetch_polyhaven.py D:/tmp-build/shops-src

Only the 1k glTF, its buffer and the diffuse and ARM maps are fetched (no normal maps). The files
are data only: nothing in the download folder is ever imported or run. ``info.json`` beside each
model keeps its title and authors for the licence rows and the manifest.
"""
from __future__ import annotations

import json
import sys
import urllib.request
from pathlib import Path

AGENT = "asset-fetch/1.0"

MODELS = (
    # fruit, juice, vegetables
    "bananas food_apple_01 food_pomegranate_01 lemon food_lime_01 "
    "metal_jug yellow_onion sweet_potato food_ginger_01 "
    # tea, grocery, medical, mobile, carrom
    "brass_pot_01 brass_pot_02 small_lpg_tank plastic_thermos plastic_monobloc_chair_01 "
    "steel_frame_shelves_01 cardboard_box_01 cement_bag oil_tin plastic_jerrycan long_life_food "
    "wooden_display_shelves_01 medical_box television_02 boombox "
    # petrol can
    "metal_jerrycan "
    # second tier
    "hamburger_buns croissant strawberry_chocolate_cake carrot_cake "
    "pipe_wrench combination_wrench adjustable_wrench screwdrivers_02 cross_pein_hammer "
    "measuring_tape_01 spray_paint_bottles metal_toolbox wooden_ladder "
    "BarberShopChair_01 potted_plant_04 "
    "book_encyclopedia_set_01 office_notepads stationery_supplies wooden_bookshelf_worn "
    "tire_pump tool_cart metal_tool_chest small_oil_can_01 bench_vice_01"
).split()

FABRICS = "floral_jacquard quatrefoil_jacquard_fabric gingham_check rough_linen fabric_pattern_05 fabric_pattern_07 crepe_satin".split()


def get(url: str) -> bytes:
    req = urllib.request.Request(url, headers={"User-Agent": AGENT})
    for attempt in range(4):
        try:
            with urllib.request.urlopen(req, timeout=40) as r:
                return r.read()
        except OSError:
            if attempt == 3:
                raise


def save(folder: Path, rel: str, url: str) -> None:
    target = (folder / rel).resolve()
    if not target.is_relative_to(folder.resolve()):
        raise ValueError(f"path escapes the asset folder: {rel!r}")
    if target.exists() and target.stat().st_size > 0:
        return
    if not url.startswith("https://dl.polyhaven.org/"):
        raise ValueError(f"unexpected download host: {url!r}")
    target.parent.mkdir(parents=True, exist_ok=True)
    target.write_bytes(get(url))


def model(root: Path, asset: str) -> None:
    folder = root / asset
    folder.mkdir(parents=True, exist_ok=True)
    info = json.loads(get(f"https://api.polyhaven.com/info/{asset}"))
    files = json.loads(get(f"https://api.polyhaven.com/files/{asset}"))
    gltf = files["gltf"]["1k"]["gltf"]
    save(folder, f"{asset}.gltf", gltf["url"])
    for rel, entry in gltf["include"].items():
        if "_nor" in rel:
            continue
        save(folder, rel, entry["url"])
    (folder / "info.json").write_text(json.dumps({"id": asset, "name": info["name"], "authors": list(info["authors"]), "url": f"https://polyhaven.com/a/{asset}"}), encoding="utf-8")


def fabric(root: Path, asset: str) -> None:
    folder = root / asset
    folder.mkdir(parents=True, exist_ok=True)
    info = json.loads(get(f"https://api.polyhaven.com/info/{asset}"))
    files = json.loads(get(f"https://api.polyhaven.com/files/{asset}"))
    maps = {k.lower(): v for k, v in files.items()}
    diffuse = next(maps[k] for k in ("diffuse", "col_1", "col1", "col_01", "diff") if k in maps)
    save(folder, "diff.jpg", diffuse["1k"]["jpg"]["url"])
    (folder / "info.json").write_text(json.dumps({"id": asset, "name": info["name"], "authors": list(info["authors"]), "url": f"https://polyhaven.com/a/{asset}"}), encoding="utf-8")


def main() -> None:
    root = Path(sys.argv[1])
    failed = []
    for kind, names in ((model, MODELS), (fabric, FABRICS)):
        for asset in names:
            try:
                kind(root, asset)
                print("ok", asset, flush=True)
            except Exception as error:  # report every failure, keep going
                failed.append(asset)
                print("FAILED", asset, repr(error), flush=True)
    print("failed:", failed)
    sys.exit(1 if failed else 0)


if __name__ == "__main__":
    main()
