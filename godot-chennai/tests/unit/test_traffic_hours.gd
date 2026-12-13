extends TestCase
## Traffic and people by the hour (G-1060, G-1061): the day's traffic curve and mix as data
## (`TrafficHours`), who of the pool is out at each hour (`AgentSystem.set_kind_weights`), the
## TRAFFICHIGH rush, the quality presets' people and crowd density, and the people waiting at bus
## shelters. Pure logic, fixed 1/60 s steps (game time).

const DT := 1.0 / 60.0
const BOUNDS := Rect2(-3000, -3000, 6000, 6000)
const Town := preload("res://tests/unit/test_ai_population.gd")


func test_the_volume_follows_the_day_and_ramps_smoothly() -> bool:
	var night := TrafficHours.volume(3.5)
	var morning := TrafficHours.volume(9.0)
	var midday := TrafficHours.volume(13.5)
	var evening := TrafficHours.volume(18.5)
	var late := TrafficHours.volume(23.5)
	assert_true(night <= 0.15, "thin at 03:30 (%.2f)" % night)
	assert_true(morning >= 0.85, "the morning peak at 09:00 (%.2f)" % morning)
	assert_true(midday > night * 3.0 and midday < morning, "midday is medium (%.2f)" % midday)
	assert_near(evening, 1.0, 0.001, "the evening peak is the busiest")
	assert_true(evening >= morning, "evening at least as heavy as morning")
	assert_true(late < 0.35 and late > night, "late night thin again (%.2f)" % late)
	assert_near(TrafficHours.volume(24.0 + 7.25), TrafficHours.volume(7.25), 0.0001, "wraps round midnight")
	assert_near(TrafficDensity.traffic(18.5), evening, 0.0001, "TrafficDensity reads the same table")
	# Smooth ramps: no jump bigger than 0.04 of the pool in six game minutes.
	var worst := 0.0
	for i in 240:
		var h := i * 0.1
		worst = maxf(worst, absf(TrafficHours.volume(h + 0.1) - TrafficHours.volume(h)))
	assert_true(worst <= 0.04, "no step in the curve (worst %.3f per 0.1 h)" % worst)
	assert_eq(TrafficHours.peakness(3.0), 0.0, "no peak at night")
	assert_near(TrafficHours.peakness(19.0), 1.0, 0.001, "the evening peak")
	return true


func test_the_mix_changes_with_the_hour() -> bool:
	for i in 48:
		var s := TrafficHours.role_shares(i * 0.5)
		var total := 0.0
		for r: StringName in s:
			total += s[r]
		if not assert_near(total, 1.0, 0.001, "shares add up at %.1f h" % (i * 0.5)):
			return false
	var night := TrafficHours.role_shares(3.0)
	var morning := TrafficHours.role_shares(9.0)
	var evening := TrafficHours.role_shares(18.5)
	assert_true(night[&"goods"] > morning[&"goods"] * 5.0, "goods carriers run at night (%.2f vs %.2f)" % [night[&"goods"], morning[&"goods"]])
	assert_true(night[&"taxi"] + night[&"auto"] + night[&"goods"] >= 0.6, "night is taxis, autos and goods carriers")
	for r: StringName in TrafficHours.ROLES:
		if r != &"bike":
			assert_true(morning[&"bike"] > morning[r] and evening[&"bike"] > evening[r], "two-wheelers dominate the peaks (vs %s)" % r)
	assert_true(night[&"bus"] < 0.05 and morning[&"bus"] >= 0.1, "buses by the schedule: few at night, many in the morning")
	var mix := AgentPresets.chennai_mix()
	var w := TrafficHours.kind_weights(mix, 3.0)
	var sum := 0.0
	for v in w:
		sum += v
	assert_near(sum, 1.0, 0.001, "per-look weights add up")
	for i in mix.size():
		if mix[i].name == &"goods_carrier":
			assert_true(w[i] > TrafficHours.kind_weights(mix, 9.0)[i] * 5.0, "a goods look is wanted far more at night")
		if mix[i].name == &"taxi":
			assert_eq(TrafficHours.role_of(mix[i]), &"taxi", "the taxi look is a taxi")
		if mix[i].name == &"share_auto":
			assert_eq(TrafficHours.role_of(mix[i]), &"auto", "a share auto is an auto")
	return true


