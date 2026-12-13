extends SceneTree
# A source PCK for testing without export templates. Only ship audited files.
func _initialize():
	var files=JSON.parse_string(FileAccess.get_file_as_string("res://tests/release_files.json"))
	var path:=ProjectSettings.globalize_path("res://../DewDirector.pck").simplify_path()
	if OS.get_cmdline_user_args().size()==1: path=OS.get_cmdline_user_args()[0]
	var pack:=PCKPacker.new()
	var err:=pack.pck_start(path)
	if err==OK:
		for rel in files:
			var source: String="res://"+rel
			if not FileAccess.file_exists(source):
				push_error(source)
				quit(1)
				return
			err=pack.add_file(source,source)
			if err!=OK: break
	if err==OK: err=pack.flush()
	if err==OK: print("PASS PCK ",files.size()," files")
	quit(err)
