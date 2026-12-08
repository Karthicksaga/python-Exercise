extends TestCase
## 30 Hz physics on Low and Medium (G-1266): the tyre's sideways grip is per second, not per step, so a
## vehicle grips the same at 30 and 60 steps a second; High and desktop keep 60 Hz exactly.


func test_side_grip_is_the_same_per_second_at_any_rate() -> bool:
	assert_eq(RaycastVehicle.side_damping(1.0 / 60.0), RaycastVehicle.SIDE_CONTACT_DAMPING, "60 Hz: exactly as before")
	var two_steps := 1.0 - pow(1.0 - RaycastVehicle.SIDE_CONTACT_DAMPING, 2.0)
	assert_near(RaycastVehicle.side_damping(1.0 / 30.0), two_steps, 0.0001, "one 30 Hz step removes what two 60 Hz steps did")
	var after_60 := pow(1.0 - RaycastVehicle.side_damping(1.0 / 60.0), 60.0)
	var after_30 := pow(1.0 - RaycastVehicle.side_damping(1.0 / 30.0), 30.0)
	assert_near(after_30, after_60, 0.0001, "the sideways speed left after one second is the same")
	return true


func test_only_low_and_medium_step_at_30() -> bool:
	assert_eq(int(QualitySettings.values(QualitySettings.LOW)["physics_hz"]), 30, "Low: 30 steps a second")
	assert_eq(int(QualitySettings.values(QualitySettings.MEDIUM)["physics_hz"]), 30, "Medium too")
	assert_eq(int(QualitySettings.values(QualitySettings.HIGH)["physics_hz"]), 60, "High: 60, as on desktop")
	return true
