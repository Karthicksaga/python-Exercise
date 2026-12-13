# Handoff, 13 Dec 2026, about 18:15 (coordinator session)

**Superseded: start at `handoff_cloud.md`.**

All work below is UNCOMMITTED on `master`. About 200+ files changed. The owner has not asked for a commit or push. Two old local commits, 78ad263d and e8777763, are ahead of origin: **do not push**.

All 8 agents stopped at the usage limit (it resets at 19:30 IST). The new session can't resume the old agents. Start fresh agents with the state below. Each agent's work so far is on disk.

## Owner rules in force
- Fix bugs before new features, except where the owner asked for a feature directly (helicopter crash and fire, guns, start-up time).
- Design is made and checked in **command-line Blender** (`blender -b`). Never touch the owner's open Blender window; the Blender MCP is down.
- Decide; don't ask. Reply in plain language. Never weaken a test, and never add a failure to a KNOWN list to make a test pass.
- No knives. Realistic assets only, and a shortlist goes to the owner for approval before a real model is used. No licence risk; no spending.
- Mixamo: logged in, character `auto_driver_mixamo`. Upload only our own cast model. Raw FBX files stay in `D:/tmp-build`. LICENSES text must not name the library (`test_no_asset_cites_mixamo`).
- Godot runs go only through `tools/godot_slot.sh`:
  - slots are `slot-game` (heavy) and `slot-light-1`/`-2`, in `D:/tmp-build`;
  - always release your slot, including when you stop a run;
  - Blender replays with no render, under 5 minutes, may use a light slot.
- Keep the tree compiling: other agents load it.
  - Typed GDScript; a Variant-typed var is an error.
  - Fail-without-fix checks go in a private copy or behind a test-only flag, never by editing shared source.
- Leave alone: the owner's Godot 4.8-rc1 editor, and the 11 Dec `_sign.gd` Godot processes (pids 28400 and 24144). They belong to another window.

## Workstreams: state and next step

### 1. Theft pull clips (clipping)
Owner: steal any vehicle, pull the driver out through the door with both hands, and no body may pass through the bodywork.
- **Approved:** the poses (both hands on the driver, the driver landing flat beside the door).
- **Clipping, summed over 26 vehicles:** driver 706 frames and player 485, against 374 and 264 for the old clip. Target: at or below the old figures.
- **Where the hits are:** the driver mostly hits the dash/footwell and the seat; the player hits the door leaf and the seat. Bike riders' forearms go into the bike body.
- **Tools:**
  - `tests/tools/pull_clip_dump.gd` records the game's own judged frames;
  - `tools/blender/pull_game_replay.py` and `pull_replay_run.py` recount them in Blender. They are validated: they match the game exactly on 4 vehicles.
  - Work files are in `scratchpad/pullfix/`. Authoring is in `author_carjack.py`.
- **Next:**
  - read the 27-combination sweep result (pid 5468, about 18:05);
  - apply the best edits: the stand moved forward and turned 20°, the bike hands off the bars, the driver's feet lower in the footwell and lifted over the sill, and lower elbows on the bus and bike;
  - validate the delta method with one real bake;
  - re-run the 26-vehicle game matrix;
  - send a sheet.
- **Shared file:** `mixamo_moves.glb` is shared with the arms work. Agree bake turns.

### 2. Vehicles (theft placement, colour bug 7)
- **Done:**
  - per-vehicle stand fit in `assets/vehicles/pull_fit.json` (on for 17 vehicles, off for compact_coupe and widebody_coupe);
  - the `Driving.flings(phase)` fix plus 2 tests;
  - the door stays flung, because a normal door angle measured worse.
- **Bug 7 (cars change colour):** the cause is the far models (`_lod1`/`_lod2`), built with ignored UV seams and their own atlases.
  - Fix in progress: `tools/models/lod_from_near.py` rebuilds the far models from the near ones, using the near textures.
  - widebody went from 26% to 15%; measuring all 34 far files was under way.
  - Test: `tests/unit/test_vehicle_far_colour.gd`.
  - Next: finish it, take near/far pictures, and get g1 passing.
- **Suite failures to check:**
  - `test_vehicle_models` ("unknown kind, no licence, LODs missing"; likely the LOD rebuild);
  - `test_pedestrian_safety` ("walker put down in camera view"; a walker-spawn rule, cause being traced).
