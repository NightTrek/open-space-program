extends RefCounted
## Both halls edit the same file format. Named revisions are frozen copies.
## The active workbench remains separate from the last saved revision.
const Plan = preload("res://core/drafting/plan.gd")
const Subassemblies = preload("res://core/drafting/subassemblies.gd")
const VERSION := "assembly-halls/1"
const WITH_ASSEMBLIES := "assembly-halls/2"
const EXAMPLES := {
	"dart": "Dart   /   Sounding rocket",
	"spire": "Spire   /   Two stage",
	"swift": "Swift   /   Research jet",
	"courier": "Courier   /   Skein return"
}
var bench := Plan.new()
var files := {}
var current := 0
var next := 1
var favourites := []
var reason := ""
var _shelf := Subassemblies.new()


func _init() -> void:
	example("spire")


func _fail(text: String) -> bool:
	reason = text
	return false


static func _airframe() -> Plan:
	var p := Plan.new()
	p.new_design("horizontal", "Swift")
	p.place("swift_cockpit")
	var nose := p.selected
	p.place("swift_fuselage", nose)
	var body := p.selected
	p.place("swift_engine", body)
	var nozzle := p.selected
	p.place("swift_intake", body, "starboard", {"symmetry": "mirror", "translate_m": Vector3(0, 1.15, 0)})
	p.place("swift_wing", body, "starboard", {"symmetry": "mirror", "translate_m": Vector3(0, 0.1, 0)})
	var wings := p.linked(p.selected)
	for wing in wings:
		p.place("swift_aileron", wing, "trailing", {"mate": "leading", "translate_m": Vector3(1.05, 0, 0)})
		p.place("swift_flap", wing, "trailing", {"mate": "leading", "translate_m": Vector3(-1.6, 0, 0)})
	p.place("swift_tail", nozzle, "starboard", {"symmetry": "mirror", "translate_m": Vector3(0, -0.25, 0)})
	p.place("swift_fin", nozzle, "dorsal", {"mate": "root"})
	p.place("swift_gear", nose, "ventral", {"translate_m": Vector3(0, -0.45, -0.33)})
	for x in [-1.4, 1.4]:
		p.place("swift_gear", body, "ventral", {"translate_m": Vector3(x, -0.42, 0)})
	p.select(body)
	return p


static func _rocket(staged: bool, capsule := "pod", title := "") -> Plan:
	var p := Plan.new()
	p.new_design("vertical", title if title else ("Spire" if staged else "Dart"))
	p.place(capsule)
	var head := p.selected
	p.place("veil_400", head, "top")
	p.place("drum", head)
	var tank := p.selected
	p.place("kite", tank, "bottom", {"stage": 1 if staged else 0})
	if staged:
		p.place("split_160", p.selected, "bottom", {"stage": 1})
		p.place("cask", p.selected)
		tank = p.selected
		p.place("towline", tank)
	p.select(tank)
	return p


func example(key: String) -> bool:
	if not EXAMPLES.has(key):
		return _fail("Choose a design from the library.")
	var sample: Plan
	match key:
		"swift": sample = _airframe()
		"courier": sample = _rocket(true, "bunk", "Courier")
		_: sample = _rocket(key == "spire")
	bench = Plan.new()
	if not bench.restore(sample.snapshot()):
		return _fail(bench.reason)
	current = 0
	reason = ""
	return true


func blank(bay: String) -> bool:
	if bay not in Plan.BAYS:
		return _fail("Choose a hall.")
	bench = Plan.new()
	bench.bay = bay
	bench.title = "New aircraft" if bay == "horizontal" else "New launcher"
	current = 0
	reason = ""
	return true


func visit_bay(bay: String) -> bool:
	if bay not in Plan.BAYS:
		return _fail("Choose a hall.")
	if bench.bay == bay:
		return true
	# Opening a hall from the program desk resumes its latest design.
	# Rotating a design inside the editor remains a separate undoable action.
	if dirty() and not file(true):
		return false
	var id := _latest(bay)
	return recall(id) if id else example("swift" if bay == "horizontal" else "spire")


func _latest(bay: String) -> int:
	var keys := files.keys()
	keys.reverse()
	for id in keys:
		if files[id].bay == bay:
			return id
	return 0


