extends RefCounted
## Original cooperative staff and portable stores. Hours describe prior
## experience. Expertise is informational and does not gate rescue or flight.
const PROFILES := {
	"nara": {"name": "Nara Venn", "call": "Tern", "specialty": "Test pilot", "skill": "Approach",
		"body_kg": 72.0, "suit_kg": 28.0, "hours": 624,
		"bio": "Flew mail between platforms. Reads wind in the wakes of supply boats."},
	"elio": {"name": "Elio Bram", "call": "Reed", "specialty": "Rescue diver", "skill": "Recovery",
		"body_kg": 79.0, "suit_kg": 30.0, "hours": 405,
		"bio": "Rebuilt the rescue winch. Teaches sea knots to orbital crews."},
	"mira": {"name": "Mira Sen", "call": "Lark", "specialty": "Field geologist", "skill": "Survey",
		"body_kg": 64.0, "suit_kg": 27.0, "hours": 318,
		"bio": "Charts the cliffs of Skein. Tags each rock where she found it."},
	"oren": {"name": "Oren Tala", "call": "Spoke", "specialty": "Flight engineer", "skill": "Repair",
		"body_kg": 83.0, "suit_kg": 29.0, "hours": 471,
		"bio": "Maintains Loom’s airlocks. Can rebuild a latch with one hand."},
	"tavi": {"name": "Tavi Quill", "call": "Wave", "specialty": "Radio officer", "skill": "Signals",
		"body_kg": 67.0, "suit_kg": 26.0, "hours": 292,
		"bio": "Found lost skiffs off Alder. Maps radio shadows behind Vela."},
	"suri": {"name": "Suri Iden", "call": "Gull", "specialty": "Pilot trainee", "skill": "Navigation",
		"body_kg": 75.0, "suit_kg": 25.0, "hours": 18,
		"bio": "Trained on a rescue boat. Takes first watch on every new route."},
}
const STORES := {
	"kit": {"name": "Repair kit", "kg": 12.0},
	"case": {"name": "Sample case", "kg": 4.0},
	"line": {"name": "Rescue reel", "kg": 6.0},
	"meter": {"name": "Radiometer", "kg": 3.0},
}
const SUPPLY := {"oxygen_kg": 0.36, "power_j": 2160000.0, "scrubber_kg": 0.432}
const PER_SECOND := {"oxygen_kg": 0.000016, "power_j": 90.0, "scrubber_kg": 0.0000216}
const SCHEMA := "vela-crew/1"


static func initial() -> Dictionary:
	var people := PROFILES.duplicate(true)
	for id in people:
		people[id].merge({"bay": "cairn", "outside": {}, "pilot": false, "distress": false,
			"supply": SUPPLY.duplicate(), "flight_s": 0.0, "pilot_s": 0.0, "eva_s": 0.0,
			"flights": 0, "rescues": 0, "active": false, "meter_s": 0.0, "phase": "base",
			"last_port": "cairn", "took_off": false})
	var gear := STORES.duplicate(true)
	for id in gear:
		gear[id].merge({"bay": "cairn", "holder": ""})
	return {"schema": SCHEMA, "clock_s": 0.0, "revision": 0, "people": people, "gear": gear,
		"pending": {}, "closed": {}, "log": [], "monitor": false}
