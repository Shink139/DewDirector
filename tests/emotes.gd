extends SceneTree
const Emotes=preload("res://playback/emotes.gd")
const Player=preload("res://playback/actor_player.gd")
const Model=preload("res://event_script.gd")
const HEAD:="none/8 6/Ryoji 4 7 2 farmer 10 7 2/"
var checks:=0
var failures:=0

func check(ok: bool,title: String):
	checks+=1
	if not ok:
		printerr("FAIL ",title)
		failures+=1

func _initialize():
	run.call_deferred()

func run():
	var m=Model.new()
	var player=Player.new()
	m.scan(HEAD+"emote Ryoji 20/move Ryoji 2 0 1/end")
	player.prepare(m,"Ryoji",m.scene_layers("Demo")[0],-1,{})
	player.advance(0)
	check(player.pose().emote==0,"appear")
	player.advance(0.08)
	for i in 4:
		check(player.pose().emote==20+i and player.motion.is_empty(),"frame "+str(i))
		player.advance(0.25)
	check(player.pose().emote==3,"fade")
	player.advance(0.081)
	check(player.pose().emote==-1 and not player.motion.is_empty(),"blocking")
	m.scan(HEAD+"emote farmer 56 true/move farmer 1 0 2/end")
	player.prepare(m,"farmer",m.scene_layers("Demo")[0],-1,{})
	player.rate=2
	player.advance(0.2)
	check(player.pose().emote==57 and player.position_px.x==172,"parallel and speed")
	player.paused=true
	player.advance(2)
	check(player.pose().emote==57,"pause")
	player.paused=false
	player.advance(0.1)
	check(player.running and player.motion.is_empty(),"finish after move")
	player.advance(0.3)
	check(not player.running and player.pose().emote==-1,"clear")
	m.scan(HEAD+"emote Ryoji 99/emote Ryoji 0/emote Ryoji/end")
	player.prepare(m,"Ryoji",m.scene_layers("Demo")[0],-1,{})
	player.advance(0)
	check(not player.running and not player.warnings.is_empty(),"invalid codes")
	var ui=load("res://main.tscn").instantiate()
	root.add_child(ui)
	while not ui.ready_ui: await process_frame
	await process_frame
	ui.set_process(false)
	ui.paste_event(HEAD+"pause 500/move Ryoji 4 0 1/end","test/","Demo")
	for i in 3: await process_frame
	check(ui.view.emote_sheet!=null and ui.view.emote_sheet.get_size()==Vector2(64,256),"sheet")
	check(ui.insert_marker.get_index()==5,"before end")
	var original: String=ui.model.source
	var chip=ui.bubbles.get_child(4)
	var data={"insertion_marker":ui.insert_marker}
	check(chip._can_drop_data(Vector2.ZERO,data),"accept")
	chip._drop_data(Vector2.ZERO,data)
	check(ui.insert_marker.get_index()==4 and ui.model.source==original,"left drop leaves script unchanged")
	ui.frame_dialog("Ryoji",0)
	var d=ui.get_children().back()
	var command=d.find_children("*","OptionButton",true,false)[1]
	command.select(4)
	command.item_selected.emit(4)
	var picker=command.get_parent().get_child(command.get_index()-1)
	check(picker.visible and picker.gallery.item_count==15,"gallery")
	picker.gallery.item_selected.emit(4)
	picker.immediate.button_pressed=true
	check(picker.params.text=="20 true","heart ID")
	for i in 5: await process_frame
	if DisplayServer.get_name()!="headless" and OS.get_environment("CAPTURE_EMOTE")!="":
		await RenderingServer.frame_post_draw
		d.get_texture().get_image().save_png("user://emote-dialog.png")
	d.hide()
	d.confirmed.emit()
	await process_frame
	check(ui.model.fragment(4)=="emote Ryoji 20 true" and ui.insert_marker.get_index()==5,"insert emote and advance")
	check(ui.view.preview_emote==20 and ui.action_list.get_item_text(1).contains("爱心"),"static preview")
	ui.edit_action(false)
	d=ui.get_children().back()
	command=d.find_children("*","OptionButton",true,false)[1]
	picker=command.get_parent().get_child(command.get_index()-1)
	check(picker.code==20 and picker.immediate.button_pressed,"edit prefill")
	picker.gallery.item_selected.emit(13)
	d.hide()
	d.confirmed.emit()
	await process_frame
	check(ui.model.fragment(4)=="emote Ryoji 56 true","edit in place")
	ui.insert_preset(2)
	check(ui.model.fragment(5)=="globalFade" and ui.insert_marker.get_index()==7,"two sections")
	ui.drag_insert_marker(3)
	ui.dialogue_editor(true)
	d=ui.get_children().back()
	d.find_children("*","TextEdit",true,false)[0].text="Hi"
	d.hide()
	d.confirmed.emit()
	check(ui.model.fragment(3)=='speak Ryoji "Hi"' and ui.insert_marker.get_index()==4,"dialogue advances")
	ui.paste_event(HEAD+"move Ryoji 2 0 1/emote Ryoji 20 true/move Ryoji 2 0 1/end","test/","Demo")
	for i in 3: await process_frame
	ui.fit_map()
	ui.start_playback(4)
	ui._process(0.4)
	check(ui.view.playback_pose.emote==21,"live")
	if DisplayServer.get_name()!="headless" and OS.get_environment("CAPTURE_EMOTE")!="":
		await RenderingServer.frame_post_draw
		root.get_texture().get_image().save_png("user://emote-map.png")
	ui.stop_playback()
	ui.paste_event(HEAD+"pause 200/changeLocation Demo/warp Ryoji 4 7/end","test/","Demo")
	ui.select_scene(1)
	ui.drag_insert_marker(2)
	check(ui.move_insert_index()==5 and ui.insert_marker.get_index()==1,"map boundary")
	ui.drag_insert_marker(99)
	check(ui.move_insert_index()==6,"end boundary")
	print("Emote checks=",checks," failures=",failures)
	quit(failures)
