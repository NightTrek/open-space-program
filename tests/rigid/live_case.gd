extends RefCounted
## Commanded flight with a real launch vehicle, then a checkpoint and
## optional physical release. Each body keeps its own 120 Hz integration.
const Craft := preload("res://core/rigid/craft.gd")
const Cases := preload("res://tests/drafting/planning_cases.gd")
const MODES := ["launch", "air", "vacuum", "cut", "stage", "idle", "parked"]
var bodies: Array[Craft] = []
var events := []
var mode: String


## Use the same lower tank and motor on every copy. The ring is on one
## collar so a live cut leaves both the pod and the powered branch.
static func module(pairs: int) -> Dictionary:
	var library := Cases.Library.new()
	var lower := library.capture_assembly("Launcher", 6)
	if not lower or not library.blank("vertical") or not library.bench.place("split_160", 0, "bottom", {"stage": 1}):
		return {}
	var options := {"mate": "port", "count": pairs, "symmetry": "radial", "gap_m": 0.6 * pairs}
	if not library.attach_assembly(lower, 1, "starboard", options):
		return {}
	var saved := library.capture_assembly("Flight module", 1)
	if not library.blank("vertical") or not library.bench.place("pod"):
		return {}
	if not library.attach_assembly(saved, 1, "bottom", {"mate": "top"}):
		return {}
	return library.bench.resolved()


func start(design: Dictionary, condition: String) -> bool:
	if not design or condition not in MODES:
		return false
	mode = condition
	var initial := {}
	if mode in ["air", "vacuum", "cut", "stage"]:
		initial = {"position_m": [0.0, 1800000.0 if mode == "vacuum" else 1615000.0, 0.0],
			"velocity_mps": [0.0, 290.0, -70.0], "angular_rps": [0.07, 0.11, -0.02]}
	var craft := Craft.new()
	if not craft.configure(design, initial):
		return false
	bodies.clear()
	events.clear()
	bodies.append(craft)
	if mode == "parked":
		return craft.command("secure")
	if mode == "idle":
		return true
	craft.stage()
	if not craft.command("throttle", 1.0):
		return false
	if mode == "launch":
		return true
	if not craft.command("pitch", 0.15) or not craft.command("roll", -0.02) or not craft.command("yaw", 0.03):
		return false
	return mode != "cut" or craft.command("cut")


func event(text: String, at: float) -> void:
	events.append([text, at])


func split() -> bool:
	var dropped := bodies[0].stage()
	if not dropped:
		return false
	bodies.append_array(dropped)
	return true


func advance(frame: int) -> bool:
	if mode in ["air", "vacuum", "stage"]:
		if not bodies.back().command("pitch", 0.14 * cos(frame * 0.17)):
			return false
	for body in bodies:
		if not body.advance(4.0 / 120.0, event):
			return false
	return true


func restore() -> bool:
	for i in bodies.size():
		var body := Craft.new()
		if not body.restore(bodies[i].snapshot()):
			return false
		bodies[i] = body
	return true


func sample() -> PackedByteArray:
	var records := []
	for body in bodies:
		records.append([body.state, body.snapshot(), body.reason])
	return var_to_bytes([records, events])
