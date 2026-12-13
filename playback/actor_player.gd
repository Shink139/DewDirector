extends RefCounted
## One actor on one scene layer. No Nodes, timers, or writes to the source model.
const Emotes=preload("res://playback/emotes.gd")
var emote_id:=-1
var emote_ms:=0.0
const Rules=preload("res://playback/rules.gd")
const State=preload("res://actor_state.gd")
var id: String
var farmer: bool
var profile: Dictionary
var location: String
var commands: Array=[]
var initial: Dictionary
var index:=0
var prefix_count:=0
var section:=-1
var caption:=""
var running:=false
var paused:=false
var rate:=1.0
var warnings: Array=[]
var position_px:=Vector2.ZERO
var located:=false
var direction:=2
var speed:=Rules.BASE_SPEED
var ignore_walk:=false
var fixed_frame=null
var fixed_flip:=false
var motion: Dictionary={}
var animation: Dictionary={}
var animation_ms:=0.0
var wait_ms:=0.0
var blocking:=false
var elapsed_ms:=0.0
var jump_ms:=0.0
var jump_v:=0.0
var owners: Dictionary={}
var location_index:=0

var advanced: Dictionary={}
var draw_offset:=Vector2.ZERO
var jitter:=false
var shake_ms:=0.0
var hide_shadow:=false
var overhead:=""
var overhead_ms:=0.0

func visual_offset() -> Vector2:
	if not jitter and shake_ms<=0: return draw_offset
	# Sampling by simulation time makes a paused or reconstructed pose stable.
	var step:=floori(elapsed_ms*Rules.HZ/1000.0)
	return draw_offset+Vector2(sin(step*17.1),cos(step*31.3))*(1.0 if jitter else 0.75)

func cancel_motion():
	advanced={}
	motion={}
	blocking=false

func begin_advanced(cmd: Dictionary):
	var t: Array=cmd.t
	if not located or t.size()<5 or t.size()%2==0 or str(t[2].v).to_lower() not in ["true","false"]:
		warn("advancedMove 缺少位置或参数错误")
		return
	var legs: Array=[]
	for k in range(3,t.size(),2):
		if not str(t[k].v).is_valid_int() or not str(t[k+1].v).is_valid_int():
			warn("advancedMove 需要整数对")
			return
		var pair:=Vector2(int(t[k].v),int(t[k+1].v))
		if pair.x!=0 and pair.y<0:
			warn("advancedMove 等待时间无效")
			return
		if pair!=Vector2.ZERO: legs.append(pair)
	if legs.is_empty():
		warn("advancedMove 空路径")
		return
	if not motion.is_empty() or advanced:
		warn("重叠的 advancedMove 替换已有移动")
	cancel_motion()
	advanced={"legs":legs,"cursor":0,"loop":Rules.truth(t,2),"stop_next":false,"rest":0.0,"speed":Rules.BASE_SPEED if farmer else speed,"j":cmd.j}
	advanced_leg()

func advanced_leg():
	motion={}
	if advanced.stop_next or (advanced.cursor>=advanced.legs.size() and not advanced.loop):
		cancel_motion()
		return
	if advanced.cursor>=advanced.legs.size(): advanced.cursor=0
	var pair: Vector2=advanced.legs[advanced.cursor]
	advanced.cursor+=1
	speed=advanced.speed
	if not ignore_walk:
		fixed_frame=null
		animation={}
	if pair.x!=0 and pair.y!=0:
		direction=posmod(int(pair.x),4)
		advanced.rest=pair.y
		return
	advanced.rest=0.0
	motion={"points":[position_px+pair*Rules.TILE],"time":0.0,"j":advanced.j}
	next_leg()

func stop_advanced(at_turn: bool):
	if advanced.is_empty(): return
	if at_turn: advanced.stop_next=true
	else: cancel_motion()

func looping() -> bool:
	return not advanced.is_empty() and advanced.loop and not advanced.stop_next

func spawn(data: Dictionary,config: Dictionary,scene: int):
	id=data.id
	farmer=id=="farmer"
	profile=config.duplicate(true)
	location_index=scene
	initial={"p":data.p,"dir":data.dir,"speed":Rules.BASE_SPEED,"frame":null,"flip":false,"ignore":false,"animation":{},"j":data.section}
	restart()

var height_base:=0.0
var gravity:=-0.5

func jump_height() -> float:
	var ticks:=jump_ms*Rules.HZ/1000.0
	return maxf(0,(height_base+ticks*(jump_v+gravity*0.5*(ticks+1)))/4.0)

func motion_left() -> float:
	if advanced and advanced.rest>0: return advanced.rest
	if motion.is_empty(): return INF
	return position_px.distance_to(motion.points.front())/Rules.px_per_ms(speed)


