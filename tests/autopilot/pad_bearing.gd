extends "res://tests/relaunch/cases.gd"
## Compare departure telemetry and the armed plane with the rigid launch frame.
const Computer = preload("res://core/autopilot/computer.gd")
const Course = Computer.Course
const Craft = Computer.Craft
const Launch = preload("res://core/autopilot/readings.gd")
const Library = preload("res://core/drafting/library.gd")
const Pad = preload("res://core/rigid/pad.gd")
const Reference = preload("res://core/astrodynamics/reference.gd")
const System = Reference.System
const Wire = preload("res://core/storage/wire.gd")
const EPOCH := 47291.625
const VELA_M := 150000.0
const SKEIN_M := 120000.0
var _ship: Craft
var _pilot: Computer
var _released := []
var _events := []


static func location(latitude: float, longitude: float, bearing: float) -> Dictionary:
	return {"lat_rad": deg_to_rad(latitude), "lon_rad": deg_to_rad(longitude),
		"azimuth_rad": deg_to_rad(bearing)}


func rollout(tag: String, pad: Dictionary, world: String, spin := []) -> Craft:
	var book := Library.new()
	check(tag+".example", book.example("spire" if world == "vela" else "dart"), true)
	var env := System.environment(world)
	if spin:
		env.rotation_rps = spin.duplicate()
	var craft := Craft.new()
	check(tag+".configured", craft.configure_on_surface(book.bench.resolved(), env, EPOCH,
		pad.lat_rad, pad.lon_rad, pad.azimuth_rad), true)
	craft.reference = Reference.new(EPOCH)
	if world == "skein":
		craft.stage()
	return craft


func geometry(tag: String, pad: Dictionary, world: String) -> void:
	var craft := rollout(tag, pad, world)
	var s := craft.state
	var target := VELA_M if world == "vela" else SKEIN_M
	var expected := Pad.frame(s.environment, EPOCH, pad.lat_rad, pad.lon_rad, pad.azimuth_rad)
	var azimuth: float = rad_to_deg(pad.azimuth_rad)
	var course := Course.resolve(s, azimuth, EPOCH, pad)
	var preset := Course.default_heading_deg(craft, pad)
	check(tag+".preset", preset, fposmod(azimuth, 360.0), 1e-12)
	check(tag+".forward", F.norm(F.add(course.forward, expected.forward, -1.0)), 0.0, 1e-12)
	check(tag+".deck", F.norm(F.add(F.rotate(s.attitude_q, Pad.EAST), course.forward, -1.0)), 0.0, 1e-12)
	check(tag+".plane", F.dot(course.normal, course.forward), 0.0, 1e-12)
	var inclination := acos(cos(pad.lat_rad)*sin(pad.azimuth_rad))
	check(tag+".inclination", course.inclination_deg, rad_to_deg(inclination), 1e-10)
	var preview := Launch.sample(craft, [craft], {}, target, null, pad)
	var lon: float = 0.0 if absf(pad.lat_rad) == 0.5*PI else pad.lon_rad
	var east := [0.0, -sin(lon), -cos(lon)]
	check(tag+".east", F.norm(F.add(preview.track.east, east, -1.0)), 0.0, 1e-12)
	check(tag+".longitude", wrapf(preview.track.lon_rad-lon, -PI, PI), 0.0, 1e-12)
	check(tag+".preset_plane", preview.plan.normal == course.normal, true)
	var pilot := Computer.new()
	check(tag+".arm", pilot.engage(craft, target, null, pad), true)
	check(tag+".normal", F.norm(F.add(pilot.state.normal, expected.right)), 0.0, 1e-12)
	var live := Launch.sample(craft, [craft], pilot.state, target, NAN, pad)
	check(tag+".feedback", wrapf(live.plan.heading_deg-preset, -180.0, 180.0), 0.0, 1e-10)
	check(tag+".wrapped", live.plan.heading_deg >= 0.0 and live.plan.heading_deg < 360.0, true)
	check(tag+".feedback_axis", F.norm(F.add(live.plan.forward, expected.forward, -1.0)), 0.0, 1e-12)
	var custom := Pad.frame(s.environment, EPOCH, pad.lat_rad, pad.lon_rad, deg_to_rad(-35.25))
	check(tag+".override", pilot.engage(craft, target, -35.25, pad), true)
	check(tag+".selected", F.norm(F.add(pilot.state.normal, custom.right)), 0.0, 1e-12)



