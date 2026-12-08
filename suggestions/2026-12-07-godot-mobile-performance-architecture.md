# Godot: why Madras 24/7 is not smooth on the phone yet, and the architecture plan to get there

Date: 2026-12-07. Status: Proposed. Scope: `godot-chennai/` (Madras 24/7) on Android phones, the owner's POCO M6 Pro 5G
(Snapdragon 4 Gen 2: 2x Cortex-A78 2.2 GHz + 6x A55, Adreno 613, 5.5 GB RAM), presets Low and Medium only. Desktop and
High stay exactly as on 6 Dec 2026 (AGENTS.md rule "Mobile optimizations never change desktop"; pinned by
`tests/unit/test_desktop_quality_frozen.gd`). Read-only review: no game code changed. One scratch measurement script
was added (`godot-chennai/tests/tools/hot_path_bench.gd`, headless, light slot).

The owner's question (7 Dec): "Unity and Unreal games run smoothly on phones; why not this one? Act as an architect,
research online widely and come up with a good solution."

## Summary

The phone is **CPU-bound on the main thread, in our own scripts**, not in the GPU and not in "Godot being slow".
A frame takes about 50 ms; 33-57 ms of it is GDScript, about **10 ms per 1/60 s physics step plus about 5 ms per
frame**, and with the 3D world switched off a frame still takes 54 ms (performance.md, "Phone frame rate, 7 Dec").
Because game time only moves by 1/60 s physics steps (G-2) and a 50 ms frame needs 3 of them, the per-step cost is
paid three times a frame, which makes the frame longer, which needs more steps: the classic fixed-step spiral.

Shipped Unity and Unreal phone games are smooth because they never pay that bill. They run game logic in compiled
code (IL2CPP, Burst, C++), they run physics at 30-50 Hz on phones (Unity's own advice is a 0.03-0.035 s step for a
30 fps phone game), and they **budget and throttle updates**: Unreal's Animation Budget Allocator caps skeletal
animation at about 1 ms of game thread and ticks far figures every 2nd to 10th frame; Assassin's Creed Unity's crowd
gives a far figure under 25 µs. Their worlds are baked at build time (HLOD, World Partition, PSO caches, lightmaps),
so the phone reads data rather than builds it. Our game does the opposite on all four counts: every person and
vehicle is updated in GDScript on every 1/60 s step, up to four times a frame, and the city's start is built from map
data on the phone while the player waits 139 s.

The plan below fixes the frame first (one decision and three changes this week, all scoped to Low/Medium), then the
load (data packed at build time), then the structural work (C++ for three hot kernels, an update scheduler, fewer
draw calls, build-time chunks). My estimate is that the decision plus the first two changes alone bring the start
spot from about 50 ms to about 30 ms a frame (30 fps) on Low. That is an estimate from a simple frame model and
desktop micro-benchmarks, **unverified on the phone**, and the first thing to do is measure the per-system split
(protocol below).

## Why Unity/Unreal phone games hit their budgets, and where this game differs

