extends TestCase
## The characters the player can be (G-1080…G-1084), measured on the real models: only adults are
## offered (never a child or a teen), every one loads with the bones and every clip the player
## plays, walks, runs and sprints with the soles on the ground, throws the clip blows and kicks,
## blocks, crouches, limps, aims a gun with the barrel on the aim and sits a car's driver seat with
## the hands on the grips; a swap keeps the weapon in the new hand; the choice survives the save;
## the outfit colours change the cloth only; the LOOK cheat picks by number and by name.

const DT := 1.0 / 60.0
const SAVE := "user://test-character-save.json"
## Steady gaits keep the soles this close to the ground on a cast model, metres (the player's own
## test holds 1 cm on the hero; the cast's robes and sole shapes vary).
const SOLE_TOLERANCE := 0.02
## Degrees the raised pistol's barrel may stray from the aim (test_gun_hold: 9 on the hero).
const AIM_TOLERANCE := 12.0
## A driver's palms this far from the grips at most, metres (the seat's solve miss).
const SEAT_MISS_MAX := 0.06

var _mode: Tr.Mode = Tr.Mode.ENGLISH


func before_each() -> void:
	_mode = Tr.mode
	if FileAccess.file_exists(SAVE):
		DirAccess.remove_absolute(SAVE)


func _done() -> bool:
	Tr.set_mode(_mode)
	return true


func test_only_adults_are_offered_men_and_women_with_their_texts() -> bool:
	var cast := PlayerCast.load_cast()
	var m := PeopleManifest.open(PlayerCast.MANIFEST)
	check(cast.choices.size() > 1 and cast.choices[0].id == PlayerCast.HERO, "the hero comes first")
	var men := 0
	var women := 0
	for c in cast.choices:
		if c.id == PlayerCast.HERO:
			continue
		var e := m.entry(c.id)
		check(not bool(e.get("child", true)), "%s is not a child" % c.id)
		check(PlayerCast.ADULT_AGES.has(str(e.get("age", ""))), "%s is an adult by age group (%s)" % [c.id, e.get("age", "")])
		check(int(e.get("years", 0)) >= 18, "%s is 18 or over (%d)" % [c.id, int(e.get("years", 0))])
		check(c.height >= PlayerCast.PLAYER_MIN and c.height <= PlayerCast.PLAYER_MAX, "%s drawn %.2f m tall" % [c.id, c.height])
		check(ResourceLoader.exists(c.path), "%s has its model %s" % [c.id, c.path])
		if c.sex == "female":
			women += 1
		else:
			men += 1
	# Every child and teen of the manifest stays out.
	var adults := 0
	for e in m.entries:
		var id := str(e["id"])
		var young := bool(e.get("child", false)) or str(e.get("age", "")) == "child" or str(e.get("age", "")) == "teen"
		if young:
			check(cast.find(id) == null, "%s (%s, %d) is not offered" % [id, e.get("age", ""), int(e.get("years", 0))])
		else:
			adults += 1
	assert_eq(cast.choices.size(), adults + 1, "every adult of the cast and the hero are offered")
	check(men >= 20 and women >= 20, "men (%d) and women (%d)" % [men, women])
	check(cast.choices[1].sex == "male" and cast.choices[2].sex == "female", "men and women in turn from the start")
	for c in cast.choices:
		for key: String in [c.name_key, c.role_key, c.desc_key]:
			check(Tr.has_key(key), "%s has the text %s" % [c.id, key])
			check(Tr.raw(key, "ta") != "" and Tr.raw(key, "ta") != Tr.raw(key, "en"), "%s is written in Tamil" % key)
	print("    %d characters: the hero, %d men, %d women" % [cast.choices.size(), men, women])
	return true


## Steps `f` at `speed` for `steps` steps; returns Vector2(lowest, highest) sole height.
func _gait(f: HumanFigure, speed: float, steps: int) -> Vector2:
	var low := INF
	var high := -INF
	for i in steps:
		f.advance(DT, speed, true)
		if i >= 20:
			var h := f.feet_height()
			low = minf(low, h)
			high = maxf(high, h)
	return Vector2(low, high)


