extends Node3D
## One indexed height grid. A shared vertex joins each near and far cell.
const Terrain = preload("res://core/surface/terrain.gd")
const Rig = preload("res://client/flight_art/geometry.gd")
const SALT = preload("res://client/surface/salt.gdshader")
const EDGE := 89
const SIDE := EDGE * 2 + 1
const TILE := 16
var terrain := Terrain.new()
var patch := MeshInstance3D.new()
var tiles := {}
var _center := Vector2.INF
var _paint: Material


# Retain the old patch until its replacement is complete. Draw a prepared
# row batch each frame during travel. A jump beyond the dense grid builds now.
var _rows := PackedVector3Array()
var _normals := PackedVector3Array()
var _indices := PackedInt32Array()
var _offsets := PackedFloat32Array()
var _drawing := Vector2.INF
var _row := 0
var _new_tiles: Array[Vector2i] = []


func build(field: Texture2D, paint: Material) -> void:
	_paint = paint
	var mineral := ShaderMaterial.new()
	mineral.shader = SALT
	mineral.set_shader_parameter("field", field)
	var noise := FastNoiseLite.new()
	noise.seed = Terrain.SEED
	noise.noise_type = FastNoiseLite.TYPE_CELLULAR
	noise.cellular_return_type = FastNoiseLite.RETURN_DISTANCE2_SUB
	noise.fractal_type = FastNoiseLite.FRACTAL_NONE
	noise.frequency = 0.056
	var cells := noise.get_seamless_image(512, 512)
	cells.generate_mipmaps()
	mineral.set_shader_parameter("fissures", ImageTexture.create_from_image(cells))
	patch.name = "SaltFlats"
	patch.material_override = mineral
	patch.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON
	add_child(patch)


func _geometry() -> void:
	_rows.resize(SIDE * SIDE)
	_normals.resize(_rows.size())
	_indices.resize((SIDE - 1) * (SIDE - 1) * 6)
	var offset := 0.0
	_offsets.resize(SIDE)
	# Power-of-two spacing keeps the sampling lattice stationary between shifts.
	for i in range(1, EDGE + 1):
		if i <= 32:
			offset += 0.5
		elif i <= 64:
			offset += 1.0 if i <= 48 else 2.0
		else:
			offset += pow(2, 2 + floori((i - 65) / 5.0))
		_offsets[EDGE + i] = offset
		_offsets[EDGE - i] = -offset
	for row in SIDE - 1:
		for col in SIDE - 1:
			var i := row * SIDE + col
			var k := (row * (SIDE - 1) + col) * 6
			_indices[k] = i
			_indices[k+1] = i + 1
			_indices[k+2] = i + SIDE
			_indices[k+3] = i + 1
			_indices[k+4] = i + SIDE + 1
			_indices[k+5] = i + SIDE


func update_at(pos: Vector2) -> void:
	var center := pos.snapped(Vector2(TILE, TILE))
	if center == _center and pos.distance_to(_drawing) < TILE:
		return
	if _indices.is_empty():
		_geometry()
	var jumped := pos.distance_to(_drawing) >= TILE
	if center != _center:
		_center = center
		_row = 0
		_new_tiles.clear()
		var c := Vector2i(center / TILE)
		for i in range(-3, 4):
			for j in range(-3, 4):
				var key := c + Vector2i(i, j)
				if not tiles.has(key):
					_new_tiles.append(key)
	set_process(true)
	if jumped:
		while is_processing():
			_process(0.0)


func _process(_delta: float) -> void:
	if not is_visible_in_tree() or _center == Vector2.INF:
		set_process(false)
		return
	if _row < SIDE * 2:
		var end := mini(SIDE * 2, _row + 20)
		for step in range(_row, end):
			var row := step % SIDE
			if step < SIDE:
				var z := _center.y + _offsets[row]
				for col in SIDE:
					var x := _center.x + _offsets[col]
					_rows[row * SIDE + col] = Vector3(x, terrain.height(x, z), z)
			else:
				for col in SIDE:
					var i := row * SIDE + col
					var east := _rows[i + int(col < SIDE - 1)] - _rows[i - int(col > 0)]
					var south := _rows[i + SIDE * int(row < SIDE - 1)] - _rows[i - SIDE * int(row > 0)]
					_normals[i] = south.cross(east).normalized()
		_row = end
		return
	if _drawing != _center:
		var data := []
		data.resize(Mesh.ARRAY_MAX)
		data[Mesh.ARRAY_VERTEX] = _rows
		data[Mesh.ARRAY_NORMAL] = _normals
		data[Mesh.ARRAY_INDEX] = _indices
		var mesh := ArrayMesh.new()
		mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, data)
		patch.mesh = mesh
		_drawing = _center
		var c := Vector2i(_center / TILE)
		for key in tiles.keys():
			if absi(key.x - c.x) > 3 or absi(key.y - c.y) > 3:
				tiles[key].free()
				tiles.erase(key)
	if not _new_tiles.is_empty():
		var key: Vector2i = _new_tiles.pop_back()
		var tile := _stones(key)
		add_child(tile)
		tiles[key] = tile
	else:
		set_process(false)


func _stones(key: Vector2i) -> MeshInstance3D:
	var mesh := Rig.new()
	var rng := RandomNumberGenerator.new()
	rng.seed = (key.x * 14717) ^ (key.y * 97303) ^ Terrain.SEED
	for i in 42:
		var x := (key.x + rng.randf_range(-0.5, 0.5)) * TILE
		var z := (key.y + rng.randf_range(-0.5, 0.5)) * TILE
		var size := 0.035 + pow(rng.randf(), 5.0) * (0.42 + smoothstep(18, 50, absf(x)) * 1.3)
		if absf(x) + absf(z) < 5.0:
			size *= 0.28
		var p := Vector3(x, terrain.height(x, z), z)
		var tint := Color("555264").lerp(Color("ac9380"), rng.randf())
		var a := rng.randf_range(-PI, PI)
		var w := size * rng.randf_range(0.4, 1.15)
		var u := Rig.radial(a) * size
		var v := Rig.radial(a + PI / 2) * w
		var up := Vector3.UP * w * rng.randf_range(0.45, 1.3)
		var peak := p + up + u * 0.18
		var base := p - up * 0.9
		mesh.quad(peak - u * 0.43, peak - v * 0.60, peak + u * 0.31, peak + v * 0.48, tint)
		mesh.quad(base - u, base - v, peak - v * 0.60, peak - u * 0.43, tint)
		mesh.quad(base - v, base + u, peak + u * 0.31, peak - v * 0.60, tint)
		mesh.quad(base + u, base + v, peak + v * 0.48, peak + u * 0.31, tint)
		mesh.quad(base + v, base - u, peak - u * 0.43, peak + v * 0.48, tint)
	return mesh.finish("Talus", _paint)
