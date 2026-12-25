extends RefCounted
## Parse editable terms without passing an integer ledger quantity through
## floats. Blank deadline or delivery fields have explicit command defaults.

const MAX_DIGITS := "9223372036854775807"


static func integer(raw: String) -> int:
	var digits := raw.strip_edges()
	if digits.is_empty() or not digits.is_valid_int() or digits[0] in ["+", "-"]:
		return -1
	var clean := digits.lstrip("0")
	if clean.length() > MAX_DIGITS.length() or (clean.length() == MAX_DIGITS.length() and clean > MAX_DIGITS):
		return -1
	return clean.to_int() if clean else 0


static func grams(raw: String) -> int:
	var parts := raw.strip_edges().split(".")
	if parts.size() > 2:
		return -1
	var whole := parts[0]
	var fraction := parts[1] if parts.size() == 2 else ""
	if (not whole and not fraction) or fraction.length() > 3:
		return -1
	if whole != whole.strip_edges() or fraction != fraction.strip_edges():
		return -1
	return integer(whole + fraction.rpad(3, "0"))


static func decimal(value: int) -> String:
	@warning_ignore("integer_division")
	var whole := str(value / 1000)
	var digits := ("%03d" % (value % 1000)).rstrip("0")
	return whole + "." + digits if digits else whole


static func kg(value: int) -> String:
	return decimal(value) + " kg"


static func cash(value: int) -> String:
	return decimal(value) + " cr"


static func quote(amount: int, rate: int) -> String:
	@warning_ignore("integer_division")
	if amount <= 0 or rate < 0 or rate > 0x7fffffffffffffff / amount:
		return "—"
	return cash(amount * rate)
