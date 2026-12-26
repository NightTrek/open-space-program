extends RefCounted
## One actual workshop session, from the saved lower stage through a
## post-separation checkpoint. Timings and signatures belong to the caller.
const Workshop := preload("res://core/flightline/workshop.gd")
const Wire := preload("res://core/storage/wire.gd")
const Review := preload("res://core/drafting/review.gd")
const Assembly := preload("res://core/rigid/assembly.gd")
signal started
signal finished(phase: String)
signal sampled(label: String, data: Variant)
var installed := 0
var consumed := 0.0
var detached := 0
var elapsed := 0.0


func run(pairs: int, twist_rad: float) -> bool:
	var workshop := Workshop.new()
	var library := workshop.library
	var pair := library.capture_assembly("Launcher", 6)
	if not pair or not library.blank("vertical"):
		return false
	var bench := library.bench
	if not bench.place("split_160", 0, "bottom", {"stage": 1}):
		return false
	var options := {"symmetry": "radial", "count": pairs, "gap_m": 0.6 * pairs,
		"mate": "port", "twist_rad": twist_rad}
	started.emit()
	if not library.attach_assembly(pair, 1, "starboard", options):
		return false
	finished.emit("make")
	started.emit()
	var saved := library.capture_assembly("Flight module", 1)
	finished.emit("capture")
	if not saved or not library.blank("vertical") or not library.bench.place("pod"):
		return false
	var receiving := library.bench
	started.emit()
	var view := library.assembly(saved)
	finished.emit("detail")
	started.emit()
	var pending := library.propose_assembly(saved, 1, "bottom", {"mate": "top"})
	var preview := pending.preview_branch(1)
	finished.emit("preview")
	if not preview.ok:
		return false
	started.emit()
	while pending.prepare_one():
		pass
	if not receiving.apply(pending):
		return false
	finished.emit("commit")
	started.emit()
	var design := receiving.resolved()
	var stats := Review.inspect(design)
	finished.emit("estimate")
	installed = design.parts.size()
	if installed != 2 * pairs + 2 or stats.stages.size() != 2 or stats.engines != pairs:
		return false
	sampled.emit("draft", [view, preview, stats, design])
	# Isolate binding cost from the complete rollout without reusing its
	# output. Every flight and checkpoint still builds its own geometry.
	started.emit()
	var rows := Assembly.bind(Assembly.resolve(design, Review.Catalog), Review.Catalog)
	finished.emit("flight_bind")
	for id in rows:
		rows[id].erase("d")
	sampled.emit("geometry", rows)
	rows.clear()
	started.emit()
	if not workshop.rollout():
		return false
	finished.emit("launch")
	var line := workshop.line
	sampled.emit("fresh", [workshop.snapshot(), line.active().state])
	started.emit()
	if not line.command("stage") or not line.command("throttle", 1.0):
		return false
	finished.emit("start")
	started.emit()
	if not line.advance(3.75 / 120.0):
		return false
	finished.emit("ticks")
	sampled.emit("flight", line.active().state)
	started.emit()
	var fuel: Dictionary = line.active().propellants()
	finished.emit("telemetry")
	sampled.emit("telemetry", fuel)
	consumed = line.active().state.burned_kg
	if consumed <= 0.0:
		return false
	started.emit()
	var snap := workshop.snapshot()
	finished.emit("snapshot")
	started.emit()
	var text := JSON.stringify(Wire.encode(snap))
	finished.emit("encode")
	started.emit()
	var again: Variant = Wire.decode(JSON.parse_string(text))
	finished.emit("decode")
	if again != snap:
		return false
	sampled.emit("wire", text)
	var restored := Workshop.new()
	started.emit()
	if not restored.restore(again):
		return false
	finished.emit("restore")
	sampled.emit("resumed", [restored.snapshot(), restored.line.active().state])
	started.emit()
	if not restored.line.advance(0.5 / 120.0):
		return false
	finished.emit("resume")
	started.emit()
	if not restored.line.command("stage"):
		return false
	finished.emit("stage")
	if restored.line.pieces().size() != 2:
		return false
	sampled.emit("split", [restored.snapshot(), restored.line.pieces().map(func(p): return p.state)])
	started.emit()
	var checkpoint := restored.snapshot()
	var accepted := workshop.restore(checkpoint)
	finished.emit("reopen")
	if not accepted:
		return false
	sampled.emit("reopen", [workshop.snapshot(), workshop.line.pieces().map(func(p): return p.state)])
	detached = workshop.line.pieces()[1].state.parts.size()
	elapsed = workshop.line.clock_s
	return workshop.snapshot() == checkpoint
