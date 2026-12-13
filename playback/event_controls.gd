extends HBoxContainer
const Runtime=preload("res://playback/event_player.gd")
const View=preload("res://map_view.gd")
const SpeechBox=preload("res://playback/dialogue_box.gd")
var ui
var plan: Dictionary={}
var last_answers: Dictionary={}
var use_previous:=true
var route_key:=""
var current_group:=""
var runtime=Runtime.new()
var active:=false
var start_index:=3
var selected:=-1
var pause_button: Button
var auto_dialogue: CheckBox
var status: Label
var log_panel: VBoxContainer
var log_list: ItemList
var reason: Label
var tracking:=true
var observer:=false
var cache: Dictionary={}
var locked: Array=[]
var saved: Dictionary={}
var stage:=ColorRect.new()
var world=View.new()
var shade:=ColorRect.new()
var box=SpeechBox.new()
var last_scene:=-1
var last_current:=-1
var last_tasks: Array=[]
var chips: Dictionary={}
var history: Dictionary={}
var history_source:=""
var picked:=-1
var observer_zoom:=1.0
var read_speed: SpinBox
var follow_toggle: CheckBox
var notice:=Label.new()
var settings: HBoxContainer
var observer_origin:=Vector2.ZERO
var last_size:=Vector2.ZERO

const Workspace=preload("res://workspace_ui.gd")

func setup(editor,parent: VBoxContainer):
	ui=editor
	Workspace.panel(parent,self,10,5)
	Workspace.heading(self,"事件播放")
	Workspace.accent(ui.button(self,"播放全部",func(): start(3)))
	ui.button(self,"从所选播放",func(): start(selection()))
	pause_button=ui.button(self,"暂停",toggle_pause)
	ui.button(self,"停止",stop)
	ui.button(self,"重播",func(): start(start_index))
	ui.button(self,"单步",step)
	add_child(VSeparator.new())
	var rates=ui.menu(self,["0.5×","1×","2×","4×"])
	rates.custom_minimum_size.x=73
	rates.size_flags_horizontal=SIZE_SHRINK_BEGIN
	rates.select(1)
	rates.item_selected.connect(func(i): runtime.rate=Runtime.Rules.RATES[i])
	auto_dialogue=add_toggle("自动对话",true,func(on): runtime.speech.auto=on)
	add_child(VSeparator.new())
	status=ui.label(self,"就绪")
	status.size_flags_horizontal=SIZE_EXPAND_FILL
	status.clip_text=true
	ui.button(self,"预览路线",route_dialog)
	settings=HBoxContainer.new()
	var tray:=Workspace.panel(parent,settings,10,5)
	tray.hide()
	var options=ui.button(self,"播放设置",func():tray.visible=not tray.visible)
	options.toggle_mode=true
	add_toggle("日志",false,func(on):log_panel.visible=on)
	Workspace.heading(settings,"自动阅读")
	var read_ms:=SpinBox.new()
	read_speed=read_ms
	read_ms.custom_minimum_size.x=108
	read_ms.min_value=30
	read_ms.max_value=500
	read_ms.step=10
	read_ms.value=100
	read_ms.suffix="ms/字"
	read_ms.tooltip_text="自动阅读时长，另加每页 500 ms"
	read_ms.value_changed.connect(func(v): runtime.speech.read_ms=v)
	settings.add_child(read_ms)
	var follow:=add_toggle("跟随气泡",true,func(on):
		tracking=on
		if on: last_current=-1)
	var mode:=add_toggle("观察模式",false,func(on):
		observer=on
		if active: render())
	follow_toggle=follow
	follow.reparent(settings)
	mode.reparent(settings)
	log_panel=VBoxContainer.new()
	parent.add_child(log_panel)
	log_panel.hide()
	reason=ui.label(log_panel,"双击记录可定位指令")
	reason.clip_text=true
	log_list=ItemList.new()
	log_list.custom_minimum_size.y=85
	log_panel.add_child(log_list)
	log_list.item_activated.connect(func(i): locate(log_list.get_item_metadata(i)))
	pause_button.disabled=true
	stage.color=Color.BLACK
	stage.clip_contents=true
	world.mouse_filter=Control.MOUSE_FILTER_IGNORE
	shade.mouse_filter=Control.MOUSE_FILTER_IGNORE
	world.grid=false
	world.cinema=true
	runtime.speech.wrap=paginate
	stage.add_child(world)
	stage.add_child(shade)
	stage.add_child(box)
	stage.add_child(notice)
	notice.mouse_filter=Control.MOUSE_FILTER_IGNORE
	notice.set_anchors_and_offsets_preset(PRESET_TOP_WIDE)
	notice.horizontal_alignment=HORIZONTAL_ALIGNMENT_CENTER
	notice.clip_text=true
	notice.add_theme_stylebox_override("normal",Workspace.box("#453820",10,8))
	notice.add_theme_color_override("font_color",Color("#ffe29b"))
	notice.hide()
	box.answered.connect(func(i):
		runtime.answer(i)
		last_current=-1
		render())
	stage.gui_input.connect(stage_input)
	box.advance_requested.connect(func():
		runtime.confirm()
		render())

