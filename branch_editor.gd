extends VBoxContainer
const Flow=preload("res://playback/branches.gd")
const Bubble=preload("res://script_bubble.gd")
var ui
var window: ConfirmationDialog
var speaker: LineEdit
var draft: TextEdit
var kind: OptionButton
var answer_list: VBoxContainer
var error: Label
var data: Array=[]
var j:=3
var insert:=true
var split:=-1
var trigger: OptionButton
var targets: Array=["_","end"]
var original: Dictionary={}
var separate:=false
var add_reply:=false
var original_line:=""
var original_reply:=""
var original_actor:=""
var enabled: CheckBox

func attach(editor,nodes: Array,index: int,actor: LineEdit,text: TextEdit,adding: bool,reply:=-1):
	ui=editor
	window=nodes[0]
	speaker=actor
	draft=text
	j=index
	insert=adding
	enabled=CheckBox.new()
	enabled.text="添加选项"
	nodes[1].add_child(enabled)
	nodes[1].add_child(self)
	hide()
	enabled.toggled.connect(func(on):
		visible=on
		if on and not kind: build(reply)
		window.reset_size()
		if window.visible: window.popup_centered())
	if not insert:
		enabled.disabled=true
		enabled.button_pressed=true

func build(reply: int):
	var bar=ui.row(self)
	kind=ui.menu(bar,["question null","question + splitSpeak","quickQuestion · 子脚本","question forkN · 翻转变量","choose · 1.6.16+"])
	kind.custom_minimum_size.x=300
	ui.button(bar,"＋ 回答",func():
		add_item("")
		rebuild())
	trigger=ui.menu(self)
	for sec in ui.model.sections:
		if sec.t.size()==2 and sec.t[0].v=="label": targets.append(sec.t[1].v)
	var scroll:=ScrollContainer.new()
	scroll.custom_minimum_size=Vector2(590,240)
	scroll.horizontal_scroll_mode=ScrollContainer.SCROLL_MODE_DISABLED
	add_child(scroll)
	answer_list=VBoxContainer.new()
	answer_list.size_flags_horizontal=SIZE_EXPAND_FILL
	scroll.add_child(answer_list)
	error=ui.label(self,"")
	error.autowrap_mode=TextServer.AUTOWRAP_WORD_SMART
	error.add_theme_color_override("font_color",Color("#ffbf76"))
	if insert:
		add_item("是")
		add_item("否")
	else:
		original_line=ui.model.fragment(j)
		original=Flow.question(original_line,ui.model.sections[j].t)
		draft.text=original.title
		var lines: Array=[]
		if original.op=="choose": kind.select(4)
		if original.op=="quickQuestion": kind.select(2)
		if original.key.begins_with("fork"): kind.select(3)
		if reply>=0: split=reply
		elif j+1<ui.model.sections.size():
			var next: Array=ui.model.sections[j+1].t
			if next.size()>=3 and next[0].v=="splitSpeak": split=j+1
		if reply==-2 and split<0:
			add_reply=true
			separate=original.op=="choose"
		if split>=0:
			var args: Array=ui.model.sections[split].t
			original_reply=ui.model.fragment(split)
			separate=args.size()>3
			if separate: window.title+=" · splitSpeak 1.6.16+"
			original_actor=args[1].v
			speaker.text=original_actor
			lines=Flow.replies(args)
			if kind.selected==0: kind.select(1)
		for i in original.answers.size():
			add_item(original.answers[i])
			if i<lines.size(): data[i].text=lines[i]
			if i<original.scripts.size(): data[i].cmds=original.scripts[i]
			if i<original.targets.size(): data[i].dest=original.targets[i]
			data[i].fork=original.key=="fork"+str(i)
		if split>=0 and lines.size()!=data.size():
			error.text="回复数不匹配，请先用原始命令修正。"
			window.get_ok_button().disabled=true
		if original.error or (original.key!="null" and not original.key.begins_with("fork")):
			error.text=String(TranslationServer.translate("该问题需编辑原始命令 · "))+original.error
			window.get_ok_button().disabled=true
		kind.disabled=true
	kind.item_selected.connect(func(_i): rebuild())
	trigger.item_selected.connect(func(i):
		for k in data.size(): data[k].fork=k==i)
	rebuild()

