extends SceneTree
const Runtime=preload("res://playback/event_player.gd")
const HEAD:="none/8 6/Ryoji 3 7 1 farmer 12 7 3/"
var checks:=0
var failures:=0
var r=Runtime.new()

func check(ok: bool,title: String):
	checks+=1
	if not ok:
		printerr("FAIL ",title)
		failures+=1

func _initialize():
	run.call_deferred()

func play(body: String,j:=3):
	r.start(HEAD+body+"/end","Demo",{},j)
	r.advance(0)

func run():
	play("move Ryoji 3 0 2 farmer -3 0 1/faceDirection farmer up true/pause 100")
	r.advance(0.8)
	check(r.current==3 and r.actors.Ryoji.position_px.x==72 and r.actors.farmer.position_px.x==168,"simultaneous")
	r.advance(0.81)
	check(r.actors.farmer.direction==0 and r.actors.Ryoji.direction==2 and r.current==5,"arrival")
	play("move Ryoji 3 0 1 true/emote farmer 20 true/animate farmer false true 100 1 2/pause 400/waitForAllStationary/stopAnimation farmer/pause 100")
	r.advance(0.31)
	check(r.active.size()==3 and r.actors.farmer.pose().emote==20 and r.actors.farmer.pose().frame==2,"async tasks")
	r.paused=true
	var pose=r.actors.Ryoji.pose()
	r.advance(1)
	check(r.actors.Ryoji.pose()==pose and r.actors.farmer.animation_ms==310,"pause")
	r.paused=false
	r.rate=2
	r.advance(0.1)
	check(r.current==7 and r.actors.farmer.animation_ms==510,"barrier")
	r.advance(0.55)
	check(r.active.is_empty() and r.actors.farmer.animation.is_empty(),"stop animation")
	r.rate=1
	var body:="changeToTemporaryMap Demo false/addTemporaryActor Cat 16 32 1 1 2 false Character Kit/viewport move 2 -1 1600/move Ryoji 4 0 1 true/globalFade 0.01 true/animate Kit false true 200 0 1/pause 500/emote Kit 8/pause 300/removeActor Kit/restoreMap/pause 100"
	play(body,10)
	check(r.scene==1 and r.actors.has("Kit") and r.actors.Kit.pose().frame==0,"middle temp")
	check(is_equal_approx(r.actors.Ryoji.position_px.x,63) and r.camera.center.is_equal_approx(Vector2(151,96.5)),"seek camera and motion")
	check(is_equal_approx(r.camera.alpha,0.3) and r.active.size()==5,"seek tasks")
	r.advance(1.52)
	check(r.scene==0 and not r.actors.has("Kit"),"restore")
	play("viewport 0 0 false unfreeze/move farmer 1 0 2 true/jump Ryoji 8/pause 600")
	r.advance(0.2)
	check(r.camera.center.x==206 and r.actors.Ryoji.pose().lift>0,"follow and jump")
	r.advance(0.37)
	check(r.actors.Ryoji.pose().lift==0,"jump landing")
	play("viewport move 1 0 400/waitForViewport/pause 500")
	r.advance(0.5)
	check(r.camera.center.x==142 and r.wait_left==400,"pan wait")
	r.speech.auto=false
	play('move farmer 4 0 2 true/speak Ryoji "Hello$h#$b#Bye$s"/message "Done"/pause 100')
	r.advance(0.56)
	check(r.speech.open and r.speech.pages.size()==2 and r.speech.visible_count()==2 and r.speech.pages[0].expression==1,"typewriter")
	check(r.actors.farmer.position_px.x>206 and not r.paused,"speech and background")
	r.confirm()
	check(r.speech.visible_count()==5 and r.speech.page==0,"reveal")
	r.confirm()
	check(r.speech.page==1 and r.speech.pages[1].expression==2,"next page")
	r.confirm()
	r.confirm()
	r.advance(0)
	check(r.speech.open and r.speech.instant and r.current==5,"message")
	r.confirm()
	r.advance(0.2)
	check(not r.running,"manual finish")
	r.speech.auto=true
	play('speak Ryoji "Hi"/pause 500')
	r.advance(1.35)
	check(r.current==4 and not r.speech.open,"auto advance")
	play('speak Ryoji "Choice#$q 1 a#Pick#$r 1 2 b#A"/warp farmer 2 3',4)
	check(r.wait_kind==Runtime.WAITING_CHOICE and r.pending_seek==4 and r.current==3,"seek waits for NPC answer")
	play("skippable/unknownAction 1 2/warp farmer 2 3/pause 100")
	check(r.wait_kind==Runtime.UNSUPPORTED and r.current==4 and r.actors.farmer.position_px.x==192,"unknown guarded")
	var count=r.log_rows.size()
	r.advance(1)
	check(count==r.log_rows.size(),"no duplicate warnings")
	r.start(HEAD+"pause 100/showFrame Ryoji 4/end","Demo",{})
	r.step()
	r.advance(0.5)
	check(r.paused and r.current==3 and r.pc==4,"step wait")
	r.step()
	check(r.paused and r.current==4 and r.actors.Ryoji.fixed_frame==4,"step instant")
	play("move Ryoji 1 0 2 true/move Ryoji 5 0 2 farmer -1 0 2 false/pause 300")
	r.advance(0.6)
	check(r.actors.Ryoji.position_px.x==64 and r.actors.farmer.position_px.x==176,"duplicate move")
	play("globalFade 0.01 true/globalFadeToClear 0.01/pause 300")
	r.advance(2.5)
	check(is_equal_approx(r.camera.alpha,0.5),"serial fades")
	play('speak Ryoji "$q 1 a#去哪？#$r 1 2 b#矿洞#$r 2 0 c#农场"')
	r.advance(0.6)
	check(r.wait_kind==Runtime.WAITING_CHOICE and r.speech.pages[0].text=="去哪？" and r.speech.choices==["矿洞","农场"],"branch options")
	play("viewport -1000 -1000/pause 200/viewport 4 4/pause 200")
	check(r.camera.blackout,"blackout")
	r.advance(0.25)
	check(not r.camera.blackout and r.camera.center==Vector2(72,72),"clear blackout")
	r.speech.auto=false
	var replay:='move Ryoji 6 0 1 true/message "等一会"/pause 500'
	play(replay)
	r.advance(0.375)
	r.confirm()
	r.histories=r.recorded.duplicate()
	play(replay,5)
	check(r.elapsed==375 and r.actors.Ryoji.position_px.x==59.25,"recorded manual wait")
	r.histories.clear()
	await test_ui()
	print("Event checks=",checks," failures=",failures)
	r.stop()
	quit(failures)

