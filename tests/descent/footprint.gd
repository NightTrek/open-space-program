extends "res://tests/descent/cases.gd"
## Contact times and footprint forecasts checked against the ordinary
## six-axis solver at its physical tick, plus analytic airless references.
const Craft = preload("res://core/rigid/craft.gd")
const Reference = preload("res://core/astrodynamics/reference.gd")
const System = Reference.System
const Monitor = preload("res://core/descent/monitor.gd")
const Ground = preload("res://core/descent/ground.gd")
const RAD := 300000.0
const MU := 1.35e11


func part(id: int, code: String, y := 0.0, fill := 1.0) -> Dictionary:
	return {"id": id, "parent": id-1, "part_id": code, "fill": fill,
		"transform": Transform3D(Basis.IDENTITY, Vector3.UP*y)}


func drop(parts: Array, height: float, velocity: Array, changes := {}, options := {}) -> Craft:
	var craft := Craft.new()
	var env := System.environment("skein")
	env.merge(changes, true)
	var setup := {"position_m": [0.0, RAD + height, 0.0], "velocity_mps": velocity, "environment": env}
	setup.merge(options, true)
	if not craft.configure({"parts": parts}, setup):
		push_error(craft.reason)
	return craft


func _confirm(id: String, craft: Craft, predicted: Dictionary) -> void:
	var events := []
	var hz: int = craft.state.hz
	var origin: float = craft.state.elapsed_s
	var seconds: float = predicted.delay_s + 1.1/hz
	var receipt := func(kind, at):
		if kind == "Touchdown":
			events.append(at - origin)
	check(id+".advance", craft.advance(seconds, receipt), true)
	check(id+".touch", not events.is_empty(), true)
	if events:
		check(id+".first", events.front(), predicted.delay_s, 1.001/hz)
		check(id+".after", events.front() + 1e-5 >= predicted.delay_s, true)
	var ground := Ground.sample(craft.state, craft.state.environment, craft.state.tick / float(hz))
	var actual := Ground.offset(ground, predicted.track)
	check(id+".near", actual.distance_m < (predicted.track.speed_mps+1.0) * 2.0/hz, true)


func _radial() -> void:
	var pod := [part(1, "pod")]
	var deck := Craft.new()
	check("foot.placed", deck.configure({"parts": pod}, {"environment": System.environment("skein")}), true)
	var parked := Monitor.read(deck)
	check("foot.on_ground", parked.status, "grounded")
	check("foot.contact", parked.gap_m, 0.0, 1e-8)
	var height := 1123.4531
	var craft := drop(pod, height + deck.state.altitude_m, F.ZERO)
	craft.reference = Reference.new(8.36e6)
	var before := craft.snapshot()
	var reading := Monitor.read(craft, Ground.site(0.0, 0.001))
	check("foot.detached", before == craft.snapshot(), true)
	check("foot.primary", reading.primary, "skein")
	check("foot.gap", reading.gap_m, height, 1e-8)
	check("foot.clearance", reading.track.altitude_m > reading.gap_m, true)
	check("foot.status", reading.status, "approach")
	var r0: float = RAD + deck.state.altitude_m + height
	var ratio: float = (RAD + deck.state.altitude_m) / r0
	var duration := sqrt(r0*r0*r0/(2.0*MU)) * (acos(sqrt(ratio)) + sqrt(ratio*(1.0-ratio)))
	var contact: Dictionary = reading.contact
	check("foot.analytic", contact.delay_s, duration, 1e-8)
	check("foot.analytic_speed", contact.track.vertical_mps, -sqrt(2.0*MU*(1.0/ratio-1.0)/r0), 1e-8)
	check("foot.downrange", contact.miss.distance_m, 300.0, 1e-6)
	check("foot.class", reading.drive.thrust_n, 0.0)
	check("foot.budget", reading.brake.duration_s, null)
	_confirm("foot.radial", craft, contact)


