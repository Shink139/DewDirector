extends RefCounted
## Runtime addresses are stable within this compilation. Original root indices stay intact.
const ScriptModel=preload("res://event_script.gd")
const QUESTIONS=["question","quickQuestion","choose"]
const OPS=["question","quickQuestion","choose","label","goto","fork","switchEvent","resetVariable","splitSpeak"]
const NEW=["choose","label","goto"]
var links: Dictionary={}
var records: Dictionary={}
var questions: Dictionary={}
var labels: Dictionary={}
var starts: Dictionary={}
var groups: Dictionary={}
var problems: Dictionary={}
var invalid:=""
var root_count:=0
var raw: Array=[]
var modern:=false

static func full(m) -> bool:
	if m.sections.size()<3: return false
	var t: Array=m.sections[1].t
	return (t.size()==1 and t[0].v=="follow") or (m.integer(t,0) and m.integer(t,1))

static func value(tok: Dictionary) -> String:
	var parser:=JSON.new()
	if parser.parse('"'+str(tok.v)+'"')==OK: return parser.data
	return tok.v

static func question(line: String,t: Array) -> Dictionary:
	var q:={"op":t[0].v,"key":"null","title":"","answers":[],"targets":[],"scripts":[],"error":""}
	if q.op=="choose":
		if t.size()<4 or t.size()%2!=0:
			q.error="choose 需要问题和成对的回答、标签"
			return q
		q.title=value(t[1])
		for i in range(2,t.size(),2):
			q.answers.append(value(t[i]))
			q.targets.append(t[i+1].v)
	else:
		var combined: String
		if q.op=="quickQuestion":
			var parts:=line.strip_edges().substr(13).strip_edges().split("(break)")
			combined=parts[0]
			for i in range(1,parts.size()):
				q.scripts.append(Array(parts[i].split("\\",false)))
		elif t.size()==3:
			q.key=t[1].v
			combined=value(t[2])
		else:
			q.error="question 需要键和一个问题字符串"
			return q
		var fields:=combined.split("#")
		q.title=fields[0].strip_edges()
		for k in range(1,fields.size()): q.answers.append(fields[k].strip_edges())
		if q.op=="quickQuestion" and q.scripts.size()!=q.answers.size(): q.error="选项与 (break) 脚本数不匹配"
		if q.key.begins_with("fork"):
			var n: String=q.key.substr(4)
			if not n.is_valid_int() or int(n)<0 or int(n)>=q.answers.size(): q.error="fork 索引超出回答范围"
	if q.answers.is_empty() or "" in q.answers: q.error="回答不能为空"
	return q

static func encode(q: Dictionary) -> String:
	if q.op=="choose":
		var result:="choose "+JSON.stringify(q.title)
		for i in q.answers.size():
			var name: String=q.targets[i]
			result+=" "+JSON.stringify(q.answers[i])+" "+(JSON.stringify(name) if name.is_empty() or " " in name or "/" in name else name)
		return result
	var parts: String=q.title+"#"+"#".join(q.answers)
	if q.op=="question": return "question "+q.key+" "+JSON.stringify(parts)
	for branch in q.scripts: parts+="(break)"+"\\".join(branch)
	return "quickQuestion "+parts

static func replies(t: Array) -> Array:
	if t.size()==3: return Array(value(t[2]).split("~"))
	var out: Array=[]
	for tok in t.slice(2): out.append(value(tok))
	return out

static func target(t: Array) -> String:
	if t.size()<2: return ""
	return t[2].v if t[0].v=="fork" and t.size()>2 else t[1].v

static func catalog(rows: Array,location: String) -> Dictionary:
	var out:={}
	for row in rows:
		if row.location==location: out[row.key]=row.value if not out.has(row.key) else null
	return out

