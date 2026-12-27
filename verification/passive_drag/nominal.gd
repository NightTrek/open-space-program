extends SceneTree
## Compare stock flight histories in two checkouts on the same machine.
const Library = preload("res://core/drafting/library.gd")
const Runway = preload("res://core/flightline/runway.gd")
const Wire = preload("res://core/storage/wire.gd")


func _run(model: String, trial: int) -> bool:
	var line := Runway.new()
	var library := Library.new()
	if not library.example(model) or not line.launch(library.bench.snapshot()):
		return false
	if not line.command("stage") or not line.command("throttle", 1.0):
		return false
	var stamps := []
	var elapsed := 0
	for epoch in range(1, 11):
		var start := Time.get_ticks_usec()
		if not line.advance(1.0):
			return false
		elapsed += Time.get_ticks_usec() - start
		var wire := JSON.stringify(Wire.encode(line.snapshot()), "", true)
		stamps.append(wire.sha256_text())
	print("NOMINAL ", JSON.stringify({"model": model, "trial": trial,
		"microseconds": elapsed, "snapshots": stamps, "tick": line.active().state.tick}))
	return true


func _initialize() -> void:
	for trial in 3:
		for model in ["spire", "swift"]:
			if not _run(model, trial):
				printerr("Unable to fly ", model, " on attempt ", trial)
				quit(1)
				return
	quit()