## Read the design visit_bay would open, without filing a draft, recalling
## a revision, touching its recency or disturbing the current edit history.
func preview_bay(bay: String) -> Dictionary:
	if bay not in Plan.BAYS:
		return {}
	if bench.bay == bay:
		return bench.snapshot()
	var id := _latest(bay)
	if id:
		return files[id].duplicate(true)
	return (_airframe() if bay == "horizontal" else _rocket(true)).snapshot()


func dirty() -> bool:
	return current == 0 or bench.snapshot() != files[current]


func file(copy := false) -> int:
	if copy or not files.has(current):
		if next == Plan.Placement.LAST_ID:
			_fail("The next design ID cannot be represented. Keep this design on the bench.")
			return 0
		current = next
		next += 1
	# Iteration order records recent activity, even when re-filing an old ID.
	files.erase(current)
	files[current] = bench.snapshot()
	reason = ""
	return current


func recall(id: int) -> bool:
	if not files.has(id) or not bench.restore(files[id]):
		return _fail("That revision is unavailable.")
	current = id
	var latest: Dictionary = files[id]
	files.erase(id)
	files[id] = latest
	reason = ""
	return true


func toggle_pin(id: String) -> bool:
	if not Plan.Catalog.all().has(id):
		return false
	if id in favourites:
		favourites.erase(id)
	else:
		favourites.append(id)
	return true


func assembly_preview(root := 0) -> Dictionary:
	return Subassemblies.preview(bench, root if root else bench.selected)


func capture_assembly(name: String, root := 0) -> int:
	var id := _shelf.capture(bench, root if root else bench.selected, name)
	reason = _shelf.reason
	return id


func assemblies() -> Array[Dictionary]:
	return _shelf.summaries()


## Detached labels and filter fields only. Resolve the selected row's
## sockets and member transforms with assembly(id) when opening it.
func assembly_index() -> Array[Dictionary]:
	return _shelf.summaries(false)


func assembly(id: int) -> Dictionary:
	return _shelf.detail(id)


func remove_assembly(id: int) -> bool:
	if not _shelf.remove(id):
		return _fail("That saved assembly is unavailable.")
	reason = ""
	return true


func propose_assembly(id: int, parent := 0, port := "bottom", options := {}) -> Plan.Placement:
	return _shelf.propose(bench, id, parent, port, options)


func attach_assembly(id: int, parent := 0, port := "bottom", options := {}) -> bool:
	var accepted := bench._complete(propose_assembly(id, parent, port, options))
	reason = bench.reason
	return accepted


func snapshot() -> Dictionary:
	var archived := []
	for id in files:
		archived.append({"id": id, "blueprint": files[id].duplicate(true)})
	var result := {"schema": VERSION, "bench": bench.snapshot(), "files": archived, "current": current,
		"serial": next, "pins": favourites.duplicate()}
	if _shelf.used():
		result.schema = WITH_ASSEMBLIES
		result.assemblies = _shelf.snapshot()
	return result


func restore(raw: Variant) -> bool:
	if not raw is Dictionary or raw.get("schema") not in [VERSION, WITH_ASSEMBLIES] or not raw.get("files") is Array:
		return false
	var shelf := Subassemblies.new()
	if raw.schema == WITH_ASSEMBLIES:
		if not shelf.restore(raw.get("assemblies")):
			return false
	elif raw.has("assemblies"):
		return false
	if not Plan._integer(raw.get("current")) or not Plan._integer(raw.get("serial")) or raw.serial == 0:
		return false
	if not raw.get("pins") is Array:
		return false
	var seen := {}
	for id in raw.pins:
		if not id is String or not Plan.Catalog.all().has(id) or seen.has(id):
			return false
		seen[id] = true
	var candidate := Plan.new()
	var library := {}
	for entry in raw.files:
		if not entry is Dictionary or not Plan._integer(entry.get("id")) or entry.id == 0 or entry.id >= raw.serial:
			return false
		if library.has(int(entry.id)) or not candidate.restore(entry.get("blueprint")):
			return false
		library[int(entry.id)] = candidate.snapshot()
	if raw.current != 0 and not library.has(int(raw.current)):
		return false
	if not candidate.restore(raw.get("bench")):
		return false
	_shelf = shelf
	bench = candidate
	files = library
	current = int(raw.current)
	next = int(raw.serial)
	favourites = raw.pins.duplicate()
	reason = ""
	return true