## True when every bone of the pose is a finite transform.
func _finite(f: HumanFigure) -> bool:
	for t in f.poses():
		if not t.origin.is_finite() or not t.basis.x.is_finite() or not t.basis.y.is_finite():
			return false
	return true


## Every character the player can be, one after another: loads, has the bones and clips, and every
## gait, blow, kick, guard, crouch, limp, aim and the driver's seat work on it.
func test_every_character_loads_and_plays_every_move() -> bool:
	var cast := PlayerCast.load_cast()
	var car := RidePoses.driver(VehicleCatalog.type(&"car"), PlayerRiderLink.HIP_HEIGHT)
	var worst_sole := 0.0
	var worst_aim := 0.0
	var worst_seat := 0.0
	var slowest := 0.0
	var total := 0.0
	for c in cast.choices:
		var f := HumanFigure.new()
		f.gentle_run = c.gentle
		root.add_child(f)
		var t0 := Time.get_ticks_msec()
		var error := await f.load_model(c.path, c.height)
		var ms := float(Time.get_ticks_msec() - t0)
		slowest = maxf(slowest, ms)
		total += ms
		if not check(error == "", "%s loads (%s)" % [c.id, error]):
			f.queue_free()
			continue
		check(f.poser != null, "%s: every body bone the poses need" % c.id)
		for side: String in ["Left", "Right"]:
			for bone: String in ["HandMiddle1", "HandIndex1", "HandPinky1"]:
				check(f.rig.find(side + bone) >= 0, "%s: has %s%s" % [c.id, side, bone])
		for n in LocomotionClips.NAMES:
			check(f.baked.clips.has(n), "%s: the %s clip" % [c.id, n])
		for n: String in ActionClips.NAMES + ActionClips.MIXAMO_NAMES:
			check(f.has_action(StringName(n)), "%s: the action clip %s" % [c.id, n])
		# One body drawn near: a cast model's Body_LOD1 only from 30 m.
		var near := 0
		for node in f.model.find_children("*", "MeshInstance3D", true, false):
			var mi := node as MeshInstance3D
			if mi.visibility_range_begin <= 0.0:
				near += 1
		check(near == 1, "%s: one body drawn near (%d)" % [c.id, near])
		# Gaits: idle, walk, jog and sprint (a saree jogs), soles on the ground.
		var sole := 0.0
		var gaits := ""
		for speed: float in [0.0, 1.4, 3.6, 6.2]:
			var r := _gait(f, speed, 70)
			sole = maxf(sole, maxf(-r.x, r.y))
			gaits += " %.1f m/s %.3f..%.3f" % [speed, r.x, r.y]
		worst_sole = maxf(worst_sole, sole)
		check(sole < SOLE_TOLERANCE, "%s: soles within %.3f m of the ground in every gait:%s" % [c.id, sole, gaits])
		# Blows, kicks, the guard and a hit: the clips draw them and the pose stays whole.
		_gait(f, 0.0, 10)
		f.play_strike(&"jab", 0)
		check(f.action == &"jab", "%s: the jab plays its clip (%s)" % [c.id, f.action])
		_gait(f, 0.0, 30)
		f.play_strike(&"mix_cross", 1)
		_gait(f, 0.0, 40)
		f.play_kick(&"front_kick", 0)
		check(f.is_kicking(), "%s: kicks" % c.id)
		_gait(f, 0.0, 45)
		f.set_blocking(true)
		_gait(f, 0.0, 20)
		check(f.action == &"guard", "%s: holds the guard clip (%s)" % [c.id, f.action])
		f.set_blocking(false)
		f.play_flinch(f.global_position + Vector3(0.0, 1.0, -1.0), 1.0)
		_gait(f, 0.0, 30)
		check(_finite(f), "%s: the pose stays whole through the fight moves" % c.id)
		# Crouch, the injured limp and walking backwards facing a target.
		f.crouch_target = 1.0
		_gait(f, 0.8, 40)
		f.crouch_target = 0.0
		f.injury = 0.9
		_gait(f, 1.4, 50)
		f.injury = 0.0
		f.strafe_target = 1.0
		f.travel_angle = PI
		_gait(f, 1.2, 40)
		f.strafe_target = 0.0
		f.travel_angle = 0.0
		_gait(f, 0.0, 40)
		check(_finite(f), "%s: crouch, limp and backwards" % c.id)
		# The pistol: in the right hand, raised along the aim.
		WeaponModels.attach(f, &"pistol")
		var aim := Vector3(0.2, 0.05, -1.0).normalized()
		for i in 40:
			f.aim_gun(aim, 0.2)
			f.advance(DT, 0.0, true)
		var off := rad_to_deg(WeaponModels.barrel(f).angle_to(aim))
		worst_aim = maxf(worst_aim, off)
		check(off < AIM_TOLERANCE, "%s: the barrel %.1f degrees off the aim" % [c.id, off])
		var grip := WeaponModels.grip_global(f).origin.distance_to(f.to_global(f.poser.palm(1)))
		check(grip < 0.05, "%s: the grip in the right palm (%.3f m)" % [c.id, grip])
		var reach := f.aim_pose().last_miss
		check(reach < 0.05, "%s: the hands reach the gun (%.3f m)" % [c.id, reach])
		WeaponModels.detach(f)
		# The driver's seat of a car: palms on the wheel, feet on the pedals.
		f.set_seat(car)
		_gait(f, 0.0, 6)
		var hands := 0.0
		var feet := 0.0
		for side in 2:
			hands = maxf(hands, f.poser.palm(side).distance_to(car.palm_target(side)))
			feet = maxf(feet, f.poser.at(PoseRig.FOOT[side]).distance_to(car.ankle_target(side)))
		worst_seat = maxf(worst_seat, car.last_miss)
		check(hands < SEAT_MISS_MAX, "%s: seated, the palms %.3f m from the wheel" % [c.id, hands])
		check(feet < SEAT_MISS_MAX, "%s: seated, the ankles %.3f m from the pedals" % [c.id, feet])
		var slid := car.slide
		if c.height >= 1.65:
			check(slid == 0.0, "%s: %.2f m tall sits where the seat is (slid %.3f m)" % [c.id, c.height, slid])
		f.set_seat(null)
		print("    %-22s %4.2f m %5.0f ms  soles %.3f m  grip %.3f m  wheel %.3f m  pedals %.3f m  seat slid %.3f m" % [c.id, c.height, ms, sole, grip, hands, feet, slid])
		f.queue_free()
		await wait_frames(1)
	print("    %d characters: load %.0f ms average, %.0f ms slowest; soles <= %.3f m, barrel <= %.1f deg off the aim, seat miss <= %.3f m" % [cast.choices.size(), total / cast.choices.size(), slowest, worst_sole, worst_aim, worst_seat])
	return true


