extends "res://tests/studios.gd"
## The same single-surface parts appear in previews, both assembly bays and
## the actual flight viewport. No constructor is allowed to edit a vehicle.
const Craft := preload("res://core/rigid/craft.gd")
const Plan := preload("res://core/drafting/plan.gd")
const FlightView := preload("res://client/sky/view.gd")
const MOUTHS := {"Bellvine": 0.68, "Cinderleaf": 0.82, "Highwind": 0.95, "Sundew": 0.985, "Juniper": 0.779}
const MOTORS := ["bellvine_160", "cinderleaf_160", "highwind_160"]
const CRYOGENIC := ["sundew_160", "juniper_160"]
const STORES := ["ethanol_125", "propane_125", "oxygen_125", "nitrous_125"]


func _mouth(mesh: Mesh) -> float:
	var edge := 0.0
	for v in mesh.surface_get_arrays(0)[Mesh.ARRAY_VERTEX]:
		if absf(v.y - mesh.get_aabb().position.y) < 1e-5:
			edge = maxf(edge, Vector2(v.x, v.z).length())
	return edge


# A tube can look intact from a distance even when the inside of a bend
# has folded through itself. Godot draws clockwise fronts. Each triangle
# must have area and face the same way as its shading normals.
func _outward(mesh: Mesh) -> bool:
	var arrays := mesh.surface_get_arrays(0)
	var points: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	var normals: PackedVector3Array = arrays[Mesh.ARRAY_NORMAL]
	var indices: PackedInt32Array = arrays[Mesh.ARRAY_INDEX]
	if indices.is_empty():
		return false
	for i in range(0, indices.size(), 3):
		var a := indices[i]
		var b := indices[i + 1]
		var c := indices[i + 2]
		var face := (points[c] - points[a]).cross(points[b] - points[a])
		if face.dot(normals[a] + normals[b] + normals[c]) <= 0.0:
			return false
	return true


# Read the fitted bore itself, including its taper between the sampled
# rings. External fittings must terminate outside this inner surface.
func _clear_liner(mesh: Mesh) -> bool:
	var a := mesh.surface_get_arrays(0)
	var points: PackedVector3Array = a[Mesh.ARRAY_VERTEX]
	var colors: PackedColorArray = a[Mesh.ARRAY_COLOR]
	var bore := {}
	var liner := Assets.Paired.BORE.a8
	for i in points.size():
		if colors[i].a8 == liner:
			var p := points[i]
			bore[p.y] = Vector2(p.x, p.z).length()
	var levels := bore.keys()
	if levels.size() < 2:
		return false
	levels.sort()
	for i in points.size():
		var p := points[i]
		if colors[i].a8 == liner or p.y <= levels.front() or p.y >= levels.back():
			continue
		var j := levels.bsearch(p.y)
		var lo: float = levels[j - 1]
		var hi: float = levels[j]
		var radius: float = remap(p.y, lo, hi, bore[lo], bore[hi])
		if Vector2(p.x, p.z).length() < radius - 1e-5:
			return false
	return true


func _tinted(colors: PackedColorArray, tint: Color) -> bool:
	for c in colors:
		if absf(c.r - tint.r) < 0.005 and absf(c.g - tint.g) < 0.005 and absf(c.b - tint.b) < 0.005:
			return true
	return false


