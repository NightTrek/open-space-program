extends "res://tests/sky.gd"
## Closed-form support heights for a capsule and a parked runway article.


func run() -> void:
	var craft := Craft.new()
	check("surface.api", craft.has_method("clearance"), true)
	if not craft.has_method("clearance"):
		quit(1)
		return
	check("surface.empty", is_nan(craft.clearance(Vector3.UP)), true)
	var design := rocket()
	design.parts.resize(1)
	check("surface.capsule", craft.configure(design), true)
	var original := craft.snapshot()
	var capsule := Catalog.get_part("pod")
	check("surface.radius", absf(craft.clearance(Vector3.UP) + capsule.length_m * 0.5) < 1e-6, true)
	check("surface.rotated", absf(craft.clearance(Vector3.DOWN) + capsule.length_m * 0.5) < 1e-6, true)
	check("surface.normalized", craft.clearance(4.0 * Vector3.UP), craft.clearance(Vector3.UP))
	check("surface.undefined", is_nan(craft.clearance(Vector3.ZERO)), true)
	check("surface.invalid", is_nan(craft.clearance(Vector3.INF)), true)
	check("surface.no_mutation", craft.snapshot() == original, true)
	check("surface.stack", craft.configure(rocket()), true)
	check("surface.deck", absf(craft.state.altitude_m + craft.clearance(Vector3.UP)) < 1e-6, true)
	check("surface.plane", craft.configure(plane()), true)
	var local := F.vector(F.rotate(F.conjugate(craft.state.attitude_q), [0.0, 1.0, 0.0]))
	var wheels: float = craft.clearance(local)
	check("surface.runway", absf(craft.state.altitude_m + wheels) < 1e-6, true)
	check("surface.gear", craft.command("gear", 0.0), true)
	check("surface.gap", craft.clearance(local) > wheels, true)
	print("DONE ", checks)
	quit(1 if failures else 0)
