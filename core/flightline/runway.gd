extends RefCounted
## Physical vehicles share a local range clock. Each flight owns the immutable
## blueprint it launched with. Every release adds a separately integrated body.
const Flight = preload("res://core/flightline/flight.gd")
const Records = preload("res://core/flightline/records.gd")
const Craft = preload("res://core/rigid/craft.gd")
const BurnQueue = preload("res://core/maneuvers/queue.gd")
const Berths = preload("res://core/flightline/berths.gd")
const Formation = Berths.Formation
const Pair = Berths.Pair
const LEGACY := "flightline/1"
const VERSION := "flightline/2"
const COUPLED := "flightline/3"
var serial := 0
var flights := []
var selected := -1
var focus := 0
var clock_s := 0.0
var reason := ""
var _berths := Berths.new()


func _reject(text: String) -> bool:
	reason = text
	return false


func active():
	return flights[selected].bodies[focus] if selected >= 0 else null


func pieces() -> Array:
	return flights[selected].bodies if selected >= 0 else []


func blueprint() -> Dictionary:
	return flights[selected].blueprint.duplicate(true) if selected >= 0 else {}


func mass_kg() -> float:
	var total := 0.0
	for body in pieces():
		total += body.state.mass_kg
	return total


func select(index: int, piece := 0) -> bool:
	if index < 0 or index >= flights.size() or piece < 0 or piece >= flights[index].bodies.size():
		return _reject("Select a flight and one of its pieces.")
	selected = index
	focus = piece
	reason = ""
	return true


## Resolve the selected piece. A stage may still orbit the launch world
## after the primary has crossed into a different gravitational frame.
func primary_id() -> String:
	return Flight.Reference.System.primary(active().state.environment) if active() else ""


func current() -> Flight:
	return flights[selected] if selected >= 0 else null


func retire(index: int) -> bool:
	if index < 0 or index >= flights.size():
		return _reject("Choose a test flight to retire.")
	var link := _formation(flights[index].id)
	if link and not _berths.end(link):
		return _reject(_berths.reason)
	flights.remove_at(index)
	if index < selected:
		selected -= 1
	elif index == selected:
		selected = mini(selected, flights.size() - 1)
		focus = 0
	reason = ""
	return true


func computer():
	return current().pilot if selected >= 0 and focus == 0 else null


func burns() -> BurnQueue:
	return current().burns if selected >= 0 and focus == 0 else null


func companions() -> Array[Craft]:
	var primaries: Array[Craft] = []
	for flight in flights:
		primaries.append(flight.bodies[0])
	return primaries


func _formation(id := 0) -> Formation:
	if id == 0:
		if selected < 0 or focus != 0:
			return null
		id = current().id
	return _berths.by_id.get(id)


func berthing(id := 0) -> Pair:
	var link := _formation(id)
	return link.pair if link else null


func berth_ids(id := 0) -> Array:
	var link := _formation(id)
	return link.ids() if link else []


func pair_flights(primary_id: int, target_id: int, primary_port := 0, target_port := 0, settings := {}) -> bool:
	var primary: Flight
	var target: Flight
	for flight in flights:
		if flight.id == primary_id:
			primary = flight
		if flight.id == target_id:
			target = flight
	if not _berths.connect_flights(primary, target, primary_port, target_port, settings):
		return _reject(_berths.reason)
	return select(flights.find(primary))


func rehearse(lead: Dictionary = {}, receiver: Dictionary = {}, primary_port := 0, target_port := 0,
		setup: Dictionary = {}) -> bool:
	var link := _berths.rehearse(lead, receiver, primary_port, target_port, setup, clock_s, serial)
	if not link:
		return _reject(_berths.reason)
	serial += 2
	flights.append_array([link.lead, link.receiver])
	return select(flights.size() - 2)


func berth(action: String, args: Dictionary = {}) -> bool:
	var link := _formation()
	if not link:
		return _reject("Select a primary vehicle in a berthing approach.")
	reason = ""
	return _berths.command(link, action, args) or _reject(_berths.reason)


func burn(action: String, args: Dictionary = {}) -> bool:
	if not burns():
		return _reject("Select the primary vehicle to plan a maneuver.")
	var link := _formation()
	if link and action == "arm" and not _berths.arm(link, current(), args):
		return _reject(_berths.reason)
	reason = ""
	return current().burn(action, args) or _reject(current().reason)


func launch(blueprint_data: Dictionary) -> bool:
	if serial == 0x7fffffffffffffff:
		return _reject("The launch counter cannot represent another flight.")
	var flight := Flight.new()
	if not flight.launch(blueprint_data, clock_s):
		return _reject(flight.reason)
	serial += 1
	flight.id = serial
	flights.append(flight)
	return select(flights.size() - 1)


