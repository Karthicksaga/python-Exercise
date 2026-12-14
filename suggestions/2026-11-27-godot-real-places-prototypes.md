# Godot: nine "real Chennai" place prototypes with photo materials

- Date: 27 Nov 2026
- Status: Proposed; prototypes built and photographed, not in the game
- Scope: `godot-chennai/tools/blender/buildings/proto_real/` (`proto_lib.py`, `build_proto_places.py`,
  nine `place_*.py`), `godot-chennai/assets/buildings/proto_real/` (nine GLBs and atlases),
  `godot-chennai/tests/tools/proto_place_shot.gd`, `proto_in_city_shot.gd` (`--models=`)
- Follows: `2026-11-27-godot-real-buildings-prototype.md` (the Anna Nagar house and the avenue shops)

## Summary
The owner liked the two photo-textured buildings and asked for the rest of the street: tea and coffee
shops, a railway station, a park, a bus stand, a market like Koyambedu, bridges, Mahabalipuram, beach
stalls. Nine places were built with the same method (one 1024 px atlas of CC0 photo materials with the
details painted over, flat-shaded low-poly geometry built by script in Blender), photographed in the
game's Compatibility renderer, and the two smallest were dropped on free plots by the start among the
city's own buildings. Review page with every render: the artifact linked from the conversation of
27 Nov 2026 (`Chennai Place Prototypes`).

| Model | What | Footprint | Triangles |
|---|---|---|---|
| `proto_tea_kadai` | roadside tea shop: sheet roof on a yellow angle-iron frame, steel urn, copper samovar, jars, sachet strips, bananas, bench, drum | 6.8 x 4.6 m | 538 |
| `proto_coffee_mess` | Mylapore-style mess: lime wash over a green dado, collapsible grill gate, two-row board, red-oxide floor, steel tables, cashier counter, fans, wash basin | 9 x 11 m | 2,202 |
| `proto_beach_stalls` | three Marina-style stalls on sand: casuarina poles, blue and yellow tarpaulins, bajji counter, sundal cart, red chairs, menu boards, bulb strings | 20 x 10 m | 1,536 |
| `proto_market_shed` | Koyambedu-style wholesale shed: sawtooth sheet roof on concrete columns, 14 stalls with boards, produce heaps, sacks, crates, bananas, lamps, hand cart, tarpaulin and flower corner | 38 x 17 m | 5,270 |
| `proto_bus_stand` | suburban terminus: yellow gateway arch, 30 m shelter slab on round columns with bay plates, benches, railings, yellow-black kerb, enquiry block, asphalt apron | 40 x 24 m | 2,638 |
| `proto_suburban_station` | suburban station: red-and-white platform edge, tactile line, gable sheet shelter, three-row name boards, booking office, mesh footbridge, OHE portals, track pair, picket fence | 48 x 27 m | 2,626 |
| `proto_bowstring_bridge` | Napier-inspired bow-string bridge: six 23 m spans, chequered ribs and hangers, white balustrades, striped kerbs, median lamps, piers with a water line | 138 x 18 m | 5,788 |
| `proto_park` | municipal park corner: railing on a dwarf wall, gateway arch with board, paver loop, lawn, pond with fountain, pergola, benches, play corner, lamps, five trees | 36 x 30 m | 2,888 |
| `proto_shore_shrine` | Pallava-inspired granite shore shrine (an estimate, not a replica): stepped vimana on a stone platform, smaller shrine, bull-topped compound wall, boulder, casuarinas, sand | 40 x 36 m | 4,830 |

The shore shrine went through a second pass (cornices as real overhangs with pavilion boxes, block
coursing, finer weathering); its bull row alone is about 1,600 triangles and would be instanced in the game.

## How they were made
- `proto_lib.py` holds the shared vocabulary extracted from the first script: atlas painting over the
  photographs (`fit`, `tint`, `grime_bottom`, `streaks`, `board`, `grill`, `shutter`) plus the new
  pieces these places needed: cut-out textures with alpha (`railing`, `balusters`, `leaves`,
  `sachet_strips`), `produce` heaps, `crate`, `checker`; geometry primitives `cylinder`, `cone`,
  `heap`, `gable`, `lean_to`, `sweep` (arch ribs), `panel` (two-sided cut-outs), `tree`.
- One module per place (`place_<name>.py`: `NAME`, `SIZE`, `COLLISIONS`, `paint(sheet)`,
  `build(sheet, mat)`); `build_proto_places.py -- <names>` builds any subset. Four builders worked in
  parallel on separate modules; three of them kept local variants of a helper rather than edit the
  library (`_tree` without the flat canopy plate, `_sweep` with per-segment chequers, a denser
  `heap_texture`); the library's `tree` and `sweep` were then fixed the same way.
