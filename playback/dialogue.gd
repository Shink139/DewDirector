extends RefCounted
var speaker:=""
var pages: Array=[]
var page:=0
var ms:=0.0
var auto:=true
var read_ms:=100.0
var instant:=false
var open:=false
var choices: Array=[]
var columns:=24
var lines:=4
var wrap: Callable
const TYPE_MS:=30.0

func clear():
	open=false
	pages.clear()
	choices.clear()
	page=0
	ms=0
	speaker=""

func begin(id: String,line: String,no_type:=false) -> bool:
	clear()
	speaker=id
	instant=no_type
	var branch:=RegEx.new()
	branch.compile("\\$(?:[qrpydctk]|query|action)(?:\\s|#|$)|\\$1\\s+\\S+|\\^")
	var ambiguous:=branch.search(line)!=null
	var tag:=RegEx.new()
	tag.compile("\\$([0-9]+|neutral|[hslau])(?=\\s|$|#|[。！？，])")
	var controls:=RegEx.new()
	controls.compile("\\$[A-Za-z_!]+|\\%[A-Za-z_]+")
	var expression:=0
	var option:=false
	for raw in line.replace("#$b#","#").replace("#$e#","#").replace("$b#","#").split("#",false):
		var part:=raw.strip_edges()
		if part.begins_with("$r "):
			option=true
			continue
		if part.begins_with("$q "):
			pages.clear()
			continue
		if ambiguous and part.begins_with("$"):
			continue
		var found:=tag.search(part)
		if found:
			var code:=found.get_string(1)
			expression=int(code) if code.is_valid_int() else int({"h":1,"s":2,"u":3,"l":4,"a":5}.get(code,0))
		part=controls.sub(tag.sub(part,"",true),"",true).replace("@","Farmer").replace("~","\n").strip_edges()
		if part.is_empty(): continue
		if option:
			option=false
			choices.append(part)
			continue
		var chunks: Array=wrap.call(part,id) if wrap.is_valid() else fallback_wrap(part)
		for text in chunks: pages.append({"text":text,"expression":expression})
	if pages.is_empty(): pages.append({"text":"…","expression":0})
	open=true
	return not ambiguous

func fallback_wrap(text: String) -> Array:
	var result: Array=[]
	for i in range(0,text.length(),columns*lines): result.append(text.substr(i,columns*lines))
	return result

func length_ms() -> float:
	return 0.0 if instant else pages[page].text.length()*TYPE_MS

func remaining() -> float:
	return maxf(0.001,length_ms()+500+pages[page].text.length()*read_ms-ms)

func visible_count() -> int:
	if instant or not choices.is_empty(): return -1
	return mini(pages[page].text.length(),floori(ms/TYPE_MS))

func confirm():
	if not open: return
	if ms<length_ms(): ms=length_ms()
	else:
		page+=1
		ms=0
		if page>=pages.size(): open=false

func advance(dt: float,force_auto:=false):
	if not open: return
	var left:=remaining()
	ms+=dt
	if (auto or force_auto) and dt>=left: confirm()
