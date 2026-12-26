extends RefCounted
## Compact labels draw one row even if a design name contains mandatory
## Unicode breaks. The model and the editable field keep the original text.


static func single_line(value: String) -> String:
	return value.replace("\r\n", " ").replace("\r", " ").replace("\n", " ") \
		.replace("\u000b", " ").replace("\u000c", " ").replace("\u0085", " ") \
		.replace("\u2028", " ").replace("\u2029", " ")
