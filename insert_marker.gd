extends Button
## A flow child only. Never a script section.
var pointer:=Vector2.ZERO

func local_drop(target: Control,fallback: Vector2) -> Vector2:
	if not is_processing(): return fallback
	return target.get_global_transform_with_canvas().affine_inverse()*pointer

func _input(event: InputEvent):
	if is_processing() and event is InputEventMouse:
		pointer=event.position

func _ready():
	set_process(false)
	text="插入"
	add_theme_color_override("font_color",Color("#362710"))
	add_theme_color_override("font_focus_color",Color("#362710"))
	tooltip_text="拖到命令的左半边或右半边，调整下一条命令的位置"
	mouse_default_cursor_shape=Control.CURSOR_DRAG
	var style:=StyleBoxFlat.new()
	style.bg_color=Color("#ffcb65")
	style.set_corner_radius_all(5)
	style.content_margin_left=6
	style.content_margin_right=6
	for state in ["normal","hover","pressed"]:
		add_theme_stylebox_override(state,style)
		add_theme_color_override("font_"+state+"_color",Color("#362710"))

func _get_drag_data(_pos: Vector2) -> Variant:
	var ghost:=Label.new()
	ghost.text="插入"
	ghost.modulate=Color("#ffcb65")
	set_drag_preview(ghost)
	pointer=get_global_transform_with_canvas()*_pos
	set_process(true)
	return {"insertion_marker":self}

func _notification(what: int):
	if what==NOTIFICATION_DRAG_END: set_process(false)

func _process(delta: float):
	var scroll:=get_parent().get_parent() as ScrollContainer
	if not scroll: return
	var p:=local_drop(scroll,Vector2.ZERO)
	if p.x<0 or p.x>scroll.size.x or p.y<0 or p.y>scroll.size.y: return
	if p.y<20 or p.y>scroll.size.y-20:
		scroll.scroll_vertical+=roundi(delta*360)*(1 if p.y>scroll.size.y/2 else -1)
