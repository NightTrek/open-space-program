extends "res://tests/aeronautics/circuit.gd"
## Geographic runway, rotating ground and ordinary Swift controls.
const Reference = preload("res://core/astrodynamics/reference.gd")
const Pad = preload("res://core/rigid/pad.gd")
const EPOCH := 751.25
const SPIN := [-0.00015, 0.00001, 0.00002]
var _pad := {}
var _site := {}
var _label := ""


static func location(latitude: float, longitude: float, bearing: float) -> Dictionary:
	return {"lat_rad": deg_to_rad(latitude), "lon_rad": deg_to_rad(longitude),
		"azimuth_rad": deg_to_rad(bearing)}


static func environment() -> Dictionary:
	var field := Reference.System.environment("vela")
	field.rotation_rps = SPIN.duplicate()
	return field


func prepare(pad: Dictionary) -> void:
	var library := Library.new()
	check("strip.design", library.example("swift"), true)
	check("strip.pose", c.configure_on_surface(library.bench.resolved(), environment(), EPOCH,
		pad.lat_rad, pad.lon_rad, pad.azimuth_rad), true)
	c.reference = Reference.new(EPOCH)


func geometry() -> void:
	var pad := location(41.6, 179.987, 37.0)
	prepare(pad)
	var axes := Pad.frame(c.state.environment, 0.0, pad.lat_rad, pad.lon_rad, pad.azimuth_rad)
	var site := Runway.resolve({"up": axes.up, "forward": axes.forward})
	var preview := a.view(c, {"runway": site})
	check("strip.draft", preview.trial.runway == site, true)
	check("strip.over", preview.over, true)
	check("strip.present", preview.options.runway == site, true)
	check("strip.heading", preview.heading_deg, 37.0, 1e-10)
	check("strip.along", preview.along_m, 76.0, 1e-8)
	check("strip.cross", preview.cross_m, 0.0, 1e-8)
	check("strip.pitch", preview.pitch_deg, 0.0, 1e-9)
	check("strip.bank", preview.bank_deg, 0.0, 1e-9)
	var sample := a.view(c, {}, pad)
	check("strip.calibrated", sample.options.runway == site, true)
	check("strip.display", sample.runway_deg, 37.0, 1e-10)
	check("strip.preset", sample.options.heading_deg, 37.0, 1e-10)
	check("strip.ground_speed", sample.ground_mps, 0.0, 1e-9)
	check("strip.resting", sample.course_deg, null)
	check("strip.pending", c.advance_to_tick(0, 0.875), true)
	check("strip.clock", a.view(c, {}, pad).runway_axes == sample.runway_axes, true)
	check("strip.origin", c.solved_epoch_s(), EPOCH)
	var custom := a.view(c, {"runway": {"aim_m": 421.0}}, pad)
	check("strip.aim", custom.options.runway.aim_m, 421.0)
	check("strip.axes", custom.options.runway.up, site.up)
	check("strip.explicit", a.engage(c, "cruise", {"heading_deg": 304.0}, pad), true)
	check("strip.command", a.snapshot().options.heading_deg, 304.0)
	check("strip.automatic", a.snapshot().options.runway == site, true)
	var before := a.snapshot()
	check("strip.bad_command", a.engage(c, "cruise", {}, {"lat_rad": NAN}), false)
	check("strip.preserved", a.snapshot() == before, true)
	var remote := Runway.from_pad(environment(), location(-20.0, 103.0, 225.0))
	check("strip.other", a.engage(c, "approach", {"runway": remote}, pad), true)
	var guidance := a.view(c, {"slope_deg": 4.1}, pad)
	check("strip.guidance", guidance.options.runway == remote, true)
	check("strip.partial", guidance.trial.runway == remote, true)
	check("strip.proposed", guidance.trial.slope_deg, 4.1)
	guidance.options.runway.up.clear()
	check("strip.detached", a.snapshot().options.runway == remote, true)
	check("strip.equator", Runway.from_pad(environment(), location(0.0, 0.0, 90.0)) == Runway.DEFAULT, true)
	check("strip.default", Pilot.Course.settings({}).runway == Runway.DEFAULT, true)
	check("strip.independent", Pilot.Course.settings({}).heading_deg, 90.0)
	var no_ground := environment()
	no_ground.surface = false
	check("strip.airless_star", Runway.from_pad(no_ground, pad), {})
	check("strip.incomplete", Runway.from_pad(environment(), {"lat_rad": 0.0}), {})
	check("strip.invalid", Runway.from_pad(environment(), location(91.0, 0.0, 0.0)), {})
	check("strip.bad_axes", Runway.axes(environment(), {"up": F.ZERO, "forward": F.ZERO}, EPOCH), {})
	check("strip.bad_clock", Runway.axes(environment(), site, INF), {})
	for bearing in [0, 90, 180, 270, 360, -90]:
		var place := location(-56.0, -144.25, bearing)
		var preset := Pilot.Course.settings({}, environment(), place)
		check("compass.preset_%d" % bearing, preset.heading_deg, fposmod(bearing, 360.0), 1e-10)
	_orientation("seam", pad)
	_orientation("north", location(-56.0, -144.25, 0.0))
	_orientation("polar_n", location(90.0, -177.0, 63.0))
	_orientation("polar_s", location(-90.0, 40.0, 212.0))
	_orientation("retrograde", location(-56.0, -144.25, 271.0))


