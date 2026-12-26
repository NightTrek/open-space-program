extends RefCounted
## Shared, read-only SI catalogue. A blueprint stores IDs and transforms only.
## Resolve IDs when commissioning or inspecting a design, never every frame.

const Factory = preload("res://core/parts/factory.gd")
const Reference = preload("res://core/parts/reference.gd")
const Propulsion = preload("res://core/parts/propulsion.gd")
const Reservoirs = preload("res://core/parts/reservoirs.gd")
const Structure = preload("res://core/parts/structure.gd")
const Airframes = preload("res://core/parts/airframes.gd")
const Foils = preload("res://core/parts/foils.gd")
const Modules = preload("res://core/parts/modules.gd")
const Equipment = preload("res://core/parts/equipment.gd")
const Paired = preload("res://core/parts/paired.gd")
const Cryogenic = preload("res://core/parts/cryogenic.gd")
const Mixtures = Factory.Mixtures
const PROPELLANTS := Factory.PROPELLANTS
const P0 := Factory.P0
static var _entries := {}


static func _freeze(tree: Variant) -> void:
	if tree is Dictionary:
		for v in tree.values():
			_freeze(v)
		tree.make_read_only()
	elif tree is Array:
		for v in tree:
			_freeze(v)
		tree.make_read_only()


static func all() -> Dictionary:
	if _entries.is_empty():
		var book := Factory.new()
		Reference.populate(book)
		Propulsion.populate(book)
		Reservoirs.populate(book)
		Structure.populate(book)
		Airframes.populate(book)
		Foils.populate(book)
		Modules.populate(book)
		Equipment.populate(book)
		Paired.populate(book)
		Cryogenic.populate(book)
		for p in book.parts.values():
			p.tags = _tags(p)
		_freeze(book.parts)
		_entries = book.parts
	return _entries


static func get_part(part_id: String) -> Dictionary:
	return all().get(part_id, {})


static func categories() -> Array:
	return Factory.TINT.keys()


static func _tags(p: Dictionary) -> String:
	var words := [p.id, p.name, p.category, p.family, p.shape, p.material, p.propellant]
	if p.propellant != "":
		var blend: Dictionary = PROPELLANTS[p.propellant]
		words.append(blend.name)
		if blend.has("role") or blend.get("separate", false):
			var diameter: float = 2.0 * p.radius_m
			words.append("%.2fm %sm" % [diameter, String.num(diameter, 2)])
			words.append("separate dual split feed")
			words.append(blend.get("short", ""))
			for species in blend.mixture:
				words.append(PROPELLANTS[species].role)
				words.append(Paired.ALIASES.get(species, ""))
	if p.fuel_kg > 0.0:
		words.append(PROPELLANTS[p.propellant].get("role", "fuel") + " tank")
	if p.engine:
		words.append_array([p.engine.kind, "motor engine", p.specs.get("cycle", "")])
		if p.specs.has("service"):
			words.append(p.specs.service)
		if p.engine.kind == "rocket" and p.propellant != "mono":
			words.append("liquid")
	if p.surfaces:
		words.append_array(["airfoil", p.surfaces[0].control])
	if p.specs.get("seats", 0) > 0:
		words.append("crew")
	if p.specs.has("release_ns"):
		words.append("decoupler")
	if p.specs.has("capacity_j"):
		words.append("battery")
	if p.shape == "chute":
		words.append("parachute")
	return " ".join(words).to_lower()


static func search(query := "", category := "", propellant := "") -> Array[Dictionary]:
	var found: Array[Dictionary] = []
	var terms := query.to_lower().split(" ", false)
	for p in all().values():
		if category != "" and p.category.nocasecmp_to(category) != 0:
			continue
		if propellant != "" and p.propellant.nocasecmp_to(propellant) != 0:
			var prop := propellant.to_lower()
			if not Mixtures.accepts(prop, p.propellant) and not Mixtures.accepts(p.propellant, prop):
				continue
		var matches := true
		for term in terms:
			if not p.tags.contains(term):
				matches = false
				break
		if matches:
			found.append(p)
	return found


# A matching separate tank contributes one species. The connected graph
# must also contain all the other feeds of this motor.
static func compatible(tank: Dictionary, motor: Dictionary) -> bool:
	return tank.get("fuel_kg", 0.0) > 0.0 and not motor.get("engine", {}).is_empty() \
		and Mixtures.accepts(motor.engine.propellant, tank.propellant)


static func species_color(id: String) -> Color:
	return Color(Paired.COLORS.get(id, "9cd4d8"))


static func species_name(id: String) -> String:
	return Mixtures.species_name(id)


static func contents_kg(part: Dictionary, fill := 1.0) -> Dictionary:
	if part.get("fuel_kg", 0.0) <= 0.0 or not is_finite(fill) or fill < 0.0 or fill > 1.0:
		return {}
	return Mixtures.components(part.propellant, part.fuel_kg * fill)


static func mount(part: Dictionary, id: String) -> Dictionary:
	for node in part.get("mounts", []):
		if node.id == id:
			return node
	return {}


static func _mach_factor(curve: Array, mach: float) -> float:
	for i in range(1, curve.size()):
		var low: Array = curve[i - 1]
		var high: Array = curve[i]
		if mach <= high[0]:
			return lerpf(low[1], high[1], inverse_lerp(low[0], high[0], mach))
	return curve.back()[1]


static func performance(part: Dictionary, pressure_pa: float, throttle := 1.0, mach := 0.0,
		density_kg_m3 := 1.225) -> Dictionary:
	var e: Dictionary = part.get("engine", {})
	var off := {"thrust_n": 0.0, "exhaust_mps": 0.0, "flow_kg_s": 0.0}
	if e.is_empty() or not is_finite(pressure_pa + throttle + mach + density_kg_m3):
		return off
	var pressure := clampf(pressure_pa, 0.0, P0)
	var i := 1 if pressure <= e.curve[1].pressure_pa else 2
	var a: Dictionary = e.curve[i - 1]
	var b: Dictionary = e.curve[i]
	var t := inverse_lerp(a.pressure_pa, b.pressure_pa, pressure)
	var thrust := lerpf(a.thrust_n, b.thrust_n, t)
	var exhaust := lerpf(a.exhaust_mps, b.exhaust_mps, t)
	if e.kind == "jet":
		if pressure <= 0.0 or density_kg_m3 <= 0.0:
			return off
		mach = maxf(0.0, mach)
		var factor := _mach_factor(e.mach_curve, mach)
		thrust = minf(thrust, e.thrust_n * (density_kg_m3 / 1.225)) * factor
		exhaust = e.exhaust_mps / (1.0 + 0.15 * mach * mach)
	var setting := clampf(throttle, 0.0, 1.0)
	if e.has("part_load_loss"):
		exhaust /= 1.0 + e.part_load_loss * (1.0 - setting)
	thrust *= setting
	return {"thrust_n": thrust, "exhaust_mps": exhaust,
		"flow_kg_s": thrust / exhaust if exhaust > 0.0 else 0.0}