func add_toggle(title: String,on: bool,callback: Callable) -> CheckBox:
	var c:=CheckBox.new()
	c.text=title
	c.button_pressed=on
	c.toggled.connect(callback)
	add_child(c)
	return c

func selection() -> int:
	if selected>=3: return selected
	if ui.command_menu.selected>0: return ui.command_menu.get_item_metadata(ui.command_menu.selected)
	return maxi(3,ui.view.active_section)

func start(j: int,once:=false):
	if active: stop()
	if ui.row_index<0 or ui.row_index>=ui.doc.rows.size():
		ui.note("请先选择事件")
		return
	if ui.model.bare:
		ui.note("该分支继承主事件的角色和镜头，请从主事件的「路线…」指定分支内起点")
		return
	ui.stop_playback()
	ui.cancel_move()
	ui.view.drag=""
	active=true
	picked=-1
	start_index=j
	saved={"tab":ui.tabs.current_tab,"scroll":ui.bubbles.get_parent().scroll_vertical,"message":ui.message.text,"dialog":ui.dialogue_panel.visible,"paused":ui.timer.paused,"selected":selected,"map_label":ui.map_info.text}
	ui.timer.paused=true
	ui.dialogue_panel.hide()
	ui.tabs.current_tab=0
	stage.show()
	stage.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	world.textures=ui.view.textures
	world.emote_sheet=ui.view.emote_sheet
	world.profiles=ui.view.profiles.duplicate()
	world.front_extra_row=ui.view.front_extra_row
	world.viewport_px=ui.view.viewport_px
	world.game_scale=ui.view.game_scale
	box.atlas=ui.dialogue_panel.atlas
	lock_editor()
	chips.clear()
	current_group=""
	log_list.clear()
	last_scene=-1
	last_current=-1
	last_tasks=[]
	cache.clear()
	if ui.loaded_map_path and not ui.view.map.is_empty(): cache[ui.loaded_map_path]=ui.view.map
	var source_key: String=str(ui.row_index)+":"+ui.source_path+":"+ui.model.source+":"+str(Runtime.Flow.catalog(ui.doc.rows,ui.doc.rows[ui.row_index].location).hash())
	if history_source!=source_key:
		history.clear()
		last_answers.clear()
		history_source=source_key
	runtime.histories=history.duplicate()
	runtime.camera.extent=world.viewport_px/world.game_scale
	runtime.script_key=ui.doc.rows[ui.row_index].key
	runtime.scripts=Runtime.Flow.catalog(ui.doc.rows,ui.doc.rows[ui.row_index].location)
	runtime.answers=last_answers.duplicate(true) if use_previous and j!=3 else {}
	runtime.answers.merge(plan,true)
	runtime.translate=func(token): return ui.translated_line(Runtime.Flow.value(token) if token.has("a") else token.v)
	runtime.npc.lookup=ui.npc_reply
	runtime.resolve_map=resolve_map
	runtime.resolve_actor=func(id,asset):
		var profile: Dictionary=ui.profiles.get(id,ui.profiles.get(asset,{})).duplicate()
		if not profile.has("path"):
			for folder in ui.config.folders:
				var path:=str(folder).path_join(str(asset)+".png")
				if FileAccess.file_exists(path):
					profile.path=path
					break
		return profile
	runtime.start(ui.model.source,ui.doc.rows[ui.row_index].location,ui.view.profiles,start_index)
	if not world.emote_sheet: runtime.warn("缺少 TileSheets/emotes.png")
	if not box.atlas: runtime.warn("缺少 LooseSprites/Cursors.png，使用备用对话框")
	if once: runtime.stepping=true
	runtime.advance(0)
	render()

