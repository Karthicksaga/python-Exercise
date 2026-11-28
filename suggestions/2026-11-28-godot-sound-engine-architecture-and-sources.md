# Godot Chennai (Madras 24/7): Realistic Sound Engine Architecture & Open-Source Audio Sources

- **Date:** 2026-11-28
- **Status:** Proposed (Architecture & sourcing research; no production changes applied yet)
- **Scope:** `godot-chennai/src/audio/` and `godot-chennai/assets/audio/`

## Summary

An audit of `assets/audio/manifest.json` shows why walking, driving, drifting, auto-rickshaw engines, and rain sound synthetic or mismatched: **117 of 146 audio files (80.1%) are still `standin/` synthesized placeholders**, `13` are `synthetic/`, and only `16` are `rec/` recordings. Even where `rec/` exists (`engine.car.loop.0..3.off`), `on_load` loops are missing, so accelerating sounds identical to coasting.

This document recommends:
1. **Open-source / CC0 sound repositories** (a "Sketchfab for sound" pipeline via API/bundles),
2. **Open-source procedural & AI sound models** (`engine-sim`, `Bungee Engine Audio`, `Stable Audio Open`, `AudioLDM 2`), and
3. **A realistic Godot 4 sound engine architecture** covering vehicles, drifting, footsteps, rain, and spatial acoustics.

## Current Root Causes (Observed in Code & Manifest)

1. **80% Stand-in Audio (`assets/audio/manifest.json`):** `engine.auto.*`, `engine.bike.*`, `engine.bus.*`, `engine.ambulance.*`, `engine.goods.*`, `vehicle.skid`, `bed.city`, `bed.sea`, `door.*`, and `cue.*` all point to `res://assets/audio/standin/`.
2. **Missing `on_load` Engine Loops (`src/audio/engine_blend.gd:61-68`):** `EngineBlend._load_gain()` returns `1.0` if no `on_load` loop exists; `engine.car` only has `off` loops, so throttle position has no timbral change.
3. **Flat Drift/Skid (`src/audio/sound.gd:209-212`):** `set_skid()` plays a single `standin/vehicle_skid.ogg` loop with linear pitch scaling (`0.85 + a * 0.4`), ignoring wet vs. dry surfaces and gravel.
4. **Surface-Blind Footsteps (`src/audio/sound.gd:233-249`):** `walk()` picks from 4 `step.dry.*` clips regardless of whether the player is on tarmac, Marina Beach sand, tiled pavement, or a railway platform.
5. **Static Rain & No Bus DSP (`src/audio/ambience.gd`):** `bed.rain` is a single loop with no intensity crossfade, thunder sync, or shelter/auto-canvas patter; `_enclosed` does not drive `AudioServer` low-pass/reverb effects.

## Recommended Sound Sources ("Sketchfab for Sound")

| Source | License | Best For | Automation / API |
|---|---|---|---|
| **Freesound.org** | Mixed (**filter strictly by `CC0`** or `CC-BY`) | Auto-rickshaw 4-stroke, Indian traffic horns, beach waves, footsteps, train ambience | REST API v2 (can build `tools/audio/fetch_sounds.py` like `fetch_picks.py`) |
| **Sonniss GDC Bundles** | Royalty-free commercial (no attribution; no AI training / raw resale) | Pro vehicle tyres/skids, rain/thunder stems, car doors, crashes, Foley | Annual multi-TB torrents / archives |
| **Kenney Game Audio** | **CC0** (Public Domain) | Clean UI clicks, tabs, chimes, subtle impacts | Direct ZIP packs |
| **OpenGameArt.org / LotsOfSounds.com / Itch.io (CC0)** | **CC0** | Everyday Foley, UI, ambient beds | Direct download |
| *Avoid:* BBC Sound Effects | RemArc (non-commercial/educational only) | Do **not** ship in commercial games | N/A |

## Open-Source Engines & AI Models

1. **AngeTheGreat `engine-sim` (GitHub, open-source thermodynamic engine simulator):**
   - Simulates real cylinder firing, intake, and exhaust acoustics. Use offline to bake clean, seamless **RPM + off-load/on-load WAV loops** for:
     - Single-cylinder 4-stroke **Auto-rickshaw** & **350cc Thumper**,
     - 1.2L 4-cyl **Hatchback**,
     - 6-cyl turbo diesel **Bus**.
2. **Bungee Engine Audio (Godot 4 Asset Library):**
   - Open-source Godot 4 addon demonstrating multi-layer RPM crossfading, transmission whine, gear-shift clunks, and decel backfires.
3. **Stable Audio Open 1.0 (`stabilityai/stable-audio-open-1.0`) & AudioLDM 2:**
   - **Stable Audio Open:** Stability AI Community License (free commercial use under \$1M annual revenue). Great for generating bespoke textures (monsoon rain on auto canvas roof, wet tyre hiss, street crowd beds) when CC0 recordings are unavailable.
   - **AudioLDM 2:** MIT/Apache-2.0 code; verify individual Hugging Face checkpoint weights before commercial use.

## Target Sound Engine Architecture

1. **Vehicles:** `off_load` + `on_load` RPM loops in `EngineBlend`, plus `AudioEffectLowPassFilter` / subtle saturation on `Vehicles` bus driven by throttle, plus one-shot `gear_shift` clunk and `exhaust_pop` on rapid throttle lift.
2. **Drifting / Tyre Skid:** 3-layer blend (`dry_squeal` + `wet_hiss` + `gravel_crunch`) modulated by lateral slip, speed, and `Weather.is_wet`.
3. **Footsteps:** Surface tag (`tarmac`, `sand`, `tile`, `grass`, `metal`, `puddle`) from ground/chunk metadata → 6–8 randomized clips per surface + slight stereo pan alternation (`_step_side`).
4. **Monsoon Rain & Weather:** 4-stem mix (`drizzle`, `downpour`, `canopy_patter` inside auto/bus/shelter, `thunder` triggered by `TitleWiring`/`Weather` lightning).
5. **Acoustic Environment Bus:** Dynamic `AudioEffectLowPassFilter` + `AudioEffectReverb` on `World` and `Vehicles` buses when under flyovers, inside railway stations, or indoors.
