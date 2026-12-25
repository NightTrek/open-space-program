extends RefCounted
## The yard/2 graph is a chain of stage serials with independent radial
## children. The children share fuel with the parent stage until release.
## +Y points to the nose. Azimuth rotates +Z toward +X about +Y.

const Catalogue = preload("res://core/yard/catalogue.gd")
const Mechanics = preload("res://core/structures/mechanics.gd")
const SCHEMA := "yard/2"
const SOCKETS := {"lower": 0.19, "middle": 0.5, "upper": 0.81}
const POD_HEIGHT := 3.08
const POD_RADIUS := 1.073
const ENGINE_LENGTH := {"wren": 1.07, "kite": 1.37, "towline": 1.74, "anchor": 2.01}
const PARTS := {
	"sprit": {"name": "Sprit booster", "radius_m": 0.535, "height_m": 3.68,
		"dry_kg": 240, "fuel_kg": 1500, "thrust_n": 46000, "exhaust_mps": 3100, "area_m2": 0.9},
	"manta": {"name": "Manta booster", "radius_m": 0.735, "height_m": 4.86,
		"dry_kg": 520, "fuel_kg": 3800, "thrust_n": 119000, "exhaust_mps": 3250, "area_m2": 1.7},
	"bottle": {"name": "Pearl tank", "radius_m": 0.495, "height_m": 2.51,
		"dry_kg": 130, "fuel_kg": 1050, "thrust_n": 0, "exhaust_mps": 0, "area_m2": 0.77},
	"cell": {"name": "Tide battery", "radius_m": 0.326, "height_m": 1.302,
		"dry_kg": 90, "fuel_kg": 0, "thrust_n": 0, "exhaust_mps": 0, "area_m2": 0.33},
	"radio": {"name": "Reach relay", "radius_m": 0.407, "height_m": 1.894,
		"dry_kg": 115, "fuel_kg": 0, "thrust_n": 0, "exhaust_mps": 0, "area_m2": 0.52},
	"sonar": {"name": "Shelf sounder", "radius_m": 0.368, "height_m": 1.223,
		"dry_kg": 155, "fuel_kg": 0, "thrust_n": 0, "exhaust_mps": 0, "area_m2": 0.43},
	"weight": {"name": "Trim mass", "radius_m": 0.25, "height_m": 0.52,
		"dry_kg": 100, "fuel_kg": 0, "thrust_n": 0, "exhaust_mps": 0, "area_m2": 0.196}
}
const VALUES := ["dry_kg", "fuel_kg", "wet_kg", "area_m2", "thrust_n", "exhaust_mps"]
const EDITABLE := ["part_id", "socket", "angle_rad", "stand_off_m", "axial_offset_m"]


static func core_radius(stage: Dictionary) -> float:
	return sqrt(Catalogue.TANKS[stage.tank_id].area_m2 / PI)


static func engine_height(stage: Dictionary) -> float:
	return ENGINE_LENGTH[stage.engine_id]


static func tank_height(stage: Dictionary) -> float:
	var tank: Dictionary = Catalogue.TANKS[stage.tank_id]
	return tank.fuel_kg / (1000.0 * tank.area_m2) + 1.53 * core_radius(stage) + 0.74


static func core_height(stage: Dictionary) -> float:
	return engine_height(stage) + tank_height(stage)


static func socket_height(stage: Dictionary, socket: String) -> float:
	return engine_height(stage) + SOCKETS[socket] * tank_height(stage)


static func number(v: Variant) -> bool:
	return (v is float or v is int) and is_finite(v)


static func whole(v: Variant) -> bool:
	return number(v) and v == int(v)


static func valid_part(p: Variant) -> bool:
	if not p is Dictionary or p.size() != EDITABLE.size() + 3:
		return false
	if not whole(p.get("id")) or p.id <= 0 or not whole(p.get("link")) or p.link < 0:
		return false
	if not p.get("mirror") is bool or not PARTS.has(p.get("part_id")) or not SOCKETS.has(p.get("socket")):
		return false
	if not number(p.get("angle_rad")) or not number(p.get("stand_off_m")) or not number(p.get("axial_offset_m")):
		return false
	# Reject a coordinate whose squared offset cannot represent even one
	# component's inertia in the model's binary64 units.
	var kit: Dictionary = PARTS[p.part_id]
	var squared: float = p.stand_off_m ** 2 + p.axial_offset_m ** 2
	return is_finite(squared * (kit.dry_kg + kit.fuel_kg))


