extends "res://tests/rigid.gd"
## The restraint holds a pose. Gear controls can change after engagement.
const Workshop = preload("res://core/flightline/workshop.gd")
const Checkpoint = preload("res://client/flightline/checkpoint.gd")


func _initialize() -> void:
	var slot := "user://restraint-%d-%d.json" % [OS.get_process_id(), Time.get_ticks_usec()]
	check("gear.fresh", FileAccess.file_exists(slot) or FileAccess.file_exists(slot + ".bak")
		or FileAccess.file_exists(slot + ".tmp"), false)
	if failed:
		quit(1)
		return
	_swift(slot)
	_caster(slot, false)
	_caster(slot, true)
	_legacy_stowed()
	for suffix in ["", ".bak", ".tmp"]:
		var path := ProjectSettings.globalize_path(slot + suffix)
		check("gear.cleanup" + suffix, not FileAccess.file_exists(path) or DirAccess.remove_absolute(path) == OK, true)
	print("DONE ", count)
	quit(1 if failed else 0)


func _swift(slot: String) -> void:
	var shop := Workshop.new()
	var line := shop.line
	check("gear.swift", shop.library.example("swift") and shop.rollout() and line.advance(1.0), true)
	if not line.active():
		return
	var s: Dictionary = line.active().state
	check("gear.tires", [s.tick, s.contact_count], [120, 3])
	check("gear.secure", line.command("secure"), true)
	var deployed := shop.snapshot()
	check("gear.first", Checkpoint.write(slot, shop), true)
	var anchor: Dictionary = s.anchor.duplicate(true)
	check("gear.retract", line.command("gear", 0.0) and s.secured and s.anchor == anchor, true)
	var saved := shop.snapshot()
	var wrote := Checkpoint.write(slot, shop)
	check("gear.stowed", wrote, true)
	var loaded := Workshop.new()
	check("gear.previous", Checkpoint.read(slot + ".bak" if wrote else slot, loaded) and loaded.snapshot() == deployed, true)
	var swapped := saved.duplicate(true)
	swapped.line.flights[0].blueprint = Workshop.new().library.bench.snapshot()
	check("gear.design", not loaded.restore(swapped) and loaded.snapshot() == deployed, true)
	check("gear.reload", Checkpoint.read(slot, loaded) and loaded.snapshot() == saved, true)
	check("gear.wait", line.advance(1.0) and loaded.line.advance(1.0) and loaded.snapshot() == shop.snapshot(), true)
	var raised: Dictionary = line.active().snapshot()
	raised.position_m[1] += 2.0
	raised.anchor.p = raised.position_m.duplicate()
	check("gear.above_tires", Craft.new().restore(raised), false)
	check("gear.extend", line.command("gear", 1.0) and s.secured and s.anchor == anchor and Checkpoint.write(slot, shop), true)
	check("gear.free", line.command("gear", 0.0) and line.command("release") and not s.secured, true)
	check("gear.unreachable", line.command("secure"), false)


func _caster(slot: String, staging: bool) -> void:
	var key := "gear.stage." if staging else "gear.single."
	var shop := Workshop.new()
	var line := shop.line
	check(key + "bench", shop.library.blank("vertical"), true)
	var b := shop.library.bench
	check(key + "caster", b.place("caster"), true)
	if staging:
		check(key + "assembly", b.place("split_160", 1) and b.place("pod", 2), true)
	check(key + "launch", shop.rollout() and line.advance(1.0), true)
	if not line.active():
		return
	check(key + "contact", line.active().state.contact_count, 4 if staging else 1)
	check(key + "held", line.command("secure") and line.command("gear", 0.0) and line.active().state.secured, true)
	if staging:
		check(key + "release", line.command("stage") and line.advance(0.1), true)
		var s: Dictionary = line.active().state
		check(key + "separated", s.tick == 132 and s.contact_count == 0 and s.altitude_m > 0.0 and not s.secured, true)
		var before := shop.snapshot()
		check(key + "airborne", line.command("secure"), false)
		check(key + "atomic", shop.snapshot() == before, true)
	check(key + "wait", line.advance(1.0), true)
	var loaded := Workshop.new()
	check(key + "save", Checkpoint.write(slot, shop) and Checkpoint.read(slot, loaded), true)
	check(key + "stable", loaded.snapshot() == shop.snapshot(), true)
	check(key + "continued", loaded.line.active() != null and loaded.line.active().state.secured == (not staging), true)
	check(key + "deploy", loaded.line.command("gear", 1.0) and Checkpoint.write(slot, loaded), true)


func _legacy_stowed() -> void:
	# Before the fix, a lone retracted wheel could engage at rest in air.
	# Recreate its old record without using the command under test.
	var craft := Craft.new()
	var pose := {"position_m": [0.0, R + 10.0, 0.0], "environment": {"rotation_rps": Frame.ZERO}}
	check("gear.legacy.start", craft.configure({"parts": [part(1, "caster")]}, pose)
		and craft.command("gear", 0.0), true)
	var old := craft.snapshot()
	old.secured = true
	old.anchor = {"tick": 0, "p": old.position_m, "q": old.attitude_q,
		"impulse_ns": Frame.ZERO, "angular_nms": Frame.ZERO}
	check("gear.legacy.restore", craft.restore(old) and craft.state.secured, true)
	var invalid := old.duplicate(true)
	invalid.anchor.tick = 1
	check("gear.legacy.future", not craft.restore(invalid) and craft.state.secured, true)
	check("gear.legacy.release", craft.command("release") and not craft.state.secured, true)
	check("gear.legacy.reengage", craft.command("secure"), false)
