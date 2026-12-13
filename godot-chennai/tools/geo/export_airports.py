#!/usr/bin/env python3
"""Exports the airfields of the world to `data/airport/airports.json` (airport work, part B).

Reads `world/tiles/*/tile.json` (`aeroways`: runway, taxiway, apron, terminal, hangar, gate,
holding_position, windsock, helipad, stopway, aerodrome) and writes, per airfield (an `aerodrome`
outline): its runways as one straight centreline each (the mapped ways of a runway are merged and
a line fitted), thresholds, headings and ident numbers, taxiways, aprons, gates (with a nose-in
heading), holding points, terminals, hangars, helipads, windsocks and a control tower. The OSM
data has no tower, so one is invented beside the terminals (`"invented": true`). Elevation, runway
widths where unmapped, and the tower are estimates, not survey data.

Coordinates are world metres (+X east, -Z north); headings are degrees clockwise from north.

Usage: python3 tools/geo/export_airports.py [--world godot-chennai/world] [--out data/airport/airports.json]
"""
from __future__ import annotations

import argparse
import glob
import json
import math
from pathlib import Path
from typing import Any

GODOT = Path(__file__).resolve().parents[2]

# Generic names for the game's UI (the OSM names stay in `osm_name`), and short ids.
AIRFIELDS: dict[str, dict[str, Any]] = {
    "Chennai International Airport": {"id": "MAA", "name": "Chennai Airport", "default_width": 45.0},
    "Tambaram Air Force Station": {"id": "TBM", "name": "Tambaram Airfield", "default_width": 40.0},
    "Cholavaram Airstrip": {"id": "CHV", "name": "Cholavaram Airstrip", "default_width": 18.0},
}
DEFAULT_TAXI_WIDTH = 23.0
DENSIFY = 10.0
# The mapped ways of one runway meet within this distance, metres.
JOIN_TOLERANCE = 30.0
# Terrain is flat in the game world (no heightmap): airfields sit at the ground's level.
ELEVATION_M = 0.0

Pt = tuple[float, float]


def _r(v: float) -> float:
    return round(v + 0.0, 1)


def _pt(p: Pt) -> list[float]:
    return [_r(p[0]), _r(p[1])]


def load_aeroways(world: Path) -> list[dict[str, Any]]:
    seen: dict[int, dict[str, Any]] = {}
    for f in sorted(glob.glob(str(world / "tiles" / "*" / "tile.json"))):
        with open(f, encoding="utf-8") as fh:
            tile = json.load(fh)
        for w in tile.get("aeroways") or []:
            seen.setdefault(int(w["id"]), w)
    return list(seen.values())


def in_polygon(p: Pt, poly: list[Pt]) -> bool:
    inside = False
    n = len(poly)
    j = n - 1
    for i in range(n):
        xi, zi = poly[i]
        xj, zj = poly[j]
        if (zi > p[1]) != (zj > p[1]) and p[0] < (xj - xi) * (p[1] - zi) / (zj - zi + 1e-12) + xi:
            inside = not inside
        j = i
    return inside


def heading_deg(dx: float, dz: float) -> float:
    """Degrees clockwise from north (0 = -Z, 90 = +X)."""
    return math.degrees(math.atan2(dx, -dz)) % 360.0


def ident_number(heading: float) -> int:
    n = int(round(heading / 10.0)) % 36
    return 36 if n == 0 else n


def densify(points: list[Pt], step: float = DENSIFY) -> list[Pt]:
    out: list[Pt] = [points[0]]
    for a, b in zip(points, points[1:]):
        d = math.dist(a, b)
        k = max(1, int(math.ceil(d / step)))
        for i in range(1, k + 1):
            t = i / k
            out.append((a[0] + (b[0] - a[0]) * t, a[1] + (b[1] - a[1]) * t))
    return out


def chain(ways: list[list[Pt]]) -> list[Pt]:
    """Joins the ways of one runway end to end (nearest ends first) into one polyline."""
    rest = [list(w) for w in ways]
    line = rest.pop(max(range(len(rest)), key=lambda i: len(rest[i])))
    while rest:
        best: tuple[float, int, bool, bool] | None = None
        for i, w in enumerate(rest):
            for at_end in (True, False):
                tip = line[-1] if at_end else line[0]
                for reverse in (False, True):
                    cand = w[::-1] if reverse else w
                    near = cand[0] if at_end else cand[-1]
                    d = math.dist(tip, near)
                    if best is None or d < best[0]:
                        best = (d, i, at_end, reverse)
        assert best is not None
        d, i, at_end, reverse = best
        w = rest.pop(i)
        if reverse:
            w = w[::-1]
        line = line + w if at_end else w + line
    return line


