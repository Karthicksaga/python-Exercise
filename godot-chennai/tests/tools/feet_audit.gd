extends SceneTree
## Measures how far each cast model's feet are from its own ground plane (y = 0 of the figure)
## through its clips, as `PersonView` draws them: the lowest sole vertex of the skinned feet
## (`SoleSet`) at rest and at 24 moments of each clip, after the rest-pose sole offset
## `PeoplePool` applies. Positive = the feet hover, negative = they sink. Headless:
##
##     godot --headless --audio-driver Dummy --path . --script res://tests/tools/feet_audit.gd [-- --ids=a,b]
##
## Prints one line per person and clip: `feet <id> <clip> min=… avg=… max=… (cm)` and a summary.

const CLIPS: Array[StringName] = [&"idle", &"walk", &"run", &"talk", &"sit"]
const SAMPLES := 24


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	await process_frame
	var only := PackedStringArray()
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--ids="):
			only = a.trim_prefix("--ids=").split(",")
	var manifest := PeopleManifest.open(PeoplePool.MANIFEST)
	var worst_hover := 0.0
	var worst_sink := 0.0
	var hovering: PackedStringArray = []
	var rows := 0
	for e: Dictionary in manifest.entries:
		var id := str(e["id"])
		if not only.is_empty() and not only.has(id):
			continue
		var path := manifest.model_path(id)
		if path == "" or not ResourceLoader.exists(path):
			print("feet %s missing %s" % [id, path])
			continue
		var scene := load(path) as PackedScene
		var inst := scene.instantiate() as Node3D
		root.add_child(inst)
		var skeletons := inst.find_children("*", "Skeleton3D", true, false)
		var player := inst.find_child("AnimationPlayer", true, false) as AnimationPlayer
		if skeletons.is_empty() or player == null:
			print("feet %s no skeleton or player" % id)
			inst.free()
			continue
		var sk := skeletons[0] as Skeleton3D
		var rig := RigData.from_skeleton(sk, inst)
		var meshes: Array[MeshInstance3D] = []
		for node in sk.find_children("*", "MeshInstance3D", true, false):
			meshes.append(node as MeshInstance3D)
		var soles := SoleSet.from_meshes(meshes, sk, rig)
		if soles.vertex_count() == 0:
			print("feet %s no sole vertices" % id)
			inst.free()
			continue
		var rest_low := soles.lowest(rig.rest_model())
		var offset := maxf(0.0, -rest_low)
		print("feet %s rest lowest=%.1f cm offset_applied=%.1f cm clips=%s" % [id, rest_low * 100.0, offset * 100.0, player.get_animation_list()])
		player.callback_mode_process = AnimationMixer.ANIMATION_CALLBACK_MODE_PROCESS_MANUAL
		for clip in CLIPS:
			if not player.has_animation(clip):
				continue
			player.play(clip)
			var length := player.current_animation_length
			var lo := INF
			var hi := -INF
			var sum := 0.0
			for s in SAMPLES:
				player.seek(length * float(s) / SAMPLES, true)
				var poses := _poses(rig, sk)
				var h := soles.lowest(poses) + offset
				lo = minf(lo, h)
				hi = maxf(hi, h)
				sum += h
			var avg := sum / SAMPLES
			print("feet %s %s min=%.1f avg=%.1f max=%.1f (cm)" % [id, clip, lo * 100.0, avg * 100.0, hi * 100.0])
			rows += 1
			if clip != &"sit":
				worst_hover = maxf(worst_hover, lo)
				worst_sink = minf(worst_sink, lo)
				if lo > 0.02:
					hovering.append("%s/%s %.1f" % [id, clip, lo * 100.0])
		inst.free()
	print("feet_audit rows=%d worst_hover_cm=%.1f worst_sink_cm=%.1f hovering(>2cm through the whole clip)=%d %s" % [rows, worst_hover * 100.0, worst_sink * 100.0, hovering.size(), hovering])
	quit(0)


static func _poses(rig: RigData, sk: Skeleton3D) -> Array[Transform3D]:
	var out: Array[Transform3D] = []
	out.resize(rig.count())
	for i in rig.count():
		out[i] = rig.to_model * sk.get_bone_global_pose(rig.skeleton_index[i])
	return out
