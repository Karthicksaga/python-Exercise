# Task: finish the Madras 24/7 game (Godot 4.7.2) within a $90 budget

You are taking over from another agent, on the same Windows laptop (7.8 GB RAM). Repo: `D:/python-Exercise`,
project: `godot-chennai/`.
This replaces the earlier version of this prompt.

## Scope
- **Work on `godot-chennai/` only.** `chennai-open-world/` is paused: don't read, run, test, review or change it, and
  don't spend any budget on it. Ignore `hop-platform/`, `hop-mobile-platform/` and the other old folders too.
  Restoring their missing files in Step 0 is repair, not work on them. Never delete them from the branch.
- `origin/master` already holds this branch (pushed at `dfae16e9`). Local `master` is stale. Don't touch either.

## Hard rules
- Work only on the local branch **`feat/godot-chennai`**. Never check out, work on or merge into local `master`.
  **Never push** to any remote unless I ask.
- Decide product questions yourself (take the recommended option). Ask me first only for: destructive git or file
  commands, spending money, doubtful asset licences, child-safety rules, or publishing anything.
- Never use `git clean`, `git stash` or `--force`. Never delete or edit `C:/Users/karthick/Desktop/wt-godot-repairs`
  or any other worktree.
- The file `APIKEY` holds a Sketchfab token: pass it only as `SKETCHFAB_TOKEN`, never print, write or commit it.
- No real brands, insignia, number plates or likenesses. Children are never placed where they can be hurt.

## Budget: $90 total (including what has been spent so far; check the usage page first)
- **Work strictly in the order below.** One agent at a time, no parallel agents, no polling loops.
- Commit locally after each finished step, so a stop loses nothing.
- After each step, add 5 lines to the top of `godot-chennai/CONTINUE_MADRAS247.md` (done, tests, left), then
  report what you spent (or ask me to check Warp's usage page) before starting the next one.
- When about $80 is spent, stop new work, update the handoff, commit.
- Don't read generated folders (`.godot/`, `tests/out/`, `evidence/`) or load large logs whole; grep them.
- Run filtered tests (`./run_tests.sh --filter=<name>`). The full suite only once, at the end.

## Step 0: finish the repo repair, then tidy the instructions
Done already: HEAD is `feat/godot-chennai` at `dfae16e9`, and `godot-chennai/` is restored (0 diffs).
Left: about 2,550 tracked files are still missing in other folders, and 14 files under `hop-platform/`,
`hop-mobile-platform/` and `suggestions/README.md` show as modified. All 14 were checked: each is byte-identical to
the old `master` (`ddd83b34`), left over from the interrupted checkout. They hold no new edits.

1. Run `git status --porcelain`. Continue only if every line is a missing file (` D`) or one of those modified
   files. Anything else: stop and show me.
2. **I approve restoring the whole repo:** `git checkout -- .` (no other flags). Restore `chennai-open-world/` too:
   if its files stay missing, a later `git add -A` or `git commit -a` would delete the project from the branch.
3. `git status --porcelain` should now be empty. Explain anything left; don't delete untracked files.
4. If `D:/tmp-build/feat-check` still exists and is unmodified, remove it with `git worktree remove`.
5. Edit the root `CLAUDE.md` (only after step 2, or the restore would undo it). In the "# Workspace" section,
   replace the opening "Four folders are active..." sentence with: "The active project is `godot-chennai/` (the
   Madras 24/7 game), on the local branch `feat/godot-chennai`. `chennai-open-world/` is paused: don't read, run or
   change it unless the owner asks. The Hop folders are not part of the game work." Replace the
   `chennai-open-world/` bullet with "`chennai-open-world/`: paused (see above)." Change the `godot-chennai/` bullet
   from "planned ... (not started yet)" to say it is the game in active development: read
   `godot-chennai/AGENTS.md` and the top of `godot-chennai/CONTINUE_MADRAS247.md` first. Keep the Hop notes.
6. Copy this prompt over `godot-chennai/WARP_PROMPT.md`, commit it with `CLAUDE.md` (only those two files).

When a later session reads this and Step 0 is already done (clean status, `CLAUDE.md` updated), skip to the handoff.

