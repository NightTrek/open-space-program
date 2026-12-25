extends RefCounted
## Application boundary between assembly and the independent engineering range.
## A bench revision becomes a flight only after a physical assembly resolves.
const Library = preload("res://core/drafting/library.gd")
const Runway = preload("res://core/flightline/runway.gd")
const LEGACY := "vela-workshop/1"
const VERSION := "vela-workshop/2"
var library := Library.new()
var line := Runway.new()
var reason := ""


func rollout() -> bool:
	if not line.launch(library.bench.snapshot()):
		reason = line.reason
		return false
	reason = ""
	return true


func edit_current() -> bool:
	var copy := Library.Plan.new()
	if not line.active() or not copy.restore(line.blueprint()):
		reason = "Choose a flight with a valid build record."
		return false
	if library.dirty() and not library.file(true):
		reason = library.reason
		return false
	library.bench = copy
	library.current = 0
	reason = ""
	return true


func snapshot() -> Dictionary:
	return {"schema": VERSION, "library": library.snapshot(), "line": line.snapshot()}


func restore(raw: Variant) -> bool:
	if not raw is Dictionary or raw.get("schema") not in [LEGACY, VERSION]:
		return false
	var expected := Runway.LEGACY if raw.schema == LEGACY else Runway.VERSION
	if not raw.get("line") is Dictionary or raw.line.get("schema") != expected:
		return false
	var designs := Library.new()
	var range_state := Runway.new()
	if not designs.restore(raw.get("library")) or not range_state.restore(raw.get("line")):
		return false
	library = designs
	line = range_state
	reason = ""
	return true
