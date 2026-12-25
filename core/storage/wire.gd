extends RefCounted
## Lossless numeric envelope for the program's JSON trees.
## No script/object conversion, variant deserialization or resource lookup.
## Legacy saves without the envelope keep their original interpretation.
const VERSION := "vela-exact/1"
const MARKER := "$osp_wire"


class Pass:
	enum Mode { ENCODE, DECODE, LEGACY }
	var ok := true
	var scratch := PackedByteArray()
	var parents := []


	func _init() -> void:
		scratch.resize(8)


	func _reject() -> Variant:
		ok = false
		return null


	func _read_string(value: String) -> Variant:
		if not value.begins_with("~"):
			return value
		if value.begins_with("~~"):
			return value.substr(1)
		var digits := value.substr(2)
		if value.begins_with("~i"):
			if digits.length() > 20 or not digits.is_valid_int():
				return _reject()
			# Check the signed range before asking Godot to convert. Some
			# overflowing decimal strings produce a native engine error.
			var magnitude := digits.trim_prefix("-")
			var bound := "9223372036854775808" if digits.begins_with("-") else "9223372036854775807"
			if magnitude.length() > bound.length() or (magnitude.length() == bound.length() and magnitude > bound):
				return _reject()
			var n := digits.to_int()
			return n if str(n) == digits else _reject()
		if value.begins_with("~d") and digits.length() == 16 and digits[0] not in ["-", "+"]:
			if not digits.is_valid_hex_number(false) or digits != digits.to_lower():
				return _reject()
			var real := digits.hex_decode().decode_double(0)
			return real if is_finite(real) else _reject()
		return _reject()


	func visit(value: Variant, mode: Mode) -> Variant:
		match typeof(value):
			TYPE_NIL, TYPE_BOOL:
				return value
			TYPE_INT:
				if mode == Mode.DECODE:
					return _reject()
				return "~i" + str(value) if mode == Mode.ENCODE else value
			TYPE_FLOAT:
				if mode == Mode.DECODE or not is_finite(value):
					return _reject()
				if mode == Mode.LEGACY:
					return value
				scratch.encode_double(0, value)
				return "~d" + scratch.hex_encode()
			TYPE_STRING:
				if mode == Mode.DECODE:
					return _read_string(value)
				return "~" + value if mode == Mode.ENCODE and value.begins_with("~") else value
			TYPE_DICTIONARY, TYPE_ARRAY:
				for ancestor in parents:
					if is_same(value, ancestor):
						return _reject()
				parents.append(value)
				var result: Variant
				if value is Dictionary:
					result = {}
					for key in value:
						if not key is String and not key is StringName:
							return _reject()
						result[String(key)] = visit(value[key], mode)
						if not ok:
							return null
				else:
					result = []
					result.resize(value.size())
					for i in value.size():
						result[i] = visit(value[i], mode)
						if not ok:
							return null
				parents.pop_back()
				return result
		return _reject()


static func encode(snapshot: Variant) -> Variant:
	var codec := Pass.new()
	var payload = codec.visit(snapshot, Pass.Mode.ENCODE)
	return {MARKER: VERSION, "payload": payload} if codec.ok else null


static func decode(raw: Variant) -> Variant:
	var codec := Pass.new()
	if not raw is Dictionary or not raw.has(MARKER):
		return codec.visit(raw, Pass.Mode.LEGACY)
	if raw.size() != 2 or not raw.has("payload") or not raw[MARKER] is String or raw[MARKER] != VERSION:
		return null
	return codec.visit(raw.payload, Pass.Mode.DECODE)
