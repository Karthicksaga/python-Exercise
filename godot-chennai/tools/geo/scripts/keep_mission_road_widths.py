#!/usr/bin/env python3
"""Keep the original width of roads other baked data depends on (after fix_road_overlaps.py).

Two kinds: roads that carry baked mission spots, and raised roads (flyover decks, ramps, embankments,
underpasses: a deck entry in `infra.bin` or a layer other than 0), whose deck heights and deck kerbs were
built at the old width (owner, 28 Nov 2026: the car got stuck at a flyover landing).

The mission content (`src/missions/content/*.json`) was baked with kerbs and waiting spots placed
against the road widths of the time; a road narrowed by `fix_road_overlaps.py` moves its kerb and
the baked spots no longer stand on it (tests `test_content_on_map`, `test_stage_spread`). This gives
every narrowed road that passes within MARGIN metres of a mission point its original width back.

    cd tools/geo && python scripts/keep_mission_road_widths.py --before <old world folder> [--write]

`--before` is the world as it was before the fix (e.g. `git archive <commit> godot-chennai/world`).
"""
from __future__ import annotations

import argparse
import json
import sys
from pathlib import Path

import numpy as np
import shapely

sys.path.insert(0, str(Path(__file__).resolve().parents[1]))
from chennai_geo import codec_v2  # noqa: E402
from chennai_geo.infra import decode_infra  # noqa: E402

MARGIN = 6.0
CONTENT = ["content.json", "missions_v2.json", "world_missions.json", "anchors.json"]


def mission_points(content_dir: Path) -> list[tuple[float, float]]:
    pts: list[tuple[float, float]] = []

    def walk(o: object) -> None:
        if isinstance(o, dict):
            x, z = o.get("x"), o.get("z")
            if isinstance(x, (int, float)) and isinstance(z, (int, float)):
                pts.append((float(x), float(z)))
            for v in o.values():
                walk(v)
        elif isinstance(o, list):
            for v in o:
                walk(v)

    for name in CONTENT:
        p = content_dir / name
        if p.exists():
            walk(json.loads(p.read_text(encoding="utf-8")))
    return pts


def roads_of(world: Path):  # type: ignore[no-untyped-def]
    wj = json.loads((world / "world.json").read_text(encoding="utf-8"))
    out = {}
    for t in [(int(a[0]), int(a[1])) for a in wj["tiles"]]:
        d = world / "tiles" / f"{t[0]}_{t[1]}"
        tj = json.loads((d / "tile.json").read_text(encoding="utf-8"))
        names = [str(x) for x in tj.get("roadNames", [])]
        out[t] = (d / tj.get("roads", "roads.bin"), names, codec_v2.decode_roads((d / tj.get("roads", "roads.bin")).read_bytes(), names))
    return out


def main() -> int:
    here = Path(__file__).resolve().parents[1]
    ap = argparse.ArgumentParser()
    ap.add_argument("--world", type=Path, default=here.parents[1] / "world")
    ap.add_argument("--before", type=Path, required=True)
    ap.add_argument("--content", type=Path, default=here.parents[1] / "src" / "missions" / "content")
    ap.add_argument("--write", action="store_true")
    a = ap.parse_args()
    pts = shapely.points(np.array(mission_points(a.content)))
    tree = shapely.STRtree(pts)
    before = {}
    for _t, (_p, _n, pieces) in roads_of(a.before).items():
        for pc in pieces:
            before[(pc.road.id, pc.piece)] = pc.road.width
    after = roads_of(a.world)
    restore_ids: set[int] = set()
    raised = 0
    wj = json.loads((a.world / "world.json").read_text(encoding="utf-8"))
    for t, (path, _n, pieces) in after.items():
        d = path.parent
        tj = json.loads((d / "tile.json").read_text(encoding="utf-8"))
        infra_name = tj.get("infra", "infra.bin")
        deck_pieces: set[int] = set()
        if (d / infra_name).exists():
            deck_pieces = {i for i, _h in decode_infra((d / infra_name).read_bytes()).decks}
        for i, pc in enumerate(pieces):
            if i in deck_pieces or pc.road.layer != 0 or pc.road.bridge or pc.road.tunnel:
                old = before.get((pc.road.id, pc.piece))
                if old is not None and abs(old - pc.road.width) >= 0.01 and pc.road.id not in restore_ids:
                    restore_ids.add(pc.road.id)
                    raised += 1
    del wj
    for _t, (_p, _n, pieces) in after.items():
        for pc in pieces:
            old = before.get((pc.road.id, pc.piece))
            if old is None or abs(old - pc.road.width) < 0.01 or len(pc.road.points) < 2:
                continue
            line = shapely.LineString(pc.road.points)
            if len(tree.query(line, predicate="dwithin", distance=old / 2 + MARGIN)):
                restore_ids.add(pc.road.id)
    changed = 0
    for t, (path, names, pieces) in after.items():
        dirty = False
        for pc in pieces:
            if pc.road.id in restore_ids:
                old = before.get((pc.road.id, pc.piece))
                if old is not None and abs(old - pc.road.width) >= 0.01:
                    pc.road.width = old
                    changed += 1
                    dirty = True
        if dirty and a.write:
            table = codec_v2.StringTable()
            for n in names:
                table.ref(n)
            data = codec_v2.encode_roads(t, pieces, table)
            if table.items != names:
                raise SystemExit(f"tile {t}: the road name table would change")
            path.write_bytes(data)
    print(f"{raised} raised roads and {len(restore_ids) - raised} roads near {len(pts)} mission points get their width back ({changed} pieces)"
          + ("" if a.write else "; dry run"))
    return 0


if __name__ == "__main__":
    sys.exit(main())
