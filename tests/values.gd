extends SceneTree
## Measurements shared by science and radio use the same finite numeric
## vocabulary, including integer and float values from historical JSON archives.
const Values = preload("res://core/storage/values.gd")
var total := 0
var failed := false


func verify(key: String, result: bool) -> void:
	failed = failed or not result
	total += 1
	print("CASE ", JSON.stringify({"id": "VALUES." + key, "expected": true, "actual": result, "ok": result}))


func _initialize() -> void:
	verify("whole", Values.integer(120.0))
	verify("fraction", not Values.integer(0.125))
	verify("count", Values.positive_integer(1))
	verify("none", not Values.positive_integer(0))
	verify("zero", Values.nonnegative(0.0))
	verify("negative", not Values.nonnegative(-1))
	verify("finite", not Values.number(INF) and not Values.number(NAN))
	verify("bool", not Values.number(true))
	verify("type", not Values.same(false, 0))
	verify("int_float", Values.same(7.0, 7))
	var packet := {"time": 0.125, "samples": [null, 8, "storm", true]}
	var copy := packet.duplicate(true)
	verify("receipt", Values.same(packet, copy))
	copy.samples[1] = 8.0
	verify("json_roundtrip", Values.same(packet, copy))
	copy.samples[1] = 8.001
	verify("measurement", not Values.same(packet, copy))
	verify("different_keys", not Values.same(packet, {"clock": packet.time, "samples": packet.samples}))
	verify("reorder", Values.same(packet, {"samples": packet.samples, "time": packet.time}))
	verify("different_size", not Values.same(packet.samples, packet.samples.slice(1)))
	verify("nested", Values.metadata(packet))
	verify("bad_key", not Values.metadata({"samples": [{"": 7}]}))
	verify("bad_scalar", not Values.metadata({"samples": [1.0, NAN]}))
	verify("bad_reference", not Values.metadata({"payload": RefCounted.new()}))
	print("DONE ", total)
	quit(1 if failed else 0)
