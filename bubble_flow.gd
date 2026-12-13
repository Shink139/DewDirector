extends HFlowContainer
## Handle gaps between wrapped chips. A chip handles its own two halves.
signal insert_requested(boundary: int)

func _can_drop_data(_pos: Vector2,data: Variant) -> bool:
	return data is Dictionary and is_instance_valid(data.get("insertion_marker")) and data.insertion_marker.get_parent()==self

func _drop_data(pos: Vector2,data: Variant):
	pos=data.insertion_marker.local_drop(self,pos)
	var nearest:=INF
	var boundary:=-1
	for chip in get_children():
		if chip==data.insertion_marker or chip.section<2: continue
		var r: Rect2=chip.get_rect()
		var dy:=absf(pos.y-r.get_center().y)
		var dx:=absf(pos.x-clampf(pos.x,r.position.x,r.end.x))
		var distance:=dy*dy+dx*dx
		if distance<nearest:
			nearest=distance
			boundary=chip.section+int(chip.section==2 or pos.x>=r.get_center().x)
	if boundary>=0: insert_requested.emit(boundary)