func _profiles() -> void:
	var kits := Assets.new()
	var engines := {}
	var tanks := {}
	for p in Catalog.all().values():
		var engine: bool = p.engine.has("feeds")
		if not engine and not Catalog.PROPELLANTS.get(p.propellant, {}).has("role"):
			continue
		var tag: String = "paired." + p.id + "."
		var mesh := kits.mesh_for(p)
		var a := kits.make(p)
		var b := kits.make(p)
		check(tag + "one_surface", mesh.get_surface_count(), 1)
		check(tag + "shared", a.mesh == b.mesh and b.mesh == mesh and a.material_override == b.material_override, true)
		check(tag + "batched", a.get_child_count(), 0)
		check(tag + "bounds", mesh.get_aabb().size.is_equal_approx(p.size_m) and mesh.get_aabb().get_center().is_zero_approx(), true)
		check(tag + "pick", kits.collider(a.mesh) != null and kits.collider(b.mesh) == kits.collider(a.mesh), true)
		check(tag + "indexed", mesh.surface_get_array_index_len(0) > mesh.surface_get_array_len(0), true)
		var data := mesh.surface_get_arrays(0)
		var normals: PackedVector3Array = data[Mesh.ARRAY_NORMAL]
		var ok := true
		for n in normals:
			if not n.is_finite() or not n.is_normalized():
				ok = false
				break
		check(tag + "normals", ok, true)
		var colors: PackedColorArray = data[Mesh.ARRAY_COLOR]
		if engine:
			engines[p.family] = true
			var radius: float = MOUTHS[p.family] * p.radius_m
			check(tag + "opening", absf(_mouth(mesh) - radius) < 1e-5, true)
			check(tag + "matching_plume", absf(Assets.nozzle_radius(p) - radius) < 1e-5, true)
			for species in p.engine.feeds:
				check(tag + species, _tinted(colors, Catalog.species_color(species)), true)
		else:
			tanks[p.propellant] = true
			check(tag + "outward", _outward(mesh), true)
			var legend := {"ethanol": "ETH", "propane": "PRO", "oxygen": "LOX", "nitrous": "N2O",
				"hydrogen": "LH2", "methane": "CH4"}
			check(tag + "mark", Assets.feed_mark(p.propellant), legend[p.propellant])
			check(tag + "paint", _tinted(colors, Catalog.species_color(p.propellant)), true)
			var band := false
			var points: PackedVector3Array = data[Mesh.ARRAY_VERTEX]
			for i in points.size():
				if absf(points[i].y) < 0.15 * p.radius_m and colors[i].to_rgba32() == p.accent.to_rgba32():
					band = true
					break
			check(tag + "belt", band, true)
		a.free()
		b.free()
	for p in Catalog.all().values():
		if p.shape == "sphere":
			# The pressure shell has a single tangent plane at a shared
			# latitude. Do not shade it as a series of flat conical bands.
			var sphere := kits.mesh_for(p).surface_get_arrays(0)
			var seen := {}
			var smooth := true
			for i in sphere[Mesh.ARRAY_VERTEX].size():
				var pos: Vector3 = sphere[Mesh.ARRAY_VERTEX][i]
				if not (0.15 < pos.y / p.length_m and pos.y / p.length_m < 0.35):
					continue
				var normal: Vector3 = sphere[Mesh.ARRAY_NORMAL][i]
				if seen.has(pos) and not normal.is_equal_approx(seen[pos]):
					smooth = false
				seen[pos] = normal
			check("steering.smooth_store." + p.id, smooth and not seen.is_empty(), true)
		if p.shape != "thruster":
			continue
		var mesh := kits.mesh_for(p)
		var radius: float = Assets.nozzle_radius(p)
		check("steering.outlet." + p.id, absf(_mouth(mesh) - radius) < 1e-5, true)
		check("steering.indexed." + p.id, mesh.surface_get_array_index_len(0) > mesh.surface_get_array_len(0), true)
		check("steering.extents." + p.id, mesh.get_aabb().size.is_equal_approx(p.size_m), true)
		check("steering.thrust." + p.id, p.engine.point_m.is_equal_approx(Vector3.DOWN * p.length_m * 0.5), true)
	# A raised fitting must not stretch the round exit into an ellipse
	# when the shared recipe is baked to the catalogue dimensions.
	var distorted := []
	var obstructed := []
	var folded := []
	var shells := []
	var effects := FlightView.Effects.new()
	for p in Catalog.all().values():
		if p.shape not in ["engine", "thruster", "booster"]:
			continue
		var mesh := kits.mesh_for(p)
		if not _clear_liner(mesh):
			obstructed.append(p.id)
		if not _outward(mesh):
			folded.append(p.id)
		var plume := effects.exhaust(p.propellant)
		var tone: Variant = plume.material_override.get_shader_parameter("fuel_tint")
		if not tone is Color or tone.a <= 0.0:
			shells.append(p.id)
		plume.free()
		var radii := Vector2.ZERO
		for point in mesh.surface_get_arrays(0)[Mesh.ARRAY_VERTEX]:
			if absf(point.y - mesh.get_aabb().position.y) < 1e-5:
				radii = radii.max(Vector2(point.x, point.z).abs())
		if radii.distance_to(Vector2.ONE * Assets.nozzle_radius(p)) >= 1e-5:
			distorted.append(p.id)
	check("paired.round_exits", distorted, [])
	check("paired.clear_liners", obstructed, [])
	check("paired.outward", folded, [])
	check("paired.smooth_plumes", shells, [])
	check("paired.cycles", engines.keys(), MOUTHS.keys())
	check("paired.fluids", tanks.keys(), ["ethanol", "propane", "oxygen", "nitrous", "hydrogen", "methane"])
	check("paired.legacy", Assets.nozzle_radius(Catalog.get_part("kite")), Catalog.get_part("kite").radius_m * 0.94)


