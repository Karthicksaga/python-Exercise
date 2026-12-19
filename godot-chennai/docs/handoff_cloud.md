# Handoff for a cloud agent (13 Dec 2026, end of the wrap-up session)

Everything a cloud agent needs is in the repository. Read `../AGENTS.md`, then this file. Decisions are in
`technical-decisions.md` (G-1972…G-2071 are today's). `handoff_13dec.md` is history.

## Update 19 Dec 2026: station announcements in words (G-2701)
Branch `feat/station-announcements`, draft PR: the station chime now shows a full Tamil and English call
(train number, from, to, platform) and the coach names the next station and the door side. Tested by
`tests/unit/test_station_announcement.gd` in CI only; not run on a phone. Voices are a later step.

## Update 18 Dec 2026: owner's new bug list, read this first
Screenshots: `../../Bug Picture/`. Work was stopped on the owner's request and committed **half-finished and
untested**. Changed scripts load without errors; no tests were run and nothing was checked in play.

Started, not finished (partial code is in the tree; check it before relying on it):
1. **Swimming and water (first priority).** Character stands waist-deep with no swimming; people stand in water;
   cars drive on it. New: `src/player/swim_clips.gd`, `tools/blender/swim_clips.py`, scratch tools
   `tests/tools/_water_*.gd`.
2. **Stuck after touching a car** (an NPC hitting someone), and police fight collisions. New:
   `tests/scene/test_carjack_never_stuck.gd`, `tests/unit/rules/test_fight_bodies.gd`.
3. **Railway:** platforms, masts and buildings on the tracks. New: `src/rail/rail_envelope.gd`,
   `tests/unit/test_station_envelope.gd`, `tests/tools/station_envelope_audit.gd`. Packed station data may need a
   re-bake.

Not started:
4. Helicopter view too hazy and dark to see clouds and buildings.
5. Broken deck walls crossing road junctions, cars resting on them.
6. Camera against or inside blank walls; large empty sand plots.
7. Huge flower basket drawn around the player; legs look see-through at night.

## State
All eight 13 Dec streams are wrapped up. **The full suite has not been run on this tree, and nothing was run on a
phone.** Only the tests covering each change were run.

| Stream | State |
|---|---|
| Theft pull | Driver clipping target met (706 to 330, target 374). Player 485 to 429, target 264 not met |
| Arms and running | Hands clear of the body in idle, walk and run; no A-shape; run speed 5.0 m/s |
| Vehicle far colour | Colour test passes, police included |
| Collisions | Fixed, no holes on tile 2_6 (only tile re-swept after the trim change) |
| Helicopter | Rotor turns; crash explodes and burns |
| Start-up | Loading screen at 3-4 s, playable at 34-38 s on desktop |
| Guns | Nine guns, wheel, holsters, police rifles; not tried in the full game |
| Clothes | Walk passes for everyone; two people still fail in the run |

## Open items
All are listed in `../../suggestions/2026-12-13-godot-wrap-up-leftovers.md`, with links to the collision and gun-model
files.

## Rules that still apply
- **Test only what you change** (`./run_tests.sh --filter=<name>`). No full suite unless the owner asks (they should run
  one before the 1 January release).
- Never weaken a test or add a failure to a KNOWN list.
- Decide; don't ask. Plain language to the owner.
- No knives. Realistic assets only, with a shortlist for owner approval before a real model is used. No licence risk, no
  spending. LICENSES text must not name the animation library (`test_no_asset_cites_mixamo`).
- Desktop quality stays frozen; phone reductions are scoped to Android and the Low/Medium presets.
- No push to `master` and no release unless the owner asks.

## Not available in the cloud
- Godot 4.7.2 and Blender must be installed (command-line Blender is used for all design and checks).
- The animation library login, the owner's phone, their Blender window, `D:/tmp-build` and the local scratch folders.
  Commands and notes elsewhere that name those paths do not work there; `tools/godot_slot.sh` needs `SLOT_DIR` set to a
  local folder.
- The clothes glbs as they were before weighting are only on the owner's PC
  (`D:/tmp-build/keep-13dec/cloth_backup_before_weighting`). Without them `TUBE` cannot be changed for the 18
  long-skirt people (G-2071).
- Raw animation FBX files stay on the owner's PC.
