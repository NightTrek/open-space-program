extends RefCounted
## Analytical wind heating during a stationary restraint. The same clamped
## hot-wall flux as active flight balances radiation to the atmospheric bath.
## All powers are positive into the wall unless named as losses.


static func factor(kelvin: float, cold: float, rise: float) -> float:
	return clampf((cold + rise - kelvin) / rise, 0.0, 1.0)


static func _loss(kelvin: float, bath: float, coefficient: float) -> float:
	return coefficient * (kelvin - bath) * (kelvin + bath) * (kelvin * kelvin + bath * bath)


static func _balance(cold: float, rise: float, watts: float, bath: float, k: float) -> float:
	if k == 0.0:
		return cold + rise
	if watts <= _loss(cold, bath, k):
		return (watts / k + bath ** 4) ** 0.25
	# On the linear branch the residual is convex, strictly increasing.
	# Newton from the hotter endpoint descends to the unique equilibrium.
	var kelvin := cold + rise
	while is_finite(kelvin):
		var net := watts * factor(kelvin, cold, rise) - _loss(kelvin, bath, k)
		var lower := kelvin + net / (watts / rise + 4.0 * k * kelvin ** 3)
		if lower >= kelvin or not is_finite(lower):
			return kelvin
		kelvin = lower
	return kelvin


# Linearize radiation with a secant between the current wall and the next
# thermal breakpoint. Convection is already linear on this entire segment.
# Two exponential integrals deliver both delta T and its time average.
static func _segment(t: Dictionary, capacity: float, target: float, dt: float,
		input: float, final_input: float, loss: float, final_loss: float) -> float:
	var delta: float = target - t.temperature_k
	var net := input - loss
	var end_net := final_input - final_loss
	var rate := (net - end_net) / (capacity * delta)
	var span := dt
	if end_net * net > 0.0:
		var crossing := log(net / end_net) / rate if rate > 0.0 else capacity * delta / net
		span = minf(span, crossing)
	var x := rate * span
	var final_factor: float
	var mean_factor: float
	if x < 1e-4:
		final_factor = 1.0 - x * (0.5 - x * (1.0 / 6.0 - x / 24.0))
		mean_factor = 0.5 - x * (1.0 / 6.0 - x / 24.0)
	else:
		final_factor = (1.0 - exp(-x)) / x
		mean_factor = (1.0 - final_factor) / x
	var ratio := net * span / (capacity * delta)
	var mean_input := lerpf(input, final_input, clampf(ratio * mean_factor, 0.0, 1.0))
	if end_net == 0.0:
		# Keep the small transient even on a centuries-long hold. Forming
		# 1 - phi(x) first loses energy when multiplied by a large span.
		mean_input = final_input + (input - final_input) * final_factor
	var change := delta if span < dt else delta * clampf(ratio * final_factor, 0.0, 1.0)
	var energy := capacity * change if loss == 0.0 and final_loss == 0.0 else mean_input * span
	var outgoing := energy - capacity * change
	t.absorbed_j += energy + maxf(-outgoing, 0.0)
	t.radiated_j += maxf(outgoing, 0.0)
	t.temperature_k += change
	return dt - span


static func exchange(t: Dictionary, wall: Dictionary, watts: float, bath: float, cold: float,
		rise: float, seconds: float) -> void:
	var k: float = wall.radiating
	var steady := _balance(cold, rise, watts, bath, k)
	var endpoints := [cold, cold + rise] if t.temperature_k < steady else [cold + rise, cold]
	endpoints.append(steady)
	for bound: float in endpoints:
		var start: float = t.temperature_k
		if start == steady:
			# Steady through-flow still contributes energy to both meters.
			var joules := watts * factor(steady, cold, rise) * seconds
			t.absorbed_j += joules
			t.radiated_j += joules
			return
		if start == bound or (bound - start) * (bound - steady) > 0.0:
			continue
		# Refine along temperature, never along elapsed ticks. A single
		# secant across a hot casing's entire cooldown overestimates T^4.
		var width := maxf(maxf(start, bound), bath) / 512.0
		var pieces := ceili(absf(bound - start) / width) if k > 0.0 else 1
		for i in pieces:
			var end := bound if i + 1 == pieces else lerpf(start, bound, (i + 1.0) / pieces)
			var initial: float = t.temperature_k
			if end == initial:
				continue
			var input := watts * factor(initial, cold, rise)
			var final_input := watts * factor(end, cold, rise)
			var final_loss := final_input if end == steady else _loss(end, bath, k)
			seconds = _segment(t, wall.capacity, end, seconds, input, final_input,
				_loss(initial, bath, k), final_loss)
			if seconds <= 0.0:
				return
