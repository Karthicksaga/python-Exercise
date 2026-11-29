# Godot traffic signals: real heads instead of boxes (29 Nov 2026)

Status: built and shipped (G-770). Kept as the record of what was looked at and why one was chosen.

The owner found the old signals (a dark box on a pole with three unshaded spheres) cartoonish. Sketchfab was searched for CC0 or CC BY models (none CC0 came up); descriptions read, game rips refused. Candidates:

| Pick | Author, licence | Triangles | Used |
|---|---|---|---|
| 300mm Sinowatcher Traffic Signal Housings (+ our own pole) | Signalrenders, CC BY | 1,813 (LOD 725) | **chosen, ships** |
| Traffic Light | Pieter Ferreira, CC BY | 1,622 | runner-up, review only |
| Traffic Signal (mast arm) | kunkun, CC BY | 3,278 | review only; the only mast arm |
| Traffic light | Ronata, CC BY | 3,400 | rejected: mixed head directions, 10 m pole |
| Traffic Lights [Street Assets Vol. 02] | Alt, CC BY | 2,600 + 1,300 | rejected: Korean style |
| Traffic Light | ASA21, CC BY | 7,340 | rejected: heads are plain blocks |

Why the Sinowatcher head: it is a real 300 mm, three-aspect LED head of the kind sold across South and South-East Asia (visor hoods, black polycarbonate), it is the cleanest and lightest, and its lens discs are ours so each aspect lights on its own. Cost at a busy junction (about 16 approaches in view): 3 draw calls for the heads, about 8k primitives against about 5k for the boxes; frame time unchanged within noise on the desktop GL run.

Switch back: set `SignalHeads.model_id = ""` (or change `RECOMMENDED_MODEL`).

Not done: mast arms on wide roads, countdown boxes, pedestrian heads, yellow housings. See G-773.
