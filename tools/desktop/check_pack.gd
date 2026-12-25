extends SceneTree


func _initialize() -> void:
	if not ProjectSettings.load_resource_pack("res://game.pck"):
		push_error("Cannot mount exported PCK")
		quit(1)
		return
	for path in ["bench", "tests", "docs", "reports", "tools", "tasks", "build"]:
		if DirAccess.dir_exists_absolute("res://" + path):
			push_error("Development directory inside release pack: " + path)
			quit(1)
			return
	var fixture := FileAccess.get_file_as_string("res://fixtures/approach.json")
	if not JSON.parse_string(fixture) is Dictionary or not FileAccess.file_exists("res://project.binary"):
		push_error("Missing runtime project or approach fixture")
		quit(1)
		return
	print("PACK OK")
	quit(0)