- **Also:** make the bus and auto "in seat" camera frames readable.
- **Latest sheet:** `scratchpad/show_vehicles/theft_13dec/sheet_theft_13dec.png`.

### 3. Arms and running (character agent)
- **Done:**
  - Owner's Mixamo "Running" (117750901) is baked as run and sprint. The raw file is `D:/tmp-build/mixamo-owner-run/run_owner.fbx`.
  - The long step was the game stretching the stride. New `HumanFigure.run_cadence(v) = 122 + 12·v`; PersonView matches.
  - **`RUN_SPEED` 6.2 → 5.0 m/s** (my decision; about a 1.6 m step). Not yet verified: the tests that depend on speed (movement, chase, police, missions).
  - `people_manifest.gd` DEFAULT_PLAYER → `assets/people/hero.glb`.
- **Not done:**
  - Hands 2–4 cm inside the body in the run for about 12 people, and 7.7 cm on the hero. `--refine` rewrote `arm_room.json` at 17:27; the after-measure is pending.
  - Idle and walk arms out 12–16° (limit 12) on delivery-rider, homemaker, nurse, elderly-woman/-man, flower-vendor and young-professional-f. The owner sees an A-shape. Target: hands at least 2 cm clear of the clothed surface, with arms close to the body.
  - A new **in_long_skirt run and sprint**: ankles at most 0.6 m apart fore-aft, short quick steps, a lower top speed. I decided this; the clothes agent needs it.
  - `test_city_life::a_driver_who_runs_is_thrown_down…`: the body is 1.9 cm into the ground.
  - `ArmRoom.ELBOW_BEND` is 0 because 12°/10° broke two hand tests.
- **Pictures:** `scratchpad/run/` (`run_6.2.mp4`, `sheet_6.2.png`); a new video at 5.0 m/s is still needed.

### 4. Clothes (people glbs)
- **Owns:** `assets/people/*.glb`, `tools/characters/fix_clothes.py`, `tools/blender/fix_skirts.py` and `hide_under.py`.
- **State:**
  - All 56 people re-weighted (clothWeights mark) and whole.
  - The hero is to be fixed as `assets/people/hero.glb`, NOT the mirrored `legacy/player.glb`.
- **Saree run:** weights alone can't fix it, so it waits for the in_long_skirt stride. Keep the middle setting meanwhile. Don't use the full tube (shins out about 30 cm).
- **Legs out of the cloth in the run:** homemaker 3.8 cm, flower-vendor 5.1 cm, elderly-woman 18.6 cm.
- **Still to do:** mesh holes (thighs of kurta/leggings wearers, necks of elderly women), test limits set to block regressions only, and front/side/back sheets plus a walking video.

### 5. Collisions (world)
- **Done, with tests:**
  - Porur river wall stops under the deck.
  - Tree trunks kept out of walls.
  - Airport covered-road walls stop under the Departures deck (`DeckMeshes.deck_over`).
  - Clearway keeps the kerb lane clear (`Clearway.outer_lane`): 1,094 hits went to 0.
  - Deck joins lean across their overlap (`DeckMeshes._lean`, `MERGE_SLOPE`; Kathipara/GST step).
  - Low ramp decks over a lower road's carriageway are trimmed (my decision), with paint following via `deck_height_on`.
  - Packed `site_pads.json` and `edge_drops.json`, so data/ is back under 1100 KB.
- **Sweep:** 47 tiles done. Tools: `tests/tools/world_sweep*.gd`, `collision_shots_run.gd`.
- **Waiting for a filtered run:** airport test, lane_paint, Anna flyover car and bus, export_data.
- **Open:**
  - `test_fusion` 350→345: re-derive only if exactly the intended overlap-rule drops, with a list.
  - `test_regional_world_source` 71408→71404: likely the committed police-station clearing. Fix the Python reference side, and tell the owner first.
  - The 2_6 re-sweep and the final report.
- **Suggestion written:** `suggestions/2026-12-12-godot-osm-big-outlines-over-buildings.md`.

### 6. Helicopter rotor and crash fire (owner request)
- Rotor looks static; a crash into a building or the ground should explode and burn.
- Work in `src/vehicles/aircraft/*` (`HeliCrashFall`, preloaded as `CrashFall`) and `police_air_wiring.gd`. Its files are in `scratchpad/heli_agent/`.
- The last step was re-queuing the "crash show" capture. Its report is not received yet.
- **Next:** check that the test `heli_rotor` passes; get the rotor and crash pictures and video; write a report.

