extends RefCounted
## Read geometry through the host. A cargo tag and a remembered port alone
## can never authorize a new transfer. The host still owns every transaction.
const Exchange = preload("res://core/trade/exchange.gd")


static func describe(world, tag: String) -> Dictionary:
	if not world.exchange.state.pods.has(tag):
		return {}
	var pod: Dictionary = world.exchange.state.pods[tag]
	var index := tag.get_slice("-", 1).to_int() - 1
	if index < 0:
		return {}
	if tag == "air-%d" % (index + 1):
		var aircraft = world.get("aircraft")
		if not aircraft is Array or index >= aircraft.size() or not world.has_method("air_port"):
			return {}
		var port: String = world.air_port(index)
		return {"model": aircraft[index], "tag": tag, "kind": "aircraft", "name": "Petrel %02d" % (index + 1),
			"port": port, "confirmed": not pod.lost and port == pod.port, "lost": pod.lost}
	if index >= world.ships.size() or tag != world.pod_tag(index):
		return {}
	var port: String = world.port(index)
	return {"model": world.ships[index], "tag": tag, "kind": "ship",
		"name": "%s %02d" % [world.plans[index].name, index + 1], "port": port,
		"confirmed": not pod.lost and port == pod.port, "lost": pod.lost}


static func deck(place: Dictionary, id: String) -> int:
	if place.is_empty() or place.kind != "aircraft":
		return -1
	return place.model.state.decks.find_custom(func(d): return d.id == id)


static func guiding(place: Dictionary, goal: String) -> bool:
	if place.is_empty() or place.kind != "aircraft":
		return false
	var s: Dictionary = place.model.state
	return s.mode == "guide" and s.auto_secure and not s.stall_demo and deck(place, goal) == s.destination


static func launch(place: Dictionary, goal: String) -> String:
	var index := deck(place, goal)
	if index < 0:
		return "deck"
	var plane = place.model
	var s: Dictionary = plane.state
	if not s.secured or not place.confirmed or place.port.is_empty():
		return "support"
	if not s.engine_ok or s.fuel_kg <= 0.0:
		return "engine"
	if not plane.command("destination", index):
		return "deck"
	plane.command("auto_secure", 1.0)
	plane.command("guide")
	return ""


static func stop(place: Dictionary, run: Dictionary, manual: bool) -> void:
	if not run.controlling or place.is_empty() or place.kind != "aircraft":
		return
	var plane = place.model
	if guiding(place, run.goal):
		if manual and not plane.state.secured:
			plane.command("manual")
		if not run.auto_secure:
			plane.command("auto_secure", 0.0)


static func at(place: Dictionary, id: String) -> bool:
	return not place.is_empty() and place.confirmed and not id.is_empty() and place.port == id