func _rig() -> PlayerRig:
	var rig := PlayerRig.new()
	rig.reads_devices = false
	root.add_child(rig)
	return rig


## Skeletons drawn under the figure (after the old model is freed): one.
func _models(f: HumanFigure) -> int:
	var n := 0
	for child in f.get_children():
		if not child.is_queued_for_deletion() and not (child as Node).find_children("*", "Skeleton3D", true, false).is_empty():
			n += 1
	return n


func test_a_swap_keeps_the_weapon_in_the_new_hand_and_the_aim() -> bool:
	var rig := _rig()
	check(await rig.load_figure() == "", "the hero loads")
	var f := rig.body.figure
	WeaponModels.attach(f, &"pistol")
	await wait_physics_frames(5)
	var cast := PlayerCast.load_cast()
	for id: String in ["homemaker", "police-inspector", PlayerCast.HERO]:
		var c := cast.find(id)
		var error := await CharacterWiring.swap(rig, c, 2)
		check(error == "", "%s: swapped (%s)" % [id, error])
		check(f.held_id == &"pistol" and f.held_node != null and is_instance_valid(f.held_node), "%s: the pistol is still held" % id)
		check(f.model.is_ancestor_of(f.held_node), "%s: in the new model's hand" % id)
		var att := f.held_node as BoneAttachment3D
		check(att != null and BoneNames.plain(att.bone_name) == "RightHand", "%s: on the right hand bone" % id)
		check(PlayerCast.tint_of(f.model) != 0.0, "%s: the outfit colour went on" % id)
		check(f.gentle_run == c.gentle, "%s: the saree's jog follows the model (%s)" % [id, f.gentle_run])
		await wait_frames(2)
		check(_models(f) == 1, "%s: one model under the figure (%d): the old one is freed" % [id, _models(f)])
		var aim := Vector3(-0.3, 0.1, -1.0).normalized()
		for i in 40:
			f.aim_gun(aim, 0.2)
			await wait_physics_frames(1)
		var off := rad_to_deg(WeaponModels.barrel(f).angle_to(aim))
		check(off < AIM_TOLERANCE, "%s: aims after the swap (%.1f degrees off)" % [id, off])
		var m := WeaponModels.muzzle(f)
		check(m.is_finite() and m.distance_to(f.to_global(f.poser.palm(1))) < 0.4, "%s: the muzzle at the hand (%s)" % [id, m])
	rig.queue_free()
	return true


