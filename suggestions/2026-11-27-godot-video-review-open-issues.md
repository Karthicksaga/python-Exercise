# Godot Chennai: open issues from the gameplay video review

- Date: 27 Nov 2026
- Status: Proposed
- Scope: `godot-chennai/`. The built fix (ground flicker) is documented in
  `godot-chennai/reports/video_analysis_2026-11-27.md`.

## Summary
Left open after reviewing the 26 Nov Android recording. Timestamps are in that recording.

## Evidence and recommendations
1. **Phone check, first.** Export an APK of the current tree and repeat the route (AE Block,
   14–111 s). This confirms the flicker fix on the device and shows whether the tree, camera and
   bougainvillea changes in `f92bd1bc` solved what the older build showed.
2. **Performance (high).** The pause menu reports 24 fps, worst 91 ms, GPU-bound on Low
   (2–5 s). Run the in-game benchmark on the phone before choosing what to cut.
3. **Roof and underside overlaps** (`src/game_engine/city/building_meshes.gd`, `roof_bias`):
   about 49 m² of roofs and 32 m² of undersides share a plane in nine cells. Give overlapping
   footprints different offsets on purpose in place of the random one.
4. **Footpath slab and kerb self-overlap** (`ground_meshes.gd`, `kerbs`): 23.7 m² where runs of
   neighbouring roads overlap with different texture positions. Trim the runs where they meet,
   or place the top texture by world position.
5. **Camera in foliage** (48–49.5 s, 56–57.5 s): if still present, fade leaf pixels close to the
   camera in `trees.gdshader`; measure the cost on the phone.
6. **Waypoint label** (98.3 s): it draws over posts and reads as a broken lamp post. A darker
   outline or a small backing would read as a label.
7. **Title SETTINGS** (10.5–12 s): uneven button widths.
8. **Crashed-bike smoke** (68–94 s): check that it should stay after the rider remounts.
9. **Tests on Windows:** the full suite did not finish in 40 minutes, with repeated script errors
   from `people_pool.gd:68` and `sole_set.gd:134` near the end; `test_benchmark_run` and
   `test_combat_in_the_real_game` also failed before this change.
10. **Game clock test:** `test_game_vehicles::test_day_night_rain_and_pause` expects 17.75 at
    the start and gets about 18.1, with or without this change.

## Open questions
- Where a mapped footway covers the dust verge, the strip is now always pale paving. Should the
  red verge show there instead?
