extends RefCounted
## Immediate geometric estimate for dragging. Only the detached osculating
## trajectory receives impulses. Live flight and rehearsal use rigid engines.
const Craft = preload("res://core/rigid/craft.gd")
const G = preload("res://core/maneuvers/geometry.gd")
const Drive = preload("res://core/maneuvers/drive.gd")
const Coast = preload("res://core/projection/coast.gd")
const F = Craft.F
const Encounter = preload("res://core/maneuvers/encounter.gd")


static func settings(craft: Craft, span: float, steps: int, companion: Craft) -> String:
	if not craft or craft.state.is_empty():
		return "Choose a prepared vehicle."
	if not is_finite(span) or span < 0.0 or steps < 1:
		return "Use a finite nonnegative forecast span and a positive sample count."
	if span * craft.state.hz >= 9223372036854775808.0 - craft.state.tick:
		return "The forecast interval exceeds the flight clock."
	if companion and (companion.state.is_empty() or companion == craft):
		return "Select a second vehicle."
	return ""


static func _ray(out: Dictionary, c: Coast, start: float, until: float, now: float, spacing: float) -> Dictionary:
	var span := until - start
	var extent := c.horizon(span) if span > 0 else 0.0
	for kind in c.events:
		var e: Dictionary = c.events[kind]
		if e.time_s < 0.0 or e.time_s > extent:
			continue
		var event := G.sample(e.position_m, e.velocity_mps, start + e.time_s, now)
		event.kind = kind
		out.events.append(event)
	var count := ceili(extent / spacing) if spacing > 0 else 0
	var last := c.initial
	for i in range(1, count + 1):
		var dt := extent * float(i) / count
		var next := c.at(minf(dt, extent))
		if next.is_empty():
			break
		last = next
		out.points.append(G.sample(last.position_m, last.velocity_mps, start + dt, now))
	return last


static func predict(craft: Craft, nodes: Array, span: float, steps: int, companion: Craft,
		progress: Dictionary = {}) -> Dictionary:
	var error := settings(craft, span, steps, companion)
	if error:
		return G.reject(error)
	if progress and (not progress.get("id") is String or not F.number(progress.get("started_s"))
			or not F.valid(progress.get("target_mps")) or not F.valid(progress.get("delta_mps"))):
		return G.reject("Check the active maneuver's inertial impulse.")
	var now: float = craft.state.elapsed_s
	var out := G.trace("Impulsive estimate")
	var coast := Coast.new()
	if not coast.read(craft.state):
		return G.reject("No orbital solution for this state.")
	var start := now
	var cursor := G.point(craft.state, now)
	cursor.environment = craft.state.environment
	out.points.append(G.point(craft.state, now))
	var d := Drive.read(craft)
	var total := 0.0
	for i in nodes.size() + 1:
		var pending: bool = i < nodes.size() and nodes[i].epoch_s <= now + span
		var until := maxf(start, nodes[i].epoch_s) if pending else now + span
		var p := _ray(out, coast, start, until, now, span / steps)
		cursor.position_m = p.position_m
		cursor.velocity_mps = p.velocity_mps
		if not pending or p.time_s < until - start - 1e-8:
			break
		var mark := G.marker(nodes[i], G.sample(p.position_m, p.velocity_mps, until, now))
		var dv := G.vector(mark.axes, nodes[i])
		if progress and progress.started_s >= 0.0 and progress.id == nodes[i].get("id"):
			# The current orbit already includes delivered impulse. The burn
			# target stays inertial even as the local orbital frame turns.
			dv = F.add(progress.target_mps, progress.delta_mps, -1.0)
			mark.merge(G.terms(mark.axes, until, dv), true)
		out.nodes.append(mark)
		total += F.norm(dv)
		cursor.velocity_mps = F.add(cursor.velocity_mps, dv)
		if not F.valid(cursor.velocity_mps) or not coast.read(cursor):
			return G.reject("This maneuver exceeds the numerical projection.")
		start = until
	out.orbit = G.orbit(cursor)
	out.fuel_kg = Drive.cost(craft.state.mass_kg, total, d.exhaust_mps)
	if total > d.available_mps:
		out.status = "Estimate exceeds active stage capability"
	if companion:
		var target := Coast.new()
		if not target.read(companion.state):
			return G.reject("The companion has no orbital solution.")
		for row in out.points:
			var p := target.at(row.time_s)
			if not p:
				break
			out.companion.append(G.sample(p.position_m, p.velocity_mps, row.epoch_s, now))
		out.closest = Encounter.closest(out.points, out.companion)
	return out