func test_a_swap_is_refused_in_a_vehicle_and_allowed_on_foot() -> bool:
	var rig := _rig()
	check(await rig.load_figure() == "", "the hero loads")
	assert_eq(CharacterWiring.lock_reason(rig), "", "on foot: free to change")
	var ride := Node3D.new()
	root.add_child(ride)
	rig.body.enter_vehicle(ride, ride)
	assert_eq(CharacterWiring.lock_reason(rig), "char.lock.vehicle", "in a vehicle: refused")
	rig.body.exit_vehicle(Vector3.ZERO, 0.0)
	assert_eq(CharacterWiring.lock_reason(rig), "", "back on foot")
	rig.body.figure.play_strike(&"jab", 0)
	assert_eq(CharacterWiring.lock_reason(rig), "char.lock.busy", "mid-blow: refused")
	ride.queue_free()
	rig.queue_free()
	return true


func test_the_choice_survives_the_save_and_loads_on_spawn() -> bool:
	assert_eq(CharacterWiring.read_choice(SAVE), {"id": PlayerCast.HERO, "tint": 0}, "no save: the hero")
	check(CharacterWiring.write_choice(SAVE, "tea-vendor", 3) == OK, "written")
	assert_eq(CharacterWiring.read_choice(SAVE), {"id": "tea-vendor", "tint": 3}, "read back")
	# The mission session's store, read before the choice and written after, keeps the section.
	var session := SaveStore.new(SAVE).read()
	check(CharacterWiring.write_choice(SAVE, "nurse", 1) == OK, "chosen again")
	session.save_progress({"completed": ["s1"], "money": 120})
	check(session.write() == OK, "progress written")
	assert_eq(CharacterWiring.read_choice(SAVE), {"id": "nurse", "tint": 1}, "the progress write kept the character")
	check(not SaveStore.PROGRESS_KEYS.has(CharacterWiring.SECTION), "NEW GAME (progress keys) keeps the character")
	# A child, an unknown id or a colour out of range never comes back from a save.
	for bad: Dictionary in [{"cast": "school-girl", "tint": 1}, {"cast": "teen-boy", "tint": 1}, {"cast": "nobody", "tint": 2}]:
		var s := SaveStore.new(SAVE).read()
		s.set_section(CharacterWiring.SECTION, bad)
		s.write()
		assert_eq(str(CharacterWiring.read_choice(SAVE)["id"]), PlayerCast.HERO, "%s: the hero instead" % bad["cast"])
	CharacterWiring.write_choice(SAVE, "nurse", 99)
	assert_eq(int(CharacterWiring.read_choice(SAVE)["tint"]), 0, "an unknown colour is the original")
	# On spawn: the saved character and colour are what the player is drawn as.
	CharacterWiring.write_choice(SAVE, "tea-vendor", 1)
	var rig := _rig()
	check(await CharacterWiring.load_player(rig, SAVE) == "", "the saved character loads")
	assert_eq(rig.body.figure.model.scene_file_path, PlayerCast.load_cast().find("tea-vendor").path, "drawn as the tea vendor")
	assert_near(PlayerCast.tint_of(rig.body.figure.model), PlayerCast.TINTS[1].x, 0.001, "in the saved colours")
	rig.queue_free()
	return true


