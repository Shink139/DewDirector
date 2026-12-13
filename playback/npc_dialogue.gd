extends RefCounted
## Parse one interaction at a time. The rest is evaluated after the chosen reply.
var lookup: Callable
var seen: Dictionary={}
var friendship: Dictionary={}
var pending: Array=[]
var question: Dictionary={}
var speaker:=""
var count:=0
var warnings: Array=[]
var interactive:=false
var serial:=0

func clear():
	seen.clear()
	friendship.clear()
	begin("","")

func begin(id: String,line: String):
	pending.clear()
	question={}
	warnings.clear()
	count=0
	serial=0
	interactive=false
	speaker=id
	if line: pending.append(line)

func resolve(key: String) -> String:
	if key=="null" or not key: return ""
	var text: String=lookup.call(speaker,key) if lookup.is_valid() else ""
	if not text or text.begins_with("{{i18n:"):
		warnings.append(String(TranslationServer.translate("缺少 NPC 回复 %s · %s，跳过该回复"))%[speaker,key])
		return ""
	return text

func selected(ids: PackedStringArray,conditions: Dictionary) -> bool:
	for id in ids:
		if seen.has(id) or conditions.get(id,false): return true
	return false

func clean(text: String) -> String:
	var tag:=RegEx.new()
	tag.compile("\\$(?:neutral|[hslau]|[0-9]+)(?=\\s|$)")
	return tag.sub(text,"",true).replace("@","Farmer").strip_edges()

func choose(i: int):
	var option: Dictionary=question.options[i]
	question={}
	var line: String=option.get("reply","")
	if option.has("key"):
		seen[option.id]=true
		friendship[speaker]=friendship.get(speaker,0)+option.points
		line=resolve(option.key)
	if line: pending.push_front(line)

func next(conditions: Dictionary) -> Dictionary:
	while pending:
		count+=1
		if count>128: return {"error":"NPC 回复循环或嵌套过深"}
		var raw=pending.pop_front()
		if raw is Dictionary:
			question=raw
			return raw
		var parts: PackedStringArray=raw.split("#")
		var prefix:=PackedStringArray()
		for i in parts.size():
			var part:=parts[i].strip_edges()
			var args:=part.split(" ",false)
			if args.is_empty() or args[0] not in ["$q","$r","$p","$y"]:
				prefix.append(part)
				continue
			interactive=true
			if args[0]=="$p":
				if args.size()<2 or i+1>=parts.size() or not "|" in parts[i+1]:
					return {"error":"$p 缺少回答 ID 或两段台词"}
				var alternatives:=parts[i+1].split("|")
				var hit:=selected(args.slice(1),conditions)
				if not hit and i+2<parts.size(): pending.push_front("#".join(parts.slice(i+2)))
				pending.push_front(alternatives[0] if hit else alternatives[-1])
				break
			var q:={"title":"","answers":[],"options":[]}
			var pos:=i
			if args[0]=="$y":
				var first:=part.find("'")
				var last:=part.rfind("'")
				if first<0 or last<=first: return {"error":"$y 缺少单引号"}
				var fields:=part.substr(first+1,last-first-1).split("_")
				if fields.size()<3 or fields.size()%2!=1: return {"error":"$y 回答和回复数量不匹配"}
				q.title=clean(fields[0])
				for k in range(1,fields.size(),2):
					q.answers.append(clean(fields[k]))
					q.options.append({"reply":fields[k+1].replace("*","#$b#")})
				pos+=1
			else:
				if args[0]=="$q":
					if args.size()<3 or i+1>=parts.size(): return {"error":"$q 参数不完整"}
					var ids:=args[1].split("/")
					if ids[0]!="-1" and args[2]!="null" and selected(ids,conditions):
						pending.push_front(resolve(args[2]))
						break
					q.title=clean(parts[i+1])
					pos+=2
				elif prefix:
					q.title=clean(prefix[-1])
					prefix.remove_at(prefix.size()-1)
				while pos<parts.size() and parts[pos].strip_edges().begins_with("$r "):
					var r:=parts[pos].strip_edges().split(" ",false)
					if r.size()<4 or not r[2].is_valid_int() or pos+1>=parts.size():
						return {"error":"$r 缺少 ID、好感变化、回复键或选项文本"}
					q.answers.append(clean(parts[pos+1]))
					q.options.append({"id":r[1],"points":int(r[2]),"key":r[3]})
					pos+=2
			if q.answers.is_empty(): return {"error":"问题没有可用回答"}
			if pos<parts.size(): pending.push_front("#".join(parts.slice(pos)))
			pending.push_front(q)
			break
		var line:="#".join(prefix).strip_edges().trim_suffix("#$b").trim_prefix("$b#")
		if line not in ["","$b","$e"]:
			serial+=1
			return {"line":line}
	return {}
