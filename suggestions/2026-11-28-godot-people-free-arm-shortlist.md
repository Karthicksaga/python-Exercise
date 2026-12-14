# Godot Chennai: free-arm people shortlist (Sketchfab) and the police model retry

- Date: 28 Nov 2026 (revised the same day after an independent check)
- Status: Proposed. Waiting for the owner's approval; nothing has been downloaded except WRK1 (already approved
  for a retry).
- Scope: `godot-chennai/assets/people/` (the cast, G-10 to G-19) and `tools/blender/real/people.py`
  (the Batch 6 fit to the cast skeleton). Owner decisions P1 to P3 of 28 Nov 2026.
- Thumbnails: `D:/tmp-build/people/shortlist/thumbs/<uid>.jpg` and `D:/tmp-build/people/shortlist/extra/thumbs/<uid>.jpg`.
  Contact sheets: `D:/tmp-build/people/shortlist/sheet_0.png` to `sheet_4.png`, `extra/sheet_0.png`, plus larger
  crops in `zoom_a.png`, `zoom_b.png`, `extra/zoom_extra.png`, `extra/zoom_police.png` and `extra/zoom_kept.png`.
- Search data: `D:/tmp-build/people/shortlist/candidates_main.json` and `candidates_w.json` hold 2,404 unique search hits.
  `details.json` and `extra/details.json` hold the full description and tags of the 63 models looked at closely.
  `artists/artists.json` lists every public upload of each shortlisted artist (the likeness check below).

## Summary
Batch 6 failed because all three people (MAN1, WOM1, WRK1) had arms fused to their clothes, so the cast clips tore
them. The owner asked for free-arm models next: A-pose or T-pose, arms clear of the body, and feet modelled.

**How the search was done**
- 98 queries (78 general, 20 more for women) through the Sketchfab public search API: downloadable models,
  licence `by` or `cc0`, sorted by likes.
  The queries covered Indian and South Asian dress, workers, police, A/T-pose, rigged and scanned people.
- Hits tagged NoAI, celebrities, actors, children and stylised figures were dropped.
- I looked at the thumbnails of 63 models and read their full descriptions.
- **Artist check (G-664):** for every shortlisted model I listed all of the artist's public uploads
  (`D:/tmp-build/people/shortlist/tools/artists.py`, 440 models across 12 artists). Six candidates come from artists
  who also upload real actors, a cricketer-politician or Adobe Fuse characters. They are moved to a separate
  "Blocked" table below: under G-664 they need an explicit owner waiver.
- A web search (4 queries, 3 pages read) looked beyond Sketchfab: itch.io, OpenGameArt, Quaternius, CGTrader,
  TurboSquid. It found one more usable model (X1, below). Everything else Indian was paid with a royalty-free or
  "no AI" licence, not CC0 or CC BY.
- **12 models are cleared** below (men, women, police, workers) plus **6 blocked** ones for the owner's call.
- No model is perfect. Each one needs at least one fix: a retexture, insignia painted out, or a face check after download.

**Retry of the police model (WRK1)**
- It downloaded on the first try. Its arms are free (T-pose).
- It still fails, mainly on provenance (see the WRK1 section).

**Hard limits found during the search**
- Clean free CC-BY realistic women in a saree or salwar with free arms are rarer than the first draft said: the two
  best (W1, W2) come from artists who upload actor likenesses. The cleared women are W3 (needs a retexture), W4 and
  W5 (both untextured).
- No free realistic Chennai worker (lungi, banian, head towel) in A/T-pose turned up. The closest are K2 (a
  bare-chested labourer in work trousers) and K1 (overalls). AI "lungi" models are cartoons or have fused arms.
- Ready-made Tamil Nadu police uniforms all carry real insignia. The only cleared police base is P2 (plain US-style
  officer), which needs the badges painted out and a khaki recolour.