def fit_line(points: list[Pt]) -> tuple[Pt, Pt]:
    """Total-least-squares line through the densified polyline; its two ends (a, b), a first as the
    polyline starts."""
    dense = densify(points)
    n = len(dense)
    mx = sum(p[0] for p in dense) / n
    mz = sum(p[1] for p in dense) / n
    sxx = sum((p[0] - mx) ** 2 for p in dense)
    szz = sum((p[1] - mz) ** 2 for p in dense)
    sxz = sum((p[0] - mx) * (p[1] - mz) for p in dense)
    theta = 0.5 * math.atan2(2.0 * sxz, sxx - szz)
    d = (math.cos(theta), math.sin(theta))
    if (points[-1][0] - points[0][0]) * d[0] + (points[-1][1] - points[0][1]) * d[1] < 0:
        d = (-d[0], -d[1])
    ts = [(p[0] - mx) * d[0] + (p[1] - mz) * d[1] for p in dense]
    lo, hi = min(ts), max(ts)
    return (mx + d[0] * lo, mz + d[1] * lo), (mx + d[0] * hi, mz + d[1] * hi)


def dist_to_segment(p: Pt, a: Pt, b: Pt) -> float:
    abx, abz = b[0] - a[0], b[1] - a[1]
    l2 = abx * abx + abz * abz
    t = 0.0 if l2 < 1e-9 else max(0.0, min(1.0, ((p[0] - a[0]) * abx + (p[1] - a[1]) * abz) / l2))
    return math.hypot(p[0] - (a[0] + abx * t), p[1] - (a[1] + abz * t))


def dist_to_polyline(p: Pt, pts: list[Pt]) -> float:
    return min(dist_to_segment(p, a, b) for a, b in zip(pts, pts[1:])) if len(pts) > 1 else math.dist(p, pts[0])


def centroid(poly: list[Pt]) -> Pt:
    return (sum(p[0] for p in poly) / len(poly), sum(p[1] for p in poly) / len(poly))


def open_ring(points: list[Pt]) -> list[Pt]:
    return points[:-1] if len(points) > 3 and points[0] == points[-1] else points


def build_runway(ways: list[dict[str, Any]], stopways: list[dict[str, Any]], default_width: float) -> dict[str, Any]:
    polyline = chain([[(float(x), float(z)) for x, z in w["points"]] for w in ways])
    a, b = fit_line(polyline)
    length = math.dist(a, b)
    dx, dz = (b[0] - a[0]) / length, (b[1] - a[1]) / length
    h_ab = heading_deg(dx, dz)
    h_ba = (h_ab + 180.0) % 360.0
    ref = next((str(w["ref"]) for w in ways if w.get("ref")), "")
    idents = [f"{ident_number(h_ab):02d}", f"{ident_number(h_ba):02d}"]
    if ref and "/" in ref:
        r0, r1 = ref.split("/")[:2]
        # The mapped ref wins when it agrees with the fitted heading within one ident number
        for k, h in enumerate((h_ab, h_ba)):
            for r in (r0, r1):
                if abs(((int(r[:2]) * 10.0 - h) + 180.0) % 360.0 - 180.0) <= 15.0:
                    idents[k] = r
    else:
        ref = "/".join(sorted(idents, key=int))
    widths = [float(w["width"]) for w in ways if w.get("width")]
    width = max(widths) if widths else default_width
    surface = next((str(w["surface"]) for w in ways if w.get("surface")), "asphalt")
    ends = []
    for ident, h, pos, sign in ((idents[0], h_ab, a, 1.0), (idents[1], h_ba, b, -1.0)):
        stop = 0.0
        for s in stopways:
            sp = [(float(x), float(z)) for x, z in s["points"]]
            if min(math.dist(pos, q) for q in sp) < 20.0:
                stop = max(stop, polyline_length(sp))
        ends.append({"ident": ident, "threshold": _pt(pos), "heading_deg": _r(h), "displaced_m": 0.0, "stopway_m": _r(stop)})
    # Ordered as the ref names them (07/25), whichever end the polyline started at.
    if ref and "/" in ref and ends[0]["ident"] != ref.split("/")[0]:
        ends.reverse()
        a, b = b, a
    return {
        "ref": ref,
        "width": width,
        "width_estimated": not widths,
        "length": _r(length),
        "surface": surface,
        "ends": ends,
        "center_a": _pt(a),
        "center_b": _pt(b),
        "osm_ways": sorted(int(w["id"]) for w in ways),
    }


def polyline_length(pts: list[Pt]) -> float:
    return sum(math.dist(p, q) for p, q in zip(pts, pts[1:]))


def polygon_area(poly: list[Pt]) -> float:
    return abs(sum(a[0] * b[1] - b[0] * a[1] for a, b in zip(poly, poly[1:] + poly[:1]))) / 2.0


