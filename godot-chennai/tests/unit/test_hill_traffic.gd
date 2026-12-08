extends TestCase
## Traffic on the Kurinji Hill ghat road (G-891), run for ten game minutes: everyone keeps moving,
## slows for the bends, heavy vehicles crawl up the 8 % straights, nobody overtakes or runs into the
## vehicle ahead (or the player's), and they come back from the ends.

const DT := 1.0 / 30.0

var hill: HillData


func before_each() -> void:
	hill = HillData.load_file()


func test_ten_minutes_of_traffic() -> bool:
	var t := HillTraffic.new(hill, 12)
	var moved: Dictionary = {}
	var last: Dictionary = {}
	for a in t.agents:
		moved[a.id] = 0.0
		last[a.id] = a.s
	var too_fast := 0
	var overlaps := 0
	var turned := 0
	var dirs: Dictionary = {}
	for a in t.agents:
		dirs[a.id] = a.dir
	for frame in int(600.0 / DT):
		t.step(DT)
		for a in t.agents:
			moved[a.id] = float(moved[a.id]) + absf(a.s - float(last[a.id]))
			last[a.id] = a.s
			if a.dir != int(dirs[a.id]):
				turned += 1
				dirs[a.id] = a.dir
			if not a.shown():
				continue
			var k := hill.curvature_at(a.s)
			if k > 1e-3 and a.speed > sqrt(a.profile.lateral / k) + 0.6:
				too_fast += 1
			for o in t.agents:
				if o.id <= a.id or not o.shown() or o.dir != a.dir:
					continue
				if absf(o.s - a.s) < (o.profile.length + a.profile.length) * 0.5 - 0.3:
					overlaps += 1
	assert_eq(too_fast, 0, "nobody takes a bend faster than it allows")
	assert_eq(overlaps, 0, "nobody drives into the vehicle ahead")
	for a in t.agents:
		check(float(moved[a.id]) > 1200.0, "%s %d kept moving (%.0f m in 10 min)" % [a.profile.variant, a.id, float(moved[a.id])])
	assert_true(turned >= 6, "vehicles come back from the foot and the view point (%d turns)" % turned)
	return true


func test_heavy_vehicles_crawl_up_and_hold_back_coming_down() -> bool:
	var t := HillTraffic.new(hill, 0)
	var s := _steep_straight()
	assert_true(s > 0.0, "found an 8 % straight")
	var speeds: Dictionary = {}
	for p in HillTraffic.profiles():
		var a := HillTraffic.Agent.new()
		a.profile = p
		a.s = s
		a.dir = 1
		var up := t.target_speed(a)
		a.dir = -1
		var down := t.target_speed(a)
		speeds[p.variant] = [up, down]
		check(up < p.top and down < p.top, "%s is slower on the hill than on the flat" % p.variant)
	var bus: Array = speeds[&"bus_mofussil"]
	var car: Array = speeds[&"hatchback"]
	assert_true(float(bus[0]) < float(car[0]) * 0.55, "a bus climbs at about half a car's speed or less (%.1f vs %.1f m/s)" % [float(bus[0]), float(car[0])])
	assert_true(float(bus[0]) * 3.6 < 25.0, "a bus crawls up an 8 %% straight (%.0f km/h)" % (float(bus[0]) * 3.6))
	assert_true(float(bus[1]) * 3.6 < 35.0, "and holds back coming down (%.0f km/h)" % (float(bus[1]) * 3.6))
	return true


func test_traffic_queues_behind_the_player() -> bool:
	var t := HillTraffic.new(hill, 6)
	var stop := hill.length() * 0.5
	for frame in int(240.0 / DT):
		t.step(DT, stop, 1, Vector2(INF, INF))
	for a in t.agents:
		if not a.shown() or a.dir != 1:
			continue
		# Climbers below the stopped player never pass it.
		check(not (a.s > stop - 2.0 and a.s < stop + 2.0), "agent %d does not drive through the player" % a.id)
	var waiting := 0
	for a in t.agents:
		if a.shown() and a.dir == 1 and a.s < stop and stop - a.s < 30.0:
			waiting += 1
			check(a.speed < 0.5, "the one behind the player has stopped (%.1f m/s)" % a.speed)
	assert_true(waiting >= 1, "someone queued behind the player")
	return true


func _steep_straight() -> float:
	var s := 400.0
	while s < hill.length() - 100.0:
		if hill.grade_at(s) > 0.079 and hill.curvature_at(s) < 0.002 and hill.curvature_at(s + 45.0) < 0.002:
			return s
		s += 10.0
	return -1.0
