extends Control
const Emotes=preload("res://playback/emotes.gd")
var emote_sheet: Texture2D
var preview_emote:=-1
signal action_clicked(section: int)
var route: Array=[]
var active_section:=-1
var front_extra_row:=false
var playback_pose: Dictionary={}
var event_poses: Dictionary={}
var camera_pixel=null
var cinema:=false
var effects=null

func live_pose(id: String) -> Dictionary:
	if event_poses.has(id): return event_poses[id]
	return playback_pose if playback_pose.get("id")==id else {}

var playback_section:=-1

func draw_position(id: String) -> Vector2:
	if event_poses.has(id): return event_poses[id].pixel
	if playback_pose.get("id")==id: return playback_pose.pixel
	if drag==id: return Vector2(hover-offset)*16
	return Vector2(actors[id].p)*16

signal target_cancelled
var pan_order:=0
signal target_clicked(tile: Vector2i)
var picking_target:=false
signal pointed(tile: Vector2i)
signal picked(id: String)
signal dropped(id: String,tile: Vector2i)
var map := {}
var actors := {}
var profiles := {}
var textures := {}
var frames := {}
var flips := {}
var selected := ""
var camera_tile = null
var viewport_px := Vector2(1280,720)
var game_scale := 4.0
var zoom := 2.0
var origin := Vector2(24,32)
var hover := Vector2i(-99999,-99999)
var drag := ""
var offset := Vector2i.ZERO
var grid := true

func _ready():
	clip_contents=true
	texture_filter=CanvasItem.TEXTURE_FILTER_NEAREST
	mouse_default_cursor_shape=Control.CURSOR_CROSS
	mouse_exited.connect(func(): hover=Vector2i(-99999,-99999);queue_redraw())

func texture(path: String) -> Texture2D:
	if path=="builtin://farmer": return textures.get(path)
	if not textures.has(path):
		var im := Image.load_from_file(path) if path and FileAccess.file_exists(path) else null
		textures[path]=ImageTexture.create_from_image(im) if im!=null and not im.is_empty() else null
	return textures[path]

func to_tile(p: Vector2) -> Vector2i:
	return Vector2i(((p-origin)/(zoom*16)).floor())

func anchored(p: Vector2i,s: Vector2) -> Rect2:
	return Rect2(Vector2(p)*16-Vector2(0,floori((s.y-1)/16)*16),s)

func rect_for(id: String,p: Vector2i) -> Rect2:
	var a: Dictionary=actors[id]
	var prof: Dictionary=profiles.get(id,{})
	return anchored(p,Vector2(a.get("w",prof.get("w",16)),a.get("h",prof.get("h",32))))

func actor_order() -> Array:
	var ids := actors.keys()
	ids.sort_custom(func(a,b): return draw_position(a).y < draw_position(b).y)
	return ids

func draw_actor(id: String):
	var a: Dictionary=actors[id]
	var pixel:=draw_position(id)
	var pose:=live_pose(id)
	var live:=not pose.is_empty()
	if live and not pose.visible: return
	if live and pose.get("shadow",false):
		draw_set_transform(origin+(pixel+Vector2(8,13))*zoom,0,Vector2(zoom,zoom*0.38))
		draw_circle(Vector2.ZERO,6,Color(0,0,0,0.29))
		draw_set_transform(origin,0,Vector2.ONE*zoom)
	pixel+=pose.get("offset",Vector2.ZERO)
	pixel.y-=pose.get("lift",0.0)
	var r:=rect_for(id,Vector2i.ZERO)
	r.position+=pixel
	var prof: Dictionary=profiles.get(id,{})
	var tex:=texture(prof.get("path",""))
	var dirs: Array=prof.get("dirs",[12,6,0,6] if id=="farmer" else [8,4,0,12])
	var frame:=int(frames.get(id,dirs[clampi(a.dir,0,3)]))
	var flip: bool=flips.get(id,id=="farmer" and a.dir==3)
	if live:
		frame=pose.frame
		flip=pose.flip
	var valid:=false
	if tex!=null and r.size.x>=1 and r.size.y>=1:
		var cols:=floori(tex.get_width()/r.size.x)
		if cols>0 and frame>=0 and frame<cols*floori(tex.get_height()/r.size.y):
			var target:=r
			if flip:
				draw_set_transform(origin+Vector2((r.position.x*2+r.size.x)*zoom,0),0,Vector2(-zoom,zoom))
			draw_texture_rect_region(tex,target,Rect2(Vector2(frame%cols,frame/cols)*r.size,r.size))
			draw_set_transform(origin,0,Vector2.ONE*zoom)
			valid=true
	if not valid:
		draw_rect(Rect2(pixel+Vector2(3,3),Vector2(10,13)),Color("#c88a58"))
	if selected==id:
		draw_rect(r,Color("#ffe290"),false,1/zoom)
	if playback_pose.is_empty() and not cinema:
		draw_string(get_theme_default_font(),r.position+Vector2(0,-2),prof.get("label",id),HORIZONTAL_ALIGNMENT_LEFT,-1,9,Color.WHITE)


