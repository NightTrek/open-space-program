extends "res://tests/astrodynamics/orbital_atlas.gd"
## Compare an independently rotated landmark across map origins, then
## view the same world from a flight launched at the inspected instant.
const Reference = preload("res://core/astrodynamics/reference.gd")
const System = Reference.System
const START_S := 10782000.0
const DELAY_S := 723.25
const RATES := {"vela": [0.00029, 0.0, 0.0], "skein": [-0.00023, 0.0, 0.0],
	"orra": [0.000061, -0.00009, 0.000007]}
const ACTIVE := [-0.000039, 0.000017, -0.000023]
const LANDMARK := Vector3(-2, 3, 1)


func _run() -> void:
	atlas = Atlas.new()
	atlas.position = Vector2(0, 76)
	root.add_child(atlas)
	var original := {}
	for id in atlas.destinations.ids():
		original[id] = System.environment(id).rotation_rps
	check("orientation.catalogue", atlas._rotation == original, true)
	# Only this detached view receives the trial rates. Vela's live
	# environment deliberately disagrees with its fallback here.
	atlas._rotation = RATES.duplicate(true)
	var actor := _craft("vela", ACTIVE, START_S)
	check("orientation.pending", actor.advance_to_tick(0, 0.875), true)
	var before := actor.snapshot()
	atlas.present(actor, [], START_S + actor.state.elapsed_s, null, false)
	await process_frame
	check("orientation.flight_copy", is_same(atlas.rotation_rps("vela"), actor.state.environment.rotation_rps), false)
	check("orientation.body_copy", is_same(atlas.rotation_rps("skein"), atlas._rotation.skein), false)
	_globes("local", START_S)
	atlas.inspect(DELAY_S, true)
	await click("System")
	_globes("system", START_S + DELAY_S)
	for id in ["skein", "orra"]:
		atlas.choose_target(id)
		await click("Focus")
		check("orientation.%s.frame" % id, atlas.focus_id, id)
		_globes(id, START_S + DELAY_S)
		await capture("orientation_" + id)
		await _compare(id, actor)
	check("orientation.untouched", actor.snapshot() == before, true)
	for id in original:
		check("orientation.%s.source" % id, System.environment(id).rotation_rps, original[id])
	atlas.queue_free()
	await process_frame
	print("DONE ", count)
	quit(1 if failed else 0)


func _radial(rate: Array, epoch_s: float) -> Vector3:
	# Compute angle in binary64 before the independent Vector3 rotation.
	var angle := fmod(F.norm(rate) * epoch_s, TAU)
	return LANDMARK.normalized().rotated(F.vector(rate).normalized(), angle)


func _craft(id: String, rate: Array, epoch_s: float) -> Craft:
	var env := System.environment(id)
	env.rotation_rps = rate.duplicate()
	var r: float = env.radius_m + 150000.0
	var up := _radial(rate, epoch_s)
	var tangent := Vector3.LEFT.cross(up).normalized()
	var pose := {"environment": env, "position_m": F.scale(F.array(up), r),
		"velocity_mps": F.scale(F.array(tangent), sqrt(env.mu / r))}
	var plans := Library.new()
	plans.example("dart")
	var actor := Craft.new()
	check("orientation.%s.craft" % id, actor.configure(plans.bench.resolved(), pose), true)
	actor.stage()
	actor.reference = Reference.new(epoch_s)
	return actor


func _body(id: String) -> Dictionary:
	return atlas.plot.bodies.filter(func(b): return b.id == id).front()


func _globes(view: String, epoch_s: float) -> void:
	for id in RATES:
		var globe := _body(id)
		var rate: Array = ACTIVE if id == "vela" else RATES[id]
		var fixed: Vector3 = globe.fixed * _radial(rate, epoch_s)
		var key := "orientation.%s.%s." % [view, id]
		check(key + "time", globe.epoch_s, epoch_s, 1e-8)
		check(key + "landmark", fixed.distance_to(LANDMARK.normalized()), 0.0, 2e-6)
	check("orientation.%s.no_spin" % view, _body("star").fixed, Basis.IDENTITY)


func _compare(id: String, actor: Craft) -> void:
	var world := _body(id)
	var key := "orientation.%s." % id
	var mesh: MeshInstance3D = atlas.plot._globes._spheres[id]
	check(key + "visible", mesh.visible, true)
	check(key + "material", mesh.material_override.get_shader_parameter("to_fixed"), world.fixed)
	var visitor := _craft(id, RATES[id], START_S + DELAY_S)
	var chart := Chart.new()
	root.add_child(chart)
	chart.present(visitor, [actor])
	check(key + "local", chart.primary_name, id.capitalize())
	check(key + "only", chart.traces.size(), 1)
	check(key + "instant", chart.coast.world_s, world.epoch_s, 1e-8)
	check(key + "ground", chart.cycle_camera(), "Ground track")
	var ground: Dictionary = chart.traces[0].points.front()
	var site := LANDMARK.normalized()
	check(key + "lat", ground.lat_rad, asin(-site.x), 2e-6)
	check(key + "lon", ground.lon_rad, atan2(-site.z, site.y), 2e-6)
	var chart_light: Vector3 = chart._map.get_shader_parameter("sun")
	check(key + "light", chart_light.distance_to(world.fixed * F.vector(world.sun)), 0.0, 2e-6)
	chart.queue_free()
	await process_frame