func _rack(codes: Array, bay: String, gap: float) -> Dictionary:
	var parts := []
	for i in codes.size():
		var p := Catalog.get_part(codes[i])
		var pos := Vector3((i - 0.5 * (codes.size() - 1)) * gap, p.length_m * 0.5, 0.0)
		parts.append(piece(i + 1, p.id, 0 if i == 0 else 1, pos))
	return {"bay": bay, "name": "Assembly survey", "parts": parts}


func _image(id: String) -> void:
	if DisplayServer.get_name() == "headless":
		return
	await RenderingServer.frame_post_draw
	var frame := root.get_texture().get_image().get_region(Rect2i(view.get_global_rect()))
	DirAccess.make_dir_recursive_absolute("res://reports")
	check("paired.render." + id, frame.save_png("res://reports/paired_" + id + ".png"), OK)
	var light := 0
	var dark := 0
	for y in range(frame.get_height() / 4, frame.get_height() * 3 / 4, 3):
		for x in range(frame.get_width() / 4, frame.get_width() * 3 / 4, 3):
			var lum := frame.get_pixel(x, y).get_luminance()
			light += int(lum > 0.58)
			dark += int(lum < 0.34)
	check("paired.contrast." + id, light > 16 and dark > 16, true)


func _halls() -> void:
	view = Studio.new()
	view.position = Vector2(32, 48)
	view.size = Vector2(1216, 704)
	root.add_child(view)
	var rack := _rack(MOTORS, "vertical", 1.89)
	var copy := rack.duplicate(true)
	view.present(rack, 0, [], {"axes": false})
	view.orbit(35.0, -20.0)
	view.zoom(1.11)
	await process_frame
	check("paired.hall", visible_parts(), true)
	check("paired.studio.aa", view.camera.get_viewport().msaa_3d != Viewport.MSAA_DISABLED, true)
	check("paired.pure", rack == copy, true)
	var cache: Mesh = view.rig.actors[2].mesh
	for id in view.rig.actors:
		check("paired.hit." + str(id), view.hit_test(view.project(id)).get("id"), id)
	await _image("motors")
	view.present(_rack(STORES, "vertical", 1.46), 0, [], {"axes": false})
	view.frame_all()
	view.orbit(31.0, -4.0)
	view.zoom(1.16)
	await process_frame
	check("paired.storefront", visible_parts(), true)
	await _image("stripes")
	view.present(_rack(["hydrogen_160", "sundew_160", "juniper_160", "methane_160"], "vertical", 1.83), 0, [], {"axes": false})
	view.frame_all()
	view.orbit(32.0, -4.0)
	view.zoom(1.11)
	await process_frame
	check("paired.cryogenic", visible_parts(), true)
	await _image("cryogenic")
	view.present(_rack(MOTORS, "horizontal", 1.89), 0, [], {"axes": false})
	view.orbit(288.0, 7.0)
	await process_frame
	check("paired.horizontal", view.rig.basis_hall.y.is_equal_approx(Vector3.FORWARD), true)
	check("paired.reused", view.rig.actors[2].mesh == cache, true)
	# Fractional canvas stretch must sharpen the hardware without moving
	# mount targets or changing which physical part is picked.
	var before: Vector2 = view.project(2)
	view.scale = Vector2(1.5, 1.5)
	view.resized.emit()
	check("paired.studio.density", view.camera.get_viewport().size, Vector2i(view.size * 1.5))
	check("paired.studio.anchor", before.is_equal_approx(view.project(2)), true)
	check("paired.studio.hit", view.hit_test(before).get("id"), 2)
	view.scale = Vector2.ONE
	view.resized.emit()
	# Window stretch is applied after the control's own transform. Vary
	# the logical canvas so the check also works on small test displays.
	var canvas := root.content_scale_size
	root.content_scale_size = Vector2i(1024, 640)
	await process_frame
	check("paired.window.density", view.camera.get_viewport().size, Vector2i(view.size * 1.25))
	check("paired.window.hit", view.hit_test(before).get("id"), 2)
	root.content_scale_size = canvas
	await process_frame
	check("paired.window.reset", view.camera.get_viewport().size, Vector2i(view.size))
	check("paired.runway_frame", visible_parts(), true)
	await _image("nozzles")
	view.queue_free()
	await process_frame


