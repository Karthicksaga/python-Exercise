class_name CharacterChecks
extends RefCounted
## Every person through every action, measured on their own mesh (the owner, 11 Dec 2026: "test every
## action on each character"): the rows of `tests/tools/character_matrix.gd`, and of the suite's
## `test_character_matrix.gd`.

const DT := 1.0 / 60.0
## Hands and forearms may be this deep in the body or the clothes: going about, and in a move that
## holds something to the body or fights.
const DEEP := 0.015
const DEEP_BUSY := 0.04
## The soles off the ground, either way, while standing on it.
const SOLES := 0.02
## The planted foot's speed against the body's, as a share of it (`test_movement`).
const SLIDE := 0.15
## A move must turn some limb at least this far from standing still, degrees.
const DIFFERS := 6.0
## Share of the rays round a limb that meet no surface.
const HOLES := 0.02
## How the body is carried standing and walking (the owner, 11 Dec 2026: "hands properly down"). The
## recordings (raw Mixamo: Standing Idle, Standard Walk, Male Standard Walk, Female Walk, mean over the
## clip): the line from the shoulder to the wrist stands 6-11 degrees out from straight down standing,
## 6-12 walking (a woman's 12-16); the palm is turned to the body (its normal 0.8-1.0 sideways); the hand bends
## 20-26 degrees from the forearm standing, 5-15 walking; the hips-to-neck line leans back up to 3 degrees
## standing, 2-8 walking (which the owner saw as leaning back: the bake stands it up).
const HANG_LEAST := 3.0
const HANG_MOST: Dictionary[StringName, float] = {&"idle": 12.0, &"walk": 12.0}
const HANG_MOST_WOMAN: Dictionary[StringName, float] = {&"idle": 12.0, &"walk": 16.0}
const PALM_LEAST := 0.6
const WRIST_MOST := 27.0
const LEAN_BACK := 3.2
const LEAN_FORWARD := 6.0
## A shin or foot in the other, and a shin out through a skirt.
const LEG_IN_LEG := 0.01
const LEG_OUT := 0.015

const SPEEDS: Dictionary[StringName, float] = {&"walk": 1.4, &"run": 4.0, &"sprint": PlayerController.RUN_SPEED}
const GAITS: Array[StringName] = [&"idle", &"walk", &"run", &"sprint", &"turn", &"start_stop"]
const BLOWS: Dictionary[StringName, int] = {&"jab": 0, &"cross": 1, &"hook": 1, &"uppercut": 0}
const KICKS: Array[StringName] = [&"front_kick", &"low_kick"]
const CAR: Array[StringName] = [&"car_enter_r", &"car_enter_l", &"car_exit_r", &"car_exit_l", &"car_pulled_r", &"car_pulled_l",
	&"player_pull_l", &"player_pull_r", &"player_pull_bus_l", &"player_pull_bus_r", &"player_pull_bike_l", &"player_pull_bike_r"]
## The theft pull with both bodies (`PullPairCheck`): this person pulled out by the hero.
const PULLS: Array[String] = ["driver_pulled_l", "driver_pulled_r", "driver_pulled_bus_l", "driver_pulled_bus_r", "bike_pulled_l", "bike_pulled_r"]
const OTHERS: Array[StringName] = [&"jump", &"sit", &"phone", &"pick_up", &"carry", &"block", &"dodge", &"hit_front", &"hit_behind", &"fall", &"get_up", &"gun"]


static func actions() -> Array[StringName]:
	var out: Array[StringName] = []
	out.append_array(GAITS)
	out.append_array(OTHERS)
	out.append_array(BLOWS.keys())
	out.append_array(KICKS)
	out.append_array(CAR)
	return out


var figure: HumanFigure
var probe: BodyProbe
## Whose recordings are a woman's (wider arms).
var woman: bool = false
var _still: Array[Vector3] = []


func _init(f: HumanFigure) -> void:
	figure = f
	figure.idle_variants_enabled = false
	probe = BodyProbe.make(f, f.poser)


