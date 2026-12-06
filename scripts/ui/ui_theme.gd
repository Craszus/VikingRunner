class_name UiTheme
## One look for every menu and the HUD (docs/references/ui_*.jpg): wooden
## plank panels with iron rune strips, a carved header board, rope-wrapped
## button bars with bronze medallions, and gold carved letters.
##
## Everything is drawn from one painted atlas (textures/ui/ui_atlas.png, made
## by tools/make_ui_textures.py; UiAtlas says where each piece lies) and one
## font (fonts/viking_carve.fnt, made by tools/make_ui_font.py). The pieces
## are nine-slices (UiSliceBox), so panels and buttons take any size.

## The font's letters are painted gold: a colour here tints that gold.
const GOLD := Color(1.0, 1.0, 1.0)
const TEXT := Color(1.0, 0.97, 0.9)
const DIM := Color(0.88, 0.83, 0.76)
const DANGER := Color(0.85, 0.22, 0.18)
const CARVED := Color(0.42, 0.25, 0.13) ## letters cut into wood
const INK := Color(0.45, 0.27, 0.14) ## letters on parchment
const PANEL := Color(0.11, 0.09, 0.08, 0.88)
const OFF := Color(0.74, 0.72, 0.72) ## what cannot be used

const BUTTON_HEIGHT := 84.0
const PRIMARY_HEIGHT := 94.0
const BAR_SHRINK := 7.0 ## the bar of a button is this much lower than its medallion, top and bottom

static var _theme: Theme
static var _atlas: Texture2D
static var _font: Font
static var _pieces := {}
static var _boxes := {}


static func atlas() -> Texture2D:
	if _atlas == null:
		_atlas = load("res://textures/ui/ui_atlas.png")
	return _atlas


## A piece of the atlas as a texture of its own.
static func piece(name: String) -> AtlasTexture:
	if not _pieces.has(name):
		var t := AtlasTexture.new()
		t.atlas = atlas()
		t.region = UiAtlas.REGIONS[name]
		_pieces[name] = t
	return _pieces[name]


static func font() -> Font:
	if _font == null:
		var f: FontFile = load("res://fonts/viking_carve.fnt")
		# Anything the carved font has no letter for is drawn with the engine's own.
		f.fallbacks = [ThemeDB.fallback_font]
		_font = f
	return _font


## The largest size up to `size` at which `text` is no wider than `width`.
static func fit_size(text: String, width: float, size: int) -> int:
	var wide := font().get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, size).x
	return size if wide <= width else maxi(12, floori(size * width / wide))


## How far in from each edge the screen is free of notches and rounded
## corners, in the units the menus are laid out in: left, top, right, bottom.
static func safe_insets(viewport: Viewport) -> Vector4:
	if viewport == null or not OS.has_feature("mobile"):
		return Vector4.ZERO
	var safe := DisplayServer.get_display_safe_area()
	var window := Vector2(DisplayServer.window_get_size())
	if safe.size.x <= 0 or window.x <= 0.0 or window.y <= 0.0:
		return Vector4.ZERO
	var k := viewport.get_visible_rect().size / window
	return Vector4(maxf(safe.position.x, 0.0) * k.x, maxf(safe.position.y, 0.0) * k.y,
		maxf(window.x - safe.end.x, 0.0) * k.x, maxf(window.y - safe.end.y, 0.0) * k.y)


## A plain rounded box (the HUD's small plates).
static func box(color: Color, radius := 14, border := Color.TRANSPARENT, pad := 18) -> StyleBoxFlat:
	var s := StyleBoxFlat.new()
	s.bg_color = color
	s.set_corner_radius_all(radius)
	if border.a > 0.0:
		s.border_color = border
		s.set_border_width_all(3)
	s.content_margin_left = pad
	s.content_margin_right = pad
	s.content_margin_top = pad * 0.6
	s.content_margin_bottom = pad * 0.6
	return s


## The wooden plank panel: iron rune strips down the sides, an iron band
## along the bottom. Its planks repeat downwards, so it can be any height.
static func panel_box() -> UiSliceBox:
	if not _boxes.has("panel"):
		var s := UiSliceBox.make("panel", Vector4(84, UiAtlas.PANEL_TOP, 84, UiAtlas.PANEL_BOTTOM), 0.74)
		s.tile_v = true
		s.tile_h = true
		s.modulate = Color(0.93, 0.89, 0.87)
		_boxes["panel"] = s.pad(76, 46, 76, 90)
	return _boxes["panel"]


## The carved header board with its two iron bands.
static func header_box() -> UiSliceBox:
	if not _boxes.has("header"):
		var s := UiSliceBox.make("header", Vector4(190, 0, 190, 0))
		s.fit_height = true
		_boxes["header"] = s
	return _boxes["header"]


## The dark bar wrapped in rope that buttons are.
static func bar_box() -> UiSliceBox:
	if not _boxes.has("bar"):
		var s := UiSliceBox.make("button", Vector4(110, 0, 110, 0))
		s.fit_height = true
		s.shrink = BAR_SHRINK
		_boxes["bar"] = s
	return _boxes["bar"]


## The bronze groove of sliders and switches.
static func groove_box() -> UiSliceBox:
	if not _boxes.has("groove"):
		var s := UiSliceBox.make("groove", Vector4(96, 0, 96, 0))
		s.fit_height = true
		_boxes["groove"] = s
	return _boxes["groove"]


