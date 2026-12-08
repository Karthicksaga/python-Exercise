# Continue the Madras 24/7 overnight work (handoff, 28 Nov 2026)

> **7 Dec 2026: start at `docs/handoff_next_session.md`** (newer than everything below).

## Update 4 Dec 2026: Kurinji Hill, its ghat road and Thendral Falls (G-890…G-894), branch `agent/godot-hill`
Done: an invented hill with a 14-hairpin ghat road, built in Blender from Kolli Hills SRTM detail, wired into the
game with its own traffic and colliders, wearing the city's own trees and road style (G-893), and Thendral Falls by hairpin 6 (G-894); see
`docs/hill.md` and the handoff section. Left: map/navigation
for the ghat road, a waterfall recording, a phone performance check. Later the same day: a warmer, dimmer day light
and a view point that opens the haze (G-895), the city's animals and birds on the hill (G-896). 7 Dec: the falls' own sound (G-897), the ghat road on the maps and
navigation (G-898), a phone check in the real game (G-899). Merged into the game on 7 Dec 2026 (branch `merge/godot-agent-branches`).


## Update 4 Dec 2026 (local session): READ THE LAST SECTION OF `docs/handoff.md` FIRST
Nine workstreams landed in the working tree, all UNCOMMITTED (door logic, NPC reactions and deaths, police waves, guns, combat and postures, car damage and fire, police stations and lanes, signage, 12 new vehicles, cheat phone, opening film, Android boot log). The graphics upgrade is unreported. Start with: git status, compile check, per-file tests (Godot runs: see the slot rule of 7 Dec in docs/handoff.md), then commit locally on `feat/godot-chennai`. Never push or touch master without the owner.

## Update 1 Dec 2026 (cloud session): "fix the sounds" - 99 stand-ins replaced by real CC0 recordings (G-883)
Done: horns (9), doors (4), sirens (2), crashes, gear clunk, skid loop, rail sounds (8), city traffic bed, fanfare, shot, landing,
four mud footsteps, and the engines auto, bike, thumper, goods, ambulance, race (4 rpm points off/on load, start, stop), plus the
premium and bus start/stop. Source: the CC0 libraries on the Internet Archive (`tools/audio/fetch_sources.py`), one CC-BY 3.0
OpenGameArt loop. Tests: sound_library, sound_system, sound_profiles, sound_recordings, sound_mix, rail_sounds, engine_sound,
asset_budget, asset_licences, export_data, export_size, `tools/audio/test_audio_files.py` pass. Left synthesised: the premium engine
loops, the koel, the reverse beeper (`docs/sound-recordings.md`). Nobody has listened: levels, loop seams and engine notes are measured.

## Update 30 Nov 2026 (cloud session): walking the stations, footbridges and stairs (G-880…G-882)
Done: `tests/scene/test_walk_bridges_and_stairs.gd` drives the player's body over every station (197 walks: FOB both landings,
shared FOBs, MRTS stairs, end ramps), the mapped footbridges at Egmore and Park, and runs platform crowds and city walkers.
Fixed: one FOB per station (two clashed at 96 stations), lips at stair/ramp feet, the step-up on mesh lips, MRTS stair (slope
collider, railings, placement, no ramps off the viaduct), footbridge railings across junctions, crowds climb the stairs, walkers stay
on raised ways. Left (suggestions/2026-11-30-godot-walkable-stations.md): 72 platforms over another line's track, three deck faults.

