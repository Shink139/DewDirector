extends RefCounted
## Calibration for 1.6.15. Preview uses continuous time at a nominal 60 updates/sec.
const GAME_TILE:=64.0
const TILE:=16.0
const HZ:=60.0
const BASE_SPEED:=2
const TURN_MS:=500.0
const PREVIEW_HOLD_SECONDS:=0.25
const NPC_INTERVAL:=175.0
const SPEED_OFFSET:=-25.0
const FARMER_INTERVAL:=200.0
const FARMER_WALK:=[[13,12,14,12],[7,6,8,6],[1,0,2,0],[7,6,8,6]]
const NPC_DIRS:=[8,4,0,12]
const FARMER_DIRS:=[12,6,0,6]
const RATES:=[0.5,1.0,2.0,4.0]

static func speed_value(farmer: bool,value: int) -> int:
	return maxi(BASE_SPEED,value) if farmer else value

static func px_per_ms(speed: int) -> float:
	return speed*HZ*TILE/GAME_TILE/1000.0

static func walk(farmer: bool,profile: Dictionary,direction: int,speed: int) -> Dictionary:
	var dirs: Array=profile.get("dirs",FARMER_DIRS if farmer else NPC_DIRS)
	var base:=int(dirs[direction])
	var frames: Array=FARMER_WALK[direction] if farmer else [base,base+1,base+2,base+3]
	var custom=profile.get("walk_frames",[])
	if custom is Array and custom.size()==4 and custom[direction] is Array and not custom[direction].is_empty():
		frames=custom[direction]
	var ms:=FARMER_INTERVAL if farmer else NPC_INTERVAL+(speed-BASE_SPEED)*SPEED_OFFSET
	return {"frames":frames,"ms":maxf(1000.0/HZ,float(profile.get("walk_ms",ms))),
		"flip":direction==3 and profile.get("flip_left",farmer)}

static func truth(t: Array,k: int,default_value:=false) -> bool:
	return str(t[k].v).to_lower()=="true" if k<t.size() else default_value

static func animation(t: Array) -> Dictionary:
	if t.size()<6 or not str(t[4].v).is_valid_int() or int(t[4].v)<=0: return {}
	for k in [2,3]:
		if str(t[k].v).to_lower() not in ["true","false"]: return {}
	var frames: Array=[]
	for k in range(5,t.size()):
		if not str(t[k].v).is_valid_int() or int(t[k].v)<0: return {}
		frames.append(int(t[k].v))
	return {"frames":frames,"ms":float(t[4].v),"flip":truth(t,2),"loop":truth(t,3)}

static func parse_dir(raw: String) -> int:
	if raw.is_valid_int() and int(raw) in [0,1,2,3]: return int(raw)
	return ["up","right","down","left"].find(raw.to_lower())
