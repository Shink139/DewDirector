extends SceneTree
func _initialize():
	var config = JSON.parse_string(FileAccess.get_file_as_string(OS.get_environment("STUDIO_TEST_CONFIG")))
	var loader = preload("res://map_loader.gd").new()
	loader.folders = config.folders
	for id in ["RyojiHouse","Town"]:
		var m = loader.read(config.maps[id])
		print(id," ",m.get("size")," layers ",m.get("layers",[]).size()," ",loader.issues)
		if m.is_empty() or not loader.issues.is_empty():
			quit(1)
			return
	quit()

