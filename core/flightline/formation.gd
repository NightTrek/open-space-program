extends RefCounted
## An operation borrows two flight primaries. It neither owns detached stages
## nor creates shadow vehicles. Both flight logs retain the same event at the
## corresponding local launch age, including release between clock updates.
const Flight = preload("res://core/flightline/flight.gd")
const Pair = preload("res://core/berthing/pair.gd")
const PREFIX := "Berth  /  "
const OPEN := "Begin"
const INITIAL := "Rehearsal"
const CLOSE := "End"
const RELEASE_FIRST := "Release the joint before taking independent control."
var lead: Flight
var receiver: Flight
var pair: Pair
var locked := false
var reason := ""
var _offset_s := 0.0
var _receiver_start_s := 0.0
var _cursor := 0


func _init(first: Flight, second: Flight, session: Pair) -> void:
	lead = first
	receiver = second
	pair = session
	_receiver_start_s = receiver.bodies[0].state.elapsed_s
	_offset_s = receiver.bodies[0].state.elapsed_s - lead.bodies[0].state.elapsed_s


func ids() -> Array:
	return [lead.id, receiver.id]


func ready() -> bool:
	if pair.primary != lead.bodies[0] or pair.target != receiver.bodies[0] or pair.prescribed:
		return false
	if not Pair.Frames.comparable(pair.primary, pair.target):
		return false
	for flight in [lead, receiver]:
		if flight.steering_count():
			return false
	return true


static func label(first: int, second: int, kind: String) -> String:
	return PREFIX + "%d → %d  /  %s" % [first, second, kind]


func _log(kind: String, at: float) -> void:
	var title := label(lead.id, receiver.id, kind)
	lead.berth_event(title, at)
	receiver.berth_event(title, receiver_age(at))


func receiver_age(primary_age: float) -> float:
	# Subtracting two very different launch ages and adding their
	# difference back can round a same-instant order before the handover.
	return maxf(_receiver_start_s, primary_age + _offset_s)


func _event(kind: String, at: float) -> void:
	_log(kind, at)
	_cursor += 1
	locked = kind == "Locked"


func begin(rehearsal: bool) -> void:
	lead.hand_over()
	receiver.hand_over()
	var title := label(lead.id, receiver.id, INITIAL if rehearsal else OPEN)
	lead.berth_event(title, pair.primary.state.elapsed_s)
	receiver.berth_event(title, pair.target.state.elapsed_s)


func close() -> void:
	lead.hand_over()
	receiver.hand_over()
	_log(CLOSE, pair.primary.state.elapsed_s)


func command(action: String, args: Dictionary) -> bool:
	if not pair.command(action, args):
		reason = pair.reason
		return false
	# Commands including release can publish an event without advancing.
	# During a time jump the contact callback consumes just the new suffix.
	var events: Array = pair.view().events
	for index in range(_cursor, events.size()):
		_event(events[index].kind, events[index].time_s)
	reason = ""
	return true


func _stop_age(finish: float) -> float:
	# A solved fractional age converted from ticks can round a few ulps
	# above the repeated absolute endpoint. Never try to reverse a tick.
	return maxf(finish - lead.epoch_s, pair.primary.state.elapsed_s)


func can_advance(seconds: float, finish: float, absolute: bool) -> bool:
	return pair.can_advance(_stop_age(finish), true) if absolute else pair.can_advance(seconds)


func advance(seconds: float, finish: float, absolute: bool) -> bool:
	if absolute:
		return pair.advance_to(_stop_age(finish), _event, lead.berth_event, receiver.berth_event)
	return pair.advance(seconds, _event, lead.berth_event, receiver.berth_event)


func snapshot() -> Dictionary:
	return {"primary_id": lead.id, "target_id": receiver.id, "session": pair.snapshot(false)}


func resume(record: Dictionary, start_a: float, start_b: float) -> bool:
	if not record.get("schema") is String or not record.get("prescribed") is bool:
		return false
	if record.has("primary") or record.has("target") or record.prescribed:
		return false
	if not pair.restore(record, lead.bodies[0], receiver.bodies[0]) or not ready():
		return false
	if start_a < 0 or start_b < 0 or record.clock_offset_s != start_b - start_a:
		return false
	_receiver_start_s = start_b
	_offset_s = record.clock_offset_s
	_cursor = record.program.events.size()
	locked = record.program.mode == "locked"
	return true
