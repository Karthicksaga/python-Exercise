extends TestCase
## The carjack's pull on the motion-capture clip (G-1460, `PullOut`) and the boarding around it: the
## hips start where the driver sits and travel the recorded way, out of the door on the side the
## player stands, down to the ground behind him; the boarding's pull lasts until the hips clear the
## sill, then the climb-in follows the quick car clip through the door already open.

const HIP := 0.95
## A seated driver's hips in his own frame, the ground 0.5 m below them (a car seat).
const SEAT := Vector3(0.0, 1.05, 0.0)
const GROUND := 0.55


func test_the_hips_start_on_the_seat() -> bool:
	for side: int in [1, -1]:
		for from: float in [PullOut.START, PullOut.ASTRIDE_FROM]:
			var h := PullOut.hips_at(from, SEAT, GROUND, HIP, side, 1.0, from)
			assert_true(h.distance_to(SEAT) < 0.01, "side %d from %.2f: on the seat (%s)" % [side, from, h])
	return true


func test_he_lands_out_of_the_door_on_its_side_and_behind() -> bool:
	var right := PullOut.landing(SEAT, GROUND, HIP, 1)
	var left := PullOut.landing(SEAT, GROUND, HIP, -1)
	assert_true(right.x > 0.9, "a right door: out to the right (%.2f m)" % right.x)
	assert_true(left.x < -0.9, "a left door: out to the left (%.2f m)" % left.x)
	assert_near(right.x, -left.x, 0.001, "the two clips mirror each other")
	assert_true(right.z > 1.2 and right.z < 2.0, "thrown down behind where he sat, not into the open door (%.2f m back)" % right.z)
	assert_near(right.y, GROUND + 0.059 * HIP, 0.01, "lying: the hips just off the ground")
	return true


func test_the_hips_leave_the_seat_height_only_as_he_is_lifted_out() -> bool:
	# A high seat (a two-wheeler) and a low one: the same until the lift, then the clip's own height.
	var high := Vector3(0.0, 1.3, 0.0)
	var a := PullOut.hips_at(1.5, high, GROUND, HIP, 1)
	assert_near(a.y, high.y, 0.02, "struggling in the seat: at the seat's height (%.2f)" % a.y)
	var b := PullOut.hips_at(PullOut.LIFT.y + 0.05, high, GROUND, HIP, 1)
	var c := PullOut.hips_at(PullOut.LIFT.y + 0.05, SEAT, GROUND, HIP, 1)
	assert_near(b.y, c.y, 0.01, "lifted out: the clip's height whatever the seat (%.2f, %.2f)" % [b.y, c.y])
	assert_eq(PullOut.lift(PullOut.LIFT.x - 0.01), 0.0, "no lift before the window")
	assert_eq(PullOut.lift(PullOut.LIFT.y + 0.01), 1.0, "all of it after")
	return true


func test_the_path_never_jumps() -> bool:
	var last := PullOut.hips_at(PullOut.START, SEAT, GROUND, HIP, 1)
	var t := PullOut.START
	var biggest := 0.0
	while t < PullOut.END:
		t += 1.0 / 60.0 * PullOut.RATE
		var h := PullOut.hips_at(t, SEAT, GROUND, HIP, 1)
		biggest = maxf(biggest, h.distance_to(last))
		last = h
	# The fastest part is the throw: about 2.5 m/s of hips at the clip's pace, 1/60 s a step.
	assert_true(biggest < 0.09, "at most %.3f m in one step at 60 Hz" % biggest)
	return true


func test_a_wall_close_by_shortens_the_throw() -> bool:
	assert_eq(PullOut.room_scale(-1.0, 2.0), 1.0, "nothing in the way: the whole throw")
	assert_near(PullOut.room_scale(1.35, 2.0), 0.5, 0.001, "a wall 1.35 m away: half the throw")
	assert_eq(PullOut.room_scale(0.2, 2.0), 0.45, "never less than the minimum")
	var short := PullOut.hips_at(PullOut.END, SEAT, GROUND, HIP, 1, 0.5)
	var full := PullOut.landing(SEAT, GROUND, HIP, 1)
	assert_near(short.x, full.x * 0.5, 0.001, "the travel scales")
	return true


