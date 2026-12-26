extends "res://tests/flightline.gd"
## Reproduce the same site with different flight ages. Keep a second
## launch, released stage, overlaid controller and the library independent.
const Shop = preload("res://core/flightline/workshop.gd")
const F = Line.Craft.F
const HOME := {"system_id": "vela", "version": 1, "body_id": "vela"}
const MOON := {"system_id": "vela", "version": 1, "body_id": "skein"}
const OUTER := {"system_id": "vela", "version": 1, "body_id": "orra"}


func _initialize() -> void:
	var shop = Shop.new()
	check("site.entry", shop.has_method("select_site"), true)
	check("site.placement", Line.Craft.new().has_method("configure_on_surface"), true)
	if not failed:
		_placements()
		_choices(shop)
		if not failed:
			_two_launches(shop)
	print("DONE ", count)
	quit(1 if failed else 0)


func _placements() -> void:
	for bay in ["spire", "swift"]:
		var library := Library.new()
		library.example(bay)
		var design := library.bench.resolved()
		var local = Line.Craft.new()
		var late = Line.Craft.new()
		# Tilted pole and non-cardinal phase exercise attitude composition.
		var spin := [-0.000125, 0.0001, -0.000085]
		var epoch := 36789.125
		var field := {"rotation_rps": spin}
		check(bay + ".site.local", local.configure(design, {"environment": field}), true)
		check(bay + ".site.attach", local.command("secure"), true)
		check(bay + ".site.elapsed", local.advance(epoch), true)
		check(bay + ".site.later", late.configure_on_surface(design, field, epoch), true)
		if failed:
			print(late.reason)
			return
		var s: Dictionary = late.state
		var old: Dictionary = local.state
		check(bay + ".site.fresh", s.elapsed_s, 0.0)
		check(bay + ".site.signed", s.phase, "pad" if bay == "spire" else "runway")
		check(bay + ".site.air", s.airspeed_mps, 0.0, 1e-10)
		check(bay + ".site.coast", F.norm(F.add(s.position_m, old.position_m, -1.0)), 0.0, 1e-8)
		check(bay + ".site.velocity", F.norm(F.add(s.velocity_mps, old.velocity_mps, -1.0)), 0.0, 1e-10)
		check(bay + ".site.w", F.norm(F.add(s.angular_rps, old.angular_rps, -1.0)), 0.0, 1e-12)
		for axis in 3:
			var v := F.ZERO.duplicate()
			v[axis] = 1.0
			var dq := F.add(F.rotate(s.attitude_q, v), F.rotate(old.attitude_q, v), -1.0)
			check(bay + ".site.pose.%d" % axis, F.norm(dq), 0.0, 1e-12)
		var prior: Dictionary = late.snapshot()
		check(bay + ".site.time", late.configure_on_surface(design, field, NAN), false)
		check(bay + ".site.empty", late.configure_on_surface(design, {"surface": false}, epoch), false)
		check(bay + ".site.intact", late.snapshot() == prior, true)
		var special := {"position_m": [10.0, 1700000.0, 900.0], "velocity_mps": [55.0, 0.0, -1800.0],
			"environment": field}
		check(bay + ".site.custom", late.configure(design, special), true)
		check(bay + ".site.custom_position", late.state.position_m, special.position_m)
		check(bay + ".site.custom_speed", late.state.velocity_mps, special.velocity_mps)
	# A quarter-turn about the pole has an independently known direction.
	var book := Library.new()
	var probe = Line.Craft.new()
	check("site.quarter", probe.configure_on_surface(book.bench.resolved(), {"rotation_rps": [-0.001, 0.0, 0.0]}, PI / 0.002), true)
	check("site.quarter.longitude", probe.state.position_m[1], 0.0, 1e-8)
	check("site.quarter.sign", probe.state.position_m[2] < -1600000.0, true)
	check("site.quarter.nose", F.rotate(probe.state.attitude_q, [0.0,1.0,0.0])[2], -1.0, 1e-12)


