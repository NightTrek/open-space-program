extends RefCounted

const Orbit = preload("res://core/orbit.gd")
const Approach = preload("res://core/approach.gd")
const Capture = preload("res://core/capture.gd")
const PILOT := "manual-berth/1"
# Fixed-duration pilot commands at 120 Hz. Acceleration points toward the port.
const INPUTS := {
	"Entry": [55800, 0.0], "Trim": [1440, -0.1], "Glide": [7500, 0.0],
	"Cruise": [58800, 0.0], "Drift": [1200, 0.0],
	"Turn": [4800, 0.1], "Brake": [2400, -0.1],
	"In": [120, 0.1], "Out": [120, -0.1],
	"Retreat": [4800, -0.1], "Settle": [238, 0.0], "Tick": [1, 0.0],
}
var flight := {}
var commands := []

const VERSION := "first-freight/1"
const STEPS := ["load", "depart", "coast", "match", "dock", "deliver"]
const MU := 2.4e13
const INNER := 1800000.0
const OUTER := 2400000.0
const DRY := 1300.0
const EXHAUST := 3200.0
const RESERVE := 20.0

var plan := Orbit.transfer(MU, INNER, OUTER)
var journal: Array = []
var fuel := 300.0
var depot := 200
var aboard := 0
var port := 0
var elapsed := 0.0
var buyer := 600
var carrier := 0


func next_action() -> String:
	return STEPS[journal.size()] if journal.size() < STEPS.size() else "complete"


func mass() -> float:
	return DRY + fuel + aboard


func apply(action: String) -> String:
	if action != next_action() or action == "complete":
		return "wrong_phase"
	match action:
		"load":
			if depot < 200:
				return "stock_short"
			depot -= 200
			aboard += 200
		"depart", "match":
			var dv: float = plan.departure if action == "depart" else plan.arrival
			var required: float = dv + plan.arrival if action == "depart" else dv
			if fuel - Orbit.fuel_kg(mass(), required, EXHAUST) < RESERVE:
				return "reserve_low"
			fuel -= Orbit.fuel_kg(mass(), dv, EXHAUST)
		"coast":
			elapsed += plan.seconds
		"dock":
			if not flight.is_empty() and not flight.locked:
				return "capture_required"
		"deliver":
			if buyer < 600 or aboard != 200:
				return "invalid_settlement"
			port += aboard
			aboard = 0
			buyer -= 600
			carrier += 600
	journal.append(action)
	return "ok"


func begin_pilot() -> void:
	if not journal.is_empty():
		return
	for action in STEPS.slice(0, 4):
		apply(action)
	flight = JSON.parse_string(FileAccess.get_file_as_string("res://fixtures/approach.json"))
	flight.tick = 0
	flight.dwell_ticks = 0


func fly(command: String) -> bool:
	if flight.is_empty() or flight.locked or not INPUTS.has(command):
		return false
	if command == "Settle" and flight.dwell_ticks == 0:
		return false
	if flight.dwell_ticks > 0 and command not in ["Settle", "Tick", "Retreat"]:
		return false
	commands.append(command)
	var abort := command == "Retreat"
	var input := {"axial_mps2": INPUTS[command][1]}
	var was_free: bool = flight.dwell_ticks == 0
	var remaining: int = INPUTS[command][0]
	while remaining > 0:
		var span := _free_ticks(remaining, input.axial_mps2)
		remaining -= span
		flight = Approach.step(flight, input, span)
		flight = Capture.step(flight, abort)
		if flight.locked:
			apply("dock")
			break
		if was_free and flight.dwell_ticks > 0:
			break
	elapsed = plan.seconds + flight.tick / 120.0
	return true


func _free_ticks(remaining: int, acceleration: float) -> int:
	# The old fixed-axis trainer has no transverse acceleration. Bound
	# travel by current speed plus all acceleration in the closing direction.
	# Near the capture envelope every tick is still evaluated individually.
	if flight.dwell_ticks or not flight.has("axial_mps"):
		return 1
	var speed := sqrt(flight.axial_mps ** 2 + flight.lateral_mps[0] ** 2 + flight.lateral_mps[1] ** 2)
	var room: float = flight.range_m - Capture.RANGE_M
	if room <= 0.0:
		return 1
	var duration := remaining * Approach.DT
	while remaining > 1 and (speed + 0.5 * absf(acceleration) * duration) * duration >= room:
		remaining = remaining >> 1
		duration = remaining * Approach.DT
	return remaining


func snapshot() -> Dictionary:
	if not flight.is_empty():
		return {"scenario": PILOT, "commands": commands.duplicate(), "paid": carrier == 600}
	return {"actions": journal.duplicate(), "scenario": VERSION}


static func restore(data: Variant):
	if data is Dictionary and data.get("scenario") == PILOT:
		var sequence: Variant = data.get("commands")
		if data.size() != 3 or not data.get("paid") is bool or not sequence is Array:
			return null
		var pilot = load("res://core/mission.gd").new()
		pilot.begin_pilot()
		for command in sequence:
			if not command is String or not pilot.fly(command):
				return null
		if data.paid and pilot.apply("deliver") != "ok":
			return null
		return pilot
	if not data is Dictionary or data.size() != 2 or data.get("scenario") != VERSION:
		return null
	var actions: Variant = data.get("actions")
	if not actions is Array or actions.size() > STEPS.size():
		return null
	var candidate = load("res://core/mission.gd").new()
	for action in actions:
		if not action is String or candidate.apply(action) != "ok":
			return null
	return candidate
