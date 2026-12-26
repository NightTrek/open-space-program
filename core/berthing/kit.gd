extends RefCounted
## An editable workshop plan for two nearby independent test vehicles.
const Craft = preload("res://core/rigid/craft.gd")
const Plan = preload("res://core/drafting/plan.gd")
const Ports = preload("res://core/berthing/ports.gd")
const F = Craft.F


static func blueprint(tug: bool) -> Plan:
	var p := Plan.new()
	p.rename_design("Plover" if tug else "Beacon House")
	if not p.place("foothold" if tug else "hatch") or not p.place("haven_125", 1, "top"):
		return null
	if not p.place("carousel", 1) or not p.place("bobbinet", 3):
		return null
	if tug:
		# Four radial nozzles at the loaded mass centre. Axial nozzles
		# are paired away from the hull so their moments cancel.
		if not p.place("darter", 1, "starboard", {"symmetry": "radial", "count": 4,
				"mate": "top", "translate_m": Vector3(0, -0.213, 0)}):
			return null
		for port in ["dorsal", "ventral", "starboard", "port"]:
			var front: bool = port in ["dorsal", "ventral"]
			var options := {"translate_m": Vector3(0, 0.30 if front else -0.47, 0)}
			if front:
				options.rotate_rad = Vector3(0, 0, PI)
			if not p.place("minnow", 1, port, options):
				return null
	else:
		if not p.place("hostel", 4) or not p.place("haven_125", 5):
			return null
	return p


static func resolve(design: Dictionary) -> Dictionary:
	if design.has("schema"):
		var plan := Plan.new()
		return plan.resolved() if plan.restore(design) else {}
	return design if design.get("parts") is Array else {}


static func _valid(setup: Dictionary) -> bool:
	for key in ["radius_m", "altitude_m", "phase_rad", "inclination_deg", "mu", "pitch_deg", "yaw_deg",
		"roll_deg", "right_m", "up_m", "gap_m", "right_mps", "up_mps", "closure_mps", "fill"]:
		if setup.has(key) and not F.number(setup[key]):
			return false
	return F.whole(setup.get("hz", 120)) and setup.get("hz", 120) > 0 \
		and setup.get("activate", true) is bool and setup.get("prescribed", false) is bool


# Only newly configured articles receive initial conditions. Existing
# flights enter via Pair.bind and always keep their actual poses.
static func formation(lead: Dictionary, other: Dictionary, first: int, second: int, setup: Dictionary) -> Dictionary:
	if not _valid(setup):
		return {"error": "Choose finite orbital initial conditions and a positive tick frequency."}
	var radius: float = setup.get("radius_m", Craft.O.Flight.RADIUS + setup.get("altitude_m", 200000.0))
	var mu: float = setup.get("mu", Craft.O.Flight.MU)
	if radius <= 0.0 or mu < 0.0 or not is_finite(mu / radius):
		return {"error": "Check the orbital radius and gravitational parameter."}
	var orbital := F.spin(F.IDENTITY, Ports.Z, deg_to_rad(setup.get("inclination_deg", 0.0)))
	orbital = F.spin(orbital, Ports.X, -setup.get("phase_rad", 0.0))
	var base := {"position_m": F.rotate(orbital, [0.0, radius, 0.0]),
		"velocity_mps": F.rotate(orbital, [0.0, 0.0, -sqrt(mu / radius)]),
		"environment": {"mu": mu}, "hz": setup.get("hz", 120)}
	var a := Craft.new()
	var b := Craft.new()
	var design := resolve(lead)
	var receiver := resolve(other)
	if not a.configure(design, base) or not b.configure(receiver, base):
		return {"error": "Choose two valid, nonempty workshop designs."}
	var nose := Ports.choose(a, first)
	var dock := Ports.choose(b, second)
	if not nose or not dock:
		return {"error": "Select an exposed, enabled Haven on each design."}
	var inward := F.spin(orbital, Ports.X, -PI * 0.5)
	base.attitude_q = Ports.compose(Ports.compose(inward, Ports.FLIP), F.conjugate(dock.rotation))
	if not b.configure(receiver, base):
		return {"error": b.reason}
	var q := F.spin(inward, Ports.X, deg_to_rad(setup.get("pitch_deg", 3.2)))
	q = F.spin(q, Ports.Z, -deg_to_rad(setup.get("yaw_deg", -4.1)))
	q = F.spin(q, Ports.Y, deg_to_rad(setup.get("roll_deg", 7.5)))
	base.attitude_q = Ports.compose(q, F.conjugate(nose.rotation))
	var arm := F.rotate(base.attitude_q, F.add(nose.position_m, a.state.com_m, -1.0))
	var to := Ports.face(b.state, dock)
	var location := [setup.get("right_m", 1.6), setup.get("up_m", -0.8), setup.get("gap_m", 40.0)]
	var drift := [setup.get("right_mps", -0.025), setup.get("up_mps", 0.015), -setup.get("closure_mps", 0.08)]
	base.position_m = F.add(F.add(to.position_m, F.rotate(orbital, location)), arm, -1.0)
	base.velocity_mps = F.add(to.velocity_mps, F.rotate(orbital, drift))
	if not a.configure(design, base):
		return {"error": a.reason}
	return {"a": a, "b": b}
