extends "res://tests/flightline/frames.gd"
## Cardinals and spherical distances below use independent analytic expectations.
## The flight fixtures supply real vehicles, separations and gravity transitions.
const Shop := preload("res://core/flightline/workshop.gd")
const Bearing := preload("res://core/flightline/home_bearing.gd")
const R := 1600000.0
const H := 124500.0


func _initialize() -> void:
	_launch_and_focus()
	_signed_arc()
	_singular()
	_rotation()
	_swift()
	_flight_frames()
	_practice()
	_graze()
	print("DONE ", count)
	quit(1 if failed else 0)


func _mark(latitude: float, longitude: float, key := HOME) -> Dictionary:
	return {"primary_key": key.duplicate(), "lat_rad": latitude, "lon_rad": longitude}


func _launch_and_focus() -> void:
	var shop := Shop.new()
	var line := shop.line
	check("oriel.no_line", Bearing.read(null).ok, false)
	check("oriel.empty", Bearing.read(line).scope, {})
	var pad := {"lat_rad":0.371, "lon_rad":-2.85, "azimuth_rad":1.1}
	check("oriel.move", shop.place_pad(HOME, pad), true)
	check("oriel.delay", line.advance_to(23567.125), true)
	check("oriel.rollout", shop.rollout(), true)
	check("oriel.hold", line.command("secure") and line.advance(100.003125), true)
	var before := shop.snapshot()
	var row: Dictionary = Bearing.read(line)
	check("oriel.ok", row.ok, true)
	check("oriel.still", row.track_rad, null)
	check("oriel.at_pad", row.bearing_rad, null)
	check("oriel.home", row.distance_m, 0.0)
	check("oriel.source", row.source, "launch")
	check("oriel.epoch", row.epoch_s, 23667.125)
	check("oriel.pending", row.pending_s, 0.003125, 1e-10)
	check("oriel.point", row.point.lat_rad, pad.lat_rad, 1e-14)
	check("oriel.launch", row.launch, _mark(pad.lat_rad, pad.lon_rad))
	check("oriel.authority", row.scope.primary_key, HOME)
	check("oriel.id", row.scope.flight_id, line.current().id)
	for field in ["scope", "point", "launch", "target"]:
		check("oriel.frozen." + field, row[field].is_read_only() and row[field].primary_key.is_read_only(), true)
	check("oriel.detached", shop.snapshot() == before and not line.current().origin.is_read_only(), true)
	check("oriel.watch.initial", Bearing.continues(line, row), true)
	check("oriel.change_site", shop.select_site(MOON), true)
	check("oriel.no_draft", Bearing.read(line) == row, true)
	check("oriel.second", shop.rollout(), true)
	var next: Dictionary = Bearing.read(line)
	check("oriel.watch.switched", Bearing.continues(line, row), false)
	check("oriel.new_frame", next.scope.primary_key, MOON)
	check("oriel.new_ship", next.scope != row.scope, true)
	check("oriel.return", line.select(0), true)
	check("oriel.revisit", Bearing.read(line) == row, true)
	check("oriel.failed_restore", shop.restore({}), false)
	check("oriel.untouched", Bearing.read(shop.line).scope == row.scope, true)
	check("oriel.reopen", shop.restore(shop.snapshot()), true)
	var resumed: Dictionary = Bearing.read(shop.line)
	check("oriel.watch.restored", Bearing.continues(shop.line, row), false)
	check("oriel.reused_id", resumed.scope.flight_id, row.scope.flight_id)
	check("oriel.new_objects", resumed.scope != row.scope, true)
	check("oriel.reloaded_pad", resumed.launch, row.launch)


