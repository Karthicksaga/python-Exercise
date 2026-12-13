# Godot: collision faults still unfixed after the 11 to 13 Dec work

- **Date:** 13 Dec 2026
- **Status:** Proposed; not built
- **Scope:** `godot-chennai/` roads, decks and station platforms

## Summary
The collision work of 11 to 13 Dec fixed the hits that stopped cars in the busy places. These are left:

| What | How many | Why it is left |
|---|---|---|
| Raised road ends that stop in mid-air (more than 0.4 m above anything they could lead on to) | 55 | The road heights are estimated from the map tags; the map does not join these ends |
| Low clearances (a road passes under a deck too low for a bus) | 9 audit points on 5 roads | Same cause: two estimated heights |
| Side station platforms that lie over a neighbouring track or platform | 30 | The clear strip is under 3 m, so the deck was left as it is |
| Island platforms that lie over a track | 16 | An island has a track on both sides; narrowing is not tried |
| Streets whose outer lane runs under a low ramp (tile 2_6) | 304 sweep points | The map draws the two roads on top of each other; the ramp now stays whole |

## 1. Deck trim: where a raised road and the street under it are on top of each other
`DeckMeshes.trim_at` cuts a deck back where it lies over a lower road with less than 2.4 m between them. Cutting to the street's kerb line took a ramp's own lanes where it rises over its street, and a car on the ramp dropped through (49 holes in map tile 2_6).

**Decided and built (13 Dec, G-2019):** the cut now takes only the deck's verge (outside the outer lane line plus a car's half width); a raised road's lanes are always whole. Where the two roads' lanes themselves overlap, the street keeps the conflict.

Measured on the 388 chunks of tile 2_6 that have raised roads (fault points from a private copy of the sweep):

| Rule | Faults on the raised road (of which holes) | Faults on the street under it |
|---|---|---|
| Before (cut to the kerb line) | 811 (49) | 153 |
| No trim | 191 (0) | 406 |
| **Built: cut the verge only** | **172 (0)** | **339** |
| No cut if it would reach the deck's centre line | 643 (29) | 201 |
| No cut if it would exceed 0.65 of the half-width | 406 (15) | 264 |

Left on the street side in tile 2_6 (built rule): a car in the street's outer lane meets the low deck at 161 ceiling, 102 wall and 41 step points (`Decks`). These are places where the map draws the ramp's lanes over the street's lanes.

**Recommendation:** fix the geometry, not the collider: where a ramp's lane envelope overlaps a lower street's, move the ramp's centre line aside in `CityLayout` (surface and traffic lanes both follow), or end the street's outer lane at the ramp foot so traffic keeps to its inner lanes.

## 2. Raised road ends (55)
The largest are at 6.5 m:

| Road (OSM way) | Position (game x, z) |
|---|---|
| T1&T2 Departures 15523768240 | (-4988.5, 11472.7) |
| Exit 15523768250 | (-5035.0, 11490.8) |
| Industry-Academia Bridge 6262711970 | (3429.8, 10558.6) |
| 10764912930 | (1228.0, -6833.5) |

**Recommendation:** run each end down to the ground as a ramp where there is room, and close it with a barricade where there is none.

## 3. Low clearances (9 points, 5 roads)

| Road above (OSM way) | Road under it at | Position (game x, z) |
|---|---|---|
| 230755550 | 5.0 m | (4317.9, 3893.1) |
| 3852408560 | 0.1 m | (11477.0, -12806.0) |
| Godrej Road 7224157790 (5 points) | 0.0 to 0.8 m | (-5021.7, -3071.4) to (-5017.1, -3107.2) |
| 11967547180 | 0.4 m | (-8800.2, 16428.1) |
| Chennai Bypass 11880616680 (0.1 m short) | 2.0 m | (-643.0, -6908.5) |

## 4. Platforms where the map has no room
- **Side platforms (30):** Chennai Beach (2), Chennai Central (2), Royapuram (2), Attippattu (2), Kattangulathur (2), Alandur (3), Avadi, Tiruvottiyur, Nandiambakkam, Kilambakkam, Chengalpattu Junction, Paranur, Urappakkam, Vandalur, Perungalattur, Sevvapet Road, Ambattur, Basin Bridge Junction, Ennore, Wimco Nagar, Tondiarpet, Korukkupet, Washermanpet.
- **Island platforms (16):** Chennai Fort, Park, Chennai Egmore, Nungambakkam, Saidapet, Tirusulam, Chromepet, Chennai Beach, Chepauk, Greenways Road, Kasturiba Nagar, Indira Nagar, Taramani, Velachery, Maraimalai Nagar Kamarajar, Guindy Metro.
- The same bake also leaves 8 elevated-station street stairs partly in a road or on a track (the worst is Greenways Road, 5.5 m).

**Recommendation:** build shorter platforms at the through terminals, and move the track data apart where the rail file puts two lines on top of each other.

## Evidence
- Road ends and clearances: `godot-chennai/tests/tools/world_collision_audit.gd -- --mode=bridges` (all 47 tiles, 13 Dec).
- Platforms: `godot-chennai/tools/rail/bake_station_sites.gd` log (13 Dec); the narrowed and moved values match `godot-chennai/data/places/station_sites.json`.
- Sweep: `godot-chennai/tests/tools/world_sweep.gd -- --tile=2_6`.
- Trim rule: `godot-chennai/src/game_engine/city/deck_meshes.gd`.

## Open questions
- Is it acceptable to close a mid-air road end with a barricade, or should every end be a ramp?
