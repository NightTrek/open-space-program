extends SceneTree
## Multi-engine commands through launch, split motion, restore and release.
const Trial := preload("res://tests/rigid/live_case.gd")
const Craft := Trial.Craft
const Catalog := Craft.Catalog
const F := Craft.F
var checks := 0
var failed := 0


class Custom:
	var calls := 0

	func get_part(id: String) -> Dictionary:
		return Catalog.get_part(id)

	func performance(part: Dictionary, pressure: float, setting: float, mach: float, rho: float) -> Dictionary:
		var result := Catalog.performance(part, pressure, setting, mach, rho)
		calls += 1
		result.thrust_n += calls
		return result


func check(id: String, ok: bool) -> void:
	failed += int(not ok)
	checks += 1
	print("CASE ", JSON.stringify({"id": "LIVE." + id, "ok": ok, "expected": true, "actual": ok}))


# Tilted contacts with a rigid point and a braked wheel on the same
# patch. Cover the fallback tangent and 64-bit trace IDs independently.
func _patch() -> void:
	var mass := {"kg": 1223.735, "inverse": F.inverse([27.0, 20.0, 61.0, 1.07, -0.39, 3.12])}
	var rows := Craft.Contact.Rows.new(mass)
	var gear := {"spring_n_m": 1294.0, "damper_ns_m": 83.0, "rolling_mu": 0.02,
		"brake_mu": 0.78, "lateral_mu": 0.6}
	var origin := Vector3(1.0, -0.5, 0.0)
	var dt := 1.0 / 120.0
	for i in 12:
		var wheel := i % 2 == 1
		var point := Vector3(1.2 * sin(i), -0.8, cos(i))
		var r := point - origin
		var up := Vector3(sin(i), 0.8, 0.4 * cos(i)).normalized() if i else Vector3.UP
		var id := 0x100000000 + i
		var frame := Basis(Vector3.RIGHT, 0.25)
		var row := {"r": {"id": id}, "d": {"gear": gear if wheel else {}}, "b": frame}
		var gap := -0.012 * i
		var brake := i / 12.0
		rows.add(row, point, r, up, gap, {"brake": brake}, dt, true)
		var side := up.cross(frame.y if wheel else Vector3.UP).normalized() if i else Vector3.FORWARD
		var directions := [up, side, side.cross(up)]
		var b: float = gear.damper_ns_m + dt * gear.spring_n_m
		var friction := [0.0, gear.lateral_mu, lerpf(gear.rolling_mu, gear.brake_mu, brake)] if wheel else [0.0, 0.65, 0.65]
		check("point.%d" % i, rows.parts[i] == id and rows.points[i] == point and rows.sprung == (i > 0))
		for j in 3:
			var k := 3 * i + j
			var n: Vector3 = directions[j]
			var arm := r.cross(n)
			var rate := F.vector(F.apply(mass.inverse, F.array(arm)))
			var target: float = -gap * gear.spring_n_m / b if wheel and not j else 0.0
			var gamma := 1.0 / (dt * b) if wheel and not j else 0.0
			var inverse: float = 1.0 / mass.kg + arm.dot(rate) + gamma
			var expected := [n, n / mass.kg, arm, rate, target, gamma, inverse, friction[j], 0.0]
			var actual := [rows.n[k], rows.delta[k], rows.lever[k], rows.turn[k], rows.target[k],
				rows.gamma[k], rows.inverse[k], rows.mu[k], rows.impulse[k]]
			check("axis.%d" % k, var_to_bytes(expected) == var_to_bytes(actual))


func _sample(craft: Craft, air: Dictionary, name: String) -> void:
	var saved := var_to_bytes(craft.snapshot())
	var expected := Craft.Propulsion.demand(craft._rows, craft.state.controls, air, Catalog)
	var current := craft._demand(air)
	check(name + ".rated", var_to_bytes(current) == var_to_bytes(expected))
	check(name + ".untouched", saved == var_to_bytes(craft.snapshot()))
	var motors := []
	for pool in current.values():
		motors.append_array(pool.motors)
	check(name + ".active", motors.size() > 2)
	if motors.size() > 2:
		var earlier := var_to_bytes(motors[2].perf)
		motors[0].perf.thrust_n = 0.0
		check(name + ".separate", earlier == var_to_bytes(motors[2].perf))
		check(name + ".new_reading", var_to_bytes(craft._demand(air)) == var_to_bytes(expected))


