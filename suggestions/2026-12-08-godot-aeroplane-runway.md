# Godot: what a flyable aeroplane would need (not built)

Date: 8 Dec 2026. Status: proposed, not built (owner's request of 8 Dec: "the aeroplane needs a
runway: do not build it now; write down what it would take"). Decision note: G-1503 in
`godot-chennai/docs/technical-decisions.md`.

The model exists and is unused: `godot-chennai/assets/aircraft/light_aircraft.glb` with LOD 1 and
LOD 2 (6.5k / 1.9k / 340 triangles), and `light_aircraft.json` (11.1 m span, 8.5 m long, 1,110 kg
at most, estimated rotate 28 m/s, cruise 58 m/s, stall 24 m/s). The helicopter (G-1502) can land
anywhere flat; an aeroplane cannot. That is the whole difference, and it brings five pieces of work.

## 1. A runway in the world
- **Where.** Chennai International Airport (Meenambakkam) is about 15 km south-west of the start
  area. The map pipeline already parses OSM `aeroway=*` (runways, taxiways, aprons, helipads:
  `tools/geo/chennai_geo/osm_parse.py`, the `Aeroway` model in `model.py`), but nothing is exported
  to the game yet, and the current city data does not stream that far as a playable area.
- **Option A (recommended): the real airport.** Export the aeroways into the city data, draw runway
  and taxiway surfaces (markings from a small atlas: threshold bars, centre line, numbers), keep
  buildings, trees and poles off them in the chunk builder, and give them flat colliders. Runway
  07/25 is about 3.7 km long; one usable stretch of 1.2-1.5 km is enough for a light aircraft.
- **Option B: a small invented airstrip** on open ground nearer the start (600-800 m of flat
  ground, clearly invented, described as invented in the credits). Faster, but nothing like
  Chennai has one in the city.
- Either way the strip must be flat within a few centimetres along its length (the ground mesh is
  sampled from heights; a runway needs its own flattened band) and kept clear of traffic (a fence
  or the airport boundary, with no AI roads crossing it).

## 2. A flight model with lift and stall
- Unlike the helicopter's arcade hover (`HeliFlight`), an aeroplane needs speed to fly:
  lift grows with airspeed squared and angle of attack, stalls past a critical angle or below the
  stall speed, drag grows with speed, thrust from a throttle. A ground roll with wheel friction,
  rotation at about 28 m/s, a climb, a descent, a flare and a touchdown under about 3 m/s sink.
- Arcade-realistic is enough: pitch and roll from the stick, yaw coordinated automatically, an
  auto-level when the stick is released, a stall warning (sound and HUD) before the stall, and a
  recovery that is forgiving. About 2-3 days with tests (pure model like `HeliFlight`, then a
  body like `PlayerHeli`).

## 3. Streaming and drawing at height and speed
- At 58 m/s cruise the player crosses a 250 m chunk in about 4 s; at 150-300 m height the view
  reaches several kilometres. The street ring loaded round the player today (and the helicopter's
  ceiling of 80-150 m, G-1502) is far too small for that.
- Needed: the far-city layer in the brief (MIGRATION_PROMPT §11): a very cheap, pre-baked model of
  the whole city (ground colours, building blocks merged per few square kilometres, no props, no
  people) drawn beyond the streamed ring, and streaming that drops the street detail while flying
  high (no walkers, no traffic, no dressing loaded under an aeroplane at 200 m). This is the
  largest piece: about a week, and it must be measured on the phone (Adreno 613, GPU-bound at
  about 26 FPS today) before it is accepted.

## 4. Controls, camera and the rules
- Touch: the stick for pitch and roll (as the helicopter's), a throttle slider instead of UP and
  DOWN, flaps and wheel brakes as small buttons; GET OUT only stopped on the ground. Pad and keys
  as the helicopter's. A chase camera farther back (25-30 m) and a cockpit view.
- Rules: a crash anywhere off the runway at speed; police and the helicopter do not chase an
  aeroplane in the air (or the Wanted level freezes while flying); no aeroplane over the sea edge.

## 5. Phone budget
- Measure before accepting: one more aircraft model (LOD 1 only on phones), the far-city layer's
  draw calls (target: under 40 extra) and memory (target: under 60 MB), and the APK size (the far
  layer as a compressed mesh, well under the 400 MB limit).

## Estimate
About two to three weeks in all: the runway (2-3 days for option A, 1 day for B), the flight model
(2-3 days), the far-city layer and streaming at height (a week, the risky part), controls, camera,
sound and tests (2-3 days), phone measurement and tuning (2 days). The far-city layer would also
let the helicopter's ceiling rise.
