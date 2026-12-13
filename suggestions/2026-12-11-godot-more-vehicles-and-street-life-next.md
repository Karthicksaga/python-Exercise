# Godot: next steps after the new buses, two-wheelers and pavement stalls

Date: 2026-12-11
Status: Proposed
Scope: `godot-chennai/` (G-1912, branch `agent/godot-more-vehicles-and-street-life`)

## Summary
The branch adds an electric low-floor bus, a small feeder bus, a scooter, a moped and a commuter
motorbike to traffic and the spawn cheats, and five pavement stall models that are not placed in
the city yet. These are the steps that would finish the job.

## Recommendations
1. **Place the stalls.** Add a `stall` kind to `src/app/street_dressing/street_dressing_layer.gd`
   (FILES, RANGE, NEAR_CAP, MAX_PER_KIND) on wide footpaths near markets and bus stops, two or three
   near the player at most, and measure draw calls on the phone first (AGENTS.md phone gates).
2. **Tune the two-wheelers in play.** Their handling numbers in the manifests are starting values
   from the motorbike's. Ride each (spawn cheats) and adjust top speed, lean and the rider pose.
3. **Add them to the driver-view and enter/exit shot lists** (`tests/scene/test_driver_view.gd`,
   `tests/tools/*_shots_runner.gd`) once a session with Godot can look at the shots.
4. **Fix the unbound atlas in older models.** The bus wheels, bus LOD2 bodies and auto steering
   export with `texCoord: -1` (see G-1912); rebuild them with the UV fix moved into `vkit.export_glb`.
   Progress (G-1915): the fix is now in `vkit.to_atlas`, which every export runs, and all ten buses
   are rebuilt clean. About 50 older models (aircraft fans and wheels, EMU and coach wheelsets,
   `mpv_scripted`, the autos' steering) still carry the field until their scripts are run again.
5. **More vehicles for later rounds:** a water tanker lorry, a people-mover MPV, an AC
   deluxe bus, a delivery scooter with a top box, a cycle rickshaw.
6. **Check the bus liveries against photos (G-1913).** The colours came from written sources only;
   no photo could be downloaded in the session. Compare each with current photos: the exact shades,
   where the bands sit, and the colour of the non-AC electric buses (MTC said in 2026 that it changes).
7. **Reshape the electric bus.** Done in G-1914, to the owner's reference sheets, with a new AC
   electric bus beside it.
8. **Ask a Tamil reader to check the side lettering** and the spawn names in `ta.csv`, the new
   AC electric bus's included.
9. **Find why riders' palms miss the new two-wheelers' grips.** CI's seating test (shard 3) puts the
   palms 12 to 13 cm from the drawn grips on the scooter, moped and commuter bike, for both figures,
   while hips are within reach. The grip offsets equal the legacy motorbike's, so the suspect is how
   the steering node (a mesh at wheel height) and the split two-wheeler parts are read. Needs Godot.
10. **Look at the take-over and walker tests with the new traffic mix.** In shard 1 the take-over
   test failed in one run and passed in another, and "nobody overlaps a vehicle on the real streets"
   could not put a walker in view at (17.54, 54.78); master passes shard 1, so the new buses and
   bikes in the traffic mix are the first suspect.
11. **Add the English marks to the electric buses** ("100% Electric", "A/C") with a small Latin font
   under an open licence, as a second row of decals; G-1914 left them out.
12. **Check the rebuilt buses in the game** (G-1914): the rear door of the city buses now sits behind
   the rear axle, so boarding points and the conductor seat moved; look at boarding in a session with
   Godot.

## Open questions
- Should the stalls be shops the player can buy from (like `PlaceShop`) or scenery only?
