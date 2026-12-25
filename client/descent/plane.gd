extends RefCounted
## Azimuthal equidistant projection around the vehicle's actual subpoint.
## A straight radial segment measures the shortest surface arc from there.
const Ground = preload("res://core/descent/ground.gd")
const F = Ground.F
var frame := {}
var centre := Vector2.ZERO
var metres_per_pixel := 1.0


func set_view(here: Dictionary, size: Vector2, scale_m: float, track_up: bool) -> void:
	frame = here.duplicate()
	if not track_up:
		frame.forward = here.north
		frame.right = here.east
	centre = size * 0.5
	metres_per_pixel = scale_m


func project(place: Dictionary) -> Vector2:
	var where := Ground.offset(frame, place)
	if not where or where.cross_m == null:
		return Vector2.INF
	return centre + Vector2(where.cross_m, -where.along_m) / metres_per_pixel


func site(pixel: Vector2) -> Dictionary:
	if not frame or not pixel.is_finite():
		return {}
	var d := pixel - centre
	var length := sqrt(float(d.x)*d.x + float(d.y)*d.y)
	var angle: float = length * metres_per_pixel / frame.radius_m
	if angle >= PI:
		return {}
	if not length:
		return Ground.site(frame.lat_rad, frame.lon_rad)
	var tangent := F.add(F.scale(frame.right, d.x/length), frame.forward, -d.y/length)
	var up := F.add(F.scale(frame.up, cos(angle)), tangent, sin(angle))
	return Ground.site(atan2(-up[0], sqrt(up[1]*up[1] + up[2]*up[2])), atan2(-up[2], up[1]))
