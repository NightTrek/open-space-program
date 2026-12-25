extends SceneTree
# Fleet-boundary and storage regression tests. No player saves are read here.
const Fleet = preload("res://core/program/fleet.gd")
const Archive = preload("res://client/program/archive.gd")
var count := 0
var failed := false


func check(id: String, actual: Variant, expected: Variant) -> void:
	var ok: bool = actual == expected
	failed = failed or not ok
	count += 1
	print("CASE ", JSON.stringify({"id": "FLEET." + id, "ok": ok, "actual": actual, "expected": expected}))


func _initialize() -> void:
	var f := Fleet.new()
	var empty := f.snapshot()
	check("empty", f.restore(empty), true)
	check("add", f.add(f.draft), true)
	f.draft.name = "Renamed"
	check("distinct_draft", f.design().name, "Kestrel")
	var initial := f.snapshot()
	check("valid", f.restore(initial), true)
	for item in [
			["schema_type", "schema", 3],
			["nonnumeric_clock", "clock_s", "unknown"],
			["mixed_selection", "selected", true],
			["missing_selection", "selected", -1],
			["bad_index", "selected", 1],
			["bad_tick", "ships/0/tick", 1e20],
			["future_tick", "ships/0/tick", 4],
			["draft_overrides", "draft/target_altitude_m", "unknown"],
			["conflicting_design", "ships/0/design", "x"],
			["conflicting_payload", "plans/0/payload_kg", 909],
			["bad_event", "logbook/0/ship", 1],
			["future_event", "logbook/0/time", 1],
			["velocity_overflow", "ships/0/vertical_mps", 1e200],
			["infinite_time", "clock_s", INF]]:
		var bad := initial.duplicate(true)
		var parent = bad
		var fields := str(item[1]).split("/")
		for i in fields.size() - 1:
			parent = parent[int(fields[i])] if parent is Array else parent[fields[i]]
		parent[fields[-1]] = item[2]
		var copy := Fleet.new()
		copy.restore(initial)
		var rejected := not copy.restore(bad)
		check(item[0], rejected and copy.snapshot() == initial, true)
	var path := "user://test-fleet-%d.json" % OS.get_process_id()
	check("save", Archive.write(path, initial), true)
	check("resave", Archive.write(path, empty), true)
	check("backup", Archive.read(path + ".bak") == JSON.parse_string(JSON.stringify(initial, "", true, true)), true)
	var corrupt := FileAccess.open(path, FileAccess.WRITE)
	corrupt.store_string('{"schema":"wrong"}')
	corrupt.close()
	check("repair", Archive.write(path, empty), true)
	check("preserve", Archive.read(path + ".bak") == JSON.parse_string(JSON.stringify(initial, "", true, true)), true)
	check("invalid_write", Archive.write(path, {"schema":"wrong"}), false)
	check("preserve_primary", Archive.read(path) == JSON.parse_string(JSON.stringify(empty, "", true, true)), true)
	for suffix in ["", ".bak"]:
		DirAccess.remove_absolute(path + suffix)
	f.command("launch")
	f.advance(500.0)
	check("orbit", f.active().state.phase, "orbit")
	f.command("return")
	f.advance(4000.0)
	var last := 0.0
	var events := []
	for e in f.logbook:
		events.append(e.event)
		check("sequence%d" % events.size(), e.time >= last and e.time <= f.clock_s, true)
		last = e.time
	check("recorded_landing", events[-1], "Landed")
	check("during_jump", absf(last - f.active().state.elapsed_s) <= 1.0 / Fleet.Vehicle.HZ, true)
	check("deployment", "Deployment" in events, true)
	check("separations", events.count("Separation"), 2)
	print("DONE ", count)
	quit(1 if failed else 0)