- The review tools honour the atlas alpha with alpha scissor, so grills, railings, leaves, bulb
  strings and hanging sachets are cut-outs, not geometry. `proto_place_shot.gd` frames any model
  automatically or by `--eye/--at`; `proto_in_city_shot.gd --models=name:WxD` drops it on a free plot
  (OSM and fusion-added buildings both count as occupied since this note).
- References were looked at, not copied: 25 Wikimedia Commons photographs (Koyambedu, tea stalls,
  Napier Bridge, Shore Temple and the Five Rathas, Tamil Nadu bus stands, suburban platforms,
  Semmozhi Poonga, Marina stalls, vegetable shops, Chengalpattu Junction), listed with authors and
  licences on the review page. 27 more CC0 Poly Haven photographs were added to `textures_src`
  (licence row updated).

## Evidence
Renders are not committed; regenerate with the commands below. Final sets used on the page, in
`godot-chennai/tests/out/shots/`: `tea_*.png`, `city_tea_0.png`, `page_mess_low.png`,
`proto_coffee_mess_walk.png`, `city_mess_0.png`, `city_mess_wide.png`, `page_beach_*.png`,
`page_market_*.png`, `proto_market_shed_walk.png`, `page_bus_*.png`, `proto_bus_stand_walk.png`,
`page_station_*.png`, `proto_suburban_station_rear.png`, `page_bridge_bank.png`,
`proto_bowstring_bridge_*.png`, `proto_park_*.png`, `page_park_gate.png`, `proto_shore_shrine_*.png`.

```
cd godot-chennai
blender -b --factory-startup --python tools/blender/buildings/proto_real/build_proto_places.py
godot --path . --rendering-method gl_compatibility --rendering-driver opengl3 --audio-driver Dummy \
  --resolution 1830x824 --script res://tests/tools/proto_place_shot.gd -- --model=proto_market_shed \
  --out=res://tests/out/shots/market.png --view=walk
godot --path . --rendering-method gl_compatibility --rendering-driver opengl3 --audio-driver Dummy \
  --resolution 1830x824 --script res://tests/tools/proto_in_city_shot.gd -- \
  --out=res://tests/out/shots/city.png --models=proto_tea_kadai:6.8x4.6,proto_coffee_mess:9x11
```

## What is weak (seen in the renders)
- Boards carry colour blocks where letters go (TD-18: no names until the owner decides); the game
  would add Tamil-first words from its own sign system.
- Produce heaps are ten-segment domes and read faceted within 2 m; tables, chairs and crates are
  boxes; the market tarpaulin is a flat plane; the bulb strings are thin.
- Trees are crossed cut-out panels: fine at eye level, asterisks from above.
- Upward faces in shade go blue-grey in the review tool's sky ambient (market floor, bus apron); the
  game's own environment will differ.
- The station's footbridge stairs are sloped slabs with a painted tread; the bridge has no approach
  ramps and no water; the shrine has no sculpted relief beyond paint and no sea.
- Nothing has people, vehicles or sound; nothing was seen on a phone.

## What it would take to put them in the game
1. **Landmarks first.** The bridge, the station, the bus stand, the market shed and the shrine are
   one-off places with real positions (Napier Bridge, Koyambedu, Chengalpattu, Mamallapuram, the
   suburban stations the railway already has). They fit the hero-landmark path (G-181, G-390: a GLB
   plus atlas per landmark, `StaticBody3D` with the `COL_` boxes) with a spec.json each and a place
   in `assets/landmarks/index.json`; the market shed and station would be instanced at several sites.
2. **Street furniture kit.** The tea kadai, coffee mess, beach stalls and park are types, not
   places: they belong in the detail layer (`apply_detail`) placed by rules (tea kadai by a bus stop
   or a junction, mess in a market street, stalls along the Marina sand, park on OSM `leisure=park`
   polygons with the railing following the polygon). They need LOD1 (drop the small props beyond
   40 m) and the shared atlas path proposed in the buildings note.
3. **Shared material library.** The nine atlases repeat plaster, concrete, sheet, hessian and
   asphalt; a six-to-eight atlas library (see the buildings note, point 2) would cut texture memory
   and let all of them share two or three materials.
4. **Words on boards.** When TD-18 is decided, the board regions become sign targets for the
   existing bilingual sign painter (Tamil above, English below).
5. **Verification on the phone:** draw calls and frame time at the market and on the bridge with the
   city around them, 915x412 and 1830x824, before any of this is merged.

## Open questions for the owner
- Which of the nine matter first? The suggestion is the market shed and the bridge (strong,
  recognisable), then the tea kadai and station as repeated types.
- Mamallapuram: an inspired shrine like this, or wait for a proper survey-based model with the real
  outline (the Shore Temple is a protected monument; an estimate must stay clearly labelled)?
- Photographs of your own from these places would sharpen a second pass, as with the buildings.
