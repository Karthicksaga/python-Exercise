# Madras 24/7: what is left from the list of 11 Dec 2026

1. **Doors on ten car models.** They have no separate door leaf, so getting in shows no opening door (G-1964). Cutting
   the leaf out of each model fixes it; about half a day.
2. **Invisible wall in front of some houses.** Pack houses are solid at their mapped outline, and up to half of a
   drawn wall stands more than 0.3 m behind it (`collision_audit`, start). Building the collider from the drawn house
   fixes it; needs a frame-time check.
3. **Traffic piled round the start hatchback** (owner's screenshots). Not reproduced: four simulated minutes there gave
   no overlaps (`ai_audit`). A fight, wreck or carjacked car in the junction is the likely trigger; needs a recording of
   the minute before.
4. **Ten pairs of overlapping buildings** near the start (of 1,903), where two map squares meet.
