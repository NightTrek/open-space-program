extends RefCounted
## Portable values for measured samples and receipts. Historical JSON treats
## 1 and 1.0 alike. A boolean or a numeric string is not a measurement.


static func number(value: Variant) -> bool:
	return (value is float or value is int) and is_finite(value)


static func nonnegative(value: Variant) -> bool:
	return number(value) and value >= 0.0


static func integer(value: Variant) -> bool:
	return number(value) and int(value) == value


static func positive_integer(value: Variant) -> bool:
	return integer(value) and value > 0


static func text(value: Variant) -> bool:
	return value is String and not value.is_empty()


static func metadata(value: Variant) -> bool:
	if value == null or value is bool or value is String or number(value):
		return true
	if value is Dictionary:
		for key in value:
			if not text(key) or not metadata(value[key]):
				return false
		return true
	if value is Array:
		for item in value:
			if not metadata(item):
				return false
		return true
	return false


static func same(a: Variant, b: Variant) -> bool:
	if number(a):
		return number(b) and a == b
	if typeof(a) != typeof(b):
		return false
	if a is Dictionary or a is Array:
		if a.size() != b.size():
			return false
		for k in (a.keys() if a is Dictionary else range(a.size())):
			if (a is Dictionary and not b.has(k)) or not same(a[k], b[k]):
				return false
		return true
	return a == b
