# Decisions for docs/technical-decisions.md (bridges track, 29 Nov 2026; numbers chosen high to avoid clashes)

### G-740: Vehicles pitch with the road; the solver still cannot pitch or roll them
`RaycastVehicle` keeps its angular axis locks (no flips, predictable touch handling, G-70), but each
step `_follow_slope` sets the chassis pitch to the slope under its wheels: the height difference
between the front and rear axles' ray contacts (else the contact normals of the axle that touches;
airborne it keeps its pitch), at most 0.9 rad/s, clamped to 0.3 rad, below 0.002 rad counted as level
(the transform is then not touched, so flat-ground handling and the Three.js parity numbers are
unchanged: `test_vehicle_handling` 7/7). Why: held level on a 1:20 ramp, a bus's front corner (10 m
long, 0.15 m clearance) dug into the ramp and its driven rear wheels hung beyond their rays' reach
(the rays reach the rest length only, as Rapier's), so a bus stalled on every ramp (probe: 21 of 25
bus runs failed before). Traffic views (kinematic) pitch the same way from their climb since the last
pose (visual and their box). `RaycastVehicle.follow_ground` (static, default true) turns it off only
for before/after measurement.

### G-741: Where raised carriageways meet others, their surfaces split at the half-way line
Heights are estimated per road (G-151) and each road's deck top is flat across, so where roads
meet at a node (a street lifted to meet a flyover, a ramp foot, a ramp leaving a deck) their
carriageways overlap at different heights and the higher one's edge stood up to 0.4 m inside the
other's lanes: a car (0.30 m clearance) stopped dead (Anna Flyover north ramp at (4289, 3964), where
Mayor Sundar Rao Street was raised to 3.39 m across the ramp at 3.04 m; Anna Arch ramp foot, the
28 Nov landing bug). Now `DeckMeshes.edge_height`: a point of a raised carriageway that lies on
another drivable carriageway (raised or on the ground) whose surface there is within 0.6 m and whose
centre line is nearer takes that road's height; deck tops are split into strips of at most 2.5 m only
where that happens (`cross_of`, computed once per span per chunk and shared by the drawn surface in
`GroundMeshes.ribbon` and the colliders); no solid retaining wall or parapet where its edge lies on
another carriageway within 0.6 m; a road's carriageway ends at its end points (no disc past them).
Overlaps of more than 0.6 m are left as they are (they are data: two carriageways that cannot both
be there). Cost (27 chunks round three interchanges, desktop worker): build +15 % in total, worst
chunk 172 -> 269 ms; collider triangles +7.4 %, ground +6.7 %.
