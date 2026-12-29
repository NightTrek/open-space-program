extends RefCounted
## Plan one common-time slice before moving any primary. The target list
## is keyed by launch number, independent of flight order or current focus.
const Flight = preload("res://core/flightline/flight.gd")
const Controller = Flight.Attitude
const Craft = Flight.Craft
var _vehicles := {}
var _tracking: Array[Flight] = []
var _samples := {}
var _checked_s := -1.0


func _init(flights: Array) -> void:
	for f in flights:
		if f.attitude.target_id:
			_tracking.append(f)
	if _tracking:
		for f in flights:
			_vehicles[f.id] = f.bodies[0]


func active() -> bool:
	return not _tracking.is_empty()


func until(finish_s: float) -> float:
	var boundary := finish_s
	var reachable := true
	_samples.clear()
	for flight in _tracking:
		var body: Craft = flight.bodies[0]
		var pilot := flight.attitude
		if not pilot.active():
			continue
		# Each pilot must check the original stop, even if another pilot
		# has already shortened this slice.
		var stop := pilot.sample_limit_s(body, flight.epoch_s, finish_s, finish_s > _checked_s)
		if stop <= flight.epoch_s:
			reachable = false
		boundary = minf(boundary, stop)
		if pilot.due(body):
			_samples[flight.id] = Controller.tracker(body, _vehicles.get(pilot.target_id))
	if reachable:
		_checked_s = finish_s
	return boundary


func sample(flight: Flight) -> Callable:
	return _samples.get(flight.id, Callable())


func valid() -> bool:
	for flight in _tracking:
		var id := flight.attitude.target_id
		if id == flight.id or not _vehicles.has(id):
			return false
	return true


static func companions(selected: Flight, flights: Array) -> Array:
	var choices := []
	if selected:
		for f in flights:
			if f != selected:
				var peer: Craft = f.bodies[0]
				choices.append({"id": f.id, "name": peer.state.name, "craft": peer})
	return choices


static func prepare(selected: Flight, flights: Array, args: Dictionary) -> Controller:
	var candidate := Controller.new()
	if not args.get("mode") is String:
		candidate.reason = "Choose a heading."
		return candidate
	var options := args.duplicate()
	options.erase("mode")
	var target: Craft
	if args.mode == "target":
		var id: Variant = args.get("target_id")
		if Craft.F.whole(id):
			for flight in flights:
				if flight.id == id and flight != selected:
					target = flight.bodies[0]
					break
		if not target:
			candidate.reason = "Choose another active flight to track."
			return candidate
	candidate.engage(selected.bodies[0], args.mode, options, target)
	return candidate