func _signed_arc() -> void:
	# Local north and east speeds are 4 and 3. The vertical component
	# and the elevated radius must not enter the along/cross decomposition.
	var line := _start([0.0, R + H, 0.0], [-4.0, -17.5, -3.0], 0.0)
	var original := line.snapshot()
	var mark := _mark(0.0, PI / 2.0)
	var row := Bearing.read(line, mark)
	check("oriel.arc.mark", row.source, "mark")
	check("oriel.arc.arc", row.distance_m, PI * R / 2.0, 1e-8)
	check("oriel.arc.east", row.bearing_rad, PI / 2.0, 1e-14)
	check("oriel.arc.course", row.track_rad, atan2(3.0, 4.0), 1e-14)
	check("oriel.arc.horizontal", row.speed_mps, 5.0, 1e-12)
	check("oriel.arc.descending", row.climb_mps, -17.5, 1e-12)
	check("oriel.arc.height", row.altitude_m, H, 1e-9)
	check("oriel.arc.forward", row.along_m, 0.3 * PI * R, 1e-8)
	check("oriel.arc.right", row.cross_m, 0.4 * PI * R, 1e-8)
	mark.lon_rad *= -1.0
	var opposite := Bearing.read(line, mark)
	check("oriel.arc.west", opposite.bearing_rad, 1.5 * PI, 1e-14)
	check("oriel.arc.aft", opposite.along_m, -0.3 * PI * R, 1e-8)
	check("oriel.arc.left", opposite.cross_m, -0.4 * PI * R, 1e-8)
	mark.primary_key.system_id = "other"
	check("oriel.arc.pinned", row.target, _mark(0.0, PI / 2.0))
	for bad in [mark, _mark(0.0, 0.0, MOON), _mark(0.0, 0.0, HOME.merged({"version": 2}, true)),
			_mark(NAN, 1.0), _mark(0.0, INF), _mark(1.7, 0.0), {"lat_rad":0}, {"primary_key":HOME}]:
		var reading := Bearing.read(line, bad)
		var absent: bool = reading.ok and not reading.target and reading.distance_m == null \
			and reading.bearing_rad == null and not reading.target_reason.is_empty()
		check("oriel.arc.no_fallback." + str(count), absent, true)
	check("oriel.arc.no_effect", line.snapshot() == original, true)


func _singular() -> void:
	var r := R + H
	var line := _start([0.0, r, 0.0], [0.0, 7.0, 0.0], 0.0)
	var vertical := Bearing.read(line, _mark(0.1, 0.0))
	check("oriel.vertical.no_track", vertical.track_rad, null)
	check("oriel.vertical.climb", vertical.climb_mps, 7.0)
	check("oriel.vertical.true_north", vertical.bearing_rad, 0.0)
	check("oriel.vertical.no_right", vertical.cross_m, null)
	check("oriel.vertical.no_along", vertical.along_m, null)
	var s: Dictionary = line.active().state
	# A minuscule westward component rounds to one full turn if the
	# final addition in modular arithmetic is left uncorrected.
	s.velocity_mps = [-1.0, 0.0, 1e-18]
	var wrap := Bearing.read(line, _mark(0.1, -1e-18))
	check("oriel.vertical.wrap_track", wrap.track_rad >= 0.0 and wrap.track_rad < TAU, true)
	check("oriel.vertical.wrap_bearing", wrap.bearing_rad >= 0.0 and wrap.bearing_rad < TAU, true)
	s.velocity_mps = [0.0, 0.0, -42.0]
	var anti := Bearing.read(line, _mark(0.0, PI))
	check("oriel.antipode.bearing", anti.bearing_rad, null)
	check("oriel.antipode.arc", anti.distance_m, PI * R, 1e-8)
	check("oriel.antipode.no_axes", anti.along_m == null and anti.cross_m == null, true)
	check("oriel.antipode.has_track", anti.track_rad, PI / 2.0, 1e-14)
	var near := Bearing.read(line, _mark(0.0, PI - 1e-8))
	check("oriel.antipode.near", near.bearing_rad, PI / 2.0, 1e-12)
	for pole in [-1, 1]:
		var tag := "oriel.pole." + str(pole)
		s.position_m = [-pole * r, 0.0, 0.0]
		var row := Bearing.read(line)
		check(tag + ".meridian", row.point.lon_rad, 0.0)
		check(tag + ".latitude", row.point.lat_rad, pole * PI / 2.0, 1e-14)
		check(tag + ".east", row.track_rad, PI / 2.0, 1e-14)
		check(tag + ".equator", row.bearing_rad, PI if pole == 1 else 0.0, 1e-14)
		check(tag + ".right", row.cross_m, pole * PI * R / 2.0, 1e-8)
	# Inside the polar meridian convention the reported longitude is
	# already zero. A mark at this exact fix cannot point away from us.
	s.position_m = [-r, -6.0e-15 * r, 0.0]
	var same := Bearing.read(line, Bearing.read(line).point)
	check("oriel.pole.same_point", same.distance_m, 0.0)
	check("oriel.pole.no_azimuth", same.bearing_rad, null)
	var lon := deg_to_rad(179.0)
	s.position_m = [0.0, r * cos(lon), -r * sin(lon)]
	s.velocity_mps = [-12.0, 0.0, 0.0]
	var seam := Bearing.read(line, _mark(0.0, -lon))
	check("oriel.wrap.short", seam.distance_m, deg_to_rad(2.0) * R, 1e-8)
	check("oriel.wrap.east", seam.bearing_rad, PI / 2.0, 1e-14)
	check("oriel.wrap.right", seam.cross_m, seam.distance_m, 1e-8)


