extends RefCounted

# Raw farmer sheets use six body columns, with the corresponding arm cells
# six columns to the right. Pack the result in game-frame order for all views.
static func part(folder: String,file: String) -> Image:
	var path:=folder.path_join(file)
	if not FileAccess.file_exists(path): return null
	var img:=Image.new()
	if img.load(path)!=OK: return null
	var dims: Vector2i=preload("res://game_assets.gd").PARTS[file]
	if img.get_width()<dims.x or img.get_height()<dims.y: return null
	return img

static func build(folder: String) -> Texture2D:
	var body:=Image.load_from_file(folder.path_join("farmer_base.png"))
	if body==null or body.get_width()<192: return null
	body.convert(Image.FORMAT_RGBA8)
	var skin:=part(folder,"skinColors.png")
	var shoes:=part(folder,"shoeColors.png")
	var palette: Dictionary={}
	if skin!=null and body.get_width()>=263:
		for i in 3: palette[body.get_pixel(260+i,0)]=skin.get_pixel(i,0)
	if shoes!=null and body.get_width()>=272:
		for i in 4: palette[body.get_pixel(268+i,0)]=shoes.get_pixel(i,0)
	for y in body.get_height():
		for x in 192:
			var pixel:=body.get_pixel(x,y)
			if palette.has(pixel): body.set_pixel(x,y,palette[pixel])
	var result:=body.get_region(Rect2i(0,0,96,body.get_height()))
	var pants:=part(folder,"pants.png")
	if pants!=null and pants.get_height()>=body.get_height():
		var denim:=pants.get_region(Rect2i(0,0,96,body.get_height()))
		denim.convert(Image.FORMAT_RGBA8)
		for y in denim.get_height():
			for x in denim.get_width():
				var color:=denim.get_pixel(x,y)
				if color.a>0: denim.set_pixel(x,y,color*Color("#53769e"))
		result.blend_rect(denim,Rect2i(Vector2i.ZERO,denim.get_size()),Vector2i.ZERO)
	var hair:=part(folder,"hairstyles.png")
	var shirt:=part(folder,"shirts.png")
	if shirt!=null: shirt.convert(Image.FORMAT_RGBA8)
	if hair!=null: hair.convert(Image.FORMAT_RGBA8)
	for frame in (body.get_height()/32*6):
		var cell:=Vector2i(frame%6*16,frame/6*32)
		var sprite:=body.get_region(Rect2i(cell,Vector2i(16,32)))
		var head:=head_pose(body,sprite)
		if head.z<0: continue
		var outfit:=result.get_region(Rect2i(cell,Vector2i(16,32)))
		if shirt!=null and frame<108:
			outfit.blend_rect(shirt,Rect2i(0,[0,8,24][head.z],8,8),Vector2i(4+head.x,14+head.y))
		if hair!=null:
			outfit.blend_rect(hair,Rect2i(0,head.z*32,16,32),Vector2i(head.x,head.y))
		result.blit_rect(outfit,Rect2i(0,0,16,32),cell)
	result.blend_rect(body,Rect2i(96,0,96,body.get_height()),Vector2i.ZERO)
	return ImageTexture.create_from_image(result)

# Locate the face against each standing pose. Some special event frames
# have a unique silhouette and should retain their own head artwork.
static func head_pose(body: Image,sprite: Image) -> Vector3i:
	var bounds:=sprite.get_used_rect()
	var best:=0
	var pose:=Vector3i(0,0,-1)
	if bounds.size.y<10: return pose
	for face in 3:
		var ref_top:=body.get_region(Rect2i(0,face*32,16,32)).get_used_rect().position.y
		for dy in range(maxi(-6,bounds.position.y-ref_top-2),mini(14,bounds.position.y-ref_top+3)):
			for dx in range(-2,3):
				var score:=0
				for y in range(ref_top,ref_top+8):
					for x in range(4,12):
						var at:=Vector2i(x+dx,y+dy)
						if not Rect2i(0,0,16,32).has_point(at): continue
						var color:=body.get_pixel(x,face*32+y)
						if color.a>0 and color==sprite.get_pixelv(at): score+=1
				if score>best and score>=25:
					best=score
					pose=Vector3i(dx,dy,face)
	return pose

