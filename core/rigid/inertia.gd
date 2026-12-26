extends RefCounted
## Geometry is fixed for one binding. Retain the original fuel dictionaries
## and read their current contents exactly once per ordered reduction.
const F := preload("res://core/rigid/frame.gd")


class Part:
	var r: Dictionary
	var dry: float
	var position: Array
	var unit: Array

	func _init(a: Dictionary) -> void:
		r = a.r
		dry = a.d.dry_kg
		position = r.p_m
		unit = a.unit


var _live: Array[Dictionary] = []
var _dry := PackedFloat64Array()
var _x := PackedFloat64Array()
var _y := PackedFloat64Array()
var _z := PackedFloat64Array()
var _xx := PackedFloat64Array()
var _yy := PackedFloat64Array()
var _zz := PackedFloat64Array()
var _xy := PackedFloat64Array()
var _xz := PackedFloat64Array()
var _yz := PackedFloat64Array()


func _init(parts: Array[Part] = []) -> void:
	for part in parts:
		add(part.r, part.dry, part.position, part.unit)


func add(r: Dictionary, dry: float, position: Array, unit: Array) -> void:
	_live.append(r)
	_dry.append(dry)
	_x.append(position[0])
	_y.append(position[1])
	_z.append(position[2])
	_xx.append(unit[0])
	_yy.append(unit[1])
	_zz.append(unit[2])
	_xy.append(unit[3])
	_xz.append(unit[4])
	_yz.append(unit[5])


# Keep both reductions in row order. Grouping fixed masses into a single
# contribution changes floating point cancellation during long powered arcs.
# Scratch belongs to this call so readers never share mutable intermediate data.
func properties() -> Dictionary:
	var masses := PackedFloat64Array()
	masses.resize(_live.size())
	var mass := 0.0
	var fuel := 0.0
	var mx := 0.0
	var my := 0.0
	var mz := 0.0
	for i in _live.size():
		var contents: float = _live[i].fuel_kg
		var kg := contents + _dry[i]
		masses[i] = kg
		mass += kg
		fuel += contents
		mx += kg * _x[i]
		my += kg * _y[i]
		mz += kg * _z[i]
	if mass <= 0.0 or not is_finite(mass):
		return {}
	var inv_mass := 1.0 / mass
	var cx := mx * inv_mass
	var cy := my * inv_mass
	var cz := mz * inv_mass
	var xx := 0.0
	var yy := 0.0
	var zz := 0.0
	var xy := 0.0
	var xz := 0.0
	var yz := 0.0
	for i in _live.size():
		var kg := masses[i]
		var x := _x[i] - cx
		var y := _y[i] - cy
		var z := _z[i] - cz
		var rr := x * x + y * y + z * z
		xx += kg * (_xx[i] + rr - x * x)
		yy += kg * (_yy[i] + rr - y * y)
		zz += kg * (_zz[i] + rr - z * z)
		xy += kg * (_xy[i] - x * y)
		xz += kg * (_xz[i] - x * z)
		yz += kg * (_yz[i] - y * z)
	var tensor := [xx, yy, zz, xy, xz, yz]
	var inverse := F.inverse(tensor)
	if inverse.is_empty():
		return {}
	return {"kg": mass, "fuel": fuel, "center": [cx, cy, cz], "at": Vector3(cx, cy, cz),
		"tensor": tensor, "inverse": inverse}
