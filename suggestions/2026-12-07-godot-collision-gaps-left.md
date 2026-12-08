# Godot: collision gaps found by the collision audit and not fixed yet

Date: 7 Dec 2026. Status: Proposed. Scope: `godot-chennai/` (Madras 24/7), collision of the Blender
building pack, the place kits, trees and the street dressing's low-speed pushes.

## Summary

The collision audit (`godot-chennai/tests/tools/collision_audit.gd`, decision G-1450) measures, for
each kind of drawn thing, whether a collider stands where the drawing is. The street props were fixed
under G-1450 and the player's body under G-1451. These gaps were measured but left open, because each
needs a look at the art or a change in another area's code.

## Evidence (headless, `--mode=city --places=start,t_nagar` and `--mode=kits`)

1. **The Blender pack buildings sit inside their outline's wall collider, which acts as an invisible
   wall.** The audit's `pack fit` lines show, for each asset, where the first collider is from the
   middle of each drawn wall face in the body band (0.25-1.8 m):
   - 0.0% of the pack wall area has a collider within 0.1 m.
   - 56-96% has the outline's collider more than 0.3 m outside the drawn wall. Examples are
     CHN_007 colonial res (95% at T. Nagar), B05 duplex (96%) and CHN_026 angled corner (87-88%).
   - 4-44% has no collider within 3 m either way, which is the inner faces of courtyards and
     compound walls.

   The cause is `BuildingPack.checked_placement`. It scales the mesh by 0.96 of the outline's frame,
   divided by the larger of the asset's dims and its mesh AABB. That AABB includes compound walls
   and gardens, so the house walls end up inside the outline. The player stops short of the drawn
   house and cannot touch it. A car stops in mid-air beside it. This is the opposite of "legs inside
   the home", but it is a collision mismatch the owner will notice.
   - Recommendation: give the pack its own colliders, made at bake time from each asset's LOD0. Use
     convex boxes per wall run, or a decimated trimesh of the band. Keep the outline collider only
     for buildings drawn from outlines.
2. **Place kits** (`assets/places`, `PlaceModels`) only collide with their `COL_*` boxes and
   `kind.solids`. The share of the band area with no collider within 0.6 m:
   - marina carousel 89%, beach stalls 73%, marina fish stalls 72%, marina corn 52%, marina games 48%
   - park 46%, bus stand 43%, market shed 34%, coffee mess 20%, bus terminus 17%, tea kadai 17%
   - zoo 9%, shore shrine 7%

   Recommendation: add boxes per kind in the kinds file (`solids`). Do it after a screenshot review,
   because some open parts are meant to be walked through (stall counters' open fronts, park paths).
3. **Tree trunks are boxes smaller than the drawn trunk or flare.** Palmyra 57% shrunk (deepest
   0.48 m), rain tree 31%, tamarind 27%, neem 18%. A car's bumper goes up to 0.2-0.5 m into a palm
   trunk. Recommendation: per-species trunk radius from the model, not `trunk * scale * 0.9`.
4. **Light street props are pushed, not knocked, below about 6 km/h.** `BreakableBody` only gives
   way above `IMPACT` (1.6 m/s). A car creeping into a cone stops against it instead of nudging it.
   Recommendation: below that speed, slide the item along by the car's push (a kinematic nudge)
   rather than block.
5. **Gates and low things are not held off by G-1451.** The player's hold-off senses from 0.9 m up,
   so it ignores stairs, and benches, low walls and bollards with it. Legs can still go up to about
   0.3 m into a bench in stride. Gates are drawn without a collider (`DetailMeshes`) so that walk
   routes stay open.
6. **The street dressing's MultiMesh transforms read back as the identity in headless runs** (the
   dummy renderer keeps none). The audit therefore cannot sample the dressing. `test_prop_hits.gd`
   drives into each kind instead.

## Open questions

- Should pack buildings with a compound wall get the wall as its own collider, so that a gate can
  open into the yard?
- Should the place kits be walk-through where they look open, for example under the market shed's
  roof?
