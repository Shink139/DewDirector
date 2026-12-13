extends SceneTree
var ui
var checks:=0
var failures:=0

func check(ok: bool, title: String):
	checks+=1
	if not ok:
		failures+=1
		printerr("FAIL ",title)

func _initialize():
	run.call_deferred()

func move_to(p: Vector2i):
	ui.move_button.set_pressed_no_signal(true)
	ui.move_button.pressed.emit()
	ui.view.target_clicked.emit(p)

func run():
	ui=load("res://main.tscn").instantiate()
	root.add_child(ui)
	while not ui.ready_ui: await process_frame
	await process_frame
	ui.paste_event("none/follow/Ryoji 2 9 2 farmer 1 2 2/end","test/","Demo")
	var v=ui.view
	for p in [Vector2i(6,9),Vector2i(6,5),Vector2i(10,5)]:
		move_to(p)
		check(v.actors.Ryoji.p==p and v.active_section==v.route.back().j,"append "+str(p))
		await process_frame
	check(ui.model.source.ends_with("/move Ryoji 4 0 1/move Ryoji 0 -4 0/move Ryoji 4 0 1/end"),"relative script")
	ui.action_list.item_selected.emit(0)
	check(v.actors.Ryoji.p==Vector2i(2,9) and v.actors.Ryoji.dir==2,"initial")
	var e:=InputEventMouseButton.new()
	e.button_index=MOUSE_BUTTON_LEFT
	e.pressed=true
	e.position=v.route_nodes()[1].badge
	v._gui_input(e)
	check(v.actors.Ryoji.p==Vector2i(6,5) and v.actors.Ryoji.dir==0 and v.active_section==4,"node")
	ui.action_list.item_selected.emit(1)
	ui.edit_action(false)
	var dialog=ui.get_children().back()
	dialog.find_children("*","TextEdit",true,false)[0].text="move Ryoji 2 0 1"
	dialog.hide()
	dialog.confirmed.emit()
	await process_frame
	var ends: Array=[Vector2i(4,9),Vector2i(4,5),Vector2i(8,5)]
	for i in ends.size():
		ui.action_list.item_selected.emit(i+1)
		check(v.actors.Ryoji.p==ends[i] and v.route_nodes()[i].point==v.tile_center(ends[i]) and ui.action_list.get_item_text(i+1).contains(str(ends[i])),"recalculate "+str(i))
	ui.drop("Ryoji",Vector2i(9,5))
	check(ui.model.fragment(5)=="move Ryoji 5 0 1" and ui.model.actors.Ryoji.p==Vector2i(2,9),"drag endpoint")
	ui.drop("Ryoji",Vector2i(8,5))
	var source: String=ui.model.source
	var path:=ProjectSettings.globalize_path("user://action-test-%d.json"%Time.get_ticks_usec())
	ui.write_event(path)
	ui.open_events(path)
	check(ui.model.source==source and v.actors.Ryoji.p==ends.back(),"save and reload")
	DirAccess.remove_absolute(path)
	ui.select_actor("farmer")
	check(v.route.size()==1 and v.route_nodes().is_empty(),"switch")
	ui.select_actor("Ryoji")
	ui.action_list.item_selected.emit(1)
	move_to(Vector2i(5,9))
	check(v.actors.Ryoji.p==Vector2i(5,9) and v.route.back().p==Vector2i(9,5),"insert")
	ui.edit_action(true)
	check(ui.model.source==source,"delete")
	ui.paste_event("none/0 0/Ryoji 2 9 2 farmer 1 2 2/pause 20/move farmer 2 0 1 Ryoji 1 0 1 true/unknown Ryoji 44/faceDirection Ryoji 3/showFrame Ryoji 4 true/changeLocation Demo/warp Ryoji 3 3/move Ryoji 1 0 1/changeToTemporaryMap Demo false/addTemporaryActor Cat 16 32 1 1 2 false Character Kit/move Kit 1 0 1/end","test/","Demo")
	check(v.frames.Ryoji==4 and v.flips.Ryoji and v.actors.Ryoji.dir==3,"frame and facing")
	ui.action_list.item_selected.emit(1)
	check(v.active_section==4 and v.actors.Ryoji.p==Vector2i(3,9),"global mapping")
	ui.edit_action(true)
	check(ui.model.source.contains("pause 20/move farmer 2 0 1 true/unknown Ryoji 44/faceDirection") and v.actors.farmer.p==Vector2i(3,2),"shared move")
	ui.select_scene(1)
	check(v.route.size()==3 and v.route[1].start==null and v.actors.Ryoji.p==Vector2i(4,3),"map reset")
	ui.select_scene(2)
	ui.select_actor("Kit")
	check(v.route[0].p==Vector2i(1,1) and v.actors.Kit.p==Vector2i(2,1),"temporary actor")
	ui.axis_order.select(1)
	move_to(Vector2i(4,4))
	check(v.route[-2].p==Vector2i(2,4) and v.route.back().p==Vector2i(4,4),"Y then X")
	await process_frame
	ui.frame_dialog("Kit",7)
	dialog=ui.get_children().back()
	dialog.hide()
	dialog.confirmed.emit()
	check(v.frames.get("Kit")==7 and v.active_section==v.route.back().j,"insert showFrame")
	ui.action_list.item_selected.emit(0)
	check(not v.frames.has("Kit"),"clear frame on rewind")
	ui.paste_event("none/follow/farmer 0 0 2/showFrame 7/warp farmer 3 4/faceDirection farmer 3/end","test/","Demo")
	ui.action_list.item_selected.emit(2)
	check(v.frames.get("farmer")==7 and v.camera_tile==Vector2i(3,4),"warp and implicit farmer")
	ui.action_list.item_selected.emit(3)
	check(not v.frames.has("farmer") and v.actors.farmer.dir==3,"reset frame on turn")
	await process_frame
	print("Actions checks=",checks," failures=",failures)
	quit(failures)
