extends RefCounted
## Survey modes change both signal precision and real downlink time.
## The Vela vane samples a synthetic near-ground wind at Cairn, remotely if
## airborne. This is an advisory weather model, separate from flight forces.

const Paths = preload("res://core/routes/paths.gd")
const SENSORS := {
	"wind": {"title": "Cairn crosswind", "method": "Doppler vane", "unit": "m/s", "noise": 4.0},
	"light": {"title": "Stellar flux", "method": "Photometer", "unit": "W/m²", "noise": 64.0},
	"height": {"title": "Radial height", "method": "Altimeter", "unit": "m", "noise": 16.0},
}
const PROFILES := {
	"quick": {"title": "Quick", "samples": 256},
	"survey": {"title": "Survey", "samples": 4096},
	"fine": {"title": "Fine", "samples": 16384},
}
const PERIOD_S := 720.0
const FREQUENCY := TAU / PERIOD_S
const FLUX_W_M2 := 1300.0


static func specification(sensor: String, profile: String) -> Dictionary:
	var device: Dictionary = SENSORS[sensor]
	var samples: int = PROFILES[profile].samples
	return {"instrument": sensor, "profile": profile, "method": device.method,
		"unit": device.unit, "sigma": device.noise / sqrt(samples), "size_bytes": 16 * samples}


static func _angle(epoch_s: float) -> float:
	return fposmod(epoch_s, PERIOD_S) * FREQUENCY


static func measure(sensor: String, profile: String, obs: Dictionary) -> Dictionary:
	if not SENSORS.has(sensor) or not PROFILES.has(profile):
		return {}
	var detail := specification(sensor, profile)
	var value: float
	match sensor:
		"wind":
			if obs.body != "vela":
				return {}
			var phase := _angle(obs.epoch_s)
			value = 3.0 * cos(phase) + 4.0 * sin(phase)
		"height":
			value = obs.altitude_m
		"light":
			var center := Paths.ephemeris(obs.body, obs.epoch_s)
			var radius: float = obs.altitude_m + Paths.BODIES[obs.body].radius_m
			var x: float = center.x_m + radius * cos(obs.angle_rad)
			var y: float = center.y_m + radius * sin(obs.angle_rad)
			var scale: float = Paths.BODIES.vela.orbit_m / sqrt(x * x + y * y)
			value = FLUX_W_M2 * scale * scale if obs.sunlit else 0.0
	detail["value"] = round(value / detail.sigma) * detail.sigma
	return detail if is_finite(detail.value) else {}


# Weighted least squares for the two quadratures. First rotate the basis
# onto the first reading. Then orthogonalize the second column explicitly,
# keeping two near-aligned observations informative but visibly uncertain.
static func fit(readings: Array) -> Dictionary:
	if readings.size() < 2:
		return {}
	var origin: float = readings.front().epoch_s
	var cc := 0.0
	var cs := 0.0
	var cv := 0.0
	var rows := []
	for reading in readings:
		var dt: float = reading.epoch_s - origin
		var phase := _angle(dt)
		var c := cos(phase)
		var s := sin(phase) if fposmod(dt, PERIOD_S * 0.5) != 0.0 else 0.0
		var w: float = 1.0 / (reading.sigma * reading.sigma)
		cc += w * c * c
		cs += w * c * s
		cv += w * c * reading.value
		rows.append([c, s, w, reading.value])
	var alpha := cs / cc
	var dd := 0.0
	var dv := 0.0
	for row in rows:
		var d: float = row[1] - alpha * row[0]
		dd += row[2] * d * d
		dv += row[2] * d * row[3]
	if dd == 0.0:
		return {}
	var b := dv / dd
	var a := cv / cc - alpha * b
	var magnitude := sqrt(a * a + b * b)
	if magnitude == 0.0 or not is_finite(magnitude) or not is_finite(1.0 / dd):
		return {}
	return {"origin_s": origin, "cos_mps": a, "sin_mps": b, "amplitude_mps": magnitude,
		"alpha": alpha, "var_c": 1.0 / cc, "var_d": 1.0 / dd}


static func predict(model: Dictionary, epoch_s: float) -> Dictionary:
	var phase := _angle(epoch_s - model.origin_s)
	var c := cos(phase)
	var s := sin(phase)
	var d: float = s - model.alpha * c
	return {"value": model.cos_mps * c + model.sin_mps * s,
		"sigma": sqrt(model.var_c * c * c + model.var_d * d * d)}


static func next_lull(model: Dictionary, now_s: float) -> Dictionary:
	if model.is_empty():
		return {}
	var root: float = (atan2(model.sin_mps, model.cos_mps) + PI * 0.5) / FREQUENCY
	var wait := fposmod(root - _angle(now_s - model.origin_s) / FREQUENCY, PERIOD_S * 0.5)
	if now_s + wait == now_s:
		wait = PERIOD_S * 0.5
	var at := now_s + wait
	var sigma: float = predict(model, at).sigma
	# Angular error of the fitted zero crossing, expressed in seconds.
	var span := atan2(sigma, model.amplitude_mps) / FREQUENCY
	return {"at_s": at, "wait_s": wait, "uncertainty_s": span}
