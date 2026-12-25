extends "res://tests/flightline.gd"
## Flightline exercises after separating from an orbital approach.
## Compare the controller's receipts with inertial motion and tank loss.
const Pair = preload("res://core/berthing/pair.gd")
const Craft = Pair.Craft
const F = Craft.F
const Burns = preload("res://core/maneuvers/queue.gd")
const LEVEL := {"pitch_deg": 0.0, "yaw_deg": 0.0, "roll_deg": 0.0, "right_mps": 0.0,
	"up_mps": 0.0, "closure_mps": 0.0}


func _initialize() -> void:
	_tug(false)
	_tug(true)
	_splayed()
	_opposed()
	print("DONE ", count)
	quit(1 if failed else 0)


func _node(speed: float) -> Dictionary:
	return {"epoch_s": 0.0, "forward_mps": speed, "outward_mps": 0.0, "normal_mps": 0.0}


func _plan(main: bool) -> Plan:
	var p := Pair.Kit.blueprint(true)
	if main:
		assert(p.place("flask", 4))
		assert(p.place("wren", p.selected))
	return p


func _tug(main: bool) -> void:
	var tag := "propel.engine." if main else "propel.valves."
	var line := Line.new()
	check(tag + "practice", line.rehearse(_plan(main).snapshot(), {}, 2, 2, LEVEL), true)
	check(tag + "armed_jets", line.berthing().view().jet_count, 8)
	check(tag + "takeover", line.berth("end"), true)
	if main:
		check(tag + "stage", line.command("stage"), true)
	var a: Craft = line.active()
	var coasting := Burns.Drive.clone(a)
	var initial: float = a.state.mass_kg
	var drive := line.burns().view(a)
	var exhaust := 3650.0 if main else 2200.0
	var thrust := 39000.0 if main else 640.0
	var capacity := 1800.0 if main else 283.0
	check(tag + "force", drive.thrust_n, thrust, 0.0001)
	check(tag + "flow", drive.flow_kg_s, thrust / exhaust, 1e-8)
	check(tag + "tank", drive.usable_kg, capacity)
	check(tag + "axis", drive.direction[1], 1.0, 1e-10)
	check(tag + "add", line.burn("add", _node(5.0)), true)
	check(tag + "arm", line.burn("arm"), true)
	# Check the firing bank on the first pulse. The controller can
	# legitimately close the valves between pulses to trim the heading.
	check(tag + "first_pulse", line.advance_to(0.05), true)
	var open := 0
	for row in a.state.parts:
		if row.spool > 0.0:
			open += 1
	check(tag + "active_nozzles", open, 1 if main else 2)
	check(tag + "start", line.advance_to(0.5), true)
	check(tag + "reference", coasting.advance(0.5), true)
	var interval: Dictionary = line.burns().view(a).progress
	var gain := F.norm(F.add(a.state.velocity_mps, coasting.state.velocity_mps, -1.0))
	check(tag + "paid", interval.used_kg > 0.0, true)
	check(tag + "velocity", interval.achieved_mps, gain, 0.00001)
	check(tag + "cost", interval.used_kg, a.state.burned_kg, 1e-10)
	var checkpoint := line.snapshot()
	var spare := Line.new()
	check(tag + "resume", spare.restore(checkpoint), true)
	for t in [0.510185, 0.532625, 0.75, 4.1234, 6.0]:
		check(tag + "advance." + str(t), spare.advance_to(t), true)
	check(tag + "finish", line.advance_to(6.0), true)
	check(tag + "deterministic", line.snapshot() == spare.snapshot(), true)
	check(tag + "status", line.burns().status, "Maneuver complete")
	var cost := initial * (1.0 - exp(-5.0 / exhaust))
	check(tag + "rocket_equation", a.state.burned_kg, cost, 0.0001)
	check(tag + "mass_balance", initial, a.state.mass_kg + a.state.burned_kg, 1e-8)
	check(tag + "mono_left", a.state.parts[0].fuel_kg, 283.0 if main else 283.0 - cost, 0.0001)
	check(tag + "unarmed", a.state.controls.throttle, 0.0)
	check(tag + "rematch", line.pair_flights(1, 2), true)
	check(tag + "valves_preserved", line.berthing().view().jet_count, 8)
	check(tag + "new_meter", line.berthing().view().used_kg, 0.0)
	reopen(line, tag + "after")


func _symmetric(a: Basis, b: Basis) -> Craft:
	var craft := Craft.new()
	var hardware := [{"id": 1, "parent": 0, "part_id": "flask", "transform": Transform3D.IDENTITY},
		{"id": 2, "parent": 1, "part_id": "wren", "transform": Transform3D(a, Vector3(-1, -2, 0))},
		{"id": 3, "parent": 1, "part_id": "wren", "transform": Transform3D(b, Vector3(1, -2, 0))}]
	var pose := {"position_m": [0.0, 1800000.0, 0.0], "velocity_mps": [0.0, 0.0, -100.0],
		"attitude_q": F.spin(F.IDENTITY, [-1.0, 0.0, 0.0], PI / 2.0), "environment": {"mu": 0.0}}
	assert(craft.configure({"name": "Twin", "parts": hardware}, pose))
	craft.stage()
	return craft


func _splayed() -> void:
	var angle := deg_to_rad(25.0)
	var a := _symmetric(Basis(Vector3.BACK, -angle), Basis(Vector3.BACK, angle))
	var q := Burns.new()
	var initial: float = a.state.mass_kg
	var drive := q.view(a)
	check("propel.splay.force", drive.thrust_n, 78000.0 * cos(angle), 0.01)
	check("propel.splay.flow", drive.flow_kg_s, 78000.0 / 3650.0, 1e-8)
	check("propel.splay.exhaust", drive.exhaust_mps, 3650.0 * cos(angle), 0.001)
	check("propel.splay.arm", q.command(a, "add", _node(4.0)) and q.command(a, "arm"), true)
	check("propel.splay.fire", q.advance(a, 1.0), true)
	check("propel.splay.complete", q.status, "Maneuver complete")
	check("propel.splay.velocity", a.state.velocity_mps[2], -104.0, 0.00005)
	var cost := initial * (1.0 - exp(-4.0 / (3650.0 * cos(angle))))
	check("propel.splay.flow_meter", a.state.burned_kg, cost, 0.0001)
	check("propel.splay.gross", a.state.impulse_ns, cost * 3650.0, 0.3)
	var history: Array = q.snapshot().history
	if history:
		check("propel.splay.delivered", history[0].delta_mps[2], -4.0, 0.00005)
		check("propel.splay.spent", history[0].spent_mps, 4.0 / cos(angle), 0.0001)


func _opposed() -> void:
	var a := _symmetric(Basis.IDENTITY, Basis(Vector3.LEFT, Vector3.DOWN, Vector3.BACK))
	var q := Burns.new()
	check("propel.opposed.zero", q.view(a).thrust_n, 0.0, 1e-8)
	check("propel.opposed.arm", q.command(a, "add", _node(4.0)) and q.command(a, "arm"), true)
	check("propel.opposed.step", q.advance(a, 0.125), true)
	check("propel.opposed.handoff", q.status, "No usable thrust")
	check("propel.opposed.editable", q.view(a).nodes.size(), 1)
	check("propel.opposed.preserved", a.state.burned_kg, 0.0)