func _choices(shop) -> void:
	var legacy: Dictionary = shop.snapshot()
	var options: Array = shop.sites()
	check("site.first", shop.launch_site().key, HOME)
	check("site.labels", options.map(func(s): return s.label), ["Vela", "Skein", "Orra"])
	check("site.ground", options[0].gravity_mps2, 9.375)
	check("site.moon", options[1].gravity_mps2, 1.5)
	check("site.pressure", options[1].pressure_pa, 0.0)
	check("site.air", options[2].density_kg_m3, 0.0)
	options[0].key.body_id = "changed"
	check("site.options.detached", shop.sites()[0].key, HOME)
	var label: Dictionary = shop.launch_site()
	label.key.version = 9
	check("site.label.detached", shop.launch_site().key, HOME)
	check("site.schema", legacy.schema, Shop.VERSION)
	check("site.home.initial", shop.select_site(HOME), true)
	check("site.compatibility", shop.snapshot() == legacy, true)
	var choice := MOON.duplicate()
	check("site.choose", shop.select_site(choice), true)
	choice.body_id = "overwritten"
	check("site.owned", shop.launch_site().key, MOON)
	check("site.preflight", shop.line.flights.size(), 0)
	var picked: Dictionary = shop.snapshot()
	check("site.schema.new", picked.schema, "vela-workshop/6")
	check("site.selection.file", shop.restore(Wire.decode(JSON.parse_string(JSON.stringify(Wire.encode(picked))))), true)
	check("site.selection.loaded", shop.launch_site().key, MOON)
	for field in ["system_id", "version", "body_id", "extra"]:
		var invalid := MOON.duplicate()
		invalid[field] = 2 if field == "version" else "beyond"
		check("site.invalid." + field, shop.select_site(invalid), false)
		check("site.unchanged." + field, shop.snapshot() == picked, true)
	check("site.star", shop.select_site({"system_id": "vela", "version": 1, "body_id": "star"}), false)
	check("site.revisit", shop.select_site(HOME), true)
	var explicit: Dictionary = shop.snapshot()
	check("site.home.id", explicit.line.get("site"), HOME)
	check("site.home.visit", shop.restore(explicit), true)
	check("site.home.stable", shop.snapshot() == explicit, true)
	check("site.restore.home", shop.restore(legacy), true)
	check("site.compatibility.back", shop.snapshot() == legacy, true)


func _two_launches(shop) -> void:
	check("site.launch.home", shop.rollout(), true)
	var first: Dictionary = shop.snapshot()
	check("site.historical", not first.line.flights[0].has("origin"), true)
	check("site.secure", shop.line.command("secure"), true)
	check("site.wait", shop.line.advance(821.03125), true)
	check("site.change", shop.select_site(MOON), true)
	check("site.start", shop.rollout(), true)
	var line = shop.line
	if failed:
		print(shop.reason)
		return
	check("site.moon.id", line.primary_id(), "skein")
	check("site.moon.time", line.current().epoch_s, 821.03125)
	check("site.moon.age", line.active().state.elapsed_s, 0.0)
	check("site.moon.pad", line.active().state.phase, "pad")
	check("site.moon.radius", F.norm(line.active().state.position_m), 300000.0 + line.active().state.altitude_m, 1e-7)
	check("site.moon.zero", line.active().state.density_kg_m3, 0.0)
	check("site.moon.engine", line.command("stage"), true)
	check("site.moon.thrust", line.command("throttle", 1.0), true)
	check("site.moon.age2", line.advance(3.0), true)
	check("site.moon.climb", line.active().state.vertical_mps > 20.0, true)
	check("site.moon.separate", line.command("stage"), true)
	check("site.moon.advance", line.advance(1.0), true)
	check("site.moon.pieces", line.pieces().size(), 2)
	check("site.moon.epochs", line.pieces().all(func(b): return b.launch_epoch_s() == 821.03125), true)
	check("site.moon.env", line.pieces().all(func(b): return b.state.environment.radius_m == 300000.0), true)
	check("site.remember", shop.select_site(OUTER), true)
	check("site.next.no_retarget", line.primary_id(), "skein")
	var prior: Dictionary = shop.snapshot()
	check("site.next.identity", prior.line.site, OUTER)
	check("site.next.first", prior.line.flights[0].origin, HOME)
	check("site.next.other", prior.line.flights[1].origin, MOON)
	reopen(line, "site.launch_pair")
	check("site.combine", shop.restore(prior), true)
	check("site.moon.reopen", shop.line.primary_id(), "skein")
	check("site.moon.next", shop.launch_site().key, OUTER)
	_tamper(shop, prior)
	check("site.select.first", shop.line.select(0), true)
	check("site.first.env", shop.line.primary_id(), "vela")
	check("site.first.held", shop.line.active().state.secured, true)
	check("site.outer.launch", shop.rollout(), true)
	check("site.outer.env", shop.line.primary_id(), "orra")
	check("site.outer.radius", shop.line.active().state.environment.radius_m, 650000.0)
	reopen(shop.line, "site.trio")
	check("site.legacy.open", shop.restore(first), true)
	check("site.legacy.selection", shop.launch_site().key, HOME)
	check("site.legacy.exact", shop.snapshot() == first, true)


func _tamper(shop, prior: Dictionary) -> void:
	for issue in ["system", "edition", "missing", "foreign", "origin", "environment", "downgrade", "removed", "trial", "null"]:
		var changed := prior.duplicate(true)
		var second: Dictionary = changed.line.flights[1]
		match issue:
			"system": changed.line.site.system_id = "absent"
			"edition": second.origin.version = 2
			"missing": changed.line.erase("site")
			"foreign": second.origin.body_id = "invalid"
			"origin": second.origin = HOME
			"environment": second.bodies.back().environment = changed.line.flights[0].bodies[0].environment
			"downgrade":
				changed.schema = Shop.VERSION
				changed.line.schema = Line.VERSION
			"removed": second.erase("origin")
			"trial": second.trial_mu = 2.4e13
			"null": second.origin = null
		check("site.reject." + issue, shop.restore(changed), false)
		check("site.atomic." + issue, shop.snapshot() == prior, true)
