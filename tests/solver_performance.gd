extends SceneTree
## Runtime layout correctness. Elapsed wall time is deliberately outside these tests.
const Bench := preload("res://tools/bench_solver.gd")
const Craft := preload("res://core/rigid/craft.gd")
const Assembly := preload("res://core/rigid/assembly.gd")
const F := preload("res://core/rigid/frame.gd")
const O := preload("res://core/rigid/orbit.gd")
const Airframe := preload("res://core/rigid/airframe.gd")
const Wheels := preload("res://core/rigid/wheels.gd")
const Propulsion := preload("res://core/rigid/propulsion.gd")
var checks := 0
var failed := 0


func check(id: String, ok: bool) -> void:
	checks += 1
	failed += int(not ok)
	print("CASE ", JSON.stringify({"id": "SOLVER." + id, "ok": ok, "expected": true, "actual": ok, "tolerance": 0.0}))


# Independent ordered reduction against the live parts. Binary equality covers
# signed zeros and low tensor bits that disappear in human-readable diagnostics.
static func reference_mass(rows: Dictionary) -> Dictionary:
	var kg := 0.0
	var fuel := 0.0
	var moment := F.ZERO
	for a in rows.values():
		var amount: float = a.r.fuel_kg + a.d.dry_kg
		kg += amount
		fuel += a.r.fuel_kg
		moment = F.add(moment, a.r.p_m, amount)
	var center := F.scale(moment, 1.0 / kg)
	var tensor := [0.0, 0.0, 0.0, 0.0, 0.0, 0.0]
	for a in rows.values():
		var amount: float = a.r.fuel_kg + a.d.dry_kg
		var dr := F.add(a.r.p_m, center, -1.0)
		var rr := F.dot(dr, dr)
		for j in 3:
			tensor[j] += amount * (a.unit[j] + rr - dr[j] * dr[j])
		tensor[3] += amount * (a.unit[3] - dr[0] * dr[1])
		tensor[4] += amount * (a.unit[4] - dr[0] * dr[2])
		tensor[5] += amount * (a.unit[5] - dr[1] * dr[2])
	return {"kg": kg, "fuel": fuel, "center": center, "at": F.vector(center),
		"tensor": tensor, "inverse": F.inverse(tensor)}


func verify(id: String, craft: Craft) -> void:
	var s := craft.state
	var rows := craft._rows
	var saved := var_to_bytes(craft.snapshot())
	var layout = craft.get("_layout")
	check(id + ".bound", layout != null)
	if layout == null:
		return
	check(id + ".parts", layout.members.size() == rows.size())
	var linked := true
	for member in layout.members:
		linked = linked and is_same(member.r, rows[member.r.id].r)
	check(id + ".live", linked)
	check(id + ".mass", var_to_bytes(reference_mass(rows)) == var_to_bytes(craft._mass))
	var air := O.sample(s)
	var axes := Airframe.axes(s.controls, s.angular_rps)
	var demand := Propulsion.demand(rows, s.controls, air, craft._library)
	var burn := Propulsion.fire(demand, craft._mass, axes, 0.0)
	var wheel := Wheels.drive(rows, axes, 0.0)
	var aero := Airframe.evaluate(rows, craft._mass, s, air, axes, 0.0)
	check(id + ".forces", var_to_bytes(s.force_body_n) == var_to_bytes(F.add(burn.body, F.array(aero.force))))
	check(id + ".torque", var_to_bytes(s.torque_nm) ==
		var_to_bytes(F.add(F.add(burn.torque, F.array(aero.torque)), wheel.torque)))
	check(id + ".wheel", s.wheel_nms == wheel.before and s.wheel_saturated == wheel.saturated)
	check(id + ".feed", s.thrust_n == burn.thrust and s.flow_kg_s == burn.flow and s.starved == burn.starved)
	check(id + ".read_only", saved == var_to_bytes(craft.snapshot()))


func journey(kind: String) -> void:
	var craft := Bench.specimen(kind)
	check(kind + ".configured", craft != null)
	if not craft:
		return
	var before := craft.snapshot()
	verify(kind + ".initial", craft)
	var duration := Bench.Days102 if kind == "coast" else 0.25
	var first := []
	check(kind + ".step", craft.advance(0.003) and craft.advance(duration, func(text, at): first.append([text, at])))
	verify(kind + ".running", craft)
	var saved := craft.snapshot()
	var twin := Craft.new()
	check(kind + ".restore", twin.restore(saved))
	verify(kind + ".rebound", twin)
	var broken := saved.duplicate(true)
	broken.parts[0].fuel_kg = -1.0
	check(kind + ".atomic", not twin.restore(broken) and var_to_bytes(saved) == var_to_bytes(twin.snapshot()))
	var left := []
	var right := []
	craft.advance(duration, func(text, at): left.append([text, at]))
	twin.advance(duration, func(text, at): right.append([text, at]))
	check(kind + ".events", var_to_bytes(left) == var_to_bytes(right))
	check(kind + ".replay", var_to_bytes(craft.snapshot()) == var_to_bytes(twin.snapshot()))
	verify(kind + ".resume", twin)
	if kind == "coast":
		check("coast.epoch", twin.state.coast.tick == 0 and twin.state.tick == int(2 * duration * 120))
	if kind == "booster":
		check("booster.empty", twin.state.fuel_kg == 0.0 and twin.state.starved)
		check("booster.starved", twin.state.thrust_n == 0.0 and twin.state.flow_kg_s == 0.0)
	if kind == "spire":
		check("spire.liftoff", first.size() > 0 and first[0][0] == "Liftoff")
		var pieces := twin.stage()
		check("spire.stage", pieces.size() == 1)
		if pieces.size() == 1:
			var booster: Craft = pieces[0]
			twin.advance(0.25)
			booster.advance(0.25)
			verify("spire.upper", twin)
			verify("spire.lower", booster)
			var lower := var_to_bytes(booster.snapshot())
			check("spire.replace", twin.restore(before) and twin.advance(0.25))
			verify("spire.whole", twin)
			check("spire.independent", lower == var_to_bytes(booster.snapshot()))
	if kind == "bank":
		check("bank.reconfigure", twin.command("gear", 1.0) and twin.command("flap", 0.17)
			and twin.command("pitch", 0.19) and twin.command("cut") and twin.advance(0.37))
		verify("bank.flaps", twin)


