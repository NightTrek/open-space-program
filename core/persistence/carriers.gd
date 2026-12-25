extends RefCounted
## Reconstruct all carriers before linking them. A target may occur later in
## the archive, and a single sample or docking port cannot have two owners.
const Record = preload("res://core/persistence/record.gd")
const Era = Record.Migration.Era
const Yard = preload("res://core/yard/yard.gd")
const Vehicle = preload("res://core/flight/vehicle.gd")
const Sortie = preload("res://core/program/sortie.gd")
const Planner = preload("res://core/navigation/planner.gd")
const Pair = preload("res://core/proximity/controller.gd")
const Exchange = preload("res://core/trade/exchange.gd")
const Manifest = preload("res://core/program/manifest.gd")

var ships := []
var sorties := []
var targets := []
var maneuvers := []
var approaches := []


func append(record: Record, tag: String, market: Exchange, crew: Manifest, loom_id: int) -> bool:
	var i := ships.size()
	var data := record.source
	var plan: Variant = data.plans[i]
	var state: Variant = data.ships[i]
	if not Yard.valid(plan) or plan.stages.is_empty() or not state is Dictionary or not state.get("design") is Dictionary:
		return false
	if record.era == Era.LAUNCH and not market.bind(tag, plan.cargo_id).ok:
		return false
	if not market.state.pods.has(tag) or market.state.pods[tag].lost:
		return false
	# The original cargo is evidence of commissioning. A subsequent refill
	# can change both cargo kind and mass without changing that receipt.
	var receipt := market.request("bind/" + tag)
	if receipt.is_empty() or receipt[0] != "bind" or receipt[1] != [tag, plan.cargo_id, "cairn", -1]:
		return false
	var ship := Vehicle.new()
	if not ship.restore(state.duplicate(true)) or ship.state.elapsed_s - record.epoch_s >= Vehicle.DT:
		return false
	var local := Sortie.new()
	crew.match_sortie(local, tag)
	var cargo := market.cargo_g(tag) * 0.001
	if record.era >= Era.EXPEDITIONS and not local.restore(data.sorties[i], ship, record.epoch_s, record.site, cargo):
		return false
	var payload: Variant = state.design.get("payload_kg")
	if not Record.nonnegative(payload) or absf(payload - local.payload_kg(cargo)) > 1e-8:
		return false
	var expected: Dictionary = plan.duplicate(true)
	expected.payload_kg = payload
	if state.design != expected:
		return false
	var target: Variant = loom_id if record.era == Era.LAUNCH else data.targets[i]
	if not Record.integer(target) or target < loom_id or target >= record.count or target == i:
		return false
	var queue := Planner.new()
	if record.era >= Era.MARKET and not queue.restore(data.maneuvers[i], ship):
		return false
	if local.route.active() and queue.pending():
		return false
	ships.append(ship)
	sorties.append(local)
	targets.append(int(target))
	maneuvers.append(queue)
	return true


func balanced(site: Dictionary) -> bool:
	# A deposit yields a single physical sample. After leaving the surface it
	# remains assigned to the returning lander, including after a splashdown.
	var samples := {}
	var parked_rovers := 0
	var deployed_beacons := 0
	for local in sorties:
		parked_rovers += int(not local.rover_aboard)
		deployed_beacons += int(not local.beacon_aboard)
		for batch in [local.returned, local.trip.state.samples if local.trip else {}]:
			for id in batch:
				if samples.has(id):
					return false
				samples[id] = batch[id]
	return samples.size() == site.taken.size() and parked_rovers == site.rovers.size() \
		and deployed_beacons == site.beacons.size()


func link(record: Record, station: Vehicle, loom_id: int) -> bool:
	var occupied := {}
	for i in ships.size():
		var pair := Pair.new()
		var target: int = targets[i]
		var partner: Vehicle = station if target == loom_id else ships[target]
		if record.era >= Era.MARKET and not pair.restore(record.source.approaches[i], ships[i], partner):
			return false
		if pair.active:
			for participant in [i, target]:
				if occupied.has(participant):
					return false
				if participant != loom_id and (sorties[participant].route.active() or maneuvers[participant].pending()):
					return false
				occupied[participant] = true
		approaches.append(pair)
	return true
