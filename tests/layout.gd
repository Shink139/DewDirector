extends SceneTree
func _initialize():
	run.call_deferred()

func run():
	var ui=load("res://main.tscn").instantiate()
	root.add_child(ui)
	while not ui.ready_ui: await process_frame
	await process_frame
	ui.paste_event("none/8 6/Ryoji 3 7 1 farmer 12 7 3/move Ryoji 2 0 1/emote farmer 20 true/pause 500/faceDirection Ryoji 0/speak Ryoji \"晚上好！\"/move farmer -2 0 3/pause 500/end","test/","Demo")
	ui.select_actor("Ryoji")
	for i in 4: await process_frame
	var inspector=ui.props.get_child(1)
	for dim in [Vector2i(1360,820),Vector2i(1100,700)]:
		root.size=dim
		for i in 6: await process_frame
		await RenderingServer.frame_post_draw
		print("LAYOUT ",dim," ",ui.get_child(0).size," ",ui.view.size)
		if "--capture" in OS.get_cmdline_user_args():
			root.get_texture().get_image().save_png("user://layout-%d.png"%dim.x)
		assert(ui.get_child(0).size.x<=dim.x and ui.get_child(0).size.y<=dim.y)
		assert(ui.view.origin.x>=0 and ui.view.origin.y>=0)
		assert(ui.view.size.x>480 and ui.view.size.y>250)
		assert(ui.playback_stop.is_visible_in_tree() and ui.actors.is_visible_in_tree())
		inspector.current_tab=1
		for settle in 4: await process_frame
		assert(not ui.playback_stop.is_visible_in_tree())
		inspector.current_tab=0
	var toolbar=ui.event_controls
	var toggles:=0
	for control in toolbar.get_children():
		if control is Button and control.text in ["播放设置","日志"]:
			toggles+=1
			if control is CheckBox: control.button_pressed=true
			else: control.pressed.emit()
	assert(toggles==2)
	for i in 5: await process_frame
	assert(toolbar.settings.is_visible_in_tree() and toolbar.log_panel.visible)
	assert(ui.get_child(0).size.y<=root.size.y)
	ui.select_actor("@camera")
	await process_frame
	ui.select_actor("Ryoji")
	for i in 4: await process_frame
	assert(ui.action_list.is_visible_in_tree())
	print("PASS layout and inspector tabs")
	quit()
