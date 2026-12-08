# Godot: the tea kadai as the game's hub (engagement loop and enterable buildings)

Date: 8 Dec 2026. Status: Proposed; prototype published, owner to choose. No game code changed.
Scope: `godot-chennai/` (Madras 24/7).

Owner: the game works but has nothing that keeps the player engaged, and no building can be entered.

Prototype (private): https://claude.ai/artifact/1T8JnTSoWzNvX3k3YhY7bp
Source: `godot-chennai/docs/concept/tea-kadai/tea-kadai-prototype.src.html` (textures embedded in the `.html` beside it).

## Idea
One enterable place the player keeps returning to. Loop: sit, hear, take work, risk, earn, spend, be trusted, bigger work.

- Food restores health; eating daily builds trust.
- Regulars give jobs; a work board refreshes each game day.
- Trust ranks (Stranger, Known face, Regular, Family) open jobs and a back room.
- A visible goal: your own room (₹2,000 in the demo).
- Choices cost health, police stars (at most one per job) or standing. Lead is an adult; no children involved.

## What the game already has
- Entering a building: `src/app/homes_layer/` (door, fade, interior scene, outside world suspended) for homes bought.
- Jobs, campaign (PR 19, on master), money, hospital and police respawn places.

## Build plan if approved
1. Tea kadai interior reusing the home interior method; counter, benches, work board.
2. Talk and eat on the ACTION button; three jobs wired to the existing job rules (driven, not text).
3. Trust saved with the game; board refresh per day.
4. Then hospital ward and police lock-up interiors.

Not measured: interior cost on the phone. The prototype's people are stand-ins and its jobs are text choices.
Tamil in the prototype was written by Claude and needs native review.

## Options
- A (recommended): build the tea kadai as above, three jobs first.
- B: same loop, starting at an auto stand.
- C: change the idea.

## Research
Limited: two web searches. Small, dense places with varied side content are credited for the Like a Dragon
series; checklist-style open worlds are criticised as repetitive. Nothing found specific to interiors in GTA.
