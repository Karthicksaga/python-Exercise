extends TestCase
## People's voices (G-884) through `Sound.npc_react`: a crowd cries out together (each voice player
## has its own cooldown, not one for the whole game), one person does not stutter (a speaker is
## not heard twice within SPEAKER_GAP game seconds), every voice kind plays (a kind with no
## recordings of its own borrows another's), and the cooldowns run on game time.

const SETTINGS := "user://test_sound_voices_save.json"

var s: SoundSystem


func before_each() -> void:
	DirAccess.remove_absolute(ProjectSettings.globalize_path(SETTINGS))
	s = SoundSystem.new()
	s.settings_path = SETTINGS
	root.add_child(s)
	await wait_frames(1)


func _played(kind: String) -> int:
	return int((s.state()["played"] as Dictionary).get("npc.%s" % kind, 0))


func test_a_crowd_cries_out_together() -> bool:
	# Four people struck in the same step (a bus into a queue): all four are heard, not one.
	for i in 4:
		s.npc_react(NpcReactions.PANIC, Vector3(float(i), 1.4, 0.0), 1.0, 100 + i)
	assert_eq(_played(NpcReactions.PANIC), 4, "four voices at once")
	assert_eq(s.voices_playing(), 4, "on four players")
	# More than the players at once: the rest wait, nothing is cut off in its first moment.
	for i in SoundSystem.VOICE_PLAYERS:
		s.npc_react(NpcReactions.PAIN, Vector3(float(i), 1.4, 2.0), 1.0, 200 + i)
	assert_eq(_played(NpcReactions.PAIN), SoundSystem.VOICE_PLAYERS - 4, "the free players take the next")
	assert_true(int((s.state()["played"] as Dictionary).get("npc.dropped", 0)) == 4, "the rest are dropped, not stacked")
	return true


func test_one_person_does_not_stutter_and_the_gap_is_game_time() -> bool:
	s.npc_react(NpcReactions.PAIN, Vector3(0.0, 1.4, 0.0), 1.0, 7)
	s.npc_react(NpcReactions.PAIN, Vector3(0.0, 1.4, 0.0), 1.0, 7)
	assert_eq(_played(NpcReactions.PAIN), 1, "the same person twice at once: heard once")
	assert_eq(int((s.state()["played"] as Dictionary).get("npc.held", 0)), 1, "the second held")
	await wait_game_seconds(SoundSystem.SPEAKER_GAP + 0.1)
	s.npc_react(NpcReactions.PAIN, Vector3(0.0, 1.4, 0.0), 1.0, 7)
	assert_eq(_played(NpcReactions.PAIN), 2, "heard again once the gap has passed in game time")
	# No speaker given: never held.
	s.npc_react(NpcReactions.PAIN, Vector3(1.0, 1.4, 0.0))
	s.npc_react(NpcReactions.PAIN, Vector3(1.0, 1.4, 0.0))
	assert_eq(_played(NpcReactions.PAIN), 4, "anonymous voices are not held")
	return true


func test_every_voice_kind_plays() -> bool:
	var i := 0
	for kind in NpcReactions.VOICES:
		await wait_game_seconds(0.2)
		s.npc_react(kind, Vector3(float(i), 1.4, 0.0), 1.0, 300 + i)
		assert_eq(_played(kind), 1, "%s is heard" % kind)
		i += 1
	return true


func test_sound_off_is_silent() -> bool:
	s.set_enabled(false)
	s.npc_react(NpcReactions.SHOUT, Vector3.ZERO, 1.0, 1)
	assert_eq(_played(NpcReactions.SHOUT), 0, "nothing when SOUND is off")
	s.set_enabled(true)
	return true