func _ratings() -> void:
	var design := Trial.module(8)
	var craft := Craft.new()
	check("rating.install", craft.configure(design))
	check("rating.repeat", craft._layout.get("repeated_motors") == true)
	craft.stage()
	check("rating.power", craft.command("throttle", 0.71))
	var conditions := [
		{"pressure": 101325.0, "rho": 1.225, "mach": 0.0},
		{"pressure": 37000.0, "rho": 0.42, "mach": 0.93},
		{"pressure": 0.0, "rho": 0.0, "mach": 2.4}]
	for i in conditions.size():
		_sample(craft, conditions[i], "rating.liquid." + str(i))
	# Reusing the same installation IDs after swapping the models must
	# not carry over a rating. Alternate jets and rockets in the same pass.
	var index := 0
	for part in design.parts:
		if part.part_id == "towline":
			part.part_id = "swift_engine" if index % 2 == 0 else "wren"
			index += 1
	check("rating.swap", index == 8 and craft.configure(design))
	craft.stage()
	craft.command("throttle", 0.47)
	for i in conditions.size():
		_sample(craft, conditions[i], "rating.mix." + str(i))
	var dropped := craft.stage()
	check("rating.rebuilt", craft._layout.get("repeated_motors") == false and dropped.size() == 1
		and dropped[0]._layout.get("repeated_motors") == true)
	check("rating.reset", craft.configure(Trial.Cases.example("spire")) and craft._layout.get("repeated_motors") == false)
	# A caller's library may be stateful. Preserve all eight callbacks.
	var catalog := Custom.new()
	var custom := Craft.new(catalog)
	check("rating.custom", custom.configure(Trial.module(8)))
	custom.stage()
	custom.command("throttle", 1.0)
	catalog.calls = 0
	var actual := custom._demand(conditions[1])
	check("rating.calls", catalog.calls == 8)
	catalog.calls = 0
	var wanted := Craft.Propulsion.demand(custom._rows, custom.state.controls, conditions[1], catalog)
	check("rating.custom_order", var_to_bytes(wanted) == var_to_bytes(actual))


func _split_step(trial: Trial, frame: int) -> bool:
	if trial.mode in ["air", "vacuum", "stage"]:
		if not trial.bodies.back().command("pitch", 0.14 * cos(frame * 0.17)):
			return false
	for body in trial.bodies:
		if not body.advance(1.75 / 120.0, trial.event) or not body.advance(2.25 / 120.0, trial.event):
			return false
	return true


# Restoring rebuilds derived telemetry in a different dictionary key
# order. Compare every field byte for byte and also the persisted order.
func _same_run(a: Trial, b: Trial) -> bool:
	if a.bodies.size() != b.bodies.size() or var_to_bytes(a.events) != var_to_bytes(b.events):
		return false
	for i in a.bodies.size():
		var left := a.bodies[i]
		var right := b.bodies[i]
		if left.reason != right.reason or var_to_bytes(left.snapshot()) != var_to_bytes(right.snapshot()):
			return false
		if left.state.size() != right.state.size():
			return false
		for field in left.state:
			if not right.state.has(field) or var_to_bytes(left.state[field]) != var_to_bytes(right.state[field]):
				return false
	return true


func _flight(design: Dictionary, mode: String) -> void:
	var first := Trial.new()
	var split := Trial.new()
	check(mode + ".start", first.start(design, mode) and split.start(design, mode))
	var initial: float = first.bodies[0].state.mass_kg
	for trial in [first, split]:
		trial.bodies[0].advance(0.375 / 120.0, trial.event)
	check(mode + ".partial", _same_run(first, split))
	for frame in 7:
		if frame == 3:
			check(mode + ".load", split.restore() and _same_run(first, split))
			if mode == "stage":
				check(mode + ".detach", first.split() and split.split())
				check(mode + ".retained", first.bodies[0].state.mass_kg == 700.0 and first.bodies.size() == 2)
				check(mode + ".live_motors", first.bodies[1].state.thrust_n > 0.0)
		var ok := first.advance(frame) and _split_step(split, frame)
		check(mode + ".replay." + str(frame), ok and _same_run(first, split))
	var total := 0.0
	var paid := 0.0
	var ticks := true
	for body in first.bodies:
		total += body.state.mass_kg
		paid += body.state.burned_kg
		ticks = ticks and body.state.tick == 28 and body.state.partial_tick == 0.375
	check(mode + ".ticks", ticks)
	check(mode + ".spent", (paid > 0.0) == (mode not in ["idle", "parked", "cut"]))
	check(mode + ".closure", absf(initial - total - paid) <= initial * 1e-14)
	if mode == "parked":
		var held := first.bodies[0]
		check("parked.warp", held.advance(86400.0 * 120.0) and held.state.secured)
		check("parked.after", first.restore() and first.bodies[0].state.fuel_kg == held.state.fuel_kg)
	if mode == "idle":
		check("idle.support", first.bodies[0].state.ground_n > 0.0 and first.bodies[0].state.contact_count > 0)
	if mode == "launch":
		check("launch.liftoff", first.events.size() == 1 and first.events[0][0] == "Liftoff")


func _initialize() -> void:
	_patch()
	_ratings()
	var design := Trial.module(8)
	for mode in Trial.MODES:
		_flight(design, mode)
	print("DONE ", checks)
	quit(1 if failed else 0)