func test_speed_and_road_weights_by_hour() -> bool:
	assert_true(TrafficHours.speed(&"residential", 3.0) > 1.1, "faster on empty night roads")
	assert_true(TrafficHours.speed(&"primary", 18.5) < 0.8, "main roads crawl at the evening peak")
	assert_near(TrafficHours.speed(&"residential", 18.5), 1.0, 0.001, "lanes keep their pace")
	assert_true(TrafficHours.road_bias(18.5) > TrafficHours.road_bias(3.0), "the main roads take more of the traffic at the peak")
	assert_true(TrafficHours.is_arterial("Anna Salai") and TrafficHours.is_arterial("Old Mahabalipuram Road"), "named arterials")
	assert_false(TrafficHours.is_arterial("Quiet Lane") or TrafficHours.is_arterial(""), "not a lane")
	var base := PackedFloat32Array([3.2, 1.0, 3.2])
	var art := PackedByteArray([0, 0, 1])
	var peak := TrafficHours.edge_weights(base, art, 18.5)
	var night := TrafficHours.edge_weights(base, art, 3.0)
	assert_true(peak[0] / peak[1] > night[0] / night[1], "main road against lane: %.1f at the peak, %.1f at night" % [peak[0] / peak[1], night[0] / night[1]])
	assert_true(peak[2] > peak[0] * 1.5 and night[2] == night[0], "an arterial is busier still, at the peak only")
	return true


## A straight two-way road and a pool with Chennai's mix: who is out follows the hour's mix.
func test_who_is_out_follows_the_hours_mix() -> bool:
	var g := RoadGraph.build([Town.road(1, &"primary", [Vector2(0, -1200), Vector2(0, 1200)], 14.0)], AiArea.vehicle_road)
	var s := AgentSystem.new(g, BOUNDS, AgentPresets.traffic(34, AgentPresets.chennai_mix()), 9)
	var pool: Dictionary[StringName, int] = {}
	for a in s.agents:
		var r := TrafficHours.role_of(s.kinds[a.kind])
		pool[r] = pool.get(r, 0) + 1
	s.set_kind_weights(TrafficHours.kind_weights(s.kinds, 3.0))
	s.set_active_count(8, true)
	s.populate(Vector2.ZERO)
	s.update(DT, PackedVector3Array(), Vector2.ZERO)
	var night := _roles_out(s)
	assert_eq(s.active_count(), 8, "eight out at night")
	assert_eq(night.get(&"goods", 0), mini(pool.get(&"goods", 0), 3), "the pool's goods carriers are out at night (%s)" % night)
	assert_true(night.get(&"bus", 0) <= 1, "at most one bus at night (%s)" % night)
	s.set_kind_weights(TrafficHours.kind_weights(s.kinds, 18.5))
	s.set_active_count(24, true)
	s.update(DT, PackedVector3Array(), Vector2.ZERO)
	var evening := _roles_out(s)
	assert_true(evening.get(&"bike", 0) >= 9, "two-wheelers fill the evening peak (%s)" % evening)
	assert_true(evening.get(&"goods", 0) <= 1, "few goods carriers in the evening rush (%s)" % evening)
	# Without weights the first ids are out, as before.
	var plain := AgentSystem.new(g, BOUNDS, AgentPresets.traffic(10, AgentPresets.chennai_mix()), 9)
	plain.set_active_count(4, true)
	plain.populate(Vector2.ZERO)
	plain.update(DT, PackedVector3Array(), Vector2.ZERO)
	for a in plain.agents:
		assert_eq(a.active, a.id < 4, "agent %d out only when its id is below the count" % a.id)
	return true


func _roles_out(s: AgentSystem) -> Dictionary[StringName, int]:
	var out: Dictionary[StringName, int] = {}
	for a in s.agents:
		if a.active:
			var r := TrafficHours.role_of(s.kinds[a.kind])
			out[r] = out.get(r, 0) + 1
	return out


func test_population_traffic_by_hour_and_the_rush_cheat() -> bool:
	var wanted: Dictionary[float, int] = {}
	for h: float in [3.0, 13.0, 18.5]:
		var p := AiPopulation.new(BOUNDS, 34, 34, AgentPresets.chennai_mix(), 5)
		p.adopt(Town.town(), Vector2(600, 0))
		for i in 6:
			p.step(DT, Vector2(600, 0), h, PackedVector3Array())
		wanted[h] = p.traffic.wanted_count()
	assert_true(wanted[3.0] < wanted[13.0] and wanted[13.0] < wanted[18.5], "fewer at night, more at midday, most at the evening peak (%s)" % wanted)
	var rush := AiPopulation.new(BOUNDS, 34, 34, AgentPresets.chennai_mix(), 5)
	rush.traffic_rush = true
	rush.adopt(Town.town(), Vector2(600, 0))
	for i in 6:
		rush.step(DT, Vector2(600, 0), 3.0, PackedVector3Array())
	assert_eq(rush.traffic.wanted_count(), wanted[18.5], "TRAFFICHIGH: the evening peak's volume at 03:00")
	rush.traffic_cap = 4
	rush.refresh_levels()
	rush.step(DT, Vector2(600, 0), 3.0, PackedVector3Array())
	assert_true(rush.traffic.wanted_count() <= 4, "a cap still holds (TRAFFICLOW: %d)" % rush.traffic.wanted_count())
	# A preset's cap is its peak: the hour scales below it (Low is not at its cap all day).
	var low: Dictionary[float, int] = {}
	for h: float in [3.0, 13.0, 18.5]:
		var p := AiPopulation.new(BOUNDS, 34, 34, AgentPresets.chennai_mix(), 5)
		p.traffic_cap = 18
		p.adopt(Town.town(), Vector2(600, 0))
		for i in 6:
			p.step(DT, Vector2(600, 0), h, PackedVector3Array())
		low[h] = p.traffic.wanted_count()
	assert_true(low[3.0] < low[13.0] and low[13.0] < low[18.5] and low[18.5] <= 18, "Low's traffic follows the hour under its cap (%s)" % low)
	return true


