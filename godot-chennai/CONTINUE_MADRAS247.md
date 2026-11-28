# Continue the Madras 24/7 overnight work (handoff, 28 Nov 2026)

Read first: `godot-chennai/AGENTS.md`, `godot-chennai/BUILD_PROPS_PROMPT.md` (the original brief),
`suggestions/2026-11-27-godot-madras-247-roadmap.md` (the full plan, tasks 0–14), and
`D:/tmp-build/fragments/` (every agent's handoff, decision and licence notes, not yet merged into the docs).

## Ground rules (unchanged)
- Work in `D:/python-Exercise`, branch `feat/godot-chennai`. Nothing is committed: commit only when the owner asks.
  Never discard others' uncommitted work. Don't touch `C:/Users/karthick/Desktop/*`; no `git worktree prune/repair`.
- C: is almost full: `export TMP=D:/tmp-build TEMP=D:/tmp-build TMPDIR=D:/tmp-build` before Blender, Godot or Python.
- Several agents at once: use the slot locks (mkdir dirs in `D:/tmp-build`: `slot-game` + `godot-import.lock` for
  run_tests/imports/exports/full-game runs; `slot-blender-1/2`; `slot-godot-1/2`). Delete stale ones (older than 90 min) first.
- Full test runs need `TEST_TIMEOUT=3600` on this PC. Baseline before tonight: 898 ok / 4 FAIL (asset_licences Mixamo,
  fusion draw calls, culture temple, asset_budget; the last is now fixed by G-602).
- New models live only in `assets/real/` (excluded from every export). Nothing replaces a game model until the owner
  approves that batch's review page.
- Owner decisions already taken: vehicles face -Z (game vehicle frame), other props glTF +Z; K1 never used; K2 not used
  (artist's extra terms) — the scripted `mpv_scripted` (K_ALT) replaces it; O1/O2/R3 not used; app name "Madras 24/7",
  package id unchanged; no conductor job; bus driving = steal a bus or an optional side mission; train driving = optional
  side mission; mission redesign decisions M1–M5 = the design doc's defaults.

## Done tonight
- Baseline checks: Godot 4.7.2 and Blender 5.3 run from D:. 52 of 54 picks downloaded and unpacked to
  `D:/chennai-asset-src/<id>/`. TMP1 and WRK1 not downloaded (Sketchfab rate limit and DNS drops):
  `python godot-chennai/tools/assets/fetch_picks.py D:/chennai-asset-cache --max-mb 500 --keep-free-gb 20 TMP1 WRK1`
  (token: the 32-hex key in the root `APIKEY`, as `SKETCHFAB_TOKEN`, never printed), then `tools/assets/unpack_picks.py`.
- Shared pipeline: `tools/assets/unpack_picks.py`, `check_picks.py`, `tools/blender/real/` (common.py, budgets.json,
  README.md, one build script per batch), `tests/tools/real_shot.gd`, `real_perf.gd`. Licence check:
  `D:/tmp-build/fragments/foundation/licence_check.md`.
- Batches 1–6 built, checked by an independent agent, fixed once; review pages (private) are listed in
  `D:/tmp-build/fragments/coordinator/baseline.md`. Results: vehicles 9/6, street 28/2, transport 4/3, green 12/1,
  home 8 pass + FES1 needs owner + TMP1 missing, people 0/3.
- Windows test build (batch 0): templates in `D:/godot-appdata` (export with `APPDATA=D:/godot-appdata`), preset
  "Windows Desktop", right-button mouse look and key hints added (test_desktop_input). Report in the wave-2 result.
- Rename to Madras 24/7, logo (default `a_gopuram_split`), launcher icons in both Android presets, cinematic loading
  screen (G-577). Fragment: `D:/tmp-build/fragments/brand/`.
- Missions redesign: design `suggestions/2026-11-27-godot-mission-redesign.md`; phases 0–2 built (graph, open strands,
  contacts, briefing card, phone, time windows, SKIP), G-590..G-596.
- Export data fix (G-600..G-602): `data/.gdignore` removed (exports shipped no `res://data` files, the APK included),
  `.gdignore` only on raw/landmarks/rail/boundary, test_export_data, test_asset_budget only checks shipped files.
  Checked: no blocking defects.

## Stopped by the usage limit (resume these first)
Wave 3 workflow script: `C:/Users/karthick/.claude/projects/d--python-Exercise/300bfb6e-b0e1-454d-b384-01e33a048a8e/workflows/scripts/madras-wave3-wf_eaed50a0-129.js`
(run `wf_eaed50a0-129`; same session only). In a new session, re-brief agents from the TASKS in that file. The four
builders stopped mid-work: inspect `git status` / `git diff` and `D:/tmp-build/fragments/<name>/` and continue, don't restart:
1. **controls** (G-605..G-614): desktop leftovers (pad B pauses; second Esc goes to title; window 1280x720 override;
   governor drops to Low after load; M/J keys) + the owner's button design leftovers (CAMERA views, minimap square +
   turn strip, pause as plates incl. PHONE, settings tabs with Controls tab and wheel/arrow steering, full map plates).
   Prototype: `suggestions/2026-11-27-godot-buttons-beach-prototype.html`.
2. **transit** (G-615..G-624): steal a bus (TAKE OVER, driver out, passengers flee, wanted up); bus route side mission
   (e.g. Central–Tambaram or the longest well-mapped route; stop in bay, doors when stopped, dwell, no skipped stops,
   timetable, pay/medal); train side mission on Beach–Tambaram with CabDrive.
3. **movement** (G-625..G-634): Movement Lab findings (walk 1.4 m/s, jog/sprint blend, CC0 Quaternius UAL clips for
   punches/hits/knockdown/jump/sit/phone/carry, pedestrians' measured clip speed); no Mixamo.
4. **works** (G-635..G-644): construction sites on real roads (original scripted props, AI routes around), and the
   planned road improvements found in the docs.

## Then
- Task 14: end-to-end tests of every activity through the real game (walk, every vehicle, bus ride/steal/route job,
  train ride/job, fares, goods, fights and police, swim, temple, home sleep, fast travel, map routes); fix or list.
- Full `TEST_TIMEOUT=3600 ./run_tests.sh` with the slot locks; compare with the baseline.
- Merge the fragments into `assets/LICENSES.md` (rows only for models that entered the repo), `docs/handoff.md`,
  `docs/technical-decisions.md`; add the README rows for the two suggestion files tonight.
- Follow-ups: port the mackerel and beach_pony fixes into `tools/blender/animals/build_real_animals.py`; loco texture
  budget conflict (budgets.json 1024 vs vehicles.md 512); game still renders Chennai Central near-black at night;
  `test_touch_scroll` pause-menu taps failed during parallel edits (re-check); WOM1 face visible on the people page.
- Final summary for the owner with all review links and what needs their decision.
