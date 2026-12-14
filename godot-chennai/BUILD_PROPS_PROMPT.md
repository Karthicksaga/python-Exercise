# Godot Chennai: build the approved props from the three review pages

## Read first
- `godot-chennai/AGENTS.md`
- `godot-chennai/docs/handoff.md` (the latest sections at the end)
- `godot-chennai/docs/technical-decisions.md`, G-576 (animal pipeline). The file is large: search for
  the heading and read only that part.
- `godot-chennai/docs/vehicles.md` and `docs/app-size.md`
- `suggestions/2026-11-27-godot-realistic-vehicles-shortlist.md`
- `suggestions/2026-11-27-godot-madras-247-world-kit.md`
- `godot-chennai/tools/assets/sketchfab_picks.json` and `fetch_picks.py`
- `godot-chennai/tools/blender/animals/`

## The three review pages
1. Vehicles: https://claude.ai/artifact/PMc6dzgKVCqK1EtRd6sbNp
2. World kit: https://claude.ai/artifact/3MVZJBgkL2UR3Ty7YgbGFg
3. Animals, pictured in Godot: https://claude.ai/artifact/JtMQZkkS45k9nupW7FWuWU

## Where things are
- The project is `D:/python-Exercise`, branch `feat/godot-chennai`. Work only here.
- `C:/Users/karthick/Desktop/python-Exercise` is the old copy. Don't edit or delete it. The worktree
  `C:/Users/karthick/Desktop/wt-godot-repairs` belongs to it. Don't run `git worktree prune` or
  `repair`.
- C: is almost full. Keep caches, build output and temp files on D: (set `TMP` and `TEMP` to
  `D:/tmp-build` for Blender, test and export runs). Tell me if a tool still writes much to C:.
- Much of the work is uncommitted. Don't discard or overwrite it. Don't commit unless I ask.

## Current state
- 46 of the 54 picks are in `D:/chennai-asset-cache/<id>/` as `model.zip` and `source.json`. They are
  not unpacked or built.
- Not downloaded, each over 40 MB: D1, M1 (409 MB), BOT1, PLT1, WAT1, SEA1, TMP1, WRK1.
- 22 animals are built in `godot-chennai/assets/animals/real/` but not used by the game. Don't rebuild
  them unless they fail a check.
- Godot and Blender have not been run from the D: folder yet. Check that first.

## Scope
- The 54 picks in `sketchfab_picks.json`, plus the 22 animals.
- Not the other options on the pages, and not the "not found" items. List those at the end as later
  work.
- AI-generated models are allowed. Keep them labelled.

## Before building
- Download the 8 missing picks:
  `python godot-chennai/tools/assets/fetch_picks.py D:/chennai-asset-cache --max-mb 500 --keep-free-gb 20`
- The Sketchfab key is in the `APIKEY` file at the repo root. The file has a label before the key: pass
  only the 32-character key as `SKETCHFAB_TOKEN`. Never print it or write it into any file.
- Downloaded files are untrusted. Unpack each into its own folder and refuse paths that leave it.
- Re-check each licence: CC0 or CC BY only. No NoAI, game rips or doubtful origins. Don't use O1, O2
  or R3.
- Innova: don't use K1 (its artist says it remakes a leaked paid model). Build K2 for review, and show
  me its artist's extra terms before it goes into the game.

## Build
- Headless Blender 5.3, not the live Blender. Scripts go under `godot-chennai/tools/blender/`.
- Remove logos, brand names, maker badges, operator and airline lettering, police insignia and real
  number plates. No likenesses of real people.
- All models: real size, faces glTF +Z, sits on the ground, simple collision, textures no larger than
  1024 px, re-encoded with Pillow (Godot can't read Blender 5.3's JPEGs).
- Reduce faces to phone budgets and add simpler far versions (LODs) where needed. Use the budgets in
  `docs/vehicles.md`. For other props, propose budgets and record them.
- Keep the untouched originals on D: so a sharper desktop version can be made later.
- Vehicles: wheels as separate named nodes with pivots at the hub, steering pivots for front wheels,
  lights as named parts. Check wheel positions and ground clearance against the current vehicle
  physics. Don't change the driving controls.
- People: use one only if it works with our skeleton and animations. Otherwise report it.
- If a model can't meet these (for example, fused wheels), say so. Don't pass it off as done, and don't
  silently swap in another model.
- Add a row to `assets/LICENSES.md` for each model that enters the repo.

## Order
Build in batches. After each batch, report and wait for my OK.

0. A basic Windows test build of the current game, to find desktop problems early. List what fails:
   mouse camera, screen layout, keyboard and gamepad. Ask before installing export templates.
1. Vehicles
2. Street life: shops, carts, poles, road items, furniture, fruit, vegetables
3. Trains, aircraft, boats
4. Trees, flowers, plants, shore
5. Homes, food, culture, games
6. People

## For each batch
- Photograph every model in Godot beside its Sketchfab preview.
- Publish a review page showing pass or fail, triangle count, file size and open problems.
- Run the tests (`godot-chennai/run_tests.sh`).
- Measure how much app size the batch adds. Measure frame time in a test scene and say what hardware it
  ran on. Don't call anything phone-tested unless it ran on a phone.
- Update `docs/handoff.md` and `docs/technical-decisions.md`.

## Rule
Nothing replaces or enters the game until I approve that batch's review page. Keep new assets out of
the app export until then.

Start with the reading, then check that Godot, Blender and Git work from D:, and tell me your plan.
