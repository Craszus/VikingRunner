class_name UiTheme
## One look for every menu and the HUD: dark wood panels, warm gold accents.

const GOLD := Color(0.98, 0.76, 0.28)
const PANEL := Color(0.11, 0.09, 0.08, 0.88)
const BUTTON := Color(0.27, 0.2, 0.15)
const BUTTON_HOVER := Color(0.36, 0.27, 0.19)
const BUTTON_PRESSED := Color(0.2, 0.15, 0.11)
const TEXT := Color(0.96, 0.93, 0.87)
const DIM := Color(0.75, 0.7, 0.62)
const DANGER := Color(0.85, 0.22, 0.18)

static var _theme: Theme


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


static func get_theme() -> Theme:
	if _theme != null:
		return _theme
	var t := Theme.new()
	t.default_font_size = 30
	t.set_color("font_color", "Label", TEXT)
	t.set_color("font_outline_color", "Label", Color(0, 0, 0, 0.6))
	t.set_constant("outline_size", "Label", 6)

	t.set_stylebox("normal", "Button", box(BUTTON, 14, GOLD.darkened(0.45)))
	t.set_stylebox("hover", "Button", box(BUTTON_HOVER, 14, GOLD.darkened(0.2)))
	t.set_stylebox("pressed", "Button", box(BUTTON_PRESSED, 14, GOLD))
	t.set_stylebox("focus", "Button", StyleBoxEmpty.new())
	t.set_stylebox("disabled", "Button", box(BUTTON.darkened(0.4), 14))
	for state in ["font_color", "font_hover_color", "font_pressed_color", "font_focus_color"]:
		t.set_color(state, "Button", TEXT)
	t.set_color("font_pressed_color", "Button", GOLD)
	t.set_font_size("font_size", "Button", 32)

	t.set_stylebox("panel", "PanelContainer", box(PANEL, 22, GOLD.darkened(0.55), 36))

	t.set_stylebox("slider", "HSlider", box(Color(0, 0, 0, 0.5), 6, Color.TRANSPARENT, 4))
	t.set_stylebox("grabber_area", "HSlider", box(GOLD.darkened(0.2), 6, Color.TRANSPARENT, 4))
	t.set_stylebox("grabber_area_highlight", "HSlider", box(GOLD, 6, Color.TRANSPARENT, 4))
	t.set_icon("grabber", "HSlider", _dot(GOLD, 34))
	t.set_icon("grabber_highlight", "HSlider", _dot(GOLD.lightened(0.3), 34))

	t.set_color("font_color", "CheckButton", TEXT)
	t.set_color("font_hover_color", "CheckButton", TEXT)
	t.set_color("font_pressed_color", "CheckButton", TEXT)
	t.set_font_size("font_size", "CheckButton", 30)
	for state in ["normal", "hover", "pressed", "focus", "hover_pressed"]:
		t.set_stylebox(state, "CheckButton", StyleBoxEmpty.new())
	t.set_icon("checked", "CheckButton", _switch(true))
	t.set_icon("unchecked", "CheckButton", _switch(false))
	_theme = t
	return t


## A round grabber, drawn in code (no image files in phase 1).
static func _dot(color: Color, size: int) -> ImageTexture:
	var img := Image.create(size, size, false, Image.FORMAT_RGBA8)
	var r := size * 0.5
	for y in size:
		for x in size:
			var d := Vector2(x + 0.5 - r, y + 0.5 - r).length()
			img.set_pixel(x, y, Color(color, clampf(r - d, 0.0, 1.0)))
	return ImageTexture.create_from_image(img)


static func _switch(on: bool) -> ImageTexture:
	var w := 76
	var h := 40
	var img := Image.create(w, h, false, Image.FORMAT_RGBA8)
	var track := GOLD.darkened(0.15) if on else Color(0.35, 0.32, 0.3)
	var r := h * 0.5
	var knob_x := w - r if on else r
	for y in h:
		for x in w:
			var p := Vector2(x + 0.5, y + 0.5)
			var cx := clampf(p.x, r, w - r)
			var d := p.distance_to(Vector2(cx, r))
			var c := Color(track, clampf(r - d, 0.0, 1.0))
			var k := p.distance_to(Vector2(knob_x, r))
			if k < r - 3.0:
				c = c.blend(Color(TEXT, clampf(r - 4.0 - k, 0.0, 1.0)))
			img.set_pixel(x, y, c)
	return ImageTexture.create_from_image(img)


static func title(text: String, size := 64) -> Label:
	var l := Label.new()
	l.text = text
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	l.add_theme_font_size_override("font_size", size)
	l.add_theme_color_override("font_color", GOLD)
	l.add_theme_constant_override("outline_size", 12)
	return l


static func label(text: String, size := 30, color := TEXT) -> Label:
	var l := Label.new()
	l.text = text
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	l.add_theme_font_size_override("font_size", size)
	l.add_theme_color_override("font_color", color)
	return l


static func button(text: String, action: Callable, primary := false) -> Button:
	var b := Button.new()
	b.text = text
	b.custom_minimum_size = Vector2(0, 88 if primary else 76)
	if primary:
		b.add_theme_stylebox_override("normal", box(GOLD.darkened(0.1), 14, GOLD.lightened(0.2)))
		b.add_theme_stylebox_override("hover", box(GOLD, 14, GOLD.lightened(0.4)))
		b.add_theme_stylebox_override("pressed", box(GOLD.darkened(0.3), 14, GOLD))
		for state in ["font_color", "font_hover_color", "font_pressed_color", "font_focus_color"]:
			b.add_theme_color_override(state, Color(0.15, 0.1, 0.05))
		b.add_theme_font_size_override("font_size", 40)
	b.pressed.connect(func() -> void: Sound.play("click"))
	b.pressed.connect(action)
	return b
