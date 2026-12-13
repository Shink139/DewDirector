extends Control
const Flow=preload("res://playback/branches.gd")
const BranchEditor=preload("res://branch_editor.gd")
const CameraTrack=preload("res://camera_track.gd")
const ActorState=preload("res://actor_state.gd")
const Emotes=preload("res://playback/emotes.gd")
const Player=preload("res://playback/actor_player.gd")
const Rules=preload("res://playback/rules.gd")
var player=Player.new()
var action_buttons: HBoxContainer
var playback_pause: Button
var playback_stop: Button
var playback_info: Label
var playback_rate:=1
var playback_loop:=false
var playback_start:=-1
var playback_row:=-1
var playback_hold:=0.0
var event_controls
var action_cursor:=-1
var preview_source:=""
var action_list: ItemList
const ScriptModel=preload("res://event_script.gd")
const FileModel=preload("res://event_file.gd")
const MapLoader=preload("res://map_loader.gd")
const FarmerFrames=preload("res://farmer_frames.gd")
const View=preload("res://map_view.gd")
var doc=FileModel.new()
var model=ScriptModel.new()
var loader=MapLoader.new()
var view: View
var config: Dictionary={"maps":{},"folders":[],"profiles":{}}
var profiles: Dictionary
var row_index:=0
var map_id:=""
var chosen:=""
var cam_index:=1
var message: Label
var coord: Label
var map_info: Label
var map_menu: OptionButton
var events: OptionButton
var actors: ItemList
var layers: VBoxContainer
var props: VBoxContainer
var original: TextEdit
var edited: TextEdit
var diff: TextEdit
var command_menu: OptionButton
var tabs: TabContainer
var timer: Timer
var animation: Array=[]
var anim_id:=""
var anim_step:=0
var looping:=true
var map_problem:=""
var ready_ui:=false
var source_path:=""
var source_hash:=""
var source_name:="event"
var scene_list: ItemList
var scene_index:=0
var scenes: Array=[]
var loaded_map_path:=""
var frame_preview: TextureRect
var frame_caption: Label
func content_root() -> String:
	var configured:=str(config.get("content_root",""))
	if configured: return configured
	for folder in config.folders:
		var dir:=str(folder).simplify_path()
		if dir.get_file() in ["Maps","Characters","Portraits","LooseSprites","TileSheets"]: dir=dir.get_base_dir()
		if DirAccess.dir_exists_absolute(dir.path_join("LooseSprites")): return dir
	return ""

var default_npcs: Dictionary={}
var custom_catalog:=ConfigFile.new()
var bubbles: HFlowContainer
var insert_marker: Button
var insert_at:=-1
var moving_actor:=""
var axis_preference:=0
var move_button: Button
var axis_order: OptionButton
var session_file:="user://last_workspace.json"
var map_library:=ConfigFile.new()
var dialogue_panel
var static_speech=preload("res://playback/dialogue.gd").new()
var translations: Dictionary={}

const Workspace=preload("res://workspace_ui.gd")
var inspector_tab:=0

var product_name:=str(ProjectSettings.get_setting("application/config/name"))
var version_text:=str(ProjectSettings.get_setting("application/config/version"))
var subtitle:=str(ProjectSettings.get_setting("application/config/description"))

func _ready():
	get_window().title="%s %s — %s" % [product_name,version_text,subtitle]
	var font:=SystemFont.new()
	font.font_names=PackedStringArray(["Microsoft YaHei UI","Microsoft YaHei","Noto Sans CJK SC","Segoe UI"])
	theme=Theme.new()
	theme.default_font=font
	theme.default_font_size=14
	RenderingServer.set_default_clear_color(Color("#101722"))
	preload("res://localization.gd").install()
	open_settings()

var workspace: Control
var assets
var grid_toggle: CheckButton
var depth_toggle: CheckBox
var vanilla_profiles: Dictionary={}

func open_settings(force_setup:=false):
	if ready_ui:
		event_controls.stop()
		stop_playback()
		workspace.hide()
	var panel=preload("res://preferences.gd").new()
	add_child(panel)
	panel.setup(self,force_setup)

func project_config() -> Dictionary:
	var saved:=config.duplicate(true)
	var base:=str(saved.get("content_root",""))
	saved.erase("content_root")
	saved.erase("events")
	for key in vanilla_profiles:
		if saved.profiles.get(key)==vanilla_profiles[key]: saved.profiles.erase(key)
	if base:
		for sub in ["Maps","Characters"]: saved.folders.erase(base.path_join(sub))
		for key in saved.maps.keys():
			if saved.maps[key]==assets.maps.get(key): saved.maps.erase(key)
	return saved

func bind_assets():
	config.content_root=assets.root
	config.maps.merge(assets.maps,false)
	if not config.maps.has("Demo"): config.maps.Demo="res://sample/garden.tmx"
	for sub in ["Maps","Characters"]:
		var folder: String=assets.root.path_join(sub)
		if folder not in config.folders: config.folders.append(folder)
	merge_map_library()
	profiles=config.profiles
	default_npcs=assets.catalog.duplicate(true)
	load_character_catalog(false)
	view.textures.clear()
	view.textures["builtin://farmer"]=preload("res://farmer_sheet.gd").build(assets.farmer)
	translations.clear()
	loader.tile_cache.clear()
	event_controls.cache.clear()
	loaded_map_path=""
	load_playback_assets()

func apply_preferences(cfg: ConfigFile):
	grid_toggle.button_pressed=cfg.get_value("ui","grid",true)
	depth_toggle.button_pressed=cfg.get_value("ui","depth",false)
	event_controls.auto_dialogue.button_pressed=cfg.get_value("ui","auto",true)
	event_controls.follow_toggle.button_pressed=cfg.get_value("ui","follow",true)
	event_controls.read_speed.value=cfg.get_value("ui","read_ms",100)
	event_controls.runtime.speech.read_ms=event_controls.read_speed.value

func enter_editor(index,cfg: ConfigFile):
	if ready_ui: config=project_config()
	else:
		event_controls=preload("res://playback/event_controls.gd").new()
		view=View.new()
		timer=Timer.new()
		dialogue_panel=preload("res://playback/dialogue_box.gd").new()
	assets=index
	map_library.load("user://map_library.cfg")
	bind_assets()
	if ready_ui:
		workspace.show()
		apply_preferences(cfg)
		refresh()
		return
	build()
	apply_preferences(cfg)
	add_child(timer)
	timer.timeout.connect(tick_animation)
	ready_ui=true
	if FileAccess.file_exists(session_file) and restore(session_file):
		return
	paste_event(EMPTY_EVENT,"1/","Demo")

func label(parent: Control,s: String) -> Label:
	var n:=Label.new()
	n.text=s
	parent.add_child(n)
	return n

func button(parent: Control,s: String,action: Callable) -> Button:
	var b:=Button.new()
	b.text=s
	parent.add_child(b)
	b.pressed.connect(action)
	return b

func menu(parent: Control,items: Array=[]) -> OptionButton:
	var m:=OptionButton.new()
	m.fit_to_longest_item=false
	m.size_flags_horizontal=Control.SIZE_EXPAND_FILL
	for s in items:
		m.add_item(str(s))
	parent.add_child(m)
	return m

func entry(parent: Control,title: String,value: String) -> LineEdit:
	label(parent,title)
	var e:=LineEdit.new()
	e.auto_translate_mode=AUTO_TRANSLATE_MODE_DISABLED
	e.text=value
	parent.add_child(e)
	return e

func spin(parent: Control,title: String,value: int,low: int,high: int) -> SpinBox:
	label(parent,title)
	var n:=SpinBox.new()
	n.min_value=low
	n.max_value=high
	n.value=value
	parent.add_child(n)
	return n

func row(parent: Control) -> HBoxContainer:
	var r:=HBoxContainer.new()
	parent.add_child(r)
	return r

func sidebar(parent: Control,width: int) -> VBoxContainer:
	var sc:=ScrollContainer.new()
	sc.custom_minimum_size.x=width
	sc.size_flags_vertical=Control.SIZE_EXPAND_FILL
	sc.horizontal_scroll_mode=ScrollContainer.SCROLL_MODE_DISABLED
	parent.add_child(sc)
	var col:=VBoxContainer.new()
	col.size_flags_horizontal=Control.SIZE_EXPAND_FILL
	sc.add_child(col)
	return col

func clear(parent: Node):
	for c in parent.get_children():
		parent.remove_child(c)
		c.queue_free()

func build():
	var margin:=MarginContainer.new()
	workspace=margin
	add_child(margin)
	margin.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	for side in ["left","top","right","bottom"]:
		margin.add_theme_constant_override("margin_"+side,8)
	var all:=VBoxContainer.new()
	margin.add_child(all)
	all.theme=theme.duplicate()
	Workspace.style(all.theme)
	var bar:=HBoxContainer.new()
	Workspace.panel(all,bar,10,6)
	var brand:=label(bar,product_name)
	brand.tooltip_text=get_window().title
	brand.add_theme_font_size_override("font_size",17)
	brand.add_theme_color_override("font_color",Color("#eef6fc"))
	Workspace.dropdown(bar,"文件",{
		"新建事件":func():event_dialog(true),
		"导入事件 JSON…":func(): browse("*.json",open_events),
		"粘贴独立事件…":paste_dialog,
		"打开工作区…":func(): browse("*.json",restore),
		"保存工作区":save_workspace,
		"导出 JSON 副本…":func():check_export(export_file)})
	Workspace.dropdown(bar,"资源",{
		"添加地图 TMX…":func(): browse("*.tmx",import_map),
		"自定义地点映射…":map_dialog,
		"导入角色行走图…":func(): browse("*.png",import_character_dialog),
		"添加资源搜索目录…":func(): browse("",add_folder,true)})
	bar.add_child(VSeparator.new())
	Workspace.heading(bar,"当前事件")
	events=menu(bar)
	events.auto_translate_mode=AUTO_TRANSLATE_MODE_DISABLED
	events.item_selected.connect(select_event)
	button(bar,"＋ 新建",func():event_dialog(true))
	button(bar,"导入",func(): browse("*.json",open_events))
	var save:=Workspace.accent(button(bar,"保存",func():check_export(save_event)))
	var key:=InputEventKey.new()
	key.keycode=KEY_S
	key.ctrl_pressed=true
	save.shortcut=Shortcut.new()
	save.shortcut.events=[key]
	save.tooltip_text="保存事件 JSON（Ctrl+S）"
	event_controls.setup(self,all)
	var split:=VSplitContainer.new()
	split.size_flags_vertical=Control.SIZE_EXPAND_FILL
	all.add_child(split)
	var middle:=HBoxContainer.new()
	middle.custom_minimum_size.y=185
	middle.size_flags_vertical=Control.SIZE_EXPAND_FILL
	split.add_child(middle)
	var nav:=TabContainer.new()
	Workspace.panel(middle,nav).custom_minimum_size.x=218
	var left:=Workspace.page(nav,"场景与角色")
	left.add_theme_constant_override("separation",5)
	var layer_page:=Workspace.page(nav,"地图图层")
	var scene_header:=row(left)
	Workspace.heading(scene_header,"事件场景")
	Workspace.spacer(scene_header)
	button(scene_header,"＋ 切换地图",scene_dialog)
	scene_list=ItemList.new()
	scene_list.custom_minimum_size.y=54
	scene_list.size_flags_vertical=Control.SIZE_EXPAND_FILL
	scene_list.size_flags_stretch_ratio=0.48
	left.add_child(scene_list)
	scene_list.item_selected.connect(select_scene)
	Workspace.heading(left,"当前地图")
	map_menu=menu(left)
	map_menu.auto_translate_mode=AUTO_TRANSLATE_MODE_DISABLED
	map_menu.item_selected.connect(func(i): bind_scene_map(map_menu.get_item_text(i)))
	left.add_child(HSeparator.new())
	Workspace.heading(left,"出场角色")
	actors=ItemList.new()
	actors.auto_translate_mode=AUTO_TRANSLATE_MODE_DISABLED
	actors.custom_minimum_size.y=80
	actors.size_flags_vertical=Control.SIZE_EXPAND_FILL
	left.add_child(actors)
	actors.item_selected.connect(func(i): select_actor(str(actors.get_item_metadata(i))))
	var adds:=row(left)
	button(adds,"＋ NPC",func(): actor_dialog(false)).size_flags_horizontal=Control.SIZE_EXPAND_FILL
	button(adds,"＋ 临时角色",func(): actor_dialog(true)).size_flags_horizontal=Control.SIZE_EXPAND_FILL
	var depth_mode:=CheckBox.new()
	depth_toggle=depth_mode
	depth_mode.text="Front 额外遮挡一行"
	depth_mode.tooltip_text="默认按图块底边排序。勾选后模拟原版 Front 额外一格的深度偏移。"
	depth_mode.toggled.connect(func(on): view.front_extra_row=on;view.queue_redraw())
	layer_page.add_child(depth_mode)
	layers=VBoxContainer.new()
	layer_page.add_child(layers)
	var center:=VBoxContainer.new()
	Workspace.panel(middle,center,7,6).size_flags_horizontal=Control.SIZE_EXPAND_FILL
	var tools:=row(center)
	map_info=Workspace.heading(tools,"")
	map_info.clip_text=true
	map_info.size_flags_horizontal=Control.SIZE_EXPAND_FILL
	var grid:=CheckButton.new()
	grid_toggle=grid
	grid.text="网格"
	grid.button_pressed=true
	grid.toggled.connect(func(v): view.grid=v;view.queue_redraw())
	tools.add_child(grid)
	button(tools,"镜头",func(): select_actor("@camera"))
	button(tools,"角色居中",focus_actor)
	button(tools,"全图",fit_map)
	view.action_clicked.connect(func(j):
		if chosen=="@camera": select_camera_action(j)
		else: select_action(j))
	view.target_cancelled.connect(func():cancel_move();update_preview();note(""))
	view.target_clicked.connect(move_to_tile)
	view.size_flags_vertical=Control.SIZE_EXPAND_FILL
	view.resized.connect(center_after_resize)
	center.add_child(view)
	view.add_child(event_controls.stage)
	event_controls.stage.hide()
	view.add_child(dialogue_panel)
	load_playback_assets()
	dialogue_panel.advance_requested.connect(func():
		static_speech.confirm()
		dialogue_panel.present(static_speech,Rect2(Vector2.ZERO,view.size)))
	view.picked.connect(select_actor)
	view.dropped.connect(drop)
	view.pointed.connect(func(p): coord.text=String(TranslationServer.translate("坐标  (%d, %d)"))%[p.x,p.y])
	var status_row:=row(center)
	coord=label(status_row,"坐标  (0, 0)")
	Workspace.spacer(status_row)
	var hint:=label(status_row,"滚轮缩放   ·   中键平移   ·   拖动脚底格移动")
	hint.add_theme_font_size_override("font_size",12)
	props=VBoxContainer.new()
	Workspace.panel(middle,props).custom_minimum_size.x=294
	var bottom:=VBoxContainer.new()
	Workspace.panel(split,bottom,10,7).custom_minimum_size.y=194
	var rawbar:=row(bottom)
	Workspace.heading(rawbar,"事件脚本")
	command_menu=menu(rawbar)
	command_menu.item_selected.connect(preview_command)
	var commands:=MenuButton.new()
	commands.text="常用命令  ▾"
	rawbar.add_child(commands)
	var presets:=["暂停 500 毫秒","淡出至黑","黑屏并保持","等待所有角色停下","允许跳过事件","question · 选项","splitSpeak · 对应回复","quickQuestion · 子脚本","fork · 条件分支","switchEvent · 切换脚本","resetVariable · 清除变量","choose · 1.6.16+","label · 1.6.16+","goto · 1.6.16+"]
	for title in presets: commands.get_popup().add_item(title)
	commands.get_popup().id_pressed.connect(insert_preset)
	button(rawbar,"编辑原始命令",raw_dialog)
	button(rawbar,"编辑对话",dialogue_editor)
	Workspace.accent(button(rawbar,"＋ 插入对话",func(): dialogue_editor(true)))
	rawbar.add_child(VSeparator.new())
	button(rawbar,"复制脚本",func(): DisplayServer.clipboard_set(model.json_contents());note("已复制，可直接粘贴到事件 JSON 值的双引号内"))
	tabs=TabContainer.new()
	tabs.size_flags_vertical=Control.SIZE_EXPAND_FILL
	bottom.add_child(tabs)
	var scroll:=ScrollContainer.new()
	scroll.name="命令气泡"
	scroll.horizontal_scroll_mode=ScrollContainer.SCROLL_MODE_DISABLED
	tabs.add_child(scroll)
	bubbles=preload("res://bubble_flow.gd").new()
	bubbles.connect("insert_requested",drag_insert_marker)
	bubbles.size_flags_horizontal=Control.SIZE_EXPAND_FILL
	scroll.add_child(bubbles)
	scroll.tooltip_text="拖动黄色标记调整插入位置，长按气泡拖动排序"
	edited=text_tab("生成文本",false)
	original=text_tab("原始文本",false)
	diff=text_tab("修改对照",false)
	var footer:=row(all)
	message=label(footer,"")
	message.size_flags_horizontal=Control.SIZE_EXPAND_FILL
	button(footer,"设置",open_settings)
	message.clip_text=true
	message.add_theme_font_size_override("font_size",12)

