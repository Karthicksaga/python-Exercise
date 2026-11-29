"""OSM buildings cut back to the edge of a road whose width is tagged (G-770, format 2.4 `TRIM`).

Approved fix 3A (owner, 29 Nov 2026, "Madras 24/7" proposal §map): where a road's width is tagged in
OSM (`width`, or `lanes`) the road is right and an OSM building drawn into it is wrong, so the
building is cut back to the kerb; a road whose width is only guessed from its class is narrowed
instead (`scripts/fix_road_overlaps.py`). OSM buildings live in `chunks.bin`, which is never
rewritten after the build (docs/fusion.md §3): the cut outline is stored in `fusion.bin` and the game
applies it when it reads the chunk (`FusionTile.apply`). Every cut is also listed for a later fix of
the OSM data itself (`write_log`).

The geometry is the data twin of the game's clear-way rule (G-700, `Clearway`): a footprint that
reaches more than `TOLERANCE` inside a carriageway's edge is cut `SETBACK` behind the edge; pieces
smaller than `MIN_PIECE` or thinner than `MIN_THICK` are not kept. Same constants, so the game finds
nothing more to cut on these roads. Left alone (and logged): buildings whose underside clears a
person (`min_height` >= `HEADROOM`, an arcade over the road), roads on a bridge, in a tunnel or on
another level (`layer` != 0: their height is not the ground's), the outlines of `building:part`s
(drawn from detail.bin instead), and buildings with nothing left off the road (never deleted).
"""
from __future__ import annotations

import math
from dataclasses import dataclass, field

import numpy as np
import shapely

from .fusion_codec import OsmTrim, TrimPiece
from .geometry import Point, signed_area

# Clearway.ROAD_TOLERANCE, ROAD_SETBACK, MIN_PIECE, MIN_THICK, HEADROOM, and the narrowest `hard`
# half-width (src/game_engine/city/clearway.gd); keep them equal.
TOLERANCE = 0.5
SETBACK = 0.25
MIN_PIECE = 12.0
MIN_THICK = 1.2
HEADROOM = 4.5
MIN_HARD = 0.9
# Outlines are simplified by this much after the cut (as fusion outlines, 10 cm), metres.
SIMPLIFY = 0.1
MAX_POINTS = 255
# Carriageway kinds (fusion_world.CARRIAGEWAY_KINDS; repeated here to avoid an import cycle).
CARRIAGEWAY = {"primary", "secondary", "tertiary", "residential", "service", "motorway", "raceway"}


@dataclass
class TaggedRoad:
    id: int
    name: str
    highway: str
    width: float
    width_from: str
    points: list[Point]


@dataclass
class OsmFootprint:
    id: int
    col: int
    row: int
    outline: list[Point]
    holes: list[list[Point]] = field(default_factory=list)
    min_height: float = 0.0
    parts_host: bool = False


@dataclass
class TrimLog:
    """One OSM building on a tagged-width road: what was done and why (a row of the report)."""
    building_id: int
    col: int
    row: int
    action: str  # "trimmed" | "kept: nothing off the road" | "kept: arcade" | "kept: parts"
    area_before: float
    area_after: float
    pieces: int
    reach: float  # deepest reach inside the carriageway's edge, metres (half width = on the centre line)
    road_id: int
    road_name: str
    highway: str
    road_width: float
    width_from: str
    x: float
    z: float


def is_tagged_ground_carriageway(kind: str, width_from: str, tunnel: bool, bridge: bool, layer: int, n_points: int) -> bool:
    return kind in CARRIAGEWAY and width_from != "class" and not tunnel and not bridge and layer == 0 and n_points >= 2


def _clean_ring(coords: list[tuple[float, float]], ccw: bool) -> list[Point] | None:
    pts: list[Point] = []
    for x, z in coords[:-1] if coords and coords[0] == coords[-1] else coords:
        p = (round(x, 2), round(z, 2))
        if not pts or pts[-1] != p:
            pts.append(p)
    if len(pts) > 1 and pts[0] == pts[-1]:
        pts.pop()
    if len(pts) < 3 or len(pts) > MAX_POINTS:
        return None
    if (signed_area(pts) > 0) != ccw:
        pts.reverse()
    return pts