func add_item(title: String):
	data.append({"title":title,"text":"","cmds":[],"dest":"_","open":true,"fork":data.is_empty()})

func field(parent,record: Dictionary,key: String,hint: String):
	var line:=LineEdit.new()
	line.text=record[key]
	line.placeholder_text=hint
	line.size_flags_horizontal=SIZE_EXPAND_FILL
	line.text_changed.connect(func(v): record[key]=v)
	parent.add_child(line)
	return line

func swap(items: Array,i: int,d: int):
	if d==0: items.remove_at(i)
	elif i+d>=0 and i+d<items.size(): items.insert(i+d,items.pop_at(i))
	rebuild()

func rebuild():
	ui.clear(answer_list)
	trigger.clear()
	trigger.visible=kind.selected==3
	for i in data.size():
		var item: Dictionary=data[i]
		trigger.add_item(String(TranslationServer.translate("回答 %d 时翻转变量 · fork%d"))%[i+1,i])
		if item.fork: trigger.select(i)
		var bar=ui.row(answer_list)
		ui.label(bar,str(i+1))
		field(bar,item,"title","回答内容")
		for d in [-1,1,0]: ui.button(bar,["删除","下移","上移"][d],swap.bind(data,i,d))
		if kind.selected==1 or split>=0 or add_reply:
			var line=ui.row(answer_list)
			field(line,item,"text","对应回复，可用 $h、$s 等表情")
			ui.button(line,"预览",preview.bind(item))
		if kind.selected==4:
			if item.dest not in targets: targets.append(item.dest)
			var menu=ui.menu(bar,targets)
			menu.custom_minimum_size.x=115
			menu.select(targets.find(item.dest))
			menu.item_selected.connect(func(k): item.dest=targets[k])
		if kind.selected==2:
			var tools=ui.row(answer_list)
			ui.button(tools,("▼" if item.open else "▶")+String(TranslationServer.translate(" 子脚本 · "))+str(item.cmds.size()),fold.bind(item))
			ui.button(tools,"＋ 指令",edit_child.bind(item,-1))
			ui.button(tools,"应用并预览此路线",preview_route.bind(i))
			if item.open:
				for k in item.cmds.size():
					var group=ui.row(answer_list)
					ui.label(group,"       ↳")
					var chip=Bubble.new()
					chip.section=k
					chip.monitoring=true
					chip.text=item.cmds[k].left(42)
					chip.tooltip_text=item.cmds[k]
					chip.size_flags_horizontal=SIZE_EXPAND_FILL
					chip.clip_text=true
					chip.selected_for_play.connect(edit_child.bind(item,k).unbind(1))
					group.add_child(chip)
					for d in [-1,1,0]: ui.button(group,["删除","↓","↑"][d],swap.bind(item.cmds,k,d))
		answer_list.add_child(HSeparator.new())

func preview(item: Dictionary):
	var d:=AcceptDialog.new()
	window.add_child(d)
	d.title="回复预览"
	var box=preload("res://playback/dialogue_box.gd").new()
	box.custom_minimum_size=Vector2(620,290)
	d.add_child(box)
	box.atlas=ui.dialogue_panel.atlas
	box.full_name=speaker.text
	box.portrait=ui.speaker_texture(speaker.text)
	box.zone=Rect2(Vector2.ZERO,box.custom_minimum_size)
	var speech=preload("res://playback/dialogue.gd").new()
	speech.wrap=box.paginate
	speech.begin(speaker.text,ui.translated_line(item.text),true)
	box.present(speech,box.zone)
	box.advance_requested.connect(func():
		speech.confirm()
		if not speech.open: d.hide()
		else: box.present(speech,box.zone))
	d.visibility_changed.connect(func():
		if not d.visible: d.queue_free())
	d.popup_centered()

