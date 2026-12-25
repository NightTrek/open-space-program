extends RefCounted
## Only the shipped client directory contributes pages. Saves, working
## directories and external packages never choose scripts to load.
const Section = preload("res://client/workspaces/section.gd")
const LOCATION := "res://client/modules/"
var _sections := {}
var reason := ""


func lookup(id: String) -> Section:
	return _sections.get(id)


func register(section: Section, existing: Array = []) -> bool:
	reason = ""
	var names := section.routes()
	var pending := {}
	for id in names:
		if not id is String or id.is_empty() or id != id.validate_node_name():
			reason = "Use a valid node name for each workspace."
			return false
		if _sections.has(id) or pending.has(id) or id in existing:
			reason = "The workspace route '%s' is already in use." % id
			return false
		pending[id] = section
	if pending.is_empty():
		reason = "A workspace needs at least one route."
		return false
	_sections.merge(pending)
	return true


func discover(host, existing: Array) -> void:
	var paths := ResourceLoader.list_directory(LOCATION)
	paths.sort()
	for path in paths:
		if not path.ends_with(".gd"):
			continue
		var script := ResourceLoader.load(LOCATION + path) as GDScript
		if not script or not script.can_instantiate():
			push_error("Cannot load a built-in workspace at " + path)
			continue
		var module: Variant = script.new()
		if not module is Section:
			push_error("Expected a workspace section in " + path)
			continue
		if not register(module, existing):
			push_error(path + " • " + reason)
			continue
		module.mount.connect(host.add_page)
		module.navigate.connect(host.show_page)
		module.message.connect(host.toast)
		module.restore_previous.connect(host.read_save.bind(true))
		module.advance.connect(host.jump)