func test_the_colours_change_the_cloth_and_come_back() -> bool:
	var c := PlayerCast.load_cast().find("tea-vendor")
	var scene := load(c.path) as PackedScene
	var model := CharacterWiring.preview_instance(scene, c.height)
	root.add_child(model)
	var outfit := 0
	var skin := 0
	for node in model.find_children("*", "MeshInstance3D", true, false):
		var mi := node as MeshInstance3D
		for s in mi.mesh.get_surface_count():
			if PlayerCast.is_outfit(mi.get_active_material(s)):
				outfit += 1
			else:
				skin += 1
	check(outfit >= 1 and skin >= 1, "the model has outfit (%d) and skin (%d) surfaces" % [outfit, skin])
	assert_eq(PlayerCast.apply_tint(model, 2), outfit, "colour set 2 changes every outfit surface")
	for node in model.find_children("*", "MeshInstance3D", true, false):
		var mi := node as MeshInstance3D
		for s in mi.mesh.get_surface_count():
			var m := mi.get_active_material(s)
			if m is ShaderMaterial:
				check((m as ShaderMaterial).get_shader_parameter(&"albedo_tex") != null, "the tint keeps the outfit's texture")
			else:
				check(not PlayerCast.is_outfit(m), "the skin keeps its own material")
	assert_eq(PlayerCast.apply_tint(model, 0), outfit, "the original colours")
	assert_eq(PlayerCast.tint_of(model), 0.0, "back as built")
	# The preview: soles at the origin, the drawn height, its own idle playing.
	var box := AABB()
	var first := true
	for node in model.find_children("*", "MeshInstance3D", true, false):
		var mi := node as MeshInstance3D
		var b := mi.global_transform * mi.get_aabb()
		box = b if first else box.merge(b)
		first = false
	assert_near(box.position.y, 0.0, 0.02, "the preview stands on the origin")
	assert_near(box.size.y, c.height, 0.03, "the preview is drawn at the player's height")
	var ap := model.find_children("*", "AnimationPlayer", true, false)[0] as AnimationPlayer
	assert_eq(str(ap.current_animation), "idle", "the preview plays the idle")
	model.queue_free()
	return true


func test_look_picks_by_number_and_by_name() -> bool:
	var table := CheatTable.load_file()
	var e := table.find("LOOK")
	check(e != null and e.id == "character" and not e.args.has("rest"), "LOOK alone")
	for typed: Array in [["look 7", "7"], ["LOOKMURUGAN", "MURUGAN"]]:
		var t := table.find(str(typed[0]))
		check(t != null and t.id == "character" and str(t.args.get("rest", "")) == str(typed[1]), "%s takes %s" % typed)
	for dialled: Array in [["56657", "7"], ["155501977", "7"], ["5550197", ""], ["56656878426", "6878426"]]:
		var d := table.find_dialed(str(dialled[0]))
		check(d != null and d.id == "character" and str(d.args.get("rest", "")) == str(dialled[1]), "dialling %s reaches LOOK with %s" % dialled)
	check(table.find("HEALTH").id == "health" and table.find_dialed("432584").id == "health", "other cheats are unchanged")
	check(table.find("LOOK").args.get("rest") == null, "the table's own entry is not changed by a suffix")
	var cast := PlayerCast.load_cast()
	assert_eq(CharacterWiring.cheat_pick(cast, "", PlayerCast.HERO).id, cast.choices[1].id, "LOOK: the next character")
	assert_eq(CharacterWiring.cheat_pick(cast, "", cast.choices[cast.choices.size() - 1].id).id, PlayerCast.HERO, "after the last, the hero")
	assert_eq(CharacterWiring.cheat_pick(cast, "7", "").id, cast.choices[6].id, "LOOK7: the seventh card")
	assert_eq(CharacterWiring.cheat_pick(cast, "1", "").id, PlayerCast.HERO, "LOOK1: the hero")
	assert_eq(CharacterWiring.cheat_pick(cast, "MURUGAN", "").id, "auto-driver", "LOOKMURUGAN by name")
	assert_eq(CharacterWiring.cheat_pick(cast, "6878426", "").id, "auto-driver", "the same name dialled on the keypad")
	check(CharacterWiring.cheat_pick(cast, "99", "") == null, "no 99th character")
	check(CharacterWiring.cheat_pick(cast, "XYZQ", "") == null, "no such name")
	check(table.problems(Tr.has_key).is_empty(), "the cheat table is sound: %s" % str(table.problems(Tr.has_key)))
	return _done()