func toggle_pause():
	if not active or runtime.error or runtime.wait_kind=="路线终点": return
	runtime.paused=not runtime.paused
	runtime.stepping=false
	render()

func step():
	if not active:
		start(3,true)
		return
	runtime.step()
	render()

func stop():
	if not active: return
	active=false
	history.merge(runtime.recorded,true)
	if not runtime.chosen.is_empty(): last_answers=runtime.chosen.duplicate(true)
	world.route=[]
	runtime.stop()
	box.hide()
	world.map={}
	world.actors={}
	world.event_poses={}
	world.effects=null
	stage.hide()
	cache.clear()
	unlock_editor()
	chips.clear()
	ui.rebuild_bubbles(false)
	ui.tabs.current_tab=saved.tab
	ui.bubbles.get_parent().set_deferred("scroll_vertical",saved.scroll)
	ui.dialogue_panel.visible=saved.dialog
	ui.timer.paused=saved.paused
	selected=saved.selected
	if selected>=3:
		for chip in ui.bubbles.get_children():
			if chip.has_method("progress") and chip.section==selected: chip.progress("selected")
	ui.map_info.text=saved.map_label
	ui.note(saved.message)
	pause_button.disabled=true
	pause_button.text="暂停"
	status.text="已停止"
	reason.text="双击记录可定位指令"

func _process(delta: float):
	if not active: return
	if not runtime.running and not runtime.error:
		stop()
		status.text="播放结束"
		return
	runtime.advance(delta)
	render()

func lock_editor():
	for c in ui.find_children("*","Control",true,false):
		if is_ancestor_of(c) or settings.is_ancestor_of(c) or log_panel.is_ancestor_of(c) or ui.bubbles.is_ancestor_of(c): continue
		if c is TextEdit:
			locked.append([c,"editable",c.editable])
			c.editable=false
		elif c is BaseButton:
			locked.append([c,"disabled",c.disabled])
			c.disabled=true
		elif c is LineEdit or c is SpinBox:
			locked.append([c,"editable",c.editable])
			c.editable=false
		elif c is ItemList or c is TabBar:
			locked.append([c,"mouse_filter",c.mouse_filter])
			locked.append([c,"focus_mode",c.focus_mode])
			c.mouse_filter=Control.MOUSE_FILTER_IGNORE
			c.focus_mode=Control.FOCUS_NONE

func unlock_editor():
	for item in locked:
		if is_instance_valid(item[0]): item[0].set(item[1],item[2])
	locked.clear()

func choose(j: int):
	selected=j
	if active:
		picked=j
		runtime.paused=true
		status.text=String(TranslationServer.translate("已选 #%d · 从所选播放"))%(j-2)
		pause_button.text="继续"
	else:
		for c in ui.bubbles.get_children():
			if c.has_method("progress") and c.section>=3: c.progress("selected" if c.section==j else "pending")
		status.text=String(TranslationServer.translate("已选 #%d"))%(j-2)
		ui.set_insert_at(j)

func build_chips(key: String):
	ui.clear(ui.bubbles)
	chips.clear()
	current_group=key
	for j in runtime.flow.groups.get(key,[]):
		var chip:=preload("res://script_bubble.gd").new()
		chip.monitoring=true
		chip.section=j
		var rec: Dictionary=runtime.flow.records[j]
		chip.text=("%d  "%(j-2) if rec.parent<0 else "    ↳ %d.%d  "%[rec.answer+1,rec.index+1])+runtime.flow.caption(j).left(70)
		chip.tooltip_text=runtime.model.fragment(j)
		chip.visible=rec.parent<0 or runtime.visited.has(j) or j==runtime.current
		chip.selected_for_play.connect(choose)
		ui.bubbles.add_child(chip)
		chips[j]=chip

