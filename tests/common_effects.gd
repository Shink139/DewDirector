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
	play("positionOffset Ryoji -2 16 true/drawOffset Ryoji 5 -3/move Ryoji 1 0 2/pause 500")
	var a=r.actors.Ryoji
	check(a.position_px==Vector2(47.5,116) and a.pose().offset==Vector2(5,-3),"world and visual")
	r.advance(0.6)
	check(a.position_px==Vector2(63.5,116),"relative motion")
	play("positionOffset Ryoji -2 16/positionOffset Ryoji -2 0/warp Ryoji 0 0/pause 10")
	r.advance(0.02)
	check(r.actors.Ryoji.position_px==Vector2(47,116),"frame cadence")
	r.advance(0.02)
	check(r.actors.Ryoji.position_px==Vector2.ZERO,"warp resets")
	play("advancedMove Ryoji false -2 0 4 2000 4 0/move farmer 1 0 2/waitForAllStationary/pause 1000")
	a=r.actors.Ryoji
	r.advance(1.1)
	check(a.direction==0 and a.position_px.x==16 and r.current==5 and r.active.has(3),"rest and parallel movement")
	r.advance(4.2)
	check(a.position_px.x==80 and a.advanced.is_empty() and r.current==6,"finish")
	play("advancedMove Ryoji true 1 0 -1 0/pause 750/stopAdvancedMoves next/waitForAllStationary/pause 500",5)
	a=r.actors.Ryoji
	check(is_equal_approx(a.position_px.x,57.5) and a.direction==3,"seek during return")
	r.advance(0.4)
	check(a.position_px.x==48 and not a.advanced,"next")
	play("advancedMove Ryoji true 1 0/pause 100/stopAdvancedMoves/pause 100")
	r.advance(0.15)
	check(r.actors.Ryoji.position_px.x==51 and not r.actors.Ryoji.advanced,"cancel")
	play("advancedMove Ryoji false 1 0/move farmer 2 0 1 true/halt/pause 200")
	r.advance(0.1)
	check(r.actors.Ryoji.position_px.x==51 and r.actors.farmer.position_px.x==192,"halt keeps controller")
	play("advancedMove Ryoji true 1 0/waitForAllStationary")
	check(r.paused and not r.error.is_empty(),"loop guard")
	play("move farmer -1 0 3 true/proceedPosition farmer 58 64/pause 100")
	r.advance(0.55)
	check(r.actors.farmer.position_px.x==176 and r.current==5,"proceed")
	play("shake Ryoji 1000/textAboveHead Ryoji Hello/hideShadow Ryoji true/startJittering/pause 1500/stopJittering/pause 2000")
	a=r.actors.Ryoji
	r.advance(0.1)
	check(a.pose().overhead=="Hello" and not a.pose().shadow and a.pose().offset!=Vector2.ZERO and r.actors.farmer.jitter,"pose")
	var frozen=a.pose()
	r.paused=true
	r.advance(2)
	check(frozen==a.pose() and r.elapsed==100,"pause")
	r.paused=false
	r.rate=2
	r.advance(0.75)
	check(a.shake_ms==0 and not r.actors.farmer.jitter and a.overhead=="Hello","speed")
	r.advance(0.75)
	check(a.overhead.is_empty(),"text expiry")
	r.rate=1
	play("ambientLight 160 140 10/bgColor 20 40 60/glow 80 70 255 true/screenFlash 1/pause 1200/stopGlowing/pause 1000")
	r.advance(0.1)
	check(r.effects.background==Color8(20,40,60) and r.effects.ambient==Color8(160,140,10) and is_equal_approx(r.effects.flash,0.4),"screen")
	r.advance(1)
	check(is_equal_approx(r.effects.glow.a,0.3) and r.effects.flash==0,"hold")
	r.advance(0.7)
	check(r.effects.glow.a==0,"fade")
	play("glow 80 70 255 false/animateHeight Ryoji 40 0 0/pause 1600/animateHeight Ryoji keep -0.5 keep/pause 1000",6)
	check(r.effects.glow.a==0 and r.actors.Ryoji.jump_height()==10,"height seek")
	r.advance(0.5)
	check(r.actors.Ryoji.jump_height()==0,"landing")
	r.stop()
	check(r.effects.ambient==Color.BLACK and not r.actors and not r.active,"cleanup")
	var file:=ProjectSettings.globalize_path("res://../reference/Data_Events_Town.json")
	if FileAccess.file_exists(file):
		var town: Dictionary=JSON.parse_string(FileAccess.get_file_as_string(file))
		for key in town:
			if not key.begins_with("6184644/"): continue
			var parts: PackedStringArray=town[key].split("/")
			r.start("/".join(parts.slice(0,3)+parts.slice(6,16))+"/pause 500/stopAdvancedMoves next/waitForAllStationary/pause 1000/end","Town",{})
			r.advance(0.5)
			check(r.active.size()==8 and r.actors.Marnie.position_px.x==27*16+15 and r.actors.Pam.position_px.y==70*16-15,"Town 6184644")
			r.advance(0.6)
			check(r.active.is_empty() and not r.error and r.actors.Marnie.position_px.x==29*16,"Town stop")
	var solo=preload("res://playback/actor_player.gd").new()
	var model=preload("res://event_script.gd").new()
	model.scan(HEAD+"advancedMove Ryoji true 1 0 -1 0/pause 750/textAboveHead Ryoji Hello/pause 500/stopAdvancedMoves/end")
	check(solo.prepare(model,"Ryoji",model.scene_layers("Demo")[0],5,{}),"solo prepare")
	solo.advance(0)
	check(is_equal_approx(solo.position_px.x,57.5) and solo.direction==3 and solo.overhead=="Hello","solo seek")
	solo.advance(0.3)
	solo.restart()
	check(is_equal_approx(solo.position_px.x,57.5) and solo.overhead=="","solo restart")
	solo.advance(4)
	check(not solo.running and solo.advanced.is_empty(),"solo cleanup")
	var ui=load("res://main.tscn").instantiate()
	root.add_child(ui)
	while not ui.ready_ui: await process_frame
	await process_frame
	ui.paste_event(HEAD+'textAboveHead Ryoji "一起走吧！"/shake Ryoji 500/glow 80 70 255 true/advancedMove Ryoji false 2 0/pause 3000/end',"test/","Demo")
	for i in 4: await process_frame
	var c=ui.event_controls
	c.set_process(false)
	c.start(3)
	c._process(0.4)
	for i in 3: await process_frame
	check(c.world.event_poses.Ryoji.overhead=="一起走吧！" and c.chips[3].progress_state=="background","UI")
	c.stop()
	check(c.world.effects==null and c.world.event_poses.is_empty(),"stage cleanup")
	print("Common checks=",checks," failures=",failures)
	quit(failures)
