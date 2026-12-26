extends SceneTree
## The destination order and key map depend on the navigation tree alone.
const Frames = preload("res://core/astrodynamics/navigation_frames.gd")
const Destinations = preload("res://core/astrodynamics/destinations.gd")
const DATE := {"scale": "test seconds", "epoch": "synthetic origin"}
var count := 0
var failed := false
var sampled := 0


func check(name: String, actual: Variant, expected: Variant) -> void:
	var ok: bool = actual == expected
	failed = failed or not ok
	count += 1
	print("CASE ", JSON.stringify({"id": "DESTINATIONS." + name, "ok": ok, "actual": actual, "expected": expected}))


func _initialize() -> void:
	_vela()
	_alternate()
	_roots()
	_invalid()
	_depth()
	_breadth()
	check("providers.unused", sampled, 0)
	print("DONE ", count)
	quit(1 if failed else 0)


func _sample(_epoch: float) -> Dictionary:
	sampled += 1
	return {}


func _body(parent: String) -> Dictionary:
	var record := {"mu": 5.0, "radius_m": 2.0, "parent": parent}
	if parent:
		record.local = _sample
	return record


func _round_trip(menu: Destinations, frames: Frames.Context) -> bool:
	var ids := menu.ids()
	var keys := menu.keys()
	if ids.size() != keys.size() or ids.get_typed_builtin() != TYPE_STRING:
		return false
	for i in ids.size():
		var body := keys[i]
		if not body.get("body_id") is String or not body.get("version") is int or not body.get("system_id") is String:
			return false
		if body != frames.key(ids[i]) or menu.key(ids[i]) != body or menu.id(body) != ids[i]:
			return false
		if not menu.has(ids[i]) or not menu.label(ids[i]):
			return false
	return true


func _vela() -> void:
	var frames := Frames.vela()
	var menu := Destinations.new(frames, Frames.Origins.HOME)
	check("projection", menu.ok, true)
	check("vela.reason", menu.reason, "")
	check("vela.home", menu.home_id, "vela")
	check("vela.root", menu.root_id, "star")
	check("vela.order", menu.ids(), ["vela", "skein", "orra", "star"])
	check("vela.labels", menu.ids().map(menu.label), ["Vela", "Skein", "Orra", "Star"])
	check("vela.default_home", menu.suggested("vela"), "skein")
	check("vela.default_child", menu.suggested("skein"), "vela")
	check("vela.default_neighbor", menu.suggested("orra"), "vela")
	check("vela.default_root", menu.suggested("star"), "vela")
	check("vela.unmapped", menu.suggested("local"), "vela")
	check("vela.keys", _round_trip(menu, frames), true)
	var remote := Destinations.new(frames, frames.key("orra"))
	check("vela.no_child", remote.suggested("orra"), "orra")
	check("vela.other_home", remote.ids(), ["orra", "vela", "skein", "star"])
	check("vela.same_context", menu.suggested("vela"), "skein")
	check("vela.root_order", frames.children(frames.root()), [frames.key("orra"), frames.key("vela")])


func _alternate() -> void:
	# A deliberately scrambled hierarchy with a grandchild as home.
	var definitions := {"tail": _body("station"), "peer-0": _body("shelter"), "outer": _body("01"),
		"@center": _body(""), "1": _body("shelter"), "elsewhere": _body("@center"),
		"peer-1": _body("elsewhere"), "station": _body("@center"), "dock": _body("station"),
		"0": _body("@center"), "craft": _body("0"), "01": _body("shelter")}
	definitions.shelter = _body("station")
	var frames := Frames.create("lab", 7.0, DATE, definitions)
	var home: Dictionary = JSON.parse_string(JSON.stringify(frames.key("shelter")))
	var menu := Destinations.new(frames, home)
	var expected := ["shelter", "01", "outer", "1", "peer-0", "0", "craft", "elsewhere",
		"peer-1", "station", "dock", "tail", "@center"]
	check("new.valid", menu.ok, true)
	check("new.home", menu.home_id, "shelter")
	check("new.root", menu.root_id, "@center")
	check("new.order", menu.ids(), expected)
	check("new.first_child", menu.suggested("shelter"), "01")
	check("new.remote", menu.suggested("peer-1"), "shelter")
	check("new.key_map", _round_trip(menu, frames), true)
	check("new.unbounded", frames.bounds(menu.key("0")), {})
	check("new.numeric", menu.key("0"), {"system_id": "lab", "version": 7, "body_id": "0"})
	check("new.leading_zero", menu.key("01") != menu.key("1"), true)
	check("new.peer_name", menu.key("peer-0"), frames.key("peer-0"))
	check("new.peer_id", menu.id(frames.key("peer-0")), "peer-0")
	var metadata := ["peer-0", 0, "0", 1, "01"]
	check("new.row_kinds", metadata.map(menu.has), [true, false, true, false, true])
	check("new.row_keys", metadata.map(menu.key), [frames.key("peer-0"), {}, frames.key("0"), {}, frames.key("01")])
	check("new.json", menu.id(JSON.parse_string(JSON.stringify(menu.key("01")))), "01")
	var accepted := []
	for value in [0, 1, 0.0, false, null, {}, [], "unknown", "peer-2"]:
		if menu.has(value) or menu.key(value) or menu.label(value):
			accepted.append(value)
	check("new.non_body_rows", accepted, [])
	var reversed := {}
	var names := definitions.keys()
	names.reverse()
	for name in names:
		reversed[name] = definitions[name]
	var different := Frames.create("lab", 8, DATE, reversed)
	var other := Destinations.new(different, different.key("shelter"))
	check("new.insertion_order", other.ids(), expected)
	check("new.other_edition", menu.id(other.key("peer-0")), "")
	check("new.edition", other.key("peer-0").version, 8)
	home.clear()
	definitions.clear()
	var local := menu.ids()
	local.reverse()
	local.clear()
	var keys := menu.keys()
	keys[0].body_id = "unrelated"
	keys.clear()
	var peer := menu.key("peer-0")
	peer.version = 100
	peer.body_id = "1"
	check("copies.order", menu.ids(), expected)
	check("copies.home", menu.home_id, "shelter")
	check("copies.suggestion", menu.suggested(menu.home_id), "01")
	check("copies.keys", menu.keys()[0], frames.key("shelter"))
	check("copies.metadata", menu.key("peer-0"), frames.key("peer-0"))
	check("copies.pristine", _round_trip(menu, frames), true)