Then read: `godot-chennai/AGENTS.md`, the top section of `godot-chennai/CONTINUE_MADRAS247.md`, and
`godot-chennai/docs/handover-2026-11-29/`. Longer notes and logs: `D:/tmp-build/fragments/<track>/`.
**To resume after a stop:** the newest entry at the top of `CONTINUE_MADRAS247.md` and `git log` say what is done.
Skills: use only the `godot-*`, `chennai-game-design` and game-technique skills in `.claude/skills/`, and only when
a task needs one. If your tool doesn't load skills, read that skill's `SKILL.md`. Don't use the Hop skills.

## Machine facts
- Before Godot, Blender or Python: `export TMP=D:/tmp-build TEMP=D:/tmp-build TMPDIR=D:/tmp-build`; give Godot a
  fresh `APPDATA` under `D:/tmp-build`. C: is nearly full.
- `godot` is on PATH; always wrap in `timeout`. Rendering works with
  `--rendering-method gl_compatibility --rendering-driver opengl3`. A full game load takes about 3 minutes.
- One heavy process at a time. Stale `slot-*` folders and `godot-import.lock` in `D:/tmp-build` (older than 90 min,
  no Godot running) can be removed. Some crashes (exit 127/139) happened at about 1.5 GB free RAM: rerun alone.
- A new `class_name` file needs `godot --headless --import`. Typed GDScript; warnings are errors.
- Verify gameplay fixes in the real game with screenshots (`tests/tools/play_shot.gd`) and look at each one.

## Work list, in priority order
1. **Bridges and ramp forks** (my top complaint: I get stuck where a ramp goes up beside a road that stays on the
   ground; a car taking the bridge and another staying below must both pass, everywhere). Notes:
   `docs/handover-2026-11-29/bridges2_handoff.md` and `bridges_handoff.md`. Left: rerun `test_bridges_driving`
   alone (last recorded 5/6, with a later fix to one check not confirmed), run the remaining probe chain with
   `--deck-ids` (sweep before/after, build cost), run the real-game check without `--fixed-fps` that AI traffic
   uses the flyovers, then export a Windows build to `D:/Madras247_TestBuild_bridges/`.
2. **Trees on roads and bus passengers** (`roadclear_handoff.md`): code written, never run. Run
   `tests/tools/road_plants_audit.gd` across the city (before numbers), fix each source until no trunk is in a
   carriageway; run `test_transit_jobs_game`: passengers boarding the bus I drive must sit. Screenshots of both.
3. **Reversing** (item 4 of `suggestions/2026-11-28-godot-night-nav-roads-carjack.md`): no automatic 180-degree
   camera swing (keep it on the LOOK hold), camera rises and looks at the ground behind, driver head turn,
   rear-view mirror (off on Low), bus mirrors and beeper, two-wheeler look back, steering wheel turns.
4. **Never-committed work.** `godot-chennai/docs/handover-2026-11-29/worktree-snapshots/` (read its README) holds
   patches from three older worktrees. Don't apply them whole: they are older than the branch. Start with
   `godot-repairs.patch`, then night-nav-carjack and vehicle-sound. Restore only features really missing from the
   branch (check with `tools/merge/lost_lines.py` and by reading each change), with a test for each. Leave the
   worktrees themselves untouched.
5. **Re-check older open items** (may already be done): controller support and theft rule tests; scenery train
   inside a building and coach doors not matching painted doors (`D:/tmp-build/fragments/coordinator/wave4/transport_defects.md`);
   movement fix and bus/train jobs never independently checked.
6. **One full test run** (`TEST_TIMEOUT=3600 ./run_tests.sh`). Known failures: `test_asset_licences` (Mixamo),
   `test_clearway` siding case (seen once, cause unknown), `test_game_vehicles` parked-car 49.2 m. Fix what is cheap.
7. Signals: one real-game screenshot to confirm the brighter unlit lenses. Add in-game credits for the CC BY
   signal models (`docs/handover-2026-11-29/signals_licences.md`).

## Only if budget remains (otherwise list as pending in the handoff)
Approved people models (veshti man first), then wiring approved vehicles, street props, transport, trees, animals
and home items; hijack, street fight and Tamil voices; tea-stall conversation; controls and buttons redesign;
title reveal; story mode (hero starts at 18); missions and sound engine. Choices are in
`docs/handover-2026-11-29/owner_decisions_2026-11-29.md`. Keep out: FES1 pongal pots, people models W1 and W2,
any paid model. Further screen-flicker work is stopped.

## Reporting
Short, plain English: what works (with test counts and screenshot paths), what failed, what you did not run,
money spent if known. Never say something works unless you ran it.
