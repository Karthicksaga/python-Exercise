# Building the Sketchfab picks (batch agents)

The 54 owner-approved picks are listed in `tools/assets/sketchfab_picks.json`. This folder turns
them into phone-ready GLBs and manifests, in the way the realistic animals were built (G-576).
Before every Blender, Godot or Python command:
`export TMP=D:/tmp-build TEMP=D:/tmp-build TMPDIR=D:/tmp-build`. For Godot, also set `APPDATA=$(mktemp -d -p D:/tmp-build)`.

| File | What it does |
|---|---|
| `tools/assets/unpack_picks.py` | Safely unpacks `D:/chennai-asset-cache/<id>/model.zip` into `D:/chennai-asset-src/<id>/` (the untouched originals stay there) |
| `tools/assets/check_picks.py` | Re-checks licence and origin through the public API and saves `D:/chennai-asset-src/<id>/preview.jpg` |
| `common.py` | Blender helpers, plus plain-Python modes (`texsheet`, `repack`, `glbinfo`) |
| `example_build.py` | A complete worked build (pick L1). Copy it for each batch |
| `vehicles_rework.py` | Owner-approved vehicle rework (28 Nov): hand-made far LODs from boxes and tubes coloured from the LOD0 (`far`), atlas bake to at most 4 materials (`atlas`), the D1 levelled, remeshed and baked source (`d1clean`). `vehicles.py` calls it itself |
| `budgets.json` | Triangles per LOD, texture size and LOD distances per kind, plus `picks_to_kinds` |
| `tests/tools/real_shot.gd` | Review sheet: 4 renders in the Compatibility renderer beside the Sketchfab preview |
| `tests/tools/real_perf.gd` | N copies in a grid, 600 frames: mean and p95 frame time, draw calls |

## 1. Source and licence
```sh
python -I tools/assets/unpack_picks.py            # idempotent; prints a JSON summary; [ids...] for some
python -I -X utf8 tools/assets/check_picks.py --out-dir D:/tmp-build/fragments/<you>   # only if the coordinator asks
```
Verdicts from 27 Nov 2026 are in `D:/tmp-build/fragments/foundation/licence_check.md`.
- **K1: do not build** (the owner excluded it).
- **K2: needs the owner** (the artist asks not to resell it, and to be asked or credited).
- Everything else passes. A real brand in a name (Suzuki, Toyota, Tata, Bajaj/Pulsar, Activa, Bolero, Airbus, Conion)
  means the model must be debranded.

## 2. Look before you build
```sh
blender -b --factory-startup --python tools/blender/real/common.py -- inspect L1 --json D:/tmp-build/<you>/L1.json
python -I tools/blender/real/common.py texsheet D:/chennai-asset-src/L1 D:/tmp-build/<you>/L1_tex.png
```
`inspect` lists objects with triangles, materials, world bounds, skinning and shape keys, then every texture with its
pixel size and role (base, normal, orm, emission) and the actions. `texsheet` puts every texture into one PNG with a
10 % grid. **Open it and look** for logos, badges, lettering, number plates, insignia and faces. Read the
coordinates of anything you need to erase off the grid: fractions from the top left.
The preview (`D:/chennai-asset-src/<id>/preview.jpg`) shows which way the model faces.

