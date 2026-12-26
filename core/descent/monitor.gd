extends RefCounted
## Detached measurements for the active vehicle. Positions and speeds
## are local to the current gravity centre. The only assumed landscape
## is the smooth sphere that the active contact model actually solves.
const Craft = preload("res://core/rigid/craft.gd")
const Queue = preload("res://core/maneuvers/queue.gd")
const System = preload("res://core/astrodynamics/system.gd")
const Ground = preload("res://core/descent/ground.gd")
const Footprint = preload("res://core/descent/footprint.gd")
const Align = preload("res://core/descent/alignment.gd")
const Brake = preload("res://core/descent/braking.gd")
const F = Craft.F


static func _transition(craft: Craft, until: float) -> Dictionary:
	if not craft.reference or until <= 0.0:
		return {}
	var s := craft.state
	var origin := {"tick": s.tick, "p": s.position_m, "v": s.velocity_mps}
	var ticks := ceili(until * s.hz)
	var event := craft.reference.coast(origin, s.environment, s.hz, ticks)
	if not event:
		return {}
	var eta: float = event.age_s - s.tick / float(s.hz)
	if eta > until:
		return {}
	return {"destination": System.primary(event.environment), "time_s": eta}


static func read(craft: Craft, target := {}, samples := 0) -> Dictionary:
	if not craft or craft.state.is_empty():
		return {"ok": false, "reason": "Select a flight to inspect."}
	var s := craft.state
	var epoch := craft.solved_epoch_s()
	var here := Ground.sample(s, s.environment, epoch)
	if not here:
		return {"ok": false, "reason": "No valid local surface frame."}
	var site := {}
	if target:
		if not F.number(target.get("lat_rad")) or not F.number(target.get("lon_rad")):
			return {"ok": false, "reason": "Enter a latitude and longitude."}
		site = Ground.site(target.lat_rad, target.lon_rad)
		if not site:
			return {"ok": false, "reason": "Check the latitude and longitude."}
	var primary := System.primary(s.environment)
	var drive := Queue.Drive.read(craft)
	var gravity: float = s.environment.mu / F.dot(s.position_m, s.position_m)
	var out := {"ok": true, "status": "no_surface", "primary": primary, "track": here, "site": site,
		"aim": Align.measure(s.position_m, s.attitude_q, drive.direction),
		"target": Ground.offset(here, site), "gravity_mps2": gravity, "drive": drive, "brake": {},
		"powered": s.thrust_n > 0.0 or s.controls.throttle > 0.0, "attitude_model": "", "route": [],
		"atmosphere": s.environment.density_kg_m3 > 0.0, "gap_m": null, "contact": {}, "transition": {}}
	if not s.environment.surface:
		return out
	var forecast := Footprint.new()
	if not forecast.prepare(craft):
		out.status = "unknown"
		return out
	out.attitude_model = forecast.model
	out.gap_m = Footprint.gap(craft, s, s.attitude_q)
	out.brake = Brake.measure(out.gap_m, here.vertical_mps, here.horizontal_mps, gravity,
		drive.thrust_n / s.mass_kg, drive.available_mps)
	if forecast.path.kind == "Grounded":
		out.status = "grounded"
		return out
	var point := forecast.first()
	var end: float = point.time_s if point else forecast.path.span_s
	out.transition = _transition(craft, end)
	if out.transition:
		end = out.transition.time_s
	if samples > 0 and end > 0:
		out.route = forecast.path.curve(samples, end)
	if out.transition:
		out.status = "transition"
	elif point:
		out.status = "approach"
		var impact := Ground.sample(point, s.environment, epoch + point.time_s)
		out.contact = {"time_s": point.time_s, "track": impact, "range": Ground.offset(here, impact),
			"delay_s": maxf(0.0, point.time_s - s.partial_tick / float(s.hz)),
			"miss": Ground.offset(impact, site)}
	else:
		out.status = "clear"
	return out
