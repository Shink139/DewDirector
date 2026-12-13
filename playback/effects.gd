extends RefCounted
const Rules=preload("res://playback/rules.gd")
const OPS=["ambientLight","bgColor","screenFlash","glow","stopGlowing"]
var background:=Color("#202b32")
var ambient:=Color.BLACK
var glow:=Color.TRANSPARENT
var flash:=0.0
var rising:=false
var hold:=false
var glow_j:=-1
var flash_j:=-1

func execute(op: String,t: Array,j: int) -> bool:
	if op=="stopGlowing":
		rising=false
		hold=false
		return true
	if op=="screenFlash":
		if t.size()<2 or not str(t[1].v).is_valid_float(): return false
		flash=maxf(0,float(t[1].v))
		flash_j=j
		return true
	for k in range(1,4):
		if k>=t.size() or not str(t[k].v).is_valid_int() or int(t[k].v)<0 or int(t[k].v)>255: return false
	var rgb:=Color8(int(t[1].v),int(t[2].v),int(t[3].v))
	match op:
		"bgColor": background=rgb
		"ambientLight": ambient=rgb
		"glow":
			if t.size()>4 and str(t[4].v).to_lower() not in ["true","false"]: return false
			glow=Color(rgb,0)
			glow_j=j
			hold=Rules.truth(t,4)
			rising=true
	return true

func tick(ms: float):
	var ticks:=ms*Rules.HZ/1000.0
	flash=maxf(0,flash-0.1*ticks)
	if hold:
		glow.a=minf(0.3,glow.a+0.005*ticks)
		return
	if rising:
		var up:=minf(ticks,maxf(0,(0.6-glow.a)/0.03))
		glow.a+=up*0.03
		ticks-=up
		if glow.a>=0.599999: rising=false
	if not rising: glow.a=maxf(0,glow.a-0.01*ticks)
