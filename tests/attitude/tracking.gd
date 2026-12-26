extends "res://tests/rigid.gd"
## Range-sized slices. Capture references before advancing either primary.
const Controller = preload("res://core/attitude/controller.gd")
const Gravity = preload("res://core/astrodynamics/reference.gd")
const Wire = preload("res://core/storage/wire.gd")
const Y := [0.0, 1.0, 0.0]
const ORIGIN := 10782000.0
const DELAY := 0.0078125


func _initialize() -> void:
	changing_target()
	mixed_frames()
	disappearance()
	print("DONE ", count)
	quit(1 if failed else 0)


func scenario() -> Dictionary:
	var c := make([part(1, "wheel")], {"hz": 120})
	var other := make([part(1, "bus"), part(2, "tank", Vector3.UP), part(3, "test", Vector3.DOWN)],
		{"position_m": [25.0, 1800200.0, -12.0], "velocity_mps": [2.0, 0.0, 1.25], "hz": 96})
	c.reference = Gravity.new(ORIGIN)
	other.reference = Gravity.new(ORIGIN - DELAY)
	other.stage()
	other.command("throttle", 0.13)
	other.command("pitch", 0.075)
	other.advance(DELAY)
	var a := Controller.new()
	assert(a.engage(c, "target", {"target_id": 41}, other), a.reason)
	return {"c": c, "other": other, "pilot": a, "at": ORIGIN, "samples": []}


func playback(scene: Dictionary, finish: float, pilot_first: bool) -> bool:
	var c: Craft = scene.c
	var other: Craft = scene.other
	var a: Controller = scene.pilot
	while scene.at < finish:
		var stop := minf(finish, ORIGIN + a.next_sample_s(c))
		if stop <= scene.at or not a.active():
			print("Missed clock boundary at ", scene.at, " tick ", c.state.tick, " phase ", c.state.partial_tick)
			return false
		var sample := Callable()
		if a.due(c):
			sample = Controller.tracker(c, other)
			if not sample.is_valid():
				return false
			scene.samples.append([c.state.tick, other.state.tick])
		var dt: float = stop - scene.at
		if not pilot_first and not other.advance(dt):
			return false
		if not a.advance(c, dt, Callable(), sample):
			return false
		if pilot_first and not other.advance(dt):
			return false
		if not c.finish_interval(stop - ORIGIN) or not other.finish_interval(stop - (ORIGIN - DELAY)):
			return false
		if not a.advance(c, 0.0):
			return false
		scene.at = stop
	return a.active()


func roundtrip(scene: Dictionary) -> bool:
	var payload := {"primary": scene.c.snapshot(), "target": scene.other.snapshot(), "run": scene.pilot.snapshot()}
	var reloaded: Dictionary = Wire.decode(JSON.parse_string(JSON.stringify(Wire.encode(payload))))
	if reloaded != payload:
		return false
	scene.c = Craft.new(Reference)
	scene.other = Craft.new(Reference)
	scene.pilot = Controller.new()
	scene.c.reference = Gravity.new(ORIGIN)
	scene.other.reference = Gravity.new(ORIGIN - DELAY)
	return scene.c.restore(reloaded.primary) and scene.other.restore(reloaded.target) \
		and scene.pilot.restore(reloaded.run, scene.c)


