extends "res://core/projection/coast.gd"
## A read-only chart segment through measured rigid-body solver ticks.
## Cubic Hermite interpolation preserves the actual velocity at both ends.
## Only the recorded cutoff state seeds the subsequent ballistic orbit.
var _ticks := []


func record(samples: Array, body: String, environment: Dictionary) -> bool:
	_ticks = []
	kind = ""
	if samples.size() < 2:
		return false
	var previous := -INF
	for tick in samples:
		if not tick is Dictionary or tick.get("primary") != body or not F.number(tick.get("epoch_s")) \
				or tick.epoch_s <= previous or not F.valid(tick.get("position_m")) or not F.valid(tick.get("velocity_mps")):
			return false
		previous = tick.epoch_s
	var first: Dictionary = samples.front()
	epoch_s = first.epoch_s
	span_s = previous - epoch_s
	if span_s <= 0.0 or not is_finite(span_s):
		return false
	radius_m = environment.radius_m
	angular = environment.rotation_rps.duplicate()
	_ticks = samples.duplicate(true)
	kind = "Firing"
	initial = _sample(first.position_m.duplicate(), first.velocity_mps.duplicate(), 0.0)
	return true


func at(seconds: float) -> Dictionary:
	if not _ticks or not is_finite(seconds) or seconds < 0.0 or seconds > span_s:
		return {}
	var lo := 0
	var hi := _ticks.size() - 1
	while lo + 1 < hi:
		var mid := (lo + hi) >> 1
		if _ticks[mid].epoch_s - epoch_s <= seconds:
			lo = mid
		else:
			hi = mid
	var a: Dictionary = _ticks[lo]
	var b: Dictionary = _ticks[hi]
	if seconds == span_s:
		return _sample(b.position_m.duplicate(), b.velocity_mps.duplicate(), seconds)
	var dt: float = b.epoch_s - a.epoch_s
	var u: float = (seconds - (a.epoch_s - epoch_s)) / dt
	# Work with displacements even in the stellar frame.
	var d := F.add(b.position_m, a.position_m, -1.0)
	var slope := F.scale(a.velocity_mps, dt)
	var q := F.add(F.add(F.scale(d, 3.0), slope, -2.0), b.velocity_mps, -dt)
	var k := F.add(F.add(slope, b.velocity_mps, dt), d, -2.0)
	var p := F.add(a.position_m, F.add(slope, F.add(q, k, u), u), u)
	var v := F.add(a.velocity_mps, F.add(q, k, 1.5 * u), 2.0 * u / dt)
	return _sample(p, v, seconds)


func horizon(requested_s := 0.0) -> float:
	return minf(span_s, requested_s) if requested_s > 0 else span_s


func curve(_steps: int, horizon_s := 0.0, _turns := 0.0) -> Array:
	var stop := horizon(horizon_s)
	var rows := []
	for tick in _ticks:
		var t: float = tick.epoch_s - epoch_s
		if t >= stop:
			break
		rows.append(_sample(tick.position_m.duplicate(), tick.velocity_mps.duplicate(), t))
	if _ticks:
		rows.append(at(stop))
	return rows