| What shipped phone games do | Source | What Madras 24/7 does today (evidence) |
|---|---|---|
| Budget ~65 % of the frame on mobile (about 22 ms at 30 fps) to leave thermal headroom | Unity, "Optimize your mobile game performance: profiling, memory and code architecture", 23 Jun 2021, https://unity.com/blog/games/optimize-your-mobile-game-performance-tips-on-profiling-memory-and-code-architecture-from | No per-system budget; the frame is 150 % of the 33.3 ms budget |
| Physics step matched to the frame on mobile: 0.03 s, or 0.035 s for 30 fps; warns that a 40 ms frame with a 20 ms step forces 2 steps next frame | Unity, physics/UI/audio tips, 13 Jul 2021, https://unity.com/blog/games/optimize-your-mobile-game-performance-get-expert-tips-on-physics-ui-and-audio-settings ; https://unity.com/how-to/enhanced-physics-performance-smooth-gameplay (undated) | 60 Hz on every preset (`project.godot` default), Low caps the frame at 30 fps (`quality_settings.gd:72`), so at least 2 steps per drawn frame, 3-4 at 50 ms; physics interpolation already on (`project.godot:59`) |
| Logic in compiled code; data-oriented loops where counts are high (Burst/ECS) | Unity Burst manual 1.8, https://docs.unity3d.com/Packages/com.unity.burst@1.8/manual/ ; Godot FAQ (4.7): "C++, using GDExtension, will almost always be faster", https://docs.godotengine.org/en/stable/about/faq.html | All gameplay, AI, figure posing and the tyre model are GDScript (`src/**`), 0 GDExtension |
| Animation throttled by significance: 1 ms budget, far meshes tick every Nth frame, interpolated | Unreal Animation Budget Allocator (UE 5.x docs), https://dev.epicgames.com/documentation/unreal-engine/animation-budget-allocator-in-unreal-engine ; URO, https://docs.unrealengine.com/4.27/AnimatingObjects/SkeletalMeshAnimation/Optimization | Each drawn figure runs `AnimationPlayer.advance` plus a GDScript gait swing on **every physics step** (`person_view.gd:169-227`, called from `city_life.gd:795,835,877`); only figures beyond 30 m skip to every 3rd call (`person_view.gd:22,36`) |
| Update rate scaled by distance/significance for AI and crowds (AC Unity: far tier <25 µs, near tier at most 40 agents) | Unreal Significance Manager, https://dev.epicgames.com/documentation/en-us/unreal-engine/significance-manager-in-unreal-engine ; AC Unity GDC 2015 write-up, 7 Mar 2015, https://game.watch.impress.co.jp/docs/news/20150307_691715.html | The AI step already runs on its own thread at 30 Hz (`city_life.gd:41,141,299`, good); but every view, every layer (places, homes, missions, culture, transit, rail, police, sounds, HUD) runs in `_physics_process` at 60 Hz: 31 scripts (`grep "func _physics_process" src`), 63 with `_process` |
| World baked at build: HLOD, World Partition, merged meshes; phones read data | Unreal World Partition HLOD, https://dev.epicgames.com/documentation/en-us/unreal-engine/world-partition---hierarchical-level-of-detail-in-unreal-engine | Start tile's road layout (13.6 s), the first 40 m ring (26.6 s, a 700 MB transient) and the traffic (15 s) are computed on the phone at load (`city_world.gd:83-107`, G-1154, G-1155) |
| Draw calls per view: Unreal says <= 700 for any single view, < 500 on lower-end; < 500k triangles | Unreal "Performance guidelines for mobile devices" (UE 5.9), https://dev.epicgames.com/documentation/unreal-engine/performance-guidelines-for-mobile-devices-in-unreal-engine | 126 draws / 293k triangles at the start (fine), but 947 draws / 1.4M primitives at junctions (over) |
| Pipeline (PSO) caches precompiled so first use does not hitch | Unreal PSO precaching (5.3+), https://dev.epicgames.com/documentation/en-us/unreal-engine/pso-precaching-for-unreal-engine | Godot 4.4+ ubershaders and pipeline precompilation (PR #90400) and the 4.5 shader baker exist for Vulkan Mobile; we use neither the baker nor Vulkan on the phone today (BootGuard fell back to GL, G-1153) |
| Tile-friendly rendering on Adreno: low resolution, few full-screen passes, mediump, ASTC | Qualcomm "Mobile best practices" (doc 80-78185-2, undated), https://docs.qualcomm.com/bundle/publicresource/80-78185-2/topics/mobile_best_practices.md | Already done on Low: 65 % scale, MSAA off, per-vertex lighting, no lens pass (G-342, G-966-971); GPU is not the limit today |

