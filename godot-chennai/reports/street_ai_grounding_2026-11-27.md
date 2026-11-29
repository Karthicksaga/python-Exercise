# Street AI and grounding: root causes, fixes and evidence (27 Nov 2026)

Report for the owner's two screenshots of 27 Nov: a pedestrian apparently floating at the start
junction with a red car across the zebra and traffic queued behind it, and people at a platform
with their feet off the surface. Decisions G-530 to G-533 in `docs/technical-decisions.md`. Open
issues: `../../suggestions/2026-11-27-godot-street-ai-and-grounding-open-issues.md`.

## 1. What was measured before anything was changed

Three tools were written first and run on the unchanged tree (all headless, Godot 4.7.2, Windows):

| Tool | What it measures |
|---|---|
| `tests/tools/feet_audit.gd` | Every cast model: lowest sole vertex over its idle, walk, run, talk and sit clips, as `PersonView` draws it |
| `tests/tools/ai_audit.gd` | Five game minutes of the pure street AI (`AiPopulation`) at the real start, with the player and the parked vehicles as obstacles: stuck, overlapping, blocking, jaywalking, in-building, run-over, bad-spawn counts with positions |
| `tests/tools/ground_audit.gd` | The running city (`CityWorld` + `CityLife` + a player body) at the start: each figure's origin height against the top of the triangles actually drawn under it (`tests/support/mesh_probe.gd`), for the current placement and the old one |

Findings:
- **Models and animation are not the cause.** 70 models, 350 clip rows: the lowest sole stays
  within +2.7 / −0.2 cm of the figure's origin in every clip. Three workers' boots hovered 2.6 cm
  because the rest sole offset was clamped at zero.
- **Placement height was the cause.** Against the drawn triangles round the start: walkers off by
  4.0 cm on average (worst 9.8 cm sunk, 34 of 62 more than 3 cm off), crowd 5.0 cm (worst 12 cm),
  the three realistic NPCs 8.3 cm, the player's figure 7.4 cm. People were lifted 12 cm beside any
  main road whether or not the footpath slab is drawn there (it is cut at junction approaches,
  bus stops and road ends, and absent on Low quality), and everyone with a physics body stood on
  the flat physics plane 6–12 cm under the drawn carriageway or slab.
- **The start junction jammed itself.** The Three.js parking point of the start car snapped to the
  kerb inside the first junction, across the zebra (3.8 m from the node). Two walkers blocked by
  it had no recovery and stood on the zebra for the whole five minutes; a standing walker kept the
  crossing "busy", so traffic waited at the stop line for good and the junction filled. Vehicles
  behind an obstacle would not pass while any vehicle faced them within 35 m, including a stopped
  one; vehicles entered junctions they could not leave; walkers of dual carriageways walked on the
  neighbouring carriageway (their verge lies inside it) and through buildings over the verge.

Before, five minutes at the start (agent-seconds unless noted):

| Metric | Before |
|---|---|
| Vehicles stuck > 20 s (not at a light) | 45 |
| Vehicles standing in a junction | 1,599 |
| Vehicles standing on a zebra | 775 |
| Walkers on a carriageway > 9 m from a crossing | 436 |
| Walkers stuck > 20 s | 1,131 |
| Walkers inside a building | 292 |
| Walker inside a vehicle (steps) | 17 |
| Agents placed over something | 7 |
| Walker pairs within 35 cm (steps) | 5,685 |

## 2. Fixes (files)

- `src/game_engine/city/ground_surface.gd` (new), `ground_meshes.gd`, `detail_meshes.gd`,
  `chunk_builder.gd`, `src/game_world/city/city_world.gd`: the drawn-ground height (G-530).
- `src/app/city_life/city_life.gd`: walkers and crowd placed by it (cached per figure); the
  buildings snapshot for the AI thread's `solid`; NPCs handed the ground; first placement given
  the obstacles.
- `src/player/chennai_npc/chennai_npc.gd`: model lifted onto the drawn surface; stuck watchdog
  (gives up a leg after 3 s without progress).
