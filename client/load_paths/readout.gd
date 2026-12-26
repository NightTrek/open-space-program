extends RefCounted
## A detached reading, one installed part and one junction on its route.
## A release belongs to the event clock. A load belongs to a physics tick.
const Loads = preload("res://core/load_paths/loads.gd")
const F = Loads.Craft.F
const EMPTY := "—"
var report := {}
var parts := {}
var cuts := {}
var id := 0
var chain := []
var index := 0
var mode := "total"
var _shares := []
var _impulses := {}


func present(snapshot: Dictionary, preferred := 0) -> bool:
	var changed: bool = parts.size() != snapshot.parts.size()
	var previous := parts
	parts = {}
	cuts = {}
	_impulses = {}
	report = snapshot
	for part in snapshot.parts:
		var old: Dictionary = previous.get(part.id, {})
		changed = changed or not old or old.part_id != part.part_id or old.parent_id != part.parent_id \
			or old.position_m != part.position_m or old.rotation_q != part.rotation_q
		parts[part.id] = part
	if not snapshot.ok:
		chain = []
		id = 0
		return true
	for item in snapshot.joints:
		cuts[item.child_id] = item
	for item in snapshot.separation.get("joints", []):
		_impulses[item.child_id] = item
	if (mode == "impulse" and not report.separation) or (mode == "share" and not snapshot.available):
		mode = "total"
	var choice := preferred if parts.has(preferred) else id
	if not parts.has(choice):
		# After separation choose an actual part with a connection.
		choice = snapshot.parts.back().id
		if choice == snapshot.root_id and cuts:
			choice = snapshot.joints.back().child_id
	var old_cut := cut_id()
	select(choice)
	if old_cut and chain.has(old_cut) and cuts.has(old_cut) and not preferred:
		index = chain.find(old_cut)
	return changed


func select(number: int) -> void:
	if not parts.has(number):
		return
	id = number
	index = 0
	chain = Loads.path(report, id)
	if not cut_id() and mode == "share":
		mode = "total"
	_shares = Loads.contribution(report, id) if mode == "share" else []


func compare(value: String) -> void:
	if value == "share" and (not report.available or not cut_id()):
		return
	if value == "impulse" and not report.separation:
		return
	mode = value
	_shares = Loads.contribution(report, id) if mode == "share" else []


func cut_id() -> int:
	return chain[index] if index < chain.size() - 1 else 0


func joint(at := -1) -> Dictionary:
	var n := index if at < 0 else at
	if n < 0 or n >= chain.size() - 1:
		return {}
	match mode:
		"impulse": return _impulses.get(chain[n], {})
		"share": return _shares[n] if n < _shares.size() else {}
		_: return cuts[chain[n]]


func draft(horizontal: bool) -> Dictionary:
	var pieces := []
	for p in parts.values():
		var pose := Transform3D(F.basis(p.rotation_q), F.vector(p.position_m))
		pieces.append({"id": p.id, "parent": p.parent_id, "enabled": p.enabled,
			"part_id": p.part_id, "transform": pose})
	return {"bay": "horizontal" if horizontal else "vertical", "parts": pieces}


func vector() -> Array:
	var row := joint()
	if mode == "impulse":
		return row.get("impulse_ns", report.separation.impulse_ns)
	var reaction: Variant = row.get("force_n")
	return reaction if reaction != null else []


func origin(include_event := true) -> String:
	if include_event and mode == "impulse":
		return "Separation   T+%.5f s" % report.separation.sample_s
	match report.source:
		"design": return "Assembly   /   no flight data"
		"off": return "Load recording off"
		"waiting": return "Waiting for a physical step"
		"secured": return "Secured   /   no new sample"
		"last_step": return "Last sample   T+%.5f s" % report.sample_s
		"coast": return "Coast   T+%.5f s" % report.sample_s
		_: return "Measured   T+%.5f s" % report.sample_s


static func units(value: Variant, unit: String) -> String:
	if value == null or not is_finite(value):
		return EMPTY
	var scale := absf(value)
	if scale >= 1e6:
		return "%.3f M%s" % [value * 1e-6, unit]
	if scale >= 1000.0:
		return "%.2f k%s" % [value * 1e-3, unit]
	var number := "%.2f" % value
	return "%s %s" % ["0.00" if number == "-0.00" else number, unit]


static func mass(kg: float) -> String:
	return "%.3f t" % (kg * 0.001) if kg >= 1000.0 else "%.2f kg" % kg


func metrics() -> Array:
	var row := joint()
	if not row and mode == "impulse":
		var event: Dictionary = report.separation
		return [["Release impulse", units(F.norm(event.impulse_ns), "N·s")],
			["Receiving piece", "Detached" if event.detached else "Primary"],
			["Velocity change", units(F.norm(event.delta_mps), "m/s")],
			["Spin change", units(F.norm(event.delta_rps), "rad/s")]]
	if not row:
		var part: Dictionary = parts[id]
		return [["Part mass", mass(part.mass_kg)], ["Propellant", mass(part.fuel_kg)],
			["Assembly mass", mass(report.mass_kg)], ["Upstream joint", "None"]]
	if mode == "total" and not report.available:
		return [["Child face", row.mate if row.mate else "Unspecified"],
			["Parent face", row.port if row.port else "Unspecified"],
			["Face offset", units(row.offset_m, "m")], ["Axis mismatch", units(row.alignment_deg, "°")]]
	var impulse := mode == "impulse"
	var axial: Variant = row.axial_ns if impulse else row.axial_n
	var kind := "Axial"
	if axial != null and absf(axial) >= 0.005:
		kind = "Tension" if axial > 0 else "Compression"
	var amount := "N·s" if impulse else "N"
	var torque := "N·m·s" if impulse else "N·m"
	return [[kind, units(axial, amount)], ["Shear", units(row.shear_ns if impulse else row.shear_n, amount)],
		["Bending", units(row.bending_nms if impulse else row.bending_nm, torque)],
		["Torsion", units(row.torsion_nms if impulse else row.torsion_nm, torque)]]
