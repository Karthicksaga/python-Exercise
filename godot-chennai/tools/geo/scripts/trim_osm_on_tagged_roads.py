#!/usr/bin/env python3
"""OSM buildings standing in a road whose width is tagged: cut back to the kerb in `fusion.bin`
(format 2.4 `TRIM`, decision G-770; rules in `chennai_geo/fusion_trim.py`, docs/fusion.md §3a).

On the built `world/` in place. `chunks.bin` is never touched; every tile's `fusion.bin` is decoded,
checked to re-encode byte for byte, given its `TRIM` section (minor 4) and written back. Every OSM
building on a tagged-width road is listed, trimmed or not, for a later fix of the OSM data itself.

    cd tools/geo && python scripts/trim_osm_on_tagged_roads.py            # dry run: numbers and the log only
    cd tools/geo && python scripts/trim_osm_on_tagged_roads.py --write    # rewrite fusion.bin and world.json

`cli fuse` computes the same section (`fusion_world.run`), so a rebuild keeps it. Undo with
`git checkout -- world/`.
"""
from __future__ import annotations

import argparse
import csv
import json
import sys
import time
from collections import Counter
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parents[1]))
from chennai_geo import codec_v2, fusion_codec  # noqa: E402
from chennai_geo.fusion_trim import (  # noqa: E402
    OsmFootprint, TaggedRoad, TrimLog, is_tagged_ground_carriageway, osm_way_url, trim_buildings,
)
from chennai_geo.projection import GeoProjection, LatLng  # noqa: E402
from chennai_geo.regions import TILE_CHUNKS, Grid  # noqa: E402


def load(world: Path) -> tuple[dict, Grid, GeoProjection, list[OsmFootprint], list[TaggedRoad]]:
    wj = json.loads((world / "world.json").read_text(encoding="utf-8"))
    g = wj["grid"]
    grid = Grid(float(g["minX"]), float(g["minZ"]), int(g["cols"]), int(g["rows"]))
    proj = GeoProjection(LatLng(float(wj["origin"]["lat"]), float(wj["origin"]["lng"])))
    detail_file = str(wj.get("detail", {}).get("file", "")) if "detail" in wj else ""
    buildings: list[OsmFootprint] = []
    roads: list[TaggedRoad] = []
    for tc, tr in [(int(t[0]), int(t[1])) for t in wj["tiles"]]:
        d = world / "tiles" / f"{tc}_{tr}"
        tj = json.loads((d / "tile.json").read_text(encoding="utf-8"))
        hosts: set[int] = set()
        if detail_file and (d / detail_file).exists():
            from chennai_geo import detail as detail_mod  # noqa: PLC0415

            for bd in detail_mod.decode_detail((d / detail_file).read_bytes()).buildings:
                if bd.flags & detail_mod.F_PARTS_HOST:
                    hosts.add(bd.id)
        pack = (d / tj.get("chunkPack", "chunks.bin")).read_bytes()
        for col, row, off, length, _ring in tj["chunks"]:
            if not length:
                continue
            for b in codec_v2.decode_chunk(pack[off:off + length], grid.centre).buildings:
                buildings.append(OsmFootprint(b.id, col, row, list(b.outline), [list(h) for h in b.holes], b.min_height, b.id in hosts))
        for rp in codec_v2.decode_roads((d / tj.get("roads", "roads.bin")).read_bytes(), [str(x) for x in tj.get("roadNames", [])]):
            rd = rp.road
            if is_tagged_ground_carriageway(rd.kind, rd.width_from, rd.tunnel, rd.bridge, rd.layer, len(rd.points)):
                roads.append(TaggedRoad(rd.id, rd.name or "", rd.highway or rd.kind, rd.width, rd.width_from, list(rd.points)))
    return wj, grid, proj, buildings, roads


def write_log(rows: list[TrimLog], proj: GeoProjection, out_md: Path, totals: dict[str, int | float]) -> None:
    """The list for a later OSM fix: every OSM building found on a tagged-width road (markdown + CSV)."""
    out_md.parent.mkdir(parents=True, exist_ok=True)
    csv_path = out_md.with_suffix(".csv")
    rows = sorted(rows, key=lambda r: (-r.reach, -r.area_before))
    with csv_path.open("w", newline="", encoding="utf-8") as f:
        w = csv.writer(f)
        w.writerow(["building_id", "osm", "action", "reach_m", "area_before_m2", "area_after_m2", "pieces", "road_id", "road", "highway",
                    "road_width_m", "width_from", "x", "z", "lat", "lng", "col", "row"])
        for r in rows:
            ll = proj.to_latlng(r.x, r.z)
            w.writerow([r.building_id, osm_way_url(r.building_id), r.action, f"{r.reach:.2f}", f"{r.area_before:.1f}", f"{r.area_after:.1f}", r.pieces,
                        r.road_id, r.road_name, r.highway, f"{r.road_width:.1f}", r.width_from, r.x, r.z, f"{ll.lat:.6f}", f"{ll.lng:.6f}", r.col, r.row])
    actions = Counter(r.action for r in rows)
    lines = ["# OSM buildings in roads whose width is tagged (to fix in OpenStreetMap)", "",
             f"Made by `tools/geo/scripts/trim_osm_on_tagged_roads.py` on {time.strftime('%Y-%m-%d')} (decision G-770). "
             "An OSM building that reaches more than 0.5 m inside the edge of a carriageway whose width is tagged in OSM "
             "(`width` or `lanes`) is cut back to 0.25 m behind the kerb in `fusion.bin` (`TRIM`); `chunks.bin` is unchanged. "
             "The road's tagged width is taken as right, so each row is an OSM building outline (or a road width tag) "
             "to check against imagery and fix in OpenStreetMap. Full list with coordinates: the `.csv` beside this file.", "",
             "| What | Buildings |", "|---|---|"]
    for k, v in totals.items():
        lines.append(f"| {k} | {v:,} |" if isinstance(v, int) else f"| {k} | {v:,.0f} |")
    lines += ["", "| Action | Buildings |", "|---|---|"] + [f"| {k} | {v:,} |" for k, v in actions.most_common()]
    lines += ["", "## The deepest 100", "", "| # | OSM | Action | Reach into the road | Area before → after m² | Road | Width (from) | x, z | lat, lng |",
              "|---|---|---|---|---|---|---|---|---|"]
    for n, r in enumerate(rows[:100], 1):
        ll = proj.to_latlng(r.x, r.z)
        lines.append(f"| {n} | [{r.building_id}]({osm_way_url(r.building_id)}) | {r.action} | {r.reach:.1f} m | {r.area_before:.0f} → {r.area_after:.0f} | "
                     f"{r.road_name or r.highway} | {r.road_width:.1f} m ({r.width_from}) | {r.x:.0f}, {r.z:.0f} | {ll.lat:.5f}, {ll.lng:.5f} |")
    out_md.write_text("\n".join(lines) + "\n", encoding="utf-8")