func text_tab(title: String,editable: bool) -> TextEdit:
	var n:=TextEdit.new()
	n.auto_translate_mode=AUTO_TRANSLATE_MODE_DISABLED
	n.name=title
	n.editable=editable
	n.add_theme_color_override("font_readonly_color",Color("#d5dedc"))
	n.wrap_mode=TextEdit.LINE_WRAPPING_BOUNDARY
	tabs.add_child(n)
	return n

func note(s: String):
	message.text=s
	message.tooltip_text=s

func browse(filter: String,callback: Callable,dir:=false):
	var f:=FileDialog.new()
	f.access=FileDialog.ACCESS_FILESYSTEM
	f.file_mode=FileDialog.FILE_MODE_OPEN_DIR if dir else FileDialog.FILE_MODE_OPEN_FILE
	f.use_native_dialog=true
	if filter:
		f.add_filter(filter)
	var owner_window: Node=self
	for child_window in get_children():
		if child_window is ConfirmationDialog and child_window.visible:
			owner_window=child_window
			break
	owner_window.add_child(f)
	if dir:
		f.dir_selected.connect(callback)
	else:
		f.file_selected.connect(callback)
	f.visibility_changed.connect(func(): if not f.visible: f.queue_free())
	f.popup_centered_ratio(0.75)

func dialog(title: String) -> Array:
	stop_playback()
	var d:=ConfirmationDialog.new()
	d.title=title
	d.ok_button_text="应用"
	d.cancel_button_text="取消"
	add_child(d)
	var body:=VBoxContainer.new()
	body.custom_minimum_size.x=380
	d.add_child(body)
	d.close_requested.connect(d.queue_free)
	d.canceled.connect(d.queue_free)
	return [d,body]

func open_dialog(d: ConfirmationDialog,fn: Callable):
	d.confirmed.connect(func(): fn.call();d.queue_free())
	d.popup_centered()

func load_playback_assets():
	dialogue_panel.atlas=view.texture(assets.images.get("对话框 UI",""))
	view.emote_sheet=view.texture(assets.images.get("Emote",""))

func add_folder(path: String):
	if path not in config.folders:
		config.folders.append(path)
	view.textures.clear()
	load_playback_assets()
	loaded_map_path=""
	refresh()

func map_dialog():
	var nodes:=dialog("地点与地图映射")
	var d: ConfirmationDialog=nodes[0]
	var box: Control=nodes[1]
	var event_location:=scene_location()
	label(box,String(TranslationServer.translate("事件数据地点："))+(event_location if event_location else String(TranslationServer.translate("未指定"))))
	var loc:=entry(box,"预览地点 ID",map_id if map_id else event_location)
	var bind_map:=CheckBox.new()
	bind_map.text="绑定到当前事件的这一层"
	bind_map.button_pressed=true
	box.add_child(bind_map)
	var path:=entry(box,"TMX 文件",loaded_map_path)
	button(box,"选择 TMX…",func(): browse("*.tmx",func(p):path.text=p))
	open_dialog(d,func():
		if not loc.text.strip_edges() or not FileAccess.file_exists(path.text):
			note("需要有效地点 ID 和 TMX 路径")
			return
		import_map(path.text,loc.text.strip_edges(),bind_map.button_pressed))

func merge_map_library():
	for section in ["maps","location_links","scene_maps"]:
		if not config.has(section): config[section]={}
		if map_library.has_section(section):
			for key in map_library.get_section_keys(section):
				config[section][key]=map_library.get_value(section,key)

func import_map(path: String,alias: String="",bind_location:=true):
	var stem:=path.get_file().get_basename()
	var id:=stem if alias.is_empty() else alias
	if alias.is_empty():
		var suffix:=2
		while config.maps.has(id) and config.maps[id]!=path and FileAccess.file_exists(config.maps[id]):
			id="%s (%d)"%[stem,suffix]
			suffix+=1
	loader.folders=config.folders
	var parsed:=loader.read(path)
	if parsed.is_empty() or parsed.get("layers",[]).is_empty():
		note(String(TranslationServer.translate("地图导入失败："))+"；".join(loader.issues))
		return
	config.maps[id]=path
	map_library.set_value("maps",id,path)
	if bind_location:
		remember_scene_map(id,path)
	load_map(id,true,parsed,path)
	if map_library.save("user://map_library.cfg")!=OK:
		note("地图已打开，但路径保存失败")

func scene_location() -> String:
	return str(scenes[scene_index].location) if not scenes.is_empty() else str(doc.rows[row_index].location)

func scene_binding_key() -> String:
	var location:=scene_location()
	var occurrence:=0
	for i in scene_index:
		if scenes[i].location==location: occurrence+=1
	var row: Dictionary=doc.rows[row_index]
	return binding_key(source_path,row,location,occurrence)

func binding_key(path: String,row: Dictionary,location: String,occurrence: int) -> String:
	return JSON.stringify([path,row.location,row.key,location,occurrence]).sha256_text()

func remember_scene_map(id: String,path: String):
	var key:=scene_binding_key()
	var binding:={"id":id,"path":"" if assets.maps.get(id)==path else path}
	config.scene_maps[key]=binding
	if source_path:
		map_library.set_value("scene_maps",key,binding)

func bind_scene_map(id: String):
	var path:=str(config.maps.get(id,""))
	remember_scene_map(id,path)
	load_map(id,true,{},path)
	if map_library.save("user://map_library.cfg")!=OK: note("已切换地图，映射保存失败")

func map_path(id: String,remember:=true) -> String:
	var registered:=str(config.maps.get(id,""))
	if registered and FileAccess.file_exists(registered): return registered
	var relative:=id.replace("\\","/").trim_prefix("Maps/").trim_suffix(".tmx")+".tmx"
	if id.is_empty() or relative.is_absolute_path() or ".." in relative.split("/"): return ""
	for folder in config.folders+[content_root().path_join("Maps")]:
		var candidate:=str(folder).path_join(relative)
		if FileAccess.file_exists(candidate):
			if remember: config.maps[id]=candidate
			return candidate
	return ""

func load_scene_map():
	var location:=scene_location()
	var binding: Dictionary=config.scene_maps.get(scene_binding_key(),{})
	if not binding.is_empty():
		var resolved:=str(binding.path)
		if not resolved: resolved=map_path(binding.id)
		if resolved and FileAccess.file_exists(resolved):
			load_map(binding.id,false,{},resolved)
			return
	# Legacy global aliases are useful for custom locations without their own TMX.
	if map_path(location).is_empty():
		location=str(config.location_links.get(location,location))
	load_map(location)

func load_map(id: String,force:=false,parsed: Dictionary={},bound_path: String=""):
	map_id=id
	var path:=bound_path if bound_path else map_path(id)
	map_menu.clear()
	for key in config.maps:
		map_menu.add_item(key)
		if key==id:
			map_menu.select(map_menu.item_count-1)
	if not config.maps.has(id):
		map_menu.select(-1)
	if not force and path and loaded_map_path==path and not view.map.is_empty():
		map_info.text="%s   %s"%[id,view.map.get("size",String(TranslationServer.translate("未加载")))]
		return
	loaded_map_path=path
	loader.folders=config.folders
	view.map=parsed if not parsed.is_empty() else (loader.read(path) if path else {})
	map_problem="；".join(loader.issues) if path else "当前地点尚未映射 TMX"
	map_info.text="%s   %s"%[id,view.map.get("size",String(TranslationServer.translate("未加载")))]
	clear(layers)
	for l in view.map.get("layers",[]):
		var b:=CheckBox.new()
		b.text=l.name
		b.button_pressed=l.visible
		layers.add_child(b)
		b.toggled.connect(func(v): l.visible=v;view.queue_redraw())
	fit_map.call_deferred()
	note(map_problem)

func fit_zoom(area: Vector2,dims: Vector2) -> float:
	return clampf(minf(area.x/dims.x,area.y/dims.y)*0.94,0.2,5)

func fit_map():
	var dims: Vector2=view.map.get("size",Vector2i(30,20))
	view.zoom=fit_zoom(view.size,dims*16)
	view.origin=(view.size-dims*16*view.zoom)/2
	view.queue_redraw()

func initial_focus():
	var dims:=Vector2(view.map.get("size",Vector2i.ZERO))*16
	if dims!=Vector2.ZERO and dims.x*1.4<=view.size.x and dims.y*1.4<=view.size.y:
		fit_map()
	else:
		focus_actor()

var previous_view_size:=Vector2.ZERO

func center_after_resize():
	if previous_view_size!=Vector2.ZERO and not event_controls.active:
		var dims:=Vector2(view.map.get("size",Vector2i.ZERO))*16
		var centered: bool=view.origin.is_equal_approx((previous_view_size-dims*view.zoom)/2)
		if centered and dims.x>0 and dims.y>0 and is_equal_approx(view.zoom,fit_zoom(previous_view_size,dims)):
			fit_map()
		else:
			view.origin+=(view.size-previous_view_size)*0.5
			view.queue_redraw()
	previous_view_size=view.size

func focus_actor():
	var bounds:=Rect2i(Vector2i.ZERO,view.map.get("size",Vector2i.ZERO))
	var p = view.actors.get(chosen,{}).get("p")
	if p==null or not bounds.has_point(p):
		p=null
		for actor in view.actors.values():
			if bounds.has_point(actor.p):
				p=actor.p
				break
	if p==null: return
	view.zoom=maxf(view.zoom,2.5)
	view.origin=view.size/2-(Vector2(p)*16+Vector2(8,0))*view.zoom
	view.queue_redraw()

func open_events(path: String):
	if not FileAccess.file_exists(path):
		note(String(TranslationServer.translate("找不到事件文件："))+path)
		return
	var stem:=path.get_file().get_basename()
	var name_hint:=stem.trim_prefix("Data_Events_") if stem.begins_with("Data_Events_") else ""
	var next=FileModel.new()
	if not next.read(FileAccess.get_file_as_string(path),name_hint):
		note(next.err)
		return
	source_path=ProjectSettings.globalize_path(path)
	source_hash=next.original.sha256_text()
	source_name=path.get_file().get_basename()
	set_doc(next)

func set_doc(next):
	doc=next
	events.clear()
	for r in doc.rows:
		events.add_item(str(r.location)+" · "+str(r.key))
	select_event(0)

const EMPTY_EVENT:="none/follow/farmer 0 0 2/end"