What this means: there is no engine switch that makes this game smooth. Godot's own docs say the same things Unity
and Unreal do ("every node has a cost"; process only part of the objects each frame; use servers or C++ for
thousands of objects; consider baked lighting on mobile; Godot CPU optimization page,
https://docs.godotengine.org/en/stable/tutorials/performance/cpu_optimization.html , and Juan Linietsky, "Why isn't
Godot an ECS-based game engine?", 26 Feb 2021, https://godotengine.org/article/why-isnt-godot-ecs-based-game-engine/).
The work is ours: update less, update in compiled code where it is hot, and bake at build time.

## Evidence read in our code (file:line, 7 Dec working tree)

- `project.godot:57-59,63-64`: `max_physics_steps_per_frame=5`, Jolt, `physics_interpolation=true`, renderer
  `mobile`, ETC2/ASTC on. `quality_settings.gd:72`: Low `max_fps 30, physics_steps 4, workers 1`;
  `quality_settings.gd:88` Medium `60, 4, 2`; `:104` High `vsync, 5, 3`.
- `city_life.gd:491-575`: `_physics_process` runs every step: waits for or posts the AI step, then `_sync` (`:760`)
  places every vehicle view and every drawn figure, advances its animation and builds a `sounds` list with **one
  Dictionary per vehicle per step** (`:796`). Per AI step (every 2nd physics step) `_vehicle_boxes` (`:634`),
  `_obstacles` (`:657`) and `_siren` (`:732`) each scan `get_nodes_in_group(Vehicle.GROUP)`; `_obstacles` and
  `_snapshot` (`:578-606`) allocate packed arrays every time; ~15 `stats[...]` Dictionary writes per step
  (`:562-574`).
- `person_view.gd:125`: AnimationPlayer in manual mode (good: we control the rate). `:169-195` `advance()`:
  `player.advance()` then `_after_clip()` (`:198-227`) which runs `GaitSwing.apply` / `apply_styled` / `stoop`
  (bone rotations in GDScript) for every walking figure every call.
- `traffic_vehicle_view.gd:375-405`: `set_pose` per step, `global_transform` set (`:399`), wheel spin within
  `WHEELS_NEAR`.
- `follow_camera.gd` `_physics_process` -> `update()` (`:452`) per step; `vehicle_sounds.gd`, `player_sounds.gd`,
  `driving_controls.gd`, `steer_zone.gd`, `transit_layer.gd`, `transit_jobs_layer.gd` likewise per step.
- `raycast_vehicle.gd:34,374`: tyre side grip removes a fixed share **per step** (`SIDE_CONTACT_DAMPING 0.2`), the
  reason G-1264 gave for not running 30 Hz; `:354-361` allocates four arrays per wheel solve per step.
- No `OccluderInstance3D`, no `LightmapGI`, no direct `RenderingServer`/`PhysicsServer3D` use; 43 `MultiMesh` uses;
  16 `.gdshader`, 58 `StandardMaterial3D.new()`, 19 `ShaderMaterial.new()` in code.
- `.github/workflows/godot-chennai.yml:154-165`: APKs are exported with `--headless` (matters for the shader
  baker, item X2).

## Measured here (desktop, headless, light slot): what the hot operations cost

`tests/tools/hot_path_bench.gd`, Godot 4.7.2, i5-10500H, other agents running beside it (±20 %). Phone figure =
desktop × 3, the ratio of the phone's measured ~10 ms script time per step to the same game's 2.0-3.3 ms per step
headless on desktop at Low (performance.md, "Before and after", T. Nagar/Mylapore): a rough calibration, not a
measurement.

| Operation (14 figures of 4 adult cast members, 300 rounds) | Desktop µs per op | Phone estimate | What it means per step on Low |
|---|---|---|---|
| `PersonView.advance` of a near walker in view (clip + GDScript gait swing) | 80.3 | ~240 µs | 14 drawn figures = ~3.4 ms **per physics step**, paid 2-3 times a frame |
| the same with the gait swing off (AnimationPlayer alone) | 54.1 | ~160 µs | the GDScript swing is a third of a figure's cost |
| `advance` of an unseen or far figure (pose held) | 1.7 | ~5 µs | holding is almost free: skipping evaluations is the lever |
| setting a figure's `global_transform` | 1.3 | ~4 µs | small |
| one Dictionary per vehicle (the sync's sound list) vs a packed write | 2.8 vs 0.3 | ~8 vs ~1 µs | 18 vehicles: ~0.15 ms a step saved: small |
| `get_nodes_in_group` with 60 nodes | 2.8 | ~8 µs | three scans per AI step: negligible |
| 10k-iteration Vector2 loop, typed vs on Variants | 206 vs 363 ms per 1k loops (0.21 vs 0.36 µs an iteration) | — | our code is already typed (1.76x faster than Variant code here); the next step up is C++ |

Headless means no skinning on the GPU side and no render thread, so the figure cost here is the animation and pose
work only. The result that matters: **animated figures are the biggest single item found, about a third of the
measured 10 ms per step** (estimate), and the per-vehicle/group-scan clean-ups (N3) are small.

## The architecture plan (ranked inside each horizon)

Gains are for the POCO M6 Pro on Low at the start spot unless said otherwise. "Model" means the frame model:
frame = per-frame work + steps × per-step work + engine/render work, with steps = frame / step length for real-time
speed; with today's numbers (5 ms + 10 ms/step + about 15 ms engine and render, which reproduces the measured 50 ms)
a change in per-step work is multiplied by the number of steps. All gains are **unverified estimates** until the
phone measures them with the marks named.

### Now (this week, quick wins, all Low/Medium-only)

**N1. Draw-rate work once per drawn frame, not once per physics step.**
- What: on Low/Medium, move everything that only changes the picture or the sound from `_physics_process` to
  `_process` (or to one `post-physics` call per frame): `CityLife._sync`'s view placement, figure `advance`, wheel
  spin and the sounds list; `StreetReactions`/`Fighters`/`Carjacking`/`RespawnFlow` figure advance; `FollowCamera`;
  `VehicleSounds`, `PlayerSounds`; HUD/touch polling (`DrivingControls`, `SteerZone`, transit strips). Collision
  boxes of traffic views stay in the physics step (they must, and they are cheap). Views moved in `_process` set
  `physics_interpolation_mode = OFF` (they already extrapolate by `_since`, `city_life.gd:780`).
- Why: Godot interpolates bodies between steps (on since 4.4/4.5, https://docs.godotengine.org/en/stable/tutorials/physics/interpolation/using_physics_interpolation.html );
  Unity's guide moves non-physics work out of FixedUpdate for the same reason (sources above). At a 30 fps cap and
  60 Hz physics the visual half of the step is paid twice per drawn frame; at today's 50 ms frames three times.
- Gain: if half of the 10 ms per step is visual (unverified; the `cpu:*` probe pass will say), the model gives
  50 -> about 36 ms. Smaller once D1 (30 Hz) is taken, because then step rate = frame rate.
- Risk: medium. Visual lag of up to one frame against bodies (hidden by interpolation); tests that read figure poses
  right after a step need `await process_frame`. Effort: 2-3 days. Owner: `app/city_life`, `player/people`,
  `player/follow_camera`, `audio`, `ui` (perf agent coordinates). Scoping: a preset key (e.g. `"visual_rate":
  &"frame"` on Low/Medium, `&"step"` on High); High keeps today's behaviour and `test_desktop_quality_frozen` pins it.
- Measure: `[perf]` "scripts ms/frame" and "physics step" worst at the start and Mambalam; PerfProbe `steps2` vs
  `steps4` (the slope is the per-step cost: it must fall) and `cpu:*`.

**N2. A figure animation budget (our Animation Budget Allocator).**
- What: one budget per frame for figure animation on Low/Medium (start at 1.5 ms of phone time): figures sorted by
  distance and screen size; within 12 m every frame, 12-25 m every 2nd, 25-45 m every 4th (today: every call within
  30 m, every 3rd beyond), staggered by key so the cost is flat; `GaitSwing`/`stoop` only within 15 m; seated drivers
  posed once and held (`seat.apply` is already cached, `person_view.gd:206-217`; skip `player.advance` for them
  beyond 10 m); downed bodies already frozen (G-1011).
- Why: Unreal's allocator (1 ms default, ticks every 1-10 frames by significance, interpolates skipped frames) and
  URO; AC Unity's crowd tiers; Godot's 3D page: "lower the animation rate for distant or occluded meshes"
  (https://docs.godotengine.org/en/stable/tutorials/performance/optimizing_3d_performance.html ).
- Gain: from the bench, 14 near walkers cost about 3.4 ms of phone time per evaluation round; evaluating half of
  them every other frame and dropping the swing beyond 15 m takes that to about 1.5 ms, i.e. -2 ms per frame after N1
  (-4 to -6 ms per frame before N1, where it is paid per step). Unverified on the phone. Risk: low (visual only; feet sliding at 2nd-frame rate within 25 m needs a look). Effort: 1-2 days.
  Owner: `player/people` (`PersonView`, `PeoplePool`), `app/city_life`. Scoping: budget and distances in the preset
  table; High = today's values. Measure: `cpu:CityLife` in the probe, `CityLife.sync_parts()` (walkers / crowd parts).

**N3. No allocations and no scene scans in the per-step loop.**
- What: one `Vehicle` registry (array kept by `Vehicle._enter_tree/_exit_tree`) instead of three
  `get_nodes_in_group` scans per AI step (`city_life.gd:634,657,732`) and the ones in `cheats_wiring`, `driving`,
  `street_reactions`, `missions_layer`; the `sounds` list as preallocated packed arrays, not one Dictionary per
  vehicle per step (`:796`); `stats` as typed members, not Dictionary writes (`:562-574`); `RaycastVehicle`'s four
  per-step arrays (`raycast_vehicle.gd:354-361`) and `_obstacles`/`_snapshot` arrays kept and reused.
- Why: Godot's CPU page and the 15 Sep 2026 rendering CPU article (reusing instead of re-allocating per frame: 35 ->
  13 ms in their example, https://godotengine.org/article/rendering-cpu-optimizations/ ); Unity's "no GC allocations
  per frame".
- Gain: small, measured: about 0.15-0.5 ms per step on the phone (the Dictionary list and the arrays; the group scans
  are only about 8 µs each). Worth doing because it is cheap and removes allocator churn, not because it moves the
  frame. Risk: low. Effort: 1 day. Owner: `app/city_life`, `physics`, `vehicles`. Scoping: identical results,
  so it may apply everywhere (no visible change); verify desktop is unchanged by the tests. Measure: probe `cpu:*`.

**N4. The start's data packed at build time (load = read).**
- What: compute the spawn, the start tile's road layout and the building pack's index in `tools/` at build time and
  ship them packed (the "not done" list of G-1154). Then do the same for the title spots.
- Why: World Partition/HLOD bake at build; AGENTS.md allows build-time precomputation that gives identical results
  on both desktop and phone.
- Gain: step 3 loses most of the 13.6 s road layout (reading a packed tile should take well under 1 s) and part of
  the building pack time: about -12 s of tap-to-title (unverified). Risk: low-medium (a data format and a check that
  the packed tile equals the computed one). Effort: 2-4 days. Owner: `game_world`, `tools/geo` (loading agent).
  Measure: `[boot] step 3/5 done`, `[boot] city setup: spawn`.

**N5. First ring as ground, roads and box buildings only; traffic starts small and grows.**
- What: (a) on phones the 40 m first ring builds only G-1155's L0 (ground, road surface with final materials, one
  extruded box per footprint); L1/L2 and colliders beyond the player's cell come behind the title. (b) Find the
  700 MB static-memory transient with `--trace-chunks` and stop it (likely a whole tile's detail built at once).
  (c) Traffic and people start with a handful (4 vehicles, 6 walkers) and grow to the preset cap over the first
  minute instead of 15 s of spawning at load.
- Why: Unreal HLOD/World Partition stream proxies first; Android memory guidance: games are killed by the LMK when
  their footprint is large, many players are on 4-6 GB phones (https://developer.android.com/games/optimize/memory-overview ).
- Gain: first ring 26.6 s -> a few seconds and the transient peak -500 MB or more; traffic 15 s -> about 2 s; with N4,
  tap-to-title from 75 s towards 30-40 s (unverified). Risk: medium (pop-in; G-1155's never-blank test is the guard).
  Effort: 3-5 days. Owner: `game_world/city` (`chunk_streamer.gd`, `chunk_builder.gd`), `app/city_life` (loading
  agent). Scoping: phones only (`OS.has_feature("mobile")`), desktop keeps the full ring. Measure: `[boot]` step 3
  sub-marks, peak static memory in the boot log, `dumpsys meminfo` PSS.

### Next (2-4 weeks)

**X1. The deadlock fixed in the engine, then more loads in parallel.**
- What: the Forward Mobile deadlock (G-1153) is a known engine bug, fixed by PR #123312 "Reduce Forward Mobile
  singleton mutex scope to prevent shader compilation deadlock" (merged 8 Oct 2026 for 4.8, label `cherrypick:4.7`,
  not in any released 4.7.x yet; https://github.com/godotengine/godot/pull/123312 , fetched 7 Dec). Build our Android
  export template from 4.7.2 + that commit (or take 4.7.3 when it ships), then raise `ThreadedLoads`' cap from 2 to
  pool size - 2 on phones.
- Gain: lets Vulkan run on the phone without the BootGuard fallback (needed for D2) and shortens model loading
  (unverified, a few seconds). Risk: medium (a custom template in CI; or wait for upstream). Effort: 1-2 days.
  Owner: build/CI + `game_engine/threaded_loads.gd`. Measure: `[boot]` steps 3-4 on Vulkan, 10 cold starts without a
  hang.

**X2. Shader baker and pipeline cache for Vulkan Mobile.**
- What: enable the 4.5 shader baker in the Android (Vulkan) preset; keep `rendering_device/pipeline_cache/enable`
  (default on); keep `ShaderWarmup` for GL (`src/app/perf/shader_warmup.gd`).
- Why: https://docs.godotengine.org/en/stable/tutorials/performance/pipeline_compilations.html and PR #102552 (merged
  28 May 2025): baked shaders cut first-start compile time, larger gains on few-thread CPUs; ubershaders (PR #90400,
  4.4) already hide most in-play compiles on Forward+/Mobile, not on Compatibility.
- Gain: first boot on Vulkan, step 4/5 warm-up seconds (unverified). Risk: the baker does not run with `--headless`
  export, and our CI exports headless (`godot-chennai.yml:154`): needs a non-headless export runner; a few MB of APK.
  Effort: 1 day + CI. Owner: `export_presets.cfg`, CI. Measure: `Performance.PIPELINE_COMPILATIONS_*` during play
  (ShaderWarmup's count) and `[boot]` step times on a cold install.

**X3. One update scheduler (our Significance Manager) for the layers.**
- What: a `UpdateBudget` service the layers register with: each gets a rate from its distance/relevance (places,
  homes, missions, culture, transit, beach animals: 2-10 Hz when nothing near; rail: full rate only near the player)
  and a share of a per-frame budget; replaces 31 independent `_physics_process` callbacks with one loop that calls
  the due ones, round-robin.
- Why: Unreal Significance Manager, Unity's "time-slice heavy work every N frames", Godot's "process only part of the
  objects each frame" (Linietsky 2021, above).
- Gain: 1-3 ms a frame on the phone (unverified; depends on the `cpu:*` split). Risk: medium (order dependencies
  between layers). Effort: 1 week. Owner: `app` (composition root). Scoping: rates in the preset table; High = every
  step. Measure: probe `cpu:*` per node before/after.

**X4. Fewer draw calls where they explode (junctions), instanced traffic and baked-pose crowds.**
- What: at junctions the view reaches 947 draws / 1.4M primitives. (a) One city material set (atlas) so a chunk's
  layers merge further; (b) per-chunk `MultiMesh` for repeated street objects with `visible_instance_count`;
  (c) Low visibility ranges for kit pieces at junctions; (d) traffic bodies beyond 28 m as one MultiMesh per kind and
  walkers beyond the animate reach as baked-pose instances (performance.md item 2 of 25 Nov, not built).
- Why: Godot: automatic instancing exists only in Forward+, not Mobile or Compatibility, and Compatibility has "low
  base cost but high scaling cost" (https://docs.godotengine.org/en/stable/tutorials/rendering/renderers.html ;
  https://docs.godotengine.org/en/stable/tutorials/performance/optimizing_3d_performance.html ); a MultiMesh is culled
  as a whole, so one per area (https://docs.godotengine.org/en/stable/tutorials/performance/using_multimesh.html );
  Unreal: <500 draws on lower-end phones.
- Gain: render-thread CPU at junctions (each draw costs driver and submission time; the junction frame is the one that
  will drop under 24 fps once the scripts are fixed): unverified, a few ms; GPU shadow and vertex work -50 % at
  junctions. Risk: medium (material merge touches the look: screenshots before/after). Effort: 1-2 weeks. Owner:
  `game_engine/city` (`city_materials.gd`, chunk builder), `vehicles/traffic`. Scoping: Low/Medium ranges; merges that
  give identical pictures may apply everywhere. Measure: probe draws/primitives at the junction spot, `RenderBudget`.

### Later (1-3 months)

**L1. Build-time chunks (world-partition style) and a far-city HLOD.**
- What: chunk meshes (ground, roads, walls, roofs, decks) and their collision shapes built by the tools at build time
  and shipped packed per chunk (and a merged low-poly district layer for distance and, later, flight: MIGRATION_PROMPT
  §11); the phone reads and uploads instead of building. Start with the dense core.
- Why: World Partition + HLOD (Unreal, above); Godot's visibility-range HLOD pattern (one merged mesh far, details
  near, https://docs.godotengine.org/en/stable/tutorials/3d/visibility_ranges.html ).
- Gain: streaming CPU while driving (the chunk build slices), the first ring and the 700 MB transient go away; APK
  grows (must be measured against the 400 MB gate; today 279-293 MB). Risk: high (data volume, a second build path
  to keep equal). Effort: 3-6 weeks. Owner: `tools/geo`, `game_world`, `game_engine/city`.

**L2. Baked light and shadow for the city; real-time sun shadow only for movers.**
- What: bake ambient occlusion and the sun's darkening at wall feet into chunk vertex colours at build time (or with
  L1); on Low drop the sun shadow map entirely and draw a blob/decal shadow under the player, vehicles and people.
  LightmapGI itself does not fit a procedurally built, streamed 117 km² city (texel 0.2-0.5 m, up to 8 lightmaps at
  once: https://docs.godotengine.org/en/stable/tutorials/3d/global_illumination/using_lightmap_gi.html ).
- Gain: GPU (the shadow item was 18 % of Low's GPU time on 25 Nov) and a shadow pass's draw submission. Risk: look
  (owner review). Effort: 1-2 weeks. Owner: `game_engine/environment`, chunk builder.

### Decide (owner or coordinator)

**D1. Physics at 30 Hz on Low (and Medium on phones), with interpolation. Recommended: yes, this week.**
- What: `physics_ticks_per_second = 30` on Low/Medium phones; make the tyre model step-length independent first
  (`SIDE_CONTACT_DAMPING` as `1 - pow(1 - 0.2, dt * 60)`, `raycast_vehicle.gd:374`) and, if the feel test still
  differs, sub-step the driven vehicle's tyre solve twice inside one step; AI already steps at 30 Hz; interpolation is
  already on.
- Why: Unity's mobile advice (0.03-0.035 s step for 30 fps games, sources above); Godot 4.4 added 3D interpolation so
  lower tick rates stay smooth (https://godotengine.org/releases/4.4/ ). Counter-source: Godot's CPU page recommends
  60 Hz for real-time player movement; that is why the tyre fix and a feel test on the phone come first.
- Gain: the largest single item. Model: per-step work is paid about 1.5 times per 50 ms frame instead of 3: 50 -> about
  29 ms at the start spot (30 fps at the cap). Unverified; PerfProbe `steps<n>` already measures the slope.
- Risk: medium (grip and drift feel, tunnelling of fast bodies at 33 ms: Jolt CCD on the driven vehicle; tests that
  count physics frames must use game seconds). Effort: 2-3 days including the feel test. Owner: `physics`,
  `game_engine/quality`. Scoping: preset key; High stays 60 Hz (pinned).

**D2. Renderer on the Adreno 613: GL Compatibility or Vulkan Mobile. Recommended: measure both on the same build after
X1, then pick per GPU.**
- Godot says Compatibility is the fastest on low-end and old mobile but scales worse with draw calls; Mobile has
  ubershaders, the pipeline cache, F16 (4.5) and the shader baker
  (https://docs.godotengine.org/en/stable/tutorials/rendering/renderers.html ). Our phone is CPU-bound, so the
  renderer with less render-thread CPU at 126 and at 947 draws wins. Known issues: the 4.7 deadlock (X1); an open
  Vulkan Mobile regression on this exact chip in 4.8 dev builds (black triangle flicker, issue #123808, opened 24 Sep
  2026, bisected to a frame-pacing change; not on 4.7.2) and a fixed Adreno 610/618/619 Vulkan crash (#112160, fixed
  in 4.6). Keep BootGuard's GL fallback either way.

**D3. GDExtension (C++) for three hot kernels. Recommended: yes, after N1-N3 and D1 have been measured.**
- Kernels: figure posing (`PoseRig`, `GaitSwing`, `SoleSet`), the tyre solve (`RaycastVehicle._integrate_forces`) and
  the AI step (`AgentSystem`, 2,184 lines, on its own thread but competing for the two fast cores). Godot FAQ: C++ via
  GDExtension "will almost always be faster"; typed GDScript already gave 25-150 % over untyped (George Marques,
  22 Oct 2020, https://godotengine.org/article/gdscript-progress-report-typed-instructions/ ); no official 4.x
  GDScript-vs-C++ number exists, so the speed-up for our code is unknown until one kernel is ported and measured
  (our bench: the code is already typed, which is 1.76x faster than the same loop on Variants; a C++ port of the
  figure pose work is the obvious first candidate since the swing alone is ~26 µs a figure on desktop). Cost: a C++ toolchain and Android arm64 builds in CI, tests must run against both paths. C# is not
  recommended (Android export of C# is the less mature path and it marshals every engine call).

**D4. Engine version. Recommended: stay on 4.7.2 with the one cherry-picked fix (X1); revisit 4.8 when #123808 is
fixed.** 4.8 RC2 is out (4 Dec 2026) and has the fix, but also the Adreno 613 regression above.

**D5. Occlusion culling in the dense core. Recommended: not now.** Godot's occlusion culling is a CPU raster (Embree)
that pays most on the Mobile renderer (no depth prepass on Adreno by default,
`rendering/driver/depth_prepass/disable_for_vendors`); it trades GPU time for CPU time
(https://docs.godotengine.org/en/stable/tutorials/3d/occlusion_culling.html ). Our phone is CPU-bound, so it would
make the frame slower until N1-D1 are done. Revisit when the probe shows the GPU as the limit at junctions.

## What to measure first (protocol)

1. **One build, one place, one hour, renderer named.** Start spot at 13:00 and Mambalam at 18:30, Low, PerfProbe
   (G-1260) with the clock frozen and vsync/cap off; write down GL or Vulkan (reset `files/renderer.cfg` for Vulkan),
   plugged in or not, and the phone's temperature.
2. **Per-step vs per-frame split (the number every Now item depends on).** Probe variants `steps2`, `steps3`,
   `steps4`: script ms = a + b × steps; b is the per-step cost (today about 10 ms), a the per-frame cost (about 5 ms).
   Each Now item must lower b (N1, N2, N3, D1) or a.
3. **Per system.** Probe `cpu:*` (per node, pending): rank CityLife (and inside it `sync_parts()`: vehicles, walkers,
   crowd, rest), Driving/DrivingWiring, CombatWiring and police, Railway, the layers, the sounds, the HUD.
4. **Render alone.** Probe with `paused=1` (scripts stopped), then `no3d`: GPU ms (Vulkan only), draws and primitives
   in view and in the shadow pass, at the start and at the 947-draw junction.
5. **Loading.** `[boot]` lines of a cold start and a warm start: step 3 sub-marks (spawn, pack, first ring, traffic),
   steps 4-5, tap-to-title and title-to-playable; `--trace-chunks` for the static-memory transient.
6. **Memory.** `adb shell dumpsys meminfo com.chennaiopenworld.godot` (PSS, RSS, swap) after 5 min of driving; the
   boot log's static memory peak.
7. **Ten minutes of driving** at the same settings for thermal drift (the log's drift line and the benchmark's
   thermal headroom).
Report before/after for every change with these marks; desktop numbers do not count for the gates.

## Budgets per frame, by preset

The release gates (AGENTS.md, 7 Dec) are for Low on the POCO M6 Pro. Medium's column is for Adreno 640+/Mali-G68+
phones that auto-detect picks Medium for (60 fps cap); High/desktop is not gated and stays as it is. Main-thread
budgets keep about a third of the frame free for thermal headroom and spikes (Unity's 65 % rule).

| Item | Low (gate: >= 30 fps, never < 24) | Medium (phones, 60 fps cap) | High / desktop |
|---|---|---|---|
| Frame | 33.3 ms | 16.7 ms (30 fps acceptable on weaker Medium phones) | unchanged |
| Main thread total (scripts + physics + engine) | <= 22 ms | <= 11 ms | unchanged |
| Physics steps per drawn frame | 1 (30 Hz, D1) | 1-2 | 60 Hz as today |
| Scripts per step (all `_physics_process`) | <= 8 ms | <= 4 ms | — |
| of which CityLife sync + figures | <= 3 ms | <= 1.5 ms | — |
| of which driving, vehicles, tyres | <= 1.5 ms | <= 0.8 ms | — |
| of which combat, police, rail, layers, sounds, HUD | <= 3 ms together | <= 1.5 ms | — |
| Scripts per frame (`_process`) | <= 3 ms | <= 2 ms | — |
| Jolt physics engine | <= 2 ms | <= 1.5 ms | — |
| Streaming work on the main thread | <= 2 ms, any single step <= 4 ms | <= 2 ms | — |
| Animation evaluation (N2) | <= 1.5 ms | <= 1 ms | — |
| GPU time | <= 25 ms | <= 14 ms | — |
| Draw calls in view (start / worst junction) | <= 250 / <= 400 | <= 300 / <= 500 | — |
| Triangles in view + shadow pass | <= 300k + 60k | <= 450k + 100k | — |
| Skinned figures drawn | <= 14 + drivers within reach | <= 30 | — |
| Texture memory (VRAM) | <= 250 MB | <= 350 MB | — |
| Game memory (PSS/RSS) | <= 1.2 GB, no swap growth | <= 1.6 GB | — |
| Tap to title / title to playable | <= 15 s / <= 15 s (gate: playable <= 30 s) | same | — |
| APK | < 400 MB (today 279-293 MB) | same | — |

## Sent to the agents (7 Dec)

The top five Now items, as scoped tasks:
- Performance agent: N1 (draw-rate work per drawn frame), N2 (figure animation budget), and D1's preparation (tyre
  model step-length independent, 30 Hz behind a Low/Medium preset key, off until decided, measured with the probe
  `steps<n>` slope); N3 folded into N1 as "while there"; protocol steps 2-3 first.
- Loading agent: N4 (packed start data) and N5 (L0 first ring, the 700 MB transient, traffic that starts small).
  **Not taken (7 Dec):** that agent had already sent its final report and declined. N4 and N5 still need an owner (a
  fresh agent). Its baseline for them (Vulkan, POCO, 12:42): "city setup: spawn" 13.6 s; first ring 26.6 s with
  static memory 636 -> 1352 -> 930 MB; traffic and people 15 s; step 3/5 done at 73.7 s; title at +91 s from process
  start. The `-- --trace-chunks` probe exists in `chunk_builder.gd` but has never been run;
  `D:/tmp-build/chennai-freeze/chain2.sh` (export, trace, phone run) is ready for it.

## Open questions for the owner

1. D1: may Low and Medium run physics at 30 Hz if the driving feels the same after the tyre fix (a feel test on your
   phone)? This is the largest single gain.
2. D3: do we accept C++ (GDExtension) code and a C++ build in CI for three hot parts, if one ported kernel shows a big
   enough gain?
3. X1/D4: may we ship an Android export template built from Godot 4.7.2 plus the one upstream deadlock fix, instead
   of waiting for 4.7.3?
4. L1: how much APK size (of the 400 MB gate) may build-time chunks use to cut loading and streaming time?
5. L2: is a blob shadow under people and vehicles (no building shadows) acceptable on Low?

## What is weak in this review

- No phone measurement was taken for it; every phone gain is an estimate from a frame model and desktop
  micro-benchmarks scaled by a rough 3x. The per-system split (`cpu:*`) does not exist yet, so the share of the
  10 ms per step that N1/N2 can remove is assumed, not known.
- Several sources are undated docs pages (Godot "stable" 4.7 docs, Qualcomm, Unreal 5.9 docs); a few industry facts
  (Megacity, PUBG Mobile) came from secondary pages and were not used for decisions.
- The CI headless export and the shader baker conflict (X2) was found by reading the workflow, not by trying an export.
