extends RefCounted
const Actor=preload("res://playback/actor_player.gd")
const Rules=preload("res://playback/rules.gd")
const Emotes=preload("res://playback/emotes.gd")
const Speech=preload("res://playback/dialogue.gd")
const Camera=preload("res://playback/camera.gd")
const Effects=preload("res://playback/effects.gd")
var effects=Effects.new()
var simultaneous:=false
var controllers_created:=false
var proceed_id:=""
const ACTOR_OPS=["positionOffset","drawOffset","advancedMove","shake","textAboveHead","hideShadow","startJittering","stopJittering","animateHeight","warp","speed","faceDirection","showFrame","animate","stopAnimation","jump","emote","ignoreMovementAnimation"]
const UNSUPPORTED="未支持指令"
const NOTICE_MS=2000.0
var handlers: Dictionary={}
var model=preload("res://event_script.gd").new()
var scenes: Array=[]
var resolve_actor: Callable
var profiles: Dictionary
var actors: Dictionary={}
var camera=Camera.new()
var speech=Speech.new()
var npc=preload("res://playback/npc_dialogue.gd").new()
var dialogue_key: Variant
var no_typing:=false
var translate: Callable
var resolve_map: Callable
var scene:=0
var pc:=3
var current:=-1
var completed:=2
var elapsed:=0.0
var running:=false
var paused:=false
var rate:=1.0
var stepping:=false
var seeking:=false
var wait_kind:=""
var wait_left:=0.0
var deferred_speech: Dictionary={}
var error:=""
var terminal:=false
var logged: Dictionary={}
var log_rows: Array=[]
var active: Dictionary={}
var histories: Dictionary={}
var recorded: Dictionary={}
var speech_start:=0.0
var retry:=false

const Flow=preload("res://playback/branches.gd")
var flow=Flow.new()
var script_key:="主事件"
var scripts: Dictionary={}
var conditions: Dictionary={}
var answers: Dictionary={}
var chosen: Dictionary={}
var choices: Array=[]
var previous_answer:=-1
var special:=false
var visited: Dictionary={}
var route: Array=[]
var next_pc:=-1
var issued:=false
var visits: Dictionary={}
var question_start:=0.0
var pending_seek:=-1
var snapshot:=false
var last_count:=0
const WAITING_CHOICE="等待回答"

func _init():
	for name in Effects.OPS: handlers[name]=screen_effect
	for name in ["stopAdvancedMoves","proceedPosition","beginSimultaneousCommand","endSimultaneousCommand"]: handlers[name]=control_motion
	for name in Flow.OPS: handlers[name]=branch_command
	for name in ACTOR_OPS: handlers[name]=actor_command
	for name in ["move","waitForAllStationary","halt"]: handlers[name]=movement
	for name in ["pause","precisePause","waitForViewport","waitForViewportMove"]: handlers[name]=timing
	for name in ["viewport","globalFade","globalFadeToClear","fade"]: handlers[name]=visual
	for name in ["addTemporaryActor","removeActor","removeTemporaryActor","changeLocation","changeToTemporaryMap","restoreMap","returnToPreviousMap"]: handlers[name]=location
	for name in ["speak","message","end"]: handlers[name]=dialogue

func log_line(text: String,j: int=-1):
	log_rows.append({"j":current if j<0 else j,"text":"%7.2f  #%d  %s"%[elapsed/1000.0,maxi(0,(current if j<0 else j)-2),text]})

func warn(text: String):
	var key:=text if text.begins_with("缺少") or text.begins_with("Missing ") else str(current)+":"+text
	if not logged.has(key):
		logged[key]=true
		log_line(tr("提示 · ")+tr(text))

func fail(text: String):
	error=text
	paused=true
	stepping=false
	warn(text)

func start(source: String,location_name: String,configs: Dictionary,target:=3) -> bool:
	stop()
	model.scan(source)
	flow=Flow.new()
	if model.sections.size()>=3: flow.compile(model,script_key,scripts)
	profiles=configs
	scenes=model.scene_layers(location_name)
	pc=3
	completed=2
	current=-1
	elapsed=0
	scene=0
	error=""
	terminal=false
	logged.clear()
	log_rows.clear()
	recorded.clear()
	camera.reset()
	if flow.invalid:
		fail(flow.invalid)
		return false
	if model.sections.size()<3:
		fail("请检查引号、转义和事件头")
		return false
	running=true
	if model.issue: warn(model.issue)
	for id in model.actors:
		if model.actors[id].section==2: spawn(id)
	load_scene(0)
	camera.setup(model.sections[1].t,actors)
	if target>3 or target==-1:
		simulate(target)
	return running