## The faults of `action` ("" none), and the numbers measured.
## `quick`: fewer moments looked at (the suite's everyone).
func run(action: StringName, quick: bool = false) -> Dictionary:
	_rest()
	if _still.is_empty():
		_still = _limbs()
	var m := {"hand": 0.0, "low": INF, "high": -INF, "differs": 0.0, "slide": 0.0, "whole": true, "played": true, "legs": 0.0, "cloth": 0.0}
	var carried := {}
	var measure_carriage := action == &"idle" or action == &"walk"
	var ticks := 70
	var each := 8
	var hands := true
	var soles := true
	var deep := DEEP
	var speed := 0.0
	match action:
		&"idle":
			ticks = 120
			each = 20
		&"walk", &"run", &"sprint":
			# A long skirt runs at most its own top speed (`HumanFigure.top_run_speed`, 13 Dec 2026).
			speed = minf(SPEEDS[action], figure.top_run_speed())
			_go(30 if quick else 60, speed)
			m["slide"] = _slide(speed, 100 if quick else 180)
			each = 5
		&"turn":
			ticks = 60
		&"start_stop":
			ticks = 120
			each = 6
		&"jump":
			figure.play_jump()
			soles = false
			deep = DEEP_BUSY
		&"sit":
			figure.set_seat(RidePoses.driver(VehicleCatalog.type(&"car"), PlayerRiderLink.HIP_HEIGHT))
			ticks = 10
			soles = false
			deep = DEEP_BUSY
		&"phone":
			m["played"] = figure.hold_upper(&"phone")
		&"pick_up":
			m["played"] = figure.play_action(&"pick_up")
			deep = DEEP_BUSY
		&"carry":
			figure.carry(true)
			deep = DEEP_BUSY
		&"block":
			figure.set_blocking(true)
			deep = DEEP_BUSY
		&"dodge":
			figure.play_dodge(1.0)
			ticks = 30
			each = 5
			deep = DEEP_BUSY
		&"hit_front":
			figure.play_flinch(figure.global_transform * Vector3(0, 1.2, -1.0), 1.4)
			ticks = 40
			each = 5
			deep = DEEP_BUSY
		&"hit_behind":
			figure.play_flinch(figure.global_transform * Vector3(0, 1.2, 1.0), 1.4)
			ticks = 40
			each = 5
			deep = DEEP_BUSY
		&"fall", &"get_up":
			figure.play_fall(figure.global_basis * Vector3(0, 0, 3.0))
			hands = false
			soles = false
			ticks = 110 if action == &"fall" else 240
			each = 10
		&"gun":
			WeaponModels.attach(figure, &"pistol")
			deep = DEEP_BUSY
		_:
			deep = DEEP_BUSY
			if BLOWS.has(action):
				CombatFx.strike(figure, action, BLOWS[action])
				ticks = 36
				each = 4
			elif KICKS.has(action):
				CombatFx.kick(figure, action, 1)
				ticks = 40
				each = 5
				soles = false
			else:
				m["played"] = figure.has_action(action)
				ticks = 120
				each = 20
				hands = false
				soles = false
	if quick:
		ticks = mini(ticks, 60)
		each *= 2
	for k in ticks:
		match action:
			&"turn":
				figure.rotate_y(2.0 * DT)
			&"start_stop":
				speed = 1.4 if k % 60 < 30 else 0.0
			&"fall", &"get_up":
				if k == 45:
					figure.play_landed()
				if k == 110:
					figure.play_getup()
			&"gun":
				figure.aim_gun(figure.global_basis * Vector3(0.1, 0.0, -1.0).normalized(), 0.2)
		if CAR.has(action) and m["played"]:
			figure.pose_action_at(action, (actions_length(action) - 0.05) * k / float(ticks))
		figure.advance(DT, speed, not (action == &"jump" and k > 8 and k < 45))
		if k % each == each - 1:
			_look(m, hands, soles)
			if GAITS.has(action):
				var legs := probe.legs_crossed()
				m["legs"] = maxf(float(m["legs"]), float(legs["legs"]))
				m["cloth"] = maxf(float(m["cloth"]), float(legs["cloth"]))
			if measure_carriage:
				_carriage(carried)
	if action == &"get_up":
		m["played"] = figure.knockdown_state() == &""
	var why := PackedStringArray()
	if not m["played"]:
		why.append("does not play" if action != &"get_up" else "still down")
	if not m["whole"]:
		why.append("broken pose")
	if float(m["hand"]) > deep:
		why.append("hand or arm %.1f cm in the body" % (float(m["hand"]) * 100.0))
	if soles and float(m["low"]) < -SOLES:
		why.append("soles %.1f cm under the ground" % (-float(m["low"]) * 100.0))
	if soles and float(m["high"]) > SOLES and action != &"run" and action != &"sprint":
		why.append("soles %.1f cm off the ground" % (float(m["high"]) * 100.0))
	if float(m["slide"]) > SLIDE:
		why.append("feet slide %.0f%%" % (float(m["slide"]) * 100.0))
	if float(m["legs"]) > LEG_IN_LEG:
		why.append("leg %.1f cm in the other" % (float(m["legs"]) * 100.0))
	if float(m["cloth"]) > LEG_OUT:
		why.append("leg %.1f cm out of the cloth" % (float(m["cloth"]) * 100.0))
	if measure_carriage:
		why.append_array(_carriage_faults(carried, action))
	if action != &"idle" and action != &"turn" and float(m["differs"]) < DIFFERS:
		why.append("no different from standing (%.1f deg)" % float(m["differs"]))
	_rest()
	return {"why": ", ".join(why), "measured": m}


