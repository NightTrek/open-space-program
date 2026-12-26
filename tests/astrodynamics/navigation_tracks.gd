extends "res://tests/astrodynamics/navigation_ephemeris.gd"
## A detached track remains usable by a solver after the builder and its
## provider references have left scope. Crossings carry the full edition.


class StaticProvider:
	var point := {"position_m": [NEAR, 0.0, 0.0], "velocity_mps": F.ZERO.duplicate()}

	func sample(_epoch: float) -> Dictionary:
		return point


func detached() -> Frames.Transfer.Body:
	var provider := StaticProvider.new()
	var data := definition()
	data.companion.erase("split_local")
	data.companion.local = provider.sample
	var context := Frames.create("detached", 1, DATE, data)
	return context.track(context.key("companion"))


func envelopes() -> void:
	var failures := []
	for field in ["near_m", "far_m", "acceleration_mps2", "uncertainty_m", "sphere_m"]:
		var incomplete := definition()
		incomplete.companion.erase(field)
		var frames := Frames.create("unbounded", 3, DATE, incomplete)
		var key := frames.key("companion")
		if not frames.ok or frames.track(key) or frames.bounds(key) or frames.inside_m(key) != 0.0 \
				or frames.inside_m(frames.root()) != 0.0 or frames.local(key, PERI_S) != moon(PERI_S) \
				or frames.scan(null, frames.root(), key, PERI_S, 0.0, 1.0).ok:
			failures.append(field)
	check("frames.partial", failures, [])
	var crowded := definition()
	crowded.companion.sphere_m = NEAR + 1.0
	check("frames.overlap", Frames.create("crowded", 1, DATE, crowded).inside_m(
		{"system_id": "crowded", "version": 1, "body_id": "host"}), 0.0)
	var uncertain := definition()
	uncertain.companion.uncertainty_m = 2.5
	var context := Frames.create("uncertain", 1, DATE, uncertain)
	var key := context.key("companion")
	var track := context.track(key)
	check("frames.uncertainty_sum", track.uncertainty(), 2.5 + 32.0 * System.EPS * FAR)
	check("frames.uncertainty_out", context.inside_m(key), RADIUS - track.uncertainty())
	check("frames.uncertainty_in", context.inside_m(context.root()), NEAR - RADIUS - track.uncertainty())
	var absolute := definition()
	absolute.companion.erase("split_local")
	var provider := Frames.create("absolute", 2, DATE, absolute)
	var child := provider.key("companion")
	check("frames.absolute", provider.local(child, 100.0, 0.125), moon(100.125))
	check("frames.absolute_track", provider.track(child).sample(100.0, 0.125), moon(100.125))
	check("frames.absolute_precision", provider.track(child).split_local.is_valid(), false)
	var saved := detached()
	check("frames.detached", saved.sample(21.3, 0.0), StaticProvider.new().point)
	var sample := saved.sample(0.0, 1.0)
	if sample:
		sample.position_m[0] = 100.0
		sample.velocity_mps[0] = 10.0
	check("frames.sample_snapshot", saved.sample(21.3, 0.0), StaticProvider.new().point)


func broken() -> void:
	var failed_samples := [null, 12, {}, {"position_m": F.ZERO, "velocity_mps": [0.0, 0.0]},
		{"position_m": [NEAR, 0, 0], "velocity_mps": [0.0, INF, 0.0]},
		{"position_m": [FAR + 1, 0.0, 0.0], "velocity_mps": F.ZERO},
		{"position_m": [0.0, NEAR - 1, 0.0], "velocity_mps": F.ZERO}]
	var accepted := []
	for i in failed_samples.size():
		var data := definition()
		data.companion.split_local = func(_t, _dt): return failed_samples[i]
		var context := Frames.create("broken", 1, DATE, data)
		var key := context.key("companion")
		var arc := approach(PERI_S, 126.0, [RADIUS, 0.0, 0.0], [-2200.0, 430.0, 810.0])
		var report := context.scan(arc, context.root(), key, PERI_S - 126.0, 0.0, 300.0)
		if not context.ok or context.local(key, PERI_S) or context.convert(F.ZERO, F.ZERO, key, context.root(), PERI_S) \
				or context.track(key).sample(PERI_S, 0.0) or report.ok or not report.reason or report.event:
			accepted.append(i)
	check("frames.bad_sample", accepted, [])