func simulate(target: int):
	seeking=true
	pending_seek=-1
	snapshot=target==-1
	for guard in 50000:
		if pc==target or not running or error: break
		if not issued: dispatch()
		if error or not running: break
		if wait_kind==WAITING_CHOICE:
			var plan: Array=answers.get(pc,[])
			var n: int=chosen.get(pc,[]).size()
			if n>=plan.size():
				pending_seek=target
				log_line("请选择前置回答")
				break
			var item=plan[n]
			if item is Dictionary and item.get("ms",0)>0:
				var ms: float=item.ms
				while ms>0:
					var part:=slice_ms(ms)
					if part<=0: break
					tick(part)
					ms-=part
			answer(item.index if item is Dictionary else item,false)
			if error: break
			if wait_kind==WAITING_CHOICE: continue
		if ready(): finish_command()
		else:
			var dt:=slice_ms(60000.0)
			if dt<=0: break
			tick(dt)
	seeking=false
	if not error and pending_seek<0 and target>=3 and (pc!=target or not running): fail("指定指令在该路线不可达或超出推演上限")
	if snapshot and wait_kind!=WAITING_CHOICE and not error:
		if running: fail("推演超出上限")
		else:
			paused=true
			running=true
			wait_kind="路线终点"

func stop():
	effects=Effects.new()
	simultaneous=false
	controllers_created=false
	proceed_id=""
	npc.clear()
	previous_answer=-1
	last_count=0
	special=false
	issued=false
	pending_seek=-1
	snapshot=false
	visited.clear()
	visits.clear()
	choices.clear()
	chosen.clear()
	route.clear()
	running=false
	paused=false
	stepping=false
	seeking=false
	for a in actors.values(): a.stop()
	actors.clear()
	active.clear()
	speech.clear()
	deferred_speech={}
	camera.cancel()
	wait_kind=""
	wait_left=0
	retry=false

func spawn(id: String):
	var a:=Actor.new()
	var data: Dictionary=model.actors[id]
	var config: Dictionary=profiles.get(id,{})
	if data.section!=2 and resolve_actor.is_valid(): config=resolve_actor.call(id,data.asset)
	a.spawn(data,config,scene)
	a.location=scenes[scene].location
	actors[id]=a

func load_scene(i: int):
	scene=i
	for a in actors.values():
		a.location_index=i
		a.location=scenes[i].location
	if resolve_map.is_valid():
		var dimensions: Vector2i=resolve_map.call(i)
		camera.bounds=Vector2(dimensions)*16
		if dimensions==Vector2i.ZERO: warn(String(TranslationServer.translate("缺少地图 "))+str(scenes[i].location))

func dispatch():
	if pc<3 or pc>=model.sections.size():
		running=false
		return
	current=pc
	issued=true
	next_pc=flow.links.get(pc,-1)
	if not retry:
		visits[pc]=visits.get(pc,0)+1
		if visits[pc]>128 or route.size()>=20000:
			fail("疑似循环跳转，达到推演上限")
			return
		route.append(pc)
	var t: Array=model.sections[pc].t
	var op: String="" if t.is_empty() else t[0].v
	if not retry: log_line(String(TranslationServer.translate("开始 [%s] "))%flow.records[pc].key+model.fragment(pc))
	retry=false
	if handlers.has(op): handlers[op].call(op,t)
	elif op and op!="skippable" and not op.begins_with("--"):
		warn(tr("未支持指令，即将跳过")+" · "+model.fragment(pc))
		if not seeking:
			wait_kind=UNSUPPORTED
			wait_left=NOTICE_MS
	update_tasks()

func finish_command():
	issued=false
	if not retry:
		if not active.has(pc): log_line(String(TranslationServer.translate("结束 "))+str(model.fragment(pc).get_slice(" ",0)))
		completed=pc
		visited[pc]=true
		pc=next_pc
		if stepping:
			stepping=false
			paused=true
	wait_kind=""
	wait_left=0
	if terminal or pc<3 or pc>=model.sections.size(): running=false

