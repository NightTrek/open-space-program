extends RefCounted
## Public, read-only projections of attachment loads. A transient sampler
## follows the live article and is deliberately absent from the archive.
const Craft = preload("res://core/rigid/craft.gd")
const Topology = preload("res://core/load_paths/topology.gd")
const Readings = preload("res://core/load_paths/readings.gd")
const CHANNELS := Readings.CHANNELS


static func watching(craft: Craft) -> bool:
	return craft != null and craft.recording_loads()


static func watch(craft: Craft, enabled := true) -> bool:
	return craft != null and craft.record_loads(enabled)


static func design(resolved: Dictionary, library = Craft.Catalog) -> Dictionary:
	return Topology.from_design(resolved, library)


static func view(craft: Craft) -> Dictionary:
	var capture := craft.load_observation() if craft else {}
	if not capture:
		return Topology.reject("Choose an assembled vehicle.")
	var graph := Topology.new()
	var report := graph.build(capture.rows, "off")
	if not report.ok:
		return report
	report.elapsed_s = capture.elapsed_s
	report.secured = capture.secured
	var sample: Dictionary = capture.sample
	if not sample:
		return report
	if sample.separation:
		Readings.separation(graph, capture.rows, sample.separation)
	if sample.tick < 0:
		report.source = "secured" if report.secured else "waiting"
		return report
	report.live = sample.live
	if report.live:
		report.source = "step" if sample.trace else "coast"
	else:
		report.source = "last_step"
	Readings.forces(graph, capture.rows, sample)
	return report


## Installed part numbers from the selection up to the root, inclusive.
static func path(report: Dictionary, part_id: int) -> Array[int]:
	var result: Array[int] = []
	var parents := {}
	for part in report.get("parts", []):
		parents[part.id] = part.parent_id
	var cursor := part_id
	while cursor:
		if not parents.has(cursor):
			return []
		result.append(cursor)
		var next: int = parents[cursor]
		parents.erase(cursor)
		cursor = next
	return result


## The selected component's share of each reaction at the observed
## acceleration. Add vectors from all descendants to recover a whole
## joint's wrench. Unsigned shear and bending magnitudes do not add.
static func contribution(report: Dictionary, part_id: int) -> Array[Dictionary]:
	var result: Array[Dictionary] = []
	if not report.get("available", false):
		return result
	var chain := path(report, part_id)
	if chain.size() < 2:
		return result
	var joints := {}
	for joint in report.joints:
		joints[joint.child_id] = joint
	for part in report.parts:
		if part.id != part_id:
			continue
		var term := {"demand": Craft.F.add(part.inertial_n, part.applied_n, -1.0),
			"twist": Craft.F.add(part.inertial_nm, part.moment_nm, -1.0)}
		for i in chain.size() - 1:
			var item := Readings.projection(term, part.position_m, joints[chain[i]])
			item.source_id = part_id
			result.append(item)
		break
	return result
