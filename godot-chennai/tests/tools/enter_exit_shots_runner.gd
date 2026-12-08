extends Node
## The work of `enter_exit_shots.gd` (scratch evidence for the 7 Dec 2026 enter/exit proposal).
## Not a test: prints numbers and writes contact sheets.

const SEQ: Array[StringName] = [&"hatchback", &"sedan", &"hatch_a", &"truck_a", &"auto", &"motorbike", &"sport_bike"]
const BIKES: Array[StringName] = [&"motorbike", &"sport_bike", &"cruiser_bike", &"auto", &"auto_chennai"]
## The default hero (1.75 m), the tallest and the shortest selectable adults (drawn 1.826 and 1.60 m).
const PEOPLE: Array[String] = ["", "it-professional-m", "arts-student"]
const FRAME_W := 366
const FRAME_H := 165
const SAMPLE_FRAMES := 9

var out := "user://enter_exit"
var only := PackedStringArray()
var yard: VehicleYard
var cam: Camera3D
var label: Label
var events: Array[String] = []
var _clock := 0


func run() -> void:
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--out="):
			out = arg.trim_prefix("--out=")
		elif arg.begins_with("--only="):
			only = arg.trim_prefix("--only=").split(",")
	DirAccess.make_dir_recursive_absolute(out)
	VehicleModel.split_headless = true
	await get_tree().process_frame
	yard = VehicleYard.new()
	get_tree().root.add_child(yard)
	await yard.load_player()
	# The car clips (G-1371) are retargeted after the figure stands: wait for them in frames.
	var fig := yard.rig.body.figure
	for i in 600:
		if fig.has_action(&"car_enter_r") or not MoveClips.available():
			break
		await get_tree().process_frame
	print("car clips: ", fig.has_action(&"car_enter_r"))
	cam = Camera3D.new()
	cam.fov = 45
	yard.add_child(cam)
	var layer := CanvasLayer.new()
	add_child(layer)
	label = Label.new()
	label.position = Vector2(10, 6)
	label.add_theme_font_size_override("font_size", 30)
	label.add_theme_color_override("font_color", Color(1, 0.85, 0.2))
	label.add_theme_color_override("font_outline_color", Color(0, 0, 0))
	label.add_theme_constant_override("outline_size", 8)
	layer.add_child(label)
	yard.driving.boarding_event.connect(_on_event)
	await _frames(5)
	if only.is_empty() or only.has("seq"):
		for id in SEQ:
			await _sequence(id, false)
		await _sequence(&"hatchback", true)
	if only.is_empty() or only.has("hands"):
		for person in PEOPLE:
			await _person(person)
			for id in BIKES:
				await _hands(id, person)
		await _person("")
	if only.is_empty() or only.has("head"):
		for person: String in ["", "it-professional-m"]:
			await _person(person)
			for id in VehicleCatalog.variant_ids():
				await _head(id, person)
			_flush_kind_sheets()
	get_tree().quit()


func _on_event(_v: Vehicle, e: StringName) -> void:
	events.append("%.2f:%s" % [_clock / 60.0, e])


func _frames(n: int) -> void:
	for i in n:
		await get_tree().physics_frame
		_clock += 1
	await get_tree().process_frame


func _grab(c: Camera3D) -> Image:
	c.make_current()
	await get_tree().process_frame
	await get_tree().process_frame
	_clock += 2
	var img := get_tree().root.get_viewport().get_texture().get_image()
	img.convert(Image.FORMAT_RGBA8)
	return img


func _save(img: Image, shot_name: String) -> void:
	var path := out.path_join(shot_name + ".png")
	img.save_png(path)
	print("wrote ", path)


func _sheet(frames: Array[Image], shot_name: String) -> void:
	if frames.is_empty():
		return
	var cols := 5
	var rows := int(ceil(frames.size() / float(cols)))
	var sheet := Image.create(cols * FRAME_W, rows * FRAME_H, false, Image.FORMAT_RGBA8)
	sheet.fill(Color(0.1, 0.1, 0.1))
	for i in frames.size():
		var f := frames[i].duplicate() as Image
		f.resize(FRAME_W, FRAME_H, Image.INTERPOLATE_BILINEAR)
		sheet.blit_rect(f, Rect2i(0, 0, FRAME_W, FRAME_H), Vector2i((i % cols) * FRAME_W, (i / cols) * FRAME_H))
	_save(sheet, shot_name)