func guide(target_m: float, heading_deg: Variant = null) -> bool:
	if not computer():
		return _reject("Select the primary vehicle for guidance.")
	var link := _formation()
	if link and not _berths.guide(link, current(), target_m, heading_deg):
		return _reject(_berths.reason)
	reason = ""
	return current().guide(target_m, heading_deg) or _reject(current().reason)


func command(id: String, value := 0.0) -> bool:
	if selected < 0:
		return _reject("Choose a flight first.")
	var link := _formation()
	if link and id != "analysis" and not _berths.accept(link, current(), id, value):
		return _reject(_berths.reason)
	reason = ""
	return current().command(focus, id, value) or _reject(current().reason)


func advance(seconds: float) -> bool:
	return _step(seconds, clock_s + seconds, false)


func advance_to(epoch_s: float) -> bool:
	return _step(epoch_s - clock_s, epoch_s, true)


func _step(seconds: float, finish: float, absolute: bool) -> bool:
	if not is_finite(seconds) or seconds < 0 or not is_finite(finish):
		return _reject("Check the elapsed time.")
	if seconds == 0 and not absolute:
		reason = ""
		return true
	for flight in flights:
		if flight.pilot.active() and flight.burns.active():
			return _reject("Conflicting flight controls. Choose manual control to reset both.")
		var link := _formation(flight.id)
		if link and not link.ready():
			return _reject("Check the two approach vehicles, controllers and gravity frame.")
		for body in flight.bodies:
			if absf(body.state.elapsed_s - (clock_s - flight.epoch_s)) >= 1.0 / body.state.hz:
				return _reject("Flight and range clocks disagree.")
			var end_tick: float = (finish - flight.epoch_s) * body.state.hz if absolute \
				else body.state.tick + seconds * body.state.hz
			if end_tick >= 9223372036854775808.0:
				return _reject("The flight clock cannot represent that instant.")
	for flight in flights:
		var link := _formation(flight.id)
		if link and flight == link.lead and not link.advance(seconds, finish, absolute):
			return _reject(link.pair.reason)
		if not flight.advance(seconds, finish - flight.epoch_s if absolute else -1.0, link != null):
			return _reject(flight.reason)
	clock_s = finish
	reason = ""
	return true


func snapshot() -> Dictionary:
	var out := {"schema": VERSION, "serial": serial, "clock_s": clock_s, "selected": selected, "focus": focus,
		"flights": flights.map(func(flight): return flight.snapshot())}
	if _berths.history:
		out.schema = COUPLED
		out.berths = _berths.snapshot(flights)
	return out


func restore(raw: Variant) -> bool:
	if not raw is Dictionary or raw.get("schema") not in [COUPLED, VERSION, LEGACY]:
		return false
	var coupled: bool = raw.schema == COUPLED
	if coupled != raw.has("berths"):
		return false
	var legacy: bool = raw.schema == LEGACY
	if not Records.time_valid(raw.get("clock_s")) or not raw.get("flights") is Array:
		return false
	if (legacy and raw.has("serial")) or (not legacy and not Records.index_valid(raw.get("serial"))):
		return false
	if not Records.index_valid(raw.get("focus")):
		return false
	if raw.flights.is_empty():
		if raw.get("selected") != -1 or raw.focus != 0:
			return false
	elif not Records.index_valid(raw.get("selected")) or raw.selected >= raw.flights.size():
		return false
	var loaded := []
	var last_id := 0
	var counter := int(raw.flights.size() if legacy else raw.serial)
	for entry in raw.flights:
		var restored := Records.read(entry, raw.clock_s, loaded.size() + 1 if legacy else 0)
		if not restored:
			return _reject("Flight history does not match the assembled vehicles.")
		if restored.id <= last_id or restored.id > counter:
			return _reject("Launch numbers disagree with the range history.")
		if not loaded.is_empty() and restored.epoch_s < loaded.back().epoch_s:
			return _reject("Launch times disagree with the range history.")
		last_id = restored.id
		loaded.append(restored)
	if not loaded.is_empty() and raw.focus >= loaded[int(raw.selected)].bodies.size():
		return false
	var berths := Berths.new()
	if not berths.read(loaded, raw.get("berths", []), coupled):
		return _reject("The saved approaches must match both launch histories and their physical vehicles.")
	_berths = berths
	flights = loaded
	serial = counter
	selected = int(raw.selected)
	focus = int(raw.focus)
	clock_s = float(raw.clock_s)
	reason = ""
	return true
