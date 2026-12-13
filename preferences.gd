extends ColorRect
const UI=preload("res://workspace_ui.gd")
const Assets=preload("res://game_assets.gd")
const FILE="user://settings.cfg"
const GUIDE="https://stardewvalleywiki.com/Modding:Editing_XNB_files"
var cfg:=ConfigFile.new()
var editor
var language: OptionButton
var directory: LineEdit
var farmer_path: LineEdit
var grid: CheckBox
var auto: CheckBox
var follow: CheckBox
var depth: CheckBox
var read_ms: SpinBox
var results: VBoxContainer
var progress: ProgressBar
var done: Button
var info: Label
var scan_button: Button
var cancel: Button
var worker:=Thread.new()
var found
var startup:=true
var fast:=false
var inputs: Array=[]
var previous_locale:=""
var title: Label
var scroll: ScrollContainer
var intro: Label
var scan_key:=[]

var reset_button: Button
var confirmation: ConfirmationDialog

func reset_initialization():
	if startup or worker.is_started(): return
	var clean:=ConfigFile.new()
	clean.set_value("ui","initialized",false)
	if clean.save(FILE)!=OK:
		info.text="设置写入失败"
		return
	editor.open_settings(true)
	queue_free()

func setup(host,force_setup:=false):
	startup=force_setup or not host.ready_ui
	editor=host
	cfg.load(FILE)
	previous_locale=cfg.get_value("ui","language","zh_CN" if OS.get_locale_language()=="zh" else "en")
	TranslationServer.set_locale(previous_locale)
	color=Color("#101722")
	set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	theme=host.theme.duplicate()
	UI.style(theme)
	var center:=CenterContainer.new()
	add_child(center)
	center.set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	var form:=VBoxContainer.new()
	scroll=ScrollContainer.new()
	scroll.horizontal_scroll_mode=ScrollContainer.SCROLL_MODE_DISABLED
	UI.panel(center,scroll,24,18)
	form.size_flags_horizontal=SIZE_EXPAND_FILL
	scroll.add_child(form)
	resized.connect(fit)
	fit()
	title=editor.label(form,editor.product_name+"   "+editor.version_text)
	title.add_theme_font_size_override("font_size",23)
	editor.label(form,editor.subtitle)
	intro=editor.label(form,"编排事件、编辑角色行动并预览剧情。请选择解包后的游戏资源目录。")
	intro.autowrap_mode=TextServer.AUTOWRAP_WORD_SMART
	var top=editor.row(form)
	UI.heading(top,"界面语言")
	language=editor.menu(top,["简体中文","English"])
	language.select(0 if previous_locale.begins_with("zh") else 1)
	language.item_selected.connect(change_locale)
	editor.button(top,"解包教程 ↗",func():OS.shell_open(GUIDE))
	form.add_child(HSeparator.new())
	directory=path_input(form,"解包资源目录",cfg.get_value("game","root",""))
	farmer_path=path_input(form,"独立 Farmer 目录（可选）",cfg.get_value("game","farmer",""))
	var line=editor.row(form)
	scan_button=editor.button(line,"重新扫描",scan)
	progress=ProgressBar.new()
	progress.size_flags_horizontal=SIZE_EXPAND_FILL
	line.add_child(progress)
	editor.label(line,"* 必需，其他资源可稍后补充")
	results=VBoxContainer.new()
	results.add_theme_constant_override("separation",2)
	form.add_child(results)
	form.add_child(HSeparator.new())
	UI.heading(form,"预览偏好")
	var options=editor.row(form)
	grid=toggle(options,"网格",editor.view.grid if not startup else cfg.get_value("ui","grid",true))
	auto=toggle(options,"自动对话",editor.event_controls.auto_dialogue.button_pressed if not startup else cfg.get_value("ui","auto",true))
	follow=toggle(options,"跟随气泡",editor.event_controls.tracking if not startup else cfg.get_value("ui","follow",true))
	depth=toggle(options,"Front 额外遮挡一行",editor.view.front_extra_row if not startup else cfg.get_value("ui","depth",false))
	read_ms=editor.spin(editor.row(form),"自动阅读（毫秒 / 字）",int(editor.event_controls.read_speed.value if not startup else cfg.get_value("ui","read_ms",100)),30,500)
	read_ms.step=10
	info=editor.label(form,"")
	info.autowrap_mode=TextServer.AUTOWRAP_WORD_SMART
	info.add_theme_color_override("font_color",Color("#ffce80"))
	var bottom=editor.row(form)
	cancel=editor.button(bottom,"取消",dismiss)
	cancel.visible=not startup
	done=UI.accent(editor.button(bottom,"完成配置并进入编辑器" if startup else "保存设置",apply))
	done.size_flags_horizontal=SIZE_EXPAND_FILL
	done.disabled=true
	if not startup:
		reset_button=editor.button(bottom,"重置初始化配置",func():confirmation.popup_centered())
		confirmation=ConfirmationDialog.new()
		add_child(confirmation)
		confirmation.title="重置初始化配置"
		confirmation.dialog_text="将清除语言、资源目录和预览偏好，并返回首次配置。\n事件文件、工作区、自定义角色和地图都会保留。"
		confirmation.ok_button_text="确认重置"
		confirmation.cancel_button_text="取消"
		confirmation.confirmed.connect(reset_initialization)
		intro.text="更换资源目录不会覆盖自定义角色和地图。"
	fast=startup and cfg.get_value("ui","initialized",false)
	if fast: hide()
	if directory.text: scan()
	else:
		show()
		info.text="请选择包含 Characters、Maps 等文件夹的目录。"