func _person(person: String) -> void:
	if person == "":
		await yard.rig.load_figure()
	else:
		var error: String = await yard.rig.load_figure(PlayerCast.MANIFEST, person)
		if error != "":
			push_error(error)
	await _frames(5)


func _who(person: String) -> String:
	return "hero" if person == "" else person


func _drawn_height(person: String) -> float:
	if person == "":
		return PlayerController.HEIGHT
	return PlayerCast.player_height(PeopleManifest.open(PlayerCast.MANIFEST).height(person))


## --- Getting in and out today --------------------------------------------------------------------

func _sequence(id: StringName, pull: bool) -> void:
	var tag := String(id) + ("_carjack" if pull else "")
	yard.rider.place(Vector3(0, 0, 40), 0.0)
	await _frames(2)
	var v := yard.spawn(id, Vector3(0, 0, 20), 0.0, &"ride")
	await _frames(30)
	var e := v.type.entry
	var h := v.type.spec.half_extents
	var side := float(e.side)
	var door_pt := Boarding.with_room(e, h.x).point
	var start := door_pt + (Vector2(side * 1.4, -1.8) if e.door != "none" or v.type.kind == &"auto" else Vector2(side * 1.2, 1.4))
	var d := door_pt - start
	var yaw := atan2(-d.x, -d.y)
	yard.rider.place(v.ground_point(start), yaw)
	yard.rig.body.yaw = yaw
	await _frames(20)
	var fc := yard.camera()
	var look_y := 1.4 if id == &"truck_a" else 0.9
	var reach := h.x + 3.6
	cam.fov = 45
	cam.look_at_from_position(v.global_transform * Vector3(side * reach, 1.9, door_pt.y - 3.4), v.global_transform * Vector3(side * h.x * 0.4, look_y, door_pt.y))
	var ext: Array[Image] = []
	var chase: Array[Image] = []
	label.text = "%s before GET IN" % tag
	chase.append(await _grab(fc.camera))
	ext.append(await _grab(cam))
	events.clear()
	_clock = 0
	if pull:
		v.set_meta(&"driver_aboard", true)
	var ok := yard.driving.enter(v, pull)
	var b := yard.driving.boarding
	if not ok or b == null:
		push_error("%s: enter refused" % tag)
		v.queue_free()
		return
	print("SEQ %s in: approach %.2f s (pace %.2f m/s), open %.2f, pull %.2f, climb %.2f, sit %.2f, close %.2f, total %.2f s; door nodes %s" % [tag, b.duration_of(&"approach"), b.approach_pace, b.duration_of(&"open"), b.duration_of(&"pull"), b.duration_of(&"climb"), b.duration_of(&"sit"), b.duration_of(&"close"), b.duration(), v.model.has_doors()])
	while yard.driving.mode() != &"driving" and _clock < 60 * 8:
		var bb := yard.driving.boarding
		var stand := " stand=%s" % v.model.stand_down() if v.type.leans else ""
		if bb != null:
			label.text = "%s IN t=%.2f %s door=%.2f sit=%.2f%s" % [tag, _clock / 60.0, bb.phase(), v.passenger_door(0), bb.seated(), stand]
		print("  ", label.text)
		ext.append(await _grab(cam))
		chase.append(await _grab(fc.camera))
		await _frames(SAMPLE_FRAMES - 4)
	print("  events in: ", events)
	await _frames(30)
	label.text = "%s seated t=%.2f" % [tag, _clock / 60.0]
	ext.append(await _grab(cam))
	chase.append(await _grab(fc.camera))
	_sheet(ext, "seq_%s_in_outside" % tag)
	_sheet(chase, "seq_%s_in_gamecam" % tag)
	# Getting out.
	ext.clear()
	chase.clear()
	events.clear()
	_clock = 0
	yard.driving.exit()
	b = yard.driving.boarding
	if b != null:
		print("SEQ %s out: open %.2f, stand %.2f, out %.2f, close %.2f, total %.2f s" % [tag, b.duration_of(&"open"), b.duration_of(&"stand"), b.duration_of(&"out"), b.duration_of(&"close"), b.duration()])
	var tail := 0
	while tail < 5 and _clock < 60 * 8:
		var bb := yard.driving.boarding
		if bb == null:
			tail += 1
		var stand := " stand=%s" % v.model.stand_down() if v.type.leans else ""
		label.text = "%s OUT t=%.2f %s door=%.2f%s" % [tag, _clock / 60.0, bb.phase() if bb != null else &"on foot", v.passenger_door(0), stand]
		print("  ", label.text)
		ext.append(await _grab(cam))
		chase.append(await _grab(fc.camera))
		await _frames(SAMPLE_FRAMES - 4)
	print("  events out: ", events)
	_sheet(ext, "seq_%s_out_outside" % tag)
	_sheet(chase, "seq_%s_out_gamecam" % tag)
	v.queue_free()
	await _frames(5)