def main() -> int:
    here = Path(__file__).resolve().parents[1]
    ap = argparse.ArgumentParser()
    ap.add_argument("--world", type=Path, default=here.parents[1] / "world")
    ap.add_argument("--log", type=Path, default=here.parents[1] / "reports" / "osm_buildings_on_tagged_roads.md")
    ap.add_argument("--write", action="store_true")
    a = ap.parse_args()
    t0 = time.time()
    wj, grid, proj, buildings, roads = load(a.world)
    print(f"loaded {len(buildings):,} OSM buildings, {len(roads):,} tagged-width ground carriageway pieces in {time.time() - t0:.0f} s", flush=True)
    trims, log = trim_buildings(buildings, roads)
    actions = Counter(r.action for r in log)
    before = sum(r.area_before for r in log if r.action == "trimmed")
    after = sum(r.area_after for r in log if r.action == "trimmed")
    print(f"on tagged-width roads: {len(log):,} OSM buildings; {dict(actions)}; pieces {sum(len(t.pieces) for t in trims):,}; "
          f"area of the trimmed {before:,.0f} -> {after:,.0f} m2 in {time.time() - t0:.0f} s", flush=True)
    totals: dict[str, int | float] = {"OSM buildings in the world": len(buildings), "Tagged-width ground carriageway pieces": len(roads),
                                      "OSM buildings reaching more than 0.5 m into one": len(log), "Trimmed": actions["trimmed"],
                                      "Pieces stored": sum(len(t.pieces) for t in trims), "Footprint area of the trimmed before, m²": before,
                                      "... after, m²": after}
    write_log(log, proj, a.log, totals)
    print(f"wrote {a.log} and its .csv", flush=True)
    by_tile: dict[tuple[int, int], list[fusion_codec.OsmTrim]] = {}
    for t in trims:
        by_tile.setdefault((t.col // TILE_CHUNKS, t.row // TILE_CHUNKS), []).append(t)
    fusion_file = wj.get("fusion", {}).get("file", "fusion.bin")
    out: dict[tuple[int, int], bytes] = {}
    for tc, tr in [(int(t[0]), int(t[1])) for t in wj["tiles"]]:
        p = a.world / "tiles" / f"{tc}_{tr}" / fusion_file
        raw = p.read_bytes() if p.exists() else b""
        ft = fusion_codec.decode(raw, grid.centre) if raw else fusion_codec.FusionTile((tc, tr))
        if raw and fusion_codec.encode(ft, grid.centre, as_stored=True) != raw:
            raise SystemExit(f"tile {tc}_{tr}: {fusion_file} does not re-encode byte for byte; nothing written")
        ft.minor = fusion_codec.MINOR
        ft.trims = by_tile.pop((tc, tr), [])
        blob = fusion_codec.encode(ft, grid.centre, as_stored=True)
        back = fusion_codec.decode(blob, grid.centre)
        if len(back.trims) != len(ft.trims) or sum(len(c.buildings) for c in back.chunks) != sum(len(c.buildings) for c in ft.chunks):
            raise SystemExit(f"tile {tc}_{tr}: the new file does not read back; nothing written")
        out[(tc, tr)] = blob
    if by_tile:
        raise SystemExit(f"trims for tiles not in world.json: {sorted(by_tile)}")
    print(f"encoded {len(out)} tiles: {sum(len(b) for b in out.values()) / 1e6:.2f} MB in all in {time.time() - t0:.0f} s", flush=True)
    if not a.write:
        print("dry run: nothing written (add --write)")
        return 0
    for (tc, tr), blob in out.items():
        (a.world / "tiles" / f"{tc}_{tr}" / fusion_file).write_bytes(blob)
    wj["minor"] = max(int(wj.get("minor", 0)), fusion_codec.MINOR)
    wj["fusion"]["note"] = ("format 2.4: buildings added from Overture, Google Open Buildings and Microsoft ML footprints where OSM has none, "
                            "heights they give OSM buildings, and OSM buildings cut back to tagged-width roads (TRIM); world-format.md 3.9")
    wj["fusion"]["trims"] = len(trims)
    (a.world / "world.json").write_text(json.dumps(wj, separators=(",", ":"), ensure_ascii=False), encoding="utf-8")
    print(f"wrote {fusion_file} for {len(out)} tiles and world.json (minor {wj['minor']}) in {time.time() - t0:.0f} s")
    return 0


if __name__ == "__main__":
    sys.exit(main())
