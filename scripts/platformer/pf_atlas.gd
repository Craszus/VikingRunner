class_name PfAtlas
## Where the pieces of the 2D sections' textures lie. Written by
## tools/make_pf_textures.py: do not edit by hand.

const SIZE := Vector2(4096, 2048)

## Surfaces that repeat (textures/pf/pf_tiles.png): [slice, metres a repeat].
const TILES := {
	"stone": [0, 5.0],
	"planks": [1, 4.0],
	"logs": [2, 4.0],
	"rock": [3, 5.0],
	"turf": [4, 4.0],
	"timber": [5, 4.0],
	"hull": [6, 5.0],
	"boards": [7, 3.0],
}

## Cut-outs (textures/pf/pf_atlas.png), in pixels.
const REGIONS := {
	"arch": Rect2(3528, 6, 288, 448),
	"arch_glow": Rect2(3234, 6, 288, 448),
	"banner": Rect2(1677, 772, 137, 400),
	"banner_grey": Rect2(1820, 772, 137, 400),
	"barrel": Rect2(631, 1226, 180, 256),
	"bat": Rect2(1074, 1863, 288, 48),
	"bench": Rect2(212, 1532, 448, 197),
	"bird": Rect2(780, 1863, 288, 48),
	"bough": Rect2(225, 1226, 400, 286),
	"boulders": Rect2(1660, 1226, 300, 220),
	"brazier": Rect2(2292, 1226, 256, 212),
	"chain": Rect2(2345, 6, 42, 512),
	"chest": Rect2(666, 1532, 256, 193),
	"cliff": Rect2(1624, 6, 351, 520),
	"cliff_fall": Rect2(1981, 6, 358, 520),
	"column": Rect2(380, 772, 137, 440),
	"crate": Rect2(817, 1226, 252, 256),
	"door": Rect2(6, 772, 255, 448),
	"door_glow": Rect2(3822, 6, 255, 448),
	"drop": Rect2(1436, 1863, 12, 24),
	"edge_beam": Rect2(6, 1863, 768, 69),
	"edge_bridge": Rect2(3118, 1532, 768, 122),
	"edge_moss": Rect2(1586, 1532, 768, 149),
	"edge_rail": Rect2(332, 1737, 768, 108),
	"edge_timber": Rect2(2910, 1737, 768, 95),
	"fade": Rect2(2628, 1532, 16, 128),
	"fern": Rect2(2912, 1532, 200, 126),
	"fire": Rect2(1963, 772, 362, 384),
	"flame": Rect2(1075, 1226, 144, 256),
	"frame": Rect2(1251, 772, 420, 405),
	"fur": Rect2(6, 1226, 213, 300),
	"gate": Rect2(267, 772, 107, 448),
	"glow": Rect2(2360, 1532, 128, 128),
	"grass": Rect2(3778, 1226, 172, 200),
	"hearth": Rect2(2960, 1226, 400, 201),
	"hearth_glow": Rect2(2554, 1226, 400, 201),
	"house": Rect2(733, 772, 512, 411),
	"ladder": Rect2(983, 6, 88, 560),
	"leaf": Rect2(1368, 1863, 32, 30),
	"longship": Rect2(1966, 1226, 320, 215),
	"mast": Rect2(6, 6, 701, 760),
	"mist": Rect2(2650, 1532, 256, 128),
	"niche": Rect2(2331, 772, 270, 380),
	"pillar": Rect2(848, 6, 129, 640),
	"pillar_glow": Rect2(713, 6, 129, 640),
	"post": Rect2(2491, 6, 96, 512),
	"prow": Rect2(1077, 6, 229, 560),
	"rigging": Rect2(2783, 772, 380, 380),
	"roots_hang": Rect2(523, 772, 204, 420),
	"rope": Rect2(2393, 6, 92, 512),
	"ropefence": Rect2(6, 1737, 320, 120),
	"rubble": Rect2(928, 1532, 320, 191),
	"runestone_a": Rect2(3316, 772, 141, 300),
	"runestone_a_glow": Rect2(3169, 772, 141, 300),
	"runestone_b": Rect2(3615, 772, 146, 300),
	"runestone_b_glow": Rect2(3463, 772, 146, 300),
	"runestone_c": Rect2(3906, 772, 133, 300),
	"runestone_c_glow": Rect2(3767, 772, 133, 300),
	"sea": Rect2(1106, 1737, 1024, 104),
	"shadow": Rect2(2494, 1532, 128, 128),
	"shield_a": Rect2(6, 1532, 200, 199),
	"shield_b": Rect2(3366, 1226, 200, 200),
	"shield_c": Rect2(3572, 1226, 200, 200),
	"spikes": Rect2(1280, 1532, 300, 157),
	"spruce_a": Rect2(2593, 6, 207, 460),
	"spruce_b": Rect2(2806, 6, 208, 460),
	"spruce_c": Rect2(3020, 6, 208, 460),
	"statue": Rect2(2607, 772, 170, 380),
	"stern": Rect2(1312, 6, 306, 560),
	"streak": Rect2(1254, 1532, 20, 160),
	"torch": Rect2(1511, 1226, 143, 220),
	"wave": Rect2(2136, 1737, 768, 95),
	"weapons": Rect2(1225, 1226, 280, 252),
	"white": Rect2(1406, 1863, 24, 24),
}


## A piece's place in the atlas, 0..1.
static func uv(name: String) -> Rect2:
	var r: Rect2 = REGIONS[name]
	return Rect2(r.position / SIZE, r.size / SIZE)


## Width over height.
static func aspect(name: String) -> float:
	var r: Rect2 = REGIONS[name]
	return r.size.x / r.size.y
