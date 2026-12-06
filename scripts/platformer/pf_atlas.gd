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
	"arch": Rect2(6, 780, 288, 448),
	"arch_glow": Rect2(3719, 6, 288, 448),
	"banner": Rect2(1660, 780, 137, 400),
	"banner_grey": Rect2(1803, 780, 137, 400),
	"barrel": Rect2(6, 1234, 180, 256),
	"bench": Rect2(3126, 1234, 448, 197),
	"bough": Rect2(2314, 780, 512, 366),
	"brazier": Rect2(1256, 1234, 256, 212),
	"bush": Rect2(600, 1234, 215, 256),
	"chain": Rect2(1490, 6, 42, 512),
	"chest": Rect2(3580, 1234, 256, 193),
	"cliff": Rect2(690, 6, 432, 640),
	"column": Rect2(1738, 6, 159, 512),
	"crate": Rect2(192, 1234, 252, 256),
	"door": Rect2(561, 780, 255, 448),
	"door_glow": Rect2(300, 780, 255, 448),
	"edge_beam": Rect2(2328, 1689, 768, 69),
	"edge_bridge": Rect2(3024, 1496, 768, 122),
	"edge_grass": Rect2(1492, 1496, 768, 137),
	"edge_moss": Rect2(718, 1496, 768, 149),
	"edge_rail": Rect2(780, 1689, 768, 108),
	"edge_timber": Rect2(1554, 1689, 768, 95),
	"edge_turfroof": Rect2(6, 1689, 768, 117),
	"fade": Rect2(2534, 1496, 16, 128),
	"fern": Rect2(2818, 1496, 200, 126),
	"fire": Rect2(1946, 780, 362, 384),
	"flame": Rect2(450, 1234, 144, 256),
	"frame": Rect2(2877, 6, 512, 494),
	"fur": Rect2(3708, 780, 213, 300),
	"gate": Rect2(1029, 780, 107, 448),
	"glow": Rect2(2266, 1496, 128, 128),
	"grass": Rect2(2742, 1234, 172, 200),
	"hearth": Rect2(1924, 1234, 400, 201),
	"hearth_glow": Rect2(1518, 1234, 400, 201),
	"house": Rect2(1142, 780, 512, 411),
	"ladder": Rect2(1396, 6, 88, 560),
	"mist": Rect2(2556, 1496, 256, 128),
	"mossbranch": Rect2(6, 1496, 400, 187),
	"niche": Rect2(3395, 6, 318, 448),
	"pillar": Rect2(555, 6, 129, 640),
	"pillar_glow": Rect2(420, 6, 129, 640),
	"pine_a": Rect2(2421, 6, 218, 512),
	"pine_b": Rect2(2645, 6, 226, 512),
	"post": Rect2(1636, 6, 96, 512),
	"prow": Rect2(1128, 6, 262, 640),
	"rigging": Rect2(1903, 6, 512, 512),
	"rope": Rect2(1538, 6, 92, 512),
	"runestone_a": Rect2(2979, 780, 141, 300),
	"runestone_a_glow": Rect2(2832, 780, 141, 300),
	"runestone_b": Rect2(3278, 780, 146, 300),
	"runestone_b_glow": Rect2(3126, 780, 146, 300),
	"runestone_c": Rect2(3569, 780, 133, 300),
	"runestone_c_glow": Rect2(3430, 780, 133, 300),
	"sail": Rect2(6, 6, 408, 768),
	"shadow": Rect2(2400, 1496, 128, 128),
	"shield_a": Rect2(2920, 1234, 200, 199),
	"shield_b": Rect2(2330, 1234, 200, 200),
	"shield_c": Rect2(2536, 1234, 200, 200),
	"spikes": Rect2(412, 1496, 300, 157),
	"statue": Rect2(822, 780, 201, 448),
	"torch": Rect2(1107, 1234, 143, 220),
	"weapons": Rect2(821, 1234, 280, 252),
	"white": Rect2(3102, 1689, 24, 24),
}


## A piece's place in the atlas, 0..1.
static func uv(name: String) -> Rect2:
	var r: Rect2 = REGIONS[name]
	return Rect2(r.position / SIZE, r.size / SIZE)


## Width over height.
static func aspect(name: String) -> float:
	var r: Rect2 = REGIONS[name]
	return r.size.x / r.size.y
