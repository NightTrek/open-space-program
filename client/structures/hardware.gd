extends RefCounted
## Shared hardware factory for the bay and flight. Models are in metres,
## centred on each part. Local +Z points away from the core.

const Kit = preload("res://client/structures/kit.gd")


static func make(part: Dictionary, material: Material) -> MeshInstance3D:
	var builder := Kit.new()
	builder.fit(part)
	var actor := builder.finish("Kit%d" % part.id, material)
	place(actor, part)
	return actor


static func place(actor: Node3D, part: Dictionary) -> void:
	actor.transform = Transform3D(Basis(Vector3.UP, part.angle_rad),
		Vector3(part.x_m, part.y_m, part.z_m))
