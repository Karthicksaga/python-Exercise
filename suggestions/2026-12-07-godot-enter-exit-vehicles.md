# Godot: getting in and out of vehicles (doors, carjack, bus, bike), the head through the roof, hands on the bars

- **Date:** 7 Dec 2026
- **Status:** In progress. Option A is built on the recorded clips (G-1371) and the carjack on the pulled-from-seat clip
  (G-1460, G-1461, 8 Dec); the seating data fixes are built. All uncommitted; the phone is not checked since 8 Dec 9:19.
- **Scope:** `godot-chennai/` (Madras 24/7): `src/vehicles/boarding.gd`, `driving.gd`, `src/app/player_rider_link.gd`,
  `src/app/city_life/carjacking.gd`, `src/app/driving_wiring.gd`, `src/player/follow_camera.gd`,
  `src/player/poses/seat_pose.gd`, the manifests in `assets/vehicles/*.json`.

## Owner feedback (7 Dec 2026)
1. "When entering a car, like when stealing a car, the action is not good: the player just goes to the door and
   just turns it and does some action. It is really irritating. Opening a car, closing a car, entering the car:
   not good. Come up with a prototype, describe the current behaviour and propose one."
2. "In some cars the HEAD is showing." "We have two different types of auto. In one of the autos the driver's
   HEAD is showing." "Check all the postures and whether the driver is properly seated in every vehicle."
3. "On the bike the hand is not holding the handlebar properly."

## Summary
- **Getting in today is a timer, not an action.** `Boarding` (G-77) walks the player to a point 0.5 m outside the
  door, then stands him still for 0.5 s while the door rotates by itself (no hand on the handle), then slides the
  whole body in a straight line from the standing point to the seat in 0.7 s while blending the standing pose into
  the seated one and turning 90° (no step in, no duck, the legs pass through the sill and the door), then waits
  0.4 s seated while the door shuts. On the 12 owner-model cars and lorries there are **no door nodes**, so the
  0.5 s "open" and 0.4 s "close" are a man standing at a closed door and a man sitting still: this is the "goes to
  the door, turns and does some action" the owner sees. The game camera hard-cuts at GET IN from behind the player
  to a chase view 8.5 m behind the car, so the whole thing is watched from far away.
- **The head shows through the roof in 17 of 31 variants** for the default 1.75 m hero (19 for the tallest
  selectable character, 1.83 m), measured crown against the drawn roof liner. Cause: `VehicleManifest.fit_headroom`
  keeps only 0.8 m between the hip joints and the manifest's bounding-box height; a seated 1.75 m figure needs about
  0.86-0.88 m to its crown, and the bounding box is 0-40 cm above the roof over the driver. The worst, and the "one
  auto": **auto_chennai's driver sat 0.28 m ahead of its bench** (the donor auto's seat), head 35 cm out in front
  of and above the canopy. **Fixed** for every variant but the two lorries (model scale) by a measured
  `seat_drop_m` per manifest and the auto_chennai seat moved onto its bench.
- **The bike hands:** the ported motorbike's palms are on its bar (1.4 cm in every state, chase and driver's view,
  leaning, stopped on a foot). The owner's **cruiser_bike** palms were **20-22 cm** off its bars (the manifest's
  grip points were copied defaults; its bars sweep back 30 cm), the **sport_bike** 7-10 cm off (and its rider 5 cm
  into the seat), and **auto_chennai's** palms left its welded handlebar by 16 cm when steering. The 6 Dec test
  passed because it measures palms against the same data points the pose aims at, not against the drawn mesh.
  **Fixed** (grip points measured on the meshes; a welded bar no longer turns the palms); a new test measures
  palms against the drawn triangles.

## 1. What happens today (from the code and the screenshots)

Timings are `Boarding` constants (`src/vehicles/boarding.gd:12-34`), confirmed by the event times the shot tool
logged (`tests/tools/enter_exit_shots.gd`, `before1.log`). "Walk" is the approach: path length / pace, pace =
clamp(length / 2.0 s, 1.4, 3.0 m/s), at most 4 s (`boarding.gd:217`).

