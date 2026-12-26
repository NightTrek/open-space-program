extends RefCounted
## Diagnostic lumped heat nodes. No mechanical mass is removed here.
const F = preload("res://core/rigid/frame.gd")
const Assembly = preload("res://core/rigid/assembly.gd")
const HeldWall = preload("res://core/rigid/held_wall.gd")
const SIGMA := 5.670374419e-8
const INITIAL_K := 288.0
const STAGNATION := 1.83e-4
# Specific heat J/(kg K), conductivity W/(m K), effective emissivity.
const MATERIAL := {
	"aluminum": [900.0, 167.0, 0.22], "lithium alloy": [930.0, 140.0, 0.24],
	"stainless steel": [500.0, 16.0, 0.65], "titanium": [520.0, 17.0, 0.5],
	"nickel alloy": [455.0, 13.0, 0.71], "carbon composite": [820.0, 5.0, 0.83],
	"aramid": [1420.0, 0.05, 0.85], "ceramic": [850.0, 1.5, 0.88],
	"carbon phenolic": [1250.0, 0.6, 0.91], "silicon": [710.0, 149.0, 0.82],
}


static func prepare(rows: Dictionary) -> void:
	for a in rows.values():
		var d: Dictionary = a.d
		var m: Array = MATERIAL.get(d.get("material", ""), MATERIAL.aluminum)
		var v: Vector3 = d.size_m
		var r: float = d.radius_m
		var area := 2.0 * (v.x * v.y + v.y * v.z + v.x * v.z)
		if d.shape in Assembly.ROUND:
			area = TAU * r * (r + v.y)
		elif d.shape == "sphere":
			area = 4.0 * PI * r * r
		var spec: Dictionary = d.specs
		a.heat = {"capacity": d.dry_kg * spec.get("specific_heat_j_kg_k", m[0]),
			"surface": area, "radius": spec.get("nose_radius_m", r),
			"conductivity": spec.get("conductivity_w_m_k", m[1]),
			"radiating": SIGMA * area * spec.get("emissivity", m[2]), "conductance": 0.0,
			"phase_j": spec.get("ablator_kg", 0.0) * spec.get("ablation_j_kg", 0.0)}
	for a in rows.values():
		if not a.r.parent:
			continue
		var b: Dictionary = rows[a.r.parent]
		if a.heat.conductivity <= 0.0 or b.heat.conductivity <= 0.0:
			continue
		var edge: Vector3 = a.joint.at
		var resistance: float = edge.distance_to(a.p) / a.heat.conductivity + edge.distance_to(b.p) / b.heat.conductivity
		if resistance > 0.0:
			a.heat.conductance = a.joint.area / resistance


# Overlap of projected disks. Oblique flow shifts a shield's shadow off the
# protected part. Use the best single screen to avoid double counting.
static func _coverage(r: float, other: float, distance: float) -> float:
	if distance >= r + other or r <= 0.0 or other <= 0.0:
		return 0.0
	if distance <= absf(r - other):
		return minf(1.0, (other / r) ** 2)
	var x := (r * r - other * other + distance * distance) / (2.0 * distance)
	var y := distance - x
	var first := r * r * acos(clampf(x / r, -1.0, 1.0))
	var second := other * other * acos(clampf(y / other, -1.0, 1.0))
	return clampf((first + second - distance * sqrt(maxf(0.0, r * r - x * x))) / (PI * r * r), 0.0, 1.0)


static func _area(a: Dictionary, flow: Vector3, shields: Array) -> float:
	var d: Dictionary = a.d
	var v: Vector3 = (a.b.transposed() * flow).abs()
	var side: float = d.size_m.y * (v.x * d.size_m.z + v.z * d.size_m.x)
	var face: float = d.aero.area_m2 * v.y
	var view := 1.0
	if v.y >= 1.0 - 1e-7:
		view = a.forward if flow.dot(a.b.y) > 0 else a.reverse
	for shield in shields:
		var delta: Vector3 = shield.p - a.p
		var depth := delta.dot(flow)
		if depth <= 0.0:
			continue
		var radius: float = shield.d.radius_m * sqrt(absf(shield.b.y.dot(flow)))
		var coverage := _coverage(d.radius_m, radius, (delta - flow * depth).length())
		view = minf(view, 1.0 - coverage)
	return view * (side + face)