func test_ui():
	var ui=load("res://main.tscn").instantiate()
	root.add_child(ui)
	while not ui.ready_ui: await process_frame
	await process_frame
	var source:=HEAD+'move Ryoji 2 0 1 farmer -2 0 3/emote Ryoji 20 true/animate farmer false true 150 6 7/speak Ryoji "你终于来了！$h#$b#要一起去矿洞吗？$s"/stopAnimation farmer/changeToTemporaryMap Demo false/warp farmer 3 3/pause 300/end'
	ui.paste_event(source,"test/","Demo")
	for i in 4: await process_frame
	var c=ui.event_controls
	c.set_process(false)
	ui.select_action(3)
	check(ui.translated_line("Strings/StringsFromCSFiles:Buff.cs.453")=="烧伤","game Strings")
	var before=ui.view.actors.duplicate(true)
	var origin=ui.view.origin
	var old_map=ui.view.map
	var old_label=ui.map_info.text
	var config=ui.config.duplicate(true)
	c.auto_dialogue.button_pressed=false
	c.start(3)
	c._process(1.66)
	for i in 4: await process_frame
	check(c.active and c.box.visible and c.box.atlas!=null and c.box.portrait!=null,"dialogue resources")
	check(c.chips[3].progress_state=="done" and c.chips[4].progress_state=="background" and c.chips[6].progress_state=="current","bubble status")
	check(ui.move_button.disabled and c.world.event_poses.size()==2,"editing locked")
	c.toggle_pause()
	var time=c.runtime.elapsed
	c._process(2)
	check(time==c.runtime.elapsed and c.chips[6].progress_state=="current","paused UI")
	c.toggle_pause()
	c.box.advance_requested.emit()
	for i in 3: await process_frame
	if DisplayServer.get_name()!="headless":
		await RenderingServer.frame_post_draw
		check(c.box.portrait_rect.position==Vector2(64,0),"smiling portrait")
		if OS.get_environment("EVENT_CAPTURE")!="": root.get_texture().get_image().save_png(ProjectSettings.globalize_path("res://../runtime/event-preview.png"))
		c.box.advance_requested.emit()
		await process_frame
		await RenderingServer.frame_post_draw
		check(c.box.portrait_rect.position==Vector2(0,64),"sad portrait")
	check(c.box.paginate("长句自动换行".repeat(55),"Ryoji").size()>1,"layout pagination")
	c.observer=true
	c.render()
	check(c.world.camera_pixel!=null and c.runtime.elapsed==time,"observer")
	c.stop()
	check(not c.active and not c.stage.visible and not ui.move_button.disabled and ui.view.actors==before,"restore editing")
	check(ui.map_info.text==old_label,"restore map label")
	check(ui.model.source==source and ui.config==config and ui.view.origin==origin and ui.view.map==old_map and ui.view.active_section==3,"no writes")
	ui.start_playback(3)
	check(ui.player.running,"single actor active")
	c.start(3)
	check(not ui.player.running and c.active,"single to global")
	ui.start_playback(3)
	check(ui.player.running and not c.active,"global to single")
	ui.stop_playback()
	var atlas=ui.dialogue_panel.atlas
	ui.dialogue_panel.atlas=null
	c.start(6)
	c._process(0.6)
	await process_frame
	check(c.box.visible and not c.box.atlas and c.runtime.logged.has("缺少 LooseSprites/Cursors.png，使用备用对话框"),"fallback box")
	c.stop()
	ui.dialogue_panel.atlas=atlas
	for i in 3:
		c.start(8)
		check(ui.map_info.text.contains("2  Demo") and c.runtime.scene==1 and c.runtime.actors.farmer.position_px==Vector2(48,48),"replay scene")
		c.stop()
	ui.paste_event(HEAD+"changeLocation __Missing__/pause 200/end","test/","Demo")
	c.start(3)
	check(c.runtime.logged.size()>0 and c.world.map.is_empty(),"missing map")
	ui.select_event(0)
	check(not c.active and c.runtime.actors.is_empty(),"switch event cleanup")
	await process_frame
	ui.paste_event(HEAD+"pause 500/".repeat(180)+"end","long/","Demo")
	for i in 6: await process_frame
	var scroll=ui.bubbles.get_parent()
	var old_scroll=scroll.scroll_vertical
	c.start(95)
	for i in 5: await process_frame
	check(scroll.get_global_rect().intersects(c.chips[95].get_global_rect()),"scroll to seek")
	c.tracking=false
	var pos=scroll.scroll_vertical
	c._process(39)
	for i in 3: await process_frame
	check(scroll.scroll_vertical==pos,"scroll disabled")
	c.chips[99].selected_for_play.emit(99)
	check(c.runtime.paused and c.selection()==99,"choose bubble")
	c.stop()
	for i in 5: await process_frame
	check(scroll.scroll_vertical==old_scroll,"restore scroll")
	c.tracking=true
	c.auto_dialogue.button_pressed=true
	c.observer=false
	var fixture: Dictionary=JSON.parse_string(FileAccess.get_file_as_string(OS.get_environment("STUDIO_TEST_CONFIG")))
	for folder in fixture.folders: ui.add_folder(folder)
	ui.open_events(OS.get_environment("STUDIO_TEST_EVENTS"))
	for i in mini(2,ui.doc.rows.size()):
		ui.select_event(i)
		c.start(3)
		c._process(600)
		if i==0:
			check(not c.runtime.running and not c.runtime.error and c.runtime.terminal,"Mine through end")
			c._process(0)
			check(not c.active,"natural finish")
		else:
			check(c.runtime.wait_kind==Runtime.WAITING_CHOICE and c.runtime.current==21 and c.runtime.speech.choices==["工作累吗？","很有干劲嘛？"],"Saloon question")
			c.start(22)
			check(c.runtime.pending_seek==22 and c.runtime.current==21,"ask before seek")
			c.box.answered.emit(0)
			check(c.runtime.current==22 and c.runtime.npc.seen.has("1001"),"resume after answer")
			for a in 2:
				c.start(3)
				c._process(600)
				for f in 5:
					await process_frame
					c.render()
				if a==0 and OS.get_environment("NPC_CAPTURE")!="" and DisplayServer.get_name()!="headless":
					await RenderingServer.frame_post_draw
					root.get_texture().get_image().save_png(ProjectSettings.globalize_path("res://../runtime/npc-choice.png"))
				for pressed in [true,false]:
					var mouse:=InputEventMouseButton.new()
					mouse.position=c.box.options[a].get_global_rect().get_center()
					mouse.global_position=mouse.position
					mouse.button_index=MOUSE_BUTTON_LEFT
					mouse.pressed=pressed
					root.push_input(mouse,true)
				check(c.runtime.speech.pages[0].text==["好累！！！","是吗？不过还是会感到好累！"][a],"first NPC reply")
				c._process(600)
				check(c.runtime.speech.choices.size()==2 and c.runtime.speech.pages[0].text=="你想怎么回答？","second NPC question")
				c.box.options[a].pressed.emit()
				check(c.runtime.speech.pages[0].text.replace("\n","")==["你这么说的话，我会稍微信一点的。","嗯……那我就慢慢体会吧。"][a] and c.runtime.speech.pages[0].expression==3,"second NPC reply "+str(c.runtime.speech.pages))
				c._process(600)
				check(c.runtime.terminal and not c.runtime.error and c.runtime.npc.friendship.get("Ryoji")==40,"saloon ends")
			c.start(22)
			check(c.runtime.current==22 and c.runtime.npc.seen.has("1001"),"NPC history seek")
			c.stop()
	ui.queue_free()
	await process_frame
