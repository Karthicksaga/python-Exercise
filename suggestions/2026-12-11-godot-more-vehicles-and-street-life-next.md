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
5. **More vehicles for later rounds:** a water tanker lorry, a people-mover MPV, an AC
   deluxe bus, a delivery scooter with a top box, a cycle rickshaw.

## Open questions
- Should the stalls be shops the player can buy from (like `PlaceShop`) or scenery only?
