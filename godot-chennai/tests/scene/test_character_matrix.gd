extends TestCase
## Everyone in the cast, and the hero, standing, walking and running: hands and arms out of the body and
## the clothes, soles on the ground, feet not sliding (`CharacterChecks`, the owner, 11 Dec 2026: "their
## hands are inside their leg"). Every other action is in `tests/tools/character_matrix.gd`, which takes
## too long for the suite.

const ACTIONS: Array[StringName] = [&"idle", &"walk", &"run"]
## Faults known and not mended yet, as "id action": what is wrong. A new one fails; a mended one must be
## taken off the list.
const KNOWN: Dictionary[String, String] = {}


func test_everyone_stands_walks_and_runs_with_their_hands_clear() -> bool:
	var cast := PlayerCast.load_cast()
	for c in cast.choices:
		var f := HumanFigure.new()
		f.gentle_run = c.gentle
		root.add_child(f)
		var error := await f.load_model(c.path, c.height)
		if check(error == "", "%s loads (%s)" % [c.id, error]):
			var checks := CharacterChecks.new(f)
			checks.woman = LocomotionClips.walk_of_model(c.path) == &"woman"
			for action in ACTIONS:
				var why := str(checks.run(action, true)["why"])
				var key := "%s %s" % [c.id, action]
				if KNOWN.has(key):
					check(why != "", "%s is mended: take it off KNOWN" % key)
				else:
					check(why == "", "%s: %s" % [key, why])
		f.queue_free()
		await wait_frames(1)
	return true


func test_the_check_finds_a_hand_in_the_leg() -> bool:
	var f := HumanFigure.new()
	root.add_child(f)
	var hero := PlayerCast.load_cast().choices[0]
	await f.load_model(hero.path, hero.height)
	for i in 30:
		f.advance(1.0 / 60.0, 0.0, true)
	var probe := BodyProbe.make(f, f.poser)
	var before: float = probe.arms_inside()["hand"]
	f.poser.bend(PoseRig.ARM[1], Vector3.BACK, deg_to_rad(-25.0))
	var one: float = probe.arms_inside()["hand"]
	f.poser.bend(PoseRig.ARM[1], Vector3.BACK, deg_to_rad(50.0))
	var other: float = probe.arms_inside()["hand"]
	check(maxf(one, other) > before + 0.04, "an arm turned in shows (%.3f, %.3f after %.3f m)" % [one, other, before])
	return true
