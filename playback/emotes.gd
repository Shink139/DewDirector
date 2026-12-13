extends RefCounted
## TileSheets/emotes: 16px cells, four frames per ID. Row zero is the bubble transition.
const NAMES:={4:"空罐",8:"疑问",12:"生气",16:"惊叹",20:"爱心",24:"睡觉",28:"难过",32:"开心",36:"叉号",40:"省略号",44:"未使用",48:"未使用",52:"游戏",56:"音符",60:"脸红"}
const EDGE_MS:=20.0
const FRAME_MS:=250.0
const DURATION:=8*EDGE_MS+4*FRAME_MS

static func valid(args: PackedStringArray) -> bool:
	return args.size() in [1,2] and args[0].is_valid_int() and NAMES.has(int(args[0])) and (args.size()==1 or args[1].to_lower() in ["true","false"])

static func frame(code: int,ms: float) -> int:
	if ms<0 or ms>=DURATION or not NAMES.has(code): return -1
	if ms<4*EDGE_MS: return floori(ms/EDGE_MS)
	if ms<DURATION-4*EDGE_MS: return code+floori((ms-4*EDGE_MS)/FRAME_MS)
	return 3-floori((ms-(DURATION-4*EDGE_MS))/EDGE_MS)

static func region(index: int) -> Rect2:
	return Rect2(index%4*16,floori(index/4.0)*16,16,16)

static func icon(sheet: Texture2D,index: int) -> AtlasTexture:
	if sheet==null: return null
	var part:=AtlasTexture.new()
	part.atlas=sheet
	part.region=region(index)
	return part
