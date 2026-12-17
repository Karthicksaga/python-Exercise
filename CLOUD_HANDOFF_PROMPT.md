# Cloud handoff prompt (18 Dec 2026)

Paste the block below as the first message of a cloud session.

---

You are continuing **Madras 24/7**, my Godot 4.7.2 open-world game in `godot-chennai/`, in the repository
`Karthicksaga/python-Exercise`. I announced a release on **1 January 2027**, so keep the last week for fixes.

**Start here:** read `CLAUDE.md`, `godot-chennai/AGENTS.md`, then `godot-chennai/docs/handoff_cloud.md`.
My bug screenshots are in `Bug Picture/`. Work from `master`.

**Set up once:** install Godot 4.7.2 and command-line Blender, then in `godot-chennai/` run
`godot --headless --audio-driver Dummy --path . --import`. For Godot runs set `SLOT_DIR` to a local folder
(`tools/godot_slot.sh`).

**Fix in this order.** Items 1 to 3 have partial, untested code already in the tree: review it before building on it.

1. Swimming does not work: I stand waist-deep in water. People also just stand in water and cars drive on it.
   In water, everything should behave differently (screenshots `2026-12-17 234112` and `234122`).
2. I touched a car and got stuck while an NPC was hitting someone. Police fights still have collisions.
3. Station platforms and other structures are built on the railway tracks (`233755`).
4. From the helicopter it is too hazy and dusky: I want to see the clouds and buildings clearly.
5. Broken road and bridge walls cross the junctions and cars sit on them (`234004`, `234042`).
6. The camera goes against or into blank walls, and there are big empty sand plots (`234144`, `235647`).
7. A huge flower basket is drawn around my character, and legs look see-through at night (`210552`, `210424`).

**How to work:**
- One branch and pull request per item, so I can test each one. Do not push to `master` unless I ask.
- Reproduce each bug in the running game before fixing it, and show me before and after screenshots.
  Passing tests alone are not proof: swimming has unit tests and still fails in play.
- Run only the tests for what you change (`./run_tests.sh --filter=<name>`). Never weaken a test.
- Design poses and animations in command-line Blender.
- Decide and build without waiting for me. Reply in plain language.
- No spending, no assets with licence risk, no knives, no brands or real names, no child-safety changes.
  Desktop quality stays as it is; reductions apply only to Android and the Low/Medium presets.
- Say what you could not check. A cloud machine cannot test on my phone or my Windows PC.

---

## State of the repository (not part of the prompt)

- The last full test run predates the 13 Dec work, and nothing from 13 Dec onward was run on a phone.
- 18 Dec changes: changed scripts load (38 checked, 0 failed); no tests run, nothing checked in play.
- All branches are merged into `master`. The old 22-23 Nov branches and `new_features` were merged keeping
  `master`'s version on clashes, and were **not tested**. They changed `chennai-open-world/` (paused) and
  `hop-platform/`, not `godot-chennai/`.
- Hop: the merged Hop Circle migrations were renumbered to 043 and 044. The backend was not built or tested
  (no Go on this PC), so run `go build ./... && go test ./...` before deploying it.
- Render deploys Hop from `feat/production-web-foundation`, not from `master`.