func paste_event(s: String,key:="draft/",location:=""):
	if s.strip_edges().is_empty(): s=EMPTY_EVENT
	var next=FileModel.new()
	if key.is_empty() or not next.read(JSON.stringify({key:s}),location):
		note("请输入事件键和文本")
		return
	if source_path.is_empty() and not doc.rows.is_empty():
		for binding_id in config.scene_maps.keys():
			if not map_library.has_section_key("scene_maps",binding_id): config.scene_maps.erase(binding_id)
	source_name="event"
	source_path=""
	source_hash=""
	set_doc(next)

func paste_dialog():
	event_dialog(false)

func event_dialog(append: bool):
	var nodes:=dialog("新建事件" if append else "粘贴独立事件")
	var d: ConfirmationDialog=nodes[0]
	var box: Control=nodes[1]
	var number:=1
	var ids: Dictionary={}
	for r in doc.rows: ids[str(r.key).get_slice("/",0)]=true
	while ids.has(str(number)): number+=1
	var key:=entry(box,"事件 ID / 条件",str(number))
	var location:=str(doc.rows[row_index].location)
	if append:
		label(box,String(TranslationServer.translate("加入当前事件文件"))+(" · "+location if location else ""))
	var loc:=entry(box,"地点 ID",map_id) if not append else null
	label(box,"事件脚本（留空使用默认开场）")
	var t:=TextEdit.new()
	t.placeholder_text=EMPTY_EVENT
	t.custom_minimum_size=Vector2(440,145)
	t.wrap_mode=TextEdit.LINE_WRAPPING_BOUNDARY
	box.add_child(t)
	var error:=label(box,"")
	error.autowrap_mode=TextServer.AUTOWRAP_WORD_SMART
	d.dialog_hide_on_ok=false
	d.confirmed.connect(func():
		var event_key:=key.text.strip_edges()
		var script:=t.text.strip_edges()
		if script.is_empty(): script=EMPTY_EVENT
		else: script=ScriptModel.from_paste(script)
		if event_key.is_empty():
			error.text="请输入事件 ID"
			return
		var check:=ScriptModel.new()
		check.scan(script)
		if check.sections.size()<3 or (check.issue and not check.header_only and check.actors.is_empty()):
			error.text=check.issue
			return
		if append:
			var problem:String=doc.append_after(row_index,event_key,script)
			if problem:
				error.text=problem
				return
			var index:=row_index+1
			events.clear()
			for r in doc.rows: events.add_item(str(r.location)+" · "+str(r.key))
			select_event(index)
		else:
			paste_event(script,event_key,loc.text.strip_edges())
		d.hide()
		d.queue_free())
	d.popup_centered()

func select_event(i: int):
	event_controls.stop()
	event_controls.start_index=3
	event_controls.log_list.clear()
	event_controls.status.text="就绪"
	insert_at=-1
	stop_playback()
	action_cursor=-1
	cancel_move()
	row_index=i
	events.select(i)
	chosen=""
	cam_index=1
	view.frames.clear()
	view.flips.clear()
	timer.stop()
	event_controls.plan.clear()
	event_controls.last_answers.clear()
	event_controls.runtime.conditions.clear()
	model.bare=false
	model.scan(doc.rows[i].value)
	if not Flow.full(model) and not str(doc.rows[i].key).contains("/") and (model.sections.size()<3 or (model.sections[0].t and model.sections[0].t[0].v in Flow.OPS+["move","emote","speak","message","pause","end","warp","viewport","animate","faceDirection","showFrame","playSound","globalFade","addTemporaryActor"]) or linked_key(doc.rows[i].key)):
		model.bare=true
		model.scan(doc.rows[i].value)
	scene_index=0
	if not model.actors.is_empty():
		chosen=model.actors.keys()[0]
	refresh()
	initial_focus.call_deferred()

func select_actor(id: String):
	stop_playback()
	cancel_move()
	if chosen!=id:
		inspector_tab=0
		playback_start=-1
		action_cursor=-1
		command_menu.select(0)
	chosen=id
	update_preview()
	view.selected=id
	for i in actors.item_count:
		if actors.get_item_metadata(i)==id:
			actors.select(i)
	properties()
	view.queue_redraw()

func drop(id: String,p: Vector2i):
	if id=="@camera" and (camera_follows() or not model.cameras.has(cam_index)):
		note("跟随模式请先在右侧切换为固定镜头")
		return
	if id=="@camera" and model.cameras.has(cam_index):
		model.numbers(cam_index,model.cameras[cam_index].k,[p.x,p.y])
	elif model.actors.has(id):
		# Drag edits the placement that produced the visible tile, never a future move.
		var limit: int=view.active_section+1 if id==chosen and view.active_section>=0 else scenes[scene_index].end
		var rows:=ActorState.trace(model,id,limit)
		rows.reverse()
		for step in rows:
			if step.op=="warp":
				model.numbers(step.j,2,[p.x,p.y])
				refresh(step.j)
				return
			if step.op=="move" and step.start!=null:
				var delta_pos: Vector2i=p-step.start
				model.numbers(step.j,step.slot+1,[delta_pos.x,delta_pos.y])
				refresh(step.j)
				return
		if model.actors[id].section<scenes[scene_index].start:
			place_in_scene(id,p)
		else:
			model.place(id,p,model.actors[id].dir)
		refresh(scene_warp(id) if model.actors[id].section<scenes[scene_index].start else model.actors[id].section)
		return
	refresh()

func refresh(cursor: int=-2):
	event_controls.stop()
	if event_controls.route_key!=model.source:
		event_controls.route_key=model.source
		event_controls.plan.clear()
		event_controls.last_answers.clear()
		event_controls.start_index=3
	event_controls.selected=-1
	stop_playback()
	if cursor!=-2 or preview_source!=model.source:
		playback_start=-1
		action_cursor=maxi(-1,cursor)
	preview_source=model.source
	if not model.actors.has(chosen) and chosen!="@camera": chosen=""
	scenes=model.scene_layers(str(doc.rows[row_index].location))
	scene_index=clampi(scene_index,0,scenes.size()-1)
	scene_list.clear()
	for scene in scenes:
		scene_list.add_item("%d · %s"%[scene_list.item_count+1,scene.location if scene.location else String(TranslationServer.translate("起始地图"))])
	scene_list.select(scene_index)
	load_scene_map()
	var active: Dictionary=scenes[scene_index]
	if cam_index<active.start or cam_index>=active.end or (cam_index!=1 and (not model.sections[cam_index].t or model.sections[cam_index].t[0].v!="viewport")):
		cam_index=-1
		for j in range(active.start,active.end):
			if j==1 or (model.sections[j].t and model.sections[j].t[0].v=="viewport"):
				cam_index=j
				break
	dialogue_panel.hide()
	doc.rows[row_index].value=model.source
	update_preview()
	view.selected=chosen
	view.profiles={}
	actors.clear()
	for id in model.actors:
		var a: Dictionary=model.actors[id]
		var prof: Dictionary=profiles.get(id,profiles.get(a.asset,{})).duplicate()
		if id=="farmer" and prof.get("path","") in ["","res://sample/farmer_preview.png"]:
			prof.path="builtin://farmer"
			prof.label="Farmer"
		if not prof.has("path"):
			for folder in config.folders:
				var path:=str(folder).path_join(str(a.asset)+".png")
				if FileAccess.file_exists(path):
					prof.path=path
					break
		view.profiles[id]=prof
		if a.section>=active.end: continue
		actors.add_item(prof.get("label",id)+" · "+tr(str(a.kind)))
		actors.set_item_metadata(actors.item_count-1,id)
		if chosen==id:
			actors.select(actors.item_count-1)
	view.queue_redraw()
	edited.text=model.json_contents()
	original.text=doc.rows[row_index].initial
	var before=ScriptModel.new()
	before.scan(original.text)
	diff.text=delta(before,model)
	command_menu.clear()
	command_menu.add_item("定位或预览已有命令…")
	for j in range(maxi(3,active.start+1),active.end):
		command_menu.add_item(model.fragment(j).strip_edges().left(90))
		command_menu.set_item_metadata(command_menu.item_count-1,j)
	rebuild_bubbles()
	properties()
	var missing: Array=[]
	for id in model.actors:
		if view.texture(view.profiles[id].get("path",""))==null:
			missing.append(id)
	var warnings: Array=[]
	if model.bare: warnings.append("无初始化头的分支脚本 · 从主事件进入以继承角色及镜头")
	if has_branching():
		warnings.append("使用「路线…」选择分支并推演地图")
		if str(config.get("target_version","1.6.15")).naturalnocasecmp_to("1.6.16")<0 and model.sections.any(func(sec):return sec.t and (sec.t[0].v in Flow.NEW or (sec.t[0].v=="splitSpeak" and sec.t.size()>3))):
			warnings.append(tr("目标版本过低 · 存在 1.6.16+ 指令"))
	for m in [map_problem,model.issue,String(TranslationServer.translate("缺少 Sprite："))+"、".join(missing) if missing else ""]:
		if m:
			warnings.append(m)
	note("  ·  ".join(warnings))

func delta(a,b) -> String:
	if a.source==b.source:
		return "无修改"
	var first:=0
	while first<mini(a.sections.size(),b.sections.size()) and a.fragment(first)==b.fragment(first):
		first+=1
	var x:int=a.sections.size()-1
	var y:int=b.sections.size()-1
	while x>=first and y>=first and a.fragment(x)==b.fragment(y):
		x-=1
		y-=1
	var lines:=PackedStringArray()
	for j in range(first,x+1):
		lines.append("− "+a.fragment(j))
	for j in range(first,y+1):
		lines.append("+ "+b.fragment(j))
	return "\n".join(lines)

func apply_raw(text: String):
	insert_at=-1
	model.scan(text)
	if not model.actors.has(chosen):
		chosen=""
	refresh()

func properties():
	stop_playback()
	cancel_move()
	clear(props)
	if chosen=="@camera":
		camera_properties(sidebar(props,0))
		return
	if not model.actors.has(chosen):
		label(props,"选择地图上的角色或镜头")
		return
	var id:=chosen
	var a: Dictionary=model.actors[id]
	var prof: Dictionary=view.profiles.get(id,{})
	var head:=row(props)
	var name_label:=label(head,id)
	name_label.auto_translate_mode=AUTO_TRANSLATE_MODE_DISABLED
	name_label.add_theme_font_size_override("font_size",18)
	name_label.size_flags_horizontal=Control.SIZE_EXPAND_FILL
	name_label.clip_text=true
	name_label.tooltip_text=id
	var kind:=label(head,("Farmer" if id=="farmer" else tr(prof.get("kind","NPC")))+" · "+tr(str(a.kind)))
	kind.add_theme_font_size_override("font_size",12)
	var sections:=TabContainer.new()
	sections.size_flags_vertical=Control.SIZE_EXPAND_FILL
	props.add_child(sections)
	var actions:=Workspace.page(sections,"角色行动")
	actions.add_theme_constant_override("separation",5)
	var details:=Workspace.page(sections,"属性与贴图")
	sections.current_tab=inspector_tab
	sections.tab_changed.connect(func(i): inspector_tab=i)
	var movement:=row(actions)
	move_button=button(movement,"移动角色",arm_move.bind(id))
	move_button.toggle_mode=true
	axis_order=menu(movement,["先 X 后 Y","先 Y 后 X"])
	axis_order.select(axis_preference)
	axis_order.item_selected.connect(func(i):axis_preference=i)
	build_action_list(id,actions)
	build_playback(actions)
	var inherited: bool=a.section<scenes[scene_index].start
	var pos: Vector2i=a.p
	if inherited:
		var first:=scene_warp(id)
		pos=ActorState.before(model,id,first+1).p if first>=0 else Vector2i.ZERO
	Workspace.heading(details,"入场 warp 坐标与朝向" if inherited else "初始坐标与朝向")
	var xy:=row(details)
	var x:=spin(xy,"X",pos.x,-99999,99999)
	var y:=spin(xy,"Y",pos.y,-99999,99999)
	var dir:=menu(details,["0  上","1  右","2  下","3  左"])
	dir.select(clampi(a.dir,0,3))
	var apply:=button(details,"应用坐标与朝向",func():
		view.frames.erase(id)
		view.flips.erase(id)
		var target:=Vector2i(int(x.value),int(y.value))
		if inherited:
			place_in_scene(id,target)
			var warp:=scene_warp(id)
			if warp>=0 and dir.selected!=a.dir:
				model.insert_command(warp+1,"faceDirection %s %d"%[model.token(id),dir.selected])
		else: model.place(id,target,dir.selected)
		refresh(scene_warp(id) if inherited else a.section))
	apply.disabled=not model.editable_section(a.section)
	var dirs: Array=prof.get("dirs",[12,6,0,6] if id=="farmer" else [8,4,0,12])
	details.add_child(HSeparator.new())
	Workspace.heading(details,"角色外观")
	var f:=spin(details,"预览帧编号",view.frames.get(id,dirs[clampi(view.actors.get(id,a).dir,0,3)]),0,65535)
	f.value_changed.connect(func(v): stop_playback();timer.stop();view.frames[id]=int(v);view.queue_redraw())

	button(details,"角色贴图与配置…",func():profile_dialog(id))
	button(details,"导出角色配置",func():
		var output:=write_new(".profile.json",JSON.stringify({"id":id,"profile":view.profiles[id]},"\t"))
		note(output if output else "写入失败"))
	if a.kind=="临时 Actor":
		button(details,"编辑临时调用参数…",func():temp_dialog(id))
	if id in doc.rows[row_index].added:
		button(details,"删除新增角色",func():
			var problem: String=model.remove_added(id)
			if problem: note(problem)
			else:
				doc.rows[row_index].added.erase(id)
				chosen=""
				refresh())

var pan_speed:=2
var pan_order:=0
var pan_wait:=true
var pan_origin:=Vector2.ZERO
var pan_freeze:=false
var pan_at:=-1
var camera_list: ItemList

func show_camera():
	view.camera_pixel=null
	view.camera_tile=model.cameras.get(cam_index,{}).get("p")
	if camera_follows(): view.camera_tile=view.actors.get("farmer",{}).get("p")
	if chosen!="@camera": return
	view.route=CameraTrack.trace(self)
	view.active_section=cam_index
	for step in view.route:
		if step.j!=cam_index: continue
		if step.has("to_px"): view.camera_pixel=step.to_px
		elif cam_index!=1: view.camera_tile=step.p

