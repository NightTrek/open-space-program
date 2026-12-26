extends RefCounted
## Compact labels for the detached library records. Entries in different
## assemblies can share a part ID, a name or both.
const Catalog = preload("res://core/parts/catalog.gd")
const Row = preload("res://client/drafting/part_row.gd")


static func bay(key: String) -> String:
	return "Aircraft bay" if key == "horizontal" else "Vertical bay"


static func profile(item: Dictionary) -> Dictionary:
	return Catalog.get_part(item.part_id)


static func host_name(item: Dictionary) -> String:
	return "#%d   %s" % [item.id, profile(item).name]


static func terms(item: Dictionary) -> String:
	return ("%s #%d %s %s %s %s" % [item.name, item.id, bay(item.bay), item.bay,
		item.part_id, profile(item).name]).to_lower()


static func entry(item: Dictionary) -> Dictionary:
	if not item:
		return {"part_id": "", "name": "No part selected", "badge": "", "detail": "Choose a part in the bay"}
	var count := "%d parts" % item.count if item.count != 1 else "1 part"
	var hall := "Aircraft" if item.bay == "horizontal" else "Rocket"
	return {"part_id": item.part_id, "name": item.name, "badge": "#%d" % item.id if item.id else "",
		"detail": "%s   ·   %s   ·   %s" % [count, Row.kg(item.mass_kg), hall]}


static func member(item: Dictionary) -> Dictionary:
	var mount := "Root" if not item.parent else "#%d  /  %s" % [item.parent, item.port.capitalize()]
	var status := "Stage %d" % item.stage if item.enabled else "Disabled"
	return {"part_id": item.part_id, "name": profile(item).name, "badge": "#%d" % item.id,
		"detail": mount + "   ·   " + status}


static func port(socket: Dictionary) -> Dictionary:
	return {"part_id": socket.part_id, "name": socket.id.capitalize(), "badge": "#%d" % socket.member,
		"detail": "%s   ·   %s" % [profile(socket).name, socket.kind.capitalize()]}


static func member_detail(item: Dictionary) -> String:
	var definition := profile(item)
	var fuel: float = definition.fuel_kg * item.fill
	var amount := Row.kg(definition.dry_kg + fuel)
	var text := "%s   ·   %s" % [definition.category, amount]
	if definition.fuel_kg > 0.0:
		text += "   ·   %.1f%% full" % (100.0*item.fill)
	elif item.link:
		text += "   ·   Linked"
	return text


static func port_detail(socket: Dictionary) -> String:
	var p: Vector3 = socket.position
	return "XYZ   %.2f   /   %.2f   /   %.2f m" % [p.x, p.y, p.z]
