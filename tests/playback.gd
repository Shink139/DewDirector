extends SceneTree
const Player=preload("res://playback/actor_player.gd")
const Model=preload("res://event_script.gd")
const HEAD:="none/follow/Ryoji 2 9 2 farmer 0 0 2/"
const PATH:="move Ryoji 4 0 1/move Ryoji 0 -4 0/move Ryoji 4 0 1"
var checks:=0
var failures:=0
var model=Model.new()

func check(ok: bool,title: String):
	checks+=1
	if not ok:
		failures+=1
		printerr("FAIL ",title)

func run_script(body: String,j:=-1,id:="Ryoji",profile: Dictionary={}) -> RefCounted:
	model.scan(HEAD+body+"/end")
	var p=Player.new()
	check(p.prepare(model,id,model.scene_layers("Demo")[0],j,profile),"prepare "+body)
	p.advance(0)
	return p

func _initialize():
	run.call_deferred()

func run():
	var p=run_script(PATH)
	p.advance(0.125)
	check(p.position_px.is_equal_approx(Vector2(35.75,144)) and p.pose().frame==4,"continuous")
	p.advance(0.06)
	check(p.pose().frame==5,"NPC 175 ms")
	p.advance(2)
	check(p.direction==0 and p.position_px.y<144 and p.position_px.x==96,"turn up")
	p.advance(2.2)
	check(p.direction==1 and p.position_px.x>96 and p.position_px.y==80,"turn right")
	p.advance(3)
	check(not p.running and p.position_px==Vector2(160,80) and is_equal_approx(p.elapsed_ms,6400),"finish")
	for i in [4,5]:
		p=run_script(PATH,i)
		check(p.position_px==Vector2(96,144 if i==4 else 80),"start at "+str(i))
	for d in range(4):
		var v: Vector2i=[Vector2i.UP,Vector2i.RIGHT,Vector2i.DOWN,Vector2i.LEFT][d]
		p=run_script("move Ryoji %d %d 2"%[v.x,v.y])
		p.advance(0.2)
		check(p.pose().frame==[9,5,1,13][d],"NPC direction")
		p=run_script("move farmer %d %d 2"%[v.x,v.y],-1,"farmer")
		check(p.pose().frame==[13,7,1,7][d] and p.pose().flip==(d==3),"Farmer orientation")
		p.advance(0.21)
		check(p.pose().frame==[12,6,0,6][d],"Farmer 200 ms")
	p=run_script("speed Ryoji 4/move Ryoji 3 0 0/move Ryoji 0 3 1",4)
	p.advance(0.13)
	check(p.speed==4 and p.pose().frame==5,"speed before start")
	p.advance(0.7)
	check(p.speed==2 and p.direction==2,"NPC Halt resets speed")
	p.advance(3)
	check(is_equal_approx(p.elapsed_ms,2400),"two speeds")
	p=run_script("speed farmer 4/move farmer 3 0 2/move farmer 3 0 0",-1,"farmer")
	p.advance(2)
	check(p.speed==4 and is_equal_approx(p.elapsed_ms,1600),"persistent farmer speed")
	p=run_script("warp Ryoji -2 -1/faceDirection Ryoji 3/showFrame Ryoji 24 true/pause 300")
	p.advance(0.49)
	check(p.direction==3 and p.position_px==Vector2(-32,-16) and p.pose().frame==12,"face delay")
	p.advance(0.02)
	check(p.pose().frame==24 and not p.pose().flip,"NPC showFrame")
	p=run_script("faceDirection Ryoji 0 true/animate Ryoji true true 100 3 4/move farmer 4 0 1/pause 450/stopAnimation Ryoji 9/pause 100")
	p.advance(0.32)
	check(p.pose().frame==4 and p.pose().flip and is_equal_approx(p.wait_ms,130),"loop, global wait")
	p.advance(0.14)
	check(p.pose().frame==9 and not p.pose().flip,"stop frame")
	p=run_script("move Ryoji 4 0 1 true/animate Ryoji false true 100 18 19/pause 600/waitForAllStationary/warp Ryoji 7 7")
	p.advance(0.15)
	p.paused=true
	var frozen: Dictionary=p.pose()
	p.advance(1.0)
	check(p.pose()==frozen and p.wait_ms==450 and p.animation_ms==150,"freeze all")
	p.paused=false
	p.rate=2
	p.advance(0.05)
	check(is_equal_approx(p.position_px.x,39.5) and p.animation_ms==250 and p.wait_ms==350,"scale all")
	p.rate=0.5
	p.advance(1)
	check(p.blocking and p.position_px.x<96,"waitForAllStationary")
	p.rate=4
	p.advance(1)
	check(not p.running and p.position_px==Vector2(112,112),"async completion")
	p=run_script("showFrame Ryoji 17/ignoreMovementAnimation Ryoji/move Ryoji 0 -2 1",5)
	p.advance(0.25)
	check(p.pose().frame==17 and p.direction==2,"ignore and restore frame")
	p=run_script("move Ryoji 0 0 2/move Ryoji -1 -1 0/jump Ryoji/advancedMove Ryoji/bogus/animate Ryoji false true 0 1")
	p.advance(0.6)
	check(p.position_px.x==16 and p.position_px.y<144,"dual axis")
	p.advance(2)
	check(not p.running and p.warnings.size()>=4,"skip unsupported")
	p=run_script("addTemporaryActor Cat 16 32 0 0 2 false Character Kit/move Kit 0 2 2",-1,"Kit",{"walk_frames":[[0],[1],[30,31],[3]],"walk_ms":80})
	p.advance(0.09)
	check(p.pose().frame==31,"custom profile")
	p=run_script("animate Ryoji false false 100 11 12/pause 500")
	p.advance(0.21)
	check(p.animation.is_empty() and p.wait_ms==290,"one shot non-blocking")
	p=run_script("move Ryoji 3 0 down true/pause 250/speed Ryoji 4/pause 250/waitForAllStationary/faceDirection Ryoji left")
	p.advance(0.5)
	check(p.position_px.is_equal_approx(Vector2(54.5,144)) and p.speed==4,"speed during async movement")
	p.advance(0.45)
	check(p.direction==3 and p.position_px==Vector2(80,144),"named directions")
	p=run_script("speed Ryoji 0/move Ryoji 1 0 2/pause bad/animate Ryoji false false -1 3")
	p.advance(1)
	check(not p.running and not p.warnings.is_empty(),"invalid timing")
	p=run_script("move farmer 5 0 1 Ryoji -1 0 3 true/pause 100/move false")
	p.advance(0.15)
	check(p.position_px.x<32 and p.blocking,"shared move barrier")
	p=run_script("animate Ryoji false true 100 5 6")
	p.advance(0.25)
	check(not p.running,"trailing loop is finite")
	p=run_script("showFrame Ryoji 8/animate Ryoji false true 100 5 6/pause 100/stopAnimation Ryoji/pause 100")
	p.advance(0.15)
	check(p.pose().frame==8,"NPC stop restores prior frame")
	await test_ui()
	print("Playback checks=",checks," failures=",failures)
	quit(failures)