func changing_target() -> void:
	var world := scenario()
	var c: Craft = world.c
	var a: Controller = world.pilot
	var other: Craft = world.other
	var before := other.snapshot()
	var own := c.snapshot()
	var held := Controller.tracker(c, other)
	var value: Dictionary = held.call(0)
	check("track.skew", value.position_m[0], 25.0 + 2.0 * DELAY, 1e-10)
	check("track.tick", held.call(1), {})
	check("track.target", a.target_id, 41)
	check("track.due", a.due(c), true)
	check("track.first", a.next_sample_s(c), 0.05, 2e-8)
	check("track.intent", a.view(c, other).pointing_deg > 5.0, true)
	check("track.inspect", other.snapshot() == before and c.snapshot() == own, true)
	check("track.clock.full", playback(world, ORIGIN + 8.0, false), true)
	check("track.clock.count", world.samples.size(), 160)
	check("track.clock.rate", c.state.tick, 960)
	check("track.clock.other", other.state.tick, 768)
	check("track.detached", held.call(0), value)
	check("track.moving", other.state.burned_kg > 0.0 and absf(other.state.angular_rps[0]) > 0.0, true)
	check("track.final", a.view(c, other).pointing_deg, 0.0, 0.1)
	var split := scenario()
	check("track.slice.fraction", playback(split, ORIGIN + 0.0009765625, true), true)
	check("track.slice.consumed", split.pilot.due(split.c), false)
	check("track.slice.progress", playback(split, ORIGIN + 0.015625, false), true)
	check("track.slice.capture", roundtrip(split), true)
	check("track.slice.airborne", playback(split, ORIGIN + 5.328125, true), true)
	check("track.slice.save", roundtrip(split), true)
	check("track.slice.continue", playback(split, ORIGIN + 8.0, true), true)
	check("track.slice.samples", split.samples == world.samples, true)
	check("track.slice.target", split.other.snapshot() == other.snapshot(), true)
	check("track.slice.primary", split.c.snapshot() == c.snapshot(), true)
	check("track.slice.controller", split.pilot.snapshot() == a.snapshot(), true)
	check("track.slice.endpoint", a.view(c, other) == split.pilot.view(split.c, split.other), true)


func mixed_frames() -> void:
	var c := make([part(1, "wheel")], {"environment": Gravity.System.environment("vela")})
	var other := make([part(1, "rack")], {"environment": Gravity.System.environment("skein"),
		"position_m": [0.0, 4e5, 0.0], "velocity_mps": [55.0, 0.0, 0.0]})
	var a := Controller.new()
	var selected := {"target_id": 5}
	check("track.frame.requires", a.engage(c, "target", selected, other), false)
	c.reference = Gravity.new(40.0)
	other.reference = Gravity.new(40.0)
	check("track.frame.select", a.engage(c, "target", selected, other), true)
	var in_frame := Gravity.System.convert(other.state.position_m, other.state.velocity_mps, "skein", "vela", 40.0)
	var offset := Frame.add(in_frame.position_m, c.state.position_m, -1.0)
	var aim := Frame.rotate(a.view(c, other).goal_q, Y)
	check("track.frame.aim", Frame.dot(aim, offset) / Frame.norm(offset), 1.0, 1e-12)
	var sample := Controller.tracker(c, other)
	check("track.frame.velocity", sample.call(0).velocity_mps, in_frame.velocity_mps)
	check("track.frame.self", a.engage(c, "target", selected, c), false)
	check("track.frame.keep", a.target_id, 5)
	other.advance(0.1)
	check("track.frame.async", Controller.tracker(c, other).is_valid(), false)
	check("track.frame.late", a.view(c, other).status, "Heading unavailable")
	check("track.frame.restore", a.advance(c, 0.05, Callable(), sample), true)
	check("track.frame.stable", a.active(), true)


func disappearance() -> void:
	var world := scenario()
	var c: Craft = world.c
	var a: Controller = world.pilot
	var sample := Controller.tracker(c, world.other)
	check("track.missing.before", a.advance(c, 0.05, Callable(), sample), true)
	check("track.missing.active", a.active(), true)
	check("track.missing.after", a.advance(c, 0.15, Callable(), sample), true)
	check("track.missing.released", a.active(), false)
	check("track.missing.epoch", c.state.elapsed_s, 0.2, 1e-9)
	check("track.missing.id", a.target_id, 0)
	check("track.missing.reason", a.reason.is_empty(), false)
	check("track.missing.status", a.status, "Released")
	check("track.missing.release_age", a.released_s, 0.05)
	check("track.missing.warp", a.next_sample_s(c) == INF, true)
	check("track.missing.pitch", c.state.controls.pitch, 0.0)
	check("track.missing.yaw", c.state.controls.yaw, 0.0)
	check("track.missing.roll", c.state.controls.roll, 0.0)
	a.cancel(c)
	check("track.missing.clear", a.released_s, -1.0)