func vectors() -> void:
	var cases := [
		[F.IDENTITY, [0.0, -0.0, 0.0], 0.125],
		[F.unit([0.19, -0.68, 0.11, 0.33]), [-1.4, 2.5e-8, -3.1], 1.0 / 120.0],
		[F.unit([0.0, 5e-14, -0.5, 0.0]), [2.4e-9, -9.0e-10, 0.125], Bench.Days102],
		[F.unit([0.022, -0.13, 0.51, 0.75]), [12.0, -5.0, 33.25], -0.003]
	]
	for i in cases.size():
		var q: Array = cases[i][0]
		var v: Array = cases[i][1]
		var dt: float = cases[i][2]
		var t := F.scale(F.cross(q, v), 2.0)
		var rotated := F.add(F.add(v, t, q[3]), F.cross(q, t))
		check("frame.%d.rotate" % i, var_to_bytes(rotated) == var_to_bytes(F.rotate(q, v)))
		var rate := F.norm(v)
		var turned := q
		if rate != 0.0:
			var h := 0.5 * dt * rate
			var b := F.scale(v, sin(h) / rate)
			turned = F.add(F.add(F.scale(q, cos(h)), b, q[3]), F.cross(q, b))
			turned.append(q[3] * cos(h) - F.dot(q, b))
			turned = F.unit(turned)
		check("frame.%d.spin" % i, var_to_bytes(turned) == var_to_bytes(F.spin(q, v, dt)))


func mixed_layout() -> void:
	var craft := Bench.specimen("swift")
	var book := Bench.Library.new()
	var tank := book.bench.selected
	check("roles.rotor", book.bench.place("capstan", tank, "starboard"))
	check("roles.disabled", book.bench.place("spindle", tank, "port", {"enabled": false}))
	check("roles.swap", craft.configure(book.bench.resolved(), Bench.High))
	if craft.get("_layout") == null:
		return
	check("roles.eligible", craft.get("_layout").wheels.size() == 1)
	check("roles.unlit", craft.command("throttle", 0.35) and craft.command("pitch", 0.65)
		and craft.advance(0.1) and craft.state.thrust_n == 0.0 and F.norm(craft.state.wheel_nms) > 0.0)
	verify("roles.cold", craft)
	craft.stage()
	check("roles.lit", craft.advance(0.125) and craft.state.thrust_n > 0.0)
	check("roles.decay", craft.command("throttle", 0.0) and craft.advance(0.04) and craft.state.thrust_n > 0.0)
	verify("roles.decay_readout", craft)
	var pieces := craft.stage()
	check("roles.released", pieces.size() == 1)
	if pieces.size() == 1:
		check("roles.split", craft.get("_layout").wheels.is_empty() and pieces[0].get("_layout").wheels.size() == 1)
		verify("roles.parent", craft)
		verify("roles.child", pieces[0])


func editor_mass() -> void:
	# A mass-only caller has no actuators or aerodynamic definitions.
	var part := {"r": {"fuel_kg": 3.0, "p_m": [0.625, -3.0, 0.125]},
		"d": {"dry_kg": 1.0}, "unit": [1.25, 1.75, 2.0, 0.0, 0.0, 0.0]}
	var mass := Assembly.properties({17: part})
	check("editor.dry_wet", mass.get("kg") == 4.0 and mass.get("fuel") == 3.0)
	check("editor.center", mass.get("center") == part.r.p_m)
	check("editor.moments", mass.get("tensor") == [5.0, 7.0, 8.0, 0.0, 0.0, 0.0])
	check("editor.empty", Assembly.properties({}).is_empty())
	var vacuum := Airframe.evaluate({17: part}, mass, {"controls": {"parachute": false}},
		{"rho": 0.0}, Vector3.ZERO, 0.0)
	check("editor.vacuum", vacuum == {"force": Vector3.ZERO, "torque": Vector3.ZERO, "peak_ratio": 0.0})


func _initialize() -> void:
	editor_mass()
	vectors()
	mixed_layout()
	for kind in Bench.Cases:
		journey(kind)
	check("catalog.reload", not Bench.catalog_trace().is_empty())
	print("DONE ", checks)
	quit(1 if failed else 0)