func test_ui():
	var ui=load("res://main.tscn").instantiate()
	root.add_child(ui)
	while not ui.ready_ui: await process_frame
	await process_frame
	ui.paste_event(HEAD+PATH+"/changeLocation Demo/warp Ryoji 4 2/move Ryoji 0 1 2/end","test/","Demo")
	ui.set_process(false)
	ui.select_action(4)
	var source=ui.model.source
	var saved=ui.doc.export_text()
	var before=ui.view.actors.duplicate(true)
	ui.start_playback(4)
	ui._process(0.1)
	check(ui.view.playback_pose.pixel==Vector2(96,141) and ui.view.playback_section==4,"selected preview")
	await process_frame
	ui.toggle_playback()
	ui._process(1)
	check(ui.view.playback_pose.pixel==Vector2(96,141),"pause UI")
	ui.toggle_playback()
	ui.start_playback(ui.playback_start)
	check(ui.view.playback_pose.pixel==Vector2(96,144),"restart cancels prior tasks")
	ui.stop_playback()
	check(ui.view.playback_pose.is_empty() and ui.view.actors==before and ui.view.active_section==4,"stop restores")
	ui.start_playback(-1)
	ui._process(7)
	ui._process(0.3)
	check(ui.view.playback_pose.is_empty() and ui.view.actors==before and ui.action_list.get_selected_items()[0]==2,"finish restores")
	ui.playback_loop=true
	ui.start_playback(4)
	ui._process(5)
	ui._process(0.3)
	check(ui.player.running and ui.player.section==4,"repeat from selection")
	ui.select_actor("farmer")
	check(not ui.player.running and ui.view.playback_pose.is_empty(),"switch actor")
	ui.select_actor("Ryoji")
	ui.start_playback(-1)
	ui.select_scene(1)
	check(not ui.player.running and ui.view.playback_pose.is_empty(),"switch scene")
	ui.start_playback(-1)
	check(ui.view.playback_pose.pixel==Vector2(64,32),"map placement")
	check(ui.doc.export_text()==saved and ui.model.source==source and ui.model.actors.Ryoji.p==Vector2i(2,9),"non destructive")
	ui.select_event(0)
	check(not ui.player.running and ui.player.motion.is_empty() and ui.view.playback_pose.is_empty(),"switch event")
	await process_frame
