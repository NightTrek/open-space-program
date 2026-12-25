extends RefCounted
## Planar differential correction. An analytical transfer is a starting guess.
## Every residual below is measured from two independently flown Vehicles.
const Geometry = preload("res://core/navigation/geometry.gd")
const Plan = preload("res://core/navigation/plan.gd")
const R := Geometry.R
const MU := Geometry.MU


static func _failure(message: String) -> Dictionary:
	return {"ok": false, "reason": message}


static func _node(epoch: float, tangent: float, radial: float) -> Dictionary:
	return {"offset_s": epoch, "tangential_mps": tangent, "radial_mps": radial}


static func _commands(seed: Dictionary, x: Array) -> Array:
	if seed.method == "phasing":
		# A tangential trim on the far side makes radial position controllable
		# after a full revolution, where a two-impulse Jacobian loses rank.
		return [_node(seed.start, x[0], 0), _node(seed.mid, x[1], 0), _node(seed.end, x[2], x[3])]
	return [_node(seed.start, x[0], x[1]), _node(seed.end, x[2], x[3])]


static func _seed(ship, target, distance: float, estimate: Dictionary) -> Dictionary:
	var s: Dictionary = ship.state
	var t: Dictionary = target.state
	var direction: float = estimate.direction
	# Use mean motions for the long wait. Instantaneous radius alone can
	# introduce a large phase error over many periods.
	var n1: float = TAU / s.orbital_period_s
	var n2: float = TAU / t.orbital_period_s
	var r1 := pow(MU / (n1 * n1), 1.0 / 3.0)
	var r2 := pow(MU / (n2 * n2), 1.0 / 3.0)
	var phase := deg_to_rad(estimate.phase_deg)
	# Stop on the side from which the chaser arrives. Otherwise an outward
	# transfer can overtake the target at high relative speed before braking.
	var side := -1.0 if r2 > r1 else 1.0
	var shift := atan2(distance, r2)
	var transfer := PI * sqrt(pow((r1 + r2) * 0.5, 3) / MU)
	var lead := PI - n2 * transfer + side * shift
	var drift := n2 - n1
	var wait := fposmod((lead - phase) * signf(drift), TAU) / absf(drift) if drift != 0 else 0.0
	var first: float = estimate.departure_mps
	var last: float = estimate.arrival_mps
	var method := "transfer"
	var half_leg := 0.5 * transfer
	# Overlapping apsis bands can share a mean motion. Change the orbital
	# period instead of waiting for an ill-defined conjunction.
	if absf(r1 - r2) <= maxf(distance, (s.apoapsis_m - s.periapsis_m + t.apoapsis_m - t.periapsis_m) * 0.5):
		method = "phasing"
		wait = 0.0
		side = 1.0
		var cycles := 1
		var drift_angle := fposmod(shift - phase, TAU)
		# When the target is ahead, a shorter period is cheaper. Spread the
		# phase change over enough loops to keep each perigee above air.
		var low_axis := (r1 + R + Geometry.Vehicle.ATMOSPHERE_M) * 0.5
		var min_period := TAU * sqrt(pow(low_axis, 3) / MU)
		var lower_change := TAU - min_period * n2
		if phase > shift and lower_change > 0.0:
			side = -1.0
			drift_angle = -shift - phase
			cycles = ceili(-drift_angle / lower_change)
		transfer = (TAU * cycles + drift_angle) / n2
		half_leg = transfer / (2.0 * cycles)
		var axis := pow(MU * pow(transfer / (TAU * cycles), 2), 1.0 / 3.0)
		var start_velocity := sqrt(MU * (2.0 / r1 - 1.0 / axis))
		first = direction * (start_velocity - sqrt(MU / r1))
		last = direction * (sqrt(MU / r2) - start_velocity)
	var seed := {"method": method, "start": wait, "end": wait + transfer,
		"mid": wait + half_leg, "x": [first, 0.0, last, 0.0],
		"offset": direction * side * distance, "side": "ahead" if side < 0 else "behind"}
	var probe := Plan.new()
	if probe.set_plan(Plan.clone_ship(ship), _commands(seed, seed.x)):
		var pre: float = probe.burns[0].duration_s * 0.5
		var post: float = probe.burns[-1].duration_s * 0.5
		seed.start = maxf(0.0, wait - pre)
		seed.mid = seed.start + pre + half_leg
		seed.end = seed.start + pre + transfer - post
	return seed


