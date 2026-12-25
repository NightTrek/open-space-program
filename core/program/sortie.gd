extends RefCounted
## One carrier's remote flight and field inventory. The ship is still advanced
## on the common clock while its lander is away.
const Route = preload("res://core/routes/route.gd")
const Expedition = preload("res://core/surface/expedition.gd")

var route := Route.new()
var trip: Expedition
var freight_below := false
# Derived from the crew ledger on restore. The landing party follows the
# lander even when the commercial consignment stays in parking orbit.
var passengers_kg := 0.0
var operator_kg := 0.0
var rover_aboard := true
var beacon_aboard := true
var returned := {}
var initial_dry_kg := 0.0
var reason := ""


func port() -> String:
	if route.state.phase == "parking" and route.state.body == "orra":
		return "orra"
	if freight_below and trip and trip.state.phase in ["landed", "eva", "rover"]:
		return "skein"
	return ""


func payload_kg(cargo: float) -> float:
	var aboard := 0.0 if route.state.phase in ["descent", "surface", "ascent"] else passengers_kg
	return Route.Yard.POD_KG + route.lander_kg() + aboard + (0.0 if freight_below else cargo)


func sample_kg() -> float:
	var total := 0.0
	for kg in returned.values():
		total += kg
	return total


func equipped_kg() -> float:
	return initial_dry_kg + sample_kg() - (0.0 if rover_aboard else Expedition.ROVER_KG) \
			- (0.0 if beacon_aboard else Expedition.BEACON_KG)


func ground_dry_kg(cargo: float) -> float:
	return route.state.lander.dry_kg - route.detached_cargo_kg() + passengers_kg + (cargo if freight_below else 0.0)


func handover(cargo: float) -> void:
	if trip:
		trip.state.dry_kg = ground_dry_kg(cargo)


func descend(ship, with_freight: bool, cargo: float, span_s: float) -> bool:
	if not route.descend(ship, span_s, passengers_kg + (cargo if with_freight else 0.0)):
		reason = route.reason
		return false
	freight_below = with_freight
	return true


func ascend(ship, site: Dictionary, cargo: float, span_s: float) -> bool:
	if not trip or trip.state.phase != "departed":
		reason = "Fly the lander to orbital handoff first."
		return false
	var body: Dictionary = trip.state
	var dry: float = trip.mass_kg() - body.fuel_kg
	if not route.ascend(ship, dry, body.fuel_kg, body.vertical_mps, body.y, body.vx, body.x,
			span_s, passengers_kg + (cargo if freight_below else 0.0)):
		reason = route.reason
		return false
	# All concurrent expeditions reference the same surveyed terrain. Add only
	# equipment leaving this expedition. No crew member or core is duplicated.
	returned.merge(body.samples)
	rover_aboard = rover_aboard and not body.rover_deployed
	beacon_aboard = beacon_aboard and body.beacon.is_empty()
	var snapshot := trip.site_snapshot()
	site.beacons = snapshot.beacons
	site.rovers = snapshot.rovers
	trip = null
	return true


func step(ship, site: Dictionary, start: float, end: float, already_flown: bool, cargo: float) -> bool:
	var original: String = route.state.phase
	var arrival: float = route.state.plan.arrival_s if original == "descent" else start
	# The active pilot pauses at the crossing for a choice. Under an external
	# clock the crossing is an event inside this step, never a frozen hover.
	if original == "surface" and trip and not already_flown:
		var flown := trip.advance(end - start)
		var crossing := start + flown
		if trip.state.phase == "departed" and crossing < end:
			if not route.advance_to(ship, crossing):
				reason = route.reason
				return false
			# Guidance attempts a rendezvous with the actual remaining fuel.
			# In manual flight, or with no solution, resume a local descent.
			if trip.state.guided and ascend(ship, site, cargo, 300.0):
				original = "ascent"
			else:
				trip.command("reland")
				trip.advance(end - crossing)
	if not route.advance_to(ship, end):
		reason = route.reason
		return false
	if route.state.phase == "surface" and not trip:
		trip = Expedition.new()
		trip.operator_kg = operator_kg
		var lander: Dictionary = route.state.lander
		if not trip.configure(lander.dry_kg, lander.fuel_kg, site, rover_aboard, beacon_aboard):
			reason = "Invalid landing mass or field record."
			trip = null
			return false
		trip.state.site = site
		if end > arrival:
			trip.advance(end - arrival)
	elif original == "ascent" and route.state.phase == "parking":
		freight_below = false
	return true


func snapshot() -> Dictionary:
	var field := trip.snapshot() if trip else {}
	field.erase("site")
	return {"route": route.snapshot(), "freight_below": freight_below, "trip": field,
		"rover_aboard": rover_aboard, "beacon_aboard": beacon_aboard, "initial_dry_kg": initial_dry_kg,
		"returned": returned.duplicate(true)}


func restore(data: Variant, ship, epoch: float, site: Dictionary, cargo: float) -> bool:
	if not data is Dictionary or not data.get("route") is Dictionary:
		return false
	if not data.get("freight_below") is bool or not data.get("trip") is Dictionary:
		return false
	if not data.get("rover_aboard") is bool or not data.get("beacon_aboard") is bool:
		return false
	if not data.get("returned") is Dictionary or not Route.Schema.number(data.get("initial_dry_kg")):
		return false
	for id in data.returned:
		if not site.taken.has(id) or not Route.Schema.number(data.returned[id]) or site.taken[id] != data.returned[id]:
			return false
	returned = data.returned.duplicate(true)
	rover_aboard = data.rover_aboard
	beacon_aboard = data.beacon_aboard
	initial_dry_kg = data.initial_dry_kg
	if not route.restore(data.route, ship, epoch):
		return false
	if route.state.lander.is_empty():
		if initial_dry_kg != 0.0 or not returned.is_empty() or not rover_aboard or not beacon_aboard:
			return false
	elif initial_dry_kg < Expedition.Schema.HARDWARE_KG or absf(equipped_kg() + route.detached_cargo_kg() - route.state.lander.dry_kg) > 1e-8:
		return false
	freight_below = data.freight_below
	var phase: String = route.state.phase
	if freight_below and phase not in ["descent", "surface", "ascent"]:
		return false
	if phase in ["descent", "ascent"]:
		var corresponding := passengers_kg + (cargo if freight_below else 0.0)
		if absf(route.detached_cargo_kg() - corresponding) > 1e-8:
			return false
	if phase != "surface":
		return data.trip.is_empty()
	var field: Dictionary = data.trip.duplicate(true)
	field.site = site
	trip = Expedition.new()
	trip.operator_kg = operator_kg
	if not trip.restore(field):
		return false
	# Field time starts on descent from the current parking orbit.
	if trip.state.elapsed_s > epoch - route.state.park.epoch_s + Expedition.DT:
		return false
	if trip.state.has_rover != rover_aboard or trip.state.has_beacon != beacon_aboard:
		return false
	if absf(trip.state.start_fuel_kg - route.state.lander.fuel_kg) > 1e-8:
		return false
	if absf(trip.state.dry_kg - ground_dry_kg(cargo)) > 1e-8:
		return false
	trip.state.site = site
	return true
