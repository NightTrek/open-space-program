extends RefCounted

const Geometry = preload("res://core/relay/geometry.gd")
const Power = preload("res://core/relay/power.gd")


static func radio(repeater := false) -> Dictionary:
	return {"enabled": true, "pointed": true, "repeater": repeater, "rate_bps": 128000.0,
		"range_m": 6.0e10, "band": "X"}


static func unavailable(why: String) -> Dictionary:
	return {"ok": false, "reason": why, "path": [], "distance_m": 0.0, "rate_bps": 0.0, "light_s": 0.0}


static func _powered(node: Dictionary, epoch: float) -> bool:
	return not node.has("loads") or Power.status(node, epoch).online


static func vertices(state: Dictionary, sender: String) -> Dictionary:
	var all: Dictionary = state.hubs.duplicate()
	for id in state.nodes:
		if id == sender or state.nodes[id].radio.repeater:
			all[id] = state.nodes[id]
	var band: String = state.nodes[sender].radio.band
	for id in all.keys():
		var r: Dictionary = all[id].radio
		if not r.enabled or not r.pointed or r.band != band:
			all.erase(id)
	return all


static func _edge(a: Dictionary, b: Dictionary, origin: Dictionary, dest: Dictionary, epoch: float) -> Dictionary:
	var distance := Geometry.distance(origin, dest)
	if distance > minf(a.range_m, b.range_m):
		return {"reason": "Out of range"}
	var obstruction := Geometry.blocked(origin, dest, epoch)
	if obstruction:
		return {"reason": "Behind " + obstruction.capitalize()}
	return {"distance_m": distance, "seconds_per_bit": 1.0 / minf(a.rate_bps, b.rate_bps)}


# Earliest predicted delivery under independent, serial store-and-forward
# links. Stable ID ordering breaks equal-cost paths without a hidden seed.
static func route(state: Dictionary, sender: String, epoch: float, bits: float) -> Dictionary:
	var node: Dictionary = state.nodes[sender]
	if not node.radio.enabled:
		return unavailable("Antenna off")
	if not node.radio.pointed:
		return unavailable("Antenna unpointed")
	if not _powered(node, epoch):
		return unavailable("Radio needs power")
	var all := vertices(state, sender)
	if not all.has("cairn"):
		return unavailable("Incompatible band")
	var direct := "No visible path"
	var points := {}
	for id in all.keys():
		if not _powered(all[id], epoch):
			all.erase(id)
			continue
		points[id] = Geometry.position(all[id].track, epoch)
	var unvisited := all.keys()
	unvisited.sort()
	var best := {sender: {"cost": 0.0, "distance": 0.0, "per_bit": 0.0, "path": [sender]}}
	while not unvisited.is_empty():
		var here := ""
		var cost := INF
		for id in unvisited:
			if id in best and best[id].cost < cost:
				here = id
				cost = best[id].cost
		if here.is_empty():
			break
		var via: Dictionary = best[here]
		if here == "cairn":
			return {"ok": true, "reason": "", "path": via.path, "distance_m": via.distance,
				"rate_bps": 1.0 / via.per_bit, "delivery_s": via.cost,
				"light_s": via.distance / Geometry.C if state.light_delay else 0.0}
		unvisited.erase(here)
		for next in unvisited:
			var edge := _edge(all[here].radio, all[next].radio, points[here], points[next], epoch)
			if edge.has("reason"):
				if here == sender and next == "cairn":
					direct = edge.reason
				continue
			var distance: float = via.distance + edge.distance_m
			var per_bit: float = via.per_bit + edge.seconds_per_bit
			var arrival := per_bit * bits + (distance / Geometry.C if state.light_delay else 0.0)
			if not best.has(next) or arrival < best[next].cost:
				best[next] = {"cost": arrival, "distance": distance, "per_bit": per_bit, "path": via.path + [next]}
	return unavailable(direct)


static func next_change(state: Dictionary, sender: String, epoch: float, battery_epoch: float) -> float:
	var all := vertices(state, sender)
	if not all.has("cairn") or not all.has(sender):
		return INF
	var earliest := INF
	var ids := all.keys()
	for i in ids.size():
		var current: Dictionary = all[ids[i]]
		var a := Geometry.segment(current.track, epoch)
		if current.has("loads"):
			var p := Power.status(current, epoch)
			earliest = minf(earliest, minf(p.next_s, p.empty_in_s - (epoch - battery_epoch)))
		for j in i:
			var other: Dictionary = all[ids[j]]
			var b := Geometry.segment(other.track, epoch)
			var reach := minf(current.radio.range_m, other.radio.range_m)
			earliest = minf(earliest, Geometry.contact_in(a, b, epoch, reach, earliest))
	return earliest


# Evaluate propagation at the last bit's departure, independently of the
# scheduler's jump size. Refine reception against the moving next endpoint.
static func reception(state: Dictionary, path: Array, epoch: float) -> float:
	if not state.light_delay:
		return epoch
	var now := epoch
	for i in range(1, path.size()):
		var source: Dictionary = state.nodes.get(path[i - 1], state.hubs.get(path[i - 1]))
		var receiver: Dictionary = state.nodes.get(path[i], state.hubs.get(path[i]))
		var start := Geometry.position(source.track, now)
		var arrival := now
		for _iteration in 8:
			var finish := Geometry.position(receiver.track, arrival)
			var next := now + Geometry.distance(start, finish) / Geometry.C
			if next == arrival:
				break
			arrival = next
		now = arrival
	return now


