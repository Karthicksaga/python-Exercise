# Gameplay video analysis and ground flicker fix, 27 Nov 2026

## Recording
| | |
|---|---|
| File | `Downloads/WhatsApp Video 2026-11-26 at 11.02.00 PM.mp4` (only video there; not modified) |
| Size, length | 58.37 MB, 119.47 s |
| Picture | 1280×576 H.264, variable frame rate, 2,680 frames (about 22.4 a second on average; longest gap 187 ms) |
| Content | Android phone, Low preset. 0–12.5 s menus, 14–111 s play, 111–115 s pause, from about 115 s the phone's home screen |
| Build | Phone clock reads 12:43 on 26 Nov. `f92bd1bc` (26 Nov 21:02), which fixes several defects seen here, is later |

`reports/rendering_stability_audit.md` (`f92bd1bc`) already audits a recording of the same
length and frame count. This report only adds what it did not cover, and says which of the
defects seen here it claims to have fixed.

## Method and coverage
- FFmpeg was installed with winget as asked, but **Windows Smart App Control blocks its unsigned
  DLLs** (CodeIntegrity events 3033 and 3077). The setting was left on. Frames were decoded with
  headless Chrome instead (seek, draw to a canvas, JPEG).
- **2 frames a second: 239 frames, 0.0–119.0 s. All 239 were looked at**, as labelled contact
  sheets at half size, a few also at full size.
- **10 frames a second: 190 frames** extracted for seven stretches (25.0–27.6, 53–56, 79.5–82.5,
  86–89, 97.5–100.5, 108–111, 109.6–111 s). **56 of them were looked at** (from 25.0, 53.0, 86.0,
  98.3, 108.8 and 109.6 s).
- The other native frames were not looked at. Defects shorter than 0.5 s may be missing outside
  those stretches.
- Frame `frame_NNNNN.jpg` is at (NNNNN − 1) / 2 seconds.

## Issues
| # | Time (s) | Frame | Seen | Severity | Status |
|---|---|---|---|---|---|
| 1 | 25.0–26.5, 80.0–80.5, 86.0–86.7, others | `a_00001`–`a_00016`, `frame_00161`/`00162`, `d_00001`–`d_00008` | Strip beside the footpath flips between red, striped and pale | High | **Fixed** (desktop GPU; phone unverified) |
| 2 | not clearly visible | found by measurement | Roads of different surfaces crossing in one plane | Medium | **Fixed** (geometry only) |
| 3 | about 97, 109.6–110.2 | `g_00001`–`g_00007` | Flat-topped bare trunk; limbs appear in one frame | Medium | `f92bd1bc` added LOD1 limbs and removed dead trees from avenues. UNVERIFIED here |
| 4 | 48–49.5, 56–57.5, 98.3–98.6 | `frame_00097`–`00100`, `00114`–`00116` | Camera passes through crowns and trunks; poles fill the view | Medium | `f92bd1bc` changed camera handling of trees. UNVERIFIED; leaf cards have no collider |
| 5 | 29.5–31.5 | `frame_00060`–`00064` | Bougainvillea is a hard-edged blob the player runs through | Low | `f92bd1bc` rebuilt the model; walking through is intended there. UNVERIFIED |
| 6 | 98.3–98.6 | `e_00009`–`e_00012` | Lamp post seems to have a white gap: it is the waypoint distance label drawn over it | Low | Open |
| 7 | 68–94 | `frame_00138`–`00188` | Smoke stays at the crashed bike, also over the rider after remounting | Low | Not investigated (may be intended damage smoke) |
| 8 | 10.5–12.0 | `frame_00022`–`00025` | Title SETTINGS: buttons of uneven width, last one cut off by the scroll edge | Low | Open |
| 9 | 2.0–5.0 (pause menu) | `frame_00005` | The game reports 24 fps, worst 91 ms, GPU-bound, on Low | High | Open |

No building flicker or building popping was recognised in the frames looked at. The crashes at
15 s and 56 s, riders lying for a few seconds and pedestrians knocked over at 96.5 s look like
the designed crash behaviour. No separate road gap, missing mesh, traffic AI or shadow defect
was confirmed. Camera jitter cannot be judged reliably from a recording at this frame rate.

## Issues 1 and 2: root cause
`GroundMeshes` draws a chunk's flat layers as one mesh, separated only by height. Two textures at
one height have no depth order.

- A separately mapped OSM `footway` (pale paving) was drawn at `Y_VERGE` = 0.035, the height of
  the arterial's own laterite verge, and often lies on top of it.