### 7. Start-up time (owner request)
- **Done:** launch to play went from 58–62 s to 37–38.5 s.
  - The parking start retries 3 times.
  - Cast and traffic models load early on desktop.
  - The railway loads in parallel.
  - The splash shows the icon.
  - Tests: `test_boot_budget.gd` and the `--start-at=X,Z` option.
- **Remaining:** about 14 s (up to 78 s on a busy PC) of script compiling before Main. It was building a threaded first scene (a responsive loading screen within about 6 s) and trying an export build in `D:/tmp-build`; that state is unknown.
- **Check:** the 4.8-rc1 editor may overwrite the `project.godot` splash change.
- **Wrapped up, 13 Dec 22:05:** the threaded first scene (`src/app/boot/boot_scene.*`) is finished and wired in; its load now goes through `ThreadedLoads`. Desktop, two windowed runs: loading screen at 4.2 / 2.5 s, longest frame gap while compiling 21 / 27 ms (one 0.5 s hitch at the hand-over), play at 38.0 / 33.7 s. `test_boot*` 22, `loading_screen` 9, `desktop_quality_frozen` 2: all pass. Splash change intact.
- **Left:** not run on the phone; no export build was produced (`D:/tmp-build/boot-export` holds links into this project: do not delete it recursively); a start that dies inside the first scene is not counted by `BootGuard` and is not in `boot.log` (logcat only).

### 8. Guns, GTA style (owner request, new feature)
- Builds on `src/combat/arsenal.gd`, `gun_aim.gd`, `gun_play.gd` and `arms_wiring.gd`.
  - About 8 guns, data-driven.
  - Weapon wheel or quick-switch (PC and touch).
  - Holster on the hip or back; the left hand on the foregrip.
  - Clips go in a separate `assets/animations/mixamo_guns.glb`.
- Addon code only if MIT or CC0. The AI skill packs (gd-agentic-skills, ziva-sh/godot-skills) are reference only; don't install them.
- A gun-model shortlist goes in `suggestions/` for owner approval; Blender placeholders until then.
- **State, 13 Dec 22:10 (headless tests and desktop pictures; not on the phone):** built and wired: nine guns as data (`assets/combat/guns/`), magazines and reload, weapon wheel and quick switches, HUD badge, holsters, code-posed holds.
  - **Left:** no `mixamo_guns.glb` (draw and reload are posed in code, not made in Blender); guns are code-built meshes (`tools/guns/build_placeholders.py` never run); shortlist `suggestions/2026-12-13-godot-gun-model-shortlist.md` awaits approval; `tests/tools/gun_shots.gd` saves its "side" picture from the front; Tamil needs native review.
- It had researched (Sketchfab/web) and was building. Its state is unknown. Also check whether `test_melee_feel` (knock-back 1.93 m against 1.2) was caused by its edits.

## Owner bug list: status
1. **NPCs shift when the player comes near:** fixed and tested (people agent, finished 12 Dec).
2. **Punch from behind connects and pushes:** fixed earlier (people agent). Re-confirm in the final suite.
3. **Constables running on the spot or not fighting:** fixed (sidesteps went from thousands to about 0).
4. **Walk and run animation, hands into the body:** run done; arms not done (see 3).
5. **Lorry:** removed entirely (`test_no_lorries`).
6. **Theft on all vehicles, through the door, no clipping:** works on all vehicles; clipping not done (see 1).
7. **Cars changing colour:** in progress (see 2).
8. **Building, bridge and road collisions:** mostly done (see 5).

## Coordinator to-dos
- Decision log `docs/technical-decisions.md`: write the entries from G-1972 on.
  - The agents' texts are in their reports: vehicles (landing spot, door lining, f13–f16, stand fit, flung door), collisions (river wall, trunks, covered roads, Clearway lane, deck lean, ramp trim), start-up, run cadence and RUN_SPEED, cloth weights.
  - The last number used was G-1971.
- Look at every picture and video before sending it to the owner (SendUserFile).
- Final step, when the agents are quiet: the full `./run_tests.sh`, then fix whatever it finds. `test_combat_main`'s idle step and `test_police_extras` are only perf noise under load: re-check them on a quiet PC.
- The `sync_from_threejs.py --check` failures (legacy people.json, OFL.txt) need an owner or a fix.
- Write a suggestions file for the unfixed items (57 raised road ends, 9 low clearances, platforms where the map has no room).
