extends SceneTree
## Screenshots of the loading screen (needs a display, Compatibility renderer under xvfb):
##   ... --script res://tests/tools/loading_shots.gd -- --state=mid|failed|slow|safe --out=PATH
##       [--film=SECONDS] (the film's moment, G-577) [--reduced=1] (reduced motion) [--lang=ta|both]

func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var state := "mid"
	var out := "user://loading.png"
	var film := -1.0
	var reduced := false
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--film="):
			film = float(arg.trim_prefix("--film="))
		elif arg == "--reduced=1":
			reduced = true
		elif arg == "--lang=ta":
			Tr.set_mode(Tr.Mode.TAMIL)
		elif arg == "--lang=both":
			Tr.set_mode(Tr.Mode.BOTH)
		if arg.begins_with("--state="):
			state = arg.trim_prefix("--state=")
		elif arg.begins_with("--out="):
			out = arg.trim_prefix("--out=")
	await process_frame
	var l: LoadingScreen = (load("res://src/ui/loading_screen/loading_screen.tscn") as PackedScene).instantiate()
	l.reduced_motion = reduced
	root.add_child(l)
	var steps: PackedStringArray = ["Reading the map of Chennai", "Reading the streets", "Building the streets around you", "Parking the vehicles", "Running the trains"]
	l.set_steps(steps)
	for i in 2:
		l.begin_step(i)
		l.finish_step(i)
	l.begin_step(2)
	if state == "slow":
		l.show_slow(2, 20)
	elif state == "safe":
		# A safe start after one that stopped (G-1021): the note, and the slow line naming the last stage (G-1020).
		l.show_note("loading.safe_start", ["step 3/5 begins: Building the streets around you"])
		l.show_slow(2, 35, "city set up, streets round the start building")
	elif state == "failed":
		l.fail(2, "The streets round the start did not load.")
	# Wait for the stills (loaded on the loader's threads), then hold the film at its moment.
	for i in 600:
		l._collect()
		if l.reel_size() == LoadingScreen.SHOTS.size():
			break
		await process_frame
	if film >= 0.0:
		l.set_process(false)
		l.set_film_time(film)
	for i in 8:
		await process_frame
	var err := root.get_texture().get_image().save_png(out)
	print("loading shot %s %s: %s" % [state, out, error_string(err)])
	quit(0 if err == OK else 1)