func _inclined() -> void:
	var pod := [part(1, "pod")]
	for hz in [30, 120, 144]:
		var tag := "track.%d" % hz
		var spin := [-0.0007, 0.0, 0.0]
		var craft := drop(pod, 834.0, [-24.0, -13.1, -15.0], {"rotation_rps": spin},
			{"angular_rps": [0.35, 0.0, 0.0], "hz": hz})
		craft.advance(1.0 + 0.27/hz)
		var reading := Monitor.read(craft)
		var hit: Dictionary = reading.contact
		check(tag+".inclined", hit.track.lat_rad > 0, true)
		check(tag+".turned", hit.track.lon_rad < 0, true)
		check(tag+".hull", hit.track.altitude_m > 0, true)
		check(tag+".spin", reading.attitude_model, "free")
		check(tag+".phase", hit.time_s - hit.delay_s, 0.27/hz, 1e-11)
		var target := Ground.site(hit.track.lat_rad, hit.track.lon_rad)
		var copy := Craft.new()
		check(tag+".reload", copy.restore(craft.snapshot()), true)
		var trial := Monitor.read(copy, target, 40)
		check(tag+".path", trial.route.size(), 41)
		check(tag+".path_start", trial.route.front().lat_rad, reading.track.lat_rad, 1e-13)
		check(tag+".path_hit", trial.route.back().time_s, trial.contact.time_s, 1e-10)
		check(tag+".path_lon", trial.route.back().lon_rad, trial.contact.track.lon_rad, 1e-12)
		check(tag+".same", trial.contact.track == hit.track, true)
		check(tag+".bullseye", trial.contact.miss.distance_m, 0.0, 1e-8)
		check(tag+".inclination", trial.target.distance_m > 1000.0, true)
		_confirm(tag, copy, trial.contact)


func _gear() -> void:
	var parts := [part(1, "pod"), part(2, "mesa", -2.0)]
	var craft := drop(parts, 26.0, [0.0, -10.0, 0.0], {"mu": 0.0})
	var deployed := Monitor.read(craft)
	check("gear.level", deployed.contact.delay_s, deployed.gap_m/10.0, 1e-9)
	var lowered := Craft.new()
	lowered.restore(craft.snapshot())
	_confirm("gear.lowered", lowered, deployed.contact)
	craft.command("gear", 0.0)
	var stowed := Monitor.read(craft)
	check("gear.reduced", deployed.gap_m < stowed.gap_m, true)
	check("gear.later", stowed.contact.delay_s > deployed.contact.delay_s, true)
	_confirm("gear.up", craft, stowed.contact)


func _conditions() -> void:
	var pod := [part(1, "pod")]
	check("empty.unprepared", Monitor.read(Craft.new()).ok, false)
	check("empty.no_vehicle", Monitor.read(null).ok, false)
	var free := drop(pod, 30.0, [0.0, -3.0, 0.0], {"surface": false})
	check("empty.no_terrain", Monitor.read(free).status, "no_surface")
	check("empty.empty_footprint", Monitor.read(free).contact, {})
	var high := drop(pod, 120000.0, [0.0, 0.0, -sqrt(MU/420000.0)])
	check("clear.orbit", Monitor.read(high).status, "clear")
	check("clear.contacts", Monitor.read(high).contact, {})
	var escape := drop(pod, 110000.0, [0.0, 650.0, 0.0])
	escape.reference = Reference.new(3.0e6)
	var departure := Monitor.read(escape, {}, 31)
	check("clear.transition", departure.status, "transition")
	check("clear.body", departure.transition.destination, "vela")
	check("clear.no_later_hit", departure.contact, {})
	check("clear.path_ends", departure.route.back().time_s, departure.transition.time_s, 1e-8)
	var air := drop(pod, 20.0, [0.0, -2.0, 0.0], {"density_kg_m3": 1.225, "pressure_pa": 101325.0})
	check("clear.drag", Monitor.read(air).atmosphere, true)
	var stack := [part(1, "pod"), part(2, "drum", -3.0), part(3, "kite", -6.0)]
	var active := drop(stack, 350.0, [0.0, -20.0, 0.0])
	check("drive.unlit", Monitor.read(active).brake.hover_fraction, null)
	active.stage()
	var first := Monitor.read(active)
	check("drive.lit", first.drive.thrust_n > 0, true)
	check("drive.gravity", first.gravity_mps2, MU/pow(RAD + 350.0, 2.0), 1e-12)
	check("drive.arrest", first.brake.net_margin_m > 0.0 and first.brake.reserve_mps > 0.0, true)
	active.command("throttle", 0.5)
	active.advance(0.25)
	var before := active.snapshot()
	var lit := Monitor.read(active)
	check("drive.powered", lit.powered, true)
	check("drive.draw", lit.drive.usable_kg < first.drive.usable_kg, true)
	check("drive.no_changes", active.snapshot() == before, true)
	stack[1].fill = 0.0
	var empty := drop(stack, 350.0, [0.0, -20.0, 0.0])
	empty.stage()
	check("drive.empty", Monitor.read(empty).brake.hover_fraction, null)


