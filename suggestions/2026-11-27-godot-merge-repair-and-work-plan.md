# Godot Chennai: merge repair report and parallel work plan

- **Date:** 27 Nov 2026
- **Status:** Repairs done in the working tree (uncommitted); the work plan is Proposed
- **Scope:** `godot-chennai/` on `feat/godot-chennai` (head `5c31c31c`), after the agent branches were force-merged

## 1. Summary

The forced merges compiled on nobody's machine: about 70 parse errors cascaded through vehicles, every
menu, the maps and `main.gd`, so the game could not start. Worse, several merges resolved conflicts by
keeping one side, which removed whole features **without any error**: the bus layer and the culture
layer were never created, temple peace zones stopped working, and the Metro was handled as an ordinary
train. All of that is repaired: every script compiles (564, 0 broken), and every line the merges dropped
has been reviewed and either restored or confirmed superseded by newer code.

Test result on the repaired tree: **TEST_RESULT_PLACEHOLDER**

## 2. What the merges broke, and the repair

### Compile errors (the game could not start)
| File | Cause | Repair |
|---|---|---|
| `src/ui/touch_scroll/touch_scroll.gd` | half-applied rename (`at` declared, `global` used) | fixui version |
| `src/vehicles/traffic/traffic_vehicle_view.gd`, `src/app/combat_wiring/police_wiring.gd` | transit's `with_doors` and combat's `own_paint` both added as the third parameter of `make()` | both parameters; police passes `own_paint` |
| `src/ui/pause_menu/pause_menu.gd`, `src/app/main.gd` | `opened`/`closed` signals and `set_credit` call dropped | restored (the OSM credit shows inside the pause panel again) |
| `src/ui/rail_hud/rail_hud.gd`, `rail_hud_style.gd` | action row, vigilance HOLD handle and `hold_button()` dropped (`handle` was null: entering a cab would crash) | restored, with the translated labels kept |
| `src/ui/mission_hud/mission_hud.gd` | `literal` parameter dropped from `_button()` | restored |
| `src/app/culture_wiring/prop_mesh.gd` | two different classes named `PropMesh` (homes and culture) | culture's renamed `TemplePropMesh` |
| `src/ui/title_menu/title_menu.gd`, `tests/unit/test_fusion.gd` | fusion's dataset credits dropped (Microsoft CDLA, Google, Overture must be credited) | `others` parameter after `sounds`; new key `about.buildings` |
| `src/ui/minimap/full_map.gd`, `src/app/missions_layer/missions_layer.gd` | the local map prototype and the rail agent's map work both drew railway, Metro and labels; the merge kept the prototype and dropped the rail half | merged: rail data (`MapRail`/`MapCity`, tested, overlap-free labels) is primary; the prototype's parks, water, route line and tap-to-route are drawn on top; its railway, Metro and labels are the fallback when the rail data is absent; its layer switches also hide the rail drawing |

