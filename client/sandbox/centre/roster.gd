extends RefCounted
## Detached choices for a paused workshop. Rows are never commands. Resolve
## a row again on activation, even if an old flight number still exists.
const Home := preload("res://core/flightline/home_bearing.gd")
const Line := preload("res://core/flightline/runway.gd")


static func seats(line: Line) -> Array[Dictionary]:
	var choices: Array[Dictionary] = []
	for i in line.flights.size():
		var flight: Line.Flight = line.flights[i]
		for piece in flight.bodies.size():
			var state: Dictionary = flight.bodies[piece].state
			var phase: String = state.phase
			if piece == 0 and flight.aircraft.active():
				phase = flight.aircraft.status
			choices.append({
				"scope": Home.subject(line, i, piece), "name": flight.blueprint.name,
				"active": i == line.selected and piece == line.focus,
				"phase": phase, "age_s": state.elapsed_s, "altitude_m": state.altitude_m,
				"mass_kg": state.mass_kg, "fuel_kg": state.fuel_kg, "bay": state.bay,
			})
	return choices


static func find(line: Line, scope: Dictionary) -> int:
	if not scope.get("flight_id") is int or not scope.get("piece") is int:
		return -1
	for i in line.flights.size():
		if line.flights[i].id == scope.flight_id:
			return i if Home.subject(line, i, scope.piece) == scope else -1
	return -1


static func inspect(line: Line, scope: Dictionary) -> Dictionary:
	var i := find(line, scope)
	return Home.read_piece(line, i, scope.piece) if i >= 0 else {}