func delayed() -> void:
	# Production Vela and Skein have zero spin. A separate tilted
	# fixture makes it possible to detect using the wrong epoch.
	var pad := location(89.999999, -179.95, 295.125)
	var craft := rollout("wait", pad, "vela", [-0.0004, 0.00009, -0.00015])
	check("wait.secure", craft.command("secure"), true)
	check("wait.hold", craft.advance(273.12890625), true)
	var s := craft.state
	var epoch: float = EPOCH+s.tick/float(s.hz)
	check("wait.fraction", s.partial_tick > 0.0, true)
	var expected := Pad.frame(s.environment, epoch, pad.lat_rad, pad.lon_rad, pad.azimuth_rad)
	var draft := Launch.sample(craft, [craft], {}, VELA_M, null, pad)
	check("wait.preset", Course.default_heading_deg(craft, pad), 295.125, 1e-12)
	check("wait.held", draft.track.heading_rad, null)
	check("wait.ready", F.norm(F.add(draft.plan.forward, expected.forward, -1.0)), 0.0, 1e-12)
	check("wait.speed", draft.plan.inherited_mps, F.dot(s.velocity_mps, expected.forward), 1e-10)
	check("wait.transverse", draft.plan.across_mps, -F.dot(s.velocity_mps, expected.right), 1e-10)
	var pilot := Computer.new()
	check("wait.guide", pilot.engage(craft, VELA_M, null, pad), true)
	check("wait.normal", F.norm(F.add(pilot.state.normal, expected.right)), 0.0, 1e-12)
	var active := Launch.sample(craft, [craft], pilot.state, VELA_M, null, pad)
	check("wait.tangent", active.plan.heading_deg, 295.125, 1e-10)
	check("wait.still", s.secured and s.burned_kg == 0.0, true)
	var moving := s.duplicate(true)
	moving.velocity_mps = F.add(s.velocity_mps, expected.east, 35.0)
	var measured := Course.track(moving, epoch, pad)
	check("wait.course", measured.heading_rad, 0.5*PI, 1e-12)
	check("wait.east", measured.east_mps, 35.0, 1e-10)
	check("wait.north", measured.north_mps, 0.0, 1e-10)


func elsewhere() -> void:
	var start := location(37.8, -122.3, 244.75)
	var site := location(-53.0, 126.0, 173.0)
	var craft := rollout("away", site, "skein")
	check("away.ground", craft.command("secure"), true)
	var east := Course.resolve(craft.state, 90.0, EPOCH)
	check("away.default", Course.default_heading_deg(craft, start), 90.0)
	check("away.local", Course.resolve(craft.state, null, EPOCH, start) == east, true)
	var pilot := Computer.new()
	check("away.arm", pilot.engage(craft, SKEIN_M, null, start), true)
	check("away.actual", pilot.state.normal == east.normal, true)
	var custom := Course.resolve(craft.state, 38.25, EPOCH)
	check("away.heading", pilot.engage(craft, SKEIN_M, 38.25, start), true)
	check("away.plane", pilot.state.normal == custom.normal, true)
	var before := pilot.snapshot()
	check("away.invalid", pilot.engage(craft, SKEIN_M, NAN, start), false)
	check("away.incomplete", pilot.engage(craft, SKEIN_M, null, {"lat_rad": 0.0}), false)
	check("away.preserve", pilot.state == before.program, true)
	check("away.unbound", Course.resolve(craft.state, null, EPOCH), {})
	var home := location(0.0, 0.0, 90.0)
	var spire := rollout("home", home, "vela")
	check("home.original", pilot.engage(spire, VELA_M), true)
	var existing := pilot.snapshot()
	check("home.placed", pilot.engage(spire, VELA_M, null, home), true)
	check("home.identical", pilot.snapshot() == existing, true)