func layer_priority(layer: Dictionary,prefix: String) -> int:
	return str(layer.name).trim_prefix(prefix).to_int()

func draw_layer(layer: Dictionary):
	draw_texture(layer.texture,layer.offset,Color(1,1,1,layer.opacity))

# Compare world-space row bottoms with the center of each actor's foot tile.
# A row can straddle several sprites, so each sprite enters the draw order separately.
func draw_world():
	var fronts: Array=[]
	var always: Array=[]
	for layer in map.get("layers",[]):
		if not layer.visible: continue
		if str(layer.name).begins_with("AlwaysFront"):
			always.append(layer)
		elif str(layer.name).begins_with("Front"):
			fronts.append(layer)
		else:
			draw_layer(layer)
	fronts.sort_custom(func(a,b): return layer_priority(a,"Front")<layer_priority(b,"Front"))
	always.sort_custom(func(a,b): return layer_priority(a,"AlwaysFront")<layer_priority(b,"AlwaysFront"))
	if not playback_pose.is_empty():
		draw_set_transform(Vector2.ZERO,0,Vector2.ONE)
		draw_route()
		draw_set_transform(origin,0,Vector2.ONE*zoom)

	var ids:=actor_order()
	var cursor:=0
	var strips: Array=[]
	for priority in fronts.size():
		var layer: Dictionary=fronts[priority]
		var texture_size: Vector2=layer.texture.get_size()
		var first:=maxi(0,floori((-origin.y/zoom-layer.offset.y)/16))
		var last:=mini(ceili(texture_size.y/16),ceili(((size.y-origin.y)/zoom-layer.offset.y)/16))
		for y in range(first,last):
			var depth: float=layer.offset.y+(y+1)*16+(16 if front_extra_row else 0)
			strips.append({"depth":depth,"priority":priority,"y":y*16})
	if fronts.size()>1:
		strips.sort_custom(func(a,b): return a.priority<b.priority if a.depth==b.depth else a.depth<b.depth)
	for strip in strips:
		while cursor<ids.size() and draw_position(ids[cursor]).y+8<=strip.depth:
			draw_actor(ids[cursor])
			cursor+=1
		var layer: Dictionary=fronts[strip.priority]
		var src:=Rect2(0,strip.y,layer.texture.get_width(),16)
		draw_texture_rect_region(layer.texture,Rect2(layer.offset+src.position,src.size),src,Color(1,1,1,layer.opacity))
	for i in range(cursor,ids.size()): draw_actor(ids[i])
	for layer in always: draw_layer(layer)

func draw_emote(id: String):
	var pose:=live_pose(id)
	var frame: int=pose.get("emote",preview_emote)
	if frame<0 or emote_sheet==null or not actors.has(id) or not pose.get("visible",true): return
	var bounds:=rect_for(id,Vector2i.ZERO)
	var pos:=draw_position(id)+bounds.position+Vector2((bounds.size.x-16)/2,-24 if id=="farmer" else -19)
	pos+=pose.get("offset",Vector2.ZERO)
	pos.y-=pose.get("lift",0.0)
	if pose.is_empty(): pos.y-=10
	draw_texture_rect_region(emote_sheet,Rect2(pos,Vector2(16,16)),Emotes.region(frame))

