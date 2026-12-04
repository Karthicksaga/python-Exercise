# Kurinji Hill and its ghat road (G-890…G-892)

The owner approved the hill-road prototype on 4 Dec 2026 and asked for it steeper, with more
hairpin bends, modelled realistically in Blender after a real example and wired into the game.

## What it is
- **Where:** an invented hill in the forest off the Medavakkam–Mambakkam road (world x −6560…−5330,
  z 28380…29520, chunks 87…92 × 342…348: all OSM `forest`, no buildings, no roads). Its foot road
  leaves the mapped primary road at world (−5268, 29400). Chosen by `tools/hill` scans of the world
  files for an empty 1 km block next to a main road, as close to the city as possible.
- **The real example:** the Kolli Hills ghat road (Namakkal district), which climbs about 1,000 m
  through 70 numbered hairpin bends. The game's hill is invented; its ridges and gullies are the
  real SRTM heights of the Kolli Hills' south face (`tools/hill/fetch_reference.py`, AWS Terrain
  Tiles, public domain), high-passed and scaled down. The road copies the Kolli style: long legs
  across the face, tight widened hairpins, numbered yellow plates ("Hairpin 5/14"), black-and-white
  parapets on the drop side, W-beam rails and chevron boards round every bend.
- **Numbers** (`data/hill/kurinji_hill.json`): road 4.76 km from the junction to the view point,
  rising 337 m; straights at 8 %, hairpins at 4.5 %, eased between over 24 m; 14 hairpins of 15 m
  centre-line radius, widened from 4.25 m to 6 m half width; 230 m level at the foot, 30 m at the top;
  a 17 m paved pad, a railing and a stone shelter at the view point; 2,516 trees, 160 boulders.

## How it is built
`tools/hill/hill_layout.py` (numpy/scipy) lays out the centre line (circles of the hairpins joined by
their tangents), integrates the grades into heights and makes the terrain on a 3 m grid: an
interpolation of the road's heights, an irregular foot line and a peak behind the view point,
smoothed; the Kolli detail away from the road; then the road's benches cut in (laterite cuts at 1.6
rise per metre above the road, starting 4.8 m beyond its edge, a drain and shoulder; fill banks at
1.15 below). The shoulder matters: with the cut starting at the edge, terrain cells reaching over the
edge rose up to 6 m above the road and caught a bus's front corner at hairpin 5 (pytest
`test_no_terrain_triangle_rises_over_the_road`). `tools/hill/build_hill.py` turns it into
meshes in Blender (bpy 5.3) — terrain with vertex colours (laterite cuts, fill, scrub, forest, rock),
decimated by Blender's collapse modifier away from the road's edges; the road ribbon with skirts;
parapets, rails, chevrons, plates, the view point, boulders, two tree models — and exports
`assets/hill/kurinji_hill.glb` (4.9 MB, 82k faces), the textures and the data file. Run:

```bash
pip install bpy scipy pillow          # Blender as a Python module (5.3), or use blender -b -P
python3 tools/hill/fetch_reference.py # once: the Kolli Hills patch (committed)
python3 tools/hill/build_hill.py
```

## In the game
- `HillData` (`src/game_world/hill/`, pure): the file; points, grades, curvature, lanes (India
  drives on the left), nearest point.
- `HillView` (`src/game_engine/hill/`): loads the model on a worker thread, replaces its materials,
  adds the colliders (terrain, road, pad, parapets, rails) as `ConcavePolygonShape3D` pieces of at
  most 1,200 triangles cut on a 120 m grid, one per physics step (the city's ground is one flat plane
  that cannot rise, G-55, so the hill is a body laid over it); trees as MultiMeshes in 200 m blocks;
  the plates' words through `Tr` (re-written when the language changes).
- `HillTraffic` (`src/ai/`, pure): 12 vehicles (cars, two-wheelers, autos, mofussil buses, goods
  carriers) with the prototype's rules: speed lost on a climb by weight class, holding back coming
  down, bend speed from the radius with braking ahead, no overtaking (they queue behind the vehicle
  ahead or the player), and coming back from the foot and the view point out of the player's sight.
- `HillWiring` (`src/app/hill_wiring/`): shows the hill within 2.5 km, frees it beyond 3.2 km, runs
  the traffic with the usual `TrafficVehicleView`s, and greets the player at the foot of the ghat road.

## Tests
`tests/unit/test_hill_data.gd` (grades, bends, levels, smoothness, lanes, placement),
`tests/unit/test_hill_traffic.gd` (ten minutes of traffic, heavy vehicles, queueing behind the player),
`tests/scene/test_hill_driving.gd` (colliders at the data's height; a car and a bus climb all 14
hairpins, a two-wheeler and an auto the steepest kilometre, a car and a bus come down under control;
game time runs 8 times the clock there, with 480 physics ticks a second so each step is still 1/60 s,
G-892), `tools/hill/test_hill_layout.py` (pytest). `HILL_DEBUG=1` prints the drive and what the
vehicle touches (the hill's bodies are named after their model mesh, e.g. `terrain_142`).
Screenshots: `tests/tools/hill_shot.gd --view=aerial|bends|road|foot|top`.

## Not done yet
- The map and minimap do not draw the ghat road and navigation cannot route to it (they read the
  OSM roads only).
- City traffic on the primary road does not turn into the foot road; the hill's own traffic appears
  and leaves at the junction when the player is not looking.
- The waterfall from the approved prototype (Thendral Falls) is not built: next step.
- About 2,500 trees as MultiMeshes and 210k primitives in view from the bends: not yet measured on a
  phone.
- Seen in the Compatibility renderer under xvfb only; not on a phone. No LODs of its own beyond
  Godot's generated ones.
