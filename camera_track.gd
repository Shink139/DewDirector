extends RefCounted
const Runtime=preload("res://playback/event_player.gd")
const Rules=preload("res://playback/rules.gd")

static func tile(center: Vector2) -> Vector2i:
	return Vector2i(((center-Vector2(8,8))/Rules.TILE).round())

static func is_pan(t: Array) -> bool:
	return t.size()>=5 and t[0].v=="viewport" and t[1].v=="move"

static func matching_pause(model,j: int) -> bool:
	if j<3 or j+1>=model.sections.size(): return false
	var t: Array=model.sections[j].t
	var after: Array=model.sections[j+1].t
	return is_pan(t) and after.size()==2 and after[0].v=="pause" and after[1].v==t[4].v

# Replay in isolation, using the same command clock and selected route as the player.
static func simulate(ui,at: int):
	var r:=Runtime.new()
	var controls=ui.event_controls
	r.camera.extent=ui.view.viewport_px/ui.view.game_scale
	r.camera.tracing=true
	r.script_key=ui.doc.rows[ui.row_index].key
	r.scripts=Runtime.Flow.catalog(ui.doc.rows,ui.doc.rows[ui.row_index].location)
	r.answers=controls.last_answers.duplicate(true) if controls.use_previous else {}
	r.answers.merge(controls.plan,true)
	r.histories=controls.history
	r.npc.lookup=ui.npc_reply
	r.translate=func(token): return ui.translated_line(Runtime.Flow.value(token) if token.has("a") else token.v)
	r.resolve_map=func(i): return ui.view.map.get("size",Vector2i.ZERO) if i==ui.scene_index else Vector2i.ZERO
	var source: String=ui.model.source
	if at==ui.model.sections.size(): source+="/pause 0"
	r.start(source,ui.doc.rows[ui.row_index].location,ui.view.profiles,at)
	return r

static func trace(ui) -> Array:
	var scene: Dictionary=ui.scenes[ui.scene_index]
	var rows: Array=[]
	if ui.model.bare: return rows
	if scene.start==0:
		var initial=ui.model.cameras.get(1,{}).get("p")
		if initial==null: initial=ui.model.actors.get("farmer",{}).get("p")
		rows.append({"j":1,"op":"initial","p":initial,"start":null})
	var r=simulate(ui,-1) if ui.model.sections.any(func(sec):return is_pan(sec.t) or (sec.t.size()>1 and sec.t[0].v=="viewport" and not str(sec.t[1].v).is_valid_int())) else null
	var steps: Dictionary=r.camera.steps if r!=null else {}
	for j in range(maxi(3,scene.start+1),scene.end):
		var t: Array=ui.model.sections[j].t
		if t.is_empty() or t[0].v!="viewport": continue
		var row: Dictionary=steps.get(j,{"j":j,"op":"pan" if is_pan(t) else "fixed","p":ui.model.cameras.get(j,{}).get("p"),"start":null})
		rows.append(row)
	return rows

static func gcd(a: int,b: int) -> int:
	while b:
		var rest:=a%b
		a=b
		b=rest
	return a

# viewport move uses integer game pixels per tick, not relative tile distances.
static func commands(start: Vector2,target: Vector2i,order: int,speed: int,wait: bool) -> PackedStringArray:
	var out:=PackedStringArray()
	var goal:=Vector2(target)*Rules.TILE+Vector2(8,8)
	var waypoints: Array=[goal]
	if order==0: waypoints.push_front(Vector2(goal.x,start.y))
	if order==1: waypoints.push_front(Vector2(start.x,goal.y))
	for dest in waypoints:
		var delta: Vector2=dest-start
		var diff:=Vector2i((delta*Rules.GAME_TILE/Rules.TILE).round())
		if order==2:
			# Prevent tiny rounding errors from producing a huge coprime velocity.
			var snapped:=Vector2i((delta/Rules.TILE).round())*int(Rules.GAME_TILE)
			if (diff-snapped).length()<=1.5 and snapped!=Vector2i.ZERO: diff=snapped
		var units:=gcd(absi(diff.x),absi(diff.y))
		if units==0: continue
		var dir:=diff/units
		var multiplier:=maxi(1,roundi(speed/Vector2(dir).length()))
		var velocity:=dir*multiplier
		var ms:=maxi(1,roundi(1000.0*units/(Rules.HZ*multiplier)))
		if out.size()>0: out.append("pause "+out[-1].get_slice(" ",4))
		out.append("viewport move %d %d %d"%[velocity.x,velocity.y,ms])
		start=dest
	if wait and out.size()>0: out.append("pause "+out[-1].get_slice(" ",4))
	return out
