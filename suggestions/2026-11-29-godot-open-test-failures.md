# Godot Chennai: the test failures left after the 29 Nov work list

Date: 29 Nov 2026. Status: Proposed. Scope: `godot-chennai/` tests that still fail after work list items 1-7
(the cloud session's full run, `TEST_TIMEOUT=3600 ./run_tests.sh`, plus the files it did not reach, run one by one).

## Summary
Four failures are left. None comes from this session's changes; each needs a decision or an asset rather than a
code fix, so they are listed here instead of patched around.

| Test | What fails | Why | Recommendation |
|---|---|---|---|
| `unit/test_asset_licences.gd::test_no_asset_cites_mixamo` | `assets/LICENSES.md` row for `assets/people/chennai_v2/chennai_male.glb` says "animations downloaded via Mixamo" | The male NPC really carries Mixamo clips; the rule is that no shipped asset may | Retarget the CC0 Quaternius UAL clips (already used for movement, G-625..) onto `chennai_male` and rewrite the row; do not just delete the word |
| `scene/test_game_vehicles.gd::test_parked_car_board_drive_get_out_and_crash_ejection` | "parked 49.2 m from the start" | The nearest parked car is past the test's reach; known before this session | Decide whether the start spot or the parking density changed on purpose, then move the limit or the car |
| `scene/test_menu_touch.gd::test_every_menu_row_takes_a_finger_tap_at_phone_scale` | "a finger drag scrolls the list (0 px)" on the pause menu | The pause menu is now equal plates that never scroll (owner, `test_controls_marina`); this older test still expects a scrolling list | Owner's call which rule stands; then update the other test |
| `tools/audio/test_audio_files.py` (Python) | `bed.sea rms_db -28.87 != -17.0` | The sea bed's file was replaced in 0baa85bc without re-measuring its manifest metrics | Re-run the importer's measure for `bed.sea` (`tools/audio/import_recordings.py --only bed.sea`) and check the level by ear |

## Evidence
- Full-run log and per-file runs: the session's scratch logs (not in the repository); the lines above are quoted from them.
- `godot-chennai/CONTINUE_MADRAS247.md`, the update for items 5-7.

## Open questions
- Mixamo: replace the clips now, or hide `chennai_male` from the cast until replaced?
- Pause menu: plates (current) or a scrolling list?