### Silent losses (no error, feature gone)
| Feature | What was lost | Repair |
|---|---|---|
| Buses (G-210…G-219, G-520) | `_add_transit()` gone: route buses, riding, boarding, stations never started | restored in `_add_play()` |
| Culture (G-480…G-489) | `_add_culture()` never called: journal, temple visit, swimming dead | restored in `_add_play()` |
| Peace zones (G-481) | `StreetReactions.peace` gone, so crimes were reported inside temples | restored, covering combat's `report_crime` path too |
| Metro (G-460…G-468) | BOARD THE METRO, Metro ticket toast, "goes underground" refusal and ride end | restored in `railway.gd`, `rail_rules.gd` |
| Metro fare | money checked against the ₹5 train fare, charged ₹20 | checks the line's own fare |
| GET OUT (G-494, owner's request) | the words pill replaced by the old round X | restored, translatable (`ctl.get_out`) |
| Train driving tip | "Keep HOLD pressed while moving" | added to `rail.driving_to` (both languages) |
| ACTION dimming (homes) | button not dimmed when BUY is unaffordable | restored |
| Language | "MAP" and "GO INSIDE" back to English literals | keys restored |

### Housekeeping
- `godot-chennai/.gitattributes` pins LF. With `core.autocrlf=true`, 1,541 files had CRLF on disk: the
  landmark-hash and i18n tests failed on Windows only, and every Godot re-import showed ~520 phantom
  changes. `tools/i18n/review_table.py` now writes LF on Windows too.
- Decisions: duplicated headings removed (G-340, the perf section); transit's boarding decision moved
  from G-220 (held by fusion) to **G-520**.
- `export_presets.cfg` lists `data/geo/*.json` like the other data folders (JSON ships as a resource
  anyway; this is for consistency).
- New tool `godot-chennai/tools/merge/lost_lines.py`: lists code a merge dropped. It found every silent
  loss above; run it after each merge (section 5).

## 3. Owner decisions (blocking or shaping work)
1. **Mixamo in the new NPC** (`be8159a8`, `assets/people/chennai_v2/`). G-100 (24 Nov, the owner: "the
   whole game must be open") replaced every Mixamo clip with CC0 ones; `test_no_asset_cites_mixamo` fails.
   Recommendation: retarget the NPC onto the CC0 Universal Animation Library clips the cast pipeline already
   uses, and keep the raw FBX out of git. The same commit adds ~85 MB of `.blend`/`.fbx` sources to the
   repository (plus untracked `.blend1` backups); recommend moving sources out of git or to Git LFS.
2. Tamil: who reviews the ~855 machine-Tamil strings; the release flag `tamil_reviewed_only`.
3. Sound recordings for auto, bike, bus, horns, trains and combat cues (licence, or the owner records them).
4. Culture: peace-zone list, Marina swimming, second place of worship, bicycle and boat (G-488, G-489).
5. Home price scale (0.05 proposed); TD-18 names for hospital and police labels.
6. Owner photos (landmarks, roads, buses) for the hero models and colour families.
7. Play plan and APK budget (`.aab` and asset packs; forecast 173–371 MB).
8. Scope: aviation (flight, airport) and rings beyond Chengalpattu–Pulicat.
9. Vulkan or GL Compatibility on the Adreno 613 (the owner tries both builds).

## 4. Work packages for parallel agents

Each package owns a set of folders; no two packages edit the same source file. Shared files
(`src/app/main.gd`, `project.godot`, `assets/i18n/*.csv`, `assets/LICENSES.md`, `docs/*.md`) take
small additive edits only: catalog keys under the package's own prefix, one wiring call in `main.gd`,
docs appended in the package's own section. Agent types follow `godot-chennai/docs/MODEL_SELECTION.md`.

| WP | Agent type | Owns | Work (engineering only) |
|---|---|---|---|
| 1 Rail and transit | `godot-complex` | `src/rail/`, `src/transit/`, `src/app/railway/`, `src/app/transit_layer/` | Replace the `TrainService` stub with the railway's trains; four-car rakes; express boarding at Central; rail text (`RailText`) into the catalogs under `rail.*`; verify mission stages 18–19 (`by_train`) |
| 2 Traffic and police AI | `godot-complex` | `src/ai/`, `src/vehicles/traffic/`, `src/app/city_life/`, `src/combat/`, `src/app/combat_wiring/` | Brake and indicator lights; traffic reacting to hits; police cars steering round traffic; enemy colliders and a ground ray on decks; the carjacked driver's exit and crime toast; crowd spots respecting buildings; wire `CultureWiring.allow_violence` and `HomesLayer.wanted_stars` to the live Wanted |
| 3 Performance root causes | `godot-complex` | `src/game_engine/` except `city/` and `trees/`, `src/physics/`, `src/app/perf/` | Loading deadlock (one mutex, ~4 in 20 launches); the 244 ms first-play frame; Jolt mesh shapes built on the main thread; objects leaked at exit (267 on the owner's desktop run, 27 Nov); benchmark per-segment traffic reset; **physics interpolation**: `common/physics_interpolation=true` arrived project-wide in `c90b0523` without a decision (the handoff still says off). Decide it, record a G-n, and audit every node moved outside the physics step (camera, vehicles, people, MultiMeshes). Crash effects, hit puffs and the building pack are already opted out |
| 4 Buildings, flicker, trees | `godot-complex` | `src/game_engine/city/`, `src/game_engine/trees/`, `assets/buildings/` | Review and finish `agent/godot-flicker` (4 WIP commits, unmerged); the open z-fighting items in `reports/rendering_stability_audit.md`; tree cross-fade and first-sort hitch. Coordinate with the other session working on `ground_meshes.gd` |
| 5 UI and controls | `godot-standard` | `src/ui/` except `rail_hud/`, `src/app/title_wiring/` | NEW GAME confirmation; "Central" resolving to "Evening Bazaar"; corner minimap hidden at 640x320; replayed tap pressing on release; homes BUY/ENTER in English only; two-line SETTINGS rows overflowing at 915x412; about 50 developer strings and `UiStrings` into the catalogs |
| 6 Docs refresh | `godot-light` | `docs/`, `reports/` | Mark the stale claims listed in section 6 as superseded; bring `progress.md` and the session handover up to date after WPs 1–5 report |

Not engineering-only (wait for section 3): the NPC animations, recordings, Tamil review, culture
features, hero landmarks, aviation, the APK plan.

## 5. Merge protocol (so this does not happen again)
1. One branch per package, `agent/godot-<wp>`, from the repaired `feat/godot-chennai`.
2. The coordinator merges **one package at a time**. A conflict is resolved by combining both sides,
   never by taking one; if the coordinator cannot tell how, the owning agent resolves it.
3. After each merge, before pushing: compile check (`./run_tests.sh --filter=__none__` must report
   `broken: 0`), the full suite, then `python3 godot-chennai/tools/merge/lost_lines.py <previous head> HEAD WORKTREE`;
   every line it lists is restored or explained in the merge commit.
4. Only one Godot test run per checkout at a time (they share `tests/out/` and `.godot/`); parallel
   agents use worktrees.

## 6. Stale claims (do not plan from these)
`docs/REPOSITORY_AUDIT.md` says combat is not wired and Overture fusion is not implemented: both are
on the branch (`main.gd` `_add_combat`; merge `9fc6b485`). Its MotionBlur debt is stale. `handoff.md`
notes that no Wanted exists are superseded by the combat section; `progress.md` lines on the player
not being in the game flow and the seated pose are stale. `DEVELOPMENT_ROADMAP.md` P4 lists combat and
fusion as pending; both are done.

## 7. Evidence
- Merge analysis: merges `7ff4dda2`, `9fc6b485`, `8929ec37`, `b06d68ad`, `5b61fd84`, `68f46253`,
  `5aa5a168`, `ca7f35a9`, `4c43058c`, `4f6c1e30` on the integration line.
- Open-work inventory compiled from `docs/handoff.md`, `docs/progress.md`, `docs/SESSION_HANDOVER.md`,
  `reports/*.md` (about 75 items; the engineering ones are grouped in section 4).
