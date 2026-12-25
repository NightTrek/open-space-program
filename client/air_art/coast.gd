extends RefCounted
## Eroded basalt stacks and folded ridges around the surveyed water corridor.

const LAND = preload("res://client/air_art/land.gdshader")
# World x, z, coastline half-width, depth and peak elevation in metres.
const ISLE := [
	[-1940, -1720, 590, 990, 381], [-1150, -1120, 224, 274, 137],
	[-3220, -3150, 1490, 1840, 912], [-3790, -1100, 2010, 1700, 794],
	[1240, -690, 622, 498, 263], [1650, -1120, 595, 408, 198],
	[3080, -2200, 1240, 1680, 605], [3660, -3890, 901, 1440, 519],
	[-3540, -6760, 1540, 2810, 710], [-2580, -6050, 496, 517, 183],
	[-390, -7840, 452, 648, 231], [325, -8770, 1960, 1040, 786],
	[2875, -6450, 669, 896, 314], [3580, -7220, 930, 1130, 579],
	[1600, -8960, 828, 903, 317], [2120, -9480, 1120, 1320, 411],
	[-1060, 1790, 851, 765, 290], [395, 2480, 980, 694, 438],
	[3250, 1340, 1610, 2510, 480], [-6020, -4600, 1940, 2440, 740],
	[8200, -5040, 3250, 3500, 1280], [-3800, -11060, 3290, 2330, 1230],
	[3400, -12700, 4440, 3100, 1730]
]


static func build(root: Node3D, weather: Texture2D, sun: Vector3) -> void:
	var mat := ShaderMaterial.new()
	mat.shader = LAND
	mat.set_shader_parameter("weather", weather)
	mat.set_shader_parameter("sun", sun)
	var noise := FastNoiseLite.new()
	noise.seed = 91837
	noise.frequency = 0.0032
	noise.fractal_octaves = 5
	noise.fractal_gain = 0.57
	for desc in ISLE:
		var isle := MeshInstance3D.new()
		isle.position = Vector3(desc[0], 0, desc[1])
		isle.mesh = _ridge(noise, isle.position, Vector3(desc[2], desc[4], desc[3]))
		isle.material_override = mat
		isle.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		root.add_child(isle)


static func _ridge(noise: FastNoiseLite, center: Vector3, size: Vector3) -> ArrayMesh:
	var vertices := PackedVector3Array()
	var indices := PackedInt32Array()
	var steps := 53 if center.length() < 8500 else 27
	for j in steps:
		for i in steps:
			var u := 2.0 * i / (steps - 1) - 1.0
			var v := 2.0 * j / (steps - 1) - 1.0
			var x := u * size.x
			var z := v * size.z
			var warp := noise.get_noise_2d(x * 0.6 - center.z, z * 0.6 + center.x)
			x += 0.072 * size.x * warp
			z += 0.062 * size.z * warp
			var n := noise.get_noise_2d(x + center.x, z + center.z)
			var m := noise.get_noise_2d((x + center.x) * 0.47, (z + center.z) * 0.47)
			var coast := 0.91 - sqrt(u * u + v * v) + m * 0.33 + n * 0.118
			var ridge := pow(maxf(0.0, coast), 1.25) * (1.05 - absf(m) * 0.67 + n * 0.27)
			var cliff := smoothstep(0.075, 0.22, coast + n * 0.13) * 0.088
			var y := (ridge + cliff) * size.y + minf(0, coast) * 280.0 - 4.1
			if i == 0 or j == 0 or i == steps - 1 or j == steps - 1:
				y = -34
			vertices.append(Vector3(x, y, z))
			if i > 0 and j > 0:
				var k := j * steps + i
				if maxf(maxf(y, vertices[k-1].y), maxf(vertices[k-steps].y, vertices[k-steps-1].y)) > 0:
					indices.append_array(PackedInt32Array([k-steps-1, k-steps, k, k-steps-1, k, k-1]))
	var normals := PackedVector3Array()
	normals.resize(vertices.size())
	for i in range(0, indices.size(), 3):
		var a := indices[i]
		var b := indices[i+1]
		var c := indices[i+2]
		var n := (vertices[c] - vertices[a]).cross(vertices[b] - vertices[a]).normalized()
		normals[a] += n
		normals[b] += n
		normals[c] += n
	for i in vertices.size():
		normals[i] = normals[i].normalized()
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = vertices
	arrays[Mesh.ARRAY_NORMAL] = normals
	arrays[Mesh.ARRAY_INDEX] = indices
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	return mesh