## Update 30 Nov 2026 (cloud session): open failures fixed, CI split, the NPC rebuilt with CC0 clips
Done: bed.sea/cue.hurt/cue.punch/vehicle.wind put through the audio pipeline (stereo, clipping, a clicking loop, invented
metrics); car-start on a clear kerb 8 m from the spawn; bus job passengers step through every walker (was 2 people);
test_menu_touch opens SETTINGS first (the list it dragged was on the hidden page); CI runs the Godot tests in 4 shards
(`test_runner.gd --shard=k/n`); `chennai_male.glb` rebuilt in Blender 5.3 (`tools/blender/chennai_v2/build_cc0.py`, CC0
Quaternius clips + scripted talk/sitting/wave), Mixamo files removed. Tests: asset_licences, chennai_npc, export_size,
game_vehicles, get_out, menu_touch, transit_jobs_game, sound_* pass. Left: 12 flyover runs (Koyambedu: a 0.7 m wall face
inside the ramp's lanes, pre-existing), Windows export, unlit check of the bus passengers' heads.

## Update 29 Nov 2026 (cloud session): work list items 5, 6 and 7 done
Done: 5) re-checked in the full run, all pass: gamepad 7, gamepad_controls 8, gamepad_game 1, police_wiring 8 (+2 light
bar), wanted 37, movement 17, railway 6, rail_platform_people 2, transport_models 13 (D2: painted doors cut onto the
doorways, tested). D1 (scenery train inside a building) found and fixed: the cut under a standing car punched a hole, now
`Clearway._band` opens the building right across (test_clearway 11/11). 6) full run (TEST_TIMEOUT=3600, hit the hour; the 12
files it did not reach run one by one): fixed test_export_size (review signal models now registered by tests/tools via
`SignalHeads.review_models`), test_fusion (`name_boards` layer), test_i18n (file names / `works.sign.` dynamic), test_ui_layout
(content inside a scroll box), take-over wiring tests pinned to "gives up". 7) signals shot in the real game (day + night,
unlit lenses read); CC BY credit for the shipped head on ABOUT (`ModelCredits.OTHER_DIRS`, manifest, export filter; test).
Left (see suggestions/2026-11-29-godot-open-test-failures.md): Mixamo clips on chennai_male, parked car 49.2 m,
test_menu_touch vs the no-scroll pause menu, bed.sea metrics.

