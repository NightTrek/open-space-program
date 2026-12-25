extends RefCounted
## Eroded volcanic shelves. Each contour closes on the same shoreline seam,
## so there are no open edges when the camera crosses an island overhead.

const ISLES := [
	[-1020,-510,465,374,182], [-630,-355,98,63,38], [-1535,-1130,677,928,450],
	[-2300,-1220,820,725,581], [-3620,-1490,1720,1350,740], [-4625,-4770,2550,2500,1283],
	[820,-330,275,192,109], [1400,-168,745,524,282], [1070,-1240,544,593,327],
	[2140,-2150,1540,1280,746], [3200,-3720,1470,2590,1064], [780,-6400,1100,1000,632],
	[-770,-7830,1540,2300,821], [-2590,-7900,1260,2520,882], [2200,-8800,2320,1850,1164],
	[-940,930,350,240,136], [-1675,1390,725,790,371], [160,2200,1190,810,570],
	[2580,2610,1670,1820,610], [5200,-250,1270,3400,1350], [-4900,510,2620,2140,1270]
]
var _noise := FastNoiseLite.new()
var _vertices := PackedVector3Array()
var _indices := PackedInt32Array()


func _crag(origin: Vector3, size: Vector3) -> void:
	var rings := 22 if origin.length() < 4000 else 16
	var segments := rings * 4
	var start := _vertices.size()
	for i in range(rings + 1):
		var radius := float(i) / rings
		for j in segments:
			var theta := TAU*j/segments
			var a := cos(theta)
			var b := sin(theta)
			var x := size.x * a * radius
			var z := size.z * b * radius
			var warp := _noise.get_noise_2d(origin.x + x, origin.z + z)
			var ridge := _noise.get_noise_2d(origin.z * 0.1 + 1.73*x, origin.x * 0.1 + 1.73*z)
			var shore := 1.0 - radius + (0.14*warp + 0.045*ridge)*(1.0-radius)
			var height := maxf(0.0,shore) * (0.81 + 0.31*warp - 0.33*absf(ridge))
			height += smoothstep(0.01,0.14,shore) * 0.043
			if i == rings:
				height = 0.0
			var at := origin + Vector3(x,height*size.y,z)
			at.x += x*warp*0.045 + size.x*0.21*(1.0-radius)
			at.z += z*ridge*0.042
			_vertices.append(at)
			if i == 0:
				continue
			var k := start + (i-1)*segments
			var right := k + (j+1) % segments
			var left := k + j
			_indices.append_array(PackedInt32Array([left,left+segments,right+segments,left,right+segments,right]))


func build(weather: Texture2D) -> MeshInstance3D:
	_noise.seed = 73433
	_noise.frequency = 0.0019
	_noise.fractal_gain = 0.56
	for isle in ISLES:
		_crag(Vector3(isle[0],0,isle[1]),Vector3(isle[2],isle[4],isle[3]))
	var normals := PackedVector3Array()
	normals.resize(_vertices.size())
	for i in range(0,_indices.size(),3):
		var a := _indices[i]
		var b := _indices[i+1]
		var c := _indices[i+2]
		var n := (_vertices[c]-_vertices[a]).cross(_vertices[b]-_vertices[a]).normalized()
		normals[a] += n
		normals[b] += n
		normals[c] += n
	for i in normals.size():
		normals[i] = normals[i].normalized()
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = _vertices
	arrays[Mesh.ARRAY_NORMAL] = normals
	arrays[Mesh.ARRAY_INDEX] = _indices
	var land := MeshInstance3D.new()
	land.mesh = ArrayMesh.new()
	land.mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES,arrays)
	land.material_override = ShaderMaterial.new()
	land.material_override.shader = preload("res://client/sky/archipelago.gdshader")
	land.material_override.set_shader_parameter("weather",weather)
	land.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return land
