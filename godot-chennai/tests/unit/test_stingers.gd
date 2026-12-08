extends TestCase
## The respawn stingers (G-1170): each recipe of the approved prototype renders a buffer as long as
## its last sound plus the release, is heard (not silent), stays under the head room, carries its
## parts where the recipe puts them, and becomes a 16-bit stream of the same length.


func _rms(s: PackedFloat32Array, from: float, to: float) -> float:
	var a := roundi(from * Stingers.RATE)
	var b := mini(s.size(), roundi(to * Stingers.RATE))
	var sum := 0.0
	for i in range(a, b):
		sum += s[i] * s[i]
	return sqrt(sum / maxf(1.0, float(b - a)))


func test_each_stinger_has_the_length_of_its_recipe_and_is_heard() -> bool:
	for id in Stingers.IDS:
		var s := Stingers.render(id)
		var seconds := float(s.size()) / Stingers.RATE
		assert_near(seconds, float(Stingers.LENGTHS[id]) + Stingers.TAIL, 1.0 / Stingers.RATE + 0.0001, "%s length" % id)
		var peak := 0.0
		for v in s:
			peak = maxf(peak, absf(v))
		assert_true(peak > 0.1, "%s is heard (peak %.3f)" % [id, peak])
		assert_true(peak <= Stingers.PEAK + 0.0001, "%s under the head room (peak %.3f)" % [id, peak])
		var stream := Stingers.stream(id)
		assert_true(stream != null, "%s stream" % id)
		if stream != null:
			assert_eq(stream.data.size(), s.size() * 2, "%s: 16-bit mono, one frame per sample" % id)
			assert_eq(stream.mix_rate, Stingers.RATE, "%s rate" % id)
			assert_eq(stream.loop_mode, AudioStreamWAV.LOOP_DISABLED, "%s does not loop" % id)
			assert_near(stream.get_length(), seconds, 0.01, "%s stream length" % id)
	assert_true(Stingers.render("nope").is_empty(), "an unknown id renders nothing")
	assert_true(Stingers.stream("nope") == null, "and has no stream")
	return true


func test_the_parts_sit_where_the_recipes_put_them() -> bool:
	# Knocked out: the two heartbeats at 1.0 s and 1.9 s, silence between; the second fainter.
	var k := Stingers.render("knocked")
	var beat1 := _rms(k, 1.0, 1.14)
	var gap := _rms(k, 1.55, 1.85)
	var beat2 := _rms(k, 1.9, 2.04)
	assert_true(beat1 > gap * 4.0, "a heartbeat at 1.0 s (%.4f vs gap %.4f)" % [beat1, gap])
	assert_true(beat2 > gap * 2.0 and beat2 < beat1, "a fainter one at 1.9 s (%.4f, first %.4f)" % [beat2, beat1])
	# Wake: three monitor beeps half a second apart, quiet between them, then the chime.
	var w := Stingers.render("wake")
	for i in 3:
		assert_true(_rms(w, i * 0.5, i * 0.5 + 0.05) > _rms(w, i * 0.5 + 0.2, i * 0.5 + 0.45) * 5.0, "beep %d" % (i + 1))
	assert_true(_rms(w, 2.1, 2.3) > 0.02, "the chime's last note")
	# Busted: the siren's four notes and the two cuff clicks at 1.40 s and 1.52 s.
	var b := Stingers.render("busted")
	for i in 4:
		var at := 0.15 + i * 0.28
		assert_true(_rms(b, at, at + 0.05) > 0.03, "siren note %d" % (i + 1))
	assert_true(_rms(b, 1.4, 1.43) > _rms(b, 1.3, 1.39) * 3.0, "a cuff click at 1.4 s")
	assert_true(_rms(b, 1.52, 1.55) > 0.02, "the second click")
	return true


func test_the_boot_render_on_a_worker_gives_the_same_buffers() -> bool:
	Stingers.warm()
	Stingers.settle()
	for id in Stingers.IDS:
		var s := Stingers.stream(id)
		assert_eq(s.data, Synth.to_pcm16(Stingers.render(id)), "%s: deterministic" % id)
	return true


func test_sound_plays_a_stinger_on_the_effects_bus() -> bool:
	var sound := tree.root.get_node("/root/Sound")
	sound.call(&"stinger", "wake")
	var player := sound.get_node_or_null(^"Stinger") as AudioStreamPlayer
	assert_true(player != null, "a stinger player")
	if player != null:
		assert_eq(player.bus, &"World", "on the World bus: the Effects slider and Sound on/off apply")
		assert_eq(player.process_mode, Node.PROCESS_MODE_ALWAYS, "heard behind a paused panel")
		assert_true(player.stream == Stingers.stream("wake"), "the wake stinger")
	var played: Dictionary = (sound.call(&"state") as Dictionary)["played"]
	assert_true(int(played.get("stinger.wake", 0)) >= 1, "counted")
	return true
