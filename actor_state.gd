extends RefCounted
const Rules=preload("res://playback/rules.gd")
## Snapshots use global section indices. The upper bound is exclusive.
## A null position means the current map has no known placement yet.
static func trace(model, id: String, until: int,runtime:=false) -> Array:
	if not model.actors.has(id): return []
	var actor: Dictionary=model.actors[id]
	if actor.section>=until: return []
	if not runtime and actor.section>2:
		for j in range(3,actor.section):
			var prior: Array=model.sections[j].t
			if prior and prior[0].v in ["quickQuestion","choose","fork","switchEvent","goto"]: return []
	var state:={"j":actor.section,"op":"initial","p":actor.p,"dir":actor.dir,
		"frame":null,"flip":false,"start":null,"slot":0,"speed":Rules.BASE_SPEED,"ignore":false,"animation":{}}
	var rows: Array=[state]
	for j in range(actor.section+1,mini(until,model.sections.size())):
		var t: Array=model.sections[j].t
		if t and not runtime and t[0].v in ["quickQuestion","choose","fork","switchEvent","goto"]: break
		if not t or (t.size()<2 and t[0].v not in ["startJittering","stopJittering"]): continue
		var op: String=t[0].v
		var slot:=1
		var implicit_farmer: bool=(op=="showFrame" and model.integer(t,1)) or op in ["startJittering","stopJittering"]
		if op in ["changeLocation","changeToTemporaryMap"]:
			# Keep orientation but never carry coordinates between maps.
			state=state.duplicate()
			state.merge({"pixel_offset":Vector2.ZERO,"p":null,"j":j,"op":"initial","start":null,"slot":0},true)
			rows=[state]
			continue
		if op=="move":
			while slot+3<t.size() and t[slot].v!=id: slot+=4
			if slot+3>=t.size(): continue
		elif implicit_farmer:
			if id!="farmer": continue
			slot=0
		elif t[1].v!=id:
			continue
		var next:=state.duplicate()
		next.j=j
		next.op=op
		next.slot=slot
		next.start=state.p
		match op:
			"move","warp":
				if not model.integer(t,slot+1) or not model.integer(t,slot+2): continue
				var xy:=Vector2i(int(t[slot+1].v),int(t[slot+2].v))
				if op=="warp":
					next.pixel_offset=Vector2.ZERO
					next.p=xy
					if runtime and id=="farmer":
						next.animation={}
						next.frame=null
				else:
					if state.p!=null: next.p=state.p+xy
					var end_dir:=Rules.parse_dir(t[slot+3].v)
					if end_dir>=0: next.dir=end_dir
					if id!="farmer": next.speed=Rules.BASE_SPEED
					next.animation={}
					next.frame=null
			"faceDirection":
				if t.size()<3 or Rules.parse_dir(t[2].v)<0: continue
				if id=="farmer": next.animation={}
				next.dir=Rules.parse_dir(t[2].v)
				next.frame=null
			"showFrame":
				if not model.integer(t,slot+1): continue
				next.animation={}
				next.frame=int(t[slot+1].v)
				next.flip=(not runtime or id=="farmer") and t.size()>slot+2 and str(t[slot+2].v).to_lower()=="true"
			"speed":
				if not model.integer(t,2): continue
				next.speed=Rules.speed_value(id=="farmer",int(t[2].v))
			"ignoreMovementAnimation":
				next.ignore=Rules.truth(t,2,true)
			"animate":
				next.animation=Rules.animation(t)
			"stopAnimation":
				next.animation={}
				if id=="farmer" or state.animation.is_empty(): next.frame=null
				next.flip=false
				if id!="farmer" and model.integer(t,2) and int(t[2].v)>=0:
					next.frame=int(t[2].v)
			"positionOffset","drawOffset":
				if not model.integer(t,2) or not model.integer(t,3): continue
				var offset:=Vector2(int(t[2].v),int(t[3].v))
				if op=="positionOffset": next.pixel_offset=state.get("pixel_offset",Vector2.ZERO)+offset*Rules.TILE/Rules.GAME_TILE
				else: next.draw_offset=offset
			"hideShadow":
				next.hide_shadow=Rules.truth(t,2)
			"startJittering","stopJittering":
				next.jitter=op=="startJittering"
			"advancedMove","animateHeight","shake","textAboveHead","jump","emote","speak":
				pass # Editable commands without static pose changes.
			_:
				continue
		state=next
		rows.append(state)
	return rows

static func before(model,id: String,until: int,runtime:=false) -> Dictionary:
	var rows:=trace(model,id,until,runtime)
	return {} if rows.is_empty() else rows.back()

## Materialize only the executed path for the existing tile/axis path renderer.
static func executed(player,id: String) -> Array:
	var path:=preload("res://event_script.gd").new()
	var parts:=PackedStringArray()
	var addresses: Array=[0,1,2]
	for i in 3: parts.append(player.model.fragment(i))
	for j in player.route:
		addresses.append(j)
		parts.append(player.model.fragment(j))
	path.scan("/".join(parts))
	var rows:=trace(path,id,path.sections.size(),true)
	for row in rows: row.j=addresses[row.j]
	return rows
