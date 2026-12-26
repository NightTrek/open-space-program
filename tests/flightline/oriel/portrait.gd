extends SceneTree
## Exercise a real on-demand pilot view over an independent active camera.
const VIEW := "res://client/flightline/oriel/portrait.gd"
const SIZE := Vector2(400, 500)
const CORNER := Vector2(33, 72)
var count := 0
var failed := false
var view
var clicks := 0


func check(id: String, actual: Variant, expected: Variant) -> void:
	var ok: bool = actual == expected
	failed = failed or not ok
	count += 1
	print("CASE ", JSON.stringify({"id":"ORIEL." + id, "ok":ok, "actual":actual, "expected":expected}))


func _initialize() -> void:
	run.call_deferred()


func run() -> void:
	check("available", ResourceLoader.exists(VIEW) and load(VIEW).can_instantiate(), true)
	if not failed:
		var camera := Camera3D.new()
		root.add_child(camera)
		camera.current = true
		var behind := Button.new()
		behind.size = SIZE
		behind.position = CORNER
		behind.pressed.connect(func(): clicks += 1)
		root.add_child(behind)
		_mount(PI / 2.0)
		await process_frame
		check("size", view.size, SIZE)
		check("premount", _direction().is_equal_approx(Vector3.RIGHT), true)
		check("isolated", view.scene.own_world_3d and view.scene.gui_disable_input, true)
		check("separate", view.indicator.get_world_3d() != view.housing.get_world_3d(), true)
		check("camera", root.get_camera_3d() == camera, true)
		_click_through()
		await _exercise(camera)
		await _reload()
		behind.queue_free()
		camera.queue_free()
		await process_frame
	print("DONE ", count)
	quit(1 if failed else 0)


func _mount(bearing: Variant, show := true) -> void:
	view = load(VIEW).new()
	view.position = CORNER
	view.size = SIZE
	view.visible = show
	view.sight(bearing)
	root.add_child(view)


func _click_through() -> void:
	for down in [true, false]:
		var event := InputEventMouseButton.new()
		event.button_index = MOUSE_BUTTON_LEFT
		event.pressed = down
		event.position = CORNER + SIZE / 2.0
		root.push_input(event, true)
	check("passthrough", clicks, 1)


func _direction() -> Vector3:
	return view.indicator.basis.y


func _exercise(camera: Camera3D) -> void:
	var body: Mesh = view.housing.mesh
	view.sight(null)
	check("park", not view.indicator.visible, true)
	var parked := await _frame("parked")
	if parked != null:
		check("objectives", _objectives(parked), true)
	view.sight(0.0)
	check("north", view.indicator.visible and _direction().is_equal_approx(Vector3.UP), true)
	var north := await _frame("north")
	var updates: int = view.updates
	view.sight(TAU)
	check("repeat", view.updates, updates)
	if north != null:
		check("lit", _lamp(north, parked), true)
		await _cached(north, camera)
	view.hide()
	updates = view.updates
	view.sight(-PI / 2.0)
	view.size = Vector2(320, 400)
	await process_frame
	check("hidden", view.scene.render_target_update_mode, SubViewport.UPDATE_DISABLED)
	check("deferred", view.updates, updates)
	view.show()
	await process_frame
	check("west", view.indicator.visible and _direction().is_equal_approx(Vector3.LEFT), true)
	check("resized", view.scene.size.x * 5 == view.scene.size.y * 4, true)
	view.size = Vector2(0, 0)
	view.sight(PI)
	check("empty", view.scene.render_target_update_mode, SubViewport.UPDATE_DISABLED)
	view.size = SIZE
	check("south", _direction().is_equal_approx(Vector3.DOWN), true)
	view.sight(PI * 0.75)
	var southeast := await _frame("southeast")
	check("retained", is_same(body, view.housing.mesh), true)
	if southeast != null:
		check("turn", _lamp(southeast, parked) and not _lamp(north, parked), true)
	for bad in [NAN, INF, -INF, null]:
		view.sight(bad)
	check("missing", not view.indicator.visible, true)
	if parked != null:
		check("retract", (await _frame()).get_data() == parked.get_data(), true)


func _cached(north: Image, camera: Camera3D) -> void:
	# Change both geometries and move the external camera. If either
	# viewport redraws every frame, the hardware or the lamp will vanish.
	var original: PackedByteArray = view.scene.get_texture().get_image().get_data()
	view.housing.hide()
	view.indicator.hide()
	camera.position = Vector3(280, 720, -50)
	camera.rotate_y(0.6)
	var still := await _frame()
	check("cached", still.get_data() == north.get_data(), true)
	view.indicator.show()
	view.sight(0.35)
	var changed := await _frame()
	check("pointer_only", changed.get_data() != north.get_data() and
		view.scene.get_texture().get_image().get_data() == original, true)
	view.housing.show()


func _reload() -> void:
	var last := await _frame()
	var housing: WeakRef = weakref(view.housing)
	var dial: WeakRef = weakref(view.indicator.get_viewport())
	view.queue_free()
	await process_frame
	await process_frame
	check("teardown", housing.get_ref() == null and dial.get_ref() == null, true)
	if last != null:
		check("gone", (await _frame()).get_data() != last.get_data(), true)
	_mount(null, false)
	await process_frame
	check("hidden_mount", view.scene.render_target_update_mode, SubViewport.UPDATE_DISABLED)
	view.show()
	var returned := await _frame()
	check("fresh", not view.indicator.visible, true)
	if returned != null:
		check("reloaded", returned.get_data() == last.get_data(), true)
	view.queue_free()
	await process_frame


func _lamp(frame: Image, parked: Image) -> bool:
	var camera: Camera3D = view.indicator.get_viewport().get_camera_3d()
	var pos := camera.unproject_position(view.indicator.to_global(Vector3(0, 57, 34.5)))
	var centre := Vector2i(pos * Vector2(frame.get_size()) / SIZE)
	for y in range(centre.y - 2, centre.y + 3):
		for x in range(centre.x - 2, centre.x + 3):
			var c := frame.get_pixel(x, y)
			if c.r > 0.75 and c.r > c.b * 1.6 and c != parked.get_pixel(x, y):
				return true
	return false


func _objectives(frame: Image) -> bool:
	# Detect both coatings on the static assembly, even with no bearing.
	var blue := false
	var amber := false
	var camera: Camera3D = view.scene.get_camera_3d()
	var scale := Vector2(frame.get_size()) / SIZE
	for i in 16:
		var ray := Vector3.RIGHT.rotated(Vector3.BACK, TAU * i / 16)
		var scope: Vector3 = view.Optics.AXLE + Vector3.BACK * 31 + ray * 32
		var rangefinder := Vector3(61, 21, 88) + ray * 12
		var a := frame.get_pixelv(Vector2i(camera.unproject_position(view.Model.HEAD * scope) * scale))
		var b := frame.get_pixelv(Vector2i(camera.unproject_position(view.Model.HEAD * rangefinder) * scale))
		blue = blue or (a.b > 0.6 and a.b > a.r * 2)
		amber = amber or (b.r > 0.6 and b.r > b.b * 2)
	return blue and amber


func _frame(tag := "") -> Image:
	if DisplayServer.get_name() == "headless":
		return null
	await process_frame
	await RenderingServer.frame_post_draw
	var region := Rect2i(root.get_final_transform() * Rect2(CORNER, SIZE))
	var image := root.get_texture().get_image().get_region(region)
	if tag != "":
		DirAccess.make_dir_recursive_absolute("res://reports")
		check("png." + tag, image.save_png("res://reports/oriel_" + tag + ".png"), OK)
	return image
