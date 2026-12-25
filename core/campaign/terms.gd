extends RefCounted
## Illustrative cooperative tariffs. All money is integer milli-credits.
const Yard = preload("res://core/yard/yard.gd")
const MAX := 9223372036854775807
const HULL_MCR_KG := 200
const ENGINE_MCR_KG := 180
const TANK_MCR_KG := 60
const PROPELLANT_MCR_KG := 5
const SUPPLY_MCR_KG := 250
const LANDER_MCR_KG := 140
const RUSH_MCR_KG := 35
const SHOP_KG_S := 10.0
const START_MCR := 2500000
const TOPICS := {
	"orbit": {"title": "Orbital proving flight", "issuer": "Cairn Shipwrights", "award_mcr": 920000,
		"horizon_s": 900.0, "proof": "Reach a recorded Vela orbit on this flight."},
	"home": {"title": "Capsule recovery", "issuer": "Vela Lifeboats", "award_mcr": 240000,
		"horizon_s": 7200.0, "proof": "Land safely on Vela after reaching orbit."},
	"loom": {"title": "Loom docking trial", "issuer": "Loom Observatory", "award_mcr": 680000,
		"horizon_s": 86400.0, "proof": "Capture Loom and establish a physical cargo connection."},
	"skein": {"title": "Brine Cut access", "issuer": "Skein Cooperative", "award_mcr": 1800000,
		"horizon_s": 86400.0, "proof": "Land the tagged cargo pod at the Skein depot."},
	"orra": {"title": "Orra orbital call", "issuer": "Orra Survey Bureau", "award_mcr": 2450000,
		"horizon_s": 240.0 * 86400.0, "proof": "Enter the Orra station parking orbit."},
}


static func number(value: Variant) -> bool:
	return (value is float or value is int) and is_finite(value)


static func fits(total: int, positive: int) -> bool:
	return positive >= 0 and total <= MAX - positive


static func same(a: Variant, b: Variant) -> bool:
	if number(a):
		if not number(b):
			return false
		if a is int and b is float:
			return b == int(b) and a == int(b)
		if a is float and b is int:
			return a == int(a) and int(a) == b
		return a == b
	if typeof(a) != typeof(b):
		return false
	if a is Dictionary or a is Array:
		if a.size() != b.size():
			return false
		for k in (a.keys() if a is Dictionary else range(a.size())):
			if (a is Dictionary and not b.has(k)) or not same(a[k], b[k]):
				return false
		return true
	return a == b


static func tag(index: int) -> String:
	return "flight-%d" % (index + 1)


static func blueprint(design: Dictionary) -> Dictionary:
	# Campaign saves encode money as tagged integers. Fleet saves may decode
	# the very same catalog IDs as floats. Compare canonical part identities.
	var parts := []
	for stage in design.stages:
		var line := [int(stage.serial), stage.engine_id, stage.tank_id]
		if not stage.get("attachments", []).is_empty():
			# The original purchase includes geometry and link membership,
			# even when components are no longer attached during inspection.
			line.append(stage.attachments.duplicate(true))
		parts.append(line)
	return {"name": design.name, "cargo_id": design.cargo_id, "parts": parts}


static func quote(design: Variant) -> Dictionary:
	if not Yard.valid(design) or design.stages.is_empty():
		return {}
	var hull := Yard.POD_KG * HULL_MCR_KG
	var supplies := int(Yard.CARGO[design.cargo_id].kg) * SUPPLY_MCR_KG
	var hardware := Yard.POD_KG
	var engines := 0
	var tanks := 0
	var propellant := 0
	for stage in design.stages:
		engines += int(Yard.ENGINES[stage.engine_id].kg) * ENGINE_MCR_KG
		tanks += int(Yard.TANKS[stage.tank_id].kg) * TANK_MCR_KG
		for child in stage.get("attachments", []):
			var kit: Dictionary = Yard.Assembly.PARTS[child.part_id]
			if kit.thrust_n > 0:
				engines += int(kit.dry_kg) * ENGINE_MCR_KG
			elif kit.fuel_kg > 0:
				tanks += int(kit.dry_kg) * TANK_MCR_KG
			else:
				hull += int(kit.dry_kg) * HULL_MCR_KG
		# Resolved stage totals already include kit propellant and dry mass.
		propellant += int(stage.fuel_kg) * PROPELLANT_MCR_KG
		hardware += int(stage.dry_kg)
	var standard := hull + supplies + engines + tanks + propellant
	var rush := hardware * RUSH_MCR_KG
	return {"hull_mcr": hull, "engine_mcr": engines, "tank_mcr": tanks, "fuel_mcr": propellant,
		"supplies_mcr": supplies, "rush_mcr": rush, "standard_mcr": standard,
		"instant_mcr": standard + rush, "lead_s": hardware / SHOP_KG_S}


static func lander(sortie) -> int:
	if sortie.route.state.lander.is_empty():
		return 0
	var total: float = sortie.initial_dry_kg * LANDER_MCR_KG \
		+ sortie.route.state.lander.start_fuel_kg * PROPELLANT_MCR_KG
	return roundi(total) if total >= 0.0 and total < float(MAX) else -1


static func inspection(impact_mps: float) -> Dictionary:
	# Warranty rebate for inspected hardware. The ship stays on the deck.
	var allowance := roundi(Yard.POD_KG * HULL_MCR_KG * 0.4)
	var transport := Yard.POD_KG * 20
	var damage := roundi(minf(allowance, 0.5 * Yard.POD_KG * impact_mps * impact_mps))
	return {"allowance_mcr": allowance, "transport_mcr": transport, "wear_mcr": damage,
		"rebate_mcr": maxi(0, allowance - transport - damage)}


static func credits(mcr: int) -> String:
	var raw := str(mcr).trim_prefix("-").lpad(4, "0")
	var decimals := raw.right(3)
	var whole := raw.left(raw.length() - 3)
	return ("−" if mcr < 0 else "") + whole + ("" if decimals == "000" else "." + decimals)


# Exact decimal conversion. A float cannot distinguish every milli-credit.
static func parse_credits(copy: String) -> int:
	var parts := copy.strip_edges().split(".")
	if parts.size() > 2 or parts[0].is_empty():
		return -1
	var decimals := parts[1] if parts.size() == 2 else ""
	if decimals.length() > 3:
		return -1
	var digits := parts[0] + decimals.rpad(3, "0")
	for c in digits:
		if c < "0" or c > "9":
			return -1
	while digits.length() > 1 and digits.begins_with("0"):
		digits = digits.substr(1)
	if digits.length() > str(MAX).length() or (digits.length() == str(MAX).length() and digits > str(MAX)):
		return -1
	return digits.to_int()