func _edges() -> void:
	var pod := [part(1, "pod")]
	# At periapsis the centre misses the surface, but the hull clips it.
	var arc := Reference.Patch.arc([0.0, RAD + 0.2, 0.0], [0.0, 0.0, -700.0], "skein", 0.0)
	check("grazing.clear_centre", arc.events.has("CONTACT"), false)
	var seed := arc.at(-12.0)
	var graze := drop(pod, 0.0, seed.velocity_mps, {}, {"position_m": seed.position_m})
	var hit := Monitor.read(graze)
	check("grazing.intersection", hit.status, "approach")
	if hit.contact:
		check("grazing.early", hit.contact.delay_s < 12.0, true)
		_confirm("grazing", graze, hit.contact)
	var low := drop(pod, 0.5 * Craft.Catalog.get_part("pod").length_m + 0.1, [0.0, 8.0, 0.0])
	var arc_back := Monitor.read(low)
	check("rising.intersection", arc_back.status, "approach")
	if arc_back.contact:
		check("rising.back", arc_back.contact.delay_s > 10, true)
		_confirm("rising", low, arc_back.contact)
	var tilted := drop(pod, 40.0, [0.0, -6.0, 0.0], {}, {"attitude_q": F.spin(F.IDENTITY, [0.0, 0.0, PI], 0.5)})
	var rotated := Monitor.read(tilted)
	check("tipped.profile", rotated.gap_m, 40.0 - Craft.Catalog.get_part("pod").radius_m, 1e-5)
	_confirm("tipped", tilted, rotated.contact)
	check("input.unknown_lat", Monitor.read(tilted, {"lon_rad": 0.0}).ok, false)
	check("input.invalid", Monitor.read(tilted, {"lat_rad": NAN, "lon_rad": 0.0}).ok, false)
	var aerial := drop([part(1, "mesa")], 80.0, F.ZERO)
	aerial.command("gear", 0.0)
	check("input.no_points", Monitor.read(aerial).status, "unknown")
	var ballast := part(2, "weight")
	ballast.transform = Transform3D(Basis.IDENTITY, Vector3(1.0, -0.5, 0.0))
	var asymmetric := drop([part(1, "pod"), ballast], 100.0, F.ZERO,
		{}, {"angular_rps": [0.1, 0.01, -0.02]})
	asymmetric.command("roll", 0.5)
	asymmetric.advance(0.375)
	asymmetric.command("roll", 0.0)
	check("spin.unavailable", Monitor.read(asymmetric).attitude_model, "fixed")


func _initialize() -> void:
	_radial()
	_inclined()
	_gear()
	_conditions()
	_edges()
	finish()
