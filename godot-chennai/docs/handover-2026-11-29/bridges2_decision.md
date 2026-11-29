# Decisions for docs/technical-decisions.md (bridges track, round 2, 29 Nov 2026; G-760..G-769)

### G-760: A ramp starts climbing where it leaves the road it forks from
OpenStreetMap draws a fork (or a landing) as two centre lines leaving one node a few degrees apart,
so for 10 to 60 m their carriageways lie on top of each other. The height rule (G-151) starts a
ramp climbing at that node at 1 in 20, so inside the shared stretch the ramp's surface stood 0.6
to 3 m above the other road's lanes and its retaining wall ran diagonally across them: the player
on the ground road (or up the ramp, near the ground road's edge) drove into it, while traffic,
which does not collide, went through it (owner, 29 Nov 2026: "I take the bridge, an NPC goes down
the road; that should happen in parallel, but I'm stuck"). G-741's half-way split only covers
differences under 0.6 m.
`ForkHeights` (src/game_world/infra), run once per tile on the road pieces as they are read
(`RegionalWorldSource.tile_roads`), so the drawn surface, the colliders, the traffic and the
walkers all read the same heights: for every pair of drivable roads leaving one node within 40
degrees, the one whose height changes (the climber) is held within 0.35 m of the other while
their carriageways (plus a 0.3 m parapet) overlap, and climbs at most 1 in 12 from there (a
second pass at 1 in 8 for short ramps whose far end is too near); both ends of a changed run keep
their heights where they join another road or the next piece. Inside 0.35 m the two surfaces meet
at the half-way line with no wall (G-741), and the ramp's wall stands only once the ramp is beside
the other road. Left alone: pairs that overlap for more than 100 m (two roads mapped side by side)
or where one is more than 3 m over the other (a deck over the road).
Measured (probe `--mode=forks`, all 47 tiles): 1,156 fork and landing pairs; surfaces more than
0.6 m apart where the carriageways overlap: 119 before, 20 after (the 20 are short ways pinned
at both ends, listed by the probe). Cost: the pair search is at most 223 ms for the largest tile
(13,000 road pieces, desktop), once per 10 km tile on the reader's thread.
