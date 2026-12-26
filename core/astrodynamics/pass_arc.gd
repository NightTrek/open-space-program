extends "res://core/astrodynamics/relative_arc.gd"
## A range measurement to the actual primary is radial. Its only
## isolated turns on a closed Kepler ellipse are successive apsides.
## This avoids a motion-bound search over a nearly circular capture.
var _apsides := {}


func _init(frames: Frames.Context, epoch_s: float, vessel: Piece, body: Piece) -> void:
	super(frames, epoch_s, vessel, body)
	if not body.is_body or vessel.key != body.key or not vessel.coast or vessel.coast.kind != "Ellipse":
		return
	var c := vessel.coast
	if c.events.has("PE") and c.period_s:
		_apsides = {"period_s": c.period_s, "centre_s": vessel.start_s + c.events.PE.time_s,
			"turns": [0.0, c.period_s * 0.5], "initial": "minimum"}


func cycle(first: float, last: float) -> Dictionary:
	return _apsides if _apsides else super.cycle(first, last)


# An impulse can coincide exactly with an apsis. The derivative of half
# squared radius is zero there. Its second derivative v² - μ/r gives
# the approach direction immediately on either side of the impulse.
static func _direction(curve: Coast, t: float, mu: float, side: float) -> float:
	if curve.kind not in ["Ellipse", "Parabola", "Hyperbola"]:
		return 0.0
	var point := curve.at(t)
	if not point:
		return 0.0
	var r := F.norm(point.position_m)
	var speed := F.norm(point.velocity_mps)
	var slope := F.dot(point.position_m, point.velocity_mps)
	if absf(slope) > ROUND_OFF * r * speed:
		return signf(slope)
	var gravity := mu / r
	var bend := speed * speed - gravity
	return side * signf(bend) if absf(bend) > ROUND_OFF * (speed * speed + gravity) else 0.0


static func impulse_turn(before: Dictionary, after: Dictionary, mu: float) -> String:
	if not before.duration_s or not after.duration_s:
		return ""
	var incoming := _direction(before.coast, before.duration_s, mu, -1.0)
	var outgoing := _direction(after.coast, 0.0, mu, 1.0)
	if incoming * outgoing >= 0.0:
		return ""
	return "minimum" if incoming < 0.0 else "maximum"
