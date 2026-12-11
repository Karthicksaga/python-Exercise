# Godot: what the 11 Dec gameplay video review leaves open

Date: 11 Dec 2026
Status: Proposed
Scope: `godot-chennai/` (Madras 24/7)

## Summary

The owner pasted an outside AI review of a 26 min 40 s desktop recording (360p, High). It was checked against the
recording and the code. Ten defects were fixed (G-1953 to G-1962, `godot-chennai/docs/technical-decisions.md`).
This file lists the review's claims that were wrong, and the true ones that are not fixed.

## Claims that do not hold

| Claim | What the recording and the code show |
|---|---|
| 03:25 the player lies collapsed on the road | She is riding a stolen motorbike; the white figure hides the small red bike at 360p |
| Two freezes (07:09, 24:35) | The knocked-out screen waiting for WAKE UP, as designed |
| Helicopter from 12:05 | A car until 13:15; the flight is 13:20 to 18:55 |
| Helicopter too fast (250 km/h) | The owner asked for at least 250 km/h on 10 Dec |
| Helicopter flies through buildings | Not seen; it crashes on a wall met at 6 m/s or more |
| Add a player state machine | `Driving.mode()` already is one (foot, boarding, driving, thrown, flying) |
| Black strip at the bottom | The recording's layout: the game fills about 95 % of the frame's width and 86 % of its height |

## Open, in the order recommended for the 1 January release

1. **Bare sand between buildings.** Most of the frame off the main roads is one sand colour (04:15, 21:00, 23:40).
   It costs more polish than any building detail. Use the ground paving that exists for the start area city-wide,
   plus compound walls.
2. **Plain packed buildings** away from the detailed area (St. Thomas Mount, 19:00 to 24:00): one cream colour, few
   variants.
3. **Touch controls on a PC with a controller.** They fill the lower third of a desktop recording. Recommended: hide the
   pedals and the stick while a pad or keyboard is in use, and keep only the prompts.
4. **Street banner while driving** still covers the middle of the road ahead (02:05, 02:30).
5. **White clothes lose all shading** in daylight (the nurse, whole video).
6. **Character screen** still has the old rounded style; the rest is Kerb Stripe.
7. **Fights at cars:** the player stands facing the car, not the driver, and passers-by walk on (21:45 to 22:00).
