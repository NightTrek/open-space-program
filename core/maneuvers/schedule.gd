extends RefCounted
## A draft can be revised or undone. Ignition consumes the current draft
## history, so an undo cannot recreate a maneuver that has already flown.
const F = preload("res://core/rigid/frame.gd")
const FIELDS := ["epoch_s", "forward_mps", "outward_mps", "normal_mps"]
const LIMIT := 0x7fffffffffffffff
var nodes := []
var previous := []
var next := 1


static func valid(item: Variant, hz: int, named := false) -> bool:
	if not item is Dictionary or item.size() != FIELDS.size() + int(named):
		return false
	if named and (not item.get("id") is String or item.id.is_empty()):
		return false
	for field in FIELDS:
		if not F.number(item.get(field)):
			return false
	return item.epoch_s >= 0 and item.epoch_s * float(hz) < 9223372036854775808.0 \
		and is_finite(F.norm([item.forward_mps, item.outward_mps, item.normal_mps]))


static func sequence(id: String) -> int:
	var token := id.trim_prefix("node-")
	if not id.begins_with("node-") or not token.is_valid_int() or token.begins_with("-") or token.begins_with("+"):
		return -1
	var max_token := str(LIMIT)
	if token.length() > max_token.length() or (token.length() == max_token.length() and token > max_token):
		return -1
	var number := token.to_int()
	return number if id == "node-" + str(number) and number > 0 else -1


static func earlier(a: Dictionary, b: Dictionary) -> bool:
	if a.epoch_s != b.epoch_s:
		return a.epoch_s < b.epoch_s
	return sequence(a.id) < sequence(b.id)


static func ordered(proposed: Variant, hz: int, counter: int) -> bool:
	if not proposed is Array:
		return false
	var seen := {}
	var last := {}
	for item in proposed:
		if not valid(item, hz, true) or seen.has(item.id):
			return false
		var number := sequence(item.id)
		if number <= 0 or number >= counter or (last and earlier(item, last)):
			return false
		seen[item.id] = true
		last = item
	return true


func revise(action: String, args: Dictionary, hz: int) -> String:
	if action == "undo":
		if previous.is_empty() or not args.is_empty():
			return "No draft change to undo."
		nodes = previous.pop_back()
		return ""
	var updated := nodes.duplicate()
	var counter := next
	var additions := []
	match action:
		"add": additions = [args]
		"replace":
			if args.size() != 1 or not args.get("nodes") is Array:
				return "Provide a list of maneuvers."
			updated = []
			additions = args.nodes
		"clear":
			if args:
				return "Clear does not accept maneuver data."
			updated = []
		"edit", "remove":
			if not args.get("id") is String:
				return "Select a maneuver first."
			var index := updated.find_custom(func(n): return n.id == args.id)
			if index < 0:
				return "That maneuver is no longer scheduled."
			if action == "remove" and args.size() == 1:
				updated.remove_at(index)
			elif action == "edit" and valid(args, hz, true):
				updated[index] = args.duplicate()
			else:
				return "Check the selected maneuver, epoch and three components."
		_: return "Unknown maneuver request."
	for entry in additions:
		if not entry is Dictionary or not valid(entry, hz, action == "replace" and entry.has("id")):
			return "Use finite components and a nonnegative representable epoch."
		if counter == LIMIT:
			return "Maneuver identifiers exhausted."
		var row: Dictionary = entry.duplicate()
		row.id = "node-" + str(counter)
		counter += 1
		updated.append(row)
	updated.sort_custom(earlier)
	if updated != nodes:
		previous.append(nodes)
		nodes = updated
		next = counter
	return ""
