extends RefCounted
const Rules=preload("res://playback/rules.gd")
var tracing:=false
var steps: Dictionary={}
var center:=Vector2.ZERO
var extent:=Vector2(320,180)
var bounds:=Vector2.ZERO
var follow:=false
var clamped:=false
var velocity:=Vector2.ZERO
var pan_ms:=0.0
var pan_j:=-1
var fade_ms:=0.0
var fade_j:=-1
var alpha:=0.0
var target:=0.0
var previous_scene:=0
var blackout:=false

func cancel():
	pan_ms=0
	fade_ms=0
	alpha=0
	blackout=false

func reset():
	steps.clear()
	cancel()
	center=Vector2.ZERO
	previous_scene=0
	clamped=false
	follow=false

func setup(t: Array,actors: Dictionary):
	if not t.is_empty() and t[0].v=="follow":
		follow=true
		clamped=true
	elif t.size()>=2: center=Vector2(float(t[0].v),float(t[1].v))*16+Vector2(8,8)
	tick(0,actors)

func execute(op: String,t: Array,actors: Dictionary,j: int) -> String:
	if op=="viewport":
		if t.size()<2: return "error"
		if t[1].v=="move":
			if t.size()<5: return "error"
			for k in [2,3,4]:
				if not str(t[k].v).is_valid_int(): return "error"
			velocity=Vector2(int(t[2].v),int(t[3].v))*Rules.HZ/4000.0
			pan_ms=maxf(0,float(t[4].v))
			pan_j=j
			if tracing:
				var origin:=Vector2i(((center-Vector2(8,8))/16).round())
				var dest:=Vector2i(((center+velocity*pan_ms-Vector2(8,8))/16).round())
				steps[j]={"j":j,"op":"pan","start":origin,"p":dest,"from_px":center,"to_px":center+velocity*pan_ms}
			follow=false
			return ""
		var index:=2
		var name: String=t[1].v
		if name.is_valid_int():
			if t.size()<3 or not str(t[2].v).is_valid_int(): return "error"
			center=Vector2(int(t[1].v),int(t[2].v))*16+Vector2(8,8)
			index=3
		else:
			if name in ["follow","player","unfreeze"]: name="farmer"
			if not actors.has(name): return "error"
			center=actors[name].position_px+Vector2(8,8)
		clamped=t.size()>index and t[index].v=="clamp"
		if clamped: index+=1
		follow=t.back().v in ["unfreeze","follow"]
		blackout=center.x< -10000 or center.y< -10000
		if follow: blackout=false
		pan_ms=0
		if Rules.truth(t,index):
			alpha=1
			target=0
			fade_j=j
			fade_ms=500
		elif alpha>=1 and fade_ms==0 and not blackout: alpha=0
		tick(0,actors)
		if tracing:
			steps[j]={"j":j,"op":"fixed","p":Vector2i(((center-Vector2(8,8))/16).round()),"start":null}
		return ""
	if op=="fade" and t.size()>1 and t[1].v=="unfade":
		alpha=0
		fade_ms=0
		return ""
	var speed:=0.007
	if op!="fade" and t.size()>1:
		if not str(t[1].v).is_valid_float() or float(t[1].v)<=0: return "error"
		speed=float(t[1].v)
	target=0.0 if op=="globalFadeToClear" else 1.0
	if op=="globalFade": alpha=0
	if op=="globalFadeToClear": alpha=1
	fade_j=j
	fade_ms=absf(target-alpha)*1000.0/(Rules.HZ*speed)
	return "" if Rules.truth(t,2) else "淡入淡出"

func tick(dt: float,actors: Dictionary):
	if follow and actors.has("farmer"): center=actors.farmer.position_px+Vector2(8,8)
	if pan_ms>0:
		center+=velocity*minf(dt,pan_ms)
		pan_ms=maxf(0,pan_ms-dt)
	if (clamped or follow) and bounds!=Vector2.ZERO:
		for axis in 2:
			var half:=extent[axis]*0.5
			center[axis]=bounds[axis]*0.5 if bounds[axis]<extent[axis] else clampf(center[axis],half,bounds[axis]-half)
	if fade_ms>0:
		alpha=lerpf(alpha,target,minf(1,dt/fade_ms))
		fade_ms=maxf(0,fade_ms-dt)
