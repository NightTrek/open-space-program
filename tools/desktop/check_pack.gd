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
	# A desktop sandbox should contain only the dependencies of its own
	# entry point. The legacy program and its trainer have source regressions.
	for path in ["fixtures", "core/campaign", "core/trade", "client/modules"]:
		if DirAccess.dir_exists_absolute("res://" + path):
			push_error("Unexpected campaign content in sandbox pack: " + path)
			quit(1)
			return
	var main := "res://client/sandbox/main.tscn"
	if not FileAccess.file_exists("res://project.binary") or not ResourceLoader.exists(main):
		push_error("Missing runtime project or sandbox scene")
		quit(1)
		return
	if ResourceLoader.exists("res://client/program/main.tscn"):
		push_error("Unexpected program entry point in sandbox pack")
		quit(1)
		return
	if not load(main) is PackedScene:
		push_error("Sandbox scene could not be loaded from the exported pack")
		quit(1)
		return
	print("PACK OK")
	quit(0)