func test_presets_raise_people_more_on_high_and_keep_low_light() -> bool:
	var low := QualitySettings.values(QualitySettings.LOW)
	var mid := QualitySettings.values(QualitySettings.MEDIUM)
	var high := QualitySettings.values(QualitySettings.HIGH)
	# Before G-1061: walkers 14 / 24 / 34, figures 12 / 24 / 36, crowds at one density.
	assert_true(int(low["walkers"]) > 14 and int(low["walkers"]) <= 16, "Low: a few more walkers (%d)" % int(low["walkers"]))
	assert_true(int(low["figures"]) > 12 and int(low["figures"]) <= 14, "Low: a couple more figures drawn (%d)" % int(low["figures"]))
	assert_true(int(mid["walkers"]) - 24 > int(low["walkers"]) - 14, "Medium gains more walkers than Low")
	assert_true(int(high["walkers"]) - 34 >= int(mid["walkers"]) - 24, "High the most")
	assert_true(int(high["figures"]) - 36 >= int(low["figures"]) - 12, "and figures")
	assert_true(float(low["crowd"]) > 1.0 and float(low["crowd"]) <= 1.2, "Low crowds a little denser (%.2f)" % float(low["crowd"]))
	assert_true(float(low["crowd"]) < float(mid["crowd"]) and float(mid["crowd"]) < float(high["crowd"]), "crowd density rises Low → Medium → High")
	assert_true(float(high["crowd"]) <= CrowdField.MAX_DENSITY, "within what the spots are made for")
	assert_eq(int(high["walkers"]), CityLife.WALKER_POOL, "High uses the whole walker pool")
	assert_true(int(low["walkers"]) <= CityLife.WALKER_POOL, "caps stay below the pool")
	return true


func test_crowd_density_scales_the_crowds() -> bool:
	var counts: Array[int] = []
	for d: float in [1.0, 1.15, 1.7]:
		var field := CrowdField.new(Town.town().places)
		field.density = d
		counts.append(_settle(field, Vector2(-200, 0), 18.5))
	assert_true(counts[1] >= counts[0], "Low's density is at least the old crowd (%s)" % [counts])
	assert_true(counts[2] >= roundi(counts[0] * 1.4), "High's market is far busier (%s)" % [counts])
	var night := CrowdField.new(Town.town().places)
	night.density = 1.7
	assert_true(_settle(night, Vector2(-200, 0), 3.0) * 4 < counts[2], "and still thin at night")
	return true


func test_people_wait_at_bus_shelters_by_the_hour() -> bool:
	var area := Town.town()
	# A shelter on the north side of the secondary road at x = 300 (road 12 m wide, centre z = 0):
	# its middle 6 + 0.35 + 0.8 m off the centre line, open front (-Z of the model) to the road.
	var shelter := Vector3(300.0, -7.15, StreetFurniture.facing(Vector2(0, 1)))
	var field := CrowdField.new(area.places)
	field.density = 1.4
	field.stops = PackedVector3Array([shelter])
	var morning := _stop_people(field, Vector2(300, -8), 8.5)
	var small_hours := _stop_people(field, Vector2(300, -8), 2.5)
	assert_true(morning.size() >= 4, "people wait at the shelter in the morning rush (%d)" % morning.size())
	assert_true(small_hours.size() <= 1, "hardly anyone at 02:30 (%d)" % small_hours.size())
	var keys: Dictionary[int, bool] = {}
	for p in morning:
		assert_false(p.child or p.play, "adults only at a bus stop")
		assert_true(absf(p.pos.y) > 6.0 + 0.6, "off the carriageway (%.2f m from the centre line)" % absf(p.pos.y))
		assert_true(p.pos.distance_to(Vector2(shelter.x, shelter.y)) < 6.0, "at the shelter")
		assert_false(keys.has(p.key), "every waiting person has their own key")
		keys[p.key] = true
	var again := _stop_people(field, Vector2(300, -8), 8.5)
	assert_eq(again.size(), morning.size(), "the same people, step after step")
	return true


func _stop_people(field: CrowdField, at: Vector2, hour: float) -> Array[CrowdField.Person]:
	var out: Array[CrowdField.Person] = []
	for i in 12:
		out.clear()
		for p in field.people_near(at, hour, 0.0):
			if p.kind == &"bus_stop":
				out.append(p)
	return out


func _settle(field: CrowdField, at: Vector2, hour: float) -> int:
	var n := 0
	for i in 12:
		n = field.people_near(at, hour, 0.0).size()
	return n