func select_camera_action(j: int):
	cancel_move()
	cam_index=j
	event_controls.selected=j if j>=3 else -1
	var at:=j+1 if j>=3 else 3
	if CameraTrack.matching_pause(model,j): at+=1
	set_insert_at(at)
	command_menu.select(0)
	update_preview()
	properties()

func camera_toolbar(host: VBoxContainer):
	Workspace.heading(host,"镜头行动")
	var tools:=row(host)
	move_button=Workspace.accent(button(tools,"移动镜头",arm_camera))
	move_button.toggle_mode=true
	var order:=menu(tools,["先 X 后 Y","先 Y 后 X","直线平移"])
	order.select(pan_order)
	order.item_selected.connect(func(i):
		pan_order=i
		view.pan_order=i
		view.queue_redraw())
	var timing:=row(host)
	var speed:=spin(timing,"速度",pan_speed,1,16)
	speed.tooltip_text="每帧游戏像素，直线模式按方向比例取整"
	speed.value_changed.connect(func(v):pan_speed=int(v))
	var wait:=CheckBox.new()
	wait.text="等待完成"
	wait.tooltip_text="自动插入等长 pause，拐弯前始终等待"
	wait.button_pressed=pan_wait
	wait.toggled.connect(func(on):pan_wait=on)
	timing.add_child(wait)
	camera_list=ItemList.new()
	camera_list.custom_minimum_size.y=123
	host.add_child(camera_list)
	for step in view.route:
		var caption:=tr("初始镜头") if step.j==1 else ("%d  "%(camera_list.item_count+int(scene_index>0)))+tr("平移" if step.op=="pan" else "定位")
		if step.p!=null: caption+=" "+str(step.p)
		if step.op=="pan": caption+="  "+str(model.sections[step.j].t[4].v)+" ms"
		var i:=camera_list.add_item(caption)
		camera_list.set_item_metadata(i,step.j)
		camera_list.set_item_tooltip(i,model.fragment(step.j))
		if step.j==cam_index: camera_list.select(i)
	camera_list.ensure_current_is_visible.call_deferred()
	camera_list.item_selected.connect(func(i):select_camera_action(camera_list.get_item_metadata(i)))
	var actions:=row(host)
	var edit:=button(actions,"编辑",func():edit_bubble(cam_index))
	var remove:=button(actions,"删除",func():remove_camera_action(cam_index))
	var play:=button(actions,"从此播放",func():event_controls.start(maxi(3,cam_index)))
	for b in [edit,remove,play]: b.size_flags_horizontal=Control.SIZE_EXPAND_FILL
	edit.disabled=cam_index<3 or not model.editable_section(cam_index)
	remove.disabled=edit.disabled
	play.disabled=cam_index<0
	host.add_child(HSeparator.new())

func arm_camera():
	stop_playback()
	if not move_button.button_pressed:
		cancel_move()
		update_preview()
		return
	var at:=move_insert_index()
	if model.bare or not model.editable_section(at):
		cancel_move()
		note("当前事件不能在此处插入命令")
		return
	var r=CameraTrack.simulate(self,at)
	if r.error or r.pending_seek>=0 or r.scene!=scene_index or r.pc!=at or not r.running or r.camera.blackout or (r.camera.follow and not r.actors.has("farmer")):
		cancel_move()
		note("请先确定预览路线或设置当前地图的固定镜头")
		return
	pan_origin=r.camera.center
	pan_freeze=r.camera.follow
	if pan_freeze:
		pan_origin=Vector2(CameraTrack.tile(pan_origin))*16+Vector2(8,8)
	pan_at=at
	view.camera_pixel=pan_origin
	view.pan_order=pan_order
	moving_actor="@camera"
	view.picking_target=true
	view.queue_redraw()
	note(tr("点击镜头目标格，右键取消")+"  ·  "+str(CameraTrack.tile(pan_origin)))

func insert_pan(tile: Vector2i):
	if pan_at!=move_insert_index(): return
	var parts:=CameraTrack.commands(pan_origin,tile,pan_order,pan_speed,pan_wait)
	if parts.is_empty():
		note("镜头已在目标格")
		return
	if pan_freeze:
		var p:=CameraTrack.tile(pan_origin)
		parts.insert(0,"viewport %d %d"%[p.x,p.y])
	model.insert_command(pan_at,"/".join(parts))
	insert_at=pan_at+parts.size()
	cam_index=insert_at-(2 if pan_wait else 1)
	refresh(cam_index)
	event_controls.selected=cam_index
	note(" / ".join(parts))

func remove_camera_action(j: int):
	if not CameraTrack.matching_pause(model,j):
		delete_section(j)
		return
	var nodes:=dialog("删除镜头移动")
	var linked:=CheckBox.new()
	linked.text="同时删除紧随其后的等长 pause"
	linked.button_pressed=true
	nodes[1].add_child(linked)
	open_dialog(nodes[0],func():
		if linked.button_pressed:
			model.splice(model.sections[j].b,model.sections[j+1].b,"")
			if insert_at>j+1: insert_at-=1
		delete_section(j))

func edit_pan(j: int):
	var t: Array=model.sections[j].t
	var nodes:=dialog("编辑镜头移动")
	var box: VBoxContainer=nodes[1]
	label(box,"每帧游戏像素，负数向左或向上")
	var xy:=row(box)
	var x:=spin(xy,"X",int(t[2].v),-2147483648,2147483647)
	var y:=spin(xy,"Y",int(t[3].v),-2147483648,2147483647)
	var duration:=spin(box,"持续时间（毫秒）",int(t[4].v),0,2147483647)
	var linked:=CheckBox.new()
	linked.text="同步修改紧随其后的等长 pause"
	linked.visible=CameraTrack.matching_pause(model,j)
	linked.button_pressed=linked.visible
	box.add_child(linked)
	var remove: ConfirmationDialog=nodes[0]
	remove.add_button("删除",true,"remove")
	remove.custom_action.connect(func(action):
		if action=="remove":
			remove.hide()
			remove.queue_free()
			remove_camera_action(j))
	open_dialog(nodes[0],func():
		if linked.button_pressed: model.numbers(j+1,1,[int(duration.value)])
		model.numbers(j,2,[int(x.value),int(y.value),int(duration.value)])
		cam_index=j
		chosen="@camera"
		refresh(j))

func camera_properties(host: VBoxContainer):
	camera_toolbar(host)
	if cam_index>=3 and CameraTrack.is_pan(model.sections[cam_index].t):
		var caption:=label(host,model.fragment(cam_index))
		caption.clip_text=true
		caption.tooltip_text=caption.text
	else:
		camera_position_controls(host)
	host.add_child(HSeparator.new())
	Workspace.heading(host,"预览范围")
	var w:=spin(host,"游戏视口宽（像素）",int(view.viewport_px.x),64,8192)
	var h:=spin(host,"游戏视口高（像素）",int(view.viewport_px.y),64,8192)
	var scale_input:=spin(host,"每素材像素的游戏像素数",int(view.game_scale),1,12)
	button(host,"更新预览范围",func():
		view.viewport_px=Vector2(w.value,h.value)
		view.game_scale=scale_input.value
		view.queue_redraw())

func camera_position_controls(host: VBoxContainer):
	Workspace.heading(host,"镜头中心")
	var mode:=menu(host,["固定镜头","跟随玩家"])
	mode.select(1 if camera_follows() else 0)
	mode.item_selected.connect(func(i):set_camera_mode(i==1))
	if model.cameras.has(cam_index) and not camera_follows():
		var p: Vector2i=model.cameras[cam_index].p
		var xy:=row(host)
		var x:=spin(xy,"X",p.x,-99999,99999)
		var y:=spin(xy,"Y",p.y,-99999,99999)
		button(host,"应用镜头位置",func():drop("@camera",Vector2i(int(x.value),int(y.value))))
	elif not camera_follows():
		button(host,"设置固定镜头",func():set_camera_mode(false))

func actor_dialog(temp: bool):
	if model.source.strip_edges().is_empty():
		model.scan(EMPTY_EVENT)
		refresh()
	if model.issue:
		var warning:=AcceptDialog.new()
		warning.title="当前事件无法添加角色"
		warning.dialog_text=model.issue+String(TranslationServer.translate("。可在「编辑原始命令」中修正，或点击「新建事件」。"))
		add_child(warning)
		warning.confirmed.connect(warning.queue_free)
		warning.canceled.connect(warning.queue_free)
		warning.popup_centered()
		return
	var picker:=AcceptDialog.new()
	picker.title="＋ 临时角色" if temp else "＋ NPC"
	picker.ok_button_text="关闭"
	add_child(picker)
	picker.confirmed.connect(picker.queue_free)
	picker.canceled.connect(picker.queue_free)
	var groups:=TabContainer.new()
	groups.custom_minimum_size=Vector2(360,360)
	picker.add_child(groups)
	var names:=profiles.keys()
	names.sort()
	for vanilla in [true,false]:
		var list:=ItemList.new()
		list.auto_translate_mode=AUTO_TRANSLATE_MODE_DISABLED
		list.name="原版 NPC" if vanilla else "已导入 NPC"
		groups.add_child(list)
		for id in names:
			if id=="farmer" or default_npcs.has(id)!=vanilla: continue
			var display:=str(profiles[id].get("label",id))
			var i:=list.add_item(display+" · "+id if display!=id else id)
			list.set_item_metadata(i,id)
			list.set_item_disabled(i,model.actors.has(id))
		list.item_selected.connect(func(i):
			var id:=str(list.get_item_metadata(i))
			var profile: Dictionary=profiles[id]
			var asset: String=id
			if default_npcs.has(id) and default_npcs[id].has("path"):
				asset=str(default_npcs[id].path).trim_prefix("Characters/").get_basename()
			var err:String=model.add(id,Vector2i.ZERO,2,asset if temp else "",int(profile.get("w",16)),int(profile.get("h",32)),false,"Character",maxi(2,scenes[scene_index].start))
			if err:
				note(err)
				return
			picker.hide()
			picker.queue_free()
			doc.rows[row_index].added.append(id)
			if scene_index>0 and not temp:
				scenes=model.scene_layers(str(doc.rows[row_index].location))
				place_in_scene(id,Vector2i.ZERO)
			chosen=id
			refresh()
			focus_actor())
	picker.popup_centered()

func temp_dialog(id: String):
	var a: Dictionary=model.actors[id]
	var sec: Dictionary=model.sections[a.section]
	var t: Array=sec.t
	var nodes:=dialog(String(TranslationServer.translate("临时 Actor 调用 · "))+id)
	var box: Control=nodes[1]
	var asset:=entry(box,"Sprite 资源名",a.asset)
	var w:=spin(box,"帧宽",a.w,1,1024)
	var h:=spin(box,"帧高",a.h,1,1024)
	var cat:=menu(box,["Character","Animal","Monster"])
	if t.size()>8 and t[8].v in ["Animal","Monster"]:
		cat.select(1 if t[8].v=="Animal" else 2)
	var breathe:=CheckBox.new()
	breathe.text="呼吸效果"
	breathe.button_pressed=t.size()<8 or str(t[7].v).to_lower()=="true"
	box.add_child(breathe)
	open_dialog(nodes[0],func():
		if not model.editable_section(a.section) or not model.safe_asset(asset.text) or not model.safe_name(id):
			note("参数不支持安全重写")
			return
		var fragment: String="addTemporaryActor %s %d %d %d %d %d %s %s %s"%[model.token(asset.text),int(w.value),int(h.value),a.p.x,a.p.y,a.dir,str(breathe.button_pressed),cat.get_item_text(cat.selected),model.token(id)]
		model.splice(t[0].a,t.back().b,fragment)
		refresh())

func profile_dialog(id: String):
	var p: Dictionary=view.profiles.get(id,{})
	var nodes:=dialog(String(TranslationServer.translate("角色资源 · "))+id)
	var box: Control=nodes[1]
	var display:=entry(box,"显示名称",p.get("label",id))
	var type_menu:=menu(box,["Farmer"] if id=="farmer" else ["原版 NPC","自定义 NPC"])
	if id!="farmer" and p.get("kind","")=="自定义 NPC":
		type_menu.select(1)
	var path:=entry(box,"预合成 Farmer PNG" if id=="farmer" else "PNG spritesheet",p.get("path",""))
	button(box,"选择图片…",func():browse("*.png",func(v):path.text=v))
	var xy:=row(box)
	var w:=spin(xy,"宽",p.get("w",16),1,2048)
	var h:=spin(xy,"高",p.get("h",32),1,2048)
	var portrait:=entry(box,"头像 PNG（可选）",p.get("portrait",""))
	button(box,"选择头像…",func():browse("*.png",func(v):portrait.text=v))
	var indices:=PackedStringArray()
	for frame in p.get("dirs",[12,6,0,6] if id=="farmer" else [8,4,0,12]):
		indices.append(str(int(frame)))
	var dirs:=entry(box,"朝向站立帧：上 右 下 左"," ".join(indices))
	var modal: ConfirmationDialog=nodes[0]
	var error:=label(box,"")
	modal.dialog_hide_on_ok=false
	modal.confirmed.connect(func():
		var values:=dirs.text.split(" ",false)
		if values.size()!=4:
			error.text="请输入四个方向的帧编号"
			return
		var frames: Array=[]
		for v in values:
			if not v.is_valid_int() or int(v)<0:
				error.text="帧编号必须是非负整数"
				return
			frames.append(int(v))
		var sprite:=path.text.strip_edges().replace("\\","/")
		var face:=portrait.text.strip_edges().replace("\\","/")
		view.textures.erase(sprite)
		view.textures.erase(face)
		if view.texture(sprite)==null or (face and view.texture(face)==null):
			error.text="无法读取行走图或头像，请检查 PNG 路径"
			return
		var updated:=p.merged({"kind":type_menu.get_item_text(type_menu.selected),"label":display.text,"w":int(w.value),"h":int(h.value),"path":sprite,"portrait":face,"dirs":frames},true)
		custom_catalog.set_value("profiles",id,updated)
		if custom_catalog.save("user://characters.cfg")!=OK:
			error.text="无法保存角色配置"
			return
		profiles[id]=updated
		modal.hide()
		modal.queue_free()
		refresh())
	modal.popup_centered()