func actions_length(action: StringName) -> float:
	return (figure.actions.clips[String(action)] as Animation).length if figure.has_action(action) else 1.0


func _look(m: Dictionary, hands: bool, soles: bool) -> void:
	if hands:
		var inside := probe.arms_inside()
		m["hand"] = maxf(float(m["hand"]), maxf(float(inside["hand"]), float(inside["arm"])))
	if soles:
		var h := figure.feet_height()
		m["low"] = minf(float(m["low"]), h)
		m["high"] = maxf(float(m["high"]), h)
	var now := _limbs()
	for i in now.size():
		m["whole"] = bool(m["whole"]) and now[i].is_finite()
		m["differs"] = maxf(float(m["differs"]), rad_to_deg(now[i].angle_to(_still[i])))


## Back to standing, whatever was going on.
func _rest() -> void:
	figure.set_seat(null)
	figure.carry(false)
	figure.hold_upper(&"")
	figure.set_blocking(false)
	figure.release_action()
	figure.cut_action()
	if figure._knock != null:
		figure._knock.reset()
	WeaponModels.detach(figure)
	figure.combat_interrupt()
	_go(50, 0.0)


func _go(ticks: int, speed: float) -> void:
	for k in ticks:
		figure.advance(DT, speed, true)


## Directions of the trunk, the limbs and the head in the person's frame.
func _limbs() -> Array[Vector3]:
	var r := figure.poser
	var out: Array[Vector3] = [(r.at(PoseRig.NECK) - r.at(PoseRig.HIPS)).normalized(), (r.at(PoseRig.HEAD) - r.at(PoseRig.NECK)).normalized()]
	for s in 2:
		for pair: Array in [[PoseRig.ARM, PoseRig.FOREARM], [PoseRig.FOREARM, PoseRig.HAND], [PoseRig.UPLEG, PoseRig.LEG], [PoseRig.LEG, PoseRig.FOOT]]:
			out.append((r.at((pair[1] as PackedInt32Array)[s]) - r.at((pair[0] as PackedInt32Array)[s])).normalized())
	return out