static func _evaluate(ship, target, seed: Dictionary, x: Array) -> Dictionary:
	var a = Plan.clone_ship(ship)
	var b = Plan.clone_ship(target)
	var queue := Plan.new()
	var commands := _commands(seed, x)
	if not queue.set_plan(a, commands):
		return _failure(queue.reason)
	queue.advance(a, queue.duration_s)
	if not queue.reason.is_empty():
		return _failure(queue.reason)
	b.advance(queue.duration_s)
	var r := Geometry.relative(a, b)
	var along: float = r.tangential_m + seed.offset
	var miss := sqrt(along * along + r.radial_m * r.radial_m)
	var score := maxf(miss, 1000.0 * r.relative_mps)
	return {"ok": true, "reason": "", "score": score, "miss_m": miss,
		"relative_mps": r.relative_mps, "distance_m": r.distance_m, "method": seed.method, "side": seed.side,
		"residual": [along, r.radial_m, r.tangential_mps, r.radial_mps],
		"nodes": commands}


# Solve the 4-by-4 linearized terminal position and velocity correction
# with partial pivoting. Singular geometries need a different transfer.
static func _correction(columns: Array, residual: Array) -> Array:
	var rows := []
	for i in 4:
		rows.append([columns[0][i], columns[1][i], columns[2][i], columns[3][i], -residual[i]])
	for i in 4:
		var pivot := i
		for j in range(i + 1, 4):
			if absf(rows[j][i]) > absf(rows[pivot][i]):
				pivot = j
		var swap: Array = rows[i]
		rows[i] = rows[pivot]
		rows[pivot] = swap
		var scale: float = rows[i][i]
		if not is_finite(scale) or absf(scale) < 1e-12:
			return []
		for k in range(i, 5):
			rows[i][k] /= scale
		for j in 4:
			if j == i:
				continue
			var factor: float = rows[j][i]
			for k in range(i, 5):
				rows[j][k] -= factor * rows[i][k]
	return [rows[0][4], rows[1][4], rows[2][4], rows[3][4]]


static func solve(ship, target, distance: float) -> Dictionary:
	if not is_finite(distance) or distance < 0:
		return _failure("Enter a nonnegative stand-off distance.")
	var estimate := Geometry.phasing(ship, target)
	if not estimate.ok:
		return estimate
	for craft in [ship, target]:
		if not craft.state.bound or craft.state.periapsis_m < Geometry.Vehicle.ATMOSPHERE_M:
			return _failure("The circular transfer estimate needs a stable orbit.")
	if target.state.thrust_n > 0:
		return _failure("Target thrust changes the encounter. Recalculate during coast.")
	var seed := _seed(ship, target, distance, estimate)
	var x: Array = seed.x
	var trial := _evaluate(ship, target, seed, x)
	var iterations := 0
	while trial.ok and trial.score > 0.1:
		var columns := []
		for i in 4:
			var perturbed := x.duplicate()
			var step := maxf(0.01, absf(x[i]) * 0.00001)
			perturbed[i] += step
			var probe := _evaluate(ship, target, seed, perturbed)
			if not probe.ok:
				return probe
			var change := []
			for j in 4:
				change.append((probe.residual[j] - trial.residual[j]) / step)
			columns.append(change)
		var correction := _correction(columns, trial.residual)
		if correction.is_empty():
			return _failure("Degenerate transfer geometry. Try a different departure.")
		var fraction := 1.0
		var improved := false
		while fraction >= 1.0e-4:
			var next := x.duplicate()
			for i in 4:
				next[i] += fraction * correction[i]
			var adjusted := _evaluate(ship, target, seed, next)
			if adjusted.ok and adjusted.score < trial.score * (1.0 - 1e-6):
				x = next
				trial = adjusted
				improved = true
				break
			fraction *= 0.5
		if not improved:
			return _failure("Closest correction left %.2f m and %.4f m/s. Try a different epoch." % [
				trial.miss_m, trial.relative_mps])
		iterations += 1
	if trial.ok:
		trial.iterations = iterations
		trial.erase("residual")
		trial.erase("score")
	return trial