func fit():
	scroll.custom_minimum_size=Vector2(maxf(360,minf(740,size.x-76)),maxf(180,minf(688,size.y-68)))

func path_input(parent: Control,caption: String,value: String) -> LineEdit:
	UI.heading(parent,caption)
	var line=editor.row(parent)
	var field:=LineEdit.new()
	field.size_flags_horizontal=SIZE_EXPAND_FILL
	field.text=value
	field.auto_translate_mode=AUTO_TRANSLATE_MODE_DISABLED
	line.add_child(field)
	field.text_changed.connect(func(_s):done.disabled=true)
	field.text_submitted.connect(func(_s):scan())
	var picker=editor.button(line,"选择目录…",func():
		var dialog:=FileDialog.new()
		dialog.access=FileDialog.ACCESS_FILESYSTEM
		dialog.file_mode=FileDialog.FILE_MODE_OPEN_DIR
		dialog.use_native_dialog=true
		add_child(dialog)
		dialog.dir_selected.connect(func(path):
			field.text=path
			dialog.queue_free()
			scan())
		dialog.canceled.connect(dialog.queue_free)
		dialog.popup_centered_ratio(0.7))
	inputs.append([field,picker])
	return field

func toggle(parent: Control,caption: String,value: bool) -> CheckBox:
	var box:=CheckBox.new()
	parent.add_child(box)
	box.text=caption
	box.button_pressed=value
	return box

func change_locale(i: int):
	TranslationServer.set_locale("zh_CN" if i==0 else "en")
	if found!=null and not worker.is_started(): show_results()

func scan():
	if worker.is_started(): return
	done.disabled=true
	scan_button.disabled=true
	cancel.disabled=true
	if reset_button: reset_button.disabled=true
	for pair in inputs:
		pair[0].editable=false
		pair[1].disabled=true
	editor.clear(results)
	progress.value=0
	info.text="正在检测资源…"
	found=Assets.new()
	scan_key=[directory.text.strip_edges().replace("\\","/"),farmer_path.text.strip_edges().replace("\\","/")]
	if worker.start(found.scan.bind(scan_key[0],scan_key[1]))!=OK:
		show()
		info.text="扫描线程无法启动"
		unlock()

func unlock():
	for pair in inputs:
		pair[0].editable=true
		pair[1].disabled=false
	scan_button.disabled=false
	cancel.disabled=false
	if reset_button: reset_button.disabled=false

func _process(_delta):
	if not worker.is_started(): return
	progress.value=found.percent()
	if worker.is_alive(): return
	worker.wait_to_finish()
	if not found.valid: show()
	progress.value=100
	unlock()
	show_results()
	done.disabled=not found.valid
	if fast and found.valid:
		editor.enter_editor(found,cfg)
		queue_free()
	fast=false

func _exit_tree():
	if worker.is_started(): worker.wait_to_finish()

func show_results():
	editor.clear(results)
	for row in found.rows:
		var line=editor.row(results)
		var name_label=editor.label(line,tr(row.name)+(" *" if row.required else ""))
		name_label.custom_minimum_size.x=160
		var state=editor.label(line,tr(row.state)+("  ·  "+str(row.count) if row.count else ""))
		state.add_theme_color_override("font_color",Color("#89e3cd" if row.state=="已找到" else "#ffc778"))
		if row.details:
			UI.spacer(line)
			var details=editor.label(results,"\n".join(row.details))
			details.auto_translate_mode=AUTO_TRANSLATE_MODE_DISABLED
			details.autowrap_mode=TextServer.AUTOWRAP_WORD_SMART
			details.visible=row.required or row.details.size()==1
			editor.button(line,"查看路径",func():details.visible=not details.visible)
	info.text="资源检测完成" if found.valid else "请检查必需文件及目录结构，使用解包后的 PNG 和 TMX。"

func dismiss():
	TranslationServer.set_locale(previous_locale)
	editor.workspace.visible=true
	queue_free()

func apply():
	if done.disabled or worker.is_started() or not found.valid: return
	cfg.set_value("ui","initialized",true)
	cfg.set_value("ui","language","zh_CN" if language.selected==0 else "en")
	cfg.set_value("game","root",found.root)
	cfg.set_value("game","farmer",scan_key[1])
	cfg.set_value("ui","grid",grid.button_pressed)
	cfg.set_value("ui","auto",auto.button_pressed)
	cfg.set_value("ui","follow",follow.button_pressed)
	cfg.set_value("ui","depth",depth.button_pressed)
	cfg.set_value("ui","read_ms",int(read_ms.value))
	if cfg.save(FILE)!=OK:
		info.text="设置写入失败"
		return
	editor.enter_editor(found,cfg)
	queue_free()