| Vehicle | Phases (seconds) | Total after the walk | What the player sees |
|---|---|---|---|
| Car with door nodes (hatchback, sedan, taxi, saloon, suv, coupe, ambulance, goods carrier) | walk, **open 0.5**, sit 0.7, **close 0.4** | 1.6 s | stands still facing the door while it swings by itself; slides diagonally into the seat (pose blend + 90° turn); door shuts while he sits |
| Owner-model car or lorry, no door nodes (hatch_a/b, sedan_b, police, electric_suv, 5 coupes, truck_a/b) | the same | 1.6 s | the door never moves: 0.5 s at a closed door, then the body slides **through** the closed door, then 0.4 s sitting still |
| Carjack (car, auto, bike) | walk (at least 0.5 m: `MIN_PULL_APPROACH`, the figure hops back when pressed at the door), open 0.5, **pull 0.5** (player's `carry(&"pull")` pose: both arms forward), boarding paused, driver **teleported** from the seat to 0.9 m outside and 0.9 m back (`carjacking.gd:396-416`), hands up 0.5 s (`Carjack.OUT_CIVIL_TIME`), then run 55 % / fight 30 % / chase 15 %, then sit 0.7, close 0.4 | 2.1 s + reaction | no grab, no drag; the driver vanishes from the seat and appears beside the car |
| Bus (driver) | walk to the kerb-side front door, open 0.5, climb along the aisle (at most 1.2 s), sit 0.7, close 0.4 | 2.8 s | walks the aisle; passengers use `BusBoarding` (G-520) |
| Auto (no door, style "step") | walk, sit 0.7 | 0.7 s | slides sideways onto the bench |
| Bike (style "swing") | walk, sit 0.8 | 0.8 s | glides sideways onto the bike with the legs blending through it; the side stand stays down until he is seated (`take_controls`) |
| Getting out (door) | open 0.5, stand 0.7, close 0.4 (control back at "free", 1.2 s) | 1.6 s | door swings by itself, body slides out to 0.5 m outside, door shuts behind |
| Getting out (auto, bike) | stand 0.7 / 0.8 | 0.7-0.8 s | the bike's stand drops at once when GET OUT is pressed (`Vehicle.park`), before he stands up |

- **Animation:** no enter, exit, open-door or mount clip exists. Clips in the game: `idle, walk, run, sprint`
  (`locomotion.glb`), `jab, cross, hit_head, hit_chest, jump_*, phone, pick_up, carry, get_up` (`actions.glb`,
  Quaternius CC0), 10 Mixamo combat clips (`mixamo_combat.glb`), the cast's authored `sit` and `talk`. Getting in is
  `HumanFigure._sit()` blending the clip pose into the solved `SeatPose` by `seat_amount`
  (`human_figure.gd:1037-1056`) while `Driving._pose_boarding` lerps the body from the door point to the hips
  (`driving.gd:571-583`).
- **Camera:** at GET IN `Driving.camera_target()` switches to the vehicle and `FollowCamera.follow()` clears
  `_primed`, which snaps (`follow_camera.gd:315-322, 456-463`): a hard cut to `camera_distance` (8.5 m car, 6.5 m
  bike, 15 m bus) behind the vehicle. Getting out cuts back to the player at "free".
- **Sound:** one door-shut recording at "shut" (or on sitting for doorless kinds, `vehicle_sounds.gd:121-126`), the
  engine's starter when driving begins (`Sound.set_engine` -> `EngineVoice.setup(..., true)`), its stop sound on
  getting out. No handle click, no door-open sound, no seat creak, no kick-stand sound.
- Evidence (contact sheets, 0.15 s apart, outside view and game camera): `D:/tmp-build/enter-exit-shots/before/
  seq_<hatchback|sedan|hatch_a|truck_a|auto|motorbike|sport_bike|hatchback_carjack>_<in|out>_<outside|gamecam>.png`.

## 2. Seating audit (every drivable variant, real figures, against the drawn triangles)

Measured by `tests/scene/test_seating.gd` (new) and `tests/tools/enter_exit_shots.gd --only=head` (renders): head =
crown (head joint + the figure's crown offset along the head's up axis) to the first triangle above it; palms = palm
centre to the nearest drawn triangle (1.5 cm is a palm resting on a bar); hips = hip joint to the surface under it.
Before and after are the hero (1.75 m) / the tallest selectable character (it-professional-m, 1.83 m).

Measured 8 Dec 2026 on the current tree (after the fixes in section 3), `test_seating` passing (1 test, 164 assertions). Head room is positive when the crown is under the roof liner ("-" = open: bikes, race car). The "before" values were not kept as a full table; the ones that were wrong are in section 3 with their causes.

| Variant | Head room, cm (hero / tallest) | Palms off the grip, cm | Ankles, cm | Hips over the seat, cm |
|---|---|---|---|---|
| hatchback | +6.1 / +4.1 | 0.7 / 0.7 | 0.0 / 0.0 | 15.1 / 15.3 |
| taxi | +5.3 / +3.3 | 0.7 / 0.7 | 0.0 / 0.0 | 12.2 / 12.3 |
| police | +7.1 / +5.0 | 28.9 / 28.9 | 0.0 / 0.0 | 41.1 / 41.3 |
| gang | +6.1 / +4.1 | 0.7 / 0.7 | 0.0 / 0.0 | 15.1 / 15.3 |
| auto | +3.1 / +1.1 | 1.2 / 1.2 | 0.0 / 0.0 | 9.1 / 9.2 |
| motorbike | - / - | 1.4 / 1.5 | 0.0 / 0.0 | 13.8 / 13.9 |
| ambulance | +47.2 / +45.1 | 0.7 / 0.7 | 0.0 / 0.0 | 15.2 / 15.3 |
| bus | +64.0 / +61.8 | 0.7 / 0.7 | 0.0 / 0.0 | 12.0 / 12.3 |
| saloon | +6.0 / +3.8 | 0.7 / 0.7 | 0.0 / 0.0 | 2.7 / 2.8 |
| suv | +5.8 / +3.8 | 0.2 / 0.2 | 0.0 / 0.0 | 10.7 / 10.8 |
| coupe | +4.6 / +2.4 | 0.7 / 0.8 | 0.0 / 0.0 | 1.2 / 1.3 |
| race_car | - / - | 10.6 / 10.6 | 9.1 / 5.1 | 25.7 / 25.9 |
| sedan | +5.8 / +3.8 | 0.7 / 0.7 | 0.0 / 0.0 | 11.7 / 11.8 |
| share_auto | +5.8 / +3.7 | 1.2 / 1.3 | 0.0 / 0.0 | 8.2 / 8.4 |
| goods_carrier | +5.7 / +3.6 | 0.1 / 0.1 | 0.0 / 0.0 | 8.7 / 8.8 |
| bus_lowfloor | +95.0 / +92.8 | 0.7 / 0.7 | 0.0 / 0.0 | 12.0 / 12.3 |
| bus_mofussil | +68.0 / +65.8 | 0.7 / 0.7 | 0.0 / 0.0 | 12.0 / 12.3 |
| hatch_a | +5.8 / +3.7 | 11.3 / 11.2 | 0.0 / 0.0 | 27.9 / 28.0 |
| hatch_b | +6.0 / +3.9 | 26.4 / 26.4 | 0.0 / 0.0 | 40.2 / 40.4 |
| sedan_b | +6.1 / +4.0 | 31.6 / 31.6 | 0.0 / 0.0 | 49.1 / 49.3 |
| electric_suv | +6.4 / +4.3 | 10.4 / 10.2 | 0.0 / 0.0 | 45.5 / 45.7 |
| sport_coupe_b | +4.5 / +2.3 | 20.5 / 20.5 | 0.0 / 0.0 | 28.8 / 29.0 |
| compact_coupe | +4.4 / +3.7 | 9.6 / 9.6 | 0.0 / 0.0 | 33.2 / 33.4 |
| widebody_coupe | +3.8 / +3.0 | 10.7 / 10.7 | 0.0 / 0.0 | 34.1 / 34.3 |
| auto_chennai | +5.1 / +2.4 | 3.1 / 3.1 | 0.0 / 0.0 | 12.6 / 12.7 |
| super_gt | +6.6 / +4.4 | 13.0 / 13.0 | 0.0 / 0.0 | 23.6 / 23.8 |
| truck_a | +5.0 / +2.8 | 9.1 / 8.9 | 0.0 / 0.0 | 9.6 / 9.8 |
| truck_b | -100.0 / -100.0 | 3.7 / 3.7 | 0.0 / 0.0 | 9.2 / 9.4 |
| sport_coupe | +6.0 / +3.8 | 11.4 / 11.4 | 0.0 / 0.0 | 21.5 / 21.7 |
| sport_bike | - / - | 1.2 / 1.2 | 0.0 / 0.0 | 11.7 / 11.9 |
| cruiser_bike | - / - | 0.3 / 0.3 | 0.0 / 0.0 | 9.4 / 9.6 |

Notes: "opaque glass" bodies (every closed model: the owner's scans and the scripted palette glass) show only a head
that pokes out, so their hands and hips are invisible from outside (the driver's view draws a wheel at the grips).
The owner-model cars have no seat mesh (hips 0.2-0.6 m over the floor), invisible for the same reason.

## 3. Bugs found

| Bug | Cause (file:line) | Fix | Effort | State |
|---|---|---|---|---|
| Head through the roof (17/31 variants, hero) | `vehicle_manifest.gd:240` `HEADROOM := 0.8` against `size_m.height` (`:84-86`): too little room and the wrong roof | `seat_drop_m` per manifest, measured; `fit_headroom` takes the larger drop (`vehicle_manifest.gd:245-262`) | S | **done** (but lorries) |
| auto_chennai head out of the canopy, body over the floor | `assets/vehicles/auto_chennai.json` driver `hip` [0, 0.9, -0.4] copied from the donor auto: 0.28 m ahead of this model's bench, and its GLB grip/foot nodes are 9 cm too high | hip [0, 0.81, -0.12] (on the bench; hands and feet come down with it because their offsets are measured from the GLB seat node) | S | **done** |
| auto_rickshaw head 3.3 / 6.6 cm through the canopy | canopy liner 1.67 m, seat lean 0.45 | lean 0.55 + `seat_drop_m` 0.045 | S | **done** |
| cruiser_bike hands 20-22 cm off the bars | `cruiser_bike.json` grips at a copied default (±0.33, 0.961, -0.545); the drawn bars sweep back to (±0.37, 1.05, -0.15) | grips (±0.32, 1.055, -0.205), rider upright (lean 0.1: hands at chest height on a cruiser) | S | **done** |
| sport_bike hands 7-10 cm off, rider 5 cm into the seat | `sport_bike.json` hip y 0.655 under the seat top (0.71); grips copied | hip y 0.79, grips (±0.27, 0.92, -0.41), feet up to the pegs | S | **done** (check feet below) |
| auto_chennai palms leave the bar when steering (16 cm at 0.6 rad) | the bar is welded into the body, its `steering` node is a marker, but `steer_ratio` 1 turns the palms | `VehicleModel.measure_ride_pose`: a bar whose `steering` node draws nothing gets `steer_ratio` 0 (`vehicle_model.gd:320-324`) | S | **done** |
| The 6 Dec hands test passed while hands were in the air | `test_driver_view.gd:217-244` compares palms with `drawn_grip`, which is the pose's own data (`vehicle_model.gd:519-522`), not the mesh | new `tests/scene/test_seating.gd` measures against the drawn triangles | S | **done** |
| truck_b head 39 cm through the cab roof; truck_a head in its roof shell | the lorry GLBs are about 0.75 of real size (handoff, 6 Dec item 1): truck_b leaves 0.55 m from seat to roof | rescale both GLBs (Blender, `tools/blender/real/`), re-run `cab_fix.py` | M | **not done** (listed as known in the test, may not get worse) |
| race_car hands 10.6 cm off the wheel, feet 5-9 cm short | `formula.glb` `grip_steer_*` nodes 0.36 m behind the drawn wheel | move the nodes in the build script | S | **not done** (hidden in the cockpit; known in the test) |
| motorbike feet 3.3 cm short of the pegs (hero only) | legacy manifest (byte-for-byte copy, G-3) | a per-model pose override, or accept | S | not done |
| Mount and dismount frames: palms 15-50 cm off the bars, legs through the bike | the 0.8 s blend has no leg swing (section 1) | the proposal below | M | proposal |

## 4. Proposal: getting in and out (three options; the first is the recommendation)

Common to all options: no new assets (the same clips, procedural door and pose blends, `HandReach` for the hand on
the handle, `SeatPose` for the seated end), no per-frame allocation (the phases are a fixed table like `Boarding`'s),
the door rotation from the existing `VehicleModel.set_door`. For the 12 models without door nodes the door cannot
move: options A and B **shorten the open/close phases to 0.15 s there** (a hand on the window line and a door
sound, no fake waiting), and the proposal recommends cutting real door leaves from those GLBs later (M effort per
model). The camera keeps the third-person view but **eases** to the vehicle (0.35 s blend from the on-foot orbit to
the chase position, small push-in of 10 % during the door phase) instead of the hard cut; reduced motion: a cut.
Pressing GET IN again while boarding skips to the end (seated, door shut).

### Option A (recommended): "Quick by default, full the first time"
| Phase | Car (s) | What moves |
|---|---|---|
| Approach | as today (walk/jog), last 0.6 m auto-aligns to face the handle | walk clip, heading eased |
| Reach | 0.20 | right/left hand to the door handle (`HandReach` on the walk pose), handle click sound |
| Open | 0.35 (0.15 no door node) | door to 65°, hinge sound; body leans back a little |
| Turn and step in | 0.45 | yaw 90° about the inner foot, near leg lifts over the sill (knee raise on the near leg from the seat pose's leg solve), head ducks 8 cm under the roof edge (neck bend) |
| Sit | 0.30 | hips onto the seat, `SeatPose` blended in from 0.6 |
| Close | 0.30 (0.15) | the near hand pulls the door, slam sound; engine starter |
| Total after the walk | **1.6 s full, 1.0 s quick** | quick = reach 0.1, open 0.2, step 0.35, sit 0.2, close 0.15 |
- Full the first time the player gets into each vehicle (per spawned vehicle), quick after, a setting
  "Entering vehicles: quick / full".
- **Carjack:** walk; reach 0.2; yank the door open 0.25 (fast, louder); grab: the player's arms to the driver's
  collar (`HandReach` to the driver's chest bone) 0.25; **pull**: the driver's figure is moved out along an arc over
  0.5 s (seated pose blended to standing while the root follows the arc, his hands up), dropped 1 m out; existing
  fear reaction (hands up 0.5 s, run/fight/chase); player steps in as above. Total about 2.0 s plus the reaction.
- **Bus driver:** door folds 0.5 (exists), step up 0.3 with the step-up root lift, aisle as today, sit 0.5.
- **Auto:** grab the canopy bar (right hand) 0.15, step in sideways 0.4 (near leg first), sit 0.25: 0.8 s.
- **Bike:** from the left: left hand to the left grip 0.15; swing the right leg over the seat 0.45 (the right
  ankle follows an arc over the seat, `SeatPose` leg solve), sit 0.15, right hand to the grip 0.1, **stand up**
  (kick-stand node rotates up 0.2 with a click) while the feet go to the pegs: 1.0 s.
- **Exit:** handbrake click, door opens 0.3, swing the near leg out and stand 0.5 (duck), step away 0.2, door
  closes behind 0.3 (or stays open: setting). Bike: stand down 0.2 first (click), leg back over 0.4.

### Option B: "Always quick" (about 0.8-1.0 s)
The quick timings of A for everything, no first-time full version. Least change for the player, still shows the
hand, the door and the step; carjack 1.5 s plus the reaction. Cheapest to tune.

### Option C: "Mocap clips" (looks best, needs assets)
Mixamo has getting-in/out-of-car style clips; they would need the owner's approval (licence and shortlist rule),
baking onto the MPFB rig like the combat clips, and per-vehicle seat heights still need the procedural fit. About
2.5 s per entry; best for the full version of A later. Not proposed now because no such clip is in the project.

### Cost on the POCO M6 Pro
A and B: one extra hand solve per frame for the player only while boarding (the arm solve already runs every
frame seated), no new nodes, no new materials, one or two more one-shot sounds (handle, kick-stand) from the
existing door recordings. C adds one retargeted clip per entry type (the retarget runs on a worker thread, cached).

### Clips and poses: what exists, what is missing
- Exist: walk/run, the seat pose solve (hips, legs, arms, fingers), `HandReach` (palm to a point), `KickPose`
  (a leg raised), `PlacePoses.hands_up`, `Knockdown` falls and the get-up clip, the `carry(&"pull")` arms pose.
- Missing (do not invent): a door-handle grab, a leg-over-sill step, a duck under a roof edge, a leg swing over a
  bike, a "pulled out" driver motion; each is a procedural blend in options A/B, a clip in option C.
- Models: 12 owner models have no door leaves; the cars' and lorries' interiors have no seats (hidden by opaque
  glass); the owner's bikes have welded handlebars (they cannot turn, the palms stay still); truck_a/b are about
  0.75 scale.

## What was fixed (built 7-8 Dec 2026, uncommitted)
Seating data (7 Dec, section 3's "done" rows):
- `seat_drop_m` per manifest, measured against the drawn roof liner; `VehicleManifest.fit_headroom` takes the larger drop.
  The head no longer shows through the roof in any variant but the two lorries (model scale, not done).
- auto_chennai's driver moved onto its own bench (hip [0, 0.81, -0.12]); auto_rickshaw lean 0.55 and a 4.5 cm drop.
- Grip points measured on the meshes: cruiser_bike (±0.32, 1.055, -0.205), rider upright; sport_bike hip y 0.79, grips
  (±0.27, 0.92, -0.41), feet on the pegs; a welded handlebar no longer turns the palms (`VehicleModel.measure_ride_pose`).
- `tests/scene/test_seating.gd` measures crown, palms and hips against the drawn triangles (the 6 Dec test compared the pose
  with its own data).

Getting in and out (option A on the recorded clips, G-1371, 7 Dec): full the first time each way into a spawned vehicle,
quick after; the door opens as the hand pulls it and shuts as the far leg comes in; the 12 models without door nodes play
a shorter window without the door's part.

The carjack (G-1460 and G-1461, 8 Dec, top priority from the owner):
- The player walks to the driver's door and yanks it open; his hands take the driver's near wrist and upper arm; the
  driver is dragged out on the motion-capture "pulled from seat" clip (`car_pulled_r`/`_l`) along the recorded hips path,
  thrown down behind the door, lies a moment, gets up, turns to the player and shouts (caption, Tamil "needs native
  review"); then he runs, gives up with his hands up first ("take it"), fights (the duel) or chases the car on foot.
- The player climbs in on the quick car clip through the door already open, once the driver is down, and drives off.
- Autos and two-wheelers: dragged off the bench or saddle on the same clip, out of the side the player stands.
- The door did not open on the phone build of 8 Dec 9:19: about three carjacks in four were of looks with no door node
  (bikes, autos and 11 owner car models without door leaves). A door-less closed car is now taken as the nearest look of its
  class with a door (G-1461); a new test measures the drawn door's angle.
- Bus drivers keep the timed beat; lorries have no door that moves; parked theft is the car-enter clip with no lock or
  alarm beat; the shouts are wordless recordings plus a caption.
- Evidence: frame sequences at phone size from `main.tscn`, `D:/tmp-build/carjack-shots/run1/` (contact sheets
  `sheet_<take>_<side|game>.png`), and the review page linked in the handoff.

## Open questions for the owner
1. Option A (quick by default, full the first time per vehicle) or B (always quick)?
2. Should the door stay open after getting out (GTA style) or close behind the player (today)?
3. May we cut door leaves out of the 12 owner models (Blender, about half a day each), or keep the short "no door"
   version for them?
4. Rescale truck_a and truck_b (about 1.33x) so a driver fits the cab?
5. A Mixamo getting-in clip shortlist (option C) for later?
