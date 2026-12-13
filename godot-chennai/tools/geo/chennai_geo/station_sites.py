"""Police stations stand on cleared ground (owner, 10 Dec 2026), as the Godot reader does it
(`RegionalWorldSource._clear_station_sites`, `PoliceStations.points`): a mapped building with a
corner within STATION_CLEAR metres of a station point is dropped from its chunk, unless it holds
the point (that building is the station). The world files keep every building; this is a rule of
the readers, so the reference reader needs it too for its counts to match.
"""
from __future__ import annotations

from collections.abc import Iterable, Sequence

from .geometry import Point, point_in_polygon
from .model import Building

# The two numbers are `RegionalWorldSource.STATION_CLEAR` and `PoliceStations.DEDUPE`.
STATION_CLEAR = 22.0
DEDUPE = 60.0


def station_points(pois: Iterable[Sequence[object]]) -> list[Point]:
    """Every police point of the tiles' `pois` rows ([kind, x, z, name?]), near duplicates merged,
    in a fixed order (x, then z)."""
    raw = sorted((float(p[1]), float(p[2])) for p in pois if p[0] == "police")  # type: ignore[arg-type]
    out: list[Point] = []
    for x, z in raw:
        if all((x - kx) ** 2 + (z - kz) ** 2 >= DEDUPE * DEDUPE for kx, kz in out):
            out.append((x, z))
    return out


def clear_station_sites(buildings: list[Building], points: Sequence[Point]) -> list[Building]:
    """`buildings` without the ones that stand on a station's ground."""

    def on_site(b: Building) -> bool:
        return any(
            any((vx - px) ** 2 + (vz - pz) ** 2 < STATION_CLEAR * STATION_CLEAR for vx, vz in b.outline)
            and not point_in_polygon(px, pz, b.outline)
            for px, pz in points
        )

    return [b for b in buildings if not on_site(b)]
