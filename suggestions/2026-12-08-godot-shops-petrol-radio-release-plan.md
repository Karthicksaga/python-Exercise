# Godot: shops, petrol, radio, loading screen and the plan to 1 January

Date: 8 Dec 2026. Status: Proposed; prototype published, owner to choose. Scope: `godot-chennai/`.
The owner has announced a release on 1 January.

Prototype (private): https://claude.ai/artifact/8HM6tqJz3PZXr7mFehj378
Source: `godot-chennai/docs/concept/shops/shop-street-prototype.html` (shop street, Sketchfab shortlist, plan).
Related: `2026-12-08-godot-tea-kadai-engagement-hub.md`.

## Owner's requests (8 Dec)
- Shops with a keeper who serves: fruit, juice, vegetables, fish, snacks, medical, electronics, games.
- Petrol bunk and running out of petrol.
- Walk tasks must be walked. (Done in `content.json`: morning-walk and harmonium-thief now `"mode": "foot"`.)
- Flicker while driving.
- Loading (30-40 s): something to watch, and shorten it.
- No police siren on the home screen (assigned to the bug agent).
- Car music or FM radio: free, no credit required.

## What exists
15 place models in `assets/places/` (tea kadai, coffee mess, market shed, beach and fish stalls and others);
goods data with food, drink, produce, flower and play types. No fuel system and no car radio in `src/`.

## Plan to 1 January
8-14 Dec fix what is broken; 15-20 Dec phone load and frame rate, loading screen content; 18-23 Dec tea kadai
hub, petrol, radio, four shops; 24-31 Dec no new features, test and release.
Risk: the phone was at about 70 s first start and 26 FPS on 8 Dec (gates 30 s and 30 FPS).

## Assets
Sketchfab shortlist is all CC Attribution (credit required) and mostly stylised; nothing downloaded into the game.
Fish and electronics stalls: build in Blender. Music: CC0 only, licence checked per track; no film songs.

## Owner, later on 8 Dec: first rules
1. **Every task must be engaging** (the walk-on-foot fix is only a bug fix). Proposed test for each task: pressure
   (time or someone), something that can go wrong, one choice, a reward you can use.
2. **Earning money:** jobs and missions pay today. Add cash picked up from knocked-down adults (never children),
   with police heat, worth less than honest work.
3. **Commercial shops across the city:** `ShopSigns` already paints category boards; add open fronts with goods
   and a keeper, starting with the busy streets near the start.
4. **Flying:** none in `src/`. Helicopter first (no runway), after 1 January; phone cost at height not measured.
