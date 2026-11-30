# Godot Chennai: walking the stations and footbridges, what is still wrong

Date: 30 Nov 2026. Status: Proposed (found, not fixed). Scope: `godot-chennai/` rail layout, road
decks, pedestrian subways.

Found while writing `godot-chennai/tests/scene/test_walk_bridges_and_stairs.gd`, which
drives the player's own body over every station on the map and runs the platform crowds and the
city walkers over footbridges. The defects that were fixed are in `docs/technical-decisions.md`
G-880 to G-882. These ones were found and **not** fixed.

## 1. 72 platforms stand over another line's track (rail layout)
`StationLayout` puts each platform on its stop's `side` (`world/rail/rail.json`, a byte-for-byte copy
of the Three.js game's file, G-3). At 72 platforms another line's track runs under the deck or within
1.5 m of its edge, or another line's platform deck overlaps it. Trains of that line run through the
platform. Examples: the MRTS (Light House, Thirumayilai, Greenways Road, Perungudi, Park Town,
Kotturpuram, Puzhudivakkam, St. Thomas Mount MRTS), the Metro blue and green lines (Toll Gate to
Wimco Nagar, Alandur to the airport, Koyambedu to Ekkattuthangal, CMBT), the Sullurpeta line (Ennore,
Royapuram, Minjur, Ponneri, Gummidipundi), Tambaram to Chengalpattu, and Chennai Central's long
distance platforms. No stair can be laid out round them. 43 of the 197 station walks fail there (the
test counts them apart and fails if either number grows).

Measured: for 61 of them (a track within 1.5 m), mirroring the platform to the other side of its own
track clears it at 48.

| Option | What it takes | Trade-off |
|---|---|---|
| A. Fix the stop sides in the rail build (Three.js `tools`, then sync) | Recompute `side` from the tracks: the side away from the neighbouring track | Right at the source; needs the Three.js pipeline and the owner's OK to change the shared data |
| B. Correct `stop.side` when the Godot network loads (`RailNetwork.from_data`) where the mirrored deck is clear | About 30 lines plus tests | Fixes 48 of 61 now; doors, boarding and crowds follow `stop.side` already; the two games then disagree |
| C. Leave it | Nothing | Trains keep running through 72 platforms |

Recommended: A, with B as the stop-gap if A has to wait.

## 2. Three faults of the road decks (seen by walkers at the Anna Flyover)
- **Two carriageways one over the other.** The ramp `primary_link 230755550` (2.2–2.5 m) overlaps
  the 15 m `primary 306661710` (1.25–1.31 m), more than `DeckMeshes.SNAP` apart: walkers on the
  primary walk inside the ramp's deck (36 of 8,851 samples). Same class as Koyambedu's 0.7 m wall
  face in the CONTINUE file.
- **Open outside of a bend where two raised ways meet.** Each deck ends square at the node, so where
  the flyover changes OSM way with a bend (319588380 to 2145987290, 4.4 degrees) a wedge is open on
  the outside (0.5 m at the verge, 6.5 m up). Fix: mitre a span's end with the way it continues into
  (`DeckMeshes.normals` at span ends), with the bridge driving tests run after.
- **A hole in a ramp's deck inside its own carriageway** at a 34-degree bend of
  `primary_link 229769250` (4382.75, 3808.9), at a span or chunk boundary (11 samples).

## 3. Smaller things
- **Greenways Road MRTS** is a 3.6 m island between tracks 7.1 m apart: the two viaducts
  (`RailGeometry.DECK_WIDTH` 5.2 m) overlap and leave no room for a stair anywhere. It needs a stair
  through the deck to a concourse below (not modelled), or narrower viaducts there.
- **The viaduct has no parapet collider**: a player who drops from an MRTS platform's edge onto the
  track can walk off the viaduct's side.
- **Pedestrian subways are not in the game.** `AiArea.walking_road` leaves out tunnels, and
  `DeckMeshes._cover` builds only drivable covered roads, so mapped footway subways are neither
  drawn nor walked.
- **No train door sill to step onto.** Boarding is a scripted walk (G-331), so there is no physical
  sill to test; the platform edge to the train floor is not walked.
- **The walk test samples two mapped footbridges** (Egmore, Park) and one flyover (Anna) for the
  player and the walkers. There are 444 footway bridges and steps near stations in the data, so a
  city-wide sweep like the stations' would be the next step (about 2 minutes for the stations).