func preview_route(i: int):
	if window.get_ok_button().disabled or not apply(): return
	window.queue_free()
	ui.event_controls.plan[j]=[i]
	ui.event_controls.start(-1)

func fold(item: Dictionary):
	item.open=not item.open
	rebuild()

func edit_child(item: Dictionary,index: int):
	var d:=ConfirmationDialog.new()
	window.add_child(d)
	d.title="一条子指令 · 反斜线和 (break) 为原版保留分隔符"
	var line:=LineEdit.new()
	line.custom_minimum_size.x=500
	line.text=item.cmds[index] if index>=0 else "pause 500"
	d.add_child(line)
	d.confirmed.connect(func():
		var cmd:=line.text.strip_edges()
		var m:=Flow.ScriptModel.new()
		m.scan(cmd)
		if not cmd or "\\" in cmd or "(break)" in cmd or m.sections.size()!=1:
			error.text="请输入单条指令，不能嵌套保留分隔符。"
			return
		if index<0: item.cmds.append(cmd)
		else: item.cmds[index]=cmd
		item.open=true
		rebuild())
	d.visibility_changed.connect(func():
		if not d.visible: d.queue_free())
	d.popup_centered()

func apply() -> bool:
	error.text=""
	var mode:=kind.selected
	var q:={"title":draft.text,"answers":[],"targets":[],"scripts":[],"key":"null","op":["question","question","quickQuestion","question","choose"][mode]}
	if mode==3: q.key="fork"+str(trigger.selected)
	var lines: Array=[]
	for item in data:
		q.answers.append(item.title)
		q.targets.append(item.dest)
		q.scripts.append(item.cmds)
		lines.append(item.text)
	for text in [draft.text]+q.answers:
		if (text!=draft.text and text.strip_edges()=="") or (mode!=4 and "#" in text) or (mode==2 and ("(break)" in text or "/" in text or '"' in text or "\\" in text)):
			error.text="问题或回答含保留分隔符，或回答为空"
			return false
	if mode==4 and data.any(func(a):return a.dest not in ["_",""] and not ui.model.sections.any(func(sec):return sec.t and ((a.dest=="end" and sec.t[0].v=="end") or (sec.t.size()==2 and sec.t[0].v=="label" and sec.t[1].v==a.dest)))):
		error.text="目标不存在，请先创建标签或选择 _ 顺序继续。"
		return false
	if not data or data.any(func(a):return a.title.strip_edges()==""):
		error.text="请填写至少一个非空回答"
		return false
	var cmd:=Flow.encode(q)
	var reply:=""
	if mode==1 or split>=0 or add_reply:
		if not ui.model.safe_name(speaker.text) or lines.any(func(v):return not v.strip_edges() or ("~" in v and not separate)):
			error.text="请填写角色和每条回复，旧版回复不可包含 ~"
			return false
		reply="splitSpeak "+ui.model.token(speaker.text)+" "
		if separate:
			for line in lines: reply+=JSON.stringify(line)+" "
			reply=reply.strip_edges()
		else: reply+=JSON.stringify("~".join(lines))
		if split>=0 and lines==Flow.replies(ui.model.sections[split].t) and speaker.text==original_actor: reply=original_reply
	if insert:
		ui.model.insert_command(j,cmd+("/"+reply if reply else ""))
		ui.insert_at=j+1+int(reply!="")
	else:
		if add_reply: ui.model.insert_command(j+1,reply)
		if split>=0: ui.model.splice(ui.model.sections[split].a,ui.model.sections[split].b,reply)
		if cmd!=Flow.encode(original): ui.model.splice(ui.model.sections[j].a,ui.model.sections[j].b,cmd)
	ui.refresh()
	if mode==2:
		ui.note("子脚本已更新 · 在顶部「路线…」选择回答预览对应路径")
	return true
