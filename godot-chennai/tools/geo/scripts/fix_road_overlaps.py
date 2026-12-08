#!/usr/bin/env python3
"""Fix buildings standing on roads in the built world (owner's approval B1, 28 Nov 2026).

The audit (`road_overlap_audit.py`) found that almost every building on a road sits on a road whose
width was *guessed* from its class (`width_from == "class"`), not tagged: the guess is wider than the
real street, so the road spreads under correct buildings. This tool, on `world/` in place:

1. **Narrows guessed roads to the gap between real buildings.** For each road with a guessed width,
   points every 4 m along it measure the distance to the nearest OSM building; the room there is that
   distance minus a 1 m footpath. The road's half-width becomes the 30th percentile of the room along
   it (so a few misplaced buildings do not shrink a whole road), never wider than before and never
   narrower than its class allows (motorway to primary 7 m, secondary and tertiary 6 m, lanes and residential streets 3.5 m).
   Tagged widths are never changed. Every piece of one road gets the same width.
2. **Removes added buildings still on a road.** Footprints added from Overture, Google or Microsoft
   (never OSM) that still have 10 % or more of their area on a carriageway are dropped from
   `fusion.bin`, as the fusion rules would have done with an area test instead of a centre test.

    cd tools/geo && python scripts/fix_road_overlaps.py            # dry run: numbers only
    cd tools/geo && python scripts/fix_road_overlaps.py --write    # rewrite roads.bin and fusion.bin

The files round-trip byte for byte before any change (checked first; the tool stops if not).
Undo with `git checkout -- world/tiles`.
"""
from __future__ import annotations

import argparse
import json
import sys
import time
from collections import defaultdict
from pathlib import Path

import numpy as np
import shapely

sys.path.insert(0, str(Path(__file__).resolve().parents[1]))
from chennai_geo import codec_v2  # noqa: E402
from chennai_geo.fusion_codec import decode as decode_fusion, encode as encode_fusion  # noqa: E402
from chennai_geo.fusion_world import CARRIAGEWAY_KINDS  # noqa: E402
from chennai_geo.regions import Grid  # noqa: E402
from chennai_geo.geometry import signed_area  # noqa: E402
from chennai_geo import fusion_codec  # noqa: E402

# Re-encoding must not turn stored polygons into boxes: the codec's `box_of` re-detects boxes from the
# (already quantised) outline. Keep a box only where the file had one.
_orig_box_of = fusion_codec.box_of


def _box_as_stored(b):  # type: ignore[no-untyped-def]
    return _orig_box_of(b) if b.rect is not None else None


fusion_codec.box_of = _box_as_stored

SAMPLE_STEP = 4.0
FOOTPATH = 1.0
PERCENTILE = 30
DROP_SHARE = 0.10
## 10 % to under half on a road: cut back to the road's edge; half or more: dropped (a bad footprint).
TRIM_UNDER = 0.5
MIN_AREA = 12.0
MAX_POINTS = 24


def _trim(b, poly, roads) -> bool:  # type: ignore[no-untyped-def]
    """Cuts an added footprint back to the kerb; False when what is left is no building."""
    left = shapely.difference(poly, shapely.union_all(roads))
    if left.geom_type == "MultiPolygon":
        left = max(left.geoms, key=lambda g: g.area)
    if left.geom_type != "Polygon" or left.area < MIN_AREA:
        return False
    left = left.simplify(0.2)
    pts = [(round(x, 2), round(z, 2)) for x, z in list(left.exterior.coords)[:-1]]
    if len(pts) < 3 or len(pts) > MAX_POINTS:
        return False
    if (signed_area(pts) > 0) != (signed_area(b.outline) > 0):
        pts.reverse()
    b.outline = pts
    b.rect = None
    return True
MIN_HALF = {"motorway": 3.5, "trunk": 3.5, "primary": 3.5, "motorway_link": 3.0, "trunk_link": 3.0, "primary_link": 3.0,
            "secondary": 3.0, "tertiary": 3.0, "secondary_link": 3.0, "tertiary_link": 3.0}
DEFAULT_MIN_HALF = 1.75