## Cleared shortlist
"Arms free" means arms clear of the torso in the rest pose (T or A). Triangle counts are Sketchfab's. Every model will
be decimated to the cast budget (`tools/blender/real/budgets.json`, kind `person`): 9.7k triangles LOD0, 3.4k LOD1,
two 512 px textures.

Every artist below was checked: none of their other public uploads is a real actor, celebrity or politician.

### Men

| # | Model | Artist | Licence | Triangles | Pose | Arms free | Feet | Clothing | Risks | Thumbnail |
|---|---|---|---|---|---|---|---|---|---|---|
| M8 | [Indian Man In Dhoti](https://sketchfab.com/3d-models/indian-man-in-dhoti-54b9e050d0d6424b848a04bec02a85d0) | anandmohan662 | CC BY 4.0 | 21,604 | A-pose, "rigged ... for game" | yes, clear gap | yes, black shoes | blue half-rolled shirt, white veshti with a gold border (the everyday Chennai look) | new in this revision; semi-realistic, not photo-real; the veshti is a tube skirt (needs the skirt treatment, see Open questions); description repeats one line, no origin detail; 5 x 1024 px, 0.7 MB | `D:/tmp-build/people/shortlist/extra/thumbs/54b9e050d0d6424b848a04bec02a85d0.jpg` |
| M1 | [Dhoti-Clad Man in Traditional Indian Attire](https://sketchfab.com/3d-models/dhoti-clad-man-in-traditional-indian-attire-052dff295ffa40a69628d9960c0580c9) | ravitejareddy9381 | CC BY 4.0 | 22,777 | A-pose (arms ~10 deg off the body) | yes, narrow gap | yes, barefoot | white half-sleeve shirt, white veshti tied dhoti-style (legs split) | AI (Meshy; all 12 of the artist's uploads are Meshy): one closed surface, so check the armpit gap in Blender; **face check needed**: Meshy image-to-3D can start from a photo of a real person, so treat the face like any likeness risk; 3 x 2048 px | `D:/tmp-build/people/shortlist/thumbs/052dff295ffa40a69628d9960c0580c9.jpg` |
| M2 | [Pakistani salwar kameez man 1](https://sketchfab.com/3d-models/pakistani-salwar-kameez-man-1-b093d6b3e9b044c28017e08ae6c1c4a1) | Chenzoss | CC BY 4.0 | 19,274 | T-pose | yes | yes, barefoot | long kurta and loose pyjama (reads as a Chennai Muslim man in festive dress, or a kurta-wearing elder) | no description; the artist is a mass uploader (240 models, many AI-looking), so check the mesh for AI artefacts; pattern on the kurta is North Indian, so recolour it plain; 1 x 2048 px | `D:/tmp-build/people/shortlist/thumbs/b093d6b3e9b044c28017e08ae6c1c4a1.jpg` |
| M3 | [pakistani salwar kameez man with beard](https://sketchfab.com/3d-models/pakistani-salwar-kameez-man-with-beard-1b71eb6103884cc291aa79013137bb01) | Chenzoss | CC BY 4.0 | 18,365 | T-pose | yes | yes | plain kurta and pyjama, beard | same artist and build as M2 (one fit covers both) | `D:/tmp-build/people/shortlist/thumbs/1b71eb6103884cc291aa79013137bb01.jpg` |
| M6 | [Indian Old man walking](https://sketchfab.com/3d-models/indian-old-man-walking-e70a140ad4334c2e8648ac78d61545b3) | anandmohan662 | CC BY 4.0 | 10,617 | rigged walk clip (no rest-pose preview) | **unknown**: the only thumbnail is mid-walk with the arms swinging; the rest pose must be checked after download | yes, slippers | white kurta and pyjama, bald old man | low detail (low poly, 4 x 1024 px) | `D:/tmp-build/people/shortlist/thumbs/e70a140ad4334c2e8648ac78d61545b3.jpg` |
| M7 | [Casual Male Character](https://sketchfab.com/3d-models/casual-male-character-6e68044877804a219791fe5b30a9a9c5) | atomizr | CC BY 4.0 | 26,714 | T-pose | yes | yes, sneakers | long-sleeve shirt and jeans | pale skin and a shaved head (retint the skin texture); probably AI-made (not labelled), so check after download; the artist's other uploads include game fan art (FNAF), not people likenesses; 3 x 4096 px | `D:/tmp-build/people/shortlist/thumbs/6e68044877804a219791fe5b30a9a9c5.jpg` |
| X1 | [Ravi](https://oudarya.itch.io/ravi) (itch.io, found by web search) | oudarya | CC0 | not stated (118 MB download) | rigged; previews are posed (sitting), rest pose not stated | yes (rigged, separate limbs in the posed previews) | yes, shoes and barefoot | light-blue shirt and jeans, Indian man, photo-real | **not free: minimum price $5**, so the owner must buy it; "No generative AI was used"; face and rest pose to check after purchase | `D:/tmp-build/people/shortlist/web/ravi_sheet.png` |

### Women

| # | Model | Artist | Licence | Triangles | Pose | Arms free | Feet | Clothing | Risks | Thumbnail |
|---|---|---|---|---|---|---|---|---|---|---|
| W3 | [Indian women](https://sketchfab.com/3d-models/indian-women-c8ae4057c6904a248ad0b185170cbe45) | Sorojithaldar98 | CC BY 4.0 | 120,681 | T-pose, "with bone" | yes | yes, just visible under the saree | pink cotton saree with a teal border | sunglasses and green hair (retexture); tags "gangster", "girl" are only labels, the figure reads as an adult woman; tube skirt (skirt treatment); 15 x 1024 px | `D:/tmp-build/people/shortlist/thumbs/c8ae4057c6904a248ad0b185170cbe45.jpg` |
| W4 | [character female](https://sketchfab.com/3d-models/character-female-3b57a18074a04837a05f01bf0804a1df) | sq55979 | CC BY 4.0 | 56,836 | T-pose, rigged (1 clip) | yes | yes (bare feet below the hem) | saree draped over the shoulder | **untextured** (we would paint the saree, skin and hair); no description; tube skirt | `D:/tmp-build/people/shortlist/thumbs/3b57a18074a04837a05f01bf0804a1df.jpg` |
| W5 | [old women character](https://sketchfab.com/3d-models/old-women-character-67bff3effab544f39847ef3d75932319) | sq55979 | CC BY 4.0 | 235,712 | T-pose | yes | yes | old woman, saree with a separate blouse mesh beside her | new in this revision; **untextured**; very dense (decimate hard); tube skirt | `D:/tmp-build/people/shortlist/extra/thumbs/67bff3effab544f39847ef3d75932319.jpg` |

### Police constable

| # | Model | Artist | Licence | Triangles | Pose | Arms free | Feet | Clothing | Risks | Thumbnail |
|---|---|---|---|---|---|---|---|---|---|---|
| P2 | [Police 3D Model](https://sketchfab.com/3d-models/police-3d-model-c02d07f380f74bd485a4820f0f5f7541) | aayushbhattarai | CC BY 4.0 | 31,020 | T-pose | yes | yes, boots | dark US-style uniform, peaked cap, tie | US badge and cap badge must be removed; recolour to khaki and drop the tie; bearded; the artist also uploads a "Peaky Blinders style" costume and a Moon Knight creature (TV-show fan items; no actor face found, but check the face); 3 x 2048 px | `D:/tmp-build/people/shortlist/thumbs/c02d07f380f74bd485a4820f0f5f7541.jpg` |

### Worker

| # | Model | Artist | Licence | Triangles | Pose | Arms free | Feet | Clothing | Risks | Thumbnail |
|---|---|---|---|---|---|---|---|---|---|---|
| K2 | [Worker Man Rigged](https://sketchfab.com/3d-models/worker-man-rigged-ca5d218c51e04c3ba96929dbe8f9b68e) | aayushbhattarai | CC BY 4.0 | 21,214 | T-pose, rigged (1 clip) | yes | yes, barefoot | bare-chested, rough work trousers with a rope belt (a labourer; a lungi could replace the trousers) | new in this revision; looks Western and older (retint the skin); same artist note as P2; 1 x 4096 px | `D:/tmp-build/people/shortlist/extra/thumbs/ca5d218c51e04c3ba96929dbe8f9b68e.jpg` |
| K1 | [Human](https://sketchfab.com/3d-models/human-62107439973540a08a905164c84d9427) | truetrue065 | CC BY 4.0 | 38,868 | T-pose | yes | yes, boots | white T-shirt and denim overalls (mechanic) | MakeHuman body (CC0 output) with the artist's own hair and beard; looks Western (retint the skin, shave the beard); a weak fit for Chennai; 8 x 4096 px | `D:/tmp-build/people/shortlist/thumbs/62107439973540a08a905164c84d9427.jpg` |

## Blocked by G-664 (owner waiver needed)
These pass on pose, licence and tags, but the artist also uploads real people or third-party base content. G-664
rules them out unless the owner explicitly waives the rule for one of them.

| # | Model | Artist | Licence | Triangles | Pose / arms / feet | Clothing | Why blocked | Thumbnail |
|---|---|---|---|---|---|---|---|---|
| M4 | [Man in Shalwar Kameez Sitting Idle](https://sketchfab.com/3d-models/man-in-shalwar-kameez-sitting-idle-067d9f2848064011b61f6faf65982dda) | bayharborbutcher | CC BY 4.0 | 29,932 | A-pose, rigged; arms free; shoes | black kurta and pyjama | the artist uploads a TV character tagged "actress" | `D:/tmp-build/people/shortlist/thumbs/067d9f2848064011b61f6faf65982dda.jpg` |
| M5 | [indian man in pattern shirt](https://sketchfab.com/3d-models/indian-man-in-pattern-shirt-13b46cdd311043d7a460245276c9771b) | ar.jethin | CC BY 4.0 | 51,698 | T-pose, rigged; arms free; shoes | printed shirt and jeans | the artist tags another upload with a famous cricketer's name; the photo-real faces are probably built from photos of real people | `D:/tmp-build/people/shortlist/thumbs/13b46cdd311043d7a460245276c9771b.jpg` |
| W1 | [indian woman in traditional saree outfit](https://sketchfab.com/3d-models/indian-woman-in-traditional-saree-outfit-895a6682c82245058f408da36a80cb75) | abhiaimer | CC BY 4.0 | 170,946 | T-pose; arms free; barefoot | orange saree, black blouse | the artist uploads a named Indian film actress "in yellow saree" and a named Hollywood actress, so this saree woman may share that face | `D:/tmp-build/people/shortlist/thumbs/895a6682c82245058f408da36a80cb75.jpg` |
| W2 | [South Indian Women](https://sketchfab.com/3d-models/south-indian-women-b41952593518455cb17a996d1428d760) | alnmathew | CC BY 4.0 | 285,824 (two women) | A-pose; arms free; flats | (a) kurti and leggings; (b) half-saree | the artist uploads a named actor "as" a cartoon hero and a film character; photo-like faces. Also (b): the half-saree (pavadai-davani) is typically worn by adolescent girls in Tamil Nadu, and the owner excluded school-age people | `D:/tmp-build/people/shortlist/thumbs/b41952593518455cb17a996d1428d760.jpg` |
| P1 | [Pakistani Police Man Sindh - Game Optimized](https://sketchfab.com/3d-models/pakistani-police-man-sindh-game-optimized-6f52f7eeed1346378d827678199c4760) | acimhaneef | CC BY 4.0 | 9,059 | T-pose; arms free; boots | khaki trousers, dark shirt, belt | the artist's other people upload is a named cricketer-politician in T-pose (likely the same base head); also real Sindh insignia | `D:/tmp-build/people/shortlist/thumbs/6f52f7eeed1346378d827678199c4760.jpg` |
| P3 | [Police Man from the U.S.A. (T-pose rig mixamo)](https://sketchfab.com/3d-models/police-man-from-the-usa-t-pose-rig-mixamo-c6d330c59f6c41eea41c71e00e39334b) | ustoopia | CC BY 4.0 | 28,448 | T-pose; arms free; shoes | dark uniform, overweight | about 20 of the artist's people are tagged Adobe Fuse, and this one has the Fuse look: base content a CC-BY label cannot relicense (the same class as Reallusion, G-664) | `D:/tmp-build/people/shortlist/thumbs/c6d330c59f6c41eea41c71e00e39334b.jpg` |

### Looked at and rejected (main ones)
- **Rigged T-Pose Human Male w 50 Face Blendshapes** (mikealger): "a rigged scan of me". A real person's likeness.
- **indian man** (iamandeep361): the description is a pasted request for permission to use someone else's character,
  so the origin is doubtful.
- **Indian Man with Red Clothes** (pankhkhan, tag iclone7) and **Realistic 3D Woman** (virtualverse, tag
  cc-character): Reallusion base content. Same provenance problem as WRK1, below.
- **Indian poor aunty** (sunnykhude): A-pose and free arms, but the texture looks photo-projected (a green-screen
  fringe), the same problem as WOM1. Not labelled AI.
- **Blue Kurta T-Pose** (umerjamal929): reads as a boy; children are not needed.
- **Indian ipsOfficer**: arms against the body, 535k triangles, real IPS insignia.
- **pakistani salwar kameez** (Chenzoss, standing): hands rest on the kurta.
- **Indian** (Chenzoss, a porter with two bags): arms down, holding the bags.
- **Indian women in saree** (anandmohan662): hand on the hip, arm against the body.
- **Saree woman / Anushka Shetty** (dk8026854): the artist uploads a celebrity likeness.
- **35-rp_sophia...** (jenniferroy): a re-upload of a commercial scan.
- **Restore50** "photorealistic" workers and police: AI, posed, arms fused.
- ar.jethin's women: arms down or crossed, and the same likeness problem as M5.
- Web search: Quaternius "Universal Base Characters" (CC0, rigged, ~13k triangles) is stylised and has no Indian
  dress; the Indian police, saree and dhoti models on CGTrader, TurboSquid, Superhive and Blender Market are paid
  with royalty-free or "no AI" licences, not CC0 or CC BY.

## WRK1 (police man) retry, 28 Nov 2026: FAIL, do not use

**Download**
- `fetch_picks.py --max-mb 500 --keep-free-gb 20 WRK1` succeeded on the first attempt: 58.2 MB zip, 70 MB unpacked,
  in `D:/chennai-asset-src/WRK1/`.
- `check_picks.py` passes: CC BY 4.0, no NoAI tag, no origin flags in the text.

**What the file is**
- A Reallusion **Character Creator** figure: `CC_Base_*` skeleton with 106 joints, `Std_Skin_*` materials, and
  "ToonCombOverHair" from the Reallusion content store.
- T-pose, arms free, 172,703 triangles in 43 meshes, 51 textures up to 2048 px.
- A hidden 2 m icosphere sits in the file.
- The inverse bind matrices of the limb joints are broken (identity at the origin), so the figure cannot be posed
  with its own skeleton.

**Provenance (the blocking problem)**
- The uniform carries photographs of real insignia:
  - `RaiwaySurakshaDal`: a photo of a real Railway Protection Force shoulder patch.
  - `LBj1kM3H_400x400_removebg_preview`: a cap badge with the national emblem. The file name is a social-media
    avatar ID.
  - `ONLY_RPF`: metal "RPF" letters.
  - Name tag, stars and lanyard.
- Painting them out is easy. But the images show the uploader copied material they did not own.
- The Character Creator base mesh and the store hair are Reallusion content. A CC-BY label on Sketchfab cannot
  relicense them.

**Face**
- Character Creator default morph with a moustache. Western-looking, no evident real-person likeness.

**The fit (for the record)**
Six runs of `tools/blender/real/people.py` into `D:/tmp-build/people/wrk1/` (v1 to v6). The key ones:
- v1, the source as it comes: the icosphere joined the mesh and the arms stayed in T-pose. A huge smear.
  Sheet: `WRK1_anim.png`.
- v3, rest-pose bake with the icosphere and hair cards dropped: legs, head and sit are clean, but the arms do not
  follow the clips. Sheet: `WRK1_v3_anim.png`.
- v6, final, prepared by the scratch pre-step `D:/tmp-build/people/wrk1/tools/prepose.py`:
  - The pre-step bakes the rest pose and lowers the arms 20 deg to the cast's A-pose, using the source's own skin
    weights.
  - It drops the hidden skin under the clothes, the 2 x 20.8k-triangle crested buckles and the insignia meshes.
  - Result: arms in A-pose and swinging, head and cap clean, edge stretch max 3.6 to 6.7 (MAN1 had hundreds of
    torn edges). The arm fit settled at abduct +45 on both sides (inside the default search range).
  - **Still tears:** the shirt back and shoulders show holes, the shirt hem tears against the trousers in run
    and talk, and the thighs tear in run.
  - **Feet off:** `v6/police_man_report.json` reports "feet band off the reference/skeleton by more than 0.05 m:
    dx 0.148". The fit also split the mesh into 93 loose parts and dropped 5,540 loose vertices.
  - 16 materials instead of one, so it would also need an atlas bake.
  - Sheet: `WRK1_v6_anim.png`.
- The other runs fixed pre-step bugs:
  - v2: posing with the source's own rig failed (broken bind matrices).
  - v4: the toe bones were matched as fingers.
  - v5: a dense one-sided shoulder overlay pulled the torso centre 0.2 m sideways.
  - Sheets: `WRK1_v4_anim.png` and `WRK1_v5_anim.png`.

**Verdict:** FAIL, on provenance first and the shirt tears and feet offset second. Recommend not to use it. P2 is
the cleared replacement base; P1 and P3 need a waiver.

## Recommendation
**Approve to download, in this order** (cleared models only)
1. Men: M8 (veshti and shirt, rigged A-pose: the best Chennai fit), M1 (dhoti, after a face check), M2/M3 (kurta).
2. Women: W3 (saree, retexture), then W4 or W5 (untextured, we paint them).
3. Police: P2 (insignia out, khaki recolour).
4. Worker: K2 (labourer).

Then run each through `people.py` and the clip sheets. M6, M7, K1 are reserves. X1 needs a $5 purchase if the owner
wants a photo-real shirt-and-jeans man with a clean licence (CC0, no AI).

**Before any of them enters the game**
- Paint out every badge, crest and name tag.
- Check every face against "no likeness" (M1 and all photo-real faces included).
- Bake the two 512 px textures of the cast budget.

## Open questions
- **Waivers.** Does the owner want to waive G-664 for any blocked model? W1 and W2 are the best realistic women
  found; without them the women are one retexture (W3) and two untextured meshes (W4, W5). W2(b) should stay out
  regardless (school-age reading).
- **Saree and veshti skirts.** A tube skirt cannot follow walk/run on leg weights alone, which was half of MAN1's
  failure. Choose between:
  - weighting the skirt hem to both thighs, with a "skirt" bone; or
  - splitting the skirt into a separate cloth mesh.

  M8, W3, W4 and W5 all need this. M1's dhoti style splits between the legs, so it does not.
- **Worker.** Nothing fits Chennai exactly (lungi, banian, thundu). K2 with a painted lungi is the nearest; the other
  route is to give the existing MPFB cast (G-19) new clothes, since MPFB already has free arms and our skeleton.
