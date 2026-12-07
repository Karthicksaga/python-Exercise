"""Checks Kurinji Hill's layout (G-890) without Blender: python3 -m pytest tools/hill/test_hill_layout.py"""
import numpy as np

import hill_layout as H


def test_road_climbs_steeply_through_fourteen_hairpins():
    r = H.build_road()
    assert len(r.hairpins) == H.HAIRPINS == 14
    g = np.diff(r.y) / np.diff(r.s)
    assert g.min() >= -1e-9, "the road only climbs"
    assert 0.079 < g.max() <= 0.0801, "straights at 8 %"
    assert r.y[r.s < 200].max() < 0.01, "level at the foot"
    assert 300 < r.y.max() < 400
    for h in r.hairpins:
        on = np.where(r.hairpin == h["number"])[0]
        assert len(on) > 20
        assert r.hw[on[len(on) // 2]] > 5.5, "widened bend"


def test_terrain_meets_the_plain_and_carries_the_road():
    r = H.build_road()
    t = H.build_terrain(r)
    Y = t["Y"]
    assert Y[0, :].max() < 0 and Y[-1, :].max() < 0 and Y[:, 0].max() < 0 and Y[:, -1].max() < 0
    for i in range(0, len(r.s), 97):
        x, z = r.xz[i]
        if abs(x) < H.HALF[0] - 5 and abs(z) < H.HALF[1] - 5:
            assert abs(H.height_at(t, x, z) - (r.y[i] - H.ROAD_SINK)) < 0.6, f"terrain under the road at {r.s[i]:.0f} m"


def test_no_terrain_triangle_rises_over_the_road():
    """A cell that reaches over the road's edge must not stand above it (a bus's corner caught one)."""
    r = H.build_road()
    t = H.build_terrain(r)
    Y, d, hw, ry = t["Y"], t["road_dist"], t["road_hw"], t["road_y"]
    # Cells with a corner on the road: every corner of the cell is at or below the road there.
    on = d < hw + 0.4
    cell_on = on[:-1, :-1] | on[:-1, 1:] | on[1:, :-1] | on[1:, 1:]
    top = np.maximum.reduce([Y[:-1, :-1], Y[:-1, 1:], Y[1:, :-1], Y[1:, 1:]])
    road = np.minimum.reduce([np.where(on[:-1, :-1], ry[:-1, :-1], np.inf), np.where(on[:-1, 1:], ry[:-1, 1:], np.inf),
                              np.where(on[1:, :-1], ry[1:, :-1], np.inf), np.where(on[1:, 1:], ry[1:, 1:], np.inf)])
    over = (top - road)[cell_on]
    assert over.max() < 0.35, f"terrain stands {over.max():.2f} m over the road's edge"


def test_animal_zones_lie_on_gentle_ground_off_the_road():
    r = H.build_road()
    t = H.build_terrain(r)
    f = H.falls_layout(r)
    zones = H.animal_zones(r, t, f, (H.SUMMIT[0] - 9.0, float(r.y[-1]), H.SUMMIT[1]))
    names = [z["name"] for z in zones]
    assert names == ["meadow", "glade", "goat_slope", "falls_bay", "view_point"]
    for z in zones:
        assert len(z["walk"]) >= 12, f"{z['name']} has room to walk"
        assert sum(c for _, c in z["herd"]) >= 2
        if z["heights"]:
            assert len(z["heights"]) == z["n"] * z["n"]
            for wx, wz in z["walk"][::5]:
                i = int(np.argmin(np.hypot(r.xz[:, 0] - wx, r.xz[:, 1] - wz)))
                assert np.hypot(*(r.xz[i] - (wx, wz))) > r.hw[i] + 8.0, f"{z['name']} keeps off the road"
    top = r.y.max()
    meadow, glade, goats = zones[0], zones[1], zones[2]
    assert meadow["y"] < glade["y"] < goats["y"] < top, "herds climb with the hill: cattle low, goats high"
