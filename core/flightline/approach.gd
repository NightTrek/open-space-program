extends RefCounted
## A transient plan for two particular primary vehicles. The range alone
## can advance the clock or hand the two pilots to final approach.
const Line = preload("res://core/flightline/runway.gd")
const Standoff = preload("res://core/berthing/standoff.gd")
const Pair = Line.Pair
const Flight = Line.Flight
const Drive = Line.BurnQueue.Drive
const STALE := "The flights or their controls changed. Rehearse again."
var result := {}
var reason := ""
var installed := false
var armed := false
var _line: Line
var _a: Flight
var _b: Flight
var _first := 0
var _second := 0
var _number := 0
var _waiting := false
var _stamp := {}
var _before_kg := 0.0
var _actual: Pair
var _predicted: Pair


func _reject(text: String) -> bool:
	reason = text
	return false


func discard() -> void:
	_number += 1
	_waiting = false
	_stamp = {}
	_predicted = null
	reason = ""
	result = {}
	installed = false
	armed = false


func _find(id: int) -> Flight:
	for flight in _line.flights:
		if flight.id == id:
			return flight
	return null


func attach(line: Line, primary_id: int, target_id: int, first: int, second: int) -> bool:
	discard()
	_line = line
	_actual = null
	_a = _find(primary_id)
	_b = _find(target_id)
	if not _a or not _b or _a == _b:
		return _reject("Select two different launches.")
	if line.berthing(primary_id) or line.berthing(target_id):
		return _reject("End the existing approach before assigning another.")
	var pair := Pair.new()
	if not pair.bind(_a.bodies[0], _b.bodies[0], first, second):
		return _reject(pair.reason)
	_actual = pair
	var view := pair.view()
	_first = view.a.id
	_second = view.b.id
	return true


func now() -> Pair:
	# A restore can replace every launch with a new object with the same ID.
	if not _actual or not _line.flights.has(_a) or not _line.flights.has(_b):
		return null
	if _line.berthing(_a.id) or _line.berthing(_b.id):
		return null
	if _actual.primary != _a.bodies[0] or _actual.target != _b.bodies[0]:
		return null
	return _actual


func predicted() -> Pair:
	return _predicted


func spent_kg() -> float:
	return _a.bodies[0].state.burned_kg - _before_kg


func _state(flight: Flight) -> Array:
	return [flight.epoch_s, flight.bodies[0].snapshot(), flight.burns.snapshot(),
		flight.pilot.snapshot(), flight.attitude.snapshot(), flight.aircraft.snapshot()]


func _capture() -> Dictionary:
	return {"time": _line.clock_s, "a": _state(_a), "b": _state(_b)}


func _current() -> bool:
	return (now() != null and _stamp == _capture()) or _reject(STALE)


## The callable only owns isolated vehicles, port numbers, timing and a
## request number. Its first argument is a thread-safe cancellation probe.
func prepare(delay_s: float, span_s: float, distance_m: float) -> Callable:
	discard()
	if not now():
		reason = STALE
	elif delay_s < 0 or not is_finite(delay_s):
		reason = "Enter a finite departure delay of zero or more seconds."
	elif span_s <= 0 or not is_finite(span_s):
		reason = "Enter a positive flight time in seconds."
	elif distance_m < 0 or not is_finite(distance_m):
		reason = "Enter a distance of zero or more metres ahead of the target."
	if reason:
		return Callable()
	var actor := Drive.clone(_actual.primary)
	var peer := Drive.clone(_actual.target)
	if not actor or not peer:
		reason = "Unable to isolate the two flights."
		return Callable()
	_before_kg = actor.state.burned_kg
	_stamp = _capture()
	_waiting = true
	return _solve.bind(_number, actor, peer, _first, _second,
		actor.state.elapsed_s + delay_s, span_s, distance_m)


static func _solve(stop: Callable, number: int, actor: Line.Craft, peer: Line.Craft, first: int,
		second: int, departure_s: float, span_s: float, distance_m: float) -> Dictionary:
	return {"number": number, "plan": Standoff.solve(actor, peer, first, second,
		departure_s, span_s, distance_m, stop)}


func receive(delivery: Dictionary) -> bool:
	if not _waiting or delivery.get("number") != _number:
		return false
	_waiting = false
	if not _current():
		return false
	var plan: Dictionary = delivery.plan
	if not plan.ok:
		return _reject(plan.reason)
	var predicted_a := Drive.clone(_actual.primary)
	var predicted_b := Drive.clone(_actual.target)
	if not predicted_a or not predicted_b or not predicted_a.restore(plan.chaser_state) \
			or not predicted_b.restore(plan.receiver_state):
		return _reject("Could not assemble the arrival preview.")
	predicted_a.reference = _actual.primary.reference
	predicted_b.reference = _actual.target.reference
	var pair := Pair.new()
	if not pair.bind(predicted_a, predicted_b, _first, _second):
		return _reject(pair.reason)
	_predicted = pair
	result = plan
	reason = ""
	return true


func _command(action: String, args := {}) -> bool:
	if not _current():
		return false
	var before := _line.selected
	var piece := _line.focus
	if not _line.select(_line.flights.find(_a)):
		return _reject(_line.reason)
	if not _line.burn(action, args):
		var error := _line.reason
		_line.select(before, piece)
		return _reject(error)
	_stamp = _capture()
	reason = ""
	return true


func install() -> bool:
	if not result or installed:
		return _reject("Rehearse the two burns first.")
	installed = _command("replace", {"nodes": result.nodes})
	return installed


func arm() -> bool:
	if not installed or armed:
		return _reject("Load the rehearsed burns before arming.")
	armed = _command("arm")
	return armed


## Facts for the pilot before replacing a draft. The receiver is propagated
## with its current physical inputs, without running a second automatic pilot.
func departure() -> Dictionary:
	if not now():
		return {}
	var budget := Drive.read(_actual.primary)
	return {"usable_kg": budget.usable_kg, "available_mps": budget.available_mps,
		"thrust_n": budget.thrust_n, "count": _a.burns.snapshot().nodes.size(),
		"automatic": _a.steering_count() > 0,
		"target_pilot": _b.steering_count() > 0}
