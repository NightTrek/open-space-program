extends "res://tests/astrodynamics/parking_preview.gd"
## Worker isolation for the sibling matrix. A stopped or obsolete job
## cannot provide a partial offer, even after publishing a complete cell.
const Survey = preload("res://core/astrodynamics/parking_survey.gd")
const REV := "demo:park:1"
const CLOCK := 10782000.0
const INVALID := Transfer.Status.INVALID_REQUEST
var polls := 0


func interrupt() -> bool:
	polls += 1
	return polls >= 12


func run() -> void:
	var actor := configure("orra", 120000.0)
	var s := actor.state
	var original := actor.snapshot()
	var drive := Trial.Drive.read(actor)
	var job := Survey.new()
	var one := PackedFloat64Array([1.0])
	check("guards.unprepared", job.search(one, one).status, INVALID)
	check("guards.self", job.prepare(s, CLOCK, "orra", 150000.0, drive, REV), false)
	check("guards.unknown", job.prepare(s, CLOCK, "no-world", 150000.0, drive, REV), false)
	check("guards.parent", job.prepare(s, CLOCK, "skein", 150000.0, drive, REV), false)
	check("guards.surface", job.prepare(s, CLOCK, "vela", 0.0, drive, REV), false)
	check("guards.sphere", job.prepare(s, CLOCK, "vela", System.sphere("vela"), drive, REV), false)
	check("guards.time", job.prepare(s, NAN, "vela", 150000.0, drive, REV), false)
	check("guards.revision", job.prepare(s, CLOCK, "vela", 150000.0, drive, ""), false)
	check("guards.budget", job.prepare(s, CLOCK, "vela", 150000.0, {"available_mps": INF}, REV), false)
	var invalid := s.duplicate(true)
	invalid.partial_tick = 1.0
	check("guards.phase", job.prepare(invalid, CLOCK, "vela", 150000.0, drive, REV), false)
	check("guards.prepare", job.prepare(s, CLOCK, "vela", 150000.0, drive, REV), true)
	check("guards.negative", job.suggest(-0.1, 3, 3).is_empty(), true)
	check("guards.columns", job.suggest(0.0, 0, 3).is_empty(), true)
	var hint := job.suggest(0.0, 2, 1)
	var waits := Survey.axis(hint.wait_s, hint.step_s, 2)
	var spans := Survey.axis(hint.duration_s, hint.stride_s, 1)
	check("guards.empty", job.search(PackedFloat64Array(), spans).status, INVALID)
	check("guards.wait", job.search(PackedFloat64Array([-0.5]), spans).status, INVALID)
	check("guards.span", job.search(waits, PackedFloat64Array([0.0])).status, INVALID)
	check("guards.overflow", job.search(waits, PackedFloat64Array([INF])).status, INVALID)
	check("guards.interrupt", job.search(waits, spans, interrupt).status, Transfer.Status.CANCELLED)
	check("guards.poll", polls, 12)
	var obsolete := job.search(waits, spans, Callable(), false, func(): return "demo:park:2")
	check("guards.old", obsolete.status, Transfer.Status.STALE)
	check("guards.old_empty", not obsolete.candidates and not obsolete.selected, true)
	var notes := []
	var update := func(item): notes.append(item)
	var cancelled := job.scan(waits, spans, func(): return not notes.is_empty(), false, Callable(), update) as Survey.Grid
	check("guards.after_one", notes.size(), 1)
	check("guards.cancel", cancelled.status, Transfer.Status.CANCELLED)
	check("guards.discard", not cancelled.selected and not cancelled.candidates and not cancelled.cells, true)
	var swap := func(_item): job.correction_fraction = 0.4
	var obsolete_course := job.scan(waits, spans, Callable(), false, Callable(), swap) as Survey.Grid
	check("guards.edit", obsolete_course.status, Transfer.Status.STALE)
	check("guards.edit_empty", not obsolete_course.cells and not obsolete_course.candidates, true)
	job.correction_fraction = 1.0
	check("guards.late", job.search(waits, spans).status, INVALID)
	job.correction_fraction = 0.5
	var clear := func(_item):
		waits.clear()
		spans.clear()
	var complete := job.scan(waits, spans, Callable(), false, Callable(), clear) as Survey.Grid
	check("guards.complete", complete.matches(REV), true)
	check("guards.snapshot", complete.cells.size(), 2)
	check("guards.ordered", complete.cells.map(func(cell): return cell.column), [1, 0])
	check("guards.foreign", job.offer(Transfer.Candidate.new(), REV).ok, false)
	check("guards.failed", job.prepare(s, CLOCK, "orra", 120000.0, drive, REV), false)
	check("guards.reset", not job.request and not job.offer(complete.selected, REV).ok, true)
	check("guards.untouched", actor.snapshot() == original, true)


func _initialize() -> void:
	run()
	print("DONE ", count)
	quit(1 if failed else 0)
