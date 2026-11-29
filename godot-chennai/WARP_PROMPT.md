# Task: finish the Madras 24/7 game (Godot 4.7.2) within a $90 budget

You are taking over from another agent, on the same Windows laptop (7.8 GB RAM). Repo: `D:/python-Exercise`,
project: `godot-chennai/`.
This file is also committed on the branch as `godot-chennai/WARP_PROMPT.md`, in one commit on top of the handover
commit `d6212da3` that adds only this file. So the branch tip is that commit, not `d6212da3`.

## Update (29 Nov, later)
The owner asked for everything to be pushed to `origin/master`, so origin's master holds this branch. The local
`master` is still stale and checked out; keep working on `feat/godot-chennai`. The "never push" rule below still
applies to you unless the owner asks. The handover commit now has later commits on top (this prompt, and patches of
never-committed worktree changes in `godot-chennai/docs/handover-2026-11-29/worktree-snapshots/`; read its README,
and use `godot-repairs.patch` for work item 4). In Step 0, `godot-chennai/WARP_PROMPT.md` on disk may differ from
the branch; the branch copy wins.

## Hard rules
- Work only on the local branch **`feat/godot-chennai`** (handover commit `d6212da3`). Never work on, check out or
  merge into `master`; it does not have this work. **Never push** to any remote.
- Decide product questions yourself (take the recommended option). Ask me first only for: destructive git or file
  commands, spending money, doubtful asset licences, child-safety rules, or publishing anything.
- Never use `git clean`, `git stash` or `--force`. Never delete or edit `C:/Users/karthick/Desktop/wt-godot-repairs`
  or any other worktree.
- The file `APIKEY` holds a Sketchfab token: pass it only as `SKETCHFAB_TOKEN`, never print, write or commit it.
- No real brands, insignia, number plates or likenesses. Children are never placed where they can be hurt.

## Budget: $90 total
- **Work strictly in the order below.** One agent at a time, no parallel agents, no polling loops.
- Commit locally after each finished step, so a stop loses nothing.
- After each step, add 5 lines to the top of `godot-chennai/CONTINUE_MADRAS247.md` (done, tests, left), then
  report what you spent (or ask me to check Warp's usage page) before starting the next one.
- When about $80 is spent, stop new work, update the handoff, commit.
- Don't read generated folders (`.godot/`, `tests/out/`, `evidence/`) or load large logs whole; grep them.
- Run filtered tests (`./run_tests.sh --filter=<name>`). The full suite only once, at the end.

## Step 0: repair the repo (do this first)
An interrupted `git checkout` left the repo half-switched: HEAD is `master`, the index is out of step, and many
folders under `godot-chennai/` are missing from disk. The full work is safe in `d6212da3`.
Read `D:/tmp-build/RECOVERY-1902.md`. Then:
1. Back up first: copy `.github/workflows/hop.yml`, `.github/workflows/hop-mobile.yml`, `.gitignore` and
   `CLAUDE.md` into a new folder `D:/tmp-build/backup-root-files/`. The first three differ from `master` and may
   hold edits that are not committed (the earlier comparison was not conclusive). The recovery note predates this.
2. Backups already exist: `D:/tmp-build/backup-godot-chennai-1902/` and `D:/tmp-build/aside-1902/`.
3. Check for running Godot processes. Show me any you find before stopping them.
4. The fix is `git reset --mixed feat/godot-chennai`, then restore missing tracked files under `godot-chennai/`
   from the branch. The previous agent's permission check blocked this reset, so **show me the commands and wait
   for my yes.** Before restoring anything else, show me how each of the three backed-up files differs from the branch.
5. Done when `git branch --show-current` is `feat/godot-chennai` and every remaining `git status` line is explained.
   Remove the temporary worktree `D:/tmp-build/feat-check` with `git worktree remove` if it is unmodified.

Then read: `godot-chennai/AGENTS.md`, the top section of `godot-chennai/CONTINUE_MADRAS247.md`, and
`godot-chennai/docs/handover-2026-11-29/`. Longer notes and logs: `D:/tmp-build/fragments/<track>/`.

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
4. **C: drive lines.** `C:/Users/karthick/Desktop/wt-godot-repairs` (read only) has uncommitted 27 Nov edits with
   lines the branch lacks (about 250 by a plain line diff; `D:/tmp-build/repairs-vs-feat.txt` lists the files).
   Many may simply be older code. Check with `tools/merge/lost_lines.py` plus a reading of each hunk; restore only
   features that really are missing, with a test for each.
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
