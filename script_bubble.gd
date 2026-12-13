extends Button

signal insert_requested(boundary: int)
signal selected_for_play(section: int)
var monitoring:=false
var progress_state:=""

func progress(state: String):
	if state==progress_state: return
	progress_state=state
	modulate=Color(1,1,1,0.48) if state=="done" else Color.WHITE
	for kind in ["normal","hover","pressed"]:
		var style:=get_theme_stylebox(kind) as StyleBoxFlat
		if not style: continue
		style.bg_color={"current":Color("#94601c"),"background":Color("#126e71"),"selected":Color("#425f99")}.get(state,Color("#394852"))
		style.set_border_width_all(2 if state in ["current","selected","background"] else 0)
		style.border_color=Color("#ffcf62") if state=="current" else Color("#75ded5")
		if kind!="normal": style.bg_color=style.bg_color.lightened(0.15)
		style.emit_changed()

func _gui_input(e: InputEvent):
	if e is InputEventMouseButton and e.pressed and e.button_index==MOUSE_BUTTON_RIGHT and section>=3:
		selected_for_play.emit(section)
		accept_event()

signal edit_requested(section: int)
signal reorder_requested(source: int, boundary: int)
var section:=0
var held:=false
var dragged:=false
var hold:=Timer.new()
var drop_side:=0

func _ready():
	auto_translate_mode=AUTO_TRANSLATE_MODE_DISABLED
	for state in ["normal","hover","pressed"]:
		var style:=StyleBoxFlat.new()
		style.set_corner_radius_all(12)
		style.bg_color=Color("#394852") if section>=3 else Color("#354339")
		if state!="normal": style.bg_color=style.bg_color.lightened(0.16)
		style.content_margin_left=10
		style.content_margin_right=10
		style.content_margin_top=4
		style.content_margin_bottom=4
		add_theme_stylebox_override(state,style)
	mouse_exited.connect(clear_drop)
	hold.one_shot=true
	hold.wait_time=0.32
	add_child(hold)
	hold.timeout.connect(start_drag)
	button_down.connect(func():
		held=true
		dragged=false
		if section>=3 and not monitoring: hold.start())
	button_up.connect(func():
		held=false
		hold.stop())
	pressed.connect(func():
		if monitoring: selected_for_play.emit(section)
		elif not dragged: edit_requested.emit(section))

func start_drag():
	if not held or not Input.is_mouse_button_pressed(MOUSE_BUTTON_LEFT): return
	dragged=true
	var preview:=Label.new()
	preview.text=text
	force_drag({"script_bubble":self},preview)

func clear_drop():
	drop_side=0
	queue_redraw()

func _notification(what: int):
	if what==NOTIFICATION_DRAG_END: clear_drop()

func _draw():
	if drop_side!=0:
		var x:=2.0 if drop_side<0 else size.x-2
		draw_line(Vector2(x,1),Vector2(x,size.y-1),Color("#ffcb65"),4)

func _can_drop_data(pos: Vector2,data: Variant) -> bool:
	if not data is Dictionary: return false
	if data.has("insertion_marker"):
		var marker=data.insertion_marker
		if not is_instance_valid(marker) or marker.get_parent()!=get_parent() or section<2: return false
		pos=marker.local_drop(self,pos)
		drop_side=1 if section==2 or pos.x>size.x/2 else -1
		queue_redraw()
		return true
	if section<3: return false
	var source=data.get("script_bubble")
	return is_instance_valid(source) and source.get_parent()==get_parent()

func _drop_data(pos: Vector2,data: Variant):
	if data.has("insertion_marker"):
		pos=data.insertion_marker.local_drop(self,pos)
		clear_drop()
		insert_requested.emit(section+int(section==2 or pos.x>size.x/2))
	else:
		reorder_requested.emit(data.script_bubble.section,section+int(pos.x>size.x/2))

# Keep one flow item per source section so insertion and drag indices do not change.
func branches(q: Dictionary,preview: Callable,edit: Callable):
	var body:=VBoxContainer.new()
	body.position=Vector2(7,3)
	body.mouse_filter=MOUSE_FILTER_IGNORE
	add_child(body)
	var head:=HBoxContainer.new()
	head.mouse_filter=MOUSE_FILTER_IGNORE
	body.add_child(head)
	var expand:=Button.new()
	expand.text="▶"
	expand.flat=true
	expand.toggle_mode=true
	head.add_child(expand)
	var label:=Label.new()
	label.text=text.left(50)
	label.mouse_filter=MOUSE_FILTER_IGNORE
	head.add_child(label)
	text=""
	var children:=VBoxContainer.new()
	body.add_child(children)
	children.hide()
	expand.toggled.connect(func(on):
		children.visible=on
		expand.text="▼" if on else "▶")
	for a in q.scripts.size():
		var bar:=HBoxContainer.new()
		children.add_child(bar)
		var toggle:=Button.new()
		toggle.toggle_mode=true
		toggle.text="    ▶ "+q.answers[a].left(27)
		toggle.flat=true
		bar.add_child(toggle)
		var run:=Button.new()
		run.text="预览路线"
		run.pressed.connect(preview.bind(a))
		bar.add_child(run)
		var group:=VBoxContainer.new()
		children.add_child(group)
		group.hide()
		toggle.toggled.connect(func(on):
			group.visible=on
			toggle.text=("    ▼ " if on else "    ▶ ")+q.answers[a].left(27))
		for k in q.scripts[a].size():
			var child=get_script().new()
			child.monitoring=true
			child.section=k
			child.text="       ↳ "+q.scripts[a][k].left(40)
			child.alignment=HORIZONTAL_ALIGNMENT_LEFT
			child.selected_for_play.connect(edit.bind(a,k).unbind(1))
			group.add_child(child)
	var resize:=func():
		custom_minimum_size=body.get_combined_minimum_size()+Vector2(14,6)
		body.reset_size()
	body.minimum_size_changed.connect(resize)
	resize.call()
