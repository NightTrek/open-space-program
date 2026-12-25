extends RefCounted
## Add each component at its own centre, then translate the two inertias to
## their common centre. All six independent entries use SI binary64 scalars.

static func item(y: float, radius: float, height: float, dry: float, fuel: float, thrust: float) -> Dictionary:
	return {"id": 0, "x_m": 0.0, "y_m": y, "z_m": 0.0, "height_m": height, "radius_m": radius,
		"dry_kg": dry, "wet_kg": dry + fuel, "thrust_n": thrust}


static func _empty() -> Dictionary:
	return {"kg": 0.0, "x_m": 0.0, "y_m": 0.0, "z_m": 0.0, "ixx_kgm2": 0.0,
		"iyy_kgm2": 0.0, "izz_kgm2": 0.0, "ixy_kgm2": 0.0, "ixz_kgm2": 0.0, "iyz_kgm2": 0.0}


static func _add(acc: Dictionary, p: Dictionary, mass: float) -> void:
	var total: float = acc.kg + mass
	var dx: float = p.x_m - acc.x_m
	var dy: float = p.y_m - acc.y_m
	var dz: float = p.z_m - acc.z_m
	var reduced: float = acc.kg * mass / total
	var radial: float = mass * (3.0 * p.radius_m ** 2 + p.height_m ** 2) / 12.0
	acc.ixx_kgm2 += radial + reduced * (dy * dy + dz * dz)
	acc.iyy_kgm2 += 0.5 * mass * p.radius_m ** 2 + reduced * (dx * dx + dz * dz)
	acc.izz_kgm2 += radial + reduced * (dy * dy + dx * dx)
	acc.ixy_kgm2 -= reduced * dx * dy
	acc.ixz_kgm2 -= reduced * dx * dz
	acc.iyz_kgm2 -= reduced * dy * dz
	acc.x_m += dx * mass / total
	acc.y_m += dy * mass / total
	acc.z_m += dz * mass / total
	acc.kg = total


static func _overlap(a: Dictionary, b: Dictionary) -> bool:
	if absf(a.y_m - b.y_m) >= (a.height_m + b.height_m) * 0.5:
		return false
	var d2: float = (a.x_m - b.x_m) ** 2 + (a.z_m - b.z_m) ** 2
	return d2 < (a.radius_m + b.radius_m) ** 2


# Surface contacts are clear. A touching tank may use its own carrier's
# exact radius, which avoids classifying the last trigonometric bit as a clash.
static func _clearances(layers: Array, pod: Dictionary) -> Array:
	var warnings := []
	var previous := []
	for layer in layers:
		for a in layer.radial:
			var hit := ""
			for b in previous:
				if _overlap(a, b):
					hit = "kit %d" % b.id
					break
			if not hit and _overlap(a, pod):
				hit = "payload"
			for other in layers:
				if hit:
					break
				for body in other.core:
					if absf(a.y_m - body.y_m) >= (a.height_m + body.height_m) * 0.5:
						continue
					if a.core_radius_m + a.stand_off_m < body.radius_m:
						hit = "stage %d" % other.serial
						break
			if hit:
				warnings.append("Kit %d intersects %s" % [a.id, hit])
			previous.append(a)
	return warnings


# +Y thrust. r cross F has no roll component with parallel engines.
static func _loads(parts: Array, centre: Dictionary, carried: float, force: float,
		fx: float, fz: float, mass_key: String) -> Dictionary:
	var tx: float = centre.z_m * force - fz
	var tz: float = fx - centre.x_m * force
	var hinges := []
	for p in parts:
		hinges.append({"id": p.id, "force_n": p[mass_key] * force / centre.kg - p.thrust_n})
	return {"torque_x_nm": tx, "torque_z_nm": tz, "torque_nm": sqrt(tx * tx + tz * tz),
		"interface_n": force * carried / centre.kg, "mounts": hinges}


static func review(layers: Array, pod: Dictionary) -> Dictionary:
	var rows := []
	rows.resize(layers.size())
	var wet := _empty()
	var dry := _empty()
	_add(wet, pod, pod.wet_kg)
	_add(dry, pod, pod.dry_kg)
	for i in range(layers.size() - 1, -1, -1):
		var layer: Dictionary = layers[i]
		var force := 0.0
		var fx := 0.0
		var fz := 0.0
		var carried: float = wet.kg
		# Cut-off keeps the following stages fuelled, unlike the dry stack.
		var burnout := wet.duplicate()
		for p in layer.core + layer.radial:
			_add(wet, p, p.wet_kg)
			_add(burnout, p, p.dry_kg)
			_add(dry, p, p.dry_kg)
			force += p.thrust_n
			fx += p.x_m * p.thrust_n
			fz += p.z_m * p.thrust_n
		var row := _loads(layer.radial, wet, carried, force, fx, fz, "wet_kg")
		row.merge({"serial": layer.serial, "wet": wet.duplicate(), "dry": dry.duplicate(),
			"base_m": layer.origin_m, "force_n": force, "thrust_x_m": fx / force, "thrust_z_m": fz / force,
			"burnout": burnout, "retained_kg": carried,
			"cut_off": _loads(layer.radial, burnout, carried, force, fx, fz, "dry_kg")})
		rows[i] = row
	return {"wet": wet, "dry": dry, "stages": rows, "warnings": _clearances(layers, pod)}
