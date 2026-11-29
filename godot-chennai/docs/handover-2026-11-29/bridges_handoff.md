# Bridges/flyovers driving bug (godot-complex), 29 Nov 2026
Owner: driving car/bus on bridges/flyovers does not work. No commit/push.
## Status
- started: reading code (deck_meshes.gd, clearway.gd, road heights)
- Prior diagnosis (docs/handoff.md ~l.2088, 28 Nov): Anna Arch ramp foot, car stops: 3 overlapping raised pieces each get a solid deck top at slightly different heights (DeckMeshes._deck_top) -> car hits the edge of a higher sheet. Not fixed then.
- Own hypothesis to verify (bus): RaycastVehicle locks pitch (axis_lock_angular_x/z). Bus box bottom 0.15 m above ground, half length 5 m -> on a 1:20 ramp its front corner is 0.25 m under the surface (box hits ramp); rear (driven) wheels at +2.8 m: ray reaches rest only, at 1:20 the rear surface is 0.14 m lower than centre vs 0.09 m sag -> driven wheels lose contact. Car: clearance 0.30 m, 1.95 m half length -> OK to ~1:7.
- Tools written (uncommitted): tests/support/deck_path.gd (path over a deck; preload, no class_name), tests/tools/bridge_drive_probe.gd (--mode=list|stream|game). Run with fragments/bridges/run.sh (holds slot locks). list: 276 decks >5 m in the region (list.log).
## Findings (stream probe, 09:00)
- BUS: stalls on every ramp tried (Anna Flyover, Anna Arch, Kathipara): 2 wheels in contact on ramps (rear, driven, hang: pitch locked + ray reaches rest length only). CONFIRMED root cause 1.
- CAR Anna Flyover north ramp: stops dead (19.5 -> 2.6 m/s) at (4289,3964): chassis front face hits the sheet of Mayor Sundar Rao Street 275843630 (tertiary 10 m, two-way) which the height rule raised to 3.39 m at the ramp/deck node (4289.9,3957.25); its deck-top collider is lateral-constant, crosses the ramp where the ramp is 3.04-3.2 -> 0.2-0.35 m step > car clearance 0.30. Same mechanism as the 28 Nov Anna Arch diagnosis. CONFIRMED root cause 2 (overlapping deck-top sheets of roads meeting at a node).
- CAR Anna Arch via Nelson Manickam Rd ramp 13334055880 (4.1 m wide, original OSM width): front-left corner hits the end of the ramp's retaining wall at a sharp bend (1147,1187). Partly the probe driver (1.2-1.6 m off on a 4.1 m ramp).
- Kathipara car OK.
- Probe artefact fixed: loading hold (freeze) showed a fake 19.5->0.1 drop.
- Tools: plot.py (top view of collider faces dumped with --dump=folder) in this folder.
## Fixes applied (uncommitted, 09:40)
- G-740 src/physics/raycast_vehicle.gd: chassis pitched to the slope under its wheels each step (_follow_slope: front/rear axle contact heights, else contact normals; PITCH_RATE 0.9 rad/s, MAX 0.3, deadband 0.002 so flat ground = untouched transform = handling parity). teleport resets pitch. pitch() accessor.
- G-741 src/game_engine/city/deck_meshes.gd: DeckMeshes.edge_height/cross_heights: where a raised carriageway point lies on another drivable carriageway (raised or ground, |dh|<0.6) whose centre line is nearer, it takes that road's height (overlaps split at the bisector); deck tops split into <=2.5 m strips only there; no solid wall where the edge meets another carriageway; road ends have no disc. Same heights for the visual ribbon (ground_meshes.gd ribbon(..., edges_of), chunk_builder sets ground.layout).
- Probe driver: slower (8 m/s), 7 m look-ahead on lanes < 6 m (4.1 m ramp at Anna Arch with walls).
## Results after (stream probe): Anna Flyover car+bus cross (were: car stopped at 4289,3964; bus stalled on ramp); Anna Arch 140/143/147 car+bus cross; Kathipara car+bus cross the bridge (bus later hits a building wall Walls1 at -1500,8622 on the ground 117 m past the landing: not a bridge issue, noted).
## Before/after sweep (stream probe, 22 decks: 21 flyovers incl. two-way both dirs = 50 runs; logs sweep1_base.log, sweep1.log + stream12/13)
- BEFORE (--baseline: no pitch, no edge rule): car 15/25 cross, bus 4/25 cross (19/50).
- AFTER: 38/50 (car 21/25, bus 17/25). Remaining failures: Koyambedu (lower road 1.3-1.6 m under an upper deck's pier cap / overlapping at >0.6 m: data heights), Vadapalani (a building's wall Walls2 standing across the deck at 6.5 m, (197-213,3890): clearway leaves it), Morasali Maran (ground road overlaps ramp at 1.4-1.7 m), Basin Bridge car (a ramp retaining wall in the lane at (6593,-2259)), Royapettah (several overlapping pieces 2.8/4.1/4.6/6.0), Kathipara bus (building wall on the ground road 117 m after the landing).
- Added midpoint check to the no-wall-where-meets rule (Basin Bridge); rerun pending.
- Traffic views (src/vehicles/traffic/traffic_vehicle_view.gd set_pose): pitched along the road from the climb since the last pose (same rate/limits), 0 after a jump. Visual + kinematic box only.
- Test written: tests/scene/test_bridges_driving.gd (car+bus over Anna Flyover north ramp chain and Anna Arch ramp foot; asserts cross ground->ground, on surface <0.5 m, no >4 m/s single-step drop, deck speed >6, wheels on ramps, bus pitch >0.03 on ramps and <0.01 on flat deck). Baseline switches for measurement: RaycastVehicle.follow_ground, DeckMeshes.meet_others (static, default true; probe --baseline).
- Perf (probe --mode=build, 27 chunks round Kathipara/Anna/Anna Arch, warm, desktop worker): before 3258 ms total, worst chunk 172 ms; after (with per-span cache shared by ground+decks, search 16 m) 3747 ms (+15%), worst 269 ms; collider tris 72,450 -> 77,832 (+7.4%), ground tris 85,390 -> 91,156 (+6.7%). First uncached version was 2x / worst 828 ms.
## Real game (main.tscn, probe --mode=game, player boards via Driving), run 1 (game1.log)
- Bus over Anna Arch (143) incl. the 28 Nov ramp foot: crossed, 0 crashes.
- Car runs were ended by the probe's driver ramming traffic buses (Anna Flyover approach on the ground; a bus on the Anna Arch deck): the driver does not avoid traffic. Probe then freed a vehicle still in use -> set_door on freed + exit 139 (probe bug, fixed: vehicle left in place unless the rider is on foot).
- Run 2 (game2.log): traffic measured first, then city traffic disabled for the drives.
- Tests so far: test_bridges_driving 3/4 then bus pitch threshold fixed (deck-level window + 1:50, see test comment); test_decks_driving 3/3, test_vehicle_handling 7/7 (parity), test_infra 8/8.
- Real game run 2 (game2.log, fixes on): Anna Flyover car OK, bus OK; Anna Arch (ramp foot) car OK, bus OK (0 crashes, worst gap <=0.15 m). AI traffic on decks: Anna Flyover 6 vehicles seen, all moved >10 m in 20 s, surface gap median 0.06 m (worst 1.43 m, one sample); Anna Arch 3/3 moved, median 0.06, worst 0.24.
- Running real-game baseline (--baseline) for the same decks: game_base.log.
- REAL GAME BASELINE (game_base.log, --baseline = old code paths): 0/4. Car Anna Flyover: crash at (4283,4016) on the service-road sheet (0.63 m) across the ramp, then stopped at (4289,3964) by Mayor Sundar Rao St's sheet; bus stalled on the ramp (2 wheels); car Anna Arch: stopped at the ramp foot (916,1111) exactly as the owner's 28 Nov report; bus stalled on the ramp at 5.5 m (2 wheels). AFTER (game2.log): 4/4.
- Screenshots (scratch, not committed): D:/tmp-build/fragments/bridges/shots/anna_ramp.png (Anna Salai north ramp into the Anna Flyover deck: continuous surface, parapets, no step; two sets of lane marks overlap where the ramp meets the deck, pre-existing), anna_arch_foot2.png (Anna Arch ramp foot at (916,1111): no wall in the lanes; a crease and crossing lane marks where the strips follow the other roads). anna_arch_foot.png is a mis-aimed shot (wrong heading).
- Final test batch running (t_c_*.log): bridges, city_meshes, ground, road_detail, road_works, clear_ways, driving, game_vehicles.
## Final test batch (t_c_*.log, filtered runs; full ./run_tests.sh NOT run)
- test_bridges_driving 4/4 (42 assertions), test_decks_driving 3/3, test_vehicle_handling 7/7 (parity unchanged), test_infra 8/8, test_city_meshes 7/7, test_ground 4/4, test_road_detail 14/14, test_road_works 13/13, test_clear_ways 3/3, test_driving 16/16.
- test_game_vehicles 3/4: test_parked_car_board_drive_get_out_and_crash_ejection fails "parked 49.2 m from the start" = the known pre-existing failure (docs/handoff.md l.1948, 2083). The run segfaulted at shutdown after the results (exit 139); not checked whether that happens without these changes.
- sync_from_threejs --check: 2 files differ (assets/people/legacy/people.json, assets/fonts/OFL.txt): other tracks, untouched here.
## Open / weak
- Overlaps of >0.6 m between carriageways (data heights, G-151) still block: Koyambedu (lower road under an upper deck's pier cap at ~1.5 m), Morasali Maran (ground road under a ramp at 1.4-1.7 m), Royapettah (pieces at 2.8/4.1/4.6/6.0), Basin Bridge car (a ramp's retaining wall in the lane at (6593,-2259), mid-point check did not catch it). Needs infra.py height rule work (OSM extract) or wall rules; not done.
- Vadapalani: a building's wall (Walls2) stands across the flyover deck at 6.5 m (197-213, 3890) — clearway does not cut it; not investigated.
- Kathipara bus: hits a building wall on the ground road 117 m past the landing (-1500,8622) — not a bridge.
- Narrow ramps (Nelson Manickam Rd, 4.1 m OSM width, 1 m walls): passable only slowly (probe drives 8 m/s there).
- Chunk build +15% total, worst chunk +97 ms (desktop worker); not measured on a phone.
- Traffic view pitch only visual/kinematic; probe saw 23 of 84 slope samples pitched (rate-limited, sampled every 0.5 s).
- Docs not updated (shared files): decision text in decision.md (G-740, G-741).
