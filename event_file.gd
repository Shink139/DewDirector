extends RefCounted
## Walk already-validated JSON to locate string values by structural path.
## Apply edits from right to left so unrelated bytes and duplicate text survive.
var original := ""
var rows: Array = []
var cursor := 0
var err := ""
var seen := {}
var json_value
var fallback_location := ""

func whitespace():
	while cursor<original.length() and original.substr(cursor,1) in [" ","\t","\n","\r"]:
		cursor+=1

func string_end():
	cursor+=1
	while cursor<original.length():
		var c:=original.substr(cursor,1)
		cursor+=1
		if c=='"':
			break
		if c=="\\":
			cursor+=1

func walk(path: Array):
	whitespace()
	var c:=original.substr(cursor,1)
	if c in ["{","["]:
		cursor+=1
		whitespace()
		var index:=0
		var keys: Dictionary={}
		while original.substr(cursor,1) not in ["}","]",""] and not err:
			var key: Variant=index
			if c=="{":
				if original.substr(cursor,1)!='"':
					err="仅支持标准 JSON 对象"
					return
				var at:=cursor
				string_end()
				key=JSON.parse_string(original.substr(at,cursor-at))
				if keys.has(key):
					err=String(TranslationServer.translate("JSON 出现重复键，已停止导入："))+str(key)
					return
				keys[key]=true
				whitespace()
				cursor+=1
			walk(path+[key])
			whitespace()
			if original.substr(cursor,1)==",":
				cursor+=1
				whitespace()
			index+=1
		cursor+=1
	elif c=='"':
		var at:=cursor
		string_end()
		var target:=fallback_location
		if path.size()==4 and path[0]=="Changes" and path[2]=="Entries":
			var change=json_value.Changes[path[1]]
			if str(change.get("Action","")).to_lower()!="editdata" or not str(change.get("Target","")).to_lower().begins_with("data/events/"):
				return
			target=str(change.Target).substr(12)
		elif path.size()!=1 or json_value.has("Changes"):
			return
		var value: String=JSON.parse_string(original.substr(at,cursor-at))
		rows.append({"key":path.back(),"location":target,"a":at,"b":cursor,"initial":value,"value":value,"added":[]})
	else:
		while cursor<original.length() and original.substr(cursor,1) not in [",","]","}"," ","\t","\r","\n"]:
			cursor+=1

func read(text: String, location: String) -> bool:
	original=text
	cursor=0
	rows.clear()
	err=""
	fallback_location=location
	var parsed:=JSON.new()
	if parsed.parse(text)!=OK or not parsed.data is Dictionary:
		err=String(TranslationServer.translate("JSON 对象无效（第 %s 行）%s"))%[parsed.get_error_line(),parsed.get_error_message()]
		return false
	json_value=parsed.data
	walk([])
	if rows.is_empty() and not err:
		err="未发现事件字符串或 Data/Events 的 EditData Entries"
	return err==""

func export_text() -> String:
	var result:=original
	for i in range(rows.size()-1,-1,-1):
		var row: Dictionary=rows[i]
		if row.value!=row.initial:
			result=result.left(row.a)+JSON.stringify(row.value)+result.substr(row.b)
	return result


# Insert beside the selected value to keep its Content Patcher block and
# conditions. Reindex original offsets without baking unrelated draft edits.
func append_after(index: int,key: String,script: String) -> String:
	var anchor: Dictionary=rows[index]
	for row in rows:
		if row.location==anchor.location and row.key==key:
			return "当前地点已存在这个事件键"
	var at:int=anchor.b
	var patch: String=",\n"+JSON.stringify(key)+": "+JSON.stringify(script)
	var next=get_script().new()
	if not next.read(original.left(at)+patch+original.substr(at),fallback_location):
		return next.err
	if next.rows.size()!=rows.size()+1: return "无法在当前事件文件中新增条目"
	for i in rows.size():
		var dest: Dictionary=next.rows[i if i<=index else i+1]
		for field in ["location","value","added"]: dest[field]=rows[i][field]
	next.rows[index+1].location=anchor.location
	rows=next.rows
	original=next.original
	json_value=next.json_value
	return ""
