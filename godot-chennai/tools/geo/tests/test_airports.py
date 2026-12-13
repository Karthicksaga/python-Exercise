"""`tools/geo/export_airports.py`: runway fitting, idents, taxiways, gates, the tower, and that the
checked-in `data/airport/airports.json` is what the exporter makes from the world's tiles."""
from __future__ import annotations

import json
import math

import pytest

import export_airports as ea
from conftest import GODOT, WORLD


def way(wid: int, kind: str, pts: list[tuple[float, float]], **extra: object) -> dict:
    return {"id": wid, "kind": kind, "closed": False, "points": [list(p) for p in pts], **extra}


def test_ident_numbers_from_headings() -> None:
    assert ea.ident_number(69.0) == 7
    assert ea.ident_number(249.0) == 25
    assert ea.ident_number(0.0) == 36
    assert ea.ident_number(184.0) == 18
    assert ea.ident_number(356.0) == 36


def test_heading_is_clockwise_from_north_with_minus_z_north() -> None:
    assert ea.heading_deg(0.0, -1.0) == pytest.approx(0.0)
    assert ea.heading_deg(1.0, 0.0) == pytest.approx(90.0)
    assert ea.heading_deg(0.0, 1.0) == pytest.approx(180.0)
    assert ea.heading_deg(-1.0, 0.0) == pytest.approx(270.0)


def test_the_ways_of_one_runway_merge_in_order_and_fit_one_line() -> None:
    # A runway on heading 120 deg in three mapped pieces (given out of order and one reversed), with
    # a metre of wobble: the fitted line runs the whole length and is straight.
    ang = math.radians(120.0)
    d = (math.sin(ang), -math.cos(ang))
    p = lambda t, w=0.0: (1000.0 + d[0] * t - d[1] * w, 2000.0 + d[1] * t + d[0] * w)  # noqa: E731
    pieces = [
        way(2, "runway", [p(900, 0.5), p(1500, -0.5), p(1800, 0.4)], ref="12/30", width=45.0),
        way(1, "runway", [p(0, 0.3), p(450, -0.4), p(900, 0.5)], ref="12/30", width=45.0),
        way(3, "runway", [p(1800, 0.4), p(2000, 0.0)][::-1], ref="12/30", width=45.0),
    ]
    r = ea.build_runway(pieces, [], 40.0)
    assert r["ref"] == "12/30"
    assert [e["ident"] for e in r["ends"]] == ["12", "30"]
    assert r["length"] == pytest.approx(2000.0, abs=3.0)
    assert r["width"] == 45.0 and not r["width_estimated"]
    h0, h1 = r["ends"][0]["heading_deg"], r["ends"][1]["heading_deg"]
    assert h0 == pytest.approx(120.0, abs=0.5)
    assert (h1 - h0) % 360.0 == pytest.approx(180.0, abs=0.1)
    a, b = r["center_a"], r["center_b"]
    # Both ends are on the line and the thresholds are the ends (no displacement).
    assert r["ends"][0]["threshold"] == a and r["ends"][1]["threshold"] == b
    assert math.dist(a, b) == pytest.approx(r["length"], abs=0.2)
    for pc in pieces:
        for x, z in pc["points"]:
            assert ea.dist_to_segment((x, z), tuple(a), tuple(b)) < 1.5


def test_a_runway_without_ref_gets_its_ident_from_the_fitted_heading_and_an_estimated_width() -> None:
    r = ea.build_runway([way(5, "runway", [(0.0, 0.0), (0.0, -900.0)], surface="concrete")], [], 18.0)
    assert [e["ident"] for e in r["ends"]] == ["18", "36"]  # ordered as the made-up ref names them
    assert r["ref"] == "18/36"
    assert r["width"] == 18.0 and r["width_estimated"]
    assert r["surface"] == "concrete"


def test_the_ref_names_the_ends_when_it_agrees_with_the_heading() -> None:
    # 43 degrees: the heading rounds to 04, the mapped ref says 05/23 and wins (within one number).
    ang = math.radians(43.0)
    pts = [(0.0, 0.0), (math.sin(ang) * 1500.0, -math.cos(ang) * 1500.0)]
    r = ea.build_runway([way(7, "runway", pts, ref="05/23")], [], 40.0)
    assert [e["ident"] for e in r["ends"]] == ["05", "23"]


