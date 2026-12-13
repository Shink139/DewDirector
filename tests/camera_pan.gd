extends SceneTree
const Track=preload("res://camera_track.gd")
var ui
var count:=0
var errors:=0

func check(ok: bool,label: String):
	count+=1
	if not ok:
		printerr("FAIL ",label," ",ui.model.source," ",ui.message.text)
		errors+=1

func _initialize():
	run.call_deferred()

func click(tile: Vector2i):
	ui.move_button.button_pressed=true
	ui.move_button.pressed.emit()
	check(ui.view.picking_target,"armed")
	var mouse:=InputEventMouseButton.new()
	mouse.position=ui.view.tile_center(tile)
	mouse.button_index=MOUSE_BUTTON_LEFT
	mouse.pressed=true
	ui.view._gui_input(mouse)

func run():
	ui=load("res://main.tscn").instantiate()
	root.add_child(ui)
	while not ui.ready_ui: await process_frame
	await process_frame
	ui.paste_event("none/3 4/farmer 5 6 2/pause 100/end","test/","Demo")
	ui.select_actor("@camera")
	click(Vector2i(7,6))
	check(ui.model.fragment(1)=="3 4" and ui.model.fragment(4)=="viewport move 2 0 2133" and ui.model.fragment(6)=="viewport move 0 2 1067","two legs")
	check(ui.camera_list.item_count==3 and ui.cam_index==6 and ui.view.route_nodes().size()==2,"list")
	check(ui.view.camera_pixel.distance_to(Vector2(120,104))<0.05,"point")
	click(Vector2i(7,2))
	check(ui.model.fragment(8)=="viewport move 0 -2 2133" and ui.move_insert_index()==10,"chain")
	var r=Track.simulate(ui,10)
	check(r.camera.center.distance_to(Vector2(120,40))<0.05,"runtime")
	for i in 5: await process_frame
	await RenderingServer.frame_post_draw
	if "--capture" in OS.get_cmdline_user_args():
		root.get_texture().get_image().save_png("user://camera.png")
	ui.view.action_clicked.emit(4)
	check(ui.cam_index==4 and ui.move_insert_index()==6 and ui.view.camera_pixel.distance_to(Vector2(120,72))<0.05,"node select")
	ui.pan_order=1
	click(Vector2i(5,5))
	check(ui.model.fragment(6).begins_with("viewport move 0 2 ") and ui.model.fragment(8).begins_with("viewport move -2 0 "),"insert Y first")
	check(ui.model.fragment(10)=="viewport move 0 2 1067","preserve later")
	ui.select_actor("farmer")
	check(ui.view.camera_pixel==null and ui.view.route_nodes().is_empty(),"actor switch")
	ui.paste_event("none/4 5/farmer 5 6 2/move farmer 2 0 1/pause 3000/end","test/","Demo")
	ui.select_actor("@camera")
	ui.set_insert_at(3)
	ui.pan_order=2
	ui.pan_wait=false
	click(Vector2i(8,3))
	check(ui.model.fragment(3)=="viewport move 2 -1 2133" and ui.model.fragment(4)=="move farmer 2 0 1","parallel")
	r=Track.simulate(ui,5)
	check(r.camera.pan_ms>0 and r.camera.center.x>100 and r.actors.farmer.position_px.x==112,"in flight")
	ui.paste_event("none/follow/farmer 4 4 2/pause 100/end","test/","Demo")
	ui.select_actor("@camera")
	ui.pan_wait=true
	click(Vector2i(12,7))
	check(ui.model.fragment(1)=="follow" and ui.model.fragment(4).begins_with("viewport ") and ui.model.fragment(5).begins_with("viewport move"),"freeze")
	ui.paste_event("none/2 2/farmer 4 4 2/viewport move 1 0 1000/pause 1000/changeToTemporaryMap Demo false/viewport 4 4/end","test/","Demo")
	ui.select_scene(1)
	ui.select_actor("@camera")
	click(Vector2i(6,4))
	check(ui.view.route_nodes().size()==1 and ui.model.fragment(7).begins_with("viewport move 2 0 "),"scene split")
	ui.edit_bubble(7)
	var dialog=ui.get_children().back()
	var fields=dialog.find_children("*","SpinBox",true,false)
	fields[2].value=400
	dialog.hide()
	dialog.confirmed.emit()
	check(ui.model.fragment(7)=="viewport move 2 0 400" and ui.model.fragment(8)=="pause 400","edit matching wait")
	ui.remove_camera_action(7)
	ui.get_children().back().hide()
	ui.get_children().back().confirmed.emit()
	check(ui.model.fragment(7)=="end" and ui.view.route_nodes().is_empty(),"delete matching wait")
	var original=ui.model.source
	ui.move_button.button_pressed=true
	ui.move_button.pressed.emit()
	ui.view.target_cancelled.emit()
	check(not ui.view.picking_target and original==ui.model.source,"cancel")
	print("PAN checks=",count," failures=",errors)
	quit(errors)
