"""The police-station clearing, mirrored from the Godot reader."""
from chennai_geo.model import Building
from chennai_geo.station_sites import clear_station_sites, station_points


def _box(bid: int, x: float, z: float, half: float = 4.0) -> Building:
    outline = [(x - half, z - half), (x + half, z - half), (x + half, z + half), (x - half, z + half)]
    return Building(bid, outline, 1, 4.0, "estimated", "house", 0)


def test_station_points_keep_police_and_merge_near_duplicates() -> None:
    pois = [["police", 100.0, 0.0], ["fuel", 0.0, 0.0], ["police", 0.0, 0.0, "Station"], ["police", 30.0, 0.0]]
    assert station_points(pois) == [(0.0, 0.0), (100.0, 0.0)]


def test_buildings_on_a_station_site_are_dropped_but_the_station_stays() -> None:
    station, near, far = _box(1, 0.0, 0.0), _box(2, 20.0, 0.0), _box(3, 60.0, 0.0)
    assert [b.id for b in clear_station_sites([station, near, far], [(0.0, 0.0)])] == [1, 3]
    assert clear_station_sites([station, near, far], []) == [station, near, far]