## Update 29 Nov 2026 (cloud session): work list item 4 (never-committed worktree patches) done
Done (each patch line checked against today's files): godot-repairs: nothing missing (all on the branch, newer).
night-nav-carjack: restored the turn-strip flash under 60 m (`Minimap.PULSE_DISTANCE`), the arrival banner through `Tr`
(`nav.arrived_*`, was hard-coded English), the route-speed test, and the pulled driver's reaction (`Carjack.reaction_roll`,
`Struggle`; `Carjacking` gives up / holds the wheel / fights back / drives off, HIT taps, Boarding.paused; crime still at
the yank, owner's G-720). Not restored: test_follow_camera_rear (superseded by item 3; LOOK keeps the 180 look). vehicle-sound:
the recorded MAN bus engine (6 loops, `audio_dsp.engine_note`/`retime`, G-577, licence rows) applied; importer hand-merged.
Tests: carjack 20, city_life 17 (new: holds-the-wheel), boarding_safety 2, chennai_navigation 3, missions_layer 8, engine_sound
5, sound_* all pass. Pre-existing, not mine: test_audio_files.py bed.sea rms_db (file replaced in 0baa85bc, metrics stale);
test_i18n transit.json / works.sign.*; test_asset_licences Mixamo (known).

## Update 29 Nov 2026 (cloud session): work list item 3 (reversing) done
Done: `FollowCamera` chase view no longer swings 180° on its own (LOOK BACK hold still does); reversing it rises
(`REVERSE_RISE`) and aims 2 m behind, look-ahead faded. Driver looks back over the shoulder (`SeatPose.set_look_back`,
`Driving.look_back_amount`; cars left through the cabin, two-wheelers right). Reverse beeper for buses, ambulance, goods
carrier (`Synth.reverse_beep`, `vehicle.reverse_beep` stand-in, `Sound.set_reverse_beeper`). `RearMirror` on the HUD left
of the minimap: one rear pane, two side mirrors on buses; quality "mirror" 0 on Low, every 3/2 frames Medium/High.
Steering wheel already turned (manifest `steering` on every vehicle). Tests (all pass): controls_marina 20, collision_response 8,
human_figure 6, rear_mirror 3, sound_system 13, sound_library 5, gamepad 8, quality 8, missions_v2 7. Shots: marina_shots
`--shots=reverse` / `reverse_bus`. Left: no motion clip for the look-back (procedural bones; clip shortlist needs the owner).

## Update 29 Nov 2026 (cloud session): work list item 2 (trees on roads, bus passengers) done
Done: `road_plants_audit.gd` never compiled under `--script` (autoload `WorldOrigin` missing): split into a SceneTree
wrapper + `road_plants_audit_run.gd` (as `bridge_drive_probe`/`_run`). `BusJobPassengers.doors_closed` dropped boarders
still on the step when the doors shut (7 counted, 5 drawn): now they are placed in their seat at once.
Tests: audit city-wide 43,885 chunks: 0 of 2,012,588 plants in a carriageway with the net, 0 of 2,013,060 with --net=0 (no
source to fix); test_transit_jobs_game 1/161 pass (was 2 failed asserts). Shots: bus interior seated, street trees.
Left: some seated riders' heads read grey/flat in the rear shot (cast textures? not checked). Next: item 3 (reversing).

## Update 29 Nov 2026 (cloud session, Linux, Godot 4.7.2): work list item 1 (bridges), fork fixed
Done: root cause of the bus stall at the Anna Arch fork (1225,1174): the ramp 11881622480 has a 22-degree OSM kink just
past the fork; a 12 m bus in the inner lane cuts it and its side crosses the edge line by ~0.7 m, into a wall that began
full height at once. `deck_meshes.gd`: walls stand back up to 1.2 m on the inside of bends (`_bend_room`, a shoulder flush
with the deck collider), and wall runs that start/end where carriageways part rise over 8 m (`_nose_scales`); the owner's
`_ease_meets` typed. Tests: test_bridges_driving 6/6 (was 5/6); fork_heights 4, decks_driving 3, hero_landmarks 13,
city_meshes 7, infra 8, ground 4, road_detail 14, clear_ways 3, driving 16, all pass. Probe fork-drive at the fork: 8/8
(was 6/8). Sweep (`--mode=stream --deck-ids=<22 ids>`): 36/48 OK; every BAD is pre-existing, checked against the old wall
code (HEAD's file does not compile: the untyped `_ease_meets`; baseline = HEAD + those two type fixes): Koyambedu 151,
Morasali Maran 231, Basin Bridge 234, Royapettah 249 (known since round 1), Kodambakkam 244 dir -1 car+bus (fails the same
on the old code), Madhavaram 122 bus (order-dependent: stalls at d=1089, where ramp 8125895750 meets 291993440, on the old
code too when run alone; passes after the car). Not run: game run without --fixed-fps, Windows export (no Windows here).

## Update 29 Nov 2026, 20:41: work list item 1 (bridges), in progress
Done: reran `test_bridges_driving` alone; found FORK_ANNA_ARCH's climber/other ids were swapped by
the BAND 0.1 tightening (fixed, commit 442aa491) -- the fork is now found in the data (was: assert
failed before even driving). Confirmed with `bridge_drive_probe.gd --mode=fork-drive --verbose` at
(1225,1174): both bus runs there stall around d=75-136 m touching `Decks1` (near-horizontal contact
normals = a wall/parapet face, not a flat deck top); cars on the same lines cross fine.
Tests: test_bridges_driving now 5/6 (up from 5/6 with a different failure before -- the fork is
found, but the bus-up-the-ramp assertion still fails for a real reason, not a bad test id).
Left: root-cause the bus/Decks1 contact at the Anna Arch fork (likely DeckMeshes parapet placement
vs. the bus's wider lane offset in the overlap, G-741); then the queued probe chain --deck-ids,
real-game check without --fixed-fps, and the Windows export to D:/Madras247_TestBuild_bridges/.

## Update 29 Nov 2026, 20:09: Step 0 repo repair done (WARP_PROMPT_V2)
Done: killed orphaned Godot processes (pid 20304; 21008 already gone); `git reset --mixed feat/godot-chennai` then
`git checkout -- .` restored all ~8.5k missing/modified files repo-wide (godot-chennai, chennai-open-world,
.claude, hop-platform, hop-mobile-platform, suggestions); removed the `feat-check` worktree; updated root
`CLAUDE.md` and replaced `godot-chennai/WARP_PROMPT.md` with V2 (commit a7eef15e).
Tests: none run (repair only, no gameplay code touched yet).
Left: work list item 1 (bridges and ramp forks) onward, per `WARP_PROMPT.md`.

## Update 29 Nov 2026, 19:10: HANDOVER — read this first
The owner hit the usage limit and asked to stop every agent and commit everything. All work below is in the
commit "wip(godot-chennai): bridges round 2, signals, trees/bus seating (handover)". The track notes are copied
into `docs/handover-2026-11-29/` (the originals and logs stay in `D:/tmp-build/fragments/<track>/`).
Standing rule from the owner: **decide, don't ask** (decisions and queue: `docs/handover-2026-11-29/owner_decisions_2026-11-29.md`).

| Track | State | Next step |
|---|---|---|
| signals (G-770..773) | **Done, shipped**: `SignalHeads.model_id` = `kerb_sinowatcher` (`assets/vehicles/signals/`), box heads as fallback; `test_signal_heads` 5/71 pass. Coordinator raised unlit lens tint (0.05 -> 0.13 + sheen): not re-photographed | One real-game shot of a junction to confirm the lens tint; later: mast arm on wide roads, countdown box, pedestrian heads |
| bridges2 (G-760..) | **Stopped mid-verification** (`bridges2_handoff.md`): fork height rule (BAND 0.1, SNAP 0.6) in deck/ground meshes; Kathipara landmark spec + GLB regenerated; new `test_fork_heights` 4/4; `test_bridges_driving` 5/6 (EVR fork check being narrowed); sweep_on 38/48 before the BAND change; probe chains 3-5 not run | Run chain5 (census, sweep by `--deck-ids`, build cost), the game run without `--fixed-fps` (AI traffic on decks), `test_bridges_driving` alone (crashes beside other runs at 1.5 GB RAM), then export the exe to `D:/Madras247_TestBuild_bridges/` |
| roadclear (G-790..) | **Stopped before any test run** (`roadclear_handoff.md`): B code written (`src/app/transit_jobs/bus_job_passengers.gd`, BusBoarding walk_on/stand_at, asserts in `test_transit_jobs_game`); A audit tool `tests/tools/road_plants_audit.gd` written, not run | Run the audit city-wide (before numbers), fix tree sources, run `test_transit_jobs_game`, screenshots |
| queue | not started | reversing set (proposal 2026-11-28 item 4), people picks, wave 5 wiring (see decisions file) |

Unverified: nothing of bridges2/roadclear has a full test run; the full `./run_tests.sh` has not passed this round
(known: test_asset_licences Mixamo, test_clearway siding, test_game_vehicles parked 49.2 m).
`tools/audio/cache/` is now git-ignored (downloads, 18 MB, still on disk).

## Update 29 Nov 2026, 16:40: owner delegated all decisions
The owner: "Don't ask any approval from me. You take a decision." All open proposals were decided (recommended
options; story mode starts at 18) in `D:/tmp-build/fragments/coordinator/owner_decisions_2026-11-29.md`, which also
holds the build queue. Running: bridges2 (`fragments/bridges2/`, ramp/ground-road forks, AI on decks, fresh exe in
`D:/Madras247_TestBuild_bridges/`) and signals (`fragments/signals/`, Sketchfab traffic signals, wiring behind a
switch). Next: trees on roads + seated passengers in the bus-driving job; then the reversing set (proposal item 4).

## Update 29 Nov 2026, 01:30: READ ONLY THIS SECTION FIRST (the sections below are older history)

The owner is asleep and wants **as few tokens as possible**. Rules: at most 2 agents at once; no Monitor alerts or
progress polling; short reports; no Fable (it now needs usage credits); standard work on `godot-standard`, only hard
work on `godot-complex`, `godot-light` for test runs and docs (`docs/MODEL_SELECTION.md`). Filtered tests only until
the final run. Agents keep their notes current so a usage-limit stop loses nothing. Don't commit or push.
Checked at 01:27: 695 scripts compile, 0 broken; `test_road_works.gd` 12/0. No Godot runs or slot locks left.

All notes are under `D:/tmp-build/fragments/` (one folder per track, `handoff.md`). Owner decisions:
`coordinator/owner_decisions_2026-11-28.md`. Open items for the final round: `coordinator/followups_wave6.md`.
Agent rules text to reuse: the `RULES` block of the saved workflow scripts (shared tree, slot locks in
`D:/tmp-build`: `slot-game` + `godot-import.lock`, TMP on D:, one heavy process at a time, ~1 GB RAM free; a new
`class_name` file needs `--import` or every agent's `main.gd` stops compiling).

### Do in this order
1. **NEW from the owner (top priority): driving a car or bus on bridges does not work.** Reproduce in the real game
   first (several flyovers/bridges: ramp entry, deck, exit; car and bus; AI traffic too), find the root cause
   (deck/ramp meshes and colliders in `deck_meshes.gd`, road heights, and today's `clearway.gd` cuts and road-works,
   but don't assume), fix, add a driving test across bridges. `godot-complex`.
2. **Controller + theft rule** (`fragments/controller/`): code and tests are written, the agent stopped before its
   report. A Windows build was exported at 00:52: `D:/Madras247_TestBuild/madras247.exe` (not launched or checked).
   Run its tests, fix what fails, re-export after step 1. `godot-standard`.
3. **Trains/aircraft fix round** (cut off): `coordinator/wave4/transport_defects.md` (D1: scenery train inside a
   building; D2: coach doors vs painted doors). `godot-standard`.
4. **Home props** (build cut off partway, `fragments/home/`, `src/homes/real_home_props.gd`), then **street props**,
   each build, check, one fix. `godot-standard`.
5. **Vehicles + veshti man** (not started). `godot-complex` for vehicles.
6. **Final:** end-to-end tests, `TEST_TIMEOUT=3600 ./run_tests.sh`, merge fragments into the docs and licences, one
   review page with a recommended option per question.

### Flicker: STOP here (owner). Saved and measured (`fragments/obstructions/handoff.md`, sections 12-14)
Cab flicker cause found and fixed (coplanar faces on the EMU cab front, car shadows on the cab shell, camera
interpolation). Heat maps show no flipping left in cab, platforms or buildings; sleepers/ballast still strobe at speed.
The `emu_cab` model's own coplanar front is not fixed. Also fixed there: a shared-building-object race (possible cause
of a one-off `city_life.gd` crash, unproven). Obstruction work left (lower priority than steps 1-3): real-game bus
ride proof, NPC re-run and stuck vehicles in narrow lanes, city-wide tree/prop after-numbers, a bent-looking orange
building (`D:/tmp-build/transit/v8_bus_stop.png`), unrun scene tests, an independent check. Building counts after the
rule (section 10) were measured with the rule's own functions.

### State of the other tracks
Built, checked and fixed (per agent reports): controls, road works, trees/plants (bougainvillea model off: owner to
compare), animals (+55 MB pack, +74 MB video memory: shrink textures before the phone build), transit (fix done by a
resumed second agent, not re-checked; `test_transit_jobs_game` not rerun). Movement fix: no second check.
Not tested on a phone. FES1 stays out. Tea-stall conversation: proposal only, owner answers pending.

## Update 29 Nov 2026, 01:30: READ ONLY THIS SECTION FIRST (the sections below are older history)

The owner is asleep and wants **as few tokens as possible**. Rules: at most 2 agents at once; no Monitor alerts or
progress polling; short reports; no Fable (it now needs usage credits); standard work on `godot-standard`, only hard
work on `godot-complex`, `godot-light` for test runs and docs (`docs/MODEL_SELECTION.md`). Filtered tests only until
the final run. Agents keep their notes current so a usage-limit stop loses nothing. Don't commit or push.
Checked at 01:27: 695 scripts compile, 0 broken; `test_road_works.gd` 12/0. No Godot runs or slot locks left.

All notes are under `D:/tmp-build/fragments/` (one folder per track, `handoff.md`). Owner decisions:
`coordinator/owner_decisions_2026-11-28.md`. Open items for the final round: `coordinator/followups_wave6.md`.
Agent rules text to reuse: the `RULES` block of the saved workflow scripts (shared tree, slot locks in
`D:/tmp-build`: `slot-game` + `godot-import.lock`, TMP on D:, one heavy process at a time, ~1 GB RAM free; a new
`class_name` file needs `--import` or every agent's `main.gd` stops compiling).

### Do in this order
1. **NEW from the owner (top priority): driving a car or bus on bridges does not work.** Reproduce in the real game
   first (several flyovers/bridges: ramp entry, deck, exit; car and bus; AI traffic too), find the root cause
   (deck/ramp meshes and colliders in `deck_meshes.gd`, road heights, and today's `clearway.gd` cuts and road-works,
   but don't assume), fix, add a driving test across bridges. `godot-complex`.
2. **Controller + theft rule** (`fragments/controller/`): code and tests are written, the agent stopped before its
   report. A Windows build was exported at 00:52: `D:/Madras247_TestBuild/madras247.exe` (not launched or checked).
   Run its tests, fix what fails, re-export after step 1. `godot-standard`.
3. **Trains/aircraft fix round** (cut off): `coordinator/wave4/transport_defects.md` (D1: scenery train inside a
   building; D2: coach doors vs painted doors). `godot-standard`.
4. **Home props** (build cut off partway, `fragments/home/`, `src/homes/real_home_props.gd`), then **street props**,
   each build, check, one fix. `godot-standard`.
5. **Vehicles + veshti man** (not started). `godot-complex` for vehicles.
6. **Final:** end-to-end tests, `TEST_TIMEOUT=3600 ./run_tests.sh`, merge fragments into the docs and licences, one
   review page with a recommended option per question.

### Flicker: STOP here (owner). Saved and measured (`fragments/obstructions/handoff.md`, sections 12-14)
Cab flicker cause found and fixed (coplanar faces on the EMU cab front, car shadows on the cab shell, camera
interpolation). Heat maps show no flipping left in cab, platforms or buildings; sleepers/ballast still strobe at speed.
The `emu_cab` model's own coplanar front is not fixed. Also fixed there: a shared-building-object race (possible cause
of a one-off `city_life.gd` crash, unproven). Obstruction work left (lower priority than steps 1-3): real-game bus
ride proof, NPC re-run and stuck vehicles in narrow lanes, city-wide tree/prop after-numbers, a bent-looking orange
building (`D:/tmp-build/transit/v8_bus_stop.png`), unrun scene tests, an independent check. Building counts after the
rule (section 10) were measured with the rule's own functions.

### State of the other tracks
Built, checked and fixed (per agent reports): controls, road works, trees/plants (bougainvillea model off: owner to
compare), animals (+55 MB pack, +74 MB video memory: shrink textures before the phone build), transit (fix done by a
resumed second agent, not re-checked; `test_transit_jobs_game` not rerun). Movement fix: no second check.
Not tested on a phone. FES1 stays out. Tea-stall conversation: proposal only, owner answers pending.

## Update 28 Nov 2026, 16:00: read this section first (the older sections below still hold)

### Owner decisions on the six review pages
The owner answered "All are approved". Each either/or question took its first option. The full
list (V1–V8, S1–S5, T1–T5, G1–G4, H1–H4, P1–P3) is in
`D:/tmp-build/fragments/coordinator/owner_decisions_2026-11-28.md`. Log them as G-645..G-649 when the
fragments are merged. All PASS models may now enter the game.

FES1 (pongal pot set) is the exception and stays out: the artist (rbkavin) has to confirm the cane
shapes, or the owner has to say "accept the risk". It is committed under `assets/real/home/` in the
local commits (review-only, export-excluded, not pushed): decide before pushing whether it belongs in
the public history.

### Wave 4 (workflow run wf_98966e7b-fee, finished 28 Nov; the usage limit stopped 4 agents)
Every report is saved in `D:/tmp-build/fragments/coordinator/wave4/<track>_{report,defects,final}.md`.
The commits 0baa85bc..cfa6bcfc (made by another session) already contain all of this work.

| Track | G range | State |
|---|---|---|
| vehrework | G-650..G-656 | **Done** (built, checked, fixed). All 8 PASS: hand-made far versions for N1, M1, E1, H1; D1 rebuilt; I1/L1 atlases; A1 yellow plate. Fragment `fragments/vehrework/` |
| proprework | G-657..G-663 | **Done**. RDF1 sawhorse yellow-black (PASS), FRU1 banana at 1,500 (PASS, weak), PLT1 cards (PASS), TMP1 downloaded and built (PASS, weak), HOU1 80 m switch, loco 512 px budget, animal-builder port. Fragment `fragments/proprework/` |
| peoplesearch | G-664..G-669 | **Done**. Shortlist `suggestions/2026-11-28-godot-people-free-arm-shortlist.md` (needs a README row: `fragments/peoplesearch/readme_row.md`; it waits for the owner's picks). WRK1 downloaded and **FAILS** (Reallusion base content, copied real insignia) |
| movement | G-625..G-631 | **Built and checked; fix round NOT run** (usage limit). Defects: `wave4/movement_defects.md`. Builder report: `wave4/movement_report.md` |
| controls | G-605..G-614 | **Builder stopped mid-work, never checked.** Partial work is in the commits; notes in `fragments/controls/` |
| transit | G-615..G-624 | **Builder stopped mid-work, never checked.** Notes in `fragments/transit/` |
| works | G-635..G-644 | **Builder stopped mid-work, never checked.** Notes in `fragments/works/`. It should use the approved RDF1 barriers, including the repainted sawhorse (`fragments/proprework/S5_sawhorse_ready.txt`) |

Script with the full task texts, shared RULES and the RESUME clause:
`C:/Users/karthick/.claude/projects/d--python-Exercise/2ac61789-72a8-42b2-a05a-ac1e96169539/workflows/scripts/madras-wave4-wf_98966e7b-fee.js`.
A run cannot be resumed from another session. To continue, copy that script, keep only the TASKS
entries for controls, transit and works (each with its `resume` file list), and add a movement
fix-only step that passes `wave4/movement_report.md` and `wave4/movement_defects.md` to its
`fixPrompt`. Each track then goes build → independent check → one fix round, as before.

### Next, in order
1. **Finish wave 4**: the controls, transit and works builders plus checks and fixes, and the movement fix.
2. **Wave 5: wire the approved models into the game.** One track per area, each with an independent check, real-game screenshots (`tests/tools/play_shot.gd`) and frame time:
   - vehicles: `src/vehicles/vehicle_catalog.gd` and the manifests in `assets/vehicles/`. Use the 9 PASS models plus the reworked N1 (a shorter second bus), M1, E1, H1 and D1. Wheel positions follow the models; driving forces and controls stay unchanged. BUS1 is a parked bus only.
   - street: `src/game_engine/city/city_models.gd`, `detail_meshes.gd`. Use the 28 street assets, MultiMesh, and the S4 hide distances. Drop the PWR1 lamp. RDF1 goes to works.
   - transport: `src/game_engine/rail/train_models.gd` and `assets/aircraft/`. PAS1 coach, LOC1 as scenery (wheels don't turn), RLP1 track, PLN1, HEL1. BOT1 as a generic rowing boat.
   - green: `src/game_engine/trees/tree_atlas.gd` and `tree_batch.gd`. Palms, peepal, banana tree, plants, parasols, breakwater rocks and bougainvillea.
   - animals: the 22 real animals replace the placeholders in `src/app/places_layer/beach_animals.gd`. `assets/animals/real/*` is export-excluded today, so the export filter has to change.
   - home: HOU1, FUR1, APL1, WEA1, PLY1, TEA1, SNK1, TIF1 and TMP1 in homes, stalls and temples. Not FES1.
   - people: MAN1 locked-arms only as a far-away walker or stander (`src/player/people/people_pool.gd`). Its build is in `D:/tmp-build/people/build2/`.

   Each model that ships moves out of `assets/real/` into a shipped folder and gets a licence row (the batch `licences.md` fragments). Publish one review page with the in-game shots, and mark one **recommended** option on every question.
3. **Wave 6**: task 14 (end-to-end tests), the full `TEST_TIMEOUT=3600 ./run_tests.sh`, then merge every fragment into `assets/LICENSES.md`, `docs/handoff.md`, `docs/technical-decisions.md` and `suggestions/README.md`. Then the follow-ups listed below and the owner summary.

**Models (follow `docs/MODEL_SELECTION.md`; wave 4 did not, and its all-Opus agents hit the 5-hour
limit).** The coordinator stays on the strongest model. In workflow scripts, pass `agentType` for each
track:
- `godot-complex`: transit, works, the movement fix, vehicle wiring.
- `godot-standard`: controls, the street, transport, green, animals, home and people wiring, and the
  checkers of standard tracks.
- `godot-light`: the full test run, licence rows, doc merges.

Notes: another session is editing the city at the same time. At 16:00 it had 9 uncommitted files (`perf_wiring`, `trees`, `street_lights`, `traffic_vehicle_view`…): leave them alone. Before starting, delete stale slot locks in `D:/tmp-build` (older than 90 min). The machine is limited mainly by the single full-game slot (about 3 minutes per load), so keep scene-test runs batched.

Read first: `godot-chennai/AGENTS.md`, `godot-chennai/BUILD_PROPS_PROMPT.md` (the original brief),
`suggestions/2026-11-27-godot-madras-247-roadmap.md` (the full plan, tasks 0–14), and
`D:/tmp-build/fragments/` (every agent's handoff, decision and licence notes, not yet merged into the docs).

## Ground rules (unchanged)
- Work in `D:/python-Exercise`, branch `feat/godot-chennai`. Nothing is committed: commit only when the owner asks.
  Never discard others' uncommitted work. Don't touch `C:/Users/karthick/Desktop/*`; no `git worktree prune/repair`.
- C: is almost full: `export TMP=D:/tmp-build TEMP=D:/tmp-build TMPDIR=D:/tmp-build` before Blender, Godot or Python.
- Several agents at once: use the slot locks (mkdir dirs in `D:/tmp-build`: `slot-game` + `godot-import.lock` for
  run_tests/imports/exports/full-game runs; `slot-blender-1/2`; `slot-godot-1/2`). Delete stale ones (older than 90 min) first.
- Full test runs need `TEST_TIMEOUT=3600` on this PC. Baseline before tonight: 898 ok / 4 FAIL (asset_licences Mixamo,
  fusion draw calls, culture temple, asset_budget; the last is now fixed by G-602).
- New models live only in `assets/real/` (excluded from every export). Nothing replaces a game model until the owner
  approves that batch's review page.
- Owner decisions already taken: vehicles face -Z (game vehicle frame), other props glTF +Z; K1 never used; K2 not used
  (artist's extra terms) — the scripted `mpv_scripted` (K_ALT) replaces it; O1/O2/R3 not used; app name "Madras 24/7",
  package id unchanged; no conductor job; bus driving = steal a bus or an optional side mission; train driving = optional
  side mission; mission redesign decisions M1–M5 = the design doc's defaults.

## Done tonight
- Baseline checks: Godot 4.7.2 and Blender 5.3 run from D:. 52 of 54 picks downloaded and unpacked to
  `D:/chennai-asset-src/<id>/`. TMP1 and WRK1 not downloaded (Sketchfab rate limit and DNS drops):
  `python godot-chennai/tools/assets/fetch_picks.py D:/chennai-asset-cache --max-mb 500 --keep-free-gb 20 TMP1 WRK1`
  (token: the 32-hex key in the root `APIKEY`, as `SKETCHFAB_TOKEN`, never printed), then `tools/assets/unpack_picks.py`.
- Shared pipeline: `tools/assets/unpack_picks.py`, `check_picks.py`, `tools/blender/real/` (common.py, budgets.json,
  README.md, one build script per batch), `tests/tools/real_shot.gd`, `real_perf.gd`. Licence check:
  `D:/tmp-build/fragments/foundation/licence_check.md`.
- Batches 1–6 built, checked by an independent agent, fixed once; review pages (private) are listed in
  `D:/tmp-build/fragments/coordinator/baseline.md`. Results: vehicles 9/6, street 28/2, transport 4/3, green 12/1,
  home 8 pass + FES1 needs owner + TMP1 missing, people 0/3.
- Windows test build (batch 0): templates in `D:/godot-appdata` (export with `APPDATA=D:/godot-appdata`), preset
  "Windows Desktop", right-button mouse look and key hints added (test_desktop_input). Report in the wave-2 result.
- Rename to Madras 24/7, logo (default `a_gopuram_split`), launcher icons in both Android presets, cinematic loading
  screen (G-577). Fragment: `D:/tmp-build/fragments/brand/`.
- Missions redesign: design `suggestions/2026-11-27-godot-mission-redesign.md`; phases 0–2 built (graph, open strands,
  contacts, briefing card, phone, time windows, SKIP), G-590..G-596.
- Export data fix (G-600..G-602): `data/.gdignore` removed (exports shipped no `res://data` files, the APK included),
  `.gdignore` only on raw/landmarks/rail/boundary, test_export_data, test_asset_budget only checks shipped files.
  Checked: no blocking defects.

## Stopped by the usage limit (resume these first)
Wave 3 workflow script: `C:/Users/karthick/.claude/projects/d--python-Exercise/300bfb6e-b0e1-454d-b384-01e33a048a8e/workflows/scripts/madras-wave3-wf_eaed50a0-129.js`
(run `wf_eaed50a0-129`; same session only). In a new session, re-brief agents from the TASKS in that file. The four
builders stopped mid-work: inspect `git status` / `git diff` and `D:/tmp-build/fragments/<name>/` and continue, don't restart:
1. **controls** (G-605..G-614): desktop leftovers (pad B pauses; second Esc goes to title; window 1280x720 override;
   governor drops to Low after load; M/J keys) + the owner's button design leftovers (CAMERA views, minimap square +
   turn strip, pause as plates incl. PHONE, settings tabs with Controls tab and wheel/arrow steering, full map plates).
   Prototype: `suggestions/2026-11-27-godot-buttons-beach-prototype.html`.
2. **transit** (G-615..G-624): steal a bus (TAKE OVER, driver out, passengers flee, wanted up); bus route side mission
   (e.g. Central–Tambaram or the longest well-mapped route; stop in bay, doors when stopped, dwell, no skipped stops,
   timetable, pay/medal); train side mission on Beach–Tambaram with CabDrive.
3. **movement** (G-625..G-634): Movement Lab findings (walk 1.4 m/s, jog/sprint blend, CC0 Quaternius UAL clips for
   punches/hits/knockdown/jump/sit/phone/carry, pedestrians' measured clip speed); no Mixamo.
4. **works** (G-635..G-644): construction sites on real roads (original scripted props, AI routes around), and the
   planned road improvements found in the docs.

## Then
- Task 14: end-to-end tests of every activity through the real game (walk, every vehicle, bus ride/steal/route job,
  train ride/job, fares, goods, fights and police, swim, temple, home sleep, fast travel, map routes); fix or list.
- Full `TEST_TIMEOUT=3600 ./run_tests.sh` with the slot locks; compare with the baseline.
- Merge the fragments into `assets/LICENSES.md` (rows only for models that entered the repo), `docs/handoff.md`,
  `docs/technical-decisions.md`; add the README rows for the two suggestion files tonight.
- Follow-ups: port the mackerel and beach_pony fixes into `tools/blender/animals/build_real_animals.py`; loco texture
  budget conflict (budgets.json 1024 vs vehicles.md 512); game still renders Chennai Central near-black at night;
  `test_touch_scroll` pause-menu taps failed during parallel edits (re-check); WOM1 face visible on the people page.
- Final summary for the owner with all review links and what needs their decision.
