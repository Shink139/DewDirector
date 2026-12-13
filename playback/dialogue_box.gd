extends Control
signal advance_requested
signal answered(index: int)
var choice_scroll:=ScrollContainer.new()
var rows:=VBoxContainer.new()
var options: Array=[]
var selected:=-1
var signature:=""
var atlas: Texture2D
var portrait: Texture2D
var full_name:=""
var speech
var zone:=Rect2()
var area:=Rect2()
var scale_px:=1.0
var font_size:=16
var text_width:=0.0
var line_height:=0
var has_portrait:=false
var shown_page:=-1
var showing:=""
var portrait_rect:=Rect2()

func _ready():
	choice_scroll.horizontal_scroll_mode=ScrollContainer.SCROLL_MODE_DISABLED
	add_child(choice_scroll)
	rows.size_flags_horizontal=SIZE_EXPAND_FILL
	choice_scroll.add_child(rows)
	choice_scroll.hide()
	texture_filter=CanvasItem.TEXTURE_FILTER_NEAREST
	mouse_default_cursor_shape=Control.CURSOR_POINTING_HAND
	hide()

func _has_point(point: Vector2) -> bool:
	return area.grow(10*scale_px).has_point(point)

func _gui_input(e: InputEvent):
	if e is InputEventMouseButton and e.pressed and e.button_index==MOUSE_BUTTON_LEFT:
		advance_requested.emit()
		accept_event()

func layout(rect: Rect2,with_face: bool):
	zone=rect
	has_portrait=with_face
	scale_px=maxf(0.2,minf(2.1,minf(rect.size.x/358.0,rect.size.y/312.0)))
	var w:=minf(rect.size.x-26*scale_px,366*scale_px)
	var h: float=(96 if with_face else 69)*scale_px
	area=Rect2(Vector2(rect.get_center().x-w/2,rect.end.y-h-14*scale_px).round(),Vector2(w,h).round())
	font_size=maxi(9,roundi(scale_px*11))
	line_height=get_theme_default_font().get_height(font_size)+2
	text_width=w-(134 if with_face else 14)*scale_px

func paginate(text: String,id: String) -> Array:
	layout(zone,not id.is_empty() and portrait!=null)
	var font:=get_theme_default_font()
	var result: Array=[]
	var lines:=PackedStringArray()
	var max_lines:=maxi(1,floori((area.size.y-17*scale_px)/line_height))
	var line:=""
	var used:=0.0
	for c in text:
		var width:=font.get_string_size(c,HORIZONTAL_ALIGNMENT_LEFT,-1,font_size).x
		if c=="\n" or (not line.is_empty() and used+width>text_width):
			lines.append(line)
			line=""
			used=0
			if lines.size()>=max_lines:
				result.append("\n".join(lines))
				lines.clear()
		if c!="\n":
			line+=c
			used+=width
	if line: lines.append(line)
	if not lines.is_empty(): result.append("\n".join(lines))
	return result

func present(data,rect: Rect2,question:=false):
	speech=data
	visible=data.open
	choice_scroll.visible=question and visible
	if not question: signature=""
	if not visible: return
	layout(rect,not question and not data.speaker.is_empty() and portrait!=null)
	showing=data.pages[data.page].text
	shown_page=data.page
	# Draw in the local coordinates of the camera's visible portion.
	position=rect.position
	size=rect.size
	area.position-=position
	if question:
		var key:=str([rect.size,showing,data.choices,atlas])
		if signature!=key:
			signature=key
			create_choices()
		var h:=minf(size.y-42*scale_px,rows.get_combined_minimum_size().y)
		area.size.y=h+12*scale_px
		area.position.y=size.y-area.size.y-14*scale_px
		choice_scroll.position=area.position+Vector2(3,6)*scale_px
		choice_scroll.size=Vector2(area.size.x-6*scale_px,h)
	queue_redraw()

func tile(src: Rect2,dst: Rect2):
	if atlas: draw_texture_rect_region(atlas,dst,src)

func frame(r: Rect2,s: float):
	if not atlas:
		draw_rect(r,Color("#f8d99e"))
		draw_rect(r,Color("#784120"),false,3)
		return
	var x:=r.position.x
	var y:=r.position.y
	var w:=r.size.x
	var h:=r.size.y
	tile(Rect2(306,320,16,16),r)
	tile(Rect2(275,313,1,6),Rect2(x,y-5*s,w,6*s))
	tile(Rect2(275,328,1,8),Rect2(x+3*s,y+h,w-5*s,8*s))
	tile(Rect2(264,325,8,1),Rect2(x-8*s,y+6*s,8*s,h-7*s))
	tile(Rect2(293,324,7,1),Rect2(x+w,y,7*s,h))
	tile(Rect2(261,311,14,13),Rect2(x-11*s,y-7*s,14*s,13*s))
	tile(Rect2(291,311,12,11),Rect2(x+w-2*s,y-7*s,12*s,11*s))
	tile(Rect2(291,326,12,12),Rect2(x+w-2*s,y+h-2*s,12*s,12*s))
	tile(Rect2(261,327,14,11),Rect2(x-11*s,y+h-s,14*s,11*s))