## 3. Build (copy `example_build.py`)
Typical order, with all helpers from `common.py` (`import common as c`):
```python
c.reset(); c.import_gltf("L1")                    # bind_pose=False for FBX-converted rigs
c.delete_matching(r"ground|plane|backdrop")       # keep_only / delete_matching / delete_faces_by_material
c.paint_rect("Material_1_baseColor.jpeg", (0.44, 0.33, 0.57, 0.60), mode="border")  # 'border' | 'smear' | 'color'
c.apply_transforms()                              # bake Sketchfab's nested, scaled empties (static meshes)
c.orient(c.axis_towards(r"grille"), kind="vehicle")   # or orient("+x", kind="prop"); rotate("X", 90) if it lies down
c.scale_to(3.80, "length")                        # length (Y after orient) | width | height | max
c.ground(); c.apply_transforms()
c.join(name="Body"); c.weld()                     # one mesh = fewer draw calls (skinned meshes stay apart)
size = c.size_m(); collision = [c.collision_box()]    # or collision_cylinder(objs, z_max) for trunks and poles
c.cap_textures(tmp, base_px=512, data_px=512)     # ALWAYS after paint_rect: it saves the edited pixels
lods = c.lod_chain(out / "goods_mini", [12000, 3000, 600], tmp)   # writes name.glb, name_lod1.glb, name_lod2.glb
c.write_manifest(out / "goods_mini.json", "goods_mini", "L1", "goods_carrier", size, lods, collision)
```
Run it: `blender -b --factory-startup --python <your_build>.py -- D:/tmp-build/real/<id>`.
Only one Blender at a time (7.8 GB RAM). M1 (an Indian truck, 416 MB unpacked) and SEA1 (104 MB) are heavy: build them alone.

- **Frames.** `kind="vehicle"` puts the front at Blender +Y, which is Godot -Z (docs/vehicles.md). `kind="prop"` puts it at
  Blender -Y, which is glTF +Z (the cast and the animals). `axis_towards` guesses the front from a part, but always
  check it on the review sheet.
- **Export.** `export_glb` and `lod_chain` re-encode the images with Pillow through the system Python, because
  Godot 4.7 cannot read Blender 5.3's JPEGs. Set `CHENNAI_PYTHON` if `python` on PATH lacks Pillow.
  The triangle counts in the manifest are read from the written GLB.
- **LODs.** Each LOD after LOD0 aims for at most half the triangles of the one before, even when the source is
  already under budget. A LOD that is still too heavy usually needs parts deleted (interior, engine, underside), not
  more decimation.
- **Manifest.** It holds `size_m`, `lods[]` (file, triangles, bytes, textures), `collision[]` (boxes or cylinders in the
  glTF/Godot frame), `credit` (from `source.json`), `credit_line`, `source_id` and `ai_generated` (FLW5, PLT3 and MAN1
  are Meshy-generated). Add `lod_distances_m` from `budgets.json`, and the vehicle fields from docs/vehicles.md (wheels,
  seats, paints) when a model is drivable.
- **Draw calls are the real cost.** L1 has 11 materials, so 400 copies of its 599-triangle LOD2 came to 8,013 draw
  calls (7.6 ms mean on an RTX 3050). For anything placed in numbers, delete or merge materials, using one texture
  atlas where you can. `common.py` does not bake atlases yet.

## 4. Review and measure
```sh
APPDATA=$(mktemp -d -p D:/tmp-build) timeout 180 godot --path . --rendering-method gl_compatibility \
  --rendering-driver opengl3 --audio-driver Dummy --resolution 640x480 --script res://tests/tools/real_shot.gd -- \
  --glb=D:/tmp-build/real/L1/goods_mini.glb --id=L1 --facing=vehicle --out=D:/tmp-build/shots/L1.png
APPDATA=$(mktemp -d -p D:/tmp-build) timeout 300 godot --path . --rendering-method gl_compatibility \
  --rendering-driver opengl3 --audio-driver Dummy --resolution 1280x720 --script res://tests/tools/real_perf.gd -- \
  --glbs=D:/tmp-build/real/L1/goods_mini.glb,D:/tmp-build/real/L1/goods_mini_lod1.glb --count=100
```
Both tools load GLBs at run time (GLTFDocument), so neither needs an import step or the import lock. Look at
every sheet before you report: is the front correct, is the model on the ground at the size of the 1.7 m post, are the
textures present, and are all logos gone? The perf numbers come from this PC (desktop GPU), not from a phone.

## 5. Into the game (only when the coordinator says so)
GLBs go in `assets/<area>/real/`. Do not run `godot --import` without holding the lock (see the shared rules). Write
LICENSES.md rows and doc text as fragments in `D:/tmp-build/fragments/<you>/`, not into the shared files.
