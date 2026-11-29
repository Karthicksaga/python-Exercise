#!/usr/bin/env python3
"""Road-overlap audit (owner, 28 Nov 2026: "some buildings stand in the road itself").

Measures, for every building in the built world (`world/`), the share of its footprint that lies on
a carriageway (road centre line buffered by half its width, tunnels left out, as the fusion masks).
Splits the result by where the building came from (OSM, or added from Overture / Google / Microsoft
by the fusion step) and by whether the road's width was tagged or guessed from its class, and lists
the worst cases with their local coordinates and latitude/longitude.

    cd tools/geo && python scripts/road_overlap_audit.py [--world ../../world] [--out ../../reports/road_overlap.md]

Pure measurement: it changes nothing. Shares can be slightly high at junctions, where two road
buffers overlap and both count (capped at 100 %).
"""
from __future__ import annotations

import argparse
import json
import sys
import time
from collections import Counter
from pathlib import Path

import numpy as np
import shapely

sys.path.insert(0, str(Path(__file__).resolve().parents[1]))
from chennai_geo import codec_v2  # noqa: E402
from chennai_geo.fusion_codec import decode as decode_fusion  # noqa: E402
from chennai_geo.fusion_multi import FUSION_SOURCES  # noqa: E402
from chennai_geo.fusion_world import CARRIAGEWAY_KINDS  # noqa: E402
from chennai_geo.regions import Grid  # noqa: E402
from chennai_geo.projection import GeoProjection, LatLng  # noqa: E402

BINS = [0.0, 0.02, 0.10, 0.30, 0.60, 1.01]
BIN_NAMES = ["none", "under 2 %", "2-10 %", "10-30 %", "30-60 %", "over 60 %"]


def load(world: Path):  # type: ignore[no-untyped-def]
    wj = json.loads((world / "world.json").read_text(encoding="utf-8"))
    g = wj["grid"]
    grid = Grid(float(g["minX"]), float(g["minZ"]), int(g["cols"]), int(g["rows"]))
    proj = GeoProjection(LatLng(float(wj["origin"]["lat"]), float(wj["origin"]["lng"])))
    geoms, src, roads, guessed, names = [], [], [], [], []
    fusion_file = wj.get("fusion", {}).get("file", "")
    for tc, tr in [(int(t[0]), int(t[1])) for t in wj["tiles"]]:
        d = world / "tiles" / f"{tc}_{tr}"
        tj = json.loads((d / "tile.json").read_text(encoding="utf-8"))
        pack = (d / tj.get("chunkPack", "chunks.bin")).read_bytes()
        for _col, _row, off, length, _ring in tj["chunks"]:
            if not length:
                continue
            for b in codec_v2.decode_chunk(pack[off:off + length], grid.centre).buildings:
                p = shapely.Polygon(b.outline, b.holes or None)
                geoms.append(p if p.is_valid else shapely.make_valid(p))
                src.append("osm")
        if fusion_file and (d / fusion_file).exists():
            ft = decode_fusion((d / fusion_file).read_bytes(), grid.centre)
            for ch in ft.chunks:
                for fb in ch.buildings:
                    if len(fb.outline) < 3:
                        continue
                    p = shapely.Polygon(fb.outline)
                    geoms.append(p if p.is_valid else shapely.make_valid(p))
                    src.append(FUSION_SOURCES[fb.source] if fb.source < len(FUSION_SOURCES) else str(fb.source))
        for rp in codec_v2.decode_roads((d / tj.get("roads", "roads.bin")).read_bytes(), [str(x) for x in tj.get("roadNames", [])]):
            rd = rp.road
            if rd.kind in CARRIAGEWAY_KINDS and not rd.tunnel and len(rd.points) >= 2:
                roads.append(shapely.buffer(shapely.LineString(rd.points), rd.width / 2, cap_style="flat"))
                guessed.append(rd.width_from == "class")
                names.append(rd.name or rd.highway or rd.kind)
    return proj, np.array(geoms, dtype=object), np.array(src), np.array(roads, dtype=object), np.array(guessed), names