def _pieces(left: shapely.Geometry) -> list[shapely.Polygon]:
    if left.is_empty:
        return []
    if left.geom_type == "Polygon":
        return [left]
    return [g for g in getattr(left, "geoms", []) if g.geom_type == "Polygon"]


def _as_trim_pieces(polys: list[shapely.Polygon]) -> list[TrimPiece]:
    out: list[TrimPiece] = []
    for p in sorted(polys, key=lambda g: -g.area):
        if p.area < MIN_PIECE or 2.0 * p.area / max(p.length, 1e-3) < MIN_THICK:
            continue
        s = shapely.simplify(p, SIMPLIFY, preserve_topology=True)
        tol = SIMPLIFY
        while len(s.exterior.coords) > MAX_POINTS + 1:
            tol *= 2
            s = shapely.simplify(p, tol, preserve_topology=True)
        ring = _clean_ring(list(s.exterior.coords), True)
        if ring is None:
            continue
        holes = [h for h in (_clean_ring(list(i.coords), False) for i in s.interiors) if h is not None]
        out.append(TrimPiece(ring, holes))
    return out[:255]


def trim_buildings(buildings: list[OsmFootprint], roads: list[TaggedRoad]) -> tuple[list[OsmTrim], list[TrimLog]]:
    """The trims of every OSM building reaching more than TOLERANCE into a tagged-width carriageway,
    and one log row for each such building (trimmed or kept and why)."""
    if not buildings or not roads:
        return [], []
    hard = np.array([shapely.buffer(shapely.LineString(r.points), max(MIN_HARD, r.width / 2 - TOLERANCE), cap_style="flat") for r in roads], dtype=object)
    clear = np.array([shapely.buffer(shapely.LineString(r.points), r.width / 2 + SETBACK, cap_style="flat") for r in roads], dtype=object)
    lines = [shapely.LineString(r.points) for r in roads]
    polys = []
    for b in buildings:
        p = shapely.Polygon(b.outline, b.holes or None)
        polys.append(p if p.is_valid else shapely.make_valid(p))
    geoms = np.array(polys, dtype=object)
    bi, ri = shapely.STRtree(hard).query(geoms, predicate="intersects")
    hits: dict[int, list[int]] = {}
    for b, r in zip(bi.tolist(), ri.tolist()):
        hits.setdefault(b, []).append(r)
    clear_tree = shapely.STRtree(clear)
    trims: list[OsmTrim] = []
    log: list[TrimLog] = []
    for i in sorted(hits):
        b = buildings[i]
        g = geoms[i]
        # The road it reaches deepest into names the row.
        best_r, best_reach = -1, -math.inf
        for r in hits[i]:
            reach = roads[r].width / 2 - float(shapely.distance(lines[r], g))
            if reach > best_reach:
                best_r, best_reach = r, reach
        rd = roads[best_r]
        c = g.representative_point()
        row = TrimLog(b.id, b.col, b.row, "", float(g.area), float(g.area), 1, round(best_reach, 2), rd.id, rd.name, rd.highway,
                      rd.width, rd.width_from, round(c.x, 1), round(c.y, 1))
        if b.parts_host:
            row.action = "kept: drawn as building:parts"
        elif b.min_height >= HEADROOM:
            row.action = "kept: arcade over the road"
        else:
            # Every tagged carriageway whose cut band reaches the footprint (Clearway's cutters).
            near = clear_tree.query(g, predicate="intersects")
            left = shapely.difference(g, shapely.union_all(clear[near]))
            pieces = _as_trim_pieces(_pieces(left))
            if not pieces:
                row.action = "kept: nothing off the road"
            else:
                row.action = "trimmed"
                row.pieces = len(pieces)
                row.area_after = float(sum(abs(signed_area(p.outline)) - sum(abs(signed_area(h)) for h in p.holes) for p in pieces))
                trims.append(OsmTrim(b.id, b.col, b.row, pieces))
        log.append(row)
    return trims, log


def osm_way_url(building_id: int) -> str:
    """The OSM object behind a chunks.bin building id (world-format.md §4)."""
    if building_id & 0x80000000:
        return f"https://www.openstreetmap.org/relation/{(building_id & 0x7FFFFFFF) >> 3}"
    return f"https://www.openstreetmap.org/way/{building_id}"
