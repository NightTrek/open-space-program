extends "res://tests/flightline.gd"
## A migrated checkpoint must still load after the workshop writes its current format.
const Workshop = preload("res://core/flightline/workshop.gd")
const Checkpoint = preload("res://client/flightline/checkpoint.gd")


func _legacy(source: Workshop) -> Dictionary:
	var raw := source.snapshot()
	raw.schema = "vela-workshop/1"
	raw.line.schema = "flightline/1"
	raw.line.erase("serial")
	for flight in raw.line.flights:
		flight.erase("id")
		flight.erase("burns")
		flight.erase("attitude")
	return raw


func _fixture(tag: String, raw: Dictionary) -> String:
	var path := "user://legacy-steering-" + tag + ".json"
	var file := FileAccess.open(path, FileAccess.WRITE)
	if file:
		file.store_string(JSON.stringify(Wire.encode(raw)))
		file.close()
	check(tag + ".bytes", file != null and Checkpoint.Local.read(path) == raw, true)
	return path


func _reject(tag: String, raw: Dictionary, before: Dictionary) -> void:
	var live := Workshop.new()
	check(tag + ".setup", live.restore(before), true)
	var selected = live.line.active()
	var path := _fixture(tag, raw)
	var bytes := FileAccess.get_file_as_bytes(path)
	check(tag + ".reject", Checkpoint.read(path, live), false)
	check(tag + ".vehicle", live.line.active() == selected, true)
	check(tag + ".time", live.line.clock_s, before.line.clock_s)
	var events: Array = before.line.flights[before.line.selected].events
	check(tag + ".events", live.line.current().events == events, true)
	check(tag + ".unchanged", live.snapshot() == before, true)
	check(tag + ".untouched", FileAccess.get_file_as_bytes(path) == bytes, true)


func _resume(tag: String, raw: Dictionary, original: Workshop) -> void:
	var path := _fixture(tag, raw)
	var loaded := Workshop.new()
	check(tag + ".read", Checkpoint.read(path, loaded), true)
	check(tag + ".restored", loaded.snapshot() == original.snapshot(), true)
	check(tag + ".resave", Checkpoint.write(path, loaded), true)
	check(tag + ".current", Checkpoint.Local.read(path) == original.snapshot(), true)
	var resumed := Workshop.new()
	check(tag + ".reload", Checkpoint.read(path, resumed), true)
	check(tag + ".reloaded", resumed.snapshot() == original.snapshot(), true)
	check(tag + ".advance", resumed.line.advance(0.25), true)
	check(tag + ".uninterrupted", original.line.advance(0.25), true)
	check(tag + ".same", resumed.snapshot() == original.snapshot(), true)


func _rotation(bad: Dictionary, previous: Workshop, replacement: Workshop) -> void:
	# An invalid primary must never displace the last good checkpoint.
	var path := _fixture("rotation.hold", bad)
	var backup := path + ".bak"
	check("rotation.version", previous.line.snapshot().schema, "flightline/2")
	check("rotation.seed", Checkpoint.write(backup, previous), true)
	var saved := FileAccess.get_file_as_bytes(backup)
	check("rotation.replace", Checkpoint.write(path, replacement), true)
	check("rotation.preserved", FileAccess.get_file_as_bytes(backup) == saved, true)
	var prior := Workshop.new()
	check("rotation.backup.read", Checkpoint.read(backup, prior), true)
	check("rotation.backup.same", prior.snapshot() == previous.snapshot(), true)
	var current := Workshop.new()
	check("rotation.current.read", Checkpoint.read(path, current), true)
	check("rotation.current.same", current.snapshot() == replacement.snapshot(), true)

	# A legitimate v1 primary still replaces an older backup, in its original format.
	var valid := _fixture("rotation.valid", _legacy(previous))
	var original := FileAccess.get_file_as_bytes(valid)
	check("rotation.valid.seed", Checkpoint.write(valid + ".bak", replacement), true)
	check("rotation.valid.write", Checkpoint.write(valid, replacement), true)
	check("rotation.valid.rotated", FileAccess.get_file_as_bytes(valid + ".bak") == original, true)
	var migrated := Workshop.new()
	check("rotation.valid.read", Checkpoint.read(valid + ".bak", migrated), true)
	check("rotation.valid.same", migrated.snapshot() == previous.snapshot(), true)


func _initialize() -> void:
	var fleet := Workshop.new()
	check("legacy.first", fleet.rollout(), true)
	check("legacy.guide", fleet.line.guide(150000.0), true)
	check("legacy.lift", fleet.line.advance(0.125), true)
	check("legacy.swift", fleet.library.example("swift"), true)
	check("legacy.second", fleet.rollout(), true)
	check("legacy.stage", fleet.line.command("stage"), true)
	var mixed := _legacy(fleet)
	mixed.line.flights[1].erase("pilot")
	_resume("legacy.mixed", mixed, fleet)
	var before := fleet.snapshot()

	var spire := Workshop.new()
	check("legacy.rollout", spire.rollout(), true)
	var pad := _legacy(spire)
	pad.line.flights[0].events.append({"body": 0, "time": 0.0, "kind": Line.Flight.AIM + "Hold"})
	_reject("legacy.pad", pad, before)
	_resume("legacy.manual", _legacy(spire), spire)

	# A later stage event on an unselected flight cannot release steering.
	mixed.line.selected = 0
	var tracking := {"body": 0, "time": 0.0, "kind": Line.Flight.AIM + "Track flight 1"}
	mixed.line.flights[1].events.insert(1, tracking)
	_reject("legacy.unselected", mixed, before)

	check("legacy.engage", spire.line.steer("engage", {"mode": "hold", "roll_deg": 12.0}), true)
	check("legacy.step", spire.line.advance(0.134), true)
	check("legacy.held", spire.line.control_owner(), "attitude")
	_reject("legacy.hold", _legacy(spire), before)
	var stripped := spire.snapshot()
	stripped.line.flights[0].erase("attitude")
	_reject("modern.stripped", stripped, before)
	_resume("modern.hold", spire.snapshot(), spire)

	check("legacy.cancel", spire.line.steer("cancel"), true)
	check("legacy.release", spire.line.current().events.back().kind, Line.Flight.AIM + "Released")
	check("legacy.format", spire.line.snapshot().schema, "flightline/2")
	_resume("legacy.released", _legacy(spire), spire)
	_rotation(pad, fleet, spire)
	print("DONE ", count)
	quit(1 if failed else 0)