def main() -> int:
    here = Path(__file__).resolve().parents[1]
    ap = argparse.ArgumentParser()
    ap.add_argument("--world", type=Path, default=here.parents[1] / "world")
    ap.add_argument("--out", type=Path, default=here.parents[1] / "reports" / "road_overlap.md")
    ap.add_argument("--worst", type=int, default=200)
    a = ap.parse_args()
    t0 = time.time()
    proj, geoms, src, roads, guessed, names = load(a.world)
    print(f"loaded {len(geoms)} buildings, {len(roads)} carriageways in {time.time() - t0:.0f} s", flush=True)
    tree = shapely.STRtree(roads)
    bi, ri = tree.query(geoms, predicate="intersects")
    inter = shapely.area(shapely.intersection(geoms[bi], roads[ri]))
    area = shapely.area(geoms)
    on = np.zeros(len(geoms))
    np.add.at(on, bi, inter)
    share = np.minimum(1.0, on / np.maximum(area, 1e-6))
    # The road that covers most of each building, and whether its width was guessed.
    best_road = np.full(len(geoms), -1)
    best_area = np.zeros(len(geoms))
    for k in range(len(bi)):
        if inter[k] > best_area[bi[k]]:
            best_area[bi[k]] = inter[k]
            best_road[bi[k]] = ri[k]
    print(f"measured in {time.time() - t0:.0f} s", flush=True)

    lines = ["# Buildings standing on roads: audit", "",
             f"Run {time.strftime('%Y-%m-%d')} on `world/` ({len(geoms):,} buildings, {len(roads):,} carriageways). "
             "Share = part of a building's footprint on a carriageway (road centre line buffered by half its "
             "width). Measurement only; nothing was changed. Made by `tools/geo/scripts/road_overlap_audit.py`.", "",
             "## By source", "", "| Source | Buildings | " + " | ".join(BIN_NAMES[1:]) + " | 10 % or more |",
             "|---|---|" + "---|" * (len(BIN_NAMES) - 1) + "---|"]
    for s in ["osm"] + [x for x in FUSION_SOURCES if x != "osm"]:
        m = src == s
        if not m.any():
            continue
        sh = share[m]
        counts = [int(((sh > BINS[i]) & (sh <= BINS[i + 1])).sum()) for i in range(len(BINS) - 1)]
        lines.append(f"| {s} | {int(m.sum()):,} | " + " | ".join(f"{c:,}" for c in counts) + f" | **{int((sh >= 0.10).sum()):,}** |")
    lines += ["", "## Is the road's width guessed?", "",
              "For buildings with 10 % or more on a road: the road covering most of it had its width tagged in "
              "OSM, or guessed from its class (a guessed width that is too wide puts the road under correct buildings).", "",
              "| Source | Width tagged | Width guessed |", "|---|---|---|"]
    bad = share >= 0.10
    for s in ["osm", "added"]:
        m = bad & ((src == "osm") if s == "osm" else (src != "osm")) & (best_road >= 0)
        g = guessed[best_road[m]]
        lines.append(f"| {s} | {int((~g).sum()):,} | {int(g.sum()):,} |")
    order = np.argsort(-share * (area > 20))
    lines += ["", f"## The worst {a.worst}", "", "| # | Source | On road | Area m² | Road | Width | x, z | lat, lng |", "|---|---|---|---|---|---|---|---|"]
    for n, i in enumerate(order[: a.worst], 1):
        c = geoms[i].representative_point()
        ll = proj.to_latlng(c.x, c.y) if hasattr(proj, "to_latlng") else None
        latlng = f"{ll.lat:.5f}, {ll.lng:.5f}" if ll is not None else ""
        r = best_road[i]
        lines.append(f"| {n} | {src[i]} | {share[i] * 100:.0f} % | {area[i]:.0f} | {names[r] if r >= 0 else ''} | "
                     f"{'guessed' if r >= 0 and guessed[r] else 'tagged'} | {c.x:.0f}, {c.y:.0f} | {latlng} |")
    a.out.parent.mkdir(parents=True, exist_ok=True)
    a.out.write_text("\n".join(lines) + "\n", encoding="utf-8")
    json_out = a.out.with_suffix(".json")
    json_out.write_text(json.dumps({
        "buildings": int(len(geoms)),
        "on_road_10pct": {s: int(((src == s) & bad).sum()) for s in sorted(set(src.tolist()))},
        "worst": [{"source": str(src[i]), "share": round(float(share[i]), 3), "x": round(geoms[i].representative_point().x, 1),
                   "z": round(geoms[i].representative_point().y, 1)} for i in order[: a.worst]],
    }, indent=1), encoding="utf-8")
    print(f"wrote {a.out} and {json_out} in {time.time() - t0:.0f} s")
    return 0


if __name__ == "__main__":
    sys.exit(main())