## --- Head against the roof -------------------------------------------------------------------------

func _faces(m: VehicleModel) -> PackedVector3Array:
	var faces := PackedVector3Array()
	for n in m.find_children("*", "MeshInstance3D", true, false):
		var mi := n as MeshInstance3D
		if mi.mesh == null or not mi.is_visible_in_tree() or _far_lod(mi, m):
			continue
		var xf := m.relative(mi)
		var f := mi.mesh.get_faces()
		for i in f.size():
			faces.append(xf * f[i])
	return faces


func _far_lod(n: Node, m: Node) -> bool:
	var p := n.get_parent()
	while p != null and p != m:
		var s := String(p.name)
		if s.begins_with("Lod") and s != "Lod0":
			return true
		p = p.get_parent()
	return false


## Every hit's height going straight up from `from` (model frame), sorted.
func _hits_up(faces: PackedVector3Array, from: Vector3) -> PackedFloat32Array:
	var ys := PackedFloat32Array()
	var i := 0
	while i + 2 < faces.size():
		var a := faces[i]
		var b := faces[i + 1]
		var c := faces[i + 2]
		i += 3
		if maxf(a.y, maxf(b.y, c.y)) < from.y:
			continue
		if minf(a.x, minf(b.x, c.x)) > from.x or maxf(a.x, maxf(b.x, c.x)) < from.x:
			continue
		if minf(a.z, minf(b.z, c.z)) > from.z or maxf(a.z, maxf(b.z, c.z)) < from.z:
			continue
		var hit: Variant = Geometry3D.ray_intersects_triangle(from, Vector3.UP, a, b, c)
		if hit != null:
			ys.append((hit as Vector3).y)
	ys.sort()
	return ys


func _board(v: Vehicle) -> bool:
	var e := Boarding.with_room(v.type.entry, v.type.spec.half_extents.x)
	yard.rider.place(v.ground_point(e.point), v.yaw() + float(e.side) * PI / 2.0)
	await _frames(2)
	if not yard.driving.enter(v):
		return false
	var n := 0
	while yard.driving.mode() != &"driving" and n < 900:
		await _frames(1)
		n += 1
	await _frames(20)
	return yard.driving.mode() == &"driving"


func _leave(v: Vehicle) -> void:
	yard.driving.steer = 0.0
	yard.driving.gas = false
	yard.driving.brake = true
	var n := 0
	while absf(v.forward_speed()) > 0.3 and n < 1200:
		await _frames(1)
		n += 1
	yard.driving.brake = false
	for attempt in 3:
		yard.driving.exit()
		n = 0
		while not (yard.driving.mode() == &"foot" and yard.driving.boarding == null) and n < 1200:
			await _frames(1)
			n += 1
		if yard.driving.mode() == &"foot":
			break


var kind_shots: Dictionary = {}


