extends SceneTree
const Pref=preload("res://preferences.gd")
const Runtime=preload("res://playback/event_player.gd")
var checks:=0
var fails:=0

func check(ok: bool,description: String):
	checks+=1
	if not ok:
		printerr("FAIL ",description)
		fails+=1

func _initialize():
	run.call_deferred()

func capture(name: String):
	for i in 5: await process_frame
	if "--capture" in OS.get_cmdline_user_args():
		await RenderingServer.frame_post_draw
		root.get_texture().get_image().save_png("user://"+name+".png")

func scan(panel,path: String,farmer: String):
	panel.directory.text=path
	panel.farmer_path.text=farmer
	panel.scan()
	while panel.worker.is_started(): await process_frame
	await process_frame

func run():
	if FileAccess.file_exists(Pref.FILE):
		printerr("Use an empty test user directory")
		quit(1)
		return
	var game:=OS.get_environment("STUDIO_TEST_ROOT")
	var farmer:=OS.get_environment("STUDIO_TEST_FARMER")
	var main=load("res://main.tscn")
	var ui=main.instantiate()
	root.add_child(ui)
	var panel=ui.get_child(0)
	check(panel is Pref and not ui.ready_ui and panel.done.disabled,"first launch")
	panel.language.select(1)
	panel.change_locale(1)
	check(ui.tr("网格")=="Grid","English")
	await scan(panel,game+"/missing","")
	check(panel.done.disabled and panel.found.rows[0].details.size()>0,"invalid directory")
	await scan(panel,game,game+"/missing")
	check(panel.done.disabled and not panel.found.valid,"missing required Farmer")
	var minimal:=OS.get_user_data_dir().path_join("minimal/Content")
	DirAccess.make_dir_recursive_absolute(minimal.path_join("Characters"))
	DirAccess.make_dir_recursive_absolute(minimal.path_join("TileSheets"))
	var fake:=FileAccess.open(minimal.path_join("TileSheets/emotes.png"),FileAccess.WRITE)
	fake.store_string("invalid png")
	fake.close()
	await scan(panel,minimal.get_base_dir(),farmer)
	check(panel.found.root==minimal and panel.found.valid and panel.found.images.is_empty() and panel.found.rows[2].state=="格式错误","optional invalid and parent directory")
	await scan(panel,game,farmer)
	var found=panel.found
	print("SCAN ",found.sprite_count," ",found.portrait_count," ",found.maps.size()," ",found.rows)
	check(found.valid and found.maps.has("Town") and found.catalog.has("Abigail"),"index")
	await capture("setup")
	panel.apply()
	await process_frame
	check(ui.ready_ui and ui.view.texture("builtin://farmer")!=null,"farmer")
	check(ui.view.emote_sheet!=null and ui.dialogue_panel.atlas!=null,"base textures")
	var town=ui.loader.read(ui.map_path("Town"))
	check(town.get("size")==Vector2i(130,110) and town.layers.size()==8 and ui.loader.issues.is_empty(),"Town and tilesheets")
	check(ui.profiles.has("Abigail") and ui.speaker_texture("Abigail")!=null,"portraits")
	ui.paste_event('none/8 6/Abigail 3 7 2 farmer 13 6 3/speak Abigail "保存"/pause 1000/end',"demo/","Demo")
	ui.select_actor("Abigail")
	root.size=Vector2i(1100,700)
	await capture("english")
	check(ui.workspace.size.x<=1100 and ui.workspace.size.y<=700,"English layout")
	check(ui.model.source.contains('"保存"'),"untranslated dialogue")
	var source=ui.model.source
	ui.profiles["MineCustom"]={"path":"my.png"}
	ui.config.maps["CustomMap"]="my.tmx"
	var count=ui.profiles.size()
	ui.open_settings()
	panel=ui.get_children().back()
	while panel.worker.is_started(): await process_frame
	panel.change_locale(0)
	panel.language.select(0)
	panel.grid.button_pressed=false
	panel.apply()
	await process_frame
	check(ui.tr("网格")=="网格" and not ui.view.grid,"live language and preferences")
	check(ui.model.source==source and ui.profiles.size()==count and ui.profiles.has("MineCustom") and ui.config.maps.has("CustomMap"),"unsaved edits and custom assets")
	check(not ui.state().config.has("content_root") and not ui.state().config.profiles.has("Abigail"),"isolated workspace")
	var saved_event:=FileAccess.open("user://kept.json",FileAccess.WRITE)
	saved_event.store_string(source)
	saved_event.close()
	ui.open_settings()
	panel=ui.get_children().back()
	while panel.worker.is_started(): await process_frame
	var old_settings:=FileAccess.get_file_as_string(Pref.FILE)
	panel.reset_button.pressed.emit()
	await process_frame
	check(panel.confirmation.visible,"reset requires confirmation")
	panel.confirmation.get_cancel_button().pressed.emit()
	await process_frame
	check(FileAccess.get_file_as_string(Pref.FILE)==old_settings and not panel.confirmation.visible,"cancel reset")
	panel.reset_button.pressed.emit()
	panel.confirmation.get_ok_button().pressed.emit()
	await process_frame
	panel=ui.get_children().back()
	var reset:=ConfigFile.new()
	check(reset.load(Pref.FILE)==OK and not reset.get_value("ui","initialized",true) and not reset.has_section("game"),"reset only initialization")
	check(panel.startup and panel.visible and panel.directory.text.is_empty() and panel.done.disabled and not panel.cancel.visible,"back to setup")
	check(FileAccess.get_file_as_string("user://kept.json")==source and ui.model.source==source,"kept files and unsaved data")
	await scan(panel,game,farmer)
	panel.grid.button_pressed=false
	panel.language.select(0)
	panel.apply()
	await process_frame
	check(ui.workspace.visible and ui.profiles.has("MineCustom") and ui.config.maps.has("CustomMap") and ui.model.source==source,"reconfiguration")
	ui.queue_free()
	await process_frame
	ui=main.instantiate()
	root.add_child(ui)
	for i in 500:
		if ui.ready_ui: break
		await process_frame
	check(ui.ready_ui and not ui.view.grid,"restart")
	ui.queue_free()
	await process_frame
	var cfg:=ConfigFile.new()
	cfg.load(Pref.FILE)
	cfg.set_value("game","root",game+"/missing")
	cfg.save(Pref.FILE)
	ui=main.instantiate()
	root.add_child(ui)
	panel=ui.get_child(0)
	while panel.worker.is_started(): await process_frame
	check(not ui.ready_ui and panel.done.disabled and panel.language.selected==0,"moved folder")
	ui.queue_free()
	await process_frame
	var r=Runtime.new()
	r.start("none/8 6/farmer 1 2 0/move farmer 2 0 1 true/unknown 1 2/warp farmer 6 5/pause 500/end","Demo",{})
	r.rate=4
	r.advance(1)
	check(r.wait_kind==Runtime.UNSUPPORTED and r.wait_left==1000 and r.elapsed==0,"fixed warning time")
	r.paused=true
	r.advance(4)
	check(r.wait_left==1000,"pause")
	r.paused=false
	r.advance(1)
	check(r.actors.farmer.position_px==Vector2(96,80) and r.current==6,"resumed")
	print("Setup checks=",checks," failures=",fails)
	quit(fails)
