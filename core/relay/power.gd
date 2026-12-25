extends RefCounted

const Geometry = preload("res://core/relay/geometry.gd")
const LOADS := {
	"command": {"watts": 20.0, "priority": 0, "enabled": true},
	"life": {"watts": 25.0, "priority": 0, "enabled": true},
	"radio": {"watts": 35.0, "priority": 1, "enabled": true},
	"science": {"watts": 20.0, "priority": 2, "enabled": true},
}


static func demand(node: Dictionary) -> float:
	var watts := 0.0
	for load_data in node.loads.values():
		if load_data.enabled:
			watts += load_data.watts
	return watts


static func distribution(node: Dictionary, budget: float) -> Dictionary:
	var tiers := {}
	var grants := {}
	for key in node.loads:
		var device: Dictionary = node.loads[key]
		grants[key] = 0.0
		if device.enabled:
			var rank := int(device.priority)
			if not tiers.has(rank):
				tiers[rank] = []
			tiers[rank].append(key)
	var ranks := tiers.keys()
	ranks.sort()
	for rank in ranks:
		var watts := 0.0
		for key in tiers[rank]:
			watts += node.loads[key].watts
		var share := minf(1.0, budget / watts) if watts > 0 else 0.0
		for key in tiers[rank]:
			grants[key] = share * node.loads[key].watts
		budget = maxf(0.0, budget - watts)
	return grants


static func status(node: Dictionary, epoch: float) -> Dictionary:
	var arc := Geometry.segment(node.track, epoch)
	var p := Geometry.light(arc, epoch)
	p.event = "Sunrise" if p.shadow else "Sunset"
	if arc.end_s >= 0 and arc.end_s - epoch <= p.next_s:
		p.next_s = arc.end_s - epoch
		p.event = "Arc end"
	p.generation_w = 0.0 if p.shadow else node.solar_w
	p.demand_w = demand(node)
	p.net_w = p.generation_w - p.demand_w
	var budget: float = p.demand_w if node.charge_j > 0 else p.generation_w
	p.granted = distribution(node, budget)
	p.online = node.loads.radio.enabled and p.granted.radio >= node.loads.radio.watts
	p.empty_in_s = node.charge_j / -p.net_w if p.net_w < 0 and node.charge_j > 0 else INF
	p.full_in_s = (node.capacity_j - node.charge_j) / p.net_w if p.net_w > 0 else INF
	p.charge_j = node.charge_j
	p.capacity_j = node.capacity_j
	return p


static func _record(node: Dictionary, duration: float, light: float, watts: float,
		end_charge: float, curtailed: float) -> void:
	var produced: float = node.solar_w * light
	var requested := duration * watts
	var usable: float = node.charge_j + produced - end_charge - curtailed
	node.generated_j += produced
	node.curtailed_j += maxf(0.0, curtailed)
	node.consumed_j += clampf(usable, 0.0, requested)
	node.unserved_j += clampf(requested - usable, 0.0, requested)
	node.charge_j = end_charge


static func _linear(node: Dictionary, seconds: float, shadow: bool, watts: float) -> void:
	var sun := 0.0 if shadow else seconds
	var next: float = node.charge_j + node.solar_w * sun - watts * seconds
	_record(node, seconds, sun, watts, clampf(next, 0.0, node.capacity_j), maxf(0.0, next - node.capacity_j))


# Full dawn-to-dawn cycles are a clipped affine map of the previous charge.
# Evaluate one explicitly. From then on all cycles have a monotone drift, or
# every night empties the battery. No iteration over elapsed orbits is needed.
static func _cycles(node: Dictionary, count: float, p: Dictionary, watts: float) -> void:
	if count < 1:
		return
	_linear(node, p.light_s, false, watts)
	_linear(node, p.dark_s, true, watts)
	count -= 1.0
	if count < 1:
		return
	var gain: float = (node.solar_w - watts) * p.light_s
	var loss: float = watts * p.dark_s
	var raw: float = node.charge_j + (gain - loss) * count
	var limit := maxf(0.0, node.capacity_j - loss)
	var final := clampf(raw, 0.0, limit)
	var overflow := maxf(0.0, raw - limit)
	if loss >= node.capacity_j:
		overflow = maxf(0.0, gain - node.capacity_j) * count
	_record(node, count * p.period_s, count * p.light_s, watts, final, overflow)


static func _periodic(node: Dictionary, seconds: float, p: Dictionary, watts: float) -> void:
	var prefix := minf(seconds, p.next_s)
	_linear(node, prefix, p.shadow, watts)
	seconds -= prefix
	if seconds <= 0.0:
		return
	if not p.shadow:
		var night := minf(seconds, p.dark_s)
		_linear(node, night, true, watts)
		seconds -= night
	var count := floorf(seconds / p.period_s)
	_cycles(node, count, p, watts)
	seconds = maxf(0.0, seconds - p.period_s * count)
	if seconds > 0:
		_linear(node, minf(seconds, p.light_s), false, watts)
	if seconds > p.light_s:
		_linear(node, seconds - p.light_s, true, watts)


static func advance(node: Dictionary, start: float, end: float) -> void:
	var watts := demand(node)
	var cursor := start
	while cursor < end:
		var arc := Geometry.segment(node.track, cursor)
		var stop := minf(arc.end_s, end) if arc.end_s >= 0 else end
		var p := Geometry.light(arc, cursor)
		if is_finite(p.period_s):
			_periodic(node, stop - cursor, p, watts)
		else:
			stop = minf(stop, cursor + p.next_s)
			_linear(node, stop - cursor, p.shadow, watts)
		cursor = stop