func _down(faces: PackedVector3Array, from: Vector3) -> float:
	var best := INF
	var i := 0
	while i + 2 < faces.size():
		var a := faces[i]
		var b := faces[i + 1]
		var c := faces[i + 2]
		i += 3
		if minf(a.y, minf(b.y, c.y)) > from.y:
			continue
		if minf(a.x, minf(b.x, c.x)) > from.x or maxf(a.x, maxf(b.x, c.x)) < from.x:
			continue
		if minf(a.z, minf(b.z, c.z)) > from.z or maxf(a.z, maxf(b.z, c.z)) < from.z:
			continue
		var hit: Variant = Geometry3D.ray_intersects_triangle(from, Vector3.DOWN, a, b, c)
		if hit != null:
			best = minf(best, from.y - (hit as Vector3).y)
	return best


## The seated driver of `id` audited on the real figure: head against the roof or canopy, hips over
## the seat, ankles on their targets and over a surface, palms on the drawn mesh, chest to the hub.
func _head(id: StringName, person: String) -> void:
	yard.rider.place(Vector3(0, 0, 40), 0.0)
	await _frames(3)
	var fig := yard.rig.body.figure
	var height := _drawn_height(person)
	var feet_y := yard.rig.body.global_position.y
	var head_standing := (fig.global_transform * fig.poser.at(PoseRig.HEAD)).y
	var crown_off := feet_y + height - head_standing
	var v := yard.spawn(id, Vector3(0, 0, 20), 0.0, &"ride")
	await _frames(20)
	if not await _board(v):
		print("SEAT %s %s: could not board" % [id, _who(person)])
		v.queue_free()
		await _frames(3)
		return
	await _frames(40)
	var r := fig.poser
	var to_model := v.model.global_transform.affine_inverse() * fig.global_transform
	var head := to_model * r.at(PoseRig.HEAD)
	var head_up := (to_model.basis * (r.to_fig.basis * r.pose(PoseRig.HEAD).basis.y)).normalized()
	var crown := head + head_up * crown_off
	var hips := to_model * r.at(PoseRig.HIPS)
	var faces := _faces(v.model)
	var inner := INF
	var outer := -INF
	for o: Vector3 in [Vector3.ZERO, Vector3(0, 0, -0.05), Vector3(0, 0, 0.05), Vector3(0.05, 0, 0), Vector3(-0.05, 0, 0)]:
		var ys := _hits_up(faces, Vector3(crown.x + o.x, hips.y + 0.25, crown.z + o.z))
		if ys.is_empty():
			continue
		inner = minf(inner, ys[0])
		var top := ys[0]
		for y in ys:
			if y - ys[0] < 0.3:
				top = y
		outer = maxf(outer, top)
	var seat := fig.seat
	# Hips: the joint over the cushion. Feet: the ankle against its target and over a surface.
	var hip_above := _down(faces, hips)
	var ankle_miss := 0.0
	var ankle_above := 0.0
	var palm_mesh := 0.0
	var palm_data := 0.0
	for side in 2:
		var ankle_fig := r.at(PoseRig.FOOT[side])
		if seat != null:
			ankle_miss = maxf(ankle_miss, ankle_fig.distance_to(seat.ankle_target(side)))
		ankle_above = maxf(ankle_above, _down(faces, to_model * ankle_fig))
		var palm := to_model * r.palm(side)
		palm_mesh = maxf(palm_mesh, _nearest(faces, palm))
		var grip := v.model.drawn_grip(v.type, side, SeatPose.MAX_HAND_TURN)
		palm_data = maxf(palm_data, absf(palm.distance_to(grip) - (SeatPose.PALM_HALF + (seat.grip_radius if seat != null else 0.016))))
	var hub := v.type.driver - v.model.position + v.type.pose.hub
	var chest := to_model * r.at(PoseRig.SPINE2)
	var chest_hub := chest.distance_to(hub)
	var manifest_roof := v.type.roof - v.model.position.y
	var flags: Array[String] = []
	if not v.type.leans:
		if is_inf(inner):
			flags.append("no roof over the head")
		elif crown.y > outer:
			flags.append("HEAD ABOVE THE ROOF")
		elif crown.y > inner:
			flags.append("HEAD IN THE ROOF SHELL")
		elif inner - crown.y < 0.03:
			flags.append("head touching")
	if palm_mesh > 0.035:
		flags.append("HANDS OFF THE MESH")
	if ankle_miss > 0.03:
		flags.append("FEET SHORT")
	if ankle_above > 0.2:
		flags.append("feet high (no surface under)")
	if hip_above > 0.22 or hip_above < 0.02:
		flags.append("HIPS %s" % ("FLOATING" if hip_above > 0.22 else "SUNK"))
	var verdict := "OK" if flags.is_empty() else ", ".join(flags)
	print("SEAT %-14s %-18s %.3f m | crown %.3f liner %.3f top %.3f mroof %.3f clear %+.1f cm | hip>seat %.1f cm | ankle miss %.1f cm, ankle>surface %.1f cm | palm-mesh %.1f cm, palm-data %.1f cm | chest-hub %.1f cm | lean %.2f drop %.3f | %s" % [id, _who(person), height, crown.y, inner, outer, manifest_roof, (inner - crown.y) * 100.0, hip_above * 100.0, ankle_miss * 100.0, ankle_above * 100.0, palm_mesh * 100.0, palm_data * 100.0, chest_hub * 100.0, v.type.pose.lean, v.type.pose.seat_drop, verdict])
	if person == "" or verdict != "OK":
		var b := v.global_basis
		var st := v.global_transform * v.type.driver
		var side_sign := float(v.type.entry.side)
		var body_len := v.type.spec.extent().size.z
		var shots: Array[Image] = []
		cam.fov = 35
		cam.look_at_from_position(st + b.x * side_sign * (3.0 + body_len * 0.25) + Vector3(0, 0.5, 0), st + Vector3(0, 0.25, 0))
		label.text = "%s %s side: %s" % [id, _who(person), verdict]
		shots.append(await _grab(cam))
		cam.look_at_from_position(st - b.z * (2.6 + body_len * 0.3) + b.x * side_sign * 1.2 + Vector3(0, 0.6, 0), st + Vector3(0, 0.3, 0))
		label.text = "%s %s front" % [id, _who(person)]
		shots.append(await _grab(cam))
		# Over the roof from the driver's side and a little behind: where a head through it shows.
		var roof_y := v.model.global_position.y + (outer if not is_inf(outer) else crown.y)
		var over := Vector3(st.x, roof_y, st.z)
		cam.look_at_from_position(over + b.x * side_sign * 1.9 + b.z * 1.2 + Vector3(0, 1.1, 0), over)
		label.text = "%s %s over the roof (clear %+.0f cm)" % [id, _who(person), (inner - crown.y) * 100.0 if not is_inf(inner) else 0.0]
		shots.append(await _grab(cam))
		label.text = ""
		var key := "%s_%s" % [v.type.kind, _who(person)]
		if not kind_shots.has(key):
			kind_shots[key] = [] as Array[Image]
		var arr: Array[Image] = kind_shots[key]
		arr.append_array(shots)
		if verdict != "OK":
			_save(shots[0], "seat_%s_%s_side" % [id, _who(person)])
			_save(shots[2], "seat_%s_%s_roof" % [id, _who(person)])
	await _leave(v)
	v.queue_free()
	await _frames(3)


