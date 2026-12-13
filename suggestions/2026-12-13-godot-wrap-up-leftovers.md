# Godot: what is left after the 13 Dec wrap-up

Status: proposed; not built. Figures are from the 13 Dec agent runs. See also
[collision leftovers](2026-12-13-godot-collision-leftovers.md) and
[gun model shortlist](2026-12-13-godot-gun-model-shortlist.md). Paths are under `godot-chennai/`.

## Release checks
- Run the full suite once. It has not been run on this tree.
- Phone: nothing measured. Check the 30 s tap-to-play and 30 FPS gates, and the threaded first scene on Android Vulkan
  (`src/app/boot/boot_scene.gd`). A start that dies in that scene is not counted by `BootGuard` or written to `boot.log`.

## Failing tests
- `test_character_matrix`: `elderly-woman` and `elderly-woman-blue` legs 17.1 cm out of the cloth in the run.
- `test_human_figure::test_unarmed_hands_hang_at_the_sides`: left wrist 0.32 m ahead walking (limit 0.30), 0.43 m jogging
  (0.42). The arm room is ruled out; the gait clip or stride is suspected (`assets/animations/mixamo_moves.glb`).
- `test_vehicle_matrix` `f13_hands`: fails on all 26 vehicles; the elbow is above the shoulder (a few mm on cars, up to
  0.16 m on buses and bikes). Try `GRIP_POLE` (0.3, 1.0, 0.5) or cap the elbow in `CombatFigure.apply_grip`.
- `scripts/sync_from_threejs.py --check` (`tools/`): legacy `people.json` and `OFL.txt` differ.

## Theft
- Player clipping 429 against a target of 264; about 250 frames are in boarding and sitting down, not the pull.
- Hatchback, sedan, taxi: the carjacker's rear arm goes into the B-pillar (about 50 frames each). Needs its own stand.
- share_auto 41/44, goods_carrier 60/31, widebody driver 36. In-game theft pictures were not made.

## People
- Skirt run: ankles 0.61 m (saree) and 0.67 m (lungi) against 0.6; the back foot kicks high and the hem trails; reads as
  hands on hips from the front. Needs a dedicated clip made in Blender.
- Street people fleeing in skirts slip at 3.2-3.8 m/s (`AgentSystem.FLEE_SPEED` not capped).
- Talk gait: 20 hands inside the body, 15 A-shapes. Sprint: 12 hands inside.
- Mesh holes (thighs of kurta and leggings wearers, necks of elderly women), a small hole in a shoulder towel, patchy
  white hair. Tighten the test limits; make the walking video.

## Vehicles
- Police far model is torn and faceted with broken lettering though the colour test passes (margin 0.010); it needs a
  hand-made far mesh. Sport bike far model is faceted; ambulance and bus far wheels show a star pattern.
- `lod_from_near.py --plan` needs folders on the owner's PC.

## Helicopter
- Building roofs have no colliders, so a crash onto a large roof would likely pass through it (not tried in game).
- A wreck's collision body does not spin with the drawn one and can overhang a low roof.

## Guns
- No Blender-made gun poses (`mixamo_guns.glb`); models are code-built; `tools/guns/build_placeholders.py` never run.
- Not tried in the full game, on a gamepad or touch screen; Tamil names need native review.
- `tests/tools/gun_shots.gd` takes its "side" picture from the front.

## Other
- Test logs show "Initializing already initialized RID" from `chunk_streamer.gd`; not investigated.
