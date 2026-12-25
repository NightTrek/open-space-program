extends RefCounted
## Optional control laws. The pilot moves only the same throttle, steering,
## brakes and surfaces as the player. All motion comes from the force model.
const Contact = preload("res://core/aviation/contact.gd")
const G := 9.375
const MODES := ["manual", "guide", "easy", "glide", "water"]
const LEGS := ["parked", "departure", "climb", "crossing", "final", "flare",
	"rollout", "glide", "water", "hold", "stall", "recover", "manual"]


static func _hold(s: Dictionary, bank: float, pitch: float, trim: float) -> void:
	var rates: Array = s.rates_rad_s
	var bank_error := wrapf(bank - deg_to_rad(s.bank_deg), -PI, PI)
	var yaw_rate := -G * sin(deg_to_rad(s.bank_deg)) / maxf(s.airspeed_mps, 1.0)
	var pitch_rate := yaw_rate * tan(clampf(deg_to_rad(s.bank_deg), -1.2, 1.2))
	s.aileron = clampf(1.7 * bank_error - 0.45 * rates[0], -1, 1)
	s.elevator = clampf(1.85 * trim - 0.17 + 4.5 * (pitch - deg_to_rad(s.pitch_deg))
		+ 0.75 * (rates[1] - pitch_rate), -1.0, 1.0)
	s.rudder = clampf(-1.6 * deg_to_rad(s.beta_deg) + 0.75 * (rates[2] - yaw_rate) - 0.24 * yaw_rate, -1, 1)


static func _bank(s: Dictionary, track: float) -> float:
	var wind: float = -sin(track) * s.wind_mps[0] - cos(track) * s.wind_mps[1]
	var heading := track - asin(clampf(wind / maxf(s.airspeed_mps, 1.0), -1, 1))
	var error := wrapf(heading - deg_to_rad(s.heading_deg), -PI, PI)
	return clampf(atan2(0.65 * s.airspeed_mps * error, G), -0.5, 0.5)


static func _trim(s: Dictionary, bank: float) -> float:
	var demand: float = s.mass_kg * G / maxf(s.dynamic_pressure_pa * s.design.wing_m2 * cos(bank), 1.0)
	return clampf((demand - 0.34 - 0.72 * s.flaps) / 4.8, -0.1, 0.21)


static func _fly(s: Dictionary, bank: float, speed: float, climb: float) -> void:
	var air := maxf(s.airspeed_mps, 1.0)
	var trim := _trim(s, bank)
	var path := asin(clampf((climb - s.wind_mps[2]) / air, -0.28, 0.28))
	var error: float = (climb - s.vertical_mps) / air
	var aim: float = trim + path + 0.6 * error + s.pitch_trim
	if absf(aim) < 0.27:
		s.pitch_trim = clampf(s.pitch_trim + 0.32 * error / 120.0, -0.08, 0.08)
	_hold(s, bank, clampf(aim, -0.28, 0.27), trim)
	var required: float = s.drag_n + s.mass_kg * (G * climb / air + 0.30 * (speed - air))
	s.throttle = clampf(required / maxf(s.available_thrust_n, 1.0), 0.0, 1.0)


static func _steer(s: Dictionary, runway: Dictionary, direction: float) -> float:
	var course := deg_to_rad(runway.heading_deg) + (PI if direction < 0 else 0.0)
	var error := wrapf(course - deg_to_rad(s.heading_deg), -PI, PI)
	return clampf(3.0 * error + 0.9 * s.rates_rad_s[2], -1, 1)


static func _takeoff(s: Dictionary) -> void:
	s.leg = "departure"
	s.brake = 0.0
	s.throttle = 1.0
	s.flap_setting = 0.55
	var departure: Dictionary = s.decks[s.departure]
	s.gear_setting = 0.0 if s.surface == "water" else 1.0
	var rotate := sqrt(2.0 * s.mass_kg * G / (1.34 * maxf(s.air_density, 1e-8) * s.design.wing_m2))
	var pitch := deg_to_rad(11.0) * smoothstep(0.88 * rotate, rotate, s.airspeed_mps)
	_hold(s, 0.0, pitch, pitch)
	s.rudder = _steer(s, departure, s.departure_sign)
	if s.airspeed_mps < 0.88 * rotate:
		s.elevator = 0.0


static func _landing(s: Dictionary) -> void:
	s.throttle = 0.0
	s.flap_setting = 0.0
	s.brake = 1.0
	s.rudder = _steer(s, s.decks[s.destination], s.approach_sign) if s.surface == "deck" else 0.0
	s.aileron = 0.0
	s.elevator = -0.18 if s.ground_speed_mps > 8.0 and s.surface == "deck" else 0.0
	s.leg = "parked" if s.ground_speed_mps < 0.25 else "rollout"


static func _ditch(s: Dictionary) -> void:
	var height: float = s.position_m[2] - 1.25
	var bank := _bank(s, deg_to_rad(s.hold_heading_deg))
	s.gear_setting = 0.0
	s.flap_setting = 0.0 if height > 18 else 0.45
	if height < 9.0:
		s.leg = "flare"
		_fly(s, 0.0, 31.0, clampf(-0.25 * height - 0.35, -2.6, -0.35))
	elif s.mode == "water":
		s.leg = "water"
		_fly(s, bank, 36.0, -3.2)
	else:
		s.leg = "glide"
		var trim := _trim(s, bank)
		var best := sqrt(2 * s.mass_kg * G / (0.87 * maxf(s.air_density, 1e-8) * s.design.wing_m2))
		var pitch: float = trim - 0.115 + 0.018 * (s.airspeed_mps - best)
		_hold(s, bank, clampf(pitch, -0.29, 0.14), trim)
	if s.mode == "glide":
		s.throttle = 0.0


