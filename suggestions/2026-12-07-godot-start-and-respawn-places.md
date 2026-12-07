# Godot: where a new game starts, and where the player wakes or resumes

Date: 2026-12-07. Status: Proposed. Scope: `godot-chennai/` (Madras 24/7): New Game start point and opening, Continue, and the places the player resumes at. Read-only investigation, no code changed, Godot not run.

Owner (7 Dec): the player should "not wake up from our home" at the start; "we can do good design, like how the player would start from other places".

## Summary

Every start today (New Game, Continue, a fresh boot) puts the player at one fixed point in Anna Nagar, because the player is placed at `world.spawn` and nothing about the player's position is saved. The UI-4 wake-up (G-1173) only adds eyes-opening there. Knock-out and arrest already use places (hospital, police station). This proposal gives New Game seven arrival scenarios on real Chennai places, all using existing models, and a short ladder of resume places (autosave position, home bed, last vehicle, last safe place). Recommended: story-ordered first start (arrive by train at Egmore), random after that, owner-selectable later.

## Evidence: what the code does today

- **New Game.** `CombatWiring.new_game` (`src/app/combat_wiring/combat_wiring.gd:1113`) clears fights and arms `RespawnFlow.arm_opening`; on the first `play` state `RespawnFlow.opening` (`respawn_flow.gd:256`) opens eyes over 1.5 s (short/reduced motion: 0.6 s fade) and shows the first objective as a toast (`combat_wiring.gd:1098`). It never moves the player. The player was already put at `world.spawn` at load: `main.gd:321-322` (`rig.place(WorldOrigin.to_scene(start, 0.05), world.spawn["heading"])`), after `wait_ready_around(world.spawn["point"], ...)` (`main.gd:290-294`) and `play_wiring.prepare`/`life.prepare(world.spawn["point"])` (`main.gd:347`, `:586`).
- **The spawn is a constant.** `CityWorld.SPAWN_NEAR = Vector2(40, 60)` (`src/game_world/city/city_world.gd:35`, `_find_spawn` :184) snapped to the nearest road. The content has its own `spawn` {x 12.65, z 54.5} and a `home` place at (18, 42.8) (`src/missions/content/content.json`, `GameContent.spawn` `game_content.gd:72`). Stage 1 "Morning walk" and the starting car/bike (`parking` ids `car-start`, `bike-start`, about (15, 47) and (5, 74)) are all in Anna Nagar.
- **Continue.** No position is saved: `cow-progress-v1` holds stages, money, life (`save_store.gd:3`); `autosave(reason)` (`:197`) only copies the file into slot 0. Continue therefore also starts in Anna Nagar, at the spawn, whatever the player was doing.
- **Knocked out.** `_knocked_out` (`combat_wiring.gd:1007`) -> `_hospital()` (:1015) -> `RespawnPlaces.hospital_for` (`respawn_places.gd:64`: nearest OSM `hospital` point or the content's Sugam Hospital at (3581.6, 179.4), else the spawn) -> `RespawnFlow._find_spot` (`respawn_flow.gd:452`) finds open ground, waits for the streets, wakes; `_ko_wake` (:1037) bills Rs 100, restarts the stage, autosaves. Documented in G-1170 (`docs/technical-decisions.md:5278`).
- **Busted.** `_on_busted` (`combat_wiring.gd:1055`): fine, weapons, stage; WALK OUT releases the player at the station the police chose (`station + (0, 6)`, moved to open ground).
- **Sleep.** `HomesLayer.sleep` (`src/app/homes_layer/homes_layer.gd:592`): night passes, health restored, game saved. The player leaves the home by its door; no "wake at home" place is stored.
- **Quit mid-job.** In-game quit calls `MissionSession.quit_job` -> `JobRunner.quit` (`mission_session.gd:1088`, `job_runner.gd:195`): the job fails as "abandoned". Closing the app mid-job saves nothing about the job or position; the next Continue is at the spawn.
- **Title tour.** `TitleWiring` already moves the streaming focus to a tour spot (Marina, T. Nagar or Central, by seed) and hands it back with a ground wait (`title_wiring.gd:1-14`, `released`, 60 m radius). This is the mechanism a distant start needs.

## Catalog check (coordinates are world metres (x, z) from the data)

| Place | Where | Source |
|---|---|---|
| Egmore station | (5735, 525), building at (5564, 798) | `data/landmarks/candidates.json` kind `station` |
| Central station / Central Metro | (6977, -46) / (6912, 364) | same |
| Chennai Beach station | (8864, -732) | same |
| Park Town bus terminus pad | (7972, -290) | `data/places/sites.json` `bus_terminus`, `terminus_pads.json` |
| Koyambedu bus terminus | (-508, 2084) | `sites.json` `bus_terminus`; Koyambedu rail (-1653, 1284), Market (-1288, 2226) |
| Marina (sand, stalls) | corn (7602, 4720), boats (7451, 6576), wheel (7571, 4869) | `sites.json` `marina_*` (all kinds present, `PlaceCatalog`) |
| Tea kadai | 532 sites, e.g. Gandhi Nagar (-27314, 12205) | `sites.json` `tea_kadai`; pick the nearest to the chosen area at load |
| Home (Anna Nagar), hospital | (18, 42.8), (3581.6, 179.4) | `content.json` `places` |
| Police stations | every OSM `police` point | `PoliceStations` (G-915) |

Not found as data: a dedicated **auto stand** kind (only `bus_stand` x13 and `bus_terminus` x3 exist; "auto stands at the rail terminus" is prose in `areas.json`). A metro station is a landmark point only; whether it has a walkable concourse model is not verified.

## Design 1: opening scenarios for a new game

Common rules: the player is placed at the scenario's kerb/platform exit point by the existing `_find_spot` search; the start tile is made the title tour spot (so the 60 m ground is already streaming behind the title); no new asset, no extra load; first line of text is one toast in English and Tamil (original wording); the objective ends at a paid job that already exists in `content.json`. Phone cost for all: one wait for 60 m of ground (already paid for the Anna Nagar start), traffic and people from `CityLife` following the spot, one toast, one camera ease. No extra chunks, models or audio.

| # | Scenario | Place | 8-15 s opening (existing assets only) | First line (draft) | Hook |
|---|---|---|---|---|---|
| 1 | Arrive at Egmore with a suitcase | Egmore (5735, 525) | Black, train sound, a parked train at the platform (rail kit), player in the concourse door with a bag prop (`carryPose` box), camera 3 m behind rising to the follow height while walking 6 m out; horn; fade in | "Egmore. Madras, again." / "எழும்பூர். மதராஸ், மறுபடியும்." | `egmore-transfer` job (ambulance) or a cab at the station (`cab_driver.gd`) |
| 2 | Central, the long way out | Central (6977, -46) | Same walk through the front; an auto passes | "Central. Rs 400 and a name." | `cab-ride` |
| 3 | Step off a bus at Koyambedu | Koyambedu terminus (-508, 2084) | Existing bus models and `stand_door_*` points, G-741 "passenger stepping off a bus" landing off the road; bag on shoulder; bus pulls away | "Last stop. Koyambedu." | `bus-route`, `food-delivery` (market) |
| 4 | Marina at dawn | Marina (7602, 4720) | Eyes open on sand (`sand_walk`), gulls, tea stall in view; camera rises from sitting height (existing wake camera) | "The sea is the only thing awake." | morning-walk style job; `marina-evening` cab later |
| 5 | Tea stall, first morning | nearest `tea_kadai` to a chosen district | Player stands with a glass; the stall's two-way NPC chat (G-prototype, tea stall) opens the first task | "One tea, then work." | `courier` |
| 6 | Chennai Beach, suburban train | Chennai Beach (8864, -732) | Same as 1 on the suburban platform; walk to Park Town terminus pad (7972, -290) | "Beach station. First train of the day." | `auto-shift`, `courier` |
| 7 | Metro to the street | Central Metro (6912, 364) | Up the stairs into daylight (only if a walkable concourse exists; else stays out) | "Next stop, Central. Mind the gap." | `cab-ride` |
| 8 | Home (kept) | Anna Nagar (18, 43) | Today's wake-up, only for Continue-from-sleep and for a bought home | - | stage 1 |

Choosing: **recommended default = story order, then random**: the first New Game is always #1 (the story is "arrive in Madras", D1=B: story starts at 18), later New Games pick randomly from #1-#6 (never the same twice in a row; #7 only if verified); the character screen (G-1080) gets a "Where do you begin" row, default Random, later. Rejected: always owner-chosen first (more UI before play, weak phones show one extra screen), always home (the owner's complaint).

Open design problem (do not guess): stage 1 and the starting car and bike are in Anna Nagar, 5 to 9 km from scenarios 1-6. Recommended: the opening objective is the nearest existing city job (jobs are already spread in 8+ districts, `test_job_spread`), stage 1 is offered at home by the phone/board once the player owns or visits the Anna Nagar home, and the start car and bike stay parked there. A `start_hook` field per scenario (job id, first toast) in a new `data/` JSON keeps this out of code.

## Design 2: respawn and resume places

Option A (recommended): a short ladder, nearest rule first.
1. Knocked out: nearest hospital (built). Arrested: police station (built).
2. **Continue**: the last autosave position. Add `at {x, z, yaw}` and `safe` (on foot, not in a fight, not wanted) to the autosave written on job end, leaving a vehicle, respawn and sleep (`SaveStore.autosave` reasons already exist: "job", "vehicle", "respawn"). Continue places the player there with the existing hold-until-streamed and `_find_spot` ring search; a missing `at` falls back to the story's first start.
3. **Slept**: wake at that home's bed point (the home that was slept in; the interior already saves), with the wake-up eyes. Sleeping outdoors is not offered.
4. **Last used vehicle**: when the player was driving at quit, resume on foot beside that vehicle's last parked spot (vehicle spot saved with the `vehicle` autosave); a destroyed or lost vehicle returns to its home parking.
5. **Last safe place**: the last `safe` autosave position is the fallback for a damaged or unreachable resume (inside a building, off the map, tile not loaded in time).
6. **Quit mid-job**: closing the app saves the job as "resume at stage start" (no abandoned-failure, no fine) and Continue puts the player at the last autosave position, not at home; an explicit in-game QUIT JOB keeps the abandoned failure.
7. **Fast travel without teleport**: a paid bus or train ride at a stop: reuse the rail ride mode (`railway.gd`, `ride_details` timetable) and the bus `bus-route` job; time passes at the real timetable, 8-15 s of window view with the clock moving, then the player steps off at the destination stop like scenarios 1 and 3. No instant jump, no extra assets.

Option B: always the nearest of home, hospital, police station, bus terminus. Simple, but wakes the player somewhere unrelated to what they did. Option C: keep the fixed Anna Nagar spawn for Continue. No change, and the owner has rejected it.

## Recommendation (summary)

1. First New Game: arrive by train at Egmore with a bag (#1); later New Games random from #1-#6.
2. Make the chosen start the title tour spot so the start streams in behind the title; no extra load or assets.
3. Save `at` and `safe` in autosaves; Continue resumes there (never at home unless the player slept there).
4. Knock-out and arrest stay as built; sleep wakes at the slept-in home; quit mid-job resumes the job's stage at the last position.
5. Fast travel is a timetable train or bus ride, not a teleport.

## Open questions

- Is a train always at the platform at the chosen hour? The rail timetable decides; a scripted standing train may be needed (not verified).
- Where should the start car and bike live for a non-Anna Nagar start (stay home, or one at the start)?
- Should stage 1 be moved near the arrival, or stay at home as described?
- Do the owner's character-select rows get "Where do you begin" now or after the first build?
- Verify before building: platform exit points at Egmore, Central and Chennai Beach on foot; the metro concourse; `wait_ready_around` time at a far spot on the POCO M6 Pro (the title tour already does it at launch).
