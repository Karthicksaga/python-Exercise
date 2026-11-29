# Godot Chennai: character movement and fighting (analysis and prototype)

- **Date:** 27 Nov 2026
- **Status:** Proposed; owner to decide after the prototype
- **Scope:** `godot-chennai/` characters. No game code was changed for this.
- **Prototype:** https://claude.ai/artifact/SkDSkYQ493HDWhZnccgTPX (private)

## Summary
The characters have five clips (idle, walk, run, sit, talk). Punches, hits, knockdowns, jumps and arm swing
are code-driven poses. The CC0 libraries the project already cites hold far more: Universal Animation Library 1
(46 clips, 3 used) and 2 (43). All 81 usable clips were retargeted onto `college_student_m` and `homemaker`
with a scratch copy of `tools/blender/cast_animation.py` (plus a bone map for library 2's Unreal names).

## Evidence
- Player walk 2.4 m/s on a clip assumed 1.1 m/s (`src/player/human_figure.gd`, `player_controller.gd`):
  playback 2.18x, about 196 steps a minute. Run 6.2 m/s: about 1.48x, about 190.
- Pedestrians assume a 1.3 m/s walk (`src/player/people/person_view.gd` `WALK_CLIP_SPEED`); measured 0.9 to 1.15 m/s.
  Jog foot speeds could not be measured reliably (flight phase), so none are claimed.
- Strikes: `src/player/poses/strike_pose.gd` (procedural), 0.12 s wind-up and 0.26 s recovery.
- `Walk_Loop` was rejected earlier (G-104: hands held at the belly). The sprint opens the saree at the waist.
- Library 2 download: opengameart.org `universal_animation_library_2standard.zip`, CC0 (`License.txt`),
  sha256 `ec0e40d6d78fe9aaad59e322f40865a8675c22f0745e291622e54520391a9217` (as printed at download).

## Recommendation
1. Player walk about 1.4 m/s; jog and sprint on the run button (`Sprint_Loop`).
2. Punches, hits, knockdown and get-up from clips, with damage on the contact frame.
3. Jump, sit down and stand up, driving, pick up, phone and carry clips.
4. Custom Blender work, motorbike first: mount, ride, dismount. Not in either library: bike mount or ride
   astride, car door and entry, pulling a driver out, bike fall, saree walk.
5. Stay CC0 (G-100). The public repository already holds raw Mixamo FBX files (commit `be8159a8`);
   check Adobe's terms and consider removing them. Adobe's FAQ page refused the fetch (HTTP 403).

## Not covered
Godot import and playback, phone frame cost, memory (81 clips add about 5 MB per person unless the clips are
shared in one animation library), every outfit, and all physics (collisions, vehicles, getting stuck).

## Open questions
The five decisions listed at the end of the prototype page.
