extends SceneTree


func _initialize() -> void:
	var file := FileAccess.open("res://GODOT-NOTICES.txt", FileAccess.WRITE)
	var licenses := Engine.get_license_info()
	var components := Engine.get_copyright_info()
	if file == null or licenses.is_empty() or components.is_empty():
		push_error("Cannot generate Godot license notices")
		quit(1)
		return
	file.store_line("Godot Engine " + Engine.get_version_info().string)
	file.store_line("https://godotengine.org/license/\n")
	file.store_line(Engine.get_license_text())
	file.store_line("\nComponents and copyright notices")
	for component in components:
		file.store_line("\n" + component.name)
		for part in component.parts:
			file.store_line("Files: " + ", ".join(part.files))
			for attribution in part.copyright:
				file.store_line("Copyright " + attribution)
			file.store_line("License: " + part.license)
	file.store_line("\nLicense texts")
	for id in licenses:
		file.store_line("\n" + id + "\n" + licenses[id])
	file.close()
	quit(0)
