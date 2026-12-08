# Instructions for agents working on the Godot version

Read this, then `docs/handoff.md` (who did what last, what is next), `docs/progress.md`,
`docs/technical-decisions.md` (G-n) and `MIGRATION_PROMPT.md` (the brief) before changing
anything. Update `docs/handoff.md` when you stop.

## What this is
The Chennai open-world game rebuilt in **Godot 4.7.2** for Android phones in landscape, migrated
phase by phase from the Three.js game in `../chennai-open-world/`. That game stays playable and
is the source of data, assets and rules until this version reaches parity.

## Rules
- **Never modify `chennai-open-world/`.** Read it; copy from it with
  `tools/sync_from_threejs.py` (byte-for-byte copies, G-3); port its rules and tests.
- **Typed GDScript.** Every variable, parameter and return is typed; untyped declarations and
  unsafe property or method access are errors in `project.godot`. Use `maxf`/`clampf`, not
  `max`/`clamp` (they return Variant).
- **Same structure as the Three.js game** (G-5): one module per old package under `src/`, the
  composition root in `src/app/` (wires systems, no gameplay logic, like `Game.ts`). New
  feature = new folder in the right module (`godot-project-organization`: one thing, one
  folder; scene and script share a snake_case name; `class_name` PascalCase).
- **World data only through `WorldSource`** (G-6). Bounds and the chunk grid come from the data;
  never hard-code today's box (the world grows to Chengalpattu–Pulicat). Positions in data are
  world metres (TD-2: +X east, -Z north); scene positions go through `WorldOrigin` (G-7), and
  top-level world nodes join the group `origin_shifted`.
- **Never block the main thread with loading:** decode on worker threads (`BackgroundTask`,
  `ResourceLoader` threaded requests), build meshes in time-sliced steps, add a chunk when it is
  complete. Nothing simulates on ground that has not loaded.
- **Tests wait in game time** (`GameLoop.wait_physics_frames`, `TestCase.wait_until`), never on
  the wall clock. Never weaken or delete a test to make it pass; if behaviour changes on
  purpose, update the expectation and say why in the commit.
- **Original content only.** No brands, logos, real business names, real insignia or likenesses;
  OpenStreetMap attribution ("© OpenStreetMap contributors" and the extract date) wherever the
  map is shown. Every asset gets a row in `assets/LICENSES.md` (CC0, CC-BY with credit, or
  original). What OSM does not provide (heights, colours, widths) is described as estimated.
- **Children** only where nothing can hurt them: station crowds and as passengers with an adult;
  never in anything that can be hit, shot or hurt.
- Mark something done in the docs only after it ran and was tested, and say how
  ("emulator" and "phone" are different statements).

- **Threaded model loads (G-1153, found 7 Dec on the phone):** never call `ResourceLoader.load_threaded_request` for models/scenes directly and never have more threaded mesh loads in flight than half the worker pool (cap 2, 1 on 4 or fewer cores): on Vulkan Forward Mobile (Android) many loads at once deadlock with a main-thread shader compile (`ShaderRD::_compile_version_end` waits for a pool thread while all pool threads wait for the shader mutex), and the game freezes during loading. Use `src/game_engine/threaded_loads.gd`; load content on demand around the player, not all at startup.
- **Mobile optimizations never change desktop (owner, 7 Dec 2026):** the desktop build must keep full quality: every reduction (render scale, shadow distance/casters, view/chunk ring size, LOD distances, density caps, effect budgets, texture sizes, physics rate, loading shortcuts that skip content) is scoped to the Low/Medium presets or the Android platform (`OS.has_feature("android")`/`mobile` feature tag, quality preset values) and the desktop/High values stay exactly as they were on 6 Dec 2026. A test (`tests/unit/test_desktop_quality_frozen.gd`) pins the High preset values and the desktop defaults; a change that alters them must say why and get the owner's approval. Build-time precomputation that gives identical results (packed data instead of building at load) may apply to both. Verify desktop with before/after screenshots when you touch shared rendering code.
- **Release performance gates (owner, 7 Dec 2026), measured on the owner's POCO M6 Pro 5G, preset Low:** time from tap to a playable game at most 30 s (goal 15 s); at least 30 FPS stable and never under 24; APK under 400 MB; game memory under about 1.2 GB. Content is loaded around the player and asynchronously, never all at startup. Every change must keep these numbers: measure with `tools/phone_install.ps1` and the `[boot]`/`[perf]` log lines (`adb logcat -d -s godot:V`) and report before/after; a change that breaks a gate is not done. Desktop numbers do not count for these gates.
- **Godot and Blender runs share the PC (7.8 GB RAM):** use the slots in `docs/handoff.md` section "Godot slots (rule of 7 Dec 2026)": up to 3 runs at once (1 heavy in `slot-game`, 2 light in `slot-light-1/2`), taken per run with `tools/godot_slot.sh`, never held for a whole session.

