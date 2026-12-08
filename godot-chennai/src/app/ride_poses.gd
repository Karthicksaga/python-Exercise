class_name RidePoses
extends RefCounted
## The seated pose of a vehicle's driver for the person figures (G-261): the vehicles module's
## ride pose (`VehicleType.pose`, measured on the model) turned into the player module's
## `SeatPose`. The composition root does it because neither module may use the other.


## A new seat pose for `t`'s driver, hip joints `hip_height` above the figure's origin.
static func driver(t: VehicleType, hip_height: float) -> SeatPose:
	var p := t.pose
	var seat := SeatPose.driver(hip_height, p.lean, p.hand, p.foot, p.knees)
	# The body sinks into the cushion (G-1382); grips, pedals and wheel stay where they are.
	seat.sink = p.sink
	seat.hub = p.hub
	seat.steer_axis = p.steer_axis
	seat.steer_ratio = p.steer_ratio
	if t.leans:
		seat.ground_foot = ground_foot(t, Vehicle.REST_LEAN)
	return seat


## Where a stopped two-wheeler's rider puts the left ankle (G-1102), relative to the hip joints in
## the seat's frame: out beside the bike and a little ahead, on the road. The seat's frame is the
## bike's, resting `lean` onto that side (the player's bike; traffic stands upright), so the road
## there is d·sin(lean) higher.
static func ground_foot(t: VehicleType, lean: float) -> Vector3:
	var road := VehicleModel.settled_ground(t.spec) - t.driver.y
	return Vector3(-FOOT_OUT, road + ANKLE_ABOVE_ROAD + FOOT_OUT * sin(lean), -FOOT_AHEAD)


const FOOT_OUT := 0.32
const FOOT_AHEAD := 0.1
const ANKLE_ABOVE_ROAD := 0.08