func _orientation(tag: String, pad: Dictionary) -> void:
	var lat: float = pad.lat_rad
	var lon: float = 0.0 if absf(lat) == PI / 2.0 else pad.lon_rad
	var course: float = pad.azimuth_rad
	var up := [-sin(lat), cos(lat) * cos(lon), -cos(lat) * sin(lon)]
	var north := [-cos(lat), -sin(lat) * cos(lon), sin(lat) * sin(lon)]
	var east := [0.0, -sin(lon), -cos(lon)]
	var forward := F.add(F.scale(north, cos(course)), east, sin(course))
	var right := F.cross(forward, up)
	var site := Runway.from_pad(environment(), pad)
	check(tag + ".fixed_up", F.norm(F.add(site.up, up, -1.0)), 0.0, 1e-14)
	check(tag + ".fixed_forward", F.norm(F.add(site.forward, forward, -1.0)), 0.0, 1e-14)
	var axes := Runway.axes(environment(), site, EPOCH)
	var turn := F.spin(F.IDENTITY, SPIN, EPOCH)
	for key in ["up", "forward", "right"]:
		var local: Array = {"up": up, "forward": forward, "right": right}[key]
		check(tag + "." + key, F.norm(F.add(axes[key], F.rotate(turn, local), -1.0)), 0.0, 1e-14)
	var reference := Pad.frame(environment(), EPOCH, lat, pad.lon_rad, course)
	var position := F.scale(reference.up, environment().radius_m + 2.0)
	var velocity := F.add(F.cross(SPIN, position), axes.forward, 65.0)
	var motion := {"environment": environment(), "position_m": position, "velocity_mps": velocity,
		"attitude_q": reference.horizontal_q}
	var reading := Runway.read(motion, site, EPOCH)
	check(tag + ".heading", reading.heading_deg, rad_to_deg(course), 1e-9)
	check(tag + ".course", reading.course_deg, rad_to_deg(course), 1e-9)
	check(tag + ".path", reading.along_mps, 65.0, 1e-10)
	check(tag + ".drift", reading.cross_mps, 0.0, 1e-10)
	check(tag + ".rotation", reading.runway_axes == axes, true)
	motion.position_m = F.add(position, axes.right, 20.0)
	check(tag + ".right_m", Runway.read(motion, site, EPOCH).cross_m, 20.0, 1e-8)


func _event(kind: String, age: float) -> void:
	# Reconstruct the instantaneous strip directly from pad kinematics.
	# Event times are launch ages. The strip belongs to the world clock.
	var s := c.state
	var axes := Pad.frame(s.environment, EPOCH + age, _pad.lat_rad, _pad.lon_rad, _pad.azimuth_rad)
	var ground := F.add(s.velocity_mps, F.cross(SPIN, s.position_m), -1.0)
	var up := F.scale(s.position_m, 1.0 / F.norm(s.position_m))
	events.append({"kind": kind, "age": age, "cross": F.dot(axes.right, s.position_m),
		"along": F.dot(axes.forward, s.position_m) - _site.threshold_m,
		"speed": F.norm(F.add(ground, up, -F.dot(up, ground))), "wheels": s.contact_count,
		"impact": s.impact_mps})


func _resume_oriented() -> void:
	var payload := {"craft": c.snapshot(), "controller": a.snapshot()}
	var saved: Dictionary = Wire.decode(JSON.parse_string(JSON.stringify(Wire.encode(payload))))
	check(_label + ".lossless", saved == payload, true)
	check(_label + ".pending", c.state.partial_tick > 0.0, true)
	var shadow := Craft.new()
	shadow.reference = Reference.new(EPOCH)
	var copy := Pilot.new()
	check(_label + ".restore", shadow.restore(saved.craft), true)
	check(_label + ".resume", copy.restore(saved.controller, shadow), true)
	check(_label + ".route", copy.snapshot().options.runway == _site, true)
	# Continue the same interval on a different draw cadence.
	check(_label + ".advance", a.advance(c, 3.0, _event), true)
	check(_label + ".sliced", copy.advance(shadow, 0.328125) and copy.advance(shadow, 2.671875), true)
	check(_label + ".pose", c.snapshot() == shadow.snapshot(), true)
	check(_label + ".commands", a.snapshot() == copy.snapshot(), true)
	check(_label + ".readout", a.view(c) == copy.view(shadow), true)
	c = shadow
	a = copy
	a.phase_changed.connect(_phase)


