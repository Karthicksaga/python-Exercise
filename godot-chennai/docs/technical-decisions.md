# Technical decisions (Godot version)

Numbering: G-1 … G-9 come from the foundation (phase 0); G-10 … G-19 are the cast's (people,
Blender scripts); later work continues after the highest number in use. The Three.js game's
decisions (TD-n in `chennai-open-world/docs/technical-decisions.md`) still hold where an entry
below says so.

## G-1: Godot 4.7.2, Mobile renderer, landscape, typed GDScript
**Decision (23 Nov 2026).** The project is pinned to Godot **4.7.2 stable** (`config/features`
"4.7", CI downloads exactly 4.7.2 and checks its SHA-512). Renderer **Mobile**
(`rendering_method` and `rendering_method.mobile`), with `rendering_device/fallback_to_opengl3`
so a phone or emulator without usable Vulkan starts on the Compatibility renderer instead of
failing. Screenshots here are taken with Compatibility under xvfb (software Vulkan draws skinned
meshes black); judge Mobile on the emulator and the owner's phone. Orientation sensor landscape;
UI base size 915×412 (a small phone in dp) with `canvas_items` stretch and `expand`, so 1830×824
is the same layout at 2× and 640×320 gives the UI 915×458. Touch is emulated from the mouse on
desktop. Physics is **Jolt** (G-2). GDScript is typed: `untyped_declaration`,
`unsafe_property_access` and `unsafe_method_access` are errors, `unsafe_call_argument` and
`unsafe_cast` warnings; the test runner compiles every script first, so an untyped line fails
CI. Textures inside glTF files are embedded as Basis Universal
(`[importer_defaults] gltf/embedded_image_handling=2`) so importing writes nothing next to the
synced sources; Android imports ETC2/ASTC.

## G-2: Fixed 60 Hz game time (TD-6 carried over)
Physics and gameplay step at 60 Hz with at most 5 steps per rendered frame (the Three.js
`GameLoop`). The autoload **`GameLoop`** (`src/game_engine/game_loop.gd`) counts physics frames
and game seconds (both stop while the tree is paused), advances the time of day (`GameClock`,
port of `clock.ts` with its test) and offers `wait_physics_frames(n)` and
`wait_game_seconds(s)`. Tests and gameplay wait in game time, never on the wall clock (the
Three.js lesson: a 40 s wall-clock wait failed on a slow runner). Only two autoloads exist:
`GameLoop` and `WorldOrigin` (G-7).

## G-3: Data and assets are copied byte for byte and committed
`tools/sync_from_threejs.py` copies the world files (`apps/game/public/world/`), the 37 people
(LOD0 + LOD1) with `people.json` and `player.glb`, `locomotion.glb`, vehicles, props and fonts
from `chennai-open-world/` into `assets/`, and writes their licence rows between markers in
`assets/LICENSES.md`. It never edits a file: the Three.js game stays the source until parity.
**Committed, not generated in CI**, because Git stores identical bytes once: the 1,979 copies
(about 68 MB on disk, 5 MB of it the world) add almost nothing to the repository, and the
Godot project then builds from its own folder. CI runs `sync_from_threejs.py --check`, which
fails when a copy drifts from its source or the licence rows are stale. The old cast goes to
`assets/people/legacy/` so the new cast (G-10+) has `assets/people/` to itself. The APK
exports all resources (about 50 MB of data today, mostly the legacy cast); a later phase may
exclude what the game no longer uses.

## G-4: The world reader is a port of `codec.ts`, versioned
`src/game_world/` reads today's files directly (no converter): `WorldCodec` (chunk and roads
decoders, a bounds-checked little-endian reader), `WorldIndex` (`index.json`), `WorldFiles`
(file access), and plain-data classes `Road`, `RoadNetwork`, `Building`, `ChunkData`,
`WorldTree` (Godot has a `Tree` control), `WorldArea`, `Landmark`, `Place`, `WorldSea`.
Every decoder checks the magic number and the **format version** first
(`WorldCodec.SUPPORTED_FORMATS`, today `[1]`) and refuses others with a message to rebuild the
world, so codec v2 (archetypes, height source, provenance) is a new branch, not a rewrite.
Errors are an `error` field on the result (GDScript has no exceptions); a truncated or foreign
file never crashes. Points are `Vector2(x, z)` in metres (float32: about 1 mm at 12 km, 8 mm at
85 km, below the files' 5 cm quantum). Chunk points are rounded like the TS decoder
(`Math.round(v*100)/100`). The decoders are pure functions safe on worker threads; chunks carry
their `centre` as a local origin for meshes. Tests compare against values from the TS decoder
run on the same files (roads 20,625; buildings 106,619; trees 44,541; areas 1,059; exact
outlines, ids, names, heights).

## G-5: Same structure, formats, coordinates and flow as the Three.js game (owner, 23 Nov 2026)
`src/` mirrors the Three.js packages with the same names and boundaries: `game_engine`,
`game_world`, `map_data`, `physics`, `player`, `vehicles`, `ai`, `combat`, `missions`, `rail`,
`audio`, `ui`, plus `src/app/` as the composition root (`main.tscn`/`main.gd`, like `Game.ts`:
wires systems, no gameplay logic). The package table in `AGENTS.md` keeps the old "may import"
rules. Folders inside a module follow `godot-project-organization` (one thing, one folder,
scene and script with the same snake_case name). Same data formats, 250 m chunks, TD-2
coordinates and scale: +X east, -Z north, metres, so world (x, z) is `Vector3(x, y, z)` in
Godot (whose forward is -Z, north). Same flow: loading screen → title menu → play.
**Bounds and the chunk grid always come from the data** (`index.json`), never from constants:
the world will grow to Chengalpattu–Pulicat (about 85 × 40 km, owner 23 Nov 2026), and a test
parses a 45 × 90 km index to prove nothing assumes today's box.

## G-6: The game reads the world through `WorldSource`
`WorldSource` (abstract, `src/game_world/world_source.gd`) is the only way systems reach world
data: bounds, chunk size, geographic origin, attribution, `chunks_near`, `read_chunk`,
`roads_near`, `loaded_roads`, `index_at`. `FileWorldSource` implements it for today's files
(one index, one roads file read at start, chunks on demand). A regional source (for example
10 km tiles, each with its own chunk table and roads, loaded as the player moves) implements the
same interface; all tiles share one global chunk grid so `(col, row)` means one square
everywhere. Blocking calls are made on worker threads (`BackgroundTask`), and return plain data
that the main thread adds to the scene in small steps (the loading and streaming lessons of
TD-25 and the ride-stutter fix).

## G-7: Floating origin
World data stays in world metres from the one fixed geographic origin (`index.json` `origin`).
The autoload `WorldOrigin` holds the world point at the scene's zero as two 64-bit floats and
converts (`to_scene`, `to_world`). When the focus is more than 2 km from the scene's zero,
`follow()` recentres: every node in the group `origin_shifted` moves by the same offset and the
`shifted` signal tells systems with positions of their own. Physics, camera and GPU then always
work near zero in float32, however far the 85 km world reaches. Wave 2 puts streamed chunks,
the player and vehicles in that group and calls `follow()` from the player's step.

## G-8: A small custom test runner, not GUT
`tests/test_runner.gd` (a `SceneTree` script, ~110 lines) compiles every script under `src/`
and `tests/`, runs every `test_*` method of every `tests/**/test_*.gd` (`TestCase`
subclasses), counts assertions and failures and exits 1 on any failure, broken script or empty
run; `run_tests.sh` imports first, adds a timeout and also fails on any `SCRIPT ERROR` in the
log. Why not GUT: an add-on of thousands of lines to vendor, update and licence for what we need
(asserts, awaits, game-time waits, exit codes), and the skill's pattern is enough. Tests return
`true` on their last line so a test that dies on a runtime error is counted as failed, may
`await`, wait in game time (`wait_physics_frames`, `wait_game_seconds`, `wait_until(cond,
max_frames)`), and put nodes under `root` (freed after each test). Checked that a broken
assertion makes the run exit 1.

## G-9: CI, Android export and the emulator smoke
`.github/workflows/godot-chennai.yml` (paths `godot-chennai/**` and itself): **test** (install
Godot 4.7.2 with checksum, cached; `sync --check`; import with `.godot` cached by asset hash;
`run_tests.sh`), **android** (JDK 17, Android templates only from the 4.7.2 archive, cached; a
debug keystore generated in the job and passed through `GODOT_ANDROID_KEYSTORE_*`; exports the
`Android` preset (arm64-v8a, release, signed with that debug key: for testing, not the store)
as artifact `godot-chennai-apk`, and the `Android Smoke` preset (x86_64, debug, launch argument
`--start=play`) for the emulator; prints the APKs' SDK levels), **android-smoke** (API 34
x86_64 emulator, `tools/android_smoke.sh`: install, launch, wait for the `[boot] play` line the
main scene prints to logcat, press ENTER if the title menu shows instead, fail on
`[boot] failed`, a crash of this app or a timeout, then check it still runs 10 s later). The smoke APK starts on the **Compatibility renderer** by itself (launch
arguments `--rendering-method gl_compatibility --rendering-driver opengl3` in the smoke preset):
on the runner the emulator's SwiftShader Vulkan failed to present and Godot's main loop stopped
after the first step. The Mobile renderer is judged on real phones.
While loading, a watchdog thread prints `[boot] no frame for N s` if the main loop stalls, so a
device log never goes silent. No
Gradle build: Godot's prebuilt template, so the minimum SDK is the template's: API 24
(Android 7.0), target 36 (printed by CI). Package `com.chennaiopenworld.godot`, so it installs beside the Three.js app.

**Amended 24 Nov 2026: the intermittent smoke failure.** About one emulator run in seven lost
the app a second or two after launch, with no crash. The device log showed the chain, the same
in every failure captured (3 of 3 with the full log): Android's overlay manager changed which
resource overlays are enabled some seconds after boot (events log
`commit_sys_config_file: [overlays,…]`, `idmap2d` starting), which changes every app's asset
paths; the window manager then **relaunched the game's activity**
(`wm_relaunch_resume_activity`, changes `0x80000000` = asset paths, which no `configChanges`
entry can absorb); Godot cannot start twice in one process, so it ended its own process
(`ApplicationExitInfo` reason SIGNALED, signal 9; `Main::start` never finished). Whether it hit
depended only on whether the overlay change landed during the game's first seconds. The
earlier note here that Godot's Vulkan-to-OpenGL switch "lost the app" was this same race.
**Fix** (`tools/android_smoke.sh`): before installing and again before launching, wait (bounded,
with a message for each wait) for boot, the package and activity managers, an unlocked screen,
a landscape display, the install broadcasts, and **the overlay list and the global
configuration unchanged for 20 s**; then follow the game's process id until 10 s after
`[boot] play`. The emulator screen is landscape (`-skin 1280x576`) and ignores orientation
requests, so the game is not rotated as it starts either. On failure the script prints the
exit reason, relaunches and configuration changes, the 4 s of system log before a relaunch,
lifecycle events and the crash buffer. Evidence: without the waits (`smoke_settle=0`) 2/8 and
4/8 parallel runs failed this way; with them 8/8, 8/8 and 7/8 (the eighth failed before the
emulator started: an action download timed out), each with 0 relaunches. The emulator system
image is now cached (one run failed downloading it). Run `workflow_dispatch` with `smoke_runs`
= `1,2,3,4,5,6,7,8` to repeat the check. On a phone the same relaunch would need an overlay or
font change during the game's first seconds: rare, and the game closes rather than hangs;
surviving a relaunch is the engine's limit, not this project's.


<!-- Data agent section: G-20 to G-29. Other agents append their own ranges. -->

## Data: world tools and format 2 (G-20 to G-29)

## G-20: Build-time world tools in Python, `tools/geo/`
The world is built on a build machine by `tools/geo/chennai_geo` (Python 3.11+, typed): pyosmium
for reading OSM (with multipolygon assembly), the `osmium` CLI for the clip, Shapely 2 for
clipping, repair and boundaries, PyProj only for fusion matching. Versions pinned in
`tools/geo/requirements.txt`; the venv lives outside the repo (`/opt/tools/geo-venv`).
`tools/geo/run_tests.sh` runs pytest with no network (committed fixtures and committed world
files only). The old TS pipeline (`scripts/build-world.ts`) is not called: its rules were ported
line for line instead, so one tool owns OSM → world, and the port is checked against it (G-27).
Why not keep TS: multipolygons, repair, fusion and rasters need GEOS/PROJ, which Python has.

## G-21: One projection, the game's
Every coordinate goes through a port of `GeoProjection` (equirectangular at Anna Nagar,
R = 6,371,008.8 m, +X east, -Z north; TD-2), never UTM or another CRS. The port agrees with the
TS file to 1 cm on 12 reference points from Chengalpattu to the state border
(`tests/fixtures/projection_reference.json`, produced by node from `projection.ts`). UTM 44N is
used only inside fusion to measure overlaps in m²; results go back through `GeoProjection`. The
equirectangular scale error at 50 km from the origin (about 0.4 % north-south distance
distortion near the edges, estimate) is accepted: it's a game, and data stay consistent.

## G-22: The world boundary comes from OSM and is committed
Box 79.95–80.40 E, 12.68–13.60 N ∩ the OSM Tamil Nadu polygon (admin_level 4), plus the sea
east of the coast south of where the border meets it (13.5639 N; north of that the water is
Andhra Pradesh's). Derived once (`cli.py boundary`) and committed as
`data/boundary/world-boundary.geojson` (6 KB, simplified to about 2 m) so builds and tests don't
need the PBF. The northern edge is the state border (13.42–13.56 N depending on longitude), not a
straight line. About 4,500 km² including the sea strip.

## G-23: Global 250 m grid aligned with today's chunks; 10 km region tiles
Chunk (0, 0) sits at (-28365, -57341): today's grid origin moved by whole chunks, so today's
chunk (c, r) is (c + 107, r + 225) with the same centre and identical quantised bytes. Region
tile = 40 × 40 chunks (10 km), `(floor(col/40), floor(row/40))`; 47 tiles have content. A tile
has its own chunk table, road pieces and points, so nothing city-sized is always loaded (today's
single index and roads file would be about 30–50 MB at this size). Roads are cut into pieces at
tile edges (segment midpoint rule, as `roadSpansByChunk`), pieces share end points and carry
`offset`/`total` so dashes stay in step. Matches Foundation's G-6 ("all tiles share one global
chunk grid").

## G-24: Rings are nested boxes ∩ the boundary; ring 0 is today's exact rectangle
Four rings (today's box; city with the airport; suburbs and corridors; rural edges). A chunk is
labelled with the smallest ring overlapping it; a build has `--max-ring`. Ring 0 uses today's
bounds exactly (x -1615..8633, z -1091..11655) and the same "inside" tests, so a ring-0 build is
today's world. The game can stream or gate by ring (load only `ring <= unlocked`).

## G-25: Format 2 files: `world.json` + per tile `tile.json`, `chunks.bin`, `roads.bin`, `areas.bin`
Versioned (`u16 2` after the same magics; readers refuse other versions). Chunk records keep
today's content and add: per building provenance and merged ids, `minHeight`, `use`, archetype
placeholder, roof shape and levels, flags, holes; per area provenance, 23 kinds and holes; a
section list for future data without a format bump. Roads keep class, bridge, tunnel, layer,
surface, sidewalk, maxspeed, width source, ref, lit. Chunks are **packed per tile** (one
`chunks.bin` with an offset table in the file and in `tile.json`): 190 files instead of about
33,000, cheaper for git, the APK and Android storage, and one seek per chunk. Enum tables are
append-only and pinned by a test. Byte layouts: `docs/world-format.md`.

## G-26: Ids and provenance
The u32 game id is kept (it seeds colour and estimated floors exactly like today): way id for
way buildings (build fails at 2^31), `0x80000000 | relation << 3 | part` for multipolygon parts,
`0x40000000+` for fused new buildings. Provenance is `(u8 dataset, u64 id)` per building, area
and road (node ids already exceed 2^32), plus a list of absorbed ids; non-numeric ids (Overture
GERS, plus codes) are indexes into a per-world id table. Tests check provenance survives build,
write, read and fusion.

## G-27: Ring 0 must reproduce today; v2 changes are explicit
`codec_v1.py` (port of `codec.ts`) re-encodes all 1,877 of today's chunks and `roads.bin` byte for
byte. The builder with `v2=False` applies today's rules only; on 23 Nov data it gives 106,622
buildings vs 106,619, 20,724 road pieces vs 20,625, 44,570 trees vs 44,541, equal bus stops,
signals, districts and landmarks (one week of OSM edits apart). The committed world is held to
1 % (buildings, points, height mix) and 2 % (roads, trees) of today's files by a test. What v2
changes on purpose: multipolygon buildings and areas (+364 buildings in ring 0), invalid
footprints repaired with `make_valid` (largest part kept) or dropped and counted, more road
classes (motorway, track, raceway, steps…) and area kinds, the airport, landmarks limited to a
`near` circle (in 4,500 km² another "Kapali…" temple could match first). Slivers stay at today's
12 m² (not the blueprint's 6 m²) so counts stay comparable.

## G-28: Fusion is a separate, tested step with fixed rules (phase 2)
`fusion.py`: STRtree candidates, IoU ≥ 0.5 or containment ≥ 0.8 = same building, small ML
footprints inside one OSM footprint are absorbed, unmatched ones become new buildings labelled by
dataset. Height priority OSM `height` > `levels` > Overture height/floors > Open Buildings median >
estimate; never relabel a non-OSM height as measured. Interfaces (`FootprintSource`,
`HeightRaster`) so the real readers (DuckDB/GeoParquet, a GeoTIFF) drop in; tested on hand-made
fixtures only, nothing downloaded (hosts not allowed yet). It matters: OSM has only 15,345
buildings in rings 2–3 (whole villages are unmapped), and 97.8 % of heights are estimated.

## G-29: The whole world is committed (37.5 MB); rebuilt from a manifest
All four rings come to 37.5 MB in 190 files (ring-0 chunks 5.5 MB, ring 1 14.0 MB, ring 2 2.1
MB, ring 3 0.9 MB, tile files 13.3 MB), under the 150 MB line, so the full world is committed in
`godot-chennai/world/` and no CI step is needed to play it. The PBF, its clip and the venv are
never committed (`data/raw/` is ignored); `data/MANIFEST.json` records URL, size, sha256 and OSM
timestamp. Each refresh rewrites most files (about 37 MB of history per refresh): refresh
deliberately (per milestone, not per commit); move `world/` to Git LFS or a release artefact if
refreshes become frequent or fusion grows it past about 100 MB. Format 2 is about 1.4× today's
bytes for the same box (7.4 MB vs 5.2 MB), mostly provenance (9–18 bytes per building).


## Rules (G-40 to G-49, agent/godot-rules)

### G-40: Rules are typed RefCounted GDScript in the old packages' modules, stepped with game time
`src/missions`, `src/combat`, `src/ai`, `src/game_world` (pure helpers only), mirroring
`packages/missions`, `combat`, `ai`, `game-world` (owner's §9 decision). No autoloads, no nodes,
no scenes: every rule takes `dt` in game seconds and, where it needs it, the game hour from an
injected `GameClock` (Foundation's, `GameLoop.clock`); nothing reads the wall clock. **Why:** the TS rules were pure and fully
unit-tested; keeping them pure keeps the tests exact and lets the game wire them freely.

### G-41: Content tables are baked to JSON from the TS game and loaded into typed classes
`tools/rules/export_content.ts` runs the TS `buildContent` on the same world files and writes
`src/missions/content/content.json` (format `chennai-rules-content`, version 1); `GameContent`
loads it into `MissionData`/`JobData`/`EnemySpot`. Not `.tres`: one diffable generated file, no
uid churn, and the numbers are the TS game's to the last digit. **Why not port `content.ts` now:**
it snaps every place to roads, kerbs, POIs and districts, which needs the Data agent's world
reader. **Revisit** when that reader lands: port the placement and the 5 map tests.

### G-42: Runners return events and emit signals
`update()` returns event Dictionaries in the TS shapes (tests compare them like the TS tests);
each is also emitted as a typed signal (`godot-signals-groups`), so HUD, sound and save listen
without references to the runner.

### G-43: One save file keyed by the Three.js game's localStorage keys
`user://chennai-save-v1.json`; top-level keys `cow-progress-v1` ({completed, money, life}),
`cow-jobs-v1`, `cow-weapons-v1`, `cow-districts-v1`, `cow-hour-v1`, `cow-weather-v1`, each with the
JSON the TS game stored, so a save can be imported 1:1. Written to a temporary file and renamed;
a missing or damaged file is a new game. **Why:** the same progress shape was asked for; one file
is one atomic write.

### G-44: Numbers are bit-faithful to the TS rules
Doubles everywhere (positions as `{x, z}` Dictionaries, never 32-bit `Vector2`), `Math.round`
as `floor(x + 0.5)` (`RulesMath.js_round`), stable sorts where TS sorted, and mulberry32 ported
bit for bit (`SeededRandom`, checked against node's output). **Why:** the ported tests assert the
TS numbers; a share auto shift replays the same crowd for the same save.

### G-45: Combat is the TD-27 redesign; TD-25 `Strikes.ts` is superseded
`feat/godot-chennai` has the TD-25 strikes (wind-up and wall-aware knock-back on the old
`Combat`); `agent/combat-redesign` (TD-27) branched before it and does the same jobs with its own
wind-up, stun and knock-back stopped by walls, plus block, dodge, combos and lock-on. Porting both
would give two wind-ups; TD-27 is the newer design the coordinator named. `Combat.hurt` (TD-29) is
added.

### G-46: The wanted level merges TD-28 and TD-30; TD-29 adds no crime
`Wanted` is `agent/police-tuning`'s rules (heat before stars, witnessed stars, police crews) plus
`agent/carjacking`'s `carjacking` crime (3 points, at least a star, every take counts).
`agent/crash-ejection` only adds crash damage (`Combat.hurt`); crashing into things is no crime.

### G-47: TD-28's police crews finished as a pure `PoliceFleet`
In the TS game the crew, abandoned-car and dispatch rules lived in `Police.ts` next to models and
routing, tested only in the browser. `PoliceFleet` holds them as data and rules (crew, out,
abandoned, the abandoned cap and which car makes way, deploy and recall conditions), using
`Wanted.crew_left`/`officers_to_deploy`; the game supplies sight and distances. 8 new tests.

### G-48: The rules tests run in Foundation's runner (G-8)
`tests/unit/rules/test_*.gd` extend `rules_test.gd`, a `TestCase` with the comparison helpers
the ported TS tests need (deep equality with ints equal to floats, `toMatchObject`,
`toBeCloseTo(digits)`). One GDScript case per TS `it`, same numbers. (Before the merge they had
a runner of their own; it was removed once Foundation's existed.)

### G-49: Optional values are sentinels; names are snake_case; event names stay as in TS
`-1`, `""`, `{}` or `null` stand for TS `undefined` (documented per field). Methods and fields are
snake_case (GDScript style); event `type` strings and their keys keep the TS names so the game
logic reads the same as the TS game's.

## Sound and environment (G-80 to G-89, agent/godot-ambient)

### G-80: No synthesis while the game runs; every sound is a file
The Three.js game synthesised everything live with Web Audio. In Godot that means GDScript per
sample into an `AudioStreamGenerator`: measured here at about 2 µs a sample for one engine voice
(4.5 % of a desktop core per voice at 22.05 kHz; an Adreno 613-class phone CPU is 4-5× slower, so
four engines and the ambience would take a whole core), and rendering the full set once takes
7.5-11 s. So the game only plays files through Godot's mixer (C++), and the owner's decision of
23 Nov (real recorded sounds) fits the same path. `AudioStreamGenerator` is not used.

### G-81: Synthesised stand-ins, rendered offline, for whatever has no acceptable recording
`tools/audio/render_standins.gd` renders the TD-26 designs (`SoundProfiles`, `Synth`: firing
frequency = rpm / 60 × cylinders / 2, the horns' notes, the beds) into `assets/audio/standin/`,
deterministically (seeded noise), CC0 own work. It never overwrites a recording, and a kind whose
engine has recorded loops gets no synthesised loops. Tests render the same designs and measure
them (horn notes, the auto's double tap, wet steps).

### G-82: One manifest for every sound file, with its provenance
`assets/audio/manifest.json` maps an id (`engine.car.loop.1.off`, `horn.auto`, `bed.rain`…) to
its file, what it is (engine loops: rpm and load), `source` (`recording` or `synth`), licence,
author, URL, original file name, edits and measured RMS. `SoundLibrary` reads it and starts
threaded loads at boot. Engine loops are 16-bit mono WAV (imported as QOA, sample-accurate
loops; tests read the source WAV); everything else is mono 22.05 kHz OGG Vorbis q3. Licences:
CC0, public domain or CC-BY only; NC, ND, Sampling+, RemArc and unknown are refused by a test, as
is any audio file without a manifest row and an `assets/LICENSES.md` row.

### G-83: Sample-based engines: loops at rpm points, crossfaded and pitch-shifted
Each kind (car, premium, race, auto, bike, thumper, bus, ambulance) has loops at three or four
rpm points (stand-ins: off-load and on-load at each). At any rpm the two neighbouring points
play, pitch = rpm / point rpm (0.5-2.5), crossfaded with equal power; the accelerator crossfades
off-load into on-load. Every loop is a whole number of firing periods with a crossfaded wrap, so
pitch-shifting keeps the putts in time and nothing clicks (tested: a full rev sweep is no rougher
than the voice held still). Revs follow the HUD's gear rule (`engine_rpm`); a gear change dips
the level for 0.15 s with a clunk; start and stop are one-shots; a single's lope is a pitch wobble
at idle. Players run only while their gain is above zero. Traffic: the nearest three vehicles
within 45 m, each an `EngineVoice` of `AudioStreamPlayer3D`s at the vehicle (inverse distance from
5 m, Godot's air-absorption filter for distance dulling, faded over the last quarter).

### G-84: Four buses, Three.js levels, glue and limiter on Master
Vehicles 0.55, World 0.495, Ambience 0.4675, UI 0.44 (master 0.55 × the old bus gains) into
Master with a 4:1 compressor at -16 dB and a hard limiter at -1 dBFS (`default_bus_layout.tres`).
Ambience has a low-pass that closes to 1.4 kHz inside a vehicle. Bed levels are set against the
idling hatchback (evening rush 3-10 dB under it, rain about as loud as the rush, sea a little
under, crickets well under) and tested from the manifest's measured RMS. SOUND on/off mutes Master
and is saved in the save file (`SaveStore`, key `cow-sound-v1`, "on"/"off" as the TS game).

### G-85: Recordings from Wikimedia Commons, cut and matched by a script
Sources (owner, 23 Nov): Wikimedia Commons through the MediaWiki API (search, categories,
`imageinfo` for licence, author and URL) and OpenGameArt; no Freesound. Downloads from
`upload.wikimedia.org` are rate-limited from this environment (HTTP 429, `Retry-After: 600`), so
they are fetched slowly, one file per window. `tools/audio/import_recordings.py` (numpy, ffmpeg)
cuts the pieces listed in `tools/audio/recordings.json`: engine loops on whole firing periods
measured by autocorrelation, RMS matched to the stand-in each replaces (the mix was tuned on the
stand-ins), then writes manifest and licence rows. CC-BY-SA is avoided: the only koel and house-crow
recordings on Commons are CC-BY-SA, so the birds stay synthesised (listed in the handoff).

### G-86: Day and night as numbers (`Lighting`), applied cheaply (`CityEnvironment`)
`Lighting.at(hour, rain)` is `lighting.ts` (same keys, sun path, rain overcast), unit-tested.
`CityEnvironment` applies it when the hour moves half a game minute or the rain changes: sun or
moon (`DirectionalLight3D`), flat ambient colour (no sky radiance or reflections on the phone
budget), a small sky shader (gradient, glow, sun and moon discs), ACES with the look's exposure,
and **exponential** fog in the horizon colour reaching ~89 % at 340 m (thicker at golden hour and
in rain) so the streaming edge melts away. Depth fog was tried first: the Compatibility renderer
draws none. Light energies are the TS intensities × 0.32 (sun) and × 0.55 (ambient), tuned on the
screenshots.

### G-87: Weather is an autoload; wetness is a global shader parameter
`Weather` (autoload): clear or rain, fading over 2.5 game seconds on `GameLoop.ticked`, saved as
`cow-weather-v1`. It publishes `city_wetness` (and `CityEnvironment` publishes `city_night`) as
global shader uniforms declared in `project.godot`, so road and wall shaders can darken and gloss;
`CityEnvironment.register_wet()` does the same for `StandardMaterial3D`s. Rain is the TS
`RainView`: one mesh of quads wrapped round the camera in the vertex shader, measured one extra
draw call (12 → 13 in the test world, Compatibility) and none when dry.

### G-88: Lights and shadows on the phone budget
Shadows: one orthogonal directional shadow, 40 m from the camera (it follows the player), 2048
atlas on mobile. Street lights: every lamp head is one instance of an emissive MultiMesh (one draw
call); only the six nearest lamps get a real `OmniLight3D` (sodium, no shadows), re-picked four
times a second. The world agent supplies lamp positions with `street_lights.set_lamps()`.

### G-89: One clock: `GameLoop.clock`
Foundation's `GameLoop` owns game time and the time of day (`GameClock`: `hour`, `label()`,
`next()`, `text()`); the environment, the ambience, honking by hour and the missions all read it.
This branch adds no clock. HUD and pause hooks: `GameLoop.clock.text()/next()`,
`Weather.label()/toggle()`, `Sound.label()/toggle()`.

## Models (G-30 to G-39)

### G-30 Vehicles, aircraft and trains are Blender scripts; the scripts are the source
`tools/blender/vehicles/` holds `vkit.py` (shared kit), `cars.py`, `aircraft.py`, `trains.py`,
`port_road_vehicles.py`, the copied Three.js sources in `road/`, and `build_all.sh`. The GLBs and
manifests in `assets/{vehicles,aircraft,trains}/` are committed outputs. Running the scripts again
rebuilds the same models: nodes, counts and manifests are identical, although a few files differ
by a few bytes from run to run. Every design is original: no real makes, badges, grilles, airline names or
liveries, railway or metro logos, lettering or real numbers (TD-18, brief §11). This follows the
Three.js pipeline (`vehicles.py`, `auto_rickshaw.py`), with its lofted-shell method kept.

### G-31 One frame for every model (TD-2)
Metres, +Y up, front towards -Z, +X right, ground or rail top at y = 0. Cars have their origin
between the axles, aircraft on the ground below the main gear or rotor mast, train cars at
mid-car on the rail top. Moving parts are separate nodes with their origin on the axle, hinge or
pivot. The manifest gives each one's axis and range in the Godot frame. Anchors (seats, grips,
cargo, front marker) are empty nodes.

### G-32 Materials: one palette atlas, a paint material, one livery per type; no vertex colours
Fixed colours are cells of a shared 512 px palette (albedo, metallic-roughness, emission),
mapped by UV, so a mesh node costs one draw call for the atlas, plus one for `paint` and one for
its livery where it has them. The body colour is the `paint` material, recoloured at run time from
the manifest's `paints`. Trains get one 512 px livery each and the airliner one 1,024 px livery,
with windows and doors painted in (research note). There are no vertex colours (the MPFB lesson,
§7) and no transparent glass (fill rate on the Adreno 613).

Train LOD0 bodies (G-32 addendum) are built from panels with real openings (recessed windows,
frames and bars, doorway vestibules, louvres) and roofs drawn with the atlas `roof_grey` role.
LOD1 and LOD2 keep painted windows from the same window lists, so the LODs line up.

### G-33 LODs as separate GLBs with distances in the manifest
`<name>.glb`, `<name>_lod1.glb` and `<name>_lod2.glb`, as in the Three.js layout (`_lod1`). The game
can load only LOD1 for traffic and switch the rest with visibility ranges. Cars switch at 28 m,
trains at 60, 300 and 900 m, the light aircraft and helicopter at 40, 250 and 2,000 m, the
airliner at 90, 600 and 4,000 m. LOD2 drops wheels and bogies.

### G-34 A JSON manifest per model keeps the old game's vehicle data model
It records size, mass, LODs, wheels, steering, doors (hinge, axis, open angle or slide), seats,
grips, cargo, pivots, collision proxies, paints, handling (`VehicleSpec`-shaped, chassis frame with
`groundBelow` unchanged), flight values, train formations and licence. Collision lives in the
manifest as simple boxes, capsules and cylinders, not as meshes in the GLB, so vehicle bodies get
shapes without an importer's static bodies.

### G-35 No glTF Transform or meshopt step for Godot
The Three.js game compressed with meshopt and WebP because its GLBs were embedded in the APK.
Godot imports a GLB into its own mesh and texture resources and compresses textures for the GPU
(ETC2/ASTC) on import. The export ships those resources, not the GLB, and a meshopt-compressed
GLB would need the extension on import. So the GLBs stay as Blender writes them. The repository
holds 8.5 MB of them in all, and size on the phone is decided by import settings.

### G-36 The Three.js road vehicles come from the sync, into `assets/vehicles/legacy/`
One source of truth: `tools/sync_from_threejs.py` copies the five vehicles' GLBs and LOD1s byte
for byte into `assets/vehicles/legacy/` (as it does for `assets/people/legacy/`), and its
`--check` covers them. `assets/vehicles/` itself holds only the new models, which the sync never
touches. `port_road_vehicles.py` no longer copies anything. It checks that the synced GLBs are
there and writes a manifest beside each, holding the data the old game keeps in code: wheels,
handling, hip points, poses, grips, door hinges, passenger doors, cargo anchors and the
ambulance's clear box. Each manifest records the overall measured size and the documented body
size. The model agent's earlier copies were byte-identical and were dropped. The old source
scripts stay in `tools/blender/vehicles/road/` for reference. These vehicles are interim: a Tamil
Nadu road-vehicle redesign replaces them.

### G-37 Model tests read the files with GLTFDocument, in the project's runner
`tests/models/model_checks.gd` (`ModelChecks`, typed under the project's strict warnings) is run by
`tests/unit/test_vehicle_models.gd` in `./run_tests.sh` and CI, one assertion per check. It reads the
GLBs with GLTFDocument as they are, with no dependence on import settings, and handles both
`MeshInstance3D` (in the project) and `ImporterMeshInstance3D` (outside one). It checks every
manifest against its GLBs: triangle budgets per kind and LOD, manifest counts equal to the
measured ones, node names, the frame (size, ground, front marker or steered wheels at -Z),
wheels on the ground or rail at their axles, hinges and pivots at their origins, no vertex
colours, texture sizes, and the texture contents: each embedded palette is checked against
`palette.json` cell by cell, and each manifest's `texture_samples` texel is read back from the
images in the GLB. This was added after a line-up render was taken while a diagnostic livery
build (with a bright green roof) was on disk; the committed files were right, but nothing would
have caught a wrong texture.

### G-38 Liveries: invented colours; real colour families for trains only, without marks
The cars, race car and aircraft use invented colours. The airline has white, deep teal, coral and
a disc emblem, with no name or registration. The race car has no team, sponsor or number (the
game draws a number on the roundel). Trains use the real colour families the research note
proposes (Chennai EMU green and cream, AC EMU white and blue, WAP-7 red and cream, Vande Bharat
saffron and grey) with no logos, lettering or numbers. Closer liveries are the owner's decision.

### G-39 Handling and flight numbers are starting values
The premium cars are faster and grippier than the hatchback (saloon 40 m/s, SUV 35, coupé 48, race
car 70). The aircraft have speeds and masses close to real types of their class. All of them are
estimates for Phase 2 and Phase 6b tuning, not measurements, and the manifests say so.

## Tamil Nadu road vehicles (G-90 to G-99, agent/godot-tn-vehicles)

### G-90 Real vehicles as references only: look, model by script, never ship the picture
Photographs (Wikimedia Commons) and 3D model thumbnails (Sketchfab) of real Tamil Nadu vehicles
are looked at for proportions, part layout and colour families. They stay in a scratch folder,
are listed with their licences in `docs/vehicles.md`, are never committed, used as textures or
traced. The geometry is original, by script (`tools/blender/vehicles/road/`). No downloaded
mesh is imported: the CC-BY models found are 2k to 1.6M faces, carry real makers' badges and
operators' names, and would need the same rebuilding to reach the phone budget.

### G-91 No marks: makes, operators, emblems, route numbers and registrations stay out
No make, badge, maker's name or a make's grille shape; no operator name (MTC, TNSTC, SETC,
private operators), emblem, route number or government mark; no red cross or star of life on
the ambulance (protected or registered marks); plates blank (yellow for commercial vehicles,
white for private cars, as in India) for the game to draw invented numbers. Fleet numbers are
invented and painted on bus fronts and rears only. Destination boards carry real place names
(Tamil first, English below), drawn by the game from the manifest.

### G-92 Budgets: Tamil Nadu vehicles as cars, buses 15k / 3.5k / 600
Autos, the share auto, the goods carrier, the Indian cars and the van ambulance use the car
budget (12k / 3k); buses 15k / 3.5k / 600 with a third LOD (40, 250, 900 m). The legacy
Three.js auto, ambulance and bus keep their measured counts by name (`LEGACY_BUDGETS`). All the
new models land well under: autos 4.9k to 5.6k, cars 7.6k to 9.7k, buses 8.9k to 10.6k at LOD0.

### G-93 Liveries: real colour families with invented layouts, checked by the tests
Each bus has one 512 px painted livery; the sides share its upper part (u along the bus), the
front and rear the lower part, so art reads the same on both sides and text appears only on the
front and rear. Colour families: Chennai city bus cream with maroon bands; low-floor white over
red-orange; state-transport intercity green with yellow bands; private mofussil white with
bright invented sweeps; school bus golden yellow with the brown band; autos yellow with a
black hood. `texture_samples[].family` and `paint_family` in the manifests name the family and
`ModelChecks.in_family` checks hue, saturation and value ranges.

### G-94 The redesigned hatchback, auto, ambulance and bus keep the old riding data
`assets/vehicles/hatchback`, `auto_rickshaw` and `ambulance` take the Three.js models' places
with the same handling numbers, and the auto and ambulance with the same wheel positions, hip
points and pose, so Phase 2 can port the old riding and physics tests unchanged. The old models
stay in `assets/vehicles/legacy/` (G-36). The city bus replaces the old bus with real Tamil Nadu
proportions (axles ±2.75 m, 1.08 m floor) and the old handling numbers.

### G-95 Bus anchors: every seat, the conductor, rails, kerb points and boards are nodes
Buses carry `seat_driver`, `seat_conductor` and one `seat_rNN_<side><n>` per passenger seat,
`grip_rail_*` on the ceiling rails and `grip_door_*` on the stanchions, `standing_area`, and
kerb points `stand_door_*` where passengers wait and alight. Exit and kerb points are listed under
`exits` and checked to lie on the ground beside the vehicle. Destination boards are separate
nodes (`dest_front`, `dest_side`, `dest_rear`) with size and facing in the manifest.

### G-96 Handlebar steering turns the fork and mudguard too
On the autos the `steering` node holds the handlebar, column, fork, front mudguard and (on the Chennai auto) the headlamp, turning
about the column axis in the manifest; the game also turns `wheel_front` about Y. Grips are at the
handlebar ends (the Three.js auto's hand points).
## Player: on foot, figure, camera, touch controls (G-60 to G-69)

## G-60: The player on foot is a kinematic cylinder at the fixed step (TD-6)
`PlayerController` (`src/player/player_controller.gd`) is a `CharacterBody3D` moved with
`move_and_slide` in `_physics_process` at 60 Hz (G-2). The movement rules are the Three.js
`PlayerController`'s, unchanged: walk 2.4 m/s, run 6.2 m/s (× `run_scale`), the stick runs past
82% of its travel, speed eases towards the stick at 10/s (35% of that in the air), gravity
24 m/s², jump 7.2 m/s (apex 1.08 m), fall capped at 40 m/s, turning 12 rad/s towards the travel,
movement relative to the camera's yaw. The Rapier character settings carry over: steps and kerbs
up to 0.35 m are climbed (`_step_up`: up, across, down onto a walkable top), floor snap 0.3 m,
slopes up to 50°. The body is an upright **cylinder** 1.75 m × 0.32 m, not a capsule: its flat
base can stand on a kerb's edge once lifted over it, while a capsule's round base slid back off
a 15 cm kerb in Jolt. It reads a `PlayerInput` (stick, jump, run, camera yaw) and knows no
device, so tests, touch, keys and later AI or cutscenes drive it the same way.

**Hooks.** Vehicles: `enter_vehicle(vehicle, seat)` turns collision off and makes the body
follow the seat node each step; `exit_vehicle(feet, yaw)` puts the player back on foot; signals
`entered_vehicle`, `exited_vehicle`. Combat: `knock(push)`, `facing()`, `figure`,
`controls_enabled`; signals `jumped`, `landed`.

## G-61: Locomotion retargeted in Godot at load, on plain data
The clips of `locomotion.glb` (a hierarchy of joint nodes; Mixamo and T-pose until G-100, now
our CC0 clip rig on MPFB's A-pose skeleton) are retargeted to each MPFB character (A-pose Skeleton3D) by `Retarget.run`, a port of the
Three.js `retarget.ts`: each bone's model-space rotation away from rest on the source, applied to
the target's rest; limbs first turned to point the way the source's do; **hands aligned by their
whole frame** (along the middle finger and across the knuckles) and each finger joint after the
joint above, so no wrist bends in (§7). Bones are matched by plain name (`BoneNames.plain`:
`mixamorig:X`, `mixamorig_X` (Godot's import), `mixamorigX` → `X`); the skeleton keeps its own
names in the track paths. It works on plain data (`RigData` read from the Skeleton3D or the
joint nodes on the main thread), so it runs on a worker thread (`BackgroundTask`): about 0.25 s
for the player on a desktop. Results are cached per skeleton (`LocomotionClips`), as the Three.js
`clipCache`. Not baked to files: new cast members need no extra step, and the cost is once per
skeleton in a loading screen. Clips play in an `AnimationTree` (blend tree: three clips, a
`TimeScale` each, two `Blend2`) advanced manually in the physics step, so the post-steps below
see the pose of this step and tests are deterministic.

## G-62: Soles planted per clip and every step, measured on the mesh
At retargeting, each frame's hips are raised or lowered so the lowest **sole vertex** stays at
its rest height (`SoleSet`: vertices bound mostly to a foot bone, the lower 45% of the feet, CPU
skinned with their bind poses: all 3,002 of the player's sole vertices, not a sample, the
Three.js lesson of a 7 cm sink). At run time (`HumanFigure`, the player: `plants_feet`; everyone
else only during a gait blend) the hips are moved every step so the lowest sole is exactly on
the ground, both ways, which also holds through the 0.22 s blends (8.5 cm sink in Three.js).
Only candidates are skinned per step: the 4 lowest of each baked frame plus the support points
of each foot part in 200 directions (a foot part turns almost rigidly, so its lowest point is
one of them); tests measure every foot vertex. After the clips, each upper arm is turned in
(9° idle, 8° walk, 10° run by gait weight, never below 4° out), as `armSettle.ts`. MPFB's
black vertex-colour channel is never used as albedo.

## G-63: The player's model comes from a people manifest
`PeopleManifest` reads the `people.json` schema (`{"people": [{"id", "file", "heightM", ...}]}`)
shared by the legacy cast and the new cast; files resolve beside the manifest (the legacy
`people/x.glb` resolves to `x.glb`). `PlayerRig.load_figure(manifest, id)` draws any person as
the player (any rig whose bones have the Mixamo names); with none, the default is the Three.js
`player.glb`, scaled to 1.75 m. The figure faces -Z (the model is turned round; glTF faces +Z).

## G-64: Physics layers
Layer 1 world (ground, buildings, kerbs, poles), 2 player, 3 people, 4 vehicles (bits 1, 2, 4,
8; constants on `PlayerController`). The player scans world, people and vehicles; the camera's
view is blocked by world, people and vehicles, never the player. Systems added later take
these bits; when a shared `src/physics/` module exists the constants move there.

## G-65: Orbit and chase camera that eases round thin obstacles
`FollowCamera` (port of `FollowCamera.ts` plus `chennai-game-design` §5): drag turns yaw and
pitch (0.0055 rad per UI unit, pitch −0.2…1.15); follows the feet + 1.5 m with
`1 − exp(−14·dt)` smoothing (softer height in a vehicle), snapping on the first step and after
8 m jumps; looks ahead along the velocity (0.15 s of travel on foot, 0.3 s in a vehicle, at most
7 m, eased at 2.5/s, held off for 1.5 s after a drag); `chase()` trails the travel direction and
adds up to 1.4 m and 7° at top speed. Collision: a 0.22 m sphere swept from the focus. If the
obstacle is **thin** (the wanted camera place is free and a sweep back from it meets the obstacle
within 0.8 m, as a pole or a person) the camera eases in at 2.5/s instead of snapping and eases
out at 4/s when the view clears; a **wall** (anything thicker, or the wanted place inside
geometry) pulls it in at once. Whatever the easing, a final check never leaves the camera inside
a collider. It runs in the physics step after the player moves (priorities: rig −10, body 0,
camera 100), so following the 60 Hz body cannot jitter at 60 fps. If Foundation later turns on
physics interpolation, the camera should follow `get_global_transform_interpolated()` in
`_process` instead.

## G-66: Touch controls track every finger themselves
`TouchControls` (`src/ui/touch_controls/`, a `CanvasLayer`) handles `InputEventScreenTouch` and
`ScreenDrag` in `_input` by touch index, so the stick, the look drag and a button work at the
same time (Godot's GUI focus is single-pointer). Layout (UI units, 915×412 base): floating stick
(56 radius) where the thumb lands on the left 45%, resting bottom-left; JUMP (80) in the
bottom-right corner lifted clear of the HUD's OSM credit; RUN (70) to its left along the
thumb's arc, 16 apart; the rest of the screen is the look zone. Buttons of 70 or more stay at
least 48 px on a 640×320 screen (scale 0.7). RUN is a switch (a thumb cannot hold it and steer
the camera): tap to run, off when the stick is let go; a full stick runs too. Inside a
`SafeAreaMargin`. The mouse drives the same code through `emulate_touch_from_mouse`.

## G-67: `PlayerRig` is the on-foot unit the composition root adds
`PlayerRig` (Node3D) owns the body, the camera and the touch controls and, each physics step
before the body moves, turns touch and keys into a `PlayerInput`. Keyboard for desktop testing:
WASD/arrows (walk pace), Shift run, Space jump; the actions (`player_*`) are added to the
InputMap at run time when missing, so `project.godot` needs no edit. `reads_devices = false`
hands control to code (tests, cutscenes).

## G-68: The player's test ground until the city lands
`PlayerTestGround` (`src/player/player_test_ground.gd`) adds to Foundation's test world a long
wall and a corner, a 15 cm kerb, a 30 cm step, a 60 cm ledge, two 18 cm street-light poles and
a person-sized post, and a `PlayerRig`. Tests and `tests/tools/player_screenshot.gd` use it;
the World agent's streamed city replaces it in the game.

## Cast (people), G-10 … G-19

### G-10: One GLB per person, both LODs on one skeleton, clips inside
Each person is `assets/people/<id>.glb`: a `Skeleton3D` with two skinned meshes, `Body` (LOD0,
at most 10,000 triangles) and `Body_LOD1` (at most 3,500), the same two materials (`Skin`,
`Outfit`, 512 px each) and an `AnimationPlayer` with five clips. The game shows one mesh at a
time by distance (`visibility_range_end`/`begin` at 30 m with a little hysteresis; the value is
in `people.json`, `lods[].until/from`). Why: one skeleton and one AnimationPlayer drive both
LODs (no second skeleton to keep in step), textures are stored once, and the LOD swap is a
visibility change. Cost: a far-only crowd still loads LOD0 (~0.3 MB of vertices per person).
The Three.js version used separate `_lod1.glb` files; the manifest records mesh names instead.

### G-11: Clips are baked per person in Blender, not retargeted at run time
idle, walk and run came from the Three.js game's `locomotion.glb` (Mixamo, T-pose rest); since
G-100 they come from a CC0 library (Rigify rest, any rest works: the source's own rest rotation
is divided out; G-104 for how they are eased). They are retargeted onto each person's own MPFB A-pose skeleton in
`tools/blender/cast_animation.py`, then exported with the person. Method: spine, neck, head and
legs take the source's world-space rotation away from its rest onto the target's own rest (both
rest upright); shoulders, arms, hands and fingers are first aligned with a **full frame** (bone
direction plus a second axis: palm index-to-pinky line for hands and fingers, forward for arms),
so wrists keep their twist (the Three.js version bent every wrist ~70° before this); upper arms
are then turned 9° in towards the body, and in idle the thighs 7° in (the Mixamo idle stands wide
on top of MakeHuman's open rest). Why bake: every person has different bone lengths and rest
angles; baking gives exact per-person clips and the game needs no retarget code. Cost: ~60 KB of
animation per file.

### G-12: Soles planted per frame when baking, and at run time during blends
Each baked frame moves the hips so the lowest sole vertex of the real mesh (shoes and sandals
included, skinned with its own weights; only vertices moved mostly by a foot or toe bone, so a
saree hem or a trouser cuff near the floor never lifts the feet) is at 0. A cross-fade between
two planted clips still dips a sole up to 7.7 cm (measured: worst over the cast), so
`assets/people/sole_plant.gd` re-plants at run time from up to 96 sole vertices (call `apply()`
after the animation update; near people only). Tested on the imported scenes: soles within 2 cm
of the ground in idle, walk, sit and talk, within 2.4 cm in the run (between two baked frames
where the supporting foot changes), and within 1 cm through 0.22 s blends between idle, walk,
run and talk. Floor-length hems end 4.5 cm above the ground so they stay clear in blends.

### G-13: sit and talk are authored by script; posture, hands and loops fixed in the bake
No CC0 sit/talk clips were available offline; both are written in `cast_animation.py` from the
retargeted idle pose: sit (thighs forward, shins down, hands placed on the thighs by a two-bone
IK per arm, slow breathing, 4 s loop) and talk (idle twice over, right-hand beats, left hand
joining, nods and a head turn, 5 s loop). Original work, CC0. `seatHeightM` in the manifest
gives the seat height for benches and seats. Review round (24 Nov): every clip takes most of the
Mixamo clips' forward stoop out of the spine and levels the head (relative to MakeHuman's rest),
turns the upper arms in by clip (idle/talk 11°, walk 7°, run 5°), and replaces the clips' clawed
fingers with relaxed ones (rest pose plus 8–16° per joint towards the palm; a loose fist when
running). The five clips loop: `tools/blender/people_import.py` writes `settings/loop_mode = 1`
into each `.glb.import`, so the game needs no import script.

### G-14: No vertex colours anywhere
MPFB meshes carry a black vertex-colour channel; the exporter drops all colour attributes
(`export_vertex_color="NONE"`) and the tests check that no surface has `ARRAY_COLOR` and no
material has `vertex_color_use_as_albedo`.

### G-15: Plain float geometry, WebP textures
Godot 4.7.2 refuses `EXT_meshopt_compression` and `KHR_mesh_quantization` (checked headless:
"required extension … is not supported"), so the Three.js pipeline's meshopt step cannot be
used. `tools/blender/optimize_people.py` runs glTF Transform dedup, prune, resample and WebP
(quality 85; Godot reads `EXT_texture_webp`). About 0.8 MB per person, 57.7 MB for the 70; Godot recompresses
textures to ETC2/ASTC on import for Android.

### G-16: People tests read GLBs with GLTFDocument at run time
`tests/people/test_people.gd` loads each file with `GLTFDocument.append_from_file` (the
importer's own parser, same `mixamorig_X` bone names), so it needs no `--import` step and runs in
a throwaway project (`tools/run_people_tests.sh`) or in Foundation's project unchanged (it reads
`res://assets/people/`). All timing is game time: clips are sampled with `seek()`, blends advanced
with `AnimationPlayer.advance()`.

### G-17: The boards are the casting list; 70 people for all 74 phase-2 figures
Phase 1: one person per figure of `phase1-20-characters.webp` (20). Phase 2: the board shows 74
figures (two couples) under "30 Male + 30 Female". The 20 phase-1 people play their matching
phase-2 figures (`alsoFigures`), 50 new people play the rest, so every figure is played. Four
figures drawn as men are cast as women (Doctor, Teacher, Bank Employee, Sanitation Worker);
**the owner decided on 23 Nov 2026 to keep them as women**, and their `note` says so. The ten
figures first left out were built at the owner's request in the same round: 70 people, 40 men
and 30 women. Every manifest entry records board, figure id and label.

### G-18: Children are marked and kept out of harm by data
`age: "child"` (under 13) and `child: true`; their roles are limited to `school`, `passenger`,
`family` and `play` (checked by the tests). `play` (the cricket boy, owner's request) means a
child at play only inside a safe play area (park, beach, school ground) with no traffic,
vehicles, police or fights. The game must never cast a child as a street pedestrian, enemy,
driver or anyone who can be hit; teens likewise stay out of combat casting.

### G-19: One shared skeleton, MPFB `mixamo`, A-pose rest
52 bones, Godot names `mixamorig_<Bone>` (the importer turns `:` into `_`), identical names and
hierarchy in all 70 files (tested). Rest pose MakeHuman A-pose, metres, soles at y = 0, facing
glTF +Z. Clips from elsewhere must be retargeted to this rest (or baked by the Blender script).


## Cast: open locomotion (G-100 …)

### G-100: idle, walk and run are CC0 (Quaternius' Universal Animation Library), not Mixamo
**Owner, 24 Nov 2026: the whole game must be open.** The Mixamo clips (Adobe's terms) are
replaced everywhere by three clips of Quaternius' **Universal Animation Library, Standard**,
CC0 1.0 (the pack's `License.txt`; OpenGameArt lists it as CC0, author quaternius):
`Idle_Loop` → idle, `Walk_Formal_Loop` → walk, `Jog_Fwd_Loop` → run. sit and talk stay our own
(CC0). Only this one clip set is used; its licence evidence is in `assets/LICENSES.md`.
- **The cast:** `cast_animation.py` reads the library's Godot GLB (Rigify `DEF-*` bones renamed
  to our `mixamo` names, `UAL_BONES`), divides out its rest rotations, and keeps every earlier fix
  (full hand frames and each finger joint, arms in, upright spine and level head, relaxed
  fingers, foot-only sole planting, loops). Changes for this library are G-104.
- **The player:** `assets/animations/locomotion.glb` is no longer copied from the Three.js game
  (removed from `sync_from_threejs.py`); `tools/blender/characters.py --locomotion` writes it: a
  skin-less MPFB `mixamo` skeleton (`it-professional-m`, an average adult man of the cast)
  carrying the same baked clips under the same names, without the cast's fixed arm turn-in (the
  player module settles arms itself). `LocomotionClips`/`Retarget` read it unchanged.
- **Not committed:** the library itself; rebuilding needs `universal_animation_librarystandard.zip`
  from opengameart.org (hash in `assets/LICENSES.md`), its Godot GLB at `$UAL_GLB` or
  `/opt/tools/ual/AnimationLibrary_Godot_Standard.glb`.
- **Clip speed fixed on the way:** the Blender scene ran at its default 24 fps while keys were
  placed one per 1/30 s, so every baked clip (before this change too) played 25% slow; the scene
  now runs at the bake rate (G-103).

### G-101: The licence test recognises Mixamo motion, not only the word
`tests/unit/test_asset_licences.gd` fails if any licence row, manifest, text file or glTF JSON
under `assets/` names Mixamo, **and** if any idle, walk or run in any GLB under `assets/` moves
like the Mixamo clips. `tests/support/gait_fingerprint.gd` reduces a clip to joint angles on joint
positions only (knee flexion and thigh pitch per leg, elbow flexion per arm, 24 phases of the
loop), so rest poses, bone names and renaming do not matter, and compares at the best phase shift
and either foot first. The reference is the old `locomotion.glb`'s idle, walk and run as
fingerprints (numbers, not the clips). Measured: the Mixamo-era cast, retargeted, eased and
re-baked, sat 2.1-5.9° from the reference; the CC0 clips sit 10° and more away (the report in
`docs/handoff.md` has today's closest value); the limit is 7°. `tests/tools/gait_fingerprints.gd`
prints fingerprints and distances for any GLB files (how the limit was chosen).

### G-102: Planting on what the game skins
Two faults kept soles off the ground, found with the jog (its flight phase and landings):
- **Loose vertices.** Deleting the skin hidden under clothes leaves vertices with no face;
  Blender's sole sampler planted on them, the glTF exporter drops them, so in the run the real
  sandal hung 3.6 cm up for 0.1 s twice a loop. The sampler now takes only vertices of faces,
  with the four largest weights normalised as the exporter writes them.
- **Run-time candidates.** `sole_plant.gd` took only vertices with one foot bone at ≥ 0.5 weight,
  missing the ball of the foot (shared half and half by the foot and toe bones, the lowest point
  at toe-off), and subsampled the rest-lowest vertices. It now counts foot and toe weights
  together and starts from each foot part's support points (extreme vertex in 25 directions
  round straight down), then fills the 96 points with the rest-lowest. Worst blend error over the
  cast: 0.014 → 0.004 m (the Mixamo-era cast: 0.010 m).

### G-103: Clips keyed from 0 s, the run at 60 fps, imported at 60 fps
- Keys now start at scene frame 0: from frame 1 every glTF clip started at 1/30 s and Godot held
  its first pose an extra frame each loop (a small hitch; loop lengths were 1/30 s long).
- The run's landings drop the hips ~6 cm in 1/30 s, so linear keys at 30 fps sank a sole 2.5 cm
  between two planted frames: the run is baked at 60 fps (`CLIP_FPS`), the scene runs at 60 fps
  with linear keys (the optimiser's resample drops the redundant samples of the 30 fps clips).
- Godot re-bakes glTF animation at the import option `animation/fps` (30 by default), which
  undid the 60 fps keys; `tools/blender/people_import.py` sets 60 for every person and for
  `locomotion.glb`. Cost: the imported scene of a person grows ~3% (750 → 774 KB, Godot's
  optimiser removes linear keys); the GLBs did not grow.

### G-104: Making the CC0 clips read as Chennai pedestrians
Review renders showed the library's style does not fit as it is; each change keeps the tests:
- **idle:** its bent-knee "ready" stance is taken 75% back towards rest (legs), its ~17° wrist
  flex half way back, thighs 4° in.
- **walk:** `Walk_Formal_Loop`, not `Walk_Loop`: the plain walk holds both hands bent up in front
  of the belly (it read as holding the stomach, also with the elbows eased 60% straighter).
- **run:** the jog crouches into a long lunge that stretched sarees, veshtis and lungis into
  sheets: 35% of its leg motion is taken back towards rest, the arms are turned 12° in and an
  upper arm stands at most 22° out (`ARM_OUT_MAX`; for the player's rig too).
- **sit:** built from the rest legs, not the idle's stance, so it is the same seat whatever idle
  is used (seat heights within 2.2 cm of the Mixamo era), and a seated wrist bends at most 36°
  (the hand is turned towards the forearm's line past that); before, 46-51° failed the test.

### G-105: Gait clip speeds in the manifest; the player's walk retuned
`people.json` gains `clipSpeedsMps` per person: the speed the body must move at playback rate 1
for the planted feet not to slide (two steps per loop cover twice each foot's range relative to
the hips), measured on the baked clip. Spawners should play `walk`/`run` at `speed /
clipSpeedsMps`. The player's `HumanFigure.WALK_CLIP_SPEED` goes from 1.5 (Mixamo) to 1.1 m/s
(the CC0 walk at the player's 1.75 m); `RUN_CLIP_SPEED` stays 4.6 for a believable cadence at
6.2 m/s (the run's natural speed would need a frantic rate), so the run's feet slide a little,
as before.

## G-70: A custom ray-cast vehicle on a Jolt `RigidBody3D`, not `VehicleBody3D`
**Decision (23 Nov 2026, vehicles).** `RaycastVehicle` (`src/physics/raycast_vehicle.gd`) is a
`RigidBody3D` whose wheels are rays: suspension spring and damper, a sideways bilateral tyre
constraint, engine/brake/rolling impulses and Bullet's friction circle, applied in
`_integrate_forces`. It is a line-by-line port of Rapier 0.21's `DynamicRayCastVehicleController`
as the Three.js `VehicleBody.ts` drives it (same constants, same order: every spring measured
before any is applied), plus that file's arcade drift and the two-wheelers' hold-the-line.
Roll and pitch are locked (as in the Three.js game: predictable on a touchscreen, cannot flip),
CCD is on, gravity 9.81 (Rapier's), damping 0.08/1.2.
**Why not `VehicleBody3D`.** It is also a Bullet port, but its friction, the drift hooks and the
per-step order are not ours to change, and matching the Three.js numbers (G-71) needs exactly
Rapier's arithmetic. **Revisit** if a ragdoll or real roll is wanted.

## G-71: Handling is tested against measurements of the Three.js vehicles
`tools/reference/threejs_handling.mts` runs the Three.js `VehicleBody` (Rapier) on a flat plane
(read-only use of `chennai-open-world/`) and stores speed curve, top speed, braking, coasting,
reversing, cornering and drift numbers in `tests/data/threejs_handling.json`;
`tests/scene/test_vehicle_handling.gd` measures the Godot vehicles the same way (all at once,
each in its own lane) and requires 10 % (15 % for the first second, 20 % for the single-front-
wheel vehicles' cornering: `docs/driving.md`, "Known differences"). Re-run the script if the
Three.js handling changes.

## G-72: Vehicle kinds and variants are data
`src/vehicles/data/vehicle_types.json` holds each kind's handling (`VehicleSpec`), seat, pose,
entry, passenger doors, gears, camera distance and crash rule, and the variants that spawn
(taxi, police, gang = the car kind with paint and extras). The five Three.js kinds keep the
Three.js numbers exactly; the premium saloon, SUV, coupé and the race car (MIGRATION_PROMPT §11)
are invented profiles with a `grip` multiplier (friction limit and side stiffness).

## G-73: Vehicles load through the Models agent's manifest
`assets/vehicles/<model>.json` (the Models agent's schema, shared with the Tamil Nadu vehicles
agent) names the LOD files and distances, wheel and door nodes, collision boxes, seats, pose,
entry and paint. `VehicleManifest` reads it: a kind whose own model is present takes its geometry
(wheels, chassis boxes, ride height, driver's seat, entry, aisle) from the manifest; the handling
scalars stay in `vehicle_types.json` (G-71, G-72). Wheels are matched to the physics wheels by
position and drawn at the physics hub. Kinds whose GLB is not on the branch yet use a stretched
`fallback_model`. So a redesigned auto, hatchback or bus, or the new premium cars, drop in as a
GLB plus manifest. The ported vehicles' manifests are the Models agent's files, unchanged.
Update (24 Nov 2026, the Tamil Nadu redesigns): the kinds draw the redesigned models
(`hatchback`, `auto_rickshaw`, `ambulance`, `bus_city`; the taxi variant its own `taxi`), the
Three.js ones stay in `legacy/` as fallbacks. Leaf 0 is the driver's door (named by the driver's
seat, else the entry-side door whose hinge is about 0.8 m ahead of the hips); rear double doors
and folding leaves of one doorway swing together; passenger doors come from the model's seats.
Collision boxes are trimmed to ride at least 6 cm clear of the road when settled (the race car's
proxies reached 2 cm and it rested on its belly). A siren vehicle without beacon materials gets
the light bar. Speed and braking still match the Three.js numbers on the new geometry; ride
height now follows each model's wheels (the new ambulance sits 16 cm lower).

## G-74: Gearbox P/R/D and the HUD gear rule (Three.js `Gearbox.ts`)
GAS and BRAKE are pedals; the selector is P, R, D. A change needs the vehicle below 1 m/s; asked
for while moving, the gearbox brakes and shows N until it engages. The HUD shows P, R, N, D or
D1…Dn (`gearFor`: the share of top speed in `gears` steps). Getting in selects D. Getting out is
refused above 2.5 m/s ("Stop the vehicle first").

## G-75: Crash ejection (TD-29) with the rider's own character body
Impact = the vehicle's change of planar velocity in one step (above 1.6 m/s; driving never
exceeds 0.4). `CrashRules.judge` applies the per-kind thresholds and damage of TD-29 (table in
`docs/driving.md`). A thrown rider starts at the seat (pushed clear of walls), with collisions
on, passing through its own vehicle, and `CrashFlight` moves it with `move_and_slide` (swept, so
it cannot cross a wall), slides it to a stop at 9 m/s², lies, gets up; damage on landing. The
motorbike topples (drawn) and scrapes to a stop. No ragdoll (same trade-off as TD-29).

## G-76: Collision layers
The vehicles use the Player agent's bits (G-64): 1 world, 2 player (and a thrown rider), 4
people, 8 vehicles (`src/physics/physics_layers.gd`, the same values as `PlayerController`).
Wheel rays see world and vehicles; a vehicle collides with world, vehicles, player and people.

## G-77: Boarding is a timed sequence; the player is moved through a `RiderLink`
`Boarding` (port of `Boarding.ts`, with TD-30's `pull` phase for carjacking) times walk, door,
pull, aisle, sit, close; `Driving` turns it into the rider's place and pose and the door angle.
`Driving` talks to a `RiderLink` (vehicles may not use the player module); `PlayerRiderLink`
(`src/app/`) maps it onto the Player's hooks: `PlayerController.enter_vehicle(vehicle, anchor)`
when getting in starts (the anchor walks the path to the door, then sits on the driver's hip
point and rides with the vehicle), `exit_vehicle(feet, yaw)` when the rider is out. A crash throw
pauses the player's own step (`controls_enabled` off and its physics process) while
`CrashFlight` moves the same body; `knock()` is not used for it because the walking step blends
a push away within a fraction of a second (TD-29 wants a flight of about a second). The player has
no seated pose yet: an open-seat rider is drawn standing with the hips on the seat; closed
vehicles hide the driver.

## G-78: Touch driving controls and input
Layout (chennai-game-design §3): steering pad bottom-left (a thumb slides left/right, deadzone
8 %), GAS (largest) in the bottom-right corner, BRAKE beside it, P/R/D above GAS, HORN/SIREN above
BRAKE, EXIT top-right, speed and gear bottom-centre; GET IN only on foot next to a vehicle; nothing
while boarding or thrown. Buttons are multi-touch (`HoldButton` tracks every finger). Keyboard
and pad actions (`drive_*`, `gear_*`) are registered at run time by `DriveInput`, so
`project.godot` is untouched. Module boundaries: `ui` and `vehicles` do not know each other;
`src/app/driving_wiring.gd` connects them and the camera.

## G-79: The driving camera is the Player's `FollowCamera`
`DrivingWiring` (`src/app/`) points the player's `FollowCamera` at the vehicle (`follow`, `reach`
= the type's camera distance) and calls `chase(velocity, heading, forward_speed, top_speed, dt)`
every step while driving (G-65: behind the travel, pulled back and widened with speed, eased
round thin obstacles); on foot and while thrown it follows the player. A test drives past the
houses and into a turn and checks the camera never jumps more than 0.6 m in a step beyond the
car's own motion and settles behind the direction of travel. (The vehicles agent's own chase
camera was removed for it.)

## World: the streamed city (G-50 to G-59, agent/godot-world)

## G-50: 250 m chunks streamed round a focus, built off the main thread, added in steps
`ChunkStreamer` (`src/game_world/city/chunk_streamer.gd`, port of `ChunkManager.ts` with the
time-sliced build of `agent/gameplay-fixes` `eaf40d0`) keeps every chunk whose nearest edge is
within 260 m of the focus and frees those beyond 340 m. A chunk is read, decoded and **built
completely on a worker** (`ChunkBuilder.build`: meshes, MultiMeshes, collider shapes and the
node trees, none of them in the scene yet), nearest first, `in_flight` at once (cores − 2,
1…3). The main thread then spends at most `budget_usec` (2.5 ms) a frame, at least one step:
one step adds one collider body, or the chunk's whole visual node (only once all its colliders
are in), or frees one root. Each chunk has two roots (`Solids_c_r`, `Chunk_c_r`) at its centre
in scene space, both in `WorldOrigin.GROUP`; mesh and collider vertices are local to the centre.

## G-51: The streamer's own threads; nothing heavy is freed or asked on the main thread
- Builds run on `ChunkWorkers` (a queue and `in_flight` threads that live with the streamer),
  not `WorkerThreadPool`: its `add_task` took 1.5–7 ms on the main thread in the streaming test,
  and its low-priority tasks were starved by other background work.
- Never ask a mesh for data on a worker (`get_faces()`, `surface_get_arrays()`): it waits for
  the render thread while the main thread may be waiting for the worker (a deadlock in
  `fill_now`). Builders count triangles from their own arrays.
- A dropped chunk's decoded data (thousands of `Building`, tree and prop objects) is released
  on a worker (5–14 ms on the main thread otherwise); never-added parts are freed in steps.
- Materials are created once on the main thread (`CityMaterials`); workers only reference them.

## G-52: Baked texture atlases, one material per atlas, the ground in one surface
`tools/bake_city_textures.gd` (run under xvfb) paints the facade atlas and its night glow, the
kit atlas (Tamil-first signboards with HarfBuzz shaping and the embedded Noto Sans Tamil subset,
shutters, shop interiors, railing) and its glow, clay roof tiles and the ground atlas, as ports
of the canvas painters of `textures.ts`/`kitAtlas.ts`, into `assets/city/textures/*.png`
(committed, imported VRAM-compressed with mipmaps). Nothing is painted at run time. A chunk's
ground (earth, parks, water, sand, verges, tarmac, lane paint, kerbs) is **one surface** drawn by
`ground.gdshader`: the layer index rides in the texture's u (`layer * 1024 + repeats`, kept
small by counting repeats from a whole number left of the chunk), the shader repeats inside that
tile with explicit gradients. Walls, roofs (with water tanks), kit, far look and objects are one
surface each. A chunk is at most 8 surfaces; measured 19–39 draw calls for the whole view.

## G-53: Near and far looks switched by the streamer, not by visibility ranges
Each chunk view has `Near` (walls with chajjas and balconies, roofs and tanks, kit, objects:
poles, shelters, props, AC units, dishes) and `Far` (one quad per wall, flat roofs; about a
fifth of the triangles). The streamer shows Near when the chunk's nearest edge is within
`near_distance` (120 m, hysteresis 20 m), else Far; ground and trees always. Per-node
`visibility_range_end` hid walls 160 m from the camera under the Compatibility renderer, so the
switch is explicit and covered by `test_city_streaming.gd`. Trees and palms are MultiMeshes
(one draw each); the depth fog (90–360 m) hides the load edge.

## G-54: `world_ready_around(point)` gates whatever simulates
True only when every chunk within the radius (default the load distance) is shown with all its
colliders **and** a physics step has run since the last one was added. `wait_ready_around` awaits
it in game time. `main.gd` places the player only after it holds for the start; AI and combat
must check it before stepping (the §7 lesson of the walled-in enemy). Tested with a stand-in
actor that never steps with a chunk missing.

## G-55: Colliders: wall trimeshes, closed boxes, a moving ground plane
Walls (from 1 m below ground to the roof, both faces collide) as `ConcavePolygonShape3D` pieces
of at most 48 buildings, so adding one costs about a millisecond (Jolt builds the tree when the
body enters the space). Trees (0.28 m × scale), poles, shelter back and posts, and props are
closed boxes in one more trimesh per chunk: thin, as the follow camera's easing expects (G-65).
Kerbs are not solid (as in the Three.js game). The ground is one `WorldBoundaryShape3D` that
follows the focus in 100 m steps (Jolt caps a boundary plane's size); the map edge and the coast
(6 m past the surf) are invisible walls; the landmarks have their own prisms and boxes. Layer 1
(world), as G-64 says.

## G-56: The regional world (format 2) behind `WorldSource`; v1 kept for comparison
`RegionalWorldSource` (`src/game_world/regional_world_source.gd`) with `WorldCodecV2` reads
`world/`: `world.json` and every tile's table at open (on a worker, about 2 MB of JSON), chunk
records by seeking into the tile's `chunks.bin`, road pieces per tile on first use (cached,
thread-safe). It is checked against the Python reference reader (`tests/fixtures/
world_v2_reference.json`, counts per tile and sample buildings and roads). Road pieces carry
`offset_along`/`total_length`, so dashes, poles and props stay in step across tile edges.
`CityLayouts` builds the street layout (spans, junctions, shelters, segment grid) **per tile**,
with the neighbours' pieces and stops within 300 m, on first use, and starts the tiles within
1.5 km of the focus ahead of time. Additive interface: `get_grid_origin()`, `chunk_count()`,
`get_landmarks()`, `get_sea()`. `main.gd` uses the regional world when it is installed;
`--world=v1` (after `--`) streams today's files. The export presets include `world/`.

## G-57: Renderer-only variety is the Three.js game's, bit for bit
Which houses get clay roofs, which windows glow, which walls get shops and which sign, which
trees are palms, where poles and props stand: all from the ported `hash` functions (32-bit
maths emulated; tested against values printed by node), so a street looks the same in both games
(sizes, shares and placement rules copied from `ChunkView.ts`, `FacadeKit.ts`, `furniture.ts`,
`props.ts`). Signboards are invented generic shop words (`ShopSigns.SIGN_WORDS`, tested); heights,
colours, shops, poles, kerbs and props are estimated or invented, not mapped.

## G-58: Measuring the city
`tests/tools/city_shot.gd` loads the city at a reference place (spawn, T. Nagar, Marina, Anna
Salai, or `--at=x,z,heading`), builds it with `fill_now()` and prints draw calls, primitives and
objects from `RenderingServer.get_rendering_info` (all passes, shadows included) with the
streamer's timings, then saves a Compatibility screenshot. Main-thread streaming cost is
tested headless under CPU load (`test_main_thread_budget_under_cpu_load`). Wall-clock numbers on
a shared machine include pre-emption (a lock-free control loop took 12 ms when four cores were
oversubscribed), so that test fills the free cores without oversubscribing them.

## G-59: The player in the city; physics interpolation stays off
`main.gd` adds a `PlayerRig` to the city once the start is ready, places it on the road the
Three.js game starts on, makes its body the streaming focus and lets the city recentre the
floating origin on it (`manage_origin`; the rig is in `WorldOrigin.GROUP`, its camera snaps on
`shifted`). Touch controls and devices are on only in play. Physics interpolation stays off for
phase 1: the camera follows in the physics step (G-65), smooth at 60 fps; turning it on for
90/120 Hz screens needs the camera to read the interpolated transform in `_process`, a Player
change, so it is listed as open rather than half done.


## Missions in the game (G-130 to G-139, agent/godot-missions)

### G-130: One `MissionSession` (no nodes) and one `MissionsLayer` (glue)
The Three.js `Game`/`JobDesk`/`PlaceDesk` rules half is `MissionSession`; `MissionsLayer` reads the
player/vehicle state in the fixed step (priority 10, after `Driving`) and draws. No rules in the layer.

### G-131: Life places and short stories are part of the session and the one save file
### G-132: Goods and fares follow the rules' stages; figures only draw them (adult cast only)
### G-133: Job results hold the game (`paused`) until CONTINUE; the board is the same dialog
### G-134: A toast behind a full-screen dialog is hidden; toasts size to their wrapped text after one frame
### G-137: Map checks use the format-1 world files and a port of `kerbSpot` (`FareSpots`); 34 of 49 baked kerbs reproduce without the side hint (the rest were baked with it)

## Integration: parked vehicles, driving, day/night, pause (G-110…G-119)

- **G-110 Parked vehicles.** `src/app/parked_vehicles/`: the Three.js game's parking (read from
  the baked mission content) plus `parking_spots.json` for what it did not park (taxis at
  stations and in T. Nagar, premium cars in Nungambakkam, Poes Garden, Boat Club Road and
  Besant Nagar, the race car at Irungattukottai). A spot is a world point; it resolves to the
  nearest road kerb on a worker thread within 560 m, a vehicle is built on a worker and joins
  the scene within 200 m once its chunk is ready (`world_ready_around`) and nothing stands on
  the spot; freed beyond 310 m or with its chunk. Vehicles are in `WorldOrigin.GROUP`.
- **G-111 Driving glue.** `PlayWiring` (one node under the city) holds `Driving`, the touch
  `DrivingControls`, `ParkedVehicles`, sounds and the environment, so `Main` only runs the flow.
- **G-112 Crash ejection** uses the ported `CrashRules` (bike and auto riders thrown on hard
  impacts, car drivers through the windscreen at speed; damage by impact speed, TD-29).
- **G-113 Day/night and weather in the game.** `EnvironmentWiring` replaces the stand-in sun
  and sky with `CityEnvironment` driven by `GameLoop.clock` and the `Weather` autoload; lit
  windows, street lamps and wet streets follow. Emission colour of the facade and kit materials
  is black: Godot adds the colour to the emission texture, so white lit every wall at night.
- **G-114 Pause menu** (`src/ui/pause_menu/`): the tree pauses (game time, physics, clock);
  RESUME, Time, Weather, Sound, QUIT TO TITLE; Back in play pauses, in the menu resumes,
  at the title goes up one level then quits. Fits 915x412 and 640x320 (`test_ui_layout`).
- **G-115 Tests share autoloads.** Tests that change the clock, weather or floating origin
  restore them (an origin left shifted put the next test's ground out of reach).


## Mission design v2 (G-140 to G-149, agent/godot-missions; spec: docs/mission-design.md)

### G-140: Failure reasons, checkpoints and retry
`MissionFailure.Reason` (out of time, target escaped, cargo ruined, spotted, patient lost, vehicle destroyed, player down) with a text and an id. An objective with `checkpoint: true` makes the next one the retry point; a failure goes back there (`failed` event with `reason_id`, `checkpoint`), not to the start. The session offers RETRY / START OVER (`retry_offered`); the layer puts the player (and a driven vehicle) back where the checkpoint was reached. A retry starts fresh stats (`retries` + 1) and caps the medal at silver. `strict` objectives also fail on a wrecked vehicle or a downed player; the old 21 stages are not strict.
### G-141: W6, the kerb port was exact; the data lacked its hint
Every one of the 15 kerbs the first port missed reproduces exactly once the side (+1 right, -1 left of the road's drawn direction) and the shift the TS call used are given. They were baked from `fareAt(..., side)` calls whose side point (a real hospital, a bus stop's side) the table did not keep. The hint is now data (`kerbSide`, `kerbShift` on `fare` and `goods`); `FareSpots.kerb_spot_hinted` + `test_kerb_spot_reproduces_every_baked_kerb` demand 100 % of 49 within 0.15 m. `export_content.ts` does not emit the hint yet: re-baking from TS needs it added to `fareAt`/`goodsAt`.
### G-142: Medals, bonus goals, extras, choices and save version 2
Up to 3 goals per mission (`no_damage`, `par_time`, `time_left`, `no_police`, `cargo`, `quiet_zone`, `no_suspicion`, `no_retry`); all met gold, at least half silver, else bronze; no goals no medal. Best medal kept. A replay pays 25 % of the reward. The five new missions are `kind: "extra"`: open from the board's STAGES tab from the start, outside the 21 stage count. A `choice` objective waits (game held) for one of 2 to 3 options: money, reputation, a police heat signal, a flag saved in the file (a later brief reacts: `briefIf`), a `next` objective or `end`. Save version: the file gets `chennai-save-version: 2` when written; a file without it is version 1 and migrated on read (medals, flags, extrasDone added inside `cow-progress-v1`; `progress()` keeps exactly the Three.js shape); a newer file is left untouched.
### G-143: Stability, TailWatch, HazardZone numbers (estimates, to tune by play)
Stability: brake over 4.5 m/s^2 loses 3 per m/s^2 over per second; cornering over 3.5 loses 2.5; a breaker over 4 m/s loses 2.5 per m/s over; pothole 4 + 0.5 x speed (cap 12); crash 40 x impact; smooth driving recovers 1/s; ruined at 0. Breakers and potholes are data patches (`rough`) crossed by position. TailWatch: inside notice for over grace fills 25/s, notice to near 4/s, the safe band drains 8/s, a red light +15, spotted at 100, lost after 6 s beyond far. HazardZone: radius and depth grow with game time and rain; speed falls to 35 % from 0.35 m, stalls from 0.5 m; strike zones block, processions crawl at 40 %.
### G-144: Mission HUD parts
`MeterBar` (stability or suspicion, thin, in the objective panel), `MissionMinimap` (128 dp, north up, 300 m radius: flood depth, strikes, the marker, the tail's target, nearby roads; shown only with hazards or a tail), a choice dialog, a retry dialog, the medals screen (`MedalBadge` + ticked goals + pay), board tabs JOBS and STAGES, and a compact dialog so four rows show at 915x412 (W10).
### G-145: The five missions are data, built from the real roads at bake time
`tools/rules/bake_missions_v2.gd` snaps named places (district or landmark, optionally a named road) onto roads, slides them clear of buildings (checked on the regional world), bakes the kerb and the parking spot, and finds routes with Dijkstra over the roads' own points (`anchors.json`: the places table of the new missions). `tools/rules/build_missions_v2.py` composes `missions_v2.json` (Hall Ticket, Sambar for Sixty, Wrong Number, Monsoon Night, The Bandh). The graph exists only at bake time; the game plays the baked polylines.
### G-146: Dynamic events
`DynamicEvents` (seeded by job or mission id and attempt): first no earlier than 25 s, 40 to 90 s apart, one active, none in a fight, each kind once per run (detour, procession, rain, bandh, passenger change). They add or take seconds on the clock (`JobRunner.extend`, `MissionRunner.extend_time`), place a blocking or slowing zone ahead of the player toward the next stop, and ask the layer for rain. Stages run them only when the mission says `dynamic` and the player is in a vehicle.
### G-147: Sound cues go to the real autoload
`MissionsLayer._on_cue` calls `Sound.cue`; warnings play `hurt` or `click`; `Sound` counts cues (`state()["played"]["cue.fanfare"]`) so tests can check them.
### G-148: W5, content is checked on the regional (format 2) world
`test_content_v2.gd`: every marker of the five missions (and their kerbs, tail points, parking) is within 20 m (tail 8 m) of a street and not inside a building; the existing 21 stages and 13 jobs are within 60 m (stops 20 m) and not inside a building, except a park and two railway stations.
### G-149: Not done on purpose
W7 (the quarry on the live road graph and traffic signals) needs `RoadGraph` and `TrafficSignals` from the traffic branch, which is not in `feat/godot-chennai`: it is for `godot-complex` once merged; chases and tails play baked road polylines (new ones are real road routes). Hazard re-planning (routes around water) needs the same graph; the player re-routes by the minimap. A red-light run beside the tail target is in the rules (`red_light`) but not wired to signals. Police heat from a choice is only a signal (`heat_raised`) until combat is integrated. W8 and W9 are the coordinator's.

## G-120: The AI reads an area round the player, built off the main thread; `ai` stays pure
Traffic, walkers, signals and crowds (Phase 3, brief §5) run on an `AiArea`: the roads within
1.2 km of a centre, read through `WorldSource` (G-6: roads, the index's POIs, mapped
`traffic_signals` nodes and areas, landmarks, the sea, beaches from the regional world's chunks
near the coast, the rail stations), turned into a drive graph and a walk graph (`RoadGraph`,
port of `RoadGraph.ts`), spawn weights, signals and the kinds of place. It is built on a worker
thread (`BackgroundTask`) whenever the player moves 500 m from the centre; `AgentSystem.rebase`
moves everyone onto the new graphs where they are. Everything in `src/ai/` is `RefCounted` and
node-free (`AiArea`, `AiPopulation`, `AgentSystem`, `RoadGraph`, `TrafficSignals`, `PlaceMap`,
`CrowdField`, `CastPicker`, `TrafficDensity`, `AgentPresets`, `AiRandom`); the views are
`src/vehicles/traffic/` and `src/player/people/`, wired by `src/app/city_life/` (`CityLife`,
`Carjacking`). The game's agents are the Three.js `Agents.ts` rules, ported with their tests.

## G-121: Lanes from the map
A road's lanes each way come from OSM `lanes` (else the width, `CityLayout.lane_count`); each
vehicle keeps its own lane by its variation (the kerb lane for slower ones), a one-way street
uses its whole carriageway, a narrow two-way street is driven near its middle as in the
Three.js game. India drives on the left: lanes are left of the centre line.

## G-122: Road heights from day one
`RoadGraph.node_y` holds the road surface height at every node and agents carry `y`
(`height_on(edge, along)`), so traffic and walkers can use flyover decks and ramps (blueprint;
the Three.js AI assumed y = 0). Built with `decks`, bridges with OSM `layer >= 1` are raised to
`layer × 6 m` and the roads joining them ramp down at 1 in 20 (a highest-first search both ways
along every edge). Off today: the world draws flyovers flat (World agent's weak list), and
traffic must drive on what is drawn; switch it on in `AiArea.build(…, decks = true)` when decks
exist. Estimated, not mapped: OSM has no heights.

## G-123: Signals at main junctions, stop lines and heads drawn
Port of `Signals.ts`: junctions of three or more roads with a main road, or near a mapped OSM
`traffic_signals` node, clustered within 16 m; two groups of arms by direction take turns
(12 s green, 3 s amber, 1 s all-red), each junction offset by its position. Traffic stops at the
line on red, on amber when it can stop comfortably, and whenever someone is on the zebra.
`SignalHeads` draws a pole and a three-lamp head at the kerb before each stop line within 140 m
and the stop line itself, in three `MultiMesh`es (lamps unshaded with a colour per instance):
three draw calls for every junction in view.

## G-124: Chennai's traffic: the Tamil Nadu vehicles, rare premium cars, drawn as the drivable models
`AgentPresets.chennai_mix()`: motorbikes 34 %, autos 15 % and share autos 4 %, hatchbacks 17 %,
sedans 9 %, taxis 6 %, goods carriers 4 %, city, low-floor and mofussil buses 8 %, premium SUV,
saloon and coupé 3 % in all (brief §11 "rare traffic"); estimates of an arterial, not counts.
Each look is a vehicle variant (new: `sedan`, `share_auto`, `goods_carrier`, `bus_lowfloor`,
`bus_mofussil` in `vehicle_types.json`, additive), so the view is the same `VehicleModel` the
player drives, in a paint from the model's own Chennai colour list, with its footprint for the
AI's gaps. A view is an `AnimatableBody3D` on the vehicles layer (G-76) with the chassis box:
the player's vehicle hits it and the player cannot walk through it. Its driver (the cast's
auto-driver, cab-driver, bus-driver; delivery and young commuters on bikes) sits in the seat
from the manifest, within 45 m (95 m on open seats).

## G-125: Children and teens only beside an adult, off the road
`CastPicker` (brief §6, G-18): walkers (who can be hit) and drivers are adults; crowds anywhere
are adults; children and teens appear only as crowd spots marked as a child, beside an adult at
a station or on the sand, never on a carriageway; the cricket boy only at play on the sand.
Tested on the real manifest and on generated spots (`test_ai_population.gd`).

## G-126: People and traffic by place and hour (TD-31)
Port of `Places.ts`/`Crowds.ts` (`agent/crowd-density`): each stretch of pavement is a beach,
promenade, market (9 shops within 90 m), station (160 m), temple, main road, street or lane,
read from the map; each kind has a curve of people per 100 m by hour (beaches fill at sunset,
markets at noon and evening, stations at the rushes, lanes stay quiet). Every 2 s the place
within 250 m and the hour set how many of the pools are out (`AiPopulation`): walkers by the
people level, traffic by the hour's share and the roads' traffic share. Crowds are fixed spots
per 32 m square (the same every visit), thinned by the hour, at most 90, nearer ones first.
The spawn rings in the city are closer than the Three.js defaults (traffic 50–170 m, walkers
18–85 m): with the phone's haze a wider ring left the street in front of the player empty.

## G-127: The AI on its own thread at 30 Hz; what the frame pays
- The AI steps on a thread of its own (`CityLife._run_steps`, semaphores) every second physics
  frame (30 Hz); the main thread waits for the last step (usually done), copies positions into
  a snapshot and starts the next; views move on from the snapshot along heading × speed in
  between. A `WorkerThreadPool` task was tried first; the pool's threads are shared with the
  physics engine's jobs and the chunk builds, so a dedicated thread is used.
- Broad phase: obstacles and agents bucketed per 16 m square in `AgentSystem.update`
  (walker step cost fell from 2.4 ms to 1.4 ms at T. Nagar).
- Traffic models merged per look and paint into one mesh per material (`Lod0` keeps shadows,
  far LODs none; wheels apart to turn): about four draw calls a vehicle instead of 7–18.
- People: at most 36 walkers and crowd people drawn (the nearest), shadows only within 18 m,
  animation every third frame beyond 30 m, none beyond 85 m; models loaded during loading,
  views pooled per person (`PeoplePool`), a handful of the cast loaded (14 walkers, 10 more in
  crowds, 4 children, 3 drivers per kind).
- Measured on this container (4 cores, Godot 4.7.2; numbers in the traffic handoff): CityLife's
  main-thread work 0.65–1.4 ms a physics frame, the AI step 1.8–3.1 ms on its thread every
  other frame, draw calls +80…+136 over the city (121–166 in all at the reference places).
  `Performance.TIME_PHYSICS_PROCESS` was not usable here (it reported 3.5 ms for an idle
  headless frame); `tests/tools/traffic_shot.gd` measures the physics callbacks itself.

## G-128: Carjacking (TD-30) in the game
A traffic car, auto or bike that has all but stopped (< 1.2 m/s: in front of the player, at a
light, in a jam) within reach of the Get-in button is swapped for a real `Vehicle` of the same
variant and paint, with its driver seated; its agent is held. The vehicle carries the meta
`driver_aboard`, which makes `Driving.enter` play the boarding's pull phase (one additive line
in `driving.gd`). On "pulled" the crime is reported (`Wanted.report("carjacking")` when the game
has a `Wanted`) and `Carjacking.carjacked` is emitted; the driver runs off and walkers near are
scared; seated, the agent goes back to the pool out of sight. Walking away (5 m) undoes the
swap. Buses and ambulances cannot be taken (`Carjack.KINDS`).

## G-129: Walkers step aside; traffic stops for people crossing
Walkers coming towards each other, or catching up with a slower one, step up to 1.3 m to their
left (India keeps left) or away from someone already to one side, and back to their line after;
the player and vehicles are stepped round the same way; only someone right in front stops
them. Traffic treats every walker as an obstacle, so it stops for people crossing a street at an
unsignalled corner as well as on a zebra.

## Infrastructure: decks, water, ground covers, road details (G-150…G-159, agent/godot-infrastructure)

### G-150: Format 2.1 adds `infra.bin`; every 2.0 file stays byte for byte
Bridges, waterways and street spots go into one new per-tile file, `tiles/<tc>_<tr>/infra.bin`
(sections `DECK`, `WATR`, `SPOT`; `docs/world-format.md` §3.7), and `world.json` gains `minor: 1`
and `infra`. Nothing else changes: rebuilding with the same PBF (sha256 in `data/MANIFEST.json`)
gives every 2.0 file unchanged (checked with `diff -r`), so the chunk packs, roads and areas
already committed and the readers of the other agents are untouched. The parser keeps waterway
lines, railway lines and crossing/traffic-calming nodes in lists of their own for the same reason.
1.3 MB for 47 tiles, committed. A 2.0 reader ignores the file; the GDScript reader
(`InfraTile`) attaches heights to the road pieces when a tile's roads are read
(`RegionalWorldSource.tile_infra`), before the network is shared between threads.

### G-151: Decks and ramps from bridge + layer, heights estimated at build time
OSM maps no heights. `chennai_geo/infra.py` raises bridge chains to clear what they cross
(6.5 m per layer over roads and railways, 6 m footbridges, level 100 m either side of a
crossing; 1.2–5 m over water or nothing mapped) and gives every other road the lowest heights that
keep its grade within 1:20 (arterials), 1:14 (streets) or 1:3.3 (footway stairs) by a
max-propagation over the whole region's road graph. Heights are sampled every 5 m along each road
piece, so a ramp's foot inside a long segment is exact and both chunks at an edge read the same
numbers (tested). Why at build time: the propagation needs the whole graph (a ramp often crosses
tile edges), it is deterministic and testable with pytest, and the game only interpolates.
- **Drawn:** `GroundMeshes` lays a raised road's surface and markings at its height in the same
  ground surface; `DeckMeshes` adds slabs with fascia and underside, parapets 1 m (railings on
  footbridges), retaining walls on ramps, piers every 30 m along the whole road (two under decks
  12 m and wider) never on a lower carriageway, and covers over covered roads: one more
  vertex-coloured, double-sided surface per chunk. Parapets open where another raised
  carriageway at about the same height meets them (ramps leaving the deck).
- **Solid:** the deck surface (flush with the ground at a ramp's foot), parapets, ramp walls and
  piers are `ConcavePolygonShape3D` pieces of at most 1,200 triangles (2,400 cost 1.7–1.9 ms a step), added one per step like the
  wall pieces (G-55). Measured: a car (the catalogue's ray-cast hatchback, unchanged handling)
  drives the Anna flyover up, over and down at 70 km/h staying on the surface (`test_decks_driving`).
- **Kept off decks:** kerbs, poles and props (raised stretches join the blocked stretches), trees
  in the water or within 2.5 m of a deck above 1 m, mapped spots.
- **Tunnels and underpasses are covered sections, not lowered roads:** the ground is one flat
  `WorldBoundaryShape3D` (G-55) that cannot have holes, so a covered drivable road keeps its ground
  level and gets side walls and a roof 5 m up, open where another road crosses at ground level
  (the railway subways read as the line's bridge). Lowering roads needs a ground collider with
  holes: listed as not done.

### G-152: Water is sunk 0.75 m, drawn with one cheap shader, and blocked at the bank
Water areas (`natural=water`, reservoirs, riverbanks) and the rivers, canals and streams of
`infra.bin` (widened to OSM `width`, else river 30 m, canal 18 m, stream 6 m) are cut out of the
earth and ground covers (simple polygons; a pond inside a piece is handled by splitting the piece
through it) and drawn 0.75 m below the ground with a bank face, a shore band and `water.gdshader`
(flat colour, shore tint in vertex alpha, a small moving ripple in colour and normal; no
reflections, no refraction, cheap on Mobile and Compatibility). Drains and ditches are kept in the
data but not drawn (most are covered or a metre wide). **The rule for people and vehicles:
blocked, never in the water.** A stone bund 0.55 m high stands on every bank with an invisible
collider up to 2.2 m, open only where a road or path crosses at ground level; bridges pass over
it. Nobody can walk, jump or drive into water, so nobody drowns and no respawn rule is needed
(children included, AGENTS.md). The sea keeps its coast wall (G-55).

### G-153: Zebras, speed breakers, medians; `RoadBumps` for the cargo
- **Zebras:** mapped crossings (`crossing=zebra|marked|uncontrolled|traffic_signals`, zebra
  markings) and, by rule, every arm of the junction nearest each mapped traffic signal, set back
  half the widest road plus 2.5 m: 3 m bars, 0.5 m wide, 1 m pitch, across the carriageway.
- **Speed breakers:** mapped `traffic_calming=*` and, by rule (invented), one 14 m from the
  main-road end of 40 % of side streets over 60 m long. Sizes are estimated: bump 1.2 m × 10 cm,
  hump 3.7 m × 10 cm (IRC style), table 6 m × 8 cm, cushion 1.8 m × 7 cm, rumble strip
  2.4 m × 2 cm; painted in the kerb's yellow and black; the hump surface is a trimesh in the
  deck collider, so the suspension rides over it.
- **`RoadBumps`** (`src/game_world/infra/road_bumps.gd`, node-free): `crossed(from, to)` returns
  the breaker a step's move went over (or null), `surface_at(p)`, `near(p, r)`. The missions'
  fragile cargo should call `crossed()` with the vehicle's previous and current positions each
  physics step and judge by speed.
- **Medians:** wide two-way arterials (primary, secondary, motorway; 14 m and wider, not
  one-way) get a yellow-black median 0.9 m wide and 0.22 m high, broken round junctions and off
  decks. Not solid, like the kerbs (G-55), so traffic and the player cross at junctions as before;
  the Three.js centre line rule is unchanged under it (the marking test pins it).
- **Footbridges and rail overbridges** are decks like any other (footway bridges over roads at
  6 m with stairs at 1:3.3; road bridges over railway lines clear them at 6.5 m).

### G-154: Ground covers are tinted layers of the ground shader with continuous noise
Parks, meadows and orchards, scrub, forest, wetland and mangrove, farmland, pitches, cemeteries
and bare ground or salt pans are layers 8–16 of `ground.gdshader`: the grass (or sand) tile tinted
per cover with two octaves of value noise (patches of about 24 m and 6 m), still one draw call per
chunk. The noise repeats every 16 texture repeats and `GroundMeshes` now counts repeats from a
multiple of 16, so it continues across chunk edges (texture tiling is unchanged). Parks, pitches
and cemeteries get a 12 cm paved kerb on their real edges (not on chunk clip edges). No new
texture bake was needed.

### G-155: Measuring the infrastructure
`tests/tools/infra_measure.gd` fills the city round a point (Compatibility, xvfb: draw calls,
primitives, objects; triangles per layer of the chunks in reach), then moves the focus 800 m
through it at 20 m/s in game frames (headless: the streamer's main-thread maxima). Baseline is the
same tool on the code before these changes with the same world files. Numbers in `handoff.md`.

## OSM detail (agent/godot-osmdetail, 24 Nov 2026)

### G-190: Format 2.2 adds `detail.bin`; every 2.0 and 2.1 file stays byte for byte
Same recipe as G-150: one `detail.bin` per tile ("COWD", sections `BLDG PART OBJ_ LINE ZONE SIGN`),
`world.json` `minor` 2 and a `detail` key; nothing in the 2.0 chunk, road, area or `infra.bin`
files changes, so a 2.0 or 2.1 reader still works (`diff -r` of a rebuild: only `detail.bin`,
`DETAIL.md` and the `world.json` keys are new). It is a new file rather than new sections of
`infra.bin` so the infrastructure and detail work version separately. The parser keeps the new
OSM objects in their own lists (`OsmFeatures.detail_*`, `parts`) so the 2.0 selection is untouched.
Positions in 5 cm steps, lines cut at tile edges, everything else by the tile of its centroid.
Layout: `docs/world-format.md` §3.8. What OSM maps in Chennai is sparse (`docs/osm-detail.md`):
`building:colour` on 0.04 % of buildings, `roof:shape` on 0.01 %, 65 `building:part`s; benches
85, waste baskets 62, mapped street lamps 1,745, power towers 7,544, walls 620 ways. The renderer
estimates the rest and the coverage report counts both.

### G-191: Building tags in the mesh: mapped wins, estimated is marked, the legacy rule stays the default
- Wall colour: `building:colour` exactly; else the colour of `building:material` (brick, concrete,
  stone, glass, metal, wood; estimated); else the data's hash colour (today's 12 plasters) or, where
  an area palette exists (G-194), a hash into that palette.
- Roof kind (`BuildingMeshes.assign_roof`): `roof:shape` flat, gabled (+ gambrel, mansard,
  saltbox), hipped (+ half-hipped), pyramidal (+ cone), skillion, dome (+ round, onion), when the
  footprint can carry it (a gable and a skillion need a four-corner convex footprint, a hip or a
  pyramid a convex one, a dome a convex one; else a flat terrace); not mapped: today's rule (a third
  of low convex houses get the clay-tile hip roof) with the default palette, or the area's
  `roof_types` weights for houses of at most three storeys. Flat roofs keep the parapet and the
  black water tank; a dome sits on a flat roof; pitched roofs have no parapet. `roof:colour` exactly,
  else `roof:material` (tiles, metal, concrete, glass, thatch), else the roof kind's own colour.
- Parts: `building:part` polygons are drawn as buildings from `min_height` up (walls from there, no
  shops, no wall fixtures, the collider from there so a car passes under an overhang). A building
  whose parts cover 60 % of it is not drawn (the parts are its 3D form, as OSM's rule says); a part
  without height takes the host's. A building at a landmark footprint is left out of the world
  already (G-27) and so are its parts and signs.
- Triangle budget (measured, G-195): +0.6…0.8 % primitives, no new draw calls. A gable and a skillion are 6
  triangles, a dome 96, a pyramid or hip as before.

### G-192: Signs say the category, never the name (TD-18), one atlas, Tamil on top
`assets/city/sign_categories.json` is the one table (47 categories: grocery, supermarket, bakery,
sweets, tea shop, coffee shop, restaurant, snacks, vegetables, meat, fish, flowers, pharmacy,
clinic, dental, hospital, bank, ATM, textiles, tailor, jewellery, footwear, electronics, mobile,
hardware, furniture, stationery, books, salon, laundry, petrol, vehicle repair, bus stand, railway
station, school, college, temple, church, mosque, police, post office, library, cinema, lodge,
marriage hall, office, shop). The world build maps OSM tags to a category id (the `name` tag is
never read), the game bakes the kit atlas from it (`tools/bake_city_textures.gd`: 2 columns x 24
rows of 512 x 88 px signs, then the shutter, interior and railing cells; the atlas grew from
1024 x 1024 to 1024 x 2368: about 26 MB with its glow partner and mipmaps if left uncompressed,
to be compressed for the phone later). Text is drawn once at build time with Noto Sans Tamil Bold (the full Tamil
range, `assets/city/noto-sans-tamil-categories.woff2`: the two older subsets lacked ய ர ற ங ஜ ே ொ,
which fell back to a thin font), Tamil 34 px above English 19 px, squeezed to fit.
A shop front gets the category of the building when OSM maps a shop, amenity, office or tourism tag
on it, else of the nearest mapped shop node within 14 m of the shop, else an everyday street shop
chosen by hash (estimated, counted). A building mapped as a shop gets fronts even with one
storey. A two-bay shop shows the same board twice. Public places keep `name:ta` and `name:en` in
`detail.bin` (786 in the world) for a later name plate; no sign draws them yet. 39 mapped places
are themselves named with a category word ("Temple", "Tea Shop"): their sign says the same word
because the table does. The ten invented signs of `shopSigns.ts` ("NILA TIFFIN CENTRE", "NEW STORES")
are gone; `ShopSigns.SIGN_WORDS` guards the English words in a test.

### G-193: Street objects, barriers, zones and platforms: near only, no new draw calls, blocked only where it should be
Drawn into the chunk's existing surfaces (objects, ground, water), so the draw-call count does not
change; the objects and barriers sit under `Near` (shown by the streamer's distance switch, G-53),
the zone paint in the ground surface. Benches, waste baskets, drinking water, post boxes, toilets,
power poles and towers, bollards, gates are small procedural models (`DetailModels`: 24 to 96 triangles, the lattice tower 504). Mapped street lamps replace generated poles within 14 m. A shelter is added for a
`public_transport=platform` node with none within 20 m, and every shelter gets a bus-stop pole.
Walls (with a pilaster every 4 m), retaining walls, hedges, fences (posts and two rails), kerbs,
jersey barriers and guard rails are thin merged boxes; a segment is cut where it would stand in a
carriageway and drawn only by the chunk holding its middle. Walls, fences, hedges, jersey barriers
and guard rails block walking (closed boxes); kerbs do not. Heights: the mapped `height`, else wall
1.9, fence 1.5, hedge 1.2, retaining wall 1.6, kerb 0.15, jersey 0.8 m (estimated). Tree rows are
trees every 7 m. Platforms: a railway platform is a 0.9 m slab with a yellow edge line and a shelter
every 40 m, a bus platform 0.18 m; both have colliders. Pitches are marked ground (grass, or rubber
for courts, clay for kabaddi) with the lines of the mapped sport (football and hockey with boxes
and circle, cricket the pitch strip and creases, basketball, tennis, volleyball and badminton,
kabaddi; a plain marked field when no sport is mapped); playgrounds, running tracks and allotments
are covers of the ground shader (`COVER_TRACK`, `COVER_PLAYGROUND`, `COVER_ALLOTMENT`); a swimming
pool is flat water on the ground with the water shader (clear aqua, `pool_water`, vertex red 0) and
a paving rim. Nobody swims yet (the culture note's swimming is a later task).

### G-194: Area character comes from `data/areas/palettes.json`, one loader, by boundary
`AreaPalettes` (`src/game_world/city/area_palettes.gd`) is the only reader of the godot-areas file
(format 1, derived from `areas.json`, never hand-edited): `default` and `areas.<id>` with `walls`,
`roofs`, `roof_types` (shape: weight), `storeys` (bins "1", "2", "3", "4-5", "6-9", "10+": weight)
and a `boundary` (circle: centre, radius; corridor: spine, half width; world metres). The area of a
building is the one whose boundary contains its footprint centre with the smallest distance over
radius (or half width); none: `default`. A storey count is the bin by weight, then a count inside the
bin (10+ is 10 to 12). The palette is applied only to what OSM does not map: houses with an
estimated height (storeys), buildings without `roof:shape` (roof types, houses up to three
storeys), without `building:colour` or `roof:colour` (walls, roofs); mapped tags always win. The
`default` entry changes nothing: outside every area the 12 plasters, the legacy roof rule and the
data's storeys apply as before G-190.

### G-195: Measuring the detail
`tests/tools/city_shot.gd` (draw calls, primitives, objects, worst build and main-thread ms) at
T. Nagar, Mylapore and the Marina, the same tool and world on `ab3acba` and on this branch; numbers
in `handoff.md`. The machine was loaded by other agents (load average 8 to 9), so the milliseconds
are worse than a quiet run; the counts are exact.


### G-200: The area atlas is researched data in `data/areas/`, one claim at a time
`areas.json` (31 areas), `landmarks_shortlist.json` (83 landmarks), `palettes.json` and
`coverage.json`, with JSON schemas and `tools/geo/tests/test_areas_data.py`. Every statement that
looks like a fact is a claim `{text, status, source}`: `sourced` (a URL says it), `osm` (read from
the extract or the built world), `estimated` (with a `basis`) or `unverified` (no source, never to
be shown as fact). Wall colours, roof weights, storey weights and street widths are always
`estimated`. Tamil names are only OSM's `name:ta` (or the Tamil `name`) and every one says "needs
native review". No business or brand names: malls and IT parks are generic entries that keep only
their OSM id. `docs/areas.md` is generated from this data.

### G-201: Area boundaries are circles and corridors from the district data
Centres are the world's own district and settlement points (or OSM place nodes and polygon
centroids); a circle's radius is half the distance to the nearest other centre, clamped 450 to
2200 m, or set from an OSM polygon; linear areas (Marina, OMR, Ennore port, airport axis, Anna
Nagar, Kodambakkam to Vadapalani) are corridors round a spine of those points. A building belongs
to the containing area with the smallest distance / radius. Not administrative borders; they exist
to pick a palette.

### G-202: `palettes.json` schema
`{format, roof_shapes, storey_bins, default, areas: {id: {type, walls[hex], roofs[hex],
roof_types{shape: weight}, storeys{bin: weight}, boundary}}}`. Roof shape keys are
`enums.ROOF_SHAPES`; storey bins are `1, 2, 3, 4-5, 6-9, 10+`; weights sum to 1. Derived from
`areas.json` by `python -m chennai_geo.area_palettes` (a test fails if it is stale), never edited
by hand.

### G-203: Landmarks are found by name in the PBF, not by hand-copied coordinates
`tools/geo/chennai_geo/area_lookup.py` (pyosmium, one pass, no Overpass) returns candidates with
centre, footprint, area and key tags; the shortlist keeps the checked best candidate per
landmark with its OSM type and id, footprint, levels and height tags, Wikidata id from OSM and
Commons file titles with licences (titles only, no images). Tiers: A hand-made hero, B parametric
kit (parameters in `tier.params`), C recoloured standard building. Not found by name (Pulicat Lake
as a polygon, the Egmore station building, the Mylapore tank water) is listed in
`not_found_in_osm`.

### G-204: Coverage numbers come from two places
`area_coverage.py` counts levels, height, roof shape and use from the built world, and colour,
material and roof tags from the extract (the world format keeps no colour or material). In the 31
areas levels are mapped for 3.9 % of buildings (four fifths of them in George Town and Parry's
Corner); height, roof shape, colour and material tags are each under 0.2 %.



## G-170: Control settings: one shared object, one save section, live
`ControlSettings` (`src/ui/touch_controls/`) holds the preferences: driving scheme (only `wheel`
exists; the tilt and buttons schemes are named in the proposal but not built, by the owner's
decision), left-handed, look sensitivity (0.5 to 2.0), invert-Y, button size (small 0.85,
medium 1.0, large 1.15 of the 915x412 dp sizes), opacity, haptics, run toggle. `shared()` is the
instance the game uses (loaded once from the save file); a setter saves and emits `changed`, and
the walking and driving controls re-lay themselves out at once. Saved in the existing save file
(`SaveStore`) as its own section `chennai-controls-v1` with `version: 1`: additive (`SaveStore`
keeps sections it does not know, so `src/missions` is untouched), each field falls back to its
default when missing, wrong-typed or out of range, and a newer file is read field by field. The
pause menu gets one row per setting (`ControlSettingsRows`, same one-button-cycles-the-value
pattern as time, weather and sound). Tests give their own instance with its own `path`.

## G-171: Walking stick: dead zone 0.12, auto-run with hysteresis, no RUN button
`MoveState` (pure): radial dead zone 0.12 (the rest rescaled from zero), run above 0.85 of the
stick's travel, back to walking under 0.70 (between the two nothing changes, so a wobbling thumb
does not flicker between gaits). The RUN button is gone. A walking stick is capped at 0.80 so
`PlayerController`'s own 0.82 rule never contradicts it (it is the controller's `run` flag that
decides). With "toggle run" on, the edge of the stick no longer runs; a RUN button (shown only
then; a press of the pad's left-stick click on a pad) latches running until the stick is let go.
`TouchControls.move` is still the raw stick (the existing G-66 test reads it); the rig applies
`MoveState` to touch, pad and keys alike.

## G-172: Look: sensitivity, invert-Y and a glide that adds no distance
`LookState` (pure): a drag is pushed in UI units, scaled by sensitivity, vertical flipped when
invert-Y is on, and delivered through a 30 ms low-pass (`step(dt)`). The glide is the inertia: the
view settles for about a tenth of a second after the thumb leaves, but a 286-unit drag turns the
camera exactly as far as before (the G-66 test's 1.4 to 1.75 rad still holds), so there is no
overshoot to fight and sensitivity 1.0 is the old feel. The right stick pushes 440 units a second
at full tilt through the same object.

## G-173: Jump: 100 ms buffer, 80 ms coyote time, in the body
`JumpState` (pure) is kept by `PlayerController` (three additive lines in `step`, plus
`press_jump()` for the rig). A press up to 0.10 s before landing jumps on landing; a press up to
0.08 s after walking off a kerb still jumps; one jump per press and per leaving the ground. The
rig no longer decides when to jump, only when a press happened. JUMP is a smaller button above
ACTION (70 dp at medium).

## G-174: Steering by sliding: relative drag, auto-centre, progressive and speed-sensitive
`SteerState` (pure) and `SteerZone` (the node over the steering side of the screen). The thumb
lands anywhere (a ring shows where); 70 UI units of sideways drag from that point is full lock;
the value eases to the drag at 15 a second and back to centre at 7 a second on release; a slide
under 0.04 is a resting thumb. `SteerState.shape(x, speed_share)` is applied in `DriveInput` to
touch and stick (the keys steer fully, as before): `|x|^1.6` (progressive) times a speed factor
that falls smoothly from 1 at a standstill to 0.65 at top speed. Full lock at a standstill is
exactly 1, and a firm slide (1.0) at a third of top speed still gives 0.9 or more, so what
the Three.js handling tests measure (steer set directly on the vehicle, `test_vehicle_handling`)
is untouched and a driver sliding fully in town gets within 10 % of the old full lock. The
vehicle's own lock already narrows with speed (`max_steer / (1 + 0.09 v)`), which is why the
extra reduction is gentle. Needs a real thumb to tune: the exponent and the 0.65 are first
guesses from the prototype, in one place each.

## G-175: Reverse by holding BRAKE; the gear is a readout
`ReverseHold` (pure): BRAKE held 0.4 s while `|speed| < 0.3 m/s` starts reversing; releasing
BRAKE, or pressing GAS, stops it; braking from speed never reverses (the 0.4 s only counts once
stopped). `Driving.reverse_on_hold` (off by default so every earlier test and tool is
unchanged; `PlayWiring` turns it on) drives `Gearbox` through one new method, `set_now`: R while
reversing (throttle `-brake_amount`, so a half-pulled pad trigger reverses gently), D after. The
P / R / D chips, the `gear_*` actions and the D-pad gears are gone; `Driving.select_gear` stays
for tests and scripted use. `DrivingControls` shows REVERSE on BRAKE while it happens and a
"hold to reverse" hint on it otherwise. Analogue triggers: `Driving.gas_amount` and
`brake_amount` (1.0 for a key or a touch) scale throttle and brake.

## G-176: ACTION is one button fed by `ActionContext`; GET IN is a source
`ActionContext` (pure) is the small interface: `add_source(Callable)` where the Callable returns
an `ActionCandidate` (label, priority, distance, activate), an Array of them or null;
`best()` takes the highest priority and then the nearest; `trigger()` runs it; dead Callables
(freed owners) are dropped. Priorities are constants: ENTER 20, BOARD 30, TALK 40, PICK UP 50,
HAND OVER 60 (a waiting fare beats a car beside you). `TouchControls` owns one
(`action_context`); the big round ACTION button shows the best label, dims (not hidden, so the
layout is stable and the thumb finds it) and ignores presses when there is none. `DrivingWiring`
registers GET IN. The missions layer, boarding of fares and the dialogue have no talk, pick-up
or hand-over interaction in the game yet (fares are automatic), and `src/missions` is closed to
this task, so nothing else registers today; each is one `add_source` call when it exists. The
keyboard's E and the pad's A press the same button (`player_action`).

## G-177: One pure layout for every control set; left-handed is its mirror
`ControlsLayout.foot(area, settings)` and `.driving(...)` return every rectangle (buttons, the
stick's resting ring, the stick/look and steering zones) from the size of the play area. The
right-handed layout is computed, the left-handed one is `x' = width - x - w` of it, so the mirror
is exact by construction and the nodes only copy rectangles. Sizes are dp at the 915x412 base
(ACTION 104, JUMP 70, RUN 70, GAS 100x124, BRAKE 100x100, HORN 56, EXIT 100x52), scaled by the
button-size setting and never under 48. New schemes or combat buttons add keys here. Medium
buttons are at least 48 px on a 640x320 screen (the old G-66 rule); small is 0.85 and is under
48 px there (48 dp at the base): noted, not tested.

## G-178: Gamepad through named actions; glyphs follow the last device; vibration on crashes
`ControlActions` registers at run time (keyboard kept): `player_action` (E, A), `player_jump`
(Space, X), `player_run_toggle` (left-stick click), `pad_pause` (Start), and the raw stick
actions `pad_move_*` and `pad_look_*` with dead zone 0 (consumers apply their own once).
`DriveInput`: RT gas and LT brake (analogue), Y horn, B exit; the left stick steers through the
same curve as a touch. Start pauses and resumes (`Main._unhandled_input`, five additive lines).
Synthetic `InputEventJoypadMotion` / `Button` events parsed into `Input` drive all of it in the
tests, through the same `MoveState`, `LookState`, `JumpState`, `SteerState` as touch.
`DeviceTracker` notes which device sent the last event (a stick must move 0.5 to count); the
ACTION, JUMP, GAS, BRAKE, HORN and EXIT buttons show a small badge (A, X, RT, LT, Y, B; keys on
a keyboard) when it is not touch. `HapticsPlan` turns a crash outcome into a phone buzz or a pad
rumble (thrown strongest); `DrivingWiring` plays it on `Driving.crashed` unless haptics are off.
Kerb and speed-breaker ticks are not built. The D-pad is left to menu focus.

## G-179: `ControlsGuide`: one data source for "what do the controls do"
`ControlsGuide.rows(mode, device, settings)` returns `[control, what it does]` rows for walking or
driving on touch, pad or keyboard, following left-handed and toggle-run. The pause menu and the
title's CONTROLS page can both read it (the title agent may stub the same name; reconcile at
merge: this one is `src/ui/touch_controls/controls_guide.gd`).


### G-205: Malls are generic entries with a research-only name field (TD-18)
`landmarks_shortlist.json` holds 16 shopping complexes (kind `mall`, tier B), found by scanning the
extract for `shop=mall` and for `building=retail|commercial` of 8,000 m2 or more or five levels or
more. `names.en` is "Shopping complex, <area>", the sign is `sign` = `வணிக வளாகம் / SHOPPING COMPLEX`,
`osm.osm_name` is null, and the OSM name sits only in `research_name` (marked research only; a test
keeps it out of every other field). Also added: Sowcarpet and Flower Bazaar, Marina Beach Market.

## G-160: Title fonts: Barlow Condensed and Noto Sans Tamil (SIL OFL)
The title uses Barlow Condensed Bold (menu rows, page names, the chip, spaced OPEN WORLD) and
ExtraBold (the big CHENNAI), and Noto Sans Tamil Bold for சென்னை, as the landing-page design
asks. Fetched from `raw.githubusercontent.com` (the google/fonts repository, `ofl/barlowcondensed`
and `ofl/notosanstamil`; that host is allowed from this container). Barlow is stored unmodified
(110 KB each). Noto Sans Tamil is a variable font (340 KB): it is frozen at weight 700 and cut to
Tamil, Latin and a few punctuation marks with fontTools (56 KB). Files are in `assets/fonts/title/`
(a folder of its own: the sync tool owns the `.woff2` files beside it), licence rows in
`assets/LICENSES.md`, licence texts beside the fonts. `TitleFonts` loads them lazily; a missing
file falls back to the theme font. The display face lists the Tamil face as its fallback, so one
font draws a mixed line. A test checks that every glyph of சென்னை exists (`has_char`) and a
screenshot shows them drawn.

## G-161: The title menu follows the landing-page design
Rows CONTINUE (only with a save; shows the real "Stage N · ₹money · D of T stages", or "Free
roam" when every stage is done), NEW GAME (first launch: "Begin in Chennai: Stage 1, <first
stage's title>"; with a save: "Start again from Stage 1"), SETTINGS, CONTROLS, ABOUT, QUIT (where an
app can quit). The primary row (CONTINUE, else NEW GAME) has the amber bar and a soft pulsing glow
and the focus. Every row is a `TitleRow` (a Button with a title and subtitle, ≥ 48 tall). Hover and
focus show a pale plate, an amber bar and a 4-unit nudge; rows slide in one by one (0.35 s + 0.08
s per row, 0.6 s tweens), the name parts rise, the chip comes last (0.9 s). The summary comes from
`Main.title_summary()` (live `MissionSession` and the save file), so `ui` knows no game system.
Layout budget: the screen is never shorter than 412 units, and six 48-unit rows are 288 of
them, so the brand is cropped to the height of its letters (`_slot`: Tamil 1.2, CHENNAI 0.9, OPEN
WORLD 1.15 times the font size) and the foot counts only the credit's 15 units (the chip rises
from the corner on the right, away from the menu). At 915x412 nothing scrolls; the rows sit in a
ScrollContainer for anything smaller. A test (`test_ui_layout`) checks every row is inside the
screen, off the credit, and needs no scrolling, at four screen sizes with and without a save.
The shade is one 192x96 texture (the prototype's left-to-right gradient plus the dark foot),
one full-screen quad; the prototype's radial vignette was left out (a second full-screen layer).
Node names changed: the first row is `Continue` or `NewGame` (was `Play`); `Main.title.primary_row()`
is the row with the focus.

## G-162: SETTINGS is the pause menu's settings, from one list
`Main._add_pause_menu` adds Time, Weather and Sound to the pause menu and to the title's SETTINGS
page in one loop (`add_setting(id, label, press)` on both), so they cannot drift apart. A press
relabels the button and tells the title (`settings_changed`), whose chip shows the clock and the
weather. Settings are plain buttons (≥ 48 tall) on dark plates so they read over a bright sky.

## G-163: CONTROLS is read-only and data-driven from `ControlsGuide`
The CONTROLS page draws `ControlsGuide.groups()` (ON FOOT, DRIVING, ANYWHERE; control and what it
does) in three columns, and nothing else on the title knows a control. When the controls scheme
is redesigned, change that one list (a test checks every row of it is on the page).

## G-164: The title camera tours a seeded spot of the live city
`TitleWiring` (`src/app/title_wiring/`) owns the title camera. At launch a seed (the clock, or
`Main.title_seed`) picks Marina, T. Nagar or Central (`TitleSpots`: target point, heading,
distance, height, a ±0.22 rad sine sweep over 64 s: the prototype's slow alternate drift, about
1 m/s). With `tour` on (default whenever there is a display; headless runs, so every other suite,
keep it off) the streaming focus moves to the spot during loading, behind the loading screen:
`CityWorld.focus_node` and `CityLife.focus_node` become a marker there, so the traffic, people
and parked vehicles are the real ones of that street. The player is frozen
(`process_mode` DISABLED) so they cannot fall through ground that is no longer streamed. CONTINUE
and NEW GAME call `release()`: focus goes back to the player, the loading screen shows its one
honest step ("Building the streets around you") and the player is let go when the chunks within
60 m of them are in (`world_ready_around`, game time). Coming back from play (QUIT TO TITLE) the
camera just drifts over where the player is (no focus move: a driven vehicle must keep its
ground). The chip's place name is the nearest landmark within 700 m, else the nearest district of
the tile's index (`TitlePlace`, only names in the data: Marina Beach, T. Nagar, "Evening Bazaar"
for the Central spot, because the data has no landmark at the station). The weather and light
come from `GameLoop.clock` and `Weather` through `CityEnvironment`; the title adds no world.
Cost of the tour: the wait on CONTINUE (a few seconds on a phone while the player's streets load).

## G-165: Rain, lightning and reduced motion on the title
The camera's own `CityEnvironment` rain (one box of 36 m round the camera) shows only as a few near
streaks from a camera 25 m up, so the title adds two `RainView` layers in front of the camera
(the prototype's middle and far drops): box 76x44x76 m, 32 m ahead, 900 drops; box 220x90x220 m,
120 m ahead, 1100 drops, longer, wider streaks. Same shader and code as the existing rain
(`RainView` got optional box, streak and width parameters); one draw call each, hidden when dry.
Lightning is a full-screen additive flash (0.55, 0.75, 0.35 with a fade, 4.5–12 s apart, from
a seed) only while it rains and the launch drew a storm (one launch in three): `Weather` stays
clear or rain (G-87), "storm" is a title decoration and the chip says "Storm" only then. Left out
and why: splash rings and ripples on the road (at 25 m up they are a pixel or two and need a
road-height decal pass), the drifting mist bands (the rain already thickens the haze and the
road shine in `Lighting`), thunder and rain sound (sound is suspended on the title by design),
the radial vignette. Reduced motion (`DisplayServer.accessibility_should_reduce_animation() == 1`: Godot
answers -1 when a platform cannot say, which must not count as on; read by the title menu and
the wiring, settable before they enter the tree): no slide, nudge, glow pulse,
camera drift or lightning; the chip says Rain. Nothing runs while loading: the wiring's `_process`
is off until the title is shown.

## G-166: The loading screen is restyled like the title
`LoadingScreen` keeps its contract (real steps from `Main.STEPS` in order, `begin_step` / `finish_step` /
`fail`, a frame between steps, TRY AGAIN and CLOSE, no percentage, nothing animated, no `_process`, no
fade over the first frames) and takes the title's look: the dark backdrop with one faint warm
gradient quad, சென்னை over CHENNAI over a spaced OPEN WORLD (the title's fonts), and on the right a
row per step with a mark (waiting: hollow ring, current: amber ring, done: filled amber, failed:
red), the English name and, where listed, the Tamil beneath. A thin bar moves by one share only in
`finish_step`. One tip (`TIPS`: public facts and control hints) changes only in `begin_step`. If a step
runs long `Main`'s existing 5 s heartbeat calls `show_slow(step, seconds)`: one dim line, no timer in
the screen. The screen is two columns so the failure (text and two 48-unit buttons) fits at 412 high.
Tamil lines (`LoadingScreen.TAMIL`): "சென்னை வரைபடத்தைப் படிக்கிறது", "தெருக்களைப் படிக்கிறது", "உங்களைச்
சுற்றியுள்ள தெருக்களை உருவாக்குகிறது", "வாகனங்களை நிறுத்துகிறது" were written by the model and **need
native review** before release; a step without an entry shows English alone.


### G-180: Landmark candidates are ranked from the same OSM extract, not Overpass
`python -m chennai_geo.cli landmarks-rank` reads the clipped Tamil Nadu PBF (`world.osm.pbf`) with
pyosmium (nodes and assembled areas, ways and multipolygons) and keeps objects inside the world
(ring 3 playable shape) that carry `wikidata` or `wikipedia`, or are a landmark kind: tourism
attraction or museum, `historic=*`, place of worship (temple, church, mosque by `religion`),
railway station, lighthouse, tower, and temple/church/mosque/stadium/civic/government/
university/hospital buildings. Linked objects that are not buildings to model (places,
boundaries, roads, water, land use) and businesses (`brand`, `shop`, hotels; TD-18) are not
candidates. A point inside a polygon of the same kind joins it (Chennai Central's station node
gives the station area its `wikidata`), then objects sharing a `wikidata` merge (the largest
polygon is the footprint). The score (Wikidata 40, Wikipedia 30, Commons 6, kind 0-22, footprint
area up to 20 on a log scale, Tamil name 5, height or levels 4, unnamed -30) only orders the
list for choosing what to model next. Output `data/landmarks/candidates.json` (footprints for
the top 400) and `COVERAGE.md`. Overpass is not used: it was unreliable from the build container
and the PBF is already the world's single source.

### G-181: One spec per landmark, the OSM part filled by a tool, the rest by research
`assets/landmarks/<id>/spec.json` (format 1). OSM parts are named with roles: `model` (drawn on
its OSM outline), `model_rect` (drawn on the outline's minimum rectangle where OSM's outline is
not the building's own), `area` (under the model), `info` (names and links only). `cli
landmark-osm` writes each part's footprint, tags, centroid, area and minimum rectangle, and the
landmark's `origin` (main part's area centroid) and `yaw_deg`; OSM's `height` tag goes to
`height.osm_tag`. By hand: names in Tamil and English with their sources (OSM first; a Tamil name
not from OSM is marked for native-speaker review), the height with its source, alternatives and
the reason for the choice, style (with disagreeing sources recorded), colours, materials, facts
each with a source URL, Commons references (title, author, licence, URL, use), the kit and its
parameters, budget, LOD distances, collision plan, what is estimated, and for temples the respect
rule. `LandmarkSpec.validate()` checks all of it; the game lists landmarks in `index.json`.

### G-182: Reference photos are listed from Commons, never committed
`chennai_geo/landmark_refs.py` lists Commons files (category members, search, `imageinfo` with
`extmetadata` licences), one request every 3.5 s or slower, a descriptive User-Agent with no
personal data, an on-disk cache, and on HTTP 429/503 one wait of `Retry-After` (else 120 s) and
then stop. Thumbnails come from `upload.wikimedia.org` (the API's thumb host is not reachable).
Downloads go to a scratch folder outside the repository. A photo may become a texture only if
CC0 or public domain (`usable_as_texture`); none is used today. The host rate-limited thumbnail
downloads hard during this work (shared with the coordinator), so few photos were seen.

### G-183: Landmark models are GLBs built by parametric Blender kits from the spec
`tools/blender/landmarks/<kit>.py` builds every spec naming the kit: geometry is collected in
plain Python lists and written as three flat-shaded meshes `LOD0`/`LOD1`/`LOD2` with a linear
vertex colour per face corner, plus `COL_*` boxes (an axis-aligned mesh on a node carrying
position and yaw). The GLB's origin is the spec origin and the model is built in world
orientation, so the game places it with a translation only. `build.json` records the spec's and
the GLB's SHA-256 and the triangle counts; `build_all.sh` builds twice and fails if any byte
differs (deterministic: no random numbers, no timestamps, no set iteration). The game test
compares the hashes, so a spec edited without rebuilding fails CI (CI has no Blender).

### G-184: Five kits, shaped by OSM outlines and the references
`gopuram_complex` (gopurams on their OSM footprints with stone base and passage, tapering
painted tiers with cornices, corner and mid-face pavilions, pilasters, niches and abstract
coloured stucco forms, barrel crown and finials; the compound wall with ochre bands, open at the
gateways; shrine towers; mandapams on the OSM buildings inside the compound; flagstaff; the
tank's striped steps above the city's water and its central mandapam), `colonial_clocktower`
(Ripon Building), `station` (Chennai Central and Egmore: arcaded storeys, arch hoods, pilasters,
corbel-arch frieze, pavilions and towers with pyramid caps or onion domes and chhatris, clock
faces, belfry, roof sign boards, a three-span train shed), `tower` (Anna Nagar Tower, ported
from the retired GDScript `LandmarkMeshes`/`LandmarkProfiles` so there is one landmark system),
`lighthouse` (banded triangular tower on its OSM outline, gallery, lantern, and the base blocks OSM maps as building parts at their tagged heights). The modern mall kit
was not built (no landmark mall chosen; a mall's name is a business name).

### G-185: Placement, LODs, collision and the buildings a landmark replaces
`CityWorld` reads the specs on a worker and `LandmarkModels.build` loads and instantiates each GLB
on the same worker (`ResourceLoader.load` off the main thread), outside the tree: a `Placed` node
at the spec origin in `WorldOrigin.GROUP`, the three LODs with contiguous visibility ranges from
the spec (each LOD ends where the next begins, 12 m margins) and the shared vertex-coloured
landmark material (one draw call per landmark), the `COL_*` boxes as `BoxShape3D`s on one
`StaticBody3D` (Jolt), and only the real public name as `Label3D` signs (Tamil above English).
`ChunkBuilder` drops every chunk building whose vertex average lies in a landmark's exclude
outline before building meshes, colliders and furniture; the world builder does the same when
the world is rebuilt (`build --max-ring 3` passes `exclude_outlines()`). The committed world was
not rebuilt in this branch (binary diffs shared with other agents); the run-time filter covers it.

### G-186: Where references disagree
Kapaleeshwarar east gopuram 37 m (two sources: 120 ft) over Wikipedia's 40 m; Ripon Building
43 m (Wikipedia) over 41.5 m and an outlier 58 m, neoclassical (two sources) over
"Indo-Saracenic and neoclassical"; Ripon's size 85 x 32 m (Wikipedia) against OSM's 68 x 20 m: the
model follows OSM. Chennai Central 41.5 m (136 ft). Egmore: no published height; 24 m estimated.
Chennai Lighthouse 45.72 m from OSM's tag (agrees with the Directorate's 46 m). Chennai Central:
OSM maps no outline for the heritage building, only the frontage way 214739119 (`building=roof`);
the model stands on that way's minimum rectangle (`model_rect`), and the clock tower is placed
about two thirds along the front from the west, where the reference photo has it and where the
frontage outline has a bump.

### G-187: Temples are architecture only
No deity figures, images or sanctum; tier stucco is abstract coloured forms; the tank is not
entered (G-152's bund stays). The spec records the rule and a test checks it is there.

### G-189: Malls are generic, named only by their category
The `mall` kit (podium on the OSM outline, glass atrium front with mullions and transoms,
cladding fins, shopfront glazing, entrance canopy, atrium roof light, rooftop parking or plant, a
plaza strip within the outline's tolerance) builds the shortlist's malls (godot-areas,
`kind: mall`): the first is OSM way 154030370 in Royapettah. No real name, logo or livery
anywhere: the spec's names and sign are "வணிக வளாகம் / SHOPPING COMPLEX", `osm.withhold_names`
keeps the way's name, brand and links out of the spec, the validator rejects them for any mall,
and no Commons reference is listed (their titles name the business). Heights are estimated.

### G-188: Measuring landmarks
`tests/tools/city_shot.gd --no-landmarks` builds the same city without landmark models (OSM
buildings in place); `--frames=N` prints average and worst frame time over N rendered frames.
Numbers in `handoff.md`.

## Navigation and spread (G-280 to G-289, agent/godot-nav), 24 Nov 2026

Owner's phone report: every mission started next to the last one, there was no map, the circles on
the ground were unexplained, and the people to pick up could not be seen.

### G-280: Stages are spread over the whole city; consecutive ones start 2 to 8 km apart
Ten of the 21 stages left the Anna Nagar test box for real districts: Kilpauk, Perambur, Chetpet,
Saidapet, Vadapalani, Ambattur Industrial Estate, Flower Bazaar, T. Nagar, Besant Nagar and
Santhome. Four stay in Anna Nagar because the fiction is there (the walk from home, the cross-town
race, Tower Park, the Roundtana). Stages 16 to 21 changed order (stadium biryani, wedding,
planted chain, Mumbai Mail, beach road brawl, harmonium thief) so the Central and Egmore stages
are no longer back to back. The rule, tested for all 26 (`test_stage_spread.gd`): the first marker
of a stage is 2 000 to 8 200 m from the last marker of the one before, the stages use at least 15
districts and span more than 10 km both ways, and everything a moved stage places (markers,
kerbs, enemies, the vehicle parked for it) is on a street, outside buildings, on chunks the
regional world decodes.
How: `tools/rules/respace_stages.gd` moves each stage as a whole (first marker to the nearest
main road of the chosen district, the others at their original distances, the bearing searched in
15 degree steps for the least change, slid along the road until neither the marker, its kerb nor
the parked vehicle is in a building) and writes `tools/rules/stage_sites.json`;
`tools/rules/apply_stage_sites.py` folds it into `content.json` with the new texts. Kerbs for the
moved stops carry no hint (`kerbSide` 0) and are reproduced by `FareSpots` on the regional layout
(the v1 box does not reach Perambur or Besant Nagar). Parking: `auto-park` moved to the Perambur
pick-up; `car-chetpet`, `bike-saidapet` and `bike-kodambakkam` are new. Changed expectations in
the ported tests (stage order, "later stages start near the last end", district names of two
stages, the label of stage 2) are marked CHANGED with the reason.
Not moved: the 13 city jobs (their stops are still in Anna Nagar except four), life places and
the stories; the stage text for 13 stages names real roads and districts from the data.

### G-281: The minimap and the full map draw the world's own road data, at 10 Hz
`Minimap` (src/ui/minimap): a round translucent plate (`clip_children` on a disc, so no per-segment
clipping), roads in two weights as one `draw_multiline` each under one canvas transform, an arrow
for the player, the mission's marker as a glyph (shape per kind, colour per kind, see G-282),
and, off the plate, an arrow pinned to the rim with the distance in metres (`MapProjection`, pure
and tested). Turns with the player (what is ahead is up) or north-up: one saved option
(`MapSettings`), a row on the pause menu and the title's settings. Hazard zones and a followed
target (G-144) are drawn on it as before. The layer refreshes it at 10 Hz of game time and the
roads only after 100 m of travel (`MapRoadFeed.nearby`, from the layout's segment grid; no second
data source). Tapping it opens the full map.
`FullMap` (CanvasLayer 8): north-up roads of the neighbourhood (every street within 4 km, the main
roads of 12.5 km, read on a worker thread by `MapRoadFeed.wide_task`), the places with their names,
the mission's marker pinned to the edge with its distance, a legend of the kinds on the map, a
scale bar, drag to pan, + and - to zoom (four steps, 450 m to 5.2 km from the centre to the top),
ME to recentre, CLOSE and Back. It holds the game while open (unless the pause menu already has),
and carries "© OpenStreetMap contributors". Pause menu: MAP button.
The corner map sits under the PAUSE row, as large as fits without covering a button of either
control set (tested at 915x412, 640x320, 1830x824, right- and left-handed); on 640x320 there is no
such place and it is hidden (MAP in the pause menu still works). JOBS was under PAUSE since G-115
(same rectangle): it is now left of it.

### G-282: Markers say what they are
`MarkerKind` (src/missions): PICKUP, DROPOFF, MISSION, FIGHT, VEHICLE, PLACE, TARGET, each with
words ("Pick up", "Drop off", ...) and a colour (green, blue, amber, red, light blue, teal, white);
`MissionSession.target()` carries the kind. `MissionBeacon` was redrawn: a tall thin beam of light
whose width follows the distance (readable from 1 km), fainter near the camera; a floating icon
whose shape is the kind (arrow down, cube, diamond, cross, sphere, dot); a label that stays one
size on screen ("Pick up - 420 m"); a thin ring of the target's real size only inside 45 m (gone by
70 m); no filled discs. A target beyond 1 000 m is drawn at 1 000 m in its direction (the camera's
far plane is 1 500 m), with the true distance in its label. Places you can enter show their name
and a small ring only within 90 m (they were five teal rings visible all over the neighbourhood).

### G-283: Passengers are visible at the pick-up and on board
`MissionSession.upcoming_fare()` shows the people waiting at a stage's pick-up while the player is
still on the "get in the vehicle" objective (they used to appear only once the pick-up objective
was current). `FareFigures`: a waiting person faces the player and, within 220 m, waves
(`FareWave`: right arm raised, forearm swaying, set on the skeleton after each advance; there is
no wave clip in the cast, so it is procedural, and one call to replace); people inside the vehicle
are seated with the pose of agent/godot-anim (`SeatPose`, merged: hips on the seat anchor, `sit` 1.0), and
disappear after they step out at the drop. A patient is still not drawn inside the ambulance.

### G-290: One glass look for every HUD and touch button
Owner feedback on a phone: buttons boxy, too big, heavy yellow fill, the yellow PAUSE block ugly.
`UiTheme` is now the one factory (`glass_box`, `glass_plate`, `style_glass`, `icon_button`) and
`UiIcons` draws the few icons (pause, exit, jump) from lines, so no asset licence. A button is a
circle or pill of dark translucent glass (alpha 0.42) with a 1 px light outline and white
text or icon; the accent (amber) is only the thin outline of the primary action (ACTION on foot,
GO INSIDE, a dialog's main button) and the translucent fill of a pressed or held button. The drawn
shape is inset inside a larger hit area (`StyleBoxFlat.expand_margin` negative, or `TouchButton.VISUAL`
= 0.8), so PAUSE is 40 to the eye on a 48 target, ACTION 70 to the eye on 88 (was 104), GAS and
BRAKE are circles of 92 and 76 (were 100x124 and 100x100 boxes). JUMP and RUN keep a 70 hit
area because the 640x320 test needs 48 real pixels. EXIT and PAUSE are icon buttons, 48 each.
Nothing in `test_*_layout.gd` was loosened; `test_hud_glass.gd` adds the same checks (inside the
screen, 48 target, no overlap) for 915x412, 1830x824 and 2400x1080 on foot and driving.

### G-291: The performance overlay is off by default
The FPS line was on screen in play. `DebugSettings` (one class, save section `chennai-debug-v1`)
holds `perf_overlay`; `DebugHud` shows its panel (now top-centre, not top-left) only when it is on.
Switches: the pause menu row "Performance overlay: On/Off" and a hidden gesture, five taps within
0.8 s of each other on the top-left 64x64 (`CornerTaps`, pure, tested in game time).
`TouchControls` leaves touches in that corner unhandled so they reach the HUD. The perf agent's
overlay (`PerfOverlay`, `PerfWiring`) now reads `DebugSettings.shared().perf_overlay` and listens to
its `changed`; its Settings row and three-finger tap call `DebugSettings.toggle`. `QualitySettings.overlay`
is no longer read (the field stays, saved, so old saves load). One switch, one row id (`PerfOverlay`),
added by `PerfWiring` to both the pause menu and the title. The overlay's numbers and SWITCHES button
moved to top-centre under the FPS line (they sat top-left over the mission column).

### G-292: The top-right row no longer stacks JOBS under PAUSE
`MissionHud`'s JOBS button and the PAUSE button had the same rectangle (JOBS was hidden under
PAUSE and could not be pressed). The row is now, right to left: EXIT (driving), PAUSE, JOBS, with
8 apart and tests for it. The mission column moved up to the corner now that the FPS line is gone.

### G-240: The export leaves out what nothing loads
`export_presets.cfg` `exclude_filter` (both presets) drops `docs/*`, the legacy Three.js cast and
road vehicles (except `player.glb`, `people.json` and the motorbike) and the v1 world chunks
(`assets/world/c/*`). The sync tool's files stay in the repository unchanged. The filter has no
negation, so legacy people are listed by first letter. `tests/unit/test_export_size.gd` resolves
every cast member and vehicle through the real catalogs and fails if one is excluded, if shipped
text names an excluded file, or if a new legacy file would ship unreviewed. Release arm64 APK
162.68 to 115.00 MB locally (`docs/app-size.md`).

### G-241: Size guards on assets
`tests/unit/test_asset_budget.gd`: textures of 256 x 256 or more import VRAM compressed (flat
palettes under 16 KB excepted), no WAV over 200 KB (long sounds are Ogg Vorbis), no GLB embeds a
texture over 1024 px. Textures, audio and meshes were already within these rules, so nothing was
converted.

### G-242: What was measured and not cut
Generated LODs on models that author their LODs (-7 % per cast scene), tangents and shadow meshes
(under 1 %), the world tiles (deflate 2:1, xz would save only 17 %) and the cast's five animations
repeated in every GLB (0.1 MB each, 6.5 MB for 63) are documented with numbers in
`docs/app-size.md`; each needs a phone measurement or an architecture change, so none was applied.

### G-243: Budget in CI
`APK_BUDGET_MB` (260) at the top of `.github/workflows/godot-chennai.yml`: the "APK size against
the budget" step prints the phone APK size and the biggest items (`tools/apk_size_report.sh`) in
the job summary and fails above it; `PLAY_BASE_LIMIT_MB` (200) only warns. The phone APK is the
release export of the "Android" preset (arm64); the smoke APK is not budgeted.
## Taking over traffic (G-300 to G-309)

### G-300: TAKE OVER works on moving traffic and is wired in `Main`
Owner report: the player could not pull a driver off a running car or bike. `Carjacking` (G-128)
existed but nothing added it to the game, and its rule only took vehicles under 1.2 m/s.
`Main._add_carjacking` now makes `Carjacking.make(life, driving)` at the end of the "Parking the
vehicles" step and registers `Carjacking.offer` with the walking controls' `ActionContext` at
`P_TAKE_OVER` (35: above GET IN, below TALK). Rules: car, auto and bike only (`Carjack.KINDS`;
buses and ambulances carry passengers or crews, no rule for them), up to `Carjack.MAX_TAKE_SPEED`
(11 m/s, an estimate) within the usual reach, player on foot and not boarding. Stopped ones are
still swapped in automatically as before and the button then reads TAKE OVER for that vehicle.
For a moving one the AI step caches the candidate; pressing calls `request(id)`, and the next gap
between AI steps re-checks it, swaps the vehicle in where it is drawn (stopped dead, driver at the
wheel) and starts `Driving.enter` with the pull phase; the right-hand door and seat come from
`Boarding`. AI agents are never read from the UI thread. Pulled drivers (adults only by
`CastPicker`, tested) stagger leaning for 0.6 s, then run off; the agent returns to the pool out
of sight once the player is seated, and the player's `Vehicle` is a plain node the traffic pool
never owns (freed only when parked more than `Carjacking.FORGET` m away). `Wanted` has no
instance in the game yet, so `Carjacking.wanted` stays null and only `carjacked` is signalled;
the fall clips come with the animation work (staggering is the fallback).

## G-270: Crash bands by severity, mass share against traffic, contact angle
Owner's phone bug (24 Nov): hitting another bike threw the rider far. Cause: AI traffic is an
`AnimatableBody3D` (kinematic), so Jolt stops the player's vehicle dead as at a wall; the old rule
judged the vehicle's own change of velocity, so a motorbike at 40 km/h into a traffic motorbike
measured 40.7 km/h and was thrown (measured in the yard). Against a parked vehicle (a free rigid
body) the solver already shares the change by mass (35 km/h in: 19 km/h). Now `Vehicle` reports
the hit's other body through contacts (`contact_monitor` while driven, four contacts) and
`CrashRules.severity` scales the measured change by `m_other / (m_self + m_other)` when the other
body is fixed (traffic: the type's mass; the world: unscaled). Bands per kind: under 4 km/h
nothing; under `hurt_from` a **bump** (a wobble, no damage, the `bumped` signal, not a crash for
missions); under `fall_from` **shaken**; under `throw_from` a **fall** (open seats only: off to
the side at 35 % of the speed, 1 m/s up, lies 0.6 s and more); then **thrown** (keeps 70 % of the
speed, never more than the hit took). Bike: 18 / 27 / 35 km/h; auto: 18 / 24 / 38 (TD-29 threw
from 30); closed bodies have no fall band. Contact angle from the push the vehicle got: a
two-wheeler hit from the side falls from 75 % of `fall_from`; a hit from behind never throws.
Measured after (yard, `test_crash_ejection`): bike into a parked bike at 20 km/h, bump 9.3; into a
traffic bike at 20, bump 8.5; at 40, shaken 20.3 (was thrown 40.7); into a parked bike at 55,
fall 31.4 (rider peak under 0.9 m, slides under 5 m); into a traffic bus at 55, thrown 56.9; walls
unchanged (bike 24: shaken, 50: thrown; hatchback 50 shaken, 78 thrown).

## G-271: A wobble, not a launch, for small hits
Every felt hit rocks both vehicles (`Vehicle.wobble`): a decaying roll at 14 rad/s, up to 0.16 rad
on two-wheelers and a third of it on four wheels, gone in about a second; drawn only (the model,
and the rider who rides on it). The parked vehicle hit is shoved by the physics itself; traffic is
moved by the AI and does not yield (weak: no AI reaction to being hit).

## G-272: Crash effects are pooled multimeshes; damage stages on the body
`CrashEffects` (one per `DrivingWiring`, in `WorldOrigin.GROUP`): sparks (48), glass shards (48)
and smoke puffs (24) as three `MultiMeshInstance3D`s with fixed instance counts, moved on the CPU
from preallocated packed arrays and uploaded with one `multimesh_set_buffer` per pool and frame;
hidden while empty (no draw calls). No GPU particles: they compile a particle shader on first use,
do not run headless (untestable) and cost a process material each. The materials are warmed by
one hidden piece each for the first two frames. `DrivingWiring.burst_plan`: sparks 3 to 30 by
severity, glass for cars, autos and buses (a quarter for a bike's lamp, half the other's glass
when hitting a vehicle), none on a bump. Body damage (`Vehicle.damage`, 0.9 per km/h above 4):
from 15 dented (paint 20 % darker through the shared per-colour materials, the body sags 0.025 rad
and leans 0.015), from 55 wrecked (darker again, sags more, smokes from the engine).

## G-273: Effect cost
Measured headless on the desktop (bench, not committed): idle step 1 µs; all three pools full
(103 pieces) 94 µs mean per frame, no static memory growth and no new objects over 600 frames.
A real crash uses about 30 sparks and 36 shards for two seconds. On a phone (4 to 6 times slower
GDScript) that is about 0.5 ms for two seconds after a crash, inside the 2.5 ms budget; not
measured on a phone.

## G-274: Camera shake by trauma
`FollowCamera.add_trauma` (game-feel): offset ±0.16 m and roll ±0.04 rad scaled by trauma², three
sines per axis (no Noise resource, no allocation), decay 1.6 per second; written to the
`Camera3D`'s `h_offset`/`v_offset`/roll so the rig and the collision probe never move. Trauma by
band: bump 0.18, shaken 0.45, fall 0.65, thrown 0.9. `shake_strength` 0 with reduced motion
(`TitleMenu.platform_reduces_motion()` by default).

## G-275: Knockdown poses through a thin interface, with a fallback
`RiderLink` fires hooks `_show_fall(velocity)`, `_show_landed()`, `_show_getup()` on
`CrashFlight`'s phase changes (a link for any body can drive its figure from them). The player's
link is left to agent/godot-anim, whose `PlayerRiderLink._show_knockdown` calls the figures'
`play_fall`, `play_landed`, `play_getup` itself (its G-262); this branch keeps that file as on
feat/godot-chennai so the two merge without a double call (trial merge: no conflicts). Until
that lands the old tipped figure is the fallback. `CrashFlight.RISE_TIME` is 1.2 s, the figures'
`GETUP_TIME` (the same hunk as the anim branch).

### G-260: Procedural poses on the skeleton, after the clip, shared by every person
Seated, falling and the arm swing are poses written to the skeleton's local bone rotations after
the clip each update (`PoseRig`), not new clips: the CC0 library has no seated driving, fall or
get-up clips that match our vehicles, and a pose built from the vehicle's own measured grips fits
every vehicle and every member of the cast (different heights) without retargeting. One rig
helper serves the player (`HumanFigure`) and the streets (`PersonView`). Limbs use an analytic
two-bone solve that turns the current bend plane onto the wanted one, so knees and elbows keep
their hinge.

### G-261: Seats from the vehicle's model, hands follow the steering
`SeatPose`: hips on the seat, spine lean (40 % from the pelvis), legs and arms solved onto the
ride pose's footrests and grips, feet laid flat or onto pedals, fingers closed, head level and
turned into the steering (0.55 × wheel angle, at most 20°). The palms turn with the handlebar (1:1)
or wheel (2.5:1) about the manifest's steering axis; the model's `steering` node turns the same
way. Hand, foot and hub come from the model's nodes (`VehicleModel.measure_ride_pose`), because
the typed pose disagreed with the city bus's grips by 22 cm. A driver who cannot reach leans
further. The driver is drawn in closed vehicles too (G-265). Solves are cached per seat version.

### G-262: Falls dive, roll and lie on the back; get-up in 1.2 s
`Knockdown`: a throw faster than 4 m/s (or one from behind) dives head first and rolls three
quarters of a turn over its air time, landing on the back; a push falls backwards. Landing early
in the dive becomes a forward roll at 5 rad/s. Down: crumple, then lie (one knee raised, head
turned). Up: sit up on the hands, crouch on the knees, one knee, then blend into the clip;
GETUP_TIME 1.2 s, and `CrashFlight.RISE_TIME` was raised from 0.75 s to the same (0.75 s could not
show the four poses without the legs passing through the ground). Joints are kept 6 cm above the
ground once down. API: `play_fall(velocity)`, `play_landed()`, `play_getup()`,
`knockdown_state()`, `got_up` on `HumanFigure` and `PersonView` (docs/handoff.md).

### G-263: Arm swing read from the legs
`GaitSwing` reads each thigh's angle in the hips' frame and swings the arms with the opposite leg
(0.8 rad per radian of leg split while walking), turns the shoulders against the hips (0.3), nods
the head at footfalls and leans the spine (3° walking, 7° added running). Reading the legs keeps
it in step with any clip, rate or blend with no phase bookkeeping; it touches only local
rotations and value types (no allocation, no skeleton-wide update). The jog clip already swings
its arms far back, so the run adds no swing or shoulder turn (adding them crossed the arms into
the body), only lean and elbows bent to ~86°.

### G-264: Walk to run by speed on one stride cycle; quicker run cadence
Walk and run play on normalised one-stride timelines (`use_custom_timeline`), aligned on the
left leg's furthest-forward moment and advanced together at a blended stride rate, so a blend of
the two keeps the legs in step; the run's share follows speed from 2.6 to 4.0 m/s. Run clip speed
4.6 → 4.2 (about 186 steps a minute at 6.2 m/s); `PersonView` run 3.4 → 3.0.

### G-265: Drivers are drawn in every vehicle
With a seated pose, a driver in a car or bus no longer needs hiding; one figure costs what the
player on foot costs and shows through open doors and in screenshots.

### G-266: Passengers sit in the vehicle's own passenger seats
Fares take the model's passenger seats in order (`VehicleType.seats`), not the door anchor, so
two passengers never share a place; they sit down over the last two thirds of entering and stand
up in the first two thirds of getting out. Feet go to a floor about 0.32 m above the road (the
drop capped at 0.5 m for buses).

### G-267: Seat anchors from the model's drawn ground
The driver's seat, aisle, passenger doors and seats were measured from `chassis_to_model_y`, but
the model is drawn at the settled ride height (lower by the springs' sag): riders sank 7–10 cm
into seats. They are now measured from `VehicleModel.settled_ground`. Collision boxes keep their
frame (physics, not changed here).

## Performance on phones (G-250…G-259, branch `agent/godot-perf`, 24 Nov 2026)
Measurements and the owner's instructions are in `docs/performance.md`.

### G-250: One `QualitySettings` with three presets, High is the game as it was
`src/game_engine/quality/quality_settings.gd`: Low / Medium / High as one table of values, saved
in its own save-file section `chennai-quality-v1` (versioned, additive, like G-170), applied
live. High keeps every value the game had before presets (resolution, MSAA 2x, 2048 shadows at
40 m, 260 m streaming, 34/34 pools, six street lights, five physics catch-up steps), so tests
and tools measure the same game; headless runs always start at High.

### G-251: The default comes from the GPU name, the memory and the screen
`QualitySettings.detect(gpu, memory, pixels)` is a pure table with a unit test: unknown and
software GPUs, Adreno 610-639 (the Snapdragon 4/6 class, the owner's Adreno 613), Mali below
G68 and PowerVR start at Low; Adreno 640s/700-729 and Mali-G68+ at Medium (Low on screens over
3 Mpx); flagships at High; anything under 7 GiB of physical memory at Low (phones sold as 8 GB
report about 7.3 GiB). A preset the player picks is kept and never re-detected. The Settings row
cycles Auto → Low → Medium → High → Auto and shows what the level trades in a second line. Auto
also watches play: after a 5 s warm-up, ten seconds under 24 fps drop it one level (a toast says
so) and the lower level is saved as Auto's cap, so a weak phone that the table misjudged settles
on its own; a level the player chose is never changed.

### G-252: `QualityApplier` applies the engine part; the composition root the rest
3D resolution scale (FSR 1 on Medium under Vulkan, bilinear otherwise: Compatibility has no
FSR), MSAA, anisotropy, mesh LOD threshold, no positional shadow atlas (no light casts one), the
shadow atlas size and the sun's reach, the frame cap and physics catch-up steps, streaming
distances and builds at once, haze distance and far plane, rain density, real street lights.
`PerfWiring` (app) adds the traffic caps, figure rules, parked-vehicle reach, title rain layers,
landmark LOD ranges and the light ground/water shaders. The HUD and touch controls stay at the
screen's resolution (only the 3D buffer scales). The coordinator set Low at 75 % with short
1024 shadows for the Adreno 613 (the first brief said 60-70 %).

### G-253: The performance overlay and the perf log
`PerfOverlay` (ui) shows the numbers `PerfWiring` composes: frame average and worst of 120
frames, the scripts' main-thread time (two probe nodes that run first and last in each frame's
process and physics callbacks), the renderer's CPU and GPU time
(`viewport_set_measure_render_time`), physics catch-up steps, `Performance` maxima of the last
second (they are maxima, not averages: Godot resets them once a second), draw calls, primitives,
objects, video and texture memory, AI step and wait, traffic counts, chunk queues and worker
tasks, preset, 3D size, renderer, driver and GPU, a software-renderer or Vulkan-fallback warning,
hitches over 50 ms with what the last one was made of, and a verdict (`FrameStats.verdict`: a side
is busy at 75 % of the frame). Off by default; a three-finger tap or the Settings row toggles it.
Hidden, it builds no text and reads no monitors; the frame sampler, probes and GPU timer stay on
(a few µs) because the log needs them. `user://perf.log` is rewritten every 10 s (header with the
device, then one line per 10 s, the last 15 minutes, a first-against-last-minute drift line in
place of a thermal state Godot does not expose), and printed as `[perf]` lines (logcat). The pause
menu's summary row copies the log. When agent/godot-ui's DebugSettings key lands, the overlay's
on/off moves to it (one line in `PerfWiring`).

### G-254: Live feature switches and a safe mode
`FeatureSwitches` (app): twenty switches (traffic, crowds, parked vehicles, missions layer,
landmarks, decks, street objects, facade kit, trees, far buildings, water, prop colliders, ground
cover detail, water ripples, rain, shadows, street lights, sky, haze, the title's live city). Each
only hides, pauses or simplifies, never frees, so it is instant both ways; chunk layers are
applied to chunks shown later too. SAFE MODE turns all off, ALL ON back on. After each press the
frame time 1 s later is averaged over 3 s and compared with the average before the press; the
overlay ranks the measured costs. Switched-off features are saved (the owner can restart and
keep a configuration).

### G-255: The A/B APK on the Compatibility renderer is derived, not committed
`tools/compat_preset.py` copies the "Android" preset in CI to "Android Compatibility": the same
filters (the size work owns them), package name `…godot.compat`, label "Chennai Open World (GL)",
launch arguments `--rendering-method gl_compatibility --rendering-driver opengl3` (as the smoke
APK proves they work). The workflow exports it after the two others and restores
`export_presets.cfg`. Artifact `godot-chennai-apk-compat`.

### G-256: The AI step may lag on slow cores; physics catch-up is capped per preset
`CityLife.ai_patience`: the main thread waits for a running AI step only when it is that many
physics frames late (2, the old behaviour, on High; 6 on Low), moving the views on by
extrapolation meanwhile. `Engine.max_physics_steps_per_frame` 2 on Low with a 30 fps cap: when a
frame is slow the game slows down instead of running ever more physics steps per frame.

### G-257: Cheap, certain fixes
Street lights pick the nearest lamps with one scan instead of sorting every lamp four times a
second; mission entrance rings share one torus and material and are not drawn beyond 120 m.

### G-258: Figures and vehicles cost only where they show
`PersonView.animate_reach` (25 / 35 / 45 m) and the camera's frustum: a figure further or out of
view holds its pose (no clip, skeleton or skin update). `PersonView.shadow_near` 0 on Low and
Medium. Vehicle models cast shadows only from LOD 0 (within 28 m). Parked vehicles appear within
100 / 150 / 200 m. Trees, palms and street objects cast shadows only on High (each is one mesh
or MultiMesh per chunk, so any part inside the shadow's reach drew the whole chunk into it).

### G-259: Street lights never light the merged chunk meshes
Chunk meshes are on render layer 2 (`ChunkBuilder.RENDER_LAYER`) and the street lights' cull mask
leaves it out: a chunk mesh spans 250 m, so every lamp touched it and the Mobile renderer
evaluated it for every pixel of the chunk's ground and walls. The ground under a lamp gets an
additive glow pool instead (one MultiMesh, one draw call at night). Real lights still light
vehicles, people and loose props. T. Nagar at 18:40 under llvmpipe: 1378 ms a frame before, 662
ms after on High, about the 08:30 cost (654 ms).

### G-293: Settings lists scroll under a thumb, with a visible bar
Both settings lists (pause menu, title SETTINGS) are `ScrollContainer`s set up by
`UiTheme.touch_scroll`: `scroll_deadzone` 12 so a drag that starts on a row scrolls instead of
pressing it, `follow_focus`, and a 10-wide light scrollbar from the theme (the default was a
hairline). `test_settings_scroll.gd` scrolls to the last row in both at 915x412 and 915x458 and checks
it is inside the list and the screen. Every top-right button takes a real click at its centre and in
its padding (`test_hud_glass.gd`). Rows now in both menus: Time, Weather, Sound, (pause: the controls
rows), Graphics (`PerfWiring`, QualitySettings Low/Medium/High, "(auto)" when detected), Performance overlay.

## Performance, second round: the owner's phone (G-340…G-346, branch `agent/godot-perf`, 24 Nov 2026)

### G-340: A frame timeline names what a slow frame was made of
`FrameTimeline` (`src/game_engine/quality/`) cuts every frame at its edges: two probe nodes run
first and last in every physics and process callback, each queues a deferred call that marks the
end of the deferred calls, and the renderer's `frame_pre_draw` / `frame_post_draw` signals mark
drawing (order checked on 4.7.2: process callbacks, deferred calls, timers, tweens, the delete
queue, then drawing). Parts: physics scripts, physics deferred calls, physics engine (step, sync,
contact signals), scripts, deferred calls, timers/tweens/frees, render, between frames. A frame
over 50 ms in play logs a hitch line with the parts largest first, the streamer's frees, bodies
and views that frame, the traffic's share (and how long the frame waited for the AI step), the
change in nodes, objects, pipeline compilations (Vulkan only), mesh and texture memory, and the
main thread's own time on a core against its time waiting for one (`ThreadClock`, the kernel's
`/proc/<pid>/task/<tid>/schedstat`, Linux and Android; about 2 µs a read). The log keeps the last
eight hitch lines and a tally of which part led each. Cost: a few µs a frame.

### G-341: An Adreno 613 starts at Low; old saves do not keep their level; the overlay steps aside
The owner's POCO M6 Pro ran High. The detection table gives Low for "Adreno (TM) 613" (tested with
that exact string); the level came from a save of an earlier build whose Settings row cycled
Low → Medium → High with no way back to Auto. The save section is now `chennai-quality-v2`: a v1
section keeps its feature switches, never its level (back to Auto, detected again). Auto is also
detected again once the renderer is up (`refresh_auto`). The overlay names the level and how it was
set ("Low (auto)", "High (chosen)"). Auto's first check after the 5 s warm-up is a 4 s window (then
10 s windows), so a level the table guessed wrong is left within seconds. The overlay (layer 7) is
under the title and pause menus (layer 8, G-350) and hidden while paused or while a menu or the
Jobs list is open.

### G-342: Low cuts the pixel cost: 65 % resolution, per-vertex lighting, hard shadows
The phone was GPU-bound (56 ms GPU at 2460x1080, MSAA 2x). Low now renders 3D at 65 % with the
bilinear upscale (FSR 1 is an extra full-screen pass), no MSAA, an 18 m hard-filtered shadow, and
lights the city per vertex: `CityMaterials.set_flat` sets the shared walls, roofs, kit, objects,
foliage, landmark and deck materials to `SHADING_MODE_PER_VERTEX` and swaps the ground and water
to a copy of their shader with `vertex_lighting` and no specular. The city is flat faces, so the
sun and ambient look the same; what is lost is the glint. Medium and High keep per-pixel lighting;
Medium also takes hard shadows. Applied live with the preset.

### G-343: No specular on the city's rough materials
Every vertex-coloured city material (roughness 0.8-1) has `specular_mode` disabled at every level:
it added almost nothing by day and cost a GGX term a pixel. It is also the first suspect for the
single-pixel white dots the owner's Adreno 613 drew along the glass streaks and on walls
(half-precision specular on the Mobile renderer); that cause is not proven: the software Vulkan
here does not reproduce the dots.

### G-344: A new AI area is adopted on the AI thread
`AiPopulation.adopt` (every agent moved onto the new road graphs, the crowd field rebuilt) ran on
the main thread whenever the player had moved 500 m or jumped (play start, missions): 70-340 ms
frames on the desktop. CityLife now hands the finished area to its AI thread together with the
next step (`_adopt_and_step`); that step may lag up to `ADOPT_PATIENCE` physics frames before the
frame waits for it (the views extrapolate meanwhile), and the signal heads switch when it is done.
No new area is requested while one is pending or being adopted, so `population.area` is only
written by the thread that owns the step.

### G-345: The title reads the night level without asking the render thread
`TitleWiring._rain` read `RenderingServer.global_shader_parameter_get` every frame: on Vulkan that
is an editor-only call that syncs with the render thread (the engine prints an error). It reads
`CityEnvironment.night_level`, set beside the global parameter, instead.

### G-346: Pipelines compile at load, never on a state change
Found with the timeline under software Vulkan: the first frame of play took 2.0-2.2 s, all of it
"render", with 17 draw-time pipeline compiles (32 in the first 1.5 s of play). `PerfWiring.apply`
runs at every state change (loading, title, play, pause, resume) and set the directional shadow
atlas size each time; with the soft-shadow filter level it is a renderer-wide setting, and setting
it again recompiled the scene's pipelines. `QualityApplier.apply_engine` now sets both only when
they change: the same run's first frame of play is 95 ms and no pipeline compiles in play (0-2 in
4 s driving). On the phone this would be a freeze at every play start, pause and resume (not yet
confirmed there). At the end of loading `ShaderWarmup` also draws a walker and one traffic vehicle
of every kind in front of the camera for three frames (with the play HUD) behind the loading
screen; measured, it changes little after the fix above (pipelines in the first 4 s of driving:
2 without, 1 with). It stays for the Compatibility renderer, whose GL shaders compile on first
draw and are not counted. `CHENNAI_NO_WARMUP=1` skips it for measuring.

## G-350: TouchScroll, one gesture owner for every scrolling menu
Owner bug (phone, build afed12f): menu lists moved a little or jumped under a finger. The engine's
`ScrollContainer` drag depends on which child takes the press and on touch versus emulated mouse
events (the project has `emulate_touch_from_mouse`; Android also emulates mouse from touch, so one
finger arrives as both). `TouchScroll` (`src/ui/touch_scroll/`) owns the gesture in `_input`: the
first family (touch or mouse) to press owns it and the other's events are swallowed; a press is held
back, over 10 px it becomes a one-to-one drag (rubber band past the ends, 0.45 of the finger),
a release then flicks (friction 3.2/s) and springs back from an overscroll; under 10 px it is a tap and
a mouse click is replayed at that spot so the right row presses. The bar (18 px, `BAR_WIDTH`, plus 6 px
of slop) is dragged by the same code, so it works with pure touch too. When the list fits, nothing is
intercepted. `UiTheme.touch_scroll()` makes one; pause, title SETTINGS and CONTROLS, the Jobs dialog and
the overlay list use it. `step(delta)` is the clock, so tests drive it with 1/60.
Layers: pause and title are CanvasLayer 8, above the performance overlay (7); the overlay also hides
while the pause menu or the Jobs dialog is open (`PerfWiring._modal_open`).
### G-360: A kinematic body that jumps does so with its box off
Root cause of the owner's report on afed12f ("when I entered the bike I was thrown away for a long
distance"). Jolt moves every kinematic body to a transform set from code with `MoveKinematic`
(velocity = jump / step), even an `AnimatableBody3D` with `sync_to_physics` off. `Carjacking` hides
the taken agent's `TrafficVehicleView` (box disabled) and puts the drivable bike exactly where it
was drawn; when the player sits down, the agent is let go to a new place out of sight
(`AgentSystem.let_go(respawn)`) and `CityLife` shows the view again (box on) and poses it there in
the same frame. In that step the view swept from inside the bike's box to its new place at
thousands of m/s: whenever the way out lay along the contact normal, the bike got 133 to 500 m/s
(Jolt's cap), the hit judge measured 230 to 1950 km/h against a traffic view and the rider was
thrown tens of metres (reproduced: `test_traffic_view_teleport.gd`, 499.6 m/s; in `main.tscn` 2
of 3 runs of four take-overs). The same happened to anything touching a visible view that the AI
re-placed (a stuck agent respawned). Fix: `TrafficVehicleView.set_shown` and `set_pose` turn the
box off for the step of any jump (shown again, or moved more than `JUMP` 1.5 m beyond its speed)
and back on one physics step later at the new place. Rejected: `sync_to_physics` (already off;
it is not what decides), teleporting through `PhysicsServer3D.body_set_state` (the same path).

### G-361: The player's body becomes solid a step after leaving a vehicle
The player's `CharacterBody3D` is kinematic too: put on its feet with collisions back on in the
same frame, it swept from the seat inside the vehicle's box and shoved the vehicle (a hatchback
left through the far side got 82 m/s). `PlayerController.exit_vehicle` now restores the layers one
physics step after the move (the body neither moves nor falls that step); a crash throw
(`PlayerRiderLink.throw_off`) stays solid at once: it already passes through its own vehicle by
a collision exception and must collide to fly.

### G-362: People hit by the player's vehicle react, by band; never a child
`StreetHits` (pure, `src/ai/`) and `StreetReactions` (`src/app/city_life/`). The driven vehicle's
box, swept over the AI step (30 Hz), is tested against walkers and crowd people within 8 m.
Bands by its speed: below 1 m/s nothing (people already make way), 1–4 m/s a **stagger** (the
walker leans back and the AI's fear makes them step back or hurry on), from 4 m/s (14 km/h) a
**fall**: `PersonView.play_fall(launch)` (60 % of the vehicle's speed, a little away from its line,
1.2–3.2 m/s up), a ballistic flight and slide stopped by walls and following kerbs (rays only
while in motion), `play_landed`, lying 2.2 s, `play_getup`, then the walker agent (held meanwhile,
moved to where they lie so traffic stops for them) is handed back where they stood up. The
vehicle loses 10 % of its speed (`Vehicle.knock`); it is not a crash for the driver. A traffic
**rider** (open seat) whose vehicle takes at least its kind's `fall_from` (the other side's share
of the severity) falls off; the agent is held and its view leans (a bike on its side, an auto
0.12 rad) until the rider has got up and walked back (at most 4 s), then rides on. Car and bus
drivers only honk (G-273). **Children:** `StreetHits.can_be_hit` is false for a child or a spot at
play and is checked before any touch test; figures are checked again against the cast's minors;
walkers and drivers are adults by `CastPicker`. All speeds are game-design estimates.

### G-363: CityLife's incident hook
`CityLife.incident(what, at)` (`person_down`, `stagger`, `rider_down`) through `report_incident`,
which also makes crowd people within 8 m turn to face the spot for 4 s; `StreetReactions` scares
walkers within 8 m (stop and step back if facing, else run off), makes the nearest traffic vehicle
within 30 m honk 0.6 s later (`honk` → `VehicleSounds.on_reaction`) and reports
`pedestrianInjured` to `wanted` only when the game has a `Wanted` (none yet). `CityLife.downed`,
`downed_crowd` and `stagger` tell the views who is drawn elsewhere or leaning. Cost: the touch
test 44–48 µs per AI step when nobody is touched (desktop, headless), only while driving faster
than 1 m/s; a knockdown costs 1.1–1.8 ms once (the first figure of a person is instantiated; it
is kept for the next incident).

## The railway (G-320 to G-334), branch `agent/godot-railway`

### G-320: The Three.js railway is reused through a Python port of its builder
`tools/rail/build_rail.py` is a line-by-line port of `packages/rail/src/build.ts` with the line
specs of `scripts/build-rail.ts`. `--threejs` rebuilds the Three.js `rail.json` from the same OSM
extract (`chennai-open-world/assets/osm/rail/chennai-rail.osm.json`, read in place) and the tests
(`tools/rail/test_build_rail.py`, run in CI) check it matches the committed file value for value.
Nothing about the lines is derived again. Lines are clipped to the Three.js map box as before
(trains appear and vanish 150 m beyond it): the extract only covers that box (plus 500 m), so a
larger box would only end lines at the data's edge, and the Beach end would turn into a terminus
with no station in the data. Running trains to Tambaram, Chengalpattu or Gummidipoondi needs a
rebuild from the regional Tamil Nadu extract (the transit branch has the lines; not merged).

### G-321: One network file, `world/rail/rail.json`
The game, the AI's station places (`AiArea.RAIL`) and the tests read one file. It holds the
Three.js file's two lines, tracks and stations unchanged (test `test_rail_file`) plus every other
passenger route relation the extract covers with track and a stop on the map: Chennai MRTS both
ways (13 stations), Chennai Central to Arakkonam and to Sullurpeta, and the express services out
of Central (Coromandel both ways, Charminar both ways, Shatabdi both ways, Rajdhani, Saptagiri).
The format is the Three.js one with additive keys (`format`, `note`, `crossings`, per line
`system`, `train`, `motion`, `heights`); the synced `assets/world/rail.json` stays for comparison.
Not included because the data does not have them: Chennai Metro (stations only), the
Tambaram–Chengalpattu line, Chennai Fort and Beach stations, MRTS stops south of Indira Nagar.
Coverage table: `world/rail/RAIL.md`.

### G-322: Termini on the map, train types, conflict-free offsets
Lines that start or end at Chennai Central (not beyond the map) stand at the platform for a
terminus dwell (120 s EMU, 150 s express) instead of entering at line speed from the buffers
(`RunProfile` `start_standing`/`end_standing`; both off is motion.ts exactly). Each line carries a
train type and its motion figures (estimated): EMU/AC EMU 0.8/0.9 m/s², 22 m/s; express 0.4/0.6,
25 m/s. Headways are estimates (MRTS 15 min, Central suburban 20, each express every 2 game hours;
the real expresses run daily). The builder moves each new line's offset a minute at a time until
no train comes within 130 m of another line's train on shared track over the two-hour cycle; a
GDScript test checks the same on the game's own timetable.

### G-323: The MRTS on its viaduct (estimated height)
OSM tags the MRTS as `bridge=viaduct`/`layer=1`, without heights. Points whose nearest member way
is elevated stand at a rail-top formation of 9 m (estimated), ramps at 1 in 40; platforms are
level (points added at their ends). The view draws a deck, parapets and piers every 30 m; the deck
is solid; each MRTS platform has a stair to the street. Ground tracks are drawn flat as in Three.js.

### G-324: Tamil names not in OSM are transliterations that need native review
Eight MRTS stations have no `name:ta`; `TAMIL_ESTIMATED` in the builder gives transliterations,
marked * in `RAIL.md`. Boards draw Tamil above English with the full Tamil Noto font already in the
project (`assets/city/noto-sans-tamil-categories.woff2`). Hindi names from the Three.js file are
kept in the data, not drawn (the owner asked for Tamil and English).

### G-325: Track as merged chunk meshes on worker threads
`RailIndex` cuts tracks and elevated lines into ≤20 m pieces per 250 m world chunk (the world's
own grid) with the distance along each track. `RailGeometry` builds a chunk on a worker thread:
ballast with a sleeper texture (concrete sleepers every 0.65 m drawn into a 128×64 texture made
by code, not geometry), two rails per track, the viaduct, all one vertex-coloured material: one
draw call. The overhead line (masts every 60 m on the side with room, cantilevers, contact wire
5.5 m and catenary 6.9 m above the rail) is a second mesh with its own visibility range, not
built at all on Low. `RailTracksView` streams its own chunks round the player (600 m on High), at
most two builds at once, one chunk added per frame. No per-object nodes, no lights.

### G-326: The owner's cab prototype, ported as rules
`CabDrive` is the prototype's simulation on a real `RailLine`: nine notches EMG…P4, effort ramping
at 2.2/s up and 1.6/s down, power fading towards 29 m/s, resistance 0.02 + 0.00045 v², doors
interlock, limits 40/60/80 km/h by distance to a stop (prototype rule, estimated), overspeed −10
after 2.5 s, stop scoring (±3 m perfect +100, ±8 good +60, short +25, far 0, overrun −40, missed
−60), moving with doors open −30, a starter signal 6 m past each stop mark: red while this train
stands with its doors open or a timetabled train is within 400 m beyond it, yellow within 900 m;
passing it at danger −80. Taking over a standing timetabled train hides that departure for the
rest of its run; same-line trains up to 400 m behind wait out of sight; a train the player leaves
stands at the platform 4 minutes or until the player is 300 m away.

### G-327: Level crossings from OSM, closed by the timetable
Mapped `railway=level_crossing` nodes within 3 m of a drawn track (five on the map; one on the
Beach–Tambaram line, the others on yard and freight tracks without timetabled trains). Booms come
down 35 s before a train's front reaches the road and go up once its rear is 8 m past; they swing
in 6 s. The road is taken as square to the track (OSM's crossing node gives no road direction).
While a boom is not up, `CityLife` holds traffic at points across the road (an additive
`extra_obstacles` hook). There is no bell recording: rings are counted, not heard.

### G-328: Trains as MultiMeshes of merged cars
`TrainModels` merges each car GLB (all LODs) into one mesh per material, keeping the sliding door
leaves apart; `TrainsView` draws every car of a type and LOD as one instance of one `MultiMesh`
and the doors of near cars as another, so all trains in view are a handful of draw calls. Rakes
are four cars (cab, motor, trailer, cab reversed; WAP-7 and three LHB coaches), as the Three.js
game, because the estimated 110 m platforms and the timetable are sized for that; real EMUs run
9 or 12 cars. Wheels and bogies do not turn. Cars within the solid range get pooled kinematic
boxes.

### G-329: Stations from the Three.js layout
`StationLayout` (port of station.ts) gives each drawn platform its services, numbering and exits.
The view builds the deck along the curve, yellow edge lines, ramps, a shed, yellow name boards
with black letters (the Indian Railways scheme, no emblem), the departure board, the drivers'
red STOP board where a train's front stands and the starter signal. OSM's own `platform` outlines
from the detail layer are still drawn by `DetailMeshes` where mapped; they are not merged with
these (a duplicate slab can show at some stations: weak spot).

### G-330: Railway HUD in the glass style
`RailHud` (ui module, plain data in, signals out): station chip with the next train, TIMETABLE
sheet with departures and a route map of every line (until the nav agent's map is merged), the
passenger's STEP OFF / SIT / VIEW, the cab's lever, dial, HORN, EMG, doors and LEAVE CAB. Panels and
buttons are `UiTheme.glass_box` (`RailHudStyle` adds only margins). The info chip and TIMETABLE sit
bottom centre: the top-left belongs to the mission HUD and the top-right to PAUSE.

### G-331: Riding inside a car
The player's body follows an anchor moved through the doorway (an additive
`PlayerController.vehicle_gait` makes the figure walk while held), then on a bench or by the door.
The car models are outside shells with painted windows, so `CoachInterior` draws a small interior
(floor, ceiling, walls with window openings, benches, poles; a cab desk and windscreen frame)
round the rider; the inside camera looks out on drag. VIEW switches to the chase camera outside.

### G-332: Platform crowds through `CityLife`'s figures
`StationCrowd` (port of crowd.ts) runs for the two platforms nearest the player; its people are
drawn by `CityLife`'s pool through an additive `extra_people` hook, adults only (no child is ever
on a platform edge or in the railway's crowd), at most 16 within 70 m (8 on Low).

### G-333: Wiring
`Main` gets a fifth loading step, "Running the trains" (real work: the network, index, layout and
car models on worker threads). `RailwayWiring` adds the HUD layer, tickets from the mission
session's balance (saved), BOARD THE TRAIN on the ACTION button, the crowd and crossing hooks.

### G-334: Quality presets
`Railway.PRESETS` by `QualitySettings` level (Low/Medium/High): trains drawn 4/6/8 within
520/700/900 m, LOD distances ×0.6/0.8/1, track 450/520/600 m, overhead line off/160/220 m, crowd
figures 8/12/16. `RailwayWiring` applies `QualitySettings.shared().preset` and follows its
`changed` signal, so the level changes live with the rest of the game.


## Hero landmark models (G-390 to G-393, agent/godot-hero), 25 Nov 2026

### G-390: A hero model is textured by one atlas, not drawn in triangles
Chennai Egmore and Kathipara Junction are `hero: true` specs. Their kit scripts (`hero_station.py`,
`hero_flyover.py`) paint ONE 512 px atlas (`<id>_atlas.png`, numpy, seeded noise, PNG written by hand so
the bytes repeat; `tools/blender/landmarks/atlas.py`) and give every face a `Tile` (region, tint, part of
the region). `lkit.export` turns tiles into UVs: each face is laid flat on its own plane (walls: u to the
right seen from outside, v up) and its bounding box is stretched over the tile; patterns that repeat along a
wall or deck are painted for a fixed length and laid end to end (`Acc.strip`, last piece cropped, so the
pattern is never stretched). Windows, arches, brick, balustrades, kerb stripes and clock faces are paint on
bay quads: Egmore is 3,676 / 770 / 124 triangles (LOD0 / LOD1 / LOD2), Kathipara 4,180 / 1,465 / 336, against
the budgets LOD0 < 6,000 and LOD1 < 1,500 (`LandmarkSpec.HERO_LOD0_MAX`, `HERO_LOD1_MAX`; other landmarks keep
5k..15k). The PNG is imported VRAM compressed with mipmaps (the kit writes the `.import`); 140 KB PNG and
about 350 KB in VRAM each. The GLB has UVs and vertex colour as a tint, no embedded image; `LandmarkModels`
builds the material (`atlas_material`: albedo atlas x vertex colour, no specular) from `spec.atlas.file`.
Non-hero landmarks are untouched (vertex colours, shared material).

### G-391: Entrances, peace zone and facts card are spec data
`spec.hooks` = `entrances` (id, world point, outward normal, width), `peace_zone` (centre, radius, reason) and
`facts_card` (titles, `facts` = the spec's sourced facts). The spec had none of these, so they are new; no
system reads the peace zone yet (data only, stated in its `reason`). Egmore's two entrances are the carriage
portals on the south faces of the porch towers; the kit prints their points (`HOOK` lines) and the spec holds
them; a test checks they stand on the building front and face the nearest drawn road (cos > 0.6).

### G-392: Kathipara is a detail layer on the chunk builder's own decks
`DeckMeshes` already draws slab, fascia, 1 m parapets and plain piers from `Road.heights` (G-150, G-151). The
model repeats none of that. The spec keeps a copy of the 83 road pieces within 300 m (`decks`, written by
`tools/landmarks/make_kathipara_spec.py` from `tools/landmarks/dump_decks.gd`); the kit ports DeckMeshes' rules
(profile samples, mitred normals, piers every 30 m of the whole road, columns at a quarter of the width, none on
a lower road, no parapet where a ramp leaves a deck) and adds, within 200 m of the junction: coping on both
parapets, black-and-white painted kerb stripes (16 m tiles), steel expansion-joint plates over the piers, red
and white painted guards round the pier feet, lamp posts every 30 m on alternate sides (collision boxes), and
six gantry boards (`spec.boards`). The boards' Tamil and English lines are `Label3D` (the sign font), three
approach boards with the junction's own name, three exit boards with place names (Guindy, Pallavaram, Ashok
Nagar) whose direction comes from the road bearing, not from a sign; Tamil needs native review. A test compares
the copied pieces with the live world, so a rebuilt world fails it until the spec is regenerated. Heights are
the world's estimate (13 m upper deck); the model top (20 m) is the lamp heads over it.

### G-393: Tests and what "no overlap with roads" means
`tests/unit/test_hero_landmarks.gd`: budgets, one VRAM-compressed atlas under 1.5 MB in total, UVs inside the
atlas, same hashes and same meshes twice, one shared material and nothing running per frame, footprint fit
(Egmore ground geometry within 0.35 m of the OSM outlines), doors facing the road, no ground geometry on a
drawn carriageway, Kathipara details on the live decks, boards Tamil and English, licence rows. OSM's own
Egmore outline already touches the (estimated 14 m wide) Gandhi Irwin Road at the east porch, so only geometry
more than 0.4 m outside the outlines is tested against carriageways. `test_landmarks.gd` skips the outline
checks for `overlay` specs (no outline).

## Road detail (G-310 to G-313)

### G-310: Roads are styled by class, from data, not by hand
`RoadStyle` maps a road to arterial, residential, lane or flyover (kind, width, raised) and holds
the numbers (footpath width, verge, tree and pole pitch, species weights). Surface, wear, paint fade
and kerb colour come from a hash of the way id (`id / 10`), so a road looks the same in every chunk
and every piece. `RoadDetail` plans a chunk from it (plain data, worker thread); nothing is stored in
the world files. Everything OSM does not map is estimated and said so (`docs/roads.md`).

### G-311: One ground surface, sixteen atlas tiles
The ground atlas grew from 8 to 16 tiles (worn asphalt, concrete, footpath slabs, laterite, black-white
kerb, dark iron, yellow and faded paint), layers 20 to 27 (8 to 19 stay the covers). Paint pieces are
chosen fresh or faded by hash, solid lines come in 6 m pieces with a few worn away, crossings and
stop lines stand on junction nodes. All of it is flat geometry in the chunk's one ground surface; the
shader adds one noise octave on the road surfaces only. Footpaths are 0.12 m (the kerb stays 0.15)
and have no collider, like the kerbs.

### G-312: Four tree silhouettes, two draw calls
A MultiMesh holds one mesh, so the rain tree is the neem mesh stretched 1.55 wide and 0.82 high
and the palmyra the coconut mesh stretched 0.72 wide and 1.3 high, with a tint per species; a chunk
keeps its two tree draws. Streets that the world builder planted nothing along (residential, lane)
get trees from `RoadDetail.trees_on`, kept 1.5 m clear of every carriageway and out of buildings.

### G-313: Wires, shrubs and guards ride in the objects surface
Overhead wires (two per span, four steps of sag), median shrubs and tree guards are appended to the
chunk's objects mesh; poles of streets that had none join the colliders. No per-object light.

### G-314: A rural class for open country
A chunk with fewer than 30 buildings is open country: its arterials lose the kerb and footpath and gain a
narrow dust shoulder, kerb blocks on the outside of bends, W-beam barriers and chevron boards on sharp bends,
kilometre stones and palmyra rows (from the owner's photographs, `docs/roads.md`). All geometry merges into the
chunk's ground and objects surfaces; barriers and chevrons have no colliders.

### G-315: Road condition from class and a seeded area hash
`RoadStyle.condition` gives good, worn, damaged or unpaved from the class shares, a hash of the way id and a hash
of the 600 m square the road starts in. Five more ground tiles (stripped tar, mud, muddy water, brick, wet ruts)
make the atlas 21 tiles; ruts, edge lips, stripped patches, puddles and rubble are flat ground geometry. Puddles
are a shiny tile, not a reflection. `RoadStyle.feel` is the data the vehicles may read (speed, bump, grip); wiring
it into `RaycastVehicle` is left to the driving owner.

### G-316: Five lamp kinds by road, one glow draw call
Poles are `StreetFurniture.Pole.kind`: `arm` (single-arm maroon steel 9 m, 2.5 m curved arm, cobra head, concrete
base; arterials and residential streets), `twin` (10 m, two arms in opposite directions, every 30 m on medians),
`mast` (25 m, ring platform with twelve flood panels, one per junction of four arms or a three-arm junction on a
road of 12 m or more), `rural` (7.5 m thin pole with a sign plate; open country, lanes and unpaved roads). All
are merged into the chunk's objects surface (no new draw call). At night `StreetLights` draws every lamp as one
instance of one additive mesh (crossed halo quads and a ground pool quad, unshaded, tinted per lamp: cool white-blue,
warmer on residential streets): one draw call whatever the count; the six real lights near the camera stay as in G-88.
Lamp heads are `RoadLamps.heads` (`Build.lamp_points`, built on the worker); `set_lamps` takes the head height in y.
With the performance work merged (G-259) the one glow mesh is also the ground's only street light: the real
lights' cull mask leaves out `ChunkBuilder.RENDER_LAYER`, their number follows `pool` (0 / 2 / 6 by preset), and
the glow node is hidden while the night level is under the threshold (no additive draw by day). The separate sodium
pool MultiMesh of G-259 and its 140 m `visibility_range_end` are gone: one node spans every lamp of the city, so a
node-level range could only hide all pools or none. The pool quad is 13 m across under a 9 m head (G-259's size; it
was 9 m on the roads branch, where the real lights still lit the ground) and sits 0.2 m higher in the shared mesh so it
clears the 0.15 m footpath a lamp stands on.

### G-317: Optional road detail follows the quality preset
`ChunkBuilder.Kit.road_extras` (0 Low, 1 Medium, 2 High, the same numbers as `QualitySettings` in agent/godot-perf) gates
the optional detail: Low drops tree guards, median shrubs, overhead wires and rubble; Medium drops guards, shrubs and
rubble but keeps wires; High keeps everything. Markings, kerbs, footpaths, ground tiles and lamps stay at every level.
`CityWorld.road_extras` carries it (default 2, so tests and tools see High). The perf wiring should set it from the
preset: `city.road_extras = QualitySettings.shared().preset`; this branch does not reference `QualitySettings` (not in
`feat/godot-chennai` yet). Chunks already built keep the level they were built with.
Merged with the performance branch: `PerfWiring.set_road_extras` sets `CityWorld.road_extras` and the streamer's kit from
`QualitySettings.preset` when the city joins Main and on every apply. `test_perf_wiring.gd` checks it on Low and that a
game started at Low builds chunks with no wires, shrubs, guards or rubble but with lamps and crossings;
`test_road_detail.gd` checks the same per level on plans and builds.

### G-410: Combat is wired in one composition node, `CombatWiring`
The rules in `src/combat/` (`Combat`, `Arsenal`, `WeaponPickups`, `Gangs`, `Wanted`, `PoliceFleet`) had no caller.
`src/app/combat_wiring/` now holds the glue, made in loading step 4 after the carjacking (`Main._add_combat`):
`CombatWiring` (the fixed step: objective groups, input, the swing, the enemies' turn, events to visuals, HUD, sound,
shake, the missions' `cleared`/`wanted`/`down`), `Fighters` (enemy and officer figures), `ArmsWiring` (pickups, crews,
rewards, the saved arsenal), `PoliceWiring` (cars, sight, dispatch, bust), `CombatFx` (the door to the visuals
agent's work). It runs at physics priority 5: after the player and `Driving`, before `MissionsLayer` reads `cleared`.
Enemies exist only while their objective is current (as `Game.fight`), nothing fights or is placed while the chunks
round the player are not loaded (brief §7), and a city job or a story holds stage fights back.

### G-411: The player's blow lands at the end of its wind-up (`Strikes`, `SwingClock`)
Port of `Strikes.ts`: HIT starts a punch (0.12 s wind-up) or a bat swing (0.22 s); `Combat.punch` is called when the
`SwingClock` says the blow lands, the moment the strike pose (visuals agent) is drawn landing. A blow turns the player
to the locked enemy (`Melee.choose_lock`) unless someone is already in reach in front (they are hit as they stand: the
TS lock rule switches to anyone within 2.2 m, which hit the man behind the one faced). Hit-stop is local: the struck
enemies and figures hold still for 3 physics frames (`game-feel`: a few frames), never `Engine.time_scale`, so game
time and the tests' waits are untouched. Camera trauma: punch 0.25, bat 0.4, a blow taken 0.45 (bat 0.6), a bullet 0.2.

### G-412: Strike, carry poses, hit puffs, weapon models: the visuals agent's, called through `CombatFx`
Owner's split (25 Nov): `agent/godot-combat-visuals` built them (G-430…G-435, merged). The combat wiring calls
`CombatFigure.play_strike` (jab, cross, hook by the combo, or bat), `play_flinch`, `carry(on, &"box")` while a goods
objective is carried on foot, `HitPuffs.spawn` on every landed blow and bullet, and `WeaponModels.attach/detach` when
the shown weapon changes; pickups show `WeaponModels.mesh`. `CombatFx` only adds null checks (a figure not loaded, no
puffs in headless rules tests). The damage still lands on the `SwingClock` (the same `STRIKES` timings as the pose's
`strike_hit`), so the rules work with no figure loaded; the pose is drawn landing at that step.

### G-413: Health bar and wanted stars sit in the mission column, under the money line
`CombatHud` (`src/ui/combat_hud/`): a 132 x 10 glass bar (green over half, amber, red under a quarter) and five drawn
stars (hidden at 0, flashing red/blue at 4 Hz while seen), one row inserted by `MissionHud.add_column_row` at index 1.
Top-right (PAUSE, JOBS, the minimap) is never touched. The hurt flash is four red gradient strips at the screen edge
(alpha 0.35, 0.45 s), not a full-screen fill (overdraw on the Adreno 613). Drawing happens only when a value changes.

### G-414: HIT, FIRE and the weapon pill on foot
`ControlsLayout.foot` gains `hit` (70, left of ACTION on the thumb's arc), `fire` (64, above HIT, only with a loaded
gun), `weapon` (56, left of FIRE, only with two or more guns); RUN moves left of HIT. The minimap's placement already
avoids every foot button. Keys F / R / Q, pad B / RB / Y (`ControlActions`). HIT reads SWING once the bat is owned.

### G-415: Children are never in a fight (`FightSafety`)
Rules: only adults are civilians the combat rules may hit (`adults_only` drops any manifest minor, and the crowd's
children and players are never collected); wherever a fight is on (an enemy not calm, a shot in the last 8 s) no child
of a crowd is drawn within 45 m (`CityLife.fight_points`, read on the main thread in the crowd sync). Walkers, drivers
and enemies are adults by `CastPicker` and `Fighters` (enemy cast: grown men of the street cast; officers the police
people). Tested in `unit/rules/test_strikes.gd` and `scene/test_combat_main.gd`.

### G-416: Melee on street people goes through `StreetReactions`
A `civilianHit` from the rules is queued with `StreetReactions.strike_person(id, from, heavy)` and applied between the
AI's steps (the walkers are the AI thread's): a heavy blow knocks an adult down (the crash2 fall, lie, get up), a light
one makes them stagger. The crime is `pedestrianAssaulted`; the fall's own `pedestrianInjured` is not reported again
for a blow. Walkers near the player are read only in `CityLife.between_steps`.

### G-417: Weapons are the Three.js set; the arsenal has its own save file
Pistol, shotgun, SMG and the cricket bat (the Three.js weapon table). `WeaponModels` also draws a stick and a bottle (G-433); no weapon rule uses them, since the Three.js game had none.
Pickups (content) are a ring and the weapon model turning above it; a new gun goes into the hand; stage rewards
(`Mission.weapons`) are given on `stage_completed`. The arsenal is saved to `user://chennai-weapons-v1.json` in the
`cow-weapons-v1` shape (owned, ammo, gun); busted confiscates. Gang crews: `Gangs.crews_to_field`, kept 150 m clear of
the current objective, at most 2 out (1 on Low).

### G-418: One `Wanted`, owned by `PoliceWiring`; crimes reach it through the police
`PoliceWiring.wanted` is the game's only Wanted. The carjacking's hook points at it; the street reactions report
hit-and-runs through `PoliceWiring.report`, so a crime is "witnessed" only when a unit sees the player (the hook used
to pass `true` always). Crimes: gunfire (not inside a story fight's 60 m), vehicle theft (any vehicle not the player's
own and not of the kind a job or objective asks for), carjacking, pedestrian injured / assaulted, police car shot or
rammed, officer assaulted / down. An `evade` objective and a choice's heat raise the level. At 2 stars the job board
refuses new jobs (`MissionsLayer.board_refusal`). The level only fades once the first car reached the reported spot
(or 45 s passed).

### G-419: Police cars drive the AI's road graph with `Pursuer`
`src/ai/pursuer.gd` (pure): A* over the drive graph (bounded at 4000 nodes, a binary heap), followed at a speed that
slows for bends and for stopping 9 m short; straight at the goal within 40 m when the line is clear. The graph is the
AI area's, taken in `between_steps` (it is never changed after it is built, so reading it later is safe). Cars are
`TrafficVehicleView`s of the police variant (`own_paint`: white), made at loading, shown with their box off for a step
(G-360). Spawn: a graph node 80–140 m from where the police look, 70 m clear of the player, out of sight when one is.
From four stars, while a driving player is seen, a car is put across the road at the road node 70 m ahead (a roadblock, one at a time; not in the Three.js game,
asked for by the owner's brief). Busted: officers within 3.2 m of a player standing still for 2 s at up to 2 stars:
the fine (`Wanted.BUST_FINE`: ₹500 at one star, ₹1,000 at two), every weapon taken, released outside the nearest OSM police station.

### G-420: The fight's caps follow the quality preset
`QualitySettings` keys `fighters` (figures drawn: 10 / 14 / 18), `crews` (1 / 2 / 2) and `police_cars` (2 / 3 / 3),
applied by `PerfWiring.apply`. The rules keep every enemy; only drawing and fielding are capped.

## Hero landmark models (G-390 to G-393, agent/godot-hero), 25 Nov 2026

### G-364: Agents change only between the AI's steps (the signal-11 crash)
Root cause of the segfault in the full run on agent/godot-merge-12 (in
`test_taking_over_traffic_in_a_crowded_street_never_throws`, after "The caller thread can't call
the function propagate_notification() on /root"). `Carjacking._on_boarding` scared the walkers
(`AgentSystem.scare`, an insert into the `_fears` dictionary) on the "pulled" boarding event, which
`Driving` emits from its physics step: while `CityLife`'s AI thread may be running
`population.step`, which reads and erases the same dictionary. A concurrent insert and erase can
rehash the dictionary under the reader and crash the AI thread; Godot's crash handler then sends
`NOTIFICATION_CRASH` to the root from that thread, which is the thread-guard ERROR line printed just
before "Program crashed with signal 11". It came from agent/godot-take; the take-over tests made
it frequent (several pulls per run), and the AI step overlapping more frames since the
performance round (areas adopted on the AI thread) widened the window. Fix: the scare is queued and
done in `Carjacking._step` (between steps). Guard: every `AgentSystem` method that changes agents
from outside the step calls `on_change`; `CityLife` counts and `push_error`s a call while its step
may run (`stats.off_step_changes`), and the take-over, boarding-safety and street-reaction tests
assert it stays 0 (with the old code both take-over tests read 1).
## G-380 to G-389: The tree kit (phase 7, branch `agent/godot-trees`)
Owner: "trees need improvement". Details, the photograph notes and the measurements are in `docs/trees.md`.

### G-380: Models in code, one atlas painted by script; no Blender, no downloaded assets
Eighteen species with three LODs each are built from leaf cards and tapered tubes by `TreeModels` (packed arrays,
a worker thread, about 6 ms, deterministic), not exported from Blender: the brief allowed either, and code needs no
GLB import, no version of Blender in CI and no third-party licence. The leaves, fronds, blossoms and bark are one
1024 x 512 atlas painted by `tools/trees/bake_tree_atlas.py` (Pillow, drawn shapes): CC0, original, row in
`assets/LICENSES.md`. Imported VRAM-compressed with mip maps: 0.7 MB in video memory against a 1.5 MB limit (tested).
`assets/trees/atlas_layout.json` is the one source of the tile rectangles and is in the export include filter.

### G-381: Species, silhouettes and triangle budgets per LOD
neem, rain tree (wide flat crown, limbs), banyan (aerial roots, prop roots, huge crown), tamarind, gulmohar (red
blossom cards), coconut (curved trunk, arched fronds), palmyra (tall slim trunk, fans, dry skirt), mango, peepal,
casuarina (drooping needle tiers); oleander, bougainvillea, croton, grass tuft, dry scrub; three dead trees. Budgets
(`TreeModels.BUDGET`): trees and palms 330 / 110 / 36, bushes 90 / 36 / 12, grass 30 / 14 / 6, dead wood 220 / 70 / 24;
each LOD lighter than the one before (tested). The old two meshes (`CityModels.tree`, `.palm`, G-312's four silhouettes
by scale) are replaced; the roads work's species names (`neem`, `rain`, `coconut`, `palmyra`) are kept.

### G-382: One alpha-cut shader, wind in the vertex stage, wind level in UV.x
`trees.gdshader`: alpha scissor (no sorting), both faces shaded from the crown's normals, the MultiMesh colour as the
tint. Wind weight per vertex rides in the integer part of `UV.x / 2` (0..8), because vertex colours and UV2 did not
reach shaders reliably under Compatibility (G-52). `sway` 0 turns the wind off (Low). `CityMaterials.trees` replaces
`foliage` and follows `set_flat` (per-vertex lighting on Low), `set_wet` and `set_night`.

### G-383: Species from the place, plants kept clear, a species cap per chunk
`TreeStyle` (weights by district palette, park or beach under the tree, avenue beside it, mapped tree) and `TreePlan`
(filters, size, lean, tint, rank, bushes and scrub, at most 7 tree and 3 understory species a chunk). The files carry no
species tag and no landuse=forest, so the species is an estimate from a hash of the position; the palette's boundary
circles give the district. Nothing stands in a building, on a carriageway, in water, through a deck or near a track:
`Kit.rail_index` is set by the railway when it is built and `CityWorld.set_rail_index` prunes chunks already shown.
The old `PALMS := 0.4` share and `SPECIES_SCALE`/`SPECIES_TINT` of G-312 are gone.

### G-384: One `TreeBatch` a chunk, a MultiMesh per species and LOD
`Build.tree_batch` (node `Trees`). `Build.surfaces` still counts only the merged geometry (the 8-draw test); tree
draws are reported by `TreeBatch.draw_calls()`. Colliders are boxes for trees, palms and dead trunks only.
`feature_switches` "trees" still hides the node; `PerfWiring.PROP_LAYERS` no longer lists trees (G-385).

### G-385: LOD by distance without cross-fade, shadows from LOD 0 on High
`TreeLod.pick` with a 3 m hysteresis, sorted about four times a second and only after the camera moved 1.5 m; the first
sort runs on the worker with the camera's place from the streamer (`Kit.focus`), so adding a chunk sorts nothing on the
main thread. At most two meshes per species per chunk: when all three LODs are in use the far instances take the middle
mesh. Only LOD 0 casts a shadow, only when `tree_shadows` (High).

### G-386: Tree caps in `QualitySettings.TABLE`
`tree_density`, `scrub_density` (shares kept, by a per-plant hash rank so a preset change is live and the plants kept on
Low are kept everywhere), `tree_lod0`, `tree_lod1`, `tree_far`, `tree_sway`, `tree_shadows` (table in `docs/trees.md`);
`TreeQuality.apply` from `PerfWiring.apply`; the wind uniform follows it.

### G-387: Budget
No more than two draw calls per species per chunk; at most ten species a chunk, so about 20 draws in the chunk the camera
stands in and about 8 in a far one; measured before and after in `docs/trees.md` and the handoff.

### G-388: What the data cannot say
No species or leaf-type tag, no landuse=forest or hill height in the chunk files: a hill road is only as leafy as its
district's palette. Listed under weak spots; a data change (species tag in `build-world`, forest areas) would plug in at
`TreeStyle.weights_for`.
## Sounds, phase 6 leftovers (G-370 to G-379, agent/godot-sounds), 25 Nov 2026

### G-370: Real recordings where a free one exists, documented synthesis where none does, 6 MB at most
Sources allowed: CC0, public domain, CC-BY (never -SA, -NC, -ND, Sampling+, unknown). Searched:
Wikimedia Commons (API and files; its servers answer HTTP 429 with `Retry-After: 600` after about
three downloads from this network, so downloads are slow: `tools/audio/fetch_commons.py` waits
politely, one file at a time, with a descriptive User-Agent that names no person), OpenGameArt
(reachable, no limit). Blocked by the network policy (HTTP 403 from the proxy): archive.org,
freesound.org, soundjay, the British Library. A sound with no acceptable recording is synthesised
by `tools/audio/synth_extras.py` (deterministic, CC0, marked `"source": "synth"` in the manifest and
"synthetic" in LICENSES.md) and listed in `docs/sound-recordings.md` as the first to replace with a
phone recording. The new audio (Ogg Vorbis mono 22.05 kHz, engine loops WAV as before) is held to
`AUDIO_BUDGET_BYTES` by a test (the folder was 2.9 MB; the budget adds 6 MB at most).

### G-371: Every new sound is measured on the shipped file
`tools/audio/audio_dsp.py::measure` decodes the file and stores `metrics` in the manifest:
channels, sha256, bytes, RMS and peak dBFS, integrated loudness (BS.1770, ffmpeg `ebur128`) and
`loop_jump` (the step across the loop point over an ordinary sample step; about 1 is clean, a click is
tens). New sounds are normalised to -16 LUFS with the peak at most -2.2 dBFS before the Ogg encode
(a peaky sound is limited by its peak and flagged `peak limited`); a recording that replaces a
stand-in keeps the stand-in's RMS (the mix and its tests were tuned on it). The tests hold the
stored numbers to limits (mono, peak at most -1 dBFS after the encode, loop jump at most 5, RMS
-46 to -8 dBFS, LUFS within 3 LU of -16) and tie them to the shipped bytes by sha256;
`tools/audio/test_audio_files.py` (CI, needs numpy and ffmpeg) measures the files again from scratch.
WAV engine loops are also checked on their samples in GDScript.

### G-372: What is synthetic
`rail.announce`, `rail.squeal`, `rail.clatter`, `rail.rumble`, `bus.airbrake`, `bed.market` and
`bed.tea` (and any sound the table in `docs/sound-recordings.md` marks synthetic). Loops are made
periodic by construction (noise in the frequency domain, whole cycles per loop, hits added into a
circular buffer), so the wrap is exact.

### G-373: A goods carrier kind
`SoundProfiles.KINDS` gains `goods` (two-cylinder diesel, its own horn, the engine loops and
start/stop). Names map to kinds: `share_auto` to `auto`, `goods_carrier` and `truck` to `goods`,
every `bus_*` variant to `bus` (they all sounded like a hatchback before: `kind_of` passes the vehicle
variant id).

### G-374: `RailSounds`, a child of the `Sound` autoload
`Sound.rail`: `horn(distance)`, `announce()`, `door(open, chime)`, `boom(closing, distance)`,
`set_motion(speed, brake, inside, distance)`, `set_bell(level)`. The levels are static functions
(`motion_levels`, `bell_level`, `horn_level`, `reach`), unit-tested: rumble and clatter grow with
speed and the clatter's pitch keeps time (the recording has a joint pair every 0.75 s at 20 m/s),
the squeal comes only when braking below about 12 m/s, inside is louder than outside, a train is
heard to 260 m, its horn to 480 m, a crossing bell to 170 m. The railway layer
(`src/app/railway/railway.gd`) calls it; `src/rail` stays free of sound.

### G-375: The railway's stand-ins are gone
The bus horn that stood in for the train horn, the bus door for the train doors, the generic
"chime" cue for the platform announcement and the counted-only crossing bell now play
`rail.horn.emu`, `rail.door.*`, `rail.announce` and `crossing.bell`/`crossing.boom`. The nearest
train outside the player's is heard from its distance and speed (brake from its falling speed);
inside a ridden or driven train the motion is the train's own.

### G-376: Street beds and the far temple bell follow the kind of street
`CityLife` passes `PlaceMap`'s place kind to `Sound.set_street`; `SoundProfiles.street_levels`
turns it into the market murmur (loudest in a market, a little in a station and a busy street) and the tea stall (shopfronts on
streets and lanes, busier at the morning and evening rush), both by the day's crowd; a temple
bell sounds 110 to 240 m away every 18 to 60 s near a temple (sooner at the 6 and 18 hour pooja).

### G-377: Credits on the ABOUT page
`SoundCredits.text` lists every CC-BY recording (original file, author, licence, site) and counts
the CC0, public-domain and synthetic ones; `Main` passes it to `TitleMenu.set_credits`; the ABOUT
page now scrolls. A test fails if a CC-BY author is missing from it.

### G-378: Mix limits, written as tests
Against the player's idling hatchback: the bus idles 0 to 6 dB over it, the goods carrier between
it and the bus, bus and truck horns cut through their engines and are not the loudest horn by more
than 6 dB, the air-brake hiss is under the bus horn, a train at full speed with the player inside is
0 to 9 dB over, the squeal never drowns the train, the market sits under the idling car and about
the rush's loudness (`tests/unit/test_sound_mix.gd`).

### G-379: A licence row per file, in the file's own name
`tests/unit/test_sound_recordings.gd`: every sound under `assets/audio/rec/` and `synthetic/` needs
a row naming its exact path in LICENSES.md (the stand-ins keep their folder row), a manifest row,
a source link for recordings, and CC-BY authors must be on the ABOUT page.
### G-430: Fight poses are targets on the shared `PoseRig`; every person extends `CombatFigure`
`HumanFigure` and `PersonView` extend `CombatFigure` (`src/player/combat_figure.gd`), which owns `play_strike`,
`is_striking`, `cancel_strike`, `strike_point`, `play_flinch`, `carry`, the signal `strike_hit(kind, side)` and the
`poser`, so the combat code calls the same methods on the player, a fare passenger, a walker or a gangster, and
`WeaponModels` takes either. `StrikePose` (`src/player/poses/strike_pose.gd`) is a port of `strikePose.ts`: the key
lists, the timings (punch 0.12 s wind-up + 0.26 s recovery, bat 0.22 + 0.38, the Three.js `STRIKES`; the hook has
the punch's), the eased stretches with the blow itself accelerating as x squared, the fist closing and the flinch.
Where the Three.js game stored arm bone directions judged by eye, the Godot poses store **targets**: the striking
wrist goes to a point given in arm lengths from its shoulder (a jab 0.93 forwards and 0.18 inwards, so the fist
ends on the centre line), the bat's hands move on a circle about the chest (yaw, radius, height keys) with the bat's
own direction keyed too and the hands turned so the thumb side lies along it (`HandReach`). The two-bone solver
(`PoseRig.reach`) puts the arm on the point, so a test can measure that the fist is out at the hit frame and the
bat comes round in one sweep. The poses are laid on after the clip and the walk's swing, blended from the clip's
own rotations (captured each step, so the fingers and arms return exactly when the blow ends). The hit frame
(`strike_hit`) is signalled once, on the step that reaches the wind-up time, with the pose already on the skeleton;
an unseen street person (`PersonView` outside the camera or beyond `animate_reach`) still runs the blow's clock so
it lands on time. `play_strike(kind, side, windup, recover)` takes optional timings for an enemy's slower telegraphed
swing (`Melee` wind-up 0.4 s). Kinds: `jab`, `cross`, `hook` (fists, `side` is the striking hand) and `bat`
(always from the right). Seated or knocked-down figures drop their blow.

### G-431: Carrying puts the palms on the prop's anchors
`CarryPose` (`src/player/poses/carry_pose.gd`): `box` (both hands at the sides of a 36 x 26 x 28 cm carton in front
of the waist, fingers forwards and under, palms inwards), `shoulder` (a 26 x 20 x 24 cm box on the right shoulder
steadied by the right hand, the left arm still swings), `bag` (right hand by the hip) and `push` (both hands on a
trolley bar). The carton is built by script (`LowPoly`, cardboard, a tape band and a label, one mesh) and follows
the chest height. The palms are solved onto the anchors (`HandReach.place_palm`, `roll_palm`), so the walking arm
swing is damped to nothing on the carrying arms (a hand moves under 8 cm, 47 cm free). The arms blend in over 0.3 s.

### G-432: Hit puffs are one MultiMesh
`HitPuffs` (`src/app/combat_fx/hit_puffs.gd`) is a port of `HitPuffs.ts` without sprites: a pool of puffs (the
`hit_puffs` key of `QualitySettings`: 4 Low, 6 Medium, 8 High), each a dust ring (camera-facing, spreads
0.22 to 0.77 m, drifts up 15 cm, 0.4 s) and a star flash (billboard, 0.12 s) as two instances of one
`MultiMesh` of quads with one 128 x 64 generated atlas (ring and star) and one unshaded billboard shader whose
per-instance custom data carries the age, the atlas cell, the billboard flag and the opacity. One draw call while a
blow shows; none when nothing does (the node hides itself and stops processing). Nothing is allocated after
`_ready`; the oldest puff is reused. No blood or marks: stylised dust and a star only.

### G-433: Weapons are palette-textured low-poly meshes on the hand bone
`WeaponModels` (`src/weapons_view/weapon_models.gd`): the Three.js bat, pistol, pump shotgun and SMG (the game
did have firearms) plus a stick and a bottle, each a few boxes or prisms merged into one `ArrayMesh` (under 160
triangles) coloured from one shared 16-colour palette image (`LowPoly`: one texture, one material for every weapon
and carried box). `attach` makes a `BoneAttachment3D` on the right hand bone whose grip node is turned to the hand's
own axes (`HandReach.axes`, read from the rest pose: fingers, thumb side, palm normal): a club lies across the palm
with its blade beyond the thumb side, a gun's barrel runs along the fingers. A one-box silhouette takes over
beyond 25 m. The hand closes round a held weapon every step.

### G-434: Quality keys for the new effects
`QualitySettings.TABLE` gains `hit_puffs` (4, 6, 8) and `motion_blur` (false, false, true: High may have it).

### G-435: Motion blur is kept, as a cheap radial blur, off by default
The Three.js `MotionBlur` blended each frame with the previous one through three full-resolution half-float render
targets and two full-screen passes. On an Adreno 613 at 1080 x 2400 that is about 3 x 8 bytes per pixel of tile
memory traffic for a nicety, so it is **not** ported as it was. The same effect (nothing below 16 m/s, full
strength from 32 m/s, at most 0.42, following the speed at 4 per second) is a single five-tap radial blur of the
screen texture (`src/game_engine/post/motion_blur.gd`, a `CanvasLayer` with a `hint_screen_texture` shader): no
history buffer, no render target. It is **off by default** (`wanted` is false and nothing sets it), **never on
Low or Medium** (the preset's `motion_blur` is false), and **free while off**: the layer and shader are only made
when it is turned on, `update` returns at once and the node does not process (tested). No Settings row yet; it
needs the owner's call and a measurement on the phone first.

## The benchmark mode (G-400 to G-405), branch `agent/godot-bench`, 25 Nov 2026

### G-400: A fixed route in game time, the same camera at every level
The owner can only install CI APKs and send screenshots, so the game measures itself. Settings →
"Run benchmark" (pause menu and title) or `--benchmark` after `--` runs `BenchmarkRoute`: seven
segments, 90 s of game time a level: morning on Anna Salai (08:30, 6 m/s), 18:40 on Kamarajar
Salai, night on EVR Periyar Salai (22:00), the Chennai Egmore platform with a train standing
(17:30, walking), Ranganathan Street in T. Nagar (11:00, walking), over the Anna flyover deck
(12 m/s) and 360 m of Anna Salai at 20 m/s into chunks that are not loaded. The paths are world
metres taken from the regional data by `tests/tools/bench_route_finder.gd` (heights are the data's
estimates); `test_benchmark` checks each point still lies on its named road. The camera and the
player's body (the streaming and traffic focus) are a pure function of the segment and the physics
step count (`BenchmarkRoute.pose`), so every level and every run draws from the same viewpoints.
Before measuring, each segment waits in game time for its streets (`wait_ready_around`) and holds
150 steps so the AI adopts the new area and the figures are placed. During the run the rig is off,
the touch controls hidden, the rain off and the clock stopped at the segment's hour; Back pauses it
(the runner is pausable), going to the title cancels it, and everything is given back after.
The traffic AI keeps its fixed seed (1) but is not reset between segments or levels, so the cars
are not the same cars every run; the counts are recorded per segment.

### G-401: What a segment records
Per drawn frame: its whole time (edge to edge), the GPU time (`viewport_get_measured_render_time_gpu`;
0 = not measured), the CPU time as the overlay counts it (the timeline's physics and process script
parts + the renderer's CPU time), the main thread's busy time (the timeline minus "between
frames"), draw calls, primitives, video memory and the streamer's main-thread time. Per segment:
average, p95 and p99 (nearest rank), max, fps from the average, frames over 50 ms, the verdict
(`FrameStats.verdict` on the averages), chunks built and their worker build time (average,
slowest) inside the measured window only, traffic, walkers, crowd and figures at the end, and the
thermal reading at its start and end. The whole route's row is every frame of every segment.

### G-402: The player's level first, then the others; held, never saved
The run starts at the level the player had (cold, as played), then the other two from Low up; no
level runs twice. Each level is held with `QualitySettings.hold_preset`: applied live, Auto off (so
Auto cannot drop it mid-run), never saved (a save meanwhile writes the player's level with the
other changes), released at the end. Frame caps stay as the level plays (Low 30 fps): the card
shows the experience; the GPU and CPU columns show the headroom under a cap.

### G-403: The recommendation rule
A level is smooth when, over the route, it averages at least 27 fps, its p95 frame is at most
50 ms, no segment averages under 22 fps and frames over 50 ms come at most twice a game minute.
The card says "High is fine" or "Medium is fine" for the highest smooth level, else "Use Low"
(with what Medium missed), and when even Low fails, "Use Low" with what is still slow and where.

### G-404: Device, build and thermal lines
The card, `user://benchmark.json` and `user://benchmark.txt` carry the model, OS, CPU, memory,
screen, Godot version, renderer ("Mobile (Vulkan)" / "Compatibility (OpenGL)", so the owner can
send one from each APK), GPU name, vendor and API, and the build's commit: CI stamps it into the
project setting `application/config/build_commit` before the export (`tools/stamp_build.py`).
Godot has no thermal API: on Android the benchmark asks PowerManager (thermal status, headroom)
and the sticky battery broadcast (temperature) through the `AndroidRuntime` singleton, then the
kernel's battery file; "n/a" where the phone refuses. Not yet run on a phone.

### G-405: One screenshot; CI runs it without gating speed
`BenchmarkCard` (ui module, data only) is full screen at 915x412 UI units (every landscape phone,
the POCO's 2460x1080 included, lays out in at least that): the recommendation, the device lines, a
table per level side by side (avg, p95, p99, >50 ms, GPU, CPU per segment and for the route, the
bound side in amber), the counts under each, RUN AGAIN and CLOSE; text 12 at the base size.
`test_benchmark_card` checks it inside and unclipped at 915x412, 1830x824, 2460x1080 and 640x320.
The CI job `benchmark` runs it on the Compatibility renderer under xvfb (software GL, scale 0.1)
and uploads `benchmark.json`/`.txt`; it fails only if the benchmark does not finish or writes no
results.

### G-406: Feature costs by interleaved A/B, not by separate runs
Separate runs with one feature switched off were useless on the shared build machine: the same
configuration measured 542 ms and 121 ms of software-GPU time a frame an hour apart. With
`--benchmark-ab=shadows,traffic,…` each measured segment cycles 40-step phases: everything on,
then each listed feature switch off in turn (2 frames skipped after each change, the GPU timer
reports late); each phase has its own numbers and the change against the all-on phase is written
per segment (`"ab"` in benchmark.json, "A/B" lines in benchmark.txt). Drift of the machine (or a
phone warming up) falls on every phase alike. Draw calls and primitives are exact either way.
### G-421: Police sight ignores vehicles, and a car near the player always pulls up short
Found by the take-over test (`test_boarding_safety`, four carjackings make three stars): the police sight ray used the
vehicles layer, so the player's own vehicle blocked every look at a player sitting in one; never "seen", the cars
searched, and a search goal next to the player let a car drive at 12 m/s to within 7 m of the taken car standing
there (a felt bump in one full run). Sight now looks past vehicles (`PhysicsLayers.WORLD` only, as the Three.js
`toClear` skipped the player's own box), and a car not ramming that is within 25 m of the player takes the player as
its goal and stops 9 m short whatever it was doing. The take-over test passed twice in a row after it.

## Streaming hitches (G-470, G-471, branch `agent/godot-streamfix`, 25 Nov 2026)

### G-470: A dropped chunk is released on a worker and freed one piece a step
A dropped chunk's build (the decoded chunk, props, furniture **and the road plan**) goes to a worker in one
box; the main thread only moves references (it freed the road plan itself since the roads merge: 1-28 ms).
Its node roots are freed by `_free_piece`, one piece a step within the 2.5 ms budget: a collider root in
the scene loses one body a step; a view leaves the scene whole (cheap, so nothing half-freed is ever seen and
no script under it runs again); a root out of the scene is freed one leaf a step, deepest first, and the
leaf's mesh, MultiMesh or collision shape is held and its last reference dropped on a worker at the end of
the frame (a shared kit mesh only loses a reference). An orphaned build (dropped while building) goes the
same way. Measured in `docs/performance.md`: bookkeeping median 2.4 → 0.4 ms, max 19 → 2.6 ms over 15 runs.

### G-471: The main thread never waits for the worker queue's lock
`ChunkWorkers` threads run at low priority beside other busy threads; one pre-empted while holding the
queue lock kept the main thread waiting. The main thread now only `try_lock`s: `push` keeps the job in a
backlog handed over at the next call or at the end of the frame (`flush`), `take_done` says "not yet",
`pending` gives the last count. `wait`, `stop` and `fill_now` (start-up and shutdown) still block. Release
jobs are pushed untracked (`push(job, false)`), so their tickets no longer pile up in `_done`.
## Language: English and Tamil (G-440 to G-446, agent/godot-lang)

### G-440: Every visible string is a key behind `Tr`; the catalogs are two CSV files
`assets/i18n/en.csv` (`key,text`) and `ta.csv` (`key,text,status`) hold the game's text; code calls
`Tr.t(key, args)` (`src/i18n/tr.gd`) and never touches the engine's translation classes. `Tr` reads the files
(`TrCatalog`, `FileAccess.get_csv_line`, so quotes, commas and newlines work) into one `Translation` per locale
registered with the `TranslationServer` (engine `tr()` and `auto_translate` work as well; `Tr.set_mode` also sets
the engine locale), and keeps them for its own lookups. The files are `importer="keep"` (Godot would otherwise
turn a `.csv` into its own translation format) and are in the export `include_filter`.
Keys are `area.part.name` (`menu.pause.resume`, `rail.hud.leave_cab`, `msn.job_result`). Texts hold `{0}`, `{1}`
(an Array) or `{name}` (a Dictionary) placeholders, so Tamil word order may differ; an argument that is a
`StringName` is a key and a `Tr.ref(key, args)` is a key with its own arguments, both translated in the language
of the text that holds them (so "Weather: Rain" is never half Tamil). Counted texts are `<key>.one` /
`<key>.other` (`Tr.n`, `Tr.nref`). A missing key comes back as itself and is listed in `Tr.missing`; a missing
Tamil text shows the English. `Tr.reload()` is taken by `GDScript.reload`: the method is `reload_catalogs()`.
Display modes: English (the default until `LanguageSettings.apply`), Tamil, Both. Both puts Tamil above English
on two lines (`Tr.t`, `Tr.stacked`: titles, buttons, paragraphs) or on one line with " · " (`Tr.line`: small
readouts, row subtitles); where the Tamil is the same as the English it shows once.
`Tr.bind(control, key, args, inline, prop, base_size)` makes a label, button or tooltip follow the language
(a weak list refreshed on a change; `base_size` shrinks the letters in Tamil (x0.9) and Both (x0.75)); screens
that build their text rebuild it on `Tr.bus.changed`.

### G-441: The Language setting
`LanguageSettings` (`src/i18n/language_settings.gd`): English, தமிழ், தமிழ் + English, saved in the save file's own
section `chennai-language-v1` (the `ControlSettings` pattern: `SaveStore` keeps unknown sections, a damaged value
means English). `Main` applies the saved language first thing, and adds one row ("Language: ...") to the pause
menu and the title's SETTINGS page. Pressing it cycles the three, saves, and every open screen follows at once
(`Tr.bus.changed`: the pause menu relabels, the title rebuilds its rows, About and CONTROLS, the loading screen's
bound labels, the HUD's next frame).

### G-442: Mission text stays English in the JSON; its keys come from the data
The 21 stages, 13 jobs, 5 new missions, 3 stories, gangs and places keep their English in
`src/missions/content/*.json` (the old game's text, and the new missions' English written there). Every string
under a title/brief/label/ending/name/meaning/detail/where key (and each `briefIf` value) has the key
`c.<path>` (`c.missions.morning-walk.objectives.0.label`; an array element with an `id` is named by it), found by
`tools/i18n/content_keys.py` and `ContentKeys.scan()` (the test fails if they differ or if `en.csv`'s `c.` rows
differ from the content). The Tamil is in `ta.csv` next to the UI Tamil, not in the JSON: one place to review
and one status column, and the JSON stays the same shape as the Three.js game's. Code shows content with
`Tr.src(english)`, which finds the key by the English text (an unknown text, such as a name from the map, is
shown as it is) and `Tr.srcref(english)` inside another text. A content text edited without its translation
fails `test_content_strings_have_keys_in_both_languages`.

### G-443: Tamil is machine Tamil until a person has read it
Every `ta.csv` row has `status` = `needs native review` (or `reviewed`). `docs/tamil-review.md` is the table for
the reviewer (key, English, Tamil, status), written by `tools/i18n/review_table.py` (a test checks it matches the
catalog). A release can leave unreviewed Tamil out: the export feature tag `tamil_reviewed_only` (put it in the
preset's `custom_features`) or the project setting `chennai/i18n/hide_unreviewed`; those strings then show in
English only (`Tr.hide_unreviewed`). The default shows them, and the About page says the Tamil is still being
checked (`about.tamil_review`, shown only while there is unreviewed Tamil on screen).

### G-444: Fonts: Noto Sans Tamil behind the UI theme
`UiTheme.font()` is the engine's default Latin face with Noto Sans Tamil Regular (Bold for buttons) as fallback
(`assets/fonts/ui/`, SIL OFL 1.1, unmodified copies from `@fontsource/noto-sans-tamil` 5.3.0, rows in
`assets/LICENSES.md`); the theme's default font and the full map, the Label3D marker labels and the rail HUD
use it. The title keeps its own Barlow Condensed + Noto Sans Tamil Bold. The test shapes every Tamil string at
six sizes (12 to 32 px, the sizes of a 915x412 and a 1830x824 screen) and fails on any `.notdef` glyph
(index 0), not only on `has_char`.

### G-445: Long text: stack, shrink, wrap, scroll; never cut or overlap
Rules the layout tests (`tests/scene/test_i18n_layout.gd`, Tamil and Both at 915x412 and 1830x824) hold:
round touch buttons shrink their letters, then break words onto more lines (`TouchButton`, `HoldButton.fit_text`),
the title rows grow with a wrapped subtitle (so the menu scrolls under a thumb in Both mode rather than cut
text), the toast sits in the gap between the mission column and the minimap, narrower and in smaller letters if
the text is long, the dialog's rows give up height when its header grows, JOBS grows to the left, the foot of
the title is as tall as its credit's line, steps of the loading screen are one line each. Rows of a job board
keep their one-line trimmed preview (as in English); the full text comes with the toast when the job is taken.

### G-446: What is not converted
Developer-only text stays English: the performance overlay and its switches, the perf log, `[boot]` and
`[perf]` console lines, rail file errors (`RailNetwork`), the `km/h` readout and the notch names (EMG, B1, P4).
Place and station names come from the map data (OSM) with their own Tamil where it has one (`name_ta`); the
sentences around them are translated.

## Culture and life: heritage journal, temple visit, peace zones, swimming (G-480 to G-489, agent/godot-culture)

Owner's request "culture" (`suggestions/2026-11-24-chennai-culture-and-life.md`). Original content only: no
brands, no real business names, no likenesses; children are nowhere in these features (nothing here can
hurt anyone, and no person is added). What was NOT done is in G-488.

### G-480: A `culture` module, all its places and numbers as data
`src/culture/` is pure logic (no nodes, no text, same rule as `ai`, `missions`, `combat`): `CultureData`
(reads `assets/culture/culture.json`), `PeaceZones`, `HeritageJournal`, `TempleVisit`, `SwimWater`,
`SwimState`. The composition glue is `src/app/culture_wiring/` (`CultureWiring`, `TempleProps`, `TemplePropMesh`),
the screens `src/ui/heritage_journal/` and `src/ui/swim_hud/`. The JSON holds the journal's stops (id, kind,
world position, radius, the landmark it comes from, "on foot only", the activity), the peace zones with their
rules, the temple visit's places (sandal stand, lamp, the walk round) and the swimming rules. A test checks every
stop against its landmark spec (position within 6 m, English and Tamil names equal the spec's) or against
`world.json`'s landmark (Marina Beach), so the data cannot drift from the map. Nine stops: Kapaleeshwarar Temple
and its tank, Ripon Building, Chennai Central, Chennai Egmore, the lighthouse, Marina Beach, Anna Nagar Tower,
Kathipara Junction. The generic mall is left out (its name is withheld on purpose, G-189).

### G-481: Peace zones are data; five systems keep their rules (OPEN DECISION FOR THE OWNER)
A zone is a circle with `rules`: a map from rule name to "allowed inside". Rules: `violence`, `wanted`,
`crash_effects`, `horn`, `boarding`, `take_over`, `run`, `swim`; an unlisted rule is allowed, so a second place
of worship is one more JSON row. The Kapaleeshwarar zone (75 m round the compound's centre, 62 m for vehicles)
forbids all eight. Systems ask `peace.allows(rule, world point)`; none of them knows which zones exist:
- `Driving.enter` refuses with a quiet toast ("Please leave your vehicle outside the temple.") inside the
  walk radius, and `DrivingWiring._get_in` offers no GET IN there; `Driving.press_horn` is silent;
- `DrivingWiring.feedback` skips sparks, glass and camera shake;
- `Carjacking.offer` offers no TAKE OVER; `Carjacking` and `StreetReactions` report no crime to `Wanted`;
- `CultureWiring` caps the player at walking pace (`run_scale`), fades the city's sound beds and brings the
  temple bell close (`Sound.set_calm`, G-483), and refuses SWIM.
`violence` has no consumer yet: the combat runtime (phase 5) does not exist, so there is no blow, weapon or
police to suppress. `CultureWiring.allow_violence(point)` is the hook it must ask first (tested). The peace
zone is therefore a proposal the owner confirms: is the rule list right, are walking pace and "no horn" too
strict for a street that passes the temple, should a vehicle be stopped at the zone's edge rather than only
refused at the door? Nothing here fines or punishes: dress and footwear are shown, not enforced.

### G-482: The heritage journal and its own save section
`HeritageJournal` keeps the places visited in order with a count and "visit done"; it is saved as
`chennai-heritage-v1` `{order, count, done}` (`SaveStore.HERITAGE`), a save without it is an empty journal
(no version bump: an added section is read as empty by an older game). A place is written when the player is
inside its radius (on foot only for the temple), announced with a toast, saved at once. NEW GAME empties it.
The screen (`HeritageJournalScreen`, from the pause menu's HERITAGE JOURNAL row, closed by a round glass cross or
Back) lists visited places first, in the order visited, each with its name, one line and (temple) "visit
completed"; the rest wait as "a place to find in Chennai". **A fix found on the way:** `SaveStore.write` wrote
its in-memory copy, so a mission save lost any other section saved since the file was read (the sound switch,
the controls, now the journal). `write` now keeps every section on disk that is not progress (`PROGRESS_KEYS`)
and was not set by that store (`set_section`); NEW GAME still clears the progress sections.

### G-483: The temple visit at Kapaleeshwarar
Order, as a visitor does it (`TempleVisit`, a small state machine with no failure state): come into the grounds
(a welcome toast), LEAVE SANDALS at the stand outside the east gopuram (ACTION; a rack with plain sandals, the
player's pair appears; footsteps become barefoot, 0.45 of the loudness), walk in through the gopuram's passage,
LIGHT LAMP at a standing brass lamp (needs the sandals off; a lit flame mesh and one warm light; the bell
sounds), walk once round the shrines clockwise (the shrines on the right) inside a 12 to 34 m ring round the
compound's centre, 0.9 of a turn counts, each quarter a soft bell; done: a quiet toast, the journal's "visit
completed", the swimmer's energy refilled. Leaving the grounds puts the sandals back on (the lamp stays lit).
No score, no timer, no devotion meter; no deity figure or image is made, the sanctum is not modelled (the
landmark rule, `docs/landmarks.md`). Geometry was measured, not assumed, on the real colliders
(`test_culture_game.gd`): the real player body walks stand → gopuram passage → lamp, and the free ground inside
the ring is one connected stretch that reaches all 36 ten-degree sectors (BFS on 1 m cells with the player's
cylinder, inside the compound outline). The props are tiny (`TemplePropMesh`: boxes and cylinders merged into one
vertex-coloured mesh each), hidden beyond 260 m, one `OmniLight3D` only while lit. Sound: `Sound.set_calm`
fades the city, market and tea beds by up to 80 % and makes the temple bell come close and soft inside the zone;
it uses the existing `bell.temple` recording, no new sound asset.

### G-484: Swimming: shallow, roped, never fatal
**Superseded in part by G-2450…G-2455 (owner, 11 Dec 2026):** every drawn water is swimmable, no rope line at sea, and the swimmer drowns at zero energy. The rest (how SWIM works, the figure, the bank margin) still holds.

Where: the sea out to a rope line 30 m from the coast (`WorldSea` coast and outline), rivers and canals inside
their banks (`WorldWaterway` centre line and width, the ribbon the map draws); streams, drains, ditches and
covered waterways are not swimming water; temple tanks are map water areas, not waterways, so they are never
offered. How: SWIM on the ACTION button within 4.5 m of the water's edge; the player is put 1 m inside, collision
off, the figure sinks 0.95 m (the water sheet hides the legs) and leans forward, the walk clip at stroke speed,
wet-step sounds (`PlayerController.begin_swim`, `swim_mover`, `end_swim`). `SwimState.move` holds the swimmer
inside the limits by sliding it back (the rope line, 0.45 m inside a bank) with a toast, never a wall. Pushing
towards a shore within 0.9 m, or GET OUT, ends the swim 1.8 m up the bank. Energy: 75 s of swimming (a third as
fast treading water); at zero the swimmer is tired and the water carries it to the nearest shore at 1.3 m/s;
20 s on land refills it. No drowning, no health, no respawn. A glass energy plate shows while swimming
(`SwimHud`). Cost: the entry look-up (5 Hz on foot) is about 150 µs on the development machine
(`test_swimming_at_the_marina_and_in_a_real_river`; not measured on a phone). Marina Beach is a swimming place
in this data (the suggestion note had it wade-only because of its real currents): `swim.no_swim_zones` is the
list of circles where swimming is refused, empty today, an owner decision. Never loads layouts on the main
thread (`CityLayouts.has_tile`).

### G-485: What the culture code never does
It never changes `AgentSystem` state (G-364): it only reads where the player is. It never loads a tile, a
chunk or a model: the props are made when the game is wired, the water comes from layouts already built. It
adds no sound or art asset: the bell recording, the primitives and the existing UI theme only.

### G-486: Text
Every visible string is a `cul.*` key (and `menu.pause.journal`) in both catalogs, Tamil `needs native review`
(`docs/tamil-review.md`). The stops' keys are built from the id (`cul.stop.<id>.name` / `.line`), so `cul.stop.`
joins `DYNAMIC_PREFIXES` in `test_i18n.gd` (the same way as `life.film.`); `test_culture.gd` checks each stop has
both keys, that its English and Tamil names are the landmark spec's, and that no line names a business. The
Tamil word for LIGHT LAMP is two words (விளக்கை ஏற்று): one long word could not break and did not fit the round
ACTION button (the layout test found it).

### G-487: Layout rules kept
The journal and the energy plate are tested in English, Tamil and both languages at 915x412 and 2460x1080
(`test_culture_layout.gd`): the panel inside the screen, CLOSE a 48 px glass circle (a two-line title does not
stretch it), no label cut off or overflowing, wrapped labels tall enough, the list scrolls to its last row, the
JOURNAL pause row fits, and the four new ACTION labels fit the round ACTION button.

### G-488: Not done, and why
- **Bicycle: not built.** A new vehicle kind needs a model (Blender script), a chassis and wheel spec with
  balance and lean handling tuned by the handling tests (a physics-tuning job, not glue), a rider seat pose with
  feet on pedals and a pedalling clip, a bell instead of a horn and no engine voice, plus traffic and parking
  variants. That is `godot-complex` work (see `docs/vehicles.md`); the data and `Driving` hooks need nothing new.
- **Boat: not built** (the task said skip unless trivial; it is not).
- **No swim stroke animation:** the walk clip at stroke speed with the body leaned; a real swim loop needs an
  authored or CC0 clip retargeted onto the cast.
- **Not seen on a phone.** Screenshots are the real city under software GL.
- Tamil is machine Tamil and unread (G-443).

### G-489: Open owner decisions from this work
1. The peace zone's rule list (G-481) and what a vehicle driven into the forecourt should do.
2. Swimming at the Marina (G-484), and whether any beach or river is wade-only (`swim.no_swim_zones`).
3. The second place after Kapaleeshwarar for a visit (Santhome Basilica, Fort St George, the Marina): each is a
   JSON zone, a stand and a lamp equivalent, and its own respectful interaction written with care.
4. Who reads the Tamil (G-443): this work adds 48 more rows.
5. Whether to schedule the bicycle for `godot-complex` (G-488).
## Polish (G-450 to G-459, agent/godot-polish), 25 Nov 2026

### G-450: The condition of a road is felt: slower, bumpier, less grip, splashes
`RoadStyle.feel(condition)` (G-315, was data only) now drives the vehicle. `RoadSurface`
(`src/game_world/infra/road_surface.gd`, node-free, next to `RoadHeights` and `RoadBumps`) answers "what is under this
world point": the nearest segment of the street layout's grid within the carriageway and 0.4 m, its way's condition
(`RoadStyle.condition`, cached per road), and the puddle rectangles of that chunk. Chunks tell it what they drew: the
chunk builder calls `note_chunk(cell, rural, marks)` on its worker thread (the open-country flag changes how arterials
are judged, the puddles are the plan's own `RoadDetail.Mark`s), so the main thread only reads and never plans or builds;
a tile whose layout is not built yet is plain tar (`has_tile`, never blocks). `Driving` asks it every 0.1 s for the
driven vehicle (`ground_source`, set by `PlayWiring` from `CityWorld.surface`), `Vehicle.apply_road` scales the numbers
by the kind (`ROAD_SENSITIVITY`: bike and auto 1.0, car 0.6, saloon 0.55, race 0.7, ambulance 0.4, SUV 0.35, bus 0.3)
and `RaycastVehicle.set_ground(GroundFeel)` eases them in over about a second. What it changes: the engine's top speed
(`spec.max_speed * top_speed`; faster than that and the surface drags at 3 m/s²: a crash is 1.6 m/s in one step),
both tyre limits (`grip`) and a smooth vertical wobble along the distance rolled (`bump`, amplitude times
`BUMP_GAIN`, scaled by speed). The speed readout is the real speed and a rough road is never a crash (the planar
velocity is untouched, tested: no step changes speed by `Vehicle.IMPACT`). Puddles: 0.92 of the speed and 0.9 of the grip
on top of the road's, and `Driving.splashed` (a puddle entered above 2.5 m/s) throws pale droplets from the glass pool
of `CrashEffects` (`splash`). Measured in the yard (same bike, same controls, 6 s flat out): a good road leaves the body level (under 0.1 mm
of height wander), a damaged one wanders 2.3 cm and tops out at 21.3 against 25.0 m/s, mud wanders 4.2 cm at 16.3 m/s
(65 %); a hatchback in mud keeps 79 % of its speed (the bike 65 %) and wanders 6 cm. Not done: wheels do not take the puddle one by
one (the vehicle's centre decides), no sound for the splash, and the bump is a smooth wobble, not holes at the holes.

### G-451: Motion blur has a Settings row, High only
`QualitySettings.motion_blur` is the player's choice (default off, saved with the preset in the same section, key
`motion_blur`); `motion_blur_available()` is the preset's table key (High only) and `motion_blur_active()` both.
`PerfWiring` adds a `MotionBlur` node to Main only while it is active, frees it (and its layer) the moment it is not,
and calls `update(speed, dt)` once a frame with the driven vehicle's speed. The row ("Motion blur: Off") is in the pause
menu and the title's Settings and is hidden on Low and Medium. Tests: off by default means no node and no layer in
Main, High and chosen means one, Medium frees it although chosen.

### G-452: Hero landmark materials follow the Low lighting like the shared ones
`CityMaterials.set_flat` only knew the shared materials; each hero landmark builds its own atlas material on a worker
(`LandmarkModels.atlas_material`, G-390), so Low (`vertex_lighting`) left them lit per pixel. `CityMaterials.add_hero`
registers them (`CityWorld.setup` hands over every `Built.material` after the fixed nodes join the tree) and they take
the lighting mode in force when they arrive and each change after.

### G-453: The city jobs, the life places and the stories are spread over the districts
Owner's phone report (G-280 left it open): 10 of the 13 city jobs, the five life places and the three stories were
still in the Anna Nagar test box, so a job offered from the board started a few streets from the last one.
`tools/rules/respace_stages.gd -- jobs` moves them like the stages (its core is now `_cluster`: first point to the
nearest main road of the chosen district, the others at their original distances, bearing searched in 15 degree
steps, slid until the marker, its kerb and the parked vehicle are outside buildings) but each job is a cluster of its
own, 0.5 to 3 km across, in a district of its own, and raised roads and anything named flyover, bridge or subway are
skipped (nobody is dropped on a flyover). The two bus jobs keep their stops on one main road (`_line`: the stops of a
bus cannot be on streets that only look near each other; a first try that snapped each stop separately made a
route 3.3 times as long by road). Output `tools/rules/job_sites.json`; `tools/rules/apply_job_sites.py` folds it into
`content.json`: new stops and kerbs (hints dropped, `FareSpots` reproduces them), labels that no longer name Anna
Nagar streets (the street the stop stands on, where the map names it, and its district), `startRadius` 300 m (the clock
waits until the vehicle is at the start, as for the three far jobs), a vehicle parked behind each first stop
(`ambulance-adyar`, `bus-guindy`, ...), and the clock scaled by how much longer the new road run is than the old one
(the bake measures both by road, shortest drive over the layout; never shortened). Nine jobs moved to Adyar,
Choolaimedu, Ayanavaram, Guindy, Mahalinga Puram (Nungambakkam), Mylapore, Purasawalkam, Teynampet and Koyambedu
(the first stop's nearest district is what the test reads); `share-auto` stays on 2nd Avenue (its route is a recorded
Anna Nagar road line) and the three jobs that were already far stay. Life places: hospital (Kellys), gym (West
Mambalam), mall (Velachery) and cinema (Saligramam) moved with what the stories need beside them (the juice shop 120 m
from the gym, Ravi 160 m from the cinema); home stays (the game starts there). Place points are on the pavement (the
kerb spot), vehicle reaches on the road. Paati's way home from the hospital is 734 s (was 139 s for 300 m). New test
`test_job_spread.gd`: jobs start in at least 8 districts (all different but share-auto), no gap between two stops of
a job is over 3 km, everything is on loaded streets outside buildings, every moved job has its vehicle parked at the
start, places are in four districts more than 2 km from home, the stories follow their places. `test_stage_spread.gd`
and `test_content_on_map.gd` stay (one count in the latter changed: the kerb hints, below).
Weak: the road clock is by shortest drive, not by the traffic and the signals; `share-auto` and home are still
Anna Nagar; a job offered from the board far away means a drive to its start (the clock waits for it); the labels use
the street the snap found, some of which have no name in the data ("Bus stop 2 of 4" alone).

### G-454: The cab has a vigilance (dead man's) handle
The Three.js notes say the real cab has a vigilance device; the owner's prototype has none. `CabDrive` gets one
that is **off unless the game turns it on** (`vigilance_on`; `Railway.take_cab` does), so the prototype's scoring and
the old tests are untouched and the handle adds **no points**: `set_handle(held)` each step; released for more than
`VIGILANCE_LIMIT` (8 s) while moving faster than 1 m/s it sounds the warning (`vigilance_warning`, a toast, the door chime
at pitch 1.6 every 0.7 s); not held again within `WARNING_GRACE` (3 s) the emergency brake comes on
(`vigilance_tripped`, lever forced to EMG) and stays on until the train stands, then the lever is the driver's again.
Standing or creeping needs no handle; taking hold again in time silences the warning and starts the count over.
The HUD has a HOLD button in the glass style (`RailHud.handle`, a `HoldButton`, so any finger holds it while another
works the lever; 48 px tall, with HORN and EMG at the bottom right) that counts down in the last five seconds ("HOLD 3"),
shows "HOLD!" while the warning sounds and "BRAKING" while tripped. `Railway` reads `hud.handle_held()` every step
(polling, so a HUD that hides while held cannot leave it stuck). The times are estimates. The cab starts with the handle
not held: the first toast says to keep HOLD pressed while moving. Not done: no keyboard or pad key for the handle, no
separate alarm sound, no vigilance on the passengers' ride (the timetable's trains).

### G-455: The map credit steps aside for the pause menu
On a 2460 x 1080 screen (938 x 412 UI units) the pause panel, as wide as its longest row (the perf summary, the graphics
row), reached the "(c) OpenStreetMap contributors" plate at the bottom right (owner's screenshot). The credit is the
data's licence, so it is moved, not dropped: `PauseMenu` carries its own credit line inside its panel (fed with the
data's attribution by `Main`), and the HUD's plate hides while the menu is open (`PauseMenu.opened` and `closed`,
`DebugHud.set_credit_shown`). Test: `test_ui_layout.gd` builds the pause menu with the real rows plus a long one at
the five UI sizes (938 x 412 among them), `test_perf_wiring.gd` checks it in the booted game. The probe before the fix:
at 938 x 412 the panel spanned x 200..737 and the credit x 721..926 at y 379..400. The same plate also sat over HORN and
EMG in the cab: the rail HUD's bottom-right column now stands 30 units higher (`RailHud.CREDIT_CLEAR`) and the passenger
and cab actions share a row so the speed dial keeps its room (`test_rail_hud_layout.gd`).

### G-456: What every run leaked at exit: found, and the cheap ones fixed
Every Godot run ended with "146 ObjectDB instances were leaked at exit", Main-booting tests with "2 resources still in
use at exit" and a couple of mesh RIDs. Found with `godot --headless --verbose` on small tests and by taking the
autoloads out one at a time (an empty script in the project: 146; with the `Sound` autoload removed: none):
- **146 = the sound manifest's files.** `SoundLibrary.request_all` starts a threaded load of every file; whatever nothing
  ever asked for stays in the loader to the end of the process. `SoundLibrary.drain` takes the pending loads
  (`_pending`, separate from `_requested`) and `Sound._exit_tree` calls it **only in a headless run** (tests, tools, CI):
  on a phone the process just ends and nothing waits. A tiny script that used to leak 146 now leaks nothing.
- **"2 resources still in use" (`quality_settings.gd`, `railway_wiring.gd`)** was a reference cycle:
  `RailwayWiring.wire` connected a lambda that captured the shared `QualitySettings` to that settings object's own
  `changed` signal, so neither could be freed. It is now `Railway.apply_shared_quality`, a method of the (freed) railway.
- **Node3D leaks:** `PlayerRiderLink` makes its ride anchor in a field initialiser and adds it to the tree on the first
  ride; a link that never rode (every test, and a game where the player never got in) left it behind when freed.
  `NOTIFICATION_PREDELETE` frees it when it has no parent.
A Main-booting test went from 231 leaked objects, 2 resources and 2 RIDs to 82 objects and 2 RIDs.
**Not found:** the remaining ~82 `RefCounted` instances (their class is not printed) and 1 to 4 `DummyMesh` RIDs after
the game boots (68 to 210 in the other Main-booting tests); they are not the statics (clearing every `static var` cache
changed nothing) and not the sound loads; my guess, not checked, is builds still in flight on worker threads when the process
ends (chunks, layouts, models). Phones are not affected (the OS ends the process); CI only prints the warning.
## G-210: Transit data is one regional addition, versioned on its own
`world/transit/transit.json` + `routes.bin` ("COWT", format 2, transit version 1) and
`world/TRANSIT.md`, written by `tools/geo` `cli transit` from the OSM extract **and the built
world** (`roads.bin`, `infra.bin`), never touching a 2.x file or `world.json` (the osmdetail
branch adds minor 2.2 there; transit carries its own version so the two merge without a
conflict). One file for the region, not per tile: 0.32 MB for 77 relations, read once on a
worker; the AI asks by position through a 100 m grid. Split per tile when it grows past a few MB.
Format in `docs/transit.md` §1.

## G-211: Routes are snapped to the game's own drive graph, mapped ways first
A route's path is a run of `roads.bin` points (so of `RoadGraph` nodes), found leg by leg between
consecutive stops by A* over the drivable graph (no footways or service roads; one-way respected)
with mapped way members at 1 per metre and other roads at 2.5; the stops' edges are chosen
together (Viterbi over 3 candidates each: distance, on the mapped ways, on the left, pointing the
route's way). Legs over max(3 × straight, straight + 900 m) are dropped (the longest run of 3+
stops kept: "broken"). Stop members out of order are put in order along the chained ways; routes
mapped with ways but no stops get the mapped stops within 22 m on their left ("inferred").
Status clean / fallback / broken / unusable is reported per route in `TRANSIT.md`.

## G-212: Timetables are estimated headways, deterministic
No published timetable: buses every 15 min (25 for S-/M- small buses, 20 for routes over 25 km,
or OSM `interval`), 05:00–23:00, 16 km/h average; suburban trains 15 min (Beach–Tambaram 8, as
`rail.json`), MRTS 15, Metro 8, 2.5 min per station; offsets from a stable hash. `TransitTimetable`
gives minutes to the next bus at any point of a route. The AI buses are not slaved to it: when the
player waits at a stop the soonest route's bus is sent (G-214).

## G-213: First set: routes on the major roads, by stop count
A usable route is in the first set when its path uses a road named Anna Salai / Mount Road, GST
Road, OMR / Rajiv Gandhi Salai, ECR or Poonamallee High Road (names and refs in `roads.bin`),
passes within 350 m of Kathipara, or crosses a bridge within 50 m of the Adyar or the Cooum
(`infra.bin` waterway names); the 40 with most stops.

## G-214: Route buses are traffic agents with a route hook
`AgentRoutes` (`src/ai`, a no-op base) is asked by `AgentSystem` where a route changes behaviour:
placing, the next stretch, a stop's room, keeping to the kerb, staying out. `RouteBuses`
(`src/transit`) implements it for bus agents: they keep the lane, signal and junction logic and
the ground gating (placed only on loaded ground, out of sight; re-placed when the next stretch is
not loaded), dwell 9–15 s with doors open, and are recycled at the end. How many are out follows
the crowd rules (the pool's share by place and hour, applied to the bus agents; at least one near a
route). Views: bus views keep their near model's door nodes (not merged) and show a `RouteSign`
(route number, Tamil and English destination; no operator). `RoadGraph.height_on` now reads the
roads' own height samples on raised roads (G-151), so all traffic rides flyover decks.

## G-215: Bus fare reuses the missions' distance fare
`TransitFare.ticket(m) = clamp(round(ShareShift.share_fare(m) × 0.5), 5, 30)` rupees, bought on
boarding to the end of the route (as a conductor sells it); paid from the missions' purse. An
estimate, not MTC's stage fares.

## G-216: The passenger ride is `BusRide` plus a thin view layer
`BusRide` (pure) boards (refused on a crash, while wanted, without the fare), announces the next
stop in Tamil and English, and alights at a stop or the terminus. `TransitLayer` (app) does the
rest: BOARD/ALIGHT through `ActionContext`, the player put in the bus with
`PlayerController.enter_vehicle` at a standing spot behind the bus's middle (so the AI never sees
the player as an obstacle in front of the bus), an interior `Camera3D`, four seated adult walkers
(`sit`), FAST TRAVEL by a fade, moving the streaming focus to the next stop and
`RouteBuses.jump_to_stop` once its ground is loaded. Commands to the AI only between steps.

## G-217: Stations are places; trains are an interface with a stub
`StationPlace` (entry area, OSM platforms and entrances, lines) and `TrainService` (departures from
the timetable work; `has_trains` false, `train_at` null, `board` refused). Phase 6 extends
`TrainService`; plan in `docs/transit.md` §4.
**Since the merge with the railway (G-320…G-334):** the railway came as its own module
(`src/rail`, `Railway`, its HUD) rather than as a `TrainService` subclass, so with a railway wired
`Main` sets `TransitLayer.stations_by_railway` (this layer's station hint, with the stub's "no trains
yet", stays off; the railway's station panel on the platforms is the one shown) and
`TransitLayer.railway_busy` (no bus hint and no BOARD while the player is on a train, walking aboard
or in the cab). `TransitNetwork`'s inner line class is `TrainLine` (the railway's global `RailLine`
took the name). Tested in `test_transit_ride.gd`.

## G-218: The bus job keeps its baked rules and moves onto mapped stops
`BusJobRoutes.adapt` moves each baked bus-job stop to the OSM stop within 45 m (its kerb with it),
named in the report with the route serving them in order; `from_route` makes a job from five stops
of a real first-set route (added at load next to the baked ones). `content.json` and its tests
are unchanged (synced from the Three.js game).

## G-219: Tamil text through one fallback font; the hint stays off the thumbs
Any OSM name can be Tamil, so the cut station/sign fonts are not enough: the whole Tamil block of
Noto Sans Tamil SemiBold (15 KB, `assets/transit/`) is the fallback of the default font for the
hint and the bus signs (`TransitFonts`). The hint sits top centre between the mission column and
the JOBS button (at least 240 px there, else top left), FAST TRAVEL 160 × 48 px; nothing in the
bottom thumb zones. Tamil written by us is marked "needs native review".

## G-520: Getting on a bus is walked, from the bus's own manifest
(Numbered G-220 on its branch; renumbered at the merge, where the fusion decisions already held G-220.)
Owner's request (25 Nov): BOARD no longer puts the player straight inside. `BusBoarding` (pure,
`src/transit`) plans it in the bus's frame from `VehicleType` (the manifest): walk to the kerb-side
front door (`entry.point`) at 1.25 m/s, up the step onto the floor (`entry.aisle`, 0.7 s), down
the aisle to the conductor (`seat_conductor` in the manifest, moved to the drawn ground like the
seats, G-267) who sells the ticket (1.4 s, the ticket toast), then to a free passenger seat
behind them (`VehicleType.seats`, nearest the conductor, aisle side first) and sit down with the
passenger `SeatPose` (0.8 s), or stand behind the conductor when the bus is full (08:00–10:30 and
17:30–20:30, an estimate). Getting off reverses it: stand up, aisle, step down, onto the pavement
by the stop's pole. The player's anchor follows the plan; the walk clip plays at the walking pace;
the interior camera takes over once inside. The bus holds its doors until the player is on board
(and while they get off). The driver is CityLife's seated driver (G-265); the conductor and four
seated passengers are cast adults with the passenger seat pose (G-266). The fare is still paid on
BOARD (refusals are checked there); the toast comes from the conductor.

## Touch in menus, GET OUT, the overlay's default (G-490 to G-494, branch `agent/godot-fixui`, 25 Nov 2026)

### G-490: TouchScroll replays a tap in the viewport's own coordinates
Root cause of the owner's report "no button in the pause menu responds to touch" (POCO M6 Pro, every
scrolling menu: pause, title SETTINGS, the controls rows, the Jobs list). `TouchScroll` (G-350) holds
a press back and, on a release under the 10 px slop, replays a left click at that spot with
`Viewport.push_input`. The spot came from the canvas transform, which is already in the viewport's
UI units, but the click was pushed as window coordinates, so the viewport mapped it through the
stretch transform a second time. On the phone (canvas_items stretch, 2460x1080 window over a
938x412 UI, scale 2.62) every tap landed at 1/2.62 of the spot, on the dim behind the panel. The
G-350 tests pushed events into unscaled SubViewports, where the two coordinate systems are the same,
so they passed. Fix: `push_input(event, true)` (in local coordinates); the replay guard is shared by
every list. Regression: `test_menu_touch.gd` taps through `Input.parse_input_event` (window pixels,
the engine's own mouse-from-touch emulation, the window's stretch) in the real game at a 915x412
window, a 2460x1080 window with the project's stretch (938x412 UI) and a 2460x1080 UI: every title,
title SETTINGS, pause, map and Jobs-list button, with a few pixels of roll, presses once and only
itself; a drag scrolls and presses nothing. With the old line it fails 25 rows at the phone setup.
A list that fits does not intercept, which is why the buttons outside lists (PAUSE, JOBS, the
title rows on a phone) kept working.

### G-491: A release build starts with the performance overlay off
The overlay showed on the owner's phone because an earlier build had saved it on (`chennai-debug-v1`),
and the pause row that turns it off was one of the rows G-490 made untappable. In an exported release
build (`DebugSettings.release_build`, `not OS.is_debug_build()`) the saved "on" is not restored and
the perf overlay's three-finger tap is ignored (two thumbs and a finger on the view while driving are
three fingers); the menu row and five taps on the top-left corner show it for the session. Debug
runs (editor, tests, desktop) keep remembering it, so `test_hud_glass`'s saving check still holds.
`test_overlay_release.gd` boots the real game as the APK would over a save that says "on".

### G-492: One pointer counts once; covers above a list own their drags
On a phone one finger is a touch and an emulated click (and with `emulate_touch_from_mouse` one
mouse is both too). The full map panned twice the finger's distance and the minimap opened the map
twice: both now ignore `InputEvent.DEVICE_ID_EMULATION` events. `TouchScroll` takes presses in
`_input`, which runs by tree order, not by what is drawn on top: the pause list under the full map
took the map's drags. Controls drawn over lists join `TouchScroll.COVER_GROUP` (the full map's view);
a press on a visible cover is not a list gesture.

### G-493: The overlay's text wraps inside the screen
The hitch breakdown line was 2,600 px wide at the 915x412 base and ran off both sides. The numbers
now wrap at the room inside the safe area (at most 760 px) and show as many whole lines as fit below
the SWITCHES button (`PerfOverlay._fit_text`, on every resize).

### G-494: GET OUT, a labelled pill, and stopping for the player
The owner found no way out of a car or bike: the exit was a round X icon. It is now a "GET OUT" glass
pill (104 x 48 hit area, 96 x 40 drawn, accent outline of the context action) in the top-right row
beside PAUSE, shown whenever the player drives or rides (a parked vehicle or one taken over). It stays
top-right in the left-handed layout (mirrored, it sat on the mission column); `PauseMenu.PAUSE_RIGHT`
and `MissionHud.EXIT_ROOM` follow its width. Pressed while moving faster than `Driving.EXIT_SPEED`,
`DrivingWiring.get_out` holds BRAKE for the player (letting go first if BRAKE is reversing) and gets
out once slow enough; GAS, a crash or leaving the seat cancels it. The words come from `UiStrings`
(`src/ui/ui_strings/`), a single table for the HUD words added since the Tamil work began: English
now, the Tamil column empty until reviewed; the i18n branch converts it (`text()` to `tr()`).
## Rail extras: rail on the maps, the Metro, trains past the old edge (G-460 to G-468, agent/godot-rail2), 25 Nov 2026

### G-460: The railway is built from the regional extract
`tools/rail/extract_rail.py` (pyosmium, run where `data/raw/world.osm.pbf` exists) writes the railway
part of the world's OSM extract as a small Overpass-style file, committed: `data/rail/regional-rail.osm.json.gz`
(258 KB; route relations `train|subway|light_rail` not under construction, every rail/subway way and
the ways the relations list, their nodes, stations and halts, level crossings; station areas with no
node become a node at the ring's mean point with the negative way id; tags cut to what the builder
reads). `build_rail.py` builds `world/rail/rail.json` from it over the world's box (`world/world.json`
bounds minus 200 m). `--threejs` still rebuilds the Three.js file from the Three.js extract value for
value. Regional relations list their ways out of order, with ways missing beyond the edge and often
both tracks: the line is the shortest path through the graph of the relation's ways between the two
stops of its first stretch in the world farthest apart along the track (a pair counts only where
the track is at most 2.5 times their straight distance; crossover edges of 400 m cost let a path
change track, eased over 40 m), extended at both ends to the vertex farthest from the other end,
never back over itself. Each end in the world is a terminus: the nearest station within 400 m is
added as a stop if needed and the track past the platform is cut 60 m beyond it. Suburban lines call
at every mapped station within 40 m of their track (Chennai's EMUs stop at all stations).

### G-461: Trains past the old map edge, with return services and keep-left
The Beach line now runs Chennai Beach - Tambaram (both termini, 18 stops), the MRTS Beach - St.
Thomas Mount (20), Central - beyond Sevvapet Road (to Arakkonam), Beach - beyond Arambakkam (to
Sullurpeta, through Ennore, Ponneri, Gummidipoondi), Perungalattur - Chengalpattu Junction, the
expresses to the world's edge. OSM maps the Chengalpattu, Arakkonam and Sullurpeta services one way;
their return services are estimated: the same relation backwards, calling at the forward line's
stations. A line running head-on on the same centre line as an earlier line (the return services,
and OSM relations that list one track for both directions) moves onto the drawn track 3.4 to 7.5 m to
its left (Indian double lines run on the left); where none is mapped (the north line is one way in
OSM) it runs 4.8 m to the left on an estimated second track, which is added to the drawn tracks
(`"estimated": true`; 113 runs). "Shared track" for the timetable's conflict check is now within 2 m,
running along it (|cos| of the heading difference at least 0.9) and at its height (3 m): Metro
viaducts over suburban lines and junction crossings are not shared track; offsets are searched at
4 s steps (as the test checks). Headways of the Central, Chengalpattu, Arakkonam and Sullurpeta lines
are the transit data's 15 minutes. Changed expectations (the Three.js lines no longer stop at the old
box) are marked CHANGED in `test_build_rail.py`, `test_rail_file.gd` and `test_railway.gd`: inside the
old box the lines retrace the Three.js lines within 2.5 m with the same stops, spacing, headway and
offset, and every old track is still drawn within 2 m.
Run time: the game asks by place. `RailNetwork.lines_near` / `crossings_near` (500 m cells),
`RailLine.trains_near` (a train's position without allocating a state, `RunProfile.s_at`,
`RailPath.point_at`), `RailPath.project_near` on a 100 m segment grid for long lines, platform
centres cached in `StationView`, track boxes in `StationLayout.platforms`; level crossings (409 in the
world) are worked out and built only within 700 m of the player (at most two new boom views per
check, freed beyond 900 m).

### G-462: Chennai Metro Blue and Green lines
From OSM `route=subway` (relations 7845610, 8037595, 7845612, 8037605; ODbL, credit as for the rest):
Airport - Wimco Nagar Depot (26 stops) and St. Thomas Mount - Central Metro (17), both ways. Heights
from the ways' tags (estimated): viaduct rail top 12 m, tunnel -16 m, ramps 1 in 30, platforms level
(on the viaduct if any of the platform is, else in the tunnel, else on the ground); where a viaduct
meets a tunnel the profile is walked until no step is steeper than the grade. Behaviour: Metro trains
(`metro`, four cars, 1.0/1.0 m/s², 80 km/h, 20 s at a station), a flat ₹20 ticket (estimated; the
real fare is by distance), BOARD THE METRO, no cab (automatic train operation). Tunnels are in the
timetable but nothing below the ground is drawn: tunnel track, cars in a tunnel and platforms of
stations in a tunnel are left out; a ride ends at the last station before a tunnel ("The line goes
underground here") and boarding where the next run goes underground is refused. Station names OSM
gives in Tamil only have their English names added (`METRO_NAMES`, marked + in `RAIL.md`).

### G-463: Line colours by kind
Suburban amber, MRTS violet, express red, Metro Blue blue, Metro Green green: plain colours, the Metro
ones by the lines' public names; no operator mark. Each line carries `metroLine` ("blue"/"green").

### G-464: The Metro set, an original model
`tools/blender/vehicles/trains.py` gains `metro_cab` and `metro_car` (standard gauge 1,435 mm, 2.9 m
wide, 21.0-21.6 m, four 1.4 m doors a side, floor 1.08 m, roof units): stainless with a dark window
band and an invented teal waist line, yellow cab front band; no logo, lettering or real livery.
3,134 / 528 / 40 triangles (cab, LOD 0/1/2), 2,534 / 432 / 40 (car). Rake `metro`: cab, car, car,
cab reversed (real Chennai Metro sets are four cars).

### G-465: Rail lines on the minimap and the full map, toggled by the legend
`MapRailFeed` (app) turns the network into `MapRail` (ui) once, on a worker thread: per kind one
`draw_multiline` (tunnels apart, fainter), each track once (a line that retraces a drawn one within
40 m is skipped: return services, expresses on suburban track), a named dot per station called at,
filed by 1 km cell. The minimap takes the part within 600 m when it moves out of cover (cell lookup,
no full scan), draws the lines and dots and names the nearest three stations on the plate; the full
map draws everything and writes station names from the 2.6 km zoom in. The full map's legend lists
the kinds with their colours above RAIL ON / RAIL OFF, which toggles the rail on both maps
(`MapSettings.rail_shown`, saved). Low preset: the colours stay (one `draw_multiline` per kind; the shots here
run Low on llvmpipe and showed the old one-colour Low as the grey lines the owner reported), no dark
casing, no tunnel strokes, no station names on the minimap.

### G-466: The full map covers the whole city and labels it, decluttered by zoom
Owner (phone screenshots): the full map stopped at a box round the player and named little.
`MapCityFeed` reads every tile's main roads (points 40 m apart, 90 m on Low; uncached reads,
`RegionalWorldSource.read_tile_roads`) and every name the tile indexes hold into `MapCity`: suburbs,
neighbourhoods and localities, main road names every 1.8 km, hospitals and police stations as the
generic words "Hospital" and "Police" with a cross or shield (TD-18: no business's own name), bus
stands, named bus stops; and the world's edge, its land drawn a shade lighter. It is built once a game
on a worker thread (3.1 s on this 4-core container for 66,867 road segments and 3,593 labels; started
20 game seconds into play, or when the map is opened). Labels are written in priority order (suburb,
station, primary road, neighbourhood, bus stand, hospital, police, other road, bus stop), each kind
from its zoom on (suburbs always; bus stops only at the closest), none over another or over the map's
buttons and panels. Two wider zoom steps (12 and 26 km from centre to top) show the whole city; a pan
that leaves the streets read so far reads the streets round the new centre on a worker. Found on the
way: `MapRoadFeed.wide_task` filled a copy of its near set (packed arrays are values), so the full
map never had side streets; fixed.

### G-467: Measured main-thread cost of the regional railway
See handoff (Rail extras): `Railway` per frame at Egmore before (base) 0.40 ms, after 1.0 ms with
the first regional network and all lines' trains computed each frame; with `lines_near` and
`trains_near` the drawing part fell about 5.6 times. Numbers per run in the handoff.

### G-468: Player-visible words in one place until the i18n system is merged
Every word this work added or touched (boarding refusals, BOARD THE METRO, the Metro ticket, the ride
ending underground, the map legend and toggle, the map's generic labels) is a constant in
`src/rail/rail_text.gd` (`RailText`), English only; station and area names come from the data. When
agent/godot-lang is merged each becomes a `Tr` key in `assets/i18n/en.csv` and `ta.csv`.

## Street-level imagery reference (G-510 to G-513, branch `agent/godot-streetref`, 25 Nov 2026)
Details in `docs/street-imagery.md`.

### G-510: Imagery is used for observation only; shipped facades stay original generated content
Mapillary and KartaView imagery is CC BY-SA 4.0 (provider terms); textures cut from it would be ShareAlike
adaptations. So a human reads facts (colours, floors, shop types, roofs, gates) from imagery into hand-reviewed
`assets/street_ref/observations/*.json`, each fact `observed` (source image ids) or `estimated` (general
knowledge), and the game generates original facades from those facts. No photograph, thumbnail or derived pixel is
stored or shipped. Google Street View is only ever looked at by a person: no code, no scraping, no derivatives.
Shipping derived textures is documented as an owner decision (not recommended).

### G-511: The discovery tool never claims coverage it did not measure
`tools/imagery` logs every searched tile as ok or failed; the report separates "searched, none found" from "not
searched", and with no successful search prints zero counts and says nothing is known. Tokens come from
`MAPILLARY_TOKEN` / `KARTAVIEW_TOKEN` only (header, never URL), the tool stops with instructions when absent.
Reality check: egress to both providers is blocked in the build sandbox (proxy 403), so nothing was fetched.

### G-512: Seven facade categories as data, all estimated until observed
`assets/street_ref/facade_categories.json` holds the ranges for the seven categories; a validator requires every
field to be `observed` (with manifest-listed sources) or `estimated` (basis general knowledge). Not read by the
game yet; the planned hook is `BuildingMeshes` through the existing kinds and `AreaPalettes`.

### G-513: A source manifest is checked in CI-able form
`assets/street_ref/manifest.json` (+ schema, `python -m street_imagery check`) lists every referenced image id with
provider, capture date, licence, attribution; Google rows, links to image files and image files in the folder
are rejected.

## Homes (agent/godot-homes), 24 Nov 2026

### G-230: Homes are data, ported from the reviewed prototype
Four home types (flat 6x5, beach cottage 7x5, terrace house 8x6, old house with a thinnai 9x6
cells) and 47 generic props in seven categories (Living, Bedroom, Kitchen, Dining, Lighting, Pooja
and decor, Utility and outdoor) live in `data/homes/homes.json` and `props.json`, converted from the
prototype's JS builders by running them (every box, cylinder, sphere and torus recorded, not
retyped). The prototype's three-digit colours (`0x888` is `#000888` in JS, a dark blue; meant grey)
were read as the grey they were meant to be. English and Tamil names are the prototype's; every
Tamil line needs native review (`docs/homes.md`). The pure logic is `src/homes/`, node-free.

### G-231: One price file, one scale
`data/homes/prices.json` has every price on the prototype's scale and one `scale` (0.05) the game
multiplies by, rounded to ₹5, minimum ₹5, refund 0.5. Stage and job pay is ₹50 to ₹1,200 (about
₹58,000 in all), so ₹60,000+ homes were out of reach: flat ₹3,000, cottage 4,500, terrace 6,000,
old house 9,000, extensions ₹1,000 and ₹2,000, a sofa ₹225, the whole catalogue under ₹10,000.
Tests pin these and the bounds (a home within reach, nothing free).

### G-232: Furnishing rules
The prototype's rules in `HomeEditor` (grid placement, overlap and bounds, quarter-turn rotation,
refund half rounded down, extension 20,000 x n up to two at the prototype scale, wall pieces on
the nearer of two walls, ceiling pieces one cell) with two deliberate changes: a wall piece takes
`w` slots of its wall (so a 2 m tube light no longer overlaps the next piece), and floor pieces never
cover the two doorway cells (the prototype let the way in be walled off). Actions return a `HomeResult` whose `delta` the caller applies; the editor never
touches the wallet. Walking inside is a breadth-first search over free cells, straightened.

### G-233: Homes for sale are real OSM buildings with a door
`data/homes/listings.json`: 11 OSM way ids, 2 to 3 per area (Anna Nagar flats, Besant Nagar
cottages, Velachery terrace houses, Mylapore old houses), picked with `tests/tools/home_picker.gd`
(residential, 70 to 600 m2, at most 12 corners, a road within 28 m). The areas data
(`agent/godot-areas`) was not merged, so the list is its own; centres follow that data. At load, on
a worker, `HomeSite.resolve` reads each building's chunk and finds the footprint edge whose middle is
nearest a road with the road on its outside: the door is its middle, the standing spot 1.3 m out,
or `FareSpots.kerb_spot` when that falls on a carriageway; `RoadHeights` keeps homes on flyovers
out. A listing whose building is not in the data is skipped with a warning. The board (a free-standing
sign, two posts, `Label3D` in Barlow Condensed with the Tamil face behind it) and the door are
made when the player is within 190 m and the street is loaded, and hidden beyond 240 m; the
building is not touched. The trigger is the standing spot's reach of 3.2 m, tested by distance,
not an `Area3D` (no physics cost, nothing to stream). BUY and ENTER are a source on the walking
controls' `ActionContext`; `ActionCandidate.enabled` (new, default true) dims the button while
BUY is out of reach and the press explains why.

### G-234: Save section and rules of the house
Own versioned section `chennai-homes-v1` in the one save file, written through the missions'
session so one write saves both; no section is a new game, damaged data a new game, a newer
`version` read-only and written back untouched, homes of unknown types kept, unknown props dropped.
Peace zone (`HomeRules`): no combat, weapons or wanted level inside, a safe save point; ENTER is
refused on a vehicle and with police stars (`HomesLayer.wanted_stars`, a Callable for the combat
runtime; no live wanted level exists yet). No people inside, so no children anywhere they could be
hurt; pooja items are a shelf, a brass lamp and a flame, never a deity image.

### G-235: Inside means the street is put away, not paused
Entering fades out, then the city's `process_mode` becomes disabled (no traffic, AI, streaming or
scripts), the physics server is stopped and the city hidden; the interior scene is instanced under
`HomesLayer`, the player's own `HumanFigure` is reparented into it, its camera is made current
(with its own `Environment`, which beats the city's `WorldEnvironment`). The scene tree is NOT paused:
`GameLoop`'s clock keeps ticking (the room follows dusk) and `Sound` keeps running, set to the
enclosed bed. Leaving reverses it and frees the room. Main gains a `home` state (`set_home`) that
hides the street HUD and controls; Back leaves. A state machine across suspension did not need
`godot-complex`: the parts are one flag each. SLEEP reuses the life rules' sleep of the family home
(`MissionSession.do_place("home", "sleep")`: until 07:00, health, saved).

### G-236: Furniture is two draw calls
Each prop is boxes, cylinders, spheres, cones and a torus (`PropMesh`, flat-shaded vertex
colours); a room's pieces are merged into one solid mesh and one glow mesh (`FurnitureMesh`),
rebuilt in a moment on every change, so furniture costs two draw calls however much there is.
The glow mesh switches to unshaded at night; the room has one omni light and the sun, no other
lights. Selection is by grid cell, not by ray-casting meshes.

### G-237: Furnish editor layout
Category column and piece list on the right (name and price, then Tamil), tools along the bottom
left, DONE top left, the room pushed left by the camera. Buttons are dark and nearly opaque (the
stock translucent ones vanished on a bright room), at least 48 tall at four screen shapes (test).
Two-line labels are two `Label`s so the Tamil face (wider than the English one) is set smaller.

### G-238: Not done on purpose
No orbiting camera (a fixed three-quarter view fitted to the room), no moving a piece (remove and
place again costs half), no second floor or stairs, no owned-home list or fast travel, ACTION on the
street says BUY/ENTER in English only (the shared button takes one label; the board is bilingual).
## Building fusion (agent/godot-fusion), 24 Nov 2026
Owner decision of 24 Nov 2026: use OpenStreetMap, Overture Maps buildings, Google Open Buildings
v3 and Microsoft Global ML Building Footprints, OSM primary. Details and numbers: `docs/fusion.md`,
`world/FUSION.md`, `world-format.md` §3.9.

### G-220: Download for the world box, cache outside the repository
The box comes from `world.json bounds` through the game projection, never constants. Overture:
DuckDB `httpfs` over HTTPS with a filter on the `bbox` struct (anonymous; the extensions are
installed from files fetched from `extensions.duckdb.org`, because the in-process download uses
plain HTTP). Google: the S2 level-6 cells covering the box, each streamed once and filtered.
Microsoft: the level-9 quadkeys covering the box from `dataset-links.csv`. Extracts live in
`$CHENNAI_FUSION_CACHE`; `data/MANIFEST.json buildings` records URL, release, bytes, sha256, rows,
date and licence of each, and of every upstream file streamed.

### G-221: Format 2.3 is one more file per tile, not a new chunk record
`fusion.bin` holds the added buildings (compact: a box when within 10 cm of one, 7 bytes of
geometry; a varint row into the source extract) and height fixes for estimated OSM buildings.
Every 2.0/2.1 file stays byte for byte the same, as with `infra.bin`. Added ids start at
`0xC0000000` (the first design's `0x40000000` collides with today's OSM way ids). Squares that
hold only added buildings are listed in `world.json fusion.cells` so the streamer finds them. The
game appends the added buildings to the decoded chunk (`WorldSource.apply_fusion`) right after
`read_chunk`, so they go through the same building path, meshes and colliders; `read_chunk`
itself still returns exactly what `chunks.bin` holds (its tests compare with the Python reader).

### G-222: OSM wins; overlap cuts measured, not guessed
An external footprint is added only when less than 15 % of it lies on OSM buildings (the minimum
of the measured distribution, 10-20 %), and it is never added when it is the same building
(IoU >= 0.5 or 0.8 contained). Two external footprints are the same building at 30 % overlap of
the smaller (where the neighbours' tail meets the floor of the distribution). Sanity: >= 12 m²,
Google confidence >= 0.75 (also through Overture), centre not in water, on an apron, on a
carriageway, under a landmark, or outside the world. Kept between sources: a height first, then
the higher confidence, then Overture, Google, Microsoft.

### G-223: Height priority and validation
OSM `height` > OSM levels > Overture height / floors > Microsoft height > estimate by kind
(added: under 50 m² one floor, a house 1-2, apartments 3-5, by a hash of the id). A dataset whose
heights disagree with OSM's (MAE > 3 m or |bias| > 2 m on >= 20 buildings) is refused. In this box
no dataset has an independent height; the only matches are Overture's copies of OSM tags (MAE
0.01 m on 8,662), so 17 OSM buildings get a height and every added building is estimated.

### G-224: Open Buildings 2.5D left for later
The 2.5D Temporal height raster needs an Earth Engine account, which the project does not have.
It is the next height source (sampled per footprint at build time, `heightFrom openbuildings`,
already in the table); listed as planned in the manifest.

### G-225: Google Open Buildings taken under the ODbL
Google offers v3 under CC BY 4.0 or ODbL. ODbL is chosen: Overture already redistributes the same
records under ODbL, and one share-alike licence for the whole derived database is simpler than
carrying CC BY attribution terms inside an ODbL database. Microsoft's CDLA Permissive 2.0 allows
the combination. The committed world is a Derived Database under the ODbL; it is offered with its
build scripts and manifest in this repository (`docs/fusion.md` §7).

### G-226: Credits are data, and a test checks them
`world.json fusion.credits` carries one line per dataset present; the About page lists them
(`TitleMenu.set_credits(..., others)`), and `world/ATTRIBUTION.md` and `assets/LICENSES.md` carry
them with dates. pytest and a GDScript test fail if a source's buildings are in the files without
its credit line.


## G-530: People stand on the ground as it is drawn (`GroundSurface`)
Physics keeps the city flat (`WorldBoundaryShape3D` at y = 0, G-55; only decks and platforms have
colliders) while `GroundMeshes` draws every layer a little above it: verges 3.5 cm, carriageways 6
to 10 cm by class and surface, footpath slabs 12 cm, kerbs 15 cm, bus platforms 18 cm, rail
platforms 90 cm, decks at their height plus the carriageway's. Walkers and crowd people were placed
by one rule of thumb (`RoadHeights.footpath_height_at`: 12 cm beside any main road, else 0) and
the realistic NPCs and the player's figure at the physics height. Measured against the meshes' own
triangles round the start (`tests/tools/ground_audit.gd`, 27 Nov): walkers off by 4.0 cm on
average (worst 9.8 cm sunk, 34 of 62 more than 3 cm off), crowd 5.0 cm, NPCs 8.3 cm, the player
7.4 cm, people floating where the slab is cut (junction approaches, bus stops, road ends, Low
quality without road detail) and sinking into carriageways and platforms: the owner's screenshots.

`GroundSurface` (game_engine/city) is the one answer: the chunk builders record the top face of
every kerb run, footpath slab, cover and platform slab they draw (`GroundMeshes.tops`,
`DetailMeshes.tops`, `Build.surface_tops`), `CityWorld.drawn_ground` keeps them for the shown
chunks in 16 m buckets, and the flat ribbons (carriageway, verge, footway, raised road) are
answered from the layout by the very rules `GroundMeshes.build` draws them with. `height_at(p,
near_y)` gives the highest surface a body at `near_y` stands on (a deck or the street under it,
as `RoadHeights`). Used by `CityLife` for walkers and crowd (cached per figure until it has moved
20 cm), by `ChennaiNpc` and `PlayerController` to lift the visible model from the physics ground
onto the drawn surface (at most 30 cm; higher things have colliders). After: walkers 0.2 to 0.3 cm
on average (worst 3.7 cm, on a verge and road edge), crowd, NPCs and the player 0.0 cm.
`tests/unit/test_ground_surface.gd` checks the answer against the ground mesh on a 3 m grid of the
streets round the start (one point in thousands off by more than 3.5 cm, which is paint);
`tests/scene/test_street_grounding.gd` checks everyone drawn in the running city. The cast's own
feet were measured too (`tests/tools/feet_audit.gd`): within 2.7 cm of the figure's origin in every
clip, so no per-clip planting is needed; the rest sole offset is no longer clamped at zero (three
workers' boots hovered 2.6 cm).

## G-531: Walkers choose a verge that exists, and get round what blocks them
A walker's side of the road was its habit (`variation`). On a dual carriageway the inner verge is
the other way's carriageway (walkers 2 to 4 m inside 5th Avenue, holding traffic), and on some
stretches a verge lies inside a building. Each walker now picks its side per stretch
(`AgentSystem._choose_side`: five points of the verge, not on another road's carriageway by the
walk graph's own edges, not solid by `CityLife`'s snapshot of the shown chunks' buildings, which
also finally feeds `AiPopulation.solid` for crowd spots); the next stretch is chosen among those
with a free verge; a spawn is refused on a blocked verge. On a flyover, bridge or ramp there is no
verge beside the deck: walkers keep inside the parapet (`AgentPresets.lane`). A walker stopped by
something in the way (a parked vehicle, a pole) side-steps on the spot after 2 s, holds the step
while abreast of it, and turns back after 9 s if still stuck: before, two walkers stood behind the
start's parked car for the whole five minutes, on the zebra.

## G-532: Parking spots slide out of junctions
The Three.js content's parking points were placed on another map; snapped to the nearest kerb,
the start's car stood across the zebra of the first junction and the auto in the next one.
`ParkingSpots.resolve` now moves a spot along its road out of any junction (another drivable
road's carriageway plus the vehicle's length, or a main junction's clearance) to the nearest
clear stretch within 40 m. The start car moved 35 m up the road, 10 m from the zebra.

## G-533: Traffic that does not jam itself
Found with `tests/tools/ai_audit.gd` (five game minutes of the pure AI at the real start):
- Everyone waited for everyone: a vehicle behind an obstacle would not pass while any vehicle
  faced it within 35 m, including one stopped behind its own obstacle. Only moving traffic (or a
  vehicle within 10 m) holds a pass back now, and never for longer than 6 s; a pass is refused
  while anyone stands in the corridor it would take, and never round a person (obstacles under
  0.55 m: walkers, the player) or a barrier wall (a closed level crossing's posts).
- A vehicle that had stopped nose-to-tail behind an obstacle could not move sideways: it now
  starts a pass while still approaching, aims closer and steers at full lock at a crawl, and if
  its nose is already against the obstacle it backs up 2 m (at most four times) and tries again.
- Vehicles entered a junction with no way out and stood across the zebra: a vehicle does not
  claim a junction unless there is room beyond it for its length (`_junction_gate` with the
  distance to whatever is ahead, which is looked for as far as the far side of the box), and a
  claim held by anyone at rest for more than 4 s, lights or not, no longer holds others.
- A walker standing on a zebra for good held the junction's traffic for good: only people moving
  or still for less than 6 s count as crossing (`crossing_positions`); standing people remain
  obstacles traffic stops for.
- Spawns keep clear of the obstacles of the last step (the player, parked vehicles), where the
  vehicle will stand, in its lane; the first placement is given them too.
Over five minutes at the start (`ai_audit`, 27 Nov), agent-seconds: stuck vehicles 45 → 0,
vehicles standing in a junction 1,599 → 11, on a zebra 775 → 2, walkers on a carriageway away
from crossings 436 → 3, walkers stuck 1,131 → 0, walkers in buildings 292 → 34, people inside
vehicles 17 steps → 0, agents placed over something 7 → 0, walker pairs within 35 cm 5,685
steps → 455 (two pairs walking in file).

## G-540: A person's walking pace, and each pedestrian's own clip speed
The player's walk goes from 2.4 to 1.4 m/s: on the CC0 walk (1.1 m/s at rate 1) 2.4 played 2.2
times fast, about 196 steps a minute; 1.4 is about 115. `PersonView` plays `walk` at
`speed / walk_clip_speed`, which `PeoplePool` reads from each person's `clipSpeedsMps.walk`
(G-105); 1.3 stays the fallback. Run speeds are unchanged. The added walking arm swing is
calmer: `GaitSwing.ARM_GAIN_WALK` 0.8 → 0.65 and `ELBOW_WALK_FORWARD` 0.45 → 0.2 (player: each
hand reaches about 0.22 m forward, was 0.30; elbows at most 32°, was 42°). `test_player.gd`
expects the new walk distances. Known: its camera pole test fails (0.839 m in one step, limit
0.25). The same jump happens with the old walk speed and a gentle stick (about 1.0 m/s), so it is
`FollowCamera`'s "never left inside a collider" step, which a slower walk now reaches.

## G-550: The places of the street are data plus the approved prototype models
Seven of the owner's approved prototypes (tea kadai, coffee mess, market shed, beach stalls, bus
stand, park, shore shrine) are in the game as `assets/places/` (unchanged copies; the prototype
folder now has a `.gdignore`). What each holds for play is data, `data/places/kinds.json`, written
by `tools/places/build_kinds.py` from the same positions the Blender scripts use: goods (item,
place, reach), people (trade, pose, seat top, feet), boards (where words go), floors the model's
collision boxes miss. `PlaceCatalog` (pure, `src/places/`) reads it; `PlacesLayer`
(`src/app/places_layer/`) shows places within 260 m once the streets under them are built, one new
place per 0.25 s check, frees them beyond 330 m. The station and the bridge are not here: the
railway's stations follow the real tracks (railway work), and the bridge needs the real decks.

## G-551: Names on the boards
Shops and stalls carry an everyday Tamil Nadu first word and what they are ("Kaveri Tea Stall" /
"காவேரி டீ ஸ்டால்", "Hotel Senthil", "Ponni Vegetables"), picked by a stable hash of the site from
`data/places/names.json`; no chain, brand or real business is meant. Public places carry the name
of their suburb from the map ("Koyambedu Vegetable Market", "Guindy Bus Stand"). This relaxes TD-18
for invented shop names only, as the owner asked ("use the common name"); mapped shops still say
their category word only (G-192). Boards are `Label3D` on a coloured plate, Tamil above English (one
line on long thin boards), drawn only within the place's range. Tamil needs native review.

## G-552: Where places stand: baked free plots
`tools/places/bake_sites.gd` (about 6 min) looks near mapped tea shops, cafes and bus stops (tea
kadai), restaurants (mess), greengrocers, marketplaces and Koyambedu (market), bus stations (bus
stand), inside mapped parks and on mapped sand, and writes `data/places/sites.json` (1,105 sites:
532 tea kadais, 227 messes, 167 parks, 154 beach stall rows, 14 bus stands, 10 markets, 1 shrine).
`PlacePlots` refuses a plot in or within 0.7 m of a building (OSM and fusion), on a road, footway
or its verge, within 11 m of a track, in water, near a raised road or a junction mouth, over a
mapped barrier, zone, street object or bus shelter, or touching another site. Re-run after the
world data changes; a test checks the sites near the start against the current world.

## G-553: Buying
`PlaceShop` (pure): one unit at its price from the mission session's purse; food and drink are
eaten on the spot and give health back to the fight rules (tea 4, dosa 15, meals 30); vegetables,
fruit and flowers go into a basket (at most 20 of one), saved in its own save section
`chennai-places-v1`; NEW GAME empties it. The label over the nearest good within its reach says
its name and price ("Tomato · ₹40 / kg"); the ACTION button offers BUY, EAT or DRINK with the price
(`ActionContext.P_TALK`), dimmed when too poor.

## G-554: People of the places
Each kind lists its people; the nearest 16 within the place's range get a figure of the cast
(`PeoplePool.make_view`): sellers by trade (tea-vendor, vegetable-vendor, fruit-vendor,
flower-vendor, tiffin-vendor, shopkeepers), customers from the adult walkers; never anyone under 18.
One figure is made per check. Seated people use the cast's `sit` clip with
`SeatPose.passenger` (hips 9 cm above the seat top, feet on the floor the catalog gives);
`PlacePoses` adds hands after the clip with the two-bone arm solver: sipping from a glass, eating
from the plate on the table, eating standing from a paper plate, gesturing while talking seated.
Park walkers go round the loop. Tests measure seats and floors against the model's own triangles.

## G-555: Not a simulation of shop stock
Goods never run out and sellers never leave; prices are fixed (estimated 2026 street prices). A
day's rhythm (morning market, evening beach) and closing at night are open (see the handoff).

## G-570: What makes a bridge "named"
A bridge chain uses the world build's rule (`infra.py`): bridge pieces that are not tunnels, joined
at shared nodes on the same effective layer (`max(layer, 1)`); footbridges are left out. Its name is
the OSM `name` on its pieces: a name saying bridge, flyover, interchange or பாலம் wins, else the
name covering most of its length. Boards only for a named chain whose name is not just a generic
word, at least 30 m long or named as a bridge (a culvert under a named road gets none). No name is
ever invented. 23 Nov data: 1,643 carriageway chains, 931 named, 712 unnamed; 420 named culverts.

## G-571: Where a bridge board stands
One board where traffic enters the chain (both ends of a two-way chain, the first point of a
one-way one), back along the approach to where it is within 0.4 m of the ground (6 to 160 m), on
the left verge 1.9 m past the carriageway (the right when the left is a median), facing oncoming
traffic turned 11°, moved in fixed steps off any carriageway. Candidates within about 240 m of a
chunk are de-duplicated in a fixed order (same name, within 60 m, same facing); each chunk draws
only its own, so chunks agree. 3.6 × 0.9 m, bottom 2.1 m up; colour estimated.

## G-572: Public place name plates
The stored `name:ta` / `name:en` of public categories are drawn exactly as stored, Tamil over
English; shops and offices stay category-only (TD-18, G-192). Inside a building: a 2.4 × 0.6 m
plate on the wall facing the nearest road, centred at 4.1 m on buildings of two or more storeys.
Elsewhere: a board on two posts at the mapped point, off the carriageway, facing the road. Railway
stations are left to the station boards. The same name within 80 m once; at most 8 plates a chunk,
in the order bus stand, hospital, police, post, library, temple, church, mosque, college, school.

## G-573: Lettering baked on the worker, no Label3D
Names are shaped with the TextServer (Tamil conjuncts and vowel signs reorder correctly), copied
from the font's glyph cache into one 512×128 cell per board in one RGB8 image per chunk with
mipmaps: one more draw call per chunk with boards; frames and posts join the objects mesh. Default
Latin font emboldened, Noto Sans Tamil Bold as fallback.

## G-574: Tamil names of bridges
`roads.bin` keeps only `name`; the Tamil line comes from `data/geo/road_tags_ta.json` (OSM
`name:ta` keyed by English name), read by `RoadNamesTa`. No entry: English only; nothing translated.

## G-560: Stations in the prototype's look
`StationKit` builds each drawn platform with the owner's approved station atlas
(`assets/places/suburban_station_atlas.png`, a copy of the prototype's; cells from `paint()`), laid
end to end, never stretched: concrete deck, red-oxide strip and yellow tactile line by each track
edge, red-and-white edge wall, gable sheet shelter on steel columns, concrete benches, a picket fence
behind side platforms, the foot-over-bridge and the booking office. Two surfaces (opaque and
alpha-cut). Worker-built inside the old load distances. MRTS/Metro viaduct platforms keep their stair.

## G-561: Platform numbers per station
A station's track edges are numbered 1, 2, 3… in layout order; edges within 2 m share a number.
Estimated, not the real numbering.

## G-562: Benches, foot-over-bridge and office are solid
Islands get two back-to-back bench rows either side of the middle lane, side platforms one row
along the back, none under the stair. The FOB deck (7.2 m), 27° stairs, mesh sides, office walls,
roof and benches join the platform's collision faces. A platform goes from about 600–700 to
2,400–3,050 triangles.

## G-563: Board and HUD facts from the timetable
Rows carry the terminus, the arrival time there and the on-board minutes (`RailLine.arrival_time`,
`run_time`). The departure board: station, clock, platform count, then PF, TO, DUE, ARRIVES; in Both
mode it switches language every 4 s. The station panel: platforms, next train's platform and
minutes, its arrival; riding: minutes to the next stop (or "Leaves in N s") and the arrival.
Chennai Beach to Tambaram: 18 stops, 37.4 min on board.

## G-564: Platform people posed
Waiting passengers: about 35 % sit when a bench seat is free, about 25 % stand in talking pairs, the
rest face the track; a seated person stands up to board. `CityLife.extra_people` takes an optional
6th element (a `SeatPose` or `&"talk"`). `BenchSitters` fits each crowd person's seat while loading
(the cast's bodies differ by up to 9 cm): bodies within 0.5 cm of the bench, soles within 0.1 cm.

## G-565: Announcements in words
The station chime also shows "PF n: the train to X is arriving."; leaving a stop, the coach says
"Next station: X (N min)". Stage 19's "take the train" now completes: `MissionsLayer.on_train`
(set by `RailwayWiring`) feeds `PlayerStatus.with_train`.

## G-556: Animals on the sand: CC0 low-poly placeholders
Street dogs and led ponies are Quaternius's CC0 Dog and Horse (OpenGameArt), converted by
`tools/blender/animals/build_animals.py`: real sizes (dog 0.68 m to the top of the head, pony
1.95 m), turned to face glTF +Z like the cast, clips renamed (`idle`, `walk`, `walk_slow`, `run`),
the dog recoloured as an Indian street dog (fawn coat, pale underside, darker saddle, vertex
colours). `SandWalk` finds sand points on a worker (in a mapped `beach` area, out of the sea and
buildings); `BeachAnimals` keeps five dogs and one pony with its handler per beach patch near the
player, walking, trotting and resting between the points and keeping 3 m from the player. They are
low-poly and flat-shaded, a style the owner has called cartoonish for animals: placeholders until
realistic models are chosen.

## G-557: Rides
A place model may carry moving parts (`proto_lib.build` returns named parts with pivots): `SPIN_*`
turns about the kind's axis at its rpm, `HANG_*` (cradles) counter-turn to stay level, `BOB_*`
(carousel horses) rise and fall. `kinds.json` gives a kind a `ride`: price, seconds, the ticket spot
and the seats on the moving parts. About half the seats carry riders of the cast (adults); at the
ticket spot ACTION offers RIDE ₹price, the player takes the free seat nearest the ground, sits with
the passenger pose for the ride's time and is set down at the ticket spot. Giant wheel ₹30, 60 s,
4 rpm, 16 seats; merry-go-round ₹20, 45 s, 8 rpm, 8 horses and 4 bench seats.

## G-558: The Marina
Six Marina models from the owner's reference research (Wikimedia Commons photos, reference only):
giant wheel (raatinam), merry-go-round, balloon shooting and kite stall, Loop Road fish stalls with
a fish-fry counter, fishing boats with a kattumaram, a corn and sundal stand with plastic stools.
`bake_sites.gd` places them on the Marina's mapped sand between the Cooum mouth and the lighthouse
(rides, games and corn 70–260 m from the waterline, boats 18–45 m) and along the Loop Road south of
the lighthouse (fish stalls on the landward edge). New items: seer fish, pomfret, prawns, crab,
sardines (per kg, into the basket), fish fry, roasted corn, murukku (eaten), kite (carried), the
balloon game (a `play` item, used up on the spot). Prices are 2026 estimates.

## G-575: Controls redesign from the Marina prototype (dashboard plates, pedals, gear pill, handbrake)
The owner approved the second pass of `suggestions/2026-11-27-godot-buttons-beach-prototype.html`
("map this into the current project"). Only the controls were built; the beach, swimming and thirst
parts of that prototype are not. What changed:
- **One look, `PlateStyle`**: dark translucent plate (rgba 12,15,22,.72), soft shadow, lighter top
  edge, darker raised bottom edge, thin rim; amber rim for go (GAS, ACTION), coral for stop (BRAKE,
  handbrake), white for the rest; pressed sinks 2 units, shrinks 4 % and glows. Drawn from polygons,
  no texture or shader, so no new GPU cost class. `UiTheme.style_glass` (pause, JOBS, the
  benchmark card) takes the same dark fill, shadow and rim as a `StyleBoxFlat`, so the HUD is one
  family; the old G-290 glass test limits were loosened (alpha 0.6 to 0.8) for that on purpose.
- **Driving cluster** (`ControlsLayout.driving`): GAS a tall 80x140 pedal, BRAKE a wider 96x104,
  HORN straight above GAS, a D/R `GearPill` above BRAKE, a small HB `handbrake` left of BRAKE, GET
  OUT stays a labelled pill in the top-right row (G-494; the prototype's door icon was added before
  the words), the steering ring always drawn with a knob. Hold-BRAKE-to-reverse is kept; the pill
  lights R then too, and the speed read-out already repeats the gear letter.
- **The gear pill asks, the vehicle answers**: a tap emits `gear_requested`; `DrivingWiring` calls
  `Driving.select_gear` (the existing `Gearbox` brakes to a stop first), and pushes the real gear
  (the one waiting counts) back with `set_gear`. D and R only; there is still no P chip.
- **The handbrake is real, small and optional**: `RaycastVehicle.handbrake` locks the rear wheels
  (no engine on them, 0.9 of the brake force added on them) and lets a `drift` vehicle's tail go
  without full lock; `Driving.handbrake` / `touch_handbrake`, key X, pad X. Default off, released on
  parking. Measured: about 4x the deceleration of coasting at 15 m/s on the hatchback.
- **On foot**: the same plates with the nine icons of the prototype (get in, talk, pick up, horn,
  siren, gas, brake, run, swim) plus the hit fist and the GET OUT door, as line art (`UiIcons`).
  ACTION shows the icon over its word, picked by `ActionContext.icon_for` (an `icon` on the
  candidate, else by priority band, else SWIM by its words, else the word alone); dimmed (0.4
  opacity) with nothing near, as before. ACTION grows 88 to 100 UI units to match the prototype's
  weight; every other hit rectangle keeps its size and place.
- **Not built**: the CAMERA button (the game has one chase camera, a button with nothing behind it
  would break "only real options"; the four views are a `FollowCamera` feature), the minimap
  moving beside the exit button while driving, the Controls tab of settings (handbrake on/off,
  reverse mode, steering style), and the wheel and arrow steering schemes (the ring stays the only
  one; `ControlSettings.SCHEMES` is still `[wheel]`). The press tween is the drawn pressed state
  (instant), not an animated 0.07 s ease.
- New strings: `ctl.gear_d`, `ctl.gear_r`, `ctl.handbrake`, `ctl.handbrake_tip` (Tamil rows need
  native review, as the convention says). Tests: `test_plate_style` (2), `test_handbrake` (2),
  more in `test_driving_controls_layout` (7 pieces, the cluster's relations, the pill, the HB hold)
  and `test_action_context` (icons); `test_hud_glass` updated for plates.

## G-576: Realistic animals from Sketchfab, built for review
The owner rejected the low-poly animals (G-556) and approved a Sketchfab shortlist on 27 Nov 2026
(`suggestions/2026-11-27-godot-realistic-animals-shortlist.md`). 22 models are built into
`assets/animals/real/` with `assets/animals/real/animals.json`, **for review: nothing in the game
uses them yet** and the folder is excluded from the APK exports until the owner picks.
Pipeline: `fetch_sketchfab.py` (owner's API token from the environment, licence re-checked: CC0 or
CC BY only; sources cached outside the repo), `build_real_animals.py` (Blender 5.3: keep the parts
used, face glTF +Z, real size from `real_animals.json`, feet on y = 0, photo-scans joined, welded
and reduced, textures 1024 px with normal and roughness maps 512 px, clips renamed),
`repack_glb_images.py` (Godot 4.7 cannot decode Blender 5.3's JPEGs: images are re-encoded with
Pillow), `tests/tools/animal_shot.gd` (pictures in the Compatibility renderer).
The street dog (a dingo model, the look of an Indian pariah dog) came with idles only: walk, trot
and run are made by IK-planted paw paths baked to bone keys (paws within 1.5 cm of the ground;
clip speeds 0.64, 1.47, 2.87 m/s at speed_scale 1, in the manifest), `eat` bends neck and head
down, `lie` is the artist's lying idle from the sister model, re-grounded. Dropped: the sleeping-dog
road scan (the dog could not be cut from the road), the pigeon (faceted, flat white), the Shiba
(trick clips only). FBX-converted rigs (pony, zebu) import with `guess_original_bind_pose` off, or
their skins tear. CC BY credits are in `assets/LICENSES.md`. Review page of the Godot pictures:
https://claude.ai/artifact/JtMQZkkS45k9nupW7FWuWU.

## G-750: Collision response and the camera on close hits (gameplay-video review)
The video review (29 Nov 2026) showed cars wedged against buses and barricades, the camera inside a
bus or inside the player's own cabin, and hit people riding on a bonnet. Reproduced in the yard
(`tests/scene/test_collision_response.gd`) and the city (`tests/scene/test_street_reactions.gd`):
- **Eye views stay in the body.** The bonnet eye was the driver's hips 1.1 m forward with no
  limit: on an auto rickshaw 0.2 m ahead of its nose, so nosing into a bus put the camera in the bus.
  It now stays `BONNET_INSET` (0.35 m) behind the body's front face (`FollowCamera.body_box`, the
  union of the chassis boxes, `VehicleSpec.extent()`), and an eye found inside any collider is pulled
  towards the driver's head. Looking back in the bonnet view used the same front eye turned round,
  so reversing showed the inside of the player's own cabin (the "34-second stall" in the video was
  this view: the car was moving); the rear look is now a reversing camera `REAR_EYE_OUT` (0.3 m)
  behind the rear face. Auto-rear follows the engaged gear when the wiring knows it
  (`reverse_gear`): a bounce back off a barricade in D no longer flips the view.
- **Traffic is as solid as its body.** A traffic view had one box of `half_extents` at its centre,
  the drivable chassis the manifest's boxes with their centres: a bus's rear 0.48 m and top 0.6 m
  were hollow and a car stopped inside it. Traffic views now use `VehicleSpec.solid_boxes()`.
- **Light traffic gives way.** AI traffic is kinematic, so a 900 kg race car at 69 km/h stopped
  dead against a 190 kg traffic motorbike and stayed pinned at 0.9 km/h with GAS held. When the hit
  unseats the rider (`StreetReactions`), momentum is shared: the player's vehicle carries on at the
  common velocity (`Vehicle.carry_on`), the knocked-over vehicle turns its boxes off
  (`TrafficVehicleView.set_solid`), slides off the player's line and scrapes to a stop, the AI agent
  is moved to where it rests, and the boxes come back once nothing overlaps them.
- **Bodies keep clear.** People knocked down were launched at 0.6 of the vehicle's speed while the
  vehicle kept 0.9, so it drove through them. They now leave at 1.1 of it and always off the line
  (`StreetHits.PUSH_KEEP`, `SIDE_SHARE`), and while down are pushed out of every vehicle's footprint
  (`StreetHits.out_of_box`), carried along when a moving vehicle pushes them; they get up clear.
- Kept as it is: a square-on hit on a wall or a bus stops the car (a crash; reversing gets it out,
  tested); a glancing hit slides along (tested). Knockdown poses were measured from a seated start
  (knee bend at most 111 degrees, elbow 68, no joint jump over 0.21 m per frame) and not changed.

## G-577: An engine's firing note from its comb of lines; the bus idle recorded, re-timed above it
Plain autocorrelation (the old `firing_hz` and `AudioMeasure.fundamental`) finds the strongest
periodicity, and in a real recording that is often not the firing note. The MAN SG 220 bus idle
(`WWS CityBusMANSG220engine.ogg`) has its lines at every whole multiple of 4.385 Hz (one engine
cycle, two turns: 526 rpm), the strongest at 2.5 and 3 times the 26.3 Hz firing note and the note
itself 30 dB down, because its six cylinders do not sound alike: the sound repeats once a cycle,
and most strongly every two firings. Autocorrelation read 33.6 Hz in the cut band (a 28 % wrong
label) and about 71 Hz over the test's band. `audio_dsp.line_spacing` (and its GDScript twin
`AudioMeasure.line_spacing`) scores each candidate spacing against the log-magnitude spectrum with
its resonance trend removed, weighted by cos(2 pi f / spacing): every line counts, a half spacing is
punished by the gaps and a double one by the odd lines. `engine_note` then takes the one multiple of
that spacing that is a whole fraction of the engine's firings per cycle and lies in the piece's band
(it refuses a band that fits two), and the importer cuts loops on whole repeats (a whole cycle for
the bus), so the cylinders keep their order across the wrap. The manifest stores
`firings_per_repeat` (6 for the bus, absent = 1); the engine tests measure a kind with more than one
as line spacing x that count (stand-ins and the car keep the old autocorrelation, unchanged), and
check the count is the same for all its loops and divides its cylinders. A label scaled by 0.5, 0.9,
1.1, 1.28 or 2 fails every check (measured in GDScript and in a Python mirror).
The file has no steady revs above idle (only half-second blips), so the five higher bus points are
the idle re-timed (`audio_dsp.retime`): each firing cut out with a Hann window two new firing periods
long, centred on its exhaust pulse, laid down at 1.35-4.2 x the rate in cylinder order into a
circular buffer (exact wrap). Playing the file faster would raise the resonances with the firing
rate (a bus at 3x sounds like a scooter, spectral centroid 564 to 1080 Hz); re-timing keeps them
(560 to 660 Hz). What it cannot give is the louder, darker sound of a diesel under load (the real
blips are darker, centroid 230-400 Hz), so the bus pulling away is the idle sped up, not a bus
under load; a phone recording of an MTC bus pulling away is still the thing to get. The Jawa 250 and
350 recordings are two-strokes with no steady stretch and stay out (the bike and thumper keep their
stand-ins); the auto still has no source.

## G-880: One foot-over-bridge per station, shared by its platforms
Every drawn platform built its own FOB at `FOB_AT` in its own frame, so a station with two drawn
platforms (96 of the 125 on the map) had two, and one's deck stood a head's height over the other's
stair (the walk test stuck under it at Tambaram) or its ground stair came down onto the other
platform (Annanur). Now `StationLayout._share_footbridges` groups a station's ground platforms (same
id, or same name within `SAME_STATION` 250 m: OSM often maps each direction's platform as its own
station) and the first builds the FOB, its span widened (`_widen_over`) so its ground stairs land
4 m beyond every platform it crosses. The others (`Platform.shares_fob`) build only a stair up to
that deck where it crosses them, running towards their middle (`stair_dir`); the deck's mesh side
is left open there (`fob_openings`). A platform the deck cannot serve (not parallel, or no room for
its stair) keeps its own FOB, widened the same way. A shelter column, roof piece or hung board in a
shared stair's way is left out (`StationKit._in_stair`). Tested by walking every station
(`tests/scene/test_walk_bridges_and_stairs.gd`).

## G-881: Stairs, ramps and steps the walker can actually use
Found by driving the player's own body over the stations' colliders (30 Nov 2026):
- A tread's or ramp's collider ran out a centimetre above the floor at its foot; Jolt read that lip
  as a 59-degree wall and the walker stood stuck at every island's end ramp. Colliders now run on
  `FOOT_SINK` (0.3 m) under the floor. Under a flight lower than `HEADROOM` (2.2 m) a concrete base
  closes the space (the island's middle lane runs beside the stair; heads wedged under the tread).
- `PlayerController._step_up` probed the landing only one physics step deep (2 cm at a walk): the
  cast met a mesh step's edge, read its normal as too steep, and a 2 cm lip of mesh faces stopped
  the player. The landing is probed at least `STEP_REACH` (0.1 m) deep.
- MRTS: the stair's step boxes were the collider (stuck at the foot coming up, flying off the landing
  running down): one slope along the nosings now, the boxes only drawn; railings on the flight and
  round the landing. On the viaduct the end ramps (which led into the air) are replaced by solid end
  railings and the back fence is solid. Its place (`StationLayout.mrts_stair_option`, chosen by
  `_place_mrts_stairs`) is the first of: beside the back edge (towards -u or +u), off either end,
  that keeps clear of tracks, other decks and other stairs (on an island it stood over the other
  line's track at Indira Nagar).
- Raised footways (`DeckMeshes`) are profiled every `FOOT_STEP` (1 m): a railing segment was 5 m, so
  the railing stayed across the way where steps or a ramp join a footbridge (Egmore's, both corners).

## G-882: Platform crowds use the stairs; walkers keep to raised ways
`StationCrowd` people leaving by the FOB stair (or the MRTS stair) walk to its foot, climb (or go
down) it to its end and only then leave; newcomers come the other way (`StationCrowd.Stair`,
`Passenger.y`, drawn at `base + y` by `Railway.crowd_people`). Before, they vanished at the foot.
Lane walks step round the stair (`Spec.detour_w`: on a side platform the lane ran through it) and
crossings avoid its stretch. In the city, `AgentSystem` walkers on a raised way (footbridge, steps,
flyover verge) keep within its walking surface (`RAISED_MARGIN`) when stepping aside and never step
past a raised dead end: on Egmore's 2 m footbridge passers-by stepped 1.1 m out, into the air.

## G-883: Real CC0 recordings for the vehicles, rail and street sounds
(1 Dec 2026) The owner heard "the same old sound": 110 of the 145 sounds were synthesised stand-ins. 99 of them are
recordings now: every horn, door, siren, crash, the gear clunk, the skid, the rail sounds, the city traffic bed, the fanfare, the
shot, the landing, the muddy steps and the engines of the auto-rickshaw, bike, thumper, lorry, ambulance and sports car
(loops at four rpm points, off and on load, start, stop). Sources: the CC0 sound libraries on the Internet Archive (SSE, Red,
GOLD TAPE, The Designer's Choice) and one CC-BY 3.0 OpenGameArt loop; `tools/audio/fetch_sources.py` fetches them with their
licence metadata and the importer writes the manifest and LICENSES rows. Engines: a steady idle cut on whole firings, the other
rpm points made with `audio_dsp.retime` (the firings re-spaced, the resonances kept); the on-load loop is the same loop driven
through a soft clip (`on_load` in `recordings.json`), because the libraries have no loaded-and-unloaded pairs. Recorded
engines whose waveform correlates best at a resonance are measured in the loudness contour by the tests (manifest
`note_measure: "envelope"`): the tolerances stay, the estimator changes (autocorrelation read 67 Hz in an 11 Hz idle). The test
`test_synthetic_sounds_are_flagged_and_original` no longer demands five files in `assets/audio/synthetic` (there are none);
it checks that nothing unlisted is there. Left synthesised: the premium engine's loops (V8 idle re-timed to 360 Hz measured 5
to 12 % off its labels), the koel, the reverse beeper (see `docs/sound-recordings.md`).



## G-910: Lane paint stops at other carriageways
Measured first (`tests/tools/lane_audit.gd`, seven places, 61 chunks of the regional world: start,
T. Nagar, a divided road, Anna Salai, the Marina, Anna Flyover, Kathipara): 3,179 of 42,136 m of lane
paint (7.5 %) lay on another road's carriageway. Roads are not split at junctions, and the paint only
kept clear of a road's two ends, so centre and lane lines ran straight through junction boxes; and on
dual roads mapped as two one-way carriageways the widths estimated from the class (15 m each, 9 to
10 m apart) overlap, so each direction's lines were painted across the other's lanes (Kamarajar Salai
on the Marina: 1,582 of 3,879 m). `GroundMeshes._paint` now keeps every dash and solid piece off the
carriageway of any other ground-level main road, or road 6 m wide or more, by more than
`PAINT_CLEAR` (0.3 m): a piece reaching in is shortened (bisection, 1/32 of its length), one whose
middle is in is dropped. Lanes and narrow streets meeting a main road leave its lines whole, as on
Chennai's roads. The carriageways each span's paint keeps off are gathered once per span. Cost on the
worker thread (same audit, desktop under load from other runs, noisy): the paint of 61 chunks took
752 ms against 279 ms without these rules (G-911 included), about 8 ms more per chunk (17 ms at Anna Flyover).
After: 331 m on any other road (282 m of it at narrow side streets, on purpose),
0.5 % or less on a main one (`tests/unit/test_lane_paint.gd`). The widths themselves are world data
(`tools/geo/scripts/road_overlap_audit.py`); the rebuild that would fix them does not run on Windows.

## G-911: Paint on decks and ramps lies on the deck as drawn
Paint on a raised road took the road's own height profile, but the deck is drawn with strips across
it where it meets another carriageway (G-741), so on forks and landings the paint floated 2 to 15 cm
over the surface (Kathipara, Anna Flyover: 521 m of paint more than 2 cm off). It now takes the drawn
surface's height (`GroundMeshes.deck_height`, the very triangles `ribbon` makes) and is halved where
the deck bends under it by more than 5 mm (down to 1 m pieces). Paint more than 2 cm off its
carriageway or deck, all seven places: 584 m before, 8 m after.

## G-912: No two ground textures share a plane beside raised roads
The ground-level parts of a raised main road had a paving verge at the laterite verge's own height,
so wherever a street's verge met it the two textures shared a plane and shimmered at any distance:
12,795 m2 within 0.5 mm over the seven places (4,661 m2 round Anna Salai alone; the existing
`test_ground_layers` covers streets with no raised road). The raised road's verge now takes the
layer and width a ground road's verge has (laterite with road detail, paving without), and the
park kerb stands 1 cm above the footpath slab it meets (they shared 0.12 m). After: 270 m2, soil
lips beside damaged streets meeting a raised road whose estimated height puts its surface exactly
at the lips' height. The remaining steps (2 mm between carriageway classes and surfaces, 1.6 to
3.8 cm from carriageway to paint) were kept: with the follow camera's near plane (0.35 m) and a
24-bit depth buffer a 2 mm step at eye height 3.6 m is separable to 1.6 km, beyond every far plane
(330 to 750 m). No shader depth bias was added: it is only needed from an aircraft (eye 150 m:
2 mm steps shimmer beyond 39 m, paint beyond 300 to 740 m) or on a 16-bit buffer, which nothing
here has measured; `LaneProbe.zfight_distance` holds the model.

## G-913: Traffic vehicles stand on the drawn carriageway
Traffic views were placed at the AI's height (the physics plane, or a deck) while the carriageway is
drawn 6 to 8.2 cm above it, so their tyres sank into the road (suggestions of 27 Nov, item 9). `CityLife`
now lifts each view by the drawn ground's height over the AI's (`GroundSurface.height_at`, at most
10 cm), measured again only after the vehicle has moved 2 m (the lift is the same all along a road,
on ramps too). `tests/tools/ground_audit.gd` now measures traffic too: at the start the road point
under each vehicle was 6.9 cm under the drawn road on average (worst 9.1 cm, 105 samples), now 0.1 cm
(worst 2.8 cm, over a rut); at Anna Flyover 7.0 cm, now 1.0 cm, with 17 of 145 still more than 3 cm
off on decks, where `GroundSurface` answers the road's own height and not the deck as shaped across
(G-741). `test_street_grounding` checks them. The player's vehicle and the parked vehicles are physics bodies on the plane and still
sink; their chassis offset belongs to the vehicle code, which this change did not touch.
Only the drawn view is lifted: `TrafficVehicleView.set_pose(..., lift)` moves its chassis boxes down by
the same amount, so they stay on the plane with the driven vehicles. Lifted with the view, the race
car's low nose met a traffic bike's box from underneath; `Vehicle._measure_hit` skips near-vertical
contacts as ground, so the hit read as a wall ("shaken"), the bike never gave way and
`test_a_fast_car_into_a_traffic_bike_carries_on_and_the_bike_gives_way` failed.

## G-915: A police station at every OSM police point, laid out by rule
The map had police stations only as names (`amenity=police` points: `PlacePlates` boards, the busted
release point). `PoliceStations.points` reads every police point of the world data (all tiles of the
regional world: 78 points, 77 after merging points closer than 60 m), never a coordinate list.
`PoliceStations.plan` (pure, worker thread) lays each one out from the street layout and the loaded
buildings: on open ground a walled compound (22 x 18 m, else 16 x 14 m) behind the nearest road's
footpath or verge (30 x 26 m tried first since G-919) with the point two metres inside the front wall, so the place's own name board
stands in the yard; the gate off-centre so the board is not in it; none if it would touch a mapped
building, come within 0.3 m of any carriageway, put a tree in the block, or stand more than 40 m back.
A point inside a mapped building means that building is the station (it keeps its wall plate):
bollards, a sawhorse, cones and the rack line its wall facing the road. Otherwise the props stand
round the board. `PoliceStationLayer` streams them per shown chunk like the road works, and adds one
parking spot per station for the existing `police` variant (resolved to the nearest kerb by
`ParkedVehicles`). Tests: `tests/unit/test_police_stations.gd`.

## G-916: The station kit is scripted; the checkpoint reuses the RDF1 set
The coordinator asked for Sketchfab picks first; none of the cached picks is a police station or a
public building (vehicles, trees, food, one shop, one house already used as a home), so the building
is procedural (`StationModels`, vertex colours, one draw call, at most 1,324 triangles for a compound): boundary wall
with coping, open grille gate, two-storey block with floor band, window sunshades, parapet, porch and
a black roof water tank. No insignia, emblem, lettering or real colour scheme. The cones and the
sawhorse are the owner-approved RDF1 models (G-640) drawn by `RoadWorksLayer.add_props`; bollards and
the rack are scripted. Colliders: walls, gate posts, block, outer porch columns.

## G-917: Weapon pickups are data; a police rack gun is a two-star crime
The six hand-placed pickups moved from `content.json` (baked from the Three.js game) to
`src/missions/content/weapon_pickups.json`, beside the other Godot-only content overlays, ids and
places unchanged; `GameContent` ignores any `pickups` a re-bake brings back while the file exists. The
file also holds the rule for the rack at every station (shotgun, 6 rounds, crime
`policeArmouryTheft`). `ArmsWiring.add_spot` takes the rack when its station is planned; taking it
emits `crime_committed`, which `CombatWiring` reports to the police as seen. Decision: taking a gun
from a police station is always seen (it happens in their yard), 5 heat points and at least two stars
at once (police cars and officers on foot, jobs refused; armed units still from three stars).

## G-918: Street dressing by road class, drawn near the camera only
OSM maps 85 benches and 62 bins in the whole world, so `StreetDressing.for_chunk` invents them by
rule, deterministic per road and slot: on town arterials a slot every 24 m a side (bench at the back
of footpaths of 2 m and more 15 %, bin by the kerb 22 %, a pair of cones 4 %), guard rails (RDF1 crowd
rail, two sections a side) just past every junction of primary, trunk and wide secondary roads; on
residential streets a slot every 30 m a side (blue 200-litre water drum 7 %, bin 10 %); nothing on
lanes, flyovers, bridges, footways or rural roads; never on a carriageway, in a junction's clearance,
in a building, within 12 m of a bus shelter, by a crossing or on a tree. `StreetDressingLayer` keeps
one MultiMesh per kind and level for the whole city, refilled every 0.4 s from the items within each
kind's range, nearest first, capped per kind: at most two draw calls a kind (one for the scripted
bench and bin) and about 31,000 triangles in the worst case. No colliders (as the mapped benches).
The drum model was copied to `assets/props/street/` because `assets/real/` does not ship.

## G-919: Police station buildings, guard booth and check post from four CC BY models
Four CC BY 4.0 Sketchfab models the coordinator downloaded (POL_A "City Police Station", katszemla;
POL_B "Police station", kirsel91; BOOTH "Guard Booth with interior", castleonsandYT; CHK "Checkpoint
Building", tylerlherring) are built by `tools/blender/real/police.py` into `assets/buildings/police/`
(three LODs and a manifest each, textures at most 512 px, one material each, new budget rows
`police_station` and `kiosk` in `budgets.json`). Removed: POL_A's toy patrol car, raised "POLICE"
letters and shield badge (faces deleted by box), lettering on its livery panels; POL_B's sign
lettering, notice plates and wall emblem (painted out); CHK's painted door mark; BOOTH's interior.
POL_B is a 55 m Soviet-style block: two slabs of whole 2 m window bays (12 m and 24 m) are cut out of
the long walls and roof between its hips and cross gable, so it is 19 x 20.5 x 14.3 m at real scale
(2.9 m storeys) with the facades at their own scale; its three materials and the booth's twelve are
baked to one texture (`home.bake_to_one`). POL_A is scaled to 18 m frontage (2.4 m storeys).
Placement (`PoliceStations.plan`): compounds are tried at 30 x 26 m (POL_B), 22 x 18 m (POL_A) and
16 x 14 m (the scripted block of G-916), the building against the back wall; the gate is now at a
quarter of the frontage so the guard booth stands inside the wall beside it where it fits (not in
the smallest compound); a frontage station gets the booth 7 m along its wall where it is clear of
the carriageway and the buildings; a board site gets the check post behind the board, door to the
road, where its whole footprint is clear, and the rack candidates inside it are dropped. One box
collider per model (POL_B's porch stays open). LOD0 of a building holds to 120 m (a halved LOD1 of a
1k-triangle model blotched the flat facades at 40 m). City numbers (`tests/tools/station_audit.gd`, now
with the fusion buildings the game merges, which the first audit missed): 77 stations, 29 frontages,
40 boards, 8 compounds (3 with POL_B, 2 with POL_A, 3 scripted), 19 booths, 16 check posts, 63 racks,
no model on a carriageway or in a building. Credits: `ModelCredits.OTHER_DIRS` lists the folder (ABOUT
page), `assets/LICENSES.md` has the four rows. Tests: `tests/unit/test_police_stations.gd`.

## G-930: A shelter, a pole and a bilingual board at every mapped bus stop
`BusStopTable` reads `world/transit/transit.json` once (shared, behind a lock) and gives each
shelter OSM's English and Tamil stop name and up to six route numbers that serve a stop within
40 m. `CityLayouts` adds the transit file's kerbside stops (`position` and `platform`) that no tile
stop already covers (30 m), so the stops the tiles lost are drawn too. A stop mapped at a junction's
mouth used to stand on the crossing road and was dropped; it now slides along its own kerb up to
40 m until it is clear. Every shelter has a stop pole (it was drawn only with the detail kit). The
shelter is original (steel posts, blue roof with drip edge, back wall with a light panel, frosted
side screens, slatted bench, bin); the pole carries a blue sign. Colours are generic city-bus blue
and yellow, no real logo or operator name. On the roof front: a blue board with the stop name
(Tamil over English; the header "Bus stop" when OSM names none); on the pole: a header plate and a
yellow plate of route numbers. OSM has a Tamil name for only 240 of 1,463 stops; the rest show the
English name only (machine transliteration was ruled out: wrong Tamil on a public sign is worse
than none).

## G-931: Estimated stops on long main roads without one
OSM maps about 1,460 stops for the whole region, far fewer than the city has. `StreetFurniture.
estimated_shelters` divides each layout into 625 m squares; a square whose nearest stop is more than
420 m from its centre gets a pair of shelters on its nearest primary, secondary or motorway road
(one each side, 30 m staggered; one on a one-way road), never in a junction's clearance, on a
flyover, in a tunnel or on another carriageway. They are marked `estimated`, carry the header
board only (no invented stop name, no route numbers) and are not served by route buses. The
layout flag `CityLayouts.estimate_stops` turns them off.

## G-932: Invented signage content, one atlas, one shader
`assets/city/signage.json` lists 13 invented brands (silks, tea, cement, paint, jewellery, coffee,
rice, mattresses, phones, coaching, homes, sweets, a hospital), five public messages (helmet,
water, clean city, slow down, plant trees) and ten generic shop names; their words are in
`assets/i18n/en.csv`/`ta.csv` (`signage.*`, Tamil `needs native review`). No real brand, logo,
film, actor, politician or party; `tests/unit/test_signage.gd` fails on a list of real names in
both scripts. `SignageAtlas` paints all of them once, on the first chunk that needs one, into one 1024 x 1920
RGB565 texture (5.0 MB with mipmaps) with the game's Tamil font, shaped by the TextServer: Tamil
first, English below, painted-board colours and a simple emblem. Lettering for one place (stop
names, route numbers, street names, gantry destinations) is painted per chunk into one 512-wide
RGB565 texture (about 190,000 texels a chunk on average, 0.5 MB with mipmaps). One shader
(`signage.gdshader`) reads both in one draw call (faces with U shifted by +2 read the chunk's
lettering); vertex alpha marks lit faces, which glow with the global `city_night` (no lights
added). The shader is warmed at loading (`ShaderWarmup`). `tests/tools/signage_atlas_shot.gd`
saves the atlas as a PNG for review.

## G-933: Signage placed by rule, one mesh a chunk
`SignagePlan.for_chunk` places, deterministically per road and building: junction gantries 55 m
before big junctions of two main roads (green, arrows, cantilever from the left kerb), street-name
blades at the mouths of named roads (blue, both faces, 150 m apart), hoardings on frames every
100 m on main roads (two in three slots, 9.6 m wide, set back 4 m, never on a road, rail, water or
building), boards on flyover sides (every 70 m, raised main roads 4.5 m and up), rooftop boards
(10 % of flat roofs of three floors and more), painted wall adverts (7 % of side walls) and shop
name boards over ground-floor shop fronts (30 %). Caps a chunk: hoarding 6, rooftop 3, flyover 6,
paint 2, shop 6, gantry 4, street 8. Gantries name only main roads; a road name with a digit gets
no Tamil. `SignageMeshes` merges every frame into the chunk's object mesh and every sign face into
one mesh under `Near`, so the far layer and distant chunks draw none; posts and legs get
colliders. Busways are never a gantry's destination. Budget per chunk (test): at most one added
draw call and 400 sign triangles, lettering texture at most 512 x 1024. Measured on tile 2_5 (60
chunks): 50 hoardings (20 more slots refused as blocked), 23 flyover boards, 17 gantries, 185
street-name blades, 11 rooftop boards, 77 wall paintings, 40 shop boards, 87 stop boards with 57
route plates; signage planning and painting about 40 ms a chunk on a worker.

## G-934: Denser street advertising after the owner's playtest
The owner found stretches of main road with no boards. Measured with `tests/tools/signage_audit.gd
--roads=…` (boards within 60 m of the named road, 10 sampled chunks a road): hoardings ran at 1.0
to 2.1 a km on Anna Salai, GST Road, ECR, Sir Thyagaraya Road, JN Road and Kamarajar Salai, and 27
of 50 sampled chunks had no hoarding or rooftop board. Changes (rules in `SignagePlan`):
hoardings every 70 m on primary, secondary and motorway roads, four slots in five used, and a
blocked slot tries the other side, 15 m either way and 2.5 m further back before giving up; rooftop
boards on 30 % of flat roofs of two floors and more facing a main road; shop boards on 60 % of shop
fronts; wall paintings on 15 % of side walls. New kinds: flex banners on bamboo frames at the corners
of main-road junctions (4.8 m or 3.6 m, facing the road, turned 35 degrees towards the traffic
coming in); pole kiosks, two small boards back to back on lamp posts of main roads (median posts
70 %, kerb posts 40 %, bottom 3.6 m to clear a bus, only where the ends stay off the carriageway);
pillar boards on the faces of flyover piers that look along the road (`DeckMeshes.pier_spots`);
a lit panel on two posts beside every bus shelter; road-name gantries along named main roads of
7 m and wider every 300 m, alternating directions, 150 m from any other gantry (the road's own name,
Tamil over English, an arrow straight on). Small boards use a compact 2:1 cell of the invented
brands and two messages (`SignageCatalog.compacts`, 15 cells of 192 x 96 below the main cells;
atlas now 1024 x 2208 RGB565, 5.75 MB with mipmaps). The chunk's lettering image keeps its 1,024
rows: text boards are counted (`SignagePlan.TEXT_UNITS`) and a stop board with no room left shows
the painted "Bus stop" header instead. Caps a chunk: hoarding 8, rooftop 4, flyover 6, paint 3, shop
10, gantry 4, road-name 2, street 8, flex 4, kiosk 8, pillar 6. Still one draw call a chunk.
Sign lettering and name-board lettering both render glyphs into the one shared board font's caches
from chunk workers; a full test run crashed (signal 11) while one worker copied a cache page that
another was growing. Both painters now hold `NameBoardText.glyph_lock` while they render glyphs
and copy pages (shaping stays outside the lock).


## G-950: Close combat chain, buffered presses and the finisher (4 Dec 2026)
HIT runs a five-blow chain (`ComboChain`, `Melee.CHAIN`): jab, cross, hook, uppercut, front kick,
kept alive by pressing within `combo_window` (0.7 s) of the last blow; on the run it opens with
the cross, inside a counter window (after a dodge or a parry) the next HIT is the riposte uppercut
and keeps the chain's count. KICK alternates the low and front kick and ends the chain. The wiring
picks the move when the swing starts and the rules land the same move (`Combat.punch(..., move)`,
`Combat.kick(..., finisher)`); the rules' own jab-cross-hook stays for callers that give no move.
A HIT or KICK pressed while a blow is under way is kept 0.4 s (`SwingClock.press`/`pending`) and
starts the next swing as soon as the fists are ready; a dodge or block clears it. The finisher
(the chain's kick) does 1.25x and floors a standing enemy for `floored_for` 3.4 s (2.2 s lying,
1.2 s getting up on the `get_up` clip); a floored enemy cannot be struck or shot and does not
fight. Hit-stop stays small: 3 frames light, 5 heavy or counter, 6 the finisher, 4 a parry;
camera trauma 0.42 for the finisher. Children are untouched: only `FightSafety.adults_only`
civilians reach the rules.

## G-951: Directional dodge, timed block, lock switch and strafing (4 Dec 2026)
The dodge goes where the stick points in the player's frame (`Melee.dodge_direction`): left or
right when pushed sideways, back when pulled back, a slip to the other side when centred or
forward. BLOCK raised within `perfect_block` (0.22 s) of an enemy blow landing parries it
(`parried` event): no damage, the attacker reels (heavy stun and push), and a 1.2 s counter
window; a guard held longer still blocks four fifths. The lock switch (`player_lock_switch`: T, pad
D-pad left; no touch button yet) takes the next enemy anticlockwise round the player
(`Melee.switch_lock`, seen and within `lock_range`) and keeps it 4 s against the automatic choice;
the locked enemy has a faint ring at its feet (`Fighters.mark_lock`). Within 6 m of a fighting
enemy the wiring sets `PlayerController.face_yaw` to it (strafing) unless the player runs, and
sets `HumanFigure.injury` from health below half (full at a tenth; G-961 and G-963 draw them).

## G-952: Street fighters' styles: brawler, feinter, flanker (4 Dec 2026)
Each enemy has a style by id (`Melee.style_of`, `STYLES`): a brawler throws a jab then a quick
cross (0.6 s between, each still telegraphed), a feinter breaks off every third blow half way
(`enemyFeint`, then a 0.55 s pause and the real one), a flanker waiting its turn circles towards
the player's side or back (2.4 rad from where the player faces). Moves carry their own damage share
and extra wind-up (`ENEMY_MOVES`: hook 1.25x and +0.08 s, front kick 1.3x and +0.12 s), and any
blow from outside the player's front 100 degrees winds up 1.4x longer. Still at most two attack at
once (`attackers`), one random roll per blow as before (seeded tests unchanged). The figures draw
the blow landing when the rules land it (`CombatFx.strike(..., windup)`: before, an enemy's fist
arrived after the player's 0.12 s while the damage came at 0.4 s).

Trading (poise): for `poise_for` (0.5 s) after a stun wears off, a light blow (jab, cross; not a
counter, a heavy blow or the finisher) hurts the enemy but neither stuns them nor breaks their blow
off (`enemyHit` "trades": no flinch clip is drawn). Found by the stage 7 play test: with HIT
buffered (G-950) a player pressing every 0.3 s punched every 0.45 s instead of every 0.6 s, and
each enemy's wind-up was broken off before it landed, so three thugs never hurt the player. Now
they trade (the run measured the player at 94 after the fight); the chain's hook and kicks, a
counter or a parry still shut a blow down.

## G-953: A badly hurt enemy calls the group (4 Dec 2026)
Below half health an enemy shouts once (`enemyCalls`, the SHOUT voice): every standing member of
its group within 30 m joins the fight even without seeing the player, and a calm crew member is
provoked. The retreat below 30 % is unchanged.

## G-954: Hit reactions by band and the fighters' clips (4 Dec 2026)
`ActionClips.reaction` picks the clip for a blow's band: a flinch alternates `hit_head` and
`hit_chest`, a stagger (heavy) plays `hit_chest` at 0.85x and a big hit (a counter or parry
riposte) at 0.72x with a stronger spring recoil; clips named `hit_stagger` and `hit_big` are used
first when a file gains them. A finisher's knockdown is `Knockdown`'s fall backwards then the
`get_up` clip (`NpcReactions.enemy_band(..., floored)` = FALL); the last blow is still a knockout.
Street fighters retarget the combat file's cross, hook and both kicks with their fight clips
(`ActionClips.FIGHT`), so an enemy's hook and kicks are clips, not poses. A blow named `hook` stays
posed (G-628: its first-file clip read as a lunge); `CombatFx.strike` draws a hook with `mix_hook`
where the figure has it. The combat file's punches were recorded at a taller opponent: measured on
a street person, the retargeted cross and hook ended with the fist 1.71–1.74 m up (the top of a
same-height head; the first file's cross ends at 1.26–1.35 m) and the hook 0.41–0.53 m out to the
side. While one draws a blow, `CombatFigure` holds the wrist at most 0.05 m above the shoulder joint
(15% of the excess kept) and within 0.3 m of the chest's centre line by arm IK, closes the hand
(the clips' hands are open) and lets go over 0.12 s as the clip fades: the fist now lands at about
1.60 m. Weak: this is a correction over a clip aimed elsewhere; the hook still reads as a high
swing from some angles, and a better hook clip (when the clip library can be reached again)
should replace it.

## G-960: Idle variants and start, stop and turn in place (4 Dec 2026)
A seeded `IdleVariants` scheduler in game time plays a look round, a weight shift, a stretch, and
the phone (only after 16 s standing, with `upper` free and the `phone` clip present): the first
3.5–6 s after stopping, then every 3–7 s, never the same twice running, each faded over 0.5 s and
cut within 0.15 s by moving. Setting off leans the body forward (0.35 s, up to 0.09 rad); stopping
leans forward then back with a small dip over 0.6 s, scaled by the speed stopped from; turning
while standing the chest leads and the hips and legs trail (up to 0.7 rad) and catch up at 2.6
rad/s with small foot lifts. Every posture that moves the hips holds and replants the feet.

## G-961: Strafing faces the lock (4 Dec 2026)
When `PlayerController.face_yaw` is finite (set by the fight wiring, G-951) the body faces that yaw
at no more than 2.6 m/s; the hips turn up to 75 % towards the travel (at most 1.15 rad) with the
chest turned back, and travel more than about 112 degrees from the facing plays the walk clip
backwards (a negative time scale), so stepping back is real steps, not a moonwalk.

## G-962: Walking styles for street and station people (4 Dec 2026)
Five `GaitStyle` profiles (relaxed, brisk, slow, elderly, hurried) change arm swing, torso twist,
head nod, elbow bend, lean, stoop, head angle and stride over the shared walk clip. A person's
style is picked once from the cast data's age and role, seeded by their key (the same person always
walks the same way), and applied by `PersonView` with local rotations only, so street walkers and
station crowds share it. Measured at 1.2 m/s: elderly steps 1.28x as often with a fifth less arm
swing and the head 7.5 cm lower; hurried swings the arms 39 % more.

## G-963: Injured and tired (4 Dec 2026)
`injury` (0..1) on `HumanFigure` and `PersonView`: a limp from 0.35, full at 0.85 (a shorter step
on the hurt leg, a lurch over it, less arm swing); standing, a stoop and hard breathing (shoulders
at 0.55 Hz). The player's comes from health (G-951); a street walker who gets up from a knockdown
has 0.7 until the view is reused.

## G-964: Crouch (4 Dec 2026)
`player_crouch` (Z, a toggle; no touch button or pad binding yet) crouches on foot at about 1.1 m/s
with no running: the hips drop from 0.98 m to 0.61 m with the knees bent the way the hips face and
the soles planted. Running or jumping stands up; it is not possible seated, knocked down, swimming
or in a vehicle.

## G-965: Procedural postures, replaceable by clips (4 Dec 2026)
All of G-960…G-964 are procedural layers over the existing clips (no new animation files: the clip
library could not be reached). Each posture is its own function so a recorded clip can replace it
one at a time. A styled walker costs about 20 microseconds more a step on the desktop (relaxed
70–89, elderly about 90, hurried about 111; noisy), several times that on a phone.

## G-985: The opening film, one continuous shot into play (4 Dec 2026)
The owner asked for a GTA-like opening, then corrected it: no montage of landmarks, one continuous
real-time shot from a dark title into the game. `src/app/cinematic_intro/` (`IntroTimeline` pure
data, `IntroDirector` camera, `IntroWiring` glue), `src/audio/intro_score.gd` (`IntroScore`
sound; in `src/audio/` because sound ids look like text keys to the i18n scan) and
`src/ui/cinematic_intro/` (`IntroOverlay`, `IntroSettings`). Phases DARK (logo sting over black,
the city waking in the sound) → GLIDE (picture up at dawn, a crane down the start street towards
the player) → HOLD (slow drift; the title menu arrives over it) → SETTLE (CONTINUE / NEW GAME ease
the camera into the follow camera) → DONE: `Main.play` gives control on exactly the hand-over
frame. Rules: the film IS the loading screen: its bottom bar mirrors `LoadingScreen`'s real steps
(lit when a step finishes), the loading screen stays the owner of failure (TRY AGAIN / CLOSE; the
film steps aside); the picture comes up only after step 3 (streets, player and traffic exist), so
nothing is filmed on ground that has not loaded; every camera point stays within Low's 200 m
streaming radius minus 30 m; roofs under the crane are found with 24 rays once and the path lifted
2.5 m clear; the shader warm-up after the last step happens under a moment of black. Skip: any
key, tap or button (dark: no crane; crane: cut to the hold through a 0.45 s dip; settle: hand over
at once; Back in the settle never quits). Settings → "Opening film: Full / Short" is remembered.
Low: a 9 s crane instead of 14 s that starts 100 m out, no fade over the first game frames, no
depth of field; DOF only on High with a renderer that draws it. Reduced motion: no crane, wobble or
drift, a cut at the end. Sound only from existing library files (bed.city, bird.koel/crow,
horn.bus, rail.horn.sr, cue.reveal, music.loading): no new licence rows. While the film runs the
game starts at dawn (06:18 rising to about 06:33 at the hold) instead of 17:45, and the title stays
at the start instead of touring Marina, T. Nagar or Central (the film must end behind the player).
The film runs only in the real game on a display (not headless unless forced, not with
`--start=play`, `--benchmark`, `--no-intro`, nor under a tool script).

## G-1010: People can die; one data table for health and courage (4 Dec 2026)
The owner's playtest: a pedestrian hit only cried out and got up minutes later. `NpcReactions` has a
fifth band, `dead`. A gun round that empties a person kills; one that does not puts them down
wounded (`ko`). A beating that empties them knocks them down the first time; they get up with 40 %
of their health and stay that hurt for 90 s, and the next beating that empties it kills. A vehicle
kills at 16 m/s (58 km/h) and over, or when its share of their health (stagger 15 %, fall 45 %,
knockout 80 %) empties what is left. Health and courage per cast member are in `NpcRules` (a
GDScript table, not JSON, so exports carry it): 60 by default, 45 for the elderly, 70 to 80 for
labourers, guards and the like. Children and teens are skipped before any rule runs (unchanged), and
their courage is 0 whatever the table says. Nothing graphic: a person who dies lies still and is
gone. The numbers are design estimates.

## G-1011: Bodies stay, then fade; pooled figures are reset when reused (4 Dec 2026)
The owner: "police come, I kill them, they just sleep on the ground and move". Cause: `Fighters`
gave a dead officer's `PersonView` back to its free list still in the knockdown's lying state. The
next officer took that view and was drawn lying, sliding along the ground as it walked. Fix:
`PersonView.reset_body()` clears the knockdown, actions, injury and fade, and every reuse calls it
(`Fighters`, `PeoplePool.take`, `StreetReactions`). A fighter who dies keeps its figure as a body
where it fell. It stays 45 s and fades over 2.5 s, at most 10 at once (the oldest fades first),
and only the first 3 s of the fall are animated before the pose is held. Street walkers and crowd
adults who die do the same. A dead walker's agent then comes back far off, out of sight, as a new
person; a crowd spot stays empty for 10 minutes.

## G-1012: Police response by stars, within phone caps (4 Dec 2026)
`PoliceResponse` holds the table by star level (0 to 5):

| | 0 | 1 | 2 | 3 | 4 | 5 |
|---|---|---|---|---|---|---|
| Cars | 0 | 1 | 2 | 3 | 4 | 5 |
| Officers on foot | 0 | 2 | 3 | 5 | 8 | 10 |
| Crew per car | 0 | 2 | 2 | 2 | 3 | 3 |
| Firing at once | 0 | 0 | 0 | 3 | 4 | 5 |
| Wave every (s) | – | – | – | 12 | 9 | 7 |
| Wave size | – | – | – | 2 | 3 | 3 |

- From three stars every officer carries a gun: pistols at three; pistols and a shotgun at four;
  pistols, shotguns and SMGs at five.
- From three stars, while fewer officers stand than the level wants, waves on foot come from a spot
  32–55 m off that the player cannot see.
- A roadblock's crew gets out within 45 m of the player.
- Officers more than 140 m away and out of sight are recalled.
- The quality presets cap all of it: cars 2, 4 and 5; officers on foot 6, 8 and 10 (Low, Medium,
  High).
- There is no helicopter or army: neither exists in the game.
- The old caps (3 cars, 4 officers) are gone, and the tests that held them now check five and ten.

## G-1013: Armed officers take cover, flank and fire in turns (4 Dec 2026)
An armed police officer is handled by its own branch of `Combat` (`PoliceTactics`):
- It looks for the player every 0.15 s and rethinks every 1.4 to 2.2 s.
- Hit within 1.2 s, or below half health half of the time, it runs to cover: the nearest point 3 or
  5.5 m off, in eight directions, that the player cannot see.
- Otherwise it makes for a flank slot round the player at its gun's range (pistol 10 m, shotgun
  6 m, SMG 13 m), on a side set by its id, and strafes when it gets there.
- Out of sight it closes in round walls.
- Only the nearest `PoliceResponse.shooters(stars)` fire, with the same accuracy formula as before.

## G-1014: The dead drop their weapon (4 Dec 2026)
A fighter who dies with a gun or a bat leaves it on the ground (`DroppedWeapons`): a pistol holds
12 rounds, a shotgun 6, an SMG 30. It lies there 90 s, at most 8 at once, and is drawn within
60 m. Walking over it on foot within 1.6 m picks it up: a toast through the i18n keys
`toast.picked_*`, and the arsenal is saved. These pickups are separate from the fixed weapon spots,
which still come back after 240 s.

## G-1015: Some civilians fight back; witnesses call the police (4 Dec 2026)
A grown person struck who keeps their feet fights back with the chance of their courage:
- By sex: men 0.18, women 0.03.
- By work: shopkeepers 0.6–0.65, guards 0.8, labourers 0.55, drivers and vendors 0.3–0.45.
- Against a gun in the player's hand, a quarter of that.
- The roll is fixed per person, so the same person always decides the same way.

A bystander with courage 0.55 or more may step in for someone struck nearby, but never against a
gun or a vehicle. The person is lent to the fight (`CivilianDefenders`):
- They become an ordinary `Combat` enemy in a group of their own, with the health they had left.
- Shopkeepers, guards, labourers and vendors grab a bat; everyone else uses their fists.
- They are drawn as themselves.
- They give up when the player is 28 m off or nothing has happened for 25 s, and go back to the
  street where they stand.
- At most 2 at once.

A killing calls the police: `pedestrianKilled` is seen when a bystander is within reach (and always
for a defender or a station passenger). Gunfire makes walkers within 22–26 m run, and a killing
makes everyone within 22 m run for 12 s.

## G-1016: Station passengers follow the same rules (4 Dec 2026)
Platform passengers use the same health table, the same bands and the same fighting back as the
street. One killed reels with the blow, lies where they fall, never gets up and is taken off the
platform after the body's stay and fade. The figure is drawn lying however often the pool hands it
out again. A passenger who fights back is taken out of the crowd and fights on the platform's
floor.

## G-966: Colour grading by time of day (`ColorGrade`) (4 Dec 2026)
The owner asked for a much more cinematic look ("something like GTA level"). The cheapest lever
with the biggest effect is the grade, because the tonemap pass already runs every frame. ACES by
day and AgX at night (G-766) stay. On top of them, `ColorGrade` keys a split tone by hour:
- a shadow tint and a highlight tint;
- a black lift;
- contrast and saturation.

The looks by hour:
- golden hour: cool blue shadows and warm light;
- noon: slightly lifted warm blacks and less colour than the golden hour, a hazy tropical noon
  (a first, stronger lift washed the 13:30 screenshots out, so it was lowered);
- dusk: teal shadows and orange light;
- night: blue-teal shadows, amber highlights and more saturation, the neon-sodium night.

Rain blends towards a cool grey overcast by day. At night it adds more saturation instead, for wet
streets.

`CityEnvironment` turns the grade into a 256 x 1 per-channel curve,
`Environment.adjustment_color_correction`, which costs three reads of a tiny texture per pixel. It
also sets the adjustment's contrast and saturation. The curve is rebuilt only when the grade moves,
which is at most every half game minute. The night keeps its lift and stays near the old contrast
(test), because the owner found the night "too dark to play" on 28 Nov. All three presets have it.

## G-967: A sky with clouds, a sun halo and sun glare in the haze (4 Dec 2026)
- **Clouds.** `sky.gdshader` gains cumulus on a flat layer. Their tops are lit by the sun's colour,
  their undersides are blue-grey, and their edges turn silver towards the sun. The cloud layer
  fades into the horizon haze. Cover builds from 0.34 in the morning to 0.44 at noon and is
  overcast in rain. The clouds drift; their position is updated twice a second, so no step shows.
- **Texture.** The clouds read one 256 px seamless noise texture that the engine makes at start on
  a worker thread. It is not a file, so it costs nothing in the APK.
- **Cost by preset.** Medium reads the texture once per sky pixel and High twice; Low has no cloud
  layer.
- **Halo and glare.** A forward-scatter halo brightens the sky round the sun. `fog_sun_scatter`
  lights the haze towards a low sun (0.18 x the look's glow strength, none at night or in rain).
  Both are a few ALU operations in passes that already run.

## G-968: The lens: vignette, film grain, heat haze and sun shafts (`LensPass`) (4 Dec 2026)
A canvas layer at -1, over the 3D view and under every HUD layer.
- **Low:** no layer, no shader and no pass.
- **Medium:** `lens_overlay.gdshader`, a vignette in one blended pass with no screen read.
- **High:** `lens_screen.gdshader`, one pass over a copy of the screen. It draws:
  - **heat haze:** a shimmer in a band just under the horizon, 11:00–16:30, dry weather only;
  - **sun shafts:** the bright pixels round a low sun smeared towards it (GPU Gems 3 ch. 13, 12
    taps), only while the sun is low, clear and on screen or near it;
  - the vignette and a fine grain.

`CityEnvironment` projects the sun and the horizon onto the screen from the camera's field of view.
It does not use `unproject_position`, because that gave wrong coordinates in a SubViewport without
a size of its own.

## G-969: Night bloom and High's wide bloom (4 Dec 2026)
Glow blends with Screen instead of Soft light, because soft light barely lifts a dark pixel, so
lamps had no halo. At night the threshold drops from 1.15 to 0.82 and the intensity rises from 0.25
to 0.5. The lit windows, the shop glow and the head and tail lights then bloom. High mixes in glow
levels 2 to 5 for a wide, soft bloom; Medium keeps the engine's default levels; Low has no glow
(G-871).

## G-970: High's two shadow cascades, sky reflections and the clear coat on car paint (4 Dec 2026)
- **Shadows.** High's sun shadow uses two blended PSSM cascades to 60 m (first split at 25 %),
  where it used one 40 m orthogonal map. Low and Medium keep one orthogonal map.
- **Sky reflections.** High turns on sky reflections (`REFLECTION_SOURCE_SKY`, 32 px radiance), so
  wet roads, puddles and car paint mirror the sky.
- **Clear coat.** `CarPaint` gives every shared paint material (`VehicleModel._painted`) a clear
  coat (0.85, roughness 0.12) on a slightly smoother, slightly metallic base. It is on at Medium
  and High and off at Low, where the material is exactly as before.
- **Screen-space effects.** SSAO, SSIL and SSR are switched on at High only where the renderer
  draws them: Forward+, and Compatibility for SSAO. The game's Mobile renderer has none of the
  three, so on phones they stay off.

## G-971: Road grain and standing water on wet roads (4 Dec 2026)
- **Grain.** `assets/city/textures/road_normal.png` is a 512 px tileable normal map derived from
  Poly Haven's CC0 `asphalt_02` photograph (`tools/textures/road_normal.py`: high-pass, then
  slope). It is VRAM compressed as a normal map. The ground shader tilts paved pixels with it on
  Medium and High (the ground detail switch), so the sun's glint and the wet shine break into grain.
- **Standing water.** In the rain, value-noise patches a few metres across go nearly mirror-smooth
  (roughness 0.04) and a little darker. Water fills the grain, so the pools stay flat. Nothing
  extra runs on a dry street or on Low.
- **What it does not do.** There are no true reflections of buildings or lamps. That needs SSR or
  reflection probes, which the Mobile renderer does not have or that would cost six scene renders
  per update.

## G-990: Vehicle body health, fire and the burned-out wreck (4 Dec 2026)
The owner's playtest asked for a car to take 5 to 10 hits by kind, then smoke, then flames from the
bonnet, then an explosion or a burn-out, with the driver warned and hurt if they stay. It replaces
the old damage (two stages from a running total in km/h, and fire on every hard hit).
- **Rules.** `VehicleHealth` is pure: 100 health. A hit costs `(75 / hits) x (severity / 35)^2`
  (energy, not speed) and nothing below 8 km/h. The stages are dented below 95, smoking below 55,
  burning at 25 or below (it then drains over `burn_seconds`), and the wreck at 0. A single hit
  never takes a sound body past the start of the fire.
- **Data.** `hits`, `burn_seconds` and `explodes` sit per kind in `vehicle_types.json`
  (`durability`), and variants may override them (police 8, trucks 10, sport bike 5). They are
  estimates for play.
- **Who runs it.** `Vehicle` and `TrafficVehicleView` own a body. `DrivingWiring.step_bodies` steps
  only the damaged ones (group `damaged_vehicles`) and turns their events into smoke, fire, the
  explosion, toasts, sounds and the fade. `Driving` hurts a driver who stays in a burning vehicle
  and throws them out at the end. `TrafficDamage` holds a burning traffic agent and hands it back
  once faded. `PoliceWiring` puts a burned police car away.
- **Effects budget.** The effects are the existing pools: 4 smokers, 4 burners and 48-piece fire
  and puff MultiMeshes. The extra cost is nothing new per frame.
- **Rejected.** Per-part damage (doors, wheels): no models for it, and it would cost more draw
  calls on the phone.

## G-991: Street furniture that gives way (4 Dec 2026)
The owner reported that a car hitting a street light stops dead and cannot get past it. Poles and
props were boxes in each chunk's merged static trimesh, so nothing could give way.
- **Collision.** Lamp poles, power poles, mapped bollards, chevron posts and the shop props are
  boxes of one `BreakableBody` (a `StaticBody3D`) per chunk. Each has a kind, a mass and a
  `break_kmh` (`Knockables.KINDS`, estimates).
- **The hit.** The vehicle reads the item from the contact's shape. At or above `break_kmh` the
  item's box goes off at once and the vehicle carries on with the momentum the two share (it keeps
  `m_v / (m_v + m_item)` of its speed). The mass also shares the damage.
- **The look.** Nothing simulates while standing. On a knock, `StreetKnocks` (app):
  - collapses the item's vertices in the chunk's objects mesh
    (`RenderingServer.mesh_surface_update_vertex_region`: no rebuild, no extra draw call);
  - drops one loose `RigidBody3D` copy on no collision layer (at most 8, 25 s each);
  - puts the lamp out (`EnvironmentWiring.lamp_out`), throws sparks and plays the light crash
    recording.
- **Persistence.** Knocked items stay down while the game runs: they are re-applied when a chunk is
  shown again, but not saved.
- **Solid things.** Trees, walls, shelters, crash barriers, high masts and sign posts stay solid and
  damage the vehicle.
- **Measured** with `tests/tools/knock_cost.gd`: six cells, 9 to 35 items each, rounds 2 and 3.
  Off, then on: build 3967 ms, then 3738 ms on one thread; adding the bodies on the main thread
  23.6 ms, then 22.1 ms (worst body 1.24 ms both); 120 physics steps with a box driving through
  270 ms, then 273 ms. No difference above the noise of a PC with other jobs running.

## G-992: Traffic vehicles never stand inside each other (4 Dec 2026)
The owner saw an auto drive inside a police car. The causes found with `tests/tools/ai_audit.gd`
were:
- the AI's look-ahead ignores vehicles beside it (merges);
- backing up to pass had no rear check;
- police cars drive their own lines and were given to traffic as two 1.1 m circles, which left the
  nose and tail out;
- kinematic bodies do not collide with each other.

The fix:
- **Separation.** After every step, `AgentSystem.separate` parts every overlapping pair of
  vehicles (exact box test, 0.15 m gap, up to 3 passes, pairs found by 16 m squares; the quick
  distance test uses the boxes' diagonals, since corner-to-corner overlaps further apart than the
  half lengths were missed at first). The one behind moves back along its
  heading by at most 0.35 m a step, or aside by at most 0.25 m when they are side by side. A
  vehicle reversing into another moves forward, and a held vehicle (a wreck, a carjack) is never
  moved. Vehicles are first pushed out of obstacles of a vehicle's size (the player's car, parked
  cars, police cars), against the true circle, so a vehicle edging out round a parked car's corner
  is not pushed back; a vehicle with one right behind it is not the one of a pair pushed back (the
  pair and the parked car pushed it back and forth for good). People are left to the path check.
- **Rear check.** A vehicle no longer backs up when another stands within a metre behind it.
- **Police cars.** A police car is given to traffic as circles along its whole length, brakes for
  traffic boxes in its path and backs out of any it overlaps (`CityLife.traffic_clear_ahead`,
  `PoliceWiring._keep_off_traffic`).

**Measured** with `tests/tools/ai_audit.gd`, 5 game minutes at 18:00, steps (of 9000) in which
two vehicles' boxes overlap, separation off, then on:

| Run | Overlap steps | Stuck vehicle s | Junction blocked s | Zebra blocked s |
|---|---|---|---|---|
| Start, pools 34/34 | 310, then 0 | 0, then 4 | 67, then 190 | 2, then 24 |
| Start, pools 60/34 | 45, then 0 | 220, then 17 | 558, then 214 | 242, then 0 |
| The merge at (10, -59), pools 60/34 | 8449, then 0 | 1137, then 1397 | 544, then 538 | 666, then 1211 |

**Side effect.** Vehicles that used to drive through each other now wait. At the junction by the
start (12.9, 22.2), which already blocked for 67 s without the separation, one vehicle stood 190 s
in the last run. At the merge, vehicles stood longer on its zebra. The flow at these two jams is
worse, while the denser start run is better. Runs with small code changes moved these numbers
by tens of seconds.
The merge's long jam (suggestions, 27 Nov) is still there: vehicles now wait apart instead of
inside each other. `tests/tools/separation_cost.gd` (60 vehicles, 3 x 3 grid): about 2.9 ms a step
off, 3.3 ms on, measured on a PC with other jobs running (noisy). The AI steps on a worker thread. `AgentSystem.separation` and the audit's `--no-separation`
flag turn it off to measure. The audit also prints `vehicle_box_overlap_steps`, from the exact
test. Its older `vehicle_overlap_steps` looks along one box only and counts corner-to-corner passes
at junctions that do not touch.

## G-1020: A start-up log on the phone, `user://boot.log` (4 Dec 2026)
The owner reported that the game does not load on the phone, and nothing on this PC can run the
Android build (no SDK, no device). So every start now writes `user://boot.log` (`BootLog`), one
flushed line per stage: the time since the engine started, free memory, the game's memory, video
memory, and the stage. The first line names the device (model, CPU, memory, GPU, renderer, driver,
screen). The log of the start before is kept as `boot.prev.log`. Stages: the five steps, the
sub-stages of step 3 and step 4 (city scene, streets round the start, player, traffic and people,
parking, combat, transit, places with their home models and stall people, animals, road works),
the shader warm-up, the title spot and the state changes. The 5 s heartbeat writes "still running
after N s (last: …)" and shows the same on the loading screen; it now also runs through the shader
warm-up and the title spot, where every segment is already lit. The watchdog writes "no frame for
N s" when the main loop stops. The title's SETTINGS has a "Start log" row that copies both logs to
the clipboard, so the owner can paste them without adb.

## G-1021: A start after an unfinished one is a safe start (4 Dec 2026)
`BootGuard` writes "loading" to `user://boot_state.cfg` before any work and "ok" at the title or play
("failed" at the failure screen, which the player saw). A start that finds "loading" knows the one
before crashed, hung or was killed while loading. On phones (and on desktop with `-- --boot-guard`)
that start is safe: Low is held for the run, the title stays at the player instead of streaming a
faraway spot, the loading film holds still (no animation while loading, chennai-game-design §4), and
an amber note on the loading screen says where the last start stopped. The guard runs everywhere;
its effects only on phones, so tests and desktop runs are unchanged.

## G-1022: Compatibility renderer after two unfinished Vulkan starts (Android) (4 Dec 2026)
`project.godot` names `user://renderer.cfg` in `application/config/project_settings_override`. From
the first unfinished start on Android, `BootGuard` writes that file asking for `gl_compatibility`
(the base key and the `.mobile` feature key, which wins on phones), and removes it again if the safe
start reaches the title. So the renderer changes only after two starts in a row did not finish on
the Mobile renderer; the start on OpenGL says so in a note. Godot's own
`rendering/rendering_device/fallback_to_opengl3` (on) covers phones without Vulkan; this covers a
Vulkan driver that starts and then fails, as the lavapipe deadlock in step 3 did on CI. On Android
the title's SETTINGS also has a "Graphics renderer" row to choose OpenGL or Vulkan by hand. The
override file switching the renderer was checked on desktop only (`.pc` and base keys); it is not
yet checked on a phone.

## G-1060: Traffic follows the game clock: volume, mix, speed and road weights as one table (4 Dec 2026)
The owner asked for traffic by time of day. `src/ai/traffic_hours.gd` (`TrafficHours`) is the table, in the
style of `NpcRules`: `VOLUME` (share of the pool out: 0.10 at 02:00-05:00, 0.90-0.95 at 08:00-09:30,
0.64-0.66 at midday, 1.0 at 17:30-20:00, 0.22 at midnight), `MIX` (role shares at key hours, linear between:
bike, auto, car, taxi, goods, bus; lorries 34 % of what is out at 03:00 and 1-2 % at the peaks, buses 2 % at
03:00 and 11 % at 08:30, two-wheelers the largest role at both peaks), `SPEED` (night roads 15 % faster),
`MAIN_SPEED` (main roads crawl at 0.70-0.78 of their pace at the peaks), `ROAD_BIAS` (each stretch's
class-and-shops weight raised to 1.05-1.45: the arterials fill at the peaks, the lanes stay quiet) and
`ARTERIALS` (Anna Salai, GST Road, OMR / Rajiv Gandhi Salai, ECR, Poonamallee High Road and others, matched
by the OSM name only where a road has it; x1.8 at the evening peak). `TrafficDensity.traffic` now reads
`VOLUME` (the old curve's 25 % at night became 10 %, on purpose; `test_ai_traffic` updated).
- Who is out: the pool and its views stay as they are (one model per agent, made while loading), so the mix is
  made by choosing *which* agents are out (`AgentSystem.set_kind_weights`): each kind's share of the count by
  largest remainder, a kind with fewer agents than its share sends all it has, those already out come first
  (nobody is swapped for nothing). Without weights the first ids are out, as before (tests, tools).
- No pop-in: counts and mix change continuously (re-read every 2 s), extra agents are put away only beyond the
  retire distance (60 m traffic, as before), new ones appear in the spawn ring (50-170 m). The first fill at
  loading now uses the game's hour, not noon (`AiPopulation.adopt(..., hour)`).
- Junction turns lean to the heavier stretches (`AgentSystem.turn_bias` 0.6 on the hour's weights), so the
  main roads keep their traffic instead of it draining into lanes.
- A preset's traffic cap now limits the place's peak and the hour scales below it (`AiPopulation._apply_levels`):
  before, Low sat at its cap of 18 from 07:00 to 22:00 wherever the pool's share was above 18; now it has the
  quiet midday and the empty night too, and still reaches its cap at the evening peak.
- TRAFFICHIGH (`CheatEffects.set_traffic` with cap -1) also sets `CityLife.traffic_rush`: the evening peak's
  volume at any hour; TRAFFICLOW and TRAFFICNONE end it and cap as before.
- Not done: festivals; school buses (no school-bus model; the morning bus share stands in); bus-route buses
  (G-214 `RouteBuses`) still run whatever the hour says; the pool holds 2 lorries and 2 taxis of 34, so the
  night's lorry share is capped by what the pool has (2 of 3-9 out).

## G-1061: More people everywhere, by preset and by hour; people wait at the bus shelters (4 Dec 2026)
- Presets: walkers 16 / 30 / 44 (was 14 / 24 / 34), figures drawn 14 / 30 / 44 (was 12 / 24 / 36), a new
  "crowd" density 1.15 / 1.4 / 1.7 against the TD-31 estimates. `CityLife.WALKER_POOL` 44 and `FIGURE_CAP` 44
  (High is the whole pool, as before). Low gains the least.
- `CrowdField`: every square has a second layer of spots made the same way (other seeds), taken by rank as
  far as `density` goes past 1; the first layer keeps the seeds it always had, so at 1 everyone stands where
  they stood before, and the hour still thins both layers. A strolling spot is a couple side by side in step 22 % of
  the time; a talking spot has one or two others facing them half the time (same rank: they come and go
  together). Within 35 m of the player a spot keeps whether it is taken while the clock runs on (nobody
  appears or vanishes in front of the player); a jump of the clock or a new density lets it change.
- Bus shelters: `CityLife` hands the shelters of built tiles within 320 m (`StreetFurniture.Shelter`, G-930)
  to the crowds every 4 s; each shelter has ten places (four under the roof in front of the bench, six beside
  its ends, two of them talking), filled in order by the hour's share (`STOP_WAITING`: rush hours full, small
  hours empty) times the density. Places on a carriageway or in a building are dropped. Adults only.
- Children: none added. School children were asked for "only where nothing can hurt them"; crowd people can
  now be knocked down and killed (G-1010..G-1016), so no new place qualifies; the families at stations and on
  the sand (G-18) are unchanged.
- Not done: sitting on the shelter benches (needs per-person seat fits as `BenchSitters`), pavement sleepers at
  night (a lying figure reads as a body), vendors, phone poses chosen by the crowd (the idle variants may show
  them), more people in the places layer's parks and shops and on the railway platforms (their own counts).

## G-1080: The player can be any adult of the cast (4 Dec 2026)
- Before: the player was always the Three.js player (`assets/people/legacy/player.glb`), drawn 1.75 m tall;
  `PlayerController.load_figure(manifest, person)` could already load a cast person (G-63) but nothing used it.
- `PlayerCast` (`src/player/player_cast/`) lists who the player can be: the hero (the old player) first, then every
  **adult** of `assets/people/people.json` (`child` false, age `young`/`middle`/`elderly`, 18 or over): 60 people,
  35 men and 25 women, men and women in turn. Children (6) and teens (4) are never offered: the player fights, is
  shot at and drives (AGENTS.md, brief §6; teens are kept out of combat casting by docs/characters.md).
- The figure swaps live: `HumanFigure.load_model` keeps drawing the old model until the new one is retargeted
  (worker thread), then frees it. A weapon in the old hand is dropped from `held_node` there (never a freed node)
  and `CharacterWiring.swap` attaches it to the new hand; the aim, carry and grip poses bind to the new `PoseRig`
  on their next step (they re-bind when the rig changes). A carried box stays (its prop is the figure's child).
- A cast model's `Body_LOD1` was drawn over `Body` by `HumanFigure` (fare passengers since G-634, and the player
  now): it is the far mesh from 30 m (`HumanFigure.LOD_DISTANCE`), without shadows, and the soles and height come
  from `Body` alone.
- Swapping is allowed only on foot: not in a vehicle or on a train, not swimming, not knocked down, not mid-blow
  or kick (`CharacterWiring.lock_reason`).
- Tests: `tests/scene/test_player_characters.gd` loads every selectable character and runs every gait, the clip
  blows, kick, guard, flinch, crouch, limp, backwards, a pistol aim and a car's driver seat on each.

## G-1081: Player heights within 1.60-1.86 m (4 Dec 2026)
- A character is drawn at its manifest height clamped to `PlayerCast.PLAYER_MIN..PLAYER_MAX` (1.60-1.86 m). The
  cast's adults run from 1.51 m to 1.83 m; scaling every one to 1.75 m (the old rule for the player) made the
  shortest women 16 % larger than built. The clamp keeps the shortest within 6 % of their own size while the
  driver's seat (hips at `PlayerRiderLink.HIP_HEIGHT`), the grips, the aim and the camera stay in reach; the
  collision cylinder stays `PlayerController.HEIGHT` (1.75 m) for everyone.

## G-1082: Outfit colours by a hue shader, no new textures (4 Dec 2026)
- `PlayerCast.apply_tint` replaces the `Outfit` material of the player's model (and the preview's) with
  `outfit_tint.gdshader`: the StandardMaterial3D's look (albedo texture and colour, roughness, metallic, alpha
  scissor, both sides) with the hue of saturated pixels turned and their saturation and value scaled. Grey,
  white, black and khaki pixels (hair cards, white shirts, veshtis) keep their colour; the `Skin` material is
  never touched. Five sets: the original and four (`PlayerCast.TINTS`).
- The colour is judged and turned in display (sRGB) space; khaki, tan and beige (hue near 40 degrees,
  saturation under about 0.5: the police and auto-driver uniforms measured 0.40-0.48) are kept, so a uniform
  never turns lime green (seen in the first screenshots).
- One extra shader for the player only (a first-use compile when a colour set is first shown; not warmed at load).
- Weak: the shift turns every saturated colour of an outfit together (a saree's border with its body); a white or
  khaki uniform barely changes.

## G-1083: CHARACTER: from NEW GAME and the pause menu (4 Dec 2026)
- `CharacterScreen` (`src/ui/character_screen/`): a turning 3D preview (camera and lights orbit the standing model
  in its own `SubViewport` world), name, role and age, a line about the person, five colour swatches; a grid of
  cards (at least 150 x 56, as many columns as fit), BACK, and START (from NEW GAME) or CHOOSE (in play). It draws
  an opaque backdrop and turns the main viewport's 3D off while open, so only one 3D view renders.
- The title: NEW GAME with `TitleMenu.pick_character_on_new_game` (set by `CharacterWiring`) emits
  `character_requested`; START calls `start_new_game` (forget the progress, play). The pause menu: a CHARACTER
  plate beside PHONE and JOURNAL; CHOOSE swaps live and resumes; in a vehicle the screen browses but CHOOSE is off
  and says why. Back closes it first (`Main.go_back`).
- The preview loads one model on demand (threaded) and frees it on the next pick and on close: a cast model with
  its own baked `idle`, the hero (no clips in its file) as a `HumanFigure` on the cached idle.
- Saved in the section `madras-player-v1` {cast, tint} of the save file; it is not a progress key, so NEW GAME
  keeps it; `CharacterWiring.load_player` puts it on the player when the game loads (an unknown id, a child or a
  teen in a save gives the hero).
- Names are original first names (none of a real person); the role and the line are written for the game. All
  Tamil is `needs native review`.

## G-1084: The LOOK cheat takes a number or a name (4 Dec 2026)
- `CheatTable` entries with `"args": {"suffix": true}` also match their code (or dialled digits) followed by more
  (`args["rest"]`); exact codes still win. LOOK (1-555-0197): alone the next character, LOOK7 / 56657 / 155501977
  the seventh card (1 is the hero), LOOKMURUGAN / 56656878426 by first name on the keypad letters.
  `CharacterWiring.cheat_pick` resolves it; the cheat runs only when a swap is allowed.

## G-1100: The driver's view: the camera at the driver's eyes, the player's own body and hands (4 Dec 2026)
- Owner request (4 Dec 2026): a real driver/cockpit view. Before this the driving camera had Chase, Bonnet,
  Helmet (two-wheelers: the eye in the rider's head with the whole figure hidden) and Top-down; the hands were
  already solved onto the grips by `SeatPose` (G-261) and followed the steering, but no view showed them from
  the driver's seat, and the train cab's inside view hid the player.
- `FollowCamera.VIEW_DRIVER` (`&"driver"`) joins the cycle after Chase on every vehicle (CAMERA button, C, pad
  View) and has its own toggle (`driver_view`: key N, pad D-pad left while driving; the lock switch on that
  button is on foot only). The kind remembers it like the other views (`ControlSettings.camera_views`).
- The eyes come from data, `src/vehicles/data/driver_views.json` (per kind, overridden per model):
  `eye_above` over the hip joints tipped by the seat pose's lean, `eye_forward` ahead of the head's centre, and a
  closed body keeps them `roof_clear` under the drawn roof (`VehicleType.roof`, from the manifest's height).
  `DriverView.of(type)` reads it; the camera puts the eyes in the vehicle model's frame, so a two-wheeler's bank
  (a share, `roll`) and a dented body's sag are felt; pitch follows the body.
- The look stick turns the head within `yaw` either way and `up`/`down` (it no longer moves the chase heading);
  after 1.5 s without a drag the head eases back ahead. LOOK BACK (held) or reversing turns the head 2.7 rad
  (over the left shoulder from a right-hand seat, the right shoulder on a bike) as the seat pose turns the body.
- The player's head is shrunk to nothing on its bone (`HumanFigure.set_head_hidden`: head, hair, eyes and
  anything skinned to it), so the camera inside it sees the body, arms and hands; the near plane comes in to
  0.05 m (0.35 m otherwise) so the hands on the wheel draw. The HUD rear mirror is unchanged (its own camera
  behind the body).
- Head room: the owner's coupes put `seat_driver` 0.1-0.14 m too high (the head came out of the roof in every
  view). `VehicleManifest.fit_headroom` lowers a closed cabin's driver until 0.8 m from the hip joints to the
  drawn roof, at most 0.2 m, keeping grips, pedals and hub where they are (`RidePose.seat_drop`; the GLB
  measurement subtracts it). Lowered: sport_coupe, sport_coupe_b, super_gt, compact_coupe, widebody_coupe.
- The steering hub of a model whose `steering` node is only a marker (the owner's cars) is the grips' midpoint:
  truck_a's marker sat 0.8 m ahead of its grips and the palms circled a point in the dashboard.
- Grips are measured from the hips the figure sits at (the manifest's seat across and along, not the GLB's
  `seat_driver` node): auto_chennai's node is 4.4 cm behind and its palms missed the grips by that.
- Two-wheelers' palms come from the manifest's `grips` positions when the GLB has no grip node (sport_bike,
  cruiser_bike: the copied default pose was 3-5 cm off the bar ends).
- Tests: `tests/unit/test_driver_view.gd` (eyes inside every variant, lens and reach, head room, cockpit only
  where needed, cab levers in reach), `tests/scene/test_driver_view.gd` (palms within 3 cm of the grips on 25
  variants, turned too; the view in a car, a bus, an auto and on a bike; stand and lean). Screenshots:
  `tests/tools/driver_view_shots.gd`.

## G-1101: A generic cockpit prop where the model draws no cabin (4 Dec 2026)
- The owner's cars have a `steering` marker and grip nodes but no wheel and no dashboard. `CockpitProp` builds
  an original low-poly dashboard (block across the cabin, instrument hood with two dials, centre console, column,
  rear-view mirror) and a three-spoke wheel in code: one vertex-coloured material, two meshes, no shadows, two
  draw calls. The wheel's centre is the steering hub, its radius reaches the grips and it turns about the seat
  pose's steering axis by the same angle as the palms (`VehicleModel.set_steering`), so the hands stay on the rim.
- Fitted by `DrivingWiring` only while the driver's view is drawn and freed on leaving the view or the vehicle:
  nothing on Low or in any other view. `cockpit: "auto"` asks for it when the model draws no steering wheel
  (`RidePose.wheel_drawn`); the script-built cars, buses, autos and bikes draw their own and get none.

## G-1102: Ridden two-wheelers: stand up, a turning handlebar, banking and a foot down (4 Dec 2026)
- Root cause of "the bike is still in the stand mode": the ported motorbike (`assets/vehicles/legacy/
  motorbike.glb`, a byte-for-byte copy, never edited, G-3) is one body mesh with the side stand down to the road
  (two pieces of its frame surface reaching y = 0.012 m on the left between the wheels); nothing ever hid it, and
  its handlebar was part of the body, so it could not turn and the palms (turning with the steering) left it.
- `TwoWheelerParts` splits the near model's body once per mesh by connected pieces: the stand (reaches within
  0.12 m of the road, stays under 0.36 m, between the wheels) becomes its own node, shown parked
  (`Vehicle.park`) and hidden ridden (`take_controls`) and on every traffic bike; the handlebar (pieces wholly in
  a box round the grips: bar, grips, levers, mirrors, clocks) is freed into a node turning about a 25-degree rake
  only for a bike someone rides (a few extra draw calls; parked and traffic bikes keep it merged). Far LODs simply
  lose the stand. The owner's bikes (one welded piece, no stand to the road) are left as they are and their palms
  stay on the fixed grips (`steer_ratio` 0) instead of sliding off a bar that cannot turn.
- Bank: the balancing lean atan(v * yaw rate / g) times 0.9, at most 0.5 rad, replaces steering times speed
  (which stayed near upright at speed). Ridden and slower than 1.2 m/s the rider's left foot goes to the road
  (`SeatPose.foot_down`, `ground_foot`) and the bike rests 0.07 rad onto it.
- Traffic two-wheelers bank from their speed and turn rate (`TrafficVehicleView._bank`) and the rider leans
  with the bike (`driver_transform` through the model); stopped, they stand upright with the left foot down
  (`CityLife.driver_seat(type, foot_down)`). The headless mesh split is off unless a test turns it on (the dummy
  renderer's mesh store is not thread-safe while the city builds chunk meshes).

## G-1103: The train cab's driver's view (4 Dec 2026)
- In the cab's inside view the player is no longer hidden: `CabDriver` seats the figure at the desk with the
  right hand on an original master controller lever that tilts with the notch (EMG back to full power forward)
  and the left on the vigilance handle, hides the head and puts the camera at the eyes (`driver_views.json`
  `train`). The levers are two small meshes on the `CoachInterior.cab` desk, children of the interior shell.
  Leaving the view or the cab restores the head (only if `CabDriver` hid it).

## G-1120..G-1126: The overhead line and the raised pantographs (4 Dec 2026)
- **G-1120** The world data has no electrified, voltage or mast tags (`rail.json` holds tracks of kind main/service,
  lines and stations), so every drawn track piece except tunnels (not drawn) is treated as electrified, as the
  suburban, express, MRTS and Metro lines are in reality. Chennai Metro and the MRTS use 25 kV AC overhead (not a
  third rail), so all lines share one style: contact wire 5.5 m above the rail top (`RailGeometry.CONTACT`).
- **G-1121** `RailGeometry._ohe`: masts every 50 m (`MAST_EVERY`) on the side with room (on the viaduct deck 2.2 m
  from the centre), cantilever arm and brace; a LEVEL contact wire with a 0.2 m zig-zag stagger; a messenger wire at
  6.9 m at each mast sagging in a parabola to 0.3 m above the contact wire at mid-span; droppers every 10 m. Wires are
  sampled every 10 m along the piece with its heights, so they follow curves and viaduct heights as the track does.
  The wire strips are 10 cm (contact) and 7 cm (messenger) wide so they read at the 220-450 m draw distances.
- **G-1122** Portal gantries: where both sides of a track are blocked by neighbours (the middle tracks of three or
  more), two masts stand outside the outermost tracks, a cross-beam above the messenger wire, hangers to the wires.
- **G-1123** Cost: one surface (one draw call) per chunk's overhead mesh, `RailMaterials.ohe` (the track material plus
  a little emission so wires read at night), shown within 220/320/450 m (Low/Medium/High). The Low preset keeps masts,
  cantilevers and the contact wire only (`lite`), under 60 % of the full line's triangles; it no longer draws nothing.
- **G-1124** Flyovers: `RailIndex.deck_probe` (`RoadHeights.surfaces_at`, worker-safe) tells the builder where a raised
  road deck lies over the line; where its underside (surface minus `DECK_THICKNESS` 1.3 m) is lower than the mast tops
  the wires and masts stop short (the samples on both sides of the deck are dropped).
- **G-1125** `Pantograph`: an original procedural single-arm pantograph, head top at the contact wire height, drawn as
  one MultiMesh per car type in `TrainsView` (LOD 0 and 1) on the EMU motor cars, the WAP-7's trailing end (only one
  is raised, as in service) and the Metro's motor cars; the scripted cars' lowered pantographs are dropped from moving
  trains (`TrainModels.load_all`), standing scenery is unchanged.
- **G-1126** Tests: `tests/unit/test_rail_overhead.gd` (mast spacing, wire height, sag, one surface per chunk, triangle
  budget, Low cap, viaduct height, portal, pantograph head height, flyover). Screenshots: `rail_shots.gd --shot=ohe`
  (day, `--hour=21` for night) and the cost measurement `--shot=ohe_cost`.

## G-1140: People and vehicles never overlap (5 Dec 2026)
The audit counted walkers inside vehicles after G-1060/G-1061 (46 steps at the start at 18:30 on High and
Medium, 28 at Mambalam on Low, 6 with seed 9), where 16 earlier runs had none. Every case the audit's new
notes caught was a vehicle turning at a junction or a corner into someone standing or walking at the corner
(on the road's edge, G-702, or on the crossing), beside its front corner: a vehicle looked for people only
along its nose, a walker only along its own way, so neither saw the other until they touched. It was always
possible; more walkers (34 to 44) and the junction lean (G-1060) made it happen in the measured minutes.
- Walkers keep out of the way of moving traffic (`AgentSystem.traffic`, `WARY_*`): where a vehicle's box
  will be within 1.3 s (run on along its heading and along the way it steers, `Agent.aim`, widened by
  0.45 m at the sides and 0.3 m at the ends), they step back out of it (1.5 m/s, never into a wall) and wait;
  about to walk into such a path (0.7 m ahead) they wait at the kerb. A vehicle coming up behind on the
  walker's own line is only stepped away from (it waits behind them, as before): no stop-go dance.
- Turning vehicles stop for people in the way they steer, not only along the nose, and a vehicle stopped for
  a person does not swing its nose round into them.
- After every step a walker still inside a vehicle's box (widened by 0.3 m at the sides, 0.2 m at the ends)
  is moved out by the shorter way (at most 0.25 m a step); against a wall the vehicle is moved off them
  instead and stops, as two vehicles are parted (G-992). `AgentSystem.part_from`, `AiPopulation.parted`.
- A bus pulled in at its stop (or anyone pulling over for a siren) keeps its kerb side on the carriageway
  (`_pulled`): a bus at a stop stood up to 1.3 m over the footpath, where the shelter's people wait.
- Walkers are not put down where their verge is shut and their line is the road's edge (inside the
  carriageway), and the first fill no longer puts walkers on vehicles just placed.
- Crossing: walkers still cross at junctions and zebras as before (`TrafficSignals` holds traffic for people on
  a zebra); the waiting at the kerb above is the yielding rule. Not done: crossing only at zebras where a
  junction has none (the walk graph turns at every junction).

## G-1141: Walkers and strollers out of buildings (5 Dec 2026)
- The cause at the start (17.4-19.9, 29-40): a walker on the road's edge beside a house that reaches into
  the verge stepped back up to the verge as soon as the point it steers for (2.5 m on) was free, and cut
  diagonally through the last metre of the wall. The verge now counts as shut 2.5 m behind as well as here
  and ahead (`_lane_of`).
- A walker's step that would end inside a building it was not in is undone, that bit of the verge is marked
  shut (`_shut_verge_at`) and after 1 s of bumping they turn back (`BUMP_TURN`). Answers are remembered per
  0.5 m square (`_solid_at`), forgotten with the verges.
- Crowd strollers (`CrowdField`): the whole stroll, both ways, is checked every half metre against walls and
  other carriageways (`_free_stroll`) and shortened (a couple keeps the shorter of the two); a spot was
  checked at its middle only and a stroll at the start went into the house above.

## G-1142: Walkers are put down out of the camera's sight (5 Dec 2026)
`CityLife` hands the camera's place and look to the AI between steps (`AiPopulation.set_view`). A walker is
not put down inside the view's cone (half angle 60 degrees, wider than the phone's view), nor nearer the
player than the ring's 18 m, except while the streets are first filled at loading. After 30 failed tries a
place in the cone further than 60 m from the camera is taken (the haze and the size hide it; the audit
counts those apart, `walker_spawns_in_view_far`).

## G-1143: The audit's player stands on the footpath (5 Dec 2026)
`ai_audit.gd` put its player on the nearest road point, in the middle of the carriageway. People are never
driven round (`PASSABLE_MIN`), so the traffic behind them queued for good: the 3-7 "stuck vehicles" at
Mambalam (all within 9 m of the spawn, obstacle ahead) were that queue, not the traffic. The player now
stands 1.2 m beyond the kerb (`--player=road` for the old place); the audit also gives the camera (4 m
behind the player, along the road), counts walkers put down in view, crowd people inside vehicles and
buildings, walkers parted after a step, and notes every walker-in-vehicle and walker-in-building meeting with
its cause. `--tail=0` leaves the night's extra vehicles out.

## G-1144: Route buses follow the hour; three more taxis and lorries for the night (5 Dec 2026)
- `RouteBuses` keeps out the hour's bus share of the traffic out (`TrafficHours.MIX`: 2 % at 03:00, 11 % at
  08:30), at least one while the streets are not near empty (volume 0.2 and up) and a route near is running
  by its timetable (`TransitTimetable.in_service`). Before, it was 1.5 times the pool's share whatever the
  hour, at least one. A bus sent to the player's stop is kept as before.
- The traffic pool ends with a taxi and two goods vehicles (`AgentPresets.NIGHT_TAIL`, `Settings.tail`):
  `CityLife` makes 34 + 3. The hour's mix sends them out at night and keeps them in at the peaks; the presets'
  caps (High 34) still limit the peak, so the cost is three more vehicle views made at loading.

## G-1085: Shoe heels in the sole band; short drivers slide the seat (4 Dec 2026)
- `SoleSet.SOLE_SHARE` 0.45 -> 0.65. Six cast models in trainers or shoes (young-man, college-student-m,
  doctor-f, jogger, tourist, cyclist) sank 2.1-3.7 cm at a 6.2 m/s sprint: the back of the raised heel counter
  (47-59 % up the foot at rest) turned below the sole at heel strike and was neither planted nor a candidate.
  With the band at 65 % every selectable character holds its soles within 1 mm in idle, walk, jog and sprint.
  Cost (run-time candidates per figure, `_plant` each step): hero 182 -> 191, young-man 113 -> 171, jogger
  184 -> 227, cyclist 182 -> 220, homemaker 78 -> 83; the retarget's sole set is larger too (worker thread).
- `SeatPose`: a driver on pedals whose legs cannot reach them slides the pelvis forwards up to
  `MAX_SLIDE` 0.1 m (`slide`), as a short person moves the seat up; the grips and pedals stay where they are.
  0 for anyone whose legs reach (every selectable character 1.65 m and over, tested); before, the three
  1.60 m elderly women's ankles were 6.0-6.4 cm short of the car's pedals.

## G-1145: The driver's view: windows open from inside, the hands in the frame and round the grips (6 Dec 2026)
The driver's view (camera at the driver's eyes, the player's own body with the head hidden, a generic
dashboard and wheel where a model draws none, `DriverView`, `CockpitProp`, the train cab's `CabDriver`,
the two-wheelers' stand and lean) was built under the numbers G-1100..G-1103, which exist only in code
comments; this entry is the decision record for all of it. Its first review (screenshots, 6 Dec) found
four root causes, none of them numbers to tune:
- **No closed model has see-through glass.** The owner's cars bake black windows into a double-sided
  atlas shell; the scripted buses, taxis and vans paint the palette's opaque `glass` cell on a solid shell
  whose boolean-cut cabin walls carry the livery. From the seat every window was a wall: the hatchback
  looked at the inside of its windscreen 0.22 m ahead (the dark, "tilted" picture: there was no camera
  roll, the sloping line was the windscreen's edge), the city bus at its cabin's cream-and-red front wall
  0.79 m ahead. `CabinCut` swaps the driven model's near meshes, while the view is drawn, for copies
  without (1) the triangles in the glasshouse band (`belt` below the eyes to the roof liner, inside
  `inside_width` of the body so mirrors stay) whose texel is glass (sRGB luminance under 0.108, or within
  0.04 of the palette glass colour) and never a paint surface, (2) slivers under 12 cm² there (window
  seals and chrome left as shards), (3) cabin walls facing the eyes with cut glass up to 0.35 m behind
  them (the bus's and taxi's inner skins; four sight points per triangle). Built over frames from boarding
  (3 ms a frame; 20-170 ms of work per model on the desktop GPU, cached per model and type), put on and off
  with the view. Transparent glass (the ported auto's) is left.
- **The roof was judged by the manifest's height.** The hatchback's eyes were 0.08 m under its roof liner
  (the manifest's 1.596 m is 6 cm above the drawn roof, and the roof is lower over the driver). `CabinCut`
  measures the liner straight over the eyes and how far the eyes must come down to see out under the
  roof's front edge (`sight_drop`, the auto's canopy lip); `DriverView.fit_to_cabin` keeps the eyes
  `roof_clear` under that (`VehicleType.cabin_roof`).
- **The hands were below the frame.** With a 70° lens the hatchback's palms were 37° under the eye line
  (the frame's edge is at 35°), the bus's 37°, the motorbike's 61°. The resting look down is now worked
  out from the palms: at least the data's `tilt`, more until both palms are within 72 % of the half frame,
  at most `max_tilt` (0.3 rad cars and buses, 0.42 two-wheelers and autos); still out, the eyes move back
  inside the hidden head, never behind 3 cm in front of the neck's top (0.3 and 0.08 m behind it were
  tried: the camera saw the back of the driver's own neck). The eyes ride on a level head over the leaning
  neck (`EYE_OVER_NECK`; tipping the whole height put a leaning rider's eyes 0.17 m in front of the face).
  The ported autos lean 0.4-0.45 rad, the head over the bars and the hands out of any frame: in this view
  their driver sits up (`seat_lean` 0.12, the share auto -0.05, `PlayerRiderLink.set_view_lean`).
- **A stopped bike's rest on the foot tipped the view.** Only a bank in motion is shared (from 1 m/s,
  fully from 4 m/s). Tried and reverted: carrying the eyes one physics step forward by the body's velocity.
  Godot syncs a body's transform before `_physics_process`, so the camera was already in step with the
  drawn model; the extrapolation put it 0.18 m ahead at 39 km/h (the hands and the bike's bars vanished).
  A test now compares the camera with the drawn eyes after the frame's physics, as drawn.

**Hands hold the grips (owner, 6 Dec 2026).** Measured on the real player with the wheel or bars at 0.6
of lock, the palms were 1.0-9.1 cm off the grips, and close-ups showed the hands on top of or beside
them, the grip through the palm. `SeatPose` now (a) follows a steering wheel's turn up to `MAX_HAND_TURN`
1.4 rad, beyond it the rim slides through the hands (a bus wheel at 2.4 rad took the far hand out of
reach); (b) turns the hand round the grip: the knuckles along the grip's line (a wheel's rim tangent, a
bar's or levers' left-to-right line), the fingers carrying on the forearm's way so the wrist stays
straight (at most `WRIST_MAX` 0.6 rad off it; a first try aimed the fingers across the grip and bent
the wrists 57-112°, caught by `test_poses`), the palm towards the grip (down onto a bar, in towards a
wheel's hub), its centre `grip_radius + PALM_HALF` (0.016 + 0.015 m) off the grip's line, the fingers
curled 1.05 rad a joint; (c) solves the arm up to six times, moving the wrist by the palm's miss and
keeping the best; (d) leans for the far grip too, and turns a rider's shoulders with the handlebar (0.4
of its turn, taken back off the head's own turn into the bend: the share auto's near grip came back level
with the shoulder). Result on 16 variants, chase and driver's view, turned: the palm on the grip's
surface within 0.1 cm, the knuckle line 14° off the grip's line (the model's index-to-pinky slant), the
middle finger's last joint 3.6 cm from the grip's line. The train cab's levers use their knob size
(`grip_radius` 0.026). Close-ups: `driver_view_shots.gd --only=hands`.

Tests: `tests/unit/test_driver_view.gd` (both palms and the road ahead in the resting frame for every
variant; the sight ahead clear through every closed body with the cut, the eyes `roof_clear` under the
measured liner; truck_a and truck_b are listed as a known seat defect, below) and
`tests/scene/test_driver_view.gd` (the view along the chassis with a level horizon, both palms in the
frame, the eyes not in front of the head, the cut on in the view and off after; the eyes on the drawn model
at speed; a stopped bike's view level; the hands round the turned grips in both views). Screenshots:
`tests/tools/driver_view_shots.gd` (`--only=<variant>,hands,bike,cab`).

Known weak points: on the owner's cars, looking sideways shows ragged white or red slivers of the window
frames (paint between the cut black glass); truck_a's manifest seat is on the flat bed (z -0.23; its cab is the tall part at z -3.25..-1.75, steering
marker at z -1.45) and truck_b's inside the box body (its lower, cab-height section is at the +z end, so
the model may face backwards): their driver's views show the cab from behind until the manifests are fixed (fixed by G-1146).
The cut's build is GDScript on the main thread in 3 ms slices: on a phone it may take 1-3 s after boarding
before the windows open (not measured on a phone).

## G-1146: The lorries' and low coupes' cabs measured on the mesh; truck_b turned to face -Z (6 Dec 2026)
Owner's bug list 6 Dec 2026, item 1: the stolen flatbed's driver sat on the flat bed. `promote_real.py`
estimated every raw model's `seat_driver` from its donor; truck_a's hips (z -0.23, y 0.75) were 2.1 m
behind its cab and 0.1 m under the bed's top; truck_b (a photo scan) had been oriented with its cab at
the +Z end (`owner_prep_truck_b.py` guessed the scan's front), so the game drove it backwards, the driver
under the cargo box's floor. The cabs were measured by ray probes through the shipped LOD0 meshes
(vertical rays for cushion, floor and liner; rays along Z for windscreen and seat back; a plane fit
through the steering wheel's triangles), and `tools/blender/real/cab_fix.py` (plain Python, also run by
`promote_real.py` for its ids) writes the GLB empties (`seat_driver`, `steering`, `grip_steer_l/_r`)
and the manifest fields (hip, hub, axis, foot, entry):
- truck_a: cab z -3.26..-1.80, cushion 1.03-1.07, seat back z -2.15, liner 1.78, the model's wheel
  centre (0.387, 1.178, -2.71), radius 0.15, column (0, 0.84, 0.54). That wheel is only 0.14 m over the
  cushion (a real lorry's 0.3-0.4 m): with the palms on it the driver hunched over it and the driver's
  view looked at his own shoulders. Hips (0.39, 1.08, -2.30), 4 cm into the cushion; the hub the goods
  carrier's 0.23 m over and 0.40 m ahead of the hips, on the measured column (the driver's-view wheel
  the cockpit prop draws there sits 0.13 m over the model's own wheel).
- truck_b: turned half a turn about +Y in place (`turn_180`: positions, normals and node transforms
  conjugated, wheel nodes renamed so front stays front, lamps and `marker_front` moved to the new ends,
  the collision box turned; idempotent, recorded in the GLB's asset extras). Cab z -2.75..-1.50, roof
  2.30; hips (0.5, 1.58, -1.92), hub (0.5, 1.81, -2.30) on a column (0, 0.77, 0.64). The scan's
  windows are photographed reflections and the cab interior is fused blobs: both painted dark glass in
  the atlas (`paint_glass`, boxes in the turned frame), so from outside they read as glass like the
  other owner models and `CabinCut` opens them in the driver's view (`belt` 0.75 for truck_b).
- The audit of every `notes: "seat is estimated"` model (new test below) found three more with the
  driver's head outside the cabin: sport_coupe, super_gt, sport_coupe_b had the hips (z -0.13) under
  the sloping windscreen, where the roof is 0.92-1.0 m, the eyes above the roof line. Their flat roof
  (1.15-1.24 m) starts behind the header at z +0.2: hips moved to z +0.38 and down to 0.37/0.44/0.41,
  hub 0.21 m over and 0.36 m ahead. The other 20 estimated seats are inside their cabins.
- Both lorries look down further to keep their low, flat wheel in the frame: `max_tilt` 0.42 (as the
  autos and bikes). Before: palms 32-34° under the centre of a 70° frame (limit 32°).
Not done: truck_a is about 0.75 of a real 10-wheeler (7.2 m long, 0.33 m wheels, cab ceiling 0.74 m over
the cushion), so a seated 1.75 m driver's head sits inside the roof shell (invisible from outside);
rescaling the model is a separate decision (traffic, parking, physics). The "van" dashboard prop pokes
out of both lorries' windscreens; it is only drawn while the driver's view is on, so the player never
sees it from outside.
Tests: `tests/unit/test_driver_view.gd` (the known-defect list for the two lorries removed: they pass
the normal sight-ahead check now; new `test_the_driver_sits_in_the_cab_under_its_roof`: the line from
the hips to the eyes clear of the body, a roof within 1.2 m over the eyes, a seat within 0.8 m under
the hips, the hub 0.2-0.7 m ahead; it fails on the old data: truck_a 0.01 m, truck_b 0.36 m, the three
coupes no roof); `tests/scene/test_driver_view.gd` (the hands test now puts the player back at the
start spot before each spawn: with truck_a's door at its cab the player stood inside the city bus
spawned next, which the overlap pushed back at 15 m/s).

## G-1147: Overlapping building footprints are resolved per chunk (6 Dec 2026)
Owner's bug list 6 Dec 2026, item 3. `tests/tools/building_overlap_audit.gd` (footprints as the chunk
builder reads them, pairs sharing at least 1 m² and 5 % of the smaller): round the start 91 pairs in
1,962 footprints, in a seeded sample of 80 built-up chunks 939 in 11,786; all but 3 involve the fused
datasets (Google 520 with OSM, Overture/Google 168, Google/Google 108, Microsoft/OSM 89 …): fusion (G-221)
adds other datasets' footprints "where OSM has none", but their outlines still cross OSM's and each
other's, and the city drew both, walls inside walls and coplanar roofs (a flicker source too).
`BuildingOverlap.drop_overlaps` (`src/game_world/city/building_overlap.gd`, node-free, run in
`ChunkBuilder.build` after fusion, landmarks and detail, before the clearway): OSM beats any other
dataset; a footprint 60 % inside another is a duplicate and goes; otherwise the smaller is clipped by
the larger (dropped if under 6 m²); parts whose height ranges do not meet are not overlaps. After: 10
pairs round the start (1,903 footprints), 3 in the sample; what is left straddles a chunk edge (a
per-chunk pass cannot see the neighbour's footprints). Cost 0.6-1.3 ms a chunk on average, worst
3.3 ms (desktop, worker thread). Homes are listed by OSM id and OSM always wins, so a listed home only
loses its building if it was an OSM duplicate inside another OSM footprint (3 such pairs in the sample).
Tests: `tests/unit/test_building_overlap.gd`.

## G-1148: Paved forecourts between the footpath and the building fronts (6 Dec 2026)
Owner's bug list 6 Dec 2026, item 2 ("the lands are not properly added": brown flat plots with seams
beside the road). Beside a town arterial the ground was a fixed-width footpath, then the rest of the
laterite verge ribbon with a hard straight edge, then the chunk-wide bare-earth quad up to the shop and
house fronts: a flat brown plot 2-10 m deep in front of every frontage. `RoadDetail.forecourts_for`
samples each footpath's back edge every metre and measures, along its outward normal, the distance to
the first wall of the chunk's footprints within 10 m; `GroundMeshes.forecourts` paves that gap (paving
layer, world-space texture like the footways) at its own height `Y_FORECOURT` 0.05 (between the
footways 0.043 and the lowest carriageway 0.06), 5 cm short of the wall, and adds the tops to the drawn
ground people stand on. Open lots (no wall within 10 m) stay earth. Round the start: 5,731 m² of
forecourt, 1,035 of 1,037 frontage points paved (0 before); `ground_audit.gd` after: walkers 0.1 cm
mean off the drawn ground, crowd and player 0.0 cm. Tests: `tests/unit/test_forecourts.gd`.
Weak: a forecourt stops at its chunk's edge when the wall behind is in the next chunk; a few small
laterite patches remain where a run breaks between samples.

## G-1149: Overlapping kerb and footpath runs never share a plane (6 Dec 2026)
Owner's bug list 6 Dec 2026, item 4 (flickering). `test_ground_layers` keeps two textures off one
plane but skips one texture laid twice. The footpath slabs' tops (and kerbs, kerb blocks) are textured
from each run's own length, so where two runs met or crossed their tops lay in one plane with different
pictures and the depth test showed one or the other per pixel and frame: 209.7 m² round the start
(207.5 m² of slab tops). `GroundMeshes.kerbs` now gives overlapping runs of one call different heights
(`run_lifts`: the lowest of 0, 2, 4, 6 mm not taken by an overlapping earlier run) and every other piece
of a textured-top run half a step more (the inside of a bend). After: 0.3 m². 2 mm is far above the
24-bit depth step at street distances (with the 0.35 m near plane, 1.7 mm of view depth at 100 m, while
a 2 mm rise is about 8 cm along a grazing view ray there); on a 16-bit depth buffer it would not hold
beyond ~20 m (not known to be used). The kerbs, the highest ground layer, are now 0.150-0.156 m
(`test_city_meshes` expectation updated for that). G-1147 also removes coplanar duplicate walls and
roofs. Measured with `tests/unit/test_ground_flicker.gd`; pictures at 1830x824 and 915x412 with
`tests/tools/ground_flicker_shots.gd` (its pixel metric is only indicative: animation the still frame
pair does not catch moves it by about 1 %). Not measured: shadow acne and LOD switches on a phone.

## G-1150: Entrances close together share one label (6 Dec 2026)
Owner's bug list 6 Dec 2026, item 3 (labels): at the family home "Home" (the place) and "H · Amma and
Paati" (the contact with work) were two fixed-size billboards at one height over anchors a metre apart,
drawn over each other. `MissionBeacon.entrance_labels`: an entrance within `LABEL_SHARE` 6 m of an
earlier one that shows a label adds its name there on its own line (a name is not repeated) and shows
none itself; the rings stay. Tests: `tests/unit/test_entrance_labels.gd`. Not done: the mission
beacon's own "Vehicle - 8 m" label can still cross an entrance label when seen from high above.

## G-1151: The owner's raw models never ship; a phone APK budget in the tests (6 Dec 2026)
Owner's bug list 6 Dec 2026, item 9: the debug APK was 1,385.75 MB and would not install on the POCO
M6 Pro (1.0 GB free). Root cause: `Asserts/` (the owner's 20 untouched downloads, 760 MB, git-ignored)
sits inside the project, so the editor imported every file in it, and `export_filter="all_resources"`
ships every imported resource that no `exclude_filter` pattern names. Nothing in the game loads them
(no `res://Asserts` path or uid in any shipped file; the game draws the reduced copies that
`tools/blender/real/owner_models.py` and `promote_real.py` built into `assets/vehicles/`, 11.2-11.6k
triangles for cars, 6.0k for the bikes, LOD1 2.2-3.0k, 512 px textures). The size guards only looked
under `assets/` and the legacy folders, and CI never had the folder, so CI APKs stayed small.
Their imported scenes came to 1,092.8 MB (79 % of the APK). What made them big, measured on the
imported scenes (`ArrayMesh` and texture count per scene): textures embedded as Basis Universal per
material slot (`gltf/embedded_image_handling=2`): the hatchback source has 28 images, mostly 4096 px,
used by 79 material slots, which import as 78 textures of 896 Mpx in all, about 360 of its 394 MB;
the cruiser bike 27 textures of 4096 px (453 Mpx), about 247 of 265 MB; the station shop is 182
triangles and 4 textures of 4096 px (24.9 MB). Then meshes of 0.2-1.5 million triangles with tangents,
generated LODs and a shadow mesh each (hatchback 1.02 M triangles: 33.9 MB, of which the shadow meshes
12.7 MB and the LOD indices 5.4 MB; sedan source 1.47 M: 52.1 MB). No vertex colours; UV2 only where
the source has one (`light_baking=1` makes none).
Fix: `Asserts/*` is in the `exclude_filter` of all three presets, and `Asserts/.gdignore` (committed
through a `.gitignore` exception) keeps Godot from importing the folder at all (it also saves the
1.1 GB import cache and the import time on the 8 GB PC; the Blender scripts read the files directly,
`real_shot.gd` loads any GLB at run time). No model was decimated again: the shipped set was already
within the phone budget (cars LOD0 under 12k triangles, textures 512 px), so desktop and phone keep
one set. After: debug APK 292.99 MB (imported files 216.4 MB: people 59.0, animals 56.3, places 22.7,
vehicles 19.4, green 15.7, buildings 13.5; world tiles 41.5; engine libraries 25.9).
Guards in `tests/unit/test_export_size.gd`: `test_raw_owner_sources_never_ship` (every preset's
exclude_filter names `Asserts/`, the `.gdignore` is there, no file of the folder ships) and
`test_the_phone_apk_fits_its_budget` (no imported file of a shipped source over 8 MB, today's biggest
the zebu bull at 6.6 MB; all imported files of the Android preset at most 260 MB, today 216.7; the APK
estimated from the project at most 400 MB, today 317.9 against the real 293.0, since it counts data
files unpacked). Both fail on the old tree (estimate 1,410.6 MB). Not measured: the game's RAM use
on the phone.

## G-1160: The dead stay dead (7 Dec 2026)
The owner's play test of 6 Dec 2026: "when I shoot NPCs or police they die, but after some time they
are coming back". Reproduced before the fix by `tests/scene/test_dead_stay_dead.gd` (written first):
three walkers shot with real pistol rounds all went down and stood up again (879 walker-seconds back
on their feet in 300 s; none of the three had died), and three officers killed in a three-star chase
left 0 bodies after 300 s. Causes:
- **A round that did not kill was a knockout** (`NpcReactions.strike`, G-1010): the person fell with
  a groan, lay `KO_LIE` 6 s and got up. To the player that is a death and a return. Now a round that
  does not empty a person makes them reel and run, hurt (`STAGGER`); only the dead fall to a gun.
  Vehicles keep their knockout band (12.5-16 m/s) and a beating its knock-down-then-kill rule.
- **Bodies faded after `NpcRules.BODY_STAY` 45 s** with the player standing by (`StreetReactions`,
  `Fighters`); the walker agent was then put back, and a dead crowd adult's spot filled again after
  `CROWD_GONE_FOR` 600 s with the same person in the same place. With two faces in the police cast,
  the next wave read as the dead officers back. Now a body lies where it fell for as long as the
  player (the camera, for fighters) is within `NpcRules.BODY_GONE_BEYOND` 90 m (beyond the 85 m drawn
  reach, so nobody sees it go); only then it fades and a walker's agent is put back far off. Past
  `BODIES_MAX` (10 per owner) the body furthest from the player goes first (was the oldest). A dead
  crowd adult's spot stays empty for the session (`CityLife.downed_crowd` keeps the key). A walker
  killed while fighting back (G-1015) is put back once the player is that far from where they fell.
- Not causes (checked): no officer's health ever came back, no living officer was drawn with a
  body's figure, the waves (`PoliceWiring._waves`) spawn new `Combat.Enemy`s out of sight.
Station passengers keep their own 45 s clean-up (`BODY_STAY`, `Railway`), not changed here.
Changed tests, on purpose: `test_npc_reactions` (a first pistol round is a stagger, not a knockout),
`test_npc_death` (the loop waits out staggers), `test_fighter_bodies` and `test_street_reactions`
(the body is still there past 45 s with the player near and goes once the player is far).

## G-1161: Police in a car can be hurt and get out (7 Dec 2026)
The owner: "when I hit a police van with punches or bullets, the police inside are not injured at
all". Before: only a crash reached a police car's `VehicleHealth` (`Driving` -> `take_hit`); rounds
made a puff and a `policeCarShot` crime, blows whiffed, the crew inside was a count with no health,
and a car set on fire was put away with its crew still inside (they vanished). Now:
- Each officer still in the car has their own health (`PoliceFleet.Unit.inside`). A round whose ray
  meets a police car (`GunPlay` reports the collider, `PoliceWiring.shoot_car`) wears the body down
  (`VehicleHealth.shot`: a 34-point pistol round is a quarter of a reference crash hit, so a police
  car, `hits` 8, smokes after about 18 rounds and burns after about 32) and goes on into the cabin
  `CABIN_SHARE` 0.6 of the time, hitting one officer for the round's damage (`officerAssaulted`; a
  death in the seat is `officerDown` and strikes them off the crew; an empty car is abandoned).
- A crash that dents the car hurts everyone inside `CRASH_HURT_SHARE` 0.6 of the body health it lost.
- Everyone inside gets out at once (`PoliceFleet.bail`, whatever the level's count on foot) after
  `BAIL_AFTER_ROUNDS` 3 rounds, a crash costing `BAIL_CRASH_LOSS` 12, a blow on the car's side
  (`strike_car`: a fist hurts nobody inside but nobody sits still for it; counted as damage to a
  police car) or when it catches fire. They keep the health they had; below three stars they walk up
  to arrest, from three their guns are out. The living who get back in keep their wounds.
- A wreck that has faded with officers still out leaves them on foot and never drives on unseen
  (before, the run kept driving with no view and could let officers out of nothing).
Numbers are game-design estimates. Not done: AI traffic cars shot (only police cars take rounds),
officers inside are not drawn (no slumped body in a seat), wounded officers do not limp.
Tests: `tests/unit/test_police_crew.gd`.

## G-1162: Walkers and the crowd keep out of non-traffic vehicles (7 Dec 2026)
The owner: "some NPCs walk into cars, like police cars". Root cause: `CombatWiring` put the police
cars among the street's obstacles by wrapping `CityLife.extra_obstacles` in `_process`; the railway,
wired in the next loading step, assigned `extra_obstacles` to its level crossings and dropped them,
so in the game as loaded neither walkers nor traffic knew the police cars were there (checked in
`tests/scene/test_combat_main.gd`, which now asserts the circles are there). Also, no walker was
ever parted from a vehicle that is not a traffic agent (`AgentSystem.part_from` knows only traffic),
and a police car within 40 m of the player drives straight at them (`Pursuer` direct mode), across
the verge, and can stop on someone. Now `CityLife.add_obstacles(source, boxes)` adds sources that a
later assignment cannot drop; police cars, the player's and parked vehicles are passed each step as
boxes (`AiPopulation.solid_boxes`): walkers still inside one after the step are moved out of it
(`AgentSystem.part_from_boxes`, at most `PART_STEP` a step, the other side when a wall is behind),
and crowd people stand `CROWD_BOX_CLEAR` 0.4 m outside (`AgentSystem.out_of_boxes`). The audit
(`tests/tools/ai_audit.gd`) counts walkers and crowd inside parked and police cars (`--police=3`: a
car in the kerb lane, a roadblock, a car pulling up at the player each minute; `--box-part=0` runs
without the boxes).

## G-1163: Save slots, a rolling autosave and the Saves screen (7 Dec 2026)
The live save file (`SaveStore.DEFAULT_PATH`) stays what every system reads and writes: the game
being played plus the settings. Slots are copies of its **game sections only** (everything that is
not in `SaveSlots.SETTINGS_KEYS`), one JSON file each under `user://saves/` (`slot_1..3.json`,
`autosave.json`, format `madras-save-slot` v1 with `meta` and `sections`) plus a JPEG thumbnail
(320x144, at most 40 KB). SAVE copies the live game into a slot; LOAD writes a slot's sections back
into the live file (settings untouched, sections the slot never had removed via
`SaveStore.remove_section`) and the game must reload from it. Chosen over moving every system to
per-slot files because it changes no reader and keeps settings global. Every slot file is written
atomically with a `.bak` of the previous version (`SaveBackend.write_atomic`); a damaged file falls
back to its backup, else shows as damaged; slots are separate files so one never touches another.
The old single save is copied into slot 1 once (`SaveSlots.migrate`, the live file is not changed).
`SaveBackend` is the only file interface the slots use, so a cloud store can replace it later with
the same files. Autosave (`SaveStore.autosave(reason)`): after every job/story/stage result, on
leaving a vehicle (at most every 30 game seconds) and after a respawn (UI-4 calls it). The main
thread only composes the session into memory (`MissionSession.compose`), reads the live file's text
and grabs the frame; parsing, describing, JPEG encoding and writing run on a worker
(`SaveSlots.write_async`). Play time is counted by `MissionSession.step` into `madras-play-v1`.
The frame for the thumbnail is read asynchronously on the Mobile renderer
(`RenderingDevice.texture_get_data_async`, measured 0.07-0.36 ms against 16-24 ms for `get_image`);
on sync-only renderers an autosave in play reads it only up to 1 megapixel and otherwise saves no
picture; SAVE from the pause menu uses the frame kept when the pause began. Details, measurements
and what is not done: `docs/handoff.md` "Save slots and the Saves screen".

## G-1200: Kerb Stripe is the UI look, its tokens as data (7 Dec 2026)
The owner chose "Kerb Stripe" from the playable UI prototype: ink `#0B0F1A` ground, night-blue
`#141B2D` panels, amber `#FFB703` primary/focus/money, Marina teal `#19D3C5` on/progress, chilli
`#FF4D3D` danger/health, jasmine `#FFF6E5` text, sandstone `#B9B2A3` secondary text, slanted plates
with a 5-unit amber edge, a yellow-black kerb stripe under headings, Barlow Condensed ExtraBold
Italic for display (OFL, `assets/fonts/ui/`). The tokens are a `UiPalette` resource
(`UiTheme.palette()`, `UiTheme.use_palette()` refills the shared Theme in place), so Cinema Poster
or Neon Night would be one more palette; only Kerb Stripe ships. `UiTheme`'s constants keep their
names (AMBER, TEXT, TEXT_DIM, PANEL, BACKDROP, DANGER, GLASS_*) and now hold Kerb Stripe's values,
so every screen picks the look up without a code change; `PlateStyle` (touch plates) took the ink
plate and chilli "stop". Plates lean with `StyleBoxFlat.skew` (12 units whatever the height, half
taken off each side so the plate stays inside its rect), not a polygon clip: one native box, and
the StyleBoxFlat API the layouts and tests use keeps working. Body text stays the engine's sans (no
new body font shipped).

## G-1201: Amber fill means "on", an amber 3-unit ring means focus (7 Dec 2026)
Every button: a switched-on chip, a pressed plate or the chosen value is amber with ink letters; the
keyboard/gamepad focus is always an amber ring 3 units wide just outside the control
(`UiTheme.focus_ring`), so focus and selection never look alike.

## G-1202: One SETTINGS screen for the pause menu and the title, chips and sliders (7 Dec 2026)
`SettingsPanel` (src/ui/pause_menu) is the settings page of both menus: heading, "Changes apply
instantly", RESET THIS TAB, BACK, the kerb stripe, tabs Game, Audio, Graphics, Camera, Touch,
Controller, Access, the open tab's rows on a night-blue panel in a `TouchScroll`. Rows:
`add_choice` (a name plate and one chip per value), `add_slider` (a name plate with the value as an
amber chip and a real `HSlider`), `add_setting` (the old plate: actions and stepping values). Every
row is a `SettingRow`: `text` is the whole line and `pressed` steps to the next value, so the old
callers and tests keep their meaning; a richer row replaces a plate of the same id in place. The
chips and the slider sit beside the plate in a `Cell`, not inside it: every on-screen button is its
own 48-unit target and none overlaps another. A tab with no rows is hidden. OPEN CONTROLLER TUNING
(Controller tab) shows once `controller_available` is set and emits `controller_requested` on
`PauseMenu` and `TitleMenu` (the hook for the controller tuning screen). Only real options: the rows
are added by `SettingsWiring` (src/app) for systems that exist; see G-1205…G-1208 and the list of
settings left out in docs/handoff.md. `SettingsWiring.attach` runs from `IntroWiring.attach` for
now (after both menus and the quality wiring exist); it belongs in `Main._ready`.

## G-1203: Sliders: teal fill, a round knob, 48 tall (7 Dec 2026)
The theme's `HSlider`: a 6-unit track, the filled part teal (progress), a 26-unit jasmine knob with
an amber centre (amber knob with an ink centre while held or focused), the amber focus ring, and
every settings slider 48 units tall so a thumb can hold it. Left/right on a gamepad moves it a step.

## G-1204: The settings tabs are a strip, not the prototype's left column (7 Dec 2026)
Seven 48-unit tabs do not fit 412 units of height under a heading, so the tabs wrap in a strip
under the heading (`HFlowContainer`), and the rows go in one column below 1100 units wide (name
plate left, chips or slider right), two from 1100.

## G-1205: Volume sliders on the bus mix, Music and Voices buses (7 Dec 2026)
`AudioSettings`: master, music, effects (Vehicles + World), voices and crowd, ambience, menu sounds,
0..100 % of the tuned mix (100 % leaves a bus at its layout level; lower is `linear_to_db` below;
0 is -80 dB). Music (the loading music and the opening's score, which played on UI and World) and
Voices (people's voices, on World) are buses added at run time at the level of the bus they came
from, so the default sounds as before. "Sound: Off" still mutes Master by itself.

## G-1206: Camera settings read by the follow camera every frame (7 Dec 2026)
`CameraSettings`: field of view (55..100, default the tuned 60), chase distance (60..140 %),
smoothing (the follow rate x1.4..x0.4, default x1), screen shake Off/Low/Full (multiplies the
wiring's reduced-motion `shake_strength`). `FollowCamera` reads them each frame, so they apply live.

## G-1207: Graphics choices on top of the quality level (7 Dec 2026)
`GraphicsChoices` (src/game_engine/graphics_choices): frame cap, shadows (level/off/near/full),
3D resolution scale, draw distance, traffic and pedestrian density, battery saver (phone: at most
30 fps). `QualitySettings.current()` passes the level's values through it (a one-line change), so
`PerfWiring.apply` applies them with the level; with nothing chosen the level is exactly as before
(the benchmark and the tests measure the levels). The settings wiring re-emits
`QualitySettings.changed` when one moves.

## G-1208: Screen preferences: HUD scale, reduced motion, window mode, VSync (7 Dec 2026)
`UiPrefs`: HUD scale 80..110 % (the window's `content_scale_factor`: the whole interface),
Reduced motion Auto/Off/On (`TitleMenu.platform_reduces_motion()` now returns it, so every screen
that read the platform flag reads the player's choice when it is made; the title follows at once),
and on a desktop window mode (windowed, borderless, exclusive fullscreen) and VSync.

## G-1170: Knocked out and busted play as sequences; waking at the nearest hospital (7 Dec 2026)
Owner (6 Dec play test): "When I die I need some motion like you are died, how GTA would do ... If
I die, I start from the hospital. If I am arrested I start from the police station." The approved
UI prototype ("Play", screens Knocked out and Busted) and its Feedback table are the spec.
`RespawnFlow` (`src/app/combat_wiring/`) runs both; `CombatWiring` keeps the rules
(`_ko_blackout`, `_ko_wake`, `_on_busted`). **Knocked out**: `Engine.time_scale` 0.3 for 1.2 real
seconds while the figure falls on its knockdown poses and the follow camera pulls up and back, a
chilli vignette closes and KNOCKED OUT drops in (Tamil மயக்கம் under it), then a 0.6 s fade to
black; behind the black the fight, the police and the wanted level go and health comes back; the
player is moved to the nearest hospital (`RespawnPlaces`: the OSM `hospital` points of the tile and
the content's own hospital, inside the world's bounds; else the spawn) and held still (body
physics off) until the streets there are in, then put on open ground (rings round the point: a ray
that meets the drawn ground, not a roof, and a free capsule). The panel waits for WAKE UP; then
the ₹100 bill, the stage again, the session save and `SaveStore.autosave` (G-1163), the eyes open
(1.5 s) with the camera rising from bed height and the figure getting up. The bill is charged on
waking, not on falling: LOAD SAVE (shown only when a saves screen is wired) would replace the purse.
**Busted**: the fine, weapons and stage are settled at once (unchanged); the tree is paused (the
frozen frame), BUSTED shows; WALK OUT unpauses, moves the player outside the station the police
chose (unchanged point) behind black and fades in with the fine's toast. **Safety**: the time scale
is put back when the slow motion ends, when the game leaves play (title, failure) and in
`_exit_tree`; a pause the flow made is undone the same way; during a flow the player is
`Combat.invulnerable`, reads no devices and the touch buttons are hidden. Reduced motion: no slow
motion, no camera moves, no drop, slam, flash or blinking bar; plain fades (Feedback spec).
Alternatives: pausing the tree behind the knock-out's panel was rejected (streaming would stop and
WAKE UP would then wait for the hospital's streets); a hospital bed prop was left out (the player
lies on the forecourt: no bed model exists).

## G-1171: The respawn stingers are synthesised in memory from the prototype's recipes (7 Dec 2026)
`Stingers` renders busted (thud, two-tone siren x4, cuff clicks; 1.62 s), knocked (thump, falling
wail, two heartbeats, the second at 0.6; 2.29 s), wake (three monitor beeps, a rising chime;
2.60 s), walkout (gate clank, door, two `Synth.footstep`s; 1.0 s) and star (two blips; 0.21 s) with
`Synth.osc` and `Synth.Biquad`, following the Web Audio `tone`/`noise` of the prototype exactly
(exponential pitch slide, exponential fall to -80 dB). No asset files (nothing to license or ship);
rendered once on a `WorkerThreadPool` task from `Sound._ready` (`Stingers.warm`), a stream not yet
rendered when asked for is rendered on the spot. `Sound.stinger(id)` plays them on one player on
the World bus (the Effects slider, G-1205) that runs while the tree is paused. Haptics
(`RespawnHaptics` through `HapticsPlan.play`, so the Haptics setting and the last device apply):
hit taken 40 ms strong, knocked out 300 ms, busted two strong buzzes 0.22 s apart, walking out and
a new star a light tap.

## G-1172: Respawn overlays draw at most one full-screen item (7 Dec 2026)
chennai-game-design §4: the Adreno 613 failed layered full-screen fades. `VignetteRing` is one
canvas item, one triangle list with per-vertex colours (a clear elliptical hole that is not drawn,
a soft band, solid colour past the corners); closed it is one rectangle. The knock-out's red
vignette, its fade to black and the wake-up's eyelids are this ring changing colour and opening;
BUSTED's white flash is its backdrop rect changing colour (no second layer). No shader, texture or
blur. The busted light bar's segments blink only on that panel (never while loading).

## G-1173: The opening wake-up after NEW GAME (7 Dec 2026)
`CombatWiring.new_game` arms `RespawnFlow`; on the next `Main.state_changed(&"play")` (after the
opening film's settle, G-985) the eyes open over 1.5 s with the camera rising from bed height and
the first objective as a toast. Any key, tap or button skips. Under reduced motion or "Opening
film: Short" (`IntroSettings.full` false) it is a 0.6 s plain fade with the toast. CONTINUE does
not play it.

## G-1152: Sign textures in a texel format the GPU can sample (7 Dec 2026)
The signage atlas (G-932) and each chunk's baked lettering were converted to `Image.FORMAT_RGB565`.
Godot uploads that as Vulkan's `B5G6R5_UNORM_PACK16`, which Vulkan does not require; the Adreno 613
(POCO M6 Pro, Forward Mobile) refuses it, so every chunk worker logged "Format 'B5G6R5_Unorm_Pack16'
does not support usage as sampling texture", the texture RID stayed empty and the main thread then
logged "Attempting to use an uninitialized RID": no sign drew on that phone. `SignageAtlas.lean_format()`
asks the rendering device once (on the main thread in `CityWorld.setup`, before any chunk worker):
RGB565 where B5G6R5 samples (desktop GPUs, and the Compatibility renderer and headless runs, which
have no rendering device), else RGBA4444 (`B4G4R4A4`, which every Vulkan device must sample), else
RGBA8. Still 2 bytes a texel on the phone, so the 6 MB atlas budget holds; 4 bits a channel bands
soft gradients slightly, the flat sign colours and letter edges read the same. The texture is still
made on the chunk worker (`ImageTexture.create_from_image` is safe there on the RD renderers).

## G-1153: A few threaded loads at a time; world content loads where the player is (7 Dec 2026)
**Root cause of the phone freeze.** After "places ready, animals loading" the POCO M6 Pro never drew
another frame. Native stacks (release engine library swapped into the debug APK so the official
4.7.2 debug symbols apply; `kill -3`, `adb bugreport`): the main thread was in
`RenderingServerDefault::_draw` → `MaterialStorage::_update_queued_materials` →
`SceneShaderForwardMobile::MaterialData::update_parameters` → `ShaderRD::_compile_version_end` →
`WorkerThreadPool::wait_for_group_task_completion`, holding the shader version's mutex; all 8 worker
pool threads were in `ResourceLoader::_run_load_task` → `ArrayMesh::_set_surfaces` →
`RenderForwardMobile::mesh_generate_pipelines` → `ShaderRD::version_is_valid`, waiting for that
mutex. The compile group task never got a thread: an engine deadlock (Forward Mobile; the same build
on the Compatibility renderer reached the title). It needs every pool thread inside a mesh-building
load at once; `AnimalModels.preload_all` requested all 28 animals together, parking every vehicle LOD,
`CityLife` every traffic model, `PeoplePool` every stall seller.

**Rule.** Game code never calls `ResourceLoader.load_threaded_request` for models directly: it uses
`ThreadedLoads.request / status / take` (`src/game_engine/threaded_loads.gd`), which lets at most 2
loads (1 on 4 cores or fewer) into the loader at once and queues the rest, so the pool always keeps
free threads for shader compiles. Same calls as the ResourceLoader's; each request is matched by one
take; main thread only. Audio streams, loading-screen pictures and the city scene keep the
ResourceLoader (no meshes, so no shader version is touched).

**On demand (owner, 7 Dec: load near the player, asynchronously, not all at start).**
Owner's rule of 7 Dec (mobile-only shortcuts): the on-demand items below apply on phones
(`OS.has_feature("mobile")`); desktops load every animal and parked-vehicle model at the start as
before, and the throttle lets half the cores' worth of loads in there (2 on phones).
- Animals: nothing at the start. A place's view waits for its own animals (`PlaceAnimals.ready_for`,
  which asks `AnimalModels.ready` per id); the beach dogs and ponies load once a beach site is within
  `BeachAnimals.NEAR` (120 m) and its sand points are found. `AnimalModels.scene` never blocks on a
  model whose threaded load is running.
- Parked vehicles: only the models of spots within `spawn_reach + 60 m` of the start load before
  play; the others load when their spot comes near (`Vehicle.create` on a worker, as before).
- Places: the home and food models (`RealHomeProps.load_all`, 0.8-2.2 s on the phone's main thread)
  load on a worker.
- On a phone (`OS.has_feature("mobile")`) step 3 waits only for the preset's near ring
  (`near_distance`: 80 m on Low) instead of the full load distance; the rest streams in behind the
  later steps. Desktop runs and the tests keep the full ring.
- Places, transit stops, stalls, works, stations and the street dressing already build per chunk as
  chunks are shown (`chunk_shown`) and free on `chunk_hidden`; not changed here.
Weak: the throttle serialises loads, so a burst (the traffic models) takes longer on a fast desktop;
the Compatibility fallback's 83 s before the first boot line was not looked into.

## G-1230: Inputs as short saveable ids; button families drawn, never brand art (7 Dec 2026)
Every physical input is an id (`InputIds`): `pad:a`…`pad:start` for buttons, `pad:lt`/`pad:rt`
for triggers, `pad:ls`/`pad:rs` for sticks, `key:<physical keycode>` for keys. The id is what the
layout saves and what a hint or the guide names, in three families: Xbox-style letters (A B X Y,
LB RB LT RT, View, Start), PlayStation-style (cross, circle, square, triangle drawn as plain lines;
L1 R1 L2 R2; Select, Start) and keyboard keycaps. Auto detection reads `Input.get_joy_name` of the
pad used last ("xbox"/"xinput" first, then PlayStation names, "wireless controller" included;
anything else is lettered); the player can force a family (Controller screen, "Button hints").
No maker's logo or artwork anywhere: geometry and generic names only.

## G-1231: One stick and trigger response, the old numbers as defaults (7 Dec 2026)
`StickResponse` holds what was scattered: left dead zone 0.12 (walking's `MoveState.DEAD_ZONE`,
DriveInput's steering), right dead zone 0.15 (look), the drift gate 0.2 (the pad wins over the keys
and pans the map: now left dead zone + 0.08, so it follows the slider), trigger 0.15 (GAS/BRAKE's
InputMap dead zone), trigger as a button at 0.5 (now max(0.5, threshold)), rumble 100 %. Curves:
Linear (default), Dynamic (0.6 t below half, then steeper; the prototype's), Precise (t²). Walking
keeps `MoveState` (its run hysteresis on raw travel): the tuned response is re-expressed in
MoveState's input space so MoveState returns exactly the tuned length; with the defaults that is
the raw stick, bit for bit. One deliberate change: the look stick is rescaled from its dead zone
(it jumped from 0 to 15 % speed at the edge before); full deflection is unchanged, so the look
tests hold. The prototype's Default (Dynamic, look V 90 %, trigger 20 %, rumble 60 %) was not
taken as the default, so nothing changes for a player who never opens the screen; Racer and
Precision use Dynamic and Precise.

## G-1232: The player's layout, per mode, swap on conflict (7 Dec 2026)
`InputRemap` has one row per thing to do (32 rows: on foot 16, driving 10, train cab 6), each with
a pad action and a key action, and the modes it is read in. The defaults are read from
`ControlActions` and `DriveInput`'s tables, so a fresh profile writes exactly the old events (a
test compares every action's events). Rebinding gives the input to the row and the row that had
it (read in a shared mode) takes the old input; if that would clash again it is left unbound
rather than clash (map/jobs/phone are read on foot and while driving, so D-pad rebinds can hit
that). The old second bindings (LB and R3 for LOOK BACK, RT/LT on the train lever, arrows, Space
for BRAKE) stay as "alternatives" while no row takes them. Reserved: Start and Esc in every mode,
W A S D and arrows on foot, A D and arrows while driving. Not rebindable: pause, menu
accept/back/focus, the full map's buttons, walking and steering keys, mouse look, and the job
board's key (none exists; adding one needs `main.gd`). Steering got its own action pair
`pad_steer_*` so Southpaw steers with the right stick. `ControlActions.register()` adds the
defaults then `InputRemap.apply()` writes the layout (idempotent; it replaces only the pad and key
events of its own rows). Saved in the save file's section `chennai-input-remap-v1` with the
tuning and hint family; a bad or clashing save is cleaned on load. Presets: Default, Southpaw,
Racer, Precision (bindings and stick tuning; the trigger, rumble and hints stay the player's).
Touch never reads the InputMap, so it is unaffected. Hints, the touch buttons' badges and the
title's CONTROLS guide (now with a TRAIN CAB group for pad and keyboard) read the live layout;
the guide's keyboard J now says Phone (it said Job board, but J opens the phone).

## G-1233: Hint badges drawn per family (7 Dec 2026)
`InputGlyphs` draws a badge for an input id in the family in use (G-1230): face buttons as
jasmine discs with a letter or a shape, shoulders and triggers as plates (triggers rounder on
top), sticks as rings, the D-pad with the bound arm amber, View/Start as small pills with line
icons, keys as keycaps. `TouchButton` draws one above itself when the last device was a pad or
keyboard (`glyph_id`), else the old text. Colours are the palette's tokens (`UiTheme.palette()`).

## G-1234: The Controller screen (7 Dec 2026)
`ControllerTuningScreen` (CanvasLayer 40, process always) follows the approved prototype: header
with the three modes and Back; a drawn pad (the focused row's input lit), presets and hint family;
the binding list (row = name, pad badge, key badge; press to listen; Start/Esc/Android Back or
Cancel stop listening; B and View can be bound); the live curve, a stick tester (the real pad's
stick moved last, or a finger/mouse over it) and six sliders. Below 760 UI units wide the left
column folds into the tuning column; both lists scroll. Every change goes into the InputMap at
once and is saved (about half a second later, and on close). Layout test at 915x412, 1830x824 and
640x320 in English and Tamil for every mode and while listening. A menu opens it with
`ControllerTuningScreen.open_over(self)` (returns the screen; `closed` fires on Back).

## G-1209: Rectangles, not slanted plates; nothing scrolls, long tabs are pages (owner, 7 Dec 2026)
After playing the Kerb Stripe build on his phone the owner turned down the slanted plates and any
scrolling. Plates, chips, tabs and panels are plain rectangles with 6-8 unit corners (`UiTheme.
PLATE_RADIUS`; `fit_slant` now only squares a plate's boxes, kept so callers stay valid); the amber
edge, the amber accent and the kerb stripe stay. Nothing scrolls at 915x412 or 640x320: the
SETTINGS tabs are cut into pages that each fit (`SettingsPanel._paginate`, measured from the real
row heights and the chips' wrap at the real column width; two columns only when each is 390+
units wide), with arrows and page dots in the header, LB/RB and Page Up/Down (past the last page,
the next tab). The title's rows moved to a column on the right with the name on the left (the
prototype's layout; the place chip went to the foot of the name's column) and their gap shrinks to
0 at 320 tall, so six 48-unit rows fit. `TouchScroll` stays under the lists only as the fallback for
a single row taller than the panel (very large or long Tamil text). Layout runs on events (resize,
tab, page, a row shown or hidden), never per frame; no blur or extra full-screen layers (one flat
ink dim behind SETTINGS). Tests: `test_settings_kerb` checks every page of every tab at 915x412,
1830x824 and 640x320 needs no scrolling; `test_controls_marina` checks each tab's pages likewise.

## G-1235: The Controller screen in pages; nothing scrolls (7 Dec 2026)
The owner played on the phone and dislikes scrolling in menus. The Controller screen (G-1234) is
now three pages chosen by tabs in the header (BUTTONS, STICKS, PRESETS; the title shows only at
760 UI units wide or more) and nothing in it scrolls at 915x412, 1830x824 or 640x320:
- BUTTONS: the mode bar (On foot, Driving, Train cab, PREV, page number, NEXT; LB/RB badges when
  wide) and the mode's rows in two columns of as many rows as the height allows (at most 6: 4 at
  412 tall, 3 at 320), turned with PREV/NEXT, LB/RB or Page Up/Down; listening replaces the mode
  bar with the capture bar; a one-line status under the grid. Row names wrap to two lines.
- STICKS: the curve and the tester (64 units square below 380 tall, 88 above), the test line, the
  curve choice, and the six sliders in two columns of three.
- PRESETS: the drawn pad and the hint note, the four presets as a column, the four hint families
  as a column (columns, so a longer language never wraps a row of chips).
Start on the screen goes back too (it is a pause-menu child and Start would otherwise resume the
game under it). The pause menu and the title open it from UI-1's `controller_requested` with one
line each. The driving controls' hints (`HoldButton`) now draw the same badges (G-1233).

## G-1154: Tap to title sooner on a phone: setup loads in parallel, a 40 m first ring, the rest behind the title (7 Dec 2026)
The owner's gate is tap-to-title 15 s and title-to-playable 15 s on the POCO M6 Pro; the GL
fallback run with G-1153 reached the title 81 s after loading began (step 3 58 s: the spawn search,
which builds the start tile's road layout, 11.8 s; the building pack 9.9 s; the near ring 18.6 s;
traffic and people 9.7 s; step 4 10 s; step 5 7.7 s). First stage, by design rather than tuning:
- `CityWorld.setup` starts its independent loads together (spawn and its tile layout, the building
  pack, prop models, tree models, landmark specs, the railway corridor) and collects them in order;
  the pool runs two low-priority tasks at once, so the two long ones overlap.
- On a phone step 3 waits only for the ground within `Main.START_RADIUS_PHONE` (40 m: the chunk the
  player stands in, more only near a chunk edge); the rest streams behind the title.
- On a phone (`Main.background_steps`, also `-- --background-steps`) the title comes after step 3;
  steps 4-5 (parking, combat, transit, places, works, stations, the trains) and the shader warm-up run
  behind it. PLAY pressed before they finish shows the loading screen with their segments and waits
  (`loading_finished`); systems made behind the title follow the title's state. `--start=play` and
  desktop runs keep the old order. Test: `tests/scene/test_boot_background.gd`.
Not done (next stages): the start tile's road layout and the spawn computed at build time and
shipped packed (load = read); the building pack's index packed the same way; traffic and walkers
starting with a few and growing by streaming; the warm-up per visible material on first use. A NEW
GAME pressed before the background steps connect their `new_game` handlers reaches only the systems
already made.

## The HUD's top-right corner: PAUSE at the end, the minimap in the corner (G-1270 to G-1274, UI-5, 7 Dec 2026)

### G-1270: One corner cluster, PAUSE in the very corner
The owner, playing on the POCO M6 Pro (2460x1080, UI 938x412), 6 Dec 2026: "when I select the new
game I see the PAUSE button in the middle. I'm expecting to move this to the END. The MAP is also in
the middle." Causes: (1) PAUSE kept `PAUSE_RIGHT` = 112 free on its right for the driving GET OUT,
on foot too, so on foot it stood 128 in from the edge with nothing beside it; (2) on foot
`MissionHud._place_minimap` tried the biggest plate at every spot before a smaller one, so a 100-136
plate went left of the ACTION/JUMP/FIRE columns, the middle of the right half; (3) driving, G-608 put
the plate left of JOBS, left of PAUSE, left of the GET OUT room (its right edge 266 in from the
screen's edge); (4) `MissionHud` sat outside any `SafeAreaMargin` and worked out the button layouts on
the whole viewport, while the buttons used the safe area minus a 12 (on foot) or 16 (driving) gutter.
Decision: `ControlsLayout.corner(area, settings, driving)` is the one place that lays out the
top-right cluster, in the HUD's coordinates (the safe area minus `HUD_GUTTER` 16, the area
`PauseMenu`, `DrivingControls` and `MissionHud` share). PAUSE is anchored to the safe area's very
top-right corner. The minimap plate takes the spot nearest PAUSE (rightmost) where any plate of at
least 84 fits with its turn strip's room under it, as big as fits there (136 down to 84); then GET
OUT, CAMERA, LOOK (driving) and JOBS each take the rightmost free spot, the highest first, inside
the plate's band. Every spot is 8 clear of every button of the control set for either hand, so the
cluster is the same left- or right-handed (G-494's "never mirrors") and the mission column (left)
keeps its room. At 915x412 (and the owner's 938x412) on foot: `[JOBS][MAP 92][PAUSE]` in the top
row; driving: PAUSE, CAMERA under it, the plate (116) left of HORN, GET OUT / LOOK / JOBS stacked
left of the plate. Not chosen: the prototype's PAUSE left of the map (the owner asked for the end);
the map under the PAUSE row (HORN and JUMP leave no room for a plate and its strip on a 412-high
screen); a bigger plate further from the corner (that is what the owner called "the middle").

### G-1271: The HUD that places its own children takes the safe area too
`SafeAreaMargin.insets_for(viewport)` gives the same insets as the margin container;
`MissionHud` adds them (and the 16 gutter) to its column, JOBS and the minimap, so the corner
cluster lines up with PAUSE and the driving buttons on a phone with a notch. `test_insets` stands in
for a notch in tests (`--notch=` in `tests/tools/hud_shots.gd`). The toast, the driving mirror and
the street banner keep clear of the whole cluster (`MissionHud.corner_rects()`), not of the plate
alone.

## G-1210: The title: name top right, rows in the free left, nothing scrolls (owner, 7 Dec 2026)
The owner asked for the MADRAS 24/7 name compact at the top right (Tamil name, MADRAS, 24/7, the
kerb stripe) and the menu in the freed left and centre: the first row (CONTINUE, or NEW GAME on a
first launch) is the big one (60 units), the others follow in one column, or two when one column
would not fit the height (`TitleMenu._fit_rows`, checked again after the rows are laid out at their
width, so a wrapped Tamil subtitle switches to two columns). No row is under 48 units; nothing
scrolls at 915x412, 1830x824 or 640x320 in English or Tamil (`test_settings_kerb`). The place chip
stays bottom right (the foot of the name's column), the map credit bottom left. A SAVES row shows
once `saves_available` is set; `SettingsWiring` connects it to `Main.open_saves` (the saves screen).

## G-1300: A blow's reach forgives its aimed target a little; never through a wall (7 Dec 2026)
The owner (7 Dec 2026): "the punch is good, but I still need an improvement" (reach, hit reaction, sound,
hit-stop). `MeleeReach` (`src/combat/melee_reach.gd`): someone is struck when their centre is within the
weapon's range (fists 1.9 m) and its aim cone (`aim_assist` 1.2 rad), as before (TD-27). The swing's
**aimed** target (the locked enemy, or the adult the soft lock turned the player to when the swing began)
keeps 0.3 m and 0.25 rad more, because it moved during the wind-up (`Combat.punch/kick(..., aim)`). Nothing
is struck when a building, tree or vehicle stands in front of the body (`CombatWorld.solid_distance` from the
player's centre; a wall behind the target does not count): before, a punch was never ray-checked
(`_line_clear_2d` answers true under 1.4 m). **Soft lock**: with no fight enemy to lock on, the nearest adult
in a 0.7 rad (40°) cone within reach + 0.9 m with a clear line becomes the aim; the player turns to them (at
most the cone) and steps in so the blow lands at 1.0 m (a knock of at most 3.2 m/s, about 0.32 m, the old
lunge's size, now proportional; also for locked enemies). Candidates are `FightSafety.adults_only` people:
children are never aimed at or struck. Fight enemies keep their wider lock (`Melee.choose_lock`, G-951).

## G-1301: Each blow of the chain feels its own weight (7 Dec 2026)
`MeleeFeel` (`src/combat/melee_feel.gd`) per blow: knock-back multiplier on the rules' light/heavy knock
(jab 1.0 about 0.12 m, cross 1.8 about 0.22 m, hook 0.65 m, uppercut, front kick 0.8 m, low kick 2.2x light),
the struck figure's reaction strength (jab 1.0 flinch, cross 1.35 stagger, hook 1.45, uppercut 1.5, low kick
1.3, front kick 1.6 big, finisher 1.7, counter 1.6), hit-stop seconds, camera trauma 0.18-0.42 (always
under 0.5, the `game-feel` medium tier) and FOV kick, the puff's size and the sound's weight. Damage is
unchanged (jab = cross 34, hook 1.4x, uppercut 1.5x): a 1.15x cross was tried and `test_combat` showed why
not: after the one-two a 100-health thug is under `retreat_below` (30 %), backs off and the hook whiffs.
Walkers and the crowd reel by
the blow (`StreetReactions._reel_strength`), the player reels and is pushed by the enemy's move
(`MeleeFeel.TAKEN`). The chain's clips were already distinct (jab, mix_cross, mix_hook, uppercut, mma_kick;
G-950/G-954): no new animation assets. `Combat._knock_back` integrates the fading knock exactly (a coarse
0.5 s step carried a body five times too far; at the game's 1/60 s step the distance changes by 8 %).

## G-1302: Hit-stop holds the whole picture, at most 3 drawn frames (7 Dec 2026)
`HitStop` (`src/app/combat_wiring/hit_stop.gd`, a child of `CombatWiring`, process mode ALWAYS): a landed
blow sets `Engine.time_scale` to 0.05 of what it was for the blow's seconds (jab 0.03 … finisher 0.1) or at
most `MeleeFeel.MAX_HIT_STOP_FRAMES` 3 drawn frames, counted after the frame it began in (a jab is 1 frame
on a 30 fps phone, the finisher 3). It puts back the scale it found (the SLOWMO cheat's 0.3 stays), keeps a
scale someone else set meanwhile (the knock-out's slow motion), starts no second stop during one, and ends
on leaving the tree; the knock-out releases it before its slow motion begins. Replaces the old rules-only
hold (the enemies' rules skipped 3-6 physics frames while the picture went on). Reduced motion keeps the
hit-stop (it moves nothing) but turns off shake and FOV kick: `UiPrefs.reduces_motion()` is read per hit
(before, punches on foot shook even with reduced motion: only a crash set `FollowCamera.shake_strength`).

## G-1303: A blow's sound varies with its weight (7 Dec 2026)
`MeleeSounds` + `Sound.melee_impact(kind, weight)`: the recorded punch (CC0) or the kick cue at a pitch from
1.08 (light) to 0.86 (heavy) with a ±0.05 random spread and a gain from 0.72 to 1.0, plus, from a cross up,
a 0.16 s body thud synthesised in memory (a falling 95-48 Hz sine under low-passed noise, 4 variations,
peak at most 0.9). No new files and no licence rows. Also used for blows the player takes.

## G-1280: Long vehicles keep to roads they fit (7 Dec 2026)
`unit/test_npc_keep_out` failed on HEAD: vehicles 21.2 s inside a footprint of 2,760 s at George Town
(limit 0.5 %). A per-step diagnostic of the same run found 20.7 s of it was one city `bus` (11 m, 2.6 m
wide) wandering George Town's 3.5 m residential lanes (OSM residential streets without a width get 3.5 m;
175 km of such stretches round that place) and sweeping the corner houses with its tail on every turn; the
other 0.5 s were car tails on sharp turns. Not a spawn on a building, not a vehicle pushed by another, not
a route through a footprint. Rule: a vehicle with half length at least `AgentSystem.LONG_HALF` 3.4 m (the
buses) is put down only on stretches at least `LONG_MIN_WIDTH` 5.5 m wide and not service roads, and at a
junction it turns only onto such a stretch while there is one (`fits`, `_fitting_next`; none fits: the
widest way on). Route buses (`AgentRoutes`, G-214) drive their mapped routes whatever the width. After:
George Town 0 s, the start 0 s, Mambalam 5 s of 1,800 (limit 9); the test passes unchanged.
`AgentSystem.fit_rule` / audit `--fit=0` measure the traffic as before. Weak: 5.5 m is an estimate; a
real 6 m lane with parked cars is still too narrow for a bus in Chennai, and lorries (7.2 m, half length
3.6 m) count as long, goods carriers do not.

## G-1281: Junction jams: look along the way taken, unjam deadlocks, pass parked cars past a box (7 Dec 2026)
The audit (`tests/tools/ai_audit.gd`, 5 game minutes, now noting what stands ahead of every stuck vehicle) found
traffic stuck for good at Mambalam (1,379 vehicle-seconds, 11 vehicles at once, at 18:00 on Low; 1,347 without the
audit's police cars), the start on Low (416), George Town at 09:00 (387), the merge by the start (362) and the start at
03:00 (144). Walkers inside vehicles were 0 in every run (G-1140, G-1162). Causes, each seen in the notes:
- **The look across a junction went straight along the nose.** A vehicle coming up to a junction looks to its far side
  so it does not enter a box it cannot leave; that look took anything straight ahead, so at Mambalam a turning car
  waited for the player standing on the far kerb 12.6 m ahead (people are never driven round) for the whole run, and
  the traffic behind it and across the junction locked round it. Now what is further than the usual reach counts only
  when it is on the way the vehicle will take (`_exit_path`: its lane into the box, its lane on the next stretch, and a
  length and a gap beyond; `_near_path`).
- **Deadlocks.** A bus waiting at the gate with its nose in the path of a bike turning in the box, each stopped for the
  other, for the whole run. Now each vehicle remembers what it stopped for (`Agent.blocker_id`); two stopped for each
  other `DEADLOCK` 5 s: the one waiting to enter (else the one holding no junction, else the lower id) backs up
  `PASS_BACK` 2 m, at most `DEADLOCK_TRIES` 4 times before it drives on (`_yields_to`; the rear check still stops a
  reverse into someone behind). Nose to nose with queues behind both (no room to back: Mambalam at 18:00 on High), the
  one that yields squeezes past on its left for `SQUEEZE_TIME` 4 s (it does not stop for that vehicle and edges left by
  both their widths; the separation, G-992, keeps the boxes apart), as a two-wheeler or car does in a Chennai lane.
- **A parked or police car past a junction** held the "box you cannot leave" rule for good. The rule now waits only for
  traffic and people; the vehicle drives in and passes the car as it would anywhere (`gate_passes_parked`).
Flags for tools: `AgentSystem.junction_look`, `unjam`, `gate_passes_parked` (audit `--look=0 --unjam=0 --gate=0`).
Not changed: people are still never driven round, so a player standing in a lane still holds traffic (the audit's merge
place finds no footpath and stands the player in the road); queues behind the audit's police roadblock are a roadblock.
Regression test: `tests/unit/test_traffic_flow.gd` (the audit's stuck rule at the start, the merge and Mambalam).

## G-1283: A car hit from 50 km/h kills (7 Dec 2026)
A person struck by the player's vehicle at 45-58 km/h was knocked out (`NpcReactions.KO`), lay 6 s and
got up, which reads as the dead coming back (owner's report of 6 Dec, item 5). `VEHICLE_KILL_FROM` is now
50 km/h (13.9 m/s, was 16 m/s / 58 km/h): from there a fresh adult dies at once, as a gun that empties
them does. 45-50 km/h is still a knockout (`VEHICLE_KO_FROM` 12.5 m/s stays the Three.js "killed_from"),
below that a fall or stagger, and a second knock can still kill someone already hurt. Children are never
hit (`StreetHits.can_be_hit`, `StreetReactions.is_minor`), unchanged. Tests changed on purpose:
`test_npc_reactions` (54 km/h is dead, 47 km/h a knockout), `test_npc_death` (50 km/h dead, 47 km/h KO),
`scene/test_street_reactions` (the G-750 throw-clear test is set to 48 km/h, was 54, so the person still
gets up; the car touches a little under its set speed, so the band there may be a fall or a knockout and
the test asserts "knocked down, not killed"; new `test_a_walker_struck_at_54_kmh_dies_and_stays_down`).

## G-1320: A vehicle's blast kills by distance, for every blast (7 Dec 2026)
Owner's play test of 7 Dec: "when the blast happens I expect the player to die and come back from the hospital; this is
for all the blasts." `BlastRules` (pure, `src/vehicles/explosion/`): inside the vehicle or within 6 m of it a person
takes `LETHAL` (1000, more than any health); from 6 m to 10 m the damage falls from 100 to 15 (a wound); beyond 10 m
nothing. The player's real health is `Combat.health`: before this, the fire and blast damage went to
`RiderLink.health`, which nothing reads, so no blast ever knocked the player out. `DrivingWiring.exploded` is connected
by `Main._add_combat` to `CombatWiring.blast`, which calls `Combat.hurt` and passes the events to `_handle`: the
existing `playerDied` -> `_knocked_out` -> `RespawnFlow` runs (the hospital, the bill). It runs once, because the flow
makes the player invulnerable and `hurt` does nothing at 0 health. Fighters and officers on foot within reach die or
reel (`Combat.blast`), officers still in a police car within 6 m die in their seats (`PoliceWiring.blast`), and walkers
and crowd adults die or are knocked down (`StreetReactions.blast`, between AI steps; never a child). Vehicles within 5 m
catch fire on a 1.6-3.2 s fuse (`VehicleHealth.blast_fuse`: a chain with a delay), and vehicles within 12 m are dented
and a free body is pushed away (`DrivingWiring.blast_vehicles`, one sphere query on the vehicles' layer). Props and trees
are not touched. The camera shake and the haptics fall with distance (no shake under reduced motion).

## G-1321: The fire lasts the kind's time from the first flame; a pole dents the body like a wall (7 Dec 2026)
The burn rate is set when the vehicle catches fire (`health / burn_seconds`), so whatever health it caught fire at, it
blows up `burn_seconds` later: 8-12 s for the kinds that explode (car 10, coupe 9, race 8, saloon 10, SUV 11, ambulance
12). Before, a hard crash that caught fire at 15 hp gave 6 s. The driver is warned once: the toast, plus a sound
(`DrivingWiring.fire_warning` -> `VehicleSounds.on_fire_warning`), with no countdown. Getting out and running clear
saves the player; standing within 6 m does not. A lamp pole that gives way still shares the driver's jolt by its mass
(G-991), but the body takes the approach speed into it times `min(1, mass / 900 kg)` (`VehicleHealth.body_kmh`, used by
`Driving._mark`): a hatchback hitting poles catches fire on the 4th hit at 50 km/h and the 3rd at 60 km/h. Before, at
about 4 hp a pole, it took many poles. These numbers are game-design estimates.

## G-1322: An exploded vehicle is gone at once (7 Dec 2026)
Owner: "the car should blast and it should disappear." `VehicleHealth.fade()` is 1 from the explosion on, and `gone()`
is true. In the same step `DrivingWiring._fade_wreck` puts a `Vehicle` away: hidden, frozen, collision layer 0, out of
`Vehicle.GROUP`, and `Driving._blast_out` drops it, so nobody drives it. A traffic or police view is hidden with its
boxes off (`set_shown(false)`), and its owner hands it back at the next AI step (`TrafficDamage`, `PoliceWiring`), so no
invisible car is left on the road. The `Vehicle` node is **not** freed: parking, carjacking, missions, cheats and the
mirror hold typed references to it, and freeing it would turn them into freed instances. `ParkedVehicles` frees parked
ones when their cell unloads. A burned-out wreck (bikes, autos, buses: no explosion) still stands for 40 s and then sinks.

## G-1323: Fire and blast drawn with pooled sprites, no particles nodes, no full-screen pass (7 Dec 2026)
`fire_glow.gdshader` (additive: a flame tongue that narrows and wobbles, a lobed fireball, a flash, embers, a flat ring)
and `smoke_sprite.gdshader` (alpha: lobed puffs lighter on top, a flat ragged scorch) draw camera-facing quads. The
shapes come from the UV and a few sines, with no texture and no noise. `CrashEffects` flames and smoke now use them: a
core flame at the engine bay plus rising tongues, growing by up to 90 % as the fire burns down; embers; black smoke from
a fire, grey from a smoking engine. There is one OmniLight3D at most (the fire flicker, which a flash takes over), none
on Low. `ExplosionFx` draws each blast as a flash sprite, 3-6 fireball sprites, a ground ring, embers, debris chunks on
closed-form arcs that land and lie, a smoke column (black, thinning to grey) and a scorch mark. The scorch, debris and
smoke stay 30 s and then fade in 3 s. It uses three multimeshes with fixed counts, written from preallocated packed
arrays (no per-frame allocation, no per-piece state), hidden when idle, and so costs at most three draw calls while any
blast is alive. Reduced motion: no flash and no ring. The boom (`BlastAudio`, synthesised on a worker at start, played
in 3D by `VehicleSounds`) and the haptics stay.

## G-1324: Fire and blast counts per preset (7 Dec 2026)
New keys at the end of each `QualitySettings.TABLE` row, read through `FireBudget`:

| | Low | Medium | High |
|---|---|---|---|
| fires drawn at once | 1 | 2 | 4 |
| smoke puffs per fire | 4 | 8 | 12 |
| blasts drawn at once | 1 | 2 | 3 |
| fireball sprites | 3 | 4 | 6 |
| debris chunks | 6 | 10 | 16 |
| light and embers | none | yes | yes |

`DrivingWiring` applies them at wiring time and again on `QualitySettings.changed`. There is no heat shimmer on any
preset (it would need the screen texture).

## G-1325: The boom and the fire warning are synthesised (7 Dec 2026)
`BlastAudio` (in `src/audio/`, like `Stingers`) makes two sounds: `boom` (2.6 s: a crack, a sub thump sliding from 70 to
28 Hz, low noise sweeping down, a rumble, debris rattling down) and `fire` (1.3 s: a whoomph, two falling chimes, a
crackle). They are rendered once on a worker thread, with no asset files and so no licence row.

## G-1155: Streaming by surroundings and travel mode, and chunks that are never blank (design, 7 Dec 2026; not built yet)
Owner's direction of 7 Dec (design review). Phones only (Low/Medium or Android); desktop and High keep
today's ring, pinned by the perf agent's test. Design, to build in stages with the perf agent
(impostors, haze, shadows), touching `chunk_streamer.gd` (which cells, in what order, what level) and
`chunk_builder.gd` (levels):
1. **Wanted set by travel mode.** `ChunkStreamer.wanted(focus)` becomes `wanted(focus, motion)` where
   `motion` = {mode: &"walk"/&"drive"/&"rail", velocity, view_dir, route}. Walking: a disc of ~70 m at
   full detail, a 200 m disc at L1, plus one cell ahead along the camera's view. Driving/riding: a
   capsule from the vehicle along its velocity, length clamp(speed x 7 s, 80, 450) m, width ~80 m,
   plus the road graph ahead (the next two junctions or the set route) and a 60 m disc behind; cells
   outside it go to L0/impostor rather than being dropped. Stopping relaxes to the walking disc
   over ~2 s. Priority = distance along the motion minus a bonus for the road corridor the vehicle is on.
   Unloading keeps today's hysteresis (unload_distance > load_distance) per level.
2. **Levels.** L0 = ground and road surface with their final materials and proxy buildings (one
   extruded box per footprint, wall colour from the palette, no windows: one MeshBuilder pass over the
   chunk's footprints, a few ms), built first and shown alone; L1 = pack buildings / LOD1, props, trees;
   L2 = near detail (signage, name boards, colliders for the player's ring). A road mesh is never
   added before its material (`_add_mesh` already sets `material_override` before the node enters the
   tree: the "white road" must come from elsewhere, see below). Upgrades swap per chunk when ready (no fade on Low).
3. **Start.** The title's spot (tour off on phones) is the player: the L0/L1 ring round it builds
   behind the title, so PLAY shows no pop-in (the background steps of G-1154 already run there).
4. **Test.** A headless scene test moves a fake focus along a road at 1.4 m/s and 15 m/s and counts,
   every frame, visible chunks within the required distance without ground+road material or without
   building proxies; both counters must stay 0; plus a phone screenshot pass while driving fast.
Findings feeding it (G-1153/1154 runs): the first 40 m ring took 26.6 s on the POCO with a static-memory
jump 636 -> 1352 -> 930 MB; a first desktop trace of the chunk phases (`-- --trace-chunks`, prints
time and static memory per phase per chunk) was started to find which phase allocates it.

## G-1260: On-device render and CPU A/B (`PerfProbe`) (7 Dec 2026)
The owner's phone is the only measurement that counts (software and desktop GPUs rank features in other
proportions). `src/app/perf/perf_probe.gd` runs on the phone with no touch input when `user://perf_probe.txt`
exists (pushed with `adb push` + `run-as cp`; deleted when read so a crash never loops) or with
`--perf-probe=`. It starts play, waits for quiet streets, freezes the clock, turns vsync and the frame cap off
(90 Hz frame times are otherwise whole vsync intervals: 33.3 / 44.4 ms), and cycles variants in interleaved
rounds (base, `scale<x>`, `shadows`, `static_shadows`, `sun`, `post`, `adjust`, `fog`, `sky`, `pixel`, `people`,
`hud`, `no3d`, `far<m>`, `lod<x>`, `steps<n>`, `switch:<id>`, `layer:<Name>`, `cpu:<Node>` / `cpu:*`), printing
`[probe]` lines: real frame ms, GPU ms (Vulkan only; the GL timer is garbage), draws and primitives of the scene
and of the shadow pass, game speed and the main thread's script ms; `paused=1` measures the picture alone;
`shots=` saves pictures. It also dumps what the renderer really does (3D size, MSAA, environment flags, lights,
sub-viewports, shadow casters, and `RenderBudget`'s scene estimate). Inert unless asked.

## G-1261: City walls, roofs and decks out of the sun's shadow map on Low and Medium (7 Dec 2026)
Each chunk layer is one mesh for 250 m, so any of it inside the 18 m shadow reach drew the whole chunk again
into the shadow map. Phone (GL, Low, start spot): 198k shadow-pass primitives with them, 40k without.
`QualitySettings` "city_shadows" (Low, Medium false; High true, as before) applied per shown chunk by
`PerfWiring.set_city_shadows` (Decks, Near/Walls, Near/Roofs, Near/PackBuildings and Far). People, vehicles
and props keep their shadows; buildings are still drawn (only their shadow goes). High and desktop unchanged
(pinned by `test_desktop_quality_frozen`).

## G-1262: The 3D resolution API (7 Dec 2026)
The player's slider is `GraphicsChoices.set_res_scale` (G-1207, 0.5 to 1, 0 = the level's). `QualitySettings`
only adds read-only `render_scale()` and `render_size(screen)` for the slider and overlay; no second store.

## G-1263: Render budget counted from the scene (7 Dec 2026)
Headless runs have no renderer to ask for draw calls, so `RenderBudget.count` sums what the scene asks for in
the camera's view (surfaces, triangles at LOD 0, skinned figures, and shadow casters within the sun's reach).
`tests/scene/test_render_budget.gd` will hold per-level caps; its caps are placeholders until a phone run
calibrates them against the renderer's counts (the probe prints both).

## G-1264: Physics catch-up 4 on Low and Medium: the slow motion (7 Dec 2026)
Game time moves only by physics steps (1/60 s, G-2), and Low allowed 2 a frame: any frame over 33.3 ms ran the
whole game slower (phone log, new mark `speed x0.64-0.75` at 45-67 ms frames: the owner's "the auto is very
slow"; the auto's handling data is unchanged since 4 Dec). Low and Medium now allow 4 (real speed down to
15 fps); High keeps 5. Measured cost: on the phone a physics step's scripts take about 10 ms, so at real speed
the frame becomes CPU-bound at about 50 ms (the 3D switched off entirely still took 54 ms). A 30 Hz tick on
Low would halve that, but the vehicle model removes a fixed share of sideways speed per step
(`RaycastVehicle.SIDE_CONTACT_DAMPING`), so grip and drift would change: not done without tuning and a feel
test on the phone.


## G-1326: Bus route display: ordered "via" pages on the board and an in-bus strip (7 Dec 2026)
Owner feedback: a bus showed only a number and a destination. `RouteBoard` (`src/transit/route_board.gd`, pure) picks up to 3
"via" places of a route from its own stops in `route.stops` order (the direction the bus runs): named stops only, not the first
or last, no repeats, no shop-like names (theatre, mall, hospital, mills...: no business names on a sign), the route's stops cut
into equal runs and the stop most routes call at taken from each run. Nothing random: the same route gives the same list. The
board (`RouteSign`) keeps the route number and flips its destination text through the pages DESTINATION, via 1, via 2, via 3,
round again, one page per `PAGE_SECONDS` (2.5 s) of game time (`GameLoop.game_seconds`, so every bus of a route shows the same
page); the text changes only when the page index changes. Reduced motion (`UiPrefs.reduces_motion()`) keeps page 1. Page text
is Tamil "வழி <name>" above English "via <name>" (the Tamil name only where the OSM stop has one; no made-up Tamil). Chosen over
an atlas/UV-scroll: a board already is two `Label3D`, drawn within 70 m only, and a text swap every 2.5 s per visible bus costs
less than the atlas plumbing; revisit if the phone shows a hitch at the flip. `BusStrip` (`src/ui/transit_hint/bus_strip.gd`)
is shown under the transit hint while the player rides (`TransitLayer`, from `RouteBuses.snapshot()` progress) or drives a bus
job (`TransitJobsLayer`, the shift's next stop and the distance to it): route number, "-> destination", via line, a window of 4
stops (3 below 360 px of screen height) with the stop the bus is at amber, the next one bright and passed ones dim, a bar for the
way to the next stop, "m and min" to it. Names follow the language setting (Tamil first when Tamil is on, English fallback).
Strip text is updated every 4th physics frame and only when something visible changed. Keys `transit.strip.*` (Tamil needs
native review).

## G-1340: Hands free by default; DRAW takes a weapon out, the last press puts it away (7 Dec 2026)
The owner (play test, 7 Dec 2026): the gun should be in the hand only after a button press, otherwise the hands are free. `ArmsWiring`
keeps `drawn` ("" hands free, a gun id, or "bat"); a new game, a load, a respawn, being busted, getting into a vehicle and a confiscation
all put it away (`holster()`). The weapon button (touch pill, Q, pad Y; the existing `player_weapon` action, no new binding) cycles
hands free -> each loaded gun -> the bat -> hands free (`draw_next`, `drawable`); its label is DRAW while hands are free, the gun's
name and rounds while one is out, HOLSTER on the last weapon of the cycle. FIRE shows only while a gun is drawn; HIT says SWING only
while the bat is drawn (`Arsenal.bat_drawn`, default true so the rules and their tests behave as before; the wiring sets it). A picked-up
gun is owned but stays away. `ArmsWiring.take_out(id)` draws directly (tests, tools). Toasts `toast.holstered`, `toast.drawn_rounds`,
`toast.drawn_melee`; labels `ctl.hit/swing/fire/draw/holster` (both CSVs; Tamil for native review).

## G-1341: The carjack duel gets its buttons and every press (7 Dec 2026)
Root cause of "the driver fights, I just idle": `Carjacking.controls`, `consume_kick`, `consume_dodge` and `is_blocking` were never
assigned by anyone, so during the boarding the touch controls stayed hidden and KICK/BLOCK/DODGE did nothing; HIT was consumed by
`CombatWiring` every physics frame while the duel only looks every second frame (`CityLife.between_steps`), so about half the taps
were lost (a keyboard press is "just pressed" for one frame only). Now `CombatWiring` latches the duel's presses each frame
(`_latch_duel`: HIT -> punch, weapon pill or K -> kick, jump or X -> dodge, FIRE held or B -> block) and the duel reads and clears them;
the touch controls are handed to `Carjacking` and relabelled PUNCH / BLOCK / KICK / DODGE for the duel (`TouchControls.set_carjack_fight`),
then put back. Both fighters face each other `DUEL_GAP` (1.3 m) apart in their guard; blows, blocks and dodges play the Mixamo clips
(`CLIP_FOR_MOVE`, guard, block, dodge_left/right, hit_stagger/hit_big); each landed or blocked blow gets a puff, the impact or block
sound, camera trauma, a short hit-stop on the player's hits and the hurt flash on the player's. `CarjackFight` keeps a PUNCH/KICK
pressed during the last move for 0.4 s (as the street fight's HIT, G-950) and a knocked-down fighter gets up after `DOWN_TIME` 1.4 s
(before, `down` was never cleared).

## G-1342: Aim assist: snap on aim, magnetism, softer look, adults only (7 Dec 2026)
Raising a gun looks for a target in a cone `ACQUIRE_SCALE` (2x) the gun's own; the camera yaw is pulled to it fast for `SNAP_TIME`
(0.25 s, `SNAP_RATE` 18/s), then held by the existing magnetism (`ASSIST_RATE`), with or without FIRE held. With no fight enemy, an
adult civilian within `CIVILIAN_CONE` (0.12 rad, about 7 degrees) of the crosshair and in clear sight is the aim (`GunAim.pick_civilian`;
the list is `FightSafety.adults_only`, children are never aimed at); far off-centre people are never swung onto. While aiming the look
stick/mouse turns `AIM_LOOK_SCALE` (0.55x) as fast (`FollowCamera.look`). The crosshair is drawn where the shot goes (the projected aim
point) and turns "on target" for a civilian too. Over the shoulder is unchanged (`AIM_SHOULDER`).

## G-1343: With no button pressed, the player's duel fighter fights on its own (7 Dec 2026)
The owner: "he and I should fight at least a couple of seconds". After `AUTO_AFTER` (0.8 s) without a press, `CarjackFight` raises the
player's guard against a coming blow (always against a haymaker, otherwise 55%) and throws a jab or cross every 0.85-1.35 s; any press
hands control back at once. Measured (rules, 8 seeds, no input): duels of 18.7-32.4 s, the player winning 7 of 8; tapping PUNCH every
0.3 s: 4.8-15.5 s, the player winning 9 of 10. Chosen over "the player just blocks": blocking alone loses slowly and looks passive.

## G-1344: Mixamo pistol hold, draw, hit reactions and the fall (7 Dec 2026)
Clips from Mixamo (downloaded by the owner's account into `D:/tmp-build/mixamo/`, never copied into the repository) are converted
(`tools/blender/mixamo_raw/convert_fbx.py -- <folder>`) and baked into `assets/animations/mixamo_combat.glb` by
`tools/blender/bake_mixamo_combat.py` with `MIXAMO_EXTRA_DIR=<folder>`: pistol_idle (loop), pistol_draw, pistol_lower, pistol_shoot,
reload, hit_stagger (from hit_small_front), hit_big (hit_large_front), death_back, death_forward. The GLB grew from 0.81 MB to 1.89 MB.
Used: a drawn pistol plays pistol_draw (at 1.6x) then pistol_idle on the upper-body layer while the legs keep the gait; `AimPose`'s solved
two-hand hold only takes over as the gun is raised to aim (`CombatFigure._holds_by_clip`), so the shot still leaves along the barrel
to the crosshair. Hit reactions pick hit_stagger / hit_big by band (`ActionClips.REACTIONS`, already preferred when present);
hit_stagger plays over the legs. A plain backwards fall (punch, shot, push; not a thrown dive) plays death_back up to the moment the
hips are down (found by sampling the hips; played in about `Knockdown.FALL_CLIP_TIME` 1.1 s, at most 1.6x), then the rest of the
clip (the legs coming down), and lies as the clip ends (blending into the procedural lying pose lifted the hips 0.5 m on the way,
measured); getting up starts from there. Dives stay procedural. Not used yet: pistol_shoot and pistol_lower (the raised aim stays the solved IK hold so the barrel meets the
crosshair), reload (the game has no reload), death_forward (a face-down body would not match the lying and get-up poses).

## G-1370: Motion-capture gaits and jump from the owner's clips, played at their measured ground speed (7 Dec 2026)
The owner (7 Dec 2026): "jumping action is not good, running, walking action is not good; use Mixamo, we have a lot of resources we are
not utilizing". Clips downloaded with the owner's account into `D:/tmp-build/mixamo/` (never in the repository) are converted to GLB and
baked onto the skin-less MPFB clip rig by `tools/blender/bake_mixamo_moves.py` (the combat bake's pipeline, `cast_animation.py`) into
`assets/animations/mixamo_moves.glb`: idle, walk, run, sprint (loops), jump_start / jump_air (ping-pong loop) / jump_land cut from one
standing jump, and the car clips of G-1371. This reverses G-100/G-101 for that file only: `test_asset_licences` skips it in the
fingerprint test (`OWNER_APPROVED`, which must have a LICENSES.md row) and still checks every other gait under `assets/`.
- **Player and playable cast** (`HumanFigure`): `LocomotionClips` reads the gaits from the file when it is there (else the CC0
  `locomotion.glb`) and, on the retarget worker, measures each gait's **ground speed**: the mean speed at which the planted foot (an ankle
  within 1.5 cm of its own lowest and below the other one, as `test_movement` counts it) goes back under the hips at rate 1
  (`ground_speed`). The swing-range formula of `cast_animation.ground_speed` understates a run (its feet leave the ground) and a
  whole-stance median understated it by 15-19 % (heel strike and toe-off turn the ankle about the heel or the ball).
  Each gait then plays at `speed / ground speed` (`_match`): above its own speed the stride lengthens first (up to `STRIDE_LONGEST` 1.25,
  thighs scaled by `GaitSwing.lengthen_stride`), below 0.65 of it the steps shorten a little (to 0.85; on the player more drops the swinging
  foot onto the ground, where `_plant` stands on it) before the cadence drops, and the
  cadence never exceeds `MATCH_TOP_CADENCE` (walk 140, jog 180, sprint 200; a saree's gentle run 178), past which the feet slip a little
  rather than scurry. The blend bands, sync and the CC0 path are unchanged.
- The procedural arm swing, torso turn, nod, lean and bank (G-263) were drawn for the stiff CC0 clips; the recorded gaits swing and lean
  by themselves, so over them only the turn bank, the style (elbow, lean, stride) and the limp are added (`GaitSwing.apply_over_clip`).
- **Jump:** the recorded take-off (the end of the crouch and the push, from 30 % at 1.3x), the air loop, and the whole landing (touch-down,
  the absorbing squat and standing up) at 1.4x and weight 0.6 so the squat stays a knee bend over the gait (`MOCAP_*` in `HumanFigure`).
- **Street people** (`PeoplePool` / `PersonView`): after the scenes load, each cast member's idle, walk and run are retargeted on a
  worker thread (planted on the support points, as the fight clips, G-634) into an `mx` library shared by every view of that person;
  views play them once ready (crossfade) and their own clips until then. `walk_clip_speed` and the new `run_clip_speed` become the
  measured ground speeds; the walk's top rate before the run is 1.2 (the recorded walk steps at 116 a minute; 1.5 would be 174).
  Below 0.75 of the walk's pace a street person takes shorter steps (to 0.6 of the recorded stride; measured at 0.8 m/s on six
  cast members: the planted foot within 12 % of the body). Shorter steps only where the swing runs (`swing_near`, G-1267): farther people slide a little rather than pay for it.
  No change to the G-1267 budget or the 30 Hz rules: the clips are sampled by the same AnimationPlayers at the same rates.
- `run_jump.fbx` in the owner's folder is the same data as `sprint.fbx` (not a running jump): not used.
- **Rebaked 8 Dec:** the idle is the raw idle's calm first 1.3 s played forwards and back (the raw idle sways about 18 cm
  and the retarget keeps no sideways hips motion, so standing feet slid 5-7 cm). The gait arms no longer close into the body
  (`ARM_IN_SCALE` 0, `ARM_OUT_MIN` 6°, a small additive option in `cast_animation.py`). The idle and sprint wrists turn
  towards rest (`WRIST_TO_REST` 0.5 / 0.4). The arms hang at the sides (G-1372).

## G-1371: Getting in and out of cars on the recorded clips, the door in time with the hand (7 Dec 2026)
The owner: the door's opening and closing looked bad and people should visibly get in and out. Suggestion 2026-12-07 (enter/exit)
option A is followed with the recorded clips (its option C) as the motion: **full the first time each way into a spawned vehicle, quick
after** (vehicle meta `boarded_in_on_clip` / `boarded_out_on_clip`).
- `BoardClips` (pure numbers) holds each clip's windows, measured from the raw clips' hips path (printed by the bake) and checked on
  contact sheets: getting in, the door opens 0.95-1.6 s, the body steps in from 1.9 s, sits 2.35-3.3 s, draws the far leg in and shuts
  the door 4.75-5.25 s; getting out, the door opens 0.3-1.1 s, the body stands 0.45-2.75 s and is clear by 3.3 s (the door swings shut
  behind as before). Full: in 0.9-5.35 s at 1.3x (3.4 s), out 0.15-3.3 s at 1.3x (2.4 s); quick: in 1.25-5.25 s at 2.3x (1.7 s), out
  0.35-3.25 s at 2.2x (1.3 s). A model without door nodes plays a shorter window without the door's part.
  The full exit plays its seated stretch (clip 0.45-2.1 s: the near leg swings out, the body moves under a fifth of the way to the
  door, mostly behind the opening door) twice as fast (`EXIT_HURRY`, `Plan.seconds` / `Plan.clip_at`). Seen from outside, nobody was
  visible for 1.35 s after the door opened. This saves 0.63 s, so the full exit takes 1.8 s.
- `Boarding.use_clip(plan)` retimes the phases after the walk to the door from the plan (open, climb, sit, close or settle; open, stand,
  out, close): the events (`door_opening`, `seated`, `shut`, `free`, `done`) and the phase names stay, so the sounds, the camera and
  the carjack wiring see the same sequence. `door()` and `seated()` follow the clip time; `seat_share()` is the share of the way from the
  door to the seat on the clip's hips path.
- `Driving._pose_board_clip`: the rider's figure plays the clip at the sequence's clock (`HumanFigure.pose_action_at`, on the action
  layer; the clip does not advance by itself), the body moves along the hips path (the retarget keeps no sideways hips motion), its height
  follows the seat blend as before, and the node faces the seat while the whole body is turned about the hips (`HumanFigure.body_turn`)
  so the clip starts facing the door and turns itself onto the seat; the seat pose takes over as the clip sits (`SeatPose` blend, as
  before). The `_r` clips (mirrored in the bake) are for a door on the vehicle's right, the Indian driver's door.
- Kept on the timed poses: a carjack's pull (its struggle holds the door on its own timers), bus aisles, autos and bikes (no hinged
  door), and any rider without the clips (`RiderLink.has_board_clip`; only `PlayerRiderLink` plays them). The car clips are
  retargeted after the figure stands (`HumanFigure._load_vehicle_moves`, `vehicle_moves_ready`): a boarding before they are ready is
  posed as before. `car_pulled_l`/`_r` (a driver dragged out of the seat) are baked but not wired yet (the carjack belongs to the
  combat work). (8 Dec: wired by G-1460; a carjack's climb-in now goes on the quick car clip once the driver is out.)

## G-1372: The arms hang at the sides on the recorded gaits (8 Dec 2026)
The owner (8 Dec): the player's hands and arms were held out in front after the G-1370 gaits. Measured on the player's figure
(side view, shoulder to wrist; wrists ahead of the hips):

| Gait | Arm angle mean, L / R | Wrists ahead, mean L / R | Swing front |
|---|---|---|---|
| idle | 20° / 20°, elbows 30° | 0.18 / 0.15 m | |
| walk | 15° / 0° | 0.14 / 0.03 m | 0.31-0.35 m (37° forward) |
| sprint | 28° / 19° | 0.31 / 0.24 m | up to 94° |

The CC0 gaits it replaced held 9-17° standing and 6-10° walking (0.05 m).
- **Cause: the recorded gaits as baked, plus one runtime layer at a sprint. No other arm layer is involved.**
  - On the clip rig, before any correction, the bake printed these mean arm angles: idle 21° / 24°, walk 14° / 10°,
    jog 13° / 4°, sprint 8° / 9°.
  - In `main.tscn` (scratch probe, unarmed, gun holstered) no other arm layer is on in any state: no action clip, no upper-body
    clip (carry, pistol), no aim, no strike or block, standing, walking, running, after stopping, after punches and after
    holstering. Drawing the gun puts the pistol clip on (arms 47° forward, as wanted); holstering takes it off.
  - At a sprint the swing's least elbow bend for the CC0 clips (`GaitSwing.ELBOW_RUN`, 86°) bent the recorded
    sprint's elbows further and put the wrists 14° further forward.
- **Fix in the bake (`bake_mixamo_moves.py`, new per-clip options in `cast_animation.py`):**
  - Each gait's whole arm is pitched about the body's side-to-side axis by a constant, so its mean forward angle over the
    clip is set: idle 3°, walk 3°, jog 10°, sprint 2° (`ARM_FORWARD_MEAN`). The swing stays in step with the legs.
  - The swing is narrowed (`ARM_SWING_SCALE`): idle 0.4, walk 0.72, sprint 0.75 of the recorded one. The walk keeps a
    stroll's swing (`test_poses`: the hands 0.3-0.5 m fore and aft). The idle's arms moved the hands 3 cm in 0.7 s, so a
    blow's arms could not come back to where they hung.
  - The idle's pelvis tips back 2.5°, with the thighs turned back the other way so the feet do not move (`HIPS_BACK_DEG`).
    The recorded idle tipped it 2.2° further forward than the CC0 one; blows play over the idle's hips, so a jab came out
    2.6 cm lower.
  - The idle's and walk's elbows go half and a quarter of the way back to straight (`ELBOW_TO_REST`).
  - The street cast plays the same file, so it gets the same arms.
- **Fix at runtime:** over the recorded gaits, `GaitSwing.apply_over_clip` and `apply_styled_over_clip` add no least elbow
  bend walking, and a least bend of 72° running (`ELBOW_RUN_OVER_CLIP`, against the CC0 clips' 86°). A gait style's or a
  limp's extra stiffness still applies.
- **The old arms were not brought back.** On the corrected clips the arms hang at the sides standing (3°, wrists
  0.01-0.04 m ahead of the hips) and swing at the sides walking (-14° to 21°). The CC0 walk's arms hardly moved (5° of
  swing); the old procedural swing laid over the recorded legs would have been that stiff walk again.
- `test_human_figure::test_unarmed_hands_hang_at_the_sides` fails if either wrist is far ahead of the hips while unarmed
  (mean / farthest, metres: idle and after stopping 0.10 / 0.12, walk 0.10 / 0.30, jog 0.18 / 0.42). The walk's farthest
  allows a stroll's swing.
  - The run (6.2 m/s) is measured ahead of the shoulders, at most 0.10 / 0.40, the CC0 sprint's 0.09 / 0.36 plus about 10 %.
    A sprinter's 20-26° lean (`test_poses`) alone carries the shoulders about 0.2 m ahead of the hips.
  - Measured from the shoulders, the recorded sprint's arms are no further forward than the CC0 sprint's (0.06 / 0.34 m
    against 0.08 / 0.36 m).
- The recorded idle plays at half speed (`HumanFigure.MOCAP_IDLE_RATE`): one breath in about 5 s. At full speed its chest
  and arms moved the hands 2.7-3 cm in the 0.7 s a blow takes (CC0 idle 0.6 cm), and
  `test_combat_visuals::test_the_arms_go_back_to_the_clip_after_a_blow` (2 cm) failed although the blow itself returned.

## G-1350: built hospitals (7 Dec 2026)
The mapped hospital points lie inside ordinary footprints, which the city draws as hollow houses: a knocked-out player woke inside one
(owner, 7 Dec). Two hospitals are now built: beside the nearest hospital point to the start, and for the game's own Sugam Hospital.
- Positions are planned offline from the world data (`tools/places/plan_hospitals.gd` -> `assets/buildings/hospital/sites.json`): a
  36 x 34 m compound behind the footpath, off roads, rail and water, removing the least mapped building area (start: 3 footprints,
  Sugam: 4).
- `ChunkBuilder` leaves out what stands under a site (buildings in both levels, trees, poles, props, mapped walls and objects, signs).
- One model (`tools/blender/buildings/hospital.py`), one vertex-colour mesh a LOD and one for the paving (about 12,200 / 1,800 / 500 triangles plus the paving, 1.3 MB), colliders
  from its manifest, boards painted at run time in Tamil and English (`HospitalLayer`). The medical plus is teal, never red.
- A knock-out within 3 km of a built hospital goes there (`RespawnPlaces.BUILT_REACH`) and wakes in the forecourt facing the street.
  Farther away the nearest mapped point is used as before, under the G-1351 rule (no hospital is built there).

## G-1351: nobody is put down inside a building or boxed in (7 Dec 2026)
`WakeSpot`: a spot is refused inside any footprint, or when a walk from it (grid search over footprints and fixed colliders) does not
reach a road. `RespawnFlow` uses it for the hospital, the police release and the start of a game; the fallback is the nearest road's
edge.

## G-1450: Colliders for what stood by the street without one; light props give way, benches stop (7 Dec 2026)
The owner (7 Dec): "If I drive cars and hit somewhere, any object, it should hit, it should react. Some places the car is just going
inside, like all the props." Measured first with `tests/tools/collision_audit.gd` (`CollisionCoverage`): every drawn face in the
body band (0.25-1.8 m) is approached from both sides with rays, and the face counts as open (no collider within 0.6 m behind it),
shrunk (more than 8 cm behind) or covered. The results are per kind, with the street objects named after the nearest planned item.
Without the new colliders (`--no-prop-colliders`, at Anna Salai, T. Nagar and George Town, three chunks each):

| Kind | Open (no collider) | Shrunk |
|---|---|---|
| Benches | 100% | |
| Median railings | 95.7% | |
| Mast poles | 50.5% | |
| Tree guards | 37.7% | 41.1% |
| Shelters | 19.6% | |
| Arm poles (their concrete foot block) | 11.4% | 12.1% |
| Kerb lines | 17.1% | 28.4% |

The bus stop's sign pole, the mapped waste baskets, the kilometre stones and the whole street dressing (cones, bins, water drums,
crowd rails, benches) had no collider at all.

Now (`ChunkBuilder.Kit.prop_colliders`, default on):
- Static boxes in the chunk's solids:
  - kilometre stones
  - tree guards (the cage, `GUARD_HALF`)
  - median railings (a wall quad on the median's middle line, `railing_solids`)
  - the shelter's side screens, bench and litter bin (`shelter_solids`)
  - mapped benches
  - a 0.24 m mast shaft
  - every lamp pole's foot block (`Knockables.FEET`): a second box of the same item in `BreakableBody`, which falls with the pole
- New knockable kinds (`Knockables.KINDS`): the bus stop's pole `stop_pole` (60 kg, 8 km/h) and the mapped `waste_basket`.
- The street dressing (`DressingSolids`): the items within 34 m of the focus, at most 64, in one `BreakableBody`. The body is
  rebuilt only when that set changes; the old one is retired off-layer for a second, so a falling piece can still read its place.
  - Bins, cones, drums and rails give way like the street's knockables: `Vehicle` shares the hit by mass, and `StreetKnocks`
    throws the loose piece (`BreakableBody.look` gives its mesh) with dust and the crash sound. The layer stops drawing the item.
  - Benches stand: a car stops and is dented.

After (same chunks): every listed kind is within 0-5% open:
- benches, poles, shelters 0%
- median railing 1.0% open, 8.8% shrunk
- tree guards 4.5% and 6.3%

`test_street_solids.gd` holds these limits, and `test_prop_hits.gd` drives a hatchback into each new kind:
- At 27 km/h the cone, bin, drum and rail fall and the car keeps 26-27 km/h, health 100.
- The bench stops it and dents it.

Cost (headless, `collision_audit.gd --mode=city`):

| Measure | Before | After |
|---|---|---|
| Shapes, start (3 chunks) | 169 | 265 |
| Shapes, George Town (4 chunks) | 139 | 229 |
| Shapes, Anna Salai (5 chunks) | 105 | 165 |
| Trimesh triangles, start | 6680 | 7376 |
| Knockable items, start | 151 | 156 |
| Adding one chunk's collider bodies to the tree | 0.2-1.0 ms | 0.2-0.8 ms |

The street dressing adds one body of at most 64 boxes, rebuilt only on a set change. The physics step time could not be measured
cleanly here, because the streamer's own work runs in the same frames. No phone was measured.

Not changed:
- gates (left open for the walk routes)
- the Blender pack buildings, the place kits and the tree trunks; measured, see
  `suggestions/2026-12-07-godot-collision-gaps-left.md`

## G-1345: Shots reach civilians up to the gun's range, adults only (7 Dec 2026)
The owner: "I am not able to attack any NPC ... after some time they should die". Reproduced in the real game
(`tests/tools/fight_probe.gd`, `main.tscn`, a new game): **fists work** (an adult walker: jab flinches, the second blow knocks them down,
the next blow once they are up kills, 2 of 2 walkers; a crowd adult is down on the second blow), but **shots never touched anyone more
than 6 m away**: `CombatWiring` gave `GunPlay`/`Combat.shoot` the melee list (`CIVILIAN_REACH`, 6 m), so a bullet passed through every
person beyond it. Now `_between_steps` also builds `_shot_civilians`, adults within `SHOT_REACH` (45 m, the pistol's range) at the
player's level, through the same `FightSafety.adults_only` filter (children and anyone whose cast entry is unknown are never in it);
the guns (aim assist and the rules' pellets, which still stop at walls) use it, the fists keep the 6 m list. Station platform crowds
are still only queried within `WITNESS_REACH` (15 m). The long list is only filled while a gun is out (with hands free or a bat it
stops at the melee reach), so a busy street costs no Dictionary per passer-by each step. Measured in the probe (`--only=gun`): a walker 7.0 m away is in the shot list (before: in neither list); raising the
drawn pistol 0.09 rad off them, the aim locked on (camera 0.014 rad off after the snap), two shots hit and the walker died.

## G-1346: The carried bag is drawn: a yellow cloth bag from the right palm (7 Dec 2026)
`CarryPose` drew no prop for `&"bag"` (the place customers who carry a bag, `PlaceView`): the right hand closed round nothing. Now
the bag carry hangs a yellow cloth shopping bag (manjappai, the everyday Chennai bag; `LowPoly.CLOTH_YELLOW`, the shared palette's
yellow, one draw call, 6 boxes) from its handles in the right palm (`BAG_SIZE` 0.08 x 0.34 x 0.30 m, `BAG_HANDLE` 0.12 m). Original
shape, no asset. Test: `test_combat_visuals.test_a_bag_hangs_from_the_right_palm`.

## G-1451: The player's drawn body is held off walls it slides along (7 Dec 2026)
The owner (7 Dec): "In some places I am going inside, my legs and arms are going inside the home." Measured with
`tests/tools/collision_audit.gd --mode=body` (`SkinPoints`: the figure's skinned vertices posed on the CPU every physics step):
- The collision cylinder has a radius of 0.32 m. The drawn body reaches 0.34-0.40 m from its axis standing, 0.67 m walking
  (0.64 m ahead) and 0.80 m running (0.73 m ahead). The hips stay over the axis (0.01 m), so the cause is not a root offset.
- The figure faced the stick, so pushed into a wall at an angle it slid along it facing into it, mid-stride.

Now `PlayerController._hold_off_walls`, with the stick pushing the body along a wall or a pole:
- A cylinder of radius `SENSE` round the body, from chest height up (`SENSE_FROM` 0.9 m, so stairs and ramps are not sensed),
  finds the nearest point on the world layer.
- The velocity towards that point is cut so the body keeps `clear_at(speed)` from it: 0.06 m standing, 0.26 m walking, 0.36 m
  running. This is scaled by how much the stick slides along the wall (`2 * along`, capped at 1).
- Pushed straight in, the body still meets the wall, so points by a wall stay reachable (`test_player`'s wall and the
  footbridge routes of `test_walk_bridges_and_stairs`).
- Turned aside by a wall, the figure faces the way it actually goes.
- The gap is measured from the nearest point, not along the face's normal, so a door jamb beside the walker is passed (the
  0.9 m doorway case).

`--no-keep-clear` on the command line switches it off.

Deepest skin past the wall face, `--before` against after, same build and animations (8 Dec 2026, the frame counts are those
with skin more than 1 cm in):

| Case | Before | After |
|---|---|---|
| Walking at 60 degrees | 0.278 m (116 of 180 frames) | 0.075 m (11) |
| Walking at 30 degrees | 0.198 m (73) | 0.000 m (0) |
| Running at 60 degrees | 0.296 m (73 of 96) | 0.037 m (2) |
| Running at 30 degrees | 0.123 m (64) | 0.000 m (0) |
| Walking straight in | 0.110 m | 0.135 m (not changed: the gait's stopping pose) |
| Running straight in | 0.165 m | 0.115 m (not changed: the gait's stopping pose) |

`test_body_clear_of_walls.gd` holds 3 cm at 60 and 30 degrees, walking and running, plus the doorway, the kerb and reaching a
wall straight in. It fails with `--no-keep-clear`. The audit's longer push (3 s) still finds 0.075 m walking at 60 degrees,
for 11 frames while the figure turns.

Tried and dropped (each measured):
- A cast along the velocity only saw a wall within reach * sin(angle), so at 30-60 degrees the body still got to 0.34-0.38 m.
- Holding off straight-in approaches too, as a fixed clearance, a clearance that eases down, or slowing to a creep: each
  broke reaching a wall (`test_player`, the Egmore and Park footbridges, the 0.9 m doorway) or walked the stride into the
  wall while creeping.

Not fixed:
- The stopping pose walking or running straight into a wall still reaches 0.11-0.2 m in. That is the gait's stop (an
  animation fix: shorten the stride when blocked).
- Low things below chest height (benches, bollards, low walls) are not sensed.
- Vehicles are not sensed (boarding walks the player to the door).
- One player-only shape query per physics step on the ground; NPCs are untouched.

## G-1380: A burning traffic vehicle: the driver gets out, a wreck is passed (8 Dec 2026)
An adult driver is drawn in the seat as the flames start, gets out after 1.2 s and runs. Once burned
out the vehicle is a wreck (`AgentSystem.Agent.wreck`): kept out of as an obstacle, not queued behind
and not parted from as a box (that took 36 s to pass). The player staying in a burning vehicle loses
`VehicleHealth.DRIVER_BURN` health a second.

## G-1381: pistol_shoot, reload and death_forward are played (8 Dec 2026)
A pistol shot plays the first 0.6 s of `pistol_shoot`; ammo picked up for the drawn pistol plays
`reload` (there is no magazine rule, so it is a gesture); someone killed by a push from behind below
5 m/s falls on their face.

## G-1382: The seat point stays; the drawn body sinks into the cushion (8 Dec 2026)
A manifest's `seat_drop_m` beyond the head-room rule is `pose.sink` / `SeatPose.sink`: the pelvis is
drawn lower, the grips, pedals and `VehicleType.driver` do not move. Lowering the seat point put the
hips inside the cushion mesh and the driver's view behind the dashboard.

## G-1383: The wanted level climbs one star at a time (owner, 8 Dec 2026)
One incident raises at most one star; after a rise the next needs `Wanted.RISE_GAP` (12, 20, 30,
45 s), so five stars take at least 107 s of crime; heat is never banked past the next threshold.
Thresholds are unchanged (they already rise: 1, 5, 12, 22, 35). A police car's crew killed by their
own crash counts against the player only with the player's vehicle right there. Replaces the
two-stars-at-once and three-stars-at-once rules of TD-28, TD-30, G-917 and G-1010 and their tests.
Missions that set a level (`evade`, `heat_raised`) and cheats still set it directly.

## G-1384: The title screen and home end the chase (owner, 8 Dec 2026)
The world runs on behind the title, so the police went on chasing and their siren was set again each
frame after `Sound.suspend()`. `CombatWiring.on_game_state` clears the police on `title` and `home`.
Consequence: pause, title, continue loses the police.

## G-1385: FIRE under a thumb (owner, 8 Dec 2026)
A tap shorter than raising the gun fired nothing: a press is now kept until its round has left.
The thumb on FIRE turns the view when dragged. Picking up a different gun no longer puts the drawn
one away.

## G-1480 to G-1483: loading decisions renumbered (packed start data, quick first level, early loads, early PLAY) (8 Dec 2026)
The loading work of 7 Dec used G-1340 to G-1343 in code comments, numbers the combat work had also taken (above). They are
now G-1480 (packed start data, `BootPack`), G-1481 (phones show each chunk's quick level first), G-1482 (model and landmark
loads started early) and G-1483 (PLAY behind the title waits only for the essentials). The comments were changed in
`boot_pack.gd`, `boot_pack_build.gd`, `fusion_tile.gd`, `regional_world_source.gd`, `building_pack.gd`, `building_meshes.gd`,
`chunk_streamer.gd`, `main.gd`, `city_life.gd` and their tests. `city_world.gd` and `chunk_builder.gd` still say G-1341 and
G-1342: other agents were editing them, so they were left alone (rename them when those files are next touched).

## G-1480: packed start data, checked and kept (8 Dec 2026)
`src/game_world/boot_pack.gd` and `tools/boot_pack/boot_pack_build.gd` (left unverified on 7 Dec) were reviewed and the data
built: 47 `world/tiles/*/fusion_index.bin` (516 KB), 47 `roads_packed.bin` (7.7 MB) and
`assets/buildings/pack_100/baked_meshes.bin` (4.3 MB), in 43 s. Each record carries a version and the size of the files it
was made from; a missing, old or stale record falls back to computing (`-- --no-boot-pack` forces that for comparisons).
`tests/unit/test_boot_pack.gd`: packed == computed for every tile's fusion index, roads and the 100 building meshes, plus the
two stale cases: 6 tests, 5,624 assertions pass. Rebuild with
`godot --headless --path . --script res://tools/boot_pack/boot_pack_build.gd` after any change to the roads, the fusion tiles
or the building pack; `test_boot_pack` fails on stale data.

Measured on the PC (`tests/tools/load_profile.gd`, headless, one piece after another), without and with the packed data:

| Piece | Computed | Packed |
|---|---|---|
| Origin tile roads | 1,748 ms | 374 ms |
| Roads of the 9 start tiles | about 13.2 s | 2.2 s |
| Start tile fusion | 7,114 ms (+252 MB) | 12 ms (+1 MB) |
| Building pack | 2,752 ms | 505 ms |
| Static memory at the end | 726 MB | 473 MB |

Still computed at start: the start tile's layout (about 2.2-2.6 s), the clearway (2.0 s), the first chunk (1.7-2.4 s).
APK: the owner's build of 8 Dec 09:12 with the packed files is 306.5 MB (293.4 MB before), under the 400 MB gate.
Not measured: time to title on the phone with and without the packed data. The phone build of 8 Dec still showed the title at
about 70 s on a first start, with step 3/5 (building the streets) about 50 s of it, so the packed data alone does not reach
the 30 s gate.

Kept on purpose: the staleness check uses file sizes, not hashes (a hash would read every source file again on the phone);
`test_boot_pack` compares packed with computed for all tiles, so same-size stale data is caught there.

## G-1483: a failed loading step releases a PLAY that waits for the essentials (8 Dec 2026)
On phones PLAY behind the title awaits `essentials_ready`. A loading step that failed before it never emitted it, so that
PLAY waited for ever under the failure screen. The failure path now emits it when the essentials were not reached; `play()`
then sees the failed state and stops.

## G-1484: MissionsLayer's slow lines are rebuilt four times a second on Low (8 Dec 2026)
The phone measured MissionsLayer at 12.7 ms a frame. Each piece of its per-frame update, timed on the PC (headless, a flat
test ground with the real content, ms per update): status 0.16, vehicle list 0.20, target 0.10, marker and arrow 0.35,
entrance rings and offers 0.35, TALK prompt 0.19, money and clock 0.17, mission panel (`MissionSession.view` plus
`MissionHud.set_mission`) 1.33, place prompt 0.09, fare people 0.18, minimap 0.43 when due; the whole `_process` 3.5-4.6 ms.
Nothing in it was a single large cost: it was the sum of strings, dictionaries and label updates built every update.

On Low (`hud_every` > 1) the slow part (vehicle list, entrance rings, offers, TALK and place prompts, money, clock, the panel
text) is now rebuilt `SLOW_STEP` (0.25 s) apart, or at once after the player moves `SLOW_MOVE` (3 m). The marker, its distance
on the panel, the arrow, the fare's people and the minimap still follow every update. Desktop and High (`hud_every` 1) are
unchanged. `-- --no-lean-hud` (or `MissionsLayer.lean = false`) turns it off.
`test_missions_layer.gd::test_on_low_the_slow_lines_wait_but_the_distance_keeps_up` holds the distance following, money
waiting at most one slow step, and desktop updating on the next frame.

Not measured end to end: the A/B run in the full game (`frame_profile.gd --ab-lean`) and the standalone A/B bench were both
stopped (low memory, slots starved). From the pieces above, three updates in four skip about 1.2 ms of the PC's 3.5 ms; the
phone gain is unknown. Medium (`hud_every` 1) does not get it.

## G-1460: The carjack on the motion-capture clip: dragged out, thrown down, up again, then he reacts (8 Dec 2026)
The owner (28 Nov): "open the door, pull the driver out, throw him down, get in, shut the door, drive", and the brief of 8 Dec
(top priority): theft of occupied vehicles that looks and plays real, on the Mixamo "pulled from seat" clip already baked as
`car_pulled_l`/`_r` in `assets/animations/mixamo_moves.glb` (nothing used it). Before this, the driver was teleported from the
seat to 0.9 m outside and stood with his hands up (G-128; the test `test_a_driver_who_steps_out_calmly_without_a_fall`); the suggestion of 7 Dec (enter/exit vehicles) called it
"no grab, no drag; the driver vanishes from the seat and appears beside the car". This replaces that "no fall" step-out for
every carjack but a bus's.

What happens now (car, taxi, goods carrier, auto, two-wheeler):
1. The player walks to the door and yanks it open (the boarding's `open`), as before.
2. **Grab.** `Boarding.step` emits `grab` when its `pull` phase starts. `Carjacking._begin_pull` picks the clip for the side the
   player stands (`PullOut.clip_name`: `_r` is the raw mirrored), reparents the driver to the street people's pool and plays
   the clip from 0.9 s (a moment of him seated) on `PersonView.pose_move_at`, at 1.2x the recorded pace. A two-wheeler's
   rider starts at 1.95 s (the lift), blending in from his own straddle over 0.25 s, so his legs never pass through the tank.
3. **The hips follow the recording.** The retarget carries rotations only and plants the soles (G-61), which a body in the air
   or lying cannot use, so `PullOut.PATH` holds the raw clip's hips path (measured from the FBX, in standing-hip heights:
   about 1.16 out to the side and 1.64 back), scaled by the figure's hip height. Until the lift (1.9-2.6 s) the height is the
   seat's, after it the clip's own height over the ground; a wall or parked car in the way shortens the throw (`room_scale`,
   at least 0.45 of it). From the end of the lift (2.6 s) no joint is under 6 cm of the ground (as `Knockdown`).
4. **The player's hands on him.** From the grab the player's right palm holds the driver's near wrist and the left his
   near upper arm (`CombatFigure.apply_grip`, `RiderLink.pose_grip`, `PullOut.grip`: closing over 0.25 s, letting go over
   0.3 s from the throw at 2.85 s of clip); an arm that cannot reach is stretched towards him.
5. **Pulled.** The boarding's `pull` lasts until the player has thrown him and let go (`PullOut.THROW_AT + GRIP_OUT`,
   `Boarding.set_duration`; the brief of 8 Dec: drag him out, put him down, then get in); then the crime is reported as
   before (G-720 rules unchanged) and the reaction is rolled (run 55 / fight 30 / chase 15, J1).
6. **The player gets in while he is down** (run and chase): the climb-in goes on the quick car clip from the step in, through
   the door already open (`Boarding.use_clip_after_pull`, `Driving._use_board_clip_after_pull`; G-1371's clips). A driver
   who will fight holds the climb-in until the duel is decided, as before.
7. **Lands and lies.** He lands on his back at 3.35 s of clip; at 4.2 s the figure is put down where the hips are
   (`PersonView.lie_after_move`) and held as posed (`Knockdown.hold_posed`) for `Carjack.lie_time` (run 0.45 s, fight 0.25,
   chase 0.3). The get-up clip is turned to lie the way he lies (`Knockdown.lying_turn`), so he does not spin on the ground.
8. **Gets up and reacts** (`_step_rising`), turned to the player, with a caption over his head (the recorded voices are
   wordless; the words are i18n `jack.say.*`, Tamil marked "needs native review"):
   - run: "Help! Somebody help!" / "ஐயோ! யாராவது காப்பாத்துங்க!" and runs off; or, for half of the runners
     (`Carjack.PLEAD_SHARE`), "Okay, okay! Take it, take it!" with his hands up for 1.3 s first (the owner's "gives up");
   - fight: "Hey! That's my car!" and the duel of `CarjackFight` (unchanged);
   - chase: "Thief! Stop, thief!" ("திருடன்! திருடன்! பிடிங்க!") and he runs after the car, facing it (he ran facing away
     before: fixed), for up to 7 s.
   His reaction goes on after the player has driven off (it no longer stops when the taken vehicle is handed over).

Kept as before, on purpose:
- A **bus** driver keeps the timed beat (pulled down the steps, set beside the door, hands up): the clip is a car seat's.
- **Clip not ready**: the old beat, logged `no_clip` in `Carjacking.pull_log`. The clip is retargeted per person (a worker
  thread, cached): `Carjacking` warms it for every traffic driver of the cast in the background, one at a time from 6 s into
  play (`WARM_*`, about 9 people), it is asked for again at the swap, and the grab waits up to 2.5 s with the hands on him.
  On the phone of 8 Dec 9:19 (1 s wait, no warm-up) the old beat probably ran: not checked on the phone since.
- **Parked vehicles**: GET IN on a parked car is the full car-enter clip the first time, quick later (G-1371, option A of the
  suggestion); no lock, window or alarm beat (not built, see below); the theft rules are G-720's (no star while not wanted).
- **Children** are never drivers (`CastPicker`, `test_traffic_drivers_are_never_children`), so never pulled or hurt.


Measured in the real game (`tests/tools/carjack_shots.gd`, `main.tscn`, 915x412, Compatibility renderer, 8 Dec; times
from the take-over in game seconds; frames in `D:/tmp-build/carjack-shots/run1/` (before the camera and out-first fixes)
and `run2/` (after)):
- Taxi, a runner (run2): door opening 0.70 s, the hands on him 1.35 s with the door at 65 degrees, out and let go 3.08 s,
  landed 3.30 s, the player seated 3.80 s, door shut 4.67 s, the driver up 6.10 s with "Help! Somebody help!" and running.
  He landed 1.45 m out from the car's centre line and 1.62 m behind its centre; hips 0.14 m over the road lying; his hips
  came no closer than 0.53 m to the player's while he was dragged. The hatchback of run1: the same beats within 0.15 s up to
  the door shutting.
- SUV (run2): door 65 degrees at the grab, landed 1.49 m out and 1.40 m back, the player seated 3.93 s, door shut 4.80 s.
- Auto (no door, run2): dragged off the bench out of the player's side, landed 1.05 m out and 1.46 m back, hips 0.12 m
  lying, 0.77 m from the player at the closest, the player seated 3.47 s.
- Two-wheeler (cruiser, run2): lifted off the saddle from 0.70 s, landed 1.09 m out and 1.81 m back, the player seated 2.37 s;
  hips 0.07 m over the road lying (lower than the cars': see "Not done").
- hatch_a in traffic (no door leaf, run1): taken as a hatchback (G-1461), the door at 65 degrees.
- Every take ran the clip, none the old beat (`pull_log` has `clip`, never `no_clip`).
- The game camera kept the on-foot heading while it followed the car: from the kerb side the car hid the door, the grab
  and the drag (run1). `DrivingWiring._carjack_view` now eases the camera (2.5/s) to 58 degrees off the car's tail on the
  door's side while a pull-out boarding goes on: in run2 the open door, the player at it and the driver on the road are in
  view from the yank to the drive-off.
- Played as recorded he left through the bodywork behind a front door (the recording's door is further back): the
  backwards travel now waits for the sideways one (`PullOut.OUT_FIRST`); in run2 he comes out of the door opening.

Tests: `tests/unit/test_carjack_pull.gd` (new: the path starts on the seat and lands out of the door on its side and behind,
mirrors, never jumps more than 9 cm a step at 60 Hz, the lift, the room scale, the beats in order, the boarding's
grab/set_duration/clip-after-pull, the door open from the yank to the slam, the plead share and lie times).
`tests/scene/test_city_life.gd`: `test_a_driver_who_steps_out_calmly_without_a_fall` became
`test_a_driver_who_runs_is_thrown_down_gets_up_and_runs` (changed on purpose: the old "no fall" is superseded by the owner's
28 Nov words and the 8 Dec brief; the fallback without the clip still asserts no fall); `_ride_off` waits for the runner once
he is up (he used to be running when the player sat down); new `test_take_over_a_moving_auto_pulls_the_driver_off_the_bench`;
the bike test checks the clip's beats. Review frames: `tests/tools/carjack_shots.gd` (not a test).

Not done:
- Parked theft has no lock, window smash or alarm, and nobody shouts at a parked theft (G-720: no star while not wanted).
- The voices are the wordless recordings plus a caption; Tamil voice lines need the owner's yes (recording people or paid TTS).
- The player does not step back with the drag: he stands at the door and the driver is thrown past him (measured in the
  review shots), and the grip stretches his arms when the driver is beyond reach.
- Bus drivers keep the timed beat; a lorry (goods) uses the car clip from a high cab (no step-down).
- A two-wheeler's rider lies with his hips 7 cm over the road (cars' 12-15 cm): it looks right in the frames but is
  close to the 6 cm floor.
- Not checked on the phone (POCO M6 Pro): one more retarget per swapped driver on a worker, cached per person.

## G-1461: A carjacked car always has a door that opens (8 Dec 2026)
The owner played the phone build of 8 Dec 9:19: "THE DOOR DOES NOT OPEN". Found with `tests/tools/door_probe.gd` (builds every
look's model as the carjack swap builds it and swings leaf 0): the door code works wherever the model has a door node, but
only 8 looks have one that moves (hatchback, sedan, taxi, suv, saloon, coupe, goods_carrier 65-70 degrees; the ambulance;
buses fold theirs). 11 of the owner's closed car models have **no door leaf**: hatch_a, hatch_b, sedan_b, electric_suv,
sport_coupe, sport_coupe_b, compact_coupe, widebody_coupe, super_gt, truck_a, truck_b (about 44% of the cars in
`AgentPresets.chennai_mix`), and two-wheelers (32% of traffic) and autos (18%) have no door at all. So about three carjacks
in four could not show a door, and a door-less car's driver was pulled out through the closed bodywork.
- `Carjacking.DOOR_LOOKS` / `door_look`: a closed car whose model has no door leaf is taken (`_swap`) as the nearest look of
  its class that has one, in its paint: hatch_a/hatch_b to hatchback, sedan_b to sedan, electric_suv to suv, the four
  coupes and super_gt to coupe (police to taxi, not in traffic). The driver sits at that model's seat (`last_seat`).
  This changes the car's shape when it is swapped in (as it stops for the player or at TAKE OVER): visible to someone
  watching closely. The real fix is door leaves cut from those GLBs (Blender, about half a day each, suggestion
  2026-12-07 question 3).
- The lorries (truck_a/b) keep their look and have no door that moves (nothing in their class has one).
- Autos and two-wheelers have no door: the driver is dragged off the bench or the saddle on the same clip, out of the side
  the player stands (a two-wheeler's rider from the lift, G-1460).
- `test_a_carjack_swings_the_drivers_door_open_then_shut` (test_city_life): the drawn door node's angle is over 45 degrees at
  the grab and when the driver is out, and under 3 degrees once the player drives (the unit tests measured `Boarding.door()`
  only, which moved while no door did).

## G-1386: Footway colliders by the railway (8 Dec 2026)
A footway lower than the headroom is left without colliders only where its parapet is within
`DeckMeshes.FOOT_RAIL` (2.4 m, was 3.2 m) of a ground track's centre line. The 3.2 m rule removed the
floor of ten segments of the Egmore footbridge stairs, whose parapet stands about 2.9 m off the line.

## G-1700: Open shop fronts are rooms cut into the facade, goods and keepers come from a layer (8 Dec 2026)
The owner approved the shop prototypes ("Build the 3D models and plug them into our places"). A shop is a bay of a
ground-floor shop wall whose shutter is replaced by a room 2.4-2.7 m deep, built with the chunk on the worker thread.
- `OpenFronts` (`src/game_engine/city/shop_fronts/`) decides which bays open: the board's category maps to a kind
  (`KINDS_BY_CATEGORY`, e.g. vegetables to fruit or vegetables, pharmacy to medical, the new board 48 CARROM CLUB to
  carrom), picked by a CityHash salt so a building always opens the same bays. A bay opens only when a room of
  `MIN_DEPTH` fits inside the outline (`room_depth` tests three back points), so shallow buildings keep their shutters.
- The room (side walls, ceiling, floor and a back wall showing the lit-shop picture) is baked into the chunk's walls and
  kit meshes: far away the street shows open, lit fronts at no extra draw call. `BuildingMeshes` records an
  `OpenFronts.Spot` per open bay (`Build.shop_spots`); the shutter and the band over the bay are drawn around it.
- Guaranteed shops near the start: `tools/shops/bake_shops.gd` lists the open-able bays within 450 m of the spawn and
  writes `data/shops/start_shops.json` (fruit, tea, juice, vegetables, snacks, grocery, medical, mobile, fish, carrom,
  then the second tier). A start entry overrides the kind and the board's category.
- `ShopsLayer` (`src/app/shops_layer/`) draws the counter, awning, rolled shutter, tube light and goods of the shops near
  the player as MultiMesh instances, one draw call per mesh: levels by preset (near/far/shops/keepers) Low 16/34/10/3,
  Medium 22/46/16/4, High 30/70/28/6 m and counts. Goods have a near (5k triangles or fewer) and a far (900 or fewer)
  mesh. Desktop High is a preset like any other; nothing else on desktop changed.
- Keepers are adults of the trade (`data/shops/shops.json` cast lists, checked against `CastPicker.is_minor` in the
  data test and again at runtime), for the nearest few only, loaded one figure model at a time through the pool's
  threaded loads when first needed, never at start.
- The player does not enter: the wall colliders on the outline stay, the counter is served from the footpath.
  ACTION (`P_TALK`) within 2.4 m of the opening opens `ShopPanel`, a touch panel over the paused game: rows with price
  and effect, dimmed when the purse cannot pay. Money is the missions' purse (`MissionRunner.charge`, saved).
  Food and drinks heal at once, carried things go in the places bag (`PlaceShop.basket`, its save section). Healing bag
  items (first-aid kit, ORS) are offered as USE on ACTION when health is under 60. Carrom is a paid turn with a prize
  that loses money on average (no money machine).
- Assets: one modular kit plus 19 goods sets, built in Blender from Poly Haven CC0 models and textures, one 2048 atlas
  (`assets/shops/`, `shops_manifest.json` lists every source). No brands, no blades as goods.

## G-1710: Fuel tanks: cars, autos and two-wheelers run dry; buses and service vehicles do not (8 Dec 2026)
`FuelTank` (`src/vehicles/fuel/`): two-wheeler 10 L, auto 8 L, car 35 L, burned by distance over a game range of
14 / 12 / 18 km per tank (shortened from real ranges so a fill matters in a play session), plus 0.02 of a tank a
minute idling. A vehicle the player takes has 25-85% (stable per vehicle id). Low at 15%. `FuelWiring` (priority -5,
after driving's controls) burns the driven vehicle's tank and, when empty, holds throttle so the vehicle only creeps
at walking pace (1.3 m/s, "push it"); buses, ambulances, police and trains have no tank. Tanks are not saved yet: a
vehicle left and taken again keeps its tank in the session only.

## G-1711: Petrol bunks from the map's fuel stations, filled at the pump (8 Dec 2026)
`tools/shops/bake_shops.gd` fits a forecourt (full 16x14 m, or compact 12x9 m) beside the nearest carriageway of each
mapped fuel station, clear of buildings and roads, and writes `data/shops/petrol_bunks.json`: 98 of the 261 mapped
stations fit (the rest sit inside dense blocks). `ShopsLayer` streams the bunk model (canopy, islands, pumps, kiosk,
colliders) within 220 m, a far mesh beyond 80 m, an attendant within 40 m, and a PETROL board using the city's sign
atlas (no brand). ACTION is hidden while driving (E exits), so the fuel gauge shows a PETROL button when the vehicle is
slow on a forecourt; on foot, ACTION at an island opens the same panel (₹100, ₹200, full tank, a 5 L can at ₹600).
Petrol is ₹105 a litre. With a can in the bag, POUR CAN shows on the gauge (driving) and on ACTION by the last vehicle.
The gauge is a bar on the speed plate with a line above it ("LOW · bunk 1.2 km" and an arrow, "EMPTY · hold GAS to
push") shown only when it matters.

## G-1600: Street props as weapons, nothing sharp (owner, 8 Dec 2026)
The owner asked for "funny, blunt props as weapons: STRICTLY NO knives, sickles, blades or anything sharp". There are ten
props (`src/combat/fight_props.gd`, class `FightProps`): coconut-leaf broom, dosa ladle, frying pan, chappal, umbrella,
badminton racket, plastic stool, steel tiffin carrier, dried fish (karuvadu) and banana stem.
- **Rules.** A prop is a melee weapon in `Weapons`' spec shape (`Weapons.spec`/`is_weapon` take it), so drops, pickups,
  `Arsenal.melee` and the swing code use it as they use the bat. The blow's move is the prop id: `Melee.hit_reaction`,
  `MeleeFeel.blow` and `Strikes.windup/recover` give each prop its own reaction, feel and timing.
  - The pan and the stool floor a standing fighter.
  - The broom and the banana stem sweep everyone in the arc.
  - The umbrella, racket, stool, tiffin, fish and banana stem break after 2 to 6 hits (`propBroke`).
  - A chappal in hand is thrown at a locked fighter out of reach (up to 12 m, a projectile that lands and can be picked
    up again).
  - Fighters swing props with the bat's strike and a longer wind-up for heavy ones (`FightProps.ENEMY_WINDUP`).
  - Every number is a design estimate against fists (34) and the bat (50).
- **Held, not owned.** `Arsenal.prop` is never saved. It is let go (laid at the feet) when another weapon is drawn, at
  holster, or in a vehicle. A prop is picked up only with the hands free of a gun and another prop
  (`DroppedWeapons.may_take`).
- **Models.** Code-built with `LowPoly.Builder` and the shared 16-colour palette (`WeaponModels`, each within the 160
  triangle budget, no texture, no licence row needed: original, made in code). Two holds (`WeaponModels.HOLD`, `AimPose`):
  long props over the shoulder like the bat, short ones low in the hand.
- **The broken bottle (G-433) is retired** because it reads as sharp. `test_low_poly` checks no sharp-named model exists.
- **Sounds.** `PropSounds` (src/audio/prop_sounds.gd) synthesises one sample per material in memory: the pan's bong,
  the ladle's clink, the tiffin's clank and rattle, slap, thwap, twang, plastic knock, thud, swish and a break crack.
  Like G-1303 there are no files and nothing to licence. They are rendered on a worker thread at load. Nobody has
  listened to them yet; they are stand-ins until recordings are chosen.
- **Stalls.** Vendors and shopkeepers who defend grab what is at hand: broom, pan, ladle or banana stem
  (`NpcRules.FIGHT_WEAPON`).

## G-1601: Street hard cases: squaring up, guard, surround, knock-outs, giving up (owner, 8 Dec 2026)
"Some adult NPCs (not all) have the nerve and strength to fight back or start trouble ... they chase, surround, block,
get knocked down, get up, give up and run. Clear tell before a hit." A profile (`StreetToughs.PROFILES`: rowdy, gang,
vendor, auto_driver) on a `Combat.Enemy` (`Combat.apply_profile`) sets health, damage, how long a hit rocks them,
guard, nerve, style, prop, chappals to throw, cash and how long they square up. Enemies without a profile (stage
thugs, police) behave exactly as before.
- **Squaring up** (`taunt`): they walk up shouting (`enemyTaunt`) and throw no blow. The time runs while they are close
  (a quarter as fast further off). They walk up at 2.2 m/s, faster than the player walks (1.4) and slower than a jog
  (2.8), so jogging 15 m off lets it go. The first blow from either side, or the time running out, starts the fight.
- **Guard:** a light blow from the front may be blocked (a quarter of the damage, `enemyBlocked`, the guard pose). Two
  in a row drop the guard. A kick, a heavy blow, the finisher or a counter always goes through.
- **Surround:** two still attack at once (`Melee.choose_attackers`); the waiting hard cases take evenly spaced places
  round the player, starting across from the attacker, instead of circling in a bunch.
- **Knocked out, not killed, by blows:** a hard case emptied by a blow lies 4.5 s, drops his prop and gets up to run.
  Guns, vehicles and blasts still kill.
- **Giving up:** under their nerve (`give_up_below`), after `floors_to_quit` knock-downs, or once half the group is
  down or gone (`morale`), they run (`enemyGaveUp`, `enemyFled` after 7 s or 22 m).
- **The tell:** a fighter's wind-up is unchanged (0.4 s plus the move, longer from behind), plus the prop's extra
  wind-up and 0.65 s for a throw. `StreetBrawls` draws a chevron over the fighter: amber, red for a heavy prop, a bat
  or a throw, growing as the blow comes. A thrown chappal can be dodged (it flies past) or blocked.
- **Gangs with props:** a gang crew's unarmed member carries a gang prop (stool, banana stem, umbrella or tiffin).
  Every unarmed member has the gang profile; the bat and the pistol stay.
- **Children and students:** one rule, `FightSafety.protected(id, entry)`, covers any minor (child, age child or teen),
  any student or school id whatever age the cast gives, and anyone unknown. It is used by `NpcRules.courage_of` (0:
  never fights or is lent), the combat targeting map (`FightSafety.adults_only`), `Fighters`' refusal list,
  `StreetReactions.lend_walker` and `_lend`, `CivilianDefenders.lend`/`join_trouble` (nobody without the cast) and
  `StreetBrawls`' pick. Cash comes only from hard cases, so never from them. A first draft listed the teen sports
  student among trouble-makers; the test caught it and it was removed. Vehicles, blasts, carjacks: G-1604. Fights keep
  children away as before.

## G-1602: Street trouble, at most two or three at once (8 Dec 2026)
`StreetBrawls` (src/app/combat_wiring/street_brawls.gd) starts trouble with walkers lent through
`StreetReactions.lend_walker` into one group (`CivilianDefenders.join_trouble`, "row:<n>"). It only starts on foot,
not wanted, with no fight, job, story or defeat objective on.
- **Bump:** running (3 m/s and up) into a grown man of the trouble cast: by his courage, he squares up (an auto or cab
  driver as `auto_driver`, with a chappal to throw when the player is 4 to 11 m off).
- **Rowdies:** every 150 to 300 s, a one-in-two chance that the nearest trouble-cast man 8 to 32 m off picks a fight,
  with up to two grown men within 7 m of him.
- Two street props lie at hand 2.5 to 5 m from the player when trouble starts.
- **Phone cap:** trouble-makers at once = 2 when the fighters' cap is 10 or less (the phone presets), else 3
  (`set_fighter_cap`). Defenders keep their own cap of 2.

## G-1603: Cash from a downed hard case, under a job's pay, a crime when seen (owner, 8 Dec 2026)
A hard case drops his cash once, at the first knock-down (`cashDropped`): rowdy 10 to 35 rupees, gang 15 to 40, auto
driver 20 to 45, vendor nothing. Three is the most in a group, so a group's most (135) is less than the least a job pays
(154, `content.json`); a test reads the jobs and holds it under. A bundle of notes (no currency design) lies for 60 s.
Walked over on foot, it goes to the player (`MissionRunner.earn`, saved). If a bystander or the police see it, it is
reported as `looting` (`Wanted.CRIMES`: one star when seen). Adults only: children are never in a fight.

## G-1604: No student is hit by a vehicle or a blast, or drives (owner, 8 Dec 2026)
Closes the gap left by G-1601: the cast's adult college students could still be run over, caught in a blast, or drive a
traffic bike and so be carjacked or knocked off.
- `StreetReactions` uses `FightSafety.protected`: vehicles, blasts and queued blows pass minors and students, walkers and
  crowd alike.
- `CastPicker.is_student`: students walk and stand about but are never drivers. A unit test holds it to
  `FightSafety.protected` for every cast member.
- The street-reaction tests pick a walker who is not protected; `test_no_student_is_ever_hit` aims a car, a blow and a
  blast at one who is.
- Hit reactions: the Mixamo small hit (`hit_stagger`, G-1344) is longer than the large one, so a stagger reeled longer
  than a big hit. It now plays at 1.3x (`ActionClips.CLIP_RATE`).

## G-1387: An auto's seat point moves with its driver (8 Dec 2026)
G-1382 kept every seat point and sank only the drawn body, which left the auto driver's hips 4.5 cm under the point
(`test_poses`, limit 4 cm). An open cab with a handlebar has no dashboard to hide the view, so for autos the manifest's
`seat_drop_m` moves the seat point again, as before G-1382. The drawn body does not move; the driver's eye is 4.5 cm lower.

## G-1500: The police helicopter at five stars (owner, 8 Dec 2026)
The owner asked for "a police helicopter at five stars (and only high stars): arrives, orbits, searchlight, sound, shoots at
the player from the air with fair warning and limited accuracy; cover and buildings block it; it leaves when stars drop".
- **Rules** (`src/combat/police_air.gd`, pure, world metres): comes only at `FROM_STARS` 5, flying in from 360 m at a height
  (never out of nowhere overhead); orbits 38 m round where the police think the player is, 46 m above the player's ground.
  The searchlight's spot follows the player at most 22 m/s (a car at full speed on a straight outruns it); unseen it sweeps a
  growing circle round the last sighting. It *sees* the player only when the spot is within 10 m and the line from the gun to
  the chest is clear (the world layer: buildings, flyovers, roofs, trees), and it also sees for the police
  (`PoliceWiring.extra_sight`), so losing it is part of losing the stars.
- **Fair warning, limited accuracy**: it aims only after seeing the player for 1.5 s, then warns for 2.5 s (a HUD toast "Marksman
  aiming!" with the cover hint, and the spot filling red, visible in daylight too), then a burst of 5 rounds 0.2 s apart and a
  6.5 s rest. Each round hits with 20% (x0.55 moving faster than 4 m/s, x0.5 in a vehicle) and only if the line is clear at
  that moment: cover reached during the burst takes the rounds. 8 damage a hit: about 1 hp/s on a still player in the open
  (measured 600 s in `test_accuracy_is_limited`). Misses strike the ground 1.2-3.6 m from the player and hurt nobody: the
  rules have no other target, so children (and everyone else) are never aimed at nor hit.
- **Leaves** 4 s after the level drops below five, climbing away, gone past 420 m; back at five while leaving it turns round.
  `PoliceWiring.clear()` now emits `stood_down`; `PoliceExtras` takes the helicopter and the bikes away at once on it (title,
  pause to the title, knock-out, arrest, NEW GAME all go through `clear`).
- **Drawing** (`PoliceAirWiring`): the existing `helicopter.glb` in police blue drawn from **LOD 1** (2,162 triangles, LOD 2 of
  322 beyond 250 m) on every preset, never LOD 0 (it is always tens of metres away). The searchlight is a faint soft beam
  (`searchlight_beam.gdshader`: one layer of front faces, soft at the silhouette, fading to the ground, gone within 8-40 m
  of the camera) and a soft round spot on the ground (`searchlight_spot.gdshader`), both unshaded additive (no light
  source, no shadow pass), warmed during loading; a real `SpotLight3D` only on High at night. The first build's plain
  additive cone read as a solid pale wedge at night (additive light adds in linear space). Rounds use the gun
  play's tracers and flashes and the hit puffs.
- **Sound**: `heli.rotor`, a CC0 recording (Joseph SARDIN, bigsoundbank.com 2734 "2 helicopters, landing and takeoff #1",
  `tools/audio/add_heli_sfx.py`), a 4.98 s loop, 3D on the Vehicles bus; stops with the sound off or the tree paused.
- Shared files touched, small: `police_wiring.gd` (the `stood_down` signal and `extra_sight`, three lines),
  `combat_wiring.gd` (make, prepare, step, the bikes' shot and obstacles: about 15 lines; `_prepare_extras` at the end).
  `wanted.gd` and `police_response.gd` are not touched (another agent is changing the pacing there).

## G-1501: Police motorbikes from three stars, from every side (owner, 8 Dec 2026)
"Police on bikes joining the chase at three stars and more, coming from different directions (not only behind)."
- `src/combat/police_bikes.gd` (pure): 1 bike at three stars, 2 at four, 3 at five, within their own per-preset cap (Low 1,
  Medium 2, High 3; the cars' and officers' `QualitySettings.TABLE` values are untouched, so desktop quality stays frozen).
  Each new bike starts out of sight 70-150 m off, in the sector round the player's way of travel (ahead, right, behind, left)
  that the bikes and police cars already out use least, ahead and the sides before behind on a tie; a bike from ahead rides at
  the point the player is heading for (2.5 s of travel, at most 45 m), so it comes head-on or across.
- `PoliceBikesWiring`: the `cruiser_bike` traffic view in its own olive paint with a red and blue flasher on a short mast behind the seat (a car's
  light bar would float over a bike), a police constable of the cast on the seat pose; views and riders made during loading
  and reused. They ride the drive graph (`Pursuer`, 21 m/s top), brake for AI traffic, and traffic and walkers keep clear of
  them. By a stopped player (within 14 m) the rider gets off as an officer on foot (a "police:m<id>" combat group, armed from
  three stars, counted in the preset's officers on foot); a living rider remounts when the player drives 90 m away; a bike
  whose rider died is left. Shot, the rider is knocked off hurt and the shot counts as assaulting an officer. Below three
  stars the bikes ride off and go once out of sight (8 s at most).
- A start also needs a short way by road to the player (`route_ok`: at most 1.8 times the straight line, or the line and
  90 m; A* over 600 nodes at most, three starts tried per dispatch). Measured at the game's start before this rule: the
  first bike was often sent from a one-way street with 459 m of road to cover 144 m, rode away to 253 m and was recycled
  unseen. A bike with no way at all for 6 s is taken away out of sight.
- Choosing where a new bike starts looks at most about 300 drive-graph nodes (every k-th from a random start): looking
  at every node cost about 7 ms on the desktop in the real city.

## G-1502: A helicopter the player can fly, on a pad near the start (owner, 8 Dec 2026)
"Player-flyable helicopter: a place to board it (e.g. a pad near the start), take off, fly, land, with touch controls that
fit the phone HUD, camera, and safe exit."
- **Pad**: OSM has no helipad near the start, so `PadFinder` searches outwards from the start in rings (18-260 m, 7 m apart,
  six candidates a physics step) once the streets there are in: solid level ground that is the drawn ground (not a roof),
  nothing on the world or vehicle layers in a 13.2 x 13.2 x 9 m box from 0.55 m up (the 10.7 m rotor disc with a margin),
  and off the carriageway by 3 m past the pad's edge (relaxed once if nothing passes). A painted pad (`PadMarker`: grey disc,
  yellow ring, white H, five flat meshes) and the helicopter (white and red) parked on it, nose to the start. On the
  current start it is found 32 m away (world -12.4, 34.5). The finder returns [x, ground y, z, heading];
  `FlightWiring.pad_point` turns it into a scene point (a first build read z as the height and parked it 60 m up).
- **Flight model** (`HeliFlight`, pure, arcade-realistic per MIGRATION_PROMPT §11): rotor spool-up 3 s (no lift below 85%
  power), collective climb 8 m/s / sink 6 m/s with auto-hover when released, a flare over the last 10 m (held DOWN lands at
  1.5 m/s), one stick for forward/back (40 m/s top, a third of it backwards) and turning (1.3 rad/s slowing to 0.6 at speed,
  banked and nose-down for the eye only), drift dying out; engine off in the air it falls.
- **Body** (`PlayerHeli`): a CharacterBody3D with the manifest's boxes on the vehicles layer, `move_and_slide` (the
  boxes are copied into `PlayerHeli.BOXES`: the export does not ship `assets/aircraft/*.json`; a test keeps them equal); a landing over
  4.5 m/s or a wall over 4 m/s is felt (a small hurt over about 4 m/s), over 9 m/s a crash; the rotor disc is checked every
  0.1 s and touching anything faster than 4 m/s is a crash (slower, it is pushed back: a slow drift is forgiven). A crash throws the pilot clear with
  a hurt that knocks out (400), and the helicopter is back on its pad 20 s of game time later.
- **Boarding and the rules**: FLY on the ACTION button within 5.5 m on foot; `Driving.hold_for(&"flying", heli, cancel)` is a
  new small held mode in `driving.gd`: the walking and driving controls hide (they key off the mode), the camera follows the
  helicopter (15 m back, chase), and `cancel_boarding()` (teleport, respawn, NEW GAME, missions) takes the pilot out
  and puts the helicopter back on its pad.
  The player body rides the pilot's seat (`enter_vehicle`), posed with hands on the cyclic. GET OUT shows only standing on the
  ground and nearly still; the pilot steps out by the right door. Title, pause to the title and NEW GAME put it back on its pad.
- **Controls** (`FlightControls`, `FlightStick`): the approved driving layout's places, so nothing new crowds the HUD and the
  left-handed mirror and size settings carry over: the stick in the steering zone (up forward, sideways turn), UP (amber) where
  GAS is and DOWN (coral) where BRAKE is, GET OUT in the corner cluster when landed, the height and speed read-out bottom
  middle. Keys: W/S, A/D, Space up, Shift down, E out; pad: left stick, RT up, LT down, B out.
- **Phone budget**: LOD 1 up close on Low and Medium (LOD 0, 5.6k triangles, on High only); a height ceiling by preset (Low
  80 m, Medium 110 m, High 150 m above the ground) so the loaded street ring and the haze still fill the view; parked, its
  physics is off.
- **Police while flying**: the player is not on foot, so never busted in the air; officers on the ground can still shoot
  (the combat rules are 2D and do not know the height: weak, see the handoff).

## G-1503: The aeroplane is not built: it needs a runway and a far-city layer (owner, 8 Dec 2026)
`light_aircraft.glb` stays unused. What it would take (a runway at Meenambakkam from the OSM aeroways the geo pipeline already
parses, or an invented airstrip; a lift-and-stall flight model; a far-city layer and streaming that drops street detail at
height; controls and phone measurement; about two to three weeks) is written up in
`suggestions/2026-12-08-godot-aeroplane-runway.md`.

## G-1900: Road audit by script, and the roundabout flag decoded (8 Dec 2026)
`tests/tools/road_audit.gd` (with `tests/support/road_audit_probe.gd`) measures every road of every tile from the
centre lines and the chunk ground meshes the game draws: road ends (dead, short of a carriageway by 0-3 m, touching,
cut by the tile edge), joins of two ways, junctions, the uncovered wedges where carriageways meet (area in m², by
kind: join, junction, chunk edge, bend), height steps, lane lines that stop at a join, paint inside junction boxes,
roundabout rings and their islands, zebras (by source, inside a junction box, on raised roads, on minor roads,
duplicates, per km of main road), and at the reference places the trees whose foliage below 5.5 m reaches over a
carriageway or whose trunk stands within 0.75 m of it. `--rules=off` measures the same code with the rules of
G-1901…G-1904 switched off (static flags), so before and after are one build. `world_codec_v2` now decodes OSM
`junction=roundabout` (format 2 flag 16) into `Road.roundabout`; the boot pack carries it (pack flag 8), so the
packed start data was rebuilt (`BootPack.ROAD_FIELDS` 2: an older roads record counts as stale).

Whole city, 47 tiles, 661,999 nodes, 5,147 km of main road (`--tiles=all`, same build, rules off / on; re-measured
8 Dec 20:10 after G-1906, 5 min a run on the desktop):

| Measure | Before | After |
|---|---|---|
| Nodes with an uncovered wedge (≥ 0.25 m²) | 51,969 | 232 |
| Uncovered area | 74,277 m² | 758 m² |
| of which at joins / junctions / chunk edges / bends | 9,934 / 3,583 / 26,729 / 11,723 nodes | 21 / 0 / 208 / 3 |
| Roundabout rings with a gap at a joint | 54 of 93 | 0 |
| Roads ending 0-3 m short of a carriageway, gap open | 610 of 614 | 376 |
| Joins where every lane line is missing on both sides | 665 | 378 |
| Lane paint in the box of two different main roads (nodes / m², ground level) | 125 / 194 | 101 / 146 |
| Lane paint at a ramp's ground-level foot | 6,386 / 11,240 | 2,613 / 3,641 |
| Edge lines across a side street's mouth | 5,184 / 4,582 | 106 / 103 |
| Roundabout islands drawn (rings wide enough for one) | 0 of 80 | 75 of 80 |
| Zebras | 22,618 (4.4 per km of main road) | 3,198 (0.6) |
| Zebras inside a junction box | 5,367 | 83 (all OSM-mapped) |
| Zebras closer than 6 m to another | 1,993 | 102 |
| Zebras on a raised road | 7 | 0 |
| Trees at 8 places with foliage below 5.5 m over a carriageway | 1,499 of 2,993 | 31 of 2,549 (1,018 palms, was 608) |

Not changed: 237 height steps over 0.1 m at nodes (worst 6.5 m at the airport's departure ramps, data heights),
5,294 width notches where one road's ways change width, 61,214 dead ends (now with an apron). Centre and lane lines
running on across side streets' mouths (5,723 / 7,517 m² before, 5,763 / 7,569 m² after) are kept on purpose (G-910);
the paint split is G-1906 (the first count, 16,047 sample points, mixed all three kinds and deck paint overhead).

Cost on Low (`tests/tools/road_rules_cost.gd --preset=low`, desktop, one thread, 8 reference cells, rules off / on):
chunk surfaces (draw calls) 65 / 65; near triangles 393,926 / 375,485 (ground 39,358 / 35,924, objects 84,472 /
85,156 with the barricades, trees 84,310 / 51,112, palms 13,104 / 30,611); chunk build 4,506 / 4,500 ms for rounds
2-3 (no difference above noise); the start tile's layout with the zebra filter 913 / 580 ms (mean of 2, the order of the
runs dominates: no measurable cost). The boot pack's roads are read packed with the roundabout flag (rebuilt; byte for
byte the same as the 18:34 build). Nothing measured on the phone (none connected): the change adds no draw call and
fewer triangles, so no frame-rate cost is expected, but that is a desktop statement.

## G-1901: Road joints and ends by rule (8 Dec 2026)
`RoadJoints` (node-free, on the chunk worker) works out from the centre lines where carriageways meet and end, and
`GroundMeshes.joints` draws it in the chunk's one ground mesh (no new draw call):
- wedge fill at every node whose neighbouring arms spread more than a straight line apart: exactly the uncovered
  sector, with the surface of the arm drawn on top (raised > primary/trunk > main > other) at its height; not
  across a height step of more than 0.1 m. Nodes are owned half-open by one chunk.
- short ends (0-3 m short of another carriageway, OSM not joined) carried on to 0.6 m inside it.
- dead ends: a laterite apron (half disc) round the end; on streets 6 m wide or more and 25 m long or more
  (primary, secondary, tertiary, residential; not service drives, not roundabouts, not into a building) a striped
  barricade (red and white boards, amber reflectors, 2.4 m a unit, solid) across the end (`RoadDetail.barricades_for`,
  `RoadModels.barricade`). A main road that stops is nearly always a mapping gap, so it gets one only when no other
  road is within 30 m of its end.
- bends inside one road's run: the ribbon's disc (inscribed, and skipped under 3.6 degrees, a 2.4 m² hole on a
  17 m road) is replaced by the exact wedge on the outside of the bend.
- roundabout islands: a ring of roundabout pieces that goes round its centre gets a kerbed lawn island clear of
  its carriageway by 0.3 m (at least 1.5 m radius), drawn by the chunk holding the centre.

## G-1902: Lane paint goes on across joins and stops before zebras (8 Dec 2026)
A main road's lane lines ran out 8 m before the end of every OSM way and the next way's lines started 8 m in, a
16 m gap at every join along one road. `RoadJoints.continuation` finds the main road that goes on (exactly one
other main arm ending at the node, turning by at most 0.7 rad, no other main or 6 m road there); then edge lines
run to the node and dashes to half a dash from it, and the other way is not treated as a crossing carriageway.
Lines stop at junctions of main roads as before. Lane lines also stop clear of every zebra (stop zone 2.3 m before,
0.4 m after), so no line runs through a zebra or its stop line.

## G-1903: Zebras only where people cross, never in the junction box (8 Dec 2026)
The rule zebras of `RoadDetail.crossings_on` were painted at every arterial junction, including every side lane.
Now: only at nodes where two different main roads (6 m or more, counted by name) meet, which is where Chennai puts
its signals; each zebra is stepped out (up to 10 m) until it and its stop line are off every other carriageway,
else dropped; the stop line is 1.5 m before the zebra. Zebra spots from the infrastructure file are dropped on
raised roads, and the invented ones (not OSM-mapped) also on service lanes and inside a junction box
(`CityLayout.zebra_allowed`, at layout build). OSM-mapped crossings stay. Schools, hospitals, bus stops and station
entrances are not yet given zebras.

## G-1904: Trees keep clear of the carriageway (8 Dec 2026)
Per the road guideline: a trunk stands at least 0.75 m beyond the carriageway edge and no foliage hangs over a
carriageway below 5.5 m. `TreeSpecies.measure_reach` measures each tree, palm and dead-wood model's horizontal reach
below each metre of height when the kit is built; `TreePlan` checks every tree (planted and mapped) against the
nearest ground carriageway (decks more than 7.5 m up do not count): a lean towards the road is taken away, then the
tree is moved back up to 3 m where it can stand, then planted younger (0.85 or 0.7 of its size), then an unnamed
tree becomes a rain tree (its canopy starts above 6 m), else a coconut or palmyra palm whose fronds are high, else it
is left out (`TreePlan.CLEAR_SPECIES`; this text said palms only, the code tries the rain tree first). Seen on 8 Dec
(roundabout at 1709, -8167): from above, the rain trees' wide canopies now cover whole junctions; legal under the rule,
but heavier than before.

## G-1905: Direction boards before flyovers and forks, area boards (8 Dec 2026)
`SignagePlan._directions`: a green cantilever board 55 m before the foot of a flyover's ramp on each main approach
(the flyover's mapped name, with the word "Flyover" / "மேம்பாலம்" from `signage.flyover` when the name lacks it, and
an arrow: ahead within 0.3 rad, else left or right), and before a fork of two named main roads within 0.8 rad of
ahead ("Left / Right" with both arrows). `SignagePlan._areas`: a blue two-faced board with the area's name at the
main junction nearest each district point of the tile (within 450 m), on the widest road's left corner. Both share
the chunk's lettering image (2 and 0.5 units), at most 3 and 2 a chunk.

## G-1906: Lane paint off ramp feet, edge lines broken at side streets, lines onto ramps (8 Dec 2026)
The audit's "paint inside junction boxes" (G-1900) was split by where the paint lies (`road_audit.gd`,
`paint_in_box_main|ramp|mouth|mouth_edge`; only paint at the box's own level counts now, a deck's lines 6 m overhead
did before). Tile 2_5 with G-1901…G-1905 on: 1,968 nodes / 2,975 m² = 65 / 109 m² in the box of two different main
roads (all under a flyover: its deck paint overhead), 767 / 1,256 m² at the ground-level foot of a ramp (G-910 left
every raised road out of the carriageways paint keeps off), 1,145 / 1,609 m² in side streets' mouths. Rules, in
`GroundMeshes` (all under `paint_rules`, so `--rules=off` is still the old paint):
- a raised road is a carriageway the paint keeps off where its surface is under `RAMP_LOW` (0.5 m) at the crossing
  point (heights interpolated along the segment); a deck higher up stays out, so lines under flyovers run on. A ramp's
  own paint keeps off the ground carriageways where it is that low;
- a main road's solid edge lines are broken across the mouth of every narrower street that meets it at one of its
  nodes (half the street's width + 1 m, on the street's side only), as the marking code has it (IRC 35); centre and
  lane lines run on across side streets as before (G-910);
- a road that becomes a flyover keeps its lines across the join on the ramp's side too (`RoadJoints.continuation`
  now also for raised spans; the ramp's lines started 8 m in).
Unit tests: `test_road_joints.gd` (`test_edge_lines_break_at_side_streets`, `test_paint_keeps_off_a_ramp_foot_not_a_deck_overhead`,
`test_lines_run_onto_a_ramp_across_a_join`). City numbers: G-1900 table.

## G-1907: No kerb or footpath over another road's carriageway (8 Dec 2026)
Seen in the screens of G-1906 (Basin Bridge Road at 7113, -2150): footpath slabs and yellow-black kerbs ran straight
across carriageways. Kerb and footpath runs are only broken round mapped junction nodes (`blocked_stretches`), so
wherever OSM ways cross or join without a shared node, lie side by side with overlapping estimated widths (the two
one-way carriageways of a divided road), bend into each other at a join, or a street stops short of a main road, the
run lay on the other road's asphalt. Rule, in the ground mesh builder (`GroundMeshes.build`, static flag
`kerb_rules`): before the kerbs (`furniture.kerbs`), the country kerb blocks (`plan.blocks`) and the footpath slabs
(`plan.footpaths`) are drawn, `GroundMeshes.Carriage.near` collects the carriageways round them: every segment of
every drivable ground road as a rectangle (half width less 0.1 m, `KERB_CLEAR`), every bend as a disc (the wedge
drawn on its outside, G-1901), every wedge fill where ways meet (`RoadJoints.for_square` on the runs' box, pulled in
by 0.1 m), a raised road only where its surface is under 0.5 m (`low_parts`, every half height step; a straight
interpolation over a 237 m ramp segment missed 70 m of its foot), and each short end carried on
(`RoadJoints.short_ends`); `clear_runs` cuts out of each run the stretch where its
carriageway edge, middle or back edge lies inside another road's piece (a run never keeps off its own road: kerb and
footpath runs now carry `road_id`), splits what is left, and drops pieces under 1 m. Medians are not cut (28 runs,
117 m² over a carriageway citywide; their railings and shrubs are placed from the same runs). Still one surface:
no draw call added.

Whole city, 47 tiles (`road_audit.gd --kerbs=1`, same build, `--kerb-rules=off` / on; every chunk with a main road,
runs as the chunk builder makes them, judged against the drawn carriageways by `RoadAuditProbe.on_drawn_carriageway`,
a separate implementation without the short ends). The "after" column was measured with every part of the rule but the
wedge fills (added last; cutting more can only lower it); the whole-city run with the fills was stopped after 8 tiles
(all 0) when the PC ran short of memory. A first version without bend discs and with a straight ramp interpolation
left 90 kerb and 55 footpath runs (453 / 1,995 m²). Most of the before area is the two one-way carriageways of divided
roads, whose estimated widths overlap: the footpath and kerb on each one's median side lay on the other's asphalt along
its whole length; they are gone now, so such roads read as one wide carriageway (see the handoff, weak):

| Runs with ≥ 0.1 m² over a carriageway | Before | After |
|---|---|---|
| Yellow-black kerbs | 4,185 of 29,234 runs, 42,621 m² | 3 of 26,467 runs, 1.7 m² |
| Footpath slabs | 4,246 of 24,322 runs, 354,827 m² | 7 of 21,021 runs, 12.2 m² |
| Country kerb blocks | 655 of 6,033 runs, 9,162 m² | 0 of 5,847 |

Unit tests: `test_road_joints.gd` `test_kerbs_and_footpaths_keep_off_other_carriageways` (a street crossing a primary
road with no node, a lane lying over its footpath; runs go on up to the street's edge),
`test_kerbs_keep_off_a_ramp_only_at_its_foot`.

## G-1908: Junctions keep their sky: palms and younger trees, fewer rain trees (8 Dec 2026)
Seen on 8 Dec (roundabout at 1709, -8167): the tree rule of G-1904 turned many trees into rain trees (19 m crowns,
legal above 5.5 m) and with the avenue's own rain trees they covered whole junctions and roundabouts from above.
Decision (coordinator, for the owner): palms or smaller trees at junctions, fewer rain trees, foliage still never below
5.5 m over a carriageway. In `TreePlan` (static flag `junction_rules`):
- a junction box is the disc round a node where three or more ways meet, at least two of them main roads or 6 m wide
  or more, of the widest one's half width + 1 m; a roundabout's whole carriageway counts too (`junction_room`);
- a broadleaf tree whose crown (any height, the table's crown width × scale) would reach a box or a ring loses its lean,
  is planted younger (0.85, 0.7, 0.55 of its size) where that clears both the box and the 5.5 m rule, else becomes a
  coconut or palmyra palm. Only a species OSM maps (none in today's data) keeps its kind, at the smallest size that
  still clears the road. The avenue planting's species is invented, so it is changed like any other;
- the G-1904 rule's fallback order is now younger (down to 0.55), then coconut, palmyra, and the rain tree last and
  never where its crown would reach a junction (was: rain tree first, then palms).

Ten places (`road_audit.gd --trees=places`: the eight of G-1900 plus `roundabout_1709` and `basin_bridge`), same build,
`--junction-trees=off` / on:

| Ten places | Before | After |
|---|---|---|
| Trees, palms and dead wood | 3,093 | 3,093 |
| Rain trees | 696 | 560 |
| Palms | 1,967 | 2,101 |
| Trees planted young (under 0.6 of size) | 14 | 14 |
| Crowns over a junction box or a roundabout ring (of them rain trees) | 137 (134) | 9 (6) |
| Foliage below 5.5 m over a carriageway | 50 | 48 |

The 9 left were not examined (likely: boxes beyond the 16 m the rule looks round the chunk, or a later step such as the
species cap per chunk changing a palm back to a broadleaf). No tree was dropped by the rule; none was planted younger
at these places (palms fitted first where the box was close). At the roundabout of 1709, -8167 the island
and ring are open from above (palms on the island instead of rain trees).

## G-1909: Cost of G-1907 and G-1908 (8 Dec 2026)
`road_rules_cost.gd --preset=low --new-only` (desktop, one thread, 8 reference cells, rounds 2-3, only these two rules
off / on): chunk surfaces (draw calls) 65 / 65; near triangles 400,482 / 398,201 (ground 35,786 / 35,050, trees
48,121 / 44,056, palms 58,737 / 61,257); chunk build 4,331 / 4,307 ms in one run and 5,035 / 5,243 ms in another on the
shared PC (other agents' runs alongside): no difference above the noise. Both runs were before the wedge fills joined
the rule; the fills reuse the joint pass the chunk already makes (`GroundMeshes.joint_set`), so they add only the
clipping. In the screens draw calls were the same or one lower (40 → 39, 27 → 26, 63 → 63, 38 → 38). No phone was
connected: frame rate and load time on the phone were not measured. The boot pack was not rebuilt (its roads, fusion
index and building meshes did not change).

## G-1800: Warm street lamps that do not blow out (8 Dec 2026)
Owner: at night the lamps are far too white and glaring and a car at a lamp cannot be seen. Found in code: the glow's
halo is two crossed additive quads at 0.75 each (1.5 at the centre), the LED tint was blue-white, residential lamps
near-white, and the road's baked light could reach 4x its albedo (more in rain). Changed: residential tint #ffcc8a,
mast and motorway LED #ffdea8 (sodium #ffa64d unchanged), halo 0.75 -> 0.32, ground pool 0.35 -> 0.31, wet streak
0.4 -> 0.3, real lamp light 1.1 -> 0.8, a soft knee on the baked light (road 0.4, walls 0.2), night bloom 0.5 at 0.82
-> 0.36 at 0.98. Exposure and the night's fill are unchanged (owner, 28 Nov: the night was too dark).
**This changes desktop too** (tints, glow, bake and bloom are shared by every level; the High preset table is
unchanged; `test_desktop_quality_frozen` passes). `test_night_look` expected a blue-white LED; changed on purpose.

## G-1801: Head, tail and brake lamps (8 Dec 2026)
There were none: only the G-780 shader for tail and indicator faces in `src/vehicles/lamps/`, which no code has ever
loaded, and nothing for headlights. `VehicleLights` (added by `EnvironmentWiring`) draws every lit vehicle as one
instance of one additive MultiMesh (`vehicle_beams.gdshader`: head glows, a pool on the road ahead, tail glows,
bigger and brighter when braking): one draw call, no texture. Only the driven vehicle also gets one real SpotLight3D
(no shadow, not on the chunk meshes, G-259), so the road is lit by the pool. Bikes have one lamp, autos one head and
two tail lamps. On at night and in heavy rain (rain above 0.45); traffic within 90 m of the camera, its road pool
within 45 m; parked, toppled and wrecked vehicles are dark. The G-780 face shader is still not wired. The instances go up as one
`MultiMesh.buffer` a frame (the headless renderer keeps only that); the beam shader and the headlight are in the
loading warm-up (G-346).

## G-1802: A quieter night storm (8 Dec 2026)
Owner: voice-like and other noises, especially in the night thunderstorm. There is no thunder sound in the game. In
play at night in rain these ran: the rain bed; the market crowd recording (voices, also muffled inside cars); the tea
stall's boiling-water loop (bubbling that reads as babble); the 4 s traffic hum; far horns with no vehicle; crickets
in light rain; nearby engines, horns of stopped vehicles, sirens, trains and people's cries. Now the market and tea
beds play by day only (out 19:00-20:00) and not in rain; the hum falls to 15 % in full rain; no sourceless horns or
temple bell in rain (rain above 0.3), horns a third as often at night; crickets stop by rain 0.4. Everything with a
visible source is kept.

## G-1440: Main road gets the longer green (signals, 4 Dec 2026)
Chennai's fixed-time signals give the main road more green than the side road. `TrafficSignals.TIMING`
is now main 20 s, side 12 s, amber 3 s, all-red 1 s (cycle 40 s, was 32 s with 12 s each). Group 0 runs
along the widest road coming in, so it is the main road. `TrafficSignals.remaining()` gives the seconds
left on the current aspect (red counts to the next green). Tested in `test_ai_traffic.gd`
(`test_the_main_road_gets_the_longer_green_and_the_countdown_runs_down`).

## G-1441: Countdown box, lamp glow and pole bands on the signal heads (4 Dec 2026)
The owner asked for "a realistic signal". The heads (G-770) already worked; three things a Chennai
junction has were missing. With the artist model, each head now gets: a countdown box under the head
(two seven-segment LED digits drawn by a shader, red on red, green on green, blank on amber, capped at
99); a soft additive glow on the lit lens, faint by day and full at night (global `city_night`, fog off
so it never shows as a square); black-and-yellow 0.25 m bands on the pole from 0.55 to 2.05 m. All three
are generated in code (no new asset files), placed from the model's own lens and pole measurements, one
MultiMesh each: the junction costs 7 draw calls by day (was 4). The box heads fallback is unchanged.
Tested in `test_signal_heads.gd` (`test_each_head_gets_a_countdown_a_lamp_glow_and_pole_bands`); photographed
with `tests/tools/signals_shot.gd` at noon and 21:30.

## G-1410: The campaign (four acts and Cyclone Lifeline) on the missions layer
Built from `suggestions/2026-11-28-godot-aaa-missions-proposal.md` (accepted 29 Nov). Decision
numbers G-1410..G-1419 are this branch's (master already uses up to G-883; parallel branches start
after the feat branch's G-79x, so a separate block avoids collisions).
- **Data, not code.** Twelve missions in `src/missions/content/missions_aaa.json`
  (`chennai-missions-aaa` v1), built by `tools/rules/build_missions_aaa.py` from places, routes and
  stations baked from the real roads and railway by `tools/rules/bake_missions_aaa.gd`
  (`anchors_aaa.json`). The baker is the v2 baker with its specs swapped (virtual
  `_anchor_specs`/`_path_specs`/`_station_specs`/`_out_path`); new spec keys `at` (world metres),
  `station` (beside a rail stop), `regional` (search the regional roads along a long route) and
  `split` (start and end on the anchor's own road segment). The v2 output is byte-identical
  (re-baked and compared).
- **Loaded beside the extras.** `GameContent.campaign` (its parking and enemy groups join the
  rest); `all_extras()` (extras + campaign) feeds the runner, so finishing, medals, flags and
  replays use the extras' save fields (save format 2 unchanged, no migration).
- **Acts are strands.** `world_missions.json` gains contacts Kanmani (Koyambedu), Anthony
  (Kasimedu), Ilango (Egmore) and Thangaraj (Guindy) and strands `act1`..`act4`; Act I opens after
  the prologue, each act after the last mission of the one before. Their letters are the minimap and
  full-map beacons and their messages reach the phone, through the existing contact markers.
- **New objective fields (pure logic).** `ifFlag`/`unlessFlag`: an objective is played only when an
  earlier choice flag is (or is not) set, skipped everywhere the runner moves on (start, next,
  fail-forward, retry, skip, replay). `noGps`: the maps show no marker and the player's route is
  dropped; the world marker shows only within `MissionSession.NO_GPS_SHOW` (120 m), no distance,
  no arrow. `enter` with vehicle `cab` and the new type `cab_stop` {station, precision}: met when
  the player's train stands at that station with its doors open within `precision` m of the stop
  mark (`CabDrive.standing_at`, `Railway.fill_cab_status`).
- **Red signals as a goal.** `MissionStats.red_lights` counts red lights run on the road and signals
  passed at danger from the cab (`CabDrive.spad_count`, counted from the mission's start); goal kind
  `no_red_light`.
- **Times from the routes.** Time limits are the baked route length at a believable speed (auto 9,
  bike/car 11, ambulance 12 m/s) times 1.3..1.6. The proposal's figures (1:45 for the 7 km coast
  road) were not physically possible.
- **Changes from the proposal.** The Express chase ends before Kodambakkam, not Guindy (5.8 km
  already); the Mylapore temple is "the temple", not named; Cyclone Lifeline closes Act III (it is a
  monsoon story) and its proposal's fourth mastery goal (45 s left) is dropped (three goals at most);
  the epilogue's three endings set `ending_house`/`ending_union`/`ending_dossier` and nothing reads
  them yet; the Bandh reacts to The Rigged Meter's choice (`meter_deal`) rather than Wrong Number's.

## G-1430: The monsoon flood, feature 1: stages and rising water (block G-1430…G-1439)
The owner asked for the city to flood in heavy rain like Chennai does (prototype reviewed first:
the "Madras 24x7 flood gameplay prototype" artifact). Built one feature at a time at the owner's
request; this is the first: the stages and the water.
- **Stages follow the rain** (`FloodCycle`, `src/game_world/flood/`, pure logic, game time): heavy
  rain, subways filling, knee-deep streets, rivers overflowing, city under water; 45 game seconds
  of steady rain per stage, draining back 1.5 times faster when the rain stops. The flood datum
  eases at 4 cm a game second, so the water is seen rising. Pause-menu row "Flood": Off, With the
  rain (default), or holding stage 2…5 (keeps the rain on); saved as `cow-flood-v1`.
- **Low and high ground as data** (`FloodGround`, `assets/flood/flood_zones.json`): the world is drawn
  flat, so each listed area has a lift in metres (estimated tuning: river banks and the low south
  0–0.5, most of the city 1.4 by default, Anna Nagar and Guindy 2+). Only listed areas are control
  points (the map's 800-odd small neighbourhoods would drown them); they blend by inverse squared
  distance within 3 km and fade to the default. Depth = datum − lift.
- **Drawing** (`FloodWater`, `src/game_engine/environment/`): a 576 m square of 8 m cells round the
  focus, its lifts worked out on a worker when the focus moves 64 m, the height done in the vertex
  shader (`flood_water.gdshader`, UV2 = lift) so rising costs nothing; dry vertices sink under the
  street so the edge falls where ground and water meet. Covered roads (OSM `tunnel`, the subways)
  near the focus get their own ribbons that fill before any street (1.6 m at stage 2). Two draw
  calls, translucent muddy water, rain rings in the normal.
- **Alerts**: each new stage toasts "Flood alert: <stage>" and a line of advice (mission HUD toast;
  the phone's messages come with feature 3). English and Tamil (`flood.*`, Tamil needs review).
- Not yet (next features): vehicles and walking reacting to depth (feature 2, read
  `FloodLayer.depth_at`), rescue and phone alerts (3), damaged roads after the flood in November and
  December (4). AI traffic and walkers ignore the water for now.

## G-1431: The monsoon flood, feature 2: vehicles and walking in the water
- **Vehicles** (`VehicleWading`, `src/vehicles/wading.gd`, one per `Vehicle` so a flooded car stays
  flooded): water slows a vehicle more the deeper it is, down to a quarter of its top speed just
  below the depth that floods its engine (estimated: bike 0.3 m, auto 0.35, car 0.45, SUV and
  ambulance 0.6, bus 0.9); the throttle is scaled by the same share, so water drags. Deeper than
  that the engine floods and the vehicle will not drive until the water has gone. Bikes and autos
  moving through water past half that depth can stall (12% a game second): then they only crawl
  (pushed, 8%) until they reach dry ground, where the engine starts again. Grip drops up to 30%.
  `Driving` reads the depth with the road feel (`water_source`, 10 times a second) and passes it
  to `Vehicle.apply_road(feel, water_top, water_grip)` in full, not scaled by the road sensitivity.
  A line for each: stalled, engine flooded, started again.
- **Walking** (`FloodGround.walk_scale`, `PlayerController.wade_scale`, apart from `run_scale`,
  which the peace zones use): knee-deep 0.6, waist-deep 0.3, chest-deep 0.15 of the speed, with a
  line entering each band.
- **Subways count**: on a covered road the depth is the subway's water (1.6 m when full), so a car
  driven into a flooded subway floods its engine (`FloodWater.in_subway`).
- Not yet: AI traffic and walkers ignore the water; no swimming in flood water (chest-deep is a
  crawl); pushing a stalled bike is the vehicle crawling, not an animation.

## G-1432: The monsoon flood, feature 3: rescue and the phone's flood messages
- **Rescue** (`FloodRescue`, `src/missions/flood_rescue.gd`, pure): when the rivers overflow (stage
  4) the listed low areas (lift 0.6 m or less) within 3 km of the player call for help, at most
  four, one to three people each, at the nearest road point; relief camps are the listed high areas
  (lift 2 m or more) within 8 km. Only a vehicle that wades waist-deep can rescue (bus 8 seats,
  ambulance and SUV 4; `SEATS`): stop (under 2.5 m/s) within 12 m of a call to take people aboard,
  stop within 20 m of a camp to drop them; ₹250 a person (`MissionRunner.earn`). One marker
  (`MissionBeacon`, the pick-up and drop-off kinds) leads to the nearest call while there is room
  aboard, else to the nearest camp. Calls end when the water drops below stage 4 (people aboard can
  still be dropped). On foot or in a low vehicle near a call: one line saying what to bring.
- **Phone**: the flood's messages (from "Flood control": each rising stage and each call for help,
  newest first, 20 kept) come first in the phone's MESSAGES tab and count in its badge
  (`MissionsLayer.extra_rows_source`, `extra_unread_source`, `extra_read`). Not saved.
- Not yet: no boats (none in the game), no rescue marker on the minimap, no people drawn at the
  calls; the alerts do not open the phone by themselves.

## G-1433: The monsoon flood, feature 4: damaged roads after the flood (November, December)
- **Calendar** (`MonsoonCalendar`, `src/game_world/flood/monsoon_calendar.gd`, pure): the game's
  day count starts on 1 November (day 304) and adds a day each time the clock passes midnight;
  November and December are the monsoon season. Not saved yet, so a new session starts on 1 November.
- **Damage** (`RoadDamage`, `src/game_world/flood/road_damage.gd`, pure): it remembers the deepest
  stage water reached; when the water has drained, the roads in each place are damaged in step with
  how deep that place stood (from 0.25 m, full at 0.8 m). Damage mends over 6 game days in the
  season, 2 outside it. On a carriageway it cuts top speed by up to 35 %, grip by up to 15 % and
  adds a bump (`RoadDamage.feel`, merged into `Driving.ground_source` by `FloodLayer.attach`).
  Footways, bridges, subways and raised roads are left alone.
- **Look** (`RoadDamageView`, one MultiMesh, `road_damage.gdshader`): potholes (dark with a rim)
  and mud patches (brown, wet) on the roads within 260 m, placed every 5 m by a hash so they stay
  put, more and bigger where the damage is worse, fading as the roads mend; built on a worker when
  the player moves 60 m. When the damage starts the phone gets a "Flood control" message saying
  how many days repairs take, with a toast.
- Not yet: no road crews or barriers, bikes do not fall in potholes, AI traffic ignores the
  damage, and calendar and damage are not saved.

## G-1450: The Kaipesi phone, part 1: hidden, slides in for new work and alerts (block G-1450…G-1459)
- **Approved design**: the prototype at https://claude.ai/artifact/3L3dE4MFBaw4JqfvsCySKr (owner,
  4 Dec 2026): the phone is never on screen by itself. It slides in for a contact's new work, an
  alert or (later parts) a call, and the player brings it up with P only to dial a cheat. The owner
  asked for one feature at a time: calls (part 2), the P cheat dial pad and powers (part 3) and the
  other apps behind Home (part 4) are not built yet.
- **Rules** (`PhoneNotices`, `src/missions/phone_notices.gd`, pure): a queue of notices of kind
  `task` or `alert`; one shows at a time, alerts before tasks, at most 8 wait (the oldest task is
  dropped, never an alert); nothing pops while the game is busy; a notice not answered within 12 s
  of game time slides away (the message stays in MESSAGES); a notice with a `key` (a message id) is
  posted once a game.
- **API for other systems**: `MissionsLayer.notify(kind, from, title, body, extra)` with optional
  `extra` {key, target {x, z, name}, colour, icon}. The flood uses it: `FloodLayer.notify` is set in
  `main.gd` `_add_flood`, so every "Flood control" message (G-1432) also pops the phone as an alert.
- **View** (`PhonePopup`, `src/ui/phone/phone_popup.gd`): a phone-shaped dashboard plate (G-575)
  that slides in from the right edge inside the safe area, vertically centred, with the sender's
  letter in their colour, the title, up to six lines of text and two 48 dp buttons: a task ON MY
  WAY / LATER, an alert OK / MESSAGES. It never pauses the game; only the plate takes touches.
- **Wiring** (`MissionsLayer._step_notices`): every 0.5 s the contacts' messages
  (`PhoneInbox.messages`) are compared with what was seen; a new one becomes a task notice with the
  contact as target. Messages already there when play starts only count as seen (they wait in
  MESSAGES). Busy = player down, the briefing or the old phone screen open, or a dialog. ON MY WAY
  routes to the contact with `ChennaiRouter` onto the minimap, as SET ROUTE on the full map does
  (`MissionsLayer.route_to`); MESSAGES opens the existing phone on its messages. NEW GAME clears it.
- Text: `phone.app_name`, `phone.on_my_way`, `phone.later`, `phone.ok`, `phone.messages_button`,
  `phone.route_set`, `phone.route_none` (Tamil needs native review).

## G-1451: The Kaipesi phone, part 2: incoming calls
- **Who calls**: a strand's first job now arrives as a call, the later jobs as texts (as in the
  prototype, where a new contact rings). Any system can ring the player with
  `MissionsLayer.notify("call", from, title, line, extra)`.
- **Rules** (`PhoneNotices`): kind `call` rings 15 s (`RING_SECONDS`) and then counts as missed
  (signal `missed`, also for DECLINE); once picked up (`pick_up`) it stays up to 40 s. Nobody calls a
  player with two or more police stars: the call waits in the queue while texts and alerts still show.
- **View** (`PhonePopup`): INCOMING CALL with ANSWER / DECLINE and the caller's letter; after ANSWER
  it shows what they say with ON MY WAY (when they have a place) / HANG UP. A missed call is a toast
  ("Missed call from …"); the message itself stays in MESSAGES.
- Not yet: no ring tone of its own (the UI chime plays), no voice; music and radio are not ducked.

## G-1452: The Kaipesi phone, part 3: P opens the cheat dial pad
**Superseded when merged into the 7 Dec game (7 Dec 2026):** the game already had a phone for cheats, the
dialer of G-940/G-941 (94 cheats by number or keypad word, `CheatsWiring`). Two phones would have been two
dial pads with two code books, so this part's pad, its `Cheats` table, its pause-menu CHEATS plate and
`Combat.shielded` were left out, and its codes live on as table cheats: Moon Jump is LOWGRAV (1-555-0127,
which was "not available" until the player's `gravity_scale` came with this branch; a toggle, gravity
x0.35), Kaapi Rush is the new KAAPI (1-555-0198: run x2 for 60 s through `power_scale`, a toast when it
wears off); Kolam Shield, Lie Low, Full Uyir, Monsoon Call and Lucky Kaasu already existed as GODMODE,
NOWANTED, HEALTH, RAIN/CLEAR and MONEY. P now brings up the dialer on its home screen (G-1453). The text
below is the branch's design as it was built.

- **Way in**: P (`phone_cheats`, added at run time by `ControlActions`) or CHEATS on the pause
  menu (a third plate in its small row; the touch way, since the phone never sits on the HUD)
  slides the dial pad in from the right (`PhoneDialer`, `src/ui/phone/phone_dialer.gd`): 3 x 4 keys
  of 76 x 52 dp, C clears, # dials, CLOSE; keyboard digits, Enter, Backspace and Esc work too. It
  never holds the game, and it does not open over a notice on the phone.
- **Codes** (`Cheats`, `src/missions/cheats.gd`, pure; names invented): 2580 Kaapi Rush (run x2,
  60 s), 7777 Kolam Shield (no damage, 60 s), 5050 Moon Jump (gravity x0.35, 45 s), 0000 Lie Low
  (stars cleared), 1100 Full Uyir (health full), 4321 Monsoon Call (rain on or off), 1234 Lucky
  Kaasu (₹5,000). A wrong code says so and clears; a good one turns green, toasts its name and the
  phone slides away after 1.2 s. Timed powers show with their seconds under the top of the screen
  and toast when they wear off.
- **Who applies them**: `MissionsLayer` (money, rain, the player's new `power_scale` and
  `gravity_scale`), `main.gd` `_on_cheat_used` and `MissionsLayer.shield` for the fight (`Wanted.clear`,
  `Combat.health`, the new `Combat.shielded` that skips every hurt to the player).
- **Changed from the prototype**: the prototype's Rocket Vandi (a bike at the kerb) is left out
  (spawning a vehicle by the player needs the parked-vehicles layer; later), and "cheats turn quick
  save off" does not apply because the game has no quick save (it saves at home and at mission ends).

## G-1453: The Kaipesi phone, part 4: the home screen behind HOME
**Merged 7 Dec 2026:** the home screen is now a page of the game's one phone, the cheat dialer
(`PhoneDialer`, `src/ui/phone_dialer/`): HOME in its bottom row (or P on a keyboard, `CheatsWiring.toggle_home`)
shows the apps in the keypad's place; CHEATS goes back to the keypad. The dialer pauses the game like the
rest of it, and an app closes it, leaves the pause menu if it was open, and calls `MissionsLayer.open_app`.

- HOME on the dial pad turns the phone to its home screen (`PhoneDialer.show_home`): the money
  and the clock with the weather as read-only lines, and a 2-column grid of 48 dp apps for the
  game's own screens: MESSAGES, MISSIONS, CHECKLIST (the existing full phone on that tab), MAP (the
  full map), VELAI · JOBS (the job board), JOURNAL (the heritage journal, through
  `MissionsLayer.journal_wanted` to `main.gd`), and CHEATS back to the pad.
- **Not built from the prototype** (no game system behind them yet): camera with heritage photos,
  radio stations, news, a weather screen, the garage with vehicle delivery, sending money home.
  Each needs its own feature; the phone's home grid (`PhoneDialer.APPS`) is where they go.

## G-890: Kurinji Hill, an invented hill built in Blender after the Kolli Hills ghat road
The owner approved the hill-road prototype (4 Dec 2026) and asked for it steeper, with more hairpins,
modelled realistically in Blender after a real example. The hill stands in an empty forest block off
the Medavakkam–Mambakkam road (world x −6560…−5330, z 28380…29520), found by scanning the world files
for a 1 km block with no buildings, roads or water next to a main road. Its 4.76 km ghat road climbs
337 m through 14 hairpins: 8 % straights, 4.5 % bends of 15 m radius widened to 12 m, level at both
ends. The terrain's ridges and gullies are real SRTM heights of the Kolli Hills' south face, scaled;
the hill and its road are invented (`docs/hill.md`). Built by script (`tools/hill/build_hill.py`, bpy
5.3): one GLB (4.9 MB) plus a data file `data/hill/kurinji_hill.json` (shipped: added to the export
filters). Why a separate body and not the city's ground: the ground is one flat
`WorldBoundaryShape3D` (G-55) and OSM has no heights, so the hill's terrain and road are concave
pieces laid over it, 1,200 triangles a piece on a 120 m grid, one added per physics step.

## G-891: Ghat-road traffic is its own small system
`HillTraffic` (pure, `src/ai/`) drives 12 vehicles on the hill road with the approved prototype's
rules (climb loss by weight class, engine braking, bend speed from the radius, braking ahead, no
overtaking, queueing behind the player) instead of joining the city's `RoadGraph`: the hill road is
not OSM data, its agents never leave it, and a separate system keeps the city's traffic untouched.
They reappear at the foot and the view point only out of the player's sight (70 m).

## G-892: Long driving tests run physics faster, not shorter
`test_hill_driving` climbs 4.7 km (about 8 game minutes for a car): while it runs it sets
`Engine.time_scale` 8 *and* `physics_ticks_per_second` 480 (and 8 times the steps a frame), so game time
runs 8 times faster than the clock while every step is still 1/60 s, the same simulation as the game.
`time_scale` alone does not do that: Godot multiplies the step by it, so each step would be 8/60 s and
the vehicles would be simulated at 7.5 Hz (the first version did this; a bus wedged itself in a
hairpin). The test checks the step is 1/60 s. Restored after each test.


## G-893: Kurinji Hill wears the city's own trees, road and ground
Owner, 4 Dec 2026: use the trees, road style and other things that already exist in the project on the
hill instead of new ones. So the hill's model keeps only its shape and its ghat-road furniture
(parapets, rails, chevrons, plates, the view point's railing and shelter, boulders):
- **Trees:** the city's `TreeKit` (`CityWorld.tree_kit`, the one every chunk plants from), planted on
  the data file's tree spots by `HillView.plant` (pure, deterministic): tamarind, neem, palmyra, mango,
  rain tree and gulmohar low down; peepal (half of them the approved peepal model, G-670), banyan and
  mango in the middle; casuarina, peepal and banyan near the top; a few bare and dead trees; scrub,
  grass tufts, croton and oleander on the file's undergrowth places. One `TreeBatch` per 100 m block
  (LODs, shadows and the quality presets as in the city; `TreeSpot.height` lets a plant stand above 0).
  The kit draws to 340 m at most, so each block also draws its trees at the kit's farthest LOD from
  260 m to 2.4 km: the hill stays wooded from the plain.
- **Road:** drawn with the city's ground material (`CityWorld.materials.ground`, so rain and the night
  lamps act on it as on the streets): the asphalt tile 9 m a repeat as `GroundMeshes` lays a road, the
  city's paint (0.15 m lines, dashes 3.2 m every 9 m; solid centre line through the hairpins), laterite
  on the road's side faces, the city's paving on the view point. The ghat-road textures are gone.
- **Slopes:** `hill_terrain.gdshader` mixes the ground atlas's grass (tinted as the city's scrub and
  forest-floor covers), laterite and earth tiles by weights the model's vertex colours carry. No
  anisotropic filtering there: on steep faces it reached the next atlas tile and drew pale lines.
- The model's generated LODs are off (`kurinji_hill.glb.import`): a simplified road could blend the
  asphalt and laterite layers' UVs. Terrain under the road sits 0.6 m below it (was 0.12) so the two do
  not flicker far off.


## G-894: Thendral Falls, a roadside waterfall to rest at
Owner, 4 Dec 2026, after the hill: "implement water as well" (the approved prototype's falls, a place
to chill out). Built into the same model and data file as the hill:
- **Where:** beside hairpin 6 (153 m up), on the open face east of the bends, like the roadside falls
  of the Kolli Hills' ghat road (Agaya Gangai). A paved bay (city asphalt, a black-and-white kerb)
  leaves the hairpin's outer edge, where its guard rail opens; past it a pool (22 by 16 m) under a
  15 m rock cliff, the water dropping from the cliff's lip; a stream comes down the gully above the
  lip and the overflow runs on down the slope. `hill_layout.falls_layout` / `carve_falls` shape the
  ground (the shelf above the cliff, the ground kept low under its leaning face so no terrain shows
  through the rock, the pool's basin, the stream beds), always under the roads' cut lines.
- **Water:** the pool wears the city's water material (`CityMaterials.water`, the rivers' and ponds'
  shader); the falling sheet and the streams `falls_water.gdshader` (scrolling strands and foam, no
  textures); mist from a `CPUParticles3D` (the Compatibility renderer and phones).
- **Season (default chosen, the owner did not answer):** full from November to January (the
  north-east monsoon, the flooded roads' months), lighter in October and February, a thin flow the
  rest of the year, never dry (`FallsRules.flow_for_month`). The game has no calendar yet, so
  `HillWiring` follows the device's month; `HillWiring.month` overrides it.
- **Resting (default chosen: no reward):** on foot within 9 m of the stone bench, standing still,
  calm builds over 25 s; a toast on arriving (or one saying the falls are thin out of season) and
  one when calm is full (`FallsRules.step`). Nothing else changes; a reward can hang off "rested".
- **Sound:** the rain bed (the nearest recording the game has) at the pool on the Ambience bus, as
  loud as the flow. A real waterfall recording would be better (see `docs/sound-recordings.md`).

## G-895: A warmer, dimmer day; the hill's view point opens the haze
Owner (4 Dec 2026): "the light is too white, can you decrease it" and "from the top I can see the
entire visual like a view point".
- **Day light (`Lighting.KEYS`, all the city):** the 8:30, 12:30 and 15:30 keys are a little warmer
  (sun and haze colours) and dimmer: exposure about 10 % lower (1.0 → 0.9 at noon), sun 2.7 → 2.5,
  haze 1.0 → 0.82 at noon; golden hour's exposure 1.12 → 1.06 and haze 1.2 → 1.1. Night untouched.
  `test_lighting` holds (golden hour still hazier than noon).
- **View reach (`CityEnvironment.view_reach`, 1..8):** multiplies the haze distance. `HillWiring`
  sets it from `ViewPointRules.reach` (game_world, pure): 1 off the hill, 1.4 on its foot, rising with
  height to 8 at the top (haze at about 2.7 km); back to 1 when the hill is hidden.
- **Something to see:** the view point's hilltop is open grassland (no crown over a line 12° down from
  the railing within 220 m, as the shola hills' tops are bare), and `HillView` lays a 6.4 km sheet of
  forest floor 2 m under the city's ground (`Plain`, hidden wherever the city has drawn its ground)
  with 9,000 of the city kit's far trees on it in 1.6 km blocks, drawn only beyond 650 m. About 100
  draw calls more from the top; not measured on a phone.

## G-896: The city's animals on Kurinji Hill
Owner (4 Dec 2026): "all the animals, whatever we have in the project, just wire into the hill
station", with birds and more nature.
- **Zones:** `hill_layout.animal_zones` finds patches of gentle ground off the road in bands of height
  (a meadow by the foot road, a glade, a goat slope near the top), plus the falls bay and the view
  point's pad; each has walk points and a height grid (`HillData.Zone.height_at`). The hill is a steep
  escarpment (median slope above 60° in the middle band), so the glade allows 0.4 rise per metre and
  the goats 0.85.
- **Herds (`HillAnimals`, app):** the realistic models of `assets/animals/real` (`AnimalModels`, no new
  assets): zebu bull, cows, buffalo, goats, hens, street dogs, a pony for rides, a pet dog and cats.
  Animals with a walk clip wander (`SandWalk.Wanderer`); the rest stand, graze or groom. Crows and
  mynas perch on the railing, the shelter roof and by the pool; five crows wheel over the valley and
  the falls; a fish leaps in the pool now and then (the city's water is opaque, so a fish under it
  would not show). The sea's catch (fish on their side, prawns, crabs) stays on the Marina.
- **More nature:** trees every 10 m instead of 11, three undergrowth plants a tree instead of two,
  oleander and bougainvillea among them, more gulmohar on the lower slopes.
- **Water (`falls_water.gdshader` v2):** modelled on photographs of real falls (asset sites are blocked
  from the build machine): clear green water at the lip breaking into white, faster, stretched strands
  lower down, ragged moving edges, a white plunge, a churning foam disc with rings on the pool, a second
  thin strand beside the main sheet, and spray particles besides the mist.

## G-897: Thendral Falls' own sound
The falls played the rain bed. Wikimedia Commons, OpenGameArt, BigSoundBank and Freesound are all
refused by the network policy here now, so `bed.falls` is synthesised (`tools/audio/synth_extras.py`
`bed_falls`, CC0): a 10 s loop of the plunge's low roar (40-700 Hz), the falling body (150 Hz-4 kHz),
spray hiss above 2 kHz, slow surges and 2,600 small bubble rings rising in pitch (300 Hz-3 kHz), at
-16 LUFS. `HillWiring.FALLS_SOUND`; the rain bed stays as a fallback. A real recording can replace it
through `recordings.json` (a recording owns its id and the synth then leaves it alone). Not judged by ear.

## G-898: The game's own roads on the maps and in the router
The maps, the minimap, the router and the search read the OSM data only, so the ghat road was missing.
`ExtraRoads` (game_world, static) holds roads and places the game builds itself; `HillWiring.
register_on_maps` (from `main.gd`) adds the Kurinji Ghat Road (`HillData.map_road`, a point every 20 m,
drawn as a main road) and the view point and Thendral Falls as search places. `MapRoadFeed` (near and
wide sets), `ChennaiGeoIndex.get_roads_in_rect` and `search` include them. The router joins a linked
road's ends to the nearest point of another road's edge within 80 m, splitting that edge: the nearest
mapped vertex to the junction is 210 m away on a straight. On the real data a route from the plain to
the view point comes out at 7.3 km. City streaming never reads `ExtraRoads`.

## G-899: The hill's phone check, and the foot road under the city's ground
`tests/tools/hill_phone_check.gd` boots the real game, plays, measures a city street (the spawn) and
then the hill's foot, bend 6, the falls bench and the view point (xvfb, Compatibility, llvmpipe,
915x412, 10:00):

| Spot | Low ms | Low draws | Low prims | High ms | High draws | High prims |
|---|---|---|---|---|---|---|
| City spawn | 105 | 276 | 299k | 721 | 403 | 541k |
| Hill foot | 58 | 144 | 295k | 316 | 273 | 414k |
| Bend 6 | 74 | 221 | 410k | 361 | 335 | 445k |
| Falls bench | 76 | 245 | 422k | 370 | 364 | 461k |
| View point | 78 | 181 | 387k | 293 | 242 | 422k |

Every hill spot costs 25-55 % less than the city street at the same level, and Low stays within
the brief's 230-300 draw calls. Software milliseconds are not a phone (`docs/performance.md`): read
these as a ranking. Not run on a phone. The check also showed the level foot road vanishing under
the city's ground (both at height 0, the city's forest ground drawn over it, only the paint left):
`HillView.LIFT` raises the hill 8 cm.

**Merged 7 Dec 2026** into the game (with the phone gates of `AGENTS.md`): the hill's data file is parsed on a
worker thread after the wiring joins the tree, not while the game loads, and the ghat road joins the maps once it has;
the model loads through `ThreadedLoads` (G-1153). The view point's `view_reach` stretches the distance haze (G-1268)
as well as the exponential one.

## G-500: Flicker is measured with tools, not judged by eye (from `agent/godot-flicker`, merged 7 Dec 2026)
The owner reported flickering in play (bug list item 4). The flicker branch's tools are kept so later work can
measure it:
- `tests/tools/flicker_audit.gd` (headless): builds chunks as the game does and counts overlapping
  building footprints, coplanar roofs and walls, and pairs of chunk triangles that face the same way within
  10 cm of each other, by layer pair and gap, with the distance a 24-bit depth buffer still separates them.
- `tests/tools/flicker_shots.gd` (with `flicker_scene.gd`, needs a display): the real game at one quality
  level with everything that moves by itself stopped, a fixed, a walking and a turning camera, and a mask of
  the building pixels; `tools/flicker_metric.py` counts the pixels that flash (change and change back)
  inside the mask.
- `tests/tools/depth_probe.gd` (needs a display): how far apart two parallel faces must be for the
  renderer's depth buffer to keep them apart, by distance, gap and near plane.

## G-501: Alpha-blended balcony railings: not taken (7 Dec 2026)
The flicker branch moved the balcony railings out of the alpha-cut kit surface into their own alpha-blended
surface, because railing bars thinner than a pixel flashed on and off. It is left out of the game for now:
- it adds a blended surface to every near chunk, so more draw calls and blended fill on the phone's
  Adreno 613, which nobody measured on a phone (Low already draws about 346 calls at the spawn);
- the railing surface would not get the kit's night glow, which the game added after the branch;
- the branch's last commit is marked work in progress.
If the flicker measure shows the railings are the worst flashing left, try it again behind a quality
key (Medium and High only) and measure it on the phone first.

## G-1910: Gait styles on the motion-capture walk (8 Dec 2026)
On the G-1370 gaits a street person's style changed neither the arm swing nor, at a slow pace, the cadence (the test
missed it unless an earlier test had cached the gaits). The style's `arm_gain` now scales the clip's own upper-arm
swing, fore and aft only, so the arms stay at the sides (`GaitSwing.apply_styled_over_clip`), and the style's shorter
stride comes on top of the slow-pace shortening (`PersonView._rate_for`). `test_postures` checks both gait sets.

## G-1911: Rebuilding `hatch_a` (8 Dec 2026; script written, NOT yet run)
The black speckles and ragged panels are in the GLB itself: the 1.47 M triangle source is split into separate panels
and was collapsed to 12,000 without welding, so the panels tore and the dark liners under the paint show through.
`owner_models.py` now welds the body and deletes faces unseen from outside before decimating (`weld_visible`) and
rebuilds the normals (`fresh_normals`). The model in `assets/vehicles/` is still the old one. Next: in the heavy slot,
`owner_models.py -- <out> hatch_a`, then `REAL_DIR=<out> python -I tools/blender/real/promote_real.py hatch_a`,
review the screenshots, and discard the two hooks if the result is not clean.

## G-1912: The title test sets saves aside (8 Dec 2026)
`test_tour_streams_the_spot_and_continue_hands_the_city_back` failed only when an earlier test of the same run had
left a save slot: the title then offers CONTINUE, not NEW GAME. The test now moves the save and the slots aside and
puts them back. The game's behaviour is unchanged.

## G-1913: Walkable landmark floors match their visible tops (10 Dec 2026; asset rebuild pending)
Use `COL_MESH_*` concave colliders for non-rectangular landmark floors, retaining box shapes for the solid tower cores.
The Chennai Lighthouse core collider ended at the gallery's lower edge (38.0 m), while the visible slab top is at
38.35 m. `lighthouse.py` now emits a collider matching that slab. Anna Nagar Tower's source likewise emits colliders
for the plinth, every step and each viewing floor. `landmark_models.gd` loads those nodes as static concave shapes.
The source is written; the two GLBs still need rebuilding and the floor height needs an in-game check.

## G-1914: Walkers keep out of landmarks' halls and of ways through buildings (10 Dec 2026)
Owner's report: people walked through the halls of the Kapaleeshwarar temple and between houses. Cause: the city
leaves out the mapped buildings a landmark replaces (`ChunkBuilder.without_landmark_buildings`), so the walkers' and
the crowd's `solid` had nothing inside the temple compound; and a walker's way on after being put down came from
`RoadGraph.next_edge`, never from the walkers' own choice, so it could lead into a house. Now:
`LandmarkSolids` (`src/app/city_life/`) gives `CityLife._solid` each landmark's solid parts: the spec's building parts
(not `building=roof`, not a gateway named `*gopuram*`/`gate`/`arch`: people walk through those) and the model's `COL_`
boxes that stand on the ground (bottom under 2 m, top over 0.75 m), widened by 0.25 m. The compound and its
courtyards stay walkable. `AgentSystem.walks_through_solid(e)` (every 2 m, both verges and both road's-edge lines,
remembered per stretch, asked only when a walker is put down or chooses its way on) keeps walkers off stretches through
a building: not put down there, not chosen as the way on, else back the way they came. Measured with
`tests/tools/ai_audit.gd --at=6476,5706 --minutes=5 --hour=18` (landmark solids now counted; `--landmark-rule=0` for
the old game): walker-seconds inside a building 2914.9 -> 0.0 (of about 10,100), walkers put down inside 32 -> 0,
crowd-seconds inside 1198.7 -> 0.0. Tests: `tests/unit/test_population_keep_out.gd`. Not checked in the running game.

## G-1950: A fragile or hazard leg that carries a patient or goods is drawn and marked like a reach (10 Dec 2026)
Found by the mission bot (`tests/tools/mission_bot.gd`, below). `MissionRunner` arms the fare or goods stop of a
`reach`, `fragile` or `hazard_zone` objective alike, but `MissionSession.fare_scene()` drew people only for `reach`
and `MarkerKind.of_objective` gave the drop-off marker only for `reach`. So Monsoon Night's patient and the Ther
Thiruvizha passenger were carried without ever being drawn getting out, and Sambar Sixty, Master Reel and Anna Salai
Blackout showed the plain mission marker instead of the drop-off one on their stability-meter leg. Both now use
`MissionSession.REACH_LIKE` (`reach`, `fragile`, `hazard_zone`). Tests:
`tests/scene/test_mission_playthrough.gd::test_monsoon_night_patient_is_carried_to_the_hospital`.

## G-1951: The share auto's passengers are drawn (10 Dec 2026)
The share auto job (`ShareShift`) seated and dropped its riders in the rules, but nothing drew them: no one waited at
the stand, no one got in or out. `MissionSession` now remembers when each rider boarded or was dropped (session
clock, from the job's `boarded`/`dropped` events) and `share_people()` lists them in the shape of
`FareStop.people()` plus each one's kerb: waiting at their kerb; after boarding, walking over for 1.6 s
(`SHARE_WALK`, drawing only: the rules seat them at once) then getting in for `FareStop.door_time("auto")`, then
riding; after the drop, climbing out and walking off (`walk_off` / `walk_speed`) to the kerb beside the drop on the
side they waited. `FareFigures.show_scene` takes them as a new last argument `share` and `MissionsLayer` passes
them. Tests: `test_mission_playthrough.gd::test_share_auto_carries_passengers_it_can_be_seen_picking_up` (the bot
checks someone is drawn waiting, getting in or riding, and getting out). Not checked by eye in the running game.

## G-1952: The mission bot plays every mission and job end to end (10 Dec 2026)
`tests/tools/mission_bot.gd` (`MissionBot`) plays one mission, extra, campaign mission, story or job on a flat
`MissionsGround` through the real entry points (JOBS board, contact TALK then START, INSIDE place rows), gets into
the vehicle the marker shows and steps through every marker, checking after each step that the objective text and
marker move on, that passengers, patients and goods are drawn waiting, getting in, riding and getting out, that the
pay, XP and medals arrive, that nothing is left (no figures, no marker, nothing aboard, not paused) and that the
engine logged no error (`ErrorLog extends Logger`). It also plays the failure paths: getting out mid-fare, stars,
knock-out, the job timer running out and the vehicle wrecked on a strict leg. Fights, police, the train cab and the
city's roads are simulated (`combat_status`/`cab_status` hooks; the ground is flat). `tests/tools/mission_bot_all.gd`
runs all of them in batches (`--from/--to`, one JSON line each) and writes the report (`--report`, `--audit` adds
`MissionMarkerAudit`: markers off the road or inside buildings on the real map). Run with
`godot --headless --fixed-fps 60 --audio-driver Dummy --path . --script res://tests/tools/mission_bot_run.gd -- --from=0 --to=10`
(about 30 s an item; keep a batch under 9 minutes). Before G-1950/G-1951: 47 of 54 playthroughs and 6 of 8 failure
paths passed (one of the 7 failures, Cyclone Lifeline, was the bot's own mistake).

## Video review of 11 Dec 2026 (26 min desktop recording): G-1953…G-1962
An outside review of the owner's gameplay video was checked frame by frame against the recording and the code. Built:
- **G-1953: the objective follows how the player travels.** A marker that needs a vehicle leads back to the nearest one
  of its kind ("Get back in the hatchback") when the player is out of it; one walked to says "get out and walk" in a
  vehicle. Flying is its own mode (`MissionSession.FLYING`; it counted as on foot): no marker, pick-up or chase counts
  in the air, and the line says "Land first". `MissionSession.objective_text` / `missing_vehicle`.
- **G-1954: no street banners, turn strip or "Destination reached" in the air.** They covered the helicopter.
- **G-1955: FIRE stands above DOWN** (the D/R pill's place), not above UP, where it lay under the minimap's turn strip.
- **G-1956: a burning vehicle can be left on the move.** "FIRE! Get out now" was answered by "Stop the vehicle first"
  until it blew up. The driver jumps from the door side for `Driving.BAIL_HURT` (8) health.
- **G-1957: the carjack duel's buttons come back after a pause** (`PlayWiring.set_active` and
  `RailwayWiring.set_active` both showed them on foot only).
- **G-1958: the station card** shows in full for 8 s on arriving, then two lines; never from the helicopter.
- **G-1959: minimap station names** are shortened to fit the plate and never drawn over each other.
- **G-1960: the knocked-out panel shows the bill really charged** (₹100 was shown to a player with ₹50), and "the rest of
  your cash" instead of "cash".
- **G-1961: the haze opens as the helicopter climbs** (`CityEnvironment.air_reach`, up to 2.2 times from 70 m; more showed the edge of the loaded streets), for the
  exponential haze (High, and OpenGL); Low and Medium's distance haze ends at the camera's far plane and stays. On the
  ground nothing changes (the frozen desktop look).
- **G-1962: bougainvillea at 0.7 of its size**: it stood taller than the people beside it.

## Owner's list of 11 Dec 2026 (people, constables, helicopters, cars, buildings): G-1963…G-1971
- **G-1963: motion blur only at the picture's edges, and Off again.** The saved key is now `speed_blur`, so a stored
  `motion_blur: true` no longer counts; `MotionBlur.SMEAR` 0.16 to 0.05.
- **G-1964: a carjacked car stays the car it was.** The theft swapped ten models without an opening door leaf for
  another model. They now keep their look and show no opening door.
- **G-1965: bare arms run up inside the sleeve.** `tools/characters/close_arm_gaps.py` rewrote 38 of 70 people; its
  report mode counts gaps (0 now).
- **G-1966: helicopters are solid, heard, and outside buildings.** Building colliders are hollow walls without a roof,
  so a pad in the middle of a large hall passed the space check: `PadFinder.in_building` tests the footprint, and the
  wiring checks a pad again when the player comes within 130 m. Parked ones keep colliding with their processing off
  (`DISABLE_MODE_KEEP_ACTIVE`); the rotor sound follows the one being flown.
- **G-1967: constables fight.** Up to `Combat.HAND_MAX` armed officers near a bare-handed player fight hand to hand.
  The last steps are walked, a good firing place is kept (a slow side-step, `HOLD_PACE`), and legs move only as fast as
  the body does. Fighters are eased off one another and off the player.
- **G-1968: a blow from behind pitches a person forward** and moves them (`AgentSystem.shove`).
- **G-1969: walkers are eased apart** and walk round people standing (`AgentSystem.part_people`). Traffic and walkers
  avoid fighters.
- **G-1970: four buildings of the pack rebuilt.** The arches of CHN_006 and CHN_007 crossed themselves (the outline's
  points were in the wrong order) and filled their own openings; K06's roof bars lay level through a sloping roof; C03's
  roof ribs stood 6 m over it. `tools/boot_pack/pack_meshes_build.gd` rebuilds only the pack's baked meshes.
- **G-1971: the bus destination board is on the bus.** Bus models are centred between their axles, so half the length
  ahead of that hung the board 0.6 to 0.8 m off the windscreen; it now goes by the model's own `dest_front` panel.

Tests: `test_people_apart`, `test_route_sign_place`, `test_flight_wiring`, `test_pad_finder`. `test_police_fleet`
changed on purpose: the owner's rule of 10 Dec (one death seen is not a star) was never carried into it.

## Work of 12-13 Dec 2026, before the usage-limit stop: G-1972…G-1979
- **G-1972: no lorries.** Removed from traffic and the world (owner); `test_no_lorries` guards it.
- **G-1973: people keep their place when the player comes near.**
- **G-1974: the run is the owner's running clip**, baked as run and sprint; the cadence is `122 + 12·v` steps a minute
  (`HumanFigure.run_cadence`), so the step no longer stretches with speed.
- **G-1975: `RUN_SPEED` is 5.0 m/s** (was 6.2), a step of about 1.6 m.
- **G-1976: every vehicle can be taken through its door.** The driver is pulled out with both hands and lands flat beside
  it. `assets/vehicles` data carries a per-vehicle stand fit (`pull_fit.json`, now under `src/vehicles/data/`), off where
  it measured worse.
- **G-1977: a door flung open in a theft stays flung**; closing it to a normal angle measured worse for clipping.
- **G-1978: every person's clothes are re-weighted** (`clothWeights` mark); the player is `assets/people/hero.glb`.
- **G-1979: launch to play** fell from about 60 s to about 37 s: the parking start retries three times, cast and traffic
  models load early on desktop, the railway loads in parallel, and the splash shows the icon.

## Theft pull clipping (13 Dec): G-1980…G-1984
- **G-1980: the pulled driver's feet and hands.** Feet 0.38 m ahead and 0.24 m under the seated hips, knee pole up 1.2
  (bus 0.35 and 0.18); each foot lifts 0.15 m more over the sill; pillar hand 0.42 m ahead and 0.66 m up; from 1.85 s to
  2.95 s the far hand joins the near one on the carjacker's forearm. Driver frames through bodywork: 706 to 330.
- **G-1981: a rider grabbed on a bike leans 8 degrees** (was 18) and the carjacker crouches half as much.
- **G-1982: the gripping elbow bends towards (0.3 out, 0.6 down, 0.5 back)** (`CombatFigure.GRIP_POLE`).
- **G-1983: a per-vehicle `stand_ahead`** (at most 0.15 m) moves the carjacker along the door.
- **G-1984: the replay tool works out the driver before refitting the carjacker's grip.**

## Arms and running (13 Dec): G-1990…G-1998
- **G-1990: hands inside the body are fixed per person by turning the hand outward** (`hand idle`/`hand walk` in
  `arm_room.json`, at most 25 degrees); an elbow bend (at most 20) is only a fallback.
- **G-1991: the sprint is measured at `PlayerController.RUN_SPEED`**, a long skirt's run at its own top speed.
- **G-1992: long-skirt run:** step 0.7 of the recorded one, 205 steps a minute, top 2.39 m/s, blended in from 1.6 to 2.2.
- **G-1993: in a long skirt the player's top speed is 2.39 m/s** (`SKIRT_RUN_SPEED`).
- **G-1994: `PeoplePool` sets `long_skirt` on every view it builds.**
- **G-1995: the street walk's shortest step counts the style's shorter steps** (men 0.85, women 0.96); slower than that
  the cadence drops.
- **G-1996: a street person in a long skirt changes to the run 4 steps a minute under the brisk-walk top.**
- **G-1997: `test_city_life` measures the pulled driver against the floor found by a ray.**
- **G-1998: long-skirt ankle guards are 0.62 m (saree) and 0.69 m (lungi)**, as measured; the aim stays 0.6 m.

## Far vehicle models and cameras (13 Dec): G-2000…G-2004
- **G-2600: far vehicle models draw from the near model's materials and textures**, kept, re-surfaced or re-collapsed by
  measured colour difference (`tools/models/far_models.json`); triangle budgets unchanged. The police car's far wheels
  have 180 triangles each.
- **G-2601: where collapse stops above budget, the faces seen least are removed**; a far wheel more than 2 cm off the near
  wheel's box is stretched to match.
- **G-2602: bus livery takes texture coordinates from the nearest near livery face**, so stripes stay straight.
- **G-2603: a walker turning on the spot keeps its `generation`**; only a real move bumps it.
- **G-2604: the bus "in seat" review camera looks across the cab.**

## Collisions (13 Dec): G-2010…G-2019
- **G-2010: a river's invisible bank wall ends 0.3 m under any raised road above it.**
- **G-2011: a plant or street prop whose trunk stands well into a wall (over 20% of its box) is left out.**
- **G-2012: a covered road's walls stop under a deck that runs over it.**
- **G-2013: the building clearway keeps the kerb lane clear** (`Clearway.outer_lane` plus half a car).
- **G-2014: two raised roads joined at a node lean across their overlap** (cross slope up to 0.25) instead of stepping.
- **G-2015: a low deck over a street is trimmed, drawn surface, paint and colliders alike** (how far: superseded by
  G-2019).
- **G-2016: against a lower road that is itself raised, the trim takes only the upper deck's verge** (the general rule is
  G-2019).
- **G-2017: `site_pads.json` (decimetres) and `edge_drops.json` (id steps) ship packed.**
- **G-2018: the Python reference reader applies the police-station clearing**, so its counts match the game's.
- **G-2019: a raised road's own lanes are never cut.** `DeckMeshes.trim_at` trims a deck less than `CLEARANCE` (2.4 m)
  above a lower road towards its kerb line by at most the deck's verge. Cutting to the kerb line made 49 holes on tile
  2_6 that cars dropped through. Verge only: 172 raised / 339 street faults on 2_6, against 811 (49 holes) / 153.

## Helicopter (13 Dec): G-2030…G-2033
- **G-2030: rotors turn at most 0.27 of a blade gap per drawn frame**, so they do not strobe; a blur disc fades in from
  45% to 95% power.
- **G-2031: a crash is** a wall met at 6 m/s or more, the ground at 9 m/s or more, or the rotor disc touching at over
  4 m/s. All are game-design estimates.
- **G-2032: a crashed player helicopter** throws its rotor, falls, explodes, burns 24 s and returns to its pad after 45 s.
- **G-2033: a police helicopter** climbs over obstacles; if it still hits one it burns, and no other comes for 90 s.

## Start-up (13 Dec): G-2040…G-2042
- **G-2040: the game starts in a light first scene** (`src/app/boot/boot_scene.tscn`) showing the loading screen while
  Main compiles on a worker thread. The first scene never names `Main` in its types.
- **G-2041: the first scene loads through `ThreadedLoads`** (one in flight, within the G-1153 cap).
- **G-2042: boot lines before Main are kept** (`BootLog.early`).

## Guns (13 Dec): G-2050…G-2056
- **G-2050: guns are data**, one `GunStats` resource per gun listed by `catalog.tres`.
- **G-2051: magazines and timed reloads**; switching guns cancels a reload.
- **G-2052: a tap steps to the next gun, a hold opens the wheel** and slows the game to 0.3.
- **G-2053: holds are posed in code from each gun's fore-end point**; only the pistol uses the pistol clips.
- **G-2054: one-handed guns are carried on the right hip, long guns across the back.**
- **G-2055: police carry service rifles only at five stars**; country pistols are pickups only.
- **G-2056: gun models stay code-built until the owner approves real ones.**

## Long skirts (13 Dec): G-2070…G-2071
- **G-2070: a long skirt's hem takes `TUBE = -0.15`** (`tools/characters/cloth_weights.py`). At 0.2 the legs came 4-6 cm
  out walking and 7-23 cm running; at 0, 2-3 cm walking.
- **G-2071: a change to cloth weighting is applied by rebuilding from the copy taken before weighting**, and accepted
  only after `test_cloth_fit` and `test_character_matrix`.

## G-2101: The airfields are data: fitted runways, an exported file, one reader (airport work part B, 11 Dec 2026)
`tools/geo/export_airports.py` reads the map's `aeroways` (runway, taxiway, stopway, apron, terminal, hangar, gate,
holding position, windsock, helipad, the `aerodrome` outline) and writes `data/airport/airports.json` (60 KB, checked
in; `tools/geo/tests/test_airports.py` fails when the file is not what the exporter makes). Three airfields: Chennai
(MAA, the first), Tambaram (TBM), Cholavaram (CHV); the ids of the last two are ours, the names are generic in the UI
("Chennai Airport"; the OSM name stays in `osm_name`).
- A runway is mapped as several ways (12/30 at Chennai is three): they are merged end to end and one straight line is
  fitted through the densified polyline (total least squares); the worst point is 3.3 m off (12/30), most under 1.5 m.
  The ends are the thresholds (`displaced_m` 0: the map has none; `stopway_m` where a mapped stopway meets an end).
- Idents come from the mapped ref ("07/25") when it agrees with the fitted heading within one number (05/23 at Tambaram
  fits 43 degrees: 04 by rounding, 05 by the ref), else from the heading; a runway without a ref (Cholavaram) gets a
  made-up one. Ends are listed in the ref's order. Widths the map lacks are estimated (`width_estimated`).
- The map has no control tower: one is invented beside the largest terminal (or hangar), clear of runways, taxiways and
  buildings, marked `"invented": true`. Gates get a nose-in heading away from the nearest taxiway. Elevation is 0
  (the game's ground is flat).
- `AirportData` (pure) loads it and builds the taxi graph at first use: taxiway points within 3 m are one node, a
  taxiway end within 8 m of another's line splits it (T junction), the taxiways that reach a runway join its centre
  line, which runs threshold to threshold. 913 of 966 Chennai nodes are one connected part; routes snap to that part
  (`route` = A* on `AStar2D`, gate to threshold in the tests). `runway(ident)`, `runway_at(p, margin)`,
  `line_on_runway`, `footprints`. `AirportRegistry` holds the shared instance and `nearest(p)`.

## G-2102: The airport layer: built near the player, one step a frame (airport work part B)
`AirportLayer` (child of `CityWorld`, `city.airports`) builds an airfield when the focus is within 3 km of its bounds
and drops it at 3.6 km. `AirportBuild` makes the geometry on a worker thread (plain `MeshBuilder` arrays and collider
triangles); the main thread adds one mesh or one collider body per frame (trimesh bodies of at most 1200 triangles like
the chunks, G-257). Four draw calls: pavement, paint, lights, buildings.
- Heights (strict layers, no shared plane): apron 0.065, taxiway 0.082, runway 0.100, paint 0.116 above the city ground (gaps of 1.5 to 1.8 cm: the depth buffer keeps them apart to about 200 m, G-500; a runway seen from far away is paint on dark asphalt either way).
  The runway is one box slab per runway (1.2 m thick, top at 0.100), so it is flat to the millimetre and nothing tunnels
  through it; taxiways, aprons and the stand before each gate are trimesh bodies at their own height. All on the WORLD layer.
- Paint: edge lines, 30 m centre dashes, threshold bars, the designator as a 3 by 5 block font (meshes, no texture),
  aiming point and touchdown zone bars on runways over 1.2 km, yellow taxi centre lines, hold-short bars, stand lead-in
  lines. Buildings: terminals and hangars extruded from their mapped outlines (heights estimated: 16 m T2, 12 m, cargo
  9 m, hangars 11 m, glazed upper band), jet bridges at the gates that touch a terminal, the tower (base, shaft, glass
  cab, mast, red light), windsocks.
- The mapped terminals and hangars are chunk buildings too (as generic 7 m blocks): `Clearway` drops them by OSM id so the
  layer's are the only ones. Beyond 3 km (chunks only) the terminals are therefore not drawn.

## G-2103: Airfield lights: one additive shader, glow with `city_night` (airport work part B)
`airport_lights.gdshader`: every light is a card whose four corners sit at its centre; the vertex stage opens it to a
camera-facing square (grown with distance up to 8 times so far lights stay visible), the fragment stage gives a round
falloff in the light's colour; faint by day (12 %), full at night (`city_night`). Runway edge (white, 60 m), threshold
(green) and end (red) bars, approach lights (centre barrettes every 30 m to 300 m, crossbar at 150 m), blue taxiway edge
lights every 45 m, a red beacon on the tower. About 2,000 lights, one draw call, no light nodes. Added to the shader warm-up.

## G-2104: Nothing of the city stands on the pavement (airport work part B)
`Clearway.add_airports` registers every runway, taxiway, apron and stand polygon (grown 3 m) by chunk cell. A building
overlapping one by more than 1 m2 is cut back like one on a platform (`clear_buildings`, `is_clear` for the pack
placement); poles, shelters, posts, avenue trees and plants stay off (`on_deck` now includes `on_air`). The AI keeps
vehicles off runways (`AiArea.make`: a road mapped over a runway is not in the drive graph; none is today). The old
clearway tests are unchanged and pass.

## G-2105: Phone: the cheaper airfield only under Low and Medium (airport work part B)
Desktop (High) builds the full airfield. Under Low and Medium (`AirportBuild.DETAIL_LOW`): runway edge lights every
120 m and threshold lights every 6 m, approach lights every 60 m, blue taxiway lights on one side every 90 m, one touchdown
pair, no stand lines, per-vertex shading. Geometry and colliders are the same. Nothing is built unless the player is
within 3 km of an airfield, so the start (Anna Nagar, 10 km away) pays nothing. Not measured on the phone.

## G-2106: Parked aircraft stand on the gates' stands (airport work part B)
The two airliners stood on taxiway H (found by the exporter's data); they now stand nose-in on the stands of Terminal 1's
gates 103A and 105A (a test checks 20 m of wing clearance from every runway and taxiway) and the helicopter on the remote
stand of Bay 93A. `tests/tools/transport_play_shot_runner.gd` looks at the new spots.
## G-2201: Air traffic control is pure logic in `src/aviation/atc/` (block G-2201…G-2209, 11 Dec 2026)
- **Why**: the owner asked for "proper runway/air traffic controllers" with the airport (brief of 11 Dec,
  `docs/airport_contract.md` Part C). The controller is written like `ai/` and `combat/`: plain `RefCounted`
  classes, no nodes, no signals, no randomness except a seeded `AiRandom` in the scheduler, so it runs in fast
  unit tests and could run on a worker thread.
- **Shape** (the contract's Part C API): the wiring passes every aircraft near a field as an `AtcAircraft`
  record `{id, callsign, kind, type, pos, heading_deg, speed, on_ground, phase}` to `Tower.update(dt, list)` each
  frame; aircraft ask with `Tower.request(id, req)`; each reads its instruction from `Tower.clearance_for(id)`
  `{kind, runway, route, text}` (+ `hold_short`, `sequence`, `delay_s`, `gate` where they apply); radio lines
  collect in `Tower.messages` (`take_messages()`), `{from, to, key, args, text, kind}`.
- **Additions to the contract** (additive, nothing removed): clearance kinds `&"continue_approach"` (an arrival's
  number and delay before its landing clearance), `&"pushback"` and `&"handoff"`; `Tower.set_router()` to use
  `AirportData.route`, `assign_gate()`, `state_of()`, `occupants()`, `eta_of()`, `holding_point()`, `stats`;
  `AtcAircraft.type`. `request` also takes `&"say_again"`.
- **Field height**: the city is flat at y = 0, so heights above the field are `pos.y - field_y` with `field_y`
  0 unless the airport dictionary gives one; the OSM `elevation_m` is not a scene height.

## G-2202: One runway in use, chosen into the wind, and a lock on it
- The tower uses one runway end at a time: the end with the most headwind for `set_wind(dir_from, speed)`
  (meteorological direction); calm (under 1.5 m/s) keeps the current end, a change needs 1 m/s more headwind
  (no swinging in a crosswind), and waits until nobody holds the runway. Without wind it starts on the
  data's `preferred_runway` or the longest runway's first end. "All stations" hear a change; departures still
  taxiing are re-cleared to the new holding point.
- **The lock**: line-up, take-off, landing and crossing clearances take the runway's lock and are only given
  when the runway is physically empty (no aircraft on the ground inside the runway rectangle, 8 m margin).
  The lock is released when a departure is 50 m up or past the far end, a landing has rolled off the runway,
  a crossing has crossed, or a holder never used it within 120 s.
- **Numbers** (game scale, the real "two minutes" squeezed; all estimates): departure cleared only when the
  next arrival is more than 70 s out (`DEP_GAP`), 40 s between take-offs (`DEP_SPACING`), line-up and wait
  when the spacing still runs and the arrival leaves time for both; landing clearance inside 50 s
  (`CLEAR_LAND_ETA`); go-around without a clearance at 15 s; 80 s between landings (`ARR_SPACING`); vacate
  below 22 m/s. A take-off is stopped for an incursion only below 40 m/s (the V1 idea); above, a traffic alert.

## G-2203: Taxi routes, hold short, crossings and give-way
- Taxi routes come from `AirportData.route` when the wiring sets it, else from the tower's own graph built from
  the taxiway centrelines (`AtcTaxiGraph`: points within 4 m merge, a point on another taxiway's segment splits
  it, Dijkstra). A departure is cleared to the holding point of the runway in use (the data's, or one made
  60 m beside the threshold) and holds short there.
- A route that enters the runway in use stops 40 m before it (`hold_short`); the crossing is cleared with the
  lock when the runway is empty and no arrival is within 70 s.
- AI aircraft hold position when another aircraft is within 55 m ahead in a 40 degree cone and continue 1.5 s
  after it is clear; between two AI aircraft facing each other the larger id waits; everyone gives way to the
  player, who is told, never stopped. This is not a reservation system: two aircraft meeting head-on on one
  taxiway can still pass through each other in the toy tests (the autopilot's steering has to avoid that).

## G-2204: Radio phraseology as `atc.*` text keys
- Instructions put the callsign first, readbacks put it last ("Kili 214, runway 09, cleared to land." /
  "Cleared to land runway 09, Kili 214."); AI aircraft read back every instruction. Each message keeps its key
  and arguments so the radio panel can redraw it in another language; SAY AGAIN quotes the last line through
  `Tr.ref`. The tower's radio name is the first word of the airport's map name ("Chennai Tower"), never the full
  official name; AI airliners use invented airlines (Tamil bird names: Kili, Mayil, Kuyil, Annam) and light
  aircraft Indian-style registrations ("VT-KQB"). Wind is read in tens of degrees (north 360) and knots.
- Real towers speak English everywhere; the game still shows its Tamil lines in Tamil and Both modes because
  the radio panel is ordinary game text. 78 keys, Tamil `needs native review`.

## G-2205: `AiTraffic`, the airfield's AI traffic scheduler
- Spawn attempts every 35-75 s (the first within 10 s); half arrivals, half departures, but at most two
  arrivals in the air and 60 s between arrival spawns; 60 % airliners. Arrivals appear on the extended
  centreline of the runway in use on the 3 degree glide path (9 km out for airliners, 5 km for light
  aircraft) with a free gate assigned; departures appear parked at a free gate and ask for taxi after 20-60 s
  of boarding; landed arrivals turn round at their gate for 90-180 s and leave again as departures; aircraft
  are taken away when the tower says `gone` (6 km out after the handoff), or after 25 minutes as a safety net.
- **Caps**: 3 aircraft at once on phones and Low, 4 on Medium, 6 on High (`AiTraffic.cap_for(quality,
  mobile)`); no spawn without a free gate. Commands `{op, id, type, route: Array[Vector3], phase, callsign,
  heading_deg, gate}` for the wiring to carry out with `PlaneAutopilot`.

## G-2206: `PlayerAtcSession`, the player's radio panel model
- The panel offers only requests that make sense where the player is: PUSHBACK and TAXI at a stand, TAKEOFF
  at the holding point, LAND in the air, GO AROUND on the approach, VACATE when on a runway without a
  clearance or rolling out; SAY AGAIN always. Pressing one puts the player's own line on the radio, asks the
  tower and returns `{said, reply, next, clearance}`; `next_step()` gives the hint line under the radio
  (`atc.next.*`). The tower answers at once (no queue), so the HUD can show the reply in the same frame.

## G-2207: Radio sounds are synthesised stand-ins
- `radio.atc.crackle` (squelch click, static, squelch tail) and `radio.atc.voice` (a wordless voice in the
  300-3000 Hz radio band) made by `tools/audio/add_atc_sfx.py`, CC0, flagged synthetic in the manifest and in
  `assets/LICENSES.md`. No recording was searched for; a recorded squelch replaces them by a manifest change.
  Not wired yet (Part D plays them under each radio line).

## G-2401: hoardings in every empty slot, on every road class (owner, 11 Dec 2026)
Owner: "near St. Thomas Mount nothing is populated ... populate billboards wherever the slot is empty". Measured with a
per-chunk probe round the Mount (25 chunks): hoardings stood only on primary, secondary and motorway roads, four slots in five,
at most 8 a chunk, so the cantonment's tertiary and residential streets had none and several chunks held only the 3 wall paintings
(the cap). `SignagePlan` now: hoardings also on tertiary (7.2 m wide, 80% of slots), residential and unclassified roads (5.4 m, 35%);
every slot on main roads is used (was 80%); 5 more fall-back positions (+-30 m, further back); caps raised (hoarding 8 to 14, paint 3
to 6, rooftop 4 to 6; rooftop share 0.3 to 0.5). Text and art are unchanged (brands and public service messages in Tamil and English,
no blank boards found: 0 text-less boards in the probe). The boards join the chunk's one objects mesh, so no extra draw calls.
Tool: `tests/tools/signage_area_shot.gd` (street-level shot at any world point). Not measured on a phone.
## G-2001: Aeroplane flight model `PlaneFlight`: real forces, forgiving controls (11 Dec 2026)
Contract `docs/airport_contract.md` Part A (owner, 11 Dec: aeroplanes that really fly, with lift, stall, takeoff and
landing; supersedes the "not built" note G-1503). `src/vehicles/aircraft/plane_flight.gd` is pure (RefCounted) like
`HeliFlight`. Forces, not scripted paths: thrust from throttle (spooling 1 s light, 4 s airliner; propeller thrust fades
more with speed than jet thrust); lift = K v^2 CL(alpha) with one lift curve (CL0 0.25, 4.8 per rad, stall at 15
degrees) and K set so the clean wing holds 1 g at exactly the stall speed; drag = parasite (solved so full throttle
tops out at `v_max`) + induced + flaps + gear; ground effect within half a span (lift +10 %, induced drag -40 %).
Chosen for play on a phone: the stick commands roll and pitch rates (not surface angles); let go, the wings level and
the nose eases to the attitude that holds height, capped short of the stall warning, so a released stick never
stalls (slow, it sinks instead); turns are coordinated by construction (banked lift turns the path, the nose
weathervanes after it, a keel force kills sideslip); a stall drops lift to 65 % and the nose by itself, with half
the pull authority, and clears 2 degrees under the stall angle (no spin). Ground: wheels roll along the nose,
rolling friction 0.025 g, brakes 3.5 / 3.0 m/s^2, nose-wheel steering by rudder (full at taxi speed, a tenth near
rotation), the nose lifts only from 0.8 v_rotate up to a tail-strike limit. Touchdown is predicted one step ahead
from the height above ground and judged by sink rate (light: hard from 3, crash from 6 m/s; airliner 3 / 5.5),
gear (belly landing: hard only if gentle), bank (wing strike) and a nose-down attitude. Types: `&"light"` with its
manifest's numbers (rotate 28, stall 24, cruise 58 m/s) and `&"airliner"` (rotate 75, stall 60, cruise 220, max
240 m/s at sea level: game numbers, kept simple as asked). The light aircraft's gear is fixed (its GLB has no
retracting legs). Measured with `tests/unit/test_plane_flight.gd` and a scratch run at 1/30 s: stalls at 24.0 / 20.2
m/s (light, flaps 0 / 2; computed 24.0 / 20.3), 60.0 / 50.6 (airliner), the warning at 26.7 / 21.7 and 66.7 / 54.6;
full-throttle lift-off after 204 m (light, flaps 1) and 1,237 m (airliner).

## G-2002: Aeroplane body and model: `PlayerPlane`, `PlaneModel` (11 Dec 2026)
`PlayerPlane` is a CharacterBody3D like `PlayerHeli`: the manifests' collision shapes (light: three boxes; airliner:
the fuselage capsule along Z and three boxes, copied into code because the export leaves the JSONs out; a test checks
they still match) plus one box round the wheels that the manifests do not have, so the body stands on its gear. The
flight model judges the ground; the body judges the rest: anything met at 8 m/s or more is a crash, from 2.5 m/s a
bump; a fast drop onto a roof the height ray missed (under a wing) is a crash. Shapes stay level with the body; only
the drawn model pitches and banks (about the main wheels: the GLBs' origin). `park(at, heading_rad)` takes a yaw
like `PlayerHeli.park` (convert a heading in degrees with `PlaneFlight.yaw_for_heading`). Doors open and shut only
on the ground and stopped, over 1.6 s; `door_changed` is sent when the command is taken. `PlaneModel` loads the LOD
GLBs through `ThreadedLoads` like `HeliModel` (light 40/250/2000 m, airliner 90/600/4000 m) and moves the GLBs' own
nodes (names checked with a headless script; a test checks them against the manifests): propeller / fans with
thrust, flaps, ailerons, elevator(s), rudder, the light aircraft's nose-wheel steering, the airliner's gear legs
(the manifest's ranges), wheels rolling, doors on their hinges (the airliner's plug door simplified to a 150 degree
swing). The manifest mirrors the left surfaces' axes without negating the angle, so each surface's sign is found
from its own motion (trailing edge down for flaps; checked headlessly: both flaps drop the same 0.18 m / 1.03 m).
Not faked: LOD 1 and 2 have no door nodes, so a model made with `near_lod` 1 (phones) shows its doors shut; the
airliner's nose wheel does not steer visibly (its `gear_nose` node is the retracting leg).

## G-2003: AI pilot `PlaneAutopilot` flies the same physics (11 Dec 2026)
`src/vehicles/aircraft/plane_autopilot.gd` (pure) sets only a pilot's inputs (stick, rudder, throttle, brakes, flaps,
gear) on a `PlaneFlight`, so AI traffic obeys the player's physics. Taxi: pure pursuit along an `Array[Vector3]`
(light 7 m/s, 3 in turns; airliner 9 / 4), stops at the end. Takeoff: full power along the centreline, rotate at
`v_rotate` to 8 degrees. Climb and circuit: legs in runway frame (upwind, crosswind, downwind, base) followed with
cross-track correction and turns begun a turn's lead early; pitch flies a vertical speed traded for airspeed (no climb
at 1.2 x stall), throttle holds the leg's speed. Final: the 3 degree glide path to an aim point 150 m (light) / 300 m
(airliner) past the threshold, then flare (idle, sink eased to 0.6 / 1.0 m/s), rollout with brakes on the centreline.
Go-around on command (or when far off the centreline low, or long): power, climb, a new circuit. `land(at,
straight_in)` joins the circuit (or flies straight in, for arrivals); `take_off(&"depart")` climbs away to
`cruise_height`. Circuit sizes are game estimates: light 150 m high, 700 m out, 1.5 km final; airliner 450 m, 3.5 km,
7 km. Measured (`tests/unit/test_plane_autopilot.gd`, 1/30 s): light circuit from takeoff to stop 283 s, stopped 348 m
past the threshold of a 1,500 m strip, touchdown sink 0.44 m/s; airliner circuit 456 s, stopped 1,719 m past the
threshold of a 3,600 m runway, sink 0.65 m/s.

## G-2310: the player's aeroplane in the game (owner, 11 Dec 2026)
`PlaneWiring` (`src/app/flight_wiring/plane_wiring.gd`, one line in `main.gd` after `FlightWiring`) puts a light aircraft on stand
"Bay 95" of Chennai Airport (a gate of `data/airport/airports.json`, nose away from the terminal). On foot beside it the ACTION
button offers FLY: the door opens, the pilot sits, the door shuts 1.4 s later, the engine starts. `PlaneControls`: stick (roll, pitch;
on the ground steering), THROTTLE + / - (held, the level stays), FLAPS (tap), WHEEL BRAKE (held), GET OUT (only when stopped on the
ground). Keys W/S A/D, Space/Shift throttle, B brake, F flaps, E out. Engine sound `engine.race.loop.2.on` pitched by thrust, door
sound `door.car`, stall beep `vehicle.reverse_beep` (stand-ins; real aircraft recordings are not in the library). Crash: pilot hurt
and thrown clear, the plane is back on its stand after 25 s. `aircraft_record()` feeds the controller. Cheat `TPPLANE` (1-555-0199)
teleports to it. Not done: a flyable airliner, gear retraction (the light aircraft's gear is fixed), the far-city layer for flying
high over the whole city (the street ring is still the view), radio panel buttons.

G-2310 (11 Dec, later): "all are fly". `PlaneWiring.FLEET` lists the player-flyable aircraft: the light aircraft on "Bay 95" and two airliners
(the `aircraft/airliner` model, v_rotate 75 m/s, gear that retracts with GEAR or G) on "Bay 97" and "Bay 98". Boarding is at the aircraft's
door (the airliner's is the front left one at the nose); the camera stands 60 m back for an airliner. The scenery airliners at gates 103A and
105A and the airport helicopter stay static (their tests count them). The helicopter on its pad near the start is flyable (G-1502). Not yet:
the utility helicopter at the airport, and the two Sketchfab models the owner named (the files must be downloaded by the owner; real airline
liveries are not allowed by AGENTS.md, so they would be repainted).

## Swim wherever there is water; drowning (G-2450 to G-2455, owner, 11 Dec 2026)

Owner: "wherever water exists I should be allowed to swim; also I should die if I lose energy." This
overrides G-484's "safe by construction" (only sea, rivers and canals; a 30 m rope line; tired swimmers
carried ashore; nobody drowns).

### G-2450: Every drawn water that is big enough is swimming water
Research over the regional world (43,885 chunk records, all infra tiles; scratch scan, 11 Dec 2026):
| Water in the data | Drawn? | Swimmable before | Swimmable now |
|---|---|---|---|
| Sea (`WorldSea`, 1,994 coast points) | yes (chunk ground water) | yes, to a 30 m rope | yes, no rope (G-2451) |
| Rivers (91 ways, 3-30 m wide) | yes (`WaterMeshes`) | yes | yes |
| Canals (155, 5-18 m) | yes | yes | yes |
| Streams (114, 6-10 m) | yes | no | **yes** |
| Drains (618, 3-8 m), ditches (77, 1.5 m) | no | no | no (not drawn; mostly covered) |
| Tunnelled waterways (354) | no | no | no |
| Areas `water` (natural=water: lakes, ponds, tanks; 1,640) | yes | no | **yes** |
| Areas `reservoir` (landuse=reservoir/basin, riverbank, dock; 30) | yes | no | **yes** |
| Wetland (171), mangrove (16), saltpan (288) | no (ground covers) | no | no (not drawn as water) |
| Swimming pools (`leisure=swimming_pool`, detail zones) | yes, at ground level | no | no: drawn flat on the ground with no sunk surface or bank, inside compounds, from the detail tile on a worker; not cheap to do honestly |
| Monsoon flood (`FloodLayer`, G-1430) | yes, temporary | wading | wading only: street water to chest depth, not a water body |

`SwimWater` answers for water areas too: the wiring prepares, once per shown chunk build, the chunk's
`water`/`reservoir` areas clipped to the chunk square (`SwimWater.patches_of`: pieces under `min_area`
25 m2 left out, edges along the square are the chunk cut, not a shore, shore segments bucketed in 16 m
squares) and keeps them while that build is shown (no chunk file is read, nothing loads on the main
thread). A query: inside test on the pieces, nearest shore segment ring by ring of buckets; far inside a
big lake (no shore within 40 m) the depth is a lower bound and the shore unknown. Surface `area_surface`
-0.75 m, the level `WaterMeshes` draws. Waterways narrower than `min_width` 2.5 m are not swimming water
(none drawn is). Cost on the development machine: 55 us per look-up on a synthetic 2,000-edge lake
(`test_the_area_look_up_is_cheap_on_a_big_lake`), 103 us per entry look-up at a real pond, 124-173 us at
the Marina (was about 150; sea + river + areas now). Not measured on a phone. No draw call added: nothing
new is drawn per chunk.
**The Kapaleeshwarar temple tank is a no-swim circle** (`no_swim_zones`, 135 m round the tank, the tank
outline is about 170 x 200 m): a working temple tank is sacred; one JSON row to remove if the owner wants it.

### G-2451: No rope line at sea; only the world's edge holds a swimmer
`sea_limit` is 0 (no rope; a positive value still makes one). The swimmer is held `edge_margin` 60 m
inside the world's bounds (`SwimWater.inside_bounds`, toast "The map ends here. Swim back."). Far out at
sea, past the 520 m coast window, the sea sample is water with no known shore.

### G-2452: GET OUT only near a shore
GET OUT is offered within `exit_reach` 3 m of a shore (1.5 m while struggling); further out the swimmer
has to swim back. Pushing towards a shore within 0.9 m still gets out by itself. Otherwise the button would
cancel every drowning.

### G-2453: Out of energy the swimmer drowns, down the game's own death path
Stamina numbers stay as G-484 (75 s swimming, a third treading water, 20 s on land to refill), now all
data in `culture.json` `swim` with the new rules: below `low_energy` 25 % a toast "Energy low / Head for
the shore now." once and the plate turns red and pulses; at zero "You are exhausted / Reach the shore or
you will drown.", a gasp (the existing `hurt` cue) and a splash (the props' `splash`) every 1.4 s; for
`drown_seconds` 5 s the swimmer cannot stroke, only struggles at 0.3 m/s, and gets out if it reaches
within `rescue_reach` 1.5 m of a shore heading for it, or by GET OUT there. Then it drowns: out of the
water where it was and `CultureWiring.die` = `CombatWiring.player_died(&"drowned")`, which hurts the
player's real health (`Combat.hurt`) so the `playerDied` event runs the same `_knocked_out` ->
`RespawnFlow` as any death: slow fall, black, nearest hospital, the bill, the stage again, the wanted level
cleared, an autosave. The title is DROWNED / நீரில் மூழ்கினீர்கள் (`RespawnFlow.CAUSE_TITLES`, `ko.title_drowned`)
and the wake-up toast says it. A god-mode cheat (`Combat.invulnerable`) or a respawn already running
refuses; the swimmer is then pulled out onto the nearest shore ("Pulled out of the water."). The tired
drift to the shore is removed.

### G-2454: The energy plate warns
`SwimHud`: ENERGY normally; below 25 % ENERGY LOW, a chilli rim and bar, a 1.1 Hz pulse; struggling
EXHAUSTED with a 3.2 Hz flash. Reduced motion: colours only. One flat plate as before (no full-screen
effect). `MeterBar.override` gives the bar one colour.

### G-2455: Not done
- Swimming pools (see G-2450) and flood water are not swimmable.
- No swim or drowning animation: the walk clip at stroke speed as before; a drowning swimmer does not sink.
- Not seen on a phone; the look-up costs are development-machine numbers.
- Tamil of the 10 new rows is machine Tamil, `needs native review`.

## G-2301: AI aeroplanes are Node3Ds with their own flight model, driven by the tower's clearances (11 Dec 2026)
`AirTrafficWiring` (`src/app/air_traffic/`, a Node3D under `CityWorld`) runs one `Tower` and one `AiTraffic` for MAA
while the player (the world's focus node, or a `focus` callable) is within 7 km of the airfield's bounds (asleep
beyond 7.4 km: no tower, no nodes). `AiTraffic` spawn and despawn commands become `AiAircraft` (Node3D, `PlaneModel`
child, own `PlaneFlight` + `PlaneAutopilot`, no body, in `WorldOrigin.GROUP`). Each step the aircraft reads
`Tower.clearance_for(id)`: `taxi_via`/`vacated` start `taxi(route)`; a route that starts more than 0.6 rad off the nose
from standstill is first turned on the spot (PIVOT, 0.6 rad/s: nose-wheel steering cannot turn at rest, and gates are
nose-in); `line_up` taxis to the tower's line-up point (30 m past the threshold) and turns onto the runway heading the same
way; `cleared_takeoff` calls `take_off(&"depart")` once lined up; `go_around` calls `go_around()` once per tower go-around;
landings are the autopilot's straight-in `land()` from the spawn point, and after touchdown the taxi route replaces the
roll-out below 10 m/s; holds (`hold_short`, `hold_position`) put the autopilot idle. **Departures climb away
(`&"depart"`), they do not fly a circuit**: the tower hands them off and the scheduler removes them past 6 km; a
circuit would bring them back to the runway without a landing request. Arrivals reach the circuit only through a go-around.
`delay_s` of a `continue_approach` is not flown (no orbit); the tower sends a late arrival round instead.
Wind: `Weather.wind_from()` if it ever exists (it does not), else a fixed 4 m/s from 70 degrees (runway 07).

## G-2302: aircraft stand on the pavement heights from the same footprints the layer builds from (11 Dec 2026)
`AirportSurface` reads `AirportData.footprints` (runway 0.100 m, taxiway 0.082, apron and stands 0.065, else 0) and gives
the AI aeroplane its ground height analytically (cached while it moves under 0.5 m). The airport layer's colliders only
exist within 3 km of the airfield and the traffic flies from 7 km, so a ray cast could not be the source; the test builds
the layer and compares every grounded aircraft's height with a ray against its colliders every half second (worst
difference under 5 cm over 15 simulated minutes).

## G-2303: the player's gate is not the traffic's (11 Dec 2026)
The player-flyable aircraft stand on gates "Bay 95", "Bay 97" and "Bay 98". The wiring builds the dictionary it gives the tower and the scheduler without
the gates in `AirTrafficWiring.RESERVED_GATES`, so no AI aircraft is assigned it, taxis to it or spawns on it
(test: no AI aircraft comes within 25 m of any of them).

## G-2304: phone budget of the AI traffic (11 Dec 2026)
Near model LOD 1 on Low and Medium (0 on High), no shadow casting below High, hidden beyond 2.5 km (Low), 3.5 km (Medium),
6 km (High; the model's own range ends at 2 km light and 4 km airliner), aeroplanes farther than 1.5 km from the player
step at 30 Hz and are not animated while hidden, cap 3 / 4 / 6 aircraft (`AiTraffic.cap_for`, 3 on a phone). Desktop
(High) keeps full detail. "No shadows beyond Medium" was read as: shadows only on High. Not measured on the phone.

## G-2305: radio sound (11 Dec 2026)
A tower or AI line is shown (`radio` signal, `take_radio()`) and sounded when the aircraft it is to is within 5 km of the
player or is the player's; sound is `radio.atc.crackle` and then `radio.atc.voice` on one `AudioStreamPlayer` on the
`Vehicles` bus (there is no Radio bus), only when `Sound.enabled`; a line arriving while one plays is shown but not sounded.
Landing lights at night are not done: the aircraft models have no light nodes.

## Swim in pools and deep flood water; walking in starts a swim (G-2456 to G-2459, owner, 11 Dec 2026)

Owner: "Wherever water exists I can swim." Closes the gaps G-2455 left.

### G-2456: Mapped swimming pools are swimming water
The 360 pools of the detail tiles (`leisure=swimming_pool`, `DetailTile.Zone`, median 70 m2, drawn flat at
ground level by `DetailMeshes._pool` in the full chunk build, in the chunk holding the pool's centre) become
`SwimWater` patches of kind `swimming_pool`: `CultureWiring._pools_of` reads them from the detail tile the
build already read (`WorldSource.cached_detail`, new: never reads a file) for builds of level 2, unclipped
(a pool is drawn whole, so all its edge is the shore). Their swim surface is `pool_surface` 0.05 m, the
pool's drawn level: the figure drops 0.95 m below it as everywhere, so the ground hides the legs. No mesh
or draw call is added. Pools under 25 m2 (6 of 360) are left out like small ponds. Pools inside a built
hospital compound are not drawn but are still swimmable (not filtered; rare).

### G-2457: Monsoon flood water 0.9 m deep or more can be swum
`SwimWater.flood` = `FloodLayer.street_depth_at` (the street water `level - lift`, not the subways, whose
floor is below the ground). The flood has no edge line, so its sample's "depth" is the water above
`flood_swim_depth` 0.9 m times `flood_scale` 10, the shore is the swimmer's own point and the surface the
water's top over the flat ground. SWIM is offered standing in 0.9 m or more; from `flood_auto_depth` 1.3 m
the swim starts by itself; shallower than 0.9 m the swimmer stands up and wades (G-1431). GET OUT where
the water is 1.2 m or less (1.05 m while struggling); energy and drowning as G-2453. Cost: one
`FloodGround.lift_at` per sample while the flood is wet, none while dry.

### G-2458: Walking into swimmable water starts a swim where the feet are at its surface
Every 0.2 s on foot: if the player stands 0.5 m or more inside swimmable water (`SwimState.wet_entry`) and
the feet are within 0.3 m above its surface (not more than 2 m below), the swim starts there. That is a pool
walked onto, a deep flood, or a gap in a bank. Rivers, ponds, lakes and the sea keep their barriers
(`WaterMeshes` bunds with 2.2 m colliders, the coast's solids): nobody walks or jumps into them, so their
SWIM button stays; and a road or causeway at ground level over a river or pond (surface 0.75 m down) never
starts a swim. Not while a respawn flow holds the body, and not within 50 m of where the player last drowned
until moved away (the knock-out holds the body on the water while the screen fades; found by
`test_swimming_in_a_real_pond_and_drowning_there`).

### G-2459: What stays refused
Wetland (171), mangrove (16) and saltpan (288) areas are drawn as ground covers, not water: not swimmable
(tested). Drains, ditches and tunnelled waterways are not drawn: not swimmable. The Kapaleeshwarar tank
stays a no-swim circle (G-2450). The peace zone's `swim` rule still applies.

## G-1920: The helicopter's FIRE button and nose gun (owner, 11 Dec 2026: "Helicopter fire button not work")
- **Root cause**: there was no FIRE for the helicopter at all. G-1502 gave the flight controls a stick, UP, DOWN and GET OUT;
  the walking FIRE hides once the mode is `flying`, and `GunPlay` only fires on foot (`Combat.shoot` also refuses when in a
  vehicle). So the walking FIRE the owner remembered was gone in the air and nothing replaced it.
- **Design** (small, original, phone-cheap): a fixed forward machine gun, `HeliGun` (`src/combat/heli_gun.gd`, pure rules):
  300 rounds, 10 a second, 12 damage fading to half at 110 m, rearmed on every boarding (on the pad), not in the air.
  FIRE is a `HoldButton` in `FlightControls` above UP (on UP's outer edge; the mirror when left-handed) with the rounds left on
  its face; keys: `player_fire` (R) and pad RB (the walking FIRE's own bindings).
- **Aim**: where the camera's centre ray meets the world or vehicles or people (the crosshair a chase view has), else straight
  ahead and 9 degrees down; the round runs from the muzzle under the nose to the first world or vehicle hit. At about 40 m
  height the ground is out of its 110 m reach: fly lower to hit anything (weak: no crosshair is drawn yet).
- **Effects**: the existing `GunFx` pool (tracer, flash: one draw call while shots show) and `HitPuffs`; the `shot` cue;
  a small camera shake. One reused ray query, no per-frame allocations.
- **Damage and rules**: `CombatWiring.air_shot` feeds the landing point to `Combat.blast` (splash 2.4 m, full within 1 m), so
  knock-downs, deaths and group reactions are the existing ones; a police car or bike it met takes the damage as on foot;
  `PoliceWiring.gunfire` reports it (wanted level), the street scatters, the fight points keep children away. Walkers and the
  crowd are never hurt by it. Peace zones: `FlightWiring.may_fire` is `CultureWiring.allow_violence`, asked for the muzzle and
  the impact (at most every 1.5 s while held); a refusal spends no round.
- **Not done**: a crosshair, a sound of its own (the walking `shot` cue), police helicopter targets, civilians as targets.

## G-2480: homes for sale are placed and audited on the building the city draws (11 Dec 2026)
Owner: "the building is present in the middle of the road". Measured (`tests/tools/home_audit.gd`): all 11 listed
buildings were drawn as building-pack models of another shape (the door and FOR SALE board stood on an OSM wall that
was not there), and three listings had their wall on the carriageway's edge (the standing spot fell inside the home, the
doorstep and board on the road; mylapore-3's footprint reached 1.3 m into a carriageway and was cut back by the
clearway, leaving the door 1.2 m off the drawn wall). Decisions: (1) `ChunkBuilder.settle_buildings` holds the steps
that change footprints (fusion, landmarks, detail, overlaps, clearway, hospitals); `build` calls it and
`drawn_buildings(kit, cell)` gives the same result to anyone else. (2) `Kit.own_footprint` (filled from
`HomeListings.osm_ids()`): a listed home is never replaced by a pack model; its procedural building is its OSM footprint.
(3) `HomeSite.resolve` takes the city's kit and puts the door on the largest drawn piece; a site whose standing spot is
inside the home is not offered. (4) `HomeSiteAudit` measures every listing (footprint into a carriageway with a 0.5 m
tolerance, door on the drawn wall, standing spot not on a carriageway or inside a building and 0.35 m clear of other
walls, the walk to the door free, board posts and doorstep off the road and out of buildings, door facing a road within
30 m, no pack model); `test_home_site_audit.gd` asserts it for every listing, `test_homes_layer.gd` for the running
city. besant-nagar-3, velachery-1 and mylapore-3 were replaced by clean buildings in the same areas (`--at=x,z` lists
them).

## G-2481: CHANGE CLOTHES and bought outfits show on the player's model (11 Dec 2026)
Owner: GO INSIDE at home showed "two or three options" and "those buttons not worked". Through the real HUD every option
answered, but CHANGE CLOTHES (and an outfit bought at the mall, "you wear it out of the shop") only changed the saved
outfit: nothing on screen changed. Each outfit now has a colour variant of the player's clothes (`Life.OUTFIT_LOOKS`,
an index of `PlayerCast.TINTS`); `MissionsLayer.outfit_worn` → `CharacterWiring.wear_look` puts it on the current model
at once (no reload) and saves it with the character, so the next game starts in it. The variants turn the model's own
colours, so the outfit's name ("green festival shirt") is not always the colour shown: a limit, not a bug.

## G-2500: the starting Home is an owned home you walk into (owner, 12 Dec 2026)
Owner: "make the starting home a walk-in room". The content's Home (place `home`, GO INSIDE at (18, 42.8)) was a dialog.
Decisions: (1) It is OSM building 354245968, the drawn building beside the GO INSIDE spot, as `listings.json starter`
(not among the homes for sale; its footprint is kept like a listing's, `HomeListings.osm_ids`). `HomeListing.door_near`
slides its door along the road-facing wall to the GO INSIDE spot (`HomeSite.resolve`, corners 1.3 m clear): the standing
spot is 2.0 m from the place, inside its 4 m ring; the audit (`test_home_site_audit.gd`) passes with no problems.
(2) `HomeState` version 2: the starter (type `old`, 9 x 6, kolam on) is owned from the start with the `starter`
furnishing; a version 1 section is migrated explicitly (`migrate_v1`: the starter is added, everything else as it was,
`migrated_from` = 1), a damaged section or none is a new game with the starter, NEW GAME gives a fresh one, a section
above 2 stays read-only (then GO INSIDE falls back to the dialog). An older build reading a version 2 save treats it as
too new and keeps it untouched. (3) GO INSIDE asks `MissionsLayer.enter_place` (set by `HomesLayer`); when the starter's
building is found it runs the bought-home flow (door, walk, fade, room, LEAVE back to the door), otherwise the place's
dialog opens as before. No board and no ENTER button at the starter (GO INSIDE is its way in). (4) Inside, the room adds
the dialog's actions: CLOTHES (`MissionsLayer.do_place_action`, the outfit on the model), STORIES (a list in `HomeHud`;
a story chosen takes the player out and starts on the street, as the dialog did) beside FURNISH, SLEEP and LEAVE.

## G-2501: homes start furnished; gifts; moving a piece (12 Dec 2026)
Owner: "include more properties inside the home". `homes.json furnishings`: `starter` (22 pieces: cot with mat, almirah,
bedside alarm clock, kitchen counter with gas stove, water filter and pot, TV, pooja shelf, brass lamp, garlanded frames,
easy chair with newspaper, shoe rack, kolam doormat, fan, bulb, tube light, wall clock, calendar, two curtains, photo
frames) and `move_in` (tube light, wall clock, calendar: wall pieces only, so every bought home's floor stays the
player's). Each is checked by the editor's rules for every home type (unit test). Pieces a home came with are gifts
(`PlacedProp.gift`, saved as `g: 1`): removing them pays nothing (no free money from CLEAR). A walkable piece (a doormat)
may lie in the doorway cells. In FURNISH a tap on an empty spot moves the selected piece there for free
(`HomeEditor.move`; a floor piece keeps its turn); tapping the selected piece again unselects it. No new button: the
tool row is full at 915 wide.

## G-2502: ten new home pieces and live clocks, calendars and TV (12 Dec 2026)
Added (props.json, procedural like the rest, prices on the same scale): bedside table and alarm clock, steel almirah,
wall mirror, steel trunk (petti), window curtain, easy chair and newspaper, wall shelf with radio, garlanded frames (plain
panels, no deity images), kolam doormat, broom/winnow/bucket; the wall clock, calendar, TV unit and counter were
remodelled (hour marks; tear-off pad; stand and set-top box; gas stove, pots, tumblers). 57 props, 8,446 triangles in all,
the catalogue's total price ₹6,410 (under the ₹10,000 bound). No new category (an eighth tab does not fit 412 high).
Live parts are data (`clock`, `calendar`, `screen` in a prop): `ClockHands` draws every clock's hands in one mesh,
redrawn only when the game minute changes (the minute hand ticks, the hour hand moves each minute); the calendar is one
`Label3D` per calendar with the day and the month from the game's date (`MonsoonCalendar`; Tamil months need native
review); TV screens are one mesh whose unshaded colour cycles when switched on (TV ON/OFF button when a TV is in the
room). The fan already spins (the approved model). The windows' middles moved to whole metres (3.0) so a two-slot curtain
hangs centred.

## G-2503: the street is really put away inside a home; the view after leaving (12 Dec 2026)
Found with the starting home's screenshots: the city's chunks, parked cars and the homes' street doors were drawn all
round the room (91 draw calls and 116,929 primitives inside at 915x412, the room alone being under 10,000). The cause:
`CityWorld.visible = false` does not reach the streamed chunks or the play layer's vehicles, because they hang under
plain `Node`s (`ChunkStreamer`, `Play`, `ParkedVehicles`) and Node3D visibility does not pass through a node that is not
a Node3D; the 30 Nov "belt and braces" check only looked at `CityWorld.visible`. Also, entering sets the game state to
`home`, and the performance switches then show the parked vehicles again. `HomesLayer._hide_world` now hides every Node3D
under such a plain node and the layer's own street doors, again after the state change, and shows exactly those again
on leaving (before the state change back, so the switches decide the parked cars as before). Inside: 41 draw calls and
13,091 primitives with the HUD; 0 street meshes drawn (scene test counts them). The streamer and vehicles are unchanged.
On leaving, the camera now looks at the house (the player walks out towards it): behind a player facing the street it sat
in the building, since the drawn wall can be in front of the city's collider (0.4 m at the starting home) and the
camera's sweep never meets it. Tested: the camera is on the street side of the door after leaving.

## G-2402: a hoarding's whole footprint stays clear of buildings (owner, 12 Dec 2026)
Owner: "I see some board is colliding". A probe over 36 hoardings in 7 chunks (St. Thomas Mount, Vadapalani and other dense spots) found 3 whose body overlapped a building: the planner only tested the foot and the two ends. It now tests seven points across the board at back, middle and face, plus a polygon overlap of the footprint (1.8 m deep) against every building outline (`_board_hits_building`). A new assertion in `test_signs_stand_off_the_carriageways_and_keep_the_budget` checks every hoarding. Result: 0 of 34 overlap; boards that failed move to a fall-back spot or are dropped.
## G-1912: More buses and two-wheelers in traffic, pavement stall models (11 Dec 2026)
The owner asked for more buses, cars and bikes as 3D models, and more flowers, vegetables and shops.
- Two buses Chennai runs now and the game lacked: the electric low-floor bus (the 2025 fleet of
  low-floor green buses) and the small metro feeder bus. Added to `buses.py` as two more entries,
  so they share the bus kit, livery projection, doors, seats and LODs. Liveries are invented colour
  families only (no operator mark), as G-90.
- The most common vehicles on the city's roads were missing: the scooter, the commuter motorcycle
  and the moped. A new script `road/two_wheelers.py` builds them with the `sport_bike` manifest
  shape, so the bike rider code takes them unchanged. They take their traffic share from the old
  ported motorbike, so the totals the population test holds (two-wheelers, autos, buses, premium
  cars) are unchanged.
- Shops already open on the start streets with vegetable, fruit and flower goods (G-1700). What the
  streets lacked is the pavement trade, so five stall props were built. They are not placed yet:
  placing them belongs with the street dressing layer and needs the phone's draw-call budget measured.
- Cars were left out of this round: the catalogue already has eleven, while two-wheelers and buses
  had the biggest gaps against what is seen on Chennai's roads.
- A join whose first part is a loft has no UV set of its own, and the glTF exporter then writes the
  atlas with `texCoord: -1` (the palette is not bound). The new scripts set the one UV set as the
  render set before export. The existing bus wheels, bus LOD2 bodies and auto steering have the same
  fault in their files; it is left for a separate change (it would rewrite committed models).
- The first rider fit failed `tests/scene/test_seating.gd`: the hips sat in the cushion and the grips
  were 0.7-1.0 m from them, so the palms stopped about 12 cm short. The three now copy the proven
  `motorbike` fit: hips 8 cm over the cushion, the grips 0.62 m ahead and 0.175 m above them, lean
  0.5. The scooter's seat runs 6 cm further forward and its handlebar sits higher; the moped and the
  commuter bike have a raised bar on two risers. No `marker_front` on them: the body ends behind the
  steered parts, so the front wheel marks the front.
- Spawn words follow the variant id (`SPAWNBUSELECTRIC`, `SPAWNBUSSMALL`), as the cheat test spells
  them from the id.


## G-1913: Bus liveries from Chennai's real fleet, "தமிழ்நாடு அரசு" side lettering (11 Dec 2026)
The owner asked for buses that look like Chennai's real ones, from research, "Tamil Nadu Arasu" style.
- Colours now follow published descriptions of the real fleets instead of invented families: the
  ordinary city bus brown and cream, the deluxe city bus red, the AC deluxe colours (red and grey) on
  the low-floor bus, the small bus grey (Wikipedia, MTC (Chennai) and TNSTC fleet tables); the
  state-transport intercity bus the current blue and grey of the Superfast and Point-to-Point
  services; the electric low-floor bus red, black and white, as the first pictures of Chennai's AC
  electric buses (March 2025) were described. Layouts (where each band sits) are still ours.
- Two buses added on the city bus's body: the pink fare-free bus for women (painted pink all over
  since August 2022) and the red deluxe bus (automatic doors and LED boards, 2019).
- Lettering: the owner asked for "Tamil Nadu Arasu" on the buses, which departs from G-90 (no
  operator marks). The city buses and the intercity bus carry the words "தமிழ்நாடு அரசு"
  ("Government of Tamil Nadu") on both sides, as plain lettering: no state emblem, no corporation
  name or logo, no route numbers or registrations. The emblem is a protected government symbol, and
  the corporations' names and logos are their marks; the words alone say whose bus it is. The
  private mofussil, school, electric (operated by a private contractor for MTC) and small buses
  carry none.
- The lettering is a decal: one quad per side with its own 512 x 128 alpha-clipped texture
  (`tools/blender/vehicles/road/lettering/tn_arasu.png`, drawn by `make_lettering.py` with Pillow and
  libraqm for Tamil shaping, from the repo's Noto Sans Tamil Bold, OFL). Baking it into the 512 px
  livery would leave the letters about 11 texels tall; the decal keeps them sharp at one more draw
  call per bus at LOD0 and LOD1 (none at LOD2).
- Reference pictures could not be downloaded in the session that made this (the image hosts were
  not reachable), so shapes are unchanged and colours come from the written sources; checking them
  against photographs is a listed next step.
- The model checks gain two colour families, pink and grey.

## G-1914: Buses reshaped to the owner's reference sheets, an AC electric bus (11 Dec 2026)
The owner sent five reference sheets (ordinary town bus, pink express bus, deluxe bus, 12 m non-AC
and AC electric buses: front, rear, both sides, interior, palette, rough sizes) and asked for models
"exactly like this".
- The city bus body follows the sheets: one-piece windscreen under a full-width destination board
  (no centre post), front door ahead of the front axle, rear door moved behind the rear axle, tall
  windows with black pillars, body-coloured bumper panel, chrome grille slats, two-piece rear window
  with the rear board above it. The pink and deluxe buses share it, as on the sheets.
- The electric body is now 12.0 m on a 6.5 m wheelbase with a 2.98 m body, glazed doors, white
  battery fairings, a rear grille and LED tail lamps. `bus_electric_ac` is new on the same body, with
  a large roof air-conditioning unit, tall LED tail strips and a wheelchair bay with a ramp. The
  sheets disagree with each other on the door count of the AC bus (two in the three-quarter view,
  three in one side view); the model keeps two, as most views show.
  In traffic it takes a 0.8 % share from the low-floor bus (2 % to 1.2 %), so buses stay the same
  part of the mix.
- With the rear door now behind the rear axle, the conductor's seat on the city body moves to just
  behind the middle (as before G-1914). By the door it left only six seats behind it, and boarding
  riders take seats behind the conductor, so a seventh rider had to stand.
- Colours are the sheets' own palette values. Interiors reuse the shared atlas's `navy` (seats) and
  `yellow` (grab rails) cells: a new cell would change the atlas embedded in every vehicle model.
- Kept from G-1913: no MTC emblem or corporation name, no makers' badges, no route numbers or
  registrations; "தமிழ்நாடு அரசு" stays the only lettering. The English marks on the electric buses
  ("100% Electric", "A/C") are left out: the repo's lettering font has Tamil glyphs only, and a
  second font would be a new asset for two words. The skyline on the electric buses is invented.
- The sheets look generated (their side views do not agree on which side the doors are), so sizes
  are taken as rough and the doors stay on the kerb side, as on Indian buses.
- No reference pixel is in the repo; the sheets were looked at, not traced.

## G-1915: Realistic bus tyres and steel wheels (11 Dec 2026)

The owner asked for real tyres on the buses. Every bus now uses `tnkit.bus_wheel` and
`tnkit.truck_tyre` in place of the plain `steel_wheel`, after the wheel close-up on the owner's
reference sheets.

- Tyre (LOD0): a radial-tyre section lathed round the axle: the bead on the rim, a sidewall that
  bulges just below its middle with a rim-protector ridge, rounded shoulders, and a crown with two
  grooves round the tread. Every other segment's shoulder is pulled in slightly, so the outline
  shows tread blocks. LOD1 and LOD2 keep the plain tyre.
- Wheel (LOD0): a bright rim lip, a light-grey steel disc dished in, ten round hand holes, ten
  wheel nuts on a raised ring and a hub cap (black at the front, dark alloy on the rear duals;
  chrome on the mofussil bus). Rear axles carry dual tyres (the inner one plain, mostly hidden).
- Colours come from the existing palette cells (`rubber`, `tyre_wall`, `light_grey`, `chrome`,
  `inside_dark`, `black`, `dark_alloy`); the shared palette is unchanged, so no other vehicle's
  embedded atlas changes. The rubber cells are already near-black; tyres look lighter only in
  bright renders.
- No lettering or brand marks on the tyres.
- Triangles: the ten buses are now 11,604 to 13,378 at LOD0 (budget 15,000); LOD1 and LOD2 are
  unchanged apart from the intercity, low-floor, mofussil, school and small buses' LOD1, which
  pick up the simple disc wheel (all under 3,500).
- Export fix in `vkit.to_atlas`: a mesh built by joining parts could keep its one UV set without
  the render flag, and the glTF exporter then wrote the atlas material a second time with
  `texCoord: -1`. Blender's importer (and any viewer that honours the field) then shades the whole
  mesh with one cell, which is why the old wheels looked flat black in renders. `to_atlas` now sets
  the flag. 53 older models (aircraft, EMU and coach wheelsets, `mpv_scripted` and others) still
  carry the old field until they are next rebuilt (item 4 of the 11 Dec suggestion on more
  vehicles and street life).
- CI on the bus seating fix: `test_transit_jobs_game` now gets past seating and reached the carjack
  board check, which read the AI bus's board while the sign was outside the visible tree. Such a sign
  stops paging, so its label could show an older page than the copy on the taken bus. `RouteSign`
  now reads the current page in `destination_text()` and when it is shown again.
- Shard 8 hit its 25 min test limit with the larger traffic; the test limit is now 30 min and the
  job limit 35 min.

## G-1916: Real tyres on the cars, autos and two-wheelers (12 Dec 2026)

The owner asked for the same kind of tyres on the other road vehicles. `vkit.tyre` now builds the
LOD0 tyre the way the bus tyre does, and every vehicle that uses it gets it: the four premium cars,
the hatchback, sedan, taxi and ambulance, the three-wheelers and the goods carrier, and the three
two-wheelers. The buses' inner rear tyres use it too.

- Tyre (LOD0): sidewalls lathed in the `tyre_wall` cell with a bulge and a rounded shoulder, and a
  crown in the tyre's own colour. `tread` picks the crown: `road` (two grooves round the tread and
  shoulder blocks on every other segment), `bike` (a round crown with staggered blocks) or `slick`
  (plain, for the open-wheel race car). At most 24 segments; LOD1 and LOD2 are unchanged.
- Two-wheelers: each wheel used to carry two tyres in the same place (one per half of the wheel);
  the second half now builds the rim only, so LOD1 is smaller than before.
- No new palette role; the palette is unchanged. Every changed model stays inside its budget (cars
  10.3k to 11.3k, the mofussil bus 14.0k of 15k). Counts are in `docs/vehicles.md`.
- Not looked at in Godot: Blender renders of a hatchback, an auto and two bikes were checked.

## G-1917: Slippers off before the temple proper (12 Dec 2026)

The owner asked that the player take off their slippers before entering the temple. The visit
(G-483) already had the sandal stand, but it was optional: a player could walk in with them on.

- `temple_visit.threshold` in `assets/culture/culture.json` (40 m from the shrines' centre, the line
  of the east gopuram's passage) marks the temple proper. The walk round (34 m) and the lamp are
  inside it; the stand (51 m, by the gate) is outside it.
- `TempleVisit.hold` keeps a visitor on foot who walks across the line with slippers on just
  outside it, and says once why (`cul.temple.held`). `CultureWiring` moves the body back to that
  place and takes the inward part out of its speed. Nothing fails and nothing is scored, as before.
- A jump inside (more than 3 m in one step: a teleport, a load) is not held, so missions and
  spawns that place the player inside still work.
- The English now says slippers (REMOVE SLIPPERS), the word the owner uses; the Tamil already
  said செருப்பு. The two new Tamil strings need native review.
- Not run in Godot here: the CI runs the new unit and scene tests.

## G-1918: Proper sounds at Thendral Falls (12 Dec 2026)

The owner asked for proper sounds at the falls. Read as Thendral Falls on Kurinji Hill, the game's
one waterfall. Sound sites are still blocked here, so both layers are synthesised (CC0).

- `bed.falls` (at the pool) is rebuilt: 16 s instead of 10 s, so the loop is harder to hear. The
  roar is three layers (plunge rumble, falling body, spray hiss) that each swell on their own, with
  lumps of water landing in the pool (low thumps, about four a second), splash crashes, and bubble
  rings that now come in clusters.
- New `bed.falls_far` (20 s): what is left of the falls a few hundred metres away, a low rumble with
  slow swells and deep thumps. `HillWiring` plays it from the top of the drop (`FallsFarSound`, heard
  up to 450 m, no distance filter); the pool's roar stays at the pool. Both follow the month's flow.
- `synth_extras.py` used to rewrite every row of its licence block and resort the manifest, which
  credited sounds made by other scripts (`add_gta_sfx.py`, `add_sr_rail_sfx.py`) to itself. It now
  writes only the rows of the sounds it made, in place, and keeps the manifest's order and escaping.
- Audio is 4.6 MB of the 8.9 MB budget. A real recording can replace either loop
  (`docs/sound-recordings.md`). Not heard in Godot here.

## G-1919: The crowd's building snapshot keeps its own copy (12 Dec 2026)

CI shard 6 logged `Out of bounds get index '5' (on base: 'Array[Building]')` in
`StreetFurniture.in_building`, called from `CityLife._solid` on the crowd worker. `_snapshot_solid`
kept a reference to each shown chunk's `buildings` list, and when a chunk is hidden a streamer
worker clears that same list (`ChunkStreamer`, to free memory) while a crowd step can still be
reading the snapshot. The snapshot now holds a copy of the list (one per chunk when it is first
shown), so clearing the chunk no longer changes what the step reads.

## G-1920: More detail in the city and tree textures (12 Dec 2026)

The owner asked for the whole game's graphics and textures to look better. This first step
changes only pictures, never a shader, a quality preset or a mesh, so the Low preset on phones
keeps its cost and the High values pinned by `test_desktop_quality_frozen.gd` stay as they are.

- `tools/textures/enrich_city_textures.py` runs after the bake (`tools/bake_city_textures.gd`) and
  keeps every atlas layout, so all UVs stay right:
  - `ground.png`, same size: tileable grain and blotches, aggregate stones and tar seal patches on
    asphalt, grime in paving and slab joints, dry and lush patches in grass, pebbles in sand, earth,
    laterite and mud. Each tile keeps its average colour (to 0.01 of a level), so the vertex
    colours and the far look do not change; the edges still wrap.
  - `facade.png` and `facade_glow.png`: twice the size (4096 x 512, Lanczos), so walls stay sharp up
    close; a fine plaster grain on plain wall only (picked by brightness and low saturation). The
    glow atlas is scaled the same way, so lit windows line up. `CityAtlas` works in fractions of
    the atlas, so nothing else changes; `FACADE_TILE_PX` stays the bake's size.
  - `roof_tiles.png`: 512 x 512, each clay tile shaded as curved between its own joints and grained.
    The white band of every course is kept pure white, so `ROOF_PLAIN` still shows the vertex colour.
  - The pictures carry a `city-enriched` PNG text chunk and the script refuses to run twice.
- `tools/trees/bake_tree_atlas.py` gains a detail pass (leaf grain, soft blotches, darker shape
  edges); the alpha cut-outs and each tile's average colour stay the same, and the atlas stays
  1024 x 512 (`--flat` bakes it without the pass).
- Cost: the facade atlas goes from about 0.3 to 1.3 MB of video memory and the roof from about
  11 KB to 170 KB (ETC2 with mip maps); the ground and tree atlases keep their size. Far away the
  game samples the same mip level as before.
- Not seen in Godot here (no Godot install). Lighting and sky are unchanged: tuning them needs a
  look at the game on the phone.

## G-2605: The merged vehicle models get the 13 Dec model steps again (13 Dec 2026)
- The merge took 17 vehicle GLBs from the vehicles branch (new tyres and bus designs), which dropped the 13 Dec model
  work on them. Re-applied on the new shapes: `clear_doorways.py` (hatchback, sedan, taxi, saloon, suv, coupe,
  ambulance), `clear_stairwell.py` (city, intercity, mofussil and school buses), and the far models of ambulance, city,
  low-floor and mofussil bus (near surface), coupe and suv (collapsed again, `far_rebuild.py`). Run on the pre-merge
  originals the two scripts give the 9c15c9a4 files byte for byte. `cut_doors.py` covers none of these models.
- `lod_from_near.py`: a lettering decal is matched only by a far decal, so its cut-out texture cannot hole a far panel.
- The city, pink and deluxe bus design keeps its own door, entry, conductor seat and wheel places (the rear door is
  behind the rear axle; wheels at z -2.55 and 2.85 instead of -2.75 and 2.75): the new design, not the old behaviour.

## G-2606: The owner's six own characters join the cast on its skeleton (14 Dec 2026)
- The owner handed over six characters (`NewCharacter/`: police officer, brawler, man in kurta, woman in saree, lady
  in coat, striped T-shirt man) to be in the game as they are and to do everything the cast does. They are made into
  cast people (`tools/blender/owner_cast.py`, `tools/build_owner_cast.sh`), not given their own animation path: one
  donor cast skeleton (police constable for the men, nurse for the women) is fitted to each body and then put back to
  the donor's rest pose, so every retarget, clip, seat and fight move works unchanged. Budgets as the cast
  (LOD0 at most 9,700, LOD1 3,400 triangles, two 512 px textures).
- In the game: `police-officer` is a third face of the police (`Fighters.POLICE_CAST`), `brawler` one of the street
  enemies (`Fighters.ENEMY_CAST`, health 80); all six are in the character screen and the crowd by their roles.
- `characters.py` keeps manifest entries it did not write, so rebuilding the cast does not drop them.
- Open for the owner: the kurta and saree files carry the Sketchfab Standard licence (not CC BY) and the files name
  other authors; the police officer keeps the badge and shoulder patches of the source.
- Not mended: `test_character_matrix` fails for the lady in coat and the man in kurta (upper arm 3-4 cm in the torso
  cloth, narrow shoulders) and for four of the six on an arm hanging 12-13 degrees out (limit 12); the brawler's vest
  flares behind his back in a punch (`docs/characters.md`, "Known faults").

## G-2701: Station announcements in words, Tamil and English, at every station
The owner asked for real station announcements ("பயணிகளின் கனிவான கவனத்திற்கு…") at every station, built
in steps; step 1 is the words, before any recorded voice.
- **`StationAnnouncement`** (`src/rail/station_announcement.gd`, pure logic) builds the platform call
  the moment the chime plays (G-565): train number, kind (suburban local, MRTS, express), where it comes
  from and goes to, and the platform. At a line's first stop the train "will leave", at its last (when
  the line does not run on past the map) "this train ends here"; the Metro has its own shorter call and
  no number. On board, leaving a stop, the coach names the next station, when it is due and the side the
  doors open on (the stop's `side`: its platform's side of the direction of travel).
- **Each language with its own names:** Tamil uses the stations' `name_ta` and puts the origin in the
  "from" case (`tamil_from`: -ம் → -த்திலிருந்து, a final pulli or -ு → -இலிருந்து on the consonant,
  -ி/-ை… → -யிலிருந்து, -ா/-ூ… → -விலிருந்து; estimated, needs native review). Places beyond the map
  (Arakkonam, Howrah…) take their Tamil from `rail.pa.place.<slug>`. The display mode is followed like
  `Tr.t` (Both: Tamil above English), built per language because the place names differ.
- **Train numbers are made up** in the railway's style (suburban and MRTS 4xxxx, express 12xxx), from a
  hash of the line and departure, so a train keeps its number; real numbers are not used.
- The keys `rail.announce` and `rail.next_station` gave way to `rail.pa.*`. The toast stays 9 s (call)
  and 6 s (next station), long enough to read both languages. Spoken clips come in a later step from
  the same texts, joined from short pieces (opening, digits, station names, endings).
- Tested by `tests/unit/test_station_announcement.gd` (every stop of every line in both languages).
