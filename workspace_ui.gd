extends RefCounted

static func box(color: String,x:=8,y:=4,radius:=5) -> StyleBoxFlat:
	var style:=StyleBoxFlat.new()
	style.bg_color=Color(color)
	style.set_corner_radius_all(radius)
	style.content_margin_left=x
	style.content_margin_right=x
	style.content_margin_top=y
	style.content_margin_bottom=y
	return style

static func style(t: Theme):
	t.set_constant("separation","VBoxContainer",6)
	t.set_constant("separation","HBoxContainer",5)
	t.set_color("font_color","Label",Color("#c3d0dd"))
	for key in ["Button","OptionButton","MenuButton"]:
		for state in ["normal","hover","pressed","disabled","hover_pressed"]:
			var color: String={"normal":"#313f50","hover":"#43566c","pressed":"#245e63","disabled":"#24303d","hover_pressed":"#29787a"}[state]
			if key=="OptionButton" and state=="normal": color="#151f2b"
			var bg:=box(color)
			if key=="OptionButton": bg.content_margin_right=26
			t.set_stylebox(state,key,bg)
		t.set_color("font_color",key,Color("#e4ecf5"))
		t.set_color("font_disabled_color",key,Color("#8191a1"))
	t.set_stylebox("panel","ItemList",box("#141e29",5,5))
	t.set_stylebox("panel","TabContainer",box("#1e2936",0,5))
	t.set_stylebox("panel","LineEdit",box("#151f2b"))
	for state in ["selected","selected_focus"]:
		t.set_stylebox(state,"ItemList",box("#25565e",4,2,4))
	t.set_constant("v_separation","ItemList",6)
	for key in ["TabBar","TabContainer"]:
		t.set_stylebox("tab_selected",key,box("#30505b",12,5))
		t.set_stylebox("tab_unselected",key,box("#18222d",12,5))
		t.set_stylebox("tab_hovered",key,box("#354556",12,5))
		t.set_color("font_selected_color",key,Color("#95f0de"))
		t.set_color("font_unselected_color",key,Color("#b4c2d0"))

static func accent(b: Button) -> Button:
	b.add_theme_stylebox_override("normal",box("#147163",11,4))
	b.add_theme_stylebox_override("hover",box("#188c79",11,4))
	b.add_theme_stylebox_override("pressed",box("#0e5c54",11,4))
	return b

static func panel(parent: Control,child: Control,x:=10,y:=8) -> PanelContainer:
	var frame:=PanelContainer.new()
	frame.add_theme_stylebox_override("panel",box("#1e2936",x,y,7))
	parent.add_child(frame)
	frame.add_child(child)
	return frame

static func heading(parent: Control,title: String) -> Label:
	var h:=Label.new()
	h.text=title
	h.add_theme_color_override("font_color",Color("#86dcca"))
	h.add_theme_font_size_override("font_size",14)
	parent.add_child(h)
	return h

static func dropdown(parent: Control,title: String,items: Dictionary) -> MenuButton:
	var menu:=MenuButton.new()
	menu.text=title+"  ▾"
	parent.add_child(menu)
	var popup:=menu.get_popup()
	var actions:=items.values()
	for key in items: popup.add_item(key)
	popup.index_pressed.connect(func(i): actions[i].call())
	return menu

static func spacer(parent: Control):
	var blank:=Control.new()
	blank.size_flags_horizontal=Control.SIZE_EXPAND_FILL
	parent.add_child(blank)

static func page(tabs: TabContainer,title: String) -> VBoxContainer:
	var sc:=ScrollContainer.new()
	sc.name=title
	sc.horizontal_scroll_mode=ScrollContainer.SCROLL_MODE_DISABLED
	tabs.add_child(sc)
	var col:=VBoxContainer.new()
	col.size_flags_horizontal=Control.SIZE_EXPAND_FILL
	col.size_flags_vertical=Control.SIZE_EXPAND_FILL
	sc.add_child(col)
	return col
