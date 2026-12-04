# Godot: ready-to-paste prompts for parallel cloud sessions (4 Dec 2026)

Status: Proposed. Credits expire 5 Dec 2026, 11:00. Push `feat/godot-chennai` first (owner approves the push), then start one cloud session per prompt, each on its own branch.

## Common preamble (paste at the top of every prompt)
Repo D:\python-Exercise (GitHub clone). Work on branch `agent/godot-<TOPIC>` created from `feat/godot-chennai`. Read `CLAUDE.md`, `godot-chennai/AGENTS.md`, the top of `godot-chennai/CONTINUE_MADRAS247.md` and the last sections of `godot-chennai/docs/handoff.md` first. Godot 4.7.2 headless, always with `timeout` and `--audio-driver Dummy`; tests via `./run_tests.sh --filter=<name>` (CI runs 4 shards). Typed GDScript, no brands or real logos, every visible string through `Tr` (en.csv + ta.csv, Tamil marked `needs native review`), every asset gets an `assets/LICENSES.md` row. Never touch `chennai-open-world/`, never merge or push to master; push only your own branch at each milestone. Do not ask questions: decide, build, test, and never weaken a test to pass it. Finish by adding a section to `godot-chennai/docs/handoff.md` (done, how tested, what is weak) and a decision number after the highest G-n.

## 1. TOPIC=test-failures
Run the full suite in 4 shards and fix every failure at its root cause. Known: 12 flyover runs (Koyambedu, Morasali Maran, Basin Bridge, Royapettah, Kodambakkam, Madhavaram), test_infra deck meshes at Kathipara, test_i18n unused keys, test_fusion draw calls, test_npc_keep_out, test_street_reactions flaky staggers, test_fast_car_into_traffic_bike. Report a before/after table.

## 2. TOPIC=street-ai
Fix the open items in `suggestions/2026-11-27-godot-street-ai-and-grounding-open-issues.md`: walkers through buildings where both verges are built over, queues stopping on zebras, vehicles overlapping while merging, no obstacle check when reversing, vehicles sinking 6-10 cm into carriageways. Use `tests/tools/ai_audit.gd` and `ground_audit.gd` before and after; add regression tests.

## 3. TOPIC=aaa-missions
Build the missions in `suggestions/2026-11-28-godot-aaa-missions-proposal.md` on the existing `src/missions` layer, with i18n, save support, minimap beacons and tests. Pure logic stays node-free.

## 4. TOPIC=animals
Wire the 22 realistic animals (G-576, `assets/animals/real/`) into the world: beaches, zoo, streets, with clips, sounds from existing assets, spawn rules from data, phone budgets (`docs/app-size.md`), tests and licence rows. Ship only the picked ones.

## 5. TOPIC=performance
Desktop is CPU-bound at 13-23 FPS. Profile traffic, pedestrian, mission and physics scripts with `tests/tools` perf scripts, fix the biggest hot paths first (measure before and after), keep behaviour tests green, and write the numbers in `docs/PERFORMANCE_BASELINE.md`.

## 6. TOPIC=monsoon-floods
New feature: monsoon puddles and flooded underpasses (use the Weather autoload and wet roads). Flooded roads slow traffic and stall bikes and autos, the player gets a warning and a re-route, the sound bed changes. Data-driven flood spots from low-lying OSM underpasses via WorldSource. Tests and i18n (Tamil first).

## 7. TOPIC=bus-conductor
New feature: bus conductor job on top of `src/transit` and the bus passengers: call stops in Tamil and English, collect fares, keep the timetable, pay by performance. Uses existing stop data and bilingual boards. Tests and i18n.

## 8. TOPIC=traffic-constable
New feature: traffic constable job: book signal-jumpers and wrong-way riders using signals and `PoliceFleet`/`Wanted`; fines, warnings, a paper-ticket HUD; the player can also be fined. Tests and i18n.

## 9. TOPIC=hijack-sequence
Animated carjack on top of the new boarding rules (`src/vehicles/boarding.gd`, `driving.gd`, `src/app/city_life/carjacking.gd`): door yank, pull, throw, get in, door shut, driver runs, fights or chases, delayed wanted level. Use existing clips and procedural poses; list any new clip needed in the handoff instead of inventing one. Tests.