func encounter() -> void:
	var context := Frames.create("eccentric", 11, DATE, definition())
	var body := context.key("companion")
	var source := context.root()
	var instant := PERI_S - 513.34
	var lead := 0.002
	var span := 1.0 / 120.0
	var radius := 7.5
	var data := definition()
	data.companion.sphere_m = radius
	data.companion.radius_m = 1.0
	context = Frames.create("eccentric", 12, DATE, data)
	var target := context.key("companion")
	var parent_key := context.root()
	var epoch := instant - lead
	var p := [radius, 0.0, 0.0]
	var v := [-6300.0, 1300.0, 500.0]
	var arc := approach(instant, lead, p, v)
	check("frames.both_exterior", gap(arc, epoch, 0.0) > radius and gap(arc, epoch, span) > radius, true)
	check("frames.old_source", context.scan(arc, source, target, epoch, 0.0, span).ok, false)
	check("frames.old_target", context.scan(arc, parent_key, body, epoch, 0.0, span).ok, false)
	check("frames.wrong_parent", context.scan(arc, target, target, epoch, 0.0, span).ok, false)
	check("frames.root_target", context.scan(arc, target, parent_key, epoch, 0.0, span).ok, false)
	var early := context.scan(arc, parent_key, target, epoch, 0.0, lead * 0.5)
	check("frames.pre_entry", early.ok and early.event.is_empty(), true)
	var report := context.scan(arc, parent_key, target, epoch, 0.0, span)
	check("frames.entered", report.ok and not report.event.is_empty(), true)
	if not report.event:
		return
	var hit: Dictionary = report.event
	check("frames.source", hit.source_key, parent_key)
	check("frames.target", hit.destination_key, target)
	check("frames.arrival", hit.time_s, lead, 1e-10)
	check("frames.hit_position", F.norm(F.add(hit.position_m, p, -1.0)), 0.0, 1e-7)
	check("frames.hit_velocity", F.norm(F.add(hit.velocity_mps, v, -1.0)), 0.0, 1e-8)
	var at := arc.at(hit.time_s)
	var local := context.convert(at.position_m, at.velocity_mps, parent_key, target, epoch, hit.time_s)
	check("frames.crossing_position", local.position_m, hit.position_m)
	check("frames.crossing_velocity", local.velocity_mps, hit.velocity_mps)
	var partial := context.scan(arc, parent_key, target, epoch, lead * 0.5, span)
	check("frames.interval", partial.event, hit)
	var later := context.scan(arc, parent_key, target, epoch, lead * 1.1, span)
	check("frames.start_inside", later.event.time_s, lead * 1.1)
	var path := context.track(target)
	var direct := Encounter.scan(arc, MU, epoch, 0.0, span, path.bounds, path.local, path.split_local)
	hit.erase("source_key")
	hit.erase("destination_key")
	check("frames.encounter_contract", direct.event, hit)


func isolated(context: Frames.Context, foreign: Dictionary, opposite: bool) -> int:
	var key := context.key("companion")
	var errors := 0
	for i in 200:
		var t := PERI_S + i * 0.875
		var point := context.state(key, context.root(), t, 0.0007)
		var expected := reverse(t, 0.0007) if opposite else moon_split(t, 0.0007)
		if context.has(foreign) or context.state(key, foreign, t) or point != expected \
				or context.track(key).sample(t, 0.0007) != expected:
			errors += 1
	return errors


func concurrent() -> void:
	var data := definition()
	var a := Frames.create("first", 3, DATE, data)
	data.companion.erase("local")
	data.companion.split_local = reverse
	var b := Frames.create("second", 3, {"scale": "other", "epoch": "another zero"}, data)
	var c := Frames.create("first", 4, DATE, data)
	check("frames.other_date", a.date_origin != b.date_origin, true)
	check("frames.other_system", a.has(b.key("companion")), false)
	check("frames.other_edition", a.has(c.key("companion")), false)
	var jobs := [Thread.new(), Thread.new(), Thread.new()]
	check("frames.concurrent_a", jobs[0].start(isolated.bind(a, b.key("companion"), false)), OK)
	check("frames.concurrent_b", jobs[1].start(isolated.bind(b, a.key("companion"), true)), OK)
	check("frames.concurrent_c", jobs[2].start(isolated.bind(c, a.key("companion"), true)), OK)
	for i in jobs.size():
		check("frames.concurrent_read.%d" % i, jobs[i].wait_to_finish(), 0)


func _initialize() -> void:
	orient()
	envelopes()
	broken()
	encounter()
	concurrent()
	print("DONE ", count)
	quit(1 if failed else 0)