def test_a_stopway_beyond_an_end_is_recorded_on_that_end() -> None:
    run = way(1, "runway", [(0.0, 0.0), (1000.0, 0.0)], ref="09/27")
    stop = way(2, "stopway", [(1000.0, 0.0), (1100.0, 0.0)])
    r = ea.build_runway([run], [stop], 30.0)
    east = next(e for e in r["ends"] if e["ident"] == "27")
    west = next(e for e in r["ends"] if e["ident"] == "09")
    assert east["stopway_m"] == pytest.approx(100.0, abs=0.2)
    assert west["stopway_m"] == 0.0


def test_a_gate_stands_nose_in_away_from_its_taxiway() -> None:
    taxiways = [{"points": [[0.0, 0.0], [100.0, 0.0]], "width": 20.0}]
    # The gate is south of the taxiway (z > 0): the aircraft stands with its nose pointing south (180).
    assert ea.nose_in_heading((50.0, 40.0), taxiways) == pytest.approx(180.0)
    assert ea.nose_in_heading((50.0, -40.0), taxiways) == pytest.approx(0.0)


def test_the_invented_tower_stands_beside_the_terminal_clear_of_runways_and_taxiways() -> None:
    terminal = {"outline": [[0.0, 0.0], [200.0, 0.0], [200.0, 60.0], [0.0, 60.0]], "name": "T"}
    runways = [{"center_a": [-500.0, -600.0], "center_b": [900.0, -600.0], "width": 45.0, "ref": "09/27"}]
    taxis = [{"points": [[-100.0, -200.0], [400.0, -200.0]], "width": 23.0, "name": "A"}]
    pos = ea.invent_tower([terminal], runways, taxis, [[(0.0, 0.0), (200.0, 0.0), (200.0, 60.0), (0.0, 60.0)]])
    assert pos is not None
    assert not ea.in_polygon(tuple(pos), [(0.0, 0.0), (200.0, 0.0), (200.0, 60.0), (0.0, 60.0)])
    assert ea.dist_to_segment(tuple(pos), (-500.0, -600.0), (900.0, -600.0)) > 22.5 + 60.0
    assert ea.dist_to_polyline(tuple(pos), [(-100.0, -200.0), (400.0, -200.0)]) > 11.5 + 25.0


@pytest.fixture(scope="module")
def exported() -> dict:
    if not (WORLD / "tiles").exists():
        pytest.skip("no world tiles")
    return ea.export(WORLD)


def test_the_three_airfields_are_exported(exported: dict) -> None:
    ids = [a["id"] for a in exported["airports"]]
    assert ids == ["MAA", "CHV", "TBM"]
    maa = exported["airports"][0]
    assert [r["ref"] for r in maa["runways"]] == ["07/25", "12/30"]
    r = maa["runways"][0]
    assert r["length"] == pytest.approx(3657.0, abs=5.0)
    assert r["width"] == 45.0
    assert len(maa["gates"]) >= 50 and len(maa["taxiways"]) >= 100 and len(maa["holding_points"]) >= 5
    assert maa["tower"]["invented"] is True
    # The runway number is the ref's, and the two ends are 180 degrees apart.
    for a in exported["airports"]:
        for rw in a["runways"]:
            e0, e1 = rw["ends"]
            assert (e1["heading_deg"] - e0["heading_deg"]) % 360.0 == pytest.approx(180.0, abs=0.2)
            assert [e0["ident"], e1["ident"]] == rw["ref"].split("/")
            assert rw["center_a"] == e0["threshold"] and rw["center_b"] == e1["threshold"]


def test_every_holding_point_names_a_runway_end_of_its_airport(exported: dict) -> None:
    for a in exported["airports"]:
        idents = {e["ident"] for r in a["runways"] for e in r["ends"]}
        for h in a["holding_points"]:
            assert h["runway_ident"] in idents


def test_the_checked_in_file_is_what_the_exporter_makes(exported: dict) -> None:
    path = GODOT / "data" / "airport" / "airports.json"
    on_disk = json.loads(path.read_text(encoding="utf-8"))
    assert on_disk == json.loads(json.dumps(exported)), "run: python3 tools/geo/export_airports.py"
    assert path.stat().st_size < 150_000
