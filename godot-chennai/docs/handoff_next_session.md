# Madras 24/7: START HERE (handoff of 7 Dec 2026, 21:30)

Read this file, then `../AGENTS.md`. Open `handoff.md` (2,650 lines) only at the section named here.
The previous session is closed: **no agent can be resumed**; start fresh ones only for the task at hand.

## State
- Branch `feat/godot-chennai`, local only. **Nothing since `8fc58a8d` is committed** (about 370 changed files, a full day
  of work by many agents). First action: ask the owner to allow a WIP commit.
- Compile: 963 scripts, 0 broken (21:20). No Godot or Blender running, no lock folders in `D:/tmp-build`.
- Phone: POCO M6 Pro 5G (Android 15, Adreno 613). Disconnected at 21:20. The perf agent set `svc power stayon usb` and
  it was NOT restored: run `adb shell svc power stayon false` when it is connected.
- `adb`: `winget` platform-tools. Build and install: `tools/phone_install.ps1` (compile guard; `-NoBuild`, `-NoLog`,
  `-LogOnly`). JDK 17, SDK 34, Godot 4.7.2 templates and debug keystore are set up.

## Rules added on 7 Dec (all in `../AGENTS.md`)
- Release gates on the phone, preset Low: playable within 30 s of tap (goal 15), >= 30 FPS, APK < 400 MB, ~1.2 GB RAM.
- Phone optimisations never change desktop/High (`tests/unit/test_desktop_quality_frozen.gd`).
- Threaded model loads only through `ThreadedLoads` (engine deadlock on Vulkan, G-1153).
- Godot slots: 1 heavy (`slot-game`) + 2 light, `tools/godot_slot.sh`, per run; phone: `phone_acquire`/`phone_release`.
  The PC has 7.8 GB RAM: **run at most 2 or 3 agents**, not 10 (today's slot starvation, broken builds and rate limits
  all came from too many).

## Phone numbers (last measured, 17:39, Vulkan, Low, start spot)
| | Start of day | 17:39 |
|---|---|---|
| Game speed | x0.58-0.75 (slow motion) | x1.00 |
| Frame | 48-100+ ms | 38-43 ms (23-26 FPS), now GPU-bound (~36 ms GPU) |
| Title shown | never (froze) | ~44 s |
| APK | 1.39 GB (would not install) | ~280 MB |
Script cost per frame by system (ms): MissionsLayer 12.7, CityWorld 11.0, CityLife 8.7, Player 5.4, CombatWiring 3.5.

