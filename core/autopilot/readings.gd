extends RefCounted
## Physical readings for a departure. The two-impulse reference is a
## velocity comparison. The guidance computer flies a finite powered arc.
const Course = preload("res://core/autopilot/course.gd")
const Airless = preload("res://core/autopilot/airless.gd")
const System = preload("res://core/astrodynamics/system.gd")
const Drive = Airless.Drive
const Craft = Airless.Craft
const Ground = Course.Ground
const F = Craft.F


static func _tangent(s: Dictionary, track: Dictionary, axis: Array, epoch: float) -> Dictionary:
	var spin: Array = s.environment.rotation_rps
	var turn := F.spin(F.IDENTITY, spin, epoch)
	var normal := F.rotate(F.conjugate(turn), axis)
	var tangent := F.cross(normal, track.up)
	if F.norm(tangent) <= Ground.ROUND:
		return {}
	var angle := atan2(F.dot(track.east, tangent), F.dot(track.north, tangent))
	var forward := F.rotate(turn, Airless.Pilot.G.unit(tangent))
	var inherited := F.dot(F.cross(spin, s.position_m), forward)
	return {"heading_deg": rad_to_deg(Course.compass_rad(angle)), "inclination_deg": Course.inclination(axis),
		"normal": axis.duplicate(), "forward": forward, "inherited_mps": inherited}


static func sample(ship: Craft, pieces: Array, program: Dictionary, target_m: Variant, bearing: Variant,
		pad := {}) -> Dictionary:
	if not ship or not ship.state:
		return {}
	var s := ship.state
	var epoch := ship.solved_epoch_s()
	var track := Course.track(s, epoch, pad)
	if not track:
		return {}
	var spent := 0.0
	for body in pieces:
		# Separation repartitions burnt mass by part. Include boosters
		# so the tally cannot drop when the active payload becomes lighter.
		spent += body.state.burned_kg
	var drive := Drive.read(ship)
	var mu: float = s.environment.mu
	var r := F.norm(s.position_m)
	var out := {"primary": System.primary(s.environment), "airless": Airless.accepts(s),
		"spent_kg": spent, "energy_j_kg": s.specific_energy, "track": track,
		"drive": drive, "gravity_mps2": mu/(r*r), "plan": {}}
	var height = program.get("target_m", target_m)
	if not F.number(height) or height <= 0.0 or mu <= 0.0:
		return out
	var rt: float = s.environment.radius_m + height
	if rt <= s.environment.radius_m or not is_finite(rt*mu):
		return out
	var course := _tangent(s, track, program.normal, epoch) if program \
		else Course.from_track(s, track, epoch, bearing)
	if not course:
		return out
	var first := sqrt(2.0*mu/r*(rt/(r+rt)))
	var second := sqrt(2.0*mu/rt*(r/(r+rt)))
	var circular := sqrt(mu/rt)
	var change := F.add(F.scale(course.forward, first), s.velocity_mps, -1.0)
	course.merge({"target_m": height, "energy_j_kg": -0.5*mu/rt, "period_s": TAU*rt/circular,
		"ideal_mps": F.norm(change) + absf(circular-second), "circular_mps": circular})
	out.plan = course
	return out
