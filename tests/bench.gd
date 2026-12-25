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
	print("BERTH ", "PASS" if passed else "FAIL")
	quit(0 if passed else 1)
