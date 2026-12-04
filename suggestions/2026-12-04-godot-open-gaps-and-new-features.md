# Godot: open gaps found on 4 Dec 2026 and new feature ideas

Status: Proposed. Scope: `godot-chennai/` (Madras 24/7), branch `feat/godot-chennai`.
Source: a read-only sweep of handoff, progress, roadmap and `suggestions/` after the owner's list on 4 Dec.

## Not covered by any .md before today
- Police-station building, interior and props (only OSM labels and "busted = released outside the station" existed).
- Guns and props placed in the world beyond 6 hand-placed pickups in `content.json`.
- NPC hit-sound variety (pain, panic, shout, death, attack grunts, witness shouts) and a per-voice cooldown (global 240 ms mutes crowd hits).
- Lane paint and lane discipline beyond one roadmap line ("faded lane paint").
- Hitting NPCs at railway stations (no rule forbids it; likely the empty person id filter in `FightSafety.adults_only`, the 6 m / by_stair target rules and a hit with no body reaction).
- Idle variety, start/stop/turn clips, strafe, crouch (only idle/walk/run/sprint exist).
- Car door: the door is fixed per type; the corner detour makes the player walk round the car.

## Still open from older notes (not touched today)
- 12 flyover runs fail (Koyambedu, Morasali Maran, Basin Bridge, Royapettah, Kodambakkam, Madhavaram).
- Street AI items in `2026-11-27-godot-street-ai-and-grounding-open-issues.md`: walkers through buildings, queue on a zebra, merge overlaps, no reverse obstacle check.
- 6,752 OSM buildings on roads (widths guessed from class); data rebuild is blocked on Windows (pyproj).
- 22 realistic animals (G-576) not wired in; 46 downloaded Sketchfab picks not built.
- Nobody has listened to the 99 new recordings; premium engine loops, koel and reverse beeper still synthesised.
- Nothing measured on the owner's POCO M6 Pro; desktop CPU-bound at 13-23 FPS.
- Full street fight (combo, clinch, knockdowns) and the animated hijack sequence; look-back clip.

## Decisions only the owner can make
- Licence of the 17 files in `Asserts/` (source and author), before they ship.
- Animation shortlist approval (door, throw, fall, punches, kicks, look-back).
- Tamil voices: who records, and whether paid TTS is allowed.
- Whether any no-violence zones exist (temple, stations).

## New feature ideas
1. Monsoon flood roads: puddles and flooded underpasses slow traffic and stall bikes.
2. Bus conductor job: Tamil stop calls, fares, keeping the route on time.
3. Festival days (Pongal kolam streets, Marina crowds, processions) that close roads.
4. Traffic constable: book signal-jumpers, or be fined.
5. Tea-stall owner sim (stock, prices, hours); also fixes "goods never run out".
6. Photo mode with a landmark collection.
7. Timed multi-drop delivery rush with tips for careful driving.
8. Vehicle radio with presets and Tamil/English bus announcements.