func _flush_kind_sheets() -> void:
	for key: String in kind_shots.keys():
		var arr: Array[Image] = kind_shots[key]
		_sheet3(arr, "seating_%s" % key)
	kind_shots.clear()


func _sheet3(frames: Array[Image], shot_name: String) -> void:
	if frames.is_empty():
		return
	var cols := 3
	var w := 610
	var h := 275
	var rows := int(ceil(frames.size() / float(cols)))
	var sheet := Image.create(cols * w, rows * h, false, Image.FORMAT_RGBA8)
	sheet.fill(Color(0.1, 0.1, 0.1))
	for i in frames.size():
		var f := frames[i].duplicate() as Image
		f.resize(w, h, Image.INTERPOLATE_BILINEAR)
		sheet.blit_rect(f, Rect2i(0, 0, w, h), Vector2i((i % cols) * w, (i / cols) * h))
	_save(sheet, shot_name)


## --- Hands on the handlebar ----------------------------------------------------------------------

## Closest point to `p` on triangle abc (Ericson, Real-Time Collision Detection 5.1.5).
static func _closest(p: Vector3, a: Vector3, b: Vector3, c: Vector3) -> Vector3:
	var ab := b - a
	var ac := c - a
	var ap := p - a
	var d1 := ab.dot(ap)
	var d2 := ac.dot(ap)
	if d1 <= 0.0 and d2 <= 0.0:
		return a
	var bp := p - b
	var d3 := ab.dot(bp)
	var d4 := ac.dot(bp)
	if d3 >= 0.0 and d4 <= d3:
		return b
	var vc := d1 * d4 - d3 * d2
	if vc <= 0.0 and d1 >= 0.0 and d3 <= 0.0:
		return a + ab * (d1 / (d1 - d3))
	var cp := p - c
	var d5 := ab.dot(cp)
	var d6 := ac.dot(cp)
	if d6 >= 0.0 and d5 <= d6:
		return c
	var vb := d5 * d2 - d1 * d6
	if vb <= 0.0 and d2 >= 0.0 and d6 <= 0.0:
		return a + ac * (d2 / (d2 - d6))
	var va := d3 * d6 - d5 * d4
	if va <= 0.0 and (d4 - d3) >= 0.0 and (d5 - d6) >= 0.0:
		return b + (c - b) * ((d4 - d3) / ((d4 - d3) + (d5 - d6)))
	var denom := 1.0 / (va + vb + vc)
	return a + ab * (vb * denom) + ac * (vc * denom)


