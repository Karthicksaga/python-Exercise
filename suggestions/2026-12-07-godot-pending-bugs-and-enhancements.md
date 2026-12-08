# Godot: pending bugs and enhancements, one list

Date: 7 Dec 2026. Status: Open (the working list). Scope: `godot-chennai/` (Madras 24/7).
Collected from `docs/handoff_next_session.md`, the owner's 6 Dec bug list in `docs/handoff.md` and the Godot
suggestion files. "Built" means code and tests exist; it does not mean the owner has seen it on the phone.

## A. Built, but not yet seen on the phone (the phone has an older build)
1. Brake fix for 30 Hz physics (without it braking distance is double).
2. Shot NPCs and police stay dead; police vans hurt their crew; walkers keep out of police cars.
3. Knocked-out / hospital and busted / police station scenes, opening.
4. Punch reach, reactions, combo, hit-stop.
5. Vehicle blast, fire.
6. Driver's view and hands, seating fixes, lorry cab seats.
7. Ground beside roads, overlapping buildings, part of the flicker.
8. New menus and settings (no scrolling), HUD with PAUSE in the corner.
9. Controller remap, save slots, bus route board.

## B. Open bugs
1. Phone: 23-26 FPS, gate is 30 (MissionsLayer, CityWorld, CityLife per-frame work; GPU ~36 ms).
2. Phone: title after ~44 s, gate is 30 s. The packed start data (boot pack) was left half done and unverified.
3. Blank chunks and white roads while loading (owner: never).
4. Flicker only partly fixed; not measured on the phone.
5. Traffic drivers do not get out of a burning vehicle; burn damage while seated does nothing; a wreck blocks
   its lane for about 55 s.
6. Merge at (10, -59) still jams; walkers through buildings; queue on a zebra.
7. 12 flyover runs fail (Koyambedu and others); 72 station platforms lie over another line's track.
8. truck_a is about 0.75 of a real lorry (head inside the roof); van dashboard pokes through windscreens.
9. Hitting people at railway stations does not react.
10. 6,752 OSM buildings stand on roads (data rebuild blocked on Windows, pyproj).
11. Exit code 139 (crash at shutdown) on most full-game tests.
12. Failing tests: `test_walk_bridges_and_stairs` (walkers on footbridges), `test_boot` (to be re-run).

## C. Enhancements discussed, not built
1. Vehicle enter / exit / theft sequence, with the prototype page the owner asked for
   (`2026-12-07-godot-enter-exit-vehicles.md`).
2. Start places: arrive by train at Egmore (`2026-12-07-godot-start-and-respawn-places.md`).
3. Two tiers: desktop full quality, phone "Lite".
4. Streaming by travel mode; first ring as ground, roads and box buildings.
5. Full street fight (clinch, knockdowns), animated hijack, look-back clip, idle/turn/strafe/crouch animations.
6. NPC voices and hit sounds; two-way tea-stall conversation; Tamil voices (who records is the owner's call).
7. Story mode "Thinnai".
8. Realistic animals (22 built, owner to pick) and the Sketchfab vehicles not yet built.
9. World kit, real places and buildings prototypes (waiting for review).

## D. Unmerged work (merge in progress, 7 Dec)
Campaign missions (PR 19), Kurinji Hill (20), monsoon flood (21), traffic signals (22), in-game phone (23).

## E. Owner play-test, 7 Dec (late)
1. Auto driver gets out and fights while the player stands idle: wants a real two-way fight. (agent working)
2. NPCs cannot be attacked; repeated hits should kill. (agent working)
3. Gun and bag held badly; gun only after a draw button. (agent working)
4. Aiming is very hard. (agent working)
5. No hospital at wake-up, player stuck inside a home; build one in Blender and place it. (agent working)
6. Wind noise: removed 7 Dec (not yet heard on the phone).
7. Door opening and closing looks bad (voice typing "open loop closure": confirm with the owner).
8. Legs and arms go into buildings.
9. Cars pass through props; every solid object should collide and react.

## F. Left over inside the PRs (owner's status note, 7 Dec)
1. In-game phone (PR 23): camera, radio, news, weather, garage delivery, send money, Rocket Vandi cheat not built;
   parts 1-4 not checked in the running game.
2. Hill (PR 20): real waterfall sound, map and navigation for the ghat road, phone check.
3. Signals (PR 22): late-night flashing amber, pedestrian heads, mast arms on wide roads.

## G. Cloud threads reported finished, with no PR (to confirm)
Animals in the city, street AI and grounding, bus conductor job, desktop frame rate, carjack sequence, game map,
monsoon puddles and floods, traffic constable job, fix all failing tests. On GitHub no unmerged branch beyond
PR 19-23 exists (checked 7 Dec); no bus conductor job or traffic constable job was found on any branch.

## Recommended order
1. Merge D. 2. Install on the phone and check A with the owner. 3. B1-B3 (release gates). 4. Rest of B. 5. C1, C2.
