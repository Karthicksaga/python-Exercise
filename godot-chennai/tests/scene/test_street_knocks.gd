extends YardTest
## Street furniture a vehicle knocks over (G-991, the owner's playtest of 4 Dec 2026: "when I hit
## street lights I cannot cross them, it is not hit"). In the yard: a lamp pole hit hard gives
## way (its box off, the car carries on slower and dented, the lamp goes out, a loose pole topples
## from its base, sparks fly); hit softly it stands like a wall; a crate is knocked aside and costs
## the car almost nothing. All in game time.

const POLE_Z := -60.0
const RUN_IN := 6.0
const CELL := Vector2i(3, -2)

var street: BreakableBody
var knocks: StreetKnocks
var build: ChunkBuilder.Build
var lamps: Array[Vector3i] = []
## The vehicle's speed over the ground the moment it hit (km/h).
var hit_kmh: float = 0.0


## One item of `kind` standing in the middle of the road at `POLE_Z`, with the app's knock node.
func _street_with(kind: StringName) -> void:
	street = BreakableBody.new()
	street.name = "Street"
	street.set_meta(&"cell", CELL)
	build = ChunkBuilder.Build.new()
	build.cell = CELL
	var half := Vector3(StreetFurniture.POLE_HALF + 0.02, StreetFurniture.POLE_HEIGHT / 2.0, StreetFurniture.POLE_HALF + 0.02)
	if kind == &"crates":
		var size: Vector3 = StreetProps.SIZE[kind]
		half = Vector3(size.x, size.z / 2.0, size.y)
	Knockables.add(street, build.knocks, kind, null, Vector3(0, 0, POLE_Z), half, 0.0, 0, 0, 0, 1)
	build.street = street
	yard.add_child(street)
	knocks = StreetKnocks.make(yard.driving, null, yard.wiring.effects)
	knocks.builds = func(cell: Vector2i) -> ChunkBuilder.Build: return build if cell == CELL else null
	knocks.lamp_out = func(cell: Vector2i, first: int, count: int) -> void: lamps.append(Vector3i(cell.x, cell.y, first * 100 + count))
	knocks.play_sound = func(_strength: float) -> void: pass
	hit_kmh = 0.0
	yard.driving.knocked.connect(func(_v: Vehicle, _s: BreakableBody, _i: int, velocity: Vector3, _at: Vector3) -> void: hit_kmh = velocity.length() * 3.6)
	yard.add_child(knocks)
	lamps.clear()
	await wait_physics_frames(2)


## Drives `variant` at `kmh` at the item (coasting), until it is knocked or the car stops or 4 s.
func _drive_at(variant: StringName, kmh: float) -> Vehicle:
	var half := VehicleCatalog.variant(variant).type.spec.half_extents.z
	var v := await spawn(variant, Vector3(0, 0, POLE_Z + RUN_IN + half))
	await board(v)
	v.set_speed(kmh / 3.6)
	await wait_until(func() -> bool: return street.is_down(0) or (v.global_position.z < POLE_Z + half + 1.0 and v.linear_velocity.length() < 0.3), 60 * 4)
	return v


func test_a_lamp_pole_hit_hard_falls_and_the_car_carries_on_dented() -> bool:
	await _street_with(&"pole")
	var car := await _drive_at(&"hatchback", 45.0)
	if not assert_true(street.is_down(0), "the pole gave way at 45 km/h"):
		return true
	assert_true(street.boxes[0].disabled, "its box is off")
	assert_eq(int(knocks.stats["knocked"]), 1, "knocked once")
	var speed_after := car.linear_velocity.length() * 3.6
	var keep := car.mass / (car.mass + float(Knockables.KINDS[&"pole"]["mass"]))
	print("    pole hit at %.0f km/h, %.0f km/h after (keeps %.0f%% by mass), health %.0f" % [hit_kmh, speed_after, keep * 100.0, car.body.health])
	assert_near(speed_after, hit_kmh * keep, 3.0, "the car carries on with the momentum it shares with the pole (%.0f of %.0f km/h)" % [speed_after, hit_kmh])
	assert_true(car.body.health < VehicleHealth.MAX, "and is dented (health %.0f)" % car.body.health)
	assert_true(car.body.stage() < VehicleHealth.Stage.BURNING, "a pole alone does not set it alight")
	assert_eq(lamps.size(), 1, "the lamp goes out")
	assert_eq(lamps[0], Vector3i(CELL.x, CELL.y, 1), "that pole's one head")
	var fx := yard.wiring.effects
	await wait_frames(2)  # the pools count what is alive when they draw
	assert_true(fx.alive(CrashEffects.Pool.SPARK) > 0, "sparks fly")
	assert_eq(knocks.pieces(), 1, "one loose pole")
	await wait_game_seconds(1.5)
	assert_true(car.global_position.z < POLE_Z - 2.0, "the car went past where the pole stood (z %.1f)" % car.global_position.z)
	await wait_game_seconds(2.0)
	var piece := knocks.get_child(0) as RigidBody3D
	if assert_true(piece != null, "the loose pole is there"):
		var up := piece.global_transform.basis.y
		assert_true(up.y < 0.5, "it fell over (its up is %.2f upright)" % up.y)
		assert_true(piece.global_position.y > -0.5, "on the ground, not through it (y %.2f)" % piece.global_position.y)
	await wait_game_seconds(StreetKnocks.PIECE_LIFE)
	assert_eq(knocks.pieces(), 0, "and is cleared away")
	return true


func test_a_lamp_pole_hit_softly_stands_like_a_wall() -> bool:
	await _street_with(&"pole")
	var car := await _drive_at(&"hatchback", 14.0)
	assert_false(street.is_down(0), "a 14 km/h bump does not bring it down")
	assert_eq(int(knocks.stats["knocked"]), 0, "nothing knocked")
	await wait_game_seconds(1.0)
	var half := car.type.spec.half_extents.z
	assert_true(car.global_position.z > POLE_Z, "the car stopped at it (nose %.1f m before)" % (car.global_position.z - half - POLE_Z))
	assert_eq(lamps.size(), 0, "the lamp stays on")
	return true


func test_a_crate_is_knocked_aside_and_costs_almost_nothing() -> bool:
	await _street_with(&"crates")
	var car := await _drive_at(&"hatchback", 20.0)
	if not assert_true(street.is_down(0), "the crates are knocked over"):
		return true
	var speed_after := car.linear_velocity.length() * 3.6
	assert_true(speed_after > hit_kmh * 0.9, "the car hardly slows (%.0f of %.0f km/h)" % [speed_after, hit_kmh])
	assert_eq(car.body.health, VehicleHealth.MAX, "and is not dented by a crate")
	assert_eq(lamps.size(), 0, "no lamp")
	await wait_game_seconds(0.5)
	var piece := knocks.get_child(0) as RigidBody3D
	if assert_true(piece != null, "the crates fly"):
		assert_true(piece.global_position.z < POLE_Z - 0.5, "ahead of the car (z %.1f)" % piece.global_position.z)
	return true


func test_items_knocked_before_stay_down_when_their_chunk_is_shown_again() -> bool:
	await _street_with(&"pole")
	knocks.down[CELL] = PackedInt32Array([0])
	knocks._on_chunk_shown(CELL)
	assert_true(street.is_down(0), "down again")
	assert_true(street.boxes[0].disabled, "box off")
	assert_eq(lamps.size(), 1, "and its lamp out")
	assert_eq(int(knocks.stats["knocked"]), 0, "silently: no sound, no sparks, no piece")
	assert_eq(knocks.pieces(), 0, "no piece")
	return true