func _nearest(faces: PackedVector3Array, p: Vector3) -> float:
	var best := INF
	var i := 0
	while i + 2 < faces.size():
		var a := faces[i]
		var b := faces[i + 1]
		var c := faces[i + 2]
		i += 3
		if a.distance_squared_to(p) > 0.09 and b.distance_squared_to(p) > 0.09 and c.distance_squared_to(p) > 0.09:
			continue
		best = minf(best, _closest(p, a, b, c).distance_to(p))
	return best


## The outermost drawn point of the bar near the data grip of `side` (model frame x), and how far the
## data grip is from any drawn surface.
func _bar_end(faces: PackedVector3Array, grip: Vector3) -> float:
	var best := 0.0
	for p in faces:
		if absf(p.y - grip.y) < 0.08 and absf(p.z - grip.z) < 0.12 and signf(p.x) == signf(grip.x):
			best = maxf(best, absf(p.x))
	return best


func _measure(v: Vehicle, state: String, person: String) -> String:
	var fig := yard.rig.body.figure
	var r := fig.poser
	var mx := v.model.global_transform.affine_inverse()
	var faces := _faces(v.model)
	var seat := fig.seat
	var parts: Array[String] = []
	for side in 2:
		var palm := mx * (fig.global_transform * r.palm(side))
		var gap := _nearest(faces, palm)
		var tip_gap := INF
		var f := r.fingers[side]
		if f.size() >= 12:
			var tip := mx * (fig.global_transform * (r.to_fig * r.skeleton.get_bone_global_pose(f[5]).origin))
			tip_gap = _nearest(faces, tip)
		var grip := v.model.drawn_grip(v.type, side, SeatPose.MAX_HAND_TURN)
		var data_miss := absf(palm.distance_to(grip) - (seat.grip_radius + SeatPose.PALM_HALF)) if seat != null else palm.distance_to(grip)
		var grip_gap := _nearest(faces, grip)
		parts.append("%s palm-mesh %.1f cm, fingertip-mesh %.1f cm, palm-datagrip %.1f cm, datagrip-mesh %.1f cm, grip |x| %.3f vs bar end %.3f" % ["L" if side == 0 else "R", gap * 100.0, tip_gap * 100.0, data_miss * 100.0, grip_gap * 100.0, absf(grip.x), _bar_end(faces, grip)])
	var line := "HANDS %-12s %-18s %-22s speed %.1f lean %.2f foot %.2f stand %s seat %.2f | %s" % [v.type.model, _who(person), state, v.forward_speed(), v.lean(), v.foot_down(), v.model.stand_down(), fig.seat_amount, " ; ".join(parts)]
	print(line)
	return line