func preview_command(i: int):
	event_controls.selected=-1
	stop_playback()
	set_insert_at(command_menu.get_item_metadata(i) if i>0 else -1)
	if i==0:
		return
	var j: int=command_menu.get_item_metadata(i)
	var t: Array=model.sections[j].t
	if t.is_empty(): return
	var op: String=t[0].v
	var id: String=t[1].v if t.size()>1 else ""
	timer.stop()
	dialogue_panel.hide()
	if op=="message" and t.size()>1:
		show_dialogue("",dialogue_value(t[1]))
		return
	if op=="speak" and t.size()>=3:
		if model.actors.has(id):
			select_actor(id)
			select_action(j,false)
		show_dialogue(id,dialogue_value(t[2]))
		return
	if op=="viewport":
		cam_index=j
		chosen="@camera"
		refresh()
		return
	if op=="showFrame" and model.integer(t,1):
		id="farmer"
	elif op=="addTemporaryActor":
		for key in model.actors:
			if model.actors[key].section==j: id=key
	elif op=="move":
		for k in range(1,t.size()-3,4):
			if t[k].v==chosen: id=chosen
	if not model.actors.has(id):
		note(String(TranslationServer.translate("该命令仅显示原文："))+model.fragment(j))
		return
	select_actor(id)
	select_action(j,false)
	if op=="animate" and t.size()>=6 and model.integer(t,4):
		var seq: Array=[]
		for k in range(5,t.size()):
			if not model.integer(t,k):
				note("该动画参数仅支持文本预览")
				return
			seq.append(int(t[k].v))
		view.flips[id]=str(t[2].v).to_lower()=="true"
		play_frames(id,seq,int(t[4].v),str(t[3].v).to_lower()=="true")

	properties()
	view.queue_redraw()
	note(String(TranslationServer.translate("动作预览："))+model.fragment(j))

func play_frames(id: String,seq: Array,ms: int,loop: bool):
	if seq.is_empty():
		return
	animation=seq
	anim_id=id
	anim_step=0
	looping=loop
	view.frames[id]=seq[0]
	view.queue_redraw()
	update_frame_preview(id,seq[0])
	timer.start(maxf(0.02,ms/1000.0))

func tick_animation():
	anim_step+=1
	if anim_step>=animation.size():
		if not looping:
			timer.stop()
			return
		anim_step=0
	view.frames[anim_id]=animation[anim_step]
	update_frame_preview(anim_id,animation[anim_step])
	view.queue_redraw()

func frame_dialog(id: String,current: int,edit_emote: int=-1):
	var nodes:=dialog(String(TranslationServer.translate("动作帧 · "))+id)
	var box: Control=nodes[1]
	var p: Dictionary=view.profiles[id]
	var a: Dictionary=view.actors.get(id,model.actors[id])
	var w:int=a.get("w",p.get("w",16))
	var h:int=a.get("h",p.get("h",32))
	var tex: Texture2D=view.texture(p.get("path",""))
	var cols:=tex.get_width()/maxi(1,w) if tex else 0
	var total:=cols*(tex.get_height()/maxi(1,h)) if tex else 0
	var filter:=menu(box,["全部帧","上","右","下","左"])
	var preview_row:=row(box)
	frame_preview=TextureRect.new()
	frame_preview.custom_minimum_size=Vector2(80,90)
	frame_preview.expand_mode=TextureRect.EXPAND_IGNORE_SIZE
	frame_preview.stretch_mode=TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	frame_preview.texture_filter=CanvasItem.TEXTURE_FILTER_NEAREST
	preview_row.add_child(frame_preview)
	frame_caption=label(preview_row,"")
	update_frame_preview(id,current)
	var gallery:=ItemList.new()
	gallery.custom_minimum_size=Vector2(450,165)
	gallery.max_columns=8
	gallery.fixed_icon_size=Vector2i(32,52)
	gallery.icon_mode=ItemList.ICON_MODE_TOP
	gallery.texture_filter=CanvasItem.TEXTURE_FILTER_NEAREST
	box.add_child(gallery)
	var dirs: Array=p.get("dirs",[12,6,0,6] if id=="farmer" else [8,4,0,12])
	var fill:=func(idx):
		gallery.clear()
		for n in total:
			var base:=int(dirs[idx-1]) if idx else 0
			if idx and (not FarmerFrames.matches(n,idx-1) if id=="farmer" else (n<base or n>=base+4)):
				continue
			var icon:=AtlasTexture.new()
			icon.atlas=tex
			icon.region=Rect2((n%cols)*w,(n/cols)*h,w,h)
			gallery.add_item(str(n),icon)
			gallery.set_item_metadata(gallery.item_count-1,n)
	fill.call(0)
	filter.item_selected.connect(fill)
	if total==0:
		label(box,"请在角色资源中指定完整 PNG，目前只生成命令。")
	var frame:=spin(box,"帧编号",current,0,maxi(total-1,65535 if total==0 else 0))
	var frame_label:=box.get_child(frame.get_index()-1)
	var picker:=preload("res://emote_picker.gd").new()
	box.add_child(picker)
	var cmd:=menu(box,["showFrame","animate","faceDirection","move","emote","jump","warp","speed","stopAnimation","ignoreMovementAnimation"])
	var params:=entry(box,"参数（不含角色名）",str(int(frame.value)))
	picker.setup(view.emote_sheet,params)
	var preset: OptionButton
	if id=="farmer":
		preset=menu(box,["选择 Farmer 动作…"]+FarmerFrames.GROUPS.keys())
		preset.item_selected.connect(func(i):
			if i==0: return
			var facing:int=filter.selected-1 if filter.selected>0 else a.dir
			var seq:=FarmerFrames.sequence(preset.get_item_text(i),facing)
			if seq.is_empty():
				note("该动作仅有向下帧")
				return
			cmd.select(1)
			var parts:=PackedStringArray()
			for v in seq: parts.append(str(v))
			params.text="%s true 150 %s"%[str(facing==3)," ".join(parts)]
			params.text_changed.emit(params.text))
	var result:=label(box,"")
	var update:=func():result.text=(cmd.get_item_text(cmd.selected)+" "+model.token(id)+" "+params.text.strip_edges()).strip_edges()
	update.call()
	params.text_changed.connect(func(_v):update.call())
	cmd.item_selected.connect(func(i):
		params.text=[str(int(frame.value)),"false true 200 %d %d"%[int(frame.value),mini(int(frame.value)+1,maxi(total-1,int(frame.value)))],str(a.dir),"0 1 2","8","8","0 0","2","","true"][i]
		for node in [filter,preview_row,gallery,frame_label,frame,preset]:
			if node: node.visible=i!=4
		picker.visible=i==4
		if i==4: picker.sync()
		nodes[0].reset_size.call_deferred()
		update.call())
	if edit_emote>=0:
		cmd.select(4)
		cmd.disabled=true
		cmd.item_selected.emit(4)
		var t: Array=model.sections[edit_emote].t
		params.text=model.source.substr(t[2].a,t.back().b-t[2].a)
		params.text_changed.emit(params.text)
	frame.value_changed.connect(func(v):
		timer.stop()
		view.frames[id]=int(v)
		update_frame_preview(id,int(v))
		view.queue_redraw()
		if cmd.selected==0:
			params.text=str(int(v))
			update.call())
	gallery.item_selected.connect(func(i):frame.value=gallery.get_item_metadata(i))
	var actions:=row(box)
	button(actions,"复制命令",func():
		if valid_action(cmd.selected,params.text):
			DisplayServer.clipboard_set(result.text)
			note(String(TranslationServer.translate("已复制 "))+result.text)
		else: note("参数格式无效"))
	button(actions,"预览",func():
		if not valid_action(cmd.selected,params.text):
			note("参数格式无效")
			return
		var args:=params.text.split(" ",false)
		if cmd.selected==4:
			picker.replay()
		elif cmd.selected==1:
			var seq: Array=[]
			for v in args.slice(3):
				seq.append(int(v))
			view.flips[id]=args[0]=="true"
			play_frames(id,seq,int(args[2]),args[1]=="true")
		elif cmd.selected==0:
			timer.stop()
			view.frames[id]=int(args[0])
			update_frame_preview(id,int(args[0]))
			view.queue_redraw()
		elif cmd.selected==2:
			view.frames[id]=dirs[int(args[0])]
			timer.stop()
			view.flips[id]=id=="farmer" and int(args[0])==3
			update_frame_preview(id,view.frames[id])
			view.queue_redraw()
		else:note("请插入行动后使用右侧播放控制预览"))
	nodes[0].ok_button_text="更新表情" if edit_emote>=0 else "插入行动"
	open_dialog(nodes[0],func():
		if model.issue or not valid_action(cmd.selected,params.text):
			note("事件或动作参数不支持安全插入")
			return
		if edit_emote>=0:
			var section: Dictionary=model.sections[edit_emote]
			model.splice(section.a,section.b,result.text)
			refresh(edit_emote)
			return
		var at:=action_insert_index()
		if at<3 or at<=a.section:
			note("请选择角色创建后的命令作为插入位置")
			return
		model.insert_command(at,result.text)
		insert_at=at+1
		refresh(at))

func valid_action(type: int,args: String) -> bool:
	var t:=args.split(" ",false)
	if type==4: return Emotes.valid(t)
	if type==7: return t.size()==1 and t[0].is_valid_int() and int(t[0])>=0
	if type==8: return t.is_empty() or (t.size()==1 and t[0].is_valid_int())
	if type==9: return t.is_empty() or (t.size()==1 and t[0] in ["true","false"])
	if type==1:
		if t.size()<4 or t[0] not in ["true","false"] or t[1] not in ["true","false"] or not t[2].is_valid_int() or int(t[2])<=0:
			return false
		for v in t.slice(3):
			if not v.is_valid_int() or int(v)<0: return false
		return true
	if t.size()!=(3 if type==3 else (2 if type==6 else 1)):
		return false
	for v in t:
		if not v.is_valid_int(): return false
	return (type not in [2,3] or int(t[-1]) in [0,1,2,3]) and (type not in [0,4] or int(t[0])>=0)

func dialogue_value(token: Dictionary) -> String:
	var literal:String=model.source.substr(token.a,token.b-token.a)
	if literal.begins_with('"'):
		var parser:=JSON.new()
		if parser.parse(literal)==OK and parser.data is String: return parser.data
	return str(token.v)

func translated_line(line: String) -> String:
	var paths: Array=[]
	var key: String
	if line.begins_with("{{i18n:") and line.ends_with("}}"):
		key=line.substr(7,line.length()-9).strip_edges()
		var lookup: Array=config.folders.duplicate()
		for id in model.actors:
			var base:=str(profiles.get(id,{}).get("path","")).get_base_dir()
			if base and base not in lookup: lookup.append(base)
		for folder in lookup:
			if str(folder).is_empty(): continue
			for lang in ["zh","default"]:
				paths.append(str(folder).get_base_dir().path_join("i18n/"+lang+".json"))
	elif line.contains(":"):
		var asset:=line.get_slice(":",0).replace("\\","/")
		if not asset.begins_with("Strings/") or asset.contains(".."): return line
		key=line.substr(line.find(":")+1)
		for suffix in [".zh-CN.json",".json"]:
			paths.append(content_root().path_join(asset+suffix))
	for path in paths:
		if not translations.has(path):
			var data=JSON.parse_string(FileAccess.get_file_as_string(path)) if FileAccess.file_exists(path) else null
			translations[path]=data if data is Dictionary else {}
		if translations[path].has(key): return str(translations[path][key])
	return line

func speaker_texture(id: String) -> Texture2D:
	var asset:=str(model.actors.get(id,{}).get("asset",id))
	var profile: Dictionary=profiles.get(id,profiles.get(asset,{}))
	var paths: Array=[profile.get("portrait",""),content_root().path_join("Portraits/"+asset+".png")]
	for folder in [str(profile.get("path","")).get_base_dir()]+config.folders:
		if str(folder).is_empty(): continue
		paths.append(str(folder).path_join(asset+"_Portrait.png"))
		paths.append(str(folder).get_base_dir().path_join("Portraits/"+asset+".png"))
		if str(folder).get_file().to_lower()=="portraits":
			paths.append(str(folder).path_join(asset+".png"))
	for path in paths:
		var tex:=view.texture(str(path))
		if tex!=null: return tex
	return null

func show_dialogue(id: String,line: String):
	dialogue_panel.full_name=profiles.get(id,{}).get("label",id)
	dialogue_panel.portrait=speaker_texture(id) if id else null
	dialogue_panel.zone=Rect2(Vector2.ZERO,view.size)
	static_speech.wrap=dialogue_panel.paginate
	static_speech.begin(id,translated_line(line),true)
	dialogue_panel.present(static_speech,dialogue_panel.zone)
	if not dialogue_panel.atlas: note("缺少 LooseSprites/Cursors.png，使用备用样式")

