extends RefCounted
## Physical vehicles share a local range clock. Each flight owns the immutable
## blueprint it launched with. Every release adds a separately integrated body.
const Flight = preload("res://core/flightline/flight.gd")
const Records = preload("res://core/flightline/records.gd")
const VERSION := "flightline/1"
var flights := []
var selected := -1
var focus := 0
var clock_s := 0.0
var reason := ""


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


func current() -> Flight:
	return flights[selected] if selected >= 0 else null


func retire(index: int) -> bool:
	if index < 0 or index >= flights.size():
		return _reject("Choose a test flight to retire.")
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


func launch(blueprint_data: Dictionary) -> bool:
	var flight := Flight.new()
	if not flight.launch(blueprint_data, clock_s):
		return _reject(flight.reason)
	flights.append(flight)
	return select(flights.size() - 1)


func guide(target_m: float) -> bool:
	if not computer():
		return _reject("Select the primary vehicle for guidance.")
	reason = ""
	return current().guide(target_m) or _reject(current().reason)


func command(id: String, value := 0.0) -> bool:
	if selected < 0:
		return _reject("Choose a flight first.")
	reason = ""
	return current().command(focus, id, value) or _reject(current().reason)


func advance(seconds: float) -> bool:
	if not is_finite(seconds) or seconds < 0 or not is_finite(clock_s + seconds):
		return _reject("Check the elapsed time.")
	if seconds == 0:
		return true
	for flight in flights:
		for body in flight.bodies:
			if body.state.tick + seconds * body.state.hz >= 9223372036854775808.0:
				return _reject("The flight clock cannot represent that instant.")
	for flight in flights:
		if not flight.advance(seconds):
			return _reject(flight.reason)
	clock_s += seconds
	reason = ""
	return true


func snapshot() -> Dictionary:
	return {"schema": VERSION, "clock_s": clock_s, "selected": selected, "focus": focus,
		"flights": flights.map(func(flight): return flight.snapshot())}


func restore(raw: Variant) -> bool:
	if not raw is Dictionary or raw.get("schema") != VERSION or not Records.time_valid(raw.get("clock_s")) or not raw.get("flights") is Array:
		return false
	if not Records.index_valid(raw.get("focus")):
		return false
	if raw.flights.is_empty():
		if raw.get("selected") != -1 or raw.focus != 0:
			return false
	elif not Records.index_valid(raw.get("selected")) or raw.selected >= raw.flights.size():
		return false
	var loaded := []
	for entry in raw.flights:
		var restored := Records.read(entry, raw.clock_s)
		if not restored:
			return _reject("Flight history does not match the assembled vehicles.")
		loaded.append(restored)
	if not loaded.is_empty() and raw.focus >= loaded[int(raw.selected)].bodies.size():
		return false
	flights = loaded
	selected = int(raw.selected)
	focus = int(raw.focus)
	clock_s = float(raw.clock_s)
	reason = ""
	return true
