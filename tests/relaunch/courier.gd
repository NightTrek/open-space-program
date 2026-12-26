extends "res://tests/relaunch/cases.gd"
## Verify the selectable example, editable packet, on-disk recovery and
## rollout. Later phases fly this exact seven-part configuration.
const Workshop = preload("res://core/flightline/workshop.gd")
const Checkpoint = preload("res://client/flightline/checkpoint.gd")
const Wire = preload("res://core/storage/wire.gd")
const Review = preload("res://core/drafting/review.gd")
const PARTS := ["bunk", "veil_400", "drum", "kite", "split_160", "cask", "towline"]
const FILE := "user://relaunch-courier.json"


func _initialize() -> void:
	var range_site := Workshop.new()
	var book := range_site.library
	var before := book.bench.snapshot()
	check("example.default", book.bench.title, "Spire")
	check("example.initial", book.bench.resolved().parts[0].part_id, "pod")
	check("example.spire", book.file(), 1)
	check("example.named", book.example("courier"), true)
	var plan := book.bench
	check("example.courier", plan.title, "Courier")
	check("example.bay", plan.bay, "vertical")
	var parts: Array = plan.resolved().parts
	check("example.parts", parts.map(func(p): return p.part_id), PARTS)
	check("example.stages", parts.map(func(p): return p.stage), [0, 0, 0, 1, 1, 0, 0])
	var review := Review.inspect(plan.resolved())
	check("example.valid", review.problems, [])
	check("example.count", review.stages.size(), 2)
	check("example.upper", review.stages[1].mass_kg, 6901.0, 1e-8)
	check("example.mass", review.mass_kg, 29931.0, 1e-8)
	check("example.revision", book.file(), 2)
	var packet := plan.snapshot()
	var archive := range_site.snapshot()
	var wire = Wire.decode(JSON.parse_string(JSON.stringify(Wire.encode(archive))))
	check("example.wire", wire == archive, true)
	check("example.save", Checkpoint.write(FILE, range_site), true)
	check("example.rollout", range_site.rollout(), true)
	check("example.hardware", range_site.line.active().state.name, "Courier")
	check("example.mass_live", range_site.line.active().state.mass_kg, review.mass_kg, 1e-8)
	check("example.recalled", book.recall(1), true)
	check("example.original", book.bench.snapshot() == before, true)
	check("example.independent", range_site.line.blueprint() == packet, true)
	check("example.running", Checkpoint.write(FILE, range_site), true)
	var recovered := Workshop.new()
	check("example.restore", Checkpoint.read(FILE, recovered), true)
	check("example.live", recovered.snapshot() == range_site.snapshot(), true)
	check("example.backup", Checkpoint.read(FILE+".bak", recovered), true)
	check("example.exact", recovered.snapshot() == archive, true)
	check("example.selected", recovered.library.bench.snapshot() == packet, true)
	finish()