func _closeups(v: Vehicle, tag: String) -> void:
	var b := v.model.global_basis
	var model := v.model
	cam.reparent(model, false)
	cam.near = 0.02
	for side in 2:
		var grip := v.model.drawn_grip(v.type, side, SeatPose.MAX_HAND_TURN)
		var out_dir := 1.0 if side == 1 else -1.0
		cam.fov = 45
		cam.position = grip + Vector3(out_dir * 0.32, 0.18, -0.28)
		cam.look_at(model.global_transform * grip, b.y)
		label.text = "%s %s hand" % [tag, "right" if side == 1 else "left"]
		_save(await _grab(cam), "hands_%s_%s" % [tag, "right" if side == 1 else "left"])
	var seat := v.type.driver - v.model.position
	cam.fov = 40
	cam.position = seat + Vector3(-2.2, 0.6, -2.2)
	cam.look_at(model.global_transform * (seat + Vector3(0, 0.1, -0.2)), b.y)
	label.text = "%s rider" % tag
	_save(await _grab(cam), "hands_%s_rider" % tag)
	cam.reparent(yard, false)
	cam.near = 0.05
	label.text = ""


func _hands(id: StringName, person: String) -> void:
	yard.rider.place(Vector3(0, 0, 40), 0.0)
	await _frames(3)
	var v := yard.spawn(id, Vector3(0, 0, 20), 0.0, &"ride")
	await _frames(30)
	var who := _who(person)
	var full := person == ""
	var e := Boarding.with_room(v.type.entry, v.type.spec.half_extents.x)
	yard.rider.place(v.ground_point(e.point + Vector2(float(e.side) * 0.3, 0.0)), v.yaw() + float(e.side) * PI / 2.0)
	await _frames(2)
	yard.driving.enter(v)
	# Mid-mount: half way through sitting down.
	var n := 0
	while n < 600:
		var b := yard.driving.boarding
		if b == null or (b.phase() == &"sit" and b.phase_progress() >= 0.5):
			break
		await _frames(1)
		n += 1
	_measure(v, "mount (sit 50%)", person)
	if full:
		await _closeups(v, "%s_%s_mount" % [id, who])
	while yard.driving.mode() != &"driving" and n < 900:
		await _frames(1)
		n += 1
	await _frames(60)
	_measure(v, "stopped, foot down", person)
	if full:
		await _closeups(v, "%s_%s_stopped" % [id, who])
	yard.driving.steer = 0.6
	await _frames(40)
	_measure(v, "stopped, bars 0.6", person)
	yard.driving.steer = 0.0
	yard.driving.gas = true
	await _frames(120)
	yard.driving.steer = 0.7
	await _frames(60)
	_measure(v, "moving, banked", person)
	await _closeups(v, "%s_%s_banked" % [id, who])
	yard.wiring.toggle_driver_view()
	await _frames(20)
	_measure(v, "moving, driver view", person)
	yard.wiring.toggle_driver_view()
	yard.driving.gas = false
	yard.driving.steer = 0.0
	yard.driving.brake = true
	n = 0
	while absf(v.forward_speed()) > 0.2 and n < 900:
		await _frames(1)
		n += 1
	await _frames(40)
	yard.driving.brake = false
	yard.driving.exit()
	n = 0
	while n < 600:
		var b := yard.driving.boarding
		if b == null or (b.phase() == &"stand" and b.phase_progress() >= 0.5):
			break
		await _frames(1)
		n += 1
	_measure(v, "dismount (stand 50%)", person)
	if full:
		await _closeups(v, "%s_%s_dismount" % [id, who])
	n = 0
	while not (yard.driving.mode() == &"foot" and yard.driving.boarding == null) and n < 900:
		await _frames(1)
		n += 1
	v.queue_free()
	await _frames(5)
