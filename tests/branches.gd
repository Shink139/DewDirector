extends SceneTree
const Runtime=preload("res://playback/event_player.gd")
const Flow=preload("res://playback/branches.gd")
const State=preload("res://actor_state.gd")
const HEAD:="none/6 4/Ryoji 2 5 1 farmer 10 5 2/"
const QUICK:='quickQuestion 往哪走？#向右#向左(break)move Ryoji 4 0 1\\speak Ryoji "走吧！"(break)move Ryoji -2 0 3/move Ryoji 0 -3 0/pause 500/end'
const LABELS:='choose "喜欢月亮吗？" "喜欢" yes "一般般" no/label yes/move Ryoji 4 0 1/goto common/label no/move Ryoji -2 0 3/label common/move Ryoji 0 -3 0/end'
var r=Runtime.new()
var checks:=0
var failures:=0
func check(ok: bool,msg: String):
	checks+=1
	if not ok:
		printerr("FAIL ",msg)
		failures+=1

func play(body: String,j:=3):
	r.start(HEAD+body,"Demo",{},j)
	r.advance(0)

func _initialize():
	run.call_deferred()

func run():
	play('move farmer -4 0 3 true/question null "#是#否"/splitSpeak Ryoji "好~可惜"/end')
	r.advance(0.6)
	check(r.wait_kind==Runtime.WAITING_CHOICE and r.previous_answer==-1 and not r.paused,"wait")
	check(r.actors.farmer.position_px.x==142,"background")
	r.confirm()
	check(r.current==4,"no auto")
	r.answer(1)
	r.advance(0.5)
	check(r.speech.pages[0].text=="可惜" and r.previous_answer==1,"split")
	r.stop()
	check(r.previous_answer==-1 and not r.special and r.choices.is_empty(),"clean")
	for body in [QUICK,LABELS]:
		for i in 2:
			r.answers={3:[i]}
			play(body,-1)
			var dest:=Vector2i(6 if i==0 else 0,2)
			check(r.error=="" and r.actors.Ryoji.position_px==Vector2(dest)*16,"position "+str(i)+r.error)
			check(State.executed(r,"Ryoji").back().p==dest,"static")
			check(r.paused and r.snapshot,"snapshot")
	r.answers={}
	play(QUICK)
	r.answer(0)
	check(r.flow.records[r.current].parent==3 and r.current==7,"child command")
	r.advance(8)
	check(r.terminal and r.actors.Ryoji.position_px==Vector2(96,32),"join")
	r.answers=r.chosen.duplicate(true)
	play(QUICK,8)
	check(r.current==8 and r.actors.Ryoji.position_px.x==96,"seek child")
	play(QUICK,9)
	check(r.error.contains("不可达"),"unreachable")
	r.answers={}
	play(LABELS,10)
	check(r.current==3 and r.pending_seek==10,"prompt before seek")
	r.answer(1)
	check(r.current==10 and r.actors.Ryoji.position_px.x==0,"resume seek")
	r.scripts={"Accept":"warp Ryoji 3 2/resetVariable/switchEvent Other/warp Ryoji 9 9","Other":"move Ryoji 1 0 1/end"}
	play('question fork0 "走吗#好#不"/fork Accept/warp Ryoji 7 7/end')
	r.answer(0)
	r.advance(1)
	check(not r.special and r.actors.Ryoji.position_px==Vector2(64,32) and r.terminal,"script replacement")
	play('question fork0 "走吗#好#不"/question fork0 "再选#是#不"/fork Accept/warp Ryoji 7 7/end')
	r.answer(0)
	r.answer(0)
	check(r.actors.Ryoji.position_px.x==112,"toggle twice")
	play("fork mail Accept/end")
	check(r.error.contains("模拟条件"),"external condition")
	r.conditions={"mail":true}
	play("fork mail Accept/end")
	check(r.current>=5 and not r.error,"mail")
	play('goto skip "FALSE" end/label skip/warp Ryoji 77 77/end')
	check(r.terminal and r.actors.Ryoji.position_px.x==32,"fallback end")
	play('choose "" "好" _ "算了" end/splitSpeak Ryoji "你好" "再见"/end')
	r.answer(0)
	r.advance(0.5)
	check(r.speech.pages[0].text=="你好","new reply")
	play('label ask/choose "再来？" "好" ask "不" end/end')
	r.answer(0)
	check(r.current==4 and r.wait_kind==Runtime.WAITING_CHOICE,"backward")
	r.answer(1)
	check(r.terminal,"exit")
	for body in ["goto absent/end","switchEvent absent","label x/goto x","label a/label a/end","quickQuestion x#a#b(break)pause 5/end"]:
		play(body)
		check(r.paused and r.error!="","guard "+body)
	play('quickQuestion 结束吗#结束#继续(break)end(break)pause 500/warp Ryoji 7 7/end')
	r.answer(0)
	check(r.terminal and r.actors.Ryoji.position_px.x==32,"local end")
	var temp:='quickQuestion #A#B(break)addTemporaryActor Cat 16 32 1 1 2 false Character Kit(break)addTemporaryActor Dog 16 32 4 4 2 false Character Kit/pause 300/end'
	play(temp)
	r.answer(1)
	check(r.actors.Kit.position_px==Vector2(64,64) and r.model.actors.Kit.asset=="Dog","branch temp")
	play(temp)
	r.answer(0)
	check(r.actors.Kit.position_px==Vector2(16,16) and r.model.actors.Kit.asset=="Cat","branch temp reset")
	play('quickQuestion #A#B(break)switchEvent Other(break)pause 1/warp Ryoji 7 7/end')
	r.answer(0)
	r.advance(1)
	check(r.actors.Ryoji.position_px==Vector2(48,80),"nested replacement")
	play('quickQuestion #A#B(break)question null "继续？#好#不"\\splitSpeak Ryoji "好~不"(break)pause 1/end')
	r.answer(0)
	r.answer(1)
	r.advance(0.5)
	check(r.speech.open and r.speech.pages[0].text=="不","nested question")
	await interface_test()
	print("Branch checks=",checks," failures=",failures)
	quit(failures)

