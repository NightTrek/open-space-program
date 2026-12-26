extends RefCounted
## Detached pilot-facing projection. Signed triples are pitch, roll, yaw
## (+X, +Y, -Z). The quaternion itself stays in the simulation's XYZ frame.
const F = preload("res://core/rigid/frame.gd")
const Aim = preload("res://core/attitude/aim.gd")
const Authority = preload("res://core/rigid/steering_authority.gd")
const Record = preload("res://core/attitude/record.gd")
const Steering = preload("res://core/attitude/steering.gd")


static func _panel(xyz: Array) -> Array:
	return [xyz[0], xyz[1], -xyz[2]]


static func undefined(mode: String) -> String:
	match mode:
		"target": return "Select another vehicle with a distinct position at this instant."
		"normal", "antinormal": return "The current motion defines no orbital plane."
		"prograde", "retrograde": return "Velocity is zero in this primary's frame."
	return "The current position defines no heading."


static func label(s: Dictionary, bank: Authority, error: Dictionary, input: Dictionary) -> String:
	if not bank.available():
		return "No steering authority"
	if s.wheel_saturated:
		return "Wheel limit"
	if input.limited:
		return "Torque limited"
	if F.norm(error.turn) < 1e-4 and F.norm(error.rates) < 1e-4:
		return "Tracking"
	return "Turning"


static func view(craft, run: Dictionary, target: Dictionary, status: String, reason: String) -> Dictionary:
	var notices: Array[String] = []
	var out := {"active": not run.is_empty(), "mode": run.get("mode", ""), "reason": reason,
		"status": status, "target_id": run.get("target_id", 0), "goal_q": [],
		"pointing_deg": 0.0, "error_deg": 0.0, "pitch_deg": 0.0, "roll_deg": 0.0, "yaw_deg": 0.0,
		"rate_dps": F.ZERO, "error_dps": F.ZERO, "positive_nm": F.ZERO, "negative_nm": F.ZERO,
		"request_nm": F.ZERO, "command_nm": F.ZERO, "bias_nm": F.ZERO, "wheel_nm": 0.0, "wheel_nms": F.ZERO,
		"wheel_capacity_nms": 0.0, "gimbal_nm": 0.0, "jet_count": 0, "jet_fuel_kg": 0.0,
		"authority_changed": run.get("changed", false), "saturated": false, "limited": false,
		"notices": notices, "roll_lock": run.get("roll_lock", true), "roll_offset_deg": run.get("roll_deg", 0.0),
		"jets": run.get("jets", false), "used_kg": 0.0}
	if not craft or craft.state.is_empty():
		return out.duplicate(true)
	var s: Dictionary = craft.state
	var dt := Record.stride(s) / float(s.hz)
	var bank := Authority.new(craft, out.jets, dt)
	out.rate_dps = _panel(F.scale(s.angular_rps, 180.0 / PI))
	out.bias_nm = _panel(bank.bias)
	out.positive_nm = [bank.positive[0], bank.positive[1], -bank.negative[2]]
	out.negative_nm = [bank.negative[0], bank.negative[1], -bank.positive[2]]
	out.wheel_nm = bank.wheel_nm
	out.wheel_nms = _panel(s.wheel_nms)
	out.wheel_capacity_nms = bank.wheel_capacity
	out.saturated = s.wheel_saturated
	out.gimbal_nm = bank.gimbal_nm
	out.jet_count = bank.jet_count
	out.jet_fuel_kg = bank.jet_fuel_kg
	if not bank.available():
		notices.append("No steering torque is available from the selected actuators.")
	if bank.jet_count and bank.jet_fuel_kg == 0.0:
		notices.append("The lit jets cannot reach any propellant.")
	if out.jets and not bank.jet_count:
		notices.append("There are no lit monopropellant jets.")
	if out.saturated:
		notices.append("A reaction wheel has reached its momentum capacity.")
	if not run:
		return out.duplicate(true)
	out.authority_changed = run.changed or bank.signature != run.signature
	if out.authority_changed:
		notices.append("Steering hardware or its available power changed after engagement.")
	out.used_kg = run.past_kg + (s.burned_kg - run.anchor_kg)
	var goal := Aim.goal(s, run, target)
	if not goal:
		out.reason = undefined(run.mode)
		out.status = "Heading unavailable"
		return out.duplicate(true)
	var error := Aim.error(s, goal, run.roll_lock)
	var input := Steering.solve(s, error, bank, dt)
	out.goal_q = goal.goal_q
	out.pointing_deg = rad_to_deg(error.pointing)
	out.error_deg = rad_to_deg(F.norm(error.turn))
	out.pitch_deg = rad_to_deg(error.turn[0])
	out.roll_deg = rad_to_deg(error.turn[1])
	out.yaw_deg = -rad_to_deg(error.turn[2])
	out.error_dps = _panel(F.scale(error.rates, 180.0 / PI))
	out.request_nm = _panel(input.request)
	out.command_nm = _panel(input.command)
	out.limited = input.limited
	out.status = label(s, bank, error, input)
	return out.duplicate(true)