func circuit(label: String, pad: Dictionary, bank: float) -> void:
	_label = label
	_pad = pad.duplicate(true)
	prepare(_pad)
	_site = Runway.from_pad(c.state.environment, _pad)
	var heading := rad_to_deg(_pad.azimuth_rad)
	var mass: float = c.state.mass_kg
	c.stage()
	var stopped := c.snapshot()
	check(label + ".engage", a.engage(c, "circuit", {"bank_deg": bank}, pad), true)
	check(label + ".motionless", c.snapshot() == stopped, true)
	pad.azimuth_rad = 0.0
	check(label + ".owned", a.snapshot().options.runway == _site, true)
	check(label + ".bearing", a.snapshot().options.heading_deg, heading, 1e-10)
	a.phase_changed.connect(_phase)
	_to(5.0, label + ".roll")
	check(label + ".wheels", c.state.contact_count, 3)
	check(label + ".power", c.state.thrust_n > 0.0 and c.state.burned_kg > 0.0, true)
	_to(12.0, label + ".rise")
	var climb := a.view(c)
	check(label + ".climb", climb.status, "Climb")
	check(label + ".positive", climb.pitch_deg > 0.0 and climb.climb_mps > 0.0, true)
	check(label + ".straight", climb.cross_m, 0.0, 0.5)
	_to(42.0, label + ".outbound")
	var cruise := a.view(c)
	check(label + ".level", cruise.altitude_m, 150.0, 1.0)
	check(label + ".course", wrapf(cruise.course_deg - heading, -180.0, 180.0), 0.0, 0.3)
	check(label + ".strip", cruise.track_deg, 0.0, 0.3)
	_to(63.0234375, label + ".bank")
	check(label + ".hand", signf(a.view(c).bank_deg), signf(bank))
	_resume_oriented()
	_to(170.0, label + ".opposite")
	var back := a.view(c)
	check(label + ".downwind", back.status, "Downwind")
	check(label + ".parallel", wrapf(back.course_deg - heading - 180.0, -180.0, 180.0), 0.0, 0.3)
	check(label + ".side", signf(back.cross_m), signf(bank))
	_to(296.0, label + ".approach")
	var final := a.view(c)
	check(label + ".final", final.status, "Final")
	check(label + ".centre", final.cross_m, 0.0, 0.5)
	check(label + ".descend", final.climb_mps < 0.0 and final.controls.gear == 1.0, true)
	_to(333.0, label + ".stop")
	var parked := a.view(c, {}, _pad)
	check(label + ".park", a.status, "Parked")
	check(label + ".manual", not a.active() and not parked.secured, true)
	check(label + ".brakes", parked.controls.brake, 1.0)
	check(label + ".rubber", parked.contact_count, 3)
	check(label + ".physical", parked.ground_mps, 0.0, 0.12)
	check(label + ".remaining", parked.over and parked.remaining_m > 1400.0, true)
	check(label + ".soft", parked.impact_mps < 2.0, true)
	check(label + ".spent", parked.burned_kg > 20.0 and parked.burned_kg < 30.0, true)
	check(label + ".mass", mass - parked.mass_kg, parked.burned_kg, 1e-8)
	check(label + ".tank", parked.fuel_kg + parked.burned_kg, 500.0, 1e-8)
	check(label + ".sequence", phases.map(func(p): return p[0]), Pilot.Course.ROUTE.slice(1))
	check(label + ".time", phases.back()[1], a.released_s)
	check(label + ".history", events.map(func(e): return e.kind), ["Liftoff", "Touchdown"])
	if events.size() == 2:
		check(label + ".liftoff", events.front().along > 0.0 and events.front().along < _site.length_m, true)
		check(label + ".takeoff_axis", events.front().cross, 0.0, 1.0)
		var touch: Dictionary = events.back()
		check(label + ".touch", touch.along, 310.0, 15.0)
		check(label + ".offset", touch.cross, 0.0, 1.0)
		check(label + ".touch_speed", touch.speed, 48.0, 1.0)
		check(label + ".contact", touch.wheels > 0, true)
		print("Physical ", label, " ", events, " parked ", a.released_s,
			" position ", parked.along_m, " cross ", parked.cross_m, " spent ", parked.burned_kg)


func _initialize() -> void:
	var phase := OS.get_cmdline_user_args()[0]
	match phase:
		"strip_geometry": geometry()
		"strip_northeast": circuit(phase, location(41.6, 179.987, 37.0), 32.0)
		"strip_west": circuit(phase, location(-56.0, -144.25, 271.0), -32.0)
		_: check("strip.unknown", phase, "known test")
	print("DONE ", count)
	quit(1 if failed else 0)
