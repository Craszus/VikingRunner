class_name UiAtlas
## Where the pieces of the menus' texture lie (textures/ui/ui_atlas.png).
## Written by tools/make_ui_textures.py: do not edit by hand.

## The atlas is drawn at this share of its size (it is painted at twice the menus' units).
const SCALE := 0.5
## Buttons, in atlas pixels: the room around a face for its shadow, the corner, the lip under the face.
const PAD := 28
const RADIUS := 54
const LIP := 14

## In pixels.
const REGIONS := {
	"axe": Rect2(364, 198, 106, 144),
	"b_disabled": Rect2(4, 4, 176, 190),
	"b_glass": Rect2(4, 198, 176, 176),
	"b_glass_down": Rect2(184, 198, 176, 176),
	"b_primary": Rect2(184, 4, 176, 190),
	"b_primary_down": Rect2(364, 4, 176, 190),
	"b_secondary": Rect2(544, 4, 176, 190),
	"b_secondary_down": Rect2(724, 4, 176, 190),
	"coin": Rect2(474, 198, 144, 144),
	"controls": Rect2(622, 198, 123, 144),
	"dot": Rect2(224, 526, 96, 96),
	"g_again": Rect2(324, 526, 96, 96),
	"g_back": Rect2(424, 526, 96, 96),
	"g_down": Rect2(524, 526, 96, 96),
	"g_pause": Rect2(624, 526, 96, 96),
	"g_play": Rect2(724, 526, 96, 96),
	"g_rune": Rect2(824, 526, 96, 96),
	"g_swipe": Rect2(924, 526, 96, 96),
	"g_up": Rect2(4, 638, 96, 96),
	"g_update": Rect2(104, 638, 96, 96),
	"gear": Rect2(749, 198, 144, 144),
	"heart": Rect2(665, 378, 144, 123),
	"knob": Rect2(4, 526, 108, 108),
	"lock": Rect2(897, 198, 107, 144),
	"pill": Rect2(116, 526, 104, 104),
	"record": Rect2(4, 378, 130, 144),
	"rune": Rect2(138, 378, 115, 144),
	"shield": Rect2(517, 378, 144, 143),
	"ship": Rect2(257, 378, 126, 144),
	"shop": Rect2(813, 378, 144, 121),
	"stick": Rect2(387, 378, 126, 144),
}