- All roads of one class used one height whatever their surface (fresh tar, worn, concrete, mud).
- Ribbon joint discs lay only 1 mm below their ribbon, close to other layers.

Measured on the real chunk meshes of nine cells round the route (level triangles overlapping
within 0.5 mm that sample different textures):

| | Before | After |
|---|---|---|
| Footway over verge | 956.5 m² | 0 |
| Road surface over road surface | about 689 m² | 0 |
| Ruts, road marks | about 8 m² | 0 |
| Footpath slab and kerb over itself (left) | 23.7 m² | 23.7 m² |
| Paint over paint (left) | 4.2 m² | 4.2 m² |
| **Total** | **1,681.4 m²** | **27.9 m²** |

## Fix (`src/game_engine/city/ground_meshes.gd`)
- Footways at their own height, `Y_FOOTWAY` = 0.043, so the mapped paving shows over the verge.
- `road_y`: a height for each class and surface, 2 mm apart, 0.060–0.082. Class still comes first.
- Soil lips 0.085, ruts 0.088 (tar tracks 1 mm above mud ruts), road marks about 0.092 with a
  small lift by texture; paint stays at 0.098.
- Speed breakers drawn from 0.083; their collision triangles are unchanged.
- Joint discs 0.3 mm below their ribbon.

Raised (deck) road surfaces are unchanged. No colliders, textures or draw calls changed.

Where a footway covers the verge, the strip is now **always pale**. Before, it was red or pale
from one frame to the next.

## Verification
**Regression test** `tests/unit/test_ground_layers.gd`: failed on the old code (1,653.5 m²;
it skips same-texture and paint pairs), passes with the fix (under 1 m²).

**GPU render** (Godot 4.7.2, Forward Mobile, Vulkan, RTX 3050 laptop; ground mesh only, camera
moved in 12 steps of 17 cm; red pixels counted on the near right of the picture):

| View (world x, z) | Before | After |
|---|---|---|
| −352, 5 (footway on verge) | 0 at most steps, about 17,000 at steps 7, 9 and 12 | 0 at all steps |
| −262, 9 (footway on verge) | about 16,000 or 0, switching five times | 0 at all steps |
| −102, 15 (control: verge only) | 16,243 rising smoothly to 17,569 | identical |

**Tests** (Windows, headless, `SKIP_IMPORT=1`):

| Run | Result |
|---|---|
| Baseline, full suite, before the change | Hit the 40 min timeout in the scene tests. Up to there 844 passed, 5 failed. Late in the log, `SCRIPT ERROR`s from `people_pool.gd:68` and `sole_set.gd:134` |
| All unit tests after the change | 777 tests, 775 passed, 2 failed, 0 script errors. No unit test that passed before fails now |

**Scene tests after the change** (run one file at a time, after another session repaired the
font and metro model imports; the tree then also held its one-line `building_pack.gd` change):
`driving`, `decks_driving`, `road_feel`, `crash_ejection`, `city_streaming`,
`city_environment`, `player`, `vehicle_handling`, `game_vehicles`, `boot`: 61 tests, 60 passed,
0 script errors. The failure, `test_game_vehicles::test_day_night_rain_and_pause` (game clock:
expected 17.75, got 18.10), also happens with the old `ground_meshes.gd` (18.15). The other
scene test files were not run after the change. That session reports that the Tamil glyph test
passes since the re-import; it was not rerun here.

The two unit failures were in the baseline: `test_no_asset_cites_mixamo` (a Mixamo row in
`assets/LICENSES.md`) and `test_tamil_glyphs_are_in_the_fonts` (half-written font imports in
`.godot/`). The baseline's three scene failures were `test_benchmark_run`,
`test_main_thread_budget_under_cpu_load` (a known timing flake, see the handoff) and
`test_combat_in_the_real_game`; their causes were not investigated.

The tree under test also held another session's uncommitted merge repairs.

## Not verified
- **The Android phone** (the recording's device). The render check is on a desktop GPU with the
  ground alone, not the full game or the Low preset's 65% resolution.
- A before and after of frame rate on the phone. None is expected: the mesh has the same triangles.
- Issues 3–5 (fixed or changed by `f92bd1bc` before this work).

## Building geometry
A like scan of the building meshes (not MultiMesh pack buildings; planes within 2 mm, different
colour or tile) found about 49 m² of overlapping roofs, 32 m² of undersides and 3 m² of wall
tops in the nine cells. `roof_bias` in `building_meshes.gd` is a random ±2 cm per building, so
some overlapping footprints still land together. Not changed.