func dialogue_editor(insert:=false,mode:=-1):
	var j:=move_insert_index()
	if not insert and command_menu.selected>0: j=command_menu.get_item_metadata(command_menu.selected)
	if j<3 or (insert and not model.editable_section(j)):
		note("请选择可编辑的事件命令")
		return
	var t: Array=model.sections[j].t if j<model.sections.size() else []
	if not insert and t and t[0].v in Flow.QUESTIONS+["splitSpeak"]:
		edit_question(j)
		return
	var existing: bool=not insert and t.size()==3 and t[0].v=="speak"
	if not insert and not existing:
		note("请在命令列表中选择一条 speak 对话")
		return
	var nodes:=dialog("插入对话" if insert else "编辑对话")
	if existing: add_delete_button(nodes[0],j)
	var speaker:=entry(nodes[1],"说话角色",str(t[1].v) if existing else (chosen if model.actors.has(chosen) else ""))
	var draft:=TextEdit.new()
	draft.wrap_mode=TextEdit.LINE_WRAPPING_BOUNDARY
	draft.custom_minimum_size=Vector2(480,120)
	var old_line:=translated_line(dialogue_value(t[2])) if existing else ""
	draft.text=old_line
	nodes[1].add_child(draft)
	var options:=BranchEditor.new()
	if insert:
		options.attach(self,nodes,j,speaker,draft,true)
		if mode>=0:
			options.enabled.button_pressed=true
			options.kind.select(mode)
			options.rebuild()
	draft.placeholder_text="勾选添加选项后，这里填写问题，可留空"
	var modal: ConfirmationDialog=nodes[0]
	modal.dialog_hide_on_ok=false
	modal.confirmed.connect(func():
		if insert and options.enabled.button_pressed:
			if options.apply(): modal.queue_free()
			return
		var id:=speaker.text.strip_edges()
		if not model.safe_name(id) or draft.text.strip_edges().is_empty():
			note("请填写角色和对话内容")
			return
		var encoded:=JSON.stringify(draft.text.replace("\n","#$b#"))
		if existing and draft.text==old_line:
			encoded=model.source.substr(t[2].a,t[2].b-t[2].a)
		var speech: String="speak "+model.token(id)+" "+encoded
		if existing:
			model.splice(t[0].a,t[2].b,speech)
		else:
			model.insert_command(j,speech)
		refresh()
		for i in range(1,command_menu.item_count):
			if command_menu.get_item_metadata(i)==j:
				command_menu.select(i)
				preview_command(i)
				if insert: set_insert_at(j+1)
				break
		modal.queue_free())
	if not insert: options.free()
	modal.popup_centered()

func state() -> Dictionary:
	var items: Array=[]
	for r in doc.rows:
		items.append({"v":r.value,"added":r.added,"location":r.location})
	return {"version":1,"config":project_config(),"original":doc.original,"items":items,"row":row_index,"map":map_id,"scene":scene_index,"name":source_name,"source_path":source_path,"source_hash":source_hash,"viewport":[view.viewport_px.x,view.viewport_px.y,view.game_scale]}

func restore(path: String) -> bool:
	var s=JSON.parse_string(FileAccess.get_file_as_string(path))
	if not s is Dictionary or s.get("version")!=1 or not s.get("config") is Dictionary or not s.get("items") is Array or not s.get("original") is String:
		note("工作区格式无效")
		return false
	var next=FileModel.new()
	if not next.read(s.original,"") or next.rows.size()!=s.items.size():
		note("工作区事件索引无效")
		return false
	for key in ["profiles","maps","folders"]:
		if typeof(s.config.get(key))!=typeof(config[key]):
			note("工作区配置无效")
			return false
	for i in next.rows.size():
		var item=s.items[i]
		if not item is Dictionary or not item.get("v") is String or not item.get("added") is Array or not item.get("location") is String:
			note("工作区条目无效")
			return false
		next.rows[i].value=item.v
		next.rows[i].added=item.added
		next.rows[i].location=item.location
	config=s.config
	# Legacy workspaces persisted generated vanilla profiles and resource paths.
	for key in config.profiles.keys():
		if config.profiles[key].get("kind")=="原版 NPC" and not custom_catalog.has_section_key("profiles",key):
			config.profiles.erase(key)
	for key in config.maps.keys():
		var old:=str(config.maps[key]).replace("\\","/")
		if old.contains("/Content (unpacked)/Maps/") and old.get_basename().get_file()==key and assets.maps.has(key): config.maps.erase(key)
	for folder in config.folders.duplicate():
		if str(folder).get_base_dir().get_file()=="Content (unpacked)" and str(folder).get_file() in ["Maps","Characters","Portraits"]: config.folders.erase(folder)
	bind_assets()
	loaded_map_path=""
	source_name=str(s.get("name","event"))
	source_path=str(s.get("source_path",""))
	source_hash=str(s.get("source_hash",""))
	if source_hash.is_empty(): source_path=""
	set_doc(next)
	select_event(clampi(int(s.get("row",0)),0,next.rows.size()-1))
	if s.has("scene"): select_scene(clampi(int(s.scene),0,scenes.size()-1))
	else: load_map(s.get("map",map_id))
	var vp=s.get("viewport",[])
	if vp is Array and vp.size()==3:
		view.viewport_px=Vector2(maxf(64,float(vp[0])),maxf(64,float(vp[1])))
		view.game_scale=maxf(1,float(vp[2]))
	return true

func write_new(suffix: String,content: String) -> String:
	var folder:=OS.get_user_data_dir().path_join("exports")
	if DirAccess.make_dir_recursive_absolute(folder)!=OK:
		return ""
	var base:=folder.path_join(source_name.get_file().validate_filename()+"_"+Time.get_datetime_string_from_system().replace(":","-"))
	var path:=base+suffix
	var i:=1
	while FileAccess.file_exists(path):
		path=base+"_"+str(i)+suffix
		i+=1
	var file:=FileAccess.open(path,FileAccess.WRITE)
	if not file: return ""
	file.store_string(content)
	file.flush()
	return path if file.get_error()==OK else ""

func save_event():
	if not source_path.is_empty():
		write_event(source_path)
		return
	var picker:=FileDialog.new()
	picker.access=FileDialog.ACCESS_FILESYSTEM
	picker.file_mode=FileDialog.FILE_MODE_SAVE_FILE
	picker.use_native_dialog=true
	picker.title="保存事件 JSON"
	picker.add_filter("*.json")
	picker.current_file=source_name+".json"
	add_child(picker)
	picker.file_selected.connect(func(path): write_event(path);picker.queue_free())
	picker.canceled.connect(picker.queue_free)
	picker.popup_centered_ratio(0.75)

func write_event(path: String):
	var content:String=doc.export_text()
	var next=FileModel.new()
	if not next.read(content,doc.fallback_location) or next.rows.size()!=doc.rows.size():
		note("保存失败：生成的事件 JSON 无法重新读取")
		return
	if path==source_path and (not FileAccess.file_exists(path) or FileAccess.get_file_as_string(path).sha256_text()!=source_hash):
		note("原文件已被其他程序修改或移走。可导出 JSON 副本以保留当前编辑。")
		return
	# Replace only after writing the complete file in the same directory.
	var pending:=path+"."+ResourceUID.id_to_text(ResourceUID.create_id()).trim_prefix("uid://")+".tmp"
	var file:=FileAccess.open(pending,FileAccess.WRITE)
	if file==null:
		note(String(TranslationServer.translate("保存失败："))+error_string(FileAccess.get_open_error()))
		return
	file.store_string(content)
	file.flush()
	var err:=file.get_error()
	file.close()
	if err==OK: err=DirAccess.rename_absolute(pending,path)
	if err!=OK:
		DirAccess.remove_absolute(pending)
		note(String(TranslationServer.translate("保存失败："))+error_string(err))
		return
	for i in doc.rows.size():
		next.rows[i].added=doc.rows[i].added
		next.rows[i].location=doc.rows[i].location
	doc=next
	if source_path.is_empty():
		for row in doc.rows:
			var script:=ScriptModel.new()
			script.scan(row.value)
			var occurrences: Dictionary={}
			for scene in script.scene_layers(row.location):
				var n:int=occurrences.get(scene.location,0)
				occurrences[scene.location]=n+1
				var old_key:=binding_key("",row,scene.location,n)
				if config.scene_maps.has(old_key):
					var key:=binding_key(path,row,scene.location,n)
					config.scene_maps[key]=config.scene_maps[old_key]
					map_library.set_value("scene_maps",key,config.scene_maps[key])
					config.scene_maps.erase(old_key)
		map_library.save("user://map_library.cfg")
	source_path=path
	source_name=path.get_file().get_basename()
	source_hash=content.sha256_text()
	refresh()
	note(String(TranslationServer.translate("已保存："))+path)

func save_workspace():
	if edited.text!=model.json_contents():
		note("请先应用手改文本再保存")
		return
	var content:=JSON.stringify(state(),"\t")
	var path:=write_new(".workspace.json",content)
	if path:
		var file:=FileAccess.open(session_file,FileAccess.WRITE)
		if file:file.store_string(content)
	note(String(TranslationServer.translate("工作区："))+path if path else "工作区写入失败")

func export_file():
	if edited.text!=model.json_contents():
		note("请先应用手改文本再导出")
		return
	var path:=write_new(".json",doc.export_text())
	note(String(TranslationServer.translate("已导出副本："))+path if path else "导出失败")




func raw_dialog():
	var nodes:=dialog("编辑事件字符串")
	var draft:=TextEdit.new()
	draft.text=model.source
	draft.wrap_mode=TextEdit.LINE_WRAPPING_BOUNDARY
	draft.custom_minimum_size=Vector2(700,320)
	nodes[1].add_child(draft)
	open_dialog(nodes[0],func():
		apply_raw(draft.text))

func update_frame_preview(id: String,frame: int):
	if not is_instance_valid(frame_preview) or not view.profiles.has(id): return
	var a: Dictionary=model.actors[id]
	var profile: Dictionary=view.profiles[id]
	var tex: Texture2D=view.texture(profile.get("path",""))
	var w:int=a.get("w",profile.get("w",16))
	var h:int=a.get("h",profile.get("h",32))
	frame_caption.text=String(TranslationServer.translate("帧 %d"))%frame
	frame_preview.texture=null
	if tex==null or mini(w,h)<1: return
	var cols:=tex.get_width()/w
	if cols<1 or frame<0 or frame>=cols*(tex.get_height()/h):
		frame_caption.text+=String(TranslationServer.translate(" · 当前贴图缺少此帧"))
		return
	var atlas:=AtlasTexture.new()
	atlas.atlas=tex
	atlas.region=Rect2(frame%cols*w,frame/cols*h,w,h)
	frame_preview.texture=atlas
	frame_preview.flip_h=view.flips.get(id,id=="farmer" and a.dir==3)

func read_profile(path: String):
	var v=JSON.parse_string(FileAccess.get_file_as_string(path))
	if not v is Dictionary or not v.get("id") is String or not v.get("profile") is Dictionary:
		note("角色配置格式错误")
		return
	var p: Dictionary=v.profile
	if not p.get("path","") is String or not p.get("dirs",[8,4,0,12]) is Array or p.get("dirs",[8,4,0,12]).size()!=4 or int(p.get("w",16))<1 or int(p.get("h",32))<1:
		note("贴图参数无效")
		return
	profiles[v.id]=p
	refresh()

func load_character_catalog(prefer_imports:=true):
	custom_catalog.load("user://characters.cfg")
	if custom_catalog.has_section("profiles"):
		for id in custom_catalog.get_section_keys("profiles"):
			if prefer_imports or not profiles.has(id): profiles[id]=custom_catalog.get_value("profiles",id)
	vanilla_profiles.clear()
	if not profiles.has("farmer"):
		profiles.farmer={"label":"Farmer","kind":"Farmer","path":"builtin://farmer","w":16,"h":32,"dirs":[12,6,0,6]}
		vanilla_profiles.farmer=profiles.farmer.duplicate(true)
	for id in default_npcs.keys():
		var profile: Dictionary=default_npcs[id].duplicate()
		profile.kind="原版 NPC"
		for field in ["path","portrait"]:
			if profile.has(field): profile[field]=content_root().path_join(profile[field])
		if not profiles.has(id):
			vanilla_profiles[id]=profile.duplicate(true)
			profiles[id]=profile
		else:
			default_npcs.erase(id)

func import_character_dialog(path: String):
	var nodes:=dialog("导入角色行走图")
	var id:=entry(nodes[1],"角色名称（事件内部名）",path.get_file().get_basename().trim_suffix("_Sprite"))
	var portrait:=entry(nodes[1],"头像 PNG（可选）","")
	button(nodes[1],"选择头像…",func():browse("*.png",func(v):portrait.text=v))
	open_dialog(nodes[0],func():
		var key:=id.text.strip_edges()
		var avatar:=portrait.text.strip_edges()
		if not model.safe_name(key) or view.texture(path)==null or (avatar and view.texture(avatar)==null):
			note("请检查角色名和 PNG 文件")
			return
		var p: Dictionary=profiles.get(key,{"w":16,"h":32}).duplicate()
		p.merge({"kind":"自定义 NPC","path":path,"portrait":avatar},true)
		profiles[key]=p
		custom_catalog.set_value("profiles",key,p)
		var saved:=custom_catalog.save("user://characters.cfg")
		refresh()
		note(String(TranslationServer.translate("角色已加入「＋ NPC」列表："))+key if saved==OK else "已导入，角色配置写入失败"))

func rebuild_bubbles(focus_marker:=true):
	clear(bubbles)
	for j in range(scenes[scene_index].start,scenes[scene_index].end):
		if model.bare and j<3: continue
		var chip:=preload("res://script_bubble.gd").new()
		chip.section=j
		var raw:String=model.fragment(j)
		chip.text=raw.strip_edges().replace("\n"," ").left(44)
		if chip.text.is_empty(): chip.text="（空）"
		if raw.strip_edges().length()>44: chip.text+="…"
		chip.tooltip_text=raw+String(TranslationServer.translate("\n右键选中，从此播放"))
		var t: Array=model.sections[j].t
		if j>=3 and t and t[0].v in Flow.QUESTIONS:
			var q:=Flow.question(raw,t)
			var items: Array=[]
			var lines: Array=[]
			if j+1<model.sections.size():
				var next: Array=model.sections[j+1].t
				if next and next[0].v=="splitSpeak": lines=Flow.replies(next)
			for a in q.answers.size():
				var detail: String=q.answers[a]
				if a<q.targets.size(): detail+=" → "+q.targets[a]
				if a<lines.size(): detail+=" → "+lines[a]
				if a<q.scripts.size(): detail+=" ▸ "+" · ".join(q.scripts[a])
				items.append(detail)
			var summary: String=("1.6.16+ · " if q.op=="choose" else "")+q.op+" "+q.title+"  ["+" | ".join(items)+"]"
			chip.text=summary.left(72)
			chip.tooltip_text=summary+"\n"+chip.tooltip_text
			chip.modulate=Color("#ffdc96")
		elif j>=3 and t and t[0].v in Flow.NEW: chip.text="1.6.16+ · "+chip.text
		chip.selected_for_play.connect(event_controls.choose)
		chip.insert_requested.connect(drag_insert_marker)
		chip.edit_requested.connect(edit_bubble)
		chip.reorder_requested.connect(move_bubble)
		bubbles.add_child(chip)
		if j>=3 and t and t[0].v=="quickQuestion":
			var branch:=Flow.question(raw,t)
			if not branch.error: chip.branches(branch,preview_answer.bind(j),edit_nested.bind(j))
	insert_marker=preload("res://insert_marker.gd").new()
	bubbles.add_child(insert_marker)
	set_insert_at(insert_at,focus_marker)