func _roots() -> void:
	var alone := Frames.create("solo", 1, DATE, {"center": _body("")})
	var menu := Destinations.new(alone, alone.root())
	check("root.solo", menu.ids(), ["center"])
	check("root.solo_suggestion", menu.suggested("center"), "center")
	check("root.solo_map", _round_trip(menu, alone), true)
	var frames := Frames.create("paired", 4, DATE, {"east": _body("unit"), "west": _body("unit"),
		"unit": _body(""), "child": _body("east")})
	menu = Destinations.new(frames, frames.root())
	check("root.home_first", menu.ids(), ["unit", "east", "child", "west"])
	check("root.first_child", menu.suggested("unit"), "east")
	check("root.child", menu.suggested("child"), "unit")
	check("root.map", _round_trip(menu, frames), true)


func _empty(menu: Destinations) -> bool:
	return not menu.ok and not menu.reason.is_empty() and not menu.home_id and not menu.root_id \
		and menu.ids().is_empty() and menu.keys().is_empty() and not menu.has("north") \
		and menu.key("north").is_empty() and not menu.suggested("north") and not menu.label("north")


func _invalid() -> void:
	var frames := Frames.create("split", 4, DATE, {"north": _body(""), "south": _body("")})
	var home := {"system_id": "split", "version": 4, "body_id": "north"}
	var menu := Destinations.new(frames, home)
	check("bad.multiple", frames.ok, false)
	check("bad.context", _empty(menu), true)
	check("bad.preserved", menu.reason, frames.reason)
	check("bad.unmapped", menu.id(home), "")
	check("bad.null", _empty(Destinations.new(null, home)), true)
	var missing := Frames.create("split", 4, DATE, {"north": _body("south"), "south": _body("north")})
	var rejected := Destinations.new(missing, home)
	check("bad.no_root", _empty(rejected) and rejected.reason == missing.reason, true)
	frames = Frames.create("split", 4, DATE, {"north": _body("")})
	menu = Destinations.new(frames, home)
	var accepted := []
	for bad in [{}, home.merged({"version": 5}, true), home.merged({"version": true}, true),
			home.merged({"system_id": "another"}, true), home.merged({"body_id": "south"}, true),
			home.merged({"body_id": 0}, true), home.merged({"radius_m": 2.0})]:
		if not _empty(Destinations.new(frames, bad)) or menu.id(bad):
			accepted.append(bad)
	check("bad.identities", accepted, [])


func _depth() -> void:
	var definitions := {}
	var chain: Array[String] = []
	for i in 4097:
		var name := "level-" + str(i)
		definitions[name] = _body(chain.back() if chain else "")
		chain.append(name)
	var frames := Frames.create("deep", 2, DATE, definitions)
	var menu := Destinations.new(frames, frames.key(chain[1024]))
	var expected := chain.slice(1024)
	expected.append_array(chain.slice(1, 1024))
	expected.append(chain[0])
	check("deep.ok", menu.ok, true)
	check("deep.size", menu.ids().size(), chain.size())
	check("deep.preorder", menu.ids() == expected, true)
	check("deep.first", menu.suggested(menu.home_id), chain[1025])
	check("deep.mapping", _round_trip(menu, frames), true)


func _breadth() -> void:
	var definitions := {"center": _body(""), "hub": _body("center")}
	for i in 513:
		definitions["unit-%03d" % (512-i)] = _body("hub")
	var frames := Frames.create("wide", 0, DATE, definitions)
	var menu := Destinations.new(frames, frames.key("hub"))
	var ids := menu.ids()
	check("wide.count", ids.size(), definitions.size())
	check("wide.first", menu.suggested("hub"), "unit-000")
	check("wide.last", ids[-2], "unit-512")
	check("wide.root", ids[-1], "center")
	check("wide.mapping", _round_trip(menu, frames), true)
