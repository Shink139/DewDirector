extends SceneTree
## Run with a rendering driver. Read actual pixels, including transparency and layer offsets.
const View=preload("res://map_view.gd")
var view=View.new()
var checks:=0
var failures:=0

func tex(w: int,h: int,color: Color) -> Texture2D:
	var img:=Image.create_empty(w,h,false,Image.FORMAT_RGBA8)
	img.fill(color)
	return ImageTexture.create_from_image(img)

func layer(title: String,y: int,color: Color) -> Dictionary:
	return {"name":title,"offset":Vector2(0,y),"visible":true,"opacity":1.0,"texture":tex(96,16,color)}

func check(img: Image,x: int,y: int,color: Color,title: String):
	checks+=1
	var point: Vector2i=Vector2i(view.origin+Vector2(x,y)*view.zoom)
	var result:=img.get_pixelv(point)
	if result.to_html(false)!=color.to_html(false):
		printerr("FAIL ",title," ",result)
		failures+=1

func capture() -> Image:
	view.queue_redraw()
	await RenderingServer.frame_post_draw
	return root.get_texture().get_image()

func _initialize():
	run.call_deferred()

func run():
	root.add_child(view)
	view.size=Vector2(400,350)
	view.origin=Vector2(5,8)
	view.zoom=3
	view.grid=false
	view.actors={"farmer":{"p":Vector2i(1,3),"dir":2},"NPC":{"p":Vector2i(3,2),"dir":2}}
	view.textures["test"]=tex(16,32,Color.RED)
	view.profiles={"farmer":{"path":"test"},"NPC":{"path":"test"}}
	var front:=layer("Front",32,Color.GREEN)
	var top:=layer("AlwaysFront",32,Color.BLUE)
	top.visible=false
	view.map={"layers":[top,front]}
	var img:=await capture()
	check(img,23,40,Color.RED,"Farmer in front")
	check(img,55,40,Color.GREEN,"NPC behind")
	check(img,10,40,Color.GREEN,"uncovered layer")
	top.visible=true
	img=await capture()
	check(img,23,40,Color.BLUE,"AlwaysFront")
	top.visible=false
	view.front_extra_row=true
	img=await capture()
	check(img,23,40,Color.GREEN,"extra depth")
	view.front_extra_row=false
	view.drag="NPC"
	view.hover=Vector2i(3,3)
	img=await capture()
	check(img,55,40,Color.RED,"drag")
	view.drag=""
	view.playback_pose={"id":"farmer","pixel":Vector2(16,39.75),"visible":true,"frame":0,"flip":false}
	img=await capture()
	check(img,23,40,Color.GREEN,"before crossing")
	view.playback_pose.pixel.y=40.25
	img=await capture()
	check(img,23,40,Color.RED,"after crossing")
	view.playback_pose={}
	view.map.layers.push_front(layer("Front2",32,Color.BLUE))
	img=await capture()
	check(img,55,40,Color.BLUE,"numeric priority")
	view.map.layers[0].visible=false
	view.zoom=2
	view.origin=Vector2(8,-32)
	img=await capture()
	check(img,23,40,Color.RED,"pan zoom")
	front.offset.y=42
	img=await capture()
	check(img,23,45,Color.GREEN,"layer offset")
	front.visible=false
	img=await capture()
	check(img,23,45,Color.RED,"hidden layer")
	print("Front checks=",checks," failures=",failures)
	quit(failures)
