# Handoff

Newest entry last. Say who you are (branch), what you did, what is next and what is weak.

## Foundation (phase 0), branch `agent/godot-foundation`, 23 Nov 2026
**Done.** Project skeleton, module layout as the Three.js game, boot flow (loading → title →
play on an empty test ground with a debug HUD), byte-for-byte data and asset sync with licence
rows, the world reader with a format-version check behind the `WorldSource` interface, the
floating origin, a headless test runner (21 tests), CI with import, tests, Android APK and an
emulator smoke run. Decisions G-1…G-9 in `technical-decisions.md`.

**For the World agent (wave 2).**
- Read the city only through `WorldSource` (`FileWorldSource` today). Call `open()`,
  `read_chunk()` and `roads_near()` on worker threads (`BackgroundTask`); they return plain data.
  Build chunk meshes with `SurfaceTool`/`ArrayMesh` off the main thread around `ChunkData.centre`,
  add a chunk only when complete, a few ms per frame.
- Put streamed content and the player in the group `WorldOrigin.GROUP` and call
  `WorldOrigin.follow(player_position)` from the player's step; convert data with
  `WorldOrigin.to_scene(Vector2(x, z), y)`.
- Replace `src/app/test_world/` with the streamed city; keep printing `[boot] play` when the
  player can move (the emulator smoke test waits for it), and keep the loading steps honest
  (add steps to `Main.STEPS`, each real work).
- `roads_near()` is a linear scan; keep roads per chunk (`roadSpansByChunk`) for streaming.

**CI.** Green on `agent/godot-foundation` (run 45185128445): tests, the `godot-chennai-apk`
artifact, emulator smoke. The first emulator runs stalled: the emulator's Vulkan failed to
present and the main loop stopped; with guest Vulkan off, Godot's own switch to OpenGL worked
once and then lost the app on the next run. The smoke APK now starts on the Compatibility
renderer itself, so the emulator tests booting, data and flow, not the Mobile renderer.

**Weak or not done.**
- The test ground is deliberately empty: no city meshes, no player, no touch joystick yet.
- 640×320 screens get readable but small text (14 at 0.7 scale ≈ 10 px).
- The Mobile (Vulkan) renderer has not run anywhere real yet: the CI emulator cannot present
  with Vulkan, and Godot's automatic Vulkan-to-OpenGL switch was unreliable there. First check
  on the owner's phone (Adreno 613).
- The frame watchdog is not covered by a test (it would need a deliberately stalled main loop).
- The APK carries every synced asset (about 50 MB of data, mostly the legacy cast) although
  phase 0 uses none of the models.
- Safe-area insets are coded but only real on a phone with a notch; untested there.


<!-- Data agent section. Other agents append their own sections. -->

## Data (tools/geo, world format 2)

Where things are:
- Tools: `tools/geo/chennai_geo/` (`cli.py` is the entry point; `world.py` the builder;
  `codec_v2.py`/`writer.py` the format; `codec_v1.py` today's format; `fusion.py` phase 2).
  Tests: `tools/geo/run_tests.sh`. Format spec: `docs/world-format.md`. Decisions G-20 to G-29.
- Data: `world/` (committed game data), `data/MANIFEST.json`, `data/boundary/world-boundary.geojson`;
  downloads go to `data/raw/` (git-ignored). `tools/geo/` and `data/` carry a `.gdignore` so
  Godot doesn't scan them.

To rebuild: `docs/world-format.md` §7 (venv with `requirements.txt`, `apt-get install
osmium-tool`, then `fetch`, `clip`, `build --max-ring 3`, `run_tests.sh`). About 2.5 min and 3 GB
RAM for the whole world.

For the World agent writing the GDScript reader of format 2:
- Read `world.json`, check `format == 2`, take grid, tile size and rings from it (never constants).
- Stream tiles around the player: `tile.json` (chunk table with pack offsets), `roads.bin`
  (pieces: join by road id and piece; neighbouring pieces share their end point), then chunk
  records by `FileAccess.seek(offset)` into `chunks.bin`. `areas.bin` is for the map/far layer.
- The chunk record is today's record plus fields; Foundation's `WorldCodec` (v1) can be extended
  with a `format == 2` branch. Today's chunk (c, r) = (c + 107, r + 225); same centres.
- Export filter: the APK must include `world/**/*.json` and `*.bin` (non-resource files).
- Size per tile: 0.1–2.5 MB; the densest tile (city centre) about 2.5 MB of chunks plus about
  1 MB roads.

Hosts needed for phase 2 (fusion), to ask the owner to allow:
- Overture buildings (GeoParquet, read with DuckDB `httpfs`/`spatial` and a bbox filter):
  `overturemaps-us-west-2.s3.us-west-2.amazonaws.com` (or the Azure mirror
  `overturemapswestus2.blob.core.windows.net`), `extensions.duckdb.org` (DuckDB's spatial and
  httpfs extensions), and `docs.overturemaps.org`/`stac.overturemaps.org` to pin a release.
  `duckdb` itself comes from PyPI (already allowed).
- Google Open Buildings 2.5D Temporal (heights raster): an Earth Engine export, needing
  `earthengine.googleapis.com`, `oauth2.googleapis.com`, `accounts.google.com` and an Earth
  Engine account, with the export landing in `storage.googleapis.com` (a GCS bucket) or Drive;
  or the owner exports it once and puts the GeoTIFF on an allowed host. Open Buildings v3
  polygons (only if Overture lacks them): `storage.googleapis.com` (bucket `open-buildings-data`).
- `rasterio` (PyPI) for reading the GeoTIFF.

Weak or not done:
- Fusion not run: rings 2–3 have only 15,345 OSM buildings for about 3,000 km² of towns and
  villages; those areas look empty until Overture is fused in. Heights are 97.8 % estimated.
- Archetypes: the byte is there (0 = unassigned); no archetype rules yet.
- Rail (`rail.json`) not rebuilt for the region; today's `rail.json` (Beach–Tambaram) still
  applies to ring 0 only. Rivers (waterway lines) and the Buckingham Canal as lines are not kept
  (water polygons are).
- Areas: big rural landuse is thin in OSM (farmland 136 polygons); the rural look will need a
  default ground plus scrub/paddy texture by rule, not data.
- The sea is one coastline chain (16 ways joined); islands and the Pulicat lagoon mouths are not
  special-cased. The outline is fine for drawing water, not for exact shore physics.
- Region tiles hold areas and aeroways by their centre; a reader drawing a tile edge must also
  look at the neighbouring tile's `areas.bin`.
- Equirectangular scale at the world's edges (about 50 km from the origin) is slightly off true
  distance (estimate 0.4 %); consistent for game data, wrong for survey use.
- The format-2 ring-0 world is 1.4× today's bytes; if phone storage matters, provenance could
  move to a per-tile side table.


## Rules (agent/godot-rules): where I left off
- **Wired:** the 251 rules cases live in `tests/unit/rules/` and run in Foundation's `./run_tests.sh`
  (and so in CI); the separate runner is gone. Merged with Foundation + Data; all scripts compile
  under the project's warnings-as-errors.
- **Class names to check for clashes** with other agents: `MissionData`, `MissionRunner`,
  `JobData`, `JobRunner`, `FareStop`, `GoodsStop`, `ShareShift`, `RouteLine`, `Chase`, `Life`,
  `StoryRunner`, `GameContent`, `SaveStore`, `Combat`, `CombatWorld`, `EnemySpot`, `Melee`,
  `Weapons`, `Arsenal`, `Gangs`, `PedestrianHits`, `Casualties`, `WeaponPickups`, `Wanted`,
  `PoliceFleet`, `Carjack`, `DistrictIndex`, `VisitedDistricts`, `RulesMath`,
  `SeededRandom`. There is one clock: Foundation's `GameClock` (my duplicate port was removed;
  `SaveStore` and the tests use `GameClock`). If the Data agent also ports `districts.ts`, keep
  one of the two.
- **Content is baked** (`src/missions/content/content.json`, G-41). Re-run
  `tools/rules/export_content.ts` (instructions in its header) when the world data or the TS
  content changes; once the Data agent's road reader exists, the placement in `content.ts` can be
  ported and the 5 map-checking content tests added.
- **Not done / weak:** the 5 map-dependent content tests; TD-28's numbers are still untuned by
  play (as in the TS game); the police cars' driving, search and spawn-point rules in `Police.ts`
  are game code with routing (`@cow/ai` Pursuit) and are not ported; crash thresholds
  (`vehicles/src/crash.ts`, TD-29) belong to the vehicles phase.

## Models (agent/godot-models)
State: every model in the brief is built, under budget and passing the model checks. See
`docs/vehicles.md` for the list, data model, budgets and how to rebuild.

To continue:
- Rebuild: `godot-chennai/tools/blender/vehicles/build_all.sh` (Blender 5.2.4 LTS and Godot 4.7.2
  on the PATH). To check only: `./run_tests.sh --filter=vehicle_models`
  (`tests/unit/test_vehicle_models.gd` runs `tests/models/model_checks.gd`, part of the CI run).
- Review screenshots: `tools/models/model_shot.gd` (the header has the command; xvfb, Compatibility
  renderer). Screenshots are not committed.
- The Three.js road vehicles are the sync's (`assets/vehicles/legacy/`, G-36); a new agent is
  redesigning the Tamil Nadu road vehicles and will replace them.
- Add a vehicle: write it in the matching script with `vkit` helpers. Give it named nodes and
  anchors, write its manifest (copy an existing one's fields), and add its kind's budget to
  `BUDGETS` in the test if it is a new kind.
- Next uses: Phase 2 (premium and race cars drivable; read `physics` and `pose` from the manifest),
  Phase 6 (trains on the line, MultiMesh per car type), Phase 6b (helicopter and aeroplanes).

Weak spots (also in `docs/vehicles.md`): simple car fronts and rears, stepped window outlines up
close, light trains (painted windows), cabins in the aircraft without gauges, the ported auto
over the car budget, and nothing seen on a phone.

## Player (phase 1), branch `agent/godot-player`, 23 Nov 2026
**Done.** `src/player/`: `PlayerController` (kinematic cylinder, Three.js movement rules,
kerb stepping), `HumanFigure` (any MPFB/Mixamo-named model, retargeted idle/walk/run in an
`AnimationTree` advanced in the physics step, arms settled, soles planted every step),
`Retarget`/`RigData`/`SoleSet`/`LocomotionClips` (retargeting on plain data, on a worker
thread, cached per skeleton), `PeopleManifest`, `FollowCamera` (orbit + chase, eases round
thin obstacles, clamps at walls), `PlayerRig` (body + camera + touch + keys),
`PlayerTestGround`; `src/ui/touch_controls/` (multi-touch stick, look, RUN, JUMP). Decisions
G-60…G-68 (G-69 free). Tests: `tests/unit/test_retarget.gd`, `tests/scene/test_human_figure.gd`,
`test_player.gd`, `test_touch_layout.gd`. Screenshots: regenerate with `tests/tools/player_screenshot.gd` into a scratch folder (never committed, AGENTS.md).

**To wire it into the game** (composition root): add a `PlayerRig` to the world, `await
rig.load_figure()` during loading (it retargets on a worker thread, about 0.25 s on a desktop),
then `rig.place(feet, yaw)`; hide `rig.controls` outside play; the rig makes its camera current.
Put the rig in `WorldOrigin.GROUP` and call `WorldOrigin.follow(rig.body.global_position)` from
the step (World agent), then `rig.camera.snap()` after a recentre. A new-cast person:
`rig.load_figure("res://assets/people/people.json", "<id>")`.

**For Vehicles.** `body.enter_vehicle(vehicle, seat_node)` / `body.exit_vehicle(feet, yaw)`;
while riding call `rig.camera.chase(velocity, heading, forward_speed, top_speed, dt)` each step
and set `rig.camera.reach` for the vehicle (Three.js: further for cars and buses);
`rig.camera.follow(vehicle_body)` to follow the vehicle instead of the player; the figure stays
shown for a seated pose (none yet). Layers: G-64.

**Weak or not done.**
- Not in `main.gd` yet (see above); the touch controls appear only with a `PlayerRig`.
- No jump or fall clip (the Three.js game had none either): in the air the gait clip plays at
  0.55×.
- Physics interpolation is off project-wide; the camera follows in the physics step, smooth at
  60 fps, but on a 90/120 Hz screen the view updates at 60 Hz. Turning interpolation on means
  the camera should read `get_global_transform_interpolated()` in `_process`.
- The step-up uses `test_move` probes on a cylinder body; checked on boxes, not on the real
  city's kerbs or stairs, or on slopes steeper than the ground.
- Retargeting cost (0.25 s desktop) is untested on the Adreno 613 phone; if it is slow, bake
  the clips per skeleton to a resource at build time.
- Only the default player model was exercised; Cast's new models must keep the Mixamo bone
  names (any prefix) and the A-pose for the retarget to apply.
- In the close-up the shoulders read slightly raised; arms are judged natural, hands relaxed,
  sandals flat on the ground.

## Emulator smoke made deterministic, branch `agent/godot-smoke`, 24 Nov 2026
**Root cause** of the intermittent `android-smoke`: an overlay change on the freshly booted
emulator changed every app's asset paths, Android relaunched the game's activity, and Godot
ended its own process (G-9, amended, with the log evidence). **Fix:** the smoke waits, bounded,
for the overlays and configuration to stay unchanged for 20 s before installing and before
launching (plus boot, managers, unlocked landscape screen, install broadcasts), follows the
game's pid, and prints the exit reason and the log before any relaunch on failure. To repeat
the check: *Run workflow* with `smoke_runs` = `1,2,3,4,5,6,7,8` (`smoke_settle` = `0` launches
the old way, without the waits).

## Cast (people)

### 23 Nov 2026, cast agent (branch `agent/godot-cast`)
Where things are: `docs/characters.md` (everything about the people), decisions G-10 … G-19 in
`docs/technical-decisions.md`, licences in `assets/LICENSES.md` (People section).

For the coordinator / Foundation, on merge:
- Wire `tests/people/test_people.gd` into the test runner: it is a `SceneTree` script that quits
  with 1 on failure and reads `res://assets/people/`, so in the real project it runs as
  `godot --headless --path godot-chennai --script res://tests/people/test_people.gd`; it needs no
  import step (it parses the GLBs with `GLTFDocument`). About 15 s for 60 people.
- `assets/people/sole_plant.gd` is a run-time helper the character scenes should call after
  their AnimationTree each frame (move it to `entities/` if your layout prefers; update the
  test's preload path).
- After import, set the five clips to loop (import script or `.import` `_subresources`).
- Do not commit the `.godot/` folder; `.glb.import` files will appear next to the GLBs once the
  real project imports them, which is fine.

Rebuilding needs Blender 5.2, MPFB 2.0.18 and the MakeHuman packs (steps in
`docs/characters.md`); in this container they are at `/opt/tools/` with MPFB's data folder linked
to `/opt/tools/mpfb-data`.

Next: props and the 10 uncast figures; better faces (more face targets per person, women's faces
softer); the player model (richer budget); real-device check of the skinned look on the Mobile
renderer (only the Compatibility renderer could be judged here).

### 24 Nov 2026, cast agent: review round and integration
- Merged `feat/godot-chennai` (Foundation, Data, Rules, Models); docs and licences keep every
  section. The 37 Three.js people stay in `assets/people/legacy/` (Foundation's sync).
- `tests/people/` is now a `TestCase` run by `tests/test_runner.gd` (`res://tests/people` added to
  `TEST_DIRS`), strictly typed; `./run_tests.sh --filter=people/` runs only it. It loads the
  imported scenes, so `--import` must have run (the runner does it).
- The five clips loop through the `.glb.import` files (`tools/blender/people_import.py`).
- 70 people now (owner's answers in `docs/characters.md`); the cricket boy's `play` role means
  safe play areas only.

## Tamil Nadu road vehicles (agent/godot-tn-vehicles)
State: 12 models in `assets/vehicles/` (autos, cars, ambulance, five buses), replacing the
Three.js hatchback, auto, ambulance and bus (those stay in `legacy/`). Details, references and
rules: `docs/vehicles.md` "Tamil Nadu road vehicles"; decisions G-90 to G-96.

To continue:
- Rebuild: `tools/blender/vehicles/build_all.sh` runs `road/autos.py`, `road/cars_in.py` and
  `road/buses.py` after `cars.py` (they import its body method). One script:
  `blender -b --factory-startup --python godot-chennai/tools/blender/vehicles/road/buses.py -- --only bus_city`.
- Check: `./run_tests.sh --filter=vehicle_models`.
- First follow-ups: look at photographs of current Chennai city and low-floor buses and correct
  their colour families if needed (the Commons downloads were rate limited, G-90); restyle the
  legacy motorbike; draw destination names on the `dest_*` nodes in Phase 3.

## Vehicles (phase 2), branch `agent/godot-vehicles`, 23 Nov 2026
**Done.** A ray-cast vehicle body that reproduces the Three.js handling (measured against the
Rapier vehicles: `tools/reference/threejs_handling.mts`, `tests/data/threejs_handling.json`),
the five Three.js vehicles plus taxi/police/gang variants, the premium saloon/SUV/coupé and race
car on the Models agent's GLBs, the gearbox, boarding with doors, crash ejection, the touch
driving controls; wired to the Player (`PlayerRiderLink`: `enter_vehicle`/`exit_vehicle`,
`controls_enabled`; `FollowCamera.chase` while driving) in `src/app/vehicle_yard/`. Vehicles load
through the per-vehicle manifests (`assets/vehicles/*.json`, `legacy/`). Decisions G-70…G-79;
details in `docs/driving.md`.

**For the World agent.** In `Main`: spawn with `Vehicle.create(variant)` + `place()`, add a
`Driving` with `rider = PlayerRiderLink.make(rig.body)`, a `DrivingControls` on a CanvasLayer and
`DrivingWiring.wire(driving, controls, rig)` (as `VehicleYard` does); put vehicles in
`WorldOrigin.GROUP`.
**For the Tamil Nadu vehicles and Models agents.** A GLB + `<model>.json` in `assets/vehicles/`
replaces the `legacy/` one of the same name with its geometry (wheels, collision, seat, entry);
handling stays in `src/vehicles/data/vehicle_types.json`. Wheels are matched to physics wheels by
position. New kinds: add a kind and a variant to `vehicle_types.json`.
**For the Player agent.** A seated pose would make bikes and autos right: `RiderLink.set_seated
(type, amount)` gets `type.pose` (hands, feet, lean) and is the place to drive it.
**For the Sound agent.** Signals: `Driving.horn`, `boarding_event` (door_opening, shut…),
`crashed`; `Gearbox.shifted_up` for gear changes; `Vehicle.siren()`.

**Weak.** Single-front-wheel vehicles turn ~15 % less from rest than in the Three.js game and the
rear-driven ones slide a little more at full lock (cause not found; `docs/driving.md`). No seated
pose. The yard's lighting is a test ground, not the city. No physics interpolation.

## Sound and environment (agent/godot-ambient)
**Where things are.** `src/audio/` (`SoundProfiles` data, `Synth` offline stand-ins, `SoundLibrary`
manifest reader, `EngineBlend`/`EngineVoice` engines, `Ambience`, `PlayerSounds`, the `Sound`
autoload), `src/game_engine/environment/` (`Lighting`, `CityEnvironment`, `RainView`,
`StreetLights`, sky and rain shaders, the `Weather` autoload), `default_bus_layout.tres`,
`assets/audio/` (`manifest.json`, `rec/` recordings, `standin/` synthesised), `tools/audio/`.
Decisions G-80…G-89.

**How other agents call it.**
- Vehicles: every frame driving `Sound.set_engine(kind, speed_mps, accelerator01)`; getting out
  `Sound.engine_off()`; `Sound.horn(kind)`, `Sound.door(kind)`, `Sound.crash(delta_v)`,
  `Sound.set_skid(slide01)`, `Sound.set_siren(on)`. Kind names: `SoundProfiles.sound_kind()`
  maps hatchback/taxi/police → car, suv/saloon → premium, motorbike → bike, enfield/bike350 →
  thumper. Set `Sound.set_place(coast_m, traffic01, enclosed)` (enclosed = closed car or bus).
- Player: add a `PlayerSounds` and `follow(rig.body)` (the composition root; not wired yet).
- Traffic (AI): every frame `Sound.set_traffic([{id, position, speed, kind}], dt, GameLoop.clock.hour)`.
- World: add one `CityEnvironment` to the city scene (it replaces any WorldEnvironment/sun),
  `register_wet()` road/ground materials or read `global uniform float city_wetness;` /
  `city_night` in shaders, and `street_lights.set_lamps(points)` with the lamp feet per loaded area.
- UI (pause menu): `Sound.label()/toggle()`, `Weather.label()/toggle()`,
  `GameLoop.clock.text()/next()`; `main.gd` sets `Sound.active` in play and suspends at the title.

**Recordings (1 Dec 2026, G-883).** 134 of the 145 manifest rows are recordings (CC0 Internet Archive libraries, a few OpenGameArt,
Kenney, Commons files): all horns, doors, sirens, crashes, rail sounds, the city bed, and the engines of every kind except the
premium car's loops. Still synthesised: `engine.premium.loop.*`, `bird.koel.*`, `vehicle.reverse_beep`. What came from where, how the
engines were built (idle re-timed with `audio_dsp.retime`, on-load = soft-clipped copy) and what is weak: `docs/sound-recordings.md`.
To add one: `tools/audio/fetch_sources.py --cache <dir> "IA:<item>/<path>"`, add the cut to `tools/audio/recordings.json`, run
`tools/audio/import_recordings.py --cache <dir>`, `--import`, the sound tests.

**Measured.** Synthesis in GDScript: ~2 µs/sample/voice; full stand-in render 7.5-11 s (why no
run-time synthesis). Audio size: `assets/audio` 2.9 MB on disk (engine loops WAV, imported as QOA; the rest OGG). Draw calls in the test world:
12 dry, 13 raining. Screenshots (Compatibility, xvfb): golden hour is very warm and orange on the
flat test ground, noon's horizon band is near-white, night pools are sodium-orange but dim at the
edge; judge again on the real city.

**Weak or not done.** Recorded engines carry one load (revving in neutral), so on-load and
off-load sound the same apart from level; the car's top loop is a short (0.35 s) cut from a rev
blip. Traffic voices are untested in a real scene (no traffic yet). The ambience's "coast" and
"traffic" inputs need the world and AI. Helicopter and aeroplane sounds are not done. Sky
reflections are off (flat car paint at night).

## World (phase 1), branch `agent/godot-world`, 24 Nov 2026
**Done.** `src/game_world/city/`: `CityWorld` (scene: streamer, landmarks, ground plane, edges,
coast wall, a fallback sun/sky/haze and preview camera), `ChunkStreamer` + `ChunkWorkers`
(streaming, gating, near/far looks), `CityLayout`/`CityLayouts` (road spans, junctions, segment
grid, nearest road, shelters; per tile for format 2), `StreetFurniture`, `StreetProps`,
`LandmarkProfiles`. `src/game_engine/city/`: `ChunkBuilder` (one chunk's nodes on a worker),
`MeshBuilder`, `GroundMeshes`, `BuildingMeshes` (facade kit), `CityModels` (pole, shelter,
tree, palm, baked prop GLBs), `LandmarkMeshes`, `CityMaterials`, `CityAtlas`, `ShopSigns`,
`CityHash`, `shaders/ground.gdshader`. `src/game_world/regional_world_source.gd`,
`world_codec_v2.gd`. Textures: `tools/bake_city_textures.gd` → `assets/city/textures/`.
Decisions G-50…G-59. Tests: `tests/unit/test_city_meshes.gd`, `test_city_layout.gd`,
`test_regional_world_source.gd`, `tests/scene/test_city_streaming.gd`, `tests/support/city_kit.gd`.

**How to use.** `main.gd` builds the city in loading step 3 and adds the `PlayerRig`.
- Gate anything that simulates: `world.world_ready_around(point)` or
  `await world.wait_ready_around(point)` (world metres).
- The near/far switch distance is `world.streamer.near_distance`; load and free distances
  `load_distance`/`unload_distance`; main-thread budget `budget_usec`.
- Time of day and weather hooks for the environment work: `world.materials.set_night(0..1)`
  (windows and shops glow), `set_wet(0..1)`; replace the `Environment` and `Sun` nodes of
  `city_world.tscn`. Lighting tuned only so the ground is not blown out (sun 0.6, AgX).
- Look at a place: `godot --path . --script res://tests/tools/city_shot.gd -- --place=t_nagar`
  (under xvfb, Compatibility) prints draw calls and primitives; `--world=v1` for today's files.
- Rebake textures after changing a painter: `tools/bake_city_textures.gd` (xvfb), then import.

**Weak or not done.**
- Flyovers and bridges are drawn flat on the ground (format 2 has `bridge`/`layer`; no decks).
- Courtyards (holes) in format 2 buildings are not cut out of roofs or walled; v2 roof shapes,
  uses and min heights are read but not drawn; landuse areas (residential, industrial…) are
  bare earth.
- Wall-clock timing tests are sensitive to an oversubscribed machine (G-58); on this shared box
  the budget test failed while other agents loaded every core, and passed when quieter.
- Night glow, wet look and street-light pools exist only as material hooks (no lamp glow yet).
- The textures are painted stand-ins (ports of the Three.js canvases); tile seams show faintly
  on the earth layer, and the asphalt repeats visibly up close.
- No LOD for landmarks, no occlusion (trees have three LODs since G-385, `docs/trees.md`).
- Seen only under the Compatibility renderer on llvmpipe; not on a phone or the Mobile renderer.
- Physics interpolation off (G-59). Kerbs are not solid, so the player's step-up is not
  exercised by the city.

### 24 Nov 2026, cast agent: CC0 locomotion (branch `agent/godot-cc0-anim`)
**Done.** idle/walk/run come from Quaternius' Universal Animation Library (Standard, CC0 1.0):
`Idle_Loop`, `Walk_Formal_Loop`, `Jog_Fwd_Loop`; all 70 people and the player's clip rig
`assets/animations/locomotion.glb` (written by `tools/blender/characters.py --locomotion`, same
clip names) rebuilt; `sync_from_threejs.py` no longer copies the old Mixamo file. Decisions
G-100…G-105 (G-106…G-109 free).
- Download: `https://opengameart.org/sites/default/files/universal_animation_librarystandard.zip`
  (opengameart.org is reachable from the cloud container; quaternius.com and itch.io are not).
  Licence evidence in `assets/LICENSES.md` (hash, page, `License.txt`).
- `tests/unit/test_asset_licences.gd`: no asset names Mixamo, and no gait clip moves like the
  Mixamo clips (fingerprints, G-101; closest today 14.0°, limit 7°).
- Measured on the imported cast (Mixamo era in brackets): worst sole in any clip 0.002 m (0.024),
  wrist 36.0° (43.6), finger joint 33.5° (33.5), gait blends 0.003 m with planting (0.010) and
  0.094 m without (0.077); the player: soles within 0.0005 m, joint directions within 0.58° of
  the clips. Budgets unchanged (LOD0 7,200–9,971, LOD1 3,340–3,391), 55.5 MB of GLB (57.7).
- For Traffic: play `walk`/`run` at `speed / clipSpeedsMps[clip]` from `people.json` (G-105).
  Scene paths and clip names are unchanged. Clips now import at 60 fps (G-103).
- Weak: the run is a softened jog; from a three-quarter view the bent elbows read wide and
  sarees, veshtis and lungis still flare forward at full stride. The walk's arm swing is small.
  The run's feet slide at the player's 6.2 m/s (as before). Only seen on llvmpipe
  (Compatibility), not on a phone. `test_city_streaming.gd::test_main_thread_budget_under_cpu_load`
  fails in full runs here on `feat/godot-chennai` too (load-sensitive; passes alone).

## Missions (G-130 to G-139, agent/godot-missions), 24 Nov 2026
- **Playable:** `MissionsLayer` (`src/app/missions_layer/`, added to `Main` after the player) steps
  `MissionSession` (`src/missions/mission_session.gd`, node-free: stages, jobs, stories, life places,
  one purse and one save) from the player's real state; draws the marker (`MissionBeacon`), the HUD
  (`MissionHud`: money, stages, reputation, objective with distance/countdown/arrow, JOBS, toasts,
  job board, results, GO INSIDE, gym needle), parks the content's vehicles near the player, shows
  passengers boarding/alighting, goods handed over and the ambulance stretcher (`FareFigures`,
  cast adults only), and saves after each stage/job. NEW GAME on the title menu clears progress.
- **Tests:** `tests/scene/test_missions_layer.gd` (stages 1 and 2, restart, NEW GAME, board, a fare),
  `test_missions_jobs.gd` (courier goods, ambulance stretcher, pay, bumps, adults only),
  `tests/unit/rules/test_content_on_map.gd` (the 5 map-dependent content checks, G-137, plus a port
  of `kerbSpot`: `FareSpots`). Screenshots: `tests/tools/missions_shots.gd` (xvfb, Compatibility).
- **Not done / weak:** passengers are hidden when seated (no seated pose until the cast pose work);
  sound cues are only mapped to `Sound.chime` if it exists; the pause menu, parked-vehicle ownership
  and boarding belong to Integration: `MissionsLayer` spawns the content's parked vehicles itself
  (`spawn_parking`) and must be switched off if Integration parks them. Train stages (18-19) need
  the rail/train rider (not in this phase): see `by_train`.

## Integration (agent/godot-integration), 24 Nov 2026
Parked vehicles (`src/app/parked_vehicles/`), `PlayWiring` (driving, sounds, environment, parking),
`EnvironmentWiring` (clock and weather into the lights and materials), the pause menu
(`src/ui/pause_menu/`) and Back routing in `Main`. Decisions G-110…G-115. Tests: `test_game_vehicles`
(board, drive 20 m, exit, bike ejection, day/night/rain, pause, chunk ring and origin shift).
Open: the debug FPS badge sits under the pause panel's corner at 915x412; vehicles' headlamps do not
light the road at night; screenshots are software-GL only (no phone run).


## Mission design v2 (G-140 to G-149, agent/godot-missions), 24 Nov 2026
- **Done:** audit fixes W2 (checkpoints, retry, fail-forward, failure reasons), W3 (medals, goals, replay, STAGES tab, save version 2 with migration), W4 (seeded dynamic events in jobs and stages), W5 (content checked on the regional world), W6 (kerb test at 100 % of 49), W10 (cues through `Sound`, compact board with 4 rows, toast fit test). Systems: `fragile` (stability meter), `tail` (suspicion meter), `hazard_zone` (flood, procession, strike), choices. The five missions (Hall Ticket, Sambar for Sixty, Wrong Number, Monsoon Night, The Bandh) are data (`src/missions/content/missions_v2.json`, `anchors.json`), built by `tools/rules/bake_missions_v2.gd` + `build_missions_v2.py`, playable from the board's STAGES tab. HUD: meters, minimap, choice/retry/medals dialogs.
- **Tests:** `unit/rules/test_mission_systems.gd` (31 cases, numbers and edges), `test_content_v2.gd`, `test_mission_events.gd`, `scene/test_missions_v2.gd` (retry, choice, medals, meters, flood stalls an ambulance, STAGES tab). Screenshots: `tests/tools/missions_shots.gd`.
- **Not done:** W7 and hazard re-planning (road graph from the traffic branch), W8 (seated passengers, trains), W9 (spawn_parking off at merge), red light wiring, wanted heat wiring, wave B (stealth, race). The minimap shots place synthetic zones near the spawn because the real missions are kilometres away and not streamed in the screenshot tool.
- **Re-baking:** `godot --headless --audio-driver Dummy --path . --script res://tools/rules/bake_missions_v2.gd` then `python3 tools/rules/build_missions_v2.py`.

## Traffic, walkers, crowds, carjacking (phase 3), branch `agent/godot-traffic`, 24 Nov 2026
**Done.** `src/ai/` (pure): `AiArea` (roads round the player, built on a worker), `RoadGraph`
(with node heights, G-122), `AgentSystem` (traffic and walkers; lanes, signals, junction turns,
sidestepping, broad phase), `AgentPresets` (`chennai_mix`), `TrafficSignals`, `PlaceMap` and
`CrowdField` (TD-31), `TrafficDensity`, `CastPicker`, `AiPopulation` (ties them together by place
and hour). Views: `src/vehicles/traffic/` (`TrafficVehicleView`, `SignalHeads`),
`src/player/people/` (`PersonView`, `PeoplePool`). Wiring: `src/app/city_life/` (`CityLife`,
`Carjacking`); `main.gd` adds `CityLife` at the end of loading step 3. Decisions G-120…G-129.
Tests: `tests/unit/test_ai_traffic.gd`, `test_ai_population.gd`, `tests/scene/test_city_life.gd`.
Tool: `tests/tools/traffic_shot.gd` (screenshots and the frame-cost numbers).

**For the integration agent (PlayWiring).** Add the carjacking where `Driving` exists:
`var jack := Carjacking.make(main.life, play_wiring.driving); world.add_child(jack)` (set
`jack.wanted` once Phase 5 has a `Wanted`; listen to `jack.carjacked` for the HUD). The Get-in
button already offers the swapped vehicle (it is a `Vehicle` in the group). `Driving.enter`
reads the meta `driver_aboard` (one additive line). `CityLife.focus_node` is the player's body;
when the player drives, the driven `Vehicle` is an obstacle to the AI automatically. Change
agents only from `CityLife.between_steps` (the AI thread runs between).
**For the sound agent.** `CityLife` calls `Sound.set_traffic` every physics frame when
`Sound.active` (kinds: motorbike, auto_rickshaw, bus, hatchback, saloon/suv/coupe).
**For the world agent.** When flyover decks are drawn, build areas with `decks = true`
(`AiArea.build`, G-122) and give the crowd field a `solid(Vector2)` test against buildings.
**For Phase 5.** `AgentSystem.hold/let_go/scare/slow/place_at` are the hooks for knocked-down
walkers and police stops; walkers are adults only.

**Measured** (this 4-core container, Godot 4.7.2; `traffic_shot.gd`, 18:30, default pools 34
vehicles / 34 walkers). Main thread, headless at a fixed 60 fps, CityLife's own work per physics
frame (sync + wait): T. Nagar 0.73 + 0.42 ms, Marina 0.94 + 0.30 ms, Anna Salai 0.66 + 0.06 ms
(all physics callbacks together at Marina: 1.26 ms; before: 0.00 ms; the world's streaming
runs in `_process` and is unchanged). The AI step on its own thread, every second physics
frame: 1.8–3.1 ms (traffic 1.0–1.5, walkers 0.5–1.3, crowd 0.05–0.5). Twice the pools (68/68)
at T. Nagar: main 1.38 + 2.0 ms, AI step 7.8 ms: the default pools are what the budget allows.
Draw calls (Compatibility, xvfb, all passes), city alone → with life: T. Nagar 40 → 121, Marina
30 → 166, Anna Salai 32 → 159, Central 47 → 135; before merging the vehicle models and capping
the figures Marina was 244. 03:00 at Marina: 66. Out at 18:30: 21–28 vehicles, 20–34 walkers,
1–31 crowd people, at most 36 figures drawn plus drivers.

**Weak or not done.**
- Not seen on a phone; numbers are a desktop container's. On the Adreno 613 phone expect the
  main-thread part 3–4× slower (about 3–5 ms) and the draw calls as measured; lower
  `FIGURE_CAP` or the pools if the phone needs it.
- `Performance.TIME_PHYSICS_PROCESS` read 3.5–14 ms here even for idle frames (noise from the
  headless fixed-fps loop), so the physics engine's share was not isolated; the claim above is
  the script callbacks only. Under xvfb the GPU (llvmpipe) dominates every frame.
- Traffic still reads thin on most streets (a pool of 34 over a 170 m ring of many roads); a
  rush hour in Chennai is denser than this. Jams form at some junctions (several vehicles at a
  standstill seen at T. Nagar); the junction-turn rule is the Three.js one and was not tuned.
- T. Nagar reads as "lane" by road length: OSM's shops there are sparse for the market rule
  (9 within 90 m); TD-31's thresholds are unchanged.
- No sitting on the sand (the cast's `sit` clip is on a seat): beach groups stand or talk.
  Drivers use the seat `sit` clip; bike riders' legs are not on the footpegs.
- The fleeing carjacked driver runs straight for 9 s and vanishes; not an AI agent, so traffic
  does not stop for them. No HUD toast for the crime yet (integration/missions).
- Crowd spots do not test buildings (`solid` not wired): a spot can stand in a building's
  doorway or wall where pavements are narrow.
- Traffic views have no brake or indicator lights; doors never open.
- Model merging is skipped headless (the dummy renderer's mesh store is not thread-safe).

## Infrastructure (agent/godot-infrastructure), 24 Nov 2026
Decks and ramps, water, ground covers and road details. Decisions G-150…G-155; format
`docs/world-format.md` §3.7 (format 2.1, `infra.bin`).

**Audit before the work (format-2 world, 23 Nov data).** 153,969 road pieces: 2,134 `bridge`
(2,127 ways, 196 km), 360 `tunnel`/covered, 2,568 with `layer` ≠ 0 (+1: 2,339; −1: 189; +2: 30;
+3: 3; +4: 4; −2: 3). Ring 0: 20,857 pieces, 418 bridge, 113 tunnel, 458 layer > 0, 59 layer < 0.
Kathipara (centre of its named roads, x −700, z 8620): 16 deck pieces within 400 m (7 primary
layer 1, 5 primary_link layer 1, 2 primary layer 2, 2 footway layer 1). Gemini (Anna Flyover):
6 (5 primary, 1 secondary, layer 1). All were drawn flat on the ground. Water: 1,644 water,
30 reservoir and 177 wetland polygons (246 km²), but rivers had gaps (Adyar at Kotturpuram, Cooum
at Chetpet had no polygon) because `waterway=river|canal|stream` **lines were dropped** by
`osm_parse.py`. Parks, farmland, orchard, meadow, scrub, forest, cemetery, sport and mangrove were
all the same grass tile; water, reservoir and wetland a flat blue tile at +2 cm; residential and
industrial land bare earth. No crossings or traffic calming were read.

**Now.** `infra.bin` per tile (1.3 MB): heights for 7,369 raised road pieces (1,803 bridge chains,
525 crossing a road or railway; 12 of 1,027 checked crossings under 4.5 m clearance), 1,055
waterway pieces (317 km river, 236 km canal, 136 km stream, drains and ditches kept but not
drawn), 662 mapped spots (263 zebra, 12 signal crossing, 179 hump, 76 bump, 74 rumble strip, 58
unmarked) and 11,028 rule spots (1,161 zebras at signal junctions, 9,867 speed breakers, invented).
Rebuild: `tools/geo` `cli build --max-ring 3` (85 s); all 2.0 files come out unchanged.

**For the traffic agent (AI heights).** `RoadHeights` (`src/game_world/infra/road_heights.gd`,
node-free): `RoadHeights.on_road(road, segment, t)` for an agent on its lane (no search);
`RoadHeights.create(layouts).height_at(point, near_y)` / `surfaces_at(point)` / `top_at(point)`
for anything placed by position (where decks stack it picks the surface the body stands on).
`Road.heights`, `height_along(d)`, `height_at(i, t)`, `is_raised()` are on every road piece.
The composition root can build one from `CityWorld.layouts`. The player and vehicles need nothing:
decks are colliders.
**For the missions agent (fragile cargo).** `RoadBumps.create(layouts).crossed(prev, now)` each
physics step returns the speed breaker driven over (kind, height, length) or null.

**Measured (this box, 4 cores; same tool and world before and after, G-155).** Kathipara from
above (−700, 8620, camera 140 m back, 110 m up, 915×412, Compatibility): before 50 draw calls,
179.7k primitives; after 56 draw calls, 189.6k primitives (decks 14.8k triangles in the 9
chunks, ground 23.7k → 39.6k, colliders 10.5k → 19.1k; objects 51.4k → 30.6k as poles and props
leave the decks). Worst chunk build on a worker 686 → 844 ms. Main thread while streaming 800 m
through Kathipara at 20 m/s (headless; runs at headings 0.6 and 2.17): before, max frame
2.1–2.9 ms and max step (one collider body) 0.76–1.40 ms; after, max frame 2.4–3.4 ms and max
step 0.83–1.30 ms, with deck collider pieces of at most 1,200 triangles (2,400 gave 1.65–1.85 ms
steps). One after-run had a single 41 ms frame with every step under 1 ms (OS pre-emption, as in
G-58). A frame is the 2.5 ms budget plus at most one step by design (G-50). Full scene after:
57 draw calls, 175.7k primitives from above at Kathipara; Gemini road level 54 / 188.8k.

**Weak or not done.**
- Heights are estimated by rule; real flyovers differ (Kathipara's upper level is about 13 m
  here). Where a ramp leaves a deck their carriageways overlap at slightly different heights
  (up to about 0.5 m) for a few metres: a car feels a small step down.
- Ramps have kinks at the top and foot (grade jumps from 0 to 1:20), no vertical curve.
- Ramp spill: where OSM ends a bridge high and the next junction is close, the ramp continues
  into the junction and lifts the side streets' first metres (seen on GST Road at Kathipara).
- Underpasses are covered sections at ground level, not lowered roads (the ground is one
  boundary plane, G-151). Pedestrian subways under roads are not drawn.
- Causeways: a road crossing water without `bridge` stays at ground level over the sunk water,
  with a gap in the bund; one can step off it onto the invisible ground over the water.
- Water is not in the far/map layers; the sea is unchanged; intermittent streams look full.
- Medians are visual only (as kerbs); the median does not stop traffic.
- Rule speed breakers (9,867) are invented and dense; tune `RULE_BUMP_SHARE` if play says so.
- Kathipara hero model: done as a detail layer (G-390 to G-393 below).
- Seen only on llvmpipe (Compatibility); not on a phone or the Mobile renderer.

## OSM detail (agent/godot-osmdetail), 24 Nov 2026
Format 2.2 (`detail.bin`), decisions G-190…G-195; the page to read is `docs/osm-detail.md` (what is
drawn from which tag, the coverage report, the measured cost, the weak points).

**Data.** `tools/geo/chennai_geo/detail.py` (+ `osm_parse.py` collecting into `OsmFeatures.detail_*`):
one `detail.bin` per tile with building colours, materials and category, `building:part` polygons,
street objects, barrier and platform lines, zones, sign spots; 2.0 and 2.1 files unchanged;
`world/DETAIL.md` is the coverage report. Rebuild: `cli build --max-ring 3` (about 95 s).
`assets/city/sign_categories.json` is the one table of the 47 sign categories shared by Python and
the game.
**Game.** `DetailTile` (`src/game_world/detail/`, read by `RegionalWorldSource.tile_detail`,
`WorldSource.detail_for(cell)`); `ChunkBuilder.apply_detail` (colours, parts and hosts),
`use_mapped_lamps`, `add_platform_shelters`; `BuildingMeshes` (roof kinds, colours, parts, category
signs), `ShopSigns.pick`, `DetailMeshes` + `DetailModels` (objects, barriers, platforms, zones),
`GroundMeshes` covers 17 to 19, the pool colour in `water.gdshader`, `AreaPalettes`
(`data/areas/palettes.json`, G-194).
**For godot-areas.** `AreaPalettes` is the only reader of `data/areas/palettes.json`, which is now the areas agent's real file (G-200 and G-202; format 1: `default` plus `areas.<id>` with `walls`, `roofs`,
`roof_types`, `storeys` bins and a `boundary`). `AreaPalettes` (G-194, updated) picks the area of a building by
boundary containment at its footprint centre (circle: distance over radius; corridor: distance to the spine over
half width; the smallest wins; none contains it: `default`, which leaves a house exactly as before). The old
district-name lookup (`slug`, `districts_of`) is gone. Roof types and storey bins are picked by weight. Mapped OSM
tags always win.
**For the landmarks agent.** The world build already leaves out a building, its parts and signs at
a landmark footprint; `DetailMeshes` never draws inside a building's footprint or on water.
**Tests.** `tools/geo/tests/test_detail.py` (17), `tests/unit/test_osm_detail.gd` (14): the tile
decoded like the Python reader, every tile's detail, Tamil font coverage and baked ink, sign
picking, roof kinds and meshes, colours, floating parts, hosts replaced by parts, objects,
barriers and zones built in real chunks, barriers off the carriageway, mapped lamps, palette file.
`test_city_meshes.gd` lost the ten-sign test (now the category-table test) and `test_infra*` accept
`minor >= 1`.
**Weak or not done:** see `docs/osm-detail.md`.


## Area atlas (areas agent), branch `agent/godot-areas`, 24 Nov 2026
**Done.** Researched data for the landmark and building-detail work, no game code touched:
`data/areas/areas.json`, `landmarks_shortlist.json`, `palettes.json`, `coverage.json` and their
schemas; tools `area_lookup.py`, `area_coverage.py`, `area_palettes.py` in `tools/geo`; the atlas
`docs/areas.md`. Decisions G-200…G-204.

**For godot-osmdetail.** Read `data/areas/palettes.json` (schema in G-202 and
`palettes.schema.json`): per area id `walls`, `roofs` (hex), `roof_types` (roof shape to weight,
the world format's names), `storeys` (bins `1, 2, 3, 4-5, 6-9, 10+` to weight) and the area
`boundary` (circle or corridor in world metres) to pick the area of a building; `default` for the
rest. Everything is an estimate. OSM carries levels for 3.9 % of buildings in the areas and almost
no roof, colour or material tags (`docs/areas.md` coverage table), so these weights are the
palette's only source.

**For godot-landmarks.** `landmarks_shortlist.json`: per landmark OSM id, footprint, tier and
`tier.params` (kit name and numbers, mostly estimated), levels and height where tagged or sourced,
features with sources, Commons file titles. Heights and kit parameters marked `estimated` are not
measurements.

**Weak or not done.**
- `en.wikipedia.org`, Wikidata and most news hosts were not reachable; `sourced` claims rest on
  search-result summaries of those pages. 114 claims are `unverified` (107 in areas.json, 7 in the shortlist).
- No photo was viewed: the Commons image host answered 429 on the first request and fetching was
  stopped, so the wall colours are written from descriptions.
- Tamil names are OSM's, all need native review; T. Nagar has none.
- Eighteen landmarks have no matching Commons file by search; the world keeps only 55 buildings in
  Chengalpattu and 24 at Pulicat.
- Nothing reads the data in the game yet.



## Controls redesign (G-170…G-179), branch `agent/godot-controls`, 24 Nov 2026
**Done** (spec: `suggestions/2026-11-24-godot-controls-redesign.md`; decisions in
`technical-decisions.md`). Everything pure and shared is in `src/ui/touch_controls/`:
`ControlSettings`, `MoveState`, `LookState`, `JumpState`, `SteerState`, `ReverseHold`,
`ActionContext` / `ActionCandidate`, `ControlsLayout`, `ControlActions` (the InputMap names),
`DeviceTracker`, `HapticsPlan`, `ControlsGuide`. Nodes: `TouchControls` (walking),
`DrivingControls` and `SteerZone` (`src/ui/driving_controls/`), `ControlSettingsRows` (pause menu).
**How it connects.**
- `PlayerRig._physics_process` turns touch, pad and keys into one `PlayerInput` through
  `MoveState`, `LookState` and `body.press_jump()`; `PlayerController` keeps the `JumpState`.
- `DriveInput.read` merges keys, triggers and the stick into `Driving` (`gas`, `brake`,
  `gas_amount`, `brake_amount`, `steer`); `Driving.reverse_on_hold` (on in `PlayWiring`) runs
  `ReverseHold` and sets the gearbox with `Gearbox.set_now`.
- **Anything that wants the ACTION button** registers a source on
  `rig.controls.action_context` (see the class comment of `ActionContext`): TALK, PICK UP, HAND
  OVER and ENTER have no interaction in the game yet, so only `DrivingWiring`'s GET IN is
  registered. Use `ActionContext.P_*` priorities.
- **Title agent**: read `ControlsGuide.rows(ControlsGuide.ON_FOOT or DRIVING, device, settings)`.
- **A new scheme or button**: a key in `ControlsLayout`, a button in the controls that reads it, a
  row in `ControlsGuide`; `ControlSettings.SCHEMES` lists the schemes.
**Changed on purpose** (existing tests): `test_touch_layout.gd` prints ACTION and JUMP (no RUN);
`test_driving_controls_layout.gd` is rewritten for the zone, no chips and no GET IN;
`test_game_vehicles.gd` boards with the ACTION button instead of the GET IN control. Removed:
`SteerPad`, the `gear_*` actions, `DrivingControls.gears/get_in/set_gears/set_get_in`,
`TouchControls.run`.
**Not done / weak.** Tilt and buttons schemes; combat buttons; kerb haptics. Only a phone can say
whether 70 units is the right slide, whether the 0.65 top-speed factor is right, how the glide
and the ACTION button size feel, and how the buttons sit under real thumbs. A real gamepad was not
available: pad support is tested with synthetic events. The 640x320 worst case holds medium
buttons at 48 px; small is under that there.
Screenshots: `tests/tools/controls_shots.gd` (shots foot, near, driving, reverse, lefty,
lefty_drive, pad, settings) into a scratch folder.


**Addendum (malls).** 16 shopping complexes and two market entries added (100 landmarks: A 18, B 72,
C 10). Game code must read `sign` and `names`, never `research_name`. Storeys come from OSM levels
where tagged (seven of sixteen); architecture notes are sourced for three only, the rest `unverified`.

## Title screen (G-160 to G-165, agent/godot-title), 24 Nov 2026
**Where things are.** `src/ui/title_menu/` (`TitleMenu` the page and rows, `TitleRow`, `TitleFonts`,
`ControlsGuide`), `src/app/title_wiring/` (`TitleWiring` camera, chip, rain layers, lightning;
`TitleSpots` the three places; `TitlePlace` real names), fonts in `assets/fonts/title/`,
`tests/scene/test_title_screen.gd`, `test_title_wiring.gd`, `tests/unit/test_title_places.gd`,
the screenshot tool `tests/tools/title_shots.gd`. `Main` gained `title_summary()`, `title_wiring`,
`title_tour`, `title_seed`, `title_spot`.

**How other agents call it.**
- Another controls scheme: change `ControlsGuide.groups()` only; the CONTROLS page and its test follow.
- A new setting: add it in `Main._add_pause_menu` (one loop feeds the pause menu and SETTINGS).
- Tests that boot `Main` and press play are unaffected: headless runs keep `title_tour` off, so
  streaming stays on the player. A test of the tour sets `main.title_tour = true` (and
  `title_spot`) before adding `Main` to the tree (see `test_title_wiring.gd`).
- Screenshots: `HOME=<scratch> xvfb-run ... --script res://tests/tools/title_shots.gd -- --spot=central --hour=21.5 --rain=1 --storm=1 --save=1 --page=controls --out=...`
  (HOME keeps the save file out of the real one; `--custom=x,z,heading,distance,height` tries a spot).

**Measured (container, Godot 4.7.2, Compatibility under xvfb, software GL: only counts and script
time mean anything).** The title's own script work per frame: about 150 µs on average, 230 µs at most
(`TitleWiring.stats`). Draw calls at T. Nagar and Central with the title over them: about 170 dry; the two
extra rain layers add 2 while it rains and 5k triangles (the camera's own rain adds one more); see
G-165. Boot to title now also waits for the spot's streets (about 4 s longer in the test run).

**Weak or not done.** Not seen on a phone. Morning and noon are blown out by the existing lighting
(white walls and sand at Marina), night is nearly black (`Lighting`; the title adds no light of
its own). No splash rings or ripples, no mist bands, no radial vignette, no thunder or rain sound
(sound is suspended on the title). "Central" resolves to the district name "Evening Bazaar"
(the data has no Chennai Central landmark). CONTINUE and NEW GAME wait for the player's streets
to load after a tour (a loading screen of one step); NEW GAME has no confirmation (as before).
Screenshots of the title at the three spots show the existing renderer's look, not a design pass
on the world.

**Loading screen (G-166).** Restyled with the title: `src/ui/loading_screen/loading_screen.gd`, tests
`tests/scene/test_loading_screen.gd` and the loading cases in `test_ui_layout.gd`, screenshots with
`tests/tools/loading_shots.gd -- --state=mid|failed|slow`. Tamil step lines need native review
(listed in `LoadingScreen.TAMIL`). Not seen on a phone; it adds no animation, so the Adreno 613
failure of the old animated screen should not return, but that is untested there.


## Landmarks (agent/godot-landmarks), 24 Nov 2026
Decisions G-180…G-188; how-to and every reference with its licence in `docs/landmarks.md`.

**Done.** Ranking (`cli landmarks-rank` → `data/landmarks/candidates.json`, `COVERAGE.md`: 2,341
candidates in the world, 396 with Wikidata, 401 with Wikipedia, 1,392 with a footprint). Specs
in `assets/landmarks/<id>/spec.json` (OSM part filled by `cli landmark-osm`), Blender kits in
`tools/blender/landmarks/` (`build_all.sh` builds twice, checks the bytes, runs the tests), game
side `LandmarkSpec` + `LandmarkModels` (worker loading, OSM origin, LOD ranges, Jolt boxes,
real-name signs) and the building filter in `ChunkBuilder`. Six landmarks: Kapaleeshwarar
Temple (east and west gopurams, striped compound wall, shrines, mandapams on the OSM buildings,
flagstaff, tank steps and mandapam), Ripon Building, Chennai Central (with the Tamil/English
roof sign), Chennai Egmore (with the train shed), Anna Nagar Tower (ported), Chennai Lighthouse.

| Landmark | LOD0 / LOD1 / LOD2 triangles | Boxes | Height model / spec |
|---|---|---|---|
| Kapaleeshwarar Temple | 14,561 / 5,998 / 1,696 | 73 | 37 m (east gopuram) |
| Ripon Building | 6,463 / 793 / 405 | 14 | 43 m |
| Chennai Central | 5,411 / 659 / 263 | 7 | 41.5 m |
| Chennai Egmore | 8,792 / 1,942 / 374 | 84 | 24 m (estimated) |
| Anna Nagar Tower | 5,459 / 1,535 / 543 | 6 | 41 m |
| Chennai Lighthouse | 5,369 / 1,739 / 411 | 4 | 45.72 m (OSM tag) |
| Shopping complex, Royapettah (generic, G-189) | 5,068 / 982 / 653 | 28 | 29.6 m (estimated) |

**Measured** (this shared 4-core box, xvfb + llvmpipe, Compatibility, 915x412, `city_shot.gd
--frames=180`, two runs each; `--no-landmarks` leaves the OSM buildings in place). Temple from
above (NE, 85 m back, 22 m up): with landmarks 52 draw calls, 148.0k primitives, frame 130.5 /
132.4 ms average; without 50 draw calls, 125.3k primitives, 117.0 / 119.5 ms. Sannadhi Street at
eye level: with 46 draw calls, 131.3k primitives, 124.4 / 111.7 ms; without 44, 108.6k, 125.2 /
106.9 ms. Software rendering, so the milliseconds only compare runs; the cost is one draw call
per visible landmark and about 23k primitives at the temple. Main-thread maximum while filling
stayed at 0.2 ms (models load on the worker).

**Weak or not done.**
- Few reference photos were actually seen: Commons thumbnails were rate-limited (shared with the
  coordinator). Central follows a real photo; the gopuram, Ripon and Egmore follow published
  descriptions and general knowledge of the styles; tier counts, colours and many heights are
  estimated (each spec's `estimated`). Facts were checked through search summaries; Wikipedia and
  Wikidata cannot be fetched from this container.
- Chennai Central's heritage building is not mapped in OSM; the model stands on the frontage
  way's rectangle. Ripon's OSM outline (68 x 20 m) is smaller than the published 85 x 32 m.
- The committed world was not rebuilt with the landmark outlines (the game filters at run time).
- Kapaleeshwarar's tank steps sit inside the water polygon above the 0.75 m sunk water; the bund
  and barrier still close the tank (no walking the steps yet, culture note §3 visit not built).
- The mall kit makes a generic block (one mall from the godot-areas shortlist so far; its shortlist file is not merged here, the spec copies the OSM id); no interiors; no night lighting on landmarks; GLBs carry float vertex
  colours (0.2–1.5 MB each, 4.6 MB in all).
- `scene/test_city_streaming.gd::test_main_thread_budget_under_cpu_load` failed once in the full
  local run (wall-clock, load-sensitive on this shared machine; not touched).
- Seen only under the Compatibility renderer on llvmpipe; not on a phone.

**Addendum (malls).** 16 shopping complexes and two market entries added (100 landmarks: A 18, B 72,
C 10). Game code must read `sign` and `names`, never `research_name`. Storeys come from OSM levels
where tagged (seven of sixteen); architecture notes are sourced for three only, the rest `unverified`.




## Navigation and spread (G-280 to G-283, agent/godot-nav), 24 Nov 2026

Owner report from the phone: missions all close together, no map, unexplained circles, passengers
not visible. Decisions in `technical-decisions.md` G-280..G-283.

- **Done and tested:** the 26 stages spread over the city (`test_stage_spread.gd`: 2 to 8.2 km
  between consecutive stages, 15+ districts, everything on streets, outside buildings, on decoded
  chunks); minimap (round, roads, player arrow, marker glyph by kind, rim arrow with distance, turns
  or north-up, 10 Hz) and full map (pause menu MAP or tap; pan, zoom, legend, scale, OSM credit);
  labelled beacon (beam, icon, label, ring only near); passengers waiting visibly, waving and on
  board. Tests: `test_map_projection.gd` (unit), `test_maps.gd` and `test_fare_figures.gd` (scene).
- **Screenshots** (scratch folder, not committed; `tests/tools/map_shots.gd`): minimap near and far,
  north-up, full map at two zooms, the passenger waving at the Perambur pick-up.
- **Weak:** the 13 city jobs, the life places and the three stories are still in Anna Nagar (stops
  within 1 km of the start); jobs offered from the board far away mean a long drive to the first
  stop. The corner minimap is hidden at 640x320 (no free place). The wave is procedural. The beacon label size on screen was judged on
  llvmpipe screenshots, not on the phone. The full map's wide set is read on a worker thread the
  first time (a few seconds on a phone is not measured; "Drawing the map..." shows meanwhile).
- **JOBS button:** was exactly under PAUSE since the pause menu landed; moved left of it.

## Combat visuals: strike, carry, puffs, weapons in hand, motion blur (agent/godot-combat-visuals, G-430...G-439), 25 Nov 2026
**Interfaces for the combat agent (names are stable; the code lands behind them on this branch).**
Both figures of a person (`HumanFigure`: the player and fare passengers; `PersonView`: walkers,
crowds, gangsters from `PeoplePool`) now extend `CombatFigure` (`src/player/combat_figure.gd`), so
the calls are the same on everyone and `WeaponModels` takes either.

```gdscript
## Throw a blow. kind: &"jab", &"cross", &"hook" (fists) or &"bat" (swing). side: the striking
## hand, 0 left, 1 right (the bat is always swung from the right, side is ignored for it).
## Timings are the Three.js STRIKES: punches 0.12 s wind-up + 0.26 s recovery, bat 0.22 + 0.38.
## Starting again while striking restarts the blow. Ignored while seated or knocked down.
func play_strike(kind: StringName, side: int, windup: float = -1.0, recover: float = -1.0) -> void
## (optional windup/recover seconds replace the standard timing, e.g. an enemy's 0.4 s telegraph)
func is_striking() -> bool            # from play_strike until the recovery ends
func cancel_strike() -> void          # drop it at once (hit, knocked out, got into a vehicle)
## Emitted ONCE per blow, on the physics step where the hit frame is reached (fist fully out,
## bat across the front): apply the damage, spawn the puff and play the sound here.
signal strike_hit(kind: StringName, side: int)
## Where the blow lands, scene space (fist, or the middle of the bat's blade) in the current pose.
func strike_point() -> Vector3
## Carry something in the hands: &"box" (both hands), &"shoulder" (small box on the right
## shoulder), &"bag" (one hand), &"push" (both hands on a trolley bar). on=false puts it down.
func carry(on: bool, kind: StringName = &"box") -> void
func carrying() -> StringName         # &"" when empty-handed

class_name HitPuffs   # src/app/combat_fx/hit_puffs.gd, one MultiMeshInstance3D, pooled (8 blows)
## A blow lands at `position` (scene space), surface `normal` (unit, away from what was hit);
## strength 1 a punch, ~1.6 a bat, 0.5 a small hit. The oldest puff is reused when all are busy.
func spawn(position: Vector3, normal: Vector3, strength: float) -> void
func advance(dt: float) -> void       # once per frame, by the owner (Main adds the node)

class_name WeaponModels  # src/weapons_view/weapon_models.gd
## ids: &"bat", &"stick", &"bottle", &"pistol", &"shotgun", &"smg" (the ids of src/combat/weapons.gd
## plus stick and bottle; &"fists" and unknown ids detach). Replaces what the figure holds.
static func attach(figure: CombatFigure, weapon_id: StringName) -> void
static func detach(figure: CombatFigure) -> void
static func held(figure: CombatFigure) -> StringName
```
Also on `CombatFigure`: `strike_kind()`, `strike_time()`, `play_flinch(from: Vector3, strength)`,
`carry_prop()`. Tests: `tests/unit/test_strike_pose.gd`, `test_low_poly.gd`, `test_motion_blur.gd`,
`tests/scene/test_combat_visuals.gd`, `test_hit_puffs.gd`. Screenshots: `tests/tools/combat_shots.gd`
(scratch folder). Decisions G-430..G-435 in `technical-decisions.md`. `MotionBlur` (`src/game_engine/post/`)
is not wired into `Main` and has no Settings row: off by default, High only, free while off (G-435).
**Weak:** the legs do not step into a punch; poses seen only on llvmpipe, not on a phone; nothing calls
`carry`/`WeaponModels`/`HitPuffs` in play yet; HitPuffs must be added to the scene by the caller.

Wiring to do on the combat side: call `figure.play_strike` when a swing starts, apply damage on
`strike_hit` (not on the button), `HitPuffs.spawn(figure.strike_point(), -facing, strength)`, and
`WeaponModels.attach` on weapon change.

## Poses: seated, passengers, falls, arm swing (agent/godot-anim, G-260…G-269), 24 Nov 2026
**Knockdown API (for `agent/godot-crash`; stable, committed first).** Both figures of a person
have the same four methods and one signal: `HumanFigure` (the player, fare passengers) and
`PersonView` (walkers, crowds, drivers from `PeoplePool`). The figure animates on its own node
only (procedural tumble, crumple, lying and get-up poses on the skeleton, no physics bodies);
whoever moves the body (`CrashFlight` through `RiderLink`, or the AI for a walker) keeps
moving the node as before, and the figure never moves its own origin.

```gdscript
## Knocked off the feet with `velocity` (m/s, scene space: the launch or the hit's push). Tumbles
## while airborne; lands by itself after the ballistic time of velocity.y (at least 0.35 s)
## unless play_landed() comes first. Calling it again while down restarts the fall.
func play_fall(velocity: Vector3) -> void
## The body touched the ground (optional; CrashFlight's landing): crumple, then lie still.
func play_landed() -> void
## Stand up from lying (or from wherever the fall is: it lands first). Takes GETUP_TIME seconds
## of game time, then emits got_up and the normal clips (gait, seated) take over again.
func play_getup() -> void
## &"" upright (normal clips), &"falling", &"down" (crumpling or lying), &"rising".
func knockdown_state() -> StringName
signal got_up
const GETUP_TIME := 1.2   # CrashFlight.RISE_TIME is 1.2 too (was 0.75; changed on this branch)
```

`PlayerRiderLink` already calls them from `CrashFlight`'s phases (flying → `play_fall(launch)`,
sliding → `play_landed()`, rising → `play_getup()`), so a bike throw through `Driving` needs
nothing more. The figure lies on its back, head away from the way it flew, soles and head
above the ground. The figures advance in the physics step (`HumanFigure.advance`,
`PersonView.advance`): a figure that is not advanced does not animate its fall either.

**Done (owner's phone report, 24 Nov).** All poses are procedural on the skeleton after the clip
(`src/player/poses/`: `PoseRig`, `SeatPose`, `Knockdown` + `KnockdownPoses`, `GaitSwing`),
shared by `HumanFigure` and `PersonView`. Decisions G-260…G-267.
- **Drivers seated** in car, auto, bike, bus (and every other vehicle): hip joints on the seat,
  palms on the grips (fingers closed), ankles on the footrests or pedals, torso leaning as the
  ride pose says, head turning into the steering; hands follow the turning handlebar or wheel
  (the model's `steering` node now turns). The ride pose's hand, foot and hub are measured from
  the model's own `grip_r`/`foot_r`/`steering`/`seat_driver` nodes (`VehicleModel.
  measure_ride_pose`); the driver is drawn in closed vehicles too. Traffic drivers take the same
  seat (`CityLife.driver_seat`, `RidePoses`).
- **Seat anchors** (driver, aisle, passenger doors and seats) are measured from the model's drawn
  ground (`VehicleManifest.apply_geometry`): from `chassis_to_model_y` every rider sank 7–10 cm
  into the seat (G-267). Collision boxes are unchanged.
- **Passengers seated and visible** in their own seat slots (`VehicleType.seats`, the model's
  passenger seats in order) in auto, car and bus; they sit down while entering and stand up
  while getting out (`FareFigures`).
- **Falls**: dive and roll three quarters of a turn, land on the back (or a push falls
  backwards), crumple, lie with one knee up and the head turned; get up through sitting, a
  crouch and one knee into the clip (1.2 s; `CrashFlight.RISE_TIME` raised from 0.75 to match).
- **Walk**: arms swing with the opposite leg (hands 0.47 m fore and aft, was 0.07), shoulders
  turn against the hips, small head nod, for the player and every street walker. **Run**: 15°
  lean, elbows ~90°, cadence 4.6 → 4.2 m/s per clip speed (~186 steps/min at 6.2 m/s), and walk
  blends into run by speed (2.6–4.0 m/s) on one normalised stride cycle.
- Tests: `tests/scene/test_poses.gd` (drivers, steering, passengers, swing, run, blend),
  `tests/scene/test_knockdown.gd` (API on both figures, a real bike crash). Screenshots:
  `tests/tools/pose_shots.gd` (into a scratch folder).

**Weak or not done.**
- Share-auto passengers face forwards (their seats face inwards; `facing` is not read yet).
- No prone pose: every fall ends on the back; a hit from behind dives and rolls to get there.
- The get-up's feet move fast in the crouch (about 0.1 m per frame at 60 fps); 1.2 s is short.
- The palms' facing on a steering wheel is not controlled (only position and finger curl).
- Seen only under the Compatibility renderer on llvmpipe, not on a phone.

## Glass HUD and the performance overlay switch (G-290 to G-292, agent/godot-ui), 24 Nov 2026
**Owner bug report from the phone, fixed.** (1) The FPS line showed in play: it is now off by
default. Single switch: `DebugSettings` (`src/ui/debug_hud/debug_settings.gd`, saved in
`chennai-debug-v1`); `DebugHud` shows its overlay panel only while `perf_overlay` is true. Turn it
on from the pause menu row "Performance overlay" or by five quick taps (0.8 s apart at most) on the
top-left corner (`CornerTaps`). **The perf agent's overlay uses that same flag** (merged: `PerfWiring` reads
`DebugSettings.shared().perf_overlay`, G-291). (2) Buttons are round or pill glass with
a thin outline and white icons or text, the accent only on the primary action and on a pressed
button; PAUSE is an icon. All styling comes from `UiTheme` (`glass_box`, `glass_plate`,
`style_glass`, `icon_button`) and `UiIcons`; add a new button through those, not a new StyleBox.
Visual size is smaller than the hit area (the drawn circle is inset), see G-290 for the numbers.
**Tests.** `tests/scene/test_hud_glass.gd` (new: layout at 915x412, 1830x824, 2400x1080 on foot and
driving, glass style, the gesture, the pause row, saving); `test_touch_layout.gd` and
`test_ui_layout.gd` check the overlay in its widest state (on). Screenshots:
`tests/tools/hud_shots.gd` (foot, near, driving, pause, `--overlay`).
**Found while looking at the owner's screenshots, not changed** (suggestions, not invented
features): (a) JOBS sat exactly under PAUSE (fixed, G-292); (b) the mission panel is large for one
line of objective plus a distance, and the stats pill above it repeats stage count the panel's title
already says; (c) the map credit shows the whole time on the bottom-right, next to GAS; the licence
needs it wherever the map is shown, so a shorter "(c) OpenStreetMap" in play and the full line on
the title and pause screens would free the corner; (d) the speed readout is a separate pill at
bottom-centre while the rest is glass of another opacity; (e) in the tilted night shot the objective
turns red under 10 s with the same weight as the title; (f) the title menu's CONTINUE row still has a
solid amber block and a yellow bar (not touched: this task named the in-game HUD); (g) the loading
and title screens still use `UiTheme._box` buttons with a solid amber pressed state.
**Not done / weak.** Real thumbs on a phone have not judged the smaller buttons; the visuals were
checked on the Compatibility renderer under xvfb only. GO INSIDE and dialog buttons use the pill
style but their sizes were not reworked.

## APK size diet (branch `agent/godot-sizediet`), 24 Nov 2026
**Done.** `docs/app-size.md` has the method, the breakdown, the diet with before and after, the
budget, the forecast and the Play plan. APK (release, arm64, local unsigned) 162.68 to 115.00 MB:
legacy cast and vehicles, `docs/` and the v1 chunks are no longer exported (the files stay in the
repository, the sync check is green). CI budget step (`APK_BUDGET_MB: 260`) and
`tools/apk_size_report.sh <apk>`. Size guards in `tests/unit/test_export_size.gd` and
`test_asset_budget.gd`.

**For other agents.**
- A new file under `assets/people/legacy` or `assets/vehicles/legacy` (sync tool) fails
  `test_export_size.gd` until it is added to `exclude_filter` in both presets.
- New textures of 256 x 256 or more must stay VRAM compressed; a WAV over 200 KB must be Ogg.
- The cast is the biggest line of the forecast (0.82 MB per person, 0.1 MB of it the five
  animations every GLB repeats): a shared animation library is the next real saving (cast agent).
- Non-resource data (`.bin`, `.json`) only ships if `include_filter` lists it: a new data folder
  needs a pattern in both presets.

**Weak or not done.** CI: phone APK 115.13 MB, smoke APK 119.73 MB (run 45381255694, all green). No `.aab`, no asset packs, no custom
template. Generated LODs, tangents and the world tile format were measured, not changed.


## Take over (branch `agent/godot-take`, 24 Nov 2026)
**Done.** The carjacking was never added to the game; now `Main` wires `Carjacking` to the life
layer and the ACTION button (G-300). TAKE OVER is offered beside a moving or stopped car, auto or
bike; pressed, the driver is pulled out through the boarding's pull phase, the player gets in on
the right and drives, the driver staggers and runs off. Tests: `scene/test_city_life.gd`
(moving car, moving bike, bus refused, refused while boarding, adults-only drivers, bookkeeping
and freeing a vehicle left far behind), `scene/test_game_vehicles.gd` (end to end in `Main`),
`unit/rules/test_carjack.gd`.

**Weak or not done.**
- No `Wanted` instance exists in the game, so there is no heat yet: hook `Carjacking.wanted`.
- The pulled driver's fall is a lean while staggering (no fall clip); the moving vehicle stops
  dead at the press instead of braking.
- Seen headless only; not on a phone, no screenshots (nothing new is drawn).


## Performance (G-250…G-259, branch `agent/godot-perf`), 24 Nov 2026
**Where things are.** `src/game_engine/quality/` (`QualitySettings` presets, auto-detect, save
section; `QualityApplier`; `FrameStats` and the verdict), `src/app/perf/` (`PerfWiring`: applies
presets to the game, frame stats, probes, perf log, pause-menu summary; `FeatureSwitches`),
`src/ui/debug_hud/perf_overlay.gd` (overlay and switch panel), `tools/compat_preset.py` (the
Compatibility APK's preset, made in CI), `docs/performance.md` (owner instructions, bisect, costs,
presets). Tests: `tests/unit/test_quality_settings.gd`, `tests/scene/test_perf_wiring.gd`.

**How other agents use it.**
- A new optional system: add a row to `FeatureSwitches.ALL` and a branch in `apply(id)` that
  hides or pauses it (never frees); it then appears in the panel and in safe mode.
- A new quality knob: a key in all three rows of `QualitySettings.TABLE` (the unit test checks
  every row has every key and that numbers rise Low → High), applied in `PerfWiring.apply()`.
- Merged chunk meshes are on render layer 2 (`ChunkBuilder.RENDER_LAYER`); any light that should
  not light the whole city leaves that bit out of its cull mask.
- **Graphics row (for agent/godot-ui's scrollable settings list):** `PerfWiring._add_rows` adds the
  setting `&"Quality"` to the pause menu and the title SETTINGS through `add_setting(id, label,
  press)`. Its label is two lines: `QualitySettings.row_label()` ("Graphics: Auto (Low)") and
  `QualitySettings.explain()` (what the level trades). A press runs `next_preset()`: Auto → Low →
  Medium → High → Auto. Auto is the detected level under `auto_cap`; in play it drops one level
  when the frame rate stays under 24 fps for 10 s after a 5 s warm-up (toast through the mission
  HUD) and saves the cap, so the next start begins there. A chosen level is never dropped.
  The same file adds `&"PerfOverlay"` (both menus) and `&"PerfSummary"` (pause menu: copies the log).
- agent/godot-ui's DebugSettings: when it lands, read the overlay's on/off from it in
  `PerfWiring._ready`/`_on_settings` instead of `QualitySettings.overlay` (one line).
- Measuring: the scratch harnesses (boot `Main`, teleport, warm up, measure) are described in
  `docs/performance.md`; they are not committed.

**Weak or not done.**
- Nothing here ran on a phone. GPU costs are estimates from llvmpipe; the overlay and log are how
  the owner's phone will tell us. Whether the Vulkan or the GL APK is faster on the Adreno 613 is
  unknown until the owner tries both.
- Draw calls were not halved (about 110 → 90-120 at T. Nagar): Low's gain is per pixel. Halving
  them needs fewer chunk layers or merging materials (not done).
- Streaming stalls: every main-thread streaming step stays under a millisecond here; the 30-230 ms
  stalls measured on the loaded build machine fell in the bookkeeping part together with OS
  pre-emption of a control loop, so their cause on the phone is not proven. The hitch counter and
  its breakdown line in the overlay and log will say what a slow frame was made of on the phone.
- Godot's thread priorities do not reach Android's scheduler; Low builds one chunk at a time.
- The feature-switch cost measurement is in real time (an overlay, not a test).
- Figures beyond the animate reach slide in a held pose (by design, the coordinator's rule).

**Second round (G-340…G-345), after the owner's phone data (POCO M6 Pro, Adreno 613, build afed12f:
High, 16-19 fps, GPU-bound at 56 ms GPU, 2460x1080 with MSAA 2x).**
- Why High: not the detection table (it gives Low for "Adreno (TM) 613", now tested with that string
  and in a booted game); the level was saved by an earlier build whose row cycled Low → Medium → High
  with no Auto. The save section is now v2: old saves keep their switches, never their level.
- Low now cuts pixels: 65 % bilinear, no MSAA, 18 m hard shadow, per-vertex lighting on the city's
  shared materials and a vertex-lit copy of the ground and water shaders. Numbers in
  `docs/performance.md` (lavapipe, Mobile renderer, Vulkan).
- City materials have no specular term at any level (suspected cause of the white dots on glass and
  walls; not reproduced here, needs the phone).
- The overlay sits under the title and pause menus (7 under 8, with agent/godot-ui2, G-350) and hides
  while paused or while a menu or the Jobs list is open.
- Hitch breakdown (`FrameTimeline`, `ThreadClock`): every hitch line now says which part of the frame
  took the time, what was created, freed or uploaded, and whether the main thread was working or
  waiting for a core. The overlay and the log tally the causes.
- `AiPopulation.adopt` moved off the main thread (it was the 70-340 ms traffic hitch every 500 m and
  at every jump).
- **Road detail by preset:** `PerfWiring.set_road_extras` sets `CityWorld.road_extras` (agent/godot-roads,
  G-317) from the preset when the property exists: on the city the moment it joins Main (before
  `setup`) and on the streamer's kit for chunks built later. Checked by a trial merge of
  agent/godot-roads (`test_presets_apply_live` then asserts Low on the city and the kit).
- **Merging agent/godot-roads (coordinator):** its `street_lights.gd` rewrite conflicts with this
  branch. Keep from this branch the `pool` property (quality presets: 0/2/6 real lights, the trial
  merge failed to parse without it) and the lights' `light_cull_mask` without
  `ChunkBuilder.RENDER_LAYER` (G-259: lamps lighting the 250 m chunk meshes doubled the dusk frame).
  Its halos are 2.6 m quads, not full-screen.
- **Hitches (G-344, G-346):** state changes no longer recompile pipelines (the shadow atlas size and
  filter are set only on a real change); the AI area hand-over runs on the AI thread; `ShaderWarmup`
  draws a walker and every traffic kind behind the loading screen. Driving 70 s at 15 m/s headless:
  0 frames over 50 ms (was 4-8, worst 340-420 ms).
- **Not done:** draw calls per chunk were not merged. The phone's overlay showed render CPU at
  1.2-1.4 ms a frame and 143 draws (under the 230-300 budget) while the GPU took 56 ms, so fewer
  draws would not have moved its frame; merging the walls, roofs, objects and decks needs one atlas
  and changes the layers the feature switches and shadow rules address. One 244 ms frame at play
  start remains: the physics engine's step with the main thread blocked for 203 ms (waiting, not
  working), cause not found. The white dots on glass were not reproduced here (needs the phone).


## Crashes: bands, effects, shake (agent/godot-crash, G-270…G-275), 24 Nov 2026
**Done (yard and unit tests, desktop headless; not on a phone).** The owner's bug (hitting
another bike threw the rider far) was AI traffic being kinematic: Jolt stopped the player dead as
at a wall and the old rule judged that full change. `CrashRules` now judges a severity (the
measured change, shared by mass against traffic) in bands bump / shaken / fall / thrown, with the
contact angle (side hits topple bikes sooner, rear hits never throw); per-kind `fall_from` and
`fall_base` in `vehicle_types.json`. Hits leave a wobble and body damage (darker paint, sag,
smoke when wrecked); `DrivingWiring` adds sparks and glass (`src/vehicles/crash_effects/`),
camera trauma (`FollowCamera.add_trauma`, off with reduced motion), haptics for bumps and falls,
and a honk from a hit traffic vehicle (`DrivingWiring.reaction` → `VehicleSounds.on_reaction`).
Numbers in G-270 and G-273.

**For other agents.**
- Listen to `Driving.bumped` for small hits (not a crash: missions ignore it); `crashed` now also
  carries `&"fall"`. `Driving.last_hit` is the last judged hit including bumps.
- `CrashRules.Outcome.hit` has the contact point, normal and the other body.
- **agent/godot-anim:** this branch leaves `PlayerRiderLink` as on feat/godot-chennai, so your
  `_show_knockdown` calls to `play_fall`/`play_landed`/`play_getup` merge as they are (trial
  merge of both branches: no conflicts, crash tests run on it). `RISE_TIME` is 1.2 s on both.
  `RiderLink` also fires `_show_fall`/`_show_landed`/`_show_getup` hooks for other links.

**Weak.** Traffic does not react physically to being hit (no shove, its rider never falls; only
the honk hook); people get no reaction hook (CityLife has none). Smoke is grey alpha spheres
(cheap, reads as smoke at a distance, blobby up close). No dent geometry: damage is paint, sag and
smoke. Effect cost measured on the desktop only (G-273). The player still stops dead against a
light traffic vehicle (the solver's wall); only the judgement is shared by mass.
## Thrown on boarding; people react to hits (agent/godot-crash2, G-360…G-363), 24 Nov 2026
## Thrown on boarding; people react to hits (agent/godot-crash2, G-340…G-343), 24 Nov 2026
**Owner's phone report on afed12f, fixed.** (1) "When I entered the bike I was thrown away for a
long distance": root cause G-360. After TAKE OVER the traffic view of the taken agent was hidden
in the bike's place; when the player sat down the agent was respawned and the view, shown and
re-placed in the same frame, swept out of the bike's box at thousands of m/s (Jolt moves
kinematic bodies with `MoveKinematic` even with `sync_to_physics` off): the bike got up to
500 m/s and the rider was thrown. Views now jump with their box off for a step. The same sweep in
the player's own body shoved vehicles on getting out (G-361). (2) "Why is the NPC standing after
hitting the bike?": walkers and crowd adults stagger or are knocked down, lie, get up and walk on;
traffic bike and auto riders hit hard fall off, the bike lies over until they are back;
bystanders look and scatter; a car near by honks (G-362, G-363). Never a child.

Tests: `scene/test_boarding_safety.gd` (in `main.tscn`: the parked bike, auto and car boarded
between parked bikes, and four take-overs of moving traffic; standing 5 s and riding off: never
thrown, within 3 m of the vehicle, no hit felt standing), `scene/test_traffic_view_teleport.gd`
(the mechanism, deterministic: a hidden view shown far away in five directions, a visible one
re-placed through a bike, getting on and off three kinds never shoves the vehicle),
`unit/test_street_hits.gd`, `scene/test_street_reactions.gd` (fast walker falls and walks on, slow
walker staggers, traffic rider falls off and the bike waits, a child in the path is passed and
never knocked down).

**Weak or not done.**
- Headless and xvfb (llvmpipe) only; not on a phone.
- The end-to-end take-over test failed before the fix in 2 of 3 runs only (whether the sweep hits
  depends on the respawn direction); the yard test is the deterministic one.
- The signal-11 crash in the full run on agent/godot-merge-12 was a data race (G-364): the
  carjacking's scare of walkers ran from `Driving`'s physics step while the AI thread stepped the
  same agents. It now runs between steps, and `CityLife` reports any change to agents made while
  the step may run (`stats.off_step_changes`, asserted 0 in the city tests). The crash itself was
  intermittent and was not seen in my own full run on that head, so the proof is the guard
  (it reads 1 with the old code in both take-over tests) and the reasoning, not a reproduced crash.
- The intermittent "thrown" in the take-over test's ride-off (75 km/h once here, 58.6 km/h
  against `Solids4` in CI on 882baff) was a real crash, not a fling: half throttle takes a bike
  to 16 m/s in 3 s, and the ride-off went straight ahead from wherever the taken bike stood, so
  sometimes into a building. The test now turns the standing vehicle onto a run with nothing
  solid for 40 m, rides 2 s at 30 % throttle, and fails a throw or fall only if no static solid
  was hit first (15 runs in a row green). The crash rules are unchanged.
- A crowd adult knocked down is drawn back at their spot when up (a pop of a metre or two); crowd
  people only turn to look, they do not flee. Children in crowds only step aside by the crowd's
  existing make-way rule (0.5 m round vehicles, at 30 Hz): no child is ever struck or knocked
  down, but a fast car can pass close to a child at a station crowd.
- The pulled-out carjacked driver still only staggers (Carjacking's own runner, not this hook).
- No HUD message, no `Wanted` (none exists in the game).
- A knockdown instantiates the person's figure the first time (1.1–1.8 ms on the desktop).

## Performance (G-250…G-259, branch `agent/godot-perf`), 24 Nov 2026
**Where things are.** `src/game_engine/quality/` (`QualitySettings` presets, auto-detect, save
section; `QualityApplier`; `FrameStats` and the verdict), `src/app/perf/` (`PerfWiring`: applies
presets to the game, frame stats, probes, perf log, pause-menu summary; `FeatureSwitches`),
`src/ui/debug_hud/perf_overlay.gd` (overlay and switch panel), `tools/compat_preset.py` (the
Compatibility APK's preset, made in CI), `docs/performance.md` (owner instructions, bisect, costs,
presets). Tests: `tests/unit/test_quality_settings.gd`, `tests/scene/test_perf_wiring.gd`.

**How other agents use it.**
- A new optional system: add a row to `FeatureSwitches.ALL` and a branch in `apply(id)` that
  hides or pauses it (never frees); it then appears in the panel and in safe mode.
- A new quality knob: a key in all three rows of `QualitySettings.TABLE` (the unit test checks
  every row has every key and that numbers rise Low → High), applied in `PerfWiring.apply()`.
- Merged chunk meshes are on render layer 2 (`ChunkBuilder.RENDER_LAYER`); any light that should
  not light the whole city leaves that bit out of its cull mask.
- agent/godot-ui's DebugSettings: when it lands, read the overlay's on/off from it in
  `PerfWiring._ready`/`_on_settings` instead of `QualitySettings.overlay` (one line).
- Measuring: the scratch harnesses (boot `Main`, teleport, warm up, measure) are described in
  `docs/performance.md`; they are not committed.

**Weak or not done.**
- Nothing here ran on a phone. GPU costs are estimates from llvmpipe; the overlay and log are how
  the owner's phone will tell us. Whether the Vulkan or the GL APK is faster on the Adreno 613 is
  unknown until the owner tries both.
- Draw calls were not halved (about 110 → 90-120 at T. Nagar): Low's gain is per pixel. Halving
  them needs fewer chunk layers or merging materials (not done).
- Streaming stalls: every main-thread streaming step stays under a millisecond here; the 30-230 ms
  stalls measured on the loaded build machine fell in the bookkeeping part together with OS
  pre-emption of a control loop, so their cause on the phone is not proven. The hitch counter and
  its breakdown line in the overlay and log will say what a slow frame was made of on the phone.
- Godot's thread priorities do not reach Android's scheduler; Low builds one chunk at a time.
- The feature-switch cost measurement is in real time (an overlay, not a test).
- Figures beyond the animate reach slide in a held pose (by design, the coordinator's rule).

**Update (settings and the top-right row, G-293).** Merged `agent/godot-perf`; the pause menu and the
title both carry Graphics and Performance overlay rows (`PerfWiring._add_rows`) and both lists scroll
(`UiTheme.touch_scroll`). The top-right row is EXIT (driving), PAUSE, JOBS: rects never intersect and a
tap on each reaches its handler (`test_every_top_right_button_takes_its_tap`). Not tested: a real finger
drag on a phone (a synthetic touch drag does not reach `ScrollContainer` in a headless SubViewport, so
the test checks the deadzone setting and that the end of the list scrolls into view).

## Touch scrolling and menus above the overlay (G-350, agent/godot-ui2), 24 Nov 2026
Owner bug: pause/settings lists did not scroll smoothly with a finger. Fixed with `TouchScroll` (see
G-350): drag, inertia, edge bounce, tap still presses, draggable 18 px bar, used by every scrolling
menu. Tests: `tests/scene/test_touch_scroll.gd` injects `InputEventScreenTouch`/`ScreenDrag` (and mouse,
and both at once like a phone) into the viewport at 915x412, 938x412, 915x458 and 2460x1080 and
asserts proportional scroll, tap on the right row, flick and rest, bounce, bar drag, last row reachable.
Pause and title are above the overlay (layer 8 over 7) and the overlay hides under the pause menu and the
Jobs dialog. For `agent/godot-perf`: `PerfWiring._show_overlay` now keeps `_overlay_wanted`; the per-frame
code sets `overlay.visible` from it and `_modal_open()`.
**Not done / weak.** Not run on a phone: the tap replays a mouse click at release, so a pressed look shows
only at release; at 2460x1080 raw the pause list fits without scrolling (the phone's real viewport is
938x412); the mouse wheel still uses the engine; horizontal scrolling is not handled (none is used).

## Railway (phase 6), branch `agent/godot-railway`, 24 Nov 2026
**Done (decisions G-320…G-334, tests run here):**
- `src/rail/`: GDScript port of the Three.js `packages/rail` (path, motion, timetable, rules,
  doors, station layout and boards, platform crowds), the owner's cab prototype as rules
  (`CabDrive`) and level crossings (`LevelCrossing`). Tests translated from `rail.test.ts`,
  `doors.test.ts`, `station.test.ts` and `apps/game/src/rail.test.ts` (`tests/unit/test_rail*.gd`).
- `tools/rail/build_rail.py`: port of `build.ts`; rebuilds the Three.js `rail.json` value for value
  (`test_build_rail.py`, also in CI) and writes `world/rail/rail.json` (one network: Beach–Tambaram
  both ways, MRTS both ways on its viaduct, Central–Arakkonam, Central–Sullurpeta, eight express
  services out of Central; 23 stations; 5 crossings). Coverage: `world/rail/RAIL.md`.
- `src/game_engine/rail/`: track chunks (merged, worker-built, overhead line at LOD), stations
  (decks, ramps, sheds, Tamil-over-English yellow boards, departure board, stop boards, starter
  signals, MRTS stairs), instanced trains from `assets/trains/*` (MultiMesh per car type and LOD,
  sliding doors), crossings, coach and cab interiors.
- `src/app/railway/`: `Railway` (riding, driving, crowds, crossings, HUD data) and `RailwayWiring`;
  `src/ui/rail_hud/` (glass HUD, lever, speedometer, timetable and route map). Main has a fifth
  loading step "Running the trains". Scene tests: `tests/scene/test_railway.gd` (railway.spec.ts
  port plus the cab), `test_rail_hud_layout.gd`.
- Screenshots and measurements: `tests/tools/rail_shots.gd` (header has the command).

**Shared files touched (small, additive):** `main.gd` (step 5, `railway`), `city_life.gd`
(`extra_obstacles`, `extra_people` hooks), `player_controller.gd` (`vehicle_gait`), `ai_area.gd`
(reads `world/rail/rail.json`), the CI workflow (runs the rail builder tests), `LICENSES.md`.

**Merged with feat/godot-chennai (glass UI, perf presets): the HUD uses `UiTheme.glass_box`, the
railway follows `QualitySettings`. Still to do after nav/roads:** add the rail lines as a
layer of the nav agent's city map (`Railway.show_timetable` builds the same data); reconcile with
the transit agent's `world/transit` rail lines (their train stub should ride these trains).

**Weak or not done:** see the decisions' notes; in short: lines stop at the Three.js map box
(trains pop in and out mid-city in the regional world); four-car rakes; no train horn, rumble or
crossing bell recordings (bus horn stands in); wheels and bogies do not turn; road direction at
crossings assumed square; OSM platform slabs from the detail layer can double the drawn platforms;
no foot-over-bridges or booking offices drawn; seated pose in the coach is the generic passenger
pose; express trains cannot be boarded at Central's terminus platforms when they arrive (they
terminate) and only leave once per two game hours; nothing checked on a phone.

## Hero models (G-390 to G-393, agent/godot-hero), 25 Nov 2026
**Done (tests run here, `./run_tests.sh --filter=landmarks`: 26 tests).** Chennai Egmore rebuilt as a textured hero
model (3,676 / 770 / 124 triangles, atlas 140 KB PNG, towers with domes, kiosks and a clock, arcaded bays,
three-span shed, entrances on the south porches) and Kathipara Junction added (4,180 / 1,465 / 336: coping,
painted kerbs, pier guards, joints, lamps, six Tamil/English gantry boards on the chunk builder's own decks).
Pipeline: atlas painter and UV projection in `tools/blender/landmarks/` (`atlas.py`, `lkit.py`), hooks
(`entrances`, `peace_zone`, `facts_card`) in the spec, `LandmarkModels.atlas_material`, `_boards`.
**Weak or not done.** Central, Ripon, Kapaleeshwarar, Santhome and the lighthouse were not upgraded (time). Egmore is not
compared with a photo; the clock tower and heights are estimates. Kathipara's details are drawn within 200 m of
the junction only (the long arms keep the plain decks); its deck heights are the world's estimate. The hero
material is not switched to per-vertex lighting by the Low preset (`CityMaterials.set_flat` knows only the
shared materials). Tamil place names on the boards need a native speaker. The peace zone has no consumer.
Seen only on llvmpipe (Compatibility), not on a phone.

## Roads (branch `agent/godot-roads`, 24 Nov 2026)
**Done.** Class-based road detail, G-310 to G-313 (`docs/roads.md` has the research status, the
class table, the numbers and the cost): worn asphalt, concrete lanes, slab footpaths, laterite
verges, black-white and yellow-black kerbs, faded and yellow paint, zebra crossings and stop lines on
junction nodes, manholes, patches and potholes, drains, planted street trees and poles, four tree
silhouettes in two draw calls, overhead wires, median shrubs, tree guards. Tests:
`unit/test_road_detail.gd` (classes, markings, crossings on junction nodes, trees off the carriageway,
determinism, chunk cost). The ground atlas is 16 tiles now: re-bake with
`tools/bake_city_textures.gd -- --only=ground` (xvfb), then re-import.

**For other agents.** `GroundMeshes.build` takes a `RoadDetail.Plan` (null keeps the old look);
`Kit.road_detail` and `CityWorld.road_detail` switch it off; `CityLayout.along` now holds every road
that is not a footway; `GroundMeshes.lane_lines` returns `Vector3` (offset, dashed, yellow).

**Weak or not done.** No reference photo was viewed: Commons refused the downloads (429 with a
600 s retry, and `thumb` blocked by the network policy). The owner can supply photos. Footpaths
have no collider; poles on residential streets do not light up at night; no hoardings, stalls,
flyover pillars, median railings or road signs; llvmpipe only, not a phone.

**Roads addendum (owner photographs).** Rural class (G-314) and road condition (G-315) added from ten
owner-supplied photographs (`docs/roads.md`). Ground atlas is 21 tiles; re-bake with
`tools/bake_city_textures.gd -- --only=ground`. `RoadStyle.feel(condition)` is the hook for vehicles (not wired).

**Lamps addendum (G-316).** Pole kinds (`arm`, `twin`, `mast`, `rural`), `RoadLamps`, one additive glow mesh in
`StreetLights` (replaces the sodium head box; `set_lamps(points, tints)` with the head height in y).
Weak: halos are crossed quads, not billboards; masts and twins have no night-time stays; pools are one flat quad each.

**Merged with the performance branch (roads into feat after G-340…G-346).** `StreetLights` keeps the roads glow
mesh (halo and pool in one additive draw, tinted per lamp, at each lamp's head height) and the perf rules: `pool`
(0 / 2 / 6 real lights by preset), the lights' cull mask without `ChunkBuilder.RENDER_LAYER`, the nearest-few scan,
the glow hidden by day. The sodium pool MultiMesh is dropped (the glow mesh carries the pool). `city.road_extras`
follows the preset through `PerfWiring.set_road_extras` (tested on Low in `test_perf_wiring.gd`). Weak: with no real
light on the chunk meshes the road under a lamp is lit only by the pool quad (13 m under a 9 m head, scaled by
head height, 0.22 m up so it clears a footpath; a high mast's pool is 34 m wide and 0.6 m up). Seen on llvmpipe only.

## Combat in play (agent/godot-combat, G-410…G-429), 25 Nov 2026: interfaces with agent/godot-combat-visuals
Written first, before the code, so the two branches meet. The combat agent wires health, melee,
weapons and pickups, gangs, Wanted and police into the game; the visuals agent owns the strike
and carry poses, hit puffs, weapon models in hand and motion blur. The combat side only calls
the names below through `CombatFx` (`src/app/combat_wiring/combat_fx.gd`). Both branches are merged
now: `CombatFx` calls the real `CombatFigure`, `HitPuffs` and `WeaponModels` (the run-time lookup
stubs are gone).

**On both figures** (`HumanFigure`, the player; `PersonView`, enemies and officers), visuals agent:
```gdscript
## Start a blow: kind &"punch" or &"bat"; side 1 right hand, 0 left. Timed by
## Strikes.STRIKES[kind] (windup 0.12/0.22 s, recover 0.26/0.38 s): the blow must be drawn
## landing at `windup` seconds, when the combat rules apply the damage.
func play_strike(kind: StringName, side: int) -> void
func is_striking() -> bool
## Box held in both hands (kind &"box"; &"bag", &"push" as in carryPose.ts), or put down.
func carry(on: bool, kind: StringName) -> void
```
**Effects**, visuals agent, pooled and allocation-free per frame:
- `HitPuffs` (a Node3D the combat side adds under the world once): `spawn(position: Vector3,
  normal: Vector3, strength: float)`; scene position of the contact, normal pointing back at
  the striker, strength 1 a punch, 1.4 a bat, 0.6 a bullet.
- `WeaponModels`: `static attach(figure: Node3D, weapon_id: StringName)` and `detach(figure)`.
  Ids are the Three.js set that exists: &"bat", &"pistol", &"shotgun", &"smg" (no stick or
  bottle exist in the Three.js weapon table; not added). The player shows the gun in hand when
  loaded, else the bat if owned; enemies with a bat always, with a gun while aiming.

**What the combat side provides** (for their tests and screenshots): `Strikes` (`src/combat/
strikes.gd`: STRIKES, strike_kind, KNOCK_BACK, knock_back_room) and `SwingClock`; the combat
wiring calls `play_strike` when HIT is pressed and on each `enemyWindup`, `HitPuffs.spawn` on each
landed blow or bullet, `WeaponModels.attach/detach` when the shown weapon changes, `carry` while a
goods objective is carried on foot. Flinches and falls of struck people use the existing
knockdown API (`play_fall`, `play_landed`, `play_getup`). Classes are found by `class_name`
(`ProjectSettings.get_global_class_list()`), so file paths are the visuals agent's choice.

## Combat in play: what was built (agent/godot-combat, G-410…G-420), 25 Nov 2026
**Done.** Combat, weapons, gangs, pickups, the wanted level and the police are in the running game
(`src/app/combat_wiring/`, made in loading step 4 by `Main._add_combat`). Health heals after six
seconds unhurt; the HUD row (bar and stars) sits under the money line; HIT, FIRE and the weapon pill
are on the foot controls (F / R / Q, pad B / RB / Y). Stage fight groups appear when their objective
starts and `cleared` reaches the mission runner, so stages 7 to 10, 12 to 15 and the beach-road brawl
(Godot 20) finish and pay; stage rewards hand over their guns. Knocked out: ₹100, the stage restarts
at the start. Busted: the fine, weapons taken, released outside the nearest OSM police station.
One `Wanted` (`PoliceWiring.wanted`): the carjacking and the street reactions report to it.
Police cars drive the AI's road graph (`Pursuer`), deploy officers, search, stand down; a roadblock
from four stars. Children never: civilians the rules may hit are adults only, and a crowd's children
are not drawn within 45 m of a fight (`FightSafety`, `CityLife.fight_points`).

**How to use.** `main.combat` (`CombatWiring`): `combat` (the rules), `arms`, `police`, `fighters`,
`hud`, `snapshot()` for tests. Tests on a flat 40 km ground: `tests/support/combat_ground.gd`
(`CombatGround.make_fight(save, weapons_save)`, then `await ready_fight()`). Screenshots and the
fight's cost: `tests/tools/combat_shots.gd` (header has the command).

**Measured (desktop, xvfb llvmpipe, `tests/tools/combat_shots.gd`).** The combat step on the main
thread: idle median 0.23 ms (p95 0.41), stage 7 fight with three thugs median 0.30 ms (p95 0.76,
max 2.7), a two-star pursuit median 0.25 ms (p95 0.40 to 1.2: route planning). Inside the 2.5 ms
budget; the enemy figures' animation is counted in the frame, not in this step. Not on a phone.

**Weak or not done.**
- No colliders on enemies: the player can walk through them (the Three.js game had kinematic boxes).
- Police cars are kinematic views that do not steer round traffic; traffic stops for them (their
  boxes join `CityLife.extra_obstacles`), but a car can still overlap a vehicle it drives into.
- The stage 11 courier chase still has no drawn quarry; the drive-by ride is teleported in its test.
- Enemies stand at y 0 (the city is flat today); decks would need a ground ray per enemy.
- Carjackings now bring the police (G-418): the take-over test gets two or three stars and cars
  pull up beside it. G-421 stopped them shoving the taken vehicle; the bike "thrown from Solids"
  flake seen before this branch's wiring (CI run 45533381041) is crash2's, not this branch's.
- Sound: cues `punch`, `whiff`, `shot`, `hurt`, `fail` are counted but have no recordings yet.
- Headless and xvfb only; nothing on a phone.
## Trees (phase 7, branch `agent/godot-trees`, G-380 to G-388, 25 Nov 2026)
**Done.** The owner's "trees need improvement": a real tree kit. Full description, photograph notes, tables and weak
spots in `docs/trees.md`; decisions in `technical-decisions.md` (G-380…G-388).
- `src/game_engine/trees/`: `TreeSpecies` (18 species: neem, rain tree, banyan, tamarind, gulmohar, coconut, palmyra,
  mango, peepal, casuarina; oleander, bougainvillea, croton, grass tuft, scrub; bare, snag and dead-palm trees),
  `TreeModels` (three LODs each, built in code on a worker), `TreeAtlas` + `assets/trees/` (one 1024x512 atlas, 0.7 MB
  VRAM-compressed, CC0, painted by `tools/trees/bake_tree_atlas.py`), `trees.gdshader` (alpha cut, wind in the vertex
  stage), `TreeKit`, `TreeBatch` (a MultiMesh per species per LOD per chunk, LOD sort by distance, hysteresis, shadows from
  LOD 0 on High), `TreeLod`, `TreeQuality`. `src/game_world/city/`: `TreeStyle` (what grows where), `TreePlan` (what
  stands where), `TreeSpot`.
- Wired: `ChunkBuilder._add_trees` (`Build.tree_batch`), `Kit.trees/rail_index/focus/tree_species/under_species`,
  `CityMaterials.trees` (replaces `foliage`), `CityWorld.set_rail_index` (called by `Railway.prepare`),
  `QualitySettings.TABLE` (9 new keys), `PerfWiring.apply`, `export_presets.cfg` (include `assets/trees/*.json`).
  The old tree and palm meshes and G-312's scale trick are gone; the roads work's species ids are kept.
- Tests: `tests/unit/test_trees.gd` (12 tests): species and models, budgets per LOD, outlines, one atlas and the wind
  data, atlas size and licence rows, the LOD rule, nothing inside buildings or on carriageways, species by area,
  determinism, draw calls and LOD counts, quality caps, pruning near rails. `test_perf_wiring.gd` checks Low.
  Tools: `tests/tools/tree_gallery.gd` (every species, three LODs, `--flat`), `city_shot.gd` gained `--snap`, `--flip`,
  `--quality=`.

**Measured** (llvmpipe, Compatibility, 915x412, camera 9 m behind and 2.8 m up; before = the roads merge `fb5f8de`,
after = this branch; the box was at load 17-22 so only counts are exact):

| Spot | Draws before / after (High) | Primitives before / after (High) | Medium, Low draws |
|---|---|---|---|
| T. Nagar, Sir Thyagaraya Road | 43 / 63 | 310,658 / 265,238 | |
| Mylapore, park avenue (5834, 5371) | 37 / 70 | 161,514 / 106,669 | |
| Anna Nagar avenue (806, 30) | 33 / 61 | 199,421 / 162,990 | 43, 37 (primitives 155,679, 152,043) |
| Rural road, Tambaram side (-11779, 18997) | 40 / 83 | 216,721 / 158,293 | |
| Hill road | none in the data (flat city, no height) | | |

Tree draw calls are about 4.5 a chunk (a species draws one mesh a LOD in use, never more than two; a far chunk one per
species), against two a chunk before. Primitives fall because the old trees had no far LOD. Main thread, walking at 8 m/s
through the same spots (the `TreeBatch._process` calls only, 400 frames): average 42 to 216 microseconds a frame,
95th percentile 68 to 240 microseconds, 99th 0.1 to 5 ms and a worst frame of 1 to 33 ms on the loaded box (3 ms on the
quietest run); before, trees cost nothing per frame (static MultiMeshes). A sort goes one species a frame and the first
sort of a chunk runs on the worker. The streaming test's main-thread budget holds.

**Weak or not done.** Species are estimates (no species tag, no forest or hill height in the data). Draw calls are the
cost: about +20 to +40 over the loaded chunks on High (+4 on Low). No impostors beyond LOD 2, no cross-fade, wind is a
vertex sway only. Seen under Compatibility on llvmpipe only: not the Mobile renderer, not a phone. The painted atlas is
stylised. The first sort after a preset change rebuilds every species of every chunk at once over a few frames.
## Sounds, phase 6 leftovers (G-370 to G-379, agent/godot-sounds), 25 Nov 2026
**Done (tests run here; no one has listened to any of it):**
- `RailSounds` (`Sound.rail`) and its wiring in `src/app/railway/railway.gd`: EMU horn by distance,
  the platform chime, door chime and doors (ridden, driven and cab doors), the rumble, wheel clatter
  and brake squeal of the nearest train or of the one the player rides or drives, the crossing bell
  (level by distance and boom position) and the booms' own sound. The old stand-ins (bus horn and door
  for the train, the generic chime cue, the counted-only bell) are gone.
- A `goods` sound kind (engine, horn); `share_auto`, `goods_carrier` and every `bus_*` variant now map to
  their own sounds (the vehicles' variant ids used to fall back to the hatchback's).
- `bed.market`, `bed.tea` and a far `bell.temple` follow the place kind that `CityLife` already
  computes (`Sound.set_street`); `SoundProfiles.street_levels`, `temple_bell_wait`.
- `SoundCredits` on the (now scrolling) ABOUT page: every CC-BY recording with its author.
- Tools: `fetch_commons.py` (polite downloader), `import_recordings.py` (now normalises to -16 LUFS,
  `speed`, `highpass`, measures), `synth_extras.py` (documented synthesis), `measure_manifest.py`,
  `test_audio_files.py` (CI step, needs numpy). The manifest rows carry `metrics`.
- Tests: `test_sound_recordings.gd` (every listed sound exists, loops do not click, loudness range,
  no clipping, size budget, a licence row per file, credits), `test_rail_sounds.gd`, bus/train/street mix
  limits in `test_sound_mix.gd`, `test_sound_system.gd` (rail loops, bell, booms, street beds, temple bell).

**Real vs synthetic** is in `docs/sound-recordings.md`: only the temple bell is a new real recording.
Wikimedia Commons rate-limited every download after the first three (HTTP 429, `Retry-After: 600`, still
429 after an hour of ten-minute retries); the Internet Archive, Freesound and similar are blocked by the
network policy. The candidates found are listed there, ready to import.

**Weak or not done:** the thirteen rail and street sounds are synthetic and unheard; the auto, bike,
thumper, bus, ambulance and goods engines, the bus horn and door are still the synthesised stand-ins;
`bed.market` is a murmur with no words, `bed.tea` a guess; `crossing.bell` rings at a fixed
rate whatever the crossing; no Doppler on passing trains; the train's own sounds are not muffled by
the player's `enclosed` state. `tests/scene/test_city_streaming.gd::test_main_thread_budget_under_cpu_load`
(a wall-clock test) fails on this machine (53 to 75 ms against 16) and also on the base commit
(27 ms there, measured in a clean worktree): unrelated to sound.

## Benchmark mode (G-400…G-405, branch `agent/godot-bench`), 25 Nov 2026
**What it is.** Settings → "Run benchmark" (title SETTINGS and pause menu) or `--benchmark` after
`--` runs a fixed 90 s route in game time (morning Anna Salai, 18:40 Kamarajar Salai, night EVR
Periyar Salai, Egmore platform with a train, Ranganathan Street market, Anna flyover deck, a 360 m
drive into new chunks) at the player's level and then the other two, and shows a one-screen card
(recommendation, renderer, device, build, a table per level). The same goes to
`user://benchmark.json` and `user://benchmark.txt`. Owner instructions: `docs/performance.md`
("The benchmark: one tap, one screenshot").

**Where things are.** `src/app/benchmark/` (`BenchmarkRoute` the route and camera poses,
`BenchmarkStats` a segment's numbers, `BenchmarkReport` recommendation and files, `BenchmarkDevice`
device, commit and thermal, `BenchmarkRunner` the run, `BenchmarkWiring` rows and flags),
`src/ui/benchmark/` (`BenchmarkCard`, `BenchmarkBanner`), `QualitySettings.hold_preset/release_hold`,
`tools/stamp_build.py` (CI stamps the commit), `tests/tools/bench_route_finder.gd` (regenerates the
route from the data), `tests/tools/benchmark_shot.gd` (card pictures from a json). CI job
`benchmark`: Compatibility under xvfb, scale 0.1, uploads `godot-chennai-benchmark`; fails only if
the run does not finish. Flags: `--benchmark-quit`, `--benchmark-scale=`, `--benchmark-levels=`,
`--benchmark-off=` (feature switches off for the run, to measure their cost).
Tests: `tests/unit/test_benchmark.gd`, `tests/scene/test_benchmark_card.gd`,
`tests/scene/test_benchmark_run.gd`.

**Weak or not done.**
- Nothing here ran on a phone. The thermal readings (PowerManager, battery broadcast through
  `AndroidRuntime`, the kernel's battery file) are untested on Android; any of them may say "n/a".
- The traffic AI is seeded but not reset per segment or level: the same streets, not the same cars.
- Frames are counted as played: Low's 30 fps cap and the physics catch-up cap (2 steps on Low)
  stay on, so on a slow phone a level takes longer in real time than 90 s.
- The phone estimate in `docs/performance.md` is a single-number calibration of software
  rendering against one overlay reading; treat it as a ranking, not a prediction.
- Feature costs: `--benchmark-ab=…` (G-406) interleaves feature-off phases inside each segment;
  the ranking and the three proposed optimisations are in `docs/performance.md` ("Profile on
  desktop vs what the phone showed"). The owner cannot pass flags: a Settings row for the A/B
  would let the phone rank its own costs (not built).
- Found, not fixed: under software Vulkan (lavapipe) loading deadlocked in step 3 ("Building the
  streets around you") in 4 of about 20 launches here: the main thread and three worker threads
  wait on one mutex (gdb, no symbols), the frame watchdog prints "no frame for 5 s" with the
  process idle. Not seen on the Compatibility renderer here or in CI; whether it happens on a
  phone is unknown. `scene/test_boarding_safety.gd::test_taking_over_traffic_in_a_crowded_street_never_throws`
  failed once in CI (a taken bike thrown at 72 km/h from a solid) and passed on the rerun.
- Found and fixed on the way: Medium asked for FSR 1, which 4.7.2 only has on Forward+; the
  Mobile renderer printed a warning and scaled bilinearly while the overlay said "FSR".

## Streaming hitches (agent/godot-streamfix, G-470, G-471), 25 Nov 2026
**Done.** `test_main_thread_budget_under_cpu_load` failed on b19bacc (3 of 5 runs, 2 of 15). Bisect over
eight merges (five runs each, `docs/performance.md`): the cost came with the roads merge (65b6e23): the
streamer freed a dropped chunk's road plan on the main thread inside `_drop_far` (1-28 ms "bookkeeping"),
and since the trees merge a whole chunk view with its MultiMeshes was freed in one step (2-22 ms). Combat
changed nothing the test runs; pass or fail after the roads merge was noise around that cost. Fix: the
build is released on a worker, nodes are freed one piece a step, their meshes and shapes are released on a
worker (G-470), and the main thread never waits for the worker queue's lock (G-471). 15 runs in a row green;
bookkeeping median 0.4 ms (was 2.4), max 2.6 ms (was 19). The test and its thresholds are unchanged.

**Weak or not done.**
- Single steps of 2-7 ms remain in small, fixed work (a small body joining the space, a view entering the
  scene) with no context switch of the main thread: the VM's host time here; on a phone the Jolt mesh shape
  built when a body joins the space (G-55) is still main-thread work. Building it on a worker needs a
  private physics space and was not tried.
- Releasing meshes and shapes on a worker relies on the servers' thread safety, as building them there
  already does (G-51). The dummy renderer's RID errors ("Parameter m is null", `Condition "!F"`) that
  `test_city_life` prints appear on b19bacc as well.
- Not measured on a phone or with the benchmark route; the overlay's hitch line (G-340) will show it.

## Language: English and Tamil (G-440 to G-446, agent/godot-lang), 25 Nov 2026
Decisions in `docs/technical-decisions.md` ("Language: English and Tamil"). The review table is
`docs/tamil-review.md`.

**Where things are.** `src/i18n/` (`Tr` the front door, `TrCatalog` the CSV reader, `LanguageSettings` the
setting, `ContentKeys` the mission-content scan), catalogs `assets/i18n/en.csv` and `ta.csv` (805 keys each:
528 for the UI and logic, 277 from the mission JSON), fonts `assets/fonts/ui/`, tools `tools/i18n/`
(`content_keys.py`, `review_table.py`; both have `--check`, run in CI), tests `tests/unit/test_i18n.gd` and
`tests/scene/test_i18n_layout.gd`, screenshots `tests/tools/i18n_shots.gd` (UI only, over a flat backdrop;
`--screen=pause|title|hud|drive|dialog|loading|about|settings|controls --mode=en|ta|both`).

**How to add or change text.**
- A new string: a row in `en.csv` and in `ta.csv` (status `needs native review`), `Tr.t("area.key", args)` in the
  code, `python3 tools/i18n/review_table.py`. Static labels: `Tr.bind(control, key)` so they follow the language;
  a screen that builds its text rebuilds it on `Tr.bus.changed`. Inside another text use `&"key"` or
  `Tr.ref(key, args)` as the argument (never a translated string: in Both mode it would carry both languages).
  Use `Tr.line` for one-line readouts, `Tr.t` where two lines are fine. Never call `Tr.reload()` (it is
  `GDScript.reload`): `Tr.reload_catalogs()`.
- Mission text: edit the JSON, then `python3 tools/i18n/content_keys.py --write` for the English rows and write
  the Tamil rows (`c.<path>`) in `ta.csv`. The test names the missing ones.
- A native speaker reviews `ta.csv`, sets `status` to `reviewed`, runs `review_table.py`. A release without
  unreviewed Tamil: `custom_features="tamil_reviewed_only"` in the export preset (or the project setting
  `chennai/i18n/hide_unreviewed`); those texts then show in English only.
- Tests must leave the language English (`_done()` in the i18n tests): the runner has no after-test hook.

**Measured / tested here (Godot 4.7.2, headless and software GL).** 805 keys, 805 Tamil rows to review; every
Tamil string shaped with no `.notdef` glyph at 12 to 32 px; Tamil and Both at 915x412 and 1830x824 on the pause
menu, title (menu, About, Settings, Controls), loading screen, mission HUD with a long toast, job board dialog,
touch and driving controls and railway HUD: nothing off screen, buttons at least 48 tall, no overlap, no text
wider than its box; round buttons shrink and break words; long Tamil words wrap. Screenshots looked at (not
kept): pause menu, HUD, job board, driving controls, loading, title, in Tamil and in Both.

**Weak or not done.**
- **All Tamil is unreviewed machine Tamil.** Word choices that need a speaker first: ஏறு for GET IN, வண்டியைப் பிடி
  for TAKE OVER, நற்பெயர் for reputation, பொத்தான் for button, சேமிப்புப் புள்ளி for checkpoint, the cinema and
  gym jokes, station and street names (transliterated from English), spoken versus written forms.
- In Both mode the title menu needs a scroll (two-line subtitles; rows grow), the job board shows only a short
  trimmed preview of each job's brief (as in English), and round buttons carry two small lines.
- Both mode puts a name inside another text once per language (a station name in a toast stays English in the
  Tamil line: map names have a Tamil form only on the station boards).
- Not seen on a phone. Screenshots are the UI over a flat colour, not the game, under software GL.
- Developer-only English remains (G-446): about fifty strings in the performance overlay, its switches and log,
  console lines, rail file errors, the `km/h` readout and the notch names.
- Tamil has no plural forms in the counted texts (`.one` and `.other` hold the same words); numbers are Latin
  digits everywhere.

## Culture and life: heritage journal, temple visit, peace zone, swimming (G-480 to G-489, agent/godot-culture), 25 Nov 2026
Decisions in `docs/technical-decisions.md` ("Culture and life"). Branch `agent/godot-culture` from `agent/godot-lang`
(e297162), the Language system, which every text here uses. Open owner decisions: G-489 (peace-zone rule list, Marina
swimming, second place, Tamil review, bicycle).

**Where things are.**
- Logic (pure, `src/culture/`): `CultureData` (reads `assets/culture/culture.json`), `PeaceZones`, `HeritageJournal`,
  `TempleVisit`, `SwimWater` (sea and river probe), `SwimState` (limits, energy, tiring).
- Glue (`src/app/culture_wiring/`): `CultureWiring` (added by `Main._add_culture` at the end of the Play loading step;
  `main.culture`), `TempleProps` (sandal stand and lamp meshes), `TemplePropMesh` (boxes and cylinders merged into one mesh).
- UI: `src/ui/heritage_journal/heritage_journal_screen.gd` (from the pause menu's HERITAGE JOURNAL row; Back closes it
  first, `Main.go_back`), `src/ui/swim_hud/swim_hud.gd` (the energy plate).
- Hooks added to existing code, all additive and null-safe (`peace: PeaceZones = null`): `Driving` (enter, horn),
  `DrivingWiring` (GET IN offer, crash effects and shake), `Carjacking` (TAKE OVER, crime report), `StreetReactions`
  (crime report); `PlayerController.begin_swim / end_swim / swim_mover`; `Sound.set_calm / step_gain / bell`,
  `Ambience.ring`; `PlayerSounds` (wet strokes); `SaveStore.HERITAGE` and the "keep other sections" write.
- Data: `assets/culture/culture.json` (stops, peace zones, temple places, swim numbers) and the `cul.*` keys in
  `assets/i18n/*.csv` (48 rows; the rows are in `docs/tamil-review.md`). Export presets include `assets/culture/*.json`.

**How to add a place to the journal.** A row under `stops` (id, kind, position from its landmark spec or `world.json`,
radius, source), the two keys `cul.stop.<id>.name` and `.line` in `en.csv` and `ta.csv`, `python3
tools/i18n/review_table.py`. `test_culture.gd` checks the position and the names against the landmark spec.
**How to add a place of worship.** A zone under `peace_zones`, a stop with `on_foot`, and (for a visit like the
temple's) a `temple_visit`-like block: today there is one visit; a second needs `CultureWiring` to hold a list of
visits (it holds one `TempleVisit`).

**Measured / tested here (Godot 4.7.2, headless; screenshots under software GL).**
- The real player body walks from the sandal stand through the east gopuram's passage to the lamp (tested through
  the ACTION button); the free ground in the 12 to 34 m ring round the compound's centre is one connected stretch
  reaching all 36 sectors (`test_culture_game.gd`).
- The Marina can be swum (SWIM at the beach, on the surface at 0.01 m, GET OUT onto the beach) and a real river or canal
  of the middle tiles can be swum at its water level (-0.75 m) and left onto the bank, in the real streamed city.
- Peace zone rules in the vehicle yard (`test_peace_zone.gd`): no GET IN, no horn, no camera shake, no TAKE OVER.
- Layouts in English, Tamil, both languages at 915x412 and 2460x1080 (`test_culture_layout.gd`).
- The swim entry look-up costs about 150 µs per call on the development machine (5 Hz while on foot).

**Weak or not done.**
- **No bicycle, no boat** (G-488: a vehicle kind with balance handling is `godot-complex` work).
- **No swim animation:** the walk clip, slowed, with the figure lowered and leaned; it looks like wading.
- **`violence` and `wanted` are rules with no combat or police runtime to suppress** (phase 5 does not exist); the hook is
  `CultureWiring.allow_violence`. `Wanted` is still null in the game, so crimes reported by `Carjacking` and
  `StreetReactions` go nowhere yet; the guards are in place for when it is wired.
- Traffic that passes the temple still honks (AI traffic, not the player's horn) and drives through the forecourt's streets.
- A river's bank bund (0.55 m, collider up to 2.2 m) is only stepped over by the exit's placement 1.8 m up the bank; a
  bank with a wall right behind it could put the player in the wall (the body is pushed out by the engine, not tested at
  every bank).
- The sandals are not removed from the player model's feet (the model's sandals are part of its mesh); the rack shows
  a pair, the steps get softer.
- Not seen on a phone; Tamil is unread machine Tamil (G-443).
## Polish: road feel, blur row, hero Low, job spread, cab handle, credit, leaks (agent/godot-polish, G-450..G-456), 25 Nov 2026
Seven items from the coordinator's list, one commit each (decisions in `technical-decisions.md`):
1. **Road condition feel (G-450).** `RoadStyle.feel` now drives the player's vehicle through `RoadSurface`
   (`src/game_world/infra/`, read per chunk, cached, fed by the chunk builder's worker) and `GroundFeel` /
   `RaycastVehicle.set_ground`: damaged roads bump a little (a bike wanders 2.3 cm, mud 4.2 cm), unpaved lanes cost a bike
   or auto 35 % of its top speed and 30 % grip, cars and buses lose less, puddles splash and slow a little. Speed readout and
   crash rules unchanged (tested: no step changes speed like a crash). Tests `test_road_surface.gd`, `test_road_feel.gd`.
   Weak: traffic and parked vehicles ignore it; the vehicle's centre decides, not each wheel; no splash sound.
2. **Motion blur row (G-451).** Settings row "Motion blur" (pause menu and title), Off by default, hidden below High; the
   `MotionBlur` node exists in Main only while it is on. Weak: still not measured on the phone (G-435).
3. **Hero materials on Low (G-452).** `CityMaterials.add_hero`; the hero atlas materials follow `set_flat`.
4. **Jobs, places, stories spread (G-453).** Nine city jobs, the hospital, gym, mall, cinema and the stories that use them are
   in their own districts (`respace_stages.gd -- jobs`, `apply_job_sites.py`, new `test_job_spread.gd`: jobs start in at least 8
   districts). Weak: `share-auto` and home stay in Anna Nagar; the clock is scaled by shortest road run, not traffic;
   the labels use whatever street the snap found (some unnamed); a job's start is far from the player unless they drive there
   (the clock waits at the start, `startRadius` 300).
5. **Cab vigilance handle (G-454).** HOLD button; released 8 s at speed = warning, 3 s later the emergency brake. Off outside
   the player's own cab, no score change. Weak: no key or pad binding, no own alarm sound (the door chime at pitch 1.6).
6. **Map credit vs pause panel (G-455).** Reproduced at 938 x 412 UI units (panel 200..737, credit 721..926 at y 379): the
   menu has its own credit line, the HUD plate hides while it is open.
7. **Exit leaks (G-456).** 146 sound loads, a settings cycle, a ride anchor. About 82 `RefCounted` objects and a few mesh RIDs
   remain after Main boots (not identified).
`test_city_streaming.gd::test_main_thread_budget_under_cpu_load` is a wall-clock test and fails whenever the machine is busy
(17 to 21 ms against 16 here, also on the coordinator's checkout at the same time).

## Transit (G-210…G-219), branch `agent/godot-transit`, 24 Nov 2026
**Done.** Data: `tools/geo/chennai_geo/transit.py` (`cli transit`) → `world/transit/` and
`world/TRANSIT.md` (OSM only). Runtime: `src/transit/` (`TransitNetwork`, `TransitTimetable`,
`TransitFare`, `RouteBuses`, `BusRide`, `TrainService` stub, `StationPlace`, `BusJobRoutes`),
`src/ai/agent_routes.gd` (hook) with small guarded changes in `AgentSystem` and `RoadGraph`
(heights from the roads' deck samples), views `RouteSign` and doors in `TrafficVehicleView`, wiring
`src/app/transit_layer/` (added by `Main._add_transit` after `PlayWiring`), HUD
`src/ui/transit_hint/`. Docs: `docs/transit.md` (format, coverage, plan for trains, weak list).
Tests: `tools/geo/tests/test_transit.py`, `tests/unit/test_transit.gd`,
`tests/scene/test_transit_ride.gd`. Tool: `tests/tools/transit_shots.gd` (screenshots and
`--measure`).
**For others.**
- *osmdetail*: stop shelters and poles stay yours (`tile.json busStops`); transit reads the same
  OSM stops by position and draws only bus signs and doors. Platforms: `transit.json` stations
  carry OSM platform refs and positions for the station place; your platform meshes are the
  visuals.
- *landmarks*: Central and Egmore are `StationPlace`s by their OSM station point (entry area 70 m).
- *Phase 5*: set `main.transit.wanted_level` to the `Wanted` level (boarding is refused while > 0).
- *Phase 6 (trains)*: extend `TrainService` (`has_trains`, `train_at`, `board`); plan in
  `docs/transit.md` §4.
- *Missions*: on load the three baked bus jobs move onto mapped stops and a real-route job is added
  to `session.content.jobs` (`TransitLayer._adapt_jobs`); `content.json` is unchanged.
**Weak.** See `docs/transit.md` §5: OSM has only 77 bus relations here; most stops have no route;
interior seen only on llvmpipe; no grip pose for the player; bicycles not built.

### Transit, 25 Nov: getting on a bus on foot (G-520); for agent/godot-railway
- BOARD now walks the player in through the front door, up the step, past the seated conductor
  (ticket) to a free seat or standing place (`src/transit/bus_boarding.gd`, `TransitLayer`);
  ALIGHT walks them out to the pavement. Tests: `test_transit.gd`
  (`test_bus_boarding_walks_in_…`), `test_transit_ride.gd` (the real game).
- **Railway (agent/godot-railway), station boards.** Transit does not build trains. What exists
  for you: `world/transit/transit.json` stations (OSM position, `name`/`nameTa`, system, lines,
  platforms with refs and positions, entrances) and lines (stations in order, estimated headways),
  read by `TransitNetwork`; `StationPlace` (entry area, platform list); `TrainService` (the
  interface: `departures(station, hour)` works from `TransitTimetable`; `has_trains`, `train_at`,
  `board` are the stub). Extend `TrainService` for real trains and give it to
  `TransitLayer.trains`; the station hint then stops saying "no trains yet" by itself
  (`has_trains`). A station departure board can read `trains.departures(...)`. If you change the
  station or line data, keep `transit.json`'s keys or bump its `transit` version.
**Transit status (paused 25 Nov at the coordinator's request):** done and pushed: OSM stops/stations/routes data, route buses, riding, fast travel, stations, bus job on real stops, walked boarding past the conductor to a seat (G-210…G-219, G-520); filtered tests green, last CI green.
Remaining: the final full run with TEST_TIMEOUT=3000 on the latest merge, rush-hour (standing) and 1830 boarding screenshots, approach path avoiding shelters, interior roof wedges, pre-instancing passengers (4 ms boarding frame).

### Transit merged into the integration branch (agent/godot-merge-transit), 25 Nov 2026
- Conflicts resolved, both sides kept: export include filter (transit's `world/transit/*` plus
  the trees' `assets/trees/*.json`, the size diet's excludes unchanged); `Main` keeps the five
  loading steps (transit is wired inside step 4 after `PlayWiring`, the railway is step 5);
  `TrafficVehicleView` keeps the G-360 jump guard (`set_shown`, `set_pose`, box back a step later)
  and transit's doors and destination sign; docs and licences carry both sides.
- Fixed at the merge: `TransitNetwork`'s inner class `RailLine` clashed with the railway's global
  `RailLine` (parse error); it is now `TransitNetwork.TrainLine`. With the railway wired,
  `TransitLayer.stations_by_railway` keeps the stub station hint ("no trains yet") off and
  `railway_busy` keeps the bus hint and BOARD off while the player is on a train or in the cab
  (G-217 note; `test_transit_ride.gd`). Route buses' near model is merged around the doors (42 to
  34 draw calls per bus, `docs/transit.md` §5). `LandmarkModels.triangle_count` no longer throws
  on the empty arrays the headless dummy renderer can return to a worker thread (seen once in
  `test_city_life`, a SCRIPT ERROR that failed the run).
- G-364 holds: every transit change to the traffic (request, doors, carrying, fast travel) is
  queued and run in `CityLife.between_steps`; `test_transit_ride` now asserts
  `off_step_changes == 0`.
- Weak: in a station's forecourt nothing shows now (the railway's panel shows on the platforms
  only); bus stop hints while the railway owns stations were checked only in the scene test.

## Touch in menus, GET OUT, the overlay off in the APK (agent/godot-fixui, G-490…G-494), 25 Nov 2026
**Owner bug report (POCO M6 Pro, touch only), fixed.**
1. *No menu button answered a finger* (pause, title SETTINGS, the controls rows, the Jobs list; Sound
   "anywhere"). Root cause: `TouchScroll` replayed a tap as a click in window coordinates, so the
   phone's stretch (2460x1080 window over a 938x412 UI) moved every replayed tap to 1/2.62 of the spot,
   onto the dim behind the panel. One line: `push_input(event, true)` (G-490). The G-350 tests used
   unscaled SubViewports, where the bug cannot show. New `tests/scene/test_menu_touch.gd` taps through
   `Input.parse_input_event` in window pixels (the engine's own touch-to-mouse emulation and stretch, as
   on the phone) in the real game, at 915x412, 2460x1080 with the project's stretch, and a 2460x1080 UI:
   every title row, title SETTINGS row, CONTROLS/BACK, every pause row, MAP and the map's buttons, RESUME,
   JOBS and every Jobs-list button press once and only themselves with a 5 px roll; a drag scrolls and
   presses nothing; SOUND really mutes and unmutes. With the old line it fails 25 rows at the phone setup.
   Also fixed on the way (G-492): the full map panned twice the finger's distance (touch plus emulated
   mouse), the minimap opened the map twice, and the pause list under the full map took the map's drags
   (`TouchScroll.COVER_GROUP`).
2. *No way out of a car or bike.* The round X became a "GET OUT" glass pill top-right beside PAUSE,
   visible whenever the player drives or rides, parked or taken over; pressed while moving it brakes and
   gets out when slow (G-494). `tests/scene/test_get_out.gd`: parked car, parked bike, a bike taken over
   from traffic, and while moving: finger tap at the phone's stretch, player on foot within 3 m.
   **Strings:** `src/i18n` is not on this base, so the new words are in `src/ui/ui_strings/ui_strings.gd`
   (`UiStrings.text(key)`, English, Tamil column empty until reviewed). For the lang agent: move its two
   keys (`get_out`, `stopping_to_get_out`) into the translation table and replace `UiStrings.text` with
   `tr`.
3. *The performance overlay was on.* Cause: a save from an earlier build said "on", and the row to turn
   it off was untappable (item 1). Release builds now never restore it and ignore the three-finger tap;
   five corner taps or the row show it for the session (G-491). Its text wraps inside the screen (G-493;
   the hitch line was 2,600 px wide). `tests/scene/test_overlay_release.gd` boots the real game with
   `DebugSettings.release_build` on over a save that says "on".
**Test expectation changed on purpose:** `test_controls_layout.gd::test_left_handed_is_the_exact_mirror`
no longer expects GET OUT mirrored (it stays in the top-right row; mirrored it sat on the mission column).
**For the pause-menu agents (lang, polish):** `pause_menu.gd` changed in one line (`PAUSE_RIGHT` follows
`ControlsLayout.EXIT_SIZE`); the fix itself is in `touch_scroll.gd`.
**Not done / weak.**
- Not run on a phone. The tests use the engine's own emulation path, which is what Android feeds, but
  Android's event order and batching were not observed on the device.
- On foot the top-right corner is now 112 px of empty space right of PAUSE (it was 56): PAUSE and JOBS
  keep their place whether or not GET OUT shows.
- Found, not changed: in title SETTINGS the two-line rows ("Graphics: Auto (Low)", "Run benchmark") are
  wider than their 300 px button and their second line touches or passes the edge at 915x412.
- A replayed tap still presses at release, so the pressed look of a row in a scrolling list shows only
  then (unchanged from G-350).

## Rail extras: rail on the maps, the Metro, trains past the old edge, the whole-city map (G-460…G-468, agent/godot-rail2), 25-26 Nov 2026
**Done (tested here, desktop only):**
- Data: `tools/rail/extract_rail.py` (pyosmium, needs `data/raw/world.osm.pbf`) → committed
  `data/rail/regional-rail.osm.json.gz`; `tools/rail/build_rail.py` builds `world/rail/rail.json`
  (482 KB: 22 lines, 126 stations, 1,268 tracks of which 113 estimated second-track runs, 409 level
  crossings) and `world/rail/RAIL.md`. `--threejs` still reproduces the Three.js file value for value.
- Lines past the old edge (G-461): Beach–Tambaram between its termini, Perungalattur–Chengalpattu,
  Central–beyond Sevvapet Road (Arakkonam), Beach–beyond Arambakkam (Sullurpeta) and the three
  estimated return services, the expresses to the world's edge. Keep-left onto the other track.
- Metro Blue and Green both ways (G-462, G-464): viaducts drawn, tunnels in the timetable only,
  original four-car Metro model, ₹20, BOARD THE METRO, no cab, rides end before a tunnel.
- Maps (G-463, G-465, G-466): rail coloured per kind with named station dots on the minimap and the
  full map; RAIL ON/OFF under the legend's kinds toggles both maps (saved); Low keeps the colours (no
  casing, no tunnels, no names on the minimap). The full map now covers the whole city (every tile's main roads, the land
  inside the world's edge) and labels suburbs, neighbourhoods, main roads, stations, hospitals,
  police, bus stands and bus stops, decluttered by priority and zoom; two wider zoom steps.
- AI: Metro stations are not the AI's busy station places (`"metro": true` in the stations list;
  without this the start in Anna Nagar became a station place and `test_game_vehicles` failed).
- Strings: every new player-visible word is in `src/rail/rail_text.gd` (`RailText`) until
  agent/godot-lang's `Tr` is merged (then move them to `assets/i18n/en.csv` + `ta.csv`).
**Measured** (`tests/tools/rail_shots.gd --shot=measure [--at=guindy]`, headless, title screen over
the live city, this shared 4-core container with other agents' Godot runs, two runs each; base =
origin/agent/godot-merge-transit): `Railway` main-thread frame avg at Egmore 0.375 / 0.403 ms before,
0.596 / 0.483 ms after; at Guindy 0.337 / 0.341 before, 0.399 / 0.379 after; physics step 0.24–0.28
before, 0.28–0.33 after (crowds part 155–197 µs before, 210–249 after). The first regional build
measured 0.96 ms at Egmore; `lines_near` + `trains_near` + a 60 m line cache brought it here. The
full map's city is built on a worker: 3.1 s here for 66,867 road segments and 3,593 labels.
**Shared files touched (small):** `missions_layer.gd` (rail and city on the maps), `railway_wiring.gd`,
`regional_world_source.gd` (`read_tile_roads`, `boundary`), `ai_area.gd` (skip Metro stations),
`map_road_feed.gd` (near set fix, `near_task`), `assets/LICENSES.md`, `trains.py`.
**Weak or not done:** nothing checked on a phone; the city build takes seconds on a phone (map shows
"Drawing the map..." meanwhile) and holds ~67k segments; Metro tunnels and underground stations are
not drawn (rides there are impossible; underground stations show on the maps only); Metro and
second-track heights and the return services are estimates; Velachery MRTS is at grade (OSM has no
bridge tag there); Tambaram–Perungalattur is not run by the Chengalpattu line (OSM relation starts
there); Yellow and Inter-Corridor Metro lines not added; the full map has no residential street
names (main roads only, unlike the Three.js map's ranked street labels at close zoom) and no park or
water fills; hospital and police labels are generic words (TD-18); Sullurpeta line averages 58 km/h
(OSM maps 19 stations on 67 km); main-thread cost is up about 0.05–0.2 ms a frame (noisy machine).
## Street imagery reference (agent/godot-streetref, G-510 to G-513), 25 Nov 2026
Prototype of "real Chennai streets from street-level imagery", observation-only and licence-safe. New files only:
`tools/imagery/` (tool, tests, prototype page), `assets/street_ref/` (manifest, schemas, observations,
`facade_categories.json`), `docs/street-imagery.md`. Run `tools/imagery/run_tests.sh` (geo venv).
Blocker for the owner: a free `MAPILLARY_TOKEN` and egress to `graph.mapillary.com` and `api.openstreetcam.org`;
until then no coverage report is real and all facade fields are estimates. Next: run discover and report, review
images by hand, fill observations, then a game change that reads the categories in `BuildingMeshes`.

## Homes (agent/godot-homes, G-230 to G-238), 24 Nov 2026
Buy a home, walk through its door, be inside, furnish it, extend it, save. How-to, prices, rules,
the Tamil review list and the layout: `docs/homes.md`; decisions in `technical-decisions.md`.

**Done.** Data (`data/homes/`: 4 home types, 47 props, one price file with one scale of 0.05,
11 listings), pure logic in `src/homes/`, glue in `src/app/homes_layer/`, HUD and editor in
`src/ui/home_editor/`. Hook-up: `Main` makes `HomesLayer.for_main(self)` after the `MissionsLayer`,
has a `home` state (`set_home`) and Back leaves a home. `ActionCandidate.enabled` and
`ActionContext.best_enabled()` are new (BUY dims while too poor); `TouchControls` reads it.
`export_presets.cfg` includes `data/homes/*.json`. Listings are looked up on a worker when the
player is within 450 m, boards and doors made within 190 m.

**Numbers** (Compatibility, xvfb + llvmpipe, 915x412 and 1830x824 give the same counts;
`tests/tools/homes_shots.gd`). Street with a FOR SALE board in view: 158 to 172 draw calls, 196k to
234k primitives (the city; the board is 4 labels, the board and posts, the door frame and leaf: about
a dozen draw calls, only while near). Inside, furnished (17 pieces from every category): **8 draw
calls and 8,082 primitives for the 3D room** (shell, glass, ground, door, furniture solid and
glow, kolam), 88 with the furnish panel open (every button and label is a canvas draw); empty room
22 with the HUD. A furnished room is 2,558 triangles (12 pieces, `test_a_furnished_room_is_cheap_to_draw`
asserts under 5,000); all 47 props together are 5,726 triangles, the largest prop 648. Data added:
28 KB of JSON (props 21 KB); no new binary assets, so the APK grows by about 0.1 MB (data plus the
scripts). Entering and leaving cost one fade each; suspending is four assignments.

**Tests.** `test_homes.gd` (32), `test_home_sites.gd` (3, all 11 buildings on the real map),
`test_home_interior.gd` (9), `test_homes_layer.gd` (2, the whole flow through `main.tscn`).

**Weak or not done.**
- Not seen on a phone. Seen under llvmpipe only; the 915x412 and 1830x824 screenshots are
  in the report's scratch folder.
- Every Tamil string needs native review (`docs/homes.md` lists them); the street ACTION button
  reads BUY/ENTER in English only (the shared button takes one label), the board is bilingual.
- No live wanted level exists, so the police rule is a hook (`HomesLayer.wanted_stars`) tested with a
  fake; set it when the combat runtime lands.
- A fixed camera (no orbit), no moving a piece, no stairs or second floor, no owned-home list.
- The doors and boards stand on the OSM walls, which are estimated geometry: a building drawn with
  a different front than its footprint edge may show the door a little off.
- The 11 buildings were chosen by size and road distance, not looked at one by one.
## Building fusion (agent/godot-fusion), 24 Nov 2026
Format 2.3 (`fusion.bin`), decisions G-220…G-226; read `docs/fusion.md` (datasets, rules, measured
thresholds, licences, weak points) and `world/FUSION.md` (per ring, tile and reason).

**Data.** `tools/geo`: `cli fetch-buildings` (Overture 2026-11-18.0 via DuckDB bbox filter, Google
Open Buildings v3 S2 cells 3a4d/3a53, Microsoft quadkeys; cache `$CHENNAI_FUSION_CACHE`, never
committed; recorded in `data/MANIFEST.json buildings`), then `cli fuse` after every `build`
(`build` deletes `world/`; fuse is deterministic, about 4.5 min, needs ~9 GB). 391,283 OSM
buildings + 1,389,771 added (Overture 762,654, Google 602,434, Microsoft 24,683) = 1,781,054;
ring 2 ×32, ring 3 ×115. No dataset has an independent height in this box; all added buildings
are estimated. 23.4 MB of fusion.bin; world 37.0 → 62.3 MB.
**Game.** `FusionTile` (`src/game_world/fusion/`), `RegionalWorldSource.tile_fusion/apply_fusion`,
`WorldSource.apply_fusion/get_data_credits` (no-op/default for other sources),
`ChunkBuilder.build` calls `apply_fusion` right after `read_chunk` (before landmarks and
`apply_detail`, so palettes apply to added estimated houses). `read_chunk` is unchanged.
Fusion-only squares come from `world.json fusion.cells`. About page: `TitleMenu.set_credits(…,
others)`. `--no-fusion` in `city_shot.gd` and `infra_measure.gd` for before/after.
**Measured (headless worker build, `test_fusion.gd`, one run, cold caches so noisy):** village
(50, 210): 0 → 350 buildings, near triangles 824 → 35,955, draw calls 1 → 6 (the normal building
layers), build ~75–91 ms; T. Nagar (121, 248): 103 → 155 buildings, near triangles 54,160 →
69,198, draw calls 9 → 9.
**Not done (stopped early at the coordinator's request, memory-limited machine):** before/after
screenshots (village and city street, Compatibility 915×412 and 1830×824); `infra_measure`
main-thread numbers with and without fusion (the full suite's
`test_main_thread_budget_under_cpu_load` failed once with a 41.9 ms step, a known wall-clock
flake, but whether fusion's larger chunks raise the step is NOT measured); a full `./run_tests.sh`
after the merge of feat (filtered suites fusion/osm_detail/regional/boot pass; the full run
before the merge had only that flake plus two expectations since fixed); APK size from CI.

## Ground flicker from the 26 Nov recording, 27 Nov 2026
**Done.** The strip beside the footpath flickered because mapped footways (paving) lay at the same
height as the arterial's laterite verge; roads of different surfaces also shared a height.
`ground_meshes.gd` now gives them separate heights (`Y_FOOTWAY`, `road_y`), with a new test
`tests/unit/test_ground_layers.gd`. Overlap that can shimmer in nine cells round the route:
1,681 → 28 m². Reproduced and checked on a desktop GPU (ground mesh only). All unit tests: 777,
2 failures that were there before the change. Details: `reports/video_analysis_2026-11-27.md`.

**Not done.** Not checked on a phone. The full suite did not finish on Windows within 40 minutes
(before the change). Open issues: `../suggestions/2026-11-27-godot-video-review-open-issues.md`.


## Street AI and grounding from the 27 Nov screenshots (G-530 to G-533), 27 Nov 2026
**Done.** The owner's two screenshots (a floating pedestrian at the jammed start junction with a
car across the zebra; people with their feet off a platform) were traced to their causes with
three new measuring tools before anything was changed, then fixed and measured again. Report with
the before-and-after tables: `reports/street_ai_grounding_2026-11-27.md`.
- Grounding: people were placed by a footpath rule of thumb or on the flat physics plane, 4 to
  12 cm off the drawn street. `GroundSurface` (`CityWorld.drawn_ground`) now gives the height the
  ground is actually drawn at, from the chunk builders' own top faces and the layout's road rules;
  walkers, crowd, the realistic NPCs and the player's figure stand on it (0.0 to 0.3 cm off,
  against the meshes' triangles). The cast's feet were measured too and were never the problem.
- Traffic and walkers: the start car's parking spot sat across the zebra; walkers blocked by it
  stood on the crossing for good and held the lights; vehicles would not pass while any stopped
  vehicle faced them, and entered junctions they could not leave; walkers of dual carriageways
  walked on the neighbouring carriageway and through buildings. Spots slide out of junctions,
  walkers choose a free verge and step round what blocks them, vehicles pass (never people or
  barriers), back up when stuck nose-to-tail, do not block the box, and only people actually
  crossing hold traffic. Five game minutes at the start: stuck vehicles 45 → 0 agent-seconds,
  standing in a junction 1,599 → 11, on a zebra 775 → 2, jaywalking 436 → 3, walkers stuck
  1,131 → 0, in buildings 292 → 34, run over 17 → 0 steps, placed over something 7 → 0.
- Tools to keep using: `tests/tools/ai_audit.gd` (`--minutes=5`, `--probe=x,z` lists the roads
  under a point), `tests/tools/ground_audit.gd` (`--out=` saves a picture with a display),
  `tests/tools/play_shot.gd` (the real game at the start, pictures a few seconds apart),
  `tests/tools/feet_audit.gd`. Tests: `tests/unit/test_ground_surface.gd`,
  `tests/scene/test_street_grounding.gd`, five new cases in `tests/unit/test_ai_traffic.gd`.
- Tests run on Windows: `test_ai_` 23/23 pass (5 new); `test_ground_surface` 2/2; `test_street_grounding` 1/1; scene files test_city_life 12/12, test_chennai_npc 2/2, test_player 13/13, test_transit_ride 1/1, test_boarding_safety 2/2, test_traffic_view_teleport 4/4, test_get_out 3/3, test_driving 14/14, test_decks_driving 3/3, test_homes_layer 2/2 pass; test_street_reactions 3/4: `test_a_walker_struck_slowly_staggers_back` fails ("the walker reacted": the car aimed at a walking pedestrian from the side passes behind them; it fails the same way on a clean checkout of HEAD, which also has 14 broken scripts the uncommitted tree fixes, so treated as pre-existing, not re-verified further). test_railway 6/6, test_crash_ejection 12/12, test_combat_play 12/12 pass (log: `tests/out/scene_regress.log`).

**Not done / weak.** Nothing ran on a phone or emulator; the Mobile renderer was not used (desktop
Compatibility renderer for the pictures). Open issues with numbers in
`../suggestions/2026-11-27-godot-street-ai-and-grounding-open-issues.md`: walkers where both
verges are built over, a reversing passer does not look behind, brief merge overlaps at one
unsignalled junction, vehicles still sink 6–10 cm into carriageways (physics plane, as before),
the full suite on Windows.

## Walk pace and arms (G-540), 27 Nov 2026, uncommitted
Done: player walk 1.4 m/s, per-person pedestrian walk rate, calmer walking arms. Checked headless
on Windows with the walk-related test files only; not on a phone. Failing: the camera pole test
(`test_player.gd`, fix not made), and two that also failed before this change
(`test_a_walker_struck_slowly_staggers_back`, `test_the_temple_in_the_real_city`). The full
suite did not finish within 1200 s on this machine.

## Real-Chennai place prototypes (nine places, photo materials), 27 Nov 2026, uncommitted
**Done.** After the house and shop block, nine places the owner asked for were built the same way
(one 1024 px atlas of CC0 photo materials with the details painted over; flat-shaded low-poly
geometry by script in Blender): tea kadai, coffee mess, Marina beach stalls, Koyambedu-style market
shed, suburban bus stand, suburban railway station, Napier-inspired bow-string bridge, a municipal
park corner and a Pallava-inspired shore shrine. Shared helpers moved to
`tools/blender/buildings/proto_real/proto_lib.py` (cut-out alpha textures, cylinders, heaps,
gables, swept ribs, trees); one module per place (`place_*.py`), `build_proto_places.py -- <names>`.
Review tools: `tests/tools/proto_place_shot.gd` (any model, auto or hand framing, alpha scissor) and
`proto_in_city_shot.gd --models=name:WxD` (now counts fusion-added buildings as occupied plots).
Renders are in the owner's review page and `tests/out/shots/` (not committed). Triangles: 538, 2,202,
1,536, 5,270, 2,638, 2,634, 5,788, 2,888 and 4,830 (see
`../suggestions/2026-11-27-godot-real-places-prototypes.md`, which also says what it would take to
put them in the game). Licence rows added for 27 more Poly Haven textures and the nine atlases.

**Not done / weak.** Nothing is in the game: no landmark specs, no detail-layer rules, no LOD1, no
phone numbers. Boards carry colour blocks, not words (TD-18). Heaps, furniture and crates are
simple; trees are crossed panels; the review environment tints shaded upward faces blue. No tests
were added (prototype assets only); the full suite was not run for this work.

## Bridge and place name boards (G-570 to G-574), 27 Nov 2026, uncommitted
**Done.** Named bridges and flyovers get a green board at each entry (Napier Bridge two,
"நேப்பியர் பாலம் / Napier Bridge"; Kathipara and Anna Flyover three each); 3,388 public places
(hospitals, schools, temples, colleges, churches, bus stands, police, libraries, mosques, post
offices) get name plates exactly as OSM stores them, on the building's wall or on posts. Lettering
is baked per chunk on the worker (no Label3D, one draw call more per chunk with boards). Code:
`src/game_world/infra/bridge_boards.gd`, `road_names_ta.gd`, `src/game_engine/city/name_boards/`;
`ChunkBuilder._add_name_boards`. Tests: `tests/unit/test_name_boards.gd` (8), one new font test in
`test_osm_detail.gd`. Counts: `tests/tools/name_boards_audit.gd` (566 bridge boards, 219 names).
Before/after: `city_shot.gd --no-name-boards` (Napier 77 → 79 draw calls, T. Nagar 99 → 101).

**Weak or not done.** Only seen on a desktop (Compatibility renderer). Boards are unlit at night,
have no level of detail, are not checked against trees, poles, shelters or buildings in the
neighbouring chunk (Napier's and Kathipara's stand partly behind avenue trees). On wide roads a
board stands about 7 m from the kerb. Long roads carried over many bridges get many boards (Outer
Ring Road 47). Tamil is looked up by English name, so one OSM `name:ta` serves every way of that
name. Odd data is drawn as stored ("Egmore Railway Station" tagged as a bus stand). A plate at an
area's middle can stand inside a compound (Kapaleeshwarar's courtyard). T. Nagar's primitives rose
2.7 % though the boards add tens of triangles; one run's worst main-thread frame was 3.28 ms against
1.64 ms; neither is explained yet.

## Places of the street: shops, markets, stalls, parks with people and buying (G-550 to G-555), 27 Nov 2026, uncommitted
**Done.** Seven approved prototypes are in the game (`assets/places/`): 1,105 baked sites
(`data/places/sites.json`: 532 tea kadais, 227 messes, 167 parks, 154 beach stall rows, 14 bus
stands, 10 vegetable markets, the shore shrine), each with a name board in Tamil and English
("Sri Lakshmi Tea Stall", "Koyambedu Vegetable Market", "Guindy Bus Stand"), every market stall
with its own board. Their people: sellers of the right trade behind the counters, customers on
benches and chairs (cast `sit` clip plus seat pose), eating at tables with plates, sipping tea,
talking, carrying bags, walking the park's loop; adults only. Standing at a good shows a label
("Tomato · ₹40 / kg") and ACTION offers BUY / EAT / DRINK: money from the purse, health back for
food, the basket saved (`chennai-places-v1`). Code: `src/places/` (`PlaceCatalog`, `PlacePlots`,
`PlaceShop`), `src/app/places_layer/` (`PlacesLayer`, `PlaceView`, `PlaceModels`, `PlacePoses`),
`Main._add_places`. Data tools: `tools/places/build_kinds.py`, `tools/places/bake_sites.gd`. Strings:
`item.*`, `unit.*`, `place.*`. Tests: `tests/unit/test_places.gd` (8: catalog, seats and floors
measured on the models' triangles, sites apart and free, shop rules, names), `tests/scene/
test_places_layer.gd` (2: hips on the bench and feet on the floor, adults, boards, buying tea).
Pictures in the real game: `tests/tools/places_shot.gd` (143 to 200 draw calls at the places).

**Weak or not done.** Nothing on a phone. Goods never run out, prices are fixed, nobody closes at
night, no morning or evening rhythm. Figures have no collision (the player can walk through a
seller). The market's Tamil name lacks the neighbourhood (the map has no Tamil suburb names here).
Shop names are invented common names: an owner decision (G-551) relaxes TD-18 for them. The
station and the bridge prototypes are not used here (the railway agent's stations; real decks).
Tamil needs native review.

## Stations in the prototype's look (G-560 to G-565), 27 Nov 2026, uncommitted
**Done (desktop, Compatibility renderer).** Everything in G-560…G-565: `src/game_engine/rail/
station_kit.gd`, `src/app/railway/bench_sitters.gd`, changes in `station_layout.gd`, `rail_line.gd`,
`station_crowd.gd`, `station_view.gd` (rewritten), `rail_materials.gd`, `railway.gd`,
`railway_wiring.gd`, `rail_hud.gd`, the `CityLife` tuple, 22 `rail.*` strings. Tests:
`tests/unit/test_rail_station_kit.gd` (8), `tests/scene/test_rail_platform_people.gd` (2), the rail
suites (69 unit tests), `test_rail_hud_layout` (5), `test_railway` (6). Pictures:
`tests/tools/rail_shots.gd --shot=station` (it now presses play at the title).

**Weak or not done.** The game clock runs 60× the railway clock, so printed arrival times drift from
the HUD clock during a ride (owner decision: run the railway on the game clock, or slow the clock
while riding). The booking office faces the tracks; FOB and office are not checked against OSM
buildings or roads; the fence is not solid; walkers can brush columns and the stair foot. No
green rows for "On platform", no station clock, tea stall, lights or bins. Up to about 19 more
`Label3D` near a platform. Seat fitting costs about 0.1 s while loading. Tamil needs review.
Nothing on a phone.

## The Marina: rides, games, fish stalls, boats, corn, dogs and ponies (G-556 to G-558), 27 Nov 2026, uncommitted
**Done (desktop, Compatibility renderer).** Six Marina models (`tools/blender/buildings/proto_real/
place_marina_*.py`, `assets/places/marina_*`), researched from 86 Wikimedia Commons photos
(reference only): giant wheel with turning wheel and level cradles, merry-go-round with bobbing
horses, balloon shooting and kites, Loop Road fish stalls with a fish-fry counter, boats with a
kattumaram, corn and sundal with plastic stools. 77 placed on the Marina and Loop Road
(`bake_sites.gd` `_marina`). Rides: RIDE ₹30 / ₹20 at the ticket spot seats the player on a free
cradle or horse for the ride's time (`PlacesLayer.start_ride`); riders of the cast on half the
seats. Fish, fish fry, corn, murukku, kites, the balloon game for sale. Dogs and led ponies wander
the sand (`BeachAnimals`, `SandWalk`). Tests: `test_places` (12), `test_places_layer` (2),
`test_sand_walk` (2). Pictures: `tests/tools/places_shot.gd --kinds=marina_wheel,...` (now also
a riding picture and dog/pony close-ups).

**Weak or not done.** The dogs and ponies are **switched off** (`Main.ANIMALS_ON = false`): in the
game the CC0 placeholders rendered white and several times too large (the armature's scale and the
vertex colours did not carry into Godot's import), and the owner wants realistic models anyway:
shortlist from Sketchfab with licences first, replace after approval, then turn them on. Fish trays read as
striped shapes, horses are flat profiles, the kattumaram reads as planks from above. No ride
for the pony yet (it is led, not rideable). The 18:47 checkpoint restore reverted the Marina-phase
code once; it was re-applied the same day (see the conversation's record). Nothing on a phone.

## Controls redesign from the Marina prototype (G-575), 27 Nov 2026, uncommitted
**Done (desktop, Compatibility renderer, real game).** The owner approved the second pass of
`suggestions/2026-11-27-godot-buttons-beach-prototype.html` and asked for it to be mapped into the
game; only the controls were built (not the beach, swimming or thirst). One look for every touch
button, `PlateStyle` (`src/ui/plate_style.gd`): dark plate, shadow, lighter top edge, raised bottom
edge, rim; amber go (GAS, ACTION), coral stop (BRAKE, HB), white otherwise; pressed sinks and glows.
Driving (`ControlsLayout.driving`, `DrivingControls`): tall GAS 80x140, wider BRAKE 96x96, HORN
above GAS, the D/R `GearPill` above BRAKE (a tap asks `Driving.select_gear`, the pill shows the real
gear back; holding BRAKE at a stop still reverses and lights R), a small HB handbrake left of BRAKE
(a real one: `RaycastVehicle.handbrake` locks the rear wheels and loosens a drifter's tail;
`Driving.handbrake`, key X, pad X), GET OUT keeps its labelled pill with the prototype's door icon,
the steering ring always drawn with a knob, a plate read-out. On foot: the nine prototype icons
(get in, talk, pick up, horn, siren, gas, brake, run, swim) plus hit and door, as line art in
`UiIcons`; ACTION shows the icon over its word (`ActionContext.icon_for`), HIT and RUN too; ACTION
grew 88 to 100, every other foot hit rectangle is unchanged. `UiTheme.style_glass` (PAUSE, JOBS,
benchmark card) got the same dark fill, shadow and rim. Tests: `test_plate_style` (2),
`test_handbrake` (2), `test_driving_controls_layout` (now 7 pieces and the cluster's relations, the
pill, the HB hold), `test_action_context` (icons), `test_hud_glass` updated. Run 27 Nov (filtered
suites, headless): driving_controls 6 tests / 217 assertions, controls_layout 11 / 1333, hud_glass 9 / 424,
i18n_layout 8 / 2183, unit i18n 19 / 69045, touch_ 20 / 244, ui_layout 2 / 1693, culture_layout 6 / 453,
rail_hud 6 / 1400, title_screen 12 / 905, reverse_on_hold 3 / 22, gamepad 7 / 46, handbrake 3 / 15,
plate_style 2 / 142, action_context 5 / 36, all 0 failed. The full suite was not completed (other
sessions load the machine); `test_game_vehicles::test_parked_car_board_drive_get_out_and_crash_ejection`
fails ("parked 49.2 m from the start", parking spots, not controls) and `test_asset_budget` and
`test_asset_licences` (Mixamo) fail in the working tree from other work. Pictures:
`tests/tools/controls_play_shot.gd` (whole game: on foot, GET IN, driving, R and handbrake; run it
at `--resolution 915x412` and `640x320`; about 5 minutes load).

**Weak or not done.** No CAMERA button (the game has one chase camera; the prototype's four views
are a `FollowCamera` feature). The minimap does not move beside GET OUT while driving, so the D/R
pill sits just under its rim at 915x412. No Controls tab in settings (handbrake on/off, reverse
mode, steering style), no wheel or arrow steering (the ring is the only scheme). The foot stick
is not restyled (it was already the prototype's ring and knob). The press is the drawn pressed
state, not the prototype's 0.07 s tween. Tamil for `ctl.handbrake_tip` and the D/R/HB letters needs
native review. The handbrake changes vehicle physics (additive, off by default) and was measured
only on the hatchback (about 4x coasting deceleration at 15 m/s), not felt on a phone. Nothing on
a phone.

## Realistic animals for review (G-576), 27 Nov 2026, uncommitted
**Done.** The Sketchfab shortlist the owner asked for (review page published; suggestion file
`suggestions/2026-11-27-godot-realistic-animals-shortlist.md`), then 22 approved picks built into
`assets/animals/real/*.glb`: street dog (idle, walk, trot, run, eat, lie), dog on a mat, pet dog,
two cats, zebu bull, white cow, buffalo, two goats, Marina pony (idle, walk, run, eat, sleep),
crow (take-off) and perched crow, myna, hen (idle, walk, run, peck, flap) and brown hen,
mackerel, snapper, large fish, prawn, crab, a swimming fish. Pictures in Godot by
`tests/tools/animal_shot.gd`. Credits in `assets/LICENSES.md`. Rebuild: see G-576.

**Weak or not done.** Not wired into the game (owner picks first): `BeachAnimals` still points at
the switched-off placeholders. Street dog has no real sit (lie and stand only). Cats, goats, myna,
crow_perched and the fish are static. Prawn is still 21.5k triangles. All 22 together are 26 MB;
ship only the picks. No phone run.

## Realistic Tamil Nadu vehicles: shortlist only, 27 Nov 2026, uncommitted
**Done.** 48 Sketchfab candidates in slots A to R, licence and download availability checked:
`suggestions/2026-11-27-godot-realistic-vehicles-shortlist.md`, review page
https://claude.ai/artifact/PMc6dzgKVCqK1EtRd6sbNp.

**Next.** Wait for the owner's picks. No model file is downloaded, `tools/blender/vehicles/` has no new
scripts and the game's vehicles are unchanged. Do not use the uploads listed as rejected (game rips, NoAI).
The root `APIKEY` file has a label before the key: pass only the 32-character key as `SKETCHFAB_TOKEN`.

## Vehicle approval and "Madras 24/7" world kit, 27 Nov 2026, uncommitted
**Done.** The owner approved the vehicle shortlist and asked for a second prototype before any build:
192 candidates in 42 categories, `suggestions/2026-11-27-godot-madras-247-world-kit.md`, review page
https://claude.ai/artifact/3MVZJBgkL2UR3Ty7YgbGFg.

**Next.** Wait for the owner's review of the world kit, then build (suggested order starts with vehicles).
No model file is downloaded and nothing in the game changed. Ask how to treat the doubtful-origin
vehicle entries (O1, O2, R3), the K1/K2 artist notes and the AI-generated world-kit models.

## Sketchfab picks downloaded, 27 Nov 2026, uncommitted
**Done.** The owner allowed AI-generated models and asked for the picks to be pulled. 46 of the 54 in
`tools/assets/sketchfab_picks.json` are in `D:/chennai-asset-cache/<id>/` (outside the
repo, unopened zips plus `source.json`), fetched by `tools/assets/fetch_picks.py`. Nothing is unpacked,
built or in the game; no `assets/LICENSES.md` rows yet (add them when a model enters the repo).

**Left out (over 40 MB, disk space):** D1, M1 (408.9 MB), BOT1, PLT1, WAT1, SEA1, TMP1, WRK1.
C: had about 2 GB free afterwards. Free space before unpacking and building.

**Open.** K1 or K2; the doubtful vehicle entries; whether to add a desktop (Windows) target: today
only Android presets exist, keyboard and gamepad actions exist for walking and driving, and I found no
mouse-captured camera look.

## Project copied to D:, 27 Nov 2026
**Done.** C: was almost full, so the project was copied to `D:/python-Exercise` (11,526 files, hashes
matched; same branch and same `git status`) and the model cache moved to `D:/chennai-asset-cache` (92
files, hashes matched). Work from `D:/python-Exercise`. The old copy in `C:/Users/karthick/Desktop/python-Exercise`
is untouched: don't edit it, and delete it only when the owner says so.

**Careful.** The second worktree `C:/Users/karthick/Desktop/wt-godot-repairs` (uncommitted entries in it)
still belongs to the **old** repository on C:. Don't delete the old folder until that worktree is dealt
with. Don't run `git worktree prune` or `repair` in either copy without the owner. Put build temp files
on D: (set `TMP`/`TEMP` to `D:/tmp-build` for Blender and export runs). Godot and Blender have not been
run from the new location yet.

## Night, navigation, buildings on roads, carjack side (28 Nov 2026), on `local/qa-fast-playtest` (uncommitted)
Owner's screenshot review of 28 Nov (rainy night at 8th Street) and the approved proposal ("all
recommended"; proposal and 3D previews: artifacts *Night, navigation, map and carjacking*,
*Madras 24/7 Night Preview*, *Madras 24/7 Hijack & Reverse*; record in
`suggestions/2026-11-28-godot-night-nav-roads-carjack.md`). Worked first in the worktree
`D:/wt-night-nav-carjack` (branch `local/night-nav-carjack`, nothing committed there, safe to remove),
then directly here once the Gemini QA pass finished. **Nothing is committed**; the owner commits.

**Done (tested, screenshots looked at):**
- **One navigation chip.** The centre `NavGuidance` card in `MissionHud` is gone (it repeated the turn
  chip, showed the straight-line distance as "IN 5.9 KM", the raw router code "HEAD", and one ETA speed
  for everything). The minimap turn strip (`Minimap.STRIP_HEIGHT` 44 -> 60) now has a third line,
  "5.9 km left · 14 min" (`nav.left`, Tamil needs native review): distance *along the route*
  (`NextTurn.remaining`) and minutes at the travel speed (`MissionsLayer._route_speed`: walk 1.4,
  two-wheeler 8, bus 5.5, other vehicles 7 m/s). Tests: `unit/test_next_turn.gd`,
  `scene/test_chennai_navigation.gd` (now asserts the card is gone). Not done: the one-time amber pulse
  at under 60 m.
- **Readable night ("sodium monsoon").** `Lighting.NIGHT_KEY` fill about 2.5x (hemi 0x5f76ad at 1.0,
  exposure 1.45; dusk key raised to match), rain no longer greys the night fill away, wet roads keep
  their brightness at night; main-road lamps sodium orange (`RoadLamps.COOL`, `StreetLights.COOL`; the
  name stays COOL), glow pool 0.34 -> 0.5, lamp energy 0.85 -> 1.1, range 18, and **the six real lamp
  lights now light the road and walls too** (cull mask no longer excludes the chunk layer); real lights
  take their lamp's tint; a soft "hero" `PlayerLight` near the camera focus at night; Settings row
  **Night brightness: Dark / Normal / Bright** (`QualitySettings.night_brightness`, saved; scales the
  night only). Tests: `unit/test_night_look.gd`, `unit/test_road_detail.gd` (colour assertion changed
  on purpose: sodium is now the more orange). Before/after at 22:00 in rain from the start: `play_shot.gd`
  gained `--hour=H --rain`. **Measure on the Adreno 613**: lamps on chunk meshes cost fill rate; if
  it hurts, gate the cull-mask change by preset. Not done: baked lamp light in chunk vertex colours,
  generated fill lamps on unlit lanes, shop light spill.
- **Buildings on roads.** Audit `tools/geo/scripts/road_overlap_audit.py` (reports
  `reports/road_overlap_before.md` / `_after.md`): almost every overlap was a road whose width was
  *guessed* from its class. Fix `tools/geo/scripts/fix_road_overlaps.py --write` (run once on
  `world/`): 80,617 guessed roads narrowed to the gap between buildings (30th percentile of the room
  every 4 m, 1 m footpath, floors 7/6/3.5 m by class, never wider, tagged widths untouched); added
  footprints still 10 % or more on a road cut back to the kerb (117,261) or dropped at half or more
  (2,000); added ids renumbered; `world/FUSION.md` counts updated with a note. Result, buildings 10 % or
  more on a road: OSM 50,550 -> 6,965, added 224,099 -> 449. Then `keep_mission_road_widths.py` gave the
  original width back to the 259 roads beside baked mission spots (the content's kerbs and waiting spots were
  baked against the old widths; `test_content_on_map`, `test_stage_spread`); the reader fixtures were updated
  from the Python reader (`test_fusion`, `tests/fixtures/world_v2_reference.json`). Undo: check out
  `godot-chennai/world` from the commit before.
  Left: the 6,752 OSM buildings (e.g. a building mapped across Anna Main Road at -1587, 5320) need an
  OSM correction or a decision to hide them; the source extracts are not on this machine, so a full
  fusion rebuild would undo the fix unless `fusion_multi.py` gets the same area rule.
- **Carjack: the driver comes out on the player's side** (he was put on the far side), a little behind
  the player, facing the car, then turns and runs away from the player. `Carjacking.last_pull_side`;
  asserted in `scene/test_city_life.gd`.

**Not done (approved; prototypes and specs in the artifacts and the suggestion file):** the hijack
sequence (door yank, pull, throw, get in, shut the door; driver runs, fights or chases; Tamil shouts;
delayed wanted level), the full-body street fight (combo punches, front and low kicks, clinch with knees
and throw, block, dodge, hit reactions, knockdowns; if he knocks the player out he drives off in his
car), reversing (no 180° flip in `FollowCamera.chase`, raised camera, driver head turn, rear-view mirror
off on Low, LOOK button, turning steering wheel), Tamil voice barks. These need an **animation
shortlist for the owner's approval first** (Mixamo and hand-keyed: door pull, throw, fall, get up,
punches, kicks, clinch, knees, throw, slip, hit reactions, window bang, reversing look) and a voice
decision (who records; any paid TTS needs an explicit yes, not a blanket approval).

**Test state (full suite after all of the above):** see the bottom of this entry's commit message
or rerun `./run_tests.sh`. Failures that were already there before this work: `test_asset_licences`
(an asset cites Mixamo), `test_fusion::test_village_and_city_build_with_no_new_draw_calls`,
`test_culture_game::test_the_temple_in_the_real_city`, `test_i18n::test_no_key_is_left_unused`
(works.sign.*), `test_game_vehicles::test_parked_car_board_drive_get_out_and_crash_ejection`
(parked 49.2 m from the start), and the tools/geo test `test_no_dataset_without_its_credit_line`
(looks for the English credit text in `title_menu.gd`, which moved to the i18n CSVs). On this Windows
machine `pyproj` is blocked by Application Control (tools/geo `test_fusion.py` cannot import) and
the geo tests need `PYTHONUTF8=1`.

**Flyover landing bug (owner, 28 Nov 2026: "under the bridge I can't see the road; at the bridge landing
everything is stuck"). Diagnosed, not fixed; already there before the road work above.**
- Reproduce: copy `tests/scene/test_decks_driving.gd` with `ANNA := "Anna Arch Flyover"` and
  `NEAR := Vector2(884.0, 1107.0)`: car and bike stop after 91 of 637 m, at (918, 1111), the foot of the
  Anna Arch flyover ramp (same result on the data before 28 Nov). With `DECK_DEBUG=1` the car climbs
  smoothly at 19.5 m/s, centred on the path, then drops to 4 m/s in one frame at a surface height of 0.20 m.
- Cause: a physics shape query in front of the stopped car finds only `Ground` and `Decks0`. Three
  overlapping "raised" pieces meet there: Anna Arch Flyover 13137179420 (14 m, 0.15 -> 0.75 m), Anna Arch
  Road 6700507130 (4.1 m, 0.15 -> 0) and 10395842000 (7.4 m, 0 -> 0.15). Each gets its own solid deck top at
  a slightly different height over the same ground (`DeckMeshes.add_span` / `_deck_top`), so the car runs
  into the edge of a higher sheet. The same stacking draws the patchy surface and low walls the owner saw.
- Fix to try: in `DeckMeshes`, make a deck-top segment solid only where no other raised carriageway covers
  it with a higher surface within about 1.5 m (the `_on_other_deck` test the parapets use), or give the ramp
  foot one owner in `tools/geo/chennai_geo/infra.py` `solve_heights` (needs the OSM extract to rebuild
  `infra.bin`). Keep `test_decks_driving` (Anna Flyover) and `test_infra` (Kathipara stacked decks) green.
- Done on the way: a ramp's retaining wall is solid only where it carries a parapet
  (`DeckMeshes`, `not bridge and guard`), so kerb-height strips at ramp feet no longer block; and the
  1,304 raised roads (deck in `infra.bin`, a layer, bridge or tunnel) that the road-overlap fix had
  narrowed got their width back (`keep_mission_road_widths.py`), since their decks were built at the old width.


## Collision response and ragdolls from the gameplay-video review (G-750), 29 Nov 2026
**Uncommitted in the shared tree (coordinator's instruction: no commit).** The review's two worst
findings, reproduced and fixed: decision G-750 in `technical-decisions.md`.
- Camera: the bonnet eye sat ahead of an auto rickshaw's nose (inside a bus it touched) and the
  reverse look turned the front eye round (the player's own cabin filled the screen: the video's
  "34-second stall" and "body gone" frames). Fixed in `FollowCamera` (`body_box`, `reverse_gear`,
  eye kept clear of colliders), wired in `DrivingWiring`.
- Traffic boxes now match the chassis boxes (`VehicleSpec.solid_boxes()`); a bus's rear was hollow.
- A traffic bike or auto whose rider is knocked off gives way (momentum share, slides off the line,
  solid again when clear); downed people are thrown clear and kept out of vehicle footprints.
- Tests: `tests/scene/test_collision_response.gd` (7), two more in `test_street_reactions.gd`.
- Weak / not done: a bump that does not unseat the rider still meets an immovable kinematic
  vehicle (the car is blocked at low speed until it steers or reverses); square-on into a wall or
  barricade the car stays pinned while GAS is held (physically right; reversing works); the Ep07
  "detached wheel" and the Ep01 road-works board under a wheel were not reproduced; knockdown poses
  were measured (no impossible joint angles) but not changed.
- Pre-existing failures seen on a clean HEAD: `test_street_reactions::test_a_walker_struck_slowly_staggers_back`,
  and `sync_from_threejs.py --check` (people.json, OFL.txt).

## The zoo (Arignar Anna Zoological Park, Vandalur), 30 Nov 2026 (cloud session)
**Done.** A `zoo` place kind like the bus terminus: `proto_zoo` (`place_zoo.py`, 7,112 triangles, 108 x 84 m, 1024 px
atlas: gateway with the name board, ticket booths, plaza, walking loop, shelters, kiosk, six pens) shipped as
`assets/places/zoo.glb`; kind in `build_kinds.py` (19 adult visitors: 7 seated, 8 at the pen walls, 4 walking the loop;
boards for the gate, tickets and each pen, texts in `names.json`); site baked with `bake_sites.gd --only=zoo` at
(-13919.0, 22794.8), 45 m from lat 12.8798 lon 80.0815 (the mapped park is there, so no fallback was needed), with the
mapped buildings on its grounds cut away (`terminus_pads.json` now lists the zoo too). Six CC0 animals from OpenGameArt
(elephant with its idle clip, tiger, hippo, crocodile, deer, macaque) in `assets/animals/real` via
`tools/blender/animals/build_zoo_animals.py`, drawn by `PlaceAnimals.SPOTS["zoo"]`; licence rows in `LICENSES.md`.
**Weak.** Only the elephant has a clip; the other five are the sculpts' rest poses (their sources have no animation).
The sources came without their photographs, so the coats are painted here (the tiger's stripes are coarse). Pen signs
carry the game's black board with white text. Visitors are placed by hand against the benches; the kind's walking loop
is repeated in `build_kinds.py` from `place_zoo.py`. Screenshots: `tests/tools/places_shot.gd --kinds=zoo`.

## Driving stalls and FPS run (branch `master`), 3 Dec 2026
**Investigated and mitigated the blocking automatic reroute.** The off-route check ran in `MissionsLayer._physics_process`; after leaving the route it called `ChennaiRouter.compute_route` synchronously, which loads road tiles, builds a road graph and runs A*. This can block the driving frame. Automatic reroutes now run with `BackgroundTask`; the current route stays active until a result arrives, and stale results are discarded. Route projection and map updates are also throttled to 10 Hz and reuse the same projection. The built-in benchmark completed after these changes, but did not trigger an off-route reroute, so that specific path still needs a direct live verification.

**Performance remains CPU-limited.** Full Low/Medium/High benchmark on RTX 3050 Laptop GPU / i5-10500H averaged 23/17/13 FPS (43.1/57.4/76.1 ms); average GPU time was 2.9/5.3/10.2 ms. The play log counted 4,465 frames over 50 ms; 4,022 were led by physics scripts and 423 by between-frame waits. The new route path addresses a source-level blocking trigger, but the full benchmark did not improve overall frame rate. Existing High is already the maximum preset; adding a heavier preset is not useful until CPU frame time is lower. Next: directly exercise automatic reroute, then profile traffic and mission physics scripts separately.

## CPU hot-path follow-up (master), 3 Dec 2026
**Implemented; not yet measured.** In `CityLife._sync`, walkers and crowd figures outside the existing draw reach are now rejected by a cheap world-space squared-distance check before terrain sampling and figure/cast lookups. The original exact 3D visibility check and child safety count remain in place. In `MissionsLayer`, static parking spots are scanned at 10 Hz instead of every physics step, with squared-distance range checks; entering/leaving the parking radius can now lag by at most about 100 ms. Re-run the built-in benchmark and inspect the traffic/crowd sync timing before calling these optimizations verified.

## 4 Dec 2026 (local session, branch `feat/godot-chennai`): owner's big list, nine workstreams. NOTHING IS COMMITTED
**State of the tree.** About 380 changed or new files, all uncommitted, on top of 09e0d36a (master was fast-forwarded into this branch at the start). No push, no CI run, nothing run on a phone. A full `./run_tests.sh` has never completed in one process on this 8 GB PC (Godot runs out of memory when several runs overlap): run per-file or per-shard (`--shard=k/n`), one Godot at a time, with `TMP=D:/tmp-build`. The tree compiled clean (836 scripts, 0 broken) at the last check. `Asserts/` (760 MB of raw owner models) is git-ignored. `D:\scratch-lift` (2.8 GB scratch copy) can be deleted by hand.

**Next session, do this first:** (1) `git status`, then compile check (`godot --headless --import`), (2) run the suites per file, (3) fix the open failures below, (4) commit locally in logical groups (never push or touch master unless the owner says so), (5) check the graphics work (below) before claiming anything about it.

### Done in this session (each has its own decision numbers in technical-decisions.md; read those, not this summary, before changing code)
- **Car door** (G-884 as numbered by that agent; check for clashes with the NPC agent's G-884): `Driving.enter` picks the nearer door, direct walk, speed-based approach, shield of 1.5 s, exit point clear of the body, `MIN_PULL_APPROACH` 0.5, walkers keep clear (`keep_clear_spots`). `PlayerState.shielded` in `combat.gd`.
- **NPC reactions and voices** (G-884): `src/combat/npc_reactions.gd`, `Sound.npc_react` with per-voice cooldown, 11 new voice files cut from existing CC0 packs, station passengers can be hit again (target ids were overflowing, street ids collided with railway ids).
- **Deaths, police waves, fight-back** (G-1010..1016): pooled figure reset (`PersonView.reset_body`) fixes "they sleep on the ground and move", bodies stay 45 s, dead officers drop guns, `PoliceResponse` scales cars/officers by stars (5 stars: 5 cars, 10 officers; Low preset caps 2/6), `PoliceTactics`, civilians can die, brave adults fight back (`CivilianDefenders`), children never.
- **Close combat and postures** (G-950..954, G-960..965): 5-hit combo, buffering, directional dodge, timed block + riposte, lock switch (T), enemy styles; idle variants, start/stop/turn, strafe, five gaits, injury limp, crouch (Z). No new clips (the Mixamo service was logged out): all procedural.
- **Gun aim and hold** (G-1031): `AimPose`, `GunAim`, `GunPlay`, `GunFx`, `Crosshair`; shots start at the muzzle (0.944 m to 0.000 m, 47.9 deg to 1.1 deg), over-the-shoulder aim camera.
- **Vehicle damage, fire, poles, overlap** (G-990..992): 5-10 hits per kind then smoke, flames, burn-out; poles/bollards fall; traffic separation. Open list: `suggestions/2026-12-04-godot-vehicle-damage-open-issues.md`.
- **Roads and police stations** (G-910..913, G-915..919): lane paint fixes and audit (`tests/tools/lane_audit.gd`), traffic lifted onto the drawn road (only the drawn view, collision boxes stay: the bike-hit bug), 77 police stations from OSM with 4 CC BY models (`assets/buildings/police`, built by `tools/blender/real/police.py`), weapon pickups as data, street dressing.
- **Signage** (G-930..934): bus shelters + bilingual boards at every stop, hoardings/rooftop/flex/kiosk/pillar boards, Tamil road-name gantries, `assets/city/signage.json`, shared glyph lock (`NameBoardText.glyph_lock`).
- **Vehicles**: 12 of the owner's 17 models ship with generic names (police_suv, hatch_a/b, sedan_b, electric_suv, sport_coupe(_b), super_gt, truck_a/b, sport_bike, cruiser_bike) via `tools/blender/real/owner_models.py` + `promote_real.py`. NOT shipped: mini_hatch, green_bike (bad source meshes), loco WAG (needs a freight consist: architecture task), station shop, WAP (same as the existing WAP-7). Faint grille badges may remain on sedan_b/super_gt/sport_coupe_b. No sound-profile mapping yet (new cars use the generic car engine). Never use brand names in ids or strings.
- **Cheat phone** (G-940, G-941): in-game dialer (pause menu "Dialer" row, backtick/F1 on desktop), 94 cheats by number (1-555-0100 up) or keypad word, list only in `docs/cheats.md`. Not wired: ARMOR, STORM, BACKUP, RIOT, LOWGRAV, SUPERPUNCH, TRAIN, KILLALL. Wire the ones whose systems now exist (police backup, killall via Fighters, vehicle health cheats were done). NEW GAME does not clear the "cheats used" flag.
- **Opening film** (G-985): one continuous real-time dawn crane from the logo sting to the title and into play (no landmark montage, per owner), skippable, mirrors real loading steps, Low preset shorter; `src/app/cinematic_intro/`, `IntroScore` lives in `src/audio/`.
- **Android boot** (G-1020..1022): `user://boot.log`, safe start after an unfinished start, Vulkan to OpenGL fallback after two unfinished starts (unproven on a phone), `docs/android-boot.md`. Cause of "does not load" NOT found: no phone/SDK here. Likely: very long loading and memory pressure.

### Graphics upgrade: UNREPORTED. Check it
The graphics agent (colour grade, lens pass, sky/ground shader, quality presets) never delivered a final report. Partial files: `src/game_engine/environment/color_grade.gd`, `src/game_engine/post/lens_*`, edits in `city_environment.gd`, `quality_*`, `sky.gdshader`, `ground.gdshader`, `tests/unit/test_color_grade.gd`. `test_color_grade` and `test_cinematic_look` were seen failing. Run the quality, light, environment, weather, day_night and color_grade tests, look at screenshots at 3 times of day on Low and High, and measure Low frame time before keeping it.

### Open failures seen (may be stale: re-run)
`test_walk_bridges_and_stairs` (Egmore footbridge: 184 hole samples vs limit 60; independent of the knock/signage changes), `test_color_grade` / `test_cinematic_look` (graphics), `test_npc_death` x2 and `test_station_crowd_hits` (a body struck again; vehicle stagger thresholds), `test_a_traffic_rider...` was fixed by updating the dent-lean expectation (G-272 is intended), `test_combat_visuals` weapon on hand bone was fixed by the gun agent. Traffic: two jams got longer after the separation (start junction 12.9,22.2 and merge 10,-59 zebra): see G-992.

### Needed from the owner
- Phone details for the "does not load" bug: what the screen shows and for how long, which APK (CI has built none since 1 Dec, run 46593815909), RAM and Android version, `adb logcat` steps in `docs/android-boot.md` section 4/5. An APK of the current code must be built (cloud session or a PC with templates, JDK 17, Android SDK).
- Review of two police station models (one cartoonish, one Soviet-looking), the debranding on the new cars, the Tamil text (all `needs native review`).
- Mixamo login (website) if recorded hook/idle/crouch/limp clips are wanted; the raw FBX files in `tools/` are an open licence question.
- The Sketchfab MCP is registered in the user config with the owner's key (user scope, not in the repo). The key was pasted into a chat: advise regenerating it.

### Cloud sessions
Prompts for nine parallel cloud tasks are in `suggestions/2026-12-04-godot-cloud-session-prompts.md` (credits expire 5 Dec 11:00). They need the branch pushed first (owner approval required). New ideas and gaps: `suggestions/2026-12-04-godot-open-gaps-and-new-features.md`.

## 6 Dec 2026 handoff: second 4 Dec session (branch `feat/godot-chennai`, local only, not pushed)

Read this first in the new session. First commit of the day is `88c0ec20`; everything below was committed after it in one WIP commit ("6 Dec WIP"). Several agents died on a network error (ENOTFOUND) mid-work, so **their output is unreviewed and mostly untested**. Godot and Blender runs are limited by RAM (7.8 GB): see **"Godot slots (rule of 7 Dec 2026)"** at the end of this file (up to 3 runs at once; was 1).

### Built and tested
- **Vehicles pass 3**: `compact_coupe`, `widebody_coupe` (cars, rare) and `auto_chennai` (auto, traffic 0.05). Cheats 1-555-0194..0196. Pipeline: `tools/blender/real/owner_models.py`, `promote_real.py`.
- **Traffic by hour (G-1060)** `src/ai/traffic_hours.gd`, test `test_traffic_hours`; **more people (G-1061)**: walkers/figures Low 16/14, Medium 30/30, High 44/44. Audit: `tests/tools/ai_audit.gd --caps --crowd --stops --turn`.
- **Graphics cinematic look (G-966..971)**: colour grade, lens pass, car paint, road normal map. Tests `test_color_grade`, `test_cinematic_look`.
- **Brand clean-up on textures** for hatch_a, sedan_b, sport_coupe_b, super_gt, compact_coupe, widebody_coupe.
- **Opening film**: plays, picture appears after ~21 s.

### Built but UNVERIFIED or partly failing
1. **Railway overhead wires + pantographs** (`rail_geometry.gd` `_ohe`, `pantograph.gd`, `rail_tracks_view.gd`, `trains_view.gd`). `test_rail_overhead` 8/8 pass. TODO: day and night screenshots, `test_rail` scene run (it segfaulted, exit 139, probably memory: run alone), `test_railway`, flyover clearance, Metro pantograph size, cost on Low, write G-n decisions.
2. **Character selection** (`src/player/player_cast/`, `src/ui/character_screen/`, `src/app/character_wiring/`, cheat LOOK 1-555-0197, decisions G-1080..1084). Hero Vetri + 60 adults; never children. `test_character_screen` 4/4; `test_player_characters` 5/7: feet lift or sink 2.1-3.7 cm on 6 models (young-man, doctor-f, college-student-m, jogger, tourist, cyclist) and the 3 shortest women (elderly-woman-blue, elderly-woman, retired-woman) miss pedals or wheel by up to 6.4 cm. Fix per model, do not widen tolerance; short drivers need limited pelvis slide in SeatPose or a 1.65 m minimum. No screenshots yet (en and ta; 915x412, 1830x824, 640x320).
3. **Driver's view (cockpit) and bike stand** (owner's newest request). Agent a69528d56e6f36a86 died partway. Left in the tree, unreviewed: `src/vehicles/driver_view/{driver_view,cockpit_prop}.gd`, `src/vehicles/data/driver_views.json`, `src/vehicles/two_wheeler/two_wheeler_parts.gd`, `src/app/railway/cab_driver.gd`, `tests/scene/test_driver_view.gd`, `tests/unit/test_driver_view.gd`, `tests/tools/driver_view_shots.gd`, `tests/unit/test_pedestrian_safety.gd`. Requirements: camera at the driver's eye inside the vehicle for car, bus, train cab, bike, auto; the player's own arms with hands exactly on the wheel or handlebar; wheel turns; head hidden; look-around; mirrors; generic dashboard prop where no interior; HUD button and view-cycle entry; bike stand retracted while riding, bike leans, feet on pegs. First: compile (`--import`), run the two driver_view tests, see what exists.
   **Update 6 Dec (reviewed, fixed, decision G-1145, not committed):** the pictures were wrong for four root causes: opaque glass on every closed model (new `src/vehicles/driver_view/cabin_cut.gd` cuts it from the driven model while the view is on), eyes judged against the manifest's roof (liner now measured), hands below the frame (rest tilt from the palms, autos sit up in this view), a stopped bike's lean tipping the view. Owner's grip rule: `SeatPose` now turns the hand round the grip (knuckles along it, wrist straight within 0.6 rad, palm on its surface, fingers curled), clamps a wheel's hand turn at 1.4 rad, solves the arm iteratively, turns a rider's shoulders with the bars. `tests/unit` + `tests/scene/test_driver_view.gd`: 16 tests pass (8 + 8, incl. a hands-on-the-grips test on 16 variants: palm on the grip's surface within 0.1 cm, both views, turned); 27 test files touching seats, cameras and vehicles pass one by one. `unit/test_npc_keep_out` fails the same on HEAD (bus_lowfloor inside a building, pre-existing). Screenshots looked at: hatch_a, sedan_b, police, taxi, bus, auto, share_auto, goods_carrier, motorbike, hand close-ups (`driver_view_shots.gd --only=hands`), bike side, train cab. Still weak: ragged window-frame slivers when looking sideways in the owner's cars; the cut's cost on a phone (1-3 s of 3 ms slices after boarding, not measured on a phone); truck_a/truck_b seats outside the cab (item 1 below; truck_b's cab-height section is at its +z end, the model may face backwards).
4. **Walkers inside vehicles and buildings** (agent ae7a03347dd5f52ba died): after G-1060/1061 there are 8-46 steps per run inside vehicles (was 0), 3-5 s inside buildings, 3-5 stuck vehicles at Mambalam. Bisect G-1060/1061, fix root cause, buses follow the hour, more night lorries and taxis, regression tests, before/after audit.

### Known failing or open
- `test_game_vehicles::test_main_wires_take_over_for_moving_traffic` ("and the player is driving it"): undiagnosed.
- `test_walk_bridges_and_stairs` (Egmore footbridge); traffic jams at two spots.
- A full `./run_tests.sh` has never finished in one process: run per file (`--filter=`).
- Brand marks still on meshes: grille star on super_gt, "S" badge and tail lettering on sedan_b, roundel on sport_coupe_b. Not reviewed: hatch_b, electric_suv, sport_coupe, police_suv, truck_a, truck_b, both bikes, tyre sidewall text.
- Mobile "does not load": needs the owner's symptom, APK, phone RAM and Android version.
- GTA-level look: real route is building and prop detail (agent not started).
- Unwired cheats: ARMOR, STORM, BACKUP, RIOT, LOWGRAV, SUPERPUNCH, TRAIN, KILLALL. Touch buttons for block, dodge, lock, crouch. NEW GAME should clear the "cheats used" flag. Missing assets: WAG locomotive, station shop, mini_hatch, green_bike.
- Decisions G-966..971, G-1060/1061, G-1080..1084 and G-1145 (the cockpit, covering G-1100..1103 that were only in code comments) exist in `technical-decisions.md`; rail wires have none yet.

### Owner chores
- Push is blocked for me: run yourself `git push -u origin feat/godot-chennai:agent/godot-checkpoint-2026-12-04` (cloud credits expire 5 Dec, may already be gone).
- Delete `D:\scratch-lift` (2.8 GB) by hand.
- Suggestion docs: `suggestions/2026-12-04-godot-open-gaps-and-new-features.md`, `suggestions/2026-12-04-godot-cloud-session-prompts.md`.

### Suggested order for the new session
compile check, then driver view + bike stand, walkers fix, character feet, rail screenshots and tests, per-file test sweep, mesh brand removal, update decisions, commit.

### Owner play-test bug list, 6 Dec 2026 evening (screenshots in `D:\python-Exercise\BugScreenShot\`, 5 files 19:22-19:26)
Status is written next to each item; nothing is done until it ran and was looked at.
1. **Stolen flatbed truck (`truck_a`): the driver sits on the flatbed behind the cab.** Cause found: `assets/vehicles/truck_a.json` seat `hip` is `[0.36, 0.75, -0.23]` (mid-truck; the file says "seat is estimated"), steering hub z -1.447, front axle z -2.3, length 7.2 m. Needs the cab measured in the mesh, then seat, steering hub, grips, entry and the driver-view eye moved into the cab. Check every other raw-model vehicle for the same (`notes` containing "estimated"). **DONE 6 Dec (G-1146, uncommitted):** cabs measured by ray probes through the meshes; `tools/blender/real/cab_fix.py` (also run by `promote_real.py`) moves truck_a's hips into the cab (0.39, 1.08, -2.30) with hub, grips, foot and entry; truck_b was modelled facing backwards and is turned 180° in place (GLB and LOD1), its seat in the cab and its scanned windows and interior painted dark glass. The audit of all 24 "estimated" manifests found three more drivers with the head outside the cabin (sport_coupe, super_gt, sport_coupe_b: hips under the sloping windscreen), moved back under the roof. Verified: `unit/test_driver_view` 9/9 (known-defect list removed; new head-room test fails on the old data), `scene/test_driver_view` 8/8, test_vehicle_models, test_vehicle_catalog, test_export_size, test_asset_budget, test_vehicle_health, test_poses, test_get_out, test_boarding_safety pass; screenshots from outside, x-ray and driver's view of truck_a, truck_b, goods_carrier looked at (`tests/tools/driver_view_shots.gd --only=seated`). Weak: truck_a is ~0.75 of real size (head inside the roof shell); the van dashboard prop pokes out of the windscreen while the driver's view is on.
2. **Land / ground not properly added along roads** (screens 2-3: brown flat plots with seams beside the road, pavement tiles floating, ground patches). Needs a ground audit (`tests/tools/ground_audit.gd`) and a look at chunk ground meshes next to roads. **DONE 6 Dec (G-1148, uncommitted):** root cause: beside town arterials only a fixed-width footpath and laterite strip were drawn, the rest up to the buildings was the chunk's bare-earth quad. Paved forecourts now fill footpath-to-wall gaps within 10 m. Verified: `unit/test_forecourts` 3/3 (99.8 % of frontage points round the start paved, 0 before), test_ground_layers, test_ground_surface, test_road_detail, test_city_meshes pass; `ground_audit.gd` at the start: walkers 0.1 cm, player 0.0 cm off the drawn ground; pictures before/after at the start (`tests/tools/ground_flicker_shots.gd`). Weak: forecourts stop at chunk edges when the wall is in the next chunk; small laterite patches remain where a run breaks.
3. **Overlapping homes / buildings**: audit footprints for overlap in the world data and in the placed meshes, fix all. Also home labels overlap ("H · Home" over "Amma and Paati", screens 4-5). **DONE 6 Dec (G-1147, G-1150, uncommitted):** `tests/tools/building_overlap_audit.gd`: 91 overlapping pairs round the start and 939 in an 80-chunk sample, nearly all fused datasets (Google/Microsoft/Overture) over OSM and each other; `BuildingOverlap.drop_overlaps` in `ChunkBuilder.build` leaves 10 and 3 (the rest straddle chunk edges). Entrances within 6 m share one label ("Home" / "H · Amma and Paati" on two lines). Verified: unit tests test_building_overlap 6/6, test_entrance_labels 3/3; labels looked at in the start pictures. Not done: cross-chunk pairs; the beacon's "Vehicle" label can still cross an entrance label from overhead.
4. **Flickering during play**: undiagnosed (z-fighting on road/ground/pavement layers is the first suspect). **PARTLY DONE 6 Dec (G-1149, uncommitted):** found 209.7 m² round the start where one texture lay twice in one plane with different pictures (footpath slab tops of overlapping runs, kerb blocks): overlapping runs now stand 2 mm apart; 0.3 m² left (`unit/test_ground_flicker`). Duplicate building footprints (coplanar walls and roofs) removed by G-1147. Pictures at 1830x824 and 915x412 looked at; nothing ran on a phone, shadow acne and LOD switching were not measured, so the owner's flicker may have other causes still.
5. **Shot NPCs and police die, then come back after a while**: check death/despawn/respawn pool. **Hits on a police van do not injure police**; **NPCs walk into police cars**. **FIXED 7 Dec (G-1160, G-1161, G-1162, uncommitted); see the notes below for what was verified and what was not.**
   - Progress 7 Dec, step 1 (measure): causes found by reading the code: (a) a pistol round that does not empty a civilian's health is `NpcReactions.KO` (G-1010): they fall with a groan, lie 6 s and get up, which reads as "dead and back"; (b) bodies (street `StreetReactions`, fighters `Fighters`) fade after `NpcRules.BODY_STAY` 45 s even with the player standing there, the walker agent is then put back and a dead crowd adult's spot fills again after `CROWD_GONE_FOR` 600 s with the same person; the officers' cast has two faces, so the next wave looks like the dead coming back; (c) police cars: bullets and punches never reach `VehicleHealth` or the crew (only a crash does), and a burning car's crew vanishes with the car; (d) suspect for "NPCs walk into police cars": `CombatWiring._hook_obstacles` wraps `CityLife.extra_obstacles` in `_process`, and `RailwayWiring.wire` (loading step 4, after combat in step 3) assigns `extra_obstacles` again, dropping the police cars from the walkers' and traffic's obstacles; also no walker is ever parted from a non-traffic vehicle (`AgentSystem.part_from` only knows traffic) and `Pursuer` drives straight at the player within 40 m (onto the verge). New: `tests/scene/test_dead_stay_dead.gd` (written before the fix), `tests/scene/test_combat_main.gd` asserts the police car is in `CityLife._obstacles`, `tests/tools/ai_audit.gd` counts walkers and crowd inside parked and police cars (`--police=3`: kerb car, roadblock, a car pulling up each minute). Audit before (5 min, 18:00, start; and 11:00 at 1200,-800): 0 walkers or crowd inside parked or police cars in the pure AI (so the AI itself keeps clear of obstacles it is given).
   - Progress 7 Dec, step 2 (before numbers): `test_dead_stay_dead` FAILED on the old code as expected: street, 3 walkers shot with pistol rounds all went down and stood up again (879 walker-seconds up in 300 s, none had died); officers, 3 killed, 0 bodies left after 300 s (no officer's health came back, no figure reused: the "return" is the fade plus look-alike reinforcements).
   - Progress 7 Dec, step 3 (fixes written, G-1160/1161/1162 in `technical-decisions.md`): `NpcReactions` (non-lethal round = stagger), `NpcRules.BODY_GONE_BEYOND`, `StreetReactions` and `Fighters` bodies stay until the player/camera is 90 m off, crowd spot empty for good; `PoliceFleet.Unit.inside`, `shoot_cabin`, `hurt_cabin`, `bail`, `PoliceWiring.shoot_car`/`strike_car`/`boxes`, `VehicleHealth.shot`, `TrafficVehicleView.take_shot`, `GunPlay` reports vehicles its ray met; `CityLife.add_obstacles` (sources no assignment can drop), `AiPopulation.solid_boxes`, `AgentSystem.part_from_boxes`/`out_of_boxes`. Unit tests pass one by one: test_police_crew 5/5 (new), test_npc_reactions 9/9, test_npc_death 7/7, test_police_fleet 8/8, test_police_wiring 8/8, test_police_reinforcements 5/5, test_police_wiring_light_bar 2/2, test_close_combat 18/18, test_vehicle_health 5/5 (the run reports other agents' broken UI scripts, not these files).
   - Progress 7 Dec, step 4 (after): `test_dead_stay_dead` street part after the fix: 3 walkers shot, all 3 died (a first round now staggers them, the next kills), 2 crowd adults killed; 0 walker-seconds back up, 0 crowd back on their spot, 0 seconds a body stood, 0 bodies moved in 300 s (that run had other agents' stale class cache errors in the log, so it is re-run, see step 5). Audit at the start, 18:00, 5 min, `--police=3`: police cars not obstacles and no boxes (the game before G-1162) 341 walker-steps inside a police car in 7 meetings; boxes only 3 steps (1 meeting, a walker at the nose of the car pulling up, parted in 3 steps); the fix (obstacles + boxes) 0; parked cars 0 in every run; crowd 0 in every run; walkers parted from boxes 265 (passing within 0.15 m), 0 walkers in buildings, 0 bad spawns. Not reproduced in a game run: the railway dropping the police obstacles (found by reading `main.gd`: the tree is not paused while loading, so `CombatWiring._process` hooks after step 3 and `RailwayWiring.wire` replaces `extra_obstacles` in step 4); `test_combat_main` now asserts the circles are there.
   - Progress 7 Dec, step 5 (verified after an `--import` refreshed the class cache other agents' new classes had left stale): `scene/test_dead_stay_dead` both pass (street 19 assertions: 0 revived, bodies cleared once the player is 90+ m away, the dead crowd spot still empty; officers 17: 3 bodies still lying after 300 s with waves 1 -> 2 and 10 officers out, cleared once the camera is far), `scene/test_fighter_bodies` 1/1 (18), `scene/test_street_reactions` 9/9 (129), unit: test_police_crew 5/5, test_ai_population 8/8, test_pedestrian_safety 7/7, test_combat 12/12, test_gun_aim 4/4 (and the list in step 3). `unit/test_npc_keep_out` fails (bus_lowfloor inside a building), the same as on HEAD before this work (noted 6 Dec above). NOT RUN: `scene/test_combat_main` (main.tscn needs the heavy slot, held by the phone install while this was finished), so the police-obstacle assertion there has not run yet; no screenshots taken (nothing new drawn: bodies stay, officers get out; a look in play is still wanted). `python3 tools/sync_from_threejs.py --check` reports 2 files different (`assets/people/legacy/people.json`, `assets/fonts/OFL.txt`), not touched here.
   - Weak / not done: officers inside a car are not drawn (a death in the seat is only a count), wounded officers do not limp, AI traffic cars do not take rounds (only police cars), the box parting nudges walkers passing within 0.15 m of a parked or police car (265 times in 5 audit minutes, up to 0.25 m a step), station passengers still fade after 45 s (`Railway`), a vehicle hit of 45-58 km/h still knocks a person out to get up 6 s later (owner may read that as a return too).
6. **Punch**: good, wants improvement (reach, hit reaction, sound, hit-stop). TODO.
7. **Death scene**: GTA-like wasted sequence (slow motion, camera, text), and **respawn at a hospital after a knock-out, at a police station after arrest, each with a wake-up animation**; also an opening animation at the start of a game. Today (`combat_wiring.gd` `_on_knocked_out`, `_on_busted`): knocked out restarts the stage at the start; busted already releases outside a station. **BUILT 7 Dec (UI-4, G-1170…G-1173, uncommitted); verified headless and in Compatibility screenshots on a flat test ground, NOT in the real city or on a phone.** Knocked out: 1.2 s slow motion (time scale 0.3, put back on every exit path), the figure falls, camera pulls up, chilli vignette, KNOCKED OUT / மயக்கம், fade to black, panel (hospital, ₹100, what you keep), WAKE UP; wakes at the nearest hospital (OSM points + the content's hospital), eyes open, camera rises from bed height, the figure gets up; bill, stage again, save + autosave, not wanted. Busted: frozen frame, BUSTED panel, WALK OUT outside the police's station. Opening: eyes open after NEW GAME. Stingers synthesised (no files), haptics. Tests: `unit/test_stingers` 4/4, `unit/test_respawn_places` 4/4, `scene/test_respawn_flow` 4/4, `scene/test_respawn_layout` 5/5, `scene/test_combat_play` 15/15 (its knock-out and busted tests updated on purpose). See the UI-4 section at the end.
8. **Crash fixed 6 Dec**: `Carjacking._run_away` assigned a freed `PersonView` every step (log spam "Trying to assign invalid previously freed instance"); freed runners are now dropped. Not yet run in game.
9. **Mobile "does not load": root cause found 6 Dec, install on the POCO M6 Pro (Android 15, 5.5 GB RAM, ~2 GB free, storage 1.0 GB free of 108 GB) failed with "not enough space".** The debug APK is **1.39 GB**: `assets/.godot/imported/*.scn` is 1.22 GB, almost all raw owner vehicle models (celerio 376 MB, harley 253 MB, bike_green 78 MB, dzire 66 MB, mercedes gt3 45 MB, locomotives ~30 MB each, skoda 28 MB, sports bike 26 MB, station shop 24 MB, police suv 21 MB). Plan: decimate/LOD mobile copies (tools/blender/real/promote_real.py), exclude the full-detail sources from the Android preset, add a size budget to `tests/unit/test_export_size.gd` (target APK under 400 MB), then rerun `tools/phone_install.ps1` (waits for the Godot lock; `-NoLog` to finish, `-LogOnly` to watch the phone log). Also needs the owner to free phone storage. **APK SIZE DONE 6 Dec (G-1151, uncommitted); install and phone RAM not verified.** The raw files were never loaded by the game: they shipped only because `Asserts/` sits inside the project, so Godot imported it and `export_filter="all_resources"` exported it (1,092.8 MB of the APK; the game draws the reduced copies in `assets/vehicles/`, 11-12k triangles, 512 px). No decimation was needed: `Asserts/*` is now in every preset's `exclude_filter` and a committed `Asserts/.gdignore` stops the import. Headless `--export-debug Android`: **1,385.75 MB to 292.99 MB**. New tests in `test_export_size` (raw sources never ship; no imported file over 8 MB, imported total at most 260 MB, APK estimate at most 400 MB). Next: the owner frees ~0.5 GB more on the phone (293 MB APK, plus the installed copy), then `tools/phone_install.ps1`, then check the boot log and RAM on the phone. The stale 1.1 GB import cache of the raw files in `.godot/imported/` can be deleted by hand.
   **Phone freeze, 7 Dec (in progress, uncommitted; agent notes as it goes):** APK 279 MB installs and runs on the POCO M6 Pro. Boot log of 10:53 and a repeat at 11:00: step 3 takes 72 s (world.setup 32 s of worker tasks, first ring 21 s with a transient memory peak of 1.33 GB, CityLife 14 s), then after "places ready, animals loading" the main loop never draws another frame (frame counter constant, memory flat 997 MB). Thread states read with `run-as`: the main loop thread (`VkThread`) and every worker sleep in futex waits, CPU time not moving: a deadlock, not slowness. Signage: RGB565 uploads as B5G6R5, which Adreno 613 cannot sample; G-1152 picks RGBA4444 (B4G4R4A4, Vulkan-mandatory) there (`SignageAtlas.lean_format`).


## Godot slots (rule of 7 Dec 2026, owner decision: up to 3 runs at once, was 1)
Replaces every earlier "one Godot or Blender at a time" sentence in this repository (AGENTS.md, CONTINUE_MADRAS247.md, older handoffs, briefs).
- **Helper:** `source tools/godot_slot.sh; SLOT=$(slot_acquire light|heavy); ...run...; slot_release "$SLOT"`. Slots are folders in `D:/tmp-build` made with `mkdir` (atomic); the owner of a folder removes it right after the run. Take the slot PER RUN, not for a whole session, so agents interleave.
- **Slots:** `slot-game` is the **heavy** slot (the old single lock; older agents still take it for everything). `slot-light-1` and `slot-light-2` are **light** slots. At most 3 runs at once: 1 heavy + 2 light.
- **Heavy** = anything that renders or is big: screenshots and shot tools, `main.tscn` or full-game runs, exports, `--import`, `tools/phone_install.ps1`, Blender. Only one at a time, only in `slot-game`.
- **Light** = headless tests (`./run_tests.sh --filter=...`, `--headless` scripts), compile checks, audits without rendering. A light run may use `slot-light-1`, `slot-light-2` or (if free) `slot-game`.
- **RAM guard:** a run starts only when the *available* memory (Windows "Available MBytes", counts the reclaimable file cache) is at least 700 MB for light, 1500 MB for heavy. The PC has 7.8 GB and Chrome/Edge take about 1.5 GB: closing the browser is the biggest speed-up for many agents.
- **Stale slots** (older than 90 min and no Godot/Blender process) may be deleted by anyone; never delete a live one.
- `--import` also serialises through `D:/tmp-build/godot-import.lock` (a new `class_name` file needs one import before other agents compile).

## Phone frame rate (G-1260…), 7 Dec 2026, in progress (perf agent; uncommitted). Notes as it goes
- **Finding 1 (11:25):** the owner's 11:22 log ran the **Compatibility renderer (OpenGL ES 3.2), not Vulkan**: BootGuard (G-1022) wrote `user://renderer.cfg` after two unfinished starts (the step-4 deadlock), `boot_state.cfg` says `auto_gl=true`, and it never switches back. The perf log's GPU column on GL is garbage (3197811556352.0), so its "GPU-bound" verdict means nothing there. Frame times are whole 90 Hz vsync intervals (44.4 ms = 4 intervals): a frame just over 33.3 ms shows as 22 fps.
- Low already renders 3D at 65 % (1599x702), MSAA off, 30 fps cap (checked in `QualitySettings.TABLE`).
- New tool `src/app/perf/perf_probe.gd` (`PerfProbe`, hooked in `PerfWiring._ready`): on-device interleaved render A/B, triggered by `user://perf_probe.txt` (push with `adb push x /data/local/tmp/` then `adb shell run-as com.chennaiopenworld.godot cp /data/local/tmp/x files/perf_probe.txt`) or `--perf-probe=`. Prints `[probe]` lines in logcat. Files owned by this work: `src/app/perf/*`, `src/game_engine/quality/*`, `src/game_engine/environment/*`, `src/game_engine/city/city_materials.gd`, `project.godot` rendering keys, `export_presets.cfg` (rendering only).
   **Root cause of the freeze found 7 Dec 11:30 (native stacks):** reproduced on the phone with the release engine library swapped into the debug APK (same PCK, re-signed with the debug key) so the official `Godot_native_debug_symbols.4.7.2.stable.template_release.android.zip` symbolizes `kill -3` traces (pulled with `adb bugreport`, `FS/data/anr/trace_01`). Main thread: `RenderingServerDefault::_draw` → `MaterialStorage::_update_queued_materials` → `SceneShaderForwardMobile::MaterialData::update_parameters` → `ShaderRD::_compile_version_end` → `WorkerThreadPool::wait_for_group_task_completion` (holds the shader version's mutex). All 8 pool threads: `ResourceLoader::_run_load_task` → `ArrayMesh::_set_surfaces` → `RenderForwardMobile::mesh_generate_pipelines` → `ShaderData::is_valid` → `ShaderRD::version_is_valid` (waiting for that mutex). The compile group never gets a thread: an engine deadlock, triggered by `AnimalModels.preload_all` requesting 28 GLBs at once (parking requests every vehicle LOD at once too). Vulkan only: the same build on the GL Compatibility fallback reached the title (step 3 48 s, loading 78 s, but 83 s before the first boot line). After two hung starts the boot guard switches the phone to GL (`files/renderer.cfg`); reset with `adb shell run-as com.chennaiopenworld.godot rm files/renderer.cfg files/boot_state.cfg`. Fix: `ThreadedLoads` (G-1153) caps threaded loads at 2 in flight.

## Kerb Stripe look and the SETTINGS screen (UI-1), 7 Dec 2026, in progress (uncommitted). Notes as it goes
- **Owns:** `src/ui/ui_theme.gd`, `src/ui/ui_palette.gd`, `src/ui/plate_style.gd`, `src/ui/ui_prefs.gd`,
  `src/ui/pause_menu/*` (new `settings_panel.gd`, `choice_row.gd`, `slider_row.gd`), the title's SETTINGS page,
  `src/audio/audio_settings.gd`, `src/player/camera_settings.gd`, `src/game_engine/graphics_choices/`,
  `src/app/settings_wiring/`. One-line or anchored edits in others' files: `QualitySettings.current()`
  (G-1207), `IntroWiring.attach` (the `SettingsWiring.attach` call; move it to `Main._ready`), `Sound._ready`
  and its music/voice buses, `IntroScore` bed bus, `FollowCamera` (fov, distance, smoothing, shake).
- **Step 1 (theme, G-1200/G-1201):** tokens as `UiPalette`, constants keep their names with Kerb Stripe
  values, shared Button = chip, plates slanted (`style_plate`), amber 3-unit focus ring, kerb stripe control,
  Barlow Condensed ExtraBold Italic downloaded (Google Fonts repo, sha256 `331783da…68c9`).
- **Step 2 (settings, G-1202…G-1208):** `SettingsPanel` on both menus; rows in `SettingsWiring`.
- **For UI-3 (save slots):** add `chennai-audio-v1`, `chennai-camera-v1`, `chennai-ui-v1` and
  `chennai-graphics-v1` to `SaveSlots.SETTINGS_KEYS`, or loading a slot deletes the new settings.
- **Owner feedback (7 Dec, G-1209):** rectangles (6-unit corners) instead of slanted plates; nothing scrolls:
  long settings tabs are pages (arrows, dots, LB/RB, Page Up/Down), title rows on the right. `SIREN_BLUE` token
  added for UI-4. `test_boot` failed because a fresh user folder has no save, so the primary row is NEW GAME,
  which opens CHARACTER first (G-1083, 6 Dec); the test now confirms CHARACTER's START (same flow as a player).
- **For UI-2 (controller tuning):** set `pause_menu.settings_panel.controller_available = true` (and the
  title's) and connect `controller_requested` on `PauseMenu`/`TitleMenu` to open your screen.
- **Status 7 Dec, 16:45 (UI-1):**
  - Rectangles everywhere (G-1209): `UiTheme.style_plate`/`plate_box` 6-unit corners, no skew (`fit_slant` only squares
    boxes; knocked-out/busted use `style_plate`, so they follow); `UiTheme.SIREN_BLUE` added.
  - No scrolling (G-1209): settings tabs are pages measured at the real size (arrows, dots, LB/RB, PgUp/PgDn; past the
    last page the next tab); `TouchScroll` only as the fallback. Title rows (G-1210): brand top right, CONTINUE/NEW GAME
    big, others one column or two (compact, subtitle hidden) so nothing scrolls at 915x412, 1830x824, 640x320 in
    English and Tamil (`test_settings_kerb`). Pause plates fit (Tamil small plates in the body face at 16).
  - PAUSE button: my code did not change `pause_button.pressed -> pause_requested -> Main.pause`; UI-5 moved it to the
    corner (`PAUSE_RIGHT = 0`). Added to `test_menu_touch`: after the tap, tree paused, menu shown, RESUME focused.
    That main-scene run was waiting for the heavy slot at the time of writing (see the final report).
  - `test_boot`: fresh user folder has no save, so the primary row is NEW GAME, which opens CHARACTER (G-1083); the
    test now confirms CHARACTER's START. The run after that still failed on "player in the city / missions run /
    mission HUD hidden on the title" while main.gd's PLAY-before-loading-done path (G-1154) and others' edits were in
    flight: not traced to UI files.
  - Tests passing (light slots, 16:00-16:40): test_settings_kerb, test_title_screen, test_ui_layout,
    test_settings_scroll, test_controls_marina, test_controls_layout, test_touch_scroll, test_hud_glass,
    test_respawn_layout, test_asset_licences, test_quality_settings, test_ui_theme_tokens, unit test_i18n (0 failed;
    one other agent's script broken at the time). test_i18n_layout: pause-in-Tamil fixed after; the HUD toast
    ("ToastDetail off-screen" in both languages) is mission_hud, not UI-1.
  - **Update 17:45:** UI-3's hooks wired: pause SAVES plate (`PauseMenu.saves_requested` -> `Main.open_saves`, the pause
    menu closes first and reopens when the saves screen closes), `open_saves` opens MODE_PAUSE while paused,
    `new_game_requested` -> `title.start_new_game`, `title_summary` uses `SaveStore.continue_summary` and CONTINUE loads
    `load_slot` first (`Main._on_title_play`, NEW GAME clears it). Title SAVES row via `SettingsWiring`. Settings tabs
    now pick one or two columns per tab by fewer pages (Graphics one column, Audio two). Small pause plates share the
    row (four under four). Passing: test_settings_kerb (21,534 assertions), test_controls_marina, test_menu_touch
    (526, incl. the pause tap: paused, menu shown, RESUME focused), test_save_wiring_game, test_ui_layout. Main-scene
    runs end with exit code 139 at shutdown after "0 failed" (an engine teardown crash; the runner reports it as a
    failure). test_boot: only the rig/missions-after-play checks still fail (not UI files).
  - Needs a system (left out of SETTINGS): speed units, difficulty, subtitles and subtitle size, text size, colour-blind
    mode, high contrast, aim assist, invert X (UI-2 owns LookState), "in the background" muting, default car view.


## Knocked out, busted and the wake-ups (UI-4, G-1170…G-1173), 7 Dec 2026, in progress (uncommitted). Notes as it goes
- **Owns:** `src/app/combat_wiring/respawn_flow.gd`, `respawn_places.gd`, `src/ui/knocked_out/*`, `src/ui/busted/*`,
  `src/ui/cinematic_intro/wake_overlay.gd`, `src/audio/stingers.gd`; in `combat_wiring.gd` only `_knocked_out`,
  `_on_busted`, the new helpers beside them, one line at the end of `prepare` (makes the flow) and one in
  `new_game` (arms the opening); `Sound.stinger` + `Stingers.warm()` in `sound.gd`. Tests: `unit/test_stingers`,
  `unit/test_respawn_places`, `scene/test_respawn_layout`, `scene/test_respawn_flow`; `scene/test_combat_play`'s
  knock-out and busted tests updated (hospital, not the start; WALK OUT before the toast). Tool `tests/tools/death_shots.gd`.
- **Step 1 (11:50):** built (see G-1170…G-1173). `test_stingers` 4/4 and `test_respawn_places` 4/4 (after fixing the
  test's own wrong expectation) ran in a light slot with the class cache patched by hand (`.godot/global_script_class_cache.cfg`
  gained the 32 new `class_name`s of UI-1…UI-4; an `--import` was not possible: under 2 GB free).
  The screens and the flow could not run yet: `src/ui/ui_theme.gd` (UI-1, mid-edit) does not parse
  ("already a variable named track", line 278), so everything using `UiTheme` fails to compile.
- **Step 2 (12:40):** `UiTheme` did not parse for ~15 min (UI-1's `_fill` declared `track` twice; nothing changed it after
  11:34): renamed the inner one to `bar_track` (`ui_theme.gd` line ~277, nothing else touched) so every UI script compiled
  again. All four new test files pass, and `test_combat_play` 15/15 (the knock-out test now wakes at the hospital, the busted
  test presses WALK OUT before the toast check; both intended, G-1170). The HUD hides during a flow (it crowded the title).
  Screenshots (`tests/tools/death_shots.gd`, flat test ground with the hero, 915x412, 1830x824, 640x320, en + ta) looked at:
  fall (top view, red vignette, title), panels, Tamil wraps inside, busted with the light bar, wake-up eyelids, the
  player standing at the hospital after, the opening. Stinger render cost on this PC: 141 ms for all five on a worker at
  boot (knocked 48 ms, busted 45 ms, wake 27 ms, walkout 16 ms, star 6 ms); a phone not measured.
- **Weak / not done:** not run in `main.tscn` (no heavy slot with 2 GB free for the 3-minute game load) nor on a phone; the
  safe-spot search and the hospital pick are tested on flat ground only (roof rejection, capsule clearance and
  `world_ready_around` waiting not exercised against real chunks); no bed prop (the player lies on the forecourt); pad
  glyph badges (A / X) not drawn on the buttons (focus + A/Enter work; X opens LOAD SAVE); LOAD SAVE hidden until
  `Main.open_saves` exists; the knock-out camera at bed height shows little of the body; busted's release point is still
  the police's `station + (0, 6)` (now moved to open ground by the ring search).
- **For main.gd's owner:** a `Main.open_saves()` (opens `SavesScreen` to load) makes LOAD SAVE appear on the KNOCKED OUT
  panel by itself (`RespawnFlow._hook_main`); without it the button is hidden (no placeholder).

## Controller remapping and tuning (UI-2), 7 Dec 2026 (uncommitted, on `feat/godot-chennai`)
Decisions G-1230…G-1234. Every action and binding, and what cannot be rebound: `docs/controls.md`.
- **Task 1, logic (done, unit-tested):** `src/input_remap/` — `InputIds` (input ids, events,
  labels per family), `StickResponse` (dead zones, Linear/Dynamic/Precise, look speeds, trigger
  threshold, rumble; defaults = the old numbers), `InputRemap` (32 rows in three modes, defaults
  read from `ControlActions`/`DriveInput`, swap on conflict, reserved inputs, presets, saving in
  section `chennai-input-remap-v1`, `apply()` into the InputMap for keys and pad; touch untouched).
  Wired: `ControlActions.register()` adds the defaults (the driving ones too, from new
  `DriveInput.KEYS/BUTTONS/TRIGGERS`) then applies the layout; `pad_steer_*` actions and
  `ControlActions.pad_steer()`; `DriveInput` steering, `GamepadWiring` map pan (`stick_dead()`),
  `PlayerRig` look and walk (small anchored edit), `HapticsPlan` rumble strength.
- **Task 2, glyphs (done):** `src/ui/controller_tuning/input_glyphs.gd` draws Xbox-style letters,
  PlayStation-style shapes, plates, sticks, D-pad, View/Start icons and keycaps; `DeviceTracker`
  has `family()` (Auto via `Input.get_joy_name`, or the "Button hints" override), `glyph()` and
  `glyph_id()` from the live layout; `TouchButton` draws the badge (`glyph_id`, `glyph_family`).
  Not done: `DrivingControls`' hints (`src/ui/driving_controls/`, not this agent's) still draw
  their text hint, which now follows the layout but is not a drawn badge.
- **Task 3, screen (done):** `ControllerTuningScreen` (`src/ui/controller_tuning/`). Hook for UI-1's
  `controller_requested` signal (pause menu and title): one line where those signals are handled,
  `ControllerTuningScreen.open_over(self)` (returns the screen; `closed` on Back). Not wired into
  `main.gd` by this agent (not its file). `ControlsGuide` (title and pause CONTROLS pages) reads
  the live layout and has a TRAIN CAB group for pad and keyboard.
- **Task 4, tests and shots:** `tests/unit/test_input_remap.gd`, `tests/scene/test_controller_tuning.gd`,
  `tests/tools/controller_shots.gd`.
- **Status 12:30 (done, uncommitted):** `test_input_remap` 14/14, `test_controller_tuning` 6/6 (every
  size, mode, both languages, while listening). Existing tests run one by one, all pass:
  `test_gamepad` 8, `test_gamepad_controls` 8, `test_control_settings` 7, `test_control_logic` 14,
  `test_desktop_input` 7, `test_title_screen` 11, `test_touch_foot` 5, `test_touch_layout` 1,
  `test_controls_layout` 5, `test_driving` 12, `test_get_out` 3, `test_overlay_release` 2,
  `test_driving_controls_layout` 6. Failing, not from this work: `test_gamepad_game` (A on the title's
  first row does not reach play: NEW GAME opens the character screen since the 6 Dec checkpoint, likely
  older than this), `test_menu_touch` (the pause menu's SOUND row, UI-1's rework in progress),
  `test_i18n::test_no_key_is_left_unused` (`saves.menu_row`, `set.vol.*`, `menu.settings.tab_controls`,
  other agents' keys). Screenshots `tests/tools/controller_shots.gd` (+ `_runner.gd`), Compatibility,
  915x412, 1830x824 and 640x320 (window; at 640x320 the stretch shows the 3-column layout at 0.7 scale,
  the folded 2-column layout is what a 640-unit UI gets and is only layout-tested).
- **No-scroll rework, 7 Dec afternoon (owner: no scrolling in menus; G-1235, done, uncommitted):** the
  Controller screen is three tabbed pages (BUTTONS, STICKS, PRESETS) and contains no ScrollContainer.
  BUTTONS: mode bar plus two columns of rows (4 a column at 915x412, 3 at 640x320, at most 6; rows 8 apart,
  up to 60 tall), turned with PREV/NEXT, LB/RB or Page Up/Down; listening swaps the mode bar for the
  capture bar. STICKS: curve and tester (56-140 square from the height), curve choice, six sliders in two
  columns. PRESETS: drawn pad, presets and hint families as columns. Start on the screen goes back.
  `DrivingControls`' hold buttons now draw the glyph badges (`HoldButton.set_hint_glyph`; one anchored
  edit in `driving_controls.gd`'s `_on_device`, UI-5's file). **Hook added (UI-1's files, one line each):**
  `pause_menu.gd` line after `settings_panel.controller_requested.connect(...)` and the same in
  `title_menu.gd`: `controller_requested.connect(func() -> void: ControllerTuningScreen.open_over(self))`.
  UI-1: do not also open it from `main.gd`, or it opens twice. Tests at 16:05, one by one: test_controller_tuning
  6/6 (every page, mode, binding page; 915x412, 1830x824, 640x320; English and Tamil; asserts no
  ScrollContainer, nothing off-screen, buttons >= 48, no overlaps, no row name cut short; LB/RB paging),
  test_input_remap 14/14, test_driving_controls_layout 6/6, test_title_screen 11/11, test_controls_layout 6/6,
  test_gamepad 8/8, test_gamepad_controls 8/8, test_i18n 19/19. Screenshots (scratch, looked at):
  `foot`, `foot2`, `capture`, `sticks`, `setup` at 915x412, 640x320 and 1830x824: no scrollbars, nothing
  clipped. At a 640x320 *window* the stretch shows the 915-unit layout at 0.7 scale (small text); the
  640-unit layout is layout-tested only.
- **Weak / not done:** no real gamepad was available: auto family detection, rumble scaling, trigger
  thresholds and capture were tested with synthetic events only. The touch badges sit on the top edge of
  small buttons (GUN, FIRE) and touch their labels. `DrivingControls` hints are still text. The
  Controller screen is not yet opened from any menu (UI-1's `controller_requested` needs the one line
  above). Tamil strings need native review. Pressing A/B/X/Y on the title is unaffected, but B and View
  can be bound to play actions, so B on foot can stop being HIT (it still closes menus and overlays).
   **Fix written 7 Dec (uncommitted, G-1152, G-1153):** `src/game_engine/threaded_loads.gd` (max 2 threaded loads in flight) used by AnimalModels, BeachAnimals, PlaceModels, ParkedVehicles, CityLife, PeoplePool, HumanFigure, police stations, road works, street dressing, character preview; animals load on demand (no `preload_all` at boot), parking preloads only the start's spots, `RealHomeProps.load_all` on a worker, phones wait only for the near ring in step 3, `CityWorld.progress` marks each setup stage in the boot log. New test `tests/unit/test_threaded_loads.gd`; tool `tests/tools/signage_format_shot.gd`. Next: import, tests one by one, debug APK, phone run.

## Save slots and the Saves screen (UI-3, G-1163), 7 Dec 2026, done for this session (uncommitted). Notes as it goes
- **Owns:** `src/missions/save_store.gd` (additions only), new `src/missions/save_slots.gd`, `save_backend.gd`,
  `src/ui/saves/` (`saves_screen.gd`, `save_thumbnail.gd`), `src/app/save_wiring/save_wiring.gd`; small anchored
  edits: `MissionSession` (`play_seconds`, `compose()`), one line in `MissionsLayer._ready` (`SaveWiring.attach`),
  `saves.*` keys in `assets/i18n/`. Tests `tests/unit/test_save_slots.gd`, `tests/scene/test_saves_screen.gd`;
  tool `tests/tools/saves_shots.gd`.
- **Model:** the live save (`user://chennai-save-v1.json`) stays the game being played plus the settings; slots
  1-3 and the rolling AUTOSAVE (slot 0) are copies of its game sections in `user://saves/` (JSON + JPEG
  thumbnail <= 40 KB, `.bak` of the previous version, `index.json`). LOAD writes a slot's sections back into the
  live save (settings stay) and **the game must then reload** (every system reads its section at start; a
  soft reload would let PlaceShop, the journal etc. write their stale copies back over the loaded game).
  Settings sections are listed in `SaveSlots.SETTINGS_KEYS` (now also UI-1's audio/camera/ui/graphics and
  UI-2's input-remap): **a new settings section must be added there**, else loading a slot deletes it.
- **Step 1 (logic, 12:00):** `test_save_slots` 12/12 (migration, atomic write and `.bak` fallback, damaged and
  newer slots, LOAD keeps settings, DELETE, thumbnails <= 40 KB, autosave on a worker with queueing, describe
  vs the session, play time, CONTINUE summary, settings list); `test_save_store`, `test_mission_session`,
  `test_mission_systems` still pass. Autosave main-thread cost measured 0.49 ms headless (collect + hand-off,
  no GPU read-back in that number; the frame read is measured separately below).
- **Hook lines for UI-1 / main.gd's owner** (`SavesScreen.open(mode)`, signals `closed`, `game_loaded(slot)`,
  `new_game_requested(slot)`, `saved(slot, error)`; `go_back() -> bool`):
  ```gdscript
  # main.gd, where the pause menu is made:
  saves = SavesScreen.new(); add_child(saves)
  saves.game_loaded.connect(func(_slot: int) -> void: get_tree().reload_current_scene())
  saves.new_game_requested.connect(func(_slot: int) -> void: saves.close(); title.start_new_game())
  saves.closed.connect(func() -> void:
  	if state == &"paused":
  		pause_menu.open())
  func open_saves() -> void: saves.open(SavesScreen.MODE_PAUSE if state == &"paused" else SavesScreen.MODE_TITLE)  # UI-4's LOAD SAVE uses it
  # title row (title_menu._build_rows, after NEW GAME, label key "saves.title") and a pause plate, both calling main.open_saves();
  # the pause menu closes first (pause_menu.close()), the screen is layer 9 over it.
  # main.go_back(), first thing after the intro check:
  if saves != null and saves.go_back(): return
  # main.title_summary(): replace the CONTINUE part with
  var c := SaveStore.continue_summary(session.content)
  out["has_save"] = c["has_save"]; out["continue_line"] = c["continue_line"]
  # (c["load_slot"] >= 0 only when the live save lost its game: CONTINUE then calls
  #  SaveSlots.new().load_into_live(c["load_slot"]) and reloads, like LOAD.)
  ```
  UI-4: call `SaveStore.autosave("respawn")` after the wake-up; it returns at once (the write is on a worker).
- **Steps 2-4 (16:30):** Saves screen built and checked; tests `test_saves_screen` 5/5 (1911 assertions: 915x412,
  1830x824, 640x320 raw and 915x458 in English and Tamil, title and pause: everything inside, buttons >= 48 tall with
  their whole text, no overlaps, LOAD spans the card, OVERWRITE/DELETE equal halves side by side, info lines never cut
  off, **no scrolling and four cards in a row at every size the game lays out**; behaviour: what each mode offers,
  DELETE twice, Back disarms first, LOAD/NEW GAME/SAVE HERE/OVERWRITE, toasts). `test_save_slots` 13/13 (135).
  New `tests/scene/test_save_wiring_game.gd` (main.tscn, heavy slot) 1/1 (23): old save into slot 1 at start,
  providers registered, play time counts, `SaveStore.autosave("respawn")` and a job result write the autosave with
  the session's money and stages, SAVE from the pause menu, unregistered on exit.
  `test_missions_layer` 8/8, `test_save_store`, `test_mission_session`, `test_mission_systems`, `test_culture`,
  `test_cheats` pass. `test_i18n`: only UI-1's unused `set.vol.*` keys fail (no `saves.*` key).
- **Measured (main thread of one autosave):** in the game (headless, main.tscn) 1.06 ms: compose 0.2-0.36, place
  0.14, live file read 0.7-0.9, hand-off 0.02. Frame read: Mobile renderer (Vulkan, desktop RTX 3050) async
  read-back 0.07 ms at 915x412 and 0.36 ms at 1830x824 (a plain `get_image` there: 16.3 and 23.9 ms);
  Compatibility (sync only) 0.8-2.8 ms at 915x412 and 5-11 ms at 3660x1648. Fixes from measuring: headless no
  longer reads the frame (it cost 31.7 ms for nothing); in play a sync read is skipped above 1 megapixel
  (`SaveThumbnail.SYNC_MAX_PIXELS`: the autosave then has no picture rather than a stall); the async frame is
  turned into an image on the worker. Phone numbers: not measured (no phone run).
- **Screens looked at** (scratch, not committed): 915x412 title and pause (Tamil, DELETE armed, toast), 1830x824
  pause and title (Tamil), 640x320, and the async-thumbnail check on the Mobile renderer. Fixed from them: the
  OVERWRITE/DELETE row had no side padding, Tamil info lines were cut off (now wrap, a test checks), Tamil
  OVERWRITE was too wide for half a card (now "மாற்று", needs native review).
- **Already wired by others:** `main.open_saves()` (always `MODE_TITLE`), the title's SAVES row (G-1210),
  `main.go_back()` routing, LOAD -> `reload_game`, UI-4's `CombatWiring._autosave` after a respawn.
  **Still to wire (main.gd / pause menu owners):** a SAVES plate on the pause menu opening
  `saves.open(SavesScreen.MODE_PAUSE)` (OVERWRITE and SAVE HERE exist only there; `open_saves` could pick the mode:
  `MODE_PAUSE if state == &"paused" else MODE_TITLE`); `saves.closed` -> `pause_menu.open()` when paused;
  `saves.new_game_requested` -> `saves.close(); title.start_new_game()` (NEW GAME on an empty slot does nothing
  until then); CONTINUE via `SaveStore.continue_summary(session.content)` in `main.title_summary()`.
- **Weak / not done:** NEW GAME on an empty slot does not reserve that slot (it fills when saved there); the
  autosave card's place is the nearest landmark or district name (data), may be empty far from any; Tamil text
  needs native review; LOAD reloads the whole scene (a full load); nothing tested on a phone; CI not run (no push).
- **Phone slot (7 Dec):** the phone is one shared device. Before any `adb install`, app launch, `adb kill-server`/`reconnect` or log reading session: `source tools/godot_slot.sh; phone_acquire`, and `phone_release` when finished (folder `D:/tmp-build/slot-phone`, stale after 60 min). Never restart the adb daemon while another agent holds it. Note: BootGuard (G-1022) silently switches the phone to the GL Compatibility renderer after unfinished starts (`user://renderer.cfg`, log line "gl_compatibility opengl3"); check the renderer line in the log before trusting any perf number, and clear the fallback (`adb shell run-as` is unavailable: uninstall/reinstall or the app's reset) when you want Vulkan numbers.
- 11:50: decisions renumbered to **G-1260…** (G-1160 belongs to combat). Added (uncommitted): `src/app/perf/render_budget.gd` (`RenderBudget`, G-1263: scene-side count of draws, triangles, shadow casters, skinned figures in view), `tests/scene/test_render_budget.gd` (caps are PLACEHOLDERS until the phone run; heavy test, boots main), `PerfWiring.set_city_shadows` + preset key `city_shadows` (G-1261; key not yet in the TABLE, default on: no behaviour change yet), `QualitySettings.render_scale()` / `render_size()` (read-only; the slider API is the UI agent's `GraphicsChoices.set_res_scale`, G-1207). A Vulkan start at 11:34 stalled at "combat ready" (the G-1153 deadlock); GL numbers and Vulkan numbers must be reported separately.
   **Tests 7 Dec 12:15 (one by one, SKIP_IMPORT=1):** test_threaded_loads 5/5 (new), test_signage 8/8, test_animal_models 9/9 (`test_the_beach_animals_are_the_real_ones` now waits for the on-demand load: prepare loads nothing since G-1153, expectation unchanged), test_places 16/16, test_places_layer 4/4, test_police_stations 12/12, test_street_dressing 6/6, test_road_works 13/13, test_human_figure 6/6. Debug APK exported 12:05 (293.3 MB). Phone run waiting for the phone slot (perf agent holds it). Desktop: `-- --signs-4444` forces the phone's sign format for review shots.

## HUD layout: PAUSE at the end, minimap in the corner (UI-5), 7 Dec 2026, in progress (uncommitted). Notes as it goes
- **Owns:** `src/ui/touch_controls/controls_layout.gd`, placement in `src/ui/minimap/`, `src/ui/mission_hud/mission_hud.gd`,
  `src/ui/combat_hud/`, `src/ui/driving_controls/` (placement), `src/ui/safe_area_margin.gd`; one anchored edit for the
  PAUSE button's place in `src/ui/pause_menu/pause_menu.gd` (UI-1's file; placement lines only). Decisions G-1270…G-1274.
- **Owner's report (6 Dec, phone 2460x1080 = UI 938x412):** "PAUSE in the middle, MAP also in the middle".
  Causes found (12:15): (1) PAUSE sits `PAUSE_RIGHT` = 112 in from the edge on foot too, room kept for the driving
  GET OUT that is not there on foot; (2) on foot `MissionHud._place_minimap` tries the biggest plate at every
  spot before a smaller one, so a 136/112/100 plate lands left of the ACTION/JUMP/FIRE columns (the middle)
  rather than a smaller one in the corner; (3) driving, G-608 puts the plate left of JOBS, left of PAUSE, left of
  the GET OUT room (right edge 266 in from the screen's edge); (4) `MissionHud` is not inside a `SafeAreaMargin`
  (fixed 16 gutter) while PAUSE and the driving controls are, and the minimap computes the button layouts on the
  whole viewport while the buttons use the safe area minus a 12 (foot) or 16 (driving) gutter.
   **12:25:** also test_city_life 18/18, test_title_places 3/3, test_character_screen 4/4, test_main_saves 1/1 (new: `Main.open_saves()` for the KNOCKED OUT panel's LOAD SAVE, asked by UI-3/UI-4; LOAD reloads the scene from the live save). test_boot fails at "PLAY starts play" (title/save/intro work of other agents; the UI agent is looking). Sign formats compared in `D:/tmp-build/chennai-freeze/shots/signage_formats.png` (RGBA8 / RGB565 / RGBA4444); a desktop Mobile-renderer play shot with `--signs-4444` had no texture errors (no sign in that view). Phone Vulkan check still waiting for the phone slot.

## Street AI: keep-out, walkers in vehicles, jams, lethal car hits (G-1280…), 7 Dec 2026, in progress (uncommitted). Notes as it goes
- **Owns:** `src/ai/*`, traffic/pedestrian logic in `src/app/city_life/*`, `tests/tools/ai_audit.gd`, `tests/unit/test_npc_keep_out.gd`,
  the vehicle-hit band in `src/combat/npc_reactions.gd` (`VEHICLE_KILL_FROM`) and its tests. Decisions G-1280…G-1289.
- **Tasks:** (1) `unit/test_npc_keep_out` (bus_lowfloor inside a building, fails on HEAD too); (2) audit walkers in vehicles and
  buildings after G-1060/1061 and G-1162; (3) stuck vehicles at Mambalam, the start junction (12.9, 22.2) and the merge (10, -59);
  (4) a car hit from about 50 km/h kills (the 45-58 km/h knockout got up after 6 s).
- **12:30:** reproducing `test_npc_keep_out` on the tree as it is (scratch logs in the session scratchpad).
- 12:35: **slow motion found and fixed in the tree (G-1264):** game time moves only by physics steps; Low allowed 2 a frame, so at 45-67 ms frames the whole game (the auto too) ran at x0.64-0.75 speed (phone log `speed x0.67`, new mark at the end of every `[perf] t=` line). Low and Medium now allow 4 (`QualitySettings.TABLE` "physics_steps"; `test_perf_wiring` expectation 2 → 4 on purpose). The auto's handling data is unchanged since 4 Dec (only `durability` added). Phone gotchas: Git Bash rewrites `/data/local/tmp` (use `MSYS_NO_PATHCONV=1`); the screen sleeping pauses the game (set `adb shell svc power stayon usb` during a session, `svc power stayon false` after; the phone has a PIN lock, the owner must unlock).

## Punch feel: reach, hit reaction, sound, hit-stop, combo (G-1300…), 7 Dec 2026, in progress (uncommitted). Notes as it goes
- **Owns:** `src/combat/melee*` (new `melee_feel.gd`, `melee_reach.gd`), the punch/kick parts of `src/app/combat_wiring/combat_wiring.gd`
  (`_begin_swing`, `_land_blow`, `_face_target`, `_lunge_toward_lock`, the hit feedback in `_handle`), new `src/app/combat_wiring/hit_stop.gd`,
  `src/audio/melee_sounds.gd` and one additive `Sound.melee_impact`, the blow's reel strength in `StreetReactions` (one anchored edit),
  `tests/tools/punch_shots.gd`. Decisions G-1300…G-1306. Owner (7 Dec): "the punch is good, but I still need an improvement" (evening list item 6).
- 12:30: read the code. Found: the "hit-stop" holds only the enemies' rules for 3-6 physics frames (not the picture; up to 6 frames, over the
  3-frame budget); punch shake ignores reduced motion on foot (`FollowCamera.shake_strength` is set only by `DrivingWiring` on a crash);
  jab and cross land the same (damage 34, light knock 0.125 m, flinch 1.0); the punch cue plays the same recording at pitch 1.0 every time;
  no soft lock or step-in toward pedestrians (only fight enemies are locked); a punch is never stopped by a wall (`_line_clear_2d` is true
  under 1.4 m). The chain's clips already differ (jab, mix_cross, mix_hook, uppercut, mma_kick) and presses are buffered 0.4 s (G-950).
- **12:35:** `ControlsLayout.corner(area, s, driving)` (G-1270) places the whole top-right cluster: PAUSE at the
  safe area's very corner (anchored, `PAUSE_RIGHT` = 0), the minimap plate at the spot nearest PAUSE where any
  plate >= 84 fits with its turn strip under it (on foot at 915x412: 92 next to PAUSE; driving: left of the
  HORN, 116), then GET OUT, CAMERA, LOOK, JOBS packed rightmost-first, highest-first, inside the plate's band,
  clear of every button of either hand (so the cluster is the same left- or right-handed). `driving()` takes
  GET OUT from it; `camera()`/`look()` read it. `MissionHud` adds the safe-area insets itself
  (`SafeAreaMargin.insets_for`, `test_insets` for tests). `test_controls_layout` 6/6 (new cluster test at
  915x412, 1830x824, 640x320 and 2460x1080).

## Vehicle fire, the blast that kills, chain explosions (G-1320…), 7 Dec 2026, in progress (uncommitted). Notes as it goes
- **Owns:** `src/vehicles/vehicle_health.gd`, `src/vehicles/crash_effects/*`, new `src/vehicles/explosion/*`, new `src/audio/blast_audio.gd`;
  small anchored edits: a "Vehicle blasts" section at the end of `combat_wiring.gd` (calls the existing knock-out, no new flow),
  `driving_wiring.gd` (blast event), `vehicle_sounds.gd` (boom), one `Combat.blast` and one `StreetReactions.blast` / `PoliceWiring.blast`
  (additive), one line in `main.gd` `_add_combat`, preset keys at the end of each `QualitySettings.TABLE` row. Decisions G-1320…G-1329.
- **Owner (7 Dec play test):** a car hit into props/street lights smokes, burns, then blasts; the blast must kill the player (knocked out,
  hospital) for every blast, the car must blow up and disappear, and fire should look good.
- 12:40: read the code. Found: (a) rider damage from the fire and the blast goes to `RiderLink.health`, a counter nothing reads: the
  player never dies from a blast (combat health is `Combat.health`); (b) an exploded car stands 40 s as a charred wreck then sinks;
  (c) the burn time counts from health 25 to 0, so a hard hit that ignites at 15 leaves 6 s, not the kind's `burn_seconds`;
  (d) a lamp pole that gives way shares the hit by mass (900 kg), so a car at 50 km/h loses ~4 hp a pole: many poles to fire.
- **12:45, task 1 root cause found and fixed (G-1280):** reproduced (George Town (8434, -2080): vehicles 21.2 s inside of
  2760 s). A per-step diagnostic showed 20.7 s of it was ONE `bus` (11 m) wandering the 3.5 m residential lanes (OSM residential
  streets without a width; 175 km of them in that area) and sweeping the corner houses with its tail on every turn; the rest
  0.5 s were cars' tails on sharp turns. Not a spawn on a building, not separation pushes. Fix: `AgentSystem.fits` /
  `_fitting_next` / `_place`: vehicles with half length >= 3.4 m keep to stretches >= 5.5 m wide and off service roads (route
  buses exempt). After: George Town 0 s, start 0 s, Mambalam 5 s (limit 9) -> `test_npc_keep_out` passes (the run reports 4
  broken scripts of other agents: `MeleeSounds`, `ExplosionFx` not in the class cache yet). Audit flag `--fit=0` = before.
- Task 4 written (G-1283): `NpcReactions.VEHICLE_KILL_FROM` 16 -> 13.9 m/s (50 km/h); tests updated on purpose
  (`test_npc_reactions`, `test_npc_death`, `scene/test_street_reactions`: G-750 throw-clear now at 48 km/h, new
  `test_a_walker_struck_at_54_kmh_dies_and_stays_down`). Not run yet.
- 12:45: written (uncommitted, not yet compiled): `src/combat/melee_reach.gd` (`MeleeReach`, G-1300: the swing's aimed target keeps
  +0.3 m and +0.25 rad, nobody through a wall or vehicle, the soft lock on adults in a 40° cone up to 0.9 m beyond reach, step-in to
  1.0 m), `src/combat/melee_feel.gd` (`MeleeFeel`, G-1301: knock, reaction, hit-stop, trauma, FOV kick, puff, sound weight per blow; the
  cross 1.15x damage), `src/app/combat_wiring/hit_stop.gd` (`HitStop`, G-1302: `Engine.time_scale` x0.05 for at most 3 drawn frames,
  puts back the scale it found), `src/audio/melee_sounds.gd` + `Sound.melee_impact` (G-1303: pitch/gain by weight with a spread, a
  synthesised body thud under heavy blows, no files). `Combat.punch/kick` take an `aim`; `Combat._hit_enemy` scales knock by blow.
  Wiring: reduced motion read per hit (`_camera_trauma`), the old rules-only `_hitstop` removed, the KO releases the hit-stop first.
  `StreetReactions._reel_strength` scales a walker's reel by the blow. Tests: `tests/unit/rules/test_melee_feel.gd`,
  `tests/scene/test_punch_feel.gd`; tool `tests/tools/punch_shots.gd`. `test_melee` expectation for the cross changed on purpose (34 to 39.1).
   **PHONE RESULT 7 Dec 12:42 (Vulkan, renderer mobile, APK of 12:37, guard files removed): the freeze is gone; title and play reached; no B5G6R5 / uninitialized-RID errors.** [boot] from process start: engine 15.0 s; step 1 0.8 s; step 2 1.7 s; step 3 71 s (setup 24 s of which the spawn search building the start tile's road layout 13.6 s, landmark models 6 s; 40 m first ring 26.6 s with a static-memory transient 636 -> 1352 -> 930 MB; player 5.2 s; traffic and people 15 s); title at +91 s (75 s after loading began); behind the title step 4 33 s, step 5 10 s, warm-up 2 s, loading done +136.7 s; play +139 s. meminfo after: TOTAL RSS 1234 MB, Native Heap 770 MB PSS, Graphics 85 MB, swap PSS 1875 MB. Picture in play: `D:/tmp-build/chennai-freeze/run2/screen_later.png` (buildings and roads drawn). Still over the owner's gate (tap-to-title 15 s): next, the start tile's road layout and spawn at build time, the first ring's 26 s and its 700 MB transient (not profiled), traffic and people 15 s.
   **Owner's rule of 7 Dec (mobile-only shortcuts) applied:** desktops load every animal (`BeachAnimals.on_demand` false) and every parked-vehicle model at the start as before; `ThreadedLoads` lets half the cores in on desktops, 2 on phones; the 40 m first ring and the title-before-steps-4-5 flow are phone-only (`OS.has_feature("mobile")`). Parallel setup and `RealHomeProps` on a worker give identical results on both.
- **15:58, PAUSE bug (owner, 7 Dec: "PAUSE does not work"):** new heavy test `tests/scene/test_pause_tap.gd` boots
  `main.tscn`, plays, and taps PAUSE's centre through the phone path (`Input.parse_input_event` ScreenTouch in
  window pixels, so the engine emulates the mouse) on foot and driving, right- and left-handed, windows
  915x412 / 1830x824 / 640x320 / 2460x1080 (UI 915x412 base), with no notch and a 36-unit notch left or right
  (`SafeAreaMargin.test_insets`). Per case it checks PAUSE inside the safe area, >= 48, in the top-right corner,
  no visible STOP control at its centre on layer >= 8, the pointer finds PAUSE (`gui_get_hovered_control`),
  and the tap gives state `paused` with the menu open; plus pad Start and Android Back. **Result: 2/2 pass
  (393 assertions) on the current tree.** Not reproduced on the desktop: which tree the owner's
  build came from is not known here (the 12:05 debug APK predates this layout work); the phone failure's cause
  is still unknown and needs the current tree on the phone (tap PAUSE, `adb logcat -s godot:V`).
- 12:53 (before the pause): built G-1320…G-1325 (see `technical-decisions.md`). Import clean, compile check 0 broken.
- 16:00 (resumed): unit tests one by one (light slot, SKIP_IMPORT=1): `test_vehicle_blast_rules` (new) 7/7 after I fixed my own
  test (a bus needs more than a 110 km/h crash to catch fire at once), `test_explosion_fx` (new) 5/5, `test_vehicle_health` 5/5 (the
  stand-and-fade test now uses a burned-out bike on purpose: an exploded car is gone at once, G-1322), `test_crash_effects` 7/7 (the
  embers' life was cut to `FIRE_LIFE * 2` so every flame is still gone within 2 s, as that test expects).
   **State 7 Dec 16:05 (resumed after the rate limit):** done and tested: G-1152 (signs), G-1153 (ThreadedLoads, root cause), G-1154 (parallel setup, 40 m phone ring, title before steps 4-5 on phones; `tests/scene/test_boot_background.gd` written, its one run failed only because other agents' classes MeleeSounds/ExplosionFx were missing from the class cache at the time: RE-RUN it), `Main.open_saves()` with `tests/unit/test_main_saves.gd` 1/1. The mobile-only scoping edits (BeachAnimals.on_demand, parking start filter, ThreadedLoads desktop limit) were made after the last test batch: re-run test_threaded_loads, test_animal_models, test_places_layer, test_main_saves, test_boot_background one by one. Design for streaming by travel mode and never-blank chunks written as G-1155 (not built). New probe: `-- --trace-chunks` prints each chunk build's phases with time and static memory (to find the first ring's 636 -> 1352 MB jump; desktop shows it too: 811 -> 1556 MB in test_boot). Next steps in order: (1) read the trace, cut the phase that allocates the 700 MB; (2) build-time packed start-tile road layout + spawn (13.6 s on the POCO) and building-pack index; (3) traffic/people start with a few (15 s); (4) G-1155 stages; (5) phone run of the current tree under `phone_acquire` with the guard files removed, report the [boot] timeline.
- **Export guard (7 Dec):** the debug APK installed on the phone at about 12:37 was exported while the punch agent was mid-edit, so `combat_wiring.gd` did not compile (`melee_impact` not on SoundSystem, `_hitstop`, `PARRY_HIT_STOP_FRAMES` undeclared, `_aim_swing` missing) and `Main._add_combat` failed ("Nonexistent function 'make' in base 'GDScript'"): combat was never wired, so HIT did nothing on the phone. `tools/phone_install.ps1` now compile-checks before every export (stops unless "broken: 0"). Never export from a tree where another agent is mid-edit: if the check fails, wait and retry. The phone log also showed play at 10 FPS, 0.3-0.8x speed, 500k-1.4M primitives at 16:06.
- **16:15 (resumed after the rate limit):** decisions G-1280 (long vehicles keep to roads they fit) and G-1283 (car hit
  from 50 km/h kills) written in `technical-decisions.md`. New test (thresholds still to be set from the measured runs):
  `tests/unit/test_traffic_flow.gd` (the audit's stuck rule at the start, the merge (10, -59) and Mambalam, 18:00, 3 min).
  Baseline audits re-running (`--fit=0`); an earlier batch was lost because another agent overwrote a helper in the shared
  session scratchpad (my helpers now live in `scratchpad/streetai_own/`).
- 12:52: stopped for the owner's usage limit (slot released). 15:55: resumed.
- 16:20 **status (uncommitted; headless and desktop Compatibility screenshots only, NOT run on the phone):**
  - Decisions G-1300 (reach + soft lock + walls), G-1301 (feel per blow; exact knock-back integral in `Combat._knock_back`),
    G-1302 (`HitStop`), G-1303 (impact sound) are in `technical-decisions.md`. The cross stays 34 damage: a 1.15x cross left a
    100-health thug under `retreat_below` after the one-two and the hook whiffed (`test_combat` caught it); `test_melee` unchanged.
  - Tests (light slot, one file at a time, SKIP_IMPORT=1): unit/rules test_melee_feel 8/8 (217 assertions, new), test_melee 21/21,
    test_close_combat 18/18, test_combat 12/12, test_npc_reactions 9/9, test_strikes 5/5, test_hit_puffs 7/7; scene test_punch_feel
    4/4 (40, new), test_close_combat_visuals 3/3, test_combat_visuals 11/11, test_gun_play 3/3, test_respawn_flow 4/4,
    test_combat_play 15/15 (265). `scene/test_street_reactions` 9/10: `test_a_walker_struck_by_a_car_that_does_not_brake_is_thrown_clear`
    expects &"ko" at 48 km/h and gets &"fall"; vehicle-hit bands are the street-AI agent's G-1283 work (`VEHICLE_KILL_FROM`,
    `StreetHits`), not the punch code (my edit there only scales the reel of a player's blow). Left for that agent.
  - Screenshots `tests/tools/punch_shots.gd` (heavy slot, 915x412) looked at: the fist and the kick meet the chest at contact,
    puffs show, the finisher floors the thug and he is up 3.4 s later. Printed: hit-stop held 1 frame (jab), 3 (cross, hook,
    uppercut, front kick), time scale back to 1.000 after each; push after 8 frames 0.07 / 0.11 / 0.32 / 0.35 / 0.51 m.
  - Weak / not done: the jab and cross reactions on a fighter read faintly 8 frames after the blow (the flinch clip is short; the
    stagger band changes the clip's rate, not its size); the screenshot stage is a flat ground with the stage's mission card over
    the middle for the first shots; nothing measured on the POCO (the hit-stop's feel at 30 fps, the thud's loudness, the cost);
    shake still freezes for the ≤3 frames of a stop (it decays with the camera's scaled step); no 1830x824 or Tamil pass (no UI added).
- 16:25 (perf agent, resumed): in the tree, uncommitted: G-1261 "city_shadows" in `QualitySettings.TABLE` (Low/Medium false, High true), G-1265 paused backdrop at 40 % / 30 fps on Low and Medium (`PerfWiring._pause_economy`), `tests/unit/test_desktop_quality_frozen.gd` (passes; pins High as at 8fc58a8d plus the fire keys of G-1324), test expectations in `test_quality_settings` (passes) and `test_perf_wiring` (scene, heavy: not run yet), decisions G-1260…G-1264 in technical-decisions.md, phone findings in performance.md "Phone frame rate, 7 Dec". Probe gained `paused=1`, `cpu:*`, `fogfar<m>`, `tone<n>` and pictures without the 2D layers. Next: export (waiting for slot-game), phone passes `probe_render.txt` (paused) and `probe_cpu.txt` (play) from the scratchpad, then the haze fix and the top CPU system. The ground's blocky near look is ETC2 4x4 artefacts on the noisy asphalt (`compress/high_quality=false`); ASTC via high_quality would also change desktop (BPTC), so not done.
- 16:27: after reverting the cross damage, rerun: test_combat 12/12, test_melee 21/21, test_melee_feel 8/8, test_punch_feel 4/4,
  test_close_combat (filter `.gd`) 15/15, test_carjack_fight 10/10, scene test_dead_stay_dead 2/2 (G-1160 still holds), test_fighter_bodies
  1/1. No slot held. `sync_from_threejs.py --check`: the same 2 files as before (people.json, OFL.txt; not touched here). Full
  `./run_tests.sh` not run in one process (it has never finished in one; see 6 Dec notes). Nothing committed.

## Bus route display: via pages on the board and the in-bus strip (G-1326), 7 Dec 2026, in progress (uncommitted). Notes as it goes
- Built: `src/transit/route_board.gd` (via picking, page clock, strip state), `RouteSign.set_pages`/`_process` page flip,
  `src/ui/transit_hint/bus_strip.gd` (the strip), wiring in `TransitLayer` (passenger) and `TransitJobsLayer` (bus job);
  carjacked buses keep the pages. Tests `tests/unit/test_route_board.gd`, `tests/scene/test_bus_strip_layout.gd`.
- Status of runs: see the last lines of this section (the Godot slots were all taken for a long time).
- **16:35, baseline audits (5 game min, `--fit=0`, i.e. the tree before this work; logs in the session scratchpad
  `streetai_own/audit/before_*`):** walkers inside traffic vehicles 0 in every run (G-1140/G-1162 already fixed that; the
  6 Dec "8-46 steps" no longer reproduce), walkers in buildings 0-1.8 s, walkers in parked/police cars 0. **Stuck vehicles are
  the real problem:** Mambalam Low 1,379 vehicle-s (11 at once), High 894; start Low 416; George Town 09:00 387; merge 362;
  start 03:00 144; start High 0. Without police cars (`--police=0`) Mambalam is as bad (1,347), so it is not the roadblock.
  Causes read from the new stuck notes (`ai_audit` now prints what stands ahead): (a) **the junction look-through** (a vehicle
  coming up to a junction looks to its far side, straight along its nose: the player standing on the far kerb, 12.6 m ahead,
  held a turning car at the Mambalam junction for the whole run, and everyone behind and across it); (b) **deadlocks**: a bus
  waiting at the gate with its nose in the path of a bike turning in the box, each stopped for the other (start Low);
  (c) a parked/police car past a junction held the "don't enter a box you can't leave" rule for good (merge). Fixes (G-1281,
  flags `--look=0 --unjam=0 --gate=0` give the old behaviour): the look across a junction counts only what is on the way the
  vehicle takes (`_exit_path`, `_near_path`); deadlocked pairs: the one waiting to enter backs up 2 m (up to 4 times,
  `DEADLOCK` 5 s); the box rule ignores vehicle-sized static obstacles (the car drives in and passes them). After-runs started.
- Task 4: `unit/rules/test_npc_death` and `test_npc_reactions` pass 16/16. The punch agent reported the G-750 throw-clear scene
  test got a fall at a set 48 km/h (the car touches a little under its set speed): the test now asserts "knocked down, not killed",
  said in the test and G-1283.
   **16:47 hand-off (freeze agent):** my export + `--trace-chunks` + phone run chain (`D:/tmp-build/chennai-freeze/chain2.sh`: build.sh, then a heavy-slot desktop `main.tscn -- --start=play --trace-chunks` into `trace1.log`, then `phone_run.sh run3` with the guard files removed) never got the heavy slot (held 15:59-16:22 stale, then 16:21 and 16:30 onwards by the perf agent's export cycle) and was stopped so nothing relaunches the phone unattended. Next agent: run `bash D:/tmp-build/chennai-freeze/chain2.sh` when slot-game is free (it takes slot-game twice and the phone slot once), then read `trace1.log` (`[chunk]` lines: phase, ms, static and peak MB per chunk) to find the first ring's 700 MB jump, and `run3/boot.log` for 'combat ready' with no SCRIPT ERROR before it. I hold no slot.
- 16:50: scene tests (light slot): `scene/test_vehicle_blast` (new) 7/7 passed. The driver inside is knocked out once (the
  `RespawnFlow` starts; `playerDied` counted once over 2 s more). The blast came 8-12 s after the fire started (asserted; the hatchback's `burn_seconds` is 10). The car is hidden,
  collision layer 0, out of `Vehicle.GROUP`, and `Driving.vehicle` is null. Got out and stood 12 m off: unhurt, no knock-out, the
  car still gone. 4 m off: knocked out. 8 m off: hurt but alive (asserted between 20 and 70; the rule gives 42.5). A car 3.5 m away caught fire and went up after its fuse (asserted at least 1.4 s later; the rule gives 2.7 s at 3.5 m);
  one 25 m away stayed clean. A traffic view is hidden with its boxes off. Reduced motion: no flash, no ring, no shake.
  `scene/test_vehicle_fire` 3/3 (it now also checks the car is gone at once), `unit/test_quality_settings` 8/8.
  Screenshots (`tests/tools/blast_shots.gd`, heavy slot): waiting for the slot (another agent holds it; the first try timed out after 45 min).
- **17:02:** first after-runs (no police): Mambalam Low stuck 1,347 -> 3 vehicle-s (11 -> 1 at once), start High 4 -> 0; Mambalam
  High still 796: nose-to-nose gridlock in the junction with queues behind both (no room to back) -> added the squeeze (the
  yielding one edges past on its left for 4 s, G-1281). Merge stays ~370: the audit's merge place finds no footpath and stands
  the player in the lane; people are never driven round (`PASSABLE_MIN`), so that queue is the rule, not a jam (left as is).
  Final after-runs and `unit/test_traffic_flow` (new) running.
- 17:30: screenshots (`tests/tools/blast_shots.gd`, Compatibility renderer, 915x412, heavy slot; in the session scratchpad, not the repo):
  High, Low and High at "night", nine stages each. Looked at: the first pass's fire and fireball went pale white against the bright yard
  sky (plain additive), and debris landed up to about 15 m away, next to the player. Fixed: `fire_glow.gdshader` is now premultiplied
  alpha (the flames cover what is behind them and add glow on top), the flames are bigger (quad 1.1x1.6, growing by up to 120 %), and
  debris is thrown 3-8 m. Second pass: orange flames with black smoke from the bonnet, growing before the blast; a bright fireball with
  dark and paint-coloured chunks, the ground ring and the scorch; then a black column thinning to grey, the scorch and debris on the road.
  Low has fewer sprites and chunks and still reads. Weak: the 0.2 s flash hardly shows in a still; at "night" only the lights were dimmed
  (the yard's sky stays bright) and the fire light barely lights the ground in Compatibility; not seen in the real city or on a phone.
  Cost: the frame's draw calls in the yard were 153 before, 155 burning (+2: the flame and smoke pools) and 123-128 after the blast (the
  car's own draws gone; at most +3 for the blast's pools).
- **17:20:** `unit/test_traffic_flow` (new) passes: 0 stuck vehicle-s at the start, the merge and Mambalam; run with the G-1280/G-1281
  rules off (scratch runner) it fails at Mambalam (191 vehicle-s, 4 at once), so it catches the jam. `unit/test_npc_keep_out` passes
  with every rule on (start 0 s, George Town 1 s, Mambalam 5 s). `test_ai_traffic` 16/16, `test_ai_population` 8/8. Final audits:
  start High 18:00 0 -> 7 vehicle-s (1 at once; police cars in, a car briefly behind the one pulling up), start Low 416 -> 0,
  Mambalam Low with the audit's police 1,379 -> 810: what is left is the queue behind the audit's roadblock (a police car across
  the road 25 m behind the player), which is a roadblock doing its job, not a jam.
- 18:10: re-run after the look fixes: `test_explosion_fx` 5/5, `test_crash_effects` 7/7. Regression runs (light slot) all passed:
  `test_combat_play` 15/15, `test_respawn_flow` 4/4, `test_street_reactions` 10/10, `test_police_wiring` 10/10, `test_police_crew` 5/5,
  `scene/test_driving` 12/12, `test_sound_system` 13/13; no SCRIPT ERROR in any log.
  `sync_from_threejs.py --check` reports 2 files that are not this work's: `assets/people/legacy/people.json` and `assets/fonts/OFL.txt`.
  **Not done:** the full `./run_tests.sh` (it does not finish in one process on this PC), CI (nothing pushed, by instruction), any phone or
  Mobile-renderer measurement, the real city (the blast was tested in the yard and on the flat fight ground only).
  Still open:
  - crews of traffic cars vanish at ignition (`CityLife.taken`) instead of bailing out;
  - a burning player's seat damage (`DRIVER_BURN`) still goes only to `RiderLink.health`;
  - an exploded `Vehicle` node is hidden, not freed (G-1322);
  - burning props: none exist in the code, so none were added.
- 17:40 (perf agent): **phone, Vulkan, Low, probe-5 APK (17:25):** game speed x1.00-1.02 at 23-26 fps (frame 38-43 ms), GPU-bound at 36 ms GPU, 150-160 draws, 200-226k primitives, shadow pass 13 draws / 4-27k. D1 A/B: 60 Hz = frame 48-72 ms, scripts 34.5-52.6 ms, speed x0.78-0.93; 30 Hz = frame 38-43, scripts 22-27, x1.01. CPU per system (scripts ms saved, base 26.6): MissionsLayer 12.7, CityWorld 11.0 (Chunks 3.6), CityLife 8.7, Player 5.4, CombatWiring 3.5, TrafficDamage 2.1, GunFx 2.0, StreetDressing 2.0. New in the tree since: G-1266 30 Hz physics on Low/Medium ("physics_hz") with per-second tyre grip and brakes (`RaycastVehicle.side_damping`, `step_share`; exactly as before at 60 Hz), G-1267 figure animation budget (`PersonView.anim_*`, preset keys), tests `unit/test_physics_rate.gd`, `scene/test_handling_at_30hz.gd` (found the brake bug: stop 9.3 → 17.2 m at 30 Hz before `step_share`). The probe-5 APK on the phone still has the brake bug: ship the next APK.
- **17:43:** Mambalam High with the audit's police 894 -> 801: again only the queue behind the audit's roadblock. Weak, seen in the
  after-runs: once traffic flows at Mambalam the vehicle-in-building seconds rise (no police, Low: 13.6 -> 26.1 of ~5,000 vehicle-s;
  a bus on >= 5.5 m roads still swings its tail over corner plots, and cars' tails on sharp turns): long-vehicle off-tracking at
  corners is not modelled (the carrot steering cuts the inside of a turn). `python3 tools/sync_from_threejs.py --check`: the same 2
  files as before (`people.json`, `OFL.txt`), not touched here. Waiting for: merge/George Town/03:00 after-runs, the other AI unit
  tests one by one, `scene/test_street_reactions`.

**7 Dec 2026 21:30: the current handoff is `docs/handoff_next_session.md`.**

## Combat play-test fixes: carjack duel, hitting people, draw/holster, aim assist, Mixamo gun clips (G-1340…G-1344), 7 Dec 2026, uncommitted
- **Owns:** `src/ai/carjack_fight.gd`, the duel parts of `src/app/city_life/carjacking.gd`, the draw/holster and duel sections of
  `src/app/combat_wiring/combat_wiring.gd` (`_draw_next`, `_latch_duel`, `_duel_hit_fx`, the carjacking wiring in `prepare`), `arms_wiring.gd`,
  `gun_play.gd`, `Arsenal.bat_drawn`, `GunAim.pick_civilian`, `FollowCamera.AIM_LOOK_SCALE`, `TouchControls.set_carjack_fight`, the pistol
  upper-body layer in `HumanFigure`, `CombatFigure._holds_by_clip`, `AimPose.apply(clip_hold)`, `Knockdown.use_fall_clip`, the duel clips in
  `PersonView`, `ActionClips` additions, `tools/blender/bake_mixamo_combat.py` (`MIXAMO_EXTRA_DIR`) and `convert_fbx.py` (folder argument),
  `tests/tools/fight_probe*.gd`, `tests/scene/test_carjack_duel_main.gd`. Not touched: hospital files, sound files, locomotion clips.
- Carjack duel root cause and fix: G-1341 (nothing wired the duel's KICK/BLOCK/DODGE or its touch controls; half the HIT taps were lost
  between the AI's steps). Auto-defence: G-1343. Measured on the rules: no input 18.7-32.4 s per duel; tapping 4.8-15.5 s.
- Draw/holster: G-1340 (the weapon button cycles hands free -> guns -> bat -> hands free; FIRE only with a gun out). Scene tests that fire
  now draw first (`ArmsWiring.take_out`), and `test_combat_play` checks DRAW/HOLSTER labels instead of the bat being in hand at pickup.
- Hitting people (item 2): G-1345. The probe (`godot --headless --path . --script res://tests/tools/fight_probe.gd -- [--only=civilians|gun|carjack]`,
  a fresh APPDATA, heavy slot, about 4 min) prints every blow: walkers flinch, fall on the 2nd blow and die on the next; shots now reach
  adults up to 45 m. In the same run the duel started with the touch buttons shown, the fighters 1.30 m apart, the player's fighter blocking
  and throwing on its own with no input, and 10 taps won it in 7.3 s.
- The bag carry: G-1346. Tests changed on purpose (behaviour changed): `test_knockdown` push waits `Knockdown.LONGEST_FALL` and
  checks snaps on the head, hips and feet; `test_movement` big blow accepts `hit_big`, its get-up waits `getup_ease()`;
  `test_gun_play`/`test_combat_play`/`test_combat_main` draw the gun first. `test_gun_hold` checks the pistol once its draw clip is over and accepts the
  Mixamo idle's low ready (barrel 16 degrees below level; the procedural hold needed 17.5 or more); `test_gun_play` adds the aim-snap test.
- Not this work's failures (7 Dec, measured): `test_movement.test_standing_blows_and_hits_keep_the_feet_still` and
  `test_combat_visuals` "arms back where they were" / "jab at shoulder height": the player's new Mixamo idle (G-1370) moves the
  feet by itself, 0.048 / 0.018 / 0.073 / 0.049 m over four 1 s windows with NO blow, exactly the numbers the test reports with
  blows. `test_i18n` / `test_i18n_layout` rc=127: Godot exits silently right after the pause menu loads its fonts (Noto Tamil,
  Barlow), before the first assertion, in a single-test run too (`--filter=test_pause_menu_and_title`); `PauseMenu` and the fonts
  are untouched by this work.
- Aim assist: G-1342. Mixamo clips: G-1344 (rebake: `blender -b --python tools/blender/mixamo_raw/convert_fbx.py -- <folder>`, then
  `MIXAMO_EXTRA_DIR=<folder> blender -b --python tools/blender/bake_mixamo_combat.py`; raws stay outside the repository).

## Built hospital and safe wake spots (G-1350, G-1351), 7 Dec 2026, uncommitted
- **Owns:** `src/game_world/hospitals/`, `src/game_engine/hospital/`, `src/app/combat_wiring/{wake_spot,respawn_flow,respawn_places}.gd`
  (one line in `combat_wiring._hospital`), the hospital filters in `chunk_builder.gd` and `city_world.gd`,
  `assets/buildings/hospital/`, `tools/blender/buildings/hospital.py`, `tools/places/plan_hospitals.gd`,
  `tests/unit/test_wake_spot.gd`, `test_hospital_sites.gd`, `tests/scene/test_hospital_layer.gd`, `tests/tools/hospital_shots*.gd`.
- Rebuild: `plan_hospitals.gd` (sites), then Blender `hospital.py -- <folder with the three Poly Haven 1k glTFs>` (see
  `assets/LICENSES.md`).

## Collision: props that had no collider, the body in walls (G-1450, G-1451), 7-8 Dec 2026 (uncommitted, on `feat/godot-chennai`)
- **Tool:** `tests/tools/collision_audit.gd`. Modes:
  - `--mode=city`: every drawn face against the colliders, per kind; the pack fit; collider counts.
  - `--mode=body`: the skin against the cylinder and walls.
  - `--mode=kits`: place kits and parked vehicles.
  - `--before` switches the fixes off.
  - Helpers: `tests/support/collision_coverage.gd` and `tests/support/skin_points.gd`.
- **Props (G-1450):** behind `Kit.prop_colliders`; `--no-prop-colliders` turns it off.
  - New colliders: bus stop poles and waste baskets that give way, benches, km stones, tree guards, median railings, the
    shelter's screens, bench and bin, mast shafts, and the lamp poles' foot blocks.
  - The street dressing gets its own `DressingSolids`, near the focus only: cones, bins, drums and rails give way; benches stop.
  - Tests: `test_street_solids.gd` (fails with the flag off) and `test_prop_hits.gd`.
- **Body (G-1451):** `PlayerController._hold_off_walls`, sliding along walls only; `--no-keep-clear` turns it off.
  - Test: `test_body_clear_of_walls.gd`.
  - Straight-in contact is unchanged on purpose: tests need the body to reach walls.
- **Measured, not fixed:** see `suggestions/2026-12-07-godot-collision-gaps-left.md`.
  - Pack buildings sit 0.3 m or more inside their outline colliders, which act as invisible walls.
  - The place kits are 7-89% open.
  - Palm trunks are 57% shrunk.
  - The gait's stopping pose goes 0.11-0.2 m into a wall straight on.
- **Seen in passing (other areas):** while these tests ran, `tests/scene/test_combat_visuals.gd:361` did not parse, and
  `PersonView.stride_length` did not parse at one point. Both are other agents' in-progress work.
  - `test_movement` failures are the same with and without G-1451.
  - `test_city_streaming::test_main_thread_budget_under_cpu_load` failed with and without G-1450 on this loaded PC.
  - 8 Dec, with the tree as it stood: the full `./run_tests.sh` dies silently (exit 127, no Results line) in
    `unit/test_i18n.gd::test_pause_menu_and_title_follow_the_language`. It does the same when `test_i18n` runs alone, so
    every test file after it never runs in a full run.
  - `unit/test_boot_pack.gd` fails 3 tests, so the packed boot data is stale against the data
    (`tools/boot_pack/boot_pack_build.gd`).
  - `unit/test_driver_view.gd` fails 2 tests.
  - `test_walk_bridges_and_stairs::test_walkers_on_footbridges_and_flyovers_stand_on_the_colliders`: Egmore FOB, 184
    samples at "a hole in the deck of steps 6041357520". The limit is 60. The count is the same 184 with
    `--no-prop-colliders --no-keep-clear`, so it is the deck data, not G-1450 or G-1451.
  - Many game-loading scene tests segfault in the headless run. In 17 of them the segfault comes at quit, after "TESTS
    PASSED". `PeoplePool` cannot `make` because `PersonView` does not compile.
- Verified: filtered test files and a Compatibility-renderer run of `main.tscn` (knock-out, WAKE UP, both sites). Not run: the full
  suite, a phone, the Forward renderer, the NEW GAME start check in the game. No hospital is built farther than 3 km from the two.

## Test and phone play-test fixes, branch `feat/godot-chennai`, 8 Dec 2026
**Done.** G-1380 to G-1386 (burning traffic, three Mixamo clips, seat sink, wanted pacing, chase
ends on the title, FIRE taps, Egmore footbridge stairs); the wake-up message names the hospital; the
pause menu's stack overflow in both-language mode (`MenuPlate._layout` changed the font size from the
height it was changing); a save load where Main is not the current scene (tests, tools) plays instead
of calling `reload_current_scene`; the police siren no longer needs the car's model.

**Weak.** Process teardown (exit 139) not reproduced or fixed: `BackgroundTask` tasks are never joined
at quit. Combat idle-step budget: see the latest `test_combat_main` run, not compared on a quiet
machine. The gun fixes are tested headless with injected touches, not on a phone. The engine sound is
not gated on the title when the player left the game seated in a vehicle.

## Phone performance and loading: packed start data checked, MissionsLayer throttle (G-1480 to G-1484), 8 Dec 2026, uncommitted
Nothing here is verified on the phone. All numbers are from the PC.
- Packed start data (G-1480): built, `test_boot_pack` 6/6 (packed == computed for all tiles), in the APK (306.5 MB). On the
  PC it cuts the start tile fusion from 7.1 s to 12 ms, the 9 start tiles' roads from about 13 s to 2.2 s and the building
  pack from 2.8 s to 0.5 s. Rebuild with `tools/boot_pack/boot_pack_build.gd` after road, fusion or building pack changes.
- The phone build of 8 Dec still showed the title at about 70 s on a first start (step 3/5, building the streets, about
  50 s) and about 26 FPS on the title, GPU-bound. Next for load time: time each part of step 3 on the phone (`[boot]` and
  `[load]` lines), then pack or defer the start layout, the clearway and the first chunk (about 6 s on the PC).
- Early PLAY: a failed loading step no longer leaves PLAY waiting under the failure screen (G-1483).
- MissionsLayer (G-1484): on Low its text, rings and prompts are rebuilt every 0.25 s or after 3 m; marker, distance, arrow
  and minimap every update. Not measured end to end (the A/B runs were stopped by low memory).
- `test_boot_early_play`, `test_boot_background`, `test_chunk_levels` and `test_missions_layer` pass (the first three exit
  139 at teardown after "0 failed", the known crash on exit).
- Picture behind the title on Low (PC): the quick first level shows plain boxes on a pale sand ground with no road drawn,
  and the haze washes out the right half with the wordmark on it. That is the likely "white roads" the owner saw. Not fixed.
- Not done: a full-game frame profile (the tool, `frame_profile.gd`, was written but never ran to the end and is not in the
  tree), CityWorld and CityLife per-frame work, the GPU side.

## Carjack on the clip, doors that open (G-1460, G-1461), `feat/godot-chennai`, 8 Dec 2026, uncommitted
**Done.** Taking an occupied car, auto or two-wheeler now plays: walk to the door, the door swings open, the player's
hands close on the driver's wrist and upper arm, he is dragged out on the Mixamo "pulled from seat" clip and thrown down
on the road, the player climbs in while he lies there, the door shuts, drive; the driver gets up and runs (half of the
runners first say "take it" with hands up), fights (the duel of G-1341) or chases the car, with a caption
(`jack.say.*`, Tamil needs native review). Witnesses and the police follow G-720 as before.

**Why the owner saw no door (9:19 phone build).** About three carjacks in four could not show one: two-wheelers (32% of
traffic) and autos (18%) have none, and 11 of the owner's car models have no door leaf (about 44% of the cars). Those cars
are now taken as the nearest look with a door, in their paint (`Carjacking.DOOR_LOOKS`). The game camera kept the on-foot
heading, so from the kerb side the car hid the door: it now swings to the door side during the pull
(`DrivingWiring._carjack_view`). The clip is retargeted per person and was probably not ready within 1 s on the phone, so
the old beat ran: drivers are now warmed in the background from 6 s and the grab waits up to 2.5 s.

**Check it.** `tests/tools/carjack_shots.gd` renders takes from `main.tscn` at 915x412 (heavy slot, about 8 min for five):
frames in `D:/tmp-build/carjack-shots/run2/` (taxi, SUV, auto, cruiser) and `run1/` (hatchback, hatch_a swapped,
plead, fight, chase, parked). `tests/tools/door_probe.gd` lists which looks have a door that moves.
Tests: `unit/test_carjack_pull.gd` (new), `scene/test_city_life.gd` (new door-angle test, new auto test).

**Next / weak.** Not checked on the phone. Lorries (truck_a/b) and buses have no door that opens (bus drivers keep the
old beat). The door-look swap changes a car's shape when it is taken; the real fix is door leaves cut from those 9 GLBs.
The player does not step back with the drag. A thrown rider's hips lie 7 cm over the road (cars 12-15 cm). Parked
theft has no lock, window or alarm beat. Voices are the wordless recordings plus captions.

## Rugged street fights: hard cases, blunt props, tells, cash (G-1600 to G-1603), `feat/godot-chennai`, 8 Dec 2026, uncommitted
**What is in.**
- **Props** (`FightProps`): ten blunt street props as melee weapons, each with a code-built model, a hold, a
  synthesised hit sound (`PropSounds`) and its own feel. The pan and stool floor, the broom and banana stem sweep, some
  break, the chappal is thrown. The broken bottle is retired: nothing sharp.
- **Hard cases** (`StreetToughs`, rules in `Combat`): they square up first, guard light blows, surround (two attack,
  the rest take places round), are knocked out rather than killed by blows, give up and run.
- **Trouble** (`StreetBrawls`, a node under CombatWiring): bumping a short-tempered man, or rowdies now and then.
  Props lie at hand, tell chevrons show over wind-ups, cash bundles are picked up, and looting is reported when seen.
- **Gangs:** a crew's unarmed member now carries a gang prop and every unarmed member is a gang hard case.

**Files.**
- New: src/combat/fight_props.gd, src/combat/street_toughs.gd, src/audio/prop_sounds.gd,
  src/app/combat_wiring/street_brawls.gd, tests/unit/rules/test_street_fights.gd, tests/tools/brawl_shots(.gd,
  _run.gd).
- Small edits: combat.gd, melee.gd, melee_feel.gd, strikes.gd, weapons.gd, arsenal.gd, npc_rules.gd, wanted.gd
  (looting), weapon_models.gd, aim_pose.gd, civilian_defenders.gd, street_reactions.gd (`lend_walker`),
  dropped_weapons.gd (`may_take`, `wait`), arms_wiring.gd (props in the DRAW list, `prop_dropped`, gang profile),
  fighters.gd (holding a prop), combat_wiring.gd (hooks), both i18n CSVs (`prop.*`, `brawl.*`, Tamil needs native
  review).
- The class is `FightProps`, not `StreetProps`: that name is the street dressing's (src/game_world/city/street_props.gd).

**Check it.** `./run_tests.sh --filter=test_street_fights`; screenshots with `tests/tools/brawl_shots.gd` (heavy slot).

## Police helicopter, police bikes, a flyable helicopter (G-1500 to G-1503), `feat/godot-chennai`, 8 Dec 2026, uncommitted
Owner's request of 8 Dec, in order. Decisions in `docs/technical-decisions.md` G-1500 to G-1503.
- **Police helicopter at five stars** (G-1500): rules `src/combat/police_air.gd`; drawn, lit and heard by
  `src/app/combat_wiring/police_air_wiring.gd`; both extras wired by `police_extras.gd` (made and stepped by `CombatWiring`,
  gone on `PoliceWiring.stood_down`). Sound `heli.rotor` (CC0, `tools/audio/add_heli_sfx.py`).
- **Police bikes from three stars** (G-1501): rules `src/combat/police_bikes.gd`, play `police_bikes_wiring.gd`.
- **Flyable helicopter** (G-1502): `src/vehicles/aircraft/` (`heli_model.gd`, `heli_flight.gd`, `player_heli.gd`),
  `src/app/flight_wiring/` (`flight_wiring.gd`: `FlightWiring.add(main)` is the one line in `main.gd`; `pad_finder.gd`,
  `pad_marker.gd`), `src/ui/flight_controls/`. `driving.gd` has a small held mode (`hold_for`, `release_hold`,
  `hold_target`; `cancel_boarding` ejects the pilot first).
- **Aeroplane**: not built; what it needs is in `suggestions/2026-12-08-godot-aeroplane-runway.md` (G-1503).
- Tests: `tests/unit/test_police_air.gd`, `test_police_bikes.gd`, `test_heli_flight.gd`; `tests/scene/test_police_extras.gd`,
  `test_player_heli.gd`, `test_flight_controls_layout.gd`. Shots and costs: `tests/tools/flight_shots.gd` (needs a display).
- i18n: `act.fly`, `flight.*`, `police_heli.*` in both CSVs (Tamil needs native review). Not `heli.*`: the i18n test
  would then read the sound id `heli.rotor` as a missing key.
- Tests added: `tests/scene/test_pad_finder.gd` (the pad's place and its scene point) and
  `tests/scene/test_flight_wiring.gd` (FLY offered, board, fly, no GET OUT in the air, land, out by the door, a teleport
  or the title puts it back on its pad), on the vehicle yard.

**Check it.** `./run_tests.sh --filter=test_police_air` (and `test_police_bikes`, `test_heli_flight`,
`test_police_extras`, `test_player_heli`, `test_pad_finder`, `test_flight_wiring`, `test_flight_controls_layout`);
pictures and costs with `tests/tools/flight_shots.gd` (heavy slot, a display, about 4 minutes; `--only=ui` stops after
the landing).

**Measured (desktop PC only, Windows, 915x412, Low held, the real city at the start; frame times are capped near 33 ms
here so only draw calls and primitives mean anything; 240 frames each).** On foot at the start 288-293 draws,
212-222k primitives; by the parked helicopter 289, 194k; hovering at 65 m 212, 174k; at 144 km/h 203, 202k; at the
ceiling 202, 249k; five stars with the police helicopter 315-328, 208-210k; three stars with one bike 316-318,
199-216k. Main-thread step at most: flying 1.1 ms, police helicopter 2.3 ms, bikes 4-5 ms (one dispatch 0.8-1.8 ms);
video memory 519-538 MB.
**Closed out (later on 8 Dec):** soft searchlight shaders (the cone read as a solid wedge at night); a bike start now
needs a short way by road (bikes were riding off down one-way streets and never seen; G-1501). Per-file runs, 0 failed:
the eight files above, police wiring, crew, reinforcements, stations, wanted, combat play, combat main, gun play,
respawn flow, title wiring (the last two game-loading ones end in the known exit-139 teardown crash), i18n, desktop
quality frozen. Not run: the whole suite in one process. `flight_shots.gd -- --only=police` takes just the police shots.

**Weak / not done.**
- Nothing was measured or played on the phone. The flying cost is draw calls and primitives on the desktop only.
- The police on the ground still shoot a flying player: the combat rules are 2D and do not know the height. The police
  helicopter's own rules do use the height (its line of sight is a 3D ray).
- The pad is found at run time by `PadFinder` (no helipad in OSM near the start); on the current start it is 32 m away
  on open ground by Anna Nagar 2nd Avenue. A first build parked it 60 m up (world z read as the height): fixed, and
  `test_pad_finder` checks it.
- The helicopter collision boxes are copied into `PlayerHeli.BOXES` because the export leaves `assets/aircraft/*.json`
  out of the APK; `test_player_heli` checks they still match the manifest.
- The police bike is the traffic `cruiser_bike` in its own olive paint with a small flasher mast, not a police model; the police
  helicopter is the same model in police blue (no markings).
- The rotor loop was chosen from spectrograms and lengths, not listened to by a person.
- A bike's step can cost 1-3 ms when its `Pursuer` replans (nearest-node scans and A*, the same code and cost as a police
  car's); choosing a spawn now scans at most about 300 graph nodes (it was every node: about 7 ms).
- Flying at 144 km/h, chunks stream in at the edge of the haze: the worst frame went to 476 ms in one run and 81 ms in the
  next (streaming, not the helicopter); not traced further.
- Tamil strings need native review.

## Open shops, keepers, buying and petrol (G-1700, G-1710, G-1711), `feat/godot-chennai`, 8 Dec 2026, uncommitted
**Built.** Ground-floor shop bays open into real rooms with goods, a keeper behind the counter and a touch panel to buy;
cars, autos and two-wheelers burn petrol, run dry and are filled at petrol bunks placed from the map's fuel stations.
- City: `src/game_engine/city/shop_fronts/open_fronts.gd` (which bays open, the room), small hooks in
  `building_meshes.gd` (`_open_bay`) and `chunk_builder.gd` (`Build.shop_spots`). New board 48 CARROM CLUB.
- Data: `data/shops/shops.json` (20 kinds, about 70 items, adult keepers), `start_shops.json` and `petrol_bunks.json`
  written by `tools/shops/bake_shops.gd` (headless, light slot, about 4 min).
- Layer and UI: `src/app/shops_layer/` (ShopsLayer, ShopsWiring, ShopModels, ShopInstances),
  `src/app/fuel_wiring/`, `src/ui/shop_panel/`, `src/ui/fuel_gauge/`, rules in `src/places/shops/` and
  `src/vehicles/fuel/`. Hooked in `main.gd` after the places layer (`ShopsWiring.add`).
- Assets: `assets/shops/` (kit, 19 goods sets, petrol bunk, jerrycan, one 2048 atlas; `shops_manifest.json` lists the
  Poly Haven CC0 sources). Built in Blender by script outside the repo.
- Tests: `unit/test_shops.gd`, `unit/test_fuel_wiring.gd`, `scene/test_shops_layer.gd`, `scene/test_shop_panel_layout.gd`.
  Pictures: `tests/tools/shops_shot.gd` (needs a display, heavy slot).

**Weak / not done.** Pushing has no animation (the vehicle just creeps). Tanks are not saved across sessions. Shops do
not close at night (the back-wall picture is lit by the chunk's own rule). The repair shop does not repair vehicles,
mobile-shop items only go in the bag. The carrom-club board (cell 48) was painted into `kit.png`/`kit_glow.png` with
`tools/bake_city_textures.gd --only=signs --ids=48` (only that cell changes). The shop atlas imports VRAM-compressed with
mipmaps; its 4 px padding means the smallest mips bleed between cells (far goods use the far mesh, so little shows). Tamil strings need native review.
Not measured on the phone.

**Measured (desktop PC only; `brawl_shots.gd`, 300 physics frames each, the start street at 17:49).** Combat step
median and p95:
- idle: 425 and 814 µs
- two plain fighters: 560 and 980 µs
- three hard cases squaring up: 566 and 1059 µs
- three hard cases fighting: 722 and 1155 µs; one 28 ms spike, probably the first build of a prop's mesh or a figure's
  clips, not traced

`StreetBrawls.draw` costs 27 to 58 µs a frame. Nothing was measured on the phone. On the phone presets the cap is two
trouble-makers (plus the two defenders' cap), so a street fight there is at most two hard cases. The phone gate (about
26 FPS against 30) is not known to be met with them.

**Weak / not done.**
- Not played on the phone; nobody has listened to the synthesised prop sounds.
- Enemies swing every prop with the bat's strike clip; the player's prop swings use the bat clip too.
- The umbrella and tiffin are hard to make out at chase-camera distance.
- The tell chevron is a billboard over the head; it is the only new visual tell (the existing 0.4 s wind-up poses stay).
- The auto driver only throws his chappal when the player is 4 to 11 m off; inside that he fights hand to hand.
- Trouble from bumps and rowdies was exercised in the rules tests and by hand-built groups in the screenshot tool; the
  random trigger itself (`_between_steps`) has no scene test yet.
- `FightSafety.protected` keeps minors and the cast's adult college students out of combat, vehicle hits, blasts and
  driver seats (G-1604). Fare passengers (`FareFigures.RIDERS` has a college student) were not audited for harm paths.

## Night lamps, headlights and the night storm's sound (8 Dec 2026, G-1800 to G-1802, uncommitted)
- Files: `src/vehicles/lamps/vehicle_lights.gd`, `vehicle_beams.gdshader`, `street_lights.gd`, `street_glow.gdshader`,
  `road_lamps.gd`, `ground/walls.gdshader`, `city_environment.gd` (night bloom), `sound_profiles.gd`, `ambience.gd`.
- Tests: `tests/scene/test_vehicle_lights.gd`, `tests/unit/test_night_sound.gd`.
- Shots: `tests/tools/night_vehicle_shot.gd` (`--preset=low`, `--shots=…,lamp,lampfront`, `--focus=x,z --yaw=`;
  `--before` restores only the old halo, pool, streak and road knee, and hides the vehicle lamps).
- Verified on the desktop PC: `test_vehicle_lights` 5/5. It failed because the headless renderer ignores MultiMesh
  per-instance setters (only the whole `buffer` is kept); the lamps now upload one buffer a frame. Night shots on
  Compatibility (Low) and Mobile/Vulkan (Low and High): `vehicle_beams.gdshader` compiles on both, a car at a lamp is
  readable, headlight pools and tail lamps show. Beam shader and headlight added to `ShaderWarmup`.
- The owner's glare was not reproduced: with `--before` the same spots do not glare either (old tints, real light
  energy and night bloom are constants and are not restored).
- Seen in before and after alike, not from this work: black speckles and ragged panels on the white hatchback, dark
  mustard walls in the T. Nagar lane on Compatibility.
- Not checked on the phone: frame time, warm-up time, the look on its screen, and the sound by ear.

## Road joins, ends, lane paint, zebras, trees, barricades and boards (G-1900 to G-1905), 8 Dec 2026

Owner: junctions, joins, roundabouts and road ends were badly built all over the city; lanes must follow the rules;
zebras on every road; branches into the road (lighthouse); barricades at dead ends; boards at flyovers and areas.
Spec: `suggestions/2026-12-08-godot-road-guidelines-signs-trees.md`.

- **Audit first** (`tests/tools/road_audit.gd`, `tests/support/road_audit_probe.gd`): every tile, from the centre lines
  and the chunk ground meshes the game draws; `--rules=off` is the same build with the new rules off, so before and
  after are one code base. `--tiles=all|x_z,..|none`, `--trees=places|off`, `--worst=N`. Whole city before / after
  (numbers in G-1900, re-measured 8 Dec 20:10 after G-1906; a whole-city run takes 5 min): uncovered wedges 51,969
  nodes / 74,277 m² → 232 / 758 m²; zebras 22,618 → 3,198, inside a junction box 5,367 → 83 (OSM-mapped only); joins
  with no lane paint 665 → 378; open short ends 610 → 376; ring gaps 54 → 0; islands 0 → 75 of 80; trees over the
  carriageway below 5.5 m at 8 places 1,499 → 31; paint at ramp feet 11,240 → 3,641 m², edge lines across side
  streets 4,582 → 103 m².
- **Builder rules** (`RoadJoints`, `GroundMeshes.joints`, all in the chunk's one ground mesh): exact wedge fills at
  joins, junctions and chunk-edge bends; exact bend wedges replace the ribbon discs; short ends carried on; dead-end
  aprons; roundabout islands (kerbed lawn, bounded by every road through the ring); barricades on dead ends of streets
  6 m+ wide and 25 m+ long (main roads only with no road within 30 m). `GroundMeshes.joint_rules`/`paint_rules`,
  `RoadDetail.zebra_rules`, `TreePlan.clear_rules` switch them off for before/after tools only
  (`city_shot.gd --road-rules-off`).
- **Paint** goes on across joins of one road (`RoadJoints.continuation`) and stops clear of zebras; **zebras** only at
  junctions of two different main roads, stepped out of the box, stop line 1.5 m before; infrastructure zebra spots
  dropped on raised roads and (invented ones) on service lanes and in junction boxes (`CityLayout.zebra_allowed`).
- **Trees**: reach below each metre measured from the models (`TreeSpecies.measure_reach`); a tree whose foliage
  below 5.5 m would reach a carriageway loses its lean, moves back up to 3 m, is planted younger, becomes a rain tree
  or a palm (unnamed trees), or is left out.
- **Boards** (`SignagePlan._directions`, `_areas`): green direction boards 55 m before a flyover ramp's foot and before
  forks of two named main roads; blue area boards at the main junction nearest each district point. New key
  `signage.flyover` (Tamil needs native review).
- **Paint (G-1906, second session)**: ground paint keeps off a ramp's foot while the ramp is under 0.5 m (decks
  higher up do not stop it), a ramp's own low paint keeps off the ground roads, edge lines are broken across side
  streets' mouths (IRC 35), lines run from a ground road onto the ramp it becomes. The audit splits "paint in the box"
  by kind (`paint_in_box_main|ramp|mouth|mouth_edge`) and counts only ground-level paint.
- **Boot pack** rebuilt (roundabout flag); `BootPack.ROAD_FIELDS` 2 makes older road records stale. Rebuilt again at
  20:15 (identical bytes); `test_boot_pack` now also compares the roundabout flag.
- **Tests**: `unit/test_road_joints.gd` 11 (3 new for G-1906), `test_road_detail` 14, `test_lane_paint` 4,
  `test_signage` 8 (it failed on the new `signage.flyover` key: the key is now allowed like the bus-stop header, and its
  glyphs are checked), `test_boot_pack` 6. `test_crossings_stand_on_junction_arms` passed in every run today (the
  earlier failure was before its reach took the box step-out into account).
- **Cost** (`tests/tools/road_rules_cost.gd`, desktop, one thread, 8 cells, rounds 2-3): chunk build 5,169 ms off /
  5,278 ms on (+2 %, within the shared machine's noise); ground triangles 84,596 → 78,332 (fewer zebras outweigh the
  fills); no new draw call (screens: 71-106 draw calls before, fewer after). Layout build with the zebra filter: no
  difference above noise. On Low (`--preset=low`, after G-1906): chunk surfaces 65 / 65, near triangles 393,926 →
  375,485 (trees 84k → 51k, palms 13k → 31k, ground 39k → 36k), build 4,506 / 4,500 ms. No phone was connected: the
  phone's frame rate and load time were not measured.
- **Screens (8 Dec 20:11-20:27, Compatibility renderer, 1280x576, scratch `D:/tmp-build/roadfin/shots/`, not in the
  repo)**: `compare_join_padavattamman.png`, `compare_deadend_kutchery.png`, `compare_roundabout_2925_low.png`,
  `compare_junction_mmv_salai.png` (before = `city_shot.gd --road-rules-off`, changes ringed in red), plus
  `roundabout_1709_*.png` (rain-tree canopies over the junction, see weak). Draw calls in those frames were lower after
  at every place (65 → 52, 105 → 96, 150 → 121, 69 → 65, 52 → 37; fewer tree species per chunk), desktop GL only.

**Weak / not done.**
- 232 wedges remain (mostly chunk-edge nodes of rural 10 m roads where the arms differ in height or width), 237
  height steps (data ramp heights; worst 6.5 m at the airport departure ramps), 5,294 width notches at joins.
- 376 short ends stay open: the gap is beside the end, not ahead of it (only the three rays along the road are tried).
- 378 joins still lose their lines (a 6 m side road at the join counts as a junction; merges where a ramp lands
  beside a road whose estimated width overlaps it); dash phase can jump at a join. Paint left in boxes: 101 nodes /
  146 m² in boxes of two main roads (bent roads the audit's straight arms misjudge, paint under 1 m on ramps), 2,613 /
  3,641 m² at ramp feet (the part of a ramp between 0.5 and 1 m, and forks where the estimated widths overlap far out),
  and centre and lane lines across side streets (kept on purpose, G-910).
- Zebras at schools, hospitals, bus stops and station entrances are not added; AI pedestrians cross where the old
  rule spots were, not only at the painted zebras.
- The tree rule changes the look: many broadleaf trees near main roads become rain trees or palms; one lighthouse
  chunk's near triangles went up (more palms). The tree audit uses LOD 0 model vertices, not the real-plant models.
- Direction boards name only the flyover or the two fork roads (no destinations: OSM `destination` is not in the
  data); area boards are English-only where OSM has no Tamil name; both unit-tested and probed, seen in one shot only.
- Barricades have no animation of being knocked down (solid box collider only).
- Seen in the screens, not in the audit: footpath strips and kerbs that cross a carriageway where several ways meet
  (Basin Bridge Road at 7113, -2150); the rain trees the tree rule plants instead of lower trees cover whole junctions
  with canopy from above (1709, -8167); the roundabout at 2925, 5973 lost all its zebras (none of its arms is a second
  main road), so a ring with heavy foot traffic has no crossing.
  (The first two are fixed by G-1907 and G-1908, section below.)

## Kerbs and footpaths off other carriageways, junction trees (G-1907 to G-1909), 8 Dec 2026, uncommitted

Follow-up to the road section above: the two faults seen in its screens.
- **Kerbs and footpaths (G-1907)**: `GroundMeshes.build` cuts every yellow-black kerb, footpath slab and country kerb
  block out of any other road's ground-level carriageway (`Carriage.near`: segment rectangles, bend discs, wedge
  fills, ramp feet under 0.5 m, short ends carried on; `clear_runs`). Kerb and footpath runs now carry `road_id`.
  Medians are not cut (measured only). Flag `GroundMeshes.kerb_rules`; `road_audit.gd --kerb-rules=off`,
  `city_shot.gd --kerb-rules-off`.
- **Junction trees (G-1908)**: `TreePlan._clear_of_junctions`: a broadleaf crown that would reach a junction box (two
  or more wide roads) or a roundabout ring is planted younger, else becomes a coconut or palmyra palm; the G-1904
  fallback is now younger, palms, rain tree last (never at a junction). Flag `TreePlan.junction_rules`;
  `--junction-trees=off`, `--junction-trees-off`.
- **Audit** (`road_audit.gd`): new `--kerbs=1` measure (every chunk with a main road; `RoadAuditProbe.street_runs`,
  `run_over_carriageway`, `on_drawn_carriageway`), the tree section counts rain trees, young trees and crowns over a
  junction box or ring, and two places were added (`roundabout_1709`, `basin_bridge`). A whole-city run now takes
  about 13 min. `road_rules_cost.gd --new-only` measures G-1907/G-1908 alone. Numbers: G-1907, G-1908, G-1909.
- **Tests**: `unit/test_road_joints.gd` 15 (4 new: kerbs and footpaths off a crossing street and a lane beside,
  a ramp's low part, clipping round a wedge fill and a bend, junction trees).
- **Boot pack**: not rebuilt; its data (roads, fusion index, building meshes) did not change.
- **Screens** (scratch `D:/tmp-build/roadjoin2/shots/`, not in the repo; before = `--kerb-rules-off
  --junction-trees-off`): `compare_join_padavattamman.png`, `compare_roundabout_1709.png`, `compare_ramp_gnt_road.png`,
  `compare_footpath_399.png`.

**Weak / not done.**
- Divided roads mapped as two one-way ways with overlapping estimated widths now show no kerb or footpath between the
  carriageways: one wide asphalt with both roads' lane lines, which can lie on top of each other
  (`compare_ramp_gnt_road.png`). The real fix is narrower estimated widths or a median between such pairs: not done.
- The final whole-city audit (with the wedge fills) was stopped after 8 of 47 tiles when the PC ran out of memory; the
  G-1907 "after" numbers are from the run just before the fills were added (an upper bound). The cost runs were also
  before the fills; the fills reuse the chunk's joint pass, but that was not timed.
- The full test suite was stopped by the same memory shortage after 1,400 tests passed and none failed (it had reached
  `scene/test_boot_early_play`); the suites the change touches were run on their own (see the agent's report).
- The Basin Bridge screen still shows a short footpath end on the asphalt at the junction (a wedge fill of the
  neighbouring chunk, or one the fills fix: the final screens were not taken); 9 crowns at the ten places still reach a
  junction box (not examined); medians are not cut (28 runs, 117 m²).
- Many corner rain trees became coconut or palmyra palms (palms 1,967 → 2,101 at the ten places): busy junctions now
  have a coastal look; no young trees were chosen there. Phone frame rate and load time not measured (no phone).

## Realistic traffic signals (G-1440, G-1441), 4 Dec 2026
Branch `agent/godot-signals` (from `feat/godot-chennai`). The owner asked for "a realistic signal".
Signals, their timing and AI traffic stopping at red already worked (G-123, G-770); this adds what a
Chennai junction looks like:
- **Countdown box** under every head: red digits counting down the red, green digits the green, blank on
  amber (`SignalHeads.count_for`, `TrafficSignals.remaining`).
- **Lamp glow**: a soft disc on the lit lens, faint by day, strong at night (reads `city_night`).
- **Black-and-yellow pole bands** on the lower pole.
- **Main road gets the longer green**: 20 s main, 12 s side, 3 s amber, 1 s all-red (G-1440). AI traffic
  follows it unchanged (`must_stop` reads the same lights).
- Also fixed the compile error at `deck_meshes.gd:219` (untyped `for side`), which stopped `main.gd` loading.
- Tests: `test_signal_heads` 6/6, `test_ai_traffic` 17/17 (one new test each). `test_asset_licences`
  still fails only on the known Mixamo row. Full suite not run.
- Shots: `tests/tools/signals_shot.gd --models=kerb_sinowatcher --hours=12,21.5` (xvfb, gl_compatibility).
- Not done (next): flashing amber late at night (Chennai switches many signals to blinking amber after
  about 23:00), pedestrian heads (red/green man), mast arms on wide roads, a phone check of the 3 extra
  draw calls.
- **Merged 7 Dec 2026** into the 7 Dec game (branch `merge/godot-agent-branches`): the branch's G-940/G-941
  became **G-1440/G-1441** (G-940/G-941 already name the cheat phone). The three new shaders are drawn once
  behind the loading screen (`SignalHeads.warm_copies`, `ShaderWarmup`). Tests after the merge:
  `test_signal_heads` 7/7, `test_ai_traffic` 17/17, `test_perf_wiring::test_presets_apply_live` 1/1.
  Not measured on the phone (3 more draw calls near a junction).
  The longer main-road green left the bus that `test_city_life::test_no_take_over_for_a_bus_or_a_vehicle_in_use`
  walks beside standing at a red light, where `Carjacking` rightly swaps in a standing vehicle in reach; the
  test's driver-side speed check now walks beside a bus that is moving, and still fails on any swap while it
  moves (18/18 in the file after the change).


## The campaign: four acts and Cyclone Lifeline (G-1410), 4 Dec 2026, branch `agent/godot-aaa-missions`
Built the missions of `suggestions/2026-11-28-godot-aaa-missions-proposal.md` on the existing
missions layer. Decision G-1410 in `technical-decisions.md` (G-1410..G-1419 kept for this branch).

**Merged 7 Dec 2026** (branch `merge/godot-agent-branches`): the branch's G-910 became **G-1410** (G-910 is the
lane-paint decision). HEAD's weapon pickups file and the campaign both load in `GameContent.load_file`; the
campaign's `anchors_aaa.json` (74 KB, read only by tests) is parsed on first use, not while loading. Measured on the
desktop: `GameContent.load_file` 16.3 ms median, of which the campaign file is 5.2 ms (not measured on the phone).
Tests after the merge: `unit/rules/` 463/463 (with `test_campaign`), `test_i18n` (every case but
`test_pause_menu_and_title_follow_the_language`, which ends the run with no output, as on the commit before the merge).

**Done.**
- Twelve missions as data (`src/missions/content/missions_aaa.json`): Act I *4 AM at Koyambedu*,
  *First Day, First Show*, *The Rigged Meter*; Act II *Kasimedu Dawn*, *Beach-Tambaram Express*,
  *Mylapore Ther Thiruvizha*; Act III *Blackout on Anna Salai*, *Emergency Cab*, *The Bandh
  Betrayal*, *Cyclone Lifeline* (five phases: bike, auto with no map, train cab, ambulance over
  floods, on foot through the water); Act IV *GST Road Convoy*, *Dawn on the Thinnai* (three
  endings). Rebuild: `godot ... --script res://tools/rules/bake_missions_aaa.gd` then
  `python3 tools/rules/build_missions_aaa.py`.
- Every place, route and station baked from the real roads and railway (`anchors_aaa.json`: 28
  places, 11 routes up to 8.4 km, 4 stations); Kasimedu, Perambur and GST Road to Pallavaram come
  from the regional roads.
- Four new contacts and strands `act1`..`act4` in `world_missions.json`: Act I opens with the
  prologue, each act after the one before. Their letters are the minimap and map beacons, their
  first messages reach the phone. Mission markers use the existing beacon and minimap markers.
- New pure-logic fields: objectives switched on or off by an earlier choice (`ifFlag`,
  `unlessFlag`: the Bandh ambush follows The Rigged Meter's choice), the map blackout (`noGps`), the
  train cab (`enter` vehicle `cab`, type `cab_stop` with a precision in metres), and red signals as
  a goal (`no_red_light`, road red lights and signals passed at danger). Small hooks:
  `CabDrive.standing_at`/`spad_count`, `Railway.fill_cab_status`, `MissionsLayer.cab_status`.
- Saves: campaign missions use the extras' save fields (done list, medals, choice flags), so the save
  format stays 2. Five new goods names (jasmine crates, film reel, oxygen, canister, rations).
- Text: 209 rows in `en.csv` and `ta.csv` (Tamil marked needs native review), review table rebuilt;
  `content_keys` (Python and GDScript) read the new file.

**How tested.** New `tests/unit/rules/test_campaign.gd`, 17 tests: shape and order of the acts,
the choice-gated ambush both ways, the Rigged Meter tail run to its choice and the flag saved, the
cab stop (cab, station, 8.5 m fails, 7.5 m passes), red lights and signals at danger, the blackout
hiding the marker from `MissionsLayer.map_markers`, the canister's damage carried across phases, the
three endings, a mission finished with gold and reloaded from the save with its flag and the next
offer, the contact beacons on the minimap and the phone, every marker on a regional street or at
its station and outside buildings, vehicles parked where they are needed, fights outside peace
zones, no brands, every route on the roads it was baked from, every text in both languages.
Changed on purpose (Act I now opens with the prologue): 5 expectations in `test_mission_graph.gd`
and 4 in `test_mission_session.gd`. The v2 baker's output was re-baked and is byte-identical.
Before and after (`./run_tests.sh --filter=unit/`, Linux, Godot 4.7.2 headless): feat 972 tests,
6 failed; this branch 989 tests, the same 6 failed (`test_asset_licences` Mixamo, `test_clearway`
siding, `test_export_size` signal heads, `test_fusion` draw calls, `test_i18n` transit.json and
works.sign.*), none of them touched here. Scene: `test_missions*` 18/18 and `test_railway` 6/6 pass.

**What is weak.**
- Nothing was played in the real game or looked at on screen: the tests are rules and data. The
  cab objectives depend on a Tambaram train standing at Egmore (the player may wait a headway), and
  `standing_at` is only fed by the real railway, untested in a scene.
- The chase and tail quarries play the baked polylines (W7, as before); the GST chase is 8.4 km on a
  route baked partly over regional roads.
- Enemy spots are a ring round a kerb point (not checked against buildings); the convoy crew uses
  `health` 140 and two pistols, untuned.
- The epilogue's ending flags are saved but nothing reacts to them yet; the proposal's South Tamil
  Nadu side strands (section 3) were not built.
- Branch base: `feat/godot-chennai` is 37 commits behind `master`. Merging this branch into master
  conflicts only in docs: the appended sections of `handoff.md` and `technical-decisions.md` (keep
both) and `docs/tamil-review.md` (generated: rerun `python3 tools/i18n/review_table.py`).
  Nothing here needs the door or carjack work that is only on master. The feat branch did not
  compile one script (`deck_meshes.gd:219`, untyped loop variable); fixed here with `side: int`,
  the same one-line fix a sibling branch may also make.

## Monsoon flood, feature 1: stages and rising water (G-1430), 4 Dec 2026, branch agent/godot-flood
Built on `agent/godot-flood` from `feat/godot-chennai` (draft PR). The city floods with the rain in
five stages; the water rises and drains back; subways fill first. Decision G-1430 (block G-1430…G-1439
is the flood's).
- Code: `src/game_world/flood/` (`FloodCycle`, `FloodGround`), `src/game_engine/environment/flood_water.gd`
  and `.gdshader`, `src/app/flood_layer/flood_layer.gd`, wired by `_add_flood()` in `main.gd` (a pause-menu
  row "Flood"). Data: `assets/flood/flood_zones.json`. Text: `flood.*`, `set.flood` (Tamil needs review).
- Tests: `tests/unit/test_flood.gd` 7/7 (`./run_tests.sh --filter=test_flood`, 9 tests with the two
  older mission-flood ones, all pass). Seen in the running game (Compatibility renderer under xvfb,
  cloud, not a phone): water knee to waist deep at Arumbakkam at stage 4, chest-deep at Saidapet,
  the spawn (near Anna Nagar) stays dry until stage 5.
- Also fixed: `deck_meshes.gd:219` had an untyped loop variable that stopped every script compiling
  on `feat/godot-chennai` head (`for side: int in [1, 2]`).
- Pre-existing failures, not from this branch (same on `feat/godot-chennai` head): `test_i18n` (`transit.json`
  key, unused `works.sign.*`), `test_asset_licences::test_no_asset_cites_mixamo`. Pause-menu tests 19/19.
- Not run: the full suite. Next decision number: G-1431. Next feature (owner's order): vehicles and
  walking reacting to water depth (bikes stall, cars slow, walking slows), from `FloodLayer.depth_at`.

### Feature 2: vehicles and walking in the water (G-1431), same branch and PR 21
- Water slows vehicles by depth, floods engines past their depth (car 0.45 m, bus 0.9 m), bikes
  and autos can stall in knee water and crawl to dry ground; walking slows to 0.6, 0.3 and 0.15 at
  knee, waist and chest depth. Subways count: a car driven into a full one floods.
- Code: `src/vehicles/wading.gd` (new), `Driving.water_source` and the throttle share,
  `Vehicle.apply_road(feel, water_top, water_grip)`, `PlayerController.wade_scale`,
  `FloodLayer.attach` / `depth_at_scene` / `wade`, `FloodWater.in_subway`. Text: `flood.car.*`,
  `flood.wade.*`, `flood.water`.
- Tests: `test_flood` 12/12 (5 new); `test_driving` 16/16, `test_player` 14/14, `test_road_feel`
  4/4, `test_vehicle` 17/17 still pass. In the running game (xvfb, cloud): at Arumbakkam, stage 4
  (0.7 m) the player walks at 0.48 of speed and a hatchback floods and will not move; a motorbike
  in knee water (0.15 m) reached 15.6 m/s against 23.4 dry. The bus probe was blocked by where the
  script put the bus (it did not move when dry either), so bus wading was only tested in units.
- Next decision number: G-1432. Next feature: rescue and phone flood alerts.

### Feature 3: rescue and the phone's flood messages (G-1432), same branch and PR 21
- At stage 4 people in the low areas near the player call for help; a bus, ambulance or SUV stops
  beside them, takes them aboard and drops them at a relief camp on high ground for ₹250 each. The
  phone's MESSAGES tab shows "Flood control" messages for each rising stage and each call.
- Code: `src/missions/flood_rescue.gd` (new), `FloodLayer` (rescue, beacon, inbox),
  `FloodGround.areas`, `MissionsLayer.extra_*` sources, wiring in `main.gd` `_add_flood`. Text:
  `flood.sos.*`, `flood.rescue.*`, `flood.phone.from`.
- Tests: `test_flood` 17/17 (3 new); `missions_layer` 7/7. In the running game (xvfb, cloud), at
  stage 4 near Arumbakkam: one call (2 people) and 8 camps opened, the marker was placed, two phone
  messages arrived; an ambulance stopped at the call took both aboard, and at the nearest camp both
  were saved and the money went from ₹0 to ₹500. The marker itself did not show in the screenshot
  (taken behind buildings), so how it looks was not checked.
- `test_menu_touch::test_every_menu_row_takes_a_finger_tap_at_phone_scale` fails on the pause list
  drag (0 px); it fails the same with the Flood row taken out, so it is not from this branch.
- Next decision number: G-1433. Next feature: damaged roads after the flood (November, December).

### Feature 4: damaged roads after the flood (G-1433), same branch and PR 21
- After a flood drains, the roads in the places that stood in water are full of potholes and mud
  for about 6 game days in November and December (2 outside the season). Cars and bikes on them
  are slower, slip more and shake. A phone message says how long repairs take.
- Code: `src/game_world/flood/monsoon_calendar.gd`, `road_damage.gd` (new),
  `src/game_engine/environment/road_damage_view.gd` + `road_damage.gdshader` (new), `FloodLayer`
  (calendar, damage, view, ground feel). Text: `flood.roads.title`, `flood.roads.detail`.
- Tests: `test_flood` 21/21 (4 new); `test_driving` 16/16 and `test_road_feel` 4/4 still pass. In
  the running game (xvfb, cloud): a stage 4 flood drained near Arumbakkam gave damage 0.3 at the
  player, 245 marks drawn, top speed 0.87, grip 0.94, and a phone message.
- This finishes the flood. Gaps: AI traffic and walkers ignore water and damage, no boats, no
  rescue marker on the minimap, no flood line on walls, no road crews, nothing saved.
- Next decision number: G-1434.

## The Kaipesi phone, part 1 (G-1450), 4 Dec 2026, branch `agent/godot-phone`
- Built on `agent/godot-flood` (PR 21, not merged yet), so the PR targets that branch.
- The phone now stays off screen and slides in from the right when a contact has new work (ON MY
  WAY sets a route to them on the minimap, LATER leaves it in MESSAGES) or when the flood sends an
  alert (OK, or MESSAGES opens the phone's messages). It never pauses the game and slides away by
  itself after 12 s. Other systems post to it with `MissionsLayer.notify(...)` (see G-1450).
- Code: `src/missions/phone_notices.gd`, `src/ui/phone/phone_popup.gd` (new); `MissionsLayer`
  (notices, popup, `notify`, `route_to`), `MissionSession.read_ids`, `FloodLayer.notify`, one hook in
  `main.gd` `_add_flood`. Text: 7 `phone.*` keys.
- Tests: new `test_phone_notices` 4/4 and `test_phone_popup` 4/4; `test_flood` 21/21,
  `test_missions*` 18/18, `test_mission_session` 12/12 still pass (Godot 4.7.2 headless, cloud).
  `test_i18n` has 2 failures that are not from this branch (`transit.json` key, unused
  `works.sign.*` keys). Not seen in the running game or a screenshot yet.
- Part 2, incoming calls (G-1451): a strand's first job rings as a call (ANSWER / DECLINE, then what
  they say with ON MY WAY / HANG UP); unanswered after 15 s or declined is a missed call (toast);
  nobody calls while you have 2+ police stars. Tests: `test_phone_notices` 5/5, `test_phone_popup`
  6/6, `test_missions*` 18/18.
- Part 3, cheat dial pad (G-1452): P, or CHEATS on the pause menu, slides in a dial pad; 7 codes
  (2580 run fast, 7777 no damage, 5050 moon jump, 0000 no stars, 1100 full health, 4321 rain, 1234
  ₹5,000). Tests: `test_cheats` 2/2, `test_phone_popup` 7/7, `test_combat*` 37/37, `test_player*`
  14/14, `test_pause*` 4/4 still pass. `test_menu_touch` (pause drag, 0 px) and `test_i18n`
  (transit.json key, works.sign.*) fail as before this branch.
- Part 4, home screen (G-1453): HOME on the phone shows money, clock and weather, and apps for
  MESSAGES, MISSIONS, CHECKLIST, MAP, VELAI · JOBS, JOURNAL and CHEATS. `test_phone_popup` 8/8.
- The phone is done as far as the game's systems reach. Not built (no system behind them yet):
  camera, radio, news, weather screen, garage delivery, sending money home; also the Rocket Vandi
  cheat. None of the phone has been seen in the running game or a screenshot yet: do that first.
- Next decision number: G-1454.
- **Merged 7 Dec 2026** (branch `merge/godot-agent-branches`, with the flood branch inside it): the flood's
  G-930…G-934 became **G-1430…G-1434** and the phone's G-950…G-954 **G-1450…G-1454** (those numbers name
  the signage and close-combat decisions). One phone, not two: the game's cheat dialer (G-940/G-941) stays
  the phone for codes; this branch's own dial pad, `Cheats` table, CHEATS pause plate and `Combat.shielded`
  were left out. Its codes are table cheats now (LOWGRAV wired with the new `gravity_scale`; new KAAPI,
  1-555-0198, with `power_scale`; the rest already existed); its home screen is the dialer's HOME page, and
  P opens the dialer on it (`CheatsWiring.toggle_home`). The slide-in notices and calls (`PhonePopup`,
  `PhoneNotices`) and the whole flood are kept as built. `docs/cheats.md` updated (LOWGRAV yes, KAAPI added).


## Kurinji Hill, its ghat road and Thendral Falls (G-890…G-894), 4 Dec 2026, on `agent/godot-hill`
The owner approved the hill-and-waterfall prototype (https://claude.ai/artifact/EivVMLbrts9hzf3Lv1WjC7)
and asked for the hill steeper, with more hairpin bends, built realistically in Blender after a real
example and wired into the game, then "implement water as well": Thendral Falls (G-894). Full notes:
`docs/hill.md`.
- **What:** an invented hill (Kurinji Hill, குறிஞ்சி மலை) in the forest off the Medavakkam–Mambakkam road
  (world centre −5945, 28950). A 4.76 km ghat road climbs 337 m through 14 numbered hairpins at 8 %
  (4.5 % on the bends), with black-and-white parapets, W-beam rails, chevrons, hairpin plates and a
  view point at the top. Its ridges are the real SRTM heights of the Kolli Hills' south face.
- **Pipeline:** `tools/hill/fetch_reference.py` (once) → `tools/hill/build_hill.py` (bpy 5.3) →
  `assets/hill/kurinji_hill.glb` + `data/hill/kurinji_hill.json`. Pytest: `tools/hill/test_hill_layout.py`.
- **Game:** `HillData` (game_world), `HillTraffic` (ai, 12 vehicles), `HillView` (game_engine: threaded
  load, colliders in pieces one per step, tree MultiMeshes, plates via `Tr`), `HillWiring` (app, shown
  within 2.5 km, greeting toast). `main.gd` `_add_hill()`.
- **Owner's correction (G-893):** reuse the project's trees and road style. The hill now plants the
  city's tree kit (`CityWorld.tree_kit`) and draws its road, paint, cut faces and view point with the
  city's ground material and atlas; the Blender tree models and ghat-road textures are gone.
- **Thendral Falls (G-894):** a bay off hairpin 6, a pool under a 15 m cliff, the falling water and
  streams, mist, a bench; the flow follows the device's month (full Nov–Jan); resting on foot by the
  bench builds calm (toasts only, no reward). Sound: the rain bed at the pool (a real recording later).
- **Fixed on the way:** `deck_meshes.gd:219` had a parse error (untyped loop variable) that broke
  `main.gd` on this branch's base.
- **Defaults chosen for the owner's open questions:** the hill is invented (real terrain detail, no
  real place's name); the falls will be seasonal (Nov–Jan, with the flood thread's season); relaxing
  at the falls gives no reward yet (decide when the falls are built).
- **Tests:** `tests/unit/test_hill_data.gd` (6), `tests/unit/test_hill_traffic.gd` (3),
  `tests/scene/test_hill_driving.gd` (7: a car and a bus up all 14 hairpins, a two-wheeler and an auto
  up the steepest kilometre, a car and a bus down). G-892: they run game time 8× the clock with 480
  physics ticks a second; `Engine.time_scale` alone would stretch each step to 8/60 s.
- **Not done:** a waterfall recording; a reward for resting; the map, minimap and navigation do not know the ghat
  road; city traffic does not turn into it; not measured on a phone (about 2,500 trees).
- **Next decision number:** G-897 (see the update below).
- **Pre-existing failures seen on this branch's base (not touched here):** `test_asset_licences::test_no_asset_cites_mixamo`,
  `test_export_size::test_no_shipped_text_names_an_excluded_file` (signal_heads.gd), `test_i18n` (transit.json key,
  unused works.sign.* keys), `test_street_reactions::test_a_walker_struck_slowly_staggers_back` (already listed in the G-750 section).

## Kurinji Hill: night look, warmer day, animals, view point (G-895, G-896), 4 Dec 2026, on `agent/godot-hill`
The owner asked to see the hill at night, said the light was too white, and asked for the project's
animals and birds on the hill, better water, more nature and a view from the top. Full notes:
`docs/hill.md`, `docs/technical-decisions.md` G-895 and G-896.
- **Light (G-895):** the city's day keys are about 10 % dimmer and a little warmer; night unchanged.
- **View point (G-895):** `CityEnvironment.view_reach` opens the haze with height on the hill
  (`ViewPointRules`); an open grassy hilltop; a far forest plain with the city kit's far trees.
- **Animals (G-896):** `HillAnimals` (app) puts the realistic animals into five zones the Blender
  script finds (`HillData.zones`); crows and mynas perch and wheel; fish leap in the pool.
- **Nature:** denser trees, more undergrowth with flowering shrubs. **Water:** shader v2 and spray.
- **Screenshots:** `tests/tools/hill_shot.gd` has `--hour=` (the game's own lighting, via
  `EnvironmentWiring`) and views `meadow`, `glade`, `goat_slope`, `pad`, `viewpoint`.
- **Tests:** `test_view_point_rules` (2), two more in `test_hill_data`, one more scene test (animals
  on their ground, the haze open at the top, the plain), a pytest for the zones. All hill tests pass.
- **Not done:** the plain's far trees read as grey specks through the haze; no monkeys, kites or
  bison (the project has no such models); not measured on a phone.
- **Next decision number:** G-897.

## Kurinji Hill: waterfall sound, maps and navigation, phone check (G-897…G-899), 7 Dec 2026, on `agent/godot-hill`
The owner asked to finish the hill's remaining items.
- **Sound (G-897):** `bed.falls`, a synthesised waterfall loop (every sound site is blocked here), plays at the pool.
- **Maps (G-898):** `ExtraRoads` puts the Kurinji Ghat Road on the minimap, the full map and the router, and the view
  point and Thendral Falls in the map search. A route from the plain to the top: 7.3 km on the real data.
- **Phone check (G-899):** `tests/tools/hill_phone_check.gd` in the real game: every hill spot costs 25-55 % less than
  a city street at Low and High; Low stays under 250 draw calls. Not run on a phone. Found and fixed: the level foot
  road was hidden under the city's ground (`HillView.LIFT`, 8 cm).
- **Tests:** `test_extra_roads` (3), the falls sound in `test_hill_driving`, `bed.falls` in `test_sound_recordings`.
  All hill, map, router and sound tests pass; the known failures (bed.sea, i18n transit/works keys, Mixamo) are unchanged.
- **Not done:** a real waterfall recording; turn-by-turn street names on the ghat road come from the road's name only;
  city traffic does not turn into the foot road; a run on a real phone.
- **Next decision number:** the hill's block (G-890…G-899) is used up (G-960 onwards were taken by the 4 Dec game; see the
  newest handoff for the next free number).
- **Merged 7 Dec 2026** (branch `merge/godot-agent-branches`); G-890…G-899 were free in the game and keep their numbers.
  Fitted to the 7 Dec rules:
  - Phone gates: `HillWiring.make` no longer parses the 340 KB `data/hill/kurinji_hill.json` while the game loads; the
    wiring parses it on a worker thread once it is in the tree (`BackgroundTask`; the parse took 62 ms median on the desktop, 7 runs, all of
    it on the main thread while loading before, and a phone is several times slower), and puts the ghat road on
    the maps when it has. `HillView` loads the hill model through `ThreadedLoads` (G-1153) instead of `ResourceLoader` directly.
    `ExtraRoads` swaps in new arrays when a road is added, as a route may be computed on a worker meanwhile.
  - The view point's open haze (`view_reach`, G-895) also stretches the game's distance haze (G-1268, Low and Medium on
    Vulkan), not only the exponential one.
  - The warmer, dimmer day keys (G-895, the owner's "the light is too white") are taken; the colour grade (G-966)
    applies on top of them as before.
  - `data/hill/*.json` is added to the export filters next to the game's newer filters (`Asserts/*` excluded).
  - `tests/tools/hill_phone_check.gd` in the merged game (Windows desktop GPU, Compatibility, 915x412, Low, 10:00), draw
    calls / primitives / mean ms: city spawn 346 / 315k / 89; hill foot 156 / 295k / 44; bend 6 231 / 408k / 47; falls
    bench 258 / 421k / 50; view point 192 / 386k / 52. The hill loaded on the new path at every spot. Desktop numbers
    rank the spots only; not run on a phone. The run exits 139 at teardown after the last spot, like other full-game runs.

## Flicker tools from `agent/godot-flicker` (G-500, G-501), merged 7 Dec 2026
- **Taken:** `tests/tools/flicker_audit.gd`, `flicker_shots.gd`, `flicker_scene.gd`, `depth_probe.gd` and
  `tools/flicker_metric.py` (G-500). They compile against the merged game and `flicker_audit.gd --cells=spawn`
  runs.
- **Left out:** the alpha-blended balcony railings and their `Rails` layer (G-501): a blended surface per near chunk
  is a phone cost nobody measured, and the game's newer kit material (night glow) would not reach it. The
  branch's `building_meshes.gd`, `chunk_builder.gd`, `city_materials.gd` and `feature_switches.gd` changes
  stay out with it.
- **Not run:** `flicker_shots.gd` and `depth_probe.gd` (they need the Mobile renderer under a display).
- **One audit run** (`flicker_audit.gd -- --cells=spawn --quiet`, the 3 x 3 chunks round the start, merged game): the
  largest counts of same-facing triangle pairs are inside the pack buildings: 233,918 exactly coplanar pairs
  (`near:packbuildings+packbuildings`) and 37,605 within 1-10 mm; the chunk ground has 9,120 coplanar pairs and the far
  pack blocks 7,066. The tool's depth reach for the 0.1 m near plane: coplanar 29 m, 1-10 mm 130 m, 1-3 cm 224 m,
  3-10 cm 410 m. Not fixed here; a lead for the flicker work (pairs are not pixels: `flicker_shots` measures those).

## Fixes of 8 Dec (night): gait styles, title test, car speckles (feat/godot-chennai, uncommitted)
**Done:** G-1910 and G-1912; `test_postures`, `test_title_wiring`, `test_human_figure`, `test_movement`,
`test_knockdown` pass.
**Not done:** `hatch_a` still has the speckles. Cause found, script change written but never run (G-1911): the heavy
slot stayed held, then the queued run was stopped for low memory.
**Seen, not fixed:** `test_city_life::test_steal_a_standing_bus...` drove 290 m of the 300 m it needs;
`test_title_wiring` segfaults at exit after all tests pass (also with the unchanged file), so `run_tests.sh` returns 139.
Other cars: `sport_coupe` shows similar black streaks, `hatch_b` and `electric_suv` small specks.

## Anna Nagar Tower plinth collision (10 Dec 2026; not yet verified in Godot)
The tower's round plinth has three visible steps, but `tools/blender/landmarks/tower.py` only made
collision for the outer one. Collision now covers all three step heights. The Anna Nagar Tower GLB
was regenerated; its collision box count is 10 (previously 6) and its LOD triangle counts are
unchanged. The only installed Blender here was 5.3.0 (the asset's previous build used 5.2.4 LTS).
**Not yet done:** run the landmark collision scene test and confirm the character's feet on the
steps in-game; rebuild with the project's pinned Blender if the 5.3 asset needs to be replaced.

## Collision audit and walkable landmark floors (10 Dec 2026; in progress)
- The screenshot's round stepped structure maps to `anna-nagar-tower`; the separately named Chennai Lighthouse is
  triangular and has a gallery. Both source models are covered because the user described the spot as a lighthouse.
- `lighthouse.py` now exports a polygonal collision slab at the visible gallery top (38.35 m); the old core box ended
  at 38.0 m. `tower.py` now exports collision meshes for the plinth steps and viewing floors. The runtime loader handles
  `COL_MESH_*`. Neither current GLB contains these new mesh colliders yet: the tower asset still records 10 boxes and
  the lighthouse asset 4 boxes. Rebuild both before calling this fix complete.
- `tests/tools/collision_audit.gd -- --mode=city --radius=40` completed at start, George Town, Mambalam, T. Nagar and
  Anna Salai. Street walls and coconut/palmyra trunks report 100% coverage. The 0.35 m inset on packed-building wall
  colliders reduces some measured exterior barriers (e.g. B05 duplex at start: 68.9% to 19.6%; CHN_026 angled corner:
  80.3% to 38.3%) while a 0.5 m inset put up to 11.4% of B05 surfaces outside collision. Keep 0.35 m; packed models
  still have residual mismatches from 1.2% to 97.5%, so this is not a complete fix for every archetype.
- The 7-89% open place-kit readings include deliberately open markets and attractions; no generic walls were added.
  The body audit still measures animated legs passing up to 0.252 m into a wall while the rigid capsule stops at the
  correct distance (19/180 straight-on walking frames). This is a separate animation symptom, still unresolved.
- The light audit is complete. The earlier Godot processes have exited; the heavy-slot build is waiting because
  available memory remains below the 1.5 GB Blender threshold. No running process was stopped.

## Walkers out of the temple's halls and ways through buildings (G-1914, 10 Dec 2026; uncommitted)
**Done:** `LandmarkSolids` (landmark halls, walls, piers) feeds `CityLife._solid`; `AgentSystem.walks_through_solid`
keeps walkers off stretches through a building when they are put down or choose their way on (also the first way on
after being put down). `ai_audit.gd` now counts landmarks as buildings and prints the walker lines' samples inside
(`--landmark-rule=0` = the old game). At the temple, 5 game minutes at 18:00: walker-seconds inside 2914.9 -> 0.0,
put down inside 32 -> 0, crowd-seconds inside 1198.7 -> 0.0. Tests: `unit/test_population_keep_out.gd` (4), and
`--filter=keep_out`, `population`, `crowd`, `life` were run.
**Not done:** not looked at in the running game or on the phone; per-step walker cost in the audit was 2.7 ms before
and 3.4 ms after on a shared, busy PC (not a clean comparison). The tank (`natural=water`) is not solid.
## Airport, part B: airfields as data, runways, lights, terminals (11 Dec 2026, worktree branch, G-2101…G-2106)
Shared contract: `docs/airport_contract.md` (parts A flight and C air traffic control are other agents').
- **What exists:** `tools/geo/export_airports.py` -> `data/airport/airports.json` (Chennai first, Tambaram, Cholavaram);
  `AirportData` / `AirportRegistry` (`src/game_world/airport/`: `runway(ident)`, `runway_at(p, margin)`, `taxi_graph()`,
  `route(from, to)`, `footprints`, `stand_polygon`, `line_on_runway`); `AirportLayer` / `AirportBuild` / `AirportPaint` and
  `airport_lights.gdshader` (`src/game_engine/airport/`), wired in `CityWorld.setup` as `city.airports` (built within 3 km of an
  airfield); `Clearway.add_airports` keeps buildings, poles, trees off the pavement and drops the mapped terminals and hangars
  the layer draws; `AiArea.make` keeps traffic off runways; the parked airliners moved onto the Terminal 1 stands.
- **For part C (`Tower`):** `AirportData.airports[i]` has `runways[].ends[].threshold/heading_deg/ident`, `holding_points[]`
  (`runway_ident`), `gates[]` (nose-in `heading_deg`), `taxi_graph()` (nodes include the runway centre line between
  thresholds: `runway_nodes`) and `route()`. Part A: runway colliders are boxes whose top is exactly
  `AirportBuild.Y_RUNWAY` (0.100 m), the apron 0.065, the taxiways 0.082.
- **Tests:** `tests/unit/test_airport_data.gd` (7), `tests/scene/test_airport_layer.gd` (9: flat colliders, one step a frame,
  nothing of the city on the pavement, aircraft on stands), `tools/geo/tests/test_airports.py` (11). Screenshots:
  `tests/tools/airport_shot.gd` under `xvfb-run` with the Compatibility renderer (software GL works).
- **Weak / left:** nothing on a phone (no measurement of the layer's frame cost or its build time on the Adreno 613);
  the terminals are drawn only within 3 km (chunks alone leave them out); the taxi graph has 53 of 966 nodes in small
  islands that routes ignore; runway 12/30 is fitted 3.3 m worst-case off its mapped points; Tambaram and Cholavaram have no
  gates (planes there stand where the AI puts them); wind-dependent windsock direction, apron floodlights, a
  map/minimap hook and stopway chevrons are not done; approach lights sit over whatever the city has beyond the runway
  ends only to 300 m (the clearway keeps buildings off the pavement, not off the approach corridor).
## Air traffic control (airport Part C), 11 Dec 2026
**Built** (`src/aviation/atc/`, decisions G-2201…G-2207): `Tower` (runway in use from the wind, runway lock,
landing priority, departure spacing, taxi to the holding point with hold short, crossings, line-up and wait,
take-off and landing clearances, go-arounds, vacate, give-way on taxiways, incursion warnings, handoff,
arrival sequence with spacing), `AtcAircraft`, `AtcPhrases` (78 `atc.*` keys, Tamil needs native review),
`AiTraffic` (spawns, gates, turnaround, caps 3/4/6), `PlayerAtcSession` (the radio panel's requests, replies
and next step), `AtcRunway` and `AtcTaxiGraph` helpers; two synthesised radio sounds.

**Tests** (`tests/unit/test_atc_*.gd`, toy mover in `tests/support/atc_fixture.gd` and `atc_sim.gd`): tower
rules one by one, phraseology, the scheduler, and 20 simulated minutes of 6 AI aircraft with a player who
blunders onto the runway three times (no two AI aircraft on the runway, no AI rolls onto it while the player
is there, every arrival lands or goes around, every departure leaves, every blunder warned at once).

**For Part D (wiring).** Build a `Tower` per airfield from `AirportData` (`tower.set_router(data.route)`),
feed it every aircraft near the field each physics frame (player plane as kind `&"player"`; the player on
foot or in a car on a runway can be passed too, it gets the same warnings), `set_wind` from `Weather`, step
`AiTraffic` with the quality preset's cap and carry out its spawn/despawn commands with `PlaneAutopilot`
following `clearance_for(id)` (taxi routes are ground points; `continue_approach` with `delay_s > 0` means
extend or orbit that long; `go_around` gives a climb-out point). Drain `take_messages()` into the radio panel
and play `radio.atc.crackle` / `radio.atc.voice` under each line; draw `PlayerAtcSession.options()` as
buttons.

**Weak or not done.** Tested only against toy straight-line movers and an invented field, never with
`AirportData`'s real Chennai data or `PlaneAutopilot`. Taxi give-way is a cone check, not route
reservations (head-on pairs on one taxiway are not solved). One runway in use per field; intersection
departures, parallel runways and helicopters are not handled. Arrivals are sequenced only after they call;
the approach path itself (downwind, base) is the autopilot's. Radio sounds not wired, never listened to on a
phone. The Tamil radio lines need a native speaker.
## Aeroplanes, Part A: flight, body, model, AI pilot (G-2001 to G-2003), 11 Dec 2026
Contract: `docs/airport_contract.md` (Part A). Built in `src/vehicles/aircraft/`: `plane_flight.gd` (`PlaneFlight`,
forces, stall, ground roll, touchdown judging), `player_plane.gd` (`PlayerPlane`, body, crashes, doors, seat),
`plane_model.gd` (`PlaneModel`, LOD GLBs, moving parts), `plane_autopilot.gd` (`PlaneAutopilot`, taxi, takeoff,
circuit, glide path, flare, rollout, go-around, depart). Tests: `tests/unit/test_plane_flight.gd` (10),
`tests/unit/test_plane_autopilot.gd` (6), `tests/scene/test_player_plane.gd` (8), headless only; no screenshots yet
(nothing is in the game until Part D wires it). For Part D: inputs are `stick`, `rudder`, `flight.throttle/flaps/
gear_down/brakes/engine_on`; HUD reads `flight.airspeed`, `stall_warning`, `stalled`, `last_event`; sounds can key off
`last_event` and `door_changed`; `park` takes a yaw (not a compass heading). Left: doors move only on LOD 0 (LOD 1/2
have no door nodes; pass `near_lod` 0 for the player's own plane if doors must show on phones); collision shapes do
not pitch with the model; the airliner reaches 240 m/s at full throttle (no altitude model, no Mach); no wind; the
light aircraft's propeller turn rate is visual (32 rad/s), not its 2,400 rpm.

## Swim wherever there is water, and drowning (G-2450 to G-2455), 11 Dec 2026
Owner: swim wherever water exists, die when out of energy. Done and tested headless (not on a phone):
- `SwimWater` answers for the map's ponds, lakes, tanks and reservoirs (`patches_of`, cached per shown
  chunk build in `CultureWiring._areas_near`), and streams; the sea has no rope line, only the world's
  edge (60 m inside the bounds). The Kapaleeshwarar tank is a no-swim circle (respect; one JSON row).
- GET OUT only within 3 m of a shore. Below 25 % energy: toast and a red pulsing plate. At zero: "You are
  exhausted", gasps, 5 s of struggling (saved within 1.5 m of a shore), then `CombatWiring.player_died
  (&"drowned")`: the usual knock-out flow titled DROWNED, the hospital, the bill.
- Tests: `test_culture.gd` (pond, lake budget, real pond tile, drowning, rescue, edge),
  `test_culture_wiring.gd` (pond, drowning through `die`, rescue, god mode), `test_respawn_flow.gd`
  (`player_died(&"drowned")`), `test_respawn_layout.gd` (DROWNED fits), `test_culture_layout.gd` (plate
  states), `test_culture_game.gd` (a real pond at (3445, 2775): SWIM, drown, hospital).
- Not done: swimming pools, flood water, a swim/drown animation; Tamil unread.

## AI air traffic wiring (airport Part D, traffic half), 11 Dec 2026, G-2301…G-2305
**Built** (`src/app/air_traffic/`): `AirTrafficWiring` (`static add(main)`, `make(world, focus)`, `step(dt)` for tests;
`player_aircraft: Callable` returning `{pos (scene), heading_deg, speed, on_ground, callsign}` or `{}`; `player_session`,
`take_radio()`, `request(kind)`, `options()`, signal `radio(text, from)`), `AiAircraft` (one AI plane), `AirportSurface`
(pavement heights). `add(main)` is not called from `main.gd` yet: the coordinator wires it (and `active` follows
`main.state == &"play"`). The player's plane must pass its record through `player_aircraft` (`PlaneWiring.aircraft_record()`).
**Tests**: `tests/scene/test_air_traffic_wiring.gd` (9, headless, no GLBs, stepped by hand: sleep/wake at 7 km, cap, one
aircraft on the runway at a time over 15 minutes, landing then vacate then gate, heights against the layer's colliders within
5 cm, the reserved gates unused, a player on the runway is warned, radio sound). Screenshot tool `tests/tools/air_traffic_shot.gd`.
**Weak or not done**: models and the 30 Hz far steps never run with the GLBs in a test (only the shot tool loads them);
nothing measured on the phone; no landing lights; departures do not fly a circuit (G-2301); extended arrivals (`delay_s`) are
not orbited; aircraft are not collision-checked against the player's plane or scenery; a crashed AI aircraft stays frozen
until `AiTraffic.MAX_LIFE`; arrivals stop where the route ends, not nose-in at the gate heading.

## Pools, flood water and walking in (G-2456 to G-2459), 11 Dec 2026
- Mapped swimming pools are swimmable at their drawn level (`CultureWiring._pools_of`, from the detail tile
  the chunk build read; `WorldSource.cached_detail`). Standing on a pool starts a swim by itself.
- Monsoon flood water: SWIM offered from 0.9 m, a swim starts by itself from 1.3 m, standing up below 0.9 m
  (`FloodLayer.street_depth_at` -> `SwimWater.flood`).
- Walking in starts a swim only where the feet are at the water (pools, floods, bank gaps); rivers, ponds and
  the sea keep their barriers and the SWIM button.
- Tests: `test_culture.gd` (pool, flood, refusals, a real pool), `test_culture_wiring.gd` (walking onto a
  pool, a causeway refusal, flood), `test_culture_game.gd` (a real pool at (5534, 2496)).

## Helicopter FIRE (G-1920), `worktree-agent-a423ed1bba7296364`, 11 Dec 2026
Owner: "Helicopter fire button not work." Cause: the flight controls had no FIRE (the walking one hides in `flying` and
`GunPlay` only fires on foot). Now `HeliGun` (rules), FIRE in `FlightControls` (button, R, pad RB), `FlightWiring._fire`
(aim, tracer via `GunFx`, peace-zone hook) and `CombatWiring.air_shot` (damage through `Combat.blast`, police, scare).
Tests: `tests/unit/test_heli_gun.gd`, `tests/scene/test_heli_gun.gd` (button touch, ammo, cooldown, key, on foot, peace, empty,
rearm), `test_heli_gun_damage.gd`, FIRE cases in `test_flight_controls_layout.gd` (915x412 and 640x320, English, Tamil, both,
both hands). Weak: no crosshair, no screenshots yet (headless), range 110 m so high flight cannot hit the ground; Tamil
`flight.no_ammo` needs native review.

## Homes on the road and the GO INSIDE options (11 Dec 2026, G-2480, G-2481)
Owner: a home "in the middle of the road"; GO INSIDE at home shows options that "not worked".
- Found: all 11 listed homes were drawn as building-pack models of another shape (door and board on a wall that was not
  drawn); 3 listings had no pavement (spot inside the home, board on the road). Fixed in the chunk build (listed homes
  keep their footprint), in `HomeSite` (door on the drawn footprint) and in `listings.json` (3 replaced). Audit:
  `tests/tools/home_audit.gd` (rows per home; `-- --at=x,z` for clean replacements), test `test_home_site_audit.gd`.
  Screenshots (12 Dec) showed the first besant-nagar-3 replacement's door behind a flowering bush: replaced again by
  OSM 355989693 (clear front). The audit does not check plants in front of the door; screenshots still matter.
- GO INSIDE at Home: SLEEP, CHANGE CLOTHES, the stories and LEAVE all worked through the HUD except that CHANGE CLOTHES
  changed nothing visible; now the outfit's colour goes on the model (also for outfits bought at the mall).
  `test_place_dialog.gd` taps every option of every place; layout at 915x412 in English, Tamil and both.
- Not done (the room part done 12 Dec, G-2500): the content's own Home (GO INSIDE near the start) is still a dialog, not a room you walk into like a bought
  home; making it one needs a starter listing owned from the start (save format, HomeState). Outfit colours are hue turns
  of the model's own clothes, so names and colours do not always match. Nothing measured on the phone.

## The starting home is a room; more for the home (12 Dec 2026, G-2500 to G-2503)
Owner: make the starting home a walk-in room; "include more properties inside the home and decorate ... clock".
- GO INSIDE at Home walks into the family home's room (door, fade, room, LEAVE at the door), owned from the start
  (`listings.json starter`, `HomeState` save version 2 with an explicit `migrate_v1`; old saves load). Inside: SLEEP,
  CLOTHES, STORIES (a story chosen takes the player out and starts), TV ON/OFF, FURNISH, LEAVE. Other places keep
  their dialog. Door and standing spot pass `HomeSiteAudit` (`door_near` hint).
- Ten new pieces (57 in all), remodelled clock, calendar, TV and counter; live wall and alarm clocks (game time, minute
  hand ticks), tear-off calendar (game date), TV on/off. New homes come with a tube light, wall clock and calendar; the
  starting home with 22 pieces. Gifts refund nothing; a tap on an empty spot in FURNISH moves the selected piece.
- Fixed on the way (G-2503): the street was drawn round every home's room (chunks under plain Nodes); the camera after
  leaving sat inside the building.
- Tests: `tests/unit/test_home_furnishing.gd` (catalogue, layouts, clock angles, save v1/v2), scene tests in
  `test_homes_layer.gd`, `test_home_interior.gd`, `test_place_dialog.gd`. Shots: `tests/tools/starter_home_shots.gd`.
- Not done: Tamil names and months need native review; nothing measured on a phone; the TV shows changing colours, not
  pictures; an older build reads a version 2 save's homes as too new (it keeps the file, ignores the homes).

