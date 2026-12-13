extends SceneTree
const Model=preload("res://event_script.gd")
const EventFile=preload("res://event_file.gd")
const Loader=preload("res://map_loader.gd")
var failures:=0
var checks:=0
var config: Dictionary
var raster: Dictionary
var row_count:=0
var locked:=0
var fingerprints: Dictionary

func check(condition: bool,title: String):
	checks+=1
	if not condition:
		failures+=1
		printerr("FAILED ",title)

func _initialize():
	run.call_deferred()

func run():
	config=JSON.parse_string(FileAccess.get_file_as_string(OS.get_environment("STUDIO_TEST_CONFIG")))
	test_maps()
	test_events()
	await test_ui()
	for path in fingerprints:
		check(FileAccess.get_sha256(path)==fingerprints[path],"源文件摘要 "+path)
	print("RESULT checks=",checks," failures=",failures," real events=",row_count," conservatively locked=",locked)
	quit(1 if failures else 0)

func test_maps():
	var loader:=Loader.new()
	loader.folders=config.folders
	loader.layer_baked.connect(func(key,img):raster[key]=img)
	for id in ["Town","RyojiHouse","Demo"]:
		var path: String=config.maps[id]
		fingerprints[path]=FileAccess.get_sha256(path)
		var m:=loader.read(path)
		check(not m.is_empty() and loader.issues.is_empty(),id+" load")
		if m.is_empty(): continue
		match id:
			"Town":
				check(m.size==Vector2i(130,110) and m.layers.size()==8,"Town dimensions/order")
				pixels("Back",Vector2i.ZERO,config.folders[0]+"/spring_outdoorsTileSheet.png",Vector2i(19,43))
				pixels("Buildings",Vector2i.ZERO,config.folders[0]+"/spring_town.png",Vector2i(19,25))
			"RyojiHouse":
				check(m.size==Vector2i(50,20) and m.layers.size()==7,"RyojiHouse dimensions")
				pixels("Back",Vector2i(26,0),path.get_base_dir()+"/tilesheets/townInterior.png",Vector2i(17,9))
			"Demo":
				pixels("Back",Vector2i(1,0),"res://sample/ground.png",Vector2i(1,0))
		raster.clear()
	check(loader.read("res://sample/missing.tmx").is_empty() and not loader.issues.is_empty(),"missing TMX")
	var bad_path:=OS.get_user_data_dir().path_join("missing-sheet-fixture.tmx")
	var file:=FileAccess.open(bad_path,FileAccess.WRITE)
	file.store_string('<map width="1" height="1" tilewidth="16" tileheight="16" orientation="orthogonal"><tileset firstgid="1"><image source="not-a-test-image.png"/></tileset><layer name="Back" width="1" height="1"><data encoding="csv">1</data></layer></map>')
	file.close()
	check(loader.read(bad_path).layers.size()==1 and not loader.issues.is_empty(),"missing atlas retained layer")
	var img:=Image.create_empty(3,3,false,Image.FORMAT_RGBA8)
	img.set_pixel(0,1,Color.RED)
	var sets:=[{"first":1,"image":img,"size":Vector2i(3,3),"cols":1,"margin":0,"space":0}]
	loader.tile_cache.clear()
	for flags in 8:
		var p:=Vector2i(0,1)
		if flags&1: p=Vector2i(p.y,p.x)
		if flags&2: p.x=2-p.x
		if flags&4: p.y=2-p.y
		var gid:=1
		if flags&1: gid|=0x20000000
		if flags&2: gid|=0x80000000
		if flags&4: gid|=0x40000000
		check(loader.tile(gid,sets).get_pixelv(p)==Color.RED,"GID flip "+str(flags))

func pixels(layer: String,p: Vector2i,path: String,atlas: Vector2i):
	var img:=Image.load_from_file(path)
	img.convert(Image.FORMAT_RGBA8)
	var size:=Vector2i(16,16)
	check(raster[layer].get_region(Rect2i(p*16,size)).get_data()==img.get_region(Rect2i(atlas*16,size)).get_data(),layer+" tile "+str(p))

func test_events():
	var folder:=str(config.events).get_base_dir()
	for file in ["Data_Events_Town.json","Data_Events_Mountain.json","Data_Events_Mine.json","Ryoji_Events.json"]:
		var path:=folder.path_join(file)
		fingerprints[path]=FileAccess.get_sha256(path)
		var raw:=FileAccess.get_file_as_string(path)
		var doc:=EventFile.new()
		check(doc.read(raw,"test"),file+" import")
		check(doc.export_text()==raw,file+" original JSON")
		check(doc.export_text().sha256_text()==fingerprints[path],file+" original bytes")
		for r in doc.rows:
			row_count+=1
			var m:=Model.new()
			m.scan(r.value)
			check(m.source==r.value,"untouched "+str(r.key))
			if m.issue: locked+=1
			if m.actors.has("farmer") and not m.issue:
				var a: Dictionary=m.actors.farmer
				var t: Array=m.sections[a.section].t
				var n: Dictionary=t[a.k]
				var expected:=m.source.left(n.a)+str(a.p.x+1)+m.source.substr(n.b)
				m.place("farmer",a.p+Vector2i.RIGHT,a.dir)
				check(m.source==expected,"local patch "+str(r.key))
			for id in ["Thanatos","Nyx"]:
				if m.actors.has(id):
					var a: Dictionary=m.actors[id]
					check(a.kind=="临时 Actor" and a.w in [64,128],id+" dimensions")
					m.place(id,Vector2i(12,22),2)
					check(m.actors[id].p==Vector2i(12,22),id+" reparsed")
		var target: Dictionary=doc.rows[0]
		target.value=target.initial+"/-- test"
		var expect:=raw.left(target.a)+JSON.stringify(target.value)+raw.substr(target.b)
		check(doc.export_text()==expect,file+" single JSON literal")
	var m:=Model.new()
	var suffix: String='/speak Ryoji "A/B \\"quoted\\" {{i18n:X}}"/Mod.unknown  123/end'
	var start:="none/4 5/farmer  1 2 2 Ryoji  4  5 1"
	m.scan(start+suffix)
	m.place("Ryoji",Vector2i(9,7),3)
	check(m.source==start.replace("4  5 1","9  7 3")+suffix,"escaped quotes / unknown bytes")
	check(m.add("Extra",Vector2i(4,5),1)=="","header add")
	check(m.add("Extra",Vector2i.ZERO,1)!="","name conflict")
	check(m.add("Ghost B",Vector2i(2,7),2,"White Chicken",16,32,false,"Animal")=="","temporary add")
	check(m.actors.has("Ghost B") and m.actors["Ghost B"].asset=="White Chicken","quoted temp resource")
	check(m.remove_added("Ghost B")=="" and m.remove_added("Extra")=="","remove added")
	m.scan(start+'/speak Ryoji "unfinished')
	var old:=m.source
	m.place("Ryoji",Vector2i.ZERO,0)
	check(m.issue!="" and old==m.source,"unsafe edit locked")

