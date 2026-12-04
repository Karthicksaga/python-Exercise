# Godot: vehicle damage, street knock-downs and traffic overlap, what is still open (4 Dec 2026)

The damage, knock-down and overlap work (decisions G-990, G-991 and G-992 in
`godot-chennai/docs/technical-decisions.md`) left these issues open. Each one says what was seen
and a suggested fix.

1. **A burning traffic wreck blocks its lane for about 55 s.** Its agent is held. Traffic queues
   behind held agents and never passes them, because passing is only for obstacles. Suggestion:
   give held wrecks to traffic as obstacles, so the existing pass logic (`PASS_WAIT`) drives round
   them.
2. **The driver of a burning traffic vehicle vanishes.** It should get out and run like the
   carjack victims do. Suggestion: reuse the carjack's driver-out path in `TrafficDamage`.
3. **A knocked-down lamp still lights the ground.** Its baked light (G-760) stays on the road. The
   real light and the glow go out. Suggestion: re-bake that chunk's ground colours in a worker,
   or accept it at night only.
4. **Knocked items come back.** They stay down while the game runs, but are not saved, so a new
   game or a reload brings them back. Suggestion: keep the down list per cell in the save file.
5. **Walkers still steer round a knocked-down pole.** The pole stays in the chunk's
   `street_obstacles`. Suggestion: drop it from the list in `StreetKnocks`.
6. **A lamp pole at 43 km/h only scuffs a hatchback (health 96, not visibly dented).** The pole's
   mass shares the hit (G-991). Suggestion: decide whether street furniture should count its full
   approach speed for damage while still letting the car carry on.
7. **A charred wreck still has clear windows and lit lamps.** Only the paint turns to soot.
   Suggestion: a dark glass material and lamps off at damage stage 3.
8. **Sign posts and shelters are not breakable.** Sign posts belong to the signage work.
   Suggestion: add their kinds to `Knockables.KINDS` once their colliders are separate.
9. **The merge at (10, -59) still jams** (`stuck_vehicle_seconds` 932 in 5 minutes). Vehicles now
   wait apart, not inside each other. The root cause, a junction where everyone waits for everyone,
   is the 27 Nov issue.
10. **The `--script` tools that load `VehicleYard` no longer compile.** `Driving` and
    `DrivingWiring` now use `WorldOrigin`, which `--script` mode cannot see at compile time.
    `tests/tools/vehicle_fire_shots.gd` uses the runner pattern for this reason.
    `vehicle_screenshot.gd` and the other yard tools need the same.