func draw_overhead(id: String):
	var pose:=live_pose(id)
	var line: String=pose.get("overhead","")
	if line.is_empty() or not pose.get("visible",false) or not actors.has(id): return
	var bounds:=rect_for(id,Vector2i.ZERO)
	var anchor: Vector2=draw_position(id)+bounds.position+pose.get("offset",Vector2.ZERO)
	anchor+=Vector2(bounds.size.x*0.5,-pose.get("lift",0.0)-(23 if pose.get("emote",-1)>=0 else 2))
	var font:=ThemeDB.fallback_font
	var fs:=clampi(roundi(zoom*6),13,24)
	var width:=minf(maxf(1,size.x-12),fs*19)
	var lines:=font.get_multiline_string_size(line,HORIZONTAL_ALIGNMENT_CENTER,width,fs)
	var pt:=(origin+anchor*zoom-Vector2(width/2,lines.y-font.get_ascent(fs))).round()
	pt.x=clampf(pt.x,6,maxf(6,size.x-width-6))
	draw_multiline_string_outline(font,pt,line,HORIZONTAL_ALIGNMENT_CENTER,width,fs,-1,4,Color("#46241a"))
	draw_multiline_string(font,pt,line,HORIZONTAL_ALIGNMENT_CENTER,width,fs, -1,Color("#fff2ce"))

func _draw():
	var screen:=Rect2(Vector2.ZERO,size)
	draw_rect(screen,effects.background if cinema and effects else Color("#202b32"))
	draw_set_transform(origin,0,Vector2.ONE*zoom)
	draw_world()
	if cinema and effects:
		draw_set_transform(Vector2.ZERO,0,Vector2.ONE)
		var light: Color=effects.ambient
		var strength:=maxf(light.r,maxf(light.g,light.b))
		if strength>0: draw_rect(screen,Color(1-light.r/strength,1-light.g/strength,1-light.b/strength,strength*0.75))
		draw_set_transform(origin,0,Vector2.ONE*zoom)
	if cinema:
		for id in event_poses: draw_emote(id)
	else: draw_emote(selected)
	draw_set_transform(Vector2.ZERO,0,Vector2.ONE)
	if cinema:
		for id in event_poses: draw_overhead(id)
		if effects:
			if effects.glow.a>0: draw_rect(screen,effects.glow)
			if effects.flash>0: draw_rect(screen,Color(1,1,1,minf(effects.flash,1)))
	else: draw_overhead(selected)
	draw_set_transform(origin,0,Vector2.ONE*zoom)
	var dims: Vector2i=map.get("size",Vector2i.ZERO)
	if grid and zoom>=0.65:
		for x in dims.x+1:
			draw_line(Vector2(x*16,0),Vector2(x*16,dims.y*16),Color(1,1,1,0.18),1/zoom)
		for y in dims.y+1:
			draw_line(Vector2(0,y*16),Vector2(dims.x*16,y*16),Color(1,1,1,0.18),1/zoom)
	if camera_tile!=null or camera_pixel!=null:
		var center: Vector2=camera_pixel if camera_pixel!=null else Vector2(hover if drag=="@camera" else camera_tile)*16+Vector2(8,8)
		var extent:=viewport_px/game_scale
		draw_rect(Rect2(center-extent/2,extent),Color("#5ee5dc"),false,2/zoom)
		draw_circle(center,4,Color("#5ee5dc"))
		if selected=="@camera" and picking_target:
			var dest:=Vector2(hover)*16+Vector2(8,8)
			draw_rect(Rect2(dest-extent/2,extent),Color("#ffd456"),false,2/zoom)
			var corner:=Vector2(dest.x,center.y) if pan_order==0 else Vector2(center.x,dest.y)
			if pan_order==2: corner=center
			for pair in [[center,corner],[corner,dest]]:
				if pair[0]!=pair[1]: draw_dashed_line(pair[0],pair[1],Color("#ffd456"),2/zoom,7/zoom)
	if cinema:
		if not route.is_empty():
			draw_set_transform(Vector2.ZERO,0,Vector2.ONE)
			draw_route()
		return
	draw_rect(Rect2(Vector2(hover)*16,Vector2(16,16)),Color("#ffe290"),false,1/zoom)

	if playback_pose.is_empty():
		draw_set_transform(Vector2.ZERO,0,Vector2.ONE)
		draw_route()

func tile_center(tile: Vector2i) -> Vector2:
	return origin+(Vector2(tile)*16+Vector2(8,8))*zoom

