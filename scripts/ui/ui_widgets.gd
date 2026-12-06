class_name UiWidgets
## The menus' own controls, drawn from the atlas (see UiTheme): a slider in a
## bronze groove with a round shield as the knob, a carved two-position
## switch, and the three-position carved selector.

static var _glow: GradientTexture2D


## A soft round light, for what is chosen or open.
static func glow() -> Texture2D:
	if _glow == null:
		var g := Gradient.new()
		g.set_color(0, Color(1, 1, 1, 1))
		g.set_color(1, Color(1, 1, 1, 0))
		g.add_point(0.45, Color(1, 1, 1, 0.45))
		_glow = GradientTexture2D.new()
		_glow.gradient = g
		_glow.fill = GradientTexture2D.FILL_RADIAL
		_glow.fill_from = Vector2(0.5, 0.5)
		_glow.fill_to = Vector2(1.0, 0.5)
		_glow.width = 64
		_glow.height = 64
	return _glow


static func _amber(radius: float) -> StyleBoxFlat:
	var s := StyleBoxFlat.new()
	s.bg_color = Color(0.93, 0.56, 0.16)
	s.border_color = Color(1.0, 0.8, 0.36)
	s.border_width_top = 3
	s.set_corner_radius_all(int(radius))
	s.anti_aliasing_size = 1.0
	return s


## A bronze groove, lit amber up to a round shield you drag.
class Slide:
	extends Range

	const GROOVE := 42.0
	const KNOB := 62.0
	var _held := false
	var _fill: StyleBoxFlat = UiWidgets._amber(GROOVE * 0.25)

	func _init() -> void:
		custom_minimum_size = Vector2(120, KNOB)
		mouse_filter = Control.MOUSE_FILTER_STOP
		value_changed.connect(func(_v: float) -> void: queue_redraw())

	func _span() -> Vector2:
		return Vector2(KNOB * 0.5, size.x - KNOB * 0.5)

	func _gui_input(event: InputEvent) -> void:
		if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT:
			_held = event.pressed
			if _held:
				_take(event.position.x)
			accept_event()
		elif event is InputEventMouseMotion and _held:
			_take(event.position.x)
			accept_event()

	func _take(x: float) -> void:
		var span := _span()
		ratio = clampf((x - span.x) / maxf(span.y - span.x, 1.0), 0.0, 1.0)

	func _draw() -> void:
		var top := (size.y - GROOVE) * 0.5
		draw_style_box(UiTheme.groove_box(), Rect2(0, top, size.x, GROOVE))
		var span := _span()
		var x := lerpf(span.x, span.y, ratio)
		var inset := GROOVE * 0.5
		if x > inset + 6.0:
			draw_style_box(_fill, Rect2(inset, top + GROOVE * 0.3, x - inset, GROOVE * 0.4))
		draw_texture_rect(UiTheme.piece("knob"), Rect2(x - KNOB * 0.5, (size.y - KNOB) * 0.5, KNOB, KNOB), false)


## Words on the left, and on the right a short groove whose shield stands to
## the right (lit) when on, to the left (dark) when off.
class Toggle:
	extends BaseButton

	const GROOVE := Vector2(104.0, 40.0)
	const KNOB := 54.0
	var text := ""
	var font_size := 30
	var _fill: StyleBoxFlat = UiWidgets._amber(GROOVE.y * 0.25)

	func _init() -> void:
		toggle_mode = true
		focus_mode = Control.FOCUS_NONE
		custom_minimum_size = Vector2(0, 60)
		toggled.connect(func(_on: bool) -> void:
			Sound.play("click")
			queue_redraw())

	func _draw() -> void:
		var font := UiTheme.font()
		var room := size.x - GROOVE.x - 24.0
		var fs := UiTheme.fit_size(text, room, font_size)
		var y := size.y * 0.5 + font.get_ascent(fs) * 0.5 - font.get_descent(fs) * 0.5
		draw_string(font, Vector2(4, y + 3), text, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, Color(0, 0, 0, 0.55))
		draw_string(font, Vector2(4, y), text, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, UiTheme.TEXT)
		var box := Rect2(size.x - GROOVE.x - 6.0, (size.y - GROOVE.y) * 0.5, GROOVE.x, GROOVE.y)
		draw_style_box(UiTheme.groove_box(), box)
		var x := box.position.x + KNOB * 0.42
		if button_pressed:
			x = box.end.x - KNOB * 0.42
			var inset := GROOVE.y * 0.5
			draw_style_box(_fill, Rect2(box.position.x + inset, box.position.y + GROOVE.y * 0.3,
				x - box.position.x - inset, GROOVE.y * 0.4))
		draw_texture_rect(UiTheme.piece("knob"), Rect2(x - KNOB * 0.5, (size.y - KNOB) * 0.5, KNOB, KNOB), false,
			Color.WHITE if button_pressed else Color(0.72, 0.72, 0.76))


