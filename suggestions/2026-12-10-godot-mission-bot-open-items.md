# Godot: what the mission bot found and did not fix

Date: 10 Dec 2026
Status: Proposed
Scope: `godot-chennai/` missions and jobs (Madras 24/7)

## Summary

The new mission bot (`godot-chennai/tests/tools/mission_bot.gd`, decision G-1952) played all 54 missions, extras,
campaign missions, stories and jobs end to end, plus 8 failure paths. It found three clear bugs, which are fixed
(G-1950: the fragile-leg patient was never drawn and the marker was wrong; G-1951: share auto passengers were never
drawn). The items below are either too uncertain or too big for a small fix. Some are only notes from reading the
code, not things the bot proved.

## Open items

1. **Leave the vehicle mid-fare: the passenger disappears.** The bot saw this on `cab-ride` and `ambulance-run`.
   If you get out with a passenger aboard, the passenger is not drawn in the parked car or ambulance.
   `FareFigures._person` (`src/app/missions_layer/fare_figures.gd`) hides every stage except waiting and leaving
   when `v == null`, and `MissionsLayer` passes `driven()`, which is null while you are on foot. The job is kept
   and the marker moves to the parked vehicle, so the rules are right; only the drawing is missing.
   Fix idea: give `show_scene` the vehicle the job was started in (the marker already knows it) when `driven()` is
   null, but only for the riding stage. Otherwise people waiting at the kerb would walk to a car nobody is driving.
2. **Paati Checkup: after the place activity, the next leg needs the car, but no step says "get in".**
   (`story:paati-checkup`, step "Drive Paati home before her serial starts".) The bot walked back to the car and
   carried on. A player has to remember where they parked. Check in the running game whether the marker points at
   the car. If it does not, add an `enter` step to the story data or a vehicle marker.
3. **Bus jobs: only the current stop's riders getting off are drawn** (from reading the code; the bot does not
   check buses). Riders who are already sitting in the bus are not drawn.
4. **After a failed stage, combat state may carry over** (from reading the code). `CombatWiring` keeps `cleared`
   after a stage fails and is restarted, so a restarted "defeat" stage could count as done at once. A knock-out
   cancels jobs and restarts the stage, but does not end a story in progress. Needs a test in the real
   `CombatWiring`. The bot simulates fights, so it cannot show this.
5. **`JobRunner.cancel()` leaves `_fare_stop` and `_goods_stop` set** (minor). Nothing reads them after a cancel
   today. A later caller of `fare()` could see a stale stop.
6. **Markers on the real map.** The bot plays on flat ground. `tests/tools/mission_marker_audit.gd` (run with
   `mission_bot_all.gd --report --audit`) checks every marker against the real roads and buildings. See its section
   in `D:/tmp-build/mission_bot_report.md`; the results are summarised below.

## Evidence

- Report with per-step logs: `D:/tmp-build/mission_bot_report.md` (after) and
  `D:/tmp-build/mission_bot_report_before.md` (before). These are temporary files and not committed.
- Tests: `godot-chennai/tests/scene/test_mission_playthrough.gd`.

## What the bot cannot check

How things feel, look and sound. Real driving through the city (it moves the vehicle to each marker). Fights, police
and the train cab, which are simulated through the `combat_status` and `cab_status` hooks. Transit (bus and train)
work and flood rescue, which have their own tests (`test_transit_jobs_game`, `test_flood`).

## Marker audit results

The audit checked 141 markers and found 2 problems, both in `harmonium-thief`. The centre of "Walk to Park station"
(6822, 472) and the centre of "Take a train from Park to Chennai Egmore" (5541, 806) are inside a mapped building,
which is probably the station itself. Both are on-foot markers, so this is likely intended. Check in the running
game that the ring can be reached from the street. No vehicle marker is off the carriageway, no pick-up kerb is
inside a building or too far from its marker, and no chase or tail path leaves the roads.