func stand() -> void:
	var pad := location(-45.0, -123.0, 42.375)
	var craft := rollout("stand", pad, "vela")
	check("stand.settle", craft.advance(7.0), true)
	check("stand.support", craft.state.phase, "pad")
	check("stand.unpowered", craft.state.burned_kg, 0.0)
	check("stand.preset", Course.default_heading_deg(craft, pad), 42.375, 1e-12)
	var pilot := Computer.new()
	check("stand.arm", pilot.engage(craft, VELA_M, null, pad), true)
	var axes := Pad.frame(craft.state.environment, EPOCH, pad.lat_rad, pad.lon_rad, pad.azimuth_rad)
	check("stand.plane", F.norm(F.add(pilot.state.normal, axes.right)), 0.0, 1e-12)
	check("stand.secure", craft.command("secure"), true)
	check("stand.wait", craft.advance(1e9), true)
	check("stand.held", Course.default_heading_deg(craft, pad), 42.375, 1e-12)
	var nearby := pad.duplicate()
	nearby.lat_rad += 0.01/craft.state.environment.radius_m
	check("stand.neighbour", Course.default_heading_deg(craft, nearby), 90.0)
	check("stand.release", craft.command("release"), true)
	check("stand.free", craft.advance(0.125), true)
	check("stand.remember", Course.default_heading_deg(craft, pad), 42.375, 1e-12)
	nearby.lat_rad = pad.lat_rad + 1.0/craft.state.environment.radius_m
	check("stand.separate", Course.default_heading_deg(craft, nearby), 90.0)


func _notice(kind: String, _time: float) -> void:
	_events.append(kind)


func _stage() -> bool:
	var start: int = _ship.state.stage
	_released.append_array(_ship.stage())
	return _ship.state.stage != start


func _resume(tag: String) -> void:
	var checkpoint := {"craft": _ship.snapshot(), "controller": _pilot.snapshot()}
	var packet: Dictionary = Wire.decode(JSON.parse_string(JSON.stringify(Wire.encode(checkpoint))))
	check(tag+".wire", packet == checkpoint, true)
	var shadow := Craft.new()
	var copy := Computer.new()
	shadow.reference = Reference.new(EPOCH)
	check(tag+".reopen", shadow.restore(packet.craft), true)
	check(tag+".resume", copy.restore(packet.controller, shadow), true)
	check(tag+".controller", copy.snapshot() == _pilot.snapshot(), true)
	# Exercise the saved unsolved tick and a different time batch.
	check(tag+".step", _pilot.advance(_ship, 3.125, _notice, _stage), true)
	check(tag+".split", copy.advance(shadow, 2.71875) and copy.advance(shadow, 0.40625), true)
	check(tag+".airframe", shadow.snapshot() == _ship.snapshot(), true)
	check(tag+".controls", copy.snapshot() == _pilot.snapshot(), true)
	_ship = shadow
	_pilot = copy


static func _plane_error(s: Dictionary, normal: Array) -> float:
	var angular := F.cross(s.position_m, s.velocity_mps)
	return rad_to_deg(atan2(F.norm(F.cross(angular, normal)), F.dot(angular, normal)))


