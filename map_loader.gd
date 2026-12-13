extends RefCounted
## Finite orthogonal TMX. Rasterize static layers once; pan and zoom reuse textures.
signal layer_baked(layer_name: String,image: Image)
var issues: Array[String] = []
var folders: Array = []
var tile_cache := {}

func xml(path: String) -> Dictionary:
	var parser := XMLParser.new()
	if not FileAccess.file_exists(path) or parser.open(path) != OK:
		issues.append(String(TranslationServer.translate("读取失败：")) + path)
		return {}
	var root := {"children":[]}
	var stack := [root]
	while true:
		var err := parser.read()
		if err == ERR_FILE_EOF:
			break
		if err != OK:
			issues.append(String(TranslationServer.translate("XML 无效：")) + path)
			return {}
		match parser.get_node_type():
			XMLParser.NODE_ELEMENT:
				var n := {"tag":parser.get_node_name(), "children":[], "text":""}
				for i in parser.get_attribute_count():
					n[parser.get_attribute_name(i)] = parser.get_attribute_value(i)
				stack.back().children.append(n)
				if not parser.is_empty():
					stack.append(n)
			XMLParser.NODE_ELEMENT_END:
				if stack.size() > 1:
					stack.pop_back()
			XMLParser.NODE_TEXT, XMLParser.NODE_CDATA:
				if stack.size() > 1:
					stack.back().text += parser.get_node_data()
	if root.children.is_empty():
		return {}
	return root.children[0]

func resolve(folder: String, source: String, png := false) -> String:
	for dir in [folder] + folders:
		for rel in [source, source.get_file()] if dir != folder else [source]:
			var path := str(dir).path_join(rel).simplify_path()
			for f in [path, path + ".png"] if png else [path]:
				if FileAccess.file_exists(f) or (f.begins_with("res://") and f.ends_with(".png") and ResourceLoader.exists(f)):
					return f
	return ""

func child(n: Dictionary, tag: String) -> Dictionary:
	for c in n.children:
		if c.tag == tag:
			return c
	return {}

func decode(data: Dictionary, count: int) -> PackedInt64Array:
	var ids := PackedInt64Array()
	match data.get("encoding",""):
		"":
			for t in data.children:
				if t.tag == "tile":
					ids.append(int(t.get("gid",0)))
		"csv":
			for s in str(data.text).strip_edges().split(",",false):
				if not s.strip_edges().is_valid_int():
					return PackedInt64Array()
				ids.append(int(s))
		"base64":
			var bytes := Marshalls.base64_to_raw(str(data.text).strip_edges().replace("\n","").replace("\r","").replace(" ","").replace("\t",""))
			var compression = data.get("compression","")
			if compression != "":
				var modes := {"zlib":FileAccess.COMPRESSION_DEFLATE,"gzip":FileAccess.COMPRESSION_GZIP,"zstd":FileAccess.COMPRESSION_ZSTD}
				if not modes.has(compression):
					return ids
				bytes = bytes.decompress(count * 4, modes[compression])
			if bytes.size() == count * 4:
				for i in count:
					ids.append(bytes.decode_u32(i*4))
	return ids

func tile(raw: int, sets: Array) -> Image:
	if tile_cache.has(raw):
		return tile_cache[raw]
	var gid := raw & 0x0fffffff
	for s in sets:
		if gid < s.first:
			continue
		var src: Image = s.image
		if src == null:
			break
		var index: int = gid - s.first
		var pos: Vector2i = Vector2i(index % s.cols, index / int(s.cols)) * (s.size + Vector2i.ONE * int(s.space)) + Vector2i.ONE * int(s.margin)
		if not Rect2i(Vector2i.ZERO,src.get_size()).encloses(Rect2i(pos,s.size)):
			break
		var out := src.get_region(Rect2i(pos,s.size))
		if raw & 0x20000000:
			out.rotate_90(CLOCKWISE)
			out.flip_x()
		if raw & 0x80000000:
			out.flip_x()
		if raw & 0x40000000:
			out.flip_y()
		tile_cache[raw] = out
		return out
	tile_cache[raw] = null
	return null