func locate(j: int):
	if j<3: return
	if not active and runtime.flow.records.has(j) and j>=ui.model.sections.size():
		var record: Dictionary=runtime.flow.records[j]
		if record.key!=runtime.script_key:
			for i in ui.doc.rows.size():
				if ui.doc.rows[i].key==record.key and ui.doc.rows[i].location==ui.doc.rows[ui.row_index].location:
					ui.select_event(i)
					j=3+record.index if record.parent<0 else 3+runtime.flow.records[record.parent].index
					break
		elif record.parent>=0: j=record.parent
	if active:
		if runtime.flow.records.has(j) and current_group!=runtime.flow.records[j].key: build_chips(runtime.flow.records[j].key)
		choose(j)
		if chips.has(j): ui.bubbles.get_parent().ensure_control_visible(chips[j])
		return
	for i in ui.scenes.size():
		if j>=ui.scenes[i].start and j<ui.scenes[i].end:
			if i!=ui.scene_index: ui.select_scene(i)
			ui.tabs.current_tab=0
			choose(j)
			return

func sync_progress():
	var j: int=runtime.current
	var tasks: Array=runtime.active.keys()
	if last_current!=j or last_tasks!=tasks:
		if runtime.flow.records.has(j) and current_group!=runtime.flow.records[j].key: build_chips(runtime.flow.records[j].key)
		for k in chips:
			var rec: Dictionary=runtime.flow.records[k]
			if runtime.chosen.has(k):
				var pick: Dictionary=runtime.chosen[k].back()
				chips[k].text="✓ "+str(pick.label).left(24)+" · "+runtime.flow.caption(k).left(48)
			if rec.parent>=0:
				chips[k].visible=runtime.chosen.has(rec.parent) and runtime.chosen[rec.parent].back().index==rec.answer
			chips[k].progress("current" if k==j else ("background" if runtime.active.has(k) else ("done" if runtime.visited.has(k) else "pending")))
		if tracking and last_current!=j and chips.has(j):
			scroll_current.call_deferred(j)
		last_current=j
		last_tasks=tasks
	var added:=false
	while log_list.item_count<runtime.log_rows.size():
		var row: Dictionary=runtime.log_rows[log_list.item_count]
		var i:=log_list.add_item(row.text)
		log_list.set_item_metadata(i,row.j)
		log_list.set_item_tooltip(i,row.text)
		added=true
	if added:
		log_list.select(log_list.item_count-1)
		log_list.ensure_current_is_visible()
	notice.visible=runtime.wait_kind==Runtime.UNSUPPORTED
	if notice.visible:
		notice.text=tr("未支持指令，%.1f 秒后跳过")%[runtime.wait_left/1000.0]+"  ·  "+runtime.model.fragment(j)
	var wait: String=tr(runtime.error if runtime.error else runtime.wait_kind)
	reason.text=String(TranslationServer.translate("等待  "))+(wait if wait else String(TranslationServer.translate("无")))+String(TranslationServer.translate("    进行中  "))+" · ".join(runtime.active.values().map(func(v):return tr(v)))+String(TranslationServer.translate("    双击记录定位"))
	reason.tooltip_text=reason.text
	status.text="%d/%d  %.2f s  %s"%[chips[j].get_index()+1 if chips.has(j) else 0,chips.size(),runtime.elapsed/1000.0,tr("暂停") if runtime.paused else wait]
	if runtime.paused and picked>=3: status.text+=String(TranslationServer.translate(" · 选中 #%d"))%(picked-2)
	if current_group!=runtime.script_key: status.text=current_group+" "+status.text
	status.tooltip_text=reason.text
	pause_button.disabled=not runtime.error.is_empty()
	pause_button.text="继续" if runtime.paused else "暂停"
	if runtime.error:
		ui.note(("#%d  %s  ·  %s"%[maxi(0,j-2),tr(runtime.error),runtime.model.fragment(j) if chips.has(j) else ""]).left(155))
		if not log_panel.visible: reason.tooltip_text=runtime.error
	elif notice.visible: ui.note(notice.text)
	elif runtime.snapshot and runtime.paused: ui.note("路线终点 · 停止返回编辑，或点击路线切换回答")
	elif runtime.wait_kind==Runtime.WAITING_CHOICE: ui.note("等待选择 · 单击回答或用 ↑ ↓ 和回车确认")
	elif runtime.paused: ui.note("已暂停 · 继续或单步执行")
	elif runtime.speech.open: ui.note("点击对话框显示全文或继续")
	else: ui.note("黄色 · 当前指令    青色 · 后台执行    灰色 · 已完成    点击气泡可暂停并选择起点")

