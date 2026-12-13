extends TestCase
## Vehicle body health (G-990, the owner's playtest of 4 Dec 2026): each kind absorbs 5-10 real
## hits, dents, smokes, its bonnet catches fire, then it explodes or burns out and the wreck fades.

const STEP := 1.0 / 60.0


## Hits at the reference severity until `stage` is reached.
static func _hits_to(d: VehicleType.Durability, stage: VehicleHealth.Stage) -> int:
	var h := VehicleHealth.new(d)
	for n in range(1, 60):
		h.hit(VehicleHealth.REFERENCE_KMH)
		if h.stage() >= stage:
			return n
	return -1


func test_hits_to_flames_per_kind_follow_the_data() -> bool:
	var seen: Dictionary[StringName, int] = {}
	for k in VehicleCatalog.kinds():
		var d := VehicleCatalog.type(k).durability
		var flames := _hits_to(d, VehicleHealth.Stage.BURNING)
		seen[k] = flames
		assert_eq(flames, roundi(d.hits), "%s burns on hit %d" % [k, roundi(d.hits)])
		assert_true(flames >= 5 and flames <= 10, "%s absorbs 5-10 hits (%d)" % [k, flames])
		var dented := _hits_to(d, VehicleHealth.Stage.DENTED)
		var smoking := _hits_to(d, VehicleHealth.Stage.SMOKING)
		assert_eq(dented, 1, "%s dented by its first real hit" % k)
		assert_true(smoking > dented and smoking < flames, "%s smokes before it burns (%d < %d)" % [k, smoking, flames])
	assert_true(seen[&"bike"] < seen[&"car"], "a bike is weaker than a hatchback")
	assert_true(seen[&"auto"] < seen[&"car"], "an auto is weaker than a hatchback")
	assert_true(seen[&"suv"] > seen[&"car"], "an SUV is stronger")
	assert_true(seen[&"bus"] > seen[&"suv"], "a bus is the strongest")
	return true


func test_variants_override_their_kind() -> bool:
	assert_eq(_hits_to(VehicleCatalog.variant(&"goods_carrier").type.durability, VehicleHealth.Stage.BURNING), 8, "a goods carrier takes eight")
	assert_eq(_hits_to(VehicleCatalog.variant(&"police").type.durability, VehicleHealth.Stage.BURNING), 8, "a police car takes eight")
	assert_eq(_hits_to(VehicleCatalog.variant(&"sport_bike").type.durability, VehicleHealth.Stage.BURNING), 5, "a sport bike five, the fewest")
	assert_eq(VehicleCatalog.variant(&"sport_bike").type.durability.burn_seconds, 6.0, "and it burns out quickest")
	assert_eq(_hits_to(VehicleCatalog.variant(&"hatchback").type.durability, VehicleHealth.Stage.BURNING), 7, "the plain hatchback keeps its kind's seven")
	assert_eq(VehicleCatalog.variant(&"electric_suv").type.durability.burn_seconds, 12.0, "an electric SUV burns longer")
	return true


func test_harder_hits_count_for_more_and_taps_for_nothing() -> bool:
	var d := VehicleCatalog.type(&"car").durability
	assert_eq(VehicleHealth.damage_for(d, 6.0), 0.0, "a parking tap does nothing")
	var ref := VehicleHealth.damage_for(d, VehicleHealth.REFERENCE_KMH)
	assert_near(ref, 75.0 / 7.0, 0.001, "a reference hit")
	assert_true(VehicleHealth.damage_for(d, 70.0) > 2.5 * ref, "twice the speed, four times the damage")
	assert_true(VehicleHealth.damage_for(d, 15.0) < 0.35 * ref, "a soft hit counts for little")
	var h := VehicleHealth.new(d)
	h.hit(110.0)
	assert_eq(h.stage(), VehicleHealth.Stage.BURNING, "a crash at 110 km/h sets the bonnet alight at once")
	return true


func test_fire_burns_down_then_explodes_or_burns_out() -> bool:
	for k: StringName in [&"car", &"bike", &"bus"]:
		var d := VehicleCatalog.type(k).durability
		var h := VehicleHealth.new(d)
		for n in roundi(d.hits):
			h.hit(VehicleHealth.REFERENCE_KMH)
		var events := h.consume_events()
		assert_eq(events, [&"dented", &"smoking", &"ignited"] as Array[StringName], "%s: events in order" % k)
		var t := 0.0
		while h.stage() == VehicleHealth.Stage.BURNING and t < 60.0:
			h.step(STEP)
			t += STEP
		assert_near(t, d.burn_seconds, 0.1, "%s burns %.0f s" % [k, d.burn_seconds])
		var end := h.consume_events()
		assert_eq(end, [&"exploded" if d.explodes else &"burned_out"] as Array[StringName], "%s ends right" % k)
		assert_eq(h.exploded, d.explodes, "%s exploded flag" % k)
		assert_false(h.drivable(), "%s: a wreck does not drive" % k)
		assert_eq(h.look(), 3, "%s: charred" % k)
	assert_true(VehicleCatalog.type(&"car").durability.explodes, "a car explodes")
	assert_false(VehicleCatalog.type(&"bike").durability.explodes, "a bike burns out")
	return true


## A burned-out wreck (a motorbike's: it does not explode) smoulders, stands and fades. Until G-1322
## this was a car's; an exploded car is now gone at once (the owner, 7 Dec 2026: "the car should blast
## and it should disappear"), tested in `test_vehicle_blast_rules`, so the stand-and-fade is the bike's.
func test_wreck_smoulders_stays_then_fades_once() -> bool:
	var h := VehicleHealth.new(VehicleCatalog.type(&"bike").durability)
	h.hit(200.0)
	h.hit(200.0)
	assert_eq(h.stage(), VehicleHealth.Stage.WRECK, "two huge hits finish it")
	assert_false(h.exploded, "burned out, not blown up")
	h.consume_events()
	assert_eq(h.hit(50.0), 0.0, "a wreck takes nothing more")
	var t := 0.0
	var faded := 0
	var smoulder_end := -1.0
	while t < VehicleHealth.WRECK_STAY + VehicleHealth.FADE_TIME + 3.0:
		h.step(STEP)
		t += STEP
		if smoulder_end < 0.0 and not h.smouldering():
			smoulder_end = t
		faded += h.consume_events().count(&"faded")
	assert_near(smoulder_end, VehicleHealth.SMOULDER, 0.05, "smoulders a while")
	assert_eq(faded, 1, "fades once")
	assert_eq(h.fade(), 1.0, "gone")
	h.repair()
	assert_eq(h.stage(), VehicleHealth.Stage.CLEAN, "repaired to new")
	assert_eq(h.share(), 1.0, "full health")
	return true
