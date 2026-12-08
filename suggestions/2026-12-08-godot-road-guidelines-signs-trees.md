# Godot: road guidelines, zebra crossings, barricades, direction boards and trees in the road

Date: 8 Dec 2026. Status: Built 8 Dec 2026 (G-1900 to G-1906 in `godot-chennai/docs/technical-decisions.md`); open: zebras at schools,
hospitals, bus stops and station entrances, destination names on direction boards, height steps and width notches. Scope: `godot-chennai/`.

## Owner's words, in short
- Tree branches hang into the road near the lighthouse and elsewhere.
- Zebra crossings look wrong and are on every road.
- Dead ends need barricades; flyovers and bridges need boards showing which way goes where; billboards and boards
  naming major areas. Wants a proper road guideline and a prototype. "The roads are good, but a lot of places are not."

## Added by the owner the same day (highest priority of this file)
Roads are not properly joined or ended: junctions, joins, roundabouts and road ends are badly built in places.
Review them first: an audit that lists gaps, overlaps, z-fighting, height steps, unclosed ends and wrong
roundabouts with coordinates, screenshots of the worst, then fix the road mesh builder by rule.

## Guideline to build to (decided)
1. Zebras only where people cross: signalled junctions, mapped OSM crossings, schools, hospitals, bus stops and
   station entrances. None on flyovers, ramps or service lanes. Stripes parallel to traffic, 0.5 m wide, 0.5 m gaps,
   3 m deep, with a stop line 1.5 m before; never inside the junction box.
2. Trees: trunk outside the carriageway edge plus 0.75 m; no foliage below 5.5 m over the carriageway (lorry and bus
   height). Check by script across the city, with the count before and after.
3. Dead ends and closed ends: striped barricades with reflectors.
4. Direction boards before flyovers and forks (green boards, area names from the map, arrows, Tamil and English);
   area-name boards on main roads. Invented adverts only, no brands.
5. Measure phone cost (draw calls); share one atlas for signs.

## Method
Audit script first (zebras per km, trees over the road, open dead ends), then fix, then screenshots before and after
at the lighthouse, a flyover and a main junction.