## Modules (`src/`) and their boundaries
| Module | Owns (as in the Three.js package) | May use |
|---|---|---|
| `map_data` | Geographic projection; OSM → features in metres | nothing |
| `game_world` | World data model and reader (`WorldSource`, `WorldCodec`, `WorldIndex`, `ChunkData`, `Road`, `Building`…), time of day (`GameClock`) | `map_data` |
| `physics` | Jolt bodies, character and vehicle bodies, ray casts | engine |
| `game_engine` | Scene, light (`environment/`: `Lighting`, `CityEnvironment`, rain, street lights, the `Weather` autoload), camera, chunk meshes and streaming, the fixed step (`GameLoop`), floating origin (`WorldOrigin`), `BackgroundTask` | `game_world`, `physics`, `rail` data |
| `player` | Movement rules, animated humans, retargeting | `physics` |
| `vehicles` | Vehicle types, models, drivable vehicles, traffic views | `physics` |
| `ai` | Road graph, agents, traffic and pedestrians. Pure logic | `game_world` |
| `missions` | Missions, jobs, fares. Pure logic | nothing |
| `combat` | Health, weapons, fights, wanted level, gangs. Pure logic | nothing |
| `rail` | Railway data, train motion, timetable. Pure logic | `map_data` |
| `audio` | Sound: profiles and synthesised stand-ins (`SoundProfiles`, `Synth`), the manifest (`SoundLibrary`), engines (`EngineBlend`, `EngineVoice`), `Ambience`, the `Sound` autoload | `game_engine` (`GameLoop` clock, `Weather`) |
| `ui` | Loading screen, title menu, HUD, touch controls, theme (`UiTheme`) | `i18n` (gets data from `app`) |
| `culture` | Heritage journal, peace zones, the temple visit, swimming rules. Pure logic, data in `assets/culture/culture.json` | `game_world` (`WorldSea`, `WorldWaterway`), `missions` (`SaveStore`) |
| `i18n` | Every visible string: `Tr`, the CSV catalogs in `assets/i18n/`, `LanguageSettings` (English, Tamil, Both) | nothing |
| `app` | Composition root `main.tscn`, the placeholder `test_world` | everything |

`game_world`, `map_data`, `rail`, `ai`, `missions` and `combat` stay free of nodes (plain
`RefCounted` data and logic), so they run on worker threads and in fast unit tests.

## Commands
See `README.md`: `./run_tests.sh`, screenshots with `tests/tools/screenshot.gd`, export.
Always run Godot with `timeout`, `--headless --audio-driver Dummy` (a parse error otherwise
leaves a run hanging).

## Branches and several agents at once
- Branch `agent/godot-<topic>` from `feat/godot-chennai`; push at every milestone
  (`git push -u origin HEAD:agent/godot-<topic>`); only the coordinator merges.
- Never use bare `git stash` (the stash is shared between worktrees).
- Shared files (`project.godot`, `src/app/main.gd`, `docs/*.md`, `assets/LICENSES.md`): keep
  edits small and additive so branches merge cleanly.
- The cast agent owns `tools/blender/` and `assets/people/` outside `legacy/`; the sync owns
  `assets/people/legacy/` and the rows between its markers in `assets/LICENSES.md`.
- Decision numbers: G-1…G-9 foundation, G-10…G-19 cast, G-480…G-489 culture; later work continues after the highest.
- **Text:** never write a visible string in code. Add a key to `assets/i18n/en.csv` and `ta.csv` (Tamil row
  status `needs native review`), call `Tr.t("area.key", args)`, run `python3 tools/i18n/review_table.py`; a
  test fails on a missing key, a mismatched placeholder or a stale review table. Mission text stays English in
  its JSON (`Tr.src`). See `docs/handoff.md` "Language".
- Screenshots and logs go in a scratch folder, never in the repository. Commit messages end
  with the attribution lines the environment provides; no model identifiers in commits or docs.
