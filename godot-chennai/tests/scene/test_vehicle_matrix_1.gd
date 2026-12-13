extends "res://tests/support/vehicle_matrix_case.gd"
## One share of the vehicles (`vehicle_matrix_case.gd`).


func test_vehicles_share_1() -> bool:
	await run_share(1)
	return true
