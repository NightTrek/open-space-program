extends RefCounted
## Authority and handovers for disjoint close approaches on one range.
## Stable launch numbers select participants even after a retirement.
const Formation = preload("res://core/flightline/formation.gd")
const Flight = Formation.Flight
const Pair = Formation.Pair
const Plan = Flight.Plan
const Audit = preload("res://core/flightline/berth_records.gd")
var by_id := {}
var history := false
var reason := ""


func _reject(text: String) -> bool:
	reason = text
	return false


func _add(link: Formation) -> void:
	by_id[link.lead.id] = link
	by_id[link.receiver.id] = link
	history = true


func _open(link: Formation, rehearsal := false) -> void:
	link.begin(rehearsal)
	_add(link)
	reason = ""


func end(link: Formation) -> bool:
	if link.locked:
		return _reject(Formation.RELEASE_FIRST)
	link.close()
	for id in link.ids():
		by_id.erase(id)
	reason = ""
	return true


func command(link: Formation, action: String, args: Dictionary) -> bool:
	if action == "end":
		if args:
			return _reject("Ending an approach takes no extra settings.")
		return end(link)
	reason = ""
	return link.command(action, args) or _reject(link.reason)


func connect_flights(lead: Flight, target: Flight, first: int, second: int, settings: Dictionary) -> bool:
	if not lead or not target or lead == target:
		return _reject("Choose two distinct flights.")
	if lead.bodies[0].state.environment != target.bodies[0].state.environment:
		return _reject("Select flights in the same gravity frame to begin a close approach.")
	if by_id.has(lead.id) or by_id.has(target.id):
		return _reject("End the current approach before changing partners.")
	for key in settings:
		if key not in ["tune", "activate"]:
			return _reject("Live flights retain their actual trajectories.")
	if not settings.get("activate", false) is bool:
		return _reject("Choose whether to activate the chaser's attitude jets.")
	var pair := Pair.new()
	if not pair.bind(lead.bodies[0], target.bodies[0], first, second, settings):
		return _reject(pair.reason)
	if settings.get("activate", false):
		# Validate availability before cancelling either existing controller.
		if Pair.capabilities(pair.primary, first).installed_jets == 0:
			return _reject("No enabled monopropellant thrusters on the chaser.")
	var link := Formation.new(lead, target, pair)
	_open(link)
	if settings.get("activate", false):
		link.command("activate", {})
	return true


func rehearse(lead: Dictionary, target: Dictionary, first: int, second: int, setup: Dictionary,
		epoch_s: float, serial: int) -> Formation:
	if serial > 0x7fffffffffffffff - 2:
		reason = "The launch counter cannot represent two more flights."
		return null
	if not setup.get("prescribed", false) is bool or setup.get("prescribed", false):
		reason = "A live rehearsal keeps both vehicles in the range."
		return null
	for design in [lead, target]:
		if design and not design.get("schema") is String:
			reason = "Choose two portable workshop designs."
			return null
	var a := Plan.new()
	var b := Plan.new()
	if not a.restore(lead if lead else Pair.Kit.blueprint(true).snapshot()) \
			or not b.restore(target if target else Pair.Kit.blueprint(false).snapshot()):
		reason = "Choose two portable workshop designs."
		return null
	var pair := Pair.new()
	if not pair.prepare(a.resolved(), b.resolved(), first, second, setup):
		reason = pair.reason
		return null
	var chaser := Flight.new()
	var receiver := Flight.new()
	chaser.id = serial + 1
	receiver.id = serial + 2
	if not chaser.in_formation(a, epoch_s, pair.primary) or not receiver.in_formation(b, epoch_s, pair.target):
		reason = "Check the orbital starting articles."
		return null
	var link := Formation.new(chaser, receiver, pair)
	_open(link, true)
	return link


func accept(link: Formation, flight: Flight, control: String, value: float) -> bool:
	if link.locked:
		return _reject(Formation.RELEASE_FIRST)
	if not flight.accepts(control, value):
		return _reject(flight.reason)
	return end(link)


func guide(link: Formation, flight: Flight, target_m: float) -> bool:
	if link.locked:
		return _reject(Formation.RELEASE_FIRST)
	var computer := Flight.Computer.new()
	if not computer.engage(flight.bodies[0], target_m):
		return _reject(computer.reason)
	return end(link)


func arm(link: Formation, flight: Flight, args: Dictionary) -> bool:
	if link.locked:
		return _reject(Formation.RELEASE_FIRST)
	var trial := Flight.BurnQueue.new()
	if not trial.restore(flight.burns.snapshot(), flight.bodies[0]) \
			or not trial.command(flight.bodies[0], "arm", args):
		return _reject(trial.reason)
	return end(link)


func snapshot(flights: Array) -> Array:
	var records := []
	for flight in flights:
		var link: Formation = by_id.get(flight.id)
		if link and link.lead == flight:
			records.append(link.snapshot())
	return records


func read(flights: Array, records: Variant, modern: bool) -> bool:
	if not records is Array:
		return false
	history = modern
	var index := {}
	for flight in flights:
		index[flight.id] = flight
	for row in records:
		var link := Audit.read(row, index)
		if not link or by_id.has(link.lead.id) or by_id.has(link.receiver.id):
			return false
		_add(link)
	for flight in flights:
		if not Audit.consistent(flight, by_id.get(flight.id), modern):
			return false
	return not modern or Audit.paired_history(index)
