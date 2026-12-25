extends RefCounted

const Orbit = preload("res://core/orbit.gd")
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
			# Orbital phase is exact by construction in this training encounter.
			pass
		"deliver":
			if buyer < 600 or aboard != 200:
				return "invalid_settlement"
			port += aboard
			aboard = 0
			buyer -= 600
			carrier += 600
	journal.append(action)
	return "ok"


func snapshot() -> Dictionary:
	return {"actions": journal.duplicate(), "scenario": VERSION}


static func restore(data: Variant):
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
