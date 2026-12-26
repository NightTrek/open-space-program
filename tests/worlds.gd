extends "res://tests/sky.gd"
## Compare the production flight observer with the same ephemerides used
## by the integrator, including the apparent size of Vela from its moon.
const System = preload("res://core/astrodynamics/system.gd")
const Reference = preload("res://core/astrodynamics/reference.gd")
const WORLD := ["vela", "skein", "orra", "star"]


func vessel(id: String, height: float, epoch: float, direction := Vector3.UP) -> Craft:
	var craft := Craft.new()
	var design := rocket()
	design.parts.resize(4)
	var env := System.environment(id)
	var radius: float = env.radius_m + height
	var tangent := Vector3.RIGHT.cross(direction).normalized()
	var settings := {"environment": env, "position_m": F.scale([direction.x, direction.y, direction.z], radius),
		"velocity_mps": F.scale([-tangent.x, -tangent.y, -tangent.z], sqrt(env.mu / radius)),
		"attitude_q": F.quaternion(Quaternion(Vector3.RIGHT, -PI / 2.0))}
	if not craft.configure(design, settings):
		push_error(craft.reason)
	craft.reference = Reference.new(epoch)
	return craft


func fresh(id: String, altitude: float, epoch: float, title: String, up := Vector3.UP) -> Craft:
	var craft := vessel(id, altitude, epoch, up)
	var copy := craft.snapshot()
	view.present(craft)
	var material: ShaderMaterial = view._world.atmosphere
	check(title + ".code", material.get_shader_parameter("world"), WORLD.find(id))
	check(title + ".surface", view.site.visible, id == "vela" and altitude < 29800.0)
	check(title + ".air", material.get_shader_parameter("air") > 0.0, id == "vela")
	check(title + ".observer", craft.snapshot() == copy, true)
	check(title + ".framed", framing(), true)
	return craft


func run() -> void:
	view = View.new()
	view.position = Vector2(0, 72)
	view.size = Vector2(1280,720)
	root.add_child(view)
	await process_frame
	fresh("vela", 11000.0, 0.0, "near_home")
	fresh("skein", 11000.0, 0.0, "near_moon")
	fresh("orra", 11000.0, 0.0, "near_desert")
	fresh("star", 6.0e8, 19300.0, "star")
	var epoch := 38425.75
	for id in ["skein", "orra"]:
		var hill := Vector3.DOWN if id == "skein" else Vector3(0, -0.84, 0.5426).normalized()
		fresh(id, 120000.0, epoch, id, hill)
		await capture(id)
	# Look away from Skein along its radius toward the parent planet.
	# Choose a time when the observer sees both day and night on Vela.
	var time := 0.163 * TAU / System.rate("skein")
	var parent: Array = System.state("vela", time, "skein").position_m
	var up := F.vector(parent).normalized()
	var craft := fresh("skein", 120000.0, time, "parent", up)
	var actual: Variant = view._world.atmosphere.get_shader_parameter("companion")
	check("parent.identified", view._world.atmosphere.get_shader_parameter("companion_world"), 0)
	if actual is Vector4:
		var separation := F.norm(F.add(parent, craft.state.position_m, -1.0))
		check("parent.disk", absf(actual.w - System.BODIES.vela.radius_m / separation) < 1e-6, true)
		check("parent.initial", Vector3(actual.x, actual.y, actual.z).distance_to(Vector3.UP) < 1e-5, true)
		var observer: Vector3 = view.active.transform * view.active.hull.get_center()
		var delta := Vector3(0.22, 1.0, 0.012).normalized()
		view.camera.transform = Transform3D(Basis.looking_at(delta, Vector3.FORWARD), observer - delta * 47.0)
		view._world.observe(view.camera, 80.0)
		view._scene.render_target_update_mode = SubViewport.UPDATE_ONCE
		await capture("parent")
		craft.advance(412.25)
		view.present(craft)
		var changed: Vector4 = view._world.atmosphere.get_shader_parameter("companion")
		var later: Array = System.state("vela", time + 412.25, "skein").position_m
		var expected: Vector3 = view._frame * F.vector(F.add(later, craft.state.position_m, -1.0)).normalized()
		check("parent.flight", Vector3(changed.x, changed.y, changed.z).distance_to(expected) < 1e-5, true)
		check("parent.visible_motion", actual != changed, true)
	view.queue_free()
	await process_frame
	print("DONE ",checks)
	quit(1 if failures else 0)