func scroll_current(j: int):
	await get_tree().process_frame
	if active and tracking and runtime.current==j and chips.has(j):
		ui.bubbles.get_parent().ensure_control_visible(chips[j])

func resolve_map(index: int) -> Vector2i:
	var name: String=runtime.scenes[index].location
	var occurrence:=0
	for i in index:
		if runtime.scenes[i].location==name: occurrence+=1
	var key=ui.binding_key(ui.source_path,ui.doc.rows[ui.row_index],name,occurrence)
	var binding: Dictionary=ui.config.scene_maps.get(key,{})
	var path: String=binding.get("path","")
	if not path and binding.has("id"): path=ui.map_path(binding.id,false)
	if not path or not FileAccess.file_exists(path): path=ui.map_path(name,false)
	if not path or not FileAccess.file_exists(path): path=ui.map_path(ui.config.location_links.get(name,name),false)
	if not cache.has(path):
		ui.loader.folders=ui.config.folders
		cache[path]=ui.loader.read(path) if path else {}
		if path:
			for issue in ui.loader.issues: runtime.warn(issue)
	# Indirect lookup avoids changing any editor map bindings.
	cache[index]=cache[path]
	return cache[index].get("size",Vector2i.ZERO)

func zone() -> Rect2:
	var extent: Vector2=runtime.camera.extent
	if observer:
		var rect:=Rect2(observer_origin+(runtime.camera.center-extent/2)*observer_zoom,extent*observer_zoom)
		var visible_part:=rect.intersection(Rect2(Vector2.ZERO,stage.size))
		if visible_part.size.x>=235 and visible_part.size.y>=125: return visible_part
		return Rect2(Vector2.ZERO,stage.size)
	var z:=minf(stage.size.x/extent.x,stage.size.y/extent.y)
	var size_px: Vector2=(extent*z).floor()
	return Rect2(((stage.size-size_px)/2).floor(),size_px)

func paginate(text: String,id: String) -> Array:
	box.zone=zone()
	box.full_name=ui.view.profiles.get(id,{}).get("label",id)
	box.portrait=ui.speaker_texture(id) if id else null
	if id and not box.portrait: runtime.warn(String(TranslationServer.translate("缺少肖像 "))+id)
	return box.paginate(text,id)

func render():
	var cam=runtime.camera
	if last_scene!=runtime.scene or last_size!=stage.size:
		last_scene=runtime.scene
		last_size=stage.size
		world.map=cache.get(runtime.scene,{})
		if runtime.scene<runtime.scenes.size():
			ui.map_info.text=String(TranslationServer.translate("预览 · %d  %s"))%[runtime.scene+1,runtime.scenes[runtime.scene].location]
		var dim: Vector2=Vector2(world.map.get("size",Vector2i(30,20)))*16
		observer_zoom=minf(stage.size.x/dim.x,stage.size.y/dim.y)*0.95
		observer_origin=(stage.size-dim*observer_zoom)/2
	var rect:=zone()
	if observer:
		world.position=Vector2.ZERO
		world.size=stage.size
		world.zoom=observer_zoom
		world.origin=observer_origin
		world.camera_pixel=cam.center
	else:
		world.position=rect.position
		world.size=rect.size
		world.zoom=rect.size.x/cam.extent.x
		world.origin=world.size/2-cam.center*world.zoom
		world.camera_pixel=null
	world.effects=runtime.effects
	world.actors.clear()
	world.event_poses.clear()
	for id in runtime.actors:
		var actor=runtime.actors[id]
		if not actor.located or actor.location_index!=runtime.scene: continue
		world.actors[id]=runtime.model.actors[id]
		world.profiles[id]=actor.profile
		world.event_poses[id]=actor.pose()
		if not world.texture(actor.profile.get("path","")): runtime.warn(String(TranslationServer.translate("缺少行走图 "))+id)
	world.queue_redraw()
	shade.position=rect.position
	shade.size=rect.size
	shade.color=Color(0,0,0,1 if cam.blackout else cam.alpha)
	if runtime.snapshot and runtime.paused and runtime.actors.has(ui.chosen) and world.route.is_empty():
		world.route=preload("res://actor_state.gd").executed(runtime,ui.chosen)
		world.active_section=runtime.current
	box.present(runtime.speech,rect,runtime.wait_kind==Runtime.WAITING_CHOICE)
	sync_progress()

