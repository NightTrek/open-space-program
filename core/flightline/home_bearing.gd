extends RefCounted
## A detached observation of the selected piece. Bearings increase clockwise
## from local north. This is a surface arc, not a flight path or slant range.
const Runway := preload("res://core/flightline/runway.gd")
const Ground := preload("res://core/descent/ground.gd")
const EMPTY := {}


## Only process-local identities belong in the watch scope. A restored flight
## can reuse the same launch number, piece index and primary.
static func subject(line: Runway, index: int, piece: int) -> Dictionary:
	if not line or index < 0 or index >= line.flights.size():
		return EMPTY
	var flight: Runway.Flight = line.flights[index]
	if piece < 0 or piece >= flight.bodies.size():
		return EMPTY
	var craft: Runway.Craft = flight.bodies[piece]
	var key := flight.primary_key(piece)
	key.make_read_only()
	var out := {"line_instance": line.get_instance_id(), "flight_instance": flight.get_instance_id(),
		"craft_instance": craft.get_instance_id(), "flight_id": flight.id, "piece": piece,
		"primary_key": key}
	out.make_read_only()
	return out


# Flight events are sorted by age and piece. A command in the pending
# fraction can already be in the log when an earlier crossing is resolved.
# At the solved boundary, ties within one piece preserve insertion order.
static func _cursor(events: Array, piece: int, state: Dictionary) -> Dictionary:
	var at := {"time": state.tick / float(state.hz), "body": piece, "size": events.size(), "ties": 0}
	if events and events.back().time >= at.time:
		at.ties = events.bsearch_custom(at, Runway.Flight.precedes, false) \
			- events.bsearch_custom(at, Runway.Flight.precedes)
	at.make_read_only()
	return at


## Call with the previous reading before carrying a watch into a new one.
## A visit to another frame can begin and end in just one completed tick.
static func continues(line: Runway, previous: Dictionary) -> bool:
	var scope := subject(line, line.selected, line.focus) if line else EMPTY
	var at: Variant = previous.get("history")
	if not scope or scope != previous.get("scope") or not at is Dictionary or not at:
		return false
	var events := line.current().events
	if events.size() <= at.size:
		return events.size() == at.size
	var first: int = events.bsearch_custom(at, Runway.Flight.precedes) + at.ties
	for i in range(first, events.size()):
		var event: Dictionary = events[i]
		if event.body == line.focus and event.kind.begins_with(Runway.Flight.Reference.PREFIX):
			return false
	return true


static func _point(key: Dictionary, site: Dictionary) -> Dictionary:
	if not Ground.F.number(site.get("lat_rad")) or not Ground.F.number(site.get("lon_rad")) \
			or absf(site.lat_rad) > PI / 2.0:
		return EMPTY
	var point := {"primary_key": key, "lat_rad": float(site.lat_rad), "lon_rad": float(site.lon_rad)}
	point.make_read_only()
	return point


# fposmod of a tiny negative angle can round to exactly one turn.
static func _angle(value: Variant) -> Variant:
	return 0.0 if value == TAU else value


static func _target(out: Dictionary, flight: Runway.Flight, mark: Dictionary) -> void:
	var key: Dictionary = out.scope.primary_key
	var launched: bool = not flight.events.is_empty() and flight.events[0].kind in ["On pad", "On runway"]
	if launched and flight.origin == key:
		out.launch = _point(key, flight.pad)
	if mark:
		if not mark.get("primary_key") is Dictionary or mark.primary_key != key:
			out.target_reason = "This mark belongs to another frame."
			return
		out.target = _point(key, mark)
		if not out.target:
			out.target_reason = "This mark has no valid coordinates."
	else:
		out.target = out.launch
		if not out.launch:
			out.target_reason = "Launch point is on another body." if launched else "No ground launch in this flight."


## Retain point to mark the location underneath the vehicle. An empty mark
## selects the recorded launch point, independent of the next rollout.
## speed_mps is horizontal speed over the rotating ground. A missing track
## leaves both signed components undefined, even when the bearing is known.
static func read(line: Runway, mark: Dictionary = {}) -> Dictionary:
	return read_piece(line, line.selected if line else -1, line.focus if line else -1, mark)


## Inspect one named seat without changing the piece receiving commands.
static func read_piece(line: Runway, index: int, piece: int, mark: Dictionary = {}) -> Dictionary:
	var out := {"ok": false, "reason": "Select a flight to observe.", "scope": subject(line, index, piece), "history": EMPTY,
		"point": EMPTY, "launch": EMPTY, "target": EMPTY, "source": "mark" if mark else "launch",
		"target_reason": "", "epoch_s": null, "pending_s": null, "altitude_m": null,
		"speed_mps": null, "climb_mps": null, "track_rad": null, "bearing_rad": null,
		"distance_m": null, "along_m": null, "cross_m": null}
	if not out.scope:
		return out
	var flight: Runway.Flight = line.flights[index]
	var craft: Runway.Craft = flight.bodies[piece]
	out.reason = "No known ground surface for this piece."
	var profile := Runway.Origins.environment(out.scope.primary_key)
	var state := craft.state
	if not profile or not state or not state.environment.surface \
			or state.environment.mu != profile.mu or state.environment.radius_m != profile.radius_m:
		return out
	# Pending time belongs to the clock, not the solved position. Ground
	# removes the surface velocity at the same epoch before resolving track.
	var epoch := craft.solved_epoch_s()
	var here := Ground.sample(state, state.environment, epoch)
	if not here:
		out.reason = "No valid ground position for this piece."
		return out
	out.ok = true
	out.reason = ""
	out.history = _cursor(flight.events, piece, state)
	out.epoch_s = epoch
	out.pending_s = state.partial_tick / float(state.hz)
	out.point = _point(out.scope.primary_key, here)
	out.altitude_m = here.altitude_m
	out.speed_mps = here.horizontal_mps
	out.climb_mps = here.vertical_mps
	out.track_rad = _angle(here.heading_rad)
	_target(out, flight, mark)
	if out.target:
		# Ground.sample collapses longitude at a pole. Avoid reconstructing a
		# slightly different radius vector from the exact fix just marked.
		var there := here if out.target == out.point else Ground.site(out.target.lat_rad, out.target.lon_rad)
		var offset := Ground.offset(here, there)
		out.distance_m = offset.distance_m
		out.bearing_rad = _angle(offset.bearing_rad)
		if out.track_rad != null:
			out.along_m = offset.along_m
			out.cross_m = offset.cross_m
	return out
