extends SceneTree

func _initialize():
	run.call_deferred()

func mouse(pos: Vector2,button: bool,down: bool,relative:=Vector2.ZERO):
	var e: InputEventMouse
	if button:
		e=InputEventMouseButton.new()
		e.button_index=MOUSE_BUTTON_LEFT
		e.pressed=down
	else:
		e=InputEventMouseMotion.new()
		e.relative=relative
	e.position=pos
	e.global_position=pos
	e.button_mask=MOUSE_BUTTON_MASK_LEFT if down else 0
	root.push_input(e,true)

func drag_to(ui,target: Vector2):
	var src: Vector2=ui.insert_marker.get_global_rect().get_center()
	mouse(src,false,false)
	mouse(src,true,true)
	mouse(src-Vector2(15,0),false,true,Vector2(-15,0))
	await process_frame
	mouse(target,false,true,target-src)
	await process_frame
	mouse(target,true,false)
	for i in 3: await process_frame

func run():
	var ui=load("res://main.tscn").instantiate()
	root.add_child(ui)
	while not ui.ready_ui: await process_frame
	await process_frame
	var source: String="none/follow/farmer 5 6 1/"+"pause 500/".repeat(28)+"end"
	ui.paste_event(source,"test/","Demo")
	for i in 6: await process_frame
	var chip=ui.bubbles.get_child(5)
	var rect: Rect2=chip.get_global_rect()
	await drag_to(ui,rect.position+Vector2(6,12))
	if ui.move_insert_index()!=5 or ui.model.source!=source:
		printerr("FAIL left drag ",ui.move_insert_index())
		quit(1)
		return
	chip=ui.bubbles.get_child(22)
	rect=chip.get_global_rect()
	await drag_to(ui,rect.end-Vector2(5,12))
	if ui.move_insert_index()!=22 or ui.model.source!=source:
		printerr("FAIL wrapped drag ",ui.move_insert_index())
		quit(2)
		return
	ui.insert_preset(1)
	if ui.model.fragment(22)!="globalFade" or ui.insert_marker.get_index()!=23:
		quit(3)
		return
	ui.paste_event("none/follow/farmer 5 6 1/"+"pause 500/".repeat(180)+"end","test/","Demo")
	for i in 6: await process_frame
	var scroll=ui.bubbles.get_parent()
	if not scroll.get_global_rect().intersects(ui.insert_marker.get_global_rect()):
		printerr("FAIL long script marker visibility")
		quit(4)
		return
	var src: Vector2=ui.insert_marker.get_global_rect().get_center()
	var edge: Vector2=scroll.global_position+Vector2(60,10)
	var old: int=scroll.scroll_vertical
	mouse(src,false,false)
	mouse(src,true,true)
	mouse(src-Vector2(15,0),false,true,Vector2(-15,0))
	await process_frame
	mouse(edge,false,true,edge-src)
	for i in 12: await process_frame
	mouse(edge,true,false)
	if scroll.scroll_vertical>=old:
		printerr("FAIL edge scroll")
		quit(5)
		return
	print("PASS marker mouse drag, wrapped line, insertion, long scripts and scroll")
	quit()