func warn(message: String):
	if message not in warnings: warnings.append(message)

func prepare(model,actor: String,scene: Dictionary,selected: int,config: Dictionary) -> bool:
	stop()
	commands.clear()
	warnings.clear()
	id=actor
	farmer=id=="farmer"
	location=scene.location
	profile=config.duplicate(true)
	var rows:=State.trace(model,id,scene.end)
	if rows.is_empty(): return false
	var first: int=maxi(rows[0].j+1,selected)
	prefix_count=0
	var begin:=first
	# A tile snapshot cannot recover a controller midway through a leg or pause.
	for row in rows:
		if row.j<first and row.op in ["advancedMove","animateHeight","shake","textAboveHead"]:
			begin=rows[0].j+1
			break
	initial=State.before(model,id,begin,true)
	var actions: Dictionary={}
	for row in rows:
		actions[row.j]=row
		if row.j<begin and row.op=="move":
			var args: Array=model.sections[row.j].t
			if (args.size()-1)%4==1 and Rules.truth(args,args.size()-1):
				warn("前序异步移动按已到达处理")
	# Keep global waits even when commands for other actors intervene.
	for j in range(begin,scene.end):
		var t: Array=model.sections[j].t
		if t.is_empty(): continue
		var op: String=t[0].v
		if op=="end": break
		var row: Dictionary=actions.get(j,{})
		if row.is_empty():
			if op=="move" and t.size()==2 and str(t[1].v).to_lower()=="false":
				op="waitForAllStationary"
			elif op not in ["pause","waitForAllStationary","stopAdvancedMoves"]:
				if op in ["addTemporaryActor","skippable"]: continue
				if op=="move" and not t.any(func(token): return token.v==id): continue
				if t.size()>1 and model.actors.has(t[1].v) and t[1].v!=id: continue
				warn(String(TranslationServer.translate("跳过 "))+op)
				continue
		if j<first: prefix_count+=1
		commands.append({"op":op,"j":j,"t":t.duplicate(true),"slot":row.get("slot",0)})
	if commands.size()<=prefix_count: return false
	restart()
	return running

func restart():
	stop()
	index=0
	elapsed_ms=0
	located=initial.p!=null
	position_px=Vector2(initial.p)*Rules.TILE if located else Vector2.ZERO
	position_px+=initial.get("pixel_offset",Vector2.ZERO)
	draw_offset=initial.get("draw_offset",Vector2.ZERO)
	hide_shadow=initial.get("hide_shadow",false)
	jitter=initial.get("jitter",false)
	direction=clampi(initial.dir,0,3)
	speed=initial.speed if initial.speed>0 else Rules.BASE_SPEED
	ignore_walk=initial.ignore
	fixed_frame=initial.frame
	fixed_flip=farmer and initial.flip
	animation=initial.animation.duplicate(true)
	if not animation.is_empty(): warn("前序动画从首帧恢复")
	section=initial.j
	caption="开始"
	running=true
	if prefix_count>0:
		advance(0,prefix_count)
		if index!=prefix_count or blocking or wait_ms>0:
			warn("单角色推演超过上限")
			stop()

func stop():
	owners.clear()
	advanced={}
	draw_offset=Vector2.ZERO
	shake_ms=0
	jitter=false
	hide_shadow=false
	overhead=""
	overhead_ms=0
	height_base=0
	gravity=-0.5
	jump_ms=0
	jump_v=0
	emote_id=-1
	emote_ms=0.0
	running=false
	paused=false
	motion={}
	animation={}
	animation_ms=0
	wait_ms=0
	blocking=false

func pose() -> Dictionary:
	var frame=fixed_frame
	var flip: bool=fixed_flip if frame!=null else (direction==3 and profile.get("flip_left",farmer))
	if frame==null:
		frame=profile.get("dirs",Rules.FARMER_DIRS if farmer else Rules.NPC_DIRS)[direction]
	if not animation.is_empty():
		var seq: Array=animation.frames
		frame=seq[floori(animation_ms/animation.ms)%seq.size()]
		flip=animation.flip
	elif not motion.is_empty() and not ignore_walk:
		var walk:=Rules.walk(farmer,profile,direction,speed)
		frame=walk.frames[floori(motion.time/walk.ms)%walk.frames.size()]
		flip=walk.flip
	return {"offset":visual_offset(),"shadow":not hide_shadow,"overhead":overhead,"lift":jump_height(),"emote":Emotes.frame(emote_id,emote_ms),"id":id,"pixel":position_px,"dir":direction,"frame":int(frame),"flip":flip,"visible":located}

