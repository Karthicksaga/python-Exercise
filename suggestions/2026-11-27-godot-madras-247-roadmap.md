# Godot Chennai → "Madras 24/7": overnight roadmap (27 Nov 2026)

Status: in progress. The owner approved the whole plan on 27 Nov 2026 and asked for the work to run without waiting
between batches. One rule stays: no new model replaces a game model or enters the app export until the owner
has seen that batch's review page. All new models live in `godot-chennai/assets/real/` (excluded from both
Android presets).

## Decisions taken
- Vehicles keep the game's vehicle frame (front towards -Z in Godot, as `docs/vehicles.md` and
  `tests/models/model_checks.gd` require). Every other model faces glTF +Z, like the cast and the animals.
- K1 is not used. K2 is built for review only; its artist asks for credit or a permission request for animations
  and says not to resell it. The owner's instruction: a model with extra terms is replaced by another clean
  CC0/CC BY model, or by our own scripted MPV.
- O1, O2 and R3 are not used (doubtful origin).
- The app is renamed "Madras 24/7" (project name and launcher name). The Android package id stays
  `com.chennaiopenworld.godot`, so installed copies upgrade and keep their saves. Desktop user data folder: `madras247`.
- Temp, caches and build output on D: (`D:/tmp-build`, `D:/chennai-asset-src`, `D:/godot-appdata`).

## Work queue
| # | Work | Output |
|---|---|---|
| 0 | Windows test build: what fails on desktop (mouse camera, layout, keyboard, gamepad) | report + fixes list |
| F | Shared pipeline: safe unpack, licence re-check, Blender helpers, Godot shot and frame-time tools, budgets | `tools/blender/real/`, `tests/tools/real_shot.gd` |
| 1 | Vehicles (A1 B1 D1 E1 F1 H1 I1 J1 K2 L1 M1 N1 P1 Q1) | `assets/real/vehicles/`, review page |
| 2 | Street life (SHP1 CRT1 GRO1 DLY1 PWR1 RDF1 WAT1 VEG1 FRU1 CHR1 TEA1 SNK1 TIF1) | `assets/real/street/`, review page |
| 3 | Trains, aircraft, boats (LOC1 PAS1 RLP1 BUS1 PLN1 HEL1 BOT1) | `assets/real/transport/`, review page |
| 4 | Trees, flowers, plants, shore (COC1 BAN1 FRT1 FLW1 FLW5 PLT1 PLT3 SEA1 BCH1) | `assets/real/green/`, review page |
| 5 | Homes, food, culture, games (HOU1 FUR1 APL1 WEA1 TMP1 FES1 PLY1) | `assets/real/home/`, review page |
| 6 | People (MAN1 WOM1 WRK1): only if they fit our skeleton and clips | `assets/real/people/`, review page |
| 7 | Rename to Madras 24/7, logo and launcher icon, cinematic loading screen | `assets/branding/`, loading screen |
| 8 | Mission redesign: open-world mission structure instead of 21 linear stages | research + design, then build |
| 9 | Characters: realistic player and street NPCs on our skeleton | after batch 6 |
| 10 | Construction works: roadwork sites, barriers, workers, machines | after batch 2 |
| 11 | Roads: the planned road improvements | after 10 |
| 12 | Finish the owner's button design (Marina Controls Prototype, https://claude.ai/artifact/CpHAjRQXZ8HXWKuD7Ev3Ad; G-575 leftovers): CAMERA button with Chase/Bonnet/Helmet/Top-down and auto rear view, minimap as a rounded square with a turn strip and moved beside GET OUT while driving, pause as four equal plates, settings in Game/Graphics/Controls tabs (steering ring/wheel/arrows, handbrake on/off, reverse mode, left-handed mirror), full map in the same plates with layer chips and a place card | UI, tests |

| 13 | Buses and trains (owner, 27 Nov night; no conductor job). The player is either a passenger (as today) or takes a bus by force: steal any city bus (driver pulled out, passengers flee, wanted level rises) and drive it anywhere. Bus route driving is an optional SIDE MISSION on the map, e.g. Chennai Central to Tambaram, with rules: stop in the bay at every stop, doors only when stopped, dwell while people board, no skipped stops, slow near stops, timetable; pay and score. Train driving is the same kind of optional side job on the Beach–Tambaram line using `CabDrive`. Fits the mission redesign's side activities | after wave 2 (shares mission and job code) |
| 14 | End-to-end tests of every activity, played through the real game like a player: walk, every vehicle, bus ride and bus driving, conductor, train ride and train driving, fares, goods, fights and police, swimming, temple visit, home sleep, fast travel, map routes. Fix what they find, list what they cannot | last, after 13 |

All new UI (loading, title, menus) uses the same "dashboard plates" look (`src/ui/plate_style.gd`).

Each model batch: Godot photos beside the Sketchfab preview, a review page (pass/fail, triangles, size, open
problems), `run_tests.sh`, app-size cost, frame time on this PC (i5-10500H, RTX 3050 Laptop, 7.8 GB; not a phone),
`docs/handoff.md` and `docs/technical-decisions.md` updated, `assets/LICENSES.md` rows.

## Later work (out of scope tonight)
The other options on the vehicle and world-kit pages, and the "not found" items: share auto, TVS XL, TNSTC/SETC
buses, water tanker, Chennai Metro and local train, landmarks (LIC, High Court, Santhome, Valluvar Kottam, Napier
Bridge), temple tank, kattumaram, foot over-bridge, dosa/parotta/murukku, Tamil shop boards, kolam.
