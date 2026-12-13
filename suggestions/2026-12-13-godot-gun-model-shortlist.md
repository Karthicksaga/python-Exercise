# Godot: gun models shortlist, for owner approval

13 Dec 2026. Madras 24/7 (`godot-chennai/`). Nothing here is downloaded or applied.

The game has nine guns as data (`assets/combat/guns/*.tres`) drawn with meshes built in code
(`src/weapons_view/weapon_models.gd`). This is the list of real models that could replace them.

**How far this was checked.** Names, authors, triangle counts and licence labels come from
Sketchfab search results only. No model page was opened, no picture was looked at and no licence
text was read. Before any download, open each page, look at it, and confirm the licence and that
the model is the author's own work (not ripped from a game).

| Gun in game | First choice (recommended) | Second choice |
|---|---|---|
| Pistol | "Pistol", bumstrum, 2.9k faces, CC BY, `5f6ec54257de449cacc8c872660b40d3` | "9mm Pistol", TORI106, 4.7k, CC BY, `43bc09f5aace4346a8a2b6e1580fc03f` |
| Revolver | "Revolver", soidev, 3.8k, CC BY, `c53714de48674b79af6a8912c1757fb1` | "Revolver .38", marcosgon, 3.5k, CC BY, `a9ed9ab944e14ca1a21780714e731e5f` |
| Country-made pistol | Keep our own model (nothing suitable found) | Make it in Blender in more detail |
| Pump shotgun | "Remington 870 (PBR\|GR)", tris09, 4.4k, CC BY, `26e37df4c38c4e8a9da8adeb4b66bff6` | "Ithaca Model 37 Riot", haoliu95, 23.9k, CC BY, `8caca0af16a74184bb63758f7b58c22a` |
| Double-barrel shotgun | "Double Barrel Shotgun", Pepego, 5.0k, CC BY, `04741a40f2224cffafc343b0236d5bbe` | "Double Barrel Shotgun", Ryan_Nein, 1.0k, CC BY, `063cb20627ea40b0915f9d9eeb65c8dd` |
| SMG | "SMG-M32", Frostoise, 4.4k, CC BY, `3a5f98f75e804e5888379cbe640cc883` | "Apec Tactical SMG", Rohit3Dasset, 6.9k, CC BY, `2e9bf758703847c88d854fa204384203` |
| Carbine | "AKS-74U", jeandiz, 11.0k, CC BY, `14648d9cf9804cb387f4f88e13850056` | "Classic M4", jeandiz, 28.5k, CC BY, `a747ebdbb3d941ecb09b459c62865a75` |
| Service rifle | "AKM, Free Lowpoly", dan741vlasov, 18.7k, CC BY, `409c8845a8034f92b860fdff752dc2dc` | "AKM Assault Rifle", kennethtzh, 16.2k, CC BY, `8b6ce77441f8446786e0680d61d327db` |
| Bolt-action rifle | "Mosin's carbine 1938", egorbelous, 16.3k, CC BY, `99cbe39fccfd45cab54675b2fdf157c3` | Keep our own model |

## Conditions before use

- CC BY needs a credit row in `godot-chennai/assets/LICENSES.md`.
- The game shows no brands: paint over any maker's mark, logo or serial in the textures, and never
  use the maker's name in the game.
- Phone budget: cut anything over about 5k faces and use 512 px textures, one material.
- Fit: grip at the origin, barrel along +Z, up +Y, muzzle and fore-end as in the gun's `.tres`
  (`muzzle`, `foregrip`); put the file in the `model` field and re-run `test_gun_carry`.
- Skipped on purpose: science-fiction and game-franchise models, and anything with a blade.

## Also open

`godot-chennai/tools/guns/build_placeholders.py` (our own, better placeholder guns made in Blender)
is written but has not been run or looked at.