func flight(world: String, pad: Dictionary, override: Variant) -> void:
	var tag := "ascent."+world
	_ship = rollout(tag, pad, world)
	_pilot = Computer.new()
	var vela := world == "vela"
	var target := VELA_M if vela else SKEIN_M
	var azimuth: float = pad.azimuth_rad if override == null else deg_to_rad(override)
	var axes := Pad.frame(_ship.state.environment, EPOCH, pad.lat_rad, pad.lon_rad, azimuth)
	var normal := F.scale(axes.right, -1.0)
	var fuel: float = _ship.state.fuel_kg
	var mass: float = _ship.state.mass_kg
	var before := _ship.snapshot()
	var plan: Dictionary = Launch.sample(_ship, [_ship], {}, target, override, pad).plan
	check(tag+".preview", F.norm(F.add(plan.normal, normal, -1.0)), 0.0, 1e-12)
	check(tag+".arm", _pilot.engage(_ship, target, override, pad), true)
	check(tag+".read_only", _ship.snapshot() == before, true)
	check(tag+".plane", _pilot.state.normal == plan.normal, true)
	pad.azimuth_rad = 0.0
	var middle := 58.12890625 if vela else 5.12890625
	check(tag+".takeoff", _pilot.advance(_ship, middle, _notice, _stage), true)
	check(tag+".flight", _events.has("Liftoff") and _ship.state.thrust_n > 0.0, true)
	check(tag+".powered", _pilot.state.get("phase"), "turn" if vela else "climb")
	check(tag+".partial", _ship.state.partial_tick > 0.0, true)
	check(tag+".frozen", _pilot.state.normal == plan.normal, true)
	check(tag+".inclining", _plane_error(_ship.state, normal), 0.0, 0.1)
	_resume(tag)
	var finish_s := 500.0 if vela else 2300.0
	check(tag+".insert", _pilot.advance(_ship, finish_s-_ship.state.elapsed_s, _notice, _stage), true)
	check(tag+".established", _pilot.status, Computer.COMPLETE)
	check(tag+".history", _events.has(Computer.COMPLETE), true)
	var s := _ship.state
	check(tag+".epoch", _ship.solved_epoch_s(), EPOCH+finish_s)
	check(tag+".phase", s.phase, "orbit")
	check(tag+".shutdown", s.thrust_n == 0.0 and s.controls.throttle == 0.0, true)
	check(tag+".direction", _plane_error(s, normal), 0.0, 0.1)
	check(tag+".inclination", s.inclination_deg, plan.inclination_deg, 0.1)
	check(tag+".separated", _released.size(), 1 if vela else 0)
	var used: float = s.burned_kg
	for other in _released:
		used += other.state.burned_kg
		fuel -= other.state.fuel_kg
		mass -= other.state.mass_kg
	check(tag+".fuel", fuel - s.fuel_kg, used, 1e-6)
	check(tag+".mass", mass - s.mass_kg, used, 1e-6)
	check(tag+".reserve", s.fuel_kg > 0.0 and used > 0.0, true)
	var energy: float = 0.5*F.dot(s.velocity_mps, s.velocity_mps)-s.environment.mu/F.norm(s.position_m)
	check(tag+".energy", energy, s.specific_energy, 1e-7)
	check(tag+".closed", energy < 0.0 and s.period_s != null, true)
	if s.period_s == null:
		return
	check(tag+".low", s.periapsis_m, target, 150.0)
	check(tag+".high", s.apoapsis_m, target, 150.0)
	print("Physical ", world, " reached ", s.periapsis_m, " × ", s.apoapsis_m,
		" m  axis error ", _plane_error(s, normal), "°  burned ", used, " kg")
	var start: Array = s.position_m.duplicate()
	var available: float = s.fuel_kg
	var distance: float = s.speed_mps/s.hz
	check(tag+".revolution", _pilot.advance(_ship, s.period_s), true)
	check(tag+".return", F.norm(F.add(_ship.state.position_m, start, -1.0)) < distance, true)
	check(tag+".coast", _ship.state.fuel_kg, available)


func _saturated_steering() -> void:
	var state := {"attitude_q": F.IDENTITY, "hz": 120, "torque_nm": F.ZERO, "angular_rps": F.ZERO,
		"inertia_kg_m2": [1.0, 1.0, 1.0], "controls": {"pitch": 0.0, "yaw": 0.0}}
	var command := Computer.G.steer(state, [0.6, 0.0, 0.8], {"torque": 1.0})
	check("stick.pitch", command.pitch, 0.8, 1e-14)
	check("stick.yaw", command.yaw, 0.6, 1e-14)
	var single := Computer.G.steer(state, [0.0, 0.0, 1.0], {"torque": 1.0})
	check("stick.axial", single.pitch, 1.0)
	check("stick.straight", single.yaw, 0.0)


func _initialize() -> void:
	match OS.get_cmdline_user_args()[0]:
		"rocket_geometry":
			_saturated_steering()
			geometry("north", location(90.0, 124.625, 42.375), "vela")
			geometry("south", location(-90.0, -72.25, 253.0), "skein")
			geometry("near", location(89.999999, -132.0, 86.0), "vela")
			geometry("date", location(-35.25, 180.0, 270.0), "skein")
			geometry("west", location(66.0, -180.0, 35.5), "vela")
			geometry("below", location(-89.999999, 177.25, 86.0), "skein")
			geometry("wrap", location(89.999999, -139.8, 0.0), "vela")
			delayed()
			elsewhere()
			stand()
		"rocket_spire": flight("vela", location(90.0, 138.625, 42.375), null)
		"rocket_dart": flight("skein", location(-89.999999, -139.8, 203.5), 253.0)
		_: check("unknown_phase", false, true)
	finish()