func _rotation() -> void:
	var line := _start([0.0, R + H, 0.0], [0.0, 0.0, -50.0], 1000.125)
	check("oriel.spin.wait", line.advance(0.03125), true)
	# Installed profiles currently have zero spin. Give this isolated craft
	# a quarter turn around north at the completed tick. At inertial -Z,
	# body-fixed east points toward -Y and the nose (+Y) faces west.
	var epoch := 1000.125 + 3.0 / 120.0
	var omega := PI / 2.0 / epoch
	var r := R + H
	var s: Dictionary = line.active().state
	s.environment = s.environment.duplicate(true)
	s.environment.rotation_rps = [-omega, 0.0, 0.0]
	s.position_m = [0.0, 0.0, -r]
	s.attitude_q = [0.0, 0.0, 0.0, 1.0]
	s.velocity_mps = [-4.0, -omega * r - 3.0, -8.0]
	var before := line.snapshot()
	var row := Bearing.read(line)
	check("oriel.spin.time", row.epoch_s, epoch)
	check("oriel.spin.pending", row.pending_s, 0.75 / 120.0, 1e-14)
	check("oriel.spin.longitude", row.point.lon_rad, 0.0, 1e-14)
	check("oriel.spin.mark", row.distance_m, 0.0)
	check("oriel.spin.track", row.track_rad, atan2(3.0, 4.0), 1e-12)
	check("oriel.spin.horizontal", row.speed_mps, 5.0, 1e-10)
	check("oriel.spin.rising", row.climb_mps, 8.0, 1e-10)
	check("oriel.spin.immutable", line.snapshot() == before, true)
	s.velocity_mps = [0.0, -omega * r, 0.0]
	var fixed := Bearing.read(line)
	check("oriel.spin.fixed", fixed.speed_mps, 0.0)
	check("oriel.spin.parked", fixed.track_rad, null)
	s.environment.surface = false
	check("oriel.spin.no_surface", Bearing.read(line).ok, false)
	s.environment = System.environment("skein")
	check("oriel.spin.wrong_surface", Bearing.read(line).ok, false)


func _swift() -> void:
	var line := Line.new()
	var plans := Library.new()
	check("oriel.swift.plan", plans.example("swift") and line.launch(plans.bench.snapshot()), true)
	var rest := Bearing.read(line)
	check("oriel.swift.runway", rest.launch, _mark(0.0, 0.0))
	check("oriel.swift.rest", rest.track_rad, null)
	check("oriel.swift.start", line.command("stage") and line.command("throttle", 1.0), true)
	check("oriel.swift.roll", line.advance(3.0), true)
	var before := line.snapshot()
	var row := Bearing.read(line, rest.point)
	check("oriel.swift.mark", row.target, rest.point)
	check("oriel.swift.distance", row.distance_m > 10.0, true)
	check("oriel.swift.track", row.track_rad, PI / 2.0, 0.02)
	check("oriel.swift.return", row.bearing_rad, 1.5 * PI, 0.02)
	check("oriel.swift.behind", row.along_m < 0 and row.speed_mps > 0, true)
	check("oriel.swift.ignition", Bearing.continues(line, rest), true)
	check("oriel.swift.scope", row.scope == rest.scope, true)
	check("oriel.swift.no_control", line.snapshot() == before, true)


