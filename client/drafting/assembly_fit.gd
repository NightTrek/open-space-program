extends RefCounted
## One detached entry and the receiving selection, while the workshop
## edits a placement. The library owns the actual connection and fit.
const Library = preload("res://core/drafting/library.gd")
const Catalog = preload("res://core/parts/catalog.gd")
const Row = preload("res://client/drafting/part_row.gd")
var library: Library
var entry: Dictionary
var host := {}
var stages := []
var events := []
var cost_mcr := 0
var _bench: Library.Plan
var _slots := {}
var _mates := {}
var _aim := {}


func _init(source: Library, record: Dictionary) -> void:
	library = source
	entry = record
	_bench = source.bench
	for mount in entry.mates:
		_mates[mount.id] = true
	var order := {}
	for member in entry.parts:
		var part := Catalog.get_part(member.part_id)
		cost_mcr += int(part.cost_mcr)
		if part.engine.is_empty() and not part.specs.has("release_ns"):
			continue
		if not order.has(member.stage):
			order[member.stage] = []
		var action := "Release" if part.specs.has("release_ns") else "Fire"
		if not member.enabled:
			action = "Off"
		order[member.stage].append("%s %s  #%d" % [action, part.name, member.id])
	stages = order.keys()
	stages.sort()
	for number in stages:
		for action in order[number]:
			events.append("Stage %d   ·   %s" % [number, action])


func bind_host() -> void:
	host = _bench.item(_bench.selected)
	_slots.clear()
	if host:
		# A detached preview exposes the incoming mate. On the bench it
		# still joins this member to its parent, so mark it accordingly.
		var branch := library.assembly_preview(host.id)
		for mount in branch.get("mates", []):
			_slots[mount.id] = true
		if host.parent:
			_slots.erase(host.mate)


func matches(plan) -> bool:
	return library.bench == _bench and plan == _bench


func changed(plan) -> String:
	if not matches(plan) or plan.selected != host.get("id", 0):
		return "The host changed. Select the assembly again."
	if library.assembly(entry.id) != entry:
		return "The saved assembly changed. Select it again in the library."
	return ""


func propose(port: String, options: Dictionary) -> Library.Plan.Placement:
	_aim = {"port": port, "options": options}
	return library.propose_assembly(entry.id, host.get("id", 0), port, options)


func current(plan, port: String, options: Dictionary) -> String:
	var error := changed(plan)
	if error:
		return error
	if _aim != {"port": port, "options": options}:
		return "The placement changed. Check the preview and try again."
	return ""


func socket_label(is_host: bool, key: String) -> String:
	var text := key.capitalize()
	if is_host and host.get("parent", 0) and key == host.mate:
		return "%s   ·   Parent" % text
	if not (_slots if is_host else _mates).has(key):
		return "%s   ·   In use" % text
	return text


func in_use(port: String, mate: String) -> bool:
	return not host.is_empty() and ((port != "surface" and not _slots.has(port)) or (mate != "" and not _mates.has(mate)))


func attachment(port: String, mate: String) -> String:
	if not host:
		return "First placement   ·   Vehicle root"
	var socket := "Surface" if port == "surface" else port.capitalize()
	var target := mate.capitalize() if mate else "Auto"
	return "%s   →   %s%s" % [socket, target, "   ·   In use" if in_use(port, mate) else ""]


func totals(copies: int) -> String:
	return "%s   ·   %.2f cr" % [Row.kg(entry.mass_kg * copies), cost_mcr * 0.001 * copies]