func drag_insert_marker(boundary: int):
	cancel_move()
	command_menu.select(0)
	set_insert_at(boundary)
	note("下一条命令将插入黄色标记处")

func set_insert_at(boundary: int,focus_marker:=true):
	var scene: Dictionary=scenes[scene_index]
	var first:=maxi(3,scene.start+1)
	insert_at=-1 if boundary<0 else clampi(boundary,first,default_insert_index())
	if is_instance_valid(insert_marker) and insert_marker.get_parent()==bubbles:
		bubbles.move_child(insert_marker,clampi(move_insert_index()-maxi(3 if model.bare else 0,scene.start),0,bubbles.get_child_count()-1))
		if focus_marker: ensure_marker_visible.call_deferred(insert_marker)

func ensure_marker_visible(marker: Control):
	# Wait for the flow to wrap and the scroll container to update its range.
	await get_tree().process_frame
	await get_tree().process_frame
	if is_instance_valid(marker) and marker==insert_marker and marker.is_visible_in_tree():
		bubbles.get_parent().ensure_control_visible(marker)


func move_bubble(source: int,boundary: int):
	var first:=maxi(3,scenes[scene_index].start+1)
	if source<first or boundary<first or source>=scenes[scene_index].end or boundary>scenes[scene_index].end: return
	if boundary in [source,source+1]: return
	var parts:=PackedStringArray()
	for j in model.sections.size(): parts.append(model.fragment(j))
	if insert_at>=0:
		if source<insert_at: insert_at-=1
		if boundary-int(source<boundary)<insert_at: insert_at+=1
	var fragment:=parts[source]
	parts.remove_at(source)
	parts.insert(boundary-int(source<boundary),fragment)
	model.scan("/".join(parts.slice(3) if model.bare else parts))
	refresh()

func edit_bubble(j: int):
	var t: Array=model.sections[j].t
	if j>=3 and t:
		if CameraTrack.is_pan(t) and t.size()==5 and model.editable_section(j) and model.integer(t,2) and model.integer(t,3) and model.integer(t,4) and int(t[4].v)>=0:
			edit_pan(j)
			return
		if t[0].v in Flow.QUESTIONS+["splitSpeak"]:
			edit_question(j)
			return
		if t[0].v in ["label","goto","fork","switchEvent"]:
			branch_command(j,t[0].v,false)
			return
	if j>=3 and t.size()==3 and t[0].v=="speak":
		preview_command(select_command(j))
		dialogue_editor()
		return
	var nodes:=dialog("编辑脚本片段")
	add_delete_button(nodes[0],j)
	var draft:=TextEdit.new()
	draft.custom_minimum_size=Vector2(470,110)
	draft.wrap_mode=TextEdit.LINE_WRAPPING_BOUNDARY
	draft.text=model.fragment(j)
	nodes[1].add_child(draft)
	open_dialog(nodes[0],func():
		model.splice(model.sections[j].a,model.sections[j].b,draft.text)
		if chosen!="@camera" and not model.actors.has(chosen): chosen=""
		refresh(j))

func cancel_move():
	moving_actor=""
	view.picking_target=false
	if is_instance_valid(move_button): move_button.set_pressed_no_signal(false)

func default_insert_index() -> int:
	if scene_index+1<scenes.size(): return scenes[scene_index].end
	var last:int=model.sections.size()-1
	while last>=3 and model.sections[last].t.is_empty(): last-=1
	if last>=3 and model.sections[last].t[0].v=="end": return last
	return last+1

func move_insert_index() -> int:
	return insert_at if insert_at>=0 else default_insert_index()

func action_insert_index() -> int:
	return move_insert_index()

func update_preview():
	timer.stop()
	view.frames.clear()
	view.flips.clear()
	view.actors={}
	view.preview_emote=-1
	view.route=[]
	view.active_section=-1
	var until: int=scenes[scene_index].end
	for id in model.actors:
		var rows:=ActorState.trace(model,id,until)
		if rows.is_empty(): continue
		var pose: Dictionary=rows.back()
		if id==chosen:
			view.route=rows
			for step in rows:
				if step.j==action_cursor: pose=step
			view.active_section=pose.j
			if pose.op=="emote" and action_cursor==pose.j:
				var args: Array=model.sections[pose.j].t
				if model.integer(args,2) and Emotes.NAMES.has(int(args[2].v)):
					view.preview_emote=int(args[2].v)
			if action_cursor!=pose.j: action_cursor=-1
		set_pose(id,pose)
	show_camera()
	view.queue_redraw()

func set_pose(id: String,pose: Dictionary):
	view.frames.erase(id)
	view.flips.erase(id)
	if pose.get("p")==null:
		view.actors.erase(id)
		return
	var actor: Dictionary=model.actors[id].duplicate()
	actor.p=pose.p
	actor.dir=pose.dir
	view.actors[id]=actor
	if pose.frame!=null:
		view.frames[id]=pose.frame
		view.flips[id]=pose.flip

func select_action(j: int,from_list:=true):
	inspector_tab=0
	event_controls.selected=-1
	stop_playback()
	cancel_move()
	if from_list:
		dialogue_panel.hide()
		command_menu.select(0)
		set_insert_at(j+1 if not view.route.is_empty() and j<view.route.back().j else -1)
	else: select_command(j)
	action_cursor=j
	update_preview()
	properties()

func build_action_list(id: String,host: VBoxContainer):
	var controls:=row(host)
	action_buttons=controls
	button(controls,"＋ 行动",func():
		var a: Dictionary=view.actors.get(id,model.actors[id])
		var dirs: Array=view.profiles[id].get("dirs",[12,6,0,6] if id=="farmer" else [8,4,0,12])
		frame_dialog(id,view.frames.get(id,dirs[clampi(a.dir,0,3)])))
	var edit:=button(controls,"编辑",func(): edit_action(false))
	var remove:=button(controls,"删除",func(): edit_action(true))
	action_list=ItemList.new()
	action_list.custom_minimum_size.y=96
	action_list.size_flags_vertical=Control.SIZE_EXPAND_FILL
	host.add_child(action_list)
	var current:=0
	for i in view.route.size():
		var step: Dictionary=view.route[i]
		var point:=str(step.p) if step.p!=null else tr("待定位")
		var title: String=step.op
		match step.op:
			"initial": title=tr("初始状态 ")+point+tr("  朝向 ")+str(step.dir)
			"move","warp": title+=" "+point
			"faceDirection": title+=" "+str(step.dir)
			"showFrame": title+=" "+str(step.frame)
			"emote":
				var args: Array=model.sections[step.j].t
				if model.integer(args,2):
					var code:=int(args[2].v)
					title+=" %d · %s"%[code,tr(Emotes.NAMES.get(code,"未知"))]
					if Rules.truth(args,3): title+="  →"
			"speed": title+=" "+str(step.speed)
			"ignoreMovementAnimation": title+=" "+tr("开" if step.ignore else "关")
		action_list.add_item(("%d  "%i if i else "")+title)
		action_list.set_item_metadata(i,step.j)
		action_list.set_item_tooltip(i,model.fragment(step.j))
		if step.j==view.active_section: current=i
	edit.disabled=current==0 or not model.editable_section(view.active_section)
	remove.disabled=edit.disabled
	if action_list.item_count:
		action_list.select(current)
		action_list.ensure_current_is_visible.call_deferred()
	action_list.item_selected.connect(func(i): select_action(action_list.get_item_metadata(i)))
	host.add_child(HSeparator.new())

func build_playback(host: VBoxContainer):
	var head:=row(host)
	Workspace.heading(head,"单角色预览")
	playback_info=label(head,"当前地图段")
	playback_info.size_flags_horizontal=Control.SIZE_EXPAND_FILL
	playback_info.horizontal_alignment=HORIZONTAL_ALIGNMENT_RIGHT
	playback_info.clip_text=true
	var bar:=row(host)
	Workspace.accent(button(bar,"播放全部",start_playback.bind(-1)))
	button(bar,"从选中播放",func(): start_playback(view.active_section))
	button(bar,"重播",func(): start_playback(playback_start))
	for b in bar.get_children(): b.size_flags_horizontal=Control.SIZE_EXPAND_FILL
	for b in action_buttons.get_children(): b.size_flags_horizontal=Control.SIZE_EXPAND_FILL
	var transport:=row(host)
	playback_pause=button(transport,"暂停",toggle_playback)
	playback_stop=button(transport,"停止",stop_playback)
	playback_pause.disabled=true
	playback_stop.disabled=true
	var rates:=menu(transport,["0.5×","1×","2×","4×"])
	rates.custom_minimum_size.x=66
	rates.select(playback_rate)
	rates.item_selected.connect(func(i):
		playback_rate=i
		player.rate=Rules.RATES[i])
	var repeat:=CheckBox.new()
	repeat.text="循环"
	repeat.button_pressed=playback_loop
	repeat.toggled.connect(func(on): playback_loop=on)
	transport.add_child(repeat)
	playback_info.add_theme_font_size_override("font_size",12)

func start_playback(j: int):
	event_controls.stop()
	stop_playback()
	cancel_move()
	if not model.actors.has(chosen): return
	if not player.prepare(model,chosen,scenes[scene_index],j,view.profiles[chosen]):
		playback_info.text="当前范围没有可播放的行动"
		if player.warnings: note(" · ".join(player.warnings.map(func(w):return tr(w))))
		return
	playback_start=j
	if view.emote_sheet==null and player.commands.any(func(c): return c.op=="emote"):
		player.warn("缺少 TileSheets/emotes.png")
	playback_hold=0
	timer.paused=true
	for control in action_buttons.get_children(): control.disabled=true
	playback_info.tooltip_text=""
	playback_pause.disabled=false
	playback_stop.disabled=false
	player.rate=Rules.RATES[playback_rate]
	_process(0.0)

func toggle_playback():
	if playback_row<0: return
	player.paused=not player.paused
	playback_pause.text="继续" if player.paused else "暂停"

func stop_playback():
	if playback_row<0 and not player.running: return
	player.stop()
	timer.paused=false
	view.playback_pose={}
	view.playback_section=-1
	view.queue_redraw()
	playback_row=-1
	playback_hold=0
	if is_instance_valid(action_list):
		for i in action_list.item_count:
			if action_list.get_item_metadata(i)==view.active_section:
				action_list.select(i)
				action_list.ensure_current_is_visible()
	if is_instance_valid(playback_pause):
		for control in action_buttons.get_children():
			control.disabled=control.get_index()!=0 and (view.route.is_empty() or view.active_section==view.route[0].j or not model.editable_section(view.active_section))
		playback_pause.disabled=true
		playback_pause.text="暂停"
		playback_stop.disabled=true
		playback_info.text="已恢复编辑预览"
	if player.warnings: note(" · ".join(player.warnings.map(func(w):return tr(w))))

func _process(delta: float):
	if player.paused: return
	if not player.running:
		if playback_row<0: return
		# Hold the last pose briefly so even an isolated warp/showFrame is visible.
		playback_hold-=delta*player.rate
		if playback_hold>0: return
		if not playback_loop:
			stop_playback()
			return
		player.restart()
	player.advance(delta)
	if not player.running: playback_hold=Rules.PREVIEW_HOLD_SECONDS
	view.playback_pose=player.pose()
	view.playback_section=player.motion.get("j",player.section)
	view.queue_redraw()
	if playback_row!=player.section:
		playback_row=player.section
		for i in action_list.item_count:
			if action_list.get_item_metadata(i)==playback_row:
				action_list.select(i)
				action_list.ensure_current_is_visible()
				break
	var status: String="%s  %.2f s"%[tr(player.caption),player.elapsed_ms/1000.0]
	if player.warnings:
		status+=" · "+tr(str(player.warnings.back()))
		playback_info.tooltip_text="\n".join(player.warnings)
	playback_info.text=status

func edit_action(deleting: bool):
	stop_playback()
	var step: Dictionary=view.route[action_list.get_selected_items()[0]]
	var j: int=step.j
	var t: Array=model.sections[j].t
	# Simultaneous moves share a section. Preserve all other groups and flags.
	if step.op=="move" and t.size()>=9:
		var k: int=step.slot
		if deleting:
			model.splice(t[k-1].b,t[k+3].b,"")
			refresh()
			return
		var nodes:=dialog(String(TranslationServer.translate("编辑移动 · "))+chosen)
		var dx:=spin(nodes[1],"相对 X",int(t[k+1].v),-99999,99999)
		var dy:=spin(nodes[1],"相对 Y",int(t[k+2].v),-99999,99999)
		var facing:=spin(nodes[1],"结束朝向",int(t[k+3].v),-1,3)
		open_dialog(nodes[0],func():
			model.numbers(j,k+1,[dx.value,dy.value,facing.value])
			refresh(j))
	elif deleting:
		delete_section(j)
	elif step.op=="emote" and t.size()>=3:
		frame_dialog(chosen,0,j)
	else:
		edit_bubble(j)


