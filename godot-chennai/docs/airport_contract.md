# Airport, aeroplanes and air traffic control: shared contract (11 Dec 2026)

Owner's brief (11 Dec): build Chennai's airport with proper runways; aeroplanes that really fly (lift, stall,
takeoff, landing), enter and leave (door opens, sounds), collide with things; more aeroplanes; the player can fly
over Chennai and park; **proper runway/air traffic controllers**. Collision/physics of the ground game is another
agent's job: do not touch it. Supersedes the "not built" note G-1503 (`suggestions/2026-12-08-godot-aeroplane-runway.md`).

Work is split in three parts that meet only through the interfaces below. Scene positions go through `WorldOrigin`;
data is in world metres (+X east, -Z north), headings in degrees clockwise from north (0 = -Z, 90 = +X).

## Part A: flight (`src/vehicles/aircraft/`)
`PlaneFlight` (pure, RefCounted, like `HeliFlight`) and `PlayerPlane` (CharacterBody3D body like `PlayerHeli`), `PlaneModel`.
Models exist: `assets/aircraft/light_aircraft*.glb` (+`.json`), `airliner*.glb` (+`.json`). Public API other parts rely on:
```
class PlaneFlight: static func for_type(type: StringName) -> PlaneFlight   # &"light", &"airliner"
  var velocity: Vector3; var yaw: float; var pitch: float; var roll: float; var throttle: float (0..1)
  var on_ground: bool; var gear_down: bool; var flaps: int (0..2); var brakes: float (0..1); var stalled: bool
  var airspeed: float; var engine_on: bool
  func step(dt: float, stick: Vector2 /*x roll right, y pitch (pull = +)*/, rudder: float, agl: float) -> Vector3
  signal-free; events are read from `last_event: StringName` (&"", &"stall_warning", &"stall", &"touchdown", &"hard_landing", &"crash", &"takeoff")
  static func v_rotate(type) -> float; static func v_stall(type) -> float
class PlayerPlane (CharacterBody3D): static func create(type: StringName, paint: Color) -> PlayerPlane
  var flight: PlaneFlight; var stick: Vector2; var rudder: float; var seat: Node3D
  func park(at: Vector3, heading_rad: float); signals bumped(strength), crashed(at, speed), landed, lifted_off
  func open_doors(open: bool) (door animation + `door_changed(open)` signal)
```
Plus `PlaneAutopilot` (pure): follows a `Array[Vector3]` path on the ground (taxi), and does takeoff roll, climb, circuit, approach
and landing on a runway given by `AirportData` (used for AI traffic).

## Part B: airport world (`src/game_world/airport/`, `src/game_engine/airport/`, `tools/geo/`)
`tools/geo/export_airports.py` reads `world/tiles/*/tile.json` (`aeroways`, plus area kinds `apron`/`aerodrome`) and writes
`data/airport/airports.json` (checked in, small). Runtime reader `AirportData` (RefCounted, pure; `AirportData.load_default()`):
```
airports: Array[Dictionary] each {
  id: "MAA", name: "Chennai International Airport", elevation_m: float,
  runways: [ { ref: "07/25", width: float, length: float, surface: "asphalt",
               ends: [ {ident: "07", threshold: Vector2 (x,z, displaced by `displaced_m`), heading_deg: float, displaced_m: float},
                       {ident: "25", ...} ] ,
               center_a: Vector2, center_b: Vector2 } ],           # straight line fitted to the mapped centreline
  taxiways: [ { points: [Vector2], width: float, name: String } ],  # centrelines, joined into a graph
  aprons: [ { outline: [Vector2] } ], gates: [ { pos: Vector2, heading_deg: float, ref: String } ],
  holding_points: [ { pos: Vector2, runway_ident: "07" } ], terminals/hangars: [ {outline, name} ],
  tower: {pos: Vector2}, windsocks: [Vector2] }
func taxi_graph() -> Dictionary (nodes: Array[Vector2], edges: Array[[int,int]]), func route(from: Vector2, to: Vector2) -> Array[Vector2]
func runway(ident: String) -> Dictionary; func runway_at(p: Vector2, margin: float) -> Dictionary ({} when none)
```
`AirportLayer` (Node3D in `CityWorld`, built on worker/time-sliced): runway/taxiway/apron surfaces with markings (threshold bars,
numbers, centreline, edge lines, touchdown zone), lights at night, windsock, control tower, flat colliders on layer WORLD, buildings,
trees, poles and traffic kept off them. Runways must be flat to a few cm along their length.
Also `AirportRegistry.nearest(p)` and a map/minimap hook if cheap. Three airfields exist in the data: Chennai Intl, Tambaram AFS, Cholavaram.

## Part C: air traffic control (`src/aviation/atc/`, pure logic, no scene access)
`Tower` (one per airport) is the runway/air traffic controller. Aircraft (player or AI) are `AtcAircraft` records
`{id, callsign, kind: &"player"|&"ai", pos: Vector3, heading_deg, speed, on_ground, phase}` the wiring updates every frame.
```
class Tower: func _init(airport: Dictionary); func update(dt: float, aircraft: Array[AtcAircraft]) -> void
  func request(id, request: StringName)   # &"taxi", &"takeoff", &"landing", &"pushback", &"go_around", &"vacate"
  func clearance_for(id) -> Dictionary   # {kind: &"hold_short"|&"taxi_via"|&"line_up"|&"cleared_takeoff"|&"cleared_land"|&"go_around"|&"hold_position"|&"vacated", runway: "07", route: Array[Vector2], text: String}
  var active_runway: String (wind-based, from `Weather` wind or a given vector); func set_wind(dir_deg, speed)
  signal-free: `messages: Array[Dictionary]` drained by `take_messages()` -> {from: "tower"|callsign, text, kind}
```
Rules: one aircraft on a runway at a time (occupancy), landing has priority over takeoff, 2-minute-style separation scaled to
game scale (departure only when the arrival is more than N seconds out), runway chosen into the wind, taxi routes by the
taxi graph avoiding other taxiing aircraft (hold short), go-around when the runway is not clear, incursion warning to the
player who enters an occupied runway, `AiTraffic` scheduler that spawns arrivals/departures with `PlaneAutopilot`.
Messages are plain English text keys (`atc.*`) for HUD radio lines (+ a synthesised radio-crackle voice stand-in in audio).

## Part D: integration (coordinator, after A-C): `FlightWiring` for the plane (board by door, throttle slider, flaps,
brakes, gear), chase/cockpit camera, HUD (airspeed, altitude, stall, ATC radio panel), sounds (engine, flaps, gear, doors,
stall horn, touchdown chirp, radio), Wanted-level rules, minimap, tests, docs/G-numbers.

## Rules for all parts
Read `AGENTS.md` first (typed GDScript, tests in game time, licences, i18n, original content only, no brand names: the
real airport's name appears in OSM data, keep names generic in UI text ("Chennai Airport"), no airline brands/liveries).
Godot 4.7.2 binary: `/tmp/claude-0/s/559903231390/scratchpad/godot/Godot_v4.7.2-stable_linux.x86_64` (`export GODOT=...`), run tests with
`GODOT=... SKIP_IMPORT=1 ./run_tests.sh --filter=name` after one `--headless --import --path .` (copy `.godot/` from the main
checkout to a fresh worktree to skip the 2-minute import). Never edit `chennai-open-world/` or hop folders. Commit in your own
worktree branch (no push, no master). Report: files, tests run and their results, what is left.
