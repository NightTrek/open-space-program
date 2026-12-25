extends Node3D
## Reconstruct the surviving stages of an M2 vessel, nose at the docking plane.
const Hull = preload("res://client/flight_art/vehicle.gd")
const Hardware = preload("res://client/station/hardware.gd")
var length_m := 0.0
var _design: Dictionary
var _stage := -1


func build(state: Dictionary, paint: Material, receiving: bool) -> void:
	var design: Dictionary = state.get("design", {})
	var stages: Array = design.get("stages", [])
	var current := clampi(state.get("stage", 0), 0, stages.size())
	if _stage == current and _design == design:
		return
	_design = design.duplicate(true)
	_stage = current
	for node in get_children():
		node.free()
	var r := pow(float(design.get("payload_kg", 900)) / 900.0, 1.0 / 3.0)
	var mount := Hardware.new()
	if receiving:
		mount.ring(-1.75, r * 0.48, -0.84, 1.48, mount.ENAMEL)
		mount.drum(-0.99, 0.19, 1.47, mount.ORANGE)
		mount.drum(-1.80, 0.13, r * 0.52, mount.DARK)
		length_m = 1.76
	else:
		mount.drum(-0.14, 0.14, 0.956, mount.DARK)
		mount.drum(-0.21, 0.10, 0.903, mount.AQUA)
		mount.ring(-0.76, r * 0.38, -0.20, 0.856, mount.METAL)
		for i in 12:
			var d := mount.radial(i * TAU / 12)
			mount.strut(d * r * 0.36 - Vector3.UP * 0.76, d * 0.83 - Vector3.UP * 0.18, 0.072, mount.GOLD)
		length_m = 0.77
	add_child(mount.finish("Adapter", paint))
	var pod := Hull.new()
	pod.build_capsule()
	length_m += 2.455 * r
	_section(pod, "Capsule", paint, r)
	var next := r
	for i in range(stages.size() - 1, current - 1, -1):
		var stage: Dictionary = stages[i]
		var radius := sqrt(float(stage.get("area_m2", 0.0)) / PI)
		radius = radius if radius > 0 else r
		var capacity := float(stage.get("fuel_kg", 0)) / (1000.0 * PI * radius * radius)
		var h := 4.35 + 1.62 * pow(capacity, 1.0 / 3.0)
		var hull := Hull.new()
		hull.build_stage(h, next / radius, i == 0 and stages.size() > 1, i, i + 1 < stages.size())
		length_m += h * radius
		_section(hull, "Stage%d" % (i + 1), paint, radius)
		next = radius


func _section(mesh: Hull, id: String, paint: Material, radius: float) -> void:
	var body := mesh.finish(id, paint)
	body.scale = Vector3.ONE * radius
	body.position.y = -length_m
	add_child(body)
