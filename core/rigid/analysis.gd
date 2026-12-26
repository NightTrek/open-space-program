extends RefCounted
## Optional telemetry observes the solver. Commands and forces never read
## these measurements to alter the flight, lock an action or destroy a part.
const F = preload("res://core/rigid/frame.gd")
const Structure = preload("res://core/rigid/structure.gd")
const Thermal = preload("res://core/rigid/thermal.gd")
const Orbit = preload("res://core/rigid/orbit.gd")
const HEAT := ["temperature_k", "peak_temperature_k", "peak_temperature_s", "heat_flux_w_m2",
	"peak_flux_w_m2", "absorbed_j", "radiated_j", "conducted_j", "phase_j"]
const PEAKS := {"peak_temperature_k": "hot_part", "peak_load_n": "loaded_part",
	"peak_stress_pa": "stressed_part", "peak_impact_ns": "impact_part"}
const FORCES := ["force_n", "moment_nm", "applied_n", "impact_vector_ns", "impact_moment_nms", "impact_point_m"]


static func empty() -> Dictionary:
	return {"enabled": false, "records": {}, "order": [], "passive": {},
		"peak_temperature_k": 0.0, "hot_part": 0, "peak_load_n": 0.0, "loaded_part": 0,
		"peak_stress_pa": 0.0, "stressed_part": 0, "peak_impact_ns": 0.0, "impact_part": 0,
		"arrival_s": 0.0, "absorbed_j": 0.0, "radiated_j": 0.0, "phase_j": 0.0}


static func _record(a: Dictionary, temperature: float, epoch: float) -> Dictionary:
	var t := {"temperature_k": temperature, "peak_temperature_k": temperature, "peak_temperature_s": epoch,
		"heat_flux_w_m2": 0.0, "peak_flux_w_m2": 0.0, "absorbed_j": 0.0, "radiated_j": 0.0,
		"conducted_j": 0.0, "phase_j": 0.0, "capacity_j_k": a.heat.capacity,
		"reference_k": a.d.get("temperature_k", 0.0), "section_m2": a.joint.area,
		"load_n": 0.0, "peak_load_n": 0.0, "peak_load_s": 0.0, "peak_moment_nm": 0.0,
		"axial_n": 0.0, "shear_n": 0.0, "bending_nm": 0.0, "torsion_nm": 0.0,
		"stress_pa": 0.0, "peak_stress_pa": 0.0, "peak_stress_s": 0.0,
		"impact_ns": 0.0, "impact_s": 0.0, "history": []}
	for key in FORCES:
		t[key] = F.ZERO
	return t


static func summary(data: Dictionary) -> void:
	for metric in PEAKS:
		data[metric] = 0.0
		data[PEAKS[metric]] = 0
	for key in ["arrival_s", "absorbed_j", "radiated_j", "phase_j"]:
		data[key] = 0.0
	for id in data.order:
		var t: Dictionary = data.records[str(id)]
		for key in PEAKS:
			var value: float = t.impact_ns if key == "peak_impact_ns" else t[key]
			if value > data[key]:
				data[key] = value
				data[PEAKS[key]] = id
				if key == "peak_impact_ns":
					data.arrival_s = t.impact_s
		data.absorbed_j += t.absorbed_j
		data.radiated_j += t.radiated_j
		data.phase_j += t.phase_j


static func prepare(rows: Dictionary, data: Dictionary) -> void:
	Structure.prepare(rows)
	Thermal.prepare(rows)
	data.order = rows.keys()
	data.order.sort_custom(func(i, j): return rows[i].depth > rows[j].depth if rows[i].depth != rows[j].depth else i < j)


static func attach(rows: Dictionary, s: Dictionary, temperatures := {}) -> bool:
	var data: Dictionary = s.analysis
	if data.records.is_empty():
		prepare(rows, data)
		for a in rows.values():
			var id := str(a.r.id)
			var temperature = temperatures.get(id, temperatures.get(a.r.id, Thermal.INITIAL_K))
			if not F.number(temperature) or temperature < 0:
				return false
			data.records[id] = _record(a, temperature, s.elapsed_s)
	data.enabled = true
	data.passive = {}
	summary(data)
	return true


static func subset(rows: Dictionary, s: Dictionary) -> void:
	var data: Dictionary = s.analysis
	if data.records.is_empty():
		return
	data.passive = {}
	var keep := {}
	for id in rows:
		keep[str(id)] = data.records[str(id)]
	data.records = keep
	prepare(rows, data)
	summary(data)


