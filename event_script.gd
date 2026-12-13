extends RefCounted
## Absolute token offsets refer to the decoded JSON string, never to serialized JSON.
var source := ""
var sections: Array = []
var actors := {}
var cameras := {}
var commands: Array = []
var issue := ""
var header_only := false
var bare:=false

func fail(message: String):
	header_only=false
	if issue.is_empty():
		issue = message

func scan(text: String):
	source = text
	sections.clear()
	actors.clear()
	cameras.clear()
	commands.clear()
	issue = ""
	header_only=false
	var quoted := false
	var escaped := false
	var start := 0
	var word := -1
	var tokens := []
	for i in range(text.length()+1):
		var c := text.substr(i,1)
		var end := i == text.length()
		var boundary := end or (not quoted and not escaped and (c == "/" or c.strip_edges().is_empty()))
		if boundary and word >= 0:
			var raw := text.substr(word,i-word)
			tokens.append({"v":raw.trim_prefix('"').trim_suffix('"'),"a":word,"b":i})
			word = -1
		if end or (c == "/" and not quoted and not escaped):
			sections.append({"a":start,"b":i,"t":tokens})
			tokens = []
			start = i+1
		elif not boundary and word < 0:
			word = i
		if end:
			break
		if escaped:
			escaped = false
		elif c == "\\":
			escaped = true
		elif c == '"':
			quoted = not quoted
	if bare:
		for i in 3: sections.push_front({"a":0,"b":0,"t":[]})
	if quoted or escaped or sections.size() < 3:
		fail("引号、转义或事件头不完整，仅允许手动修改")
		return
	var head: Array = sections[2].t
	if head.size()%4:
		fail("初始角色声明有未识别字段；事件头已锁定")
		header_only=true
	for i in range(0,head.size()-3,4):
		register(head[i].v,2,i+1,i,"初始声明")
	for j in range(1,sections.size()):
		var t: Array = sections[j].t
		if t.is_empty():
			continue
		var op := str(t[0].v)
		if j == 1 or op == "viewport":
			var k := 0 if j==1 else 1
			if integer(t,k) and integer(t,k+1):
				cameras[j] = {"p":Vector2i(int(t[k].v),int(t[k+1].v)),"k":k}
		if j < 3:
			continue
		if op == "addTemporaryActor":
			if t.size()<7 or t.size()>10 or not integer(t,2) or not integer(t,3):
				fail("临时角色参数无法安全定位")
				continue
			var id: String = t[1].v
			if t.size()==10:
				id=t[9].v
			elif t.size()==9 and t[8].v not in ["Character","Animal","Monster"]:
				id=t[8].v
			register(id,j,4,0,"临时 Actor")
			if actors.has(id):
				actors[id].asset=t[1].v
				actors[id].w=int(t[2].v)
				actors[id].h=int(t[3].v)
		if op in ["addActor","loadActors"]:
			fail(String(TranslationServer.translate("含动态角色来源 %s，保留原文并锁定结构编辑")) % op)
		if op in ["showFrame","animate","faceDirection","move","emote","jump","viewport","speak","end"]:
			commands.append(j)

func integer(t: Array, i: int) -> bool:
	return i<t.size() and str(t[i].v).is_valid_int()

func register(id: String, j: int, k: int, first: int, kind: String):
	var t: Array = sections[j].t
	if actors.has(id) or not integer(t,k) or not integer(t,k+1) or not integer(t,k+2):
		fail(String(TranslationServer.translate("角色重复或坐标无效：")) + id)
		return
	actors[id]={"id":id,"section":j,"k":k,"first":first,"kind":kind,"asset":id,"p":Vector2i(int(t[k].v),int(t[k+1].v)),"dir":int(t[k+2].v)}

func splice(a: int,b: int,value: String):
	scan(source.left(a)+value+source.substr(b))

func editable_section(section: int) -> bool:
	return issue.is_empty() or (header_only and section>=3)

func numbers(section: int, index: int, values: Array):
	if not editable_section(section):
		return
	var t: Array = sections[section].t
	var result := source
	for i in range(values.size()-1,-1,-1):
		var token: Dictionary=t[index+i]
		if int(token.v)!=int(values[i]):
			result=result.left(token.a)+str(values[i])+result.substr(token.b)
	scan(result)

func place(id: String,pos: Vector2i,dir: int):
	if actors.has(id):
		var a: Dictionary=actors[id]
		numbers(a.section,a.k,[pos.x,pos.y,dir])

