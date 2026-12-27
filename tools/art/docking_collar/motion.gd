extends RefCounted
## Workshop dimensions in mm. Node transforms and mesh vertices are in metres.
const OUTER := 625.0
const BORE := 431.25
const LENGTH := 330.0
const CAPTURE := 81.25
const REGISTER := [Vector2.ZERO, Vector2(100, 0), Vector2(0, 15)]
const DURATION := 12.0


static func at(time: float) -> Dictionary:
	# Reverse the same linkage on release. The head crosses the shoulder
	# before descending. Its last 14 mm of travel take up axial slack.
	var t := minf(time, DURATION - time)
	var gap := 340.0 * (1.0 - smoothstep(0.0, 2.0, t))
	var reach := smoothstep(2.0, 3.5, t)
	var drop := 29.0 * smoothstep(3.5, 4.4, t)
	var take := 14.0 * smoothstep(4.4, 5.0, t)
	return {"gap": gap, "nose": -68.0 + 160.0 * reach - take, "drop": drop,
		"seal": minf(2.0, gap * 0.5), "take": take}


static func face(chaser: bool, gap: float) -> Transform3D:
	# Ports.FLIP rotates about +Z. Both free faces use local +Y outward.
	var b := Basis.FLIP_X * Basis.FLIP_Y if chaser else Basis.IDENTITY
	return Transform3D(b, Vector3.UP * (0.0005 if chaser else -0.0005) * gap)


static func station(angle: float) -> Basis:
	return Basis(Vector3.UP, -angle)
