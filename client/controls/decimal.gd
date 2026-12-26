extends RefCounted
## Decimal syntax shared by data entry fields. Views still decide units,
## valid ranges and what to do with an empty edit. A NAN or -1 means
## invalid input, never a request to clamp to a nearby representable value.


static func nonnegative_integer(text: String) -> int:
	if not text.is_valid_int() or text.begins_with("-"):
		return -1
	# Guard the native conversion before Godot reports integer overflow.
	var digits := text.trim_prefix("+").lstrip("0")
	var limit := "9223372036854775807"
	if digits.length() > limit.length() or (digits.length() == limit.length() and digits > limit):
		return -1
	return 0 if digits.is_empty() else digits.to_int()


static func read(raw: String) -> float:
	var text := raw.strip_edges()
	# Godot 4.7 accepts unfinished exponents such as "1e-" as a float.
	var fields := text.to_lower().split("e")
	if not text.is_valid_float() or fields.size() > 2 or (fields.size() == 2 and not fields[1].is_valid_int()):
		return NAN
	var mantissa := fields[0].lstrip("+-")
	var digits := mantissa.replace(".", "").lstrip("0")
	if digits.is_empty():
		return 0.0
	# Normalize the decimal exponent before converting. An unbounded
	# exponent can wrap or warn inside String.to_float(). A small or
	# large coefficient can bring an otherwise extreme exponent in range.
	var offset := digits.length() - 1
	if mantissa.contains("."):
		offset -= mantissa.length() - mantissa.find(".") - 1
	var exponent := 0
	if fields.size() == 2:
		var magnitude := nonnegative_integer(fields[1].lstrip("+-"))
		if magnitude < 0:
			return NAN
		exponent = -magnitude if fields[1].begins_with("-") else magnitude
	# Base-ten range of nonzero binary64 values, including subnormals.
	if exponent < -324 - offset or exponent > 308 - offset:
		return NAN
	var order := exponent + offset
	var normalized := digits[0] + "." + digits.substr(1) + "e" + str(maxi(-300, order))
	var value := normalized.to_float()
	if order < -300:
		value *= pow(10.0, order + 300)
	if not is_finite(value) or value == 0.0:
		return NAN
	return -value if text.begins_with("-") else value