func stage_input(e: InputEvent):
	if not active or not observer: return
	if e is InputEventMouseMotion and e.button_mask & MOUSE_BUTTON_MASK_MIDDLE:
		observer_origin+=e.relative
	elif e is InputEventMouseButton and e.pressed and e.button_index in [MOUSE_BUTTON_WHEEL_DOWN,MOUSE_BUTTON_WHEEL_UP]:
		var old:=observer_zoom
		observer_zoom=clampf(old*(1.25 if e.button_index==MOUSE_BUTTON_WHEEL_UP else 0.8),0.1,12)
		observer_origin=e.position-(e.position-observer_origin)*observer_zoom/old
 
func route_dialog():
	if active: stop()
	var f=Runtime.Flow.new()
	var copy=Runtime.Flow.ScriptModel.new()
	copy.scan(ui.model.source)
	if ui.model.bare or copy.sections.size()<3:
		ui.note("请从带初始化头的主事件选择路线")
		return
	f.compile(copy,ui.doc.rows[ui.row_index].key,Runtime.Flow.catalog(ui.doc.rows,ui.doc.rows[ui.row_index].location))
	if f.invalid:
		ui.note(f.invalid)
		return
	var nodes=ui.dialog("预览路线 · 不写入事件")
	var panel=nodes[1]
	var reuse:=CheckBox.new()
	reuse.text="中途起播和静态推演复用上次回答（完整播放仍手动选择）"
	reuse.button_pressed=use_previous
	panel.add_child(reuse)
	var scroll:=ScrollContainer.new()
	scroll.custom_minimum_size=Vector2(620,260)
	panel.add_child(scroll)
	var body:=VBoxContainer.new()
	body.size_flags_horizontal=SIZE_EXPAND_FILL
	scroll.add_child(body)
	var menus: Dictionary={}
	var targets: Array=[-1]
	var names:=["推演到路线终点，显示地图与路径"]
	for key in f.groups:
		for j in f.groups[key]:
			var rec=f.records[j]
			var prefix: String=key+" · "+str(j-2)+"  "
			if rec.parent>=0: prefix+="↳ "+f.questions[rec.parent].answers[rec.answer]+" · "
			names.append(prefix+f.caption(j).left(39))
			targets.append(j)
			if not f.questions.has(j): continue
			var q=f.questions[j]
			ui.label(body,prefix+q.title.left(45))
			var menu=ui.menu(body,[tr("未指定 · 等待选择或复用记录")]+q.answers)
			menu.auto_translate_mode=AUTO_TRANSLATE_MODE_DISABLED
			if plan.has(j): menu.select(clampi(plan[j][0]+1,0,q.answers.size()))
			menus[j]=menu
	ui.label(panel,"模拟邮件、回答 ID 或完整查询条件。每行一项，前缀 ! 表示不满足")
	var cond:=TextEdit.new()
	cond.custom_minimum_size.y=72
	panel.add_child(cond)
	var flags: Array=[]
	for key in runtime.conditions: flags.append(("" if runtime.conditions[key] else "!")+key)
	cond.text="\n".join(flags)
	var dest=ui.menu(panel,names)
	dest.clip_text=true
	nodes[0].ok_button_text="预览路线"
	var apply:=func():
		use_previous=reuse.button_pressed
		plan.clear()
		for j in menus:
			if menus[j].selected>0: plan[j]=[menus[j].selected-1]
		runtime.conditions.clear()
		for raw in cond.text.split("\n",false):
			var key=raw.strip_edges()
			runtime.conditions[key.trim_prefix("!")]=not key.begins_with("!")
	ui.button(panel,"只应用条件及回答",func():
		apply.call()
		nodes[0].queue_free())
	ui.open_dialog(nodes[0],func():
		apply.call()
		start(targets[dest.selected]))