func step():
	if not running or error or wait_kind=="路线终点": return
	stepping=true
	paused=false
	if speech.open and wait_kind!=WAITING_CHOICE: confirm()
	advance(0)

func confirm():
	if paused or not running or not speech.open or wait_kind==WAITING_CHOICE: return
	speech.confirm()
	if not speech.open: close_speech()

func close_speech():
	recorded[dialogue_key]=elapsed-speech_start
	next_dialogue_part()

func ready() -> bool:
	match wait_kind:
		WAITING_CHOICE: return false
		"移动": return not actors.values().any(func(a):return not a.motion.is_empty() and a.advanced.is_empty())
		"全部静止": return not actors.values().any(func(a):return not a.motion.is_empty() or not a.advanced.is_empty())
		"指定角色":
			var actor=actors.get(proceed_id)
			if actor==null or actor.motion.is_empty(): return true
			if not controllers_created or actors.values().any(func(a):return not a.advanced.is_empty()): return false
			actor.cancel_motion()
			return true
		"镜头": return camera.pan_ms<=0
		"淡入淡出": return camera.fade_ms<=0
		"对话": return not speech.open
	return wait_left<=0

func advance(delta: float):
	if paused or not running: return
	var budget:=maxf(0,delta*rate*1000.0)
	for guard in 2048:
		if paused or not running: return
		if not issued: dispatch()
		if error or not running: return
		if ready():
			finish_command()
			continue
		if budget<=0: return
		if wait_kind==UNSUPPORTED:
			# This notice uses wall time. Freeze all simulation clocks until it expires.
			var used:=minf(wait_left,budget/rate)
			wait_left=maxf(0,wait_left-used)
			budget=maxf(0,budget-used*rate)
			continue
		var dt:=slice_ms(budget)
		if dt<=0:
			fail("等待任务未推进")
			return
		tick(dt)
		budget-=dt

func slice_ms(limit: float) -> float:
	var dt:=limit
	for a in actors.values():
		dt=minf(dt,a.motion_left())
		if a.emote_id>=0: dt=minf(dt,Emotes.DURATION-a.emote_ms)
		if not a.animation.is_empty() and not a.animation.loop:
			dt=minf(dt,a.animation.ms*a.animation.frames.size()-a.animation_ms)
		if a.jump_v>0 and a.height_base==0 and a.gravity==-0.5: dt=minf(dt,maxf(0.001,(a.jump_v*4-1)*1000/Rules.HZ-a.jump_ms))
	if wait_left>0: dt=minf(dt,wait_left)
	if camera.pan_ms>0: dt=minf(dt,camera.pan_ms)
	if camera.fade_ms>0: dt=minf(dt,camera.fade_ms)
	if speech.open and wait_kind!=WAITING_CHOICE and (speech.auto or seeking): dt=minf(dt,speech.remaining())
	return dt

func tick(dt: float):
	elapsed+=dt
	effects.tick(dt)
	for a in actors.values(): a.tick_tasks(dt)
	camera.tick(dt,actors)
	wait_left=maxf(0,wait_left-dt)
	if speech.open and wait_kind!=WAITING_CHOICE:
		speech.advance(dt,seeking)
		if not speech.open: close_speech()
	elif not deferred_speech.is_empty() and wait_left<=0: open_speech()
	elif wait_kind=="对话回放" and wait_left<=0: next_dialogue_part()
	update_tasks()

func update_tasks():
	var next: Dictionary={}
	for a in actors.values():
		for kind in a.owners.keys():
			var alive: bool=(kind=="move" and not a.motion.is_empty()) or (kind=="animate" and not a.animation.is_empty()) or (kind=="emote" and a.emote_id>=0) or (kind=="jump" and a.jump_v>0)
			match kind:
				"advancedMove": alive=not a.advanced.is_empty()
				"shake": alive=a.shake_ms>0
				"textAboveHead": alive=a.overhead_ms>0
				"startJittering": alive=a.jitter
				"animateHeight": alive=a.jump_height()>0 or a.jump_v!=0
			if alive:
				var j: int=a.owners[kind]
				next[j]=str(next.get(j,""))+a.id+" "+kind+" "
			else: a.owners.erase(kind)
	if effects.rising or effects.glow.a>0: next[effects.glow_j]="辉光"
	if effects.flash>0: next[effects.flash_j]="闪白"
	if camera.pan_ms>0: next[camera.pan_j]="镜头平移"
	if camera.fade_ms>0: next[camera.fade_j]="淡入淡出"
	for j in active:
		if not next.has(j) and j!=pc: log_line(String(TranslationServer.translate("后台结束 "))+str(active[j]),j)
	active=next