func compile(m,key: String,available: Dictionary):
	root_count=m.sections.size()
	for i in root_count: raw.append(m.fragment(i))
	index_script(m,key,3)
	# Only follow reachable references; cycles reuse their script addresses.
	var queue:=records.keys()
	var cursor:=0
	while cursor<queue.size():
		var j: int=queue[cursor]
		cursor+=1
		var rec: Dictionary=records[j]
		if rec.op not in ["fork","switchEvent"]: continue
		var name: String=rec.target
		if starts.has(name): continue
		if not available.has(name) or available[name]==null:
			problems[j]=String(TranslationServer.translate("目标脚本缺失或重名 "))+name
			continue
		var sub:=ScriptModel.new()
		sub.scan(available[name])
		if full(sub):
			problems[j]=String(TranslationServer.translate("目标含初始化头，原版替换脚本不会重新初始化："))+name
			continue
		var first:=raw.size()
		for i in sub.sections.size(): raw.append(sub.fragment(i))
		index_script(sub,name,0,first)
		for k in range(first,raw.size()): queue.append(k)
	if raw.size()>root_count:
		m.scan("/".join(raw))
		if m.sections.size()!=raw.size():
			invalid="嵌套脚本的引号或分隔符不完整"
			return
	for j in records:
		var rec: Dictionary=records[j]
		var t: Array=m.sections[j].t
		var names: Array=[]
		if rec.op=="choose": names=questions[j].targets
		if rec.op=="goto":
			if t.size()<2: problems[j]="goto 缺少目标"
			for i in range(1,t.size(),2): names.append(t[i].v)
		for name in names:
			if rec.op=="choose" and name in ["","_"]: continue
			if not labels[rec.key].has(name): problems[j]=String(TranslationServer.translate("找不到目标标签 "))+name

func index_script(m,key: String,skip: int,first:=3):
	starts[key]=first
	labels[key]={}
	groups[key]=[]
	var last: int=first+m.sections.size()-skip
	var count:=-1
	for i in range(skip,m.sections.size()):
		var j:=first+i-skip
		var t: Array=m.sections[i].t
		var op: String=t[0].v if t else ""
		links[j]=j+1 if j+1<last else -1
		records[j]={"key":key,"index":i,"op":op,"target":target(t),"parent":-1,"answer":-1}
		groups[key].append(j)
		if op in NEW or (op=="splitSpeak" and t.size()>3): modern=true
		if op=="splitSpeak" and t.size()<3: problems[j]="splitSpeak 参数不完整"
		if op=="end": labels[key].end=j
		if op=="label":
			if t.size()!=2 or t[1].v in ["end",""] or labels[key].has(t[1].v): problems[j]="重复、保留或缺失的标签"
			else: labels[key][t[1].v]=j
		if op=="splitSpeak" and count<0 and skip==3 and first==3 and full(m): problems[j]="当前脚本尚无前置回答，请检查是否由上游脚本传入"
		if op=="splitSpeak" and count>=0 and replies(t).size()!=count: problems[j]="回复与回答数量不匹配"
		if op not in QUESTIONS: continue
		var q:=question(m.fragment(i),t)
		questions[j]=q
		count=q.answers.size()
		if q.error:
			problems[j]=q.error
			continue
		q.entries=[]
		for a in q.scripts.size():
			var branch: Array=q.scripts[a]
			q.entries.append(raw.size() if branch else links[j])
			for k in branch.size():
				var addr:=raw.size()
				var cmd: String=branch[k].strip_edges()
				raw.append(cmd)
				var part:=ScriptModel.new()
				part.scan(cmd)
				var args: Array=part.sections[0].t
				var sub_op: String=args[0].v if args else ""
				records[addr]={"key":key,"index":k,"op":sub_op,"target":target(args),"parent":j,"answer":a}
				if sub_op in NEW: modern=true
				if sub_op in QUESTIONS:
					questions[addr]=question(cmd,args)
					if questions[addr].error: problems[addr]=questions[addr].error
				if sub_op=="label" and args.size()==2:
					if args[1].v in ["","end"] or labels[key].has(args[1].v): problems[addr]="重复或无效标签"
					else: labels[key][args[1].v]=addr
				links[addr]=addr+1 if k+1<branch.size() else links[j]
				groups[key].append(addr)

func caption(j: int) -> String:
	var rec: Dictionary=records[j]
	var prefix: String="1.6.16+ · " if rec.op in NEW else ""
	if not questions.has(j): return prefix+str(raw[j]).strip_edges().left(50)
	var q: Dictionary=questions[j]
	var items: Array=[]
	for a in q.answers.size():
		var suffix: String=" → "+q.targets[a] if a<q.targets.size() else ""
		if a<q.scripts.size(): suffix=String(TranslationServer.translate(" · %d 条"))%q.scripts[a].size()
		items.append(q.answers[a]+suffix)
	return prefix+q.op+"  "+q.title+"  ["+" | ".join(items)+"]"