## A carved bar with three rune blocks: the chosen one glows, and its name
## under it is bright.
class Pick:
	extends Control

	signal chosen(index: int)

	## Where the three blocks stand across the painting, and how wide one is.
	const BLOCKS: Array[float] = [0.058, 0.433, 0.798]
	const BLOCK_WIDTH := 0.142
	const WIDTH := 430.0
	var options := PackedStringArray()
	var selected := 0

	func _init() -> void:
		custom_minimum_size = Vector2(WIDTH, 124)
		mouse_filter = Control.MOUSE_FILTER_STOP

	func _bar() -> Rect2:
		var region: Rect2 = UiAtlas.REGIONS.selector
		var w := minf(WIDTH, size.x)
		return Rect2((size.x - w) * 0.5, 0.0, w, w * region.size.y / region.size.x)

	func _gui_input(event: InputEvent) -> void:
		if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT and event.pressed:
			var bar := _bar()
			var index := clampi(int((event.position.x - bar.position.x) / bar.size.x * 3.0), 0, 2)
			accept_event()
			if index != selected:
				selected = index
				Sound.play("click")
				queue_redraw()
				chosen.emit(index)

	func _draw() -> void:
		var region: Rect2 = UiAtlas.REGIONS.selector
		var bar := _bar()
		var atlas := UiTheme.atlas()
		draw_texture_rect_region(atlas, bar, region, Color(0.66, 0.62, 0.6))
		var font := UiTheme.font()
		for i in 3:
			var centre := bar.position.x + (BLOCKS[i] + BLOCK_WIDTH * 0.5) * bar.size.x
			if i == selected:
				var g := bar.size.y * 1.5
				draw_texture_rect(UiWidgets.glow(), Rect2(centre - g * 0.5, bar.size.y * 0.5 - g * 0.5, g, g), false,
					Color(1.0, 0.7, 0.2, 0.95))
				var slice := Rect2(region.position.x + (BLOCKS[i] - 0.01) * region.size.x, region.position.y,
					(BLOCK_WIDTH + 0.02) * region.size.x, region.size.y)
				draw_texture_rect_region(atlas, Rect2(bar.position.x + (BLOCKS[i] - 0.01) * bar.size.x, bar.position.y,
					(BLOCK_WIDTH + 0.02) * bar.size.x, bar.size.y), slice, Color(1.5, 1.4, 1.2))
			if i < options.size():
				var fs := 28
				var wide := font.get_string_size(options[i], HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x
				# The outer names stand a little further out, so the middle one has room.
				var x := centre - wide * 0.5 + (i - 1) * bar.size.x * 0.03
				var y := bar.size.y + 6.0 + font.get_ascent(fs)
				draw_string(font, Vector2(x, y + 3), options[i], HORIZONTAL_ALIGNMENT_LEFT, -1, fs, Color(0, 0, 0, 0.5))
				draw_string(font, Vector2(x, y), options[i], HORIZONTAL_ALIGNMENT_LEFT, -1, fs,
					UiTheme.GOLD if i == selected else Color(0.86, 0.8, 0.74))
