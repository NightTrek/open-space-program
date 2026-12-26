extends RefCounted
## Broad phase for the round end faces of one complete flight binding.
## Only the local part centres are indexed. The exact test still uses each
## receiving part's own axis, including opposite and slightly tilted mates.
const MIN_ALIGNMENT := 0.99999
const MAX_OFFSET_SQUARED := 1e-8

var _rows: Array[Dictionary]
var _axes := PackedVector3Array()
var _centres := PackedVector3Array()
var _areas := PackedFloat64Array()
var _minimum: Vector3
var _maximum: Vector3
var _component := -1


func _init(faces: Array[Dictionary]) -> void:
	_rows = faces.duplicate()
	# With just one possible mate, even a successful search could
	# only replace the one exact test.
	if _rows.size() > 2:
		_order()
	for row in _rows:
		_centres.append(row.p)
		_axes.append(row.b.y)
		_areas.append(row.d.aero.area_m2)


func _order() -> void:
	_minimum = _rows[0].p
	_maximum = _minimum
	var weight := Vector3.ZERO
	for row in _rows:
		_minimum = _minimum.min(row.p)
		_maximum = _maximum.max(row.p)
		weight += Vector3.ONE - row.b.y.abs()
	# Prefer a wide dimension across the stack. This affects the amount
	# of work only. Any of the three coordinates gives a valid bound.
	var span := _maximum - _minimum
	var chosen := (span * weight).max_axis_index() if span.is_finite() else 0
	# For a stack with no spread on this coordinate, every search
	# would return the complete interval.
	if span[chosen] != 0.0:
		_component = chosen
		_rows.sort_custom(func(a, b): return a.p[_component] < b.p[_component])


# Locate the first possible centre or one past the last possible centre.
# Keep both subtractions and the squared length in Vector3 precision, in
# the same order as the exact test. A scalar double epsilon can miss points
# at the float32 boundary after cancellation.
func _cut(point: Vector3, projection: Vector3, upper: bool) -> int:
	var low := 0
	var high := _centres.size()
	while low < high:
		var mid := (low + high) >> 1
		var distance := ((_centres[mid] - point) - projection)[_component]
		var outside := Vector3(distance, 0.0, 0.0).length_squared() > MAX_OFFSET_SQUARED
		var before := not (outside and distance > 0) if upper else (outside and distance < 0)
		if before:
			low = mid + 1
		else:
			high = mid
	return low


# The dot product is monotone in each signed coordinate. Its extrema
# occur at opposite corners of the centre bounds. Project both corners
# and discard only points outside even the widest possible interval.
func window(index: int) -> Vector2i:
	if _component < 0:
		return Vector2i(0, _centres.size())
	var point := _centres[index]
	var axis := _axes[index]
	var lo := _minimum - point
	var hi := _maximum - point
	var near := Vector3(lo.x if axis.x >= 0 else hi.x, lo.y if axis.y >= 0 else hi.y, lo.z if axis.z >= 0 else hi.z)
	var far := Vector3(hi.x if axis.x >= 0 else lo.x, hi.y if axis.y >= 0 else lo.y, hi.z if axis.z >= 0 else lo.z)
	var first := axis * near.dot(axis)
	var last := axis * far.dot(axis)
	if not first.is_finite() or not last.is_finite():
		return Vector2i(0, _centres.size())
	if axis[_component] < 0:
		return Vector2i(_cut(point, last, false), _cut(point, first, true))
	return Vector2i(_cut(point, first, false), _cut(point, last, true))


func apply() -> void:
	for i in _rows.size():
		var area := _areas[i]
		if not area > 0.0:
			continue
		var axis := _axes[i]
		var point := _centres[i]
		var band := window(i)
		var forward := 1.0
		var reverse := 1.0
		for j in range(band.x, band.y):
			if i == j or absf(axis.dot(_axes[j])) < MIN_ALIGNMENT:
				continue
			var delta := _centres[j] - point
			var along := delta.dot(axis)
			if along == 0.0 or (delta - axis * along).length_squared() > MAX_OFFSET_SQUARED:
				continue
			var fraction := maxf(0.0, 1.0 - _areas[j] / area)
			if along > 0.0:
				forward = minf(forward, fraction)
			else:
				reverse = minf(reverse, fraction)
		_rows[i].forward = forward
		_rows[i].reverse = reverse