# A two-node heat exchange has a closed-form solution. Its signed transfers
# cancel exactly at the interface even for a long unsupported coast.
static func _conduct(rows: Dictionary, samples: Dictionary, order: Array, dt: float, reverse: bool) -> void:
	for i in order.size():
		var id := int(order[-i - 1] if reverse else order[i])
		var part: Dictionary = rows[id]
		var conductance: float = part.heat.conductance
		if conductance <= 0.0:
			continue
		var a: Dictionary = samples[str(id)]
		var b: Dictionary = samples[str(part.r.parent)]
		var ca: float = part.heat.capacity
		var cb: float = rows[part.r.parent].heat.capacity
		var factor := 1.0 / ca + 1.0 / cb
		var transfer: float = (a.temperature_k - b.temperature_k) * (1.0 - exp(-conductance * factor * dt)) / factor
		a.temperature_k -= transfer / ca
		b.temperature_k += transfer / cb
		a.conducted_j -= transfer
		b.conducted_j += transfer


static func _radiate(t: Dictionary, wall: Dictionary, background: float, dt: float) -> void:
	var start: float = t.temperature_k
	var k: float = dt * wall.radiating / wall.capacity
	var end: float
	if background == 0.0:
		# Exact vacuum radiation through any elapsed time.
		end = start / pow(1.0 + 3.0 * k * start ** 3, 1.0 / 3.0)
	else:
		var rate := k * (start + background) * (start * start + background * background)
		end = background + (start - background) * exp(-rate)
	var emitted: float = (start - end) * wall.capacity
	t.radiated_j += maxf(emitted, 0.0)
	t.absorbed_j += maxf(-emitted, 0.0)
	t.temperature_k = end


static func _phase(t: Dictionary, a: Dictionary) -> void:
	var wall: Dictionary = a.heat
	if wall.phase_j > t.phase_j:
		var excess := maxf(0.0, t.temperature_k - a.d.temperature_k)
		var stored := minf(wall.phase_j - t.phase_j, excess * wall.capacity)
		t.temperature_k -= stored / wall.capacity
		t.phase_j += stored


static func _peaks(samples: Dictionary, at: float) -> void:
	for t in samples.values():
		if t.temperature_k > t.peak_temperature_k:
			t.peak_temperature_k = t.temperature_k
			t.peak_temperature_s = at


static func step(rows: Dictionary, data: Dictionary, air: Dictionary, w: Vector3,
		dt: float, at: float, passive := false) -> void:
	var samples: Dictionary = data.records
	_conduct(rows, samples, data.order, 0.5 * dt, false)
	var shields := []
	for a in rows.values():
		if a.d.shape == "shield":
			shields.append(a)
	var background := INITIAL_K * pow(minf(1.0, air.rho / 1.225), 0.25)
	for a in rows.values():
		var t: Dictionary = samples[str(a.r.id)]
		var wall: Dictionary = a.heat
		var flow: Vector3 = air.flow + w.cross(a.p - air.center)
		var speed := flow.length()
		t.heat_flux_w_m2 = 0.0
		if speed > 0.0 and air.rho > 0.0 and not passive:
			var area := _area(a, flow / speed, shields)
			var rise := speed * speed / (2.0 * 1005.0)
			var factor := clampf((INITIAL_K + rise - t.temperature_k) / rise, 0.0, 1.0)
			var flux := STAGNATION * sqrt(air.rho / wall.radius) * speed ** 3 * factor
			t.heat_flux_w_m2 = flux if area > 0.0 else 0.0
			t.peak_flux_w_m2 = maxf(t.peak_flux_w_m2, t.heat_flux_w_m2)
			var energy := flux * area * dt
			t.absorbed_j += energy
			t.temperature_k += energy / wall.capacity
		_phase(t, a)
		_radiate(t, wall, background, dt)
	_conduct(rows, samples, data.order, 0.5 * dt, true)
	_peaks(samples, at)