**In the tree but NOT on the phone:** brake fix for 30 Hz physics (without it the phone's braking distance is double).
Install a fresh build first.

## What is done, and how well it is verified
| Work | Verified | Not verified / left |
|---|---|---|
| Loading freeze + sign textures (G-1152/1153) | on the phone | |
| 30 Hz physics Low/Medium, animation budget, shadow cut, paused backdrop (G-1260…) | phone (speed, FPS) | brake fix on phone; MissionsLayer per-frame rebuild not fixed |
| Load time: packed start data (`src/game_world/boot_pack.gd`, `tools/boot_pack/`) | **nothing: agent died mid-edit of `main.gd`** | review, run the builder, packed==computed test, APK size, phone timing |
| Driver's view + hands, truck seats, ground paving, building overlaps, flicker (part) | tests + screenshots | phone look |
| Dead NPCs stay dead, police crew damage, NPCs not walking into cars (G-1160…) | headless tests | in-game look |
| Knocked out / hospital, busted / station, opening (G-1170…) | tests + screenshots | real city, phone |
| Blast kills player, car disappears, cheap fire (G-1320…) | tests + screenshots | phone FPS; traffic drivers do not get out; burn damage while seated does nothing |
| Punch reach, reactions, combo, hit-stop (G-1300…) | tests + screenshots | phone feel |
| Kerb Stripe theme, settings tabs without scrolling, title, pause SAVES plate | tests (agent died before final report) | screenshots not reviewed by anyone; owner wants: plain rectangles, no scrolling, "Madras 24/7" brand top right |
| HUD: PAUSE in the far corner, minimap beside it (G-1270) | layout test, `test_pause_tap` passes | screenshots, phone ("pause does not work" was reported on an older build) |
| Controller tuning/remap/glyphs, no-scroll pages | tests + screenshots | real gamepad |
| Save slots + screen (G-1163) | tests, hooks wired | phone |
| Bus route board + in-bus stop strip (G-1326) | route tests | layout fix at 640x320 not re-run, no screenshots |
| Walkers/jams/`test_npc_keep_out`, lethal hits >= 50 km/h (G-1280…) | keep_out now passes | agent died on the head-on squeeze: read its `handoff.md` section |
| Rear camera off by default on Android | `test_control_settings` | phone |
| Seating fixes (head through roof, bike/auto hands), `tests/scene/test_seating.gd` | partly: **leaves `unit/test_driver_view`, `scene/test_driver_view`, `test_vehicle_catalog` failing** | finish: update expectations or fix data; screenshots |
| Motion-capture gaits, jump, getting in/out of cars (G-1370, G-1371; `mixamo_moves.glb`, `tools/blender/bake_mixamo_moves.py`, `MoveClips`, `BoardClips`) | headless tests (`test_movement`, `test_boarding`, `test_board_clips`, `test_asset_licences`), contact sheets of getting in/out | phone look and frame time; carjacked drivers' `car_pulled_*` clips not wired; NPC drivers still appear/vanish (no clip use outside the player). Rebaked 8 Dec: calm idle, arms at the sides (G-1372, `test_unarmed_hands_hang_at_the_sides`) |

## Test sweep (261 runs, `tests/out/sweep/`, taken while agents were still editing)
- **Real failures to fix:** `test_driver_view` (unit and scene) and `test_vehicle_catalog` (seat data changed: auto and
  saloon hip heights), `test_boot::test_loads_then_title_then_play`, `test_walk_bridges_and_stairs` (old).
- **Exit code 139 on most full-game tests:** a segfault at process teardown AFTER "0 failed" (checked on
  `test_combat_main`). Not yet explained; find out whether `ThreadedLoads`/worker threads are joined on exit.
- **Unclassified (rc=127):** `test_i18n`, `test_i18n_layout`, `test_culture_layout`: re-run.

## Next, in this order (one or two agents)
1. Compile check, ask to commit, install on the phone, restore stayon, read `[boot]`/`[perf]` (check the renderer line:
   BootGuard silently falls back to GL after hung starts).
2. Fix the red tests above.
3. FPS to 30: MissionsLayer per-frame work, then CityWorld/CityLife; GPU (render scale, blob shadows). Plan and sources:
   `../../suggestions/2026-12-07-godot-mobile-performance-architecture.md`.
4. Load time: verify or redo the boot pack; first ring as ground + roads + box buildings; streaming by travel mode
   (G-1155, design only). The owner wants never-blank chunks and no white roads.
5. Review screenshots of the new menus and HUD with the owner on the phone.

## Waiting for the owner (recommended option first)
- Vehicle enter/exit/theft: `../../suggestions/2026-12-07-godot-enter-exit-vehicles.md` (A: quick by default, full the
  first time). The owner asked for a **prototype page**; it was not built yet. Its two `*_PLACEHOLDER` sections are
  unfilled.
- Start places: `../../suggestions/2026-12-07-godot-start-and-respawn-places.md` (arrive by train at Egmore). Not built.
- Two-tier plan (desktop full quality, phone "Lite"): proposed in chat, treated as accepted unless the owner says not.

## References
- UI prototype (approved look): https://claude.ai/artifact/Cc61XxCJh1zYfAU86UWde2
- Owner's bug screenshots: `D:\python-Exercise\BugScreenShot\`
- Owner chores from 6 Dec: `git push` (see `handoff.md`), delete `D:\scratch-lift`.

## Blender MCP fails to start
Windows refuses to run `C:\AI-Tools\mcp-for-blender\.venv\Scripts\mcp-for-blender.exe` ("Permission denied"); the venv's
`python.exe` runs and imports the server. Point the MCP entry at Python (see the chat of 7 Dec for the two commands).
Blender itself: `C:\Program Files\Blender Foundation\Blender 5.3\blender.exe` (PATH has only `~/bin/blender.cmd`).
