extends VBoxContainer
const Emotes=preload("res://playback/emotes.gd")
var gallery:=ItemList.new()
var immediate:=CheckBox.new()
var preview:=TextureRect.new()
var caption:=Label.new()
var code:=8
var elapsed:=0.0
var sheet: Texture2D
var params: LineEdit
var last_frame:=-1

func setup(texture: Texture2D,field: LineEdit):
	sheet=texture
	params=field
	gallery.custom_minimum_size=Vector2(450,172)
	gallery.max_columns=5
	gallery.fixed_column_width=84
	gallery.fixed_icon_size=Vector2i(30,30)
	gallery.icon_mode=ItemList.ICON_MODE_TOP
	gallery.texture_filter=CanvasItem.TEXTURE_FILTER_NEAREST
	gallery.add_theme_font_size_override("font_size",12)
	add_child(gallery)
	for key in Emotes.NAMES:
		var i:=gallery.add_item("%d %s"%[key,Emotes.NAMES[key]],Emotes.icon(sheet,key))
		gallery.set_item_metadata(i,key)
	var bar:=HBoxContainer.new()
	add_child(bar)
	preview.custom_minimum_size=Vector2(56,56)
	preview.expand_mode=TextureRect.EXPAND_IGNORE_SIZE
	preview.texture_filter=CanvasItem.TEXTURE_FILTER_NEAREST
	bar.add_child(preview)
	caption.size_flags_horizontal=Control.SIZE_EXPAND_FILL
	bar.add_child(caption)
	immediate.text="立即继续（true）"
	bar.add_child(immediate)
	gallery.item_selected.connect(func(i):
		code=gallery.get_item_metadata(i)
		write_params())
	immediate.toggled.connect(func(_on): write_params())
	params.text_changed.connect(func(_s): if visible: sync())
	hide()

func write_params():
	params.text=str(code)+(" true" if immediate.button_pressed else "")
	params.text_changed.emit(params.text)

func sync():
	var args:=params.text.split(" ",false)
	if not Emotes.valid(args):
		code=-1
		preview.texture=null
		gallery.deselect_all()
		caption.text="请输入有效的表情编号"
		return
	code=int(args[0])
	gallery.select(Emotes.NAMES.keys().find(code))
	immediate.set_pressed_no_signal(args.size()==2 and args[1].to_lower()=="true")
	caption.text=(String(TranslationServer.translate("%s · 帧 %d–%d"))%[tr(Emotes.NAMES[code]),code,code+3]) if sheet else "未找到 emotes.png"
	replay()

func replay():
	elapsed=0
	last_frame=-1
	_process(0)

func _process(delta: float):
	if not visible or not sheet or code<0: return
	elapsed=fmod(elapsed+delta*1000,Emotes.DURATION)
	var frame:=Emotes.frame(code,elapsed)
	if frame!=last_frame:
		preview.texture=Emotes.icon(sheet,frame)
		last_frame=frame
