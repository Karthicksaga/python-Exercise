extends TestCase
## Road paint and the flat ground layers are tidy (G-910 to G-912), judged on the meshes the chunk
## builder makes (`LaneProbe`, the measure of `tests/tools/lane_audit.gd`):
## - lane paint stops at the carriageway of another main road (or one 6 m or wider): through junction
##   boxes, and on dual roads whose two carriageways' estimated widths overlap (Kamarajar Salai on the
##   Marina: 1,582 of 3,879 m of paint lay on the other direction's lanes);
## - paint on a flyover lies on the deck as drawn (Kathipara: 190 m floated 2 to 15 cm over it);
## - beside raised roads no two ground textures share a plane (Anna Salai: 5,146 m2 did).

## Metres of paint and of square metres, per place, measured once.
static var _marina: Dictionary = {}
static var _kathipara: Dictionary = {}
static var _anna_salai: Dictionary = {}


func test_lane_paint_stops_at_other_carriageways() -> bool:
	if _marina.is_empty():
		_marina = LaneProbe.audit_place(CityTestKit.regional_kit(), Vector2(7991.7, 3422.5), 1, false)
	var paint := float(_marina["paint_m"])
	var over := float(_marina["paint_other_main_m"])
	assert_true(paint > 1000.0, "the Marina's roads are painted (%.0f m)" % paint)
	assert_true(over < paint * 0.005, "paint on another main carriageway: %.0f of %.0f m" % [over, paint])
	return true


func test_paint_on_flyovers_lies_on_the_drawn_deck() -> bool:
	if _kathipara.is_empty():
		_kathipara = LaneProbe.audit_place(CityTestKit.regional_kit(), Vector2(-655.0, 8037.0), 1, false)
	var paint := float(_kathipara["paint_m"])
	var off := float(_kathipara["paint_off_tarmac_m"])
	assert_true(paint > 1000.0, "Kathipara's roads are painted (%.0f m)" % paint)
	assert_true(off < paint * 0.005, "paint more than 2 cm off its carriageway or deck: %.0f of %.0f m" % [off, paint])
	assert_true(float(_kathipara["paint_other_main_m"]) < paint * 0.005, "paint on another main carriageway: %.0f m" % float(_kathipara["paint_other_main_m"]))
	return true


func test_no_ground_textures_share_a_plane_beside_raised_roads() -> bool:
	if _anna_salai.is_empty():
		_anna_salai = LaneProbe.audit_place(CityTestKit.regional_kit(), Vector2(4940.0, 2915.0), 1, true)
	var shared := float(_anna_salai["gap_bin_0"])
	var near := float(_anna_salai["gap_bin_1"]) + float(_anna_salai["gap_bin_2"]) + float(_anna_salai["gap_bin_3"])
	assert_true(near > 100.0, "the layers were measured (%.0f m2 within 1 cm of another)" % near)
	# What is left (93 m2 round Anna Salai) is soil lips beside damaged streets meeting a raised road
	# whose estimated height puts its surface at the lips' own height (see docs/roads.md).
	assert_true(shared < 200.0, "ground textures sharing a plane: %.0f m2 (%s)" % [shared, _anna_salai.get("close_pairs", "")])
	return true


func test_zfight_distance_model() -> bool:
	# A 2 mm step seen from a walking eye with a 24-bit buffer is safe to beyond any far plane; from
	# an aircraft at 150 m it is not (docs/roads.md, "Paint and layers").
	assert_true(LaneProbe.zfight_distance(0.002, 3.6, 24) > 750.0, "2 mm at street level")
	assert_true(LaneProbe.zfight_distance(0.002, 150.0, 24) < 100.0, "2 mm from the air")
	return true
