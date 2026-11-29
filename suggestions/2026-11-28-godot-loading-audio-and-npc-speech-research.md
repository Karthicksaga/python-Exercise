# Madras 24/7 — Cinematic Opening, VFX Title Reveal & NPC Speech Redesign

**Scope:** Visuals, animation, VFX, storytelling & audio redesign (`godot-chennai` codebase untouched).
**Interactive Prototype:** [2026-11-28-godot-loading-audio-and-npc-speech-prototype.html](./2026-11-28-godot-loading-audio-and-npc-speech-prototype.html)

---

## 1. Why the Current Loading Screen Feels Flat (And What Its Real Purpose Should Be)

Right now (`src/ui/loading_screen/loading_screen.gd` + `src/app/main.gd`):
- `LoadingScreen` displays a passive Ken Burns slideshow of 6 still captures (`shot_0_marina.jpg`..`shot_5_night.jpg`) and stamps `MADRAS 24/7` immediately over shot 0 (`0.3s–5.8s`), then hides it, then cuts to `TitleMenu` (`title_menu.gd`), all while completely muted.
- **Why that misses the mark:** Placing the title card right at second `0.3` wastes the emotional buildup, and putting a raw audio equalizer/debug pill on top turns cinema into a sound utility UI.
- **The true purpose of the Opening / Loading sequence:** It is **the emotional prologue to the Madras Story** — taking the player from golden-hour calm through heat, monsoon storm, temple dusk, and midnight rails, building layered **motion, lighting VFX, weather particles, and sound**, then **forging and slamming in the `MADRAS 24/7` title at the climax**, seamlessly morphing straight into `TitleMenu` over the live city!

---

## 2. Three Redesigned Opening Concepts (Interactive in Prototype)

### Concept 1 (Recommended Flagship): **"24 Hours of Madras — Sodium Ignition Reveal"**
Reuses the 6 real captures (`SHOTS[0..5]`), turning each loading segment into an animated story chapter with custom 2D VFX overlays (`< 4` draw calls on Adreno 613):
1. **Act I — First Light at the Marina (`Reading map`):** Animated ocean shimmer horizon + slow diagonal golden god-ray sweep + drifted crow/koel silhouettes. *Story line: "Before the city wakes…"*
2. **Act II — Mount Road Rush (`Reading streets`):** Warm atmospheric dust motes + crossing auto-rickshaw twin amber headlight cones & speed trails + subtle heat ripple. *Story line: "Every street asks a price."*
3. **Act III — Northeast Monsoon (`Building streets`):** Multi-depth wind-slanted rain sheets + procedural **branching lightning bolt** + crisp screen illumination flash **locked to thunder impact audio** + bottom specular puddle reflections. *Story line: "When the skies break open…"*
4. **Act IV — Kapaleeshwarar Dusk (`Parking vehicles`):** Warm sodium-orange temple lamp halo + rising golden embers & incense wisps + expanding subtle shockwave ring on the temple bell toll. *Story line: "Faith, family, and an old promise."*
5. **Act V — Chennai Central Midnight -> Climax Title Reveal (`Running trains` -> Done):**
   - Lit **EMU train cabin windows streak cleanly across the frame** (horizontal cinematic wipe).
   - A glowing amber **kolam/skyline light stroke** traces the baseline, erupts into volumetric amber flare + camera punch settle, and locks in:
     - `மெட்ராஸ் 24/7` (Tamil script ignite)
     - **`MADRAS` `24/7`** (high-contrast paper/sodium slam)
     - `CHENNAI, DAY AND NIGHT`
   - Without cutting to black, left vignette darkens smoothly and the actual **`TitleMenu` rows (`CONTINUE`, `NEW GAME`, `SETTINGS`, `CONTROLS`, `ABOUT`) slide in** over the still-shimmering scene!

### Concept 2: **"Thinnai Sketch-to-World Storyboard"** (Connects to *Thinnai* Story Mode)
- Begins on textured midnight-indigo charcoal paper (`#090c12`) with **self-drawing gold vector ink silhouettes** inspired by [2026-11-27-godot-story-mode.md](./2026-11-27-godot-story-mode.md): Marina Lighthouse -> Appa's Auto -> Mari's Tea Tumbler -> Paati's Mylapore Thinnai Pillar.
- As steps complete, golden watercolour washes bloom from behind the ink strokes into the full 3D screenshot, culminating in a bold gold/brass stamp reveal of `MADRAS 24/7`.

### Concept 3: **"Monsoon Night Drive — Auto Windshield POV"**
- First-person silhouetted **auto-rickshaw windshield frame**: a swinging **windshield wiper blade** clears streaks of monsoon rain every 1.8s, amber Mount Road sodium lamp bokeh orbs glide continuously across the wet glass, a glowing **amber analog fare-meter / speedometer** fills softly with steps `1..5`, and **`MADRAS 24/7` lights up like a neon roadside marquee** above the horizon!

---

## 3. Keeping Adreno 613 Fast & Safe (Godot 4.7 Mobile Implementation)
Per the hardware constraint documented in `loading_screen.gd:13-18`:
- **No heavy full-screen fragment shaders or high-count 3D particles during load:** All god-rays, embers, lightning bolts (`draw_polyline`), train-window wipes (`draw_rect`), wiper blades (`draw_line`), and bokeh orbs are drawn inside **one lightweight 2D `Control._draw()` overlay** (`_vfx`) above `_film` and below `_card`, taking **1–2 UI draw calls** and **0 VRAM allocations per frame**.
- **Threaded still loading stays untouched:** VFX run seamlessly over `_reel` as each `SHOTS[i]` arrives, and collapse gracefully when `reduced_motion == true` (static shot + instant clean title card, matching `loading_screen.gd:489`).
- **Sound sync:** Replaces `Main.show_title()` hard `Sound.suspend()` with a continuous cross-fade into `TitleWiring`'s live city camera (`Marina`, `T. Nagar`, `Central`), linking `TitleWiring`'s real lightning flash directly to thunder audio!

---

## 4. NPC Speaking Activities (Living Story & Street Voices)
Paired with the opening reveal, NPCs across Chennai come alive with `PersonView.play(&"talk")` / `ChennaiNpc.UsingPhone` / `BriefingCard` and **≤ 2 concurrent pooled voices + 2 floating Tamil/Tanglish captions**:
1. **Places & Vendors (`PlacesLayer`):** Tea kadai, tiffin, jasmine & market banter on approach / purchase / low balance.
2. **Story Contacts (`BriefingCard` & *Thinnai* cast):** Distinct vocal signatures for `Raja anna`, `Selvi akka`, `Spanner Durai`, `Padma Raghavan`, `Paati`, and `Appa`.
3. **Street Drama (`StreetReactions` & `Carjacking`):** Immediate Tamil exclamations on near-misses, pulled drivers, and bus hijacks.
4. **MTC Bus & Share-Auto Calls (`TransitLayer`):** Whistle + destination calls (*"Tambaram! Guindy! Ulla vaanga!"*).
5. **Crowd Talkers & Phone Callers (`CrowdField.TALK` / `ChennaiNpc`):** Subtle close-range (`< 7 m`) cricket/rain/traffic chatter.
6. **Interactive Player Greeting (`H`):** Walk up to any calm NPC to ask directions or say hello.
