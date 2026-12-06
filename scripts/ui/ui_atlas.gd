class_name UiAtlas
## Where the pieces of the menus' texture lie (textures/ui/ui_atlas.png).
## Written by tools/make_ui_textures.py: do not edit by hand.

const SIZE := Vector2(2048, 2048)
## Rows of the panel kept whole at its top and bottom; what lies between repeats.
const PANEL_TOP := 98
const PANEL_BOTTOM := 196

## In pixels.
const REGIONS := {
	"arrow": Rect2(991, 6, 440, 227),
	"button": Rect2(772, 992, 720, 192),
	"compass": Rect2(694, 6, 291, 300),
	"groove": Rect2(652, 1542, 640, 104),
	"hammer": Rect2(1437, 6, 152, 200),
	"harp": Rect2(1682, 1368, 93, 120),
	"header": Rect2(6, 992, 760, 196),
	"horn": Rect2(1424, 1542, 120, 80),
	"knob": Rect2(1221, 1368, 143, 144),
	"lute": Rect2(1781, 1368, 77, 120),
	"m_again": Rect2(701, 1194, 167, 168),
	"m_axe": Rect2(1733, 1194, 168, 168),
	"m_back": Rect2(527, 1194, 168, 168),
	"m_blank": Rect2(1560, 1194, 167, 168),
	"m_buy": Rect2(1217, 1194, 164, 168),
	"m_camera": Rect2(874, 1194, 163, 168),
	"m_controls": Rect2(1869, 992, 167, 168),
	"m_jump": Rect2(352, 1368, 167, 168),
	"m_lock": Rect2(1047, 1368, 168, 165),
	"m_map": Rect2(1387, 1194, 167, 168),
	"m_play": Rect2(353, 1194, 168, 168),
	"m_rune": Rect2(1695, 992, 168, 168),
	"m_settings": Rect2(6, 1194, 168, 168),
	"m_shield": Rect2(6, 1368, 167, 168),
	"m_ship": Rect2(180, 1194, 167, 168),
	"m_shop": Rect2(873, 1368, 168, 167),
	"m_slide": Rect2(525, 1368, 168, 168),
	"m_stick": Rect2(179, 1368, 167, 168),
	"m_swipe": Rect2(699, 1368, 168, 168),
	"m_update": Rect2(1043, 1194, 168, 168),
	"panel": Rect2(6, 6, 682, 980),
	"pause": Rect2(1498, 992, 191, 192),
	"raven_l": Rect2(1370, 1368, 150, 141),
	"raven_r": Rect2(1526, 1368, 150, 141),
	"selector": Rect2(6, 1542, 640, 119),
	"ship": Rect2(1595, 6, 200, 200),
	"speaker": Rect2(1298, 1542, 120, 97),
	"white": Rect2(2038, 2038, 6, 6),
}