func timing(op: String,t: Array):
	if op.begins_with("wait"):
		wait_kind="镜头"
	elif model.integer(t,1):
		wait_kind="等待"
		wait_left=maxf(0,float(t[1].v))
	else: fail("无效等待时间")

func screen_effect(op: String,t: Array):
	if not effects.execute(op,t,pc): warn(String(TranslationServer.translate("画面参数错误 "))+model.fragment(pc))

func control_motion(op: String,t: Array):
	match op:
		"beginSimultaneousCommand","endSimultaneousCommand":
			var opening:=op=="beginSimultaneousCommand"
			if opening==simultaneous: warn("同帧指令块未配对")
			simultaneous=opening
		"stopAdvancedMoves":
			if t.size()>1 and t[1].v!="next":
				fail("stopAdvancedMoves 仅接受 next 或省略参数")
				return
			for a in actors.values(): a.stop_advanced(t.size()>1)
		"proceedPosition":
			if t.size()<2 or not actors.has(t[1].v):
				fail("proceedPosition 缺少有效角色")
				return
			proceed_id=t[1].v
			var a=actors[proceed_id]
			if a.looping() and not a.advanced.legs.any(func(v):return v.x!=0 and v.y!=0):
				fail("循环移动没有停顿，无法等待角色静止")
				return
			wait_kind="指定角色"

func movement(op: String,t: Array):
	if op=="halt":
		# Halt clears ordinary movement. NPCController resumes on its next update.
		for a in actors.values():
			if a.advanced.is_empty(): a.cancel_motion()
		return
	if op=="waitForAllStationary":
		if actors.values().any(func(a):return a.looping()):
			fail("循环移动无法自行结束，请检查 stopAdvancedMoves")
			return
		wait_kind="全部静止"
		return
	var async_move:=op=="move" and (t.size()-1)%4==1 and Rules.truth(t,t.size()-1)
	if op=="move":
		if (t.size()-1)%4 not in [0,1] or ((t.size()-1)%4==1 and str(t.back().v).to_lower() not in ["true","false"]):
			fail("move 参数组不完整")
			return
		for k in range(1,t.size()-3,4):
			if not model.integer(t,k+1) or not model.integer(t,k+2) or not actors.has(t[k].v):
				fail(String(TranslationServer.translate("无效移动目标 "))+str(t[k].v))
				return
		for k in range(1,t.size()-3,4):
			var a=actors[t[k].v]
			if not a.motion.is_empty() or a.advanced:
				warn(String(TranslationServer.translate("忽略仍在移动角色的重复 move："))+a.id)
				continue
			a.execute({"op":"move","j":pc,"slot":k,"t":t})
			a.owners.move=pc
			for w in a.warnings: warn(w)
			a.warnings.clear()
	if not async_move: wait_kind="移动"

func actor_command(op: String,t: Array):
	var slot:=0 if (op=="showFrame" and t.size()==2) or op in ["startJittering","stopJittering"] else 1
	var id: String="farmer" if slot==0 else (t[1].v if t.size()>1 else "")
	if not actors.has(id):
		fail(String(TranslationServer.translate("角色未出场："))+id)
		return
	var a=actors[id]
	if op=="jump" and t.size()>2 and not str(t[2].v).is_valid_float():
		warn("跳过无效 jump")
		return
	if op in ["warp","speed","showFrame"] and (not model.integer(t,slot+1) or (op=="warp" and not model.integer(t,3))):
		fail(String(TranslationServer.translate("参数缺失或无效："))+op)
		return
	if op=="faceDirection" and (t.size()<3 or Rules.parse_dir(t[2].v)<0):
		fail("无效朝向")
		return
	if op=="emote" and a.emote_id>=0:
		if not Rules.truth(t,3):
			wait_kind="表情"
			wait_left=Emotes.DURATION-a.emote_ms
			retry=true
		return
	a.wait_ms=0
	var cmd:={"op":op,"j":pc,"slot":slot,"t":t}
	if op=="textAboveHead" and t.size()>2: cmd.text=translated(t[2].v)
	a.execute(cmd)
	if simultaneous and op=="positionOffset": a.wait_ms=0
	if op=="advancedMove" and a.advanced: controllers_created=true
	if op=="animateHeight": a.owners.erase("jump")
	if op=="jump": a.owners.erase("animateHeight")
	if op in ["advancedMove","shake","textAboveHead","startJittering","animateHeight","animate","emote","jump"]: a.owners[op]=pc
	if a.wait_ms>0:
		wait_kind="表情" if op=="emote" else ("像素偏移" if op=="positionOffset" else "转向")
		wait_left=a.wait_ms
	for w in a.warnings: warn(w)
	a.warnings.clear()