## How much slower or faster than the ground the planted foot goes back under the body, as a share of
## `speed`: walking the ankle over its flat foot (as `test_movement`), running the ball of the foot (a
## runner's heel hardly touches).
func _slide(speed: float, ticks: int) -> float:
	var r := figure.poser
	var feet: Array[PackedVector3Array] = [PackedVector3Array(), PackedVector3Array()]
	var toes: Array[int] = []
	for side: String in ["Left", "Right"]:
		toes.append(figure.skeleton.find_bone(figure.skeleton.get_bone_name(r.bone(PoseRig.FOOT[0])).replace("LeftFoot", side + "ToeBase")))
	var on_toes := speed > 2.0 and toes[0] >= 0 and toes[1] >= 0
	for k in ticks:
		figure.advance(DT, speed, true)
		for s in 2:
			feet[s].append(r.to_fig * figure.skeleton.get_bone_global_pose(toes[s]).origin if on_toes else r.at(PoseRig.FOOT[s]))
	var back := 0.0
	var time := 0.0
	for s in 2:
		var low := INF
		for p in feet[s]:
			low = minf(low, p.y)
		for k in range(1, feet[s].size()):
			var a := feet[s][k - 1]
			var b := feet[s][k]
			if a.y < low + 0.015 and b.y < low + 0.015 and b.y < feet[1 - s][k].y:
				back += b.z - a.z
				time += DT
	return absf(back / time - speed) / speed if time > 0.0 else 0.0


## Adds the pose now to the samples of how the arms, hands and trunk are carried (`HANG_MOST` and below).
func _carriage(samples: Dictionary) -> void:
	var r := figure.poser
	var trunk := r.at(PoseRig.NECK) - r.at(PoseRig.HIPS)
	_sample(samples, "lean", rad_to_deg(atan2(-trunk.z, trunk.y)))
	for s in 2:
		var out := -1.0 if s == 0 else 1.0
		var side := "left" if s == 0 else "right"
		var arm := r.at(PoseRig.HAND[s]) - r.at(PoseRig.ARM[s])
		_sample(samples, "hang " + side, rad_to_deg(atan2(arm.x * out, -arm.y)))
		if r.knuckle[s] < 0:
			continue
		var name := figure.skeleton.get_bone_name(r.knuckle[s])
		var fingers := r.to_fig * figure.skeleton.get_bone_global_pose(r.knuckle[s]).origin
		var index := figure.skeleton.find_bone(name.replace("Middle", "Index"))
		var pinky := figure.skeleton.find_bone(name.replace("Middle", "Pinky"))
		var hand := fingers - r.at(PoseRig.HAND[s])
		_sample(samples, "wrist " + side, rad_to_deg(hand.angle_to(r.at(PoseRig.HAND[s]) - r.at(PoseRig.FOREARM[s]))))
		if index >= 0 and pinky >= 0:
			var across := r.to_fig.basis * (figure.skeleton.get_bone_global_pose(index).origin - figure.skeleton.get_bone_global_pose(pinky).origin)
			# The back of the hand faces out.
			_sample(samples, "palm " + side, absf(across.cross(hand).normalized().x))


func _sample(samples: Dictionary, key: String, value: float) -> void:
	if not samples.has(key):
		samples[key] = []
	(samples[key] as Array).append(value)


func _carriage_faults(samples: Dictionary, action: StringName) -> PackedStringArray:
	var why := PackedStringArray()
	for key: String in samples:
		var all: Array = samples[key]
		var mean := 0.0
		for x: float in all:
			mean += x / all.size()
		if key.begins_with("hang"):
			var most := HANG_MOST_WOMAN[action] if woman else HANG_MOST[action]
			if mean < HANG_LEAST or mean > most:
				why.append("%s arm hangs %.0f deg out (%.0f-%.0f)" % [key.get_slice(" ", 1), mean, HANG_LEAST, most])
		elif key.begins_with("wrist") and mean > WRIST_MOST:
			why.append("%s wrist bent %.0f deg" % [key.get_slice(" ", 1), mean])
		elif key.begins_with("palm") and mean < PALM_LEAST:
			why.append("%s palm turned from the body (%.1f)" % [key.get_slice(" ", 1), mean])
		elif key == "lean" and (mean < -LEAN_BACK or mean > LEAN_FORWARD):
			why.append("leans %.0f deg %s" % [absf(mean), "back" if mean < 0.0 else "forward"])
	return why
