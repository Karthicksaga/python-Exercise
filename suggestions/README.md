# Suggestions

Proposals, reviews and recommendations for Hop. These are things suggested, not things built. Once a suggestion is built, its record moves to the project docs (`hop-platform/docs/`, `hop-mobile-platform/docs/`), and the suggestion's "Progress" or "Status" line says so.

## How to add one

- One file per suggestion, named `YYYY-MM-DD-short-topic.md`.
- Start with the date, a status (Proposed, Accepted, In progress, Done, Rejected) and the scope.
- Then: a summary, evidence (file paths), the recommendation and open questions.
- Add a row to the index below, newest first.

## Index
| 2026-12-06 | [Godot: what is still open after the 6 Dec bug-list fixes (lorry scale, cross-chunk overlaps, flicker on a phone)](2026-12-06-godot-bug-list-open-items.md) | Proposed; found while building G-1146 to G-1150 |

| Date | Suggestion | Status |
|---|---|---|
| 2026-12-18 | [Prompt audit of the Claude Code instruction files](2026-12-18-prompt-audit.md) | Hunks 1-8 applied; 8-9 await owner |
| 2026-12-13 | [Godot: gun models shortlist for owner approval](2026-12-13-godot-gun-model-shortlist.md) | Proposed; from search results only, nothing downloaded |
| 2026-12-13 | [Godot: collision faults still unfixed (deck trim over streets, 55 raised road ends, 9 low clearances, platforms without room)](2026-12-13-godot-collision-leftovers.md) | Proposed; deck trim decided (ramp lanes kept whole), street conflicts left |
| 2026-12-12 | [Godot: large OSM outlines (campus or factory grounds) lying over other OSM buildings](2026-12-12-godot-osm-big-outlines-over-buildings.md) | Proposed; not built |
| 2026-12-11 | [Godot: what the gameplay video review leaves open (bare sand, plain buildings, touch controls on a PC) and which of its claims were wrong](2026-12-11-godot-video-review-open-items.md) | Proposed; 10 defects from it are built (G-1953 to G-1962) |
| 2026-12-10 | [Godot: what the mission bot found and did not fix (passenger in the parked car, Paati's car, bus riders, combat state after a retry)](2026-12-10-godot-mission-bot-open-items.md) | Proposed; 3 bugs it found are built (G-1950, G-1951) |
| 2026-12-11 | [Godot: next steps after the new buses, two-wheelers and pavement stalls (place the stalls, tune the bikes, fix the unbound atlas)](2026-12-11-godot-more-vehicles-and-street-life-next.md) | Proposed; follows G-1912 and G-1913; item 4 partly done (G-1915) |
| 2026-12-07 | [Godot: getting in and out of vehicles (doors, carjack, bus, bike), the head through the roof, hands on the bars](2026-12-07-godot-enter-exit-vehicles.md) | In progress: option A built on the recorded clips (G-1371), the carjack pull (G-1460, 8 Dec); seating fixes built |
| 2026-12-07 | [Godot: collision gaps the collision audit found and that are not fixed yet (pack buildings inside their colliders, place kits, tree trunks, slow pushes)](2026-12-07-godot-collision-gaps-left.md) | Proposed; measured with `tests/tools/collision_audit.gd` |
| 2026-12-07 | [Godot: pending bugs and enhancements, one list](2026-12-07-godot-pending-bugs-and-enhancements.md) | Open: the working list |
| 2026-12-07 | [Godot: why Madras 24/7 is not smooth on the phone yet, and the mobile performance architecture plan (Now/Next/Later/Decide, budgets, measuring protocol)](2026-12-07-godot-mobile-performance-architecture.md) | Proposed; top Now items sent to the performance and loading agents |
| 2026-12-07 | [Godot: where a new game starts (7 opening scenarios on real Chennai places) and where the player wakes or resumes](2026-12-07-godot-start-and-respawn-places.md) | Proposed |
| 2026-12-06 | [Godot: install on the phone straight from the PC with adb (USB or Wi-Fi), Jenkins only for releases](2026-12-06-godot-install-on-phone-without-jenkins.md) | Proposed |
| 2026-12-04 | [Godot: ready-to-paste prompts for 9 parallel cloud sessions (credits expire 5 Dec 11:00)](2026-12-04-godot-cloud-session-prompts.md) | Proposed |
| 2026-12-04 | [Godot: open gaps found on 4 Dec (police station, NPC hit sounds, station hits, lanes, postures, door) and 8 new feature ideas](2026-12-04-godot-open-gaps-and-new-features.md) | Proposed |
| 2026-11-30 | [Godot Chennai: walking the stations and footbridges, what is still wrong (72 platforms over another line's track, three deck faults)](2026-11-30-godot-walkable-stations.md) | Proposed (found, not fixed) |
| 2026-11-29 | [Godot Chennai: the test failures left after the 29 Nov work list](2026-11-29-godot-open-test-failures.md) | Done (30 Nov): parked car, pause menu test, sound files, and the Chennai NPC rebuilt with CC0 clips |
| 2026-11-29 | [Godot traffic signals: real artist-made heads](2026-11-29-godot-traffic-signals-prototype.md) | Built and shipped (G-770): why the box-and-sphere heads were replaced, the six candidates looked at, the one chosen (kerb pole with a 300 mm LED head), cost, and how to switch back | done |
| 2026-11-28 | [Godot Chennai: people with free arms, Sketchfab shortlist](2026-11-28-godot-people-free-arm-shortlist.md) | Accepted (owner); download order M8, M1, M2/M3, W3, W4/W5, P2, K2; no waivers |
| 2026-11-28 | [Godot Chennai: two-way NPC conversation (tea stall) prototype and voice sources](2026-11-28-godot-npc-conversation-prototype.html) | Accepted 29 Nov: 1A, 2A, 3A (coordinator, owner delegated); build queued |
| 2026-11-28 | [Godot Chennai: night look, navigation chip, buildings on roads, hijack, street fight, reversing](2026-11-28-godot-night-nav-roads-carjack.md) | Accepted; night, nav chip, road fix and driver side built 28 Nov; hijack, fight, reversing, voices next |
| 2026-11-28 | [Godot Chennai: AAA story & mission architecture proposal + HTML prototype](2026-11-28-godot-aaa-missions-proposal.md) | Accepted 29 Nov (coordinator, owner delegated); build queued |
| 2026-11-28 | [Godot Chennai: realistic sound engine architecture & open-source audio sources](2026-11-28-godot-sound-engine-architecture-and-sources.md) | Accepted 29 Nov (coordinator, owner delegated); build queued |
| 2026-11-28 | [Godot Chennai: fast-mode QA playtest, bug list, audio & design suggestions](2026-11-28-godot-qa-playtest-and-design.md) | Accepted 29 Nov (coordinator, owner delegated) |
| 2026-11-27 | [Godot Chennai: "Madras 24/7" world kit (trains, air, plants, food, shops, buildings, bridges, home goods, people)](2026-11-27-godot-madras-247-world-kit.md) | Proposed; prototype for review |
| 2026-11-27 | [Godot Chennai: realistic Tamil Nadu vehicles shortlist from Sketchfab (autos, bikes, cars, lorry, buses, service vehicles)](2026-11-27-godot-realistic-vehicles-shortlist.md) | Accepted (owner, 27 Nov); build waits for the world kit review |
| 2026-11-27 | [Godot Chennai: realistic animals shortlist from Sketchfab (dogs, cattle, buffalo, goats, pony, birds, fish)](2026-11-27-godot-realistic-animals-shortlist.md) | Accepted; 22 built and photographed (G-576), owner picks what goes in |
| 2026-11-27 | [Godot Chennai: story mode "திண்ணை" (teen to adult, Tamil dialogue, everyday side jobs)](2026-11-27-godot-story-mode.md) | Accepted 29 Nov: D1 = B (story starts at 18), D2-D5 recommended (coordinator, owner delegated) |
| 2026-11-27 | [Godot Chennai: character movement and fighting](2026-11-27-godot-character-movement-prototype.md) | Accepted 29 Nov: recommended options (coordinator, owner delegated) |
| 2026-11-27 | [Godot Chennai: open issues from the gameplay video review](2026-11-27-godot-video-review-open-issues.md) | Proposed |
| 2026-11-27 | [Godot Chennai: merge repair report and parallel work plan](2026-11-27-godot-merge-repair-and-work-plan.md) | Repairs done (uncommitted); plan Proposed |
| 2026-11-26 | [Godot button & HUD controls visual redesign](2026-11-26-godot-buttons-redesign.md) | Accepted 29 Nov: option B (coordinator, owner delegated) |
| 2026-11-23 | [Chennai: real-world city reconstruction, audit and blueprint](2026-11-23-chennai-city-reconstruction-blueprint.md) | Accepted for the Godot version (owner, 23 Nov); written against the Three.js code, mapped to Godot in `godot-chennai/MIGRATION_PROMPT.md` §9 |
| 2026-11-23 | [Chennai: real Tamil Nadu trains and buildings (Google 3D Tiles ruled out)](2026-11-23-chennai-real-trains-and-buildings.md) | Accepted for the Godot version (owner, 23 Nov), via `MIGRATION_PROMPT.md` §9 |
| 2026-11-05 | [Intercity carpool app next to Hop](2026-11-05-intercity-carpool-app.md) | Proposed |
| 2026-11-05 | [Brand name conflict: "Hop"](2026-11-05-brand-name-conflict.md) | Deferred, keeping Hop for now |
| 2026-11-05 | [UI review follow-ups](2026-11-05-ui-review-follow-ups.md) | Proposed |
| 2026-11-05 | [Architecture: making Hop scale](2026-11-05-architecture-scalability.md) | Proposed |
| 2026-11-05 | [Open issues found during testing](2026-11-05-open-issues-from-testing.md) | Not fixed |
| 2026-11-05 | [Feature gaps and unique features](2026-11-05-feature-gaps-and-unique-features.md) | Partly done (monthly pass, chat) |
| 2026-11-05 | [Payments, SMS and calling, after approval](../hop-platform/docs/PROVIDERS-PENDING.md) | On hold until product approval |
| 2026-11-05 | [Compact UI redesign (Rider + Captain)](2026-11-05-compact-ui-redesign.md) | Partly built |
| 2026-11-05 | [UX review of the compact redesign](2026-11-05-ux-review-compact-redesign.md) | Proposed |
| 2026-11-06 | [Button placement audit](2026-11-06-button-placement-audit.md) | Approved and built |
| 2026-11-06 | [Hop originals: UX innovations](2026-11-06-hop-originals.md) | Approved; phases 1–3 built |
| 2026-11-07 | [Customising the OpenStreetMap map](2026-11-07-openstreetmap-customisation.md) | 1–3 and 3D built |
| 2026-11-07 | [Unique features we can advertise](2026-11-07-advertisable-unique-features.md) | Proposed |
| 2026-11-24 | [Godot controls redesign: touch and gamepad](2026-11-24-godot-controls-redesign.md) | Accepted 29 Nov: scheme A, tilt later (coordinator, owner delegated) |
| 2026-11-24 | [Chennai culture and life: Tamil and English, temple visits, swimming, riding](2026-11-24-chennai-culture-and-life.md) | Proposed; owner decisions open |
| 2026-11-27 | [Godot character pose review with renders](2026-11-27-godot-pose-render-review.md) | Proposed |
| 2026-11-27 | [Godot: open issues after the street AI and grounding fix](2026-11-27-godot-street-ai-and-grounding-open-issues.md) | Proposed |
| 2026-11-27 | [Godot: button look, shore waves, swimming and thirst (interactive prototype)](2026-11-27-godot-buttons-beach-prototype.md) | Proposed; prototype for review |
| 2026-11-27 | [Godot: nine real-Chennai place prototypes (tea kadai, mess, market, station, bus stand, bridge, park, shore shrine, beach stalls)](2026-11-27-godot-real-places-prototypes.md) | Proposed; prototypes built and photographed |
| 2026-11-27 | [Godot: two real-Chennai building prototypes with photo materials](2026-11-27-godot-real-buildings-prototype.md) | Proposed; prototype built and photographed |
| 2026-11-28 | [Godot: title reveal, four in-engine ideas with playable storyboards (replaces the Gemini opening)](2026-11-28-godot-title-reveal-concepts.html) | Accepted 29 Nov: A with B's freeze (coordinator, owner delegated) |
| 2026-11-28 | [Godot: YouTube reveal trailer, Short, thumbnail and upload text (built from in-engine footage)](2026-11-28-godot-youtube-reveal-trailer.md) | Built; owner to review music and Tamil before upload |
| 2026-12-04 | [Godot: start-up time and the main thread's waits on worker threads](2026-12-04-godot-boot-time-and-main-thread-waits.md) | Proposed; measured on desktop only |
| 2026-12-04 | [Godot: vehicle damage, street knock-downs and traffic overlap, what is still open](2026-12-04-godot-vehicle-damage-open-issues.md) | Proposed; found while building G-990 to G-992 |
| 2026-12-08 | [Godot: the tea kadai as the hub (engagement loop, enterable buildings)](2026-12-08-godot-tea-kadai-engagement-hub.md) | Proposed; prototype published, owner to choose |
| 2026-12-08 | [Godot: shops, petrol, radio, loading screen and the plan to 1 January](2026-12-08-godot-shops-petrol-radio-release-plan.md) | Proposed; prototype published, owner to choose |
| 2026-12-08 | [Godot: what a flyable aeroplane would need (runway, flight model, far city)](2026-12-08-godot-aeroplane-runway.md) | Proposed; not built (owner: write it down, do not build) |
| 2026-12-08 | [Godot: road guidelines, zebra crossings, barricades, direction boards, trees in the road](2026-12-08-godot-road-guidelines-signs-trees.md) | Built 8 Dec (G-1900…G-1906); partly open |
| 2026-12-11 | [Godot: what is left of collisions, cars and buildings](2026-12-11-godot-collisions-cars-buildings-leftovers.md) | Proposed; not built |
| 2026-12-13 | [Godot: what is left after the 13 Dec wrap-up](2026-12-13-godot-wrap-up-leftovers.md) | Proposed; not built |