func _flight_frames() -> void:
	# Two pieces reach the sphere crossing on opposite sides of one tick.
	var seed := _lunar_seed(0.1, 12000.0)
	var line := _start(seed.position_m, seed.velocity_mps, seed.epoch)
	var original := Bearing.read(line)
	check("oriel.pieces.stage", line.command("stage") and line.command("stage"), true)
	var prior := [Bearing.read(line)]
	check("oriel.pieces.inspect", line.select(0, 1), true)
	prior.append(Bearing.read(line))
	check("oriel.pieces.fly", line.advance(0.101), true)
	var keys := []
	for i in 2:
		var tag := "oriel.pieces." + str(i)
		check(tag + ".select", line.select(0, i), true)
		var before := line.snapshot()
		var row := Bearing.read(line)
		var name := System.primary(line.active().state.environment)
		keys.append(name)
		check(tag + ".identity", row.scope.primary_key, MOON if name == "skein" else HOME)
		check(tag + ".piece", row.scope.piece, i)
		check(tag + ".same_launch", row.scope.flight_instance == original.scope.flight_instance, true)
		check(tag + ".selected", row.scope.craft_instance == line.active().get_instance_id(), true)
		check(tag + ".individual", Bearing.continues(line, prior[i]), name == "vela")
		check(tag + ".has_home", not row.launch.is_empty(), name == "vela")
		check(tag + ".has_arc", row.distance_m != null, name == "vela")
		check(tag + ".valid", row.ok, true)
		check(tag + ".mark", Bearing.read(line, row.point).distance_m, 0.0)
		check(tag + ".no_mutation", line.snapshot() == before, true)
	check("oriel.pieces.mixed", keys.has("vela") and keys.has("skein"), true)
	line = _start(seed.position_m, seed.velocity_mps, seed.epoch)
	var start := Bearing.read(line)
	check("oriel.trip.inside", line.advance_to(12000.0), true)
	var away := Bearing.read(line)
	check("oriel.trip.away", away.scope.primary_key, MOON)
	check("oriel.trip.off_world", away.launch.is_empty() and not away.target_reason.is_empty(), true)
	check("oriel.trip.rejected", Bearing.read(line, original.point).target.is_empty(), true)
	check("oriel.trip.return", line.advance_to(12001.0 + seed.half), true)
	var back := Bearing.read(line)
	check("oriel.trip.round_trip", Bearing.continues(line, start), false)
	check("oriel.trip.launch", back.launch, original.launch)
	check("oriel.trip.returned", back.target == original.launch and back.distance_m != null, true)
	check("oriel.trip.reset", Bearing.read(line, away.point).target.is_empty(), true)


func _practice() -> void:
	var line := Line.new()
	check("oriel.practice.start", line.rehearse(), true)
	var before := line.snapshot()
	var row := Bearing.read(line)
	check("oriel.practice.no_launch", row.launch, {})
	check("oriel.practice.no_distance", row.distance_m, null)
	check("oriel.practice.no_bearing", row.bearing_rad, null)
	check("oriel.practice.mark", Bearing.read(line, row.point).distance_m, 0.0)
	check("oriel.practice.passive", line.snapshot() == before, true)
	check("oriel.practice.end", line.berth("end"), true)
	check("oriel.practice.foreign", line.rehearse({}, {}, 0, 0, {"mu":2.8e13}), true)
	var unknown := Bearing.read(line)
	check("oriel.practice.unknown", not unknown.ok and not unknown.reason.is_empty(), true)
	check("oriel.practice.no_key", unknown.scope.primary_key, {})
	var r := 1.92e6
	line = _start([0.0, r, 0.0], [0.0, 0.0, -5000.0], 4.5e6)
	var d := sqrt(System.sphere("vela") / r - 1.0)
	var t := sqrt(2.0 * pow(r, 3.0) / 2.4e13) * (d + pow(d, 3.0) / 3.0)
	check("oriel.escape.leave", line.advance(t + 32.111), true)
	var space := Bearing.read(line)
	check("oriel.escape.frame", space.scope.primary_key, ROOT)
	check("oriel.escape.no_surface", not space.ok and space.point.is_empty() and space.launch.is_empty(), true)


func _graze() -> void:
	# Two genuine gravity transitions can be inserted before a command
	# already recorded during the unsolved fraction of this same tick.
	var step := 1.0 / 120.0
	var time := step * 0.5
	var moon := System.local("skein", time)
	var p := F.add(moon.position_m, [System.sphere("skein") - 0.00009, 0.0, 0.0])
	var v := F.add(moon.velocity_mps, [0.0, -6500.0, 0.0])
	var seed := Patch.arc(p, v, "vela", time).at(-time)
	var line := _start(seed.position_m, seed.velocity_mps, 0.0)
	check("oriel.graze.pending", line.advance(step * 0.95), true)
	check("oriel.graze.first", line.command("manual"), true)
	check("oriel.graze.second", line.command("manual"), true)
	var earlier := Bearing.read(line)
	check("oriel.graze.drift", line.advance(step * 0.1), true)
	var events := line.current().events
	check("oriel.graze.count", events.size(), 5)
	check("oriel.graze.insertion", events[2].time < events[3].time, true)
	check("oriel.graze.same_scope", Bearing.read(line).scope == earlier.scope, true)
	check("oriel.graze.watch", Bearing.continues(line, earlier), false)
	var after := Bearing.read(line)
	check("oriel.graze.command", line.command("manual"), true)
	check("oriel.graze.stable", Bearing.continues(line, after), true)
