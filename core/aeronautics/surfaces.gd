extends RefCounted
## Invert the response measured on the live geometry. Actuator demand
## takes the same path through the solver as a pilot's manual controls.
const Craft = preload("res://core/rigid/craft.gd")
const F = Craft.F
const AXES := [Vector3.RIGHT, Vector3.UP, Vector3.BACK]
const PROBE := 0.18

var _craft: Craft
var _s: Dictionary
var _air: Dictionary
var _propulsion: Dictionary
var _steerable := false
var _fixed := Vector3.ZERO
var neutral: Vector3
var columns: Basis


func _init(craft: Craft, air: Dictionary, flap: float, gear: float) -> void:
	_craft = craft
	_s = craft.state.duplicate()
	_s.controls = craft.state.controls.duplicate()
	_s.controls.flap = flap
	_s.controls.gear = gear
	_air = air
	_propulsion = craft._demand(air)
	for g in _propulsion.values():
		for m in g.motors:
			_steerable = _steerable or m.a.d.engine.gimbal_rad > 0.0
	if not _steerable:
		_fixed = _motor(Vector3.ZERO)
	neutral = moment(Vector3.ZERO)
	for i in 3:
		columns[i] = (moment(AXES[i] * PROBE) - neutral) / PROBE


func _motor(axis: Vector3) -> Vector3:
	if not _propulsion:
		return Vector3.ZERO
	var burn := Craft.Propulsion.fire(_propulsion, _craft._mass, axis, 0.0)
	return F.vector(burn.torque)


func moment(axis: Vector3) -> Vector3:
	var aero := Craft.Airframe.forces(_craft._layout.members, _craft._mass, _s, _air, axis, 0.0)
	var moment_nm: Vector3 = aero.torque + (_motor(axis) if _steerable else _fixed)
	if _craft._layout.wheels:
		var wheel := Craft.Wheels.drive(_craft._layout.wheels, axis, 0.0)
		moment_nm += F.vector(wheel.torque)
	return moment_nm


func authority() -> Dictionary:
	var positive := []
	var negative := []
	for i in 3:
		var sign_axis := -1.0 if i == 2 else 1.0
		var axis: Vector3 = AXES[i] * sign_axis
		positive.append((moment(axis) - neutral).dot(axis))
		negative.append((moment(-axis) - neutral).dot(axis))
	return {"positive_nm": positive, "negative_nm": negative,
		"neutral_nm": [neutral.x, neutral.y, -neutral.z]}


func _allocate(request: Vector3) -> Vector3:
	var demand := request - neutral
	var scale := columns.x.length() * columns.y.length() * columns.z.length()
	if absf(columns.determinant()) > 1e-6 * scale:
		return columns.inverse() * demand
	# A missing or collinear surface leaves a least-squares approximation.
	var stick := Vector3.ZERO
	for _pass in 3:
		for i in 3:
			var axis := columns[i]
			var d := axis.length_squared()
			if d == 0.0:
				continue
			var delta := clampf(stick[i] + demand.dot(axis) / d, -1.0, 1.0) - stick[i]
			demand -= axis * delta
			stick[i] += delta
	return stick


func steer(data: Dictionary, pitch: float, bank: float, dt: float, align: bool) -> Vector3:
	var phi: float = data.bank
	var theta: float = data.pitch
	var speed: float = data.airspeed_mps
	var curve := 0.0
	if speed > 0.0 and not data.on_ground:
		curve = data.lift_n * sin(phi) / (_s.mass_kg * speed)
	var kp := minf(1.9, 0.3 / dt)
	var pitch_rate: float = kp * (pitch - theta)
	var roll_rate := kp * wrapf(bank - phi, -PI, PI)
	# Crab into the wind in flight, then align the rolling gear with
	# the runway through the deflection of the actual rudder.
	var yaw_rate: float = 1.5 * (data.nose if align else -data.beta)
	var rates := [
		cos(phi) * pitch_rate + curve * cos(theta) * sin(phi),
		roll_rate - curve * sin(theta),
		sin(phi) * pitch_rate - curve * cos(theta) * cos(phi) + yaw_rate]
	var accel := F.scale(F.add(rates, data.omega, -1.0), minf(6.5, 0.8 / dt))
	var tensor: Array = _s.inertia_kg_m2
	var h := F.add(F.apply(tensor, _s.angular_rps), _s.wheel_nms)
	var request := F.add(F.apply(tensor, accel), F.cross(_s.angular_rps, h))
	return _allocate(F.vector(request)).clampf(-1.0, 1.0)


static func apply(craft: Craft, input: Dictionary) -> bool:
	var s := craft.state
	var controls: Dictionary = s.controls.duplicate()
	controls.merge(input, true)
	if not Craft._controls_valid(controls):
		return false
	# A single atomic control change avoids rebuilding air and motor
	# readouts seven times before the very same physical tick.
	if s.secured and controls.throttle > 0.0:
		craft.command("throttle", controls.throttle)
	if s.controls != controls:
		s.controls = controls
		s.coast = {}
	return true
