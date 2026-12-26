extends RefCounted
## Application boundary between assembly and the independent engineering range.
## A bench revision becomes a flight only after a physical assembly resolves.
const Library = preload("res://core/drafting/library.gd")
const Runway = preload("res://core/flightline/runway.gd")
const LEGACY := "vela-workshop/1"
const VERSION := "vela-workshop/2"
const COUPLED := "vela-workshop/3"
const STEERING := "vela-workshop/4"
const AIRCRAFT := "vela-workshop/5"
const SITES := "vela-workshop/6"
const PADS := "vela-workshop/7"
const SCHEMAS := {LEGACY: Runway.LEGACY, VERSION: Runway.VERSION, COUPLED: Runway.COUPLED,
	STEERING: Runway.STEERING, AIRCRAFT: Runway.AIRCRAFT, SITES: Runway.SITES, PADS: Runway.PADS}
var library := Library.new()
var line := Runway.new()
var reason := ""


func sites() -> Array[Dictionary]:
	return Runway.Origins.sites()


func launch_site() -> Dictionary:
	return line.launch_site()


func select_site(key: Variant) -> bool:
	var accepted := line.select_site(key)
	reason = line.reason
	return accepted


func place_pad(key: Variant, pad: Variant) -> bool:
	var accepted := line.place_pad(key, pad)
	reason = line.reason
	return accepted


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
	var range_state := line.snapshot()
	var schema: String = SCHEMAS.find_key(range_state.schema)
	return {"schema": schema, "library": library.snapshot(), "line": range_state}


func restore(raw: Variant) -> bool:
	if not raw is Dictionary or not SCHEMAS.has(raw.get("schema")):
		return false
	var expected: String = SCHEMAS[raw.schema]
	if not raw.get("line") is Dictionary or not raw.line.get("schema") is String or raw.line.schema != expected:
		return false
	var designs := Library.new()
	var range_state := Runway.new()
	if not designs.restore(raw.get("library")) or not range_state.restore(raw.get("line")):
		return false
	library = designs
	line = range_state
	reason = ""
	return true
