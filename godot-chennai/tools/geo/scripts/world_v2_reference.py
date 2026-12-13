"""Rewrites the building counts of `tests/fixtures/world_v2_reference.json` with the reference
decoder, after a rule of the readers changed (the police-station clearing). Only `buildings` and
`dense.buildings` / `dense.first` are written; every other number stays and is checked.

    python3 tools/geo/scripts/world_v2_reference.py [--check]
"""
from __future__ import annotations

import json
import sys
from pathlib import Path

ROOT = Path(__file__).resolve().parents[3]
sys.path.insert(0, str(ROOT / "tools" / "geo"))

from chennai_geo import codec_v2  # noqa: E402
from chennai_geo.station_sites import clear_station_sites, station_points  # noqa: E402

FIXTURE = ROOT / "tests" / "fixtures" / "world_v2_reference.json"
WORLD = ROOT / "world"


def main() -> int:
    check = "--check" in sys.argv
    index = json.loads((WORLD / "world.json").read_text(encoding="utf-8"))
    g, size = index["grid"], index["chunkSize"]

    def centre(col: int, row: int) -> tuple[float, float]:
        return (g["minX"] + (col + 0.5) * size, g["minZ"] + (row + 0.5) * size)

    def tile_json(tc: int, tr: int) -> dict:
        return json.loads((WORLD / "tiles" / f"{tc}_{tr}" / "tile.json").read_text(encoding="utf-8"))

    points = station_points(p for tc, tr, *_ in index["tiles"] for p in tile_json(tc, tr).get("pois", []))
    ref = json.loads(FIXTURE.read_text(encoding="utf-8"))
    changed = False
    for key, r in ref.items():
        tc, tr = (int(v) for v in key.split("_"))
        tj = tile_json(tc, tr)
        pack = (WORLD / "tiles" / key / tj["chunkPack"]).read_bytes()
        total, dense, dropped = 0, None, []
        for c, row, off, n, _ring in tj["chunks"]:
            if n == 0:
                continue
            chunk = codec_v2.decode_chunk(pack[off : off + n], centre)
            kept = clear_station_sites(chunk.buildings, points)
            total += len(kept)
            ids = {b.id for b in kept}
            dropped += [(c, row, b.id) for b in chunk.buildings if b.id not in ids]
            if [c, row] == r["dense"]["cell"]:
                dense = kept
        assert dense is not None, key
        print(f"{key}: buildings {r['buildings']} -> {total}, densest {r['dense']['buildings']} -> {len(dense)}, "
              f"cleared for police stations (col, row, id): {dropped}")
        first = dense[0]
        if total != r["buildings"] or len(dense) != r["dense"]["buildings"] or first.id != r["dense"]["first"]["id"]:
            changed = True
            r["buildings"] = total
            r["dense"]["buildings"] = len(dense)
            r["dense"]["first"].update(id=first.id, height=first.height, floors=first.floors, kind=first.kind,
                                       heightFrom=first.height_from, n=len(first.outline), p0=list(first.outline[0]),
                                       holes=len(first.holes), roof=first.roof_shape, use=first.use, minHeight=first.min_height)
    if changed and not check:
        FIXTURE.write_text(json.dumps(ref, indent=1, ensure_ascii=False), encoding="utf-8", newline="\n")
        print("fixture written")
    return 1 if changed and check else 0


if __name__ == "__main__":
    sys.exit(main())