static func get_theme() -> Theme:
	if _theme != null:
		return _theme
	var t := Theme.new()
	t.default_font = font()
	t.default_font_size = 30
	t.set_color("font_color", "Label", TEXT)
	t.set_color("font_shadow_color", "Label", Color(0, 0, 0, 0.55))
	t.set_constant("shadow_offset_x", "Label", 0)
	t.set_constant("shadow_offset_y", "Label", 3)

	var bar := bar_box()
	t.set_stylebox("normal", "Button", bar)
	t.set_stylebox("hover", "Button", bar.tinted(Color(1.14, 1.12, 1.08)))
	t.set_stylebox("pressed", "Button", bar.tinted(Color(0.78, 0.74, 0.7)))
	t.set_stylebox("disabled", "Button", bar.tinted(Color(0.62, 0.62, 0.64, 0.9)))
	t.set_stylebox("focus", "Button", StyleBoxEmpty.new())
	for state in ["font_color", "font_hover_color", "font_focus_color", "font_hover_pressed_color"]:
		t.set_color(state, "Button", GOLD)
	t.set_color("font_pressed_color", "Button", Color(0.86, 0.8, 0.72))
	t.set_color("font_disabled_color", "Button", OFF)
	t.set_font_size("font_size", "Button", 44)

	t.set_stylebox("panel", "PanelContainer", panel_box())
	var none := StyleBoxEmpty.new()
	t.set_stylebox("panel", "ScrollContainer", none)
	_theme = t
	return t


## A soft round dot, drawn in code (the HUD's hearts and rune marks).
static func _dot(color: Color, size: int) -> ImageTexture:
	var img := Image.create(size, size, false, Image.FORMAT_RGBA8)
	var r := size * 0.5
	for y in size:
		for x in size:
			var d := Vector2(x + 0.5 - r, y + 0.5 - r).length()
			img.set_pixel(x, y, Color(color, clampf(r - d, 0.0, 1.0)))
	return ImageTexture.create_from_image(img)


## Letters cut into the header board: dark, with the light catching the lower edge.
static func carved(text: String, size := 64) -> Label:
	var l := Label.new()
	l.text = text
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	l.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	l.add_theme_font_size_override("font_size", size)
	l.add_theme_color_override("font_color", CARVED)
	l.add_theme_color_override("font_shadow_color", Color(1.0, 0.9, 0.7, 0.4))
	l.add_theme_constant_override("shadow_offset_y", 2)
	return l


## A big gold heading inside a panel.
static func title(text: String, size := 64) -> Label:
	var l := label(text, size, GOLD)
	l.add_theme_constant_override("shadow_offset_y", 4)
	return l


static func label(text: String, size := 30, color := TEXT) -> Label:
	var l := Label.new()
	l.text = text
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	l.add_theme_font_size_override("font_size", size)
	l.add_theme_color_override("font_color", color)
	return l


## A picture from the atlas at a size of its own.
static func icon(name: String, size: Vector2) -> TextureRect:
	var r := TextureRect.new()
	r.texture = piece(name)
	r.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	r.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	r.custom_minimum_size = size
	r.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return r


## A rope-wrapped bar with a bronze medallion on its left (`medal`: a piece
## of the atlas, "m_..."; "" for none) and gold carved letters.
static func button(text: String, action: Callable, medal := "", primary := false) -> Button:
	var b := Button.new()
	b.text = text
	b.pressed.connect(func() -> void: Sound.play("click"))
	b.pressed.connect(action)
	dress(b, medal, primary)
	return b


static func _fit_text(b: Button) -> void:
	var s := b.get_theme_stylebox("normal")
	var size := fit_size(b.text, b.size.x - s.content_margin_left - s.content_margin_right - 10.0, b.get_meta("base_size", 36))
	if b.get_theme_font_size("font_size") != size:
		b.add_theme_font_size_override("font_size", size)


## Gives a button (also one made elsewhere, as the updater's) the look.
static func dress(b: Button, medal := "", primary := false) -> void:
	var height := PRIMARY_HEIGHT if primary else BUTTON_HEIGHT
	b.custom_minimum_size = Vector2(0, height)
	b.focus_mode = Control.FOCUS_NONE
	b.clip_text = true
	if not b.has_meta("base_size"):
		b.set_meta("base_size", 50 if primary else 44)
	# The words are made smaller if they would not fit on the bar.
	if not b.has_meta("fits"):
		b.set_meta("fits", true)
		b.resized.connect(_fit_text.bind(b))
		b.tree_entered.connect(_fit_text.bind(b))
	var left := height * 0.38
	if medal != "":
		left = height + 2.0
		var old := b.get_node_or_null("Medal")
		if old != null:
			old.free()
		var m := TextureRect.new()
		m.name = "Medal"
		m.texture = piece(medal)
		m.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		m.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		m.mouse_filter = Control.MOUSE_FILTER_IGNORE
		# A little larger than the bar, as in the reference.
		var d := height + 4.0
		m.set_anchors_preset(Control.PRESET_CENTER_LEFT)
		m.offset_left = -4.0
		m.offset_right = d - 4.0
		m.offset_top = -d * 0.5
		m.offset_bottom = d * 0.5
		b.add_child(m)
	for state in ["normal", "hover", "pressed", "disabled"]:
		var s: UiSliceBox = get_theme().get_stylebox(state, "Button")
		var own := s.tinted(s.modulate * (Color(1.12, 1.06, 0.96) if primary and state == "normal" else Color.WHITE))
		own.pad(left, 6, height * 0.4, 8)
		b.add_theme_stylebox_override(state, own)