func route_nodes() -> Array:
	var result: Array=[]
	for i in range(0 if selected=="@camera" else 1,route.size()):
		var step: Dictionary=route[i]
		if step.op not in ["move","warp","pan"] or step.p==null: continue
		var point: Vector2=origin+step.to_px*zoom if step.has("to_px") else tile_center(step.p)
		var badge:=point+Vector2(12,-12)
		for prior in result:
			if prior.badge.distance_to(badge)<22: badge.y=prior.badge.y-23
		result.append({"step":step,"point":point,"badge":badge,"number":i+(1 if selected=="@camera" and route[0].j!=1 else 0)})
	return result

func draw_route():
	var nodes:=route_nodes()
	var selected_j:=active_section if playback_pose.is_empty() else playback_section
	for highlight in [false,true]:
		for node in nodes:
			var step: Dictionary=node.step
			if (step.j==selected_j)!=highlight or step.start==null: continue
			var a: Vector2=origin+step.from_px*zoom if step.has("from_px") else tile_center(step.start)
			var b: Vector2=node.point
			var color:=Color("#ffd456") if highlight else Color("#65e4ff")
			var width:=4.0 if highlight else 2.0
			if a==b: continue
			if step.op=="warp":
				draw_dashed_line(a,b,color if highlight else Color("#edaaff"),width,6)
				continue
			# Y-first commands are emitted as two separate sections by insert_move.
			var corner:=b if step.op=="pan" else Vector2(b.x,a.y)
			for pair in [[a,corner],[corner,b]]:
				var start: Vector2=pair[0]
				var finish: Vector2=pair[1]
				if start==finish: continue
				draw_line(start,finish,Color("#99202b32"),width+2)
				draw_line(start,finish,color,width)
				var delta:=start.direction_to(finish)*minf(7,start.distance_to(finish)*0.4)
				var tip:=start.lerp(finish,0.65)
				for sign_value in [-1,1]:
					draw_line(tip,tip-delta.rotated(sign_value*0.55),color,width)
	for node in nodes:
		var active: bool=node.step.j==selected_j
		var color:=Color("#edaaff") if node.step.op=="warp" else Color("#65e4ff")
		if active: color=Color("#ffd456")
		draw_line(node.point,node.badge,color,1.5)
		draw_circle(node.point,4,color)
		draw_circle(node.badge,11,Color("#18252f"))
		draw_circle(node.badge,10,color,false,3 if active else 1)
		draw_string(get_theme_default_font(),node.badge+Vector2(-11,4),str(node.number),HORIZONTAL_ALIGNMENT_CENTER,22,11,color)

func _gui_input(e: InputEvent):
	if e is InputEventMouse:
		hover=to_tile(e.position)
		pointed.emit(hover)
	if e is InputEventMouseMotion and e.button_mask & MOUSE_BUTTON_MASK_MIDDLE:
		origin+=e.relative
	if e is InputEventMouseButton:
		if e.pressed and e.button_index in [MOUSE_BUTTON_WHEEL_DOWN,MOUSE_BUTTON_WHEEL_UP]:
			var old:=zoom
			zoom=clampf(zoom*(1.25 if e.button_index==MOUSE_BUTTON_WHEEL_UP else 0.8),0.2,12)
			origin=e.position-(e.position-origin)*zoom/old
		if picking_target and e.button_index==MOUSE_BUTTON_RIGHT and e.pressed:
			target_cancelled.emit()
			accept_event()
			return
		if e.button_index==MOUSE_BUTTON_LEFT:
			if picking_target:
				if e.pressed: target_clicked.emit(hover)
				accept_event()
				return
			if e.pressed:
				if not e.shift_pressed:
					for node in route_nodes():
						if node.badge.distance_to(e.position)<=11 or node.point.distance_to(e.position)<=5:
							action_clicked.emit(node.step.j)
							accept_event()
							return
				var ids:=actor_order()
				ids.reverse()
				if camera_tile!=null and hover==camera_tile and (selected=="@camera" or e.shift_pressed):
					drag="@camera"
					picked.emit(drag)
				else:
					for id in ids:
						if id==playback_pose.get("id"): continue
						if rect_for(id,actors[id].p).has_point((e.position-origin)/zoom):
							drag=id
							offset=hover-Vector2i(actors[id].p)
							picked.emit(id)
							break
					if not drag and camera_tile!=null and hover==camera_tile:
						drag="@camera"
						picked.emit(drag)
			elif drag:
				var key:=drag
				drag=""
				var target:=hover if key=="@camera" else hover-offset
				if target!=(camera_tile if key=="@camera" else actors[key].p):
					dropped.emit(key,target)
	queue_redraw()

