extends RefCounted
## Presentation of a physical launch, independent of the workshop choice
## for the next vehicle. No live flight or vehicle records are retained.
const F = preload("res://core/rigid/frame.gd")
const Pad = preload("res://core/rigid/pad.gd")
const Catalog = preload("res://core/parts/catalog.gd")
const Joints = preload("res://core/drafting/joints.gd")
const REFERENCE := {"lat_rad":0.0, "lon_rad":0.0, "azimuth_rad":PI / 2.0}


static func read(flight) -> Dictionary:
	if not flight:
		return {}
	# Practice formations start in space and have no ground infrastructure.
	var ground: bool = not flight.events.is_empty() and flight.events[0].kind in ["On runway", "On pad"]
	return {"source":flight.get_instance_id(), "epoch_s":flight.epoch_s, "bay":flight.blueprint.bay,
		"body_id":flight.origin.body_id if ground else "", "pad":flight.pad.duplicate()}


## Read the original shell bounds once on switching flights. A stage or
## capsule seen after a checkpoint must not resize the gantry it left.
static func height(blueprint: Dictionary, kits) -> float:
	var hull := AABB()
	var first := true
	for item in blueprint.parts:
		var pose: Transform3D = Joints.unpack(item.pose)
		var box: AABB = pose * kits.mesh_for(Catalog.get_part(item.part_id)).get_aabb()
		hull = box if first else hull.merge(box)
		first = false
	return maxf(hull.size.y, hull.size.x * 2.15)


## The displayed epoch includes the same pending interval as the visual
## vehicle pose. Subtract the observer origin in double precision.
static func sample(s: Dictionary, origin: Array, body: String, epoch_s: float, launch := {}) -> Dictionary:
	var e: Dictionary = s.environment
	if not body or not e.surface or launch.get("body_id", "vela") != body:
		return {}
	var point: Dictionary = launch.get("pad", REFERENCE)
	var axes := Pad.frame(e, epoch_s, point.lat_rad, point.lon_rad, point.azimuth_rad)
	if axes.is_empty():
		return {}
	var base := F.scale(axes.up, e.radius_m)
	var wind := F.rotate(F.conjugate(axes.vertical_q), e.wind_mps) if e.density_kg_m3 > 0 else F.ZERO
	return {"offset":F.vector(F.add(base, origin, -1.0)), "axes":F.basis(axes.vertical_q).orthonormalized(),
		"wind":F.vector(wind), "bearing_rad":point.azimuth_rad, "bay":launch.get("bay", s.bay)}


## Transport the reference view from the pad to the observer's tangent
## plane. A cardinal or date-line launch need not invert the camera when
## the global radius and +Y are opposite. The aircraft camera separately
## follows the actual nose and the pilot camera uses the full attitude.
static func tangent(origin: Array, site: Dictionary) -> Basis:
	var up := F.vector(F.scale(origin, 1.0 / F.norm(origin))).normalized()
	if site.is_empty():
		return Basis(Quaternion(up, Vector3.UP))
	var local: Basis = site.axes.transposed()
	var normal := local * up
	var axis := normal.cross(Vector3.UP)
	# A near-vertical launch can give a representable axis whose
	# squared length is subnormal in Vector3. Scalar operations retain
	# the full double range until we have a unit direction.
	var sine := sqrt(axis.x * axis.x + axis.z * axis.z)
	if sine == 0.0:
		return local if normal.y > 0 else Basis(Vector3.RIGHT, PI) * local
	var turn := Vector3(axis.x / sine, 0.0, axis.z / sine)
	return Basis(turn, atan2(sine, normal.y)) * local
