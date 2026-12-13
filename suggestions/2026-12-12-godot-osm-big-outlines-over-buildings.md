# Godot: large OSM outlines lying over other OSM buildings

- **Date:** 12 Dec 2026
- **Status:** Proposed; not built
- **Scope:** `godot-chennai/` city building data (OSM import)

## Summary
The building audit of all 47 map tiles covered 32,177 chunks and 1,730,157 buildings. It leaves:
- 2 buildings standing inside each other;
- 120 buildings that overlap across a chunk edge.

48 of the 120 are OSM buildings overlapping other OSM buildings, and most of the rest have an OSM building on one side. The game's rule never drops an OSM building, so these are kept.

The largest overlaps are 2,500 to 3,900 m². They are big OSM outlines over smaller OSM buildings, probably campus or factory grounds that were mapped as a "building" instead of a site. In the game, the player can see two buildings drawn through each other there.

| OSM ids | Position (game x, z) |
|---|---|
| 840520356 / 5469165 | (-5364.7, -3717.5) |
| 5386091 / 1298948153 | (-7928.0, 27441.5), Ennore |
| 895994098 / 1300232025 | (-8868.7, 27639.2), Ennore |
| 1300231837 / 895994117 | (-9104.5, 27671.3), Ennore |
| 895994116 / 1300231837 | (-9166.3, 27666.6), Ennore |

## Evidence
- Audit results, one file per tile, from the 12 Dec audit run (scratch output, not kept in the repo): `af_<x>_<y>.json`.
- Audit code: `godot-chennai/tests/tools/world_collision_audit.gd` and `godot-chennai/tests/support/world_audit.gd`.

## Recommendation
- When an OSM "building" outline is much larger than most buildings and fully contains other OSM buildings, treat it as ground, not a building: draw no walls for it and keep the smaller buildings inside it.
- Before deciding the size cut-off, check the five examples above on the map.

## Open questions
- Should real large single buildings, such as factory sheds, be kept? A size rule alone would also drop them.
- Should this be a hand-made exception list instead of a general rule?
