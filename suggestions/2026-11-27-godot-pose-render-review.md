# Godot Chennai: character pose review with renders

- **Date:** 27 Nov 2026
- **Status:** Proposed; no game code or assets changed
- **Adds to:** [movement analysis and prototype](2026-11-27-godot-character-movement-prototype.md)

## How the animation is made
- idle, walk, run: CC0 library clips retargeted by a script run in Blender (`tools/blender/cast_animation.py`).
- sit, talk: computed by the same script, not posed by hand.
- Arm swing, punches, knockdowns, seat poses: GDScript at run time (`src/player/poses/`).

## What was rendered
Blender Workbench renders of `college_student_m` and `homemaker`, using the GLBs published with the
prototype ("now" and "proposed"). In-game walk and run came from `tests/tools/pose_shots.gd`
(walk at 1.6 m/s, not the player's 2.4). That run logged compile errors on `WorldOrigin`, probably
because `--script` mode does not load the autoload; the gait frames were still written.
Not rendered: the current code-drawn punches, and `chennai_v2`.

## Findings
1. **Walk:** now and proposed use the same clip and look the same. The prototype's walk gain is speed only:
   the player walks 2.4 m/s on a clip assumed 1.1 m/s.
2. **In game:** one arm stays bent in front in the walk frames; the shirt humps at the shoulder in the run.
   The arm may come from `GaitSwing` elbow bend (not confirmed; compare with `swing_enabled` off).
3. **Saree:** the lower garment balloons into a stiff sheet in walk and run, with both clip sets, and more in
   the sprint. This points to garment shape or skin weights in `tools/blender/characters.py`.
4. **Idle:** the proposed `Idle_Loop`, without the G-104 easing, is a staggered bent-knee stance. Keep today's.
5. **Sit:** little visible difference.
6. **Sprint and punch:** the sprint reads as a stronger run on trousers. The punch clip has a clear guard and extension.

## Order of work
1. Match speed and clip rate (player about 1.4 m/s; pedestrians use `clipSpeedsMps` from `people.json`).
2. Compare the walk with `GaitSwing` on and off; tune it.
3. Fix the saree skinning; keep saree wearers off the sprint.
4. Add selected CC0 clips (sprint, punches, hit reactions, knockdown, get up) through `cast_animation.py`,
   with the G-104 style tuning checked per clip. Needs the Universal Animation Library downloads.
5. Author vehicle entry, exit and riding in Blender.