func read(path: String) -> Dictionary:
	issues.clear()
	tile_cache.clear()
	var r := xml(path)
	if r.get("tag","") != "map" or r.get("orientation","") != "orthogonal" or r.get("infinite","0") != "0":
		issues.append(String(TranslationServer.translate("仅支持有限正交 TMX：")) + path)
		return {}
	var size := Vector2i(int(r.width),int(r.height))
	var cell := Vector2i(int(r.tilewidth),int(r.tileheight))
	if cell != Vector2i(16,16) or size.x < 1 or size.y < 1 or size.x*size.y > 100000:
		issues.append("地图须为 16×16 瓦片，最多十万格")
		return {}
	var sets := []
	var layers := []
	for c in r.children:
		if c.tag != "tileset":
			continue
		var dir := path.get_base_dir()
		var ts: Dictionary = c
		if c.has("source"):
			var file := resolve(dir,c.source)
			if file.is_empty():
				issues.append(String(TranslationServer.translate("缺少 TSX：")) + str(c.source))
			ts = xml(file) if file else {}
			dir = file.get_base_dir()
		var source := str(child(ts if ts.has("children") else {"children":[]}, "image").get("source",""))
		var image_path := resolve(dir,source,true) if source else ""
		var img: Image
		if image_path:
			if image_path.begins_with("res://"):
				if FileAccess.file_exists(image_path):
					img=Image.new()
					if img.load_png_from_buffer(FileAccess.get_file_as_bytes(image_path))!=OK: img=null
				else:
					var imported:=ResourceLoader.load(image_path) as Texture2D
					if imported: img=imported.get_image()
			else: img = Image.load_from_file(image_path)
		if img == null or img.is_empty():
			img = null
			issues.append(String(TranslationServer.translate("缺少图集：")) + source + "（" + dir + "）")
		else:
			img.convert(Image.FORMAT_RGBA8)
		var ts_size := Vector2i(int(ts.get("tilewidth",16)),int(ts.get("tileheight",16)))
		var margin := int(ts.get("margin",0))
		var space := int(ts.get("spacing",0))
		var cols := int(ts.get("columns",0))
		if cols <= 0 and img != null:
			cols = (img.get_width()-2*margin+space)/maxi(1,ts_size.x+space)
		sets.push_front({"first":int(c.firstgid),"cols":maxi(1,cols),"image":img,"size":ts_size,"margin":margin,"space":space})
	sets.sort_custom(func(a,b): return a.first > b.first)
	for c in r.children:
		if c.tag != "layer":
			if c.tag in ["group","imagelayer"]:
				issues.append(String(TranslationServer.translate("未预览图层：")) + str(c.get("name",c.tag)))
			continue
		var w := int(c.width)
		var h := int(c.height)
		if w <= 0 or h <= 0 or w*h > 100000:
			issues.append("图层尺寸异常")
			continue
		var ids := decode(child(c,"data"),w*h)
		if ids.size() != w*h:
			issues.append(String(TranslationServer.translate("图层数据无效：")) + str(c.name))
			continue
		var surface := Image.create_empty(w*16,h*16,false,Image.FORMAT_RGBA8)
		for i in ids.size():
			if ids[i] == 0:
				continue
			var part := tile(ids[i],sets)
			if part != null:
				surface.blit_rect(part,Rect2i(Vector2i.ZERO,part.get_size()),Vector2i(i%w*16,(i/w+1)*16-part.get_height()))
		layer_baked.emit(c.name,surface)
		layers.append({"name":c.name,"texture":ImageTexture.create_from_image(surface),"visible":c.get("visible","1")!="0" and c.name!="Paths","offset":Vector2(float(c.get("offsetx",0)),float(c.get("offsety",0))),"opacity":float(c.get("opacity",1))})
	return {"size":size,"layers":layers}