func _flight() -> void:
	view = FlightView.new()
	view.size = Vector2(1280, 720)
	view.position = Vector2(0, 40)
	root.add_child(view)
	for key in MOTORS + CRYOGENIC:
		var plan := Plan.new()
		var engine := Catalog.get_part(key)
		var inputs: Array = engine.engine.feeds.keys()
		for code in ["pod", inputs[0] + "_160", inputs[1] + "_160", key]:
			if not plan.place(code, plan.selected):
				check("paired.assembly." + key, plan.reason, "")
				return
		var craft := Craft.new()
		var radius := 1780000.0
		var attitude := Craft.F.quaternion(Quaternion(Vector3.RIGHT, -PI * 0.5))
		var state := {"position_m": [0.0, radius, 0.0], "velocity_mps": [0.0, 0.0, -sqrt(2.4e13 / radius)],
			"attitude_q": attitude}
		check("paired.space." + key, craft.configure(plan.resolved(), state), true)
		craft.stage()
		craft.command("throttle", 0.48)
		craft.advance(1.0)
		var original := craft.snapshot()
		view.present(craft)
		await process_frame
		var jet: MeshInstance3D = view.active.jets[4]
		var mesh: Mesh = view.active.parts[4].mesh
		check("paired.live." + key, jet.visible, true)
		check("paired.width." + key, absf(jet.transform.basis.x.length() - 1.05 * _mouth(mesh)) < 1e-5, true)
		check("paired.exit." + key, jet.position.is_equal_approx(craft.transform_of(4) * engine.engine.point_m), true)
		check("paired.flight_pure." + key, original == craft.snapshot(), true)
		if key in CRYOGENIC:
			var gas: Variant = jet.material_override.get_shader_parameter("fuel_tint")
			check("paired.gas." + key, gas is Color, true)
			check("paired.expansion." + key, jet.material_override.get_shader_parameter("vacuum"), 1.0)
			check("paired.power." + key, jet.material_override.get_shader_parameter("heat") > 0.0, true)
		if key == "highwind_160":
			await _image("powered")
		if key == "juniper_160":
			check("paired.flight.aa", view.camera.get_viewport().msaa_3d != Viewport.MSAA_DISABLED, true)
			await _image("juniper")
		if key == "sundew_160":
			await _image("sundew")
			var before: Vector2 = view.project(4)
			view.scale = Vector2(1.5, 1.5)
			view.resized.emit()
			check("paired.flight.density", view.camera.get_viewport().size, Vector2i((view.size + FlightView.PAD) * 1.5))
			check("paired.flight.anchor", before.is_equal_approx(view.project(4)), true)
			view.cycle_camera()
			view.cycle_camera()
			var scale_at_density: Vector3 = view.visor.bezel.scale
			view.scale = Vector2.ONE
			view.resized.emit()
			check("paired.flight.bezel", scale_at_density.is_equal_approx(view.visor.bezel.scale), true)
			view.cycle_camera()
		craft.command("cut")
		view.present(craft)
		check("paired.cut." + key, not jet.visible, true)


func run() -> void:
	# The dummy display starts at 64x64. Exercise the same desktop canvas
	# and the same two stretch transforms in both runners.
	root.size = root.content_scale_size
	_profiles()
	if not failures:
		await _halls()
		await _flight()
	print("DONE ", checks)
	quit(1 if failures else 0)
