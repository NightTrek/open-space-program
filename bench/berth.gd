extends Node3D
## Versioned rendering workload. No authoritative physics or gameplay timing.
const VERSION := "berth/1"

var station := Node3D.new()
var tug := Node3D.new()
var traffic := []
var camera := Camera3D.new()
var arrays := []
var cube := BoxMesh.new()
var materials := []


static func percentile(samples: Array, fraction: float) -> float:
	var sorted := samples.duplicate()
	sorted.sort()
	return sorted[ceili(fraction * sorted.size()) - 1]


static func camera_at(fraction: float) -> Vector3:
	var t := fposmod(fraction, 1.0) * TAU
	return Vector3(28 * sin(t), 6 + 4 * sin(t * 2), 36 + 20 * cos(t))


func part(parent: Node3D, at: Vector3, size: Vector3, color: int) -> MeshInstance3D:
	var item := MeshInstance3D.new()
	item.mesh = cube
	item.material_override = materials[color]
	item.position = at
	item.scale = size
	parent.add_child(item)
	return item


func _init() -> void:
	for color in ["bbc8d5", "304456", "12478a", "ffa552", "87f8ec"]:
		var mat := StandardMaterial3D.new()
		mat.albedo_color = Color(color)
		mat.metallic = 0.35
		if materials.size() >= 3:
			mat.emission_enabled = true
			mat.emission = mat.albedo_color
		materials.append(mat)
	add_child(station)
	add_child(tug)
	add_child(camera)
	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-36, -30, 0)
	sun.shadow_enabled = true
	add_child(sun)
	for i in 30:
		var x := (i - 14.5) * 1.25
		part(station, Vector3(x, 0, 0), Vector3(1.2, 2.4, 3), i % 2)
		for side in [-1, 1]:
			for j in 10:
				var p := Vector3(x, side * (2.6 + j * 0.94), 0)
				arrays.append(part(station, p, Vector3(1.16, 0.91, 0.08), 2))
			part(station, Vector3(x, side * 0.5, 1.51), Vector3(0.65, 0.17, 0.1), 3)
			part(station, Vector3(x, side * 1.45, 0), Vector3(0.18, 0.7, 0.18), 1)
	for i in 100:
		var angle := TAU * (i % 10) / 10.0
		var p := Vector3(sin(angle), cos(angle), floori(i / 10.0) * 0.4)
		var tile := part(tug, p, Vector3(0.6, 0.22, 0.37), 4 if i < 10 else i % 2)
		tile.rotation.z = -angle
	for i in 8:
		traffic.append(part(self, Vector3.ZERO, Vector3(1, 0.5, 1.8), i % 2))
	pose(0.0)


func pose(fraction: float) -> void:
	camera.position = camera_at(fraction)
	camera.look_at_from_position(camera.position, Vector3.ZERO, Vector3.UP)
	tug.position.z = 8.0 + 5.0 * cos(TAU * fraction)
	var pitch := 0.6 * sin(TAU * fraction)
	for panel in arrays:
		panel.rotation.x = pitch
	for i in traffic.size():
		var a := TAU * (fraction + i / 8.0)
		traffic[i].position = Vector3(15 * sin(a), 6 * cos(a), 6)
