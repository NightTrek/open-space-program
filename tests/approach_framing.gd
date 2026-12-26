extends "res://tests/drafting.gd"
## Exterior auto-fit must leave the closure strip clear at the top even
## for a tilted capture, with the original geometry and physical poses.
const Observer = preload("res://client/berthing/observer.gd")
const Pair = preload("res://core/berthing/pair.gd")


func _initialize() -> void:
	exercise.call_deferred()


func _fits(eye: Observer) -> bool:
	for model in eye.hulls:
		for i in 8:
			var corner: Vector3 = model.transform * model.bounds.get_endpoint(i)
			var p := eye.camera.unproject_position(corner)
			if not p.is_finite() or p.y < 70.0 or p.y > eye.size.y - 36.0 or p.x < 0.0 or p.x > eye.size.x:
				return false
	return true


func exercise() -> void:
	var pair: Pair = Pair.demo()
	var untouched := pair.snapshot()
	var eye := Observer.new()
	root.add_child(eye)
	for size in [Vector2(754, 440), Vector2(754, 448), Vector2(875, 526)]:
		eye.size = size
		await process_frame
		eye.sync(pair, pair.view())
		for i in 9:
			eye.angle = Vector2((i - 4.0) * 0.36, absf(i - 4.0) * 0.32)
			eye._look()
			check("view.%d.%d" % [size.y, i], _fits(eye), true)
	check("passive", pair.snapshot() == untouched, true)
	print("DONE ", count)
	quit(1 if failed else 0)
