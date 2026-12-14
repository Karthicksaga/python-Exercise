# Godot: button look, shore waves, swimming and thirst (interactive prototype)

- Date: 27 Nov 2026
- Status: Proposed; prototype for review
- Scope: `godot-chennai/src/ui/`, `src/game_engine/city/water_meshes.gd`, `src/app/culture_wiring/`
  (swimming), `src/missions/life.gd` (a thirst rule). Nothing in the game changed.
- Prototype: `2026-11-27-godot-buttons-beach-prototype.html` (open on the phone; also published as a
  private page for the owner).

## Summary
The owner asked for a new button design and for a beach with waves, swimming and drinking water,
as something to look at before it is built. The HTML prototype shows all of it on the game's real
HUD layout: three button looks (A tactile glass, B shaped pedals, C bold squarcles) that keep
today's hit rectangles and thumb arcs; a Marina beach with three wave layers, a tide line and wet
sand; swimming with a breath meter past the breakers; a tender-coconut stall that refills a thirst
meter for ₹40 from the ACTION arc. Golden hour and night, on foot and driving.

## Second pass (same day)
The owner found the three looks unconvincing. The prototype now shows one committed layout built
against GTA San Andreas (mobile), Bus Simulator Indonesia, Car Parking Multiplayer, Asphalt 9 and
Indian Bikes Driving 3D (references and sources are in the page): dark dashboard plates with a
raised edge, amber for go and coral for stop; a tall GAS pedal where the thumb rests, a wider BRAKE
beside it, HORN straight above GAS, a D/R gear pill above the brake (hold-brake-to-reverse kept
too, the gear letter repeated in the speed read-out), a small handbrake, exit and camera at the
top; the slide ring kept as the default steering with a visible knob, and the wheel and arrow
schemes available to compare. A moving mock road answers the pedals.

## What exists already
- Button logic and layout: `ControlsLayout`, `ActionContext`, `ControlSettings`; layout tests at
  915×412, 1830×824 and 640×320. Only the drawing is weak (the 26 Nov button proposal).
- Swimming: `CultureWiring` offers SWIM at the water's edge, `SwimState` has a tiredness rule and
  `SwimHud` draws it; the body loses collision and gravity and sinks a little (G-484). The sea is a
  flat plane (`WaterMeshes`, `Y_SEA`), so there are no waves and nothing pushes the swimmer.
- Vendors: beach and promenade crowd spots exist (`CrowdField`), but nothing sells anything.
- No thirst or drinking rule anywhere (grep: none).

## Recommendation, in build order
1. **Button look.** The owner picks A, B or C (or A + B). Draw code only: `UiTheme`, `UiIcons`
   (nine icons: get in, talk, pick up, horn, siren, gas, brake, run, swim), `TouchButton` press
   tween, `DrivingControls` pedal shapes and the R badge in place of the floating hint. Existing
   layout tests stay as they are. Cost on the phone: none measurable.
2. **Shore waves.** One strip along the coastline from `WorldSea.coast` with a vertex-displaced
   wave in the sea shader and a scrolled foam texture; the wet-sand band darkens behind the tide
   line. One draw call and one 512 px texture. Keep the plane for the open sea.
3. **Thirst and stalls.** A `Life` rule (drains in the sun, faster running or swimming; low thirst
   slows the run), a HUD meter beside health, three props (tender coconut cart, sundal cart, water
   can at a shop) as `StreetProps`, an ACTION offer and a price in rupees from the same scale as
   homes. Everything saved with the life state.
4. **Swimming feel.** Waves push the swimmer toward the shore, a breath meter past the breakers,
   the camera low over the water, and a swim clip (the one asset to make; CC0 only, G-105).

## Open questions for the owner
- Which button look: A, B, C, or A for foot and B for driving?
- Should the ACTION button fade when nothing is near (as in the prototype) or stay visible?
- Thirst: a gentle flavour meter, or a real penalty (slower run, no swim) when empty?