- `src/player/player_controller.gd`, `src/app/main.gd`: the player's figure lifted onto the drawn
  surface (physics unchanged; reset when boarding a vehicle).
- `src/player/people/people_pool.gd`: rest sole offset no longer clamped.
- `src/ai/agent_system.gd`, `agent_presets.gd`, `ai_population.gd`: walker side choice, raised
  roads, blocked recovery, pass rules, reverse-and-retry, corridor check, box rule, standing
  claims, crossing occupancy, spawn checks (G-531, G-533).
- `src/app/parked_vehicles/parking_spots.gd`, `parked_vehicles.gd`: spots slide out of junctions
  (G-532).
- Tests: `tests/unit/test_ground_surface.gd`, `tests/scene/test_street_grounding.gd`, five new
  cases in `tests/unit/test_ai_traffic.gd`, `tests/support/mesh_probe.gd`; tools above plus
  `tests/tools/play_shot.gd` (real-game screenshots after play begins).

## 3. After

Same tools, same place, same seed:

| Metric | Before | After |
|---|---|---|
| Vehicles stuck > 20 s | 45 | 0 |
| Vehicles standing in a junction | 1,599 | 11 |
| Vehicles standing on a zebra | 775 | 2 |
| Walkers on a carriageway > 9 m from a crossing | 436 | 3 |
| Walkers stuck > 20 s | 1,131 | 0 |
| Walkers inside a building | 292 | 34 |
| Walker inside a vehicle (steps) | 17 | 0 |
| Agents placed over something | 7 | 0 |
| Walker pairs within 35 cm (steps) | 5,685 | 455 |
| Vehicle pairs overlapping (steps, of 9,000) | 14 | 46 |

Vehicle overlaps are brief merges of moving vehicles at one unsignalled junction (open issue 6).
Parked start vehicles: the car moved from 3.8 m to 14.7 m from the junction (10 m from the zebra),
the auto from 8.6 m to 13.5 m.

Foot-to-ground error against the drawn triangles (`ground_audit`, 18:00, 4 samples):

| Who | Before: mean abs / worst / off by > 3 cm | After: mean abs / worst / off |
|---|---|---|
| Walkers (62) | 4.0 cm / −9.8 cm / 34 | 0.2 cm / +3.7 cm / 2 |
| Crowd (20) | 5.0 cm / −12.0 cm / 11 | 0.0 cm / 0.0 cm / 0 |
| Realistic NPCs (12) | 8.3 cm / −11.9 cm / 12 | 0.0 cm / 0.0 cm / 0 |
| Player figure (4) | 7.4 cm / −7.4 cm / 4 | 0.0 cm / 0.0 cm / 0 |

The two walkers 3.7 cm high stood on the carriageway's edge where the ribbon meets the verge.

Screenshots (not committed; regenerate with the tools): `tests/out/shots/after_play_6s.png`,
`after_play_20s.png`, `after_play_40s.png`, `after_play_70s.png` (the real game at the start,
`play_shot.gd`) and `after_spawn_life.png` (`ground_audit.gd` with a display). The crossing is
clear, the start car stands up the road, walkers cross on the zebra with their feet on it.

## 4. Tests run

- `./run_tests.sh --filter=test_ai_`: 23 tests, 2,229 assertions, pass (18 existing + 5 new).
- `--filter=test_ground_surface`: 2 tests, pass (15,625 grid points, one off by 3.5 cm).
- `--filter=test_street_grounding`: pass (everyone drawn within 4 cm; 0.0–0.3 cm on average).
- Scene regressions touching traffic, people, vehicles and platforms: see `docs/handoff.md`.
- Not run: the whole suite end to end on Windows (see the open issues); nothing on a phone.

## 5. Not tested

No phone or emulator run. Performance was not measured on a device; the added cost is one
drawn-ground query per drawn figure per 20 cm moved and one per NPC and the player per physics
step, plus the walker's verge checks per stretch (the AI thread). The five-minute audit's AI step
cost did not change measurably (46 s for 9,000 steps including the audit's own checks).