func arm_move(id: String):
	stop_playback()
	if not move_button.button_pressed:
		cancel_move()
		update_preview()
		return
	if not model.actors.has(id) or id!=chosen:
		cancel_move()
		note("先选中要移动的角色")
		return
	var at:=action_insert_index()
	if model.position_before(id,at)==null:
		cancel_move()
		note("所选命令处尚无法确定该角色的位置")
		return
	set_pose(id,ActorState.before(model,id,at))
	if camera_follows(): view.camera_tile=view.actors.get("farmer",{}).get("p")
	view.queue_redraw()
	moving_actor=id
	view.picking_target=true
	note(String(TranslationServer.translate("点击 "))+id+String(TranslationServer.translate(" 的目标格，起点 "))+str(view.actors[id].p))

func move_to_tile(tile: Vector2i):
	var id:=moving_actor
	if id.is_empty() or id!=chosen: return
	cancel_move()
	update_preview()
	if not view.map.is_empty() and not Rect2i(Vector2i.ZERO,view.map.size).has_point(tile):
		note("目标格在地图外")
		return
	if id=="@camera":
		insert_pan(tile)
		return
	var at:=action_insert_index()
	var previous:int=model.sections.size()
	var err:String=model.insert_move(id,tile,axis_order.selected==0,at)
	if err:
		note(err)
		return
	insert_at=at+model.sections.size()-previous
	refresh(insert_at-1)
	note(id+String(TranslationServer.translate(" 移动至 "))+str(tile))

func select_command(section: int) -> int:
	set_insert_at(section)
	for i in range(1,command_menu.item_count):
		if command_menu.get_item_metadata(i)==section:
			command_menu.select(i)
			return i
	command_menu.select(0)
	return 0

func select_scene(index: int):
	insert_at=-1
	stop_playback()
	action_cursor=-1
	playback_start=-1
	scene_index=index
	cam_index=-1
	timer.stop()
	view.frames.clear()
	view.flips.clear()
	refresh()
	if chosen!="@camera" and not view.actors.has(chosen):
		select_actor(str(view.actors.keys()[0]) if not view.actors.is_empty() else "")

func scene_warp(id: String) -> int:
	var scene: Dictionary=scenes[scene_index]
	for j in range(scene.start+1,scene.end):
		var t: Array=model.sections[j].t
		if t.size()>=4 and t[0].v=="warp" and t[1].v==id and model.integer(t,2) and model.integer(t,3):
			return j
	return -1

func place_in_scene(id: String,pos: Vector2i):
	var warp:=scene_warp(id)
	if warp>=0: model.numbers(warp,2,[pos.x,pos.y])
	else:
		var at:=maxi(scenes[scene_index].start,model.actors[id].section)+1
		model.insert_command(at,"warp %s %d %d"%[model.token(id),pos.x,pos.y])

func scene_dialog():
	var nodes:=dialog("添加切换地图命令")
	var destinations:=menu(nodes[1],["选择地图…"]+config.maps.keys())
	var name_field:=entry(nodes[1],"目标地点或临时地图名","")
	destinations.item_selected.connect(func(i):
		if i>0: name_field.text=destinations.get_item_text(i))
	var kind:=menu(nodes[1],["地点 · changeLocation","临时地图 · changeToTemporaryMap"])
	label(nodes[1],"地图切换命令将插入黄色标记处。")
	open_dialog(nodes[0],func():
		var id:=name_field.text.strip_edges()
		var at:=move_insert_index()
		if not model.safe_name(id) or at<3 or not model.editable_section(at):
			note("请检查地图名和事件脚本")
			return
		var cmd: String="changeLocation "+model.token(id) if kind.selected==0 else "changeToTemporaryMap "+model.token(id)+" false"
		model.insert_command(at,cmd)
		select_scene(scene_index+1))

func camera_follows() -> bool:
	if cam_index<0 or cam_index>=model.sections.size(): return false
	if cam_index==1: return model.fragment(1).strip_edges()=="follow"
	var tokens: Array=model.sections[cam_index].t
	return not tokens.is_empty() and tokens[0].v=="viewport" and tokens.back().v=="unfreeze"

func set_camera_mode(follow: bool):
	var center: Vector2i=view.camera_tile if view.camera_tile!=null else Vector2i.ZERO
	var coords:="%d %d"%[center.x,center.y]
	var command:="follow" if follow else coords
	if cam_index!=1:
		command="viewport 0 0 false unfreeze" if follow else "viewport "+coords
	if cam_index<0:
		cam_index=scenes[scene_index].start+1
		model.insert_command(cam_index,command)
	else:
		var t: Array=model.sections[cam_index].t
		if t.is_empty(): return
		model.splice(t[0].a,t.back().b,command)
	refresh()

func add_delete_button(modal: ConfirmationDialog,j: int):
	var remove:=modal.add_button("删除",true,"remove")
	remove.disabled=j<3
	if remove.disabled:
		remove.tooltip_text="事件头的三个片段必须保留"
	modal.custom_action.connect(func(action):
		if action!="remove" or j<3: return
		modal.hide()
		modal.queue_free()
		delete_section(j))

func delete_section(j: int):
	if j<3: return
	if scene_index>0 and scenes[scene_index].start==j: scene_index-=1
	if cam_index==j: cam_index=-1
	elif cam_index>j: cam_index-=1
	if insert_at>j: insert_at-=1
	if model.bare and j==3: model.splice(0,mini(model.source.length(),model.sections[j].b+1),"")
	else: model.splice(model.sections[j].a-1,model.sections[j].b,"")
	refresh()

func insert_preset(i: int):
	var at:=move_insert_index()
	if i==6 and at>3 and model.sections[at-1].t and model.sections[at-1].t[0].v in Flow.QUESTIONS:
		edit_question(at-1,true)
		return
	if i in [5,6,7,11]:
		dialogue_editor(true,{5:0,6:1,7:2,11:4}[i])
		return
	if i in [8,9,12,13]:
		branch_command(at,{8:"fork",9:"switchEvent",12:"label",13:"goto"}[i],true)
		return
	if i==10:
		model.insert_command(at,"resetVariable")
		refresh()
		return
	if at<3 or not model.editable_section(at):
		note("当前事件不能在此处插入命令")
		return
	var presets:=["pause 500","globalFade","globalFade/viewport -1000 -1000","waitForAllStationary","skippable"]
	model.insert_command(at,presets[i])
	insert_at=at+presets[i].count("/")+1
	refresh()

func linked_key(key: String) -> bool:
	for r in doc.rows:
		if r.location!=doc.rows[row_index].location or not ("fork " in r.value or "switchEvent " in r.value): continue
		var other=ScriptModel.new()
		other.scan(r.value)
		for sec in other.sections:
			if sec.t and sec.t[0].v in ["fork","switchEvent"] and Flow.target(sec.t)==key: return true
	return false

func has_branching() -> bool:
	return model.sections.any(func(sec):return sec.t and sec.t[0].v in Flow.OPS)

func preview_answer(a: int,j: int):
	event_controls.plan[j]=[a]
	event_controls.start(-1)

func edit_nested(a: int,k: int,j: int):
	var panel=edit_question(j)
	if panel: panel.edit_child(panel.data[a],k)

func edit_question(j: int,add_reply:=false):
	var reply:=-2 if add_reply else -1
	if model.sections[j].t[0].v=="splitSpeak":
		reply=j
		j-=1
		while j>=3 and (not model.sections[j].t or model.sections[j].t[0].v not in Flow.QUESTIONS): j-=1
		if j<3:
			branch_command(reply,"splitSpeak",false)
			return null
	var nodes:=dialog(String(TranslationServer.translate("编辑选项 · "))+model.sections[j].t[0].v+(" · 1.6.16+" if model.sections[j].t[0].v=="choose" else ""))
	add_delete_button(nodes[0],reply if reply>=0 else j)
	var actor:=entry(nodes[1],"说话角色（splitSpeak）",chosen if model.actors.has(chosen) else "")
	var text:=TextEdit.new()
	text.custom_minimum_size=Vector2(550,70)
	nodes[1].add_child(text)
	var panel:=BranchEditor.new()
	panel.attach(self,nodes,j,actor,text,false,reply)
	var modal: ConfirmationDialog=nodes[0]
	modal.dialog_hide_on_ok=false
	modal.confirmed.connect(func():
		if panel.apply(): modal.queue_free())
	modal.popup_centered()
	return panel

func branch_command(j: int,op: String,insert: bool):
	var nodes:=dialog(op+(" · 1.6.16+" if op in Flow.NEW else ""))
	var d: ConfirmationDialog=nodes[0]
	var panel: VBoxContainer=nodes[1]
	if not insert: add_delete_button(d,j)
	var text:=entry(panel,"完整指令 · 保留引号和条件",op+" " if insert else model.fragment(j))
	text.custom_minimum_size.x=520
	var commit:=func():
		if insert: model.insert_command(j,text.text)
		else: model.splice(model.sections[j].a,model.sections[j].b,text.text)
		refresh()
	var names: Array=[]
	var addresses: Array=[]
	var scripts:=op in ["fork","switchEvent"]
	if scripts:
		for i in doc.rows.size():
			if doc.rows[i].location==doc.rows[row_index].location:
				names.append(doc.rows[i].key)
				addresses.append(i)
		if op=="fork": label(panel,"fork 目标  或  fork 邮件/回答ID 目标")
	elif op=="goto":
		names.append("end")
		addresses.append(-1)
		for i in model.sections.size():
			var t: Array=model.sections[i].t
			if t.size()==2 and t[0].v=="label":
				names.append(t[1].v)
				addresses.append(i)
			if t and t[0].v=="end": addresses[0]=i
		label(panel,'goto 标签 "条件" 后备标签 · end 跳到最后一条 end')
	if scripts or op=="goto":
		var bar=row(panel)
		var pick=menu(bar,["选择已有目标"]+names)
		pick.item_selected.connect(func(i):
			if i>0: text.text=op+" "+model.token(names[i-1]))
		button(bar,"应用并打开脚本" if scripts else "定位标签",func():
			var parsed=ScriptModel.new()
			parsed.scan(text.text)
			var idx:=names.find(Flow.target(parsed.sections[0].t))
			if idx<0 or addresses[idx]<0:
				note("未找到目标")
				return
			d.queue_free()
			if scripts:
				commit.call()
				select_event(addresses[idx])
			else: event_controls.locate(addresses[idx]))
		if scripts:
			var key:=entry(panel,"新建无头分支 · 同一数据块","")
			button(panel,"新建并作为目标",func():
				if not model.safe_name(key.text):
					note("请填写有效脚本键")
					return
				var err: String=doc.append_after(row_index,key.text,"end")
				if err:
					note(err)
					return
				events.clear()
				for r in doc.rows: events.add_item(str(r.location)+" · "+str(r.key))
				events.select(row_index)
				for i in addresses.size():
					if addresses[i]>row_index: addresses[i]+=1
				names.append(key.text)
				addresses.append(row_index+1)
				pick.add_item(key.text)
				pick.select(names.size())
				text.text=op+" "+model.token(key.text))
	open_dialog(d,commit)

func branch_checks() -> Array:
	var issues: Array=[]
	for r in doc.rows:
		var m=ScriptModel.new()
		m.scan(r.value)
		if not m.sections.any(func(s):return s.t and s.t[0].v in Flow.OPS): continue
		if not Flow.full(m): m.scan("none/follow//"+r.value)
		var f=Flow.new()
		f.compile(m,r.key,Flow.catalog(doc.rows,r.location))
		if f.invalid: issues.append(str(r.key)+" · "+f.invalid)
		if f.modern and str(config.get("target_version","1.6.15")).naturalnocasecmp_to("1.6.16")<0:
			issues.append(str(r.key)+String(TranslationServer.translate(" · 使用 1.6.16+ 指令，低版本不兼容")))
		for j in f.problems: issues.append("%s #%d · %s"%[f.records[j].key,j-2,f.problems[j]])
	return issues

func check_export(callback: Callable):
	var issues:=branch_checks()
	if issues.is_empty():
		callback.call()
		return
	var nodes:=dialog("分支检查 · 保留原始脚本")
	var body:=TextEdit.new()
	body.custom_minimum_size=Vector2(560,220)
	body.text="\n".join(issues)
	body.editable=false
	nodes[1].add_child(body)
	nodes[0].ok_button_text="仍然保存原文"
	open_dialog(nodes[0],callback)

# Dialogue keys live in Characters/Dialogue, not in the event data itself.
func npc_reply(id: String,key: String) -> String:
	if not model.safe_name(id) or id in [".",".."]: return ""
	var profile: Dictionary=profiles.get(id,{})
	var paths: Array=[profile.get("dialogue","")]
	for dir in [str(profile.get("path","")).get_base_dir()]+config.folders:
		var folder:=str(dir).simplify_path()
		if not folder: continue
		paths.append(folder.path_join(id+"_Dialogue.json"))
		paths.append(folder.get_base_dir().path_join("Data/"+id+"_Dialogue.json"))
		if folder.get_file().to_lower()=="dialogue":
			paths.append(folder.path_join(id+".zh-CN.json"))
			paths.append(folder.path_join(id+".json"))
	for suffix in [".zh-CN.json",".json"]:
		paths.append(content_root().path_join("Characters/Dialogue/"+id+suffix))
	for path in paths:
		if not path or not FileAccess.file_exists(path): continue
		if not translations.has(path):
			var json:=JSON.new()
			if json.parse(FileAccess.get_file_as_string(path))!=OK or not json.data is Dictionary: continue
			translations[path]=json.data
		var doc_data: Dictionary=translations[path]
		if doc_data.get(key) is String: return translated_line(doc_data[key])
		for change in doc_data.get("Changes",[]):
			if not change is Dictionary or change.has("When"): continue
			if str(change.get("Target","")).replace("\\","/")!="Characters/Dialogue/"+id: continue
			var entries=change.get("Entries")
			if entries is Dictionary and entries.get(key) is String: return translated_line(entries[key])
	return ""