func begin_move(cmd: Dictionary):
	var k: int=cmd.slot
	var t: Array=cmd.t
	if not located or speed<=0:
		warn("跳过无法定位或速度非正的移动")
		return
	var delta:=Vector2(int(t[k+1].v),int(t[k+2].v))*Rules.TILE
	var target:=position_px+delta
	var points: Array=[]
	if delta.x!=0 and delta.y!=0:
		warn("双轴 move 按先 X 后 Y 近似")
		points.append(Vector2(target.x,position_px.y))
	if delta!=Vector2.ZERO: points.append(target)
	var facing:=Rules.parse_dir(t[k+3].v)
	motion={"points":points,"end_dir":facing,"time":0.0,"j":cmd.j}
	blocking=not ((t.size()-1)%4==1 and Rules.truth(t,t.size()-1))
	if not ignore_walk:
		fixed_frame=null
		animation={}
	next_leg()

func next_leg():
	if motion.points.is_empty():
		if advanced:
			advanced_leg()
			return
		if motion.end_dir in [0,1,2,3]: direction=motion.end_dir
		else: warn("特殊结束朝向保留行走方向")
		motion={}
		blocking=false
		if not farmer: speed=Rules.BASE_SPEED
		fixed_frame=null
		animation={}
		return
	var diff: Vector2=motion.points.front()-position_px
	if not ignore_walk:
		if diff.x!=0: direction=1 if diff.x>0 else 3
		else: direction=2 if diff.y>0 else 0

func execute(cmd: Dictionary):
	var t: Array=cmd.t
	caption=cmd.op
	if cmd.op not in ["pause","waitForAllStationary"]: section=cmd.j
	match cmd.op:
		"advancedMove":
			begin_advanced(cmd)
		"stopAdvancedMoves":
			stop_advanced(t.size()>1 and t[1].v=="next")
		"positionOffset","drawOffset":
			if t.size()<4 or not str(t[2].v).is_valid_int() or not str(t[3].v).is_valid_int():
				warn("无效偏移")
				return
			var offset:=Vector2(int(t[2].v),int(t[3].v))
			if cmd.op=="drawOffset": draw_offset=offset
			else:
				position_px+=offset*Rules.TILE/Rules.GAME_TILE
				if not Rules.truth(t,4): wait_ms=1000.0/Rules.HZ
		"shake":
			if t.size()>2 and str(t[2].v).is_valid_int() and not farmer: shake_ms=maxf(0,float(t[2].v))
			else: warn("shake 仅适用于 NPC，需指定毫秒数")
		"textAboveHead":
			if not farmer and t.size()>2:
				overhead=cmd.get("text",t[2].v)
				overhead_ms=3000
			else: warn("textAboveHead 需要 NPC 和文字")
		"hideShadow":
			if t.size()>2 and str(t[2].v).to_lower() in ["true","false"]: hide_shadow=Rules.truth(t,2)
			else: warn("hideShadow 需要布尔值")
		"startJittering","stopJittering":
			jitter=cmd.op=="startJittering"
		"animateHeight":
			for k in range(2,5):
				if k>=t.size() or (t[k].v!="keep" and not (str(t[k].v).is_valid_int() if k==2 else str(t[k].v).is_valid_float())):
					warn("无效 animateHeight")
					return
			height_base=jump_height()*4 if t[2].v=="keep" else float(t[2].v)
			jump_v=jump_v+gravity*jump_ms*Rules.HZ/1000 if t[4].v=="keep" else float(t[4].v)
			if t[3].v!="keep": gravity=float(t[3].v)
			jump_ms=0
		"jump":
			height_base=0
			gravity=-0.5
			jump_v=maxf(0,float(t[2].v)) if t.size()>2 else 8.0
			jump_ms=0
		"move":
			begin_move(cmd)
		"warp":
			position_px=Vector2(int(t[2].v),int(t[3].v))*Rules.TILE
			located=true
			if not motion.is_empty() or advanced: warn("传送取消未完成的移动")
			cancel_motion()
			if farmer:
				animation={}
				fixed_frame=null
		"speed":
			var value:=Rules.speed_value(farmer,int(t[2].v))
			if value<=0:
				warn("非正速度按默认速度预览")
				value=Rules.BASE_SPEED
			speed=value if not advanced else advanced.speed
		"faceDirection":
			direction=Rules.parse_dir(t[2].v)
			if farmer: animation={}
			fixed_frame=null
			if not Rules.truth(t,3): wait_ms=Rules.TURN_MS
		"pause":
			if t.size()>1 and str(t[1].v).is_valid_int(): wait_ms=maxf(0,float(t[1].v))
			else: warn("跳过无效 pause")
		"waitForAllStationary":
			if looping():
				warn("循环路径按本轮结束处理")
				advanced.loop=false
			blocking=not motion.is_empty() or not advanced.is_empty()
		"emote":
			var args:=PackedStringArray()
			for i in range(2,t.size()): args.append(t[i].v)
			if not Emotes.valid(args):
				warn("跳过无效 emote")
			elif emote_id>=0:
				if not Rules.truth(t,3):
					index-=1
					wait_ms=Emotes.DURATION-emote_ms
			else:
				emote_id=int(args[0])
				emote_ms=0
				if not Rules.truth(t,3): wait_ms=Emotes.DURATION
		"animate":
			animation=Rules.animation(t)
			animation_ms=0
			if animation.is_empty(): warn("跳过无效 animate")
		"stopAnimation":
			if farmer or animation.is_empty(): fixed_frame=null
			animation={}
			fixed_flip=false
			if not farmer and t.size()>2 and str(t[2].v).is_valid_int() and int(t[2].v)>=0:
				fixed_frame=int(t[2].v)
		"showFrame":
			animation={}
			fixed_frame=int(t[cmd.slot+1].v)
			fixed_flip=farmer and Rules.truth(t,cmd.slot+2)
		"ignoreMovementAnimation":
			ignore_walk=Rules.truth(t,2,true)
			if not ignore_walk and not motion.is_empty(): next_leg()
		_:
			warn(String(TranslationServer.translate("跳过 "))+cmd.op)