def tiles_of(world: Path) -> tuple[dict, Grid, list[tuple[int, int]]]:
    wj = json.loads((world / "world.json").read_text(encoding="utf-8"))
    g = wj["grid"]
    return wj, Grid(float(g["minX"]), float(g["minZ"]), int(g["cols"]), int(g["rows"])), [(int(t[0]), int(t[1])) for t in wj["tiles"]]


def encode_roads_like(tile: tuple[int, int], pieces: list, names: list[str]) -> bytes:
    table = codec_v2.StringTable()
    for n in names:
        table.ref(n)
    out = codec_v2.encode_roads(tile, pieces, table)
    if table.items != names:
        raise SystemExit(f"tile {tile}: the road name table would change")
    return out


def main() -> int:
    here = Path(__file__).resolve().parents[1]
    ap = argparse.ArgumentParser()
    ap.add_argument("--world", type=Path, default=here.parents[1] / "world")
    ap.add_argument("--write", action="store_true")
    a = ap.parse_args()
    t0 = time.time()
    wj, grid, tiles = tiles_of(a.world)
    fusion_file = wj.get("fusion", {}).get("file", "fusion.bin")

    osm: list = []
    road_pieces: dict[tuple[int, int], list] = {}
    road_names: dict[tuple[int, int], list[str]] = {}
    fusion: dict[tuple[int, int], object] = {}
    for t in tiles:
        d = a.world / "tiles" / f"{t[0]}_{t[1]}"
        tj = json.loads((d / "tile.json").read_text(encoding="utf-8"))
        pack = (d / tj.get("chunkPack", "chunks.bin")).read_bytes()
        for _c, _r, off, length, _ring in tj["chunks"]:
            if length:
                for b in codec_v2.decode_chunk(pack[off:off + length], grid.centre).buildings:
                    p = shapely.Polygon(b.outline, b.holes or None)
                    osm.append(p if p.is_valid else shapely.make_valid(p))
        raw = (d / tj.get("roads", "roads.bin")).read_bytes()
        names = [str(x) for x in tj.get("roadNames", [])]
        pieces = codec_v2.decode_roads(raw, names)
        if encode_roads_like(t, pieces, names) != raw:
            raise SystemExit(f"tile {t}: roads.bin does not round-trip; nothing written")
        road_pieces[t], road_names[t] = pieces, names
        fp = d / fusion_file
        if fp.exists():
            fraw = fp.read_bytes()
            ft = decode_fusion(fraw, grid.centre)
            if encode_fusion(ft, grid.centre) != fraw:
                raise SystemExit(f"tile {t}: {fusion_file} does not round-trip; nothing written")
            fusion[t] = ft
    print(f"loaded and round-trip checked in {time.time() - t0:.0f} s: {len(osm)} OSM buildings", flush=True)

    # 1. Narrow guessed roads, per road id (all its pieces together).
    # The gap a road must fit in is set by every building beside it: OSM ones and the added ones (in much
    # of the city only the added footprints exist, and a road guessed too wide runs under them).
    walls = list(osm)
    for ft in fusion.values():
        for ch in ft.chunks:
            for b in ch.buildings:
                if len(b.outline) >= 3:
                    p = shapely.Polygon(b.outline)
                    walls.append(p if p.is_valid else shapely.make_valid(p))
    tree = shapely.STRtree(np.array(walls, dtype=object))
    by_id: dict[int, list] = defaultdict(list)
    for t, pieces in road_pieces.items():
        for p in pieces:
            rd = p.road
            if rd.kind in CARRIAGEWAY_KINDS and rd.width_from == "class" and not rd.tunnel and not rd.bridge and len(rd.points) >= 2:
                by_id[rd.id].append(p)
    new_half: dict[int, float] = {}
    narrowed_m = []
    for n, (rid, pieces) in enumerate(by_id.items()):
        old_half = pieces[0].road.width / 2.0
        floor = MIN_HALF.get(pieces[0].road.highway, DEFAULT_MIN_HALF)
        if old_half <= floor:
            continue
        samples = []
        for p in pieces:
            line = shapely.LineString(p.road.points)
            k = max(2, int(line.length / SAMPLE_STEP) + 1)
            samples.extend(shapely.line_interpolate_point(line, np.linspace(0.0, line.length, k)))
        pts = np.array(samples, dtype=object)
        room = np.full(len(pts), old_half)
        idx, dist = tree.query_nearest(pts, max_distance=old_half + FOOTPATH, return_distance=True, all_matches=False)
        if len(idx[0]):
            np.minimum.at(room, idx[0], dist - FOOTPATH)
        half = float(np.clip(np.percentile(room, PERCENTILE), floor, old_half))
        if half < old_half - 0.05:
            new_half[rid] = round(half, 2)
            narrowed_m.append(old_half - half)
        if n % 20000 == 0:
            print(f"  roads {n}/{len(by_id)}", flush=True)
    print(f"narrowed {len(new_half)} of {len(by_id)} guessed roads (median {np.median(narrowed_m) * 2 if narrowed_m else 0:.1f} m narrower) in {time.time() - t0:.0f} s", flush=True)
    for pieces in road_pieces.values():
        for p in pieces:
            if p.road.id in new_half and p.road.width_from == "class":
                p.road.width = new_half[p.road.id] * 2.0

    # 2. Drop added buildings still 10 % or more on a carriageway.
    carriage = []
    for pieces in road_pieces.values():
        for p in pieces:
            rd = p.road
            if rd.kind in CARRIAGEWAY_KINDS and not rd.tunnel and len(rd.points) >= 2:
                carriage.append(shapely.buffer(shapely.LineString(rd.points), rd.width / 2, cap_style="flat"))
    ctree = shapely.STRtree(np.array(carriage, dtype=object))
    carr = np.array(carriage, dtype=object)
    dropped = kept = trimmed = 0
    for t, ft in fusion.items():
        for ch in ft.chunks:
            if not ch.buildings:
                continue
            polys = np.array([shapely.Polygon(b.outline) if len(b.outline) >= 3 else shapely.Point(0, 0) for b in ch.buildings], dtype=object)
            polys = np.array([p if p.is_valid else shapely.make_valid(p) for p in polys], dtype=object)
            bi, ri = ctree.query(polys, predicate="intersects")
            on = np.zeros(len(polys))
            if len(bi):
                np.add.at(on, bi, shapely.area(shapely.intersection(polys[bi], carr[ri])))
            share = on / np.maximum(shapely.area(polys), 1e-6)
            keep = []
            for k, (b, s) in enumerate(zip(ch.buildings, share)):
                if s < DROP_SHARE:
                    keep.append(b)
                elif s < TRIM_UNDER and _trim(b, polys[k], carr[ri[bi == k]]):
                    keep.append(b)
                    trimmed += 1
            dropped += len(ch.buildings) - len(keep)
            kept += len(keep)
            ch.buildings = keep
    print(f"added buildings: trimmed to the kerb {trimmed}, dropped {dropped}, kept {kept} in {time.time() - t0:.0f} s", flush=True)

    if not a.write:
        print("dry run: nothing written (add --write)")
        return 0
    # Added ids stay contiguous: tiles by (row, col), chunks in file order, as the fusion build numbers
    # them (tools/geo test_ids_are_new_contiguous_and_in_their_own_tile). Nothing stores these ids.
    nxt = fusion_codec.FIRST_ID
    for t in sorted(fusion, key=lambda k: (k[1], k[0])):
        for ch in fusion[t].chunks:
            ch.first_id = nxt
            nxt += len(ch.buildings)
    # The counts table in world/FUSION.md is then out of date: update its "Added" columns (done for the
    # 28 Nov 2026 run; see the note under that table).
    for t in tiles:
        d = a.world / "tiles" / f"{t[0]}_{t[1]}"
        tj = json.loads((d / "tile.json").read_text(encoding="utf-8"))
        (d / tj.get("roads", "roads.bin")).write_bytes(encode_roads_like(t, road_pieces[t], road_names[t]))
        if t in fusion:
            (d / fusion_file).write_bytes(encode_fusion(fusion[t], grid.centre))
    print(f"wrote roads.bin and {fusion_file} for {len(tiles)} tiles in {time.time() - t0:.0f} s")
    return 0


if __name__ == "__main__":
    sys.exit(main())
