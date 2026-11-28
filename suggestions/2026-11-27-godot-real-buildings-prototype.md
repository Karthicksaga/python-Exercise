# Godot: two "real Chennai" building prototypes with photo materials

- Date: 27 Nov 2026
- Status: Proposed; prototype built and photographed, not in the game
- Scope: `godot-chennai/assets/buildings/proto_real/`, `tools/blender/buildings/proto_real/`,
  `tests/tools/proto_building_shot.gd`, `tests/tools/proto_in_city_shot.gd`

## Summary
The owner finds the city's buildings boxy and asked whether open sources could make them real. There
is no open dataset of real Chennai geometry a game may use (Google's photorealistic tiles forbid
caching and offline use; no CC-BY Chennai landmark models were found). What can be done is photo
materials plus eye-level detail. Two prototypes were built to show it:

- **Anna Nagar independent house** (1990s, two storeys, 14 x 22 m plot): compound wall with a green
  steel gate and name-plate pillar, car porch with a tiled lean-to, front verandah on square columns,
  chajja sunshades, steel window grills, staircase tower, black overhead tank, AC units, parapet with a
  pierced band, lime-washed plaster with an ochre plinth and damp staining.
- **Avenue shop block** (three storeys, 12 x 18 m): four shops with rolling shutters (two down, two
  half open showing goods), hand-painted boards (generic colour fields, no names), a balcony run with
  grills and washing, flats with chajjas above, exposed brick with a plaster patch on the side, two
  tanks, a hoarding frame and rust streaks.

Materials are CC0 photographs from Poly Haven (plaster, concrete, brick, clay tiles, sheet metal,
shutter, planks) composed into one 1024 px atlas per building by the build script, with grime, grills,
boards and shutters painted over them in numpy. Nothing is a real house or shop; everything is
estimated from how these streets look. Reference photographs were not available in this session
(no imagery token; Mapillary is share-alike and reference-only); the owner's own street photographs
would sharpen the next pass.

## Evidence
Rendered on the desktop Compatibility renderer (not committed; regenerate with the commands below):
- `tests/out/shots/proto_street.png`, `proto_low.png`, `proto_rear.png`: both models alone.
- `tests/out/shots/proto_city_0.png`, `proto_city_1.png`, `proto_city_wide.png`: placed on free plots
  beside the start (house at (20.15, 24.5), shops at (20.15, 94.5), facing 5th Avenue) among the
  city's own buildings.

```
blender -b --factory-startup --python tools/blender/buildings/proto_real/build_proto_real.py
godot --path . --rendering-method gl_compatibility --rendering-driver opengl3 --audio-driver Dummy \
  --resolution 1830x824 --script res://tests/tools/proto_building_shot.gd -- res://tests/out/shots/proto_street.png street 16.5
godot --path . --rendering-method gl_compatibility --rendering-driver opengl3 --audio-driver Dummy \
  --resolution 1830x824 --script res://tests/tools/proto_in_city_shot.gd -- --out=res://tests/out/shots/proto_city.png
```

Budgets: 882 and 526 triangles (hero LOD0 budget is 6,000); one 1024 px atlas each (about 0.9 MB as
PNG, VRAM-compressed on import). Godot's runtime glTF loader refused embedded JPEG textures, so the
GLBs carry no image and the atlas is applied as a material, as the hero landmarks do (G-390).

## What it would take to put this in the game
1. **Pack with atlases.** The 100-archetype pack renders with one shared vertex-colour material
   (`BuildingPack`, `kit.materials.landmark`). Give the pack a second material path: archetypes that
   carry an atlas keep it (one material per atlas, still batched per archetype by `MultiMesh`). The two
   prototypes become archetypes with their footprint classes; `map_buildings.py` assigns them.
2. **A Chennai material library.** Six to eight 512 px photo atlases (plaster cream, plaster yellow,
   painted concrete, brick, tile, sheet, shutter row, board row) shared by many archetypes, so the
   texture memory stays under a few MB; the existing archetypes get UVs onto them in the kit.
3. **Detail layer** on the existing archetypes with the same tricks as here: grills and chajjas as
   texture plus a 10 cm slab, tanks, AC units, compound walls and gates, boards. Instanced; the phone
   budget (230 to 300 draw calls, 300k triangles at the densest street) is not threatened by two
   materials more.
4. **Neighbourhood palettes.** The area atlas already names the look per district; the kit should read
   it (plaster colour, roof, grill style) so Mylapore, T. Nagar and Anna Nagar differ.
5. **Reference discipline.** A folder of the owner's own photographs per neighbourhood, used to tune
   the kit; no imagery with share-alike or map-provider terms as texture.

## Open questions for the owner
- Do these two read as Chennai to you? Which details matter most (grills, boards, tanks, compound
  walls, staining)?
- Photographs: can you supply a few streets of Anna Nagar, Mylapore and T. Nagar at eye level?
- Priority against the other open work (phone profiling, missions, night lighting)?
