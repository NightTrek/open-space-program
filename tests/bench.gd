extends SceneTree

const Berth = preload("res://bench/berth.gd")


func _initialize() -> void:
	var scene = Berth.new()
	root.add_child(scene)
	var data := [10.0, 3.0, 9.0, 1.0, 4.0]
	var passed: bool = (
		Berth.percentile(data, 0.95) == 10.0
		and Berth.percentile(data, 0.5) == 4.0
		and data[0] == 10.0
		and Berth.camera_at(0.0) == Berth.camera_at(1.0)
		and Berth.camera_at(0.5) != Berth.camera_at(0.0)
		and scene.station.get_child_count() == 750
		and scene.tug.get_child_count() == 100
		and scene.traffic.size() == 8
	)
	var start: Vector3 = scene.tug.position
	var traffic: Vector3 = scene.traffic[0].position
	scene.pose(0.25)
	passed = passed and scene.camera.position.is_equal_approx(Berth.camera_at(0.25))
	passed = passed and scene.tug.position != start and scene.traffic[0].position != traffic
	passed = passed and absf(scene.arrays[0].rotation.x) > 0.5
	scene.pose(1.0)
	passed = passed and scene.tug.position.is_equal_approx(start)
	passed = passed and scene.traffic[0].position.is_equal_approx(traffic)
	print("CASE ", JSON.stringify({"id":"ENG-03.berth","ok":passed,"actual":passed,"expected":true}))
	print("DONE 1")
	quit(0 if passed else 1)
