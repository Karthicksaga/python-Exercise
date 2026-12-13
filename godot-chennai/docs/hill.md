# Kurinji Hill, its ghat road and Thendral Falls (G-890…G-894)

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
  a 17 m paved pad, a railing and a stone shelter at the view point; 2,516 trees with about 5,000
  undergrowth plants, 160 boulders.
- **The city's own look (G-893, the owner's correction):** the trees are the city's tree kit (tamarind,
  neem, palmyra, mango, rain tree, gulmohar, peepal and the approved peepal model, banyan, casuarina,
  scrub, grass, croton, oleander); the road is drawn with the city's ground material (asphalt, paint,
  laterite sides, paving on the view point); the slopes with the same atlas's grass, laterite and earth.

## Thendral Falls (G-894)
A paved bay leaves hairpin 6's outer edge (153 m up) to a pool under a 15 m rock cliff, with a stream
above the lip and the overflow running down the slope; boulders, a rope of floats and a stone bench by
the water, a name board in the bay. The pool is the city's water; the falling water and streams scroll
(`falls_water.gdshader`) with mist at the foot. The flow follows the season (full November to January,
a thin flow otherwise, `FallsRules`); on foot by the bench, standing still, calm builds over 25 s, with
a word on arriving and when rested. The water's sound is two synthesised loops (G-897, G-1918): `bed.falls` at the pool (roar, spray,
landing water, splashes and bubbles, 16 s) and `bed.falls_far` from the top of the drop (a low rumble
heard up to 450 m down the valley, 20 s); both follow the month's flow.

## How it is built
`tools/hill/hill_layout.py` (numpy/scipy) lays out the centre line (circles of the hairpins joined by
their tangents), integrates the grades into heights and makes the terrain on a 3 m grid: an
interpolation of the road's heights, an irregular foot line and a peak behind the view point,
smoothed; the Kolli detail away from the road; then the road's benches cut in (laterite cuts at 1.6
rise per metre above the road, starting 4.8 m beyond its edge, a drain and shoulder; fill banks at
1.15 below). The shoulder matters: with the cut starting at the edge, terrain cells reaching over the
edge rose up to 6 m above the road and caught a bus's front corner at hairpin 5 (pytest
`test_no_terrain_triangle_rises_over_the_road`). `tools/hill/build_hill.py` turns it into
meshes in Blender (bpy 5.3) — terrain whose vertex colours are the weights of the city's ground tiles
(laterite, rock, forest floor), decimated by Blender's collapse modifier away from the road's edges; the
road ribbon with skirts and the paint, with UVs into the city's ground atlas; parapets, rails,
chevrons, plates, the view point, boulders — and exports `assets/hill/kurinji_hill.glb` (6.6 MB),
the chevron texture and the data file (tree spots and undergrowth places). Run:

```bash
pip install bpy scipy pillow          # Blender as a Python module (5.3), or use blender -b -P
python3 tools/hill/fetch_reference.py # once: the Kolli Hills patch (committed)
python3 tools/hill/build_hill.py
```

## In the game
- `HillData` (`src/game_world/hill/`, pure): the file; points, grades, curvature, lanes (India
  drives on the left), nearest point.
- `HillView` (`src/game_engine/hill/`): loads the model on a worker thread, gives the road the city's
  ground material and the slopes `hill_terrain.gdshader`, plants the city's tree kit (`plant`),
  adds the colliders (terrain, road, pad, parapets, rails) as `ConcavePolygonShape3D` pieces of at
  most 1,200 triangles cut on a 120 m grid, one per physics step (the city's ground is one flat plane
  that cannot rise, G-55, so the hill is a body laid over it); trees as `TreeBatch`es in 100 m blocks
  plus far copies at the kit's last LOD to 2.4 km; the plates' words through `Tr`.
- `HillTraffic` (`src/ai/`, pure): 12 vehicles (cars, two-wheelers, autos, mofussil buses, goods
  carriers) with the prototype's rules: speed lost on a climb by weight class, holding back coming
  down, bend speed from the radius with braking ahead, no overtaking (they queue behind the vehicle
  ahead or the player), and coming back from the foot and the view point out of the player's sight.
- `HillWiring` (`src/app/hill_wiring/`): passes `CityWorld`'s tree kit and ground material, shows the
  hill within 2.5 km, frees it beyond 3.2 km, runs
  the traffic with the usual `TrafficVehicleView`s, and greets the player at the foot of the ghat road.

## Animals, nature and the view point (G-895, G-896)
The project's own animals live on the hill (`HillAnimals`, app): cattle, a buffalo, goats, hens and a
dog in a meadow by the foot road, cattle and a goat in a glade higher up, goats on the steep slopes near
the top, street dogs about the falls bay, a pony for rides, a pet dog and cats on the view point's pad.
Their zones come from the Blender script (`hill_layout.animal_zones`, in the data file's `animals`),
each with a height grid so feet stay on the slope. Crows and mynas perch on the railing, the shelter
roof and by the pool, crows wheel over the valley and the falls, and a fish leaps in the pool now and
then. The slopes carry denser trees and more undergrowth with oleander and bougainvillea.

From the view point the haze opens (`CityEnvironment.view_reach`, set by `ViewPointRules` from the
visitor's height on the hill) and the hilltop is open grass, so the bends below and the plain show; the
plain is a sheet of forest floor under the city's ground with the city kit's far trees on it.

## On the maps (G-898)
The Kurinji Ghat Road is on the minimap, the full map and the router (`ExtraRoads`, registered by
`HillWiring.register_on_maps`); the view point and Thendral Falls can be searched for and routed to.

## Phone check (G-899)
`tests/tools/hill_phone_check.gd` measures the hill in the real game against a city street: the hill
costs less at every spot (numbers in `technical-decisions.md` G-899). Not yet run on a phone.

## Tests
`tests/unit/test_hill_data.gd` (grades, bends, levels, smoothness, lanes, placement),
`tests/unit/test_hill_traffic.gd` (ten minutes of traffic, heavy vehicles, queueing behind the player),
`tests/unit/test_falls_rules.gd` (the season, resting), `tests/unit/test_view_point_rules.gd` (the haze opening with height),
`tests/scene/test_hill_driving.gd` (colliders at the data's height; a car and a bus climb all 14
hairpins, a two-wheeler and an auto the steepest kilometre, a car and a bus come down under control;
the falls' bay, pool, water and mist; a visitor resting by the pool; the animals on their ground and the open view at the top;
game time runs 8 times the clock there, with 480 physics ticks a second so each step is still 1/60 s,
G-892), `tools/hill/test_hill_layout.py` (pytest). `HILL_DEBUG=1` prints the drive and what the
vehicle touches (the hill's bodies are named after their model mesh, e.g. `terrain_142`).
Screenshots: `tests/tools/hill_shot.gd --view=aerial|bends|road|foot|top|upper|falls|falls_bay|meadow|glade|goat_slope|pad|viewpoint [--hour=21]`.

## Not done yet
- City traffic on the primary road does not turn into the foot road; the hill's own traffic appears
  and leaves at the junction when the player is not looking.
- The falls' sound is synthesised: a real waterfall recording would be better. Resting gives no
  reward (the owner has not asked for one). The game has no calendar, so the flow follows the
  device's month.
- About 2,500 trees and 5,000 undergrowth plants: from the bends about 480 draw calls and 310k
  primitives in the Compatibility renderer; not yet measured on a phone (the far tree copies and the
  undergrowth are the first things to thin if it is slow).
- Seen in the Compatibility renderer under xvfb only; not on a phone. No LODs of its own beyond
  Godot's generated ones.
