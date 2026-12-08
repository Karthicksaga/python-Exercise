# Godot Chennai: night look, navigation chip, buildings on roads, hijack, street fight, reversing

**Date:** 28 Nov 2026 · **Status:** Accepted ("all recommended"); partly built (see Progress) ·
**Scope:** `godot-chennai/`

## Summary
From the owner's rainy-night screenshot at 8th Street: the centre navigation card covered the view and
repeated the minimap chip; the night was too dark to play; buildings stood on roads; the hijack was a
flat "pull and run". The proposal and interactive previews were reviewed as artifacts:

- *Night, navigation, map and carjacking*: the written proposal with options (recommended first).
- *Madras 24/7 Night Preview*: 3D before/after of the night look, the HUD and the buildings-on-roads fix.
- *Madras 24/7 Hijack & Reverse*: a playable prototype of the hijack (driver runs, fights back or chases
  the car), the full-body street fight (combo punches, front and low kicks, clinch with knees and a
  throw, block, dodge, hit reactions, knockdowns; losing means he drives off in his car), and reversing
  (no camera flip, raised camera, rear-view mirror, driver's head turn, turning steering wheel).

## Progress
Built on 28 Nov 2026 (record in `godot-chennai/docs/handoff.md`, last entry): the navigation chip, the
readable night (sodium lamps that light roads and walls, Night brightness setting), the road-overlap
audit and fix (buildings 10 % or more on a road: OSM 50,550 -> 6,752, added 224,099 -> 0), and the
hijacked driver coming out on the player's side.

## Not built yet (next session)
1. **Animation shortlist for the owner's approval** before any motion work: door pull, throw, fall,
   get up, jab/cross/hook, front kick, low kick, clinch, knee, hip throw, slip, hit reactions (head,
   body, leg), window bang, reversing look over the shoulder, two-wheeler paddle back. Mixamo where it
   exists (licence rule: no asset may cite Mixamo in the credits; see `test_asset_licences`), hand-keyed
   in Blender otherwise.
2. **Hijack sequence** in `carjacking.gd` / `boarding.gd` as in the prototype, reaction weights about
   55 % run, 30 % fight, 15 % chase; witnesses shout; wanted level a few seconds later.
3. **Street fight** on `src/combat` (`Melee`): the moves and reactions of the prototype; the driver
   who wins takes his car back.
4. **Reversing**: `FollowCamera.chase` without the automatic 180° turn (keep it on a LOOK hold),
   camera rises and looks at the ground behind; driver head turn; rear-view mirror as a small
   low-rate viewport, off on Low; bus side mirrors and beeper; two-wheeler over-the-shoulder look;
   the steering wheel mesh turns with steering.
5. **Night extras**: lamp light baked into chunk vertex colours, generated fill lamps on unlit lanes
   (marked estimated), shop light spill; measure the lamp-on-chunk cost on the Adreno 613.
6. **Voices**: Tamil barks (victim, witnesses "திருடன்! பிடிங்க!", fight taunts, police). Recommended:
   real Chennai voices recorded on a phone with signed consent, varied with a voice changer; TTS only
   for gaps. **Needs the owner's explicit yes** on who records and on any paid service.
7. **The 6,752 OSM buildings still on roads** (`godot-chennai/reports/road_overlap_after.md`): fix in
   OSM or decide to hide them; give `fusion_multi.py` the same area rule so a rebuild keeps the fix.
