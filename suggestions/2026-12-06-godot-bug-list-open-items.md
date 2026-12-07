# Godot: what is still open after the 6 Dec bug-list fixes (lorry cabs, ground, overlaps, flicker)

Date: 6 Dec 2026. Status: Proposed. Scope: `godot-chennai/` (Madras 24/7), found while building
G-1146 to G-1150 (see `godot-chennai/docs/technical-decisions.md`).

## Summary
The owner's bug-list items 1-4 were fixed and measured on the desktop (Compatibility renderer). These
were found on the way and left alone, because each is its own decision or needs a phone.

## Items
1. **truck_a is about 0.75 of a real 10-wheeler.** 7.2 m long, 0.33 m wheel radius, cab ceiling 0.74 m
   over the seat cushion and its own steering wheel 0.14 m over it (a real lorry: about 9.5 m, 0.5 m
   wheels, about 1 m of headroom). A seated 1.75 m driver's head sits inside the roof shell (hidden from
   outside). Recommendation: rescale truck_a by about 1.3 in `owner_models.py` (`length_m` 9.4) and
   re-run `promote_real.py` (which now runs `cab_fix.py`), then check traffic lane fit and parking spots.
   Evidence: `tools/blender/real/cab_fix.py` (measurements in its notes).
2. **The van dashboard prop pokes out through both lorries' windscreens.** It is drawn only while the
   driver's view is on, so the player does not see it from outside. Recommendation: clamp the dashboard
   depth (`CockpitProp._dash_mesh`, 0.55 m) to the measured windscreen.
3. **Overlapping footprints across chunk edges.** `BuildingOverlap.drop_overlaps` works per chunk: 10
   pairs remain round the start, 3 in an 80-chunk sample. Recommendation: resolve them in the fusion
   build step (`tools/geo`), where whole tiles are known, or let a chunk read its neighbours' fused
   footprints near its edge.
4. **Forecourts stop at chunk edges** when the wall behind is in the next chunk, and leave small laterite
   patches where a run breaks between samples. Same fix route as item 3, or sample walls from neighbour
   chunks.
5. **Flicker not measured on a phone.** The same-plane fights round the start went from 209.7 m² to
   0.3 m² (`tests/unit/test_ground_flicker.gd`); shadow acne, LOD switches and the depth-buffer size on
   the owner's phone were not measured. Recommendation: a screen recording from the phone at the start
   in Anna Nagar, and `adb shell dumpsys SurfaceFlinger` / the boot log for the depth format.
6. **The mission beacon's label** ("Vehicle - 8 m") can still cross the merged entrance label when seen
   from high above. Recommendation: include the beacon's label in `MissionBeacon.entrance_labels`.
7. **`tools/sync_from_threejs.py --check` reports two differing files** (`assets/people/legacy/people.json`,
   `assets/fonts/OFL.txt`), both unchanged against HEAD: the difference predates this work.

## Open questions
- Should truck_a be rescaled (item 1)? It changes how big it looks in traffic.
