extends RefCounted
## Compact checkpoint validation. Only stationary records may serve as
## journey origins. Active plans are recalculated from one such record.

const Paths = preload("res://core/routes/paths.gd")
const Vehicle = preload("res://core/flight/vehicle.gd")


static func number(value: Variant) -> bool:
	return (value is float or value is int) and is_finite(value)


static func close(a: float, b: float, tolerance := 1.0e-7) -> bool:
	return absf(a - b) <= tolerance


# Godot's nested dictionary equality distinguishes an integer from the same
# number parsed from JSON. Compare each scalar using its semantic type.
static func same_design(a: Variant, b: Variant) -> bool:
	if number(a):
		return number(b) and float(a) == float(b)
	if typeof(a) != typeof(b):
		return false
	if a is Dictionary or a is Array:
		if a.size() != b.size():
			return false
		for key in (a.keys() if a is Dictionary else range(a.size())):
			if a is Dictionary and not b.has(key):
				return false
			if not same_design(a[key], b[key]):
				return false
		return true
	return a == b


static func same_vehicle(a: Dictionary, b: Dictionary) -> bool:
	if a.stage != b.stage or not same_design(a.design, b.design):
		return false
	for key in ["stage_fuel_kg", "mass_kg", "fuel_kg", "burned_kg", "dropped_kg"]:
		if not close(a[key], b[key]):
			return false
	var timing: float = (a.tick - b.tick) + (a.partial_tick - b.partial_tick)
	return absf(timing) < 0.00001


static func pose_matches(physical: Dictionary, pose: Dictionary) -> bool:
	var current := Paths.polar(Vehicle.RADIUS + physical.altitude_m,
		physical.angle_rad, physical.vertical_mps, physical.horizontal_mps)
	for k in ["x_m", "y_m", "vx_mps", "vy_mps"]:
		var tolerance := 0.001 if k in ["x_m", "y_m"] else 0.000001
		if not close(current[k], pose[k], tolerance):
			return false
	return true


static func stationary(status: Variant, ship: Vehicle, epoch: float) -> bool:
	if not status is Dictionary:
		return false
	if status.get("phase") not in ["idle", "parking", "surface"]:
		return false
	if status.get("body") not in ["vela", "skein", "orra"] or not status.get("leg") is String:
		return false
	for k in ["clock_s", "home_radius_m", "clock_offset_s", "surface_angle"]:
		if not number(status.get(k)):
			return false
	if status.clock_s < 0.0 or (status.clock_s > epoch and not close(status.clock_s, epoch)) or status.home_radius_m < 0.0:
		return false
	if not status.get("lander") is Dictionary or not status.get("park") is Dictionary:
		return false
	var lander: Dictionary = status.lander
	if not lander.is_empty():
		for k in ["dry_kg", "fuel_kg", "cargo_kg", "start_fuel_kg", "spent_kg"]:
			if not number(lander.get(k)) or lander[k] < 0.0:
				return false
		if not close(lander.start_fuel_kg, lander.spent_kg + lander.fuel_kg):
			return false
		if lander.dry_kg <= lander.cargo_kg or not is_finite(lander.dry_kg + lander.fuel_kg):
			return false
		if not lander.get("attached") is bool or lander.attached != (status.phase != "surface"):
			return false
		if lander.attached and ship.state.design.payload_kg <= lander.dry_kg + lander.fuel_kg:
			return false
	elif status.phase == "surface":
		return false
	var park: Dictionary = status.park
	if status.phase == "idle" and park.is_empty():
		return status.body == "vela" and status.leg == "" and status.home_radius_m == 0.0
	for k in ["radius_m", "angle_rad", "epoch_s"]:
		if not number(park.get(k)):
			return false
	if not park.get("primary") is String or park.primary != status.body or (park.epoch_s > status.clock_s and not close(park.epoch_s, status.clock_s)):
		return false
	if park.epoch_s < 0.0 or status.home_radius_m < Vehicle.RADIUS + Vehicle.ATMOSPHERE_M:
		return false
	if status.phase == "idle":
		return status.body == "vela" and park.radius_m == status.home_radius_m and status.leg == "parking"
	if status.body == "vela" or not close(epoch, status.clock_s):
		return false
	if status.phase == "surface" and status.body != "skein":
		return false
	if status.phase != status.leg or park.radius_m != Paths.PARKING_M[status.body]:
		return false
	var elapsed: float = (ship.state.tick + ship.state.partial_tick) * Vehicle.DT
	if not close(elapsed, epoch + status.clock_offset_s):
		return false
	return pose_matches(ship.state, Paths.parked(park, epoch, "vela"))


static func valid_command(cmd: Variant) -> bool:
	if not cmd is Array or cmd.is_empty() or not cmd[0] is String:
		return false
	var sizes := {"skein": 3, "orra": 3, "vela": 3, "descent": 3, "ascent": 9}
	if cmd.size() != sizes.get(cmd[0], 0) and not (cmd[0] == "vela" and cmd.size() == 4):
		return false
	for i in range(1, cmd.size()):
		if not number(cmd[i]):
			return false
	if cmd[0] in ["skein", "orra", "vela"] and (cmd[2] < 0 or int(cmd[2]) != cmd[2]):
		return false
	return true