static func _route(s: Dictionary) -> void:
	var dest: Dictionary = s.decks[s.destination]
	var course := deg_to_rad(dest.heading_deg) + (PI if s.approach_sign < 0.0 else 0.0)
	var along := [cos(course), -sin(course)]
	var dx: float = dest.center_m[0] - s.position_m[0]
	var dy: float = dest.center_m[1] - s.position_m[1]
	var remaining: float = along[0] * dx + along[1] * dy - 0.38 * dest.length_m
	var cross_track: float = along[1] * dx - along[0] * dy
	var height: float = s.position_m[2] - dest.center_m[2] - 1.9
	var track := course + clampf(atan2(cross_track, 510.0), -0.57, 0.57)
	var bank := _bank(s, track)
	var cruise: float = s.design.cruise_m
	var slope := 0.065
	var goal := clampf(remaining * slope, 0.0, cruise)
	var vz := clampf((goal - height) / 5.0, -4.5, 6.5)
	if goal < cruise:
		vz -= slope * s.ground_speed_mps
	var final := sqrt(2.0 * s.mass_kg * G / (1.32 * maxf(s.air_density, 1e-8) * s.design.wing_m2))
	var speed := lerpf(final, s.design.cruise_mps, smoothstep(650, 2900, remaining))
	s.flap_setting = 1.0 - smoothstep(750, 2150, remaining)
	s.gear_setting = 1.0 if remaining < 1600 else 0.0
	# A sea departure can start below a nearby receiving deck's
	# glideslope. Establish positive climb before intercepting it.
	var departing: bool = s.leg in ["departure", "climb"] and height < minf(40.0, goal - 4.0)
	s.leg = "final" if goal < cruise else "crossing"
	if departing or (goal >= cruise and height < 40):
		s.leg = "climb"
		s.flap_setting = 0.55 * (1.0 - smoothstep(5, 30, height))
		s.gear_setting = 1.0 if height < 5 and not s.sea_departure else 0.0
		bank *= smoothstep(6, 40, height)
		vz = minf(clampf((goal - height) / 5.0, 0.0, 6.5), 0.14 * s.airspeed_mps)
	if goal < cruise and height < 8 and not departing:
		s.leg = "flare"
		vz = clampf(-height * 0.24 - 0.65, -2.4, -0.65)
		bank = clampf(bank, -0.065, 0.065)
		speed -= 2.0
	_fly(s, bank, speed, vz)


static func control(s: Dictionary) -> void:
	if s.mode == "manual":
		return
	var power_off: bool = s.mode == "glide" or not s.engine_ok or s.fuel_kg <= 0.0
	if s.leg in ["rollout", "parked"] or ((s.flight_active or power_off) and s.surface != "air"):
		_landing(s)
		return
	if s.surface != "air":
		_takeoff(s)
		return
	if (not s.engine_ok or s.fuel_kg == 0) and s.mode != "glide":
		s.hold_heading_deg = s.heading_deg
		s.mode = "glide"
	if s.mode == "glide" or s.mode == "water":
		_ditch(s)
	elif s.mode == "easy":
		s.leg = "hold"
		var bank := _bank(s, deg_to_rad(s.hold_heading_deg))
		_fly(s, bank, s.hold_speed_mps, clampf((s.hold_height_m - s.position_m[2]) / 5, -5, 6))
	elif s.stall_demo and (s.leg == "stall" or s.position_m[2] > 115.0):
		s.leg = "stall"
		s.throttle = 0.10
		var stall_speed := sqrt(2.0 * s.mass_kg * G / (1.60 * maxf(s.air_density, 1e-8) * s.design.wing_m2))
		if s.airspeed_mps > 1.15 * stall_speed:
			_hold(s, 0.0, deg_to_rad(20.0), _trim(s, 0.0))
		else:
			_hold(s, 0.0, deg_to_rad(36.0), 0.24)
		if s.stalled and absf(s.alpha_deg) >= 20.0:
			s.stall_demo = false
			s.leg = "recover"
	elif s.leg == "recover" or s.stalled:
		s.leg = "recover"
		s.throttle = 1.0
		# Unload toward the measured air path, then recover lift and
		# airspeed before rolling into the next turn. Commanding a fixed
		# nose-down attitude here can lead to a second stall on pullout.
		var path := asin(clampf((s.vertical_mps - s.wind_mps[2]) / maxf(s.airspeed_mps, 1.0), -1, 1))
		var trim := clampf(_trim(s, 0.0) + 0.04, 0.04, 0.13)
		_hold(s, 0.0, minf(path + trim, trim + 0.055), trim)
		var recovery_speed := sqrt(2.0 * s.mass_kg * G / (0.90 * maxf(s.air_density, 1e-8) * s.design.wing_m2))
		if not s.stalled and absf(s.alpha_deg) < 10 and s.airspeed_mps > recovery_speed and (
				s.vertical_mps > -1.0 and absf(s.rates_rad_s[1]) < 0.18):
			s.leg = "crossing"
	else:
		_route(s)
