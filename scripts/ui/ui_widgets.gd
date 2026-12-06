class_name UiWidgets
## The menus' own controls in the glass look (see UiTheme): a slider with a
## gold fill and a white knob, a two-position switch, a row of choices where
## the chosen one is a gold pill, a thin gold rule under headings and a
## progress bar.

static var _glow: GradientTexture2D
static var _boxes := {}


## A soft round light, for what is chosen.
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


## A fully rounded bar of one colour, with an optional rim (kept, not rebuilt).
static func bar(color: Color, rim := Color.TRANSPARENT) -> StyleBoxFlat:
	var key := [color, rim]
	if not _boxes.has(key):
		var s := StyleBoxFlat.new()
		s.bg_color = color
		s.set_corner_radius_all(64)
		s.corner_detail = 10
		s.anti_aliasing_size = 0.8
		if rim.a > 0.0:
			s.border_color = rim
			s.set_border_width_all(2)
		_boxes[key] = s
	return _boxes[key]


static func groove() -> StyleBoxFlat:
	return bar(Color(0.024, 0.055, 0.11, 0.86), Color(1, 1, 1, 0.2))


## A dark groove, gold up to a white knob you drag.
class Slide:
	extends Range

	const GROOVE := 14.0
	const KNOB := 38.0
	var _held := false

	func _init() -> void:
		custom_minimum_size = Vector2(120, 44)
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
		var span := _span()
		draw_style_box(UiWidgets.groove(), Rect2(span.x - GROOVE * 0.5, top, span.y - span.x + GROOVE, GROOVE))
		var x := lerpf(span.x, span.y, ratio)
		draw_style_box(UiWidgets.bar(Color(1.0, 0.76, 0.25)), Rect2(span.x - GROOVE * 0.5, top, x - span.x + GROOVE, GROOVE))
		# (The knob's picture has room for its shadow around it.)
		var knob := UiTheme.piece("knob")
		var k := KNOB / 76.0
		draw_texture_rect(knob, Rect2(x - 54.0 * k, size.y * 0.5 - 50.0 * k, 108.0 * k, 108.0 * k), false)


## Words on the left, and on the right a switch: green with the knob to the
## right when on, dark with it to the left when off.
class Toggle:
	extends BaseButton

	const SWITCH := Vector2(88.0, 46.0)
	var text := ""
	var font_size := 29

	func _init() -> void:
		toggle_mode = true
		focus_mode = Control.FOCUS_NONE
		custom_minimum_size = Vector2(0, 60)
		toggled.connect(func(_on: bool) -> void:
			Sound.play("click")
			queue_redraw())

	func _draw() -> void:
		var font := UiTheme.font()
		var room := size.x - SWITCH.x - 20.0
		var fs := UiTheme.fit_size(text, room, font_size, font)
		var y := size.y * 0.5 + font.get_ascent(fs) * 0.5 - font.get_descent(fs) * 0.5
		draw_string(font, Vector2(0, y + 2), text, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, Color(UiTheme.INK, 0.5))
		draw_string(font, Vector2(0, y), text, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, UiTheme.TEXT)
		var box := Rect2(size.x - SWITCH.x, (size.y - SWITCH.y) * 0.5, SWITCH.x, SWITCH.y)
		draw_style_box(UiWidgets.bar(Color(0.2, 0.74, 0.47), Color(1, 1, 1, 0.32)) if button_pressed
			else UiWidgets.bar(Color(0.14, 0.18, 0.26, 0.92), Color(1, 1, 1, 0.24)), box)
		var k := (SWITCH.y - 10.0) / 72.0
		var x := box.end.x - SWITCH.y * 0.5 if button_pressed else box.position.x + SWITCH.y * 0.5
		draw_texture_rect(UiTheme.piece("dot"), Rect2(x - 48.0 * k, size.y * 0.5 - 45.0 * k, 96.0 * k, 96.0 * k), false)


## A dark groove with the choices side by side: the chosen one is a gold pill.
class Pick:
	extends Control

	signal chosen(index: int)

	const HEIGHT := 59.0
	var options := PackedStringArray()
	var selected := 0
	var _pill: UiSliceBox

	func _init() -> void:
		custom_minimum_size = Vector2(240, HEIGHT)
		mouse_filter = Control.MOUSE_FILTER_STOP
		_pill = UiSliceBox.make("pill", Vector4(50, 50, 50, 50))

	func _gui_input(event: InputEvent) -> void:
		if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT and event.pressed:
			var count := maxi(options.size(), 1)
			var index := clampi(int(event.position.x / size.x * count), 0, count - 1)
			accept_event()
			if index != selected:
				selected = index
				Sound.play("click")
				queue_redraw()
				chosen.emit(index)

	func _draw() -> void:
		draw_style_box(UiWidgets.groove(), Rect2(Vector2.ZERO, size))
		var count := maxi(options.size(), 1)
		var cell := size.x / count
		for i in options.size():
			var on := i == selected
			if on:
				draw_style_box(_pill, Rect2(cell * i + 4.0, 4.0, cell - 8.0, size.y - 8.0))
			var font := UiTheme.black() if on else UiTheme.font()
			var fs := 27 if on else 26
			var wide := font.get_string_size(options[i], HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x
			var at := Vector2(cell * (i + 0.5) - wide * 0.5, size.y * 0.5 + font.get_ascent(fs) * 0.5 - font.get_descent(fs) * 0.5)
			if on:
				draw_string_outline(font, at, options[i], HORIZONTAL_ALIGNMENT_LEFT, -1, fs, 4, Color(0.43, 0.2, 0.0))
			draw_string(font, at, options[i], HORIZONTAL_ALIGNMENT_LEFT, -1, fs, UiTheme.TEXT if on else Color(0.75, 0.81, 0.89))


## A thin gold line with a diamond in the middle, under a heading.
class Rule:
	extends Control

	func _init() -> void:
		custom_minimum_size = Vector2(0, 16)
		mouse_filter = Control.MOUSE_FILTER_IGNORE

	func _draw() -> void:
		var gold := Color(1.0, 0.82, 0.38, 0.8)
		var half := minf(140.0, size.x * 0.5 - 20.0)
		var centre := size * 0.5
		draw_line(centre - Vector2(half, 0), centre - Vector2(17, 0), gold, 2.0, true)
		draw_line(centre + Vector2(17, 0), centre + Vector2(half, 0), gold, 2.0, true)
		for pair: Array in [[0.0, 7.0], [-half, 3.5], [half, 3.5]]:
			var c := centre + Vector2(pair[0], 0)
			var r: float = pair[1]
			draw_colored_polygon(PackedVector2Array([c - Vector2(r, 0), c - Vector2(0, r), c + Vector2(r, 0), c + Vector2(0, r)]), gold)


## How far towards something: a dark groove filled from the left.
class Progress:
	extends Control

	var share := 0.0
	var color := Color(0.4, 0.9, 1.0)

	func _init() -> void:
		custom_minimum_size = Vector2(40, 10)
		mouse_filter = Control.MOUSE_FILTER_IGNORE

	func _draw() -> void:
		draw_style_box(UiWidgets.bar(Color(0.024, 0.055, 0.11, 0.9)), Rect2(Vector2.ZERO, size))
		if share > 0.0:
			draw_style_box(UiWidgets.bar(color), Rect2(0, 0, maxf(size.y, size.x * clampf(share, 0.0, 1.0)), size.y))
