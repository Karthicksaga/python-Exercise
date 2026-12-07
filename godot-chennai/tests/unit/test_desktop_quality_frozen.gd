extends TestCase
## Desktop keeps full quality (owner, 7 Dec 2026; AGENTS.md "Mobile optimizations never change
## desktop"): every phone optimisation is scoped to Low/Medium or Android. This pins the High level
## exactly as it was on 6 Dec 2026 (commit 8fc58a8d) and the desktop defaults. A change here needs a
## reason and the owner's approval, not a new expectation.

## `QualitySettings.TABLE[HIGH]` at 8fc58a8d, every key.
const HIGH_AT_6_DEC: Dictionary = {
	"scale": 1.0, "scale_mode": QualitySettings.BILINEAR, "msaa": 1,
	"shadows": true, "shadow_size": 2048, "shadow_distance": 60.0, "soft_shadows": true, "vertex_lighting": false,
	"load_distance": 260.0, "unload_distance": 340.0, "near_distance": 120.0,
	"fog_far": 340.0, "camera_far": 750.0,
	"traffic": 34, "walkers": 44, "figures": 44, "crowd": 1.7, "driver_reach": 45.0, "rider_reach": 95.0,
	"rain": 1.0, "title_rain_layers": 2, "water_detail": true, "ground_detail": true,
	"lod_threshold": 1.0, "landmark_range": 1.0, "aniso": 2,
	"max_fps": 60, "physics_steps": 5, "workers": 3, "street_lights": 6, "ai_patience": 2,
	"animate_reach": 45.0, "npc_shadow": 18.0, "parked_reach": 200.0, "prop_shadows": true,
	"fighters": 18, "crews": 2, "police_cars": 5, "police_foot": 10,
	"tree_density": 1.0, "scrub_density": 1.0, "tree_lod0": 45.0, "tree_lod1": 140.0, "tree_far": 340.0, "tree_sway": true, "tree_shadows": true, "tree_species": 7, "under_species": 3,
	"hit_puffs": 8, "motion_blur": true, "glow": true, "mirror": 2,
	"clouds": 2, "lens": 2, "wide_glow": true, "sky_reflections": true, "shadow_splits": 2, "clearcoat": true, "screen_space": true,
}
## Keys added to the levels after 6 Dec, with the value that keeps High as it was (a key a later
## change adds goes here, with its "as before" value).
const HIGH_NEW_KEYS_AS_BEFORE: Dictionary = {
	"city_shadows": true,
	"physics_hz": 60,
	"haze_begin": 0.0, "haze_end": 0.0, "ground_lite": false, "hud_every": 1,
	"anim_near": 0.0, "anim_mid_every": 1, "anim_far_every": 3, "swing_near": 1000000.0,
	# Fire and blast budgets (G-1324, added 7 Dec for new effects): High's full budget, pinned so a
	# phone cut never reaches desktop.
	"fire_sets": 4, "fire_smoke": 12, "blasts": 3, "blast_sprites": 6, "debris": 16, "fire_light": true,
}


func test_the_high_level_is_exactly_as_on_6_december() -> bool:
	var high := QualitySettings.TABLE[QualitySettings.HIGH] as Dictionary
	for k: String in HIGH_AT_6_DEC:
		assert_true(high.has(k), "High still has %s" % k)
		if high.has(k):
			assert_eq(high[k], HIGH_AT_6_DEC[k], "High %s as on 6 Dec" % k)
	for k: Variant in high.keys():
		if HIGH_AT_6_DEC.has(k):
			continue
		assert_true(HIGH_NEW_KEYS_AS_BEFORE.has(k), "a new key on High (%s) must be listed with its as-before value" % k)
		if HIGH_NEW_KEYS_AS_BEFORE.has(k):
			assert_eq(high[k], HIGH_NEW_KEYS_AS_BEFORE[k], "new High key %s keeps desktop as before" % k)
	return true


func test_desktop_defaults_are_unchanged() -> bool:
	assert_eq(str(ProjectSettings.get_setting("rendering/renderer/rendering_method")), "mobile", "the project's renderer")
	assert_eq(int(ProjectSettings.get_setting("rendering/anti_aliasing/quality/msaa_3d")), 1, "the project's MSAA (High's 2x)")
	assert_eq(int(ProjectSettings.get_setting("physics/common/physics_ticks_per_second", 60)), 60, "60 physics steps a second (G-2)")
	assert_eq(int(ProjectSettings.get_setting("physics/common/max_physics_steps_per_frame")), 5, "five catch-up steps, as the Three.js GameLoop")
	# Desktop GPUs start at High; a chosen-nothing GraphicsChoices leaves the level as it is.
	assert_eq(int(QualitySettings.detect("NVIDIA GeForce RTX 3060", 16 * 1024 * 1024 * 1024, 1920 * 1080)[0]), QualitySettings.HIGH, "a desktop GPU starts at High")
	assert_eq(int(QualitySettings.detect("Intel(R) UHD Graphics 630", 16 * 1024 * 1024 * 1024, 1920 * 1080)[0]), QualitySettings.HIGH, "an integrated desktop GPU too")
	var g := GraphicsChoices.new()
	var high := QualitySettings.values(QualitySettings.HIGH)
	assert_eq(g.apply_to(high.duplicate()), high, "no player choice: High exactly as the table says")
	return true
