# Godot Chennai (Madras 24/7): Fast-Mode QA Playtest, Bug List, Audio & Design Suggestions

- **Date:** 2026-11-28
- **Status:** Proposed (QA findings & design proposals; no production fixes applied yet)
- **Scope:** `godot-chennai/` — full fast-mode playthrough of all 29 strand/character missions, UI tap & layout audit at `915x412`, audio/sound telemetry, and new UI/animation design proposals on branch `local/qa-fast-playtest`.

## Summary

Automated fast-mode QA testing (`tests/tools/qa_playtest.gd`) plus targeted GDScript suites (`test_missions`: 18/18, `test_touch`: 21/21, `test_sound`: 40/40) verified that all 29 strand/character missions complete cleanly in logic, and surfaced **10 concrete UI/tap/state/engine bugs**, **audio feedback gaps**, and **visual/animation design opportunities**.

## Bugs Identified (Not Fixed Yet)

### 1. Tap, Input & State Bugs
1. **Title Menu `CONTINUE` tap did not enter `play` via synthetic viewport tap** (`src/ui/title_menu/title_menu.gd`)
   - Sending left-click / touch press+release at `continue` button's global rect center left `Main.state == &"title"`, requiring fallback `Main.play()`. Needs investigation of `TitleMenu` input/focus/overlay blocking on first frame after `enter()`.
2. **`PauseMenu` calls `get_tree()` before entering SceneTree** (`src/ui/pause_menu/pause_menu.gd:388`)
   - `_init` → `_build_settings_page` → `show_tab` → `_to_top_after_layout` calls `get_tree()` before `PauseMenu` is added to the tree, logging `ERROR: Parameter "data.tree" is null.` on every boot and in `test_touch_scroll`. Fix: guard `if not is_inside_tree(): return` before `get_tree()`.
3. **`Main.play()` transitions to `play` state while `LoadingScreen` is still visible** (`src/app/main.gd:527-546`)
   - When `TitleTour` is active, `play()` sets `state = &"play"`, `hud.visible = true`, and `_set_controls(true)` before `_wait_for_ground()` finishes streaming player chunks. The loading overlay remains visible on top while `GameLoop.clock_running` and controls are already active underneath.

### 2. UI Layout, Overlap & Text Truncation Bugs
4. **Toast overlaps Minimap** (`src/ui/mission_hud/mission_hud.gd`)
   - In `10_driving_mission.png`, `"Stage 1 complete / Morning walk · +₹50"` renders directly over the top-left of the Minimap and touches the `"ENTERING STREET"` banner.
5. **`ENTERING STREET` banner bleeds behind modal dialogs** (`src/ui/mission_hud/mission_hud.gd`)
   - In `09_jobs_board.png`, `"5TH AVENUE · 5வது நிழற்சாலை"` remains visible right behind the `"Job board"` dialog title.
6. **Pause button (`||`) sits un-dimmed above modal dim overlays** (`src/ui/pause_menu/pause_menu.gd`, `src/ui/mission_hud/mission_hud.gd`)
   - In `09_jobs_board.png`, `11_choice_dialog.png`, and `12_medals_screen.png`, the top-right `||` button renders bright above the modal dim backdrop.
7. **Severe text truncation (`...`) in Job Board and Choice dialogs** (`src/ui/mission_hud/mission_hud.gd`)
   - Job board rows truncate every description mid-word (`"Use the S..."`, `"and g..."`, `"The fare ..."`, `"Stop at ev..."`).
   - Choice dialog option 2 (`wrong-number`) truncates `"Something late..."`.
8. **Full Map top bar & layer chip overlaps** (`src/ui/minimap/full_map.gd`)
   - `"ROUTE"` and `"LAYERS"` text clips against the circular pill borders.
   - `"Drawing the map..."` status text overlaps behind `ROUTE`/`LAYERS`.
   - Redundant rail toggle: both `"Rail & Metro"` chip (bottom-left) and `"RAIL ON"` button (bottom-right) exist simultaneously.
   - Map labels (`"Thirumangalam"`, `"Anna Nagar Tower"`, `"Jawaharlal Nehru Road"`) collide with each other and with bottom-left chips.
9. **PhoneScreen row left-accent clipping** (`src/ui/phone/phone_screen.gd`)
   - Rounded corner radius + left border on `Amma and Paati` / `Selva` rows produces a thin curved arc instead of a clean vertical pill accent.

### 3. Visual, Money & Engine Cleanup Bugs
10. **Sidewalk pedestrian sideways lean** (observed in `03_play_hud.png` & `10_driving_mission.png`)
    - Standing/walking NPC on the right sidewalk leans ~20° sideways.
11. **`wrong-number` mission net money delta `-300`** (recorded in `qa_report.json`)
    - Choosing `"report"` yielded `-300` net delta in the fast-mode session; verify `MissionRunner` reward/deduction accounting when `wrong-number` completes.
12. **Exit RID / ObjectDB leaks**
    - Closing the game logs `254 ObjectDB instances` and `GLES3` mesh/material/shader RID leaks.

## Audio & Sound Capture Findings

- `test_sound` passes 40/40 (6,265 assertions).
- During the full UI + 29-mission run (`Sound.state()`):
  - `cue.chime: 57`, `cue.fanfare: 32`, `honk: 27`, `traffic_honk: 7`, `crow: 3`, `cue.fail: 2`, `cue.cash: 1`, `cue.click: 1`, `door: 1`, `horn:auto: 1`, `horn:bus: 1`, `rail_horn: 1`.
  - **Gap:** `cue.click` only fired once across all UI interactions — `PauseMenu` plates, `PhoneScreen` tabs, `FullMap` chips, `Settings` rows, and `Job board` buttons have no consistent tap audio feedback.

## New Design & Animation Suggestions

1. **Unified HUD Toast & Banner Stack (No Overlap)**
   - Move `Stage complete` / mission toasts into a dedicated top-center slot *below* `ENTERING STREET` (or queue them sequentially so `street_banner` yields when a toast appears), and hide `street_banner` + `pause_button` whenever a `MissionHud` modal dialog opens.
2. **2-Line Job Board & Choice Cards**
   - Stack title + 2-line wrapped description on the left and a compact badge (`₹900 · 3m`) + `TAKE JOB` on the right so zero descriptions truncate with `...`.
3. **Full Map Top-Bar & Chip Cleanup**
   - Give `ROUTE` and `LAYERS` pill widths (`min_width >= 84`), move `"Drawing the map..."` to a subtle bottom-center pill, and remove the duplicate `"RAIL ON"` button in favor of the `"Rail & Metro"` chip.
4. **Micro-Animations & Tactile Audio**
   - Add a 180ms `ease_out` scale/fade pop-in (`0.96 -> 1.0`) for `BriefingCard`, `PhoneScreen`, `PauseMenu` plates, and `Medals` screen (with staggered goal checkmark reveal + `cue.chime` per goal).
   - Wire `Sound.cue("click")` (and a softer `"tab"` / `"back"` variant) to all plate/tab/chip presses.

## Evidence
- Test script: [qa_playtest.gd](file:///d:/python-Exercise/godot-chennai/tests/tools/qa_playtest.gd)
- Visual & full mission report artifact: `qa_playtest_report.md` in the conversation artifact directory.