# Cheap impossibility bound for quiet long coasts. An unpowered or out-of-
# range queue must not schedule an eclipse event every orbit indefinitely.
static func _outer(arc: Dictionary) -> float:
	var e: float = arc.arc.get("e", 0.0)
	return arc.radius_m * (1.0 + e) if e < 1.0 else INF


static func _possible_arc(a: Dictionary, b: Dictionary, reach: float) -> bool:
	var ra: float = a.radius_m
	var rb: float = b.radius_m
	if a.primary == b.primary:
		if not a.arc.is_empty() or not b.arc.is_empty():
			var inner_a := ra * absf(1.0 - a.arc.get("e", 0.0))
			var inner_b := rb * absf(1.0 - b.arc.get("e", 0.0))
			return inner_a - _outer(b) <= reach and inner_b - _outer(a) <= reach
		if absf(ra - rb) > reach:
			return false
		if a.omega == b.omega:
			var radius: float = Geometry.BODIES[a.primary].radius_m
			var sep: float = a.angle_rad - b.angle_rad - a.omega * (a.start_s - b.start_s)
			var horizon := acos(clampf(radius / ra, -1.0, 1.0)) + acos(clampf(radius / rb, -1.0, 1.0))
			var d2 := (ra - rb) ** 2 + 4.0 * ra * rb * sin(0.5 * sep) ** 2
			return absf(wrapf(sep, -PI, PI)) <= horizon and d2 <= reach * reach
		return true
	if "star" in [a.primary, b.primary]:
		return true
	var distance: float = Geometry.BODIES.skein.orbit_m
	if "orra" in [a.primary, b.primary]:
		distance = Geometry.BODIES.orra.orbit_m - Geometry.BODIES.vela.orbit_m
		if "skein" in [a.primary, b.primary]:
			distance -= Geometry.BODIES.skein.orbit_m
	return distance - _outer(a) - _outer(b) <= reach


static func possible_from(state: Dictionary, sender: String, epoch: float) -> float:
	var all := vertices(state, sender)
	if not all.has("cairn") or not all.has(sender):
		return INF
	var wake := INF
	var frontier := [sender]
	var visited := {sender: true}
	while not frontier.is_empty():
		var a: Dictionary = all[frontier.pop_back()]
		var arc_a := Geometry.segment(a.track, epoch)
		for id in all:
			if visited.has(id):
				continue
			var b: Dictionary = all[id]
			var arc_b := Geometry.segment(b.track, epoch)
			var reach := minf(a.radio.range_m, b.radio.range_m)
			if _possible_arc(arc_a, arc_b, reach):
				if id == "cairn":
					return _blackout_until(state, sender, epoch)
				frontier.append(id)
				visited[id] = true
			else:
				for arc in [arc_a, arc_b]:
					if arc.end_s >= 0.0:
						wake = minf(wake, arc.end_s)
	return wake


# A distant transmitter can spend weeks behind Vela. The angle to the
# ground station can never exceed its own horizon (at most PI/2), plus
# two horizon angles per intermediate repeater, even in perfect alignment.
# The perpendicular distance to that cone and the range deficit each give
# lower bounds on travel. Recompute at every arc boundary.
static func _blackout_until(state: Dictionary, sender: String, epoch: float) -> float:
	var node: Dictionary = state.nodes[sender]
	var arc := Geometry.segment(node.track, epoch)
	if arc.primary == "vela" and arc.arc.is_empty():
		return epoch
	var latest: float = arc.end_s if arc.end_s >= 0 else INF
	var reach := 0.0
	var limit := PI / 2.0
	var surface: float = Geometry.BODIES.vela.radius_m
	for id in vertices(state, sender):
		if id == sender:
			continue
		var other: Dictionary = state.hubs.get(id, state.nodes.get(id))
		var b := Geometry.segment(other.track, epoch)
		if b.primary != "vela" or not b.arc.is_empty():
			return epoch
		reach = maxf(reach, b.radius_m + minf(other.radio.range_m, node.radio.range_m))
		limit += 2.0 * acos(clampf(surface / b.radius_m, -1.0, 1.0))
	var ground := Geometry.segment(state.hubs.cairn.track, epoch)
	if ground.omega != 0.0:
		return epoch
	var point := Geometry.position(node.track, epoch)
	var distance := sqrt(point.x_m * point.x_m + point.y_m * point.y_m)
	var angle := absf(wrapf(atan2(point.y_m, point.x_m) - ground.angle_rad, -PI, PI))
	var deficit := maxf(distance - reach, distance * sin(maxf(0.0, angle - limit)))
	var speed := Geometry.relative_speed(arc)
	if deficit <= 0.0:
		return epoch
	return minf(latest, epoch + deficit / speed) if speed > 0 else latest