def invent_tower(terminals: list[dict[str, Any]], runways: list[dict[str, Any]], taxiways: list[dict[str, Any]], blocked: list[list[Pt]]) -> list[float] | None:
    """A control tower beside the largest terminal (the OSM data has none): the free spot, among 16
    directions at 70 to 130 m, that is nearest the runways and clear of runways, taxiways and
    buildings."""
    if not terminals:
        return None
    big = max(terminals, key=lambda t: polygon_area([(x, z) for x, z in t["outline"]]))
    c = centroid([(x, z) for x, z in big["outline"]])
    lines = [[tuple(r["center_a"]), tuple(r["center_b"])] for r in runways]
    best: tuple[float, Pt] | None = None
    for ring in (70.0, 100.0, 130.0):
        for k in range(16):
            ang = math.tau * k / 16
            p = (c[0] + math.sin(ang) * ring, c[1] - math.cos(ang) * ring)
            if any(in_polygon(p, poly) for poly in blocked):
                continue
            if any(dist_to_polyline(p, ln) < r["width"] / 2.0 + 60.0 for ln, r in zip(lines, runways)):
                continue
            if any(dist_to_polyline(p, [(float(x), float(z)) for x, z in t["points"]]) < t["width"] / 2.0 + 25.0 for t in taxiways):
                continue
            score = min(dist_to_polyline(p, ln) for ln in lines) + ring * 0.5
            if best is None or score < best[0]:
                best = (score, p)
    return _pt(best[1]) if best else _pt((c[0], c[1]))


def nose_in_heading(p: Pt, taxiways: list[dict[str, Any]]) -> float:
    """A stand's heading: nose-in, away from the nearest taxiway centreline."""
    best: tuple[float, Pt] | None = None
    for t in taxiways:
        pts = [(float(x), float(z)) for x, z in t["points"]]
        for a, b in zip(pts, pts[1:]):
            abx, abz = b[0] - a[0], b[1] - a[1]
            l2 = abx * abx + abz * abz
            s = 0.0 if l2 < 1e-9 else max(0.0, min(1.0, ((p[0] - a[0]) * abx + (p[1] - a[1]) * abz) / l2))
            q = (a[0] + abx * s, a[1] + abz * s)
            d = math.dist(p, q)
            if best is None or d < best[0]:
                best = (d, q)
    if best is None or best[0] < 1e-3:
        return 0.0
    return heading_deg(p[0] - best[1][0], p[1] - best[1][1])