func test_the_clip_names_follow_the_door() -> bool:
	assert_eq(PullOut.clip_name(1), &"car_pulled_r", "a right door: the mirrored clip")
	assert_eq(PullOut.clip_name(-1), &"car_pulled_l", "a left door: the recorded clip")
	assert_true(MoveClips.PULLED.has(String(PullOut.clip_name(1))) and MoveClips.PULLED.has(String(PullOut.clip_name(-1))), "both are street people's clips")
	assert_true(PullOut.START < PullOut.GRAB_AT and PullOut.GRAB_AT < PullOut.OUT_AT and PullOut.OUT_AT < PullOut.LANDED_AT and PullOut.LANDED_AT < PullOut.STILL_AT and PullOut.STILL_AT < PullOut.END, "the beats in order")
	return true


## The boarding: "grab" when the hands reach him, a pull as long as the clip needs, and the climb-in
## on the quick clip from the step in once he is out.
func test_the_boarding_grabs_waits_for_the_clip_then_climbs_in_on_the_car_clip() -> bool:
	var b := Boarding.new("in", VehicleCatalog.type(&"car").entry, 1.0, 0.0, true)
	var events: Array[StringName] = []
	var grabbed := false
	var pulled_at := -1
	var pull_len := PullOut.seconds(PullOut.START, PullOut.OUT_AT)
	for i in 600:
		if b.done():
			break
		var got := b.step(1.0 / 60.0)
		events.append_array(got)
		if got.has(&"grab") and not grabbed:
			grabbed = true
			assert_eq(b.phase(), &"pull", "the grab starts the pull")
			b.set_duration(&"pull", pull_len)
		if got.has(&"pulled"):
			pulled_at = i
			b.use_clip_after_pull(BoardClips.enter(1, false))
	assert_true(grabbed, "a grab event (%s)" % [events])
	assert_true(events.find(&"door_opening") < events.find(&"grab") and events.find(&"grab") < events.find(&"pulled"), "door, grab, pulled in order: %s" % [events])
	assert_near(b.duration_of(&"pull"), pull_len, 0.001, "the pull lasts as the clip needs")
	assert_true(b.plan != null, "the climb-in is on the clip")
	assert_eq(b.plan.clip, &"car_enter_r", "the right door's clip")
	assert_true(b.plan.start >= BoardClips.ENTER_DOOR_OPEN.y - 0.001, "from the step in: the door is already open (%.2f)" % b.plan.start)
	assert_true(events.has(&"seated") and events.has(&"shut") and events.has(&"done"), "seated and shut: %s" % [events])
	assert_true(pulled_at > 0, "pulled")
	return true


func test_the_door_stays_open_from_the_yank_to_the_slam() -> bool:
	var b := Boarding.new("in", VehicleCatalog.type(&"car").entry, 1.0, 0.0, true)
	var after_pull := false
	var lowest := 1.0
	for i in 600:
		if b.done():
			break
		var got := b.step(1.0 / 60.0)
		if got.has(&"pulled"):
			b.use_clip_after_pull(BoardClips.enter(1, false))
			after_pull = true
		if after_pull and b.phase() == &"climb":
			lowest = minf(lowest, b.door())
	assert_true(after_pull, "pulled")
	assert_true(lowest > 0.99, "open while he climbs in (lowest %.2f)" % lowest)
	return true


func test_a_runner_may_plead_first_and_each_reaction_lies_a_moment() -> bool:
	assert_true(Carjack.pleads(0.0) and not Carjack.pleads(0.99), "the plead share splits the runners")
	for r: StringName in [Carjack.REACTION_RUN, Carjack.REACTION_FIGHT, Carjack.REACTION_CHASE]:
		var t := Carjack.lie_time(r)
		assert_true(t > 0.1 and t < 1.0, "%s lies %.2f s" % [r, t])
	assert_true(Carjack.lie_time(Carjack.REACTION_FIGHT) < Carjack.lie_time(Carjack.REACTION_RUN), "a fighter is up first")
	return true
