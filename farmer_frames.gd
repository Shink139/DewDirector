extends RefCounted
## Frame numbers index a precomposited sheet in game order. Each list is
## [facing up, sideways, facing down]. Sideways sequences can be mirrored.
const GROUPS = {
	"行走":[[12,13,12,14],[6,7,6,8],[0,1,0,2]],
	"跑步":[[12,13,22,13,12,14,23,14],[6,20,11,6,21,17],[0,1,18,1,0,2,19,2]],
	"收获":[[62,63,64,65],[58,59,60,61],[54,55,56,57]],
	"挥动镰刀":[[36,37,38,39,40,41],[30,31,32,33,34,35],[24,25,26,27,28,29]],
	"浇水":[[62,63,46],[58,59,45],[54,55,25]],
	"弹弓":[[44],[43],[42]],
	"进食":[[],[],[84,85,86,87,88,87,88,87]],
	"喝饮料":[[],[],[90,91,92,93,92,93,92,93,91,90]],
	"泳装行走":[[120,121,120,122],[114,115,114,116],[108,109,108,110]]
}
static func sequence(action: String, direction: int) -> Array:
	return GROUPS[action][1 if direction==3 else direction]
static func matches(frame: int,direction: int) -> bool:
	for action in GROUPS:
		if frame in sequence(action,direction):
			return true
	return false