static func valid_stage(stage: Dictionary, seen: Dictionary, group_owners: Dictionary) -> bool:
	if not stage.get("attachments") is Array:
		return false
	var links := {}
	for p in stage.attachments:
		if not valid_part(p) or seen.has(int(p.id)):
			return false
		seen[int(p.id)] = true
		if p.link == 0:
			continue
		var group := int(p.link)
		if not links.has(group):
			if group_owners.has(group):
				return false
			links[group] = []
			group_owners[group] = stage.serial
		links[group].append(p)
	for members in links.values():
		if members.size() < 2:
			return false
		var ref: Dictionary = members[0]
		var mirrored := 0
		for p in members:
			mirrored += int(p.mirror)
			if p.part_id != ref.part_id or p.socket != ref.socket or p.stand_off_m != ref.stand_off_m \
					or p.axial_offset_m != ref.axial_offset_m:
				return false
		# A broken radial ring can contain any subset of its original members.
		# An intact mirror link always has one partner of the opposite hand.
		if mirrored and (mirrored != 1 or members.size() != 2 or members[1].angle_rad != -ref.angle_rad):
			return false
	var expected := resolve(stage)
	for key in VALUES:
		if not number(stage.get(key)):
			return false
		if expected[key] == stage[key]:
			continue
		# Godot's binary64 JSON reader can return the adjacent value after
		# writing a sum such as 8 + 1.7 + 1.7 with full precision. Accept
		# only the exact wire value for these two non-integral fields.
		if key not in ["area_m2", "exhaust_mps"] or stage[key] != JSON.parse_string(
				JSON.stringify(expected[key], "", true, true)):
			return false
	return true


# Preserve the stock engine exhaust exactly when no powered branches exist.
# Every powered part draws from a shared stage manifold at the same throttle.
static func resolve(stage: Dictionary) -> Dictionary:
	var out := stage.duplicate(true)
	var tank: Dictionary = Catalogue.TANKS[out.tank_id]
	var engine: Dictionary = Catalogue.ENGINES[out.engine_id]
	out.attachments = out.get("attachments", [])
	out.dry_kg = tank.kg + engine.kg
	out.fuel_kg = tank.fuel_kg
	out.thrust_n = engine.thrust_n
	out.exhaust_mps = engine.exhaust_mps
	out.area_m2 = tank.area_m2
	var flow: float = float(engine.thrust_n) / engine.exhaust_mps
	for mount in out.attachments:
		var p: Dictionary = PARTS[mount.part_id]
		out.dry_kg += p.dry_kg
		out.fuel_kg += p.fuel_kg
		out.area_m2 += p.area_m2
		if p.thrust_n > 0:
			out.thrust_n += p.thrust_n
			flow += float(p.thrust_n) / p.exhaust_mps
	if out.thrust_n != engine.thrust_n:
		out.exhaust_mps = out.thrust_n / flow
	out.wet_kg = out.dry_kg + out.fuel_kg
	return out


static func parts(stage: Dictionary) -> Array:
	var result := []
	for mount in stage.get("attachments", []):
		var p: Dictionary = PARTS[mount.part_id].duplicate()
		p.merge(mount)
		p.id = int(p.id)
		p.link = int(p.link)
		p.serial = int(stage.serial)
		p.core_radius_m = core_radius(stage)
		var radius: float = p.core_radius_m + p.radius_m + p.stand_off_m
		p.x_m = radius * sin(p.angle_rad)
		p.y_m = socket_height(stage, p.socket) + p.axial_offset_m
		p.z_m = radius * cos(p.angle_rad)
		p.base_m = p.y_m - 0.5 * p.height_m
		p.wet_kg = p.dry_kg + p.fuel_kg
		result.append(p)
	return result


static func review(draft: Dictionary) -> Dictionary:
	var layers := []
	var origin := 0.0
	for stage in draft.stages:
		var engine: Dictionary = Catalogue.ENGINES[stage.engine_id]
		var tank: Dictionary = Catalogue.TANKS[stage.tank_id]
		var radial := parts(stage)
		for p in radial:
			p.y_m += origin
		var r := core_radius(stage)
		var h := engine_height(stage)
		var body := tank_height(stage)
		var nozzle := Mechanics.item(origin + h * 0.5, r, h, engine.kg, 0, engine.thrust_n)
		var shell := Mechanics.item(origin + h + body * 0.5, r, body, tank.kg, tank.fuel_kg, 0)
		layers.append({"origin_m": origin, "core": [nozzle, shell], "radial": radial, "serial": stage.serial})
		origin += h + body
	var pod := Mechanics.item(origin + 0.5 * POD_HEIGHT, POD_RADIUS, POD_HEIGHT, draft.payload_kg, 0, 0)
	return Mechanics.review(layers, pod)