func mouse(view,e: InputEventMouseButton,p: Vector2,pressed: bool,button: MouseButton):
	e.position=p
	e.button_index=button
	e.pressed=pressed
	view._gui_input(e)

func test_ui():
	var ui=preload("res://main.tscn").instantiate()
	root.add_child(ui)
	while not ui.ready_ui: await process_frame
	await process_frame
	ui.open_events(config.events)
	var v=ui.view
	v.zoom=3
	v.origin=Vector2(10,20)
	check(v.to_tile(v.origin)==Vector2i.ZERO,"origin")
	for scale_factor in [0.5,2,4]:
		v.zoom=scale_factor
		check(v.to_tile(v.origin+Vector2(9.5,6.5)*16*scale_factor)==Vector2i(9,6),"zoom invariant")
	v.zoom=2
	var start: Vector2i=ui.model.actors.Ryoji.p
	var pos: Vector2=v.origin+(Vector2(start)*16+Vector2(8,12))*v.zoom
	mouse(v,InputEventMouseButton.new(),pos,true,MOUSE_BUTTON_LEFT)
	mouse(v,InputEventMouseButton.new(),pos+Vector2(64,32),false,MOUSE_BUTTON_LEFT)
	check(ui.model.actors.Ryoji.p==start+Vector2i(2,1) and ui.edited.text==ui.model.json_contents(),"drag -> source")
	check(v.rect_for("Ryoji",start).end.y==(start.y+1)*16,"standard sprite anchor")
	for dims in [Vector2(64,64),Vector2(128,64),Vector2(16,16),Vector2(24,33)]:
		var bottom_row:=ceili(dims.y/16)-1
		check(v.anchored(start,dims)==Rect2(Vector2(start)*16-Vector2(0,bottom_row*16),dims),"bottom-left cell anchor")
	check(v.texture(ui.view.profiles.Ryoji.path)!=null and v.texture("not-found.png")==null,"real NPC texture / missing sprite")
	ui.select_actor("farmer")
	ui.frame_dialog("farmer",7)
	check(ui.frame_preview.texture is AtlasTexture and ui.frame_preview.texture.region.position==Vector2(16,32),"Farmer sheet index 7")
	ui.play_frames("farmer",[6,7,8],150,true)
	ui.tick_animation()
	check(v.frames.farmer==7,"frame sequence")
	close_dialogs(ui)
	ui.profile_dialog("Ryoji")
	close_dialogs(ui)
	ui.actor_dialog(false)
	close_dialogs(ui)
	ui.actor_dialog(true)
	close_dialogs(ui)
	ui.select_actor("@camera")
	ui.map_dialog()
	var saved: String=ui.write_new(".workspace.json",JSON.stringify(ui.state()))
	var exported: String=ui.write_new(".json",ui.doc.export_text())
	var another: String=ui.write_new(".json",ui.doc.export_text())
	check(exported!=another and exported.begins_with(OS.get_user_data_dir()),"isolated export names")
	var wanted: String=ui.model.source
	check(ui.restore(saved) and ui.model.source==wanted,"workspace reopen")
	var doc:=EventFile.new()
	check(doc.read(FileAccess.get_file_as_string(exported),"") and doc.rows[0].value==wanted,"export reopen")
	close_dialogs(ui)
	ui.select_event(4)
	check(ui.model.header_only and ui.model.actors.has("Thanatos"),"malformed header isolated")
	var old_header: String=ui.model.fragment(2)
	ui.temp_dialog("Thanatos")
	var modal
	for c in ui.get_children():
		if c is ConfirmationDialog and c.visible: modal=c
	var widths=modal.find_children("*","SpinBox",true,false)
	widths[0].value=48
	modal.confirmed.emit()
	check(ui.model.actors.Thanatos.w==48 and ui.model.fragment(2)==old_header,"temp inspector rewrite only its command")
	ui.select_event(3)
	ui.cam_index=ui.model.cameras.keys().back()
	ui.select_actor("@camera")
	ui.drop("@camera",Vector2i(37,78))
	check(ui.view.camera_tile==Vector2i(37,78) and ui.model.fragment(ui.cam_index).contains("37 78"),"viewport local patch")
	ui.queue_free()
	await process_frame


func close_dialogs(ui):
	for child in ui.get_children():
		if child is AcceptDialog:
			child.hide()
			child.queue_free()