def build_airport(field: dict[str, Any], osm_name: str, outline: list[Pt], ways: list[dict[str, Any]]) -> dict[str, Any]:
    inside = [w for w in ways if w["points"] and in_polygon((float(w["points"][0][0]), float(w["points"][0][1])), outline)]
    kinds: dict[str, list[dict[str, Any]]] = {}
    for w in inside:
        kinds.setdefault(w["kind"], []).append(w)
    runways_by_ref: dict[str, list[dict[str, Any]]] = {}
    for w in kinds.get("runway", []):
        runways_by_ref.setdefault(str(w.get("ref") or f"way{w['id']}"), []).append(w)
    runways = [build_runway(ws, kinds.get("stopway", []), field["default_width"]) for ws in runways_by_ref.values()]
    runways.sort(key=lambda r: -r["length"])
    taxiways = []
    for t in kinds.get("taxiway", []):
        pts = [(float(x), float(z)) for x, z in t["points"]]
        if len(pts) < 2:
            continue
        taxiways.append({"name": str(t.get("ref") or t.get("name") or ""), "width": float(t.get("width") or DEFAULT_TAXI_WIDTH), "points": [_pt(p) for p in pts], "id": int(t["id"])})
    taxiways.sort(key=lambda t: t["id"])
    aprons = [{"outline": [_pt(p) for p in open_ring([(float(x), float(z)) for x, z in a["points"]])]} for a in sorted(kinds.get("apron", []), key=lambda a: a["id"])]
    terminals = [{"osm_id": int(w["id"]), "name": str(w.get("name") or w.get("ref") or ""), "outline": [_pt(p) for p in open_ring([(float(x), float(z)) for x, z in w["points"]])]} for w in sorted(kinds.get("terminal", []), key=lambda w: w["id"])]
    hangars = [{"osm_id": int(w["id"]), "name": str(w.get("name") or ""), "outline": [_pt(p) for p in open_ring([(float(x), float(z)) for x, z in w["points"]])]} for w in sorted(kinds.get("hangar", []), key=lambda w: w["id"]) if len(w["points"]) >= 3]
    helipads = [{"outline": [_pt(p) for p in open_ring([(float(x), float(z)) for x, z in w["points"]])]} for w in sorted(kinds.get("helipad", []), key=lambda w: w["id"]) if len(w["points"]) >= 3]
    gates = []
    for g in sorted(kinds.get("gate", []), key=lambda w: w["id"]):
        p = (float(g["points"][0][0]), float(g["points"][0][1]))
        gates.append({"ref": str(g.get("ref") or g.get("name") or ""), "pos": _pt(p), "heading_deg": _r(nose_in_heading(p, taxiways))})
    holding = []
    for h in sorted(kinds.get("holding_position", []), key=lambda w: w["id"]):
        p = (float(h["points"][0][0]), float(h["points"][0][1]))
        best: tuple[float, str, str] | None = None
        for r in runways:
            dl = dist_to_segment(p, tuple(r["center_a"]), tuple(r["center_b"]))  # type: ignore[arg-type]
            if best is None or dl < best[0]:
                # serves the end it is nearer to along the line
                ea, eb = r["ends"]
                near = ea if math.dist(p, tuple(ea["threshold"])) <= math.dist(p, tuple(eb["threshold"])) else eb  # type: ignore[arg-type]
                best = (dl, near["ident"], r["ref"])
        if best is not None:
            holding.append({"pos": _pt(p), "runway_ident": best[1], "runway_ref": best[2]})
    windsocks = [_pt((float(w["points"][0][0]), float(w["points"][0][1]))) for w in sorted(kinds.get("windsock", []), key=lambda w: w["id"])]
    tower_given = [w for w in kinds.get("control_tower", []) if w["points"]]
    if tower_given:
        tw: dict[str, Any] = {"pos": _pt(centroid([(float(x), float(z)) for x, z in tower_given[0]["points"]])), "invented": False}
    else:
        blocked = [[(float(x), float(z)) for x, z in t["outline"]] for t in terminals + hangars]
        # Beside the terminals; an airfield without any gets it beside its largest hangar or apron.
        base = terminals or hangars or aprons
        pos = invent_tower(base, runways, taxiways, blocked)
        tw = {"pos": pos, "invented": True} if pos else {"pos": _pt(centroid(outline)), "invented": True}
    allx: list[float] = []
    allz: list[float] = []
    for r in runways:
        for k in ("center_a", "center_b"):
            allx.append(r[k][0])
            allz.append(r[k][1])
    for t in taxiways:
        for q in t["points"]:
            allx.append(q[0])
            allz.append(q[1])
    for ap in aprons + terminals + hangars:
        for q in ap["outline"]:
            allx.append(q[0])
            allz.append(q[1])
    return {
        "id": field["id"],
        "name": field["name"],
        "osm_name": osm_name,
        "elevation_m": ELEVATION_M,
        "bounds": [_r(min(allx)), _r(min(allz)), _r(max(allx)), _r(max(allz))],
        "runways": runways,
        "taxiways": [{k: v for k, v in t.items() if k != "id"} for t in taxiways],
        "aprons": aprons,
        "gates": gates,
        "holding_points": holding,
        "terminals": terminals,
        "hangars": hangars,
        "helipads": helipads,
        "tower": tw,
        "windsocks": windsocks,
    }


def export(world: Path) -> dict[str, Any]:
    ways = load_aeroways(world)
    airports = []
    for w in sorted(ways, key=lambda w: w["id"]):
        if w["kind"] != "aerodrome" or not w.get("name") or w["name"] not in AIRFIELDS:
            continue
        outline = open_ring([(float(x), float(z)) for x, z in w["points"]])
        airports.append(build_airport(AIRFIELDS[w["name"]], w["name"], outline, ways))
    # The main airport first (AirportData looks idents up in this order)
    airports.sort(key=lambda a: (a["id"] != "MAA", a["id"]))
    return {
        "comment": "Airfields of the world (tools/geo/export_airports.py from OpenStreetMap aeroways, (c) OpenStreetMap contributors). World metres (+X east, -Z north), headings degrees clockwise from north. Runway centrelines are fitted straight lines; widths marked estimated, the tower and the elevation are estimates.",
        "airports": airports,
    }


def main() -> None:
    ap = argparse.ArgumentParser()
    ap.add_argument("--world", default=str(GODOT / "world"))
    ap.add_argument("--out", default=str(GODOT / "data" / "airport" / "airports.json"))
    args = ap.parse_args()
    doc = export(Path(args.world))
    out = Path(args.out)
    out.parent.mkdir(parents=True, exist_ok=True)
    out.write_text(json.dumps(doc, separators=(",", ":"), sort_keys=False) + "\n", encoding="utf-8")
    for a in doc["airports"]:
        print(a["id"], [(r["ref"], [e["ident"] for e in r["ends"]], r["length"]) for r in a["runways"]], len(a["taxiways"]), "taxiways", len(a["gates"]), "gates", a["tower"])
    print("wrote", out, out.stat().st_size, "bytes")


if __name__ == "__main__":
    main()