# The gas co-rotates with the deck, but the specified wind is inertial.
# Integrate projected area with two-point Gaussian quadrature on each
# octant. A complete rotation has the same exposure as any later one.
static func _arc(samples: Array, axis: Vector3, direction: Vector3, angle: float, weight: float) -> void:
	var intervals := ceili(angle / (PI / 4.0))
	for i in intervals:
		for node in [-0.5773502691896258, 0.5773502691896258]:
			var theta: float = -(i + 0.5 * (1.0 + node)) * angle / intervals
			samples.append([direction.rotated(axis, theta), 0.5 * weight / intervals])


static func _exposure(start: Vector3, omega: Array, seconds: float) -> Array:
	var rate := F.norm(omega)
	var angle := rate * seconds
	if angle == 0.0:
		return [[start, 1.0]]
	var axis := F.vector(F.scale(omega, 1.0 / rate))
	if axis.cross(start) == Vector3.ZERO:
		return [[start, 1.0]]
	var samples := []
	var tail := fmod(angle, TAU)
	if angle >= TAU:
		_arc(samples, axis, start, TAU, 1.0 - tail / angle)
	if tail > 0.0:
		_arc(samples, axis, start, tail, tail / angle)
	return samples


## The first complete tick has the same flux and history-independent
## state as free flight. Later ticks share one retained exposure interval.
static func held(rows: Dictionary, data: Dictionary, air: Dictionary, s: Dictionary) -> void:
	var tick: int = data.passive.tick
	var dt := 1.0 / float(s.hz)
	var q: Array = s.anchor.q
	var spin := F.rotate(F.conjugate(q), s.environment.rotation_rps)
	var pose := F.spin(q, spin, (tick - s.anchor.tick) * dt)
	var wind := F.scale(s.environment.wind_mps, -1.0)
	var final: Vector3 = air.flow.normalized()
	air.flow = F.vector(F.rotate(F.conjugate(pose), wind))
	step(rows, data, air, Vector3.ZERO, dt, (tick + 1) * dt)
	var span: float = (s.tick - tick - 1) * dt
	if span <= 0.0:
		return
	var first := F.spin(pose, spin, dt)
	var direction := F.vector(F.rotate(F.conjugate(first), wind)).normalized()
	var exposure := _exposure(direction, spin, span)
	var speed := F.norm(wind)
	var rise := speed * speed / 2010.0
	var bath := INITIAL_K * pow(minf(1.0, air.rho / 1.225), 0.25)
	var shields := []
	for a in rows.values():
		if a.d.shape == "shield":
			shields.append(a)
	var samples: Dictionary = data.records
	_conduct(rows, samples, data.order, 0.5 * span, false)
	for a in rows.values():
		var t: Dictionary = samples[str(a.r.id)]
		var area := 0.0
		for sample in exposure:
			area += sample[1] * _area(a, sample[0], shields)
		var cold_flux := STAGNATION * sqrt(air.rho / a.heat.radius) * speed ** 3
		if area > 0.0:
			HeldWall.exchange(t, a.heat, area * cold_flux, bath, INITIAL_K, rise, span)
		else:
			_radiate(t, a.heat, bath, span)
		_phase(t, a)
		t.heat_flux_w_m2 = 0.0
		if _area(a, final, shields) > 0.0:
			t.heat_flux_w_m2 = cold_flux * HeldWall.factor(t.temperature_k, INITIAL_K, rise)
		t.peak_flux_w_m2 = maxf(t.peak_flux_w_m2, t.heat_flux_w_m2)
	_conduct(rows, samples, data.order, 0.5 * span, true)
	_peaks(samples, s.tick * dt)