func safe_name(id: String) -> bool:
	if id.strip_edges()!=id or id.is_empty():
		return false
	for c in ['"',"/","\\","\t","\n","\r","{","}"]:
		if id.contains(c):
			return false
	return true

func token(id: String) -> String:
	return '"'+id+'"' if id.contains(" ") or id.contains("/") else id

func safe_asset(asset: String) -> bool:
	for part in asset.split("/"):
		if not safe_name(part) or part in [".",".."]: return false
	return true

func add(id: String,pos: Vector2i,dir: int,asset := "",w := 16,h := 32,breather := false,category := "Character",after_section:=2) -> String:
	if issue:
		return issue
	for other in actors:
		if str(other).nocasecmp_to(id)==0:
			return "标识符已存在"
	if not safe_name(id) or (asset and not safe_asset(asset)) or dir not in [0,1,2,3] or mini(w,h)<1:
		return "角色名称或参数无效"
	var at: int=sections[2].b
	var coords := "%d %d %d" % [pos.x,pos.y,dir]
	if asset:
		if id.to_lower()=="farmer" or category not in ["Character","Animal","Monster"]:
			return "临时角色类型无效"
		insert_command(after_section+1,"addTemporaryActor %s %d %d %s %s %s %s" % [token(asset),w,h,coords,str(breather),category,token(id)])
	else:
		splice(at,at,(" " if sections[2].t.size() else "")+token(id)+" "+coords)
	return ""

func remove_added(id: String) -> String:
	if issue or not actors.has(id):
		return "当前角色无法删除"
	var a: Dictionary=actors[id]
	for j in range(3,sections.size()):
		if j!=a.section and fragment(j).contains(id):
			return "后续命令仍可能引用此标识符"
	var sec: Dictionary=sections[a.section]
	if a.section==2:
		var start: int=sec.t[a.first].a
		if start>sec.a and source.substr(start-1,1)==" ":
			start-=1
		splice(start,sec.t[a.k+2].b,"")
	else:
		splice(sec.a-1,sec.b,"")
	return ""

func fragment(i: int) -> String:
	var s: Dictionary=sections[i]
	return source.substr(s.a,s.b-s.a)


const ActorState=preload("res://actor_state.gd")

func position_before(id: String,section: int) -> Variant:
	return ActorState.before(self,id,section).get("p")

func insert_move(id: String,target: Vector2i,x_first: bool,section: int) -> String:
	if section<3 or section>sections.size() or not editable_section(section):
		return "当前位置无法插入移动"
	var start=position_before(id,section)
	if start==null: return "无法确定角色在此处的坐标，请选择其他插入位置"
	var delta: Vector2i=target-start
	if delta==Vector2i.ZERO: return "角色已在目标格"
	var steps: Array=[Vector2i(delta.x,0),Vector2i(0,delta.y)]
	if not x_first: steps.reverse()
	var moves:=PackedStringArray()
	for step: Vector2i in steps:
		if step==Vector2i.ZERO: continue
		var facing:=1 if step.x>0 else 3
		if step.y!=0: facing=2 if step.y>0 else 0
		moves.append("move %s %d %d %d"%[token(id),step.x,step.y,facing])
	if section==sections.size():
		splice(source.length(),source.length(),"/"+"/".join(moves))
	else:
		splice(sections[section].a,sections[section].a,"/".join(moves)+"/")
	return ""

func scene_layers(location: String) -> Array:
	var result: Array=[{"location":location,"start":0,"end":sections.size()}]
	for j in range(3,sections.size()):
		var t: Array=sections[j].t
		if t.size()>=2 and t[0].v in ["changeLocation","changeToTemporaryMap"]:
			result.back().end=j
			result.append({"location":str(t[1].v),"start":j,"end":sections.size()})
	return result

func insert_command(at: int,command: String):
	if at==sections.size(): splice(source.length(),source.length(),"/"+command)
	else: splice(sections[at].a,sections[at].a,command+"/")

func json_contents() -> String:
	var literal:=JSON.stringify(source)
	return literal.substr(1,literal.length()-2)

static func from_paste(text: String) -> String:
	# A JSON fragment copied from the generated tab has escaped delimiters.
	# Raw scripts containing normal quoted arguments fail this JSON parse.
	if not text.contains("\\"): return text
	var parser:=JSON.new()
	if parser.parse('"'+text+'"')==OK and parser.data is String: return parser.data
	return text
