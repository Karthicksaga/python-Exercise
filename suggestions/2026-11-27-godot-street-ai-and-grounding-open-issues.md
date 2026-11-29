# Godot Chennai: open issues after the street AI and grounding fix

- Date: 27 Nov 2026
- Status: Proposed
- Scope: `godot-chennai/`. What was built is in `docs/technical-decisions.md` G-530 to G-533 and
  `reports/street_ai_grounding_2026-11-27.md`.

## Summary
Left open after fixing floating and sinking pedestrians, the start junction's jam, walkers on
carriageways and in buildings, and the parked car on the zebra. Numbers are from
`tests/tools/ai_audit.gd` (five game minutes at the start) and `tests/tools/ground_audit.gd`.

## Evidence and recommendations
1. **Phone check, first.** Everything here was measured headless and on a desktop GPU (Windows,
   Compatibility renderer). Export an APK and look at the start, the crossing in front of the
   player and a bus stop. The walker and crowd heights add one `GroundSurface.height_at` per
   figure per 20 cm moved (a segment query over the layout); measure the frame on the phone.
2. **Walkers through buildings where both verges are built over** (about 49 agent-seconds in
   five minutes, a stretch near (67–78, 128–146) m): the side choice falls back to habit when
   neither verge is free. A walker could cross to the far side of the street, or the walk graph
   could drop stretches with no free verge at all (`RoadGraph.build` with a `solid` test).
3. **Pavement crowd beside a raised road** stands on the ground under the deck's edge; under a
   flyover that is right, beside a ramp foot it can look odd. `CrowdField._pavement_spots` could
   skip spots within the deck's width where its height is above 0.5 m.
4. **One vehicle queued on a zebra 150 m from the player** for a minute (at a stop line beyond
   it). The box rule covers junctions; a zebra before a stop line of the next junction is not
   protected the same way. Extend `_junction_gate`'s room check to crossings.
5. **Reversing passers.** A vehicle stopped nose-to-tail behind an obstacle backs up 2 m to get
   round it. Nothing checks behind it: a vehicle queued within 2 m would be touched (the queue
   keeps 1.8 m). Give the reverse an obstacle check behind, or honk and wait when queued.
6. **Vehicles overlap briefly while merging** (31 of 9,000 steps, pairs at 3–6 m/s near
   (10, −59) m): a junction with no signals where two arms join at a shallow angle. Worth a look
   with the audit's `--probe`.
7. **Zebra stripes and road paint** are drawn 1–3.4 cm above the carriageway; feet on them are
   placed on the carriageway (the drawn ground ignores paint). Fine for feet; a dropped weapon or
   a small prop on a stripe would show it.
8. **Full test suite on Windows** still not run end to end here (the previous note stands); the
   AI unit tests, the ground tests and the scene tests touching traffic, people, vehicles and
   platforms were run (see the report).
9. **Vehicles on carriageways sink 6–10 cm** (tyres on the physics plane under a carriageway
   drawn above it), as before this work; traffic views and the player's vehicle alike. A
   `GroundSurface` lift for traffic views would be cheap (one query per view per step); the
   player's vehicle is physics and would need the chassis offset instead.

## Open questions
- Should walkers cross to the other side of a street when their own verge ends in a building,
  as people do, or is turning back enough?