func visual(op: String,t: Array):
	if op in ["globalFade","globalFadeToClear"] and camera.fade_ms>0:
		wait_kind="淡入淡出"
		retry=true
		return
	var result: String=camera.execute(op,t,actors,pc)
	if result=="error": fail("镜头或画面参数无效")
	else: wait_kind=result

func location(op: String,t: Array):
	if op=="addTemporaryActor":
		# Resolve the declaration which actually ran. Other answers can reuse the ID.
		var local:=Flow.ScriptModel.new()
		local.scan("none/follow//"+model.fragment(pc))
		if local.actors.size()!=1:
			fail("临时角色参数无效")
			return
		var id: String=local.actors.keys()[0]
		if actors.has(id):
			fail(String(TranslationServer.translate("临时角色已出场 "))+id)
			return
		model.actors[id]=local.actors[id].duplicate()
		model.actors[id].section=pc
		spawn(id)
	elif op in ["removeActor","removeTemporaryActor"]:
		if t.size()<2 or not actors.has(t[1].v):
			fail("移除目标缺失或尚未出场")
			return
		actors.erase(t[1].v)
	elif op in ["restoreMap","returnToPreviousMap"]:
		load_scene(camera.previous_scene)
	else:
		for i in scenes.size():
			if scenes[i].start==pc:
				if op=="changeToTemporaryMap": camera.previous_scene=scene
				load_scene(i)
				return
		fail("无效地图切换")

func dialogue(op: String,t: Array):
	if op=="end":
		terminal=true
		if t.size()<2: return
		if t[1].v!="dialogue":
			warn(String(TranslationServer.translate("按事件结束处理，未执行结束副作用："))+model.fragment(pc))
			return
	var k:=3 if op=="end" else (2 if op=="speak" else 1)
	if t.size()<=k:
		fail("对话参数不完整")
		return
	var line: String=t[k].v
	if translate.is_valid(): line=translate.call(t[k])
	if "{{i18n:" in line or line.begins_with("Strings\\"): warn(String(TranslationServer.translate("未找到本地译文 "))+line)
	deferred_speech={"id":t[k-1].v if k>1 else "","line":line,"instant":op=="message"}
	wait_kind="等待开口"
	wait_left=500 if op=="speak" else 0
	if wait_left==0: open_speech()

func open_speech():
	var data:=deferred_speech
	deferred_speech={}
	npc.begin(data.id,data.line)
	no_typing=data.instant
	next_dialogue_part()

func next_dialogue_part():
	var part: Dictionary=npc.next(conditions)
	for warning in npc.warnings: warn(warning)
	npc.warnings.clear()
	wait_kind=""
	if part.has("error"):
		fail(part.error)
		return
	if part.is_empty(): return
	if part.has("options"):
		speech.clear()
		speech.open=true
		speech.instant=true
		speech.speaker=npc.speaker
		speech.pages.append({"text":part.title,"expression":0})
		speech.choices.assign(part.answers)
		question_start=elapsed
		wait_kind=WAITING_CHOICE
		return
	speech_start=elapsed
	dialogue_key=pc
	if npc.interactive: dialogue_key=str([pc,visits[pc],npc.serial,part.line])
	if not speech.begin(npc.speaker,part.line,no_typing):
		warn(tr("未支持指令，即将跳过")+" · "+model.fragment(pc))
		if not seeking:
			wait_kind=UNSUPPORTED
			wait_left=NOTICE_MS
		return
	wait_kind="对话"
	if seeking and histories.has(dialogue_key):
		speech.clear()
		wait_left=histories[dialogue_key]
		wait_kind="对话回放"
		if wait_left<=0: next_dialogue_part()
	elif seeking and not speech.auto:
		warn("无手动阅读记录，按自动阅读时长重建")