## Split a frame at task boundaries so changing FPS or rate doesn't lose elapsed time.
func advance(delta: float,until_index: int=-1):
	if not running or paused: return
	var budget:=INF if until_index>=0 else maxf(0,delta*1000.0*rate)
	for guard in range(4096):
		if not blocking and wait_ms<=0 and index<commands.size():
			if index==until_index: return
			var cmd: Dictionary=commands[index]
			# Two moves for the same actor cannot own its position concurrently.
			if cmd.op=="move" and advanced:
				stop_advanced(false)
				warn("普通移动终止高级路径")
			elif cmd.op=="move" and not motion.is_empty():
				blocking=true
				warn("同一角色重叠移动按顺序预览")
			else:
				index+=1
				execute(cmd)
				continue
		if index==commands.size() and looping(): advanced.loop=false
		var tail:=index==commands.size() and advanced.is_empty() and shake_ms<=0 and overhead_ms<=0 and motion.is_empty() and wait_ms<=0 and emote_id<0
		var cycle: float=0.0 if animation.is_empty() else float(animation.ms)*animation.frames.size()
		if tail and gravity<0 and (height_base>0 or jump_v>0): tail=false
		if tail and (animation.is_empty() or animation_ms>=cycle):
			stop()
			return
		if budget<=0: return
		var dt:=budget
		if overhead_ms>0: dt=minf(dt,overhead_ms)
		if shake_ms>0: dt=minf(dt,shake_ms)
		if wait_ms>0: dt=minf(dt,wait_ms)
		if tail: dt=minf(dt,cycle-animation_ms)
		if emote_id>=0: dt=minf(dt,Emotes.DURATION-emote_ms)
		dt=minf(dt,motion_left())
		tick_tasks(dt)
		budget-=dt
	# Yield very long runs of instant commands to the next process frame.

## The global scheduler owns the clock and supplies bounded time slices.
func tick_tasks(dt: float):
	var arrival:=motion_left()
	var cycle: float=0 if animation.is_empty() else float(animation.ms)*animation.frames.size()
	shake_ms=maxf(0,shake_ms-dt)
	overhead_ms=maxf(0,overhead_ms-dt)
	if overhead_ms<=0: overhead=""
	if jump_v!=0 or height_base!=0 or gravity>0:
		jump_ms+=dt
		if jump_height()<=0 and dt>0 and gravity<=0:
			jump_v=0
			height_base=0
			jump_ms=0
	if emote_id>=0:
		emote_ms+=dt
		if emote_ms>=Emotes.DURATION: emote_id=-1
	elapsed_ms+=dt
	wait_ms=maxf(0,wait_ms-dt)
	if not animation.is_empty():
		animation_ms+=dt
		if not animation.loop and animation_ms>=cycle: animation={}
	if advanced and advanced.rest>0:
		advanced.rest=maxf(0,advanced.rest-dt)
		if advanced.rest<=0: advanced_leg()
	elif not motion.is_empty():
		motion.time+=dt
		if dt>=arrival or is_equal_approx(dt,arrival):
			position_px=motion.points.pop_front()
			next_leg()
		else:
			position_px=position_px.move_toward(motion.points.front(),dt*Rules.px_per_ms(speed))
			if position_px==motion.points.front():
				motion.points.pop_front()
				next_leg()