func interface_test():
	var ui=load("res://main.tscn").instantiate()
	root.add_child(ui)
	while not ui.ready_ui: await process_frame
	await process_frame
	ui.paste_event(HEAD+QUICK,"test/","Demo")
	for i in 5: await process_frame
	var c=ui.event_controls
	c.set_process(false)
	var fold=ui.bubbles.get_child(3).find_children("*","Button",true,false)
	fold[0].button_pressed=true
	fold[1].button_pressed=true
	for i in 4: await process_frame
	check(fold[3].is_visible_in_tree(),"inline expand")
	c.start(3)
	for i in 7:
		await process_frame
		c.render()
	check(c.box.options.size()==2 and c.box.options[0].is_visible_in_tree(),"option widgets")
	if DisplayServer.get_name()!="headless" and OS.get_environment("CAPTURE_BRANCH")!="":
		await RenderingServer.frame_post_draw
		root.get_texture().get_image().save_png(ProjectSettings.globalize_path("res://../runtime/choice-preview.png"))
	for key in [KEY_DOWN,KEY_ENTER]:
		var e:=InputEventKey.new()
		e.keycode=key
		e.pressed=true
		root.push_input(e,true)
	check(c.runtime.previous_answer==1 and c.chips[9].visible and not c.chips[7].visible,"keyboard and expand")
	check(c.chips[9].progress_state=="current","nested progress")
	c.stop()
	c.start(3)
	for i in 7:
		await process_frame
		c.render()
	for down in [true,false]:
		var mouse:=InputEventMouseButton.new()
		mouse.button_index=MOUSE_BUTTON_LEFT
		mouse.pressed=down
		mouse.position=c.box.options[0].get_global_rect().get_center()
		mouse.global_position=mouse.position
		root.push_input(mouse,true)
	check(c.runtime.previous_answer==0 and c.runtime.current==7,"mouse choose")
	c.stop()
	c.start(-1)
	check(c.world.route_nodes().size()==2 and c.runtime.actors.Ryoji.position_px.x==96,"map route")
	c.stop()
	ui.edit_question(3)
	await process_frame
	var d=ui.get_children().back()
	var panel=d.find_children("*","VBoxContainer",true,false).filter(func(node):return node.has_method("edit_child"))[0]
	panel.swap(panel.data,0,1)
	d.confirmed.emit()
	await process_frame
	check(ui.model.fragment(3).contains("向左#向右(break)move Ryoji -2"),"reorder")
	var file=preload("res://event_file.gd").new()
	check(file.read(ui.doc.export_text(),"Demo") and file.rows[0].value==ui.model.source,"JSON round trip")
	ui.dialogue_editor(true)
	d=ui.get_children().back()
	panel=d.find_children("*","VBoxContainer",true,false).filter(func(node):return node.has_method("edit_child"))[0]
	panel.enabled.button_pressed=true
	panel.draft.text="要走吗？"
	d.confirmed.emit()
	await process_frame
	check(ui.model.source.contains('question null "要走吗？#是#否"'),"insert question")
	ui.paste_event(HEAD+LABELS,"test/","Demo")
	check(not ui.branch_checks().is_empty(),"compatibility")
	ui.config.target_version="1.6.16"
	check(ui.branch_checks().is_empty(),"new version")
	ui.doc.append_after(0,"Other","pause 1/end")
	ui.set_doc(ui.doc)
	ui.select_event(1)
	check(ui.model.bare and ui.model.fragment(3)=="pause 1","bare")
	ui.model.insert_command(3,"pause 2")
	ui.refresh()
	check(ui.doc.rows[1].value=="pause 2/pause 1/end","bare save")
	ui.paste_event(HEAD+'question null "哪边？#左#右"/end',"test/","Demo")
	ui.insert_preset(6)
	d=ui.get_children().back()
	panel=d.find_children("*","VBoxContainer",true,false).filter(func(node):return node.has_method("edit_child"))[0]
	panel.data[0].text="左边$h"
	panel.data[1].text="右边"
	panel.preview(panel.data[0])
	await process_frame
	panel.window.get_children().back().hide()
	d.confirmed.emit()
	await process_frame
	check(ui.model.fragment(4)=='splitSpeak Ryoji "左边$h~右边"',"insert linked reply")
	ui.edit_question(4)
	d=ui.get_children().back()
	panel=d.find_children("*","VBoxContainer",true,false).filter(func(node):return node.has_method("edit_child"))[0]
	panel.swap(panel.data,1,-1)
	d.confirmed.emit()
	await process_frame
	check(ui.model.source.contains('右#左"/splitSpeak Ryoji "右边~左边$h"'),"reorder replies")
	ui.paste_event(HEAD+'question fork0 "走吗？#好#不"/fork New/end',"test/","Demo")
	ui.doc.append_after(0,"New","pause 250/warp Ryoji 2 1/end")
	ui.set_doc(ui.doc)
	c.start(3)
	c.runtime.answer(0)
	c.render()
	check(c.current_group=="New" and c.chips[c.runtime.current].progress_state=="current","switch progress")
	c.stop()
	c.route_dialog()
	await process_frame
	d=ui.get_children().back()
	d.confirmed.emit()
	await process_frame
	check(c.runtime.snapshot and c.runtime.actors.Ryoji.position_px==Vector2(32,16),"route dialog history")
	c.stop()
	var saved_path:=OS.get_user_data_dir().path_join("branches.json")
	ui.write_event(saved_path)
	check(FileAccess.file_exists(saved_path),"save")
	ui.open_events(saved_path)
	check(ui.doc.rows.size()==2 and ui.doc.rows[1].value=="pause 250/warp Ryoji 2 1/end","reload")
	ui.paste_event(HEAD+'question null "#'+("长回答".repeat(30))+'#第二项#第三项#第四项#第五项#第六项#第七项#第八项#第九项#第十项#第十一项#第十二项"/end',"test/","Demo")
	c.start(3)
	for i in 8:
		await process_frame
		c.render()
	check(c.box.options.size()==12 and c.box.options[0].size.y>c.box.options[1].size.y and c.box.choice_scroll.get_v_scroll_bar().visible,"long options")
	c.stop()
	ui.queue_free()
	await process_frame