func translated(text: String) -> String:
	return translate.call({"v":text}) if translate.is_valid() else text

func jump_to(name: String):
	var key: String=flow.records[pc].key
	if not flow.labels[key].has(name):
		fail(String(TranslationServer.translate("找不到标签 "))+name)
		return
	next_pc=flow.labels[key][name]
	log_line(String(TranslationServer.translate("跳转 → "))+name)

func answer(index: int,resume:=true):
	if paused or wait_kind!=WAITING_CHOICE or error: return
	var internal: bool=not npc.question.is_empty()
	var q: Dictionary=npc.question if internal else flow.questions[pc]
	if index<0 or index>=q.answers.size():
		fail("前置回答索引无效")
		return
	if not internal:
		previous_answer=index
		last_count=q.answers.size()
	if not chosen.has(pc): chosen[pc]=[]
	var item:={"j":pc,"index":index,"ms":elapsed-question_start,"label":q.answers[index],"title":q.title}
	chosen[pc].append(item)
	choices.append(item)
	log_line(String(TranslationServer.translate("选择 [%d] %s"))%[index,q.answers[index]])
	speech.clear()
	wait_kind=""
	if internal:
		var option: Dictionary=q.options[index]
		if option.has("key"): log_line(String(TranslationServer.translate("NPC 回答 %s · 好感 %+d · %s"))%[option.id,option.points,option.key])
		npc.choose(index)
		next_dialogue_part()
	elif q.op=="quickQuestion":
		next_pc=q.entries[index]
	elif q.op=="choose":
		if q.targets[index] not in ["","_"]: jump_to(q.targets[index])
	elif q.key.begins_with("fork") and int(q.key.substr(4))==index: special=not special
	if resume and not error:
		if ready(): finish_command()
		if snapshot or pending_seek>=3: simulate(pending_seek)
		advance(0)

func test_condition(key: String,query: bool) -> bool:
	if query and key.to_upper() in ["TRUE","FALSE"]: return key.to_upper()=="TRUE"
	if not query and npc.seen.has(key): return true
	if conditions.has(key): return conditions[key]
	fail(String(TranslationServer.translate("需在路线中指定模拟条件："))+key)
	return false

func branch_command(op: String,t: Array):
	if flow.problems.has(pc):
		if op=="splitSpeak": warn(flow.problems[pc])
		elif op not in ["goto","fork","switchEvent"]:
			fail(flow.problems[pc])
			return
	if op in Flow.QUESTIONS:
		var q: Dictionary=flow.questions[pc]
		if op=="question" and q.key!="null" and not q.key.begins_with("fork"):
			fail(String(TranslationServer.translate("含特殊问答键，未模拟游戏专用逻辑 "))+q.key)
			return
		speech.clear()
		speech.open=true
		speech.instant=true
		speech.pages.append({"text":translated(q.title),"expression":0})
		for choice in q.answers: speech.choices.append(translated(choice))
		question_start=elapsed
		wait_kind=WAITING_CHOICE
	elif op=="splitSpeak":
		var lines:=Flow.replies(t)
		wait_left=500
		wait_kind="等待开口"
		if previous_answer<0 or previous_answer>=lines.size():
			warn("没有对应回答，跳过 splitSpeak")
			return
		if lines.size()!=last_count: warn("回复与回答数量不匹配")
		deferred_speech={"id":t[1].v,"line":translated(str(lines[previous_answer]).strip_edges()),"instant":false}
	elif op=="resetVariable":
		special=false
	elif op=="goto":
		if t.size()<2:
			fail("goto 缺少目标")
			return
		for i in range(1,t.size(),2):
			if i+1>=t.size() or test_condition(Flow.value(t[i+1]),true):
				jump_to(t[i].v)
				return
			if error: return
	elif op in ["fork","switchEvent"]:
		if op=="fork":
			if t.size()<2:
				fail("fork 缺少目标")
				return
			if t.size()==2 and not special: return
			if t.size()>2 and not test_condition(t[1].v,false): return
			if Rules.truth(t,3):
				fail("翻译键脚本需要游戏资源解析")
				return
		var name:=Flow.target(t)
		if flow.problems.has(pc) or not flow.starts.has(name):
			fail(flow.problems.get(pc,String(TranslationServer.translate("无效脚本 "))+name))
			return
		next_pc=flow.starts[name]
		log_line(String(TranslationServer.translate("替换脚本 → "))+name)
