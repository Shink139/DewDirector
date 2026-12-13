extends RefCounted
## File-only worker. No scene tree or RenderingServer access during discovery.
const PARTS={"skinColors.png":Vector2i(3,1),"shoeColors.png":Vector2i(4,1),"pants.png":Vector2i(96,672),"hairstyles.png":Vector2i(16,96),"shirts.png":Vector2i(8,32)}
var mutex:=Mutex.new()
var progress:=0
var root:=""
var farmer:=""
var maps:={}
var catalog:={}
var rows:=[]
var valid:=false
var images:={}
var portrait_count:=0
var sprite_count:=0

func mark(n: int):
	mutex.lock()
	progress=n
	mutex.unlock()

func percent() -> int:
	mutex.lock()
	var n:=progress
	mutex.unlock()
	return n

static func locate(folder: String) -> String:
	if folder.is_empty() or not DirAccess.dir_exists_absolute(folder): return ""
	var best:=""
	var score:=0
	for sub in ["","Content (unpacked)","Content","unpacked","Unpacked/Content","Content/Unpacked","Content (unpacked)/Content"]:
		var path:=folder.path_join(sub).simplify_path().trim_suffix("/")
		var found:=0
		for part in ["Characters","Maps","Portraits","TileSheets","LooseSprites","Farmer"]:
			if DirAccess.dir_exists_absolute(path.path_join(part)): found+=1
		if found>score:
			best=path
			score=found
	return best

func placeholder(path: String) -> bool:
	var file:=FileAccess.open(path,FileAccess.READ)
	if not file or file.get_length()<24 or file.get_length()>256: return false
	file.seek(16)
	return file.get_buffer(8)==PackedByteArray([0,0,0,1,0,0,0,1])

func image_ok(path: String,dims: Vector2i) -> bool:
	var file:=FileAccess.open(path,FileAccess.READ)
	if not file or file.get_buffer(8)!=PackedByteArray([137,80,78,71,13,10,26,10]): return false
	file.close()
	var image:=Image.new()
	return image.load(path)==OK and image.get_width()>=dims.x and image.get_height()>=dims.y

func record(name: String,total: int,count: int,missing: Array,bad: Array,required:=false):
	var state:="已找到" if count==total else ("部分缺失" if count>0 else "未找到")
	if bad: state="格式错误"
	rows.append({"name":name,"count":count,"state":state,"details":bad+missing,"required":required})
	if required and count==0: valid=false

func scan(folder: String,override_dir: String=""):
	root=locate(folder)
	valid=not root.is_empty()
	if not valid:
		rows.append({"name":"资源目录","state":"目录结构错误","count":0,"required":true,"details":["Characters/Farmer/farmer_base.png","TileSheets/emotes.png","LooseSprites/Cursors.png","Maps/*.tmx"]})
		mark(100)
		return
	farmer=root.path_join("Characters/Farmer")
	if override_dir: farmer=override_dir
	elif not FileAccess.file_exists(farmer.path_join("farmer_base.png")) and FileAccess.file_exists(root.path_join("Farmer/farmer_base.png")):
		farmer=root.path_join("Farmer")
	var body:=farmer.path_join("farmer_base.png")
	var ok:=image_ok(body,Vector2i(192,96))
	record("Farmer",1,int(ok),[] if ok or FileAccess.file_exists(body) else [body],[body] if not ok and FileAccess.file_exists(body) else [],true)
	var missing:=[]
	var bad:=[]
	for part in PARTS:
		var path:=farmer.path_join(part)
		if not FileAccess.file_exists(path): missing.append(path)
		elif not image_ok(path,PARTS[part]): bad.append(path)
	record("服装与配色",PARTS.size(),PARTS.size()-missing.size()-bad.size(),missing,bad)
	mark(15)
	for item in [["Emote","TileSheets/emotes.png",Vector2i(64,256)],["对话框 UI","LooseSprites/Cursors.png",Vector2i(698,508)]]:
		var path:=root.path_join(item[1])
		var found:=image_ok(path,item[2])
		if found: images[item[0]]=path
		record(item[0],1,int(found),[item[1]] if not FileAccess.file_exists(path) else [],[item[1]] if not found and FileAccess.file_exists(path) else [])
	mark(25)
	var manifest: Dictionary=JSON.parse_string(FileAccess.get_file_as_string("res://default_npcs.json"))
	for field in ["path","portrait"]:
		missing=[]
		bad=[]
		var count:=0
		for id in manifest:
			var info: Dictionary=manifest[id]
			if not info.has(field): continue
			var relative: String=info[field]
			var path:=root.path_join(relative)
			if not FileAccess.file_exists(path): missing.append(relative)
			elif field=="path" and placeholder(path): missing.append(relative+" (1×1)")
			elif not image_ok(path,Vector2i(64,64) if field=="portrait" else Vector2i(info.w,info.h)): bad.append(relative)
			else:
				count+=1
				if not catalog.has(id):
					catalog[id]=info.duplicate()
					catalog[id].erase("path")
					catalog[id].erase("portrait")
				catalog[id][field]=relative
		record("NPC 行走图" if field=="path" else "NPC 肖像",count+missing.size()+bad.size(),count,missing,bad)
		if field=="path": sprite_count=count
		else: portrait_count=count
		mark(50 if field=="path" else 75)
	var dir:=root.path_join("Maps")
	bad=[]
	if DirAccess.dir_exists_absolute(dir):
		for name in DirAccess.get_files_at(dir):
			if name.get_extension().to_lower()!="tmx": continue
			var xml:=XMLParser.new()
			var path:=dir.path_join(name)
			var good:=false
			if xml.open(path)==OK:
				while xml.read()==OK:
					if xml.get_node_type()==XMLParser.NODE_ELEMENT:
						good=xml.get_node_name()=="map"
						break
			if good: maps[name.get_basename()]=path
			else: bad.append("Maps/"+name)
	record("地图",maxi(1,maps.size()+bad.size()),maps.size(),["Maps/*.tmx"] if maps.is_empty() else [],bad)
	mark(100)