func _draw():
	if not speech or not speech.open: return
	var s:=scale_px
	var ink:=Color("#492714")
	var font:=get_theme_default_font()
	frame(area,s)
	if choice_scroll.visible: return
	var x:=area.end.x-111*s
	var y:=area.position.y
	if has_portrait:
		tile(Rect2(278,324,9,1),Rect2(x-10*s,y,9*s,area.size.y))
		tile(Rect2(278,313,10,7),Rect2(x-10*s,y-5*s,10*s,7*s))
		tile(Rect2(278,328,10,8),Rect2(x-10*s,area.end.y,10*s,8*s))
		tile(Rect2(583,411,115,97),Rect2(x-2*s,y,115*s,97*s))
		var k: int=speech.pages[speech.page].expression
		var cols:=maxi(1,portrait.get_width()/64)
		if k<0 or k>=cols*(portrait.get_height()/64): k=0
		portrait_rect=Rect2(k%cols*64,k/cols*64,64,64)
		draw_texture_rect_region(portrait,Rect2(x+23*s,y+8*s,64*s,64*s),portrait_rect)
		draw_string(font,Vector2(x,y+88*s),full_name,HORIZONTAL_ALIGNMENT_CENTER,111*s,font_size,ink)
	var start:=area.position+Vector2(4*s,3*s+font.get_ascent(font_size))
	if not has_portrait and full_name:
		draw_string_outline(font,start-Vector2(0,23*s),full_name,HORIZONTAL_ALIGNMENT_LEFT,-1,font_size,4,Color("#442513"))
		draw_string(font,start-Vector2(0,23*s),full_name,HORIZONTAL_ALIGNMENT_LEFT,-1,font_size,Color("#ffe9ab"))
	var count: int=speech.visible_count()
	for line in (showing if count<0 else showing.left(count)).split("\n"):
		draw_string(font,start,line,HORIZONTAL_ALIGNMENT_LEFT,text_width,font_size,ink)
		start.y+=line_height
	if count<0 or count>=showing.length():
		var dest:=Rect2(area.position.x+text_width-5*s,area.end.y-11*s,11*s,12*s)
		if atlas: tile(Rect2(289,342,11,12) if speech.page+1==speech.pages.size() else Rect2(232,346,9,9),dest)
		else: draw_string(font,dest.position+Vector2(0,font_size),"▶",0,-1,font_size,ink)
	var bottom:=area.position.y-10*s
	for i in range(speech.choices.size()-1,-1,-1):
		var rect:=Rect2(area.position.x,bottom-19*s,area.size.x,18*s)
		if rect.position.y<0: break
		draw_rect(rect,Color("#ffdf9e"))
		tile(Rect2(375,357,3,3),rect)
		draw_string(font,rect.position+Vector2(6*s,13*s),speech.choices[i],0,rect.size.x-12*s,font_size,ink)
		bottom=rect.position.y
 
func create_choices():
	for c in rows.get_children():
		rows.remove_child(c)
		c.queue_free()
	options.clear()
	selected=-1
	choice_scroll.scroll_vertical=0
	if showing:
		var heading:=Label.new()
		heading.auto_translate_mode=AUTO_TRANSLATE_MODE_DISABLED
		heading.text=showing
		heading.autowrap_mode=TextServer.AUTOWRAP_WORD_SMART
		heading.add_theme_font_size_override("font_size",font_size)
		heading.add_theme_color_override("font_color",Color("#492714"))
		rows.add_child(heading)
		rows.add_child(HSeparator.new())
	var highlight: StyleBox
	if atlas:
		var patch:=StyleBoxTexture.new()
		patch.texture=atlas
		patch.region_rect=Rect2(375,357,3,3)
		patch.set_texture_margin_all(1)
		highlight=patch
	else:
		var flat:=StyleBoxFlat.new()
		flat.bg_color=Color("#f4aa51")
		highlight=flat
	for i in speech.choices.size():
		var b:=Button.new()
		b.auto_translate_mode=AUTO_TRANSLATE_MODE_DISABLED
		b.text=speech.choices[i]
		b.alignment=HORIZONTAL_ALIGNMENT_LEFT
		b.autowrap_mode=TextServer.AUTOWRAP_WORD_SMART
		b.custom_minimum_size.y=font_size*1.9
		b.focus_mode=FOCUS_NONE
		b.add_theme_font_size_override("font_size",font_size)
		for state in ["normal","hover","pressed","hover_pressed"]:
			b.add_theme_stylebox_override(state,StyleBoxEmpty.new() if state=="normal" else highlight)
		for k in ["font_color","font_hover_color","font_pressed_color","font_hover_pressed_color"]:
			b.add_theme_color_override(k,Color("#492714"))
		b.toggle_mode=true
		b.mouse_entered.connect(func(): focus_choice(i,false))
		b.pressed.connect(func(): answered.emit(i))
		rows.add_child(b)
		options.append(b)
	focus_choice(0,false)

func focus_choice(i: int,scroll:=true):
	selected=wrapi(i,0,options.size())
	for k in options.size():
		options[k].set_pressed_no_signal(k==selected)
		options[k].modulate.a=1 if k==selected else 0.67
	if scroll: choice_scroll.ensure_control_visible(options[selected])

func _input(event: InputEvent):
	if not choice_scroll.is_visible_in_tree() or not event is InputEventKey or not event.pressed or options.is_empty(): return
	match event.keycode:
		KEY_UP: focus_choice(selected-1)
		KEY_DOWN: focus_choice(selected+1)
		KEY_ENTER,KEY_KP_ENTER,KEY_SPACE:
			if not event.echo: answered.emit(selected)
		_: return
	get_viewport().set_input_as_handled()
