extends RefCounted
## Guidance requests body forces and moments. Only installed actuators
## can produce them. All commands are with respect to the moving receiver.
const Ports = preload("res://core/berthing/ports.gd")
const Drive = preload("res://core/berthing/drive.gd")
const Craft = preload("res://core/rigid/craft.gd")
const F = Craft.F


static func _manual(bank: Dictionary, local: Dictionary, controls: Dictionary) -> Dictionary:
	var force := F.ZERO
	for axis in [["right", Ports.X], ["forward", Ports.Y], ["up", Ports.Z]]:
		var value: float = controls[axis[0]]
		if value == 0.0:
			continue
		var direction := F.scale(F.rotate(local.rotation, axis[1]), signf(value))
		force = F.add(force, direction, absf(value) * Drive.authority(bank, direction))
	var turn := [controls.pitch, controls.roll, -controls.yaw]
	var authority: float = bank.wheel_nm
	if authority == 0.0:
		for jet in bank.jets:
			authority += jet.n * F.norm(jet.arm)
	var solution := Drive.allocate(bank, force, F.scale(turn, authority))
	return {"valves": solution.valves, "turn": turn}


static func _moment(s: Dictionary, desired: Array, target: Dictionary, tune: Dictionary) -> Array:
	var inverse := F.conjugate(s.attitude_q)
	var error := Ports.angle_vector(Ports.compose(inverse, desired))
	var relative := F.add(s.angular_rps, F.rotate(inverse, target.angular_rps), -1.0)
	var gain: float = 1.0 / tune.turn_s
	var acceleration := F.add(F.scale(error, gain * gain), relative, -2.0 * gain)
	var spin := F.add(F.apply(s.inertia_kg_m2, s.angular_rps), s.wheel_nms)
	return F.add(F.apply(s.inertia_kg_m2, acceleration), F.cross(s.angular_rps, spin))


static func _force(s: Dictionary, bank: Dictionary, v: Dictionary, input: Dictionary, desired: Array) -> Array:
	var b: Dictionary = v.b
	var goal_arm := F.rotate(desired, F.add(input.port.position_m, s.com_m, -1.0))
	var d := F.add(s.position_m, b.position_m, -1.0)
	var error := F.add(d, goal_arm)
	var drift := F.add(F.add(s.velocity_mps, b.velocity_mps, -1.0), F.cross(b.angular_rps, d), -1.0)
	var axes := [F.scale(b.right, -1.0), b.normal, b.up]
	var tune: Dictionary = input.tune
	var aim := [0.0, input.hold_m, 0.0]
	var contact_speed := 0.0
	if input.mode == "guide":
		# Leave an axial margin while correcting lateral and pointing errors.
		var rim: float = maxf(v.a.radius_m, v.b.radius_m)
		var mismatch: float = v.lateral_m + rim * deg_to_rad(v.alignment_deg)
		aim[1] = maxf(0.0, mismatch - v.capture_m * 0.35) * 2.0
		contact_speed = tune.arrival_mps if aim[1] == 0.0 else 0.0
		if input.detour != 0.0:
			var clear: float = 2.0 * (v.a.radius_m + v.b.radius_m)
			aim = [input.detour * clear, clear * 2.0, 0.0]
			if v.gap_m < 0 and absf(v.right_m) < clear * 0.9:
				aim[1] = v.gap_m
			contact_speed = 0.0
	var inverse := F.conjugate(s.attitude_q)
	var result := F.ZERO
	for i in 3:
		var x: float = F.dot(error, axes[i]) - aim[i]
		var speed := F.dot(drift, axes[i])
		var axis := F.rotate(inverse, axes[i])
		var command := 0.0
		if input.mode != "brake":
			var sign_x := signf(x)
			var brake: float = Drive.authority(bank, F.scale(axis, sign_x)) / s.mass_kg
			var touch := contact_speed if i == 1 else 0.0
			var stop := sqrt(touch * touch + 2.0 * tune.braking_fraction * brake * absf(x))
			command = -sign_x * minf(stop, absf(x) / tune.position_s + touch)
		result = F.add(result, axis, (command - speed) * s.mass_kg / tune.velocity_s)
	# Translate with the target instead of cancelling its orbital acceleration.
	var to_center := F.add(d, b.arm)
	var centrifugal := F.cross(b.angular_rps, F.cross(b.angular_rps, to_center))
	var gravity: Array = b.acceleration_mps2 if b.has("acceleration_mps2") else \
		Craft.O.gravity(F.add(b.position_m, b.arm, -1.0), s.environment.mu)
	var correction := F.add(F.add(centrifugal, gravity), Craft.O.gravity(s.position_m, s.environment.mu), -1.0)
	return F.add(result, F.rotate(inverse, correction), s.mass_kg)


static func solve(body: Craft, v: Dictionary, input: Dictionary) -> Dictionary:
	var bank := Drive.capability(body)
	if input.mode == "manual":
		return _manual(bank, input.port, input.controls)
	var desired := Ports.compose(v.goal, F.conjugate(input.port.rotation))
	var force := _force(body.state, bank, v, input, desired)
	var torque := _moment(body.state, desired, v.b, input.tune)
	var solution := Drive.allocate(bank, force, torque)
	var turn := F.ZERO
	if bank.wheel_nm > 0.0:
		var request := F.add(torque, solution.reaction, -1.0)
		turn = F.scale(request, 1.0 / maxf(F.norm(request), bank.wheel_nm))
	return {"valves": solution.valves, "turn": turn}
