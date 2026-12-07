extends SceneTree
## Scratch measurement (performance architecture review, 7 Dec 2026): what a few of the main
## thread's per-physics-step operations cost on this machine, in microseconds, so the plan can
## rank them. Headless, no renderer, no scene: numbers are desktop CPU time, to be scaled to the
## phone with the measured ratio (phone script time per step / desktop headless time per step).
##
##     godot --headless --audio-driver Dummy --path . --script res://tests/tools/hot_path_bench.gd \
##       -- [--figures=14] [--rounds=300]
##
## Prints `bench <name> <usec per op>` lines.

var _figures := 14
var _rounds := 300


func _initialize() -> void:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--figures="):
			_figures = int(a.get_slice("=", 1))
		elif a.begins_with("--rounds="):
			_rounds = int(a.get_slice("=", 1))
	_run.call_deferred()


func _run() -> void:
	var pool := PeoplePool.new()
	root.add_child(pool)
	var ids := pool.manifest.ids()
	var pick := PackedStringArray()
	for id in ids:
		if pick.size() >= 4:
			break
		if not id.contains("boy") and not id.contains("girl") and not id.contains("child"):
			pick.append(id)
	var err: String = await pool.prepare(pick)
	if err != "":
		print("bench error ", err)
		quit(1)
		return
	var figs: Array[PersonView] = []
	for i in _figures:
		var v := pool.take(i, pick[i % pick.size()])
		if v == null:
			await process_frame
			pool.begin_frame()
			v = pool.take(i, pick[i % pick.size()])
		if v == null:
			continue
		v.visible = true
		v.play(&"walk", 1.3, float(i) * 0.37)
		figs.append(v)
	print("bench figures ", figs.size(), " of ", pick)
	var dt := 1.0 / 60.0

	# A. A near, seen walker's clip and gait swing (what CityLife._sync does per figure per step).
	var t := Time.get_ticks_usec()
	for r in _rounds:
		for f in figs:
			f.advance(dt, 10.0, true)
	_out("advance_near_walk_per_figure", t, _rounds * figs.size())

	# B. The same with the GDScript gait swing off: the AnimationPlayer alone.
	for f in figs:
		f.swing_enabled = false
	t = Time.get_ticks_usec()
	for r in _rounds:
		for f in figs:
			f.advance(dt, 10.0, true)
	_out("advance_near_walk_no_swing_per_figure", t, _rounds * figs.size())
	for f in figs:
		f.swing_enabled = true

	# C. A far or unseen figure (held pose): the cost of calling at all.
	t = Time.get_ticks_usec()
	for r in _rounds:
		for f in figs:
			f.advance(dt, 60.0, false)
	_out("advance_unseen_per_figure", t, _rounds * figs.size())

	# D. Placing a figure (global_transform), as the sync does every step.
	t = Time.get_ticks_usec()
	for r in _rounds:
		var k := 0
		for f in figs:
			f.global_transform = Transform3D(Basis(Vector3.UP, float(r) * 0.01), Vector3(float(k), 0.0, float(r) * 0.01))
			k += 1
	_out("global_transform_set_per_figure", t, _rounds * figs.size())

	# E. A Dictionary built per vehicle per step (the sync's sound list) vs a packed write.
	t = Time.get_ticks_usec()
	for r in _rounds:
		var sounds: Array[Dictionary] = []
		for i in 18:
			sounds.append({"id": i, "position": Vector3(i, 0, r), "speed": 3.0, "kind": &"car"})
	_out("dict_append_per_vehicle", t, _rounds * 18)
	t = Time.get_ticks_usec()
	var packed := PackedFloat32Array()
	packed.resize(18 * 5)
	for r in _rounds:
		for i in 18:
			var b := i * 5
			packed[b] = float(i)
			packed[b + 1] = float(i)
			packed[b + 2] = 0.0
			packed[b + 3] = float(r)
			packed[b + 4] = 3.0
	_out("packed_write_per_vehicle", t, _rounds * 18)

	# F. A group scan per step with ~60 nodes in the group.
	for i in 60:
		var n := Node.new()
		n.add_to_group(&"bench_group")
		root.add_child(n)
	t = Time.get_ticks_usec()
	var found := 0
	for r in _rounds:
		found += get_nodes_in_group(&"bench_group").size()
	_out("get_nodes_in_group_60", t, _rounds)

	# G. Typed vs untyped arithmetic loop (10k iterations per op).
	t = Time.get_ticks_usec()
	var acc := 0.0
	for r in 20:
		acc += _typed_loop(10000)
	_out("typed_loop_10k", t, 20)
	t = Time.get_ticks_usec()
	for r in 20:
		acc += float(_untyped_loop(10000))
	_out("untyped_loop_10k", t, 20)
	print("bench sink ", acc, " ", found)
	quit(0)


func _typed_loop(n: int) -> float:
	var s := 0.0
	var v := Vector2(1.0, 2.0)
	for i in n:
		var p := Vector2(float(i), 0.5) + v * 0.1
		s += p.length_squared()
	return s


## The same loop on Variants (what untyped code runs): the typed instructions cannot be used.
@warning_ignore_start("unsafe_method_access", "unsafe_call_argument", "unsafe_cast")
func _untyped_loop(n: int) -> Variant:
	var s: Variant = 0.0
	var v: Variant = Vector2(1.0, 2.0)
	var i: Variant = 0
	while i < n:
		var p: Variant = Vector2(i, 0.5) + v * 0.1
		s += p.length_squared()
		i += 1
	return s
@warning_ignore_restore("unsafe_method_access", "unsafe_call_argument", "unsafe_cast")


func _out(name: String, since: int, ops: int) -> void:
	var us := float(Time.get_ticks_usec() - since) / float(maxi(1, ops))
	print("bench %s %.2f" % [name, us])