static func _history(t: Dictionary, at: float) -> void:
	# Store measured maxima in one-second intervals. Preserve contact
	# timing separately, at the solver's actual tick within the interval.
	var i := ceili(at - 1e-10)
	var values := [i, t.load_n, F.norm(t.moment_nm), t.stress_pa, t.temperature_k, t.heat_flux_w_m2]
	var log: Array = t.history
	if log.is_empty() or log.back()[0] != i:
		log.append(values)
	else:
		var bucket: Array = log.back()
		for j in range(1, values.size()):
			bucket[j] = maxf(bucket[j], values[j])


static func step(s: Dictionary, rows: Dictionary, trace: Dictionary, air: Dictionary, angular: Array,
		dt: float, at: float, arrived: bool) -> void:
	var data: Dictionary = s.analysis
	data.passive = {}
	Structure.solve(rows, trace, data.order, data.records, angular, dt, at, arrived)
	Thermal.step(rows, data, air, air.rotation, dt, at)
	for t in data.records.values():
		_history(t, at)


# A long interval of stationary support or ballistic coasting starts from
# one retained thermal epoch. Repeated display refreshes re-evaluate that
# same interval, including across saves, instead of accumulating roundoff.
static func passive(s: Dictionary, rows: Dictionary, from_tick: int) -> void:
	var data: Dictionary = s.analysis
	if not data.enabled or from_tick >= s.tick:
		return
	var air := Orbit.sample(s)
	var wind: bool = s.secured and air.speed > 0.0 and air.rho > 0.0
	# Pre-wind records stored an entirely passive interval. Preserve its
	# measured energies and begin the new heat model at the loaded instant.
	if data.passive.is_empty() or data.passive.held != s.secured or data.passive.has("wind") != wind:
		var start := {}
		for id in data.records:
			var t: Dictionary = data.records[id]
			var seed := {}
			for key in HEAT:
				seed[key] = t[key]
			start[id] = seed
		data.passive = {"tick": from_tick, "held": s.secured, "start": start}
		if wind:
			data.passive.wind = true
	for id in data.records:
		var t: Dictionary = data.records[id]
		t.merge(data.passive.start[id], true)
	air.center = Vector3.ZERO
	if wind:
		Thermal.held(rows, data, air, s)
		return
	var dt: float = (s.tick - data.passive.tick) / float(s.hz)
	Thermal.step(rows, data, air, Vector3.ZERO, dt, s.tick / float(s.hz), true)


static func _valid_heat(t: Dictionary, a: Dictionary) -> bool:
	for field in HEAT:
		if not F.number(t.get(field)) or (field != "conducted_j" and t[field] < 0):
			return false
	return t.peak_temperature_k >= t.temperature_k and t.phase_j <= a.heat.phase_j + 1e-6


static func validate(rows: Dictionary, s: Dictionary) -> bool:
	var d = s.get("analysis")
	if not d is Dictionary or not d.get("enabled") is bool or not d.get("records") is Dictionary:
		return false
	if not d.get("passive") is Dictionary or not d.has_all(empty().keys()):
		return false
	if d.records.is_empty():
		return not d.enabled and d.passive.is_empty() and d.order == []
	if d.records.size() != rows.size():
		return false
	prepare(rows, d)
	if not d.passive.is_empty():
		var p: Dictionary = d.passive
		if not F.whole(p.get("tick")) or p.tick < 0 or p.tick > s.tick or not p.get("held") is bool:
			return false
		if not p.get("start") is Dictionary:
			return false
		if p.has("wind"):
			if not p.wind is bool or not p.wind or not p.held or not d.enabled:
				return false
			if not s.get("secured") is bool or not s.secured:
				return false
			if not s.get("anchor") is Dictionary or not F.whole(s.anchor.get("tick")):
				return false
			var air := Orbit.sample(s)
			if p.tick < s.anchor.tick or p.tick == s.tick or air.speed <= 0.0 or air.rho <= 0.0:
				return false
		p.tick = int(p.tick)
	for id in rows:
		var a: Dictionary = rows[id]
		var t = d.records.get(str(id))
		if not t is Dictionary or not _valid_heat(t, a):
			return false
		if not d.passive.is_empty():
			var seed = d.passive.start.get(str(id))
			if not seed is Dictionary or seed.size() != HEAT.size() or not _valid_heat(seed, a):
				return false
		for key in _record(a, 0.0, 0.0):
			if key == "history":
				if not t.get(key) is Array:
					return false
				for row in t.history:
					if not F.valid(row, 6):
						return false
			elif key in FORCES:
				if not F.valid(t.get(key)):
					return false
			elif not F.number(t.get(key)):
				return false
	summary(d)
	return true
