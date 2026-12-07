class_name Hud
extends CanvasLayer
## In-run display, on small glass plates (see UiTheme): distance and coins top
## left, pause top right, the troll warning in the middle, and the hearts,
## runes and titles of the 2D sections.

signal pause_pressed

var _root := Control.new()
var _stats := VBoxContainer.new()
var _distance := Label.new()
var _coins := Label.new()
var _fps := Label.new()
var _pause := Button.new()
var _warning := PanelContainer.new()
var _room := Label.new()
var _countdown := Label.new()
var _platform := HBoxContainer.new() ## hearts and runes in the 2D sections
var _hearts: Array[TextureRect] = []
var _runes := Label.new()
var _hint := Label.new()


func _ready() -> void:
	_root.theme = UiTheme.get_theme()
	_root.set_anchors_preset(Control.PRESET_FULL_RECT)
	_root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_root)

	# Top left, small glass plates: the distance and the coins, and under
	# them (in the 2D sections) the hearts and the level's runes.
	_stats.add_theme_constant_override("separation", 10)
	_stats.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_root.add_child(_stats)
	var run_row := HBoxContainer.new()
	run_row.add_theme_constant_override("separation", 10)
	_stats.add_child(run_row)
	_heavy(_distance, 35, UiTheme.TEXT)
	run_row.add_child(_plate(56.0, [_distance], 20.0))
	var coin := TextureRect.new()
	# The runner's coins are gold runes.
	coin.texture = Shapes.rune_icon()
	coin.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	coin.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	coin.custom_minimum_size = Vector2(32, 38)
	_heavy(_coins, 32, UiTheme.GOLD)
	run_row.add_child(_plate(56.0, [coin, _coins]))
	_platform.add_theme_constant_override("separation", 10)
	_platform.visible = false
	var hearts: Array = []
	for i in 5:
		var heart := UiTheme.icon("heart", Vector2(31, 31))
		hearts.append(heart)
		_hearts.append(heart)
	_platform.add_child(_plate(46.0, hearts, 13.0, 5))
	var rune := UiTheme.icon("g_rune", Vector2(24, 24))
	rune.modulate = UiTheme.TEAL
	_heavy(_runes, 27, UiTheme.TEAL)
	_platform.add_child(_plate(46.0, [rune, _runes]))
	_stats.add_child(_platform)

	# Top right: the pause button, a round glass plate.
	_pause.custom_minimum_size = Vector2(72, 72)
	_pause.focus_mode = Control.FOCUS_NONE
	for state: String in ["normal", "hover", "pressed", "disabled"]:
		var round := UiTheme.glass(36, 0.6 if state != "pressed" else 0.8, UiTheme.RIM, 8)
		_pause.add_theme_stylebox_override(state, round)
	_pause.add_theme_stylebox_override("focus", StyleBoxEmpty.new())
	var bars := UiTheme.icon("g_pause", Vector2(34, 34))
	bars.set_anchors_preset(Control.PRESET_CENTER)
	bars.offset_left = -17.0
	bars.offset_right = 17.0
	bars.offset_top = -17.0
	bars.offset_bottom = 17.0
	_pause.add_child(bars)
	_pause.pivot_offset = Vector2(36, 36)
	_pause.button_down.connect(func() -> void: _pause.scale = Vector2.ONE * 0.93)
	_pause.button_up.connect(func() -> void: _pause.scale = Vector2.ONE)
	_pause.pressed.connect(func() -> void: pause_pressed.emit())
	_root.add_child(_pause)

	_fps.add_theme_font_size_override("font_size", 16)
	_fps.add_theme_color_override("font_color", UiTheme.DIM)
	_fps.add_theme_constant_override("outline_size", 4)
	_fps.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_root.add_child(_fps)

	var alarm := UiTheme.box(Color(0.78, 0.14, 0.1, 0.88), 28, Color(1.0, 0.75, 0.68, 0.7), 30.0)
	alarm.shadow_color = Color(0, 0, 0, 0.3)
	alarm.shadow_size = 10
	_warning.add_theme_stylebox_override("panel", alarm)
	_warning.set_anchors_and_offsets_preset(Control.PRESET_CENTER_TOP, Control.PRESET_MODE_MINSIZE, 170)
	_warning.grow_horizontal = Control.GROW_DIRECTION_BOTH
	_warning.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_warning.visible = false
	var warning_text := Label.new()
	warning_text.text = "TROLLET ER RETT BAK DEG!"
	_heavy(warning_text, 27, UiTheme.TEXT)
	_warning.add_child(warning_text)
	_root.add_child(_warning)

	_room.text = ""
	_room.add_theme_font_override("font", UiTheme.black())
	_room.add_theme_constant_override("outline_size", 9)
	_room.set_anchors_and_offsets_preset(Control.PRESET_CENTER)
	_room.grow_horizontal = Control.GROW_DIRECTION_BOTH
	_room.grow_vertical = Control.GROW_DIRECTION_BOTH
	_room.add_theme_font_size_override("font_size", 56)
	_room.add_theme_color_override("font_color", Shapes.GATE)
	_room.visible = false
	_root.add_child(_room)

	# Across the screen, wrapped onto more lines where it is narrow (upright).
	_hint.set_anchors_preset(Control.PRESET_TOP_WIDE)
	_hint.offset_left = 40.0
	_hint.offset_right = -40.0
	_hint.offset_top = 150.0
	_hint.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_hint.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_hint.add_theme_font_size_override("font_size", 26)
	_hint.add_theme_constant_override("outline_size", 5)
	_hint.visible = false
	_root.add_child(_hint)

	_countdown.set_anchors_and_offsets_preset(Control.PRESET_CENTER)
	_countdown.grow_horizontal = Control.GROW_DIRECTION_BOTH
	_countdown.grow_vertical = Control.GROW_DIRECTION_BOTH
	_countdown.add_theme_font_override("font", UiTheme.black())
	_countdown.add_theme_font_size_override("font_size", 160)
	_countdown.add_theme_color_override("font_color", UiTheme.GOLD)
	_countdown.add_theme_color_override("font_outline_color", Color(0.35, 0.17, 0.0))
	_countdown.add_theme_constant_override("outline_size", 18)
	_countdown.visible = false
	_root.add_child(_countdown)
	get_viewport().size_changed.connect(_layout)
	_layout()


func _heavy(l: Label, size: int, color: Color) -> void:
	l.add_theme_font_override("font", UiTheme.black())
	l.add_theme_font_size_override("font_size", size)
	l.add_theme_color_override("font_color", color)
	l.vertical_alignment = VERTICAL_ALIGNMENT_CENTER


## A small glass plate holding pictures and numbers in a row.
func _plate(height: float, content: Array, pad := 15.0, separation := 8) -> PanelContainer:
	var plate := PanelContainer.new()
	var glass := UiTheme.glass(int(height * 0.5), 0.6, UiTheme.RIM, 8)
	glass.content_margin_left = pad
	glass.content_margin_right = pad
	plate.add_theme_stylebox_override("panel", glass)
	plate.custom_minimum_size = Vector2(0, height)
	plate.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", separation)
	row.alignment = BoxContainer.ALIGNMENT_CENTER
	for c: Control in content:
		row.add_child(c)
	plate.add_child(row)
	return plate


## Keeps the corners clear of notches and rounded corners.
func _layout() -> void:
	var inset := UiTheme.safe_insets(get_viewport())
	var view := get_viewport().get_visible_rect().size
	_stats.position = Vector2(24 + inset.x, 21 + inset.y)
	_pause.position = Vector2(view.x - inset.z - 24.0 - 72.0, inset.y + 21.0)
	_pause.size = Vector2(72, 72)
	_fps.size = Vector2(120, 22)
	_fps.position = Vector2(view.x - inset.z - 24.0 - 120.0, inset.y + 100.0)


## running: false on the menus, which hides the pause button and warning.
func refresh(run: RunState, running := true) -> void:
	_distance.text = "%d m" % run.total_distance()
	_coins.text = str(run.coins)
	_warning.visible = running and run.troll_left > 0.0 and not run.over
	_pause.visible = running and not run.over
	_stats.visible = running
	_fps.visible = Settings.show_fps
	if _fps.visible:
		_fps.text = "%d fps" % Engine.get_frames_per_second()


## 3-2-1 before a continued run goes on; 0 hides it.
func show_countdown(left: float) -> void:
	_countdown.visible = left > 0.0
	_countdown.text = str(ceili(left))


## Hearts left and runes found in a 2D section; hearts < 0 hides them.
func show_platform(hearts: int, max_hearts: int, runes: int, rune_total: int) -> void:
	_platform.visible = hearts >= 0
	for i in _hearts.size():
		_hearts[i].visible = i < max_hearts
		_hearts[i].modulate = Color.WHITE if i < hearts else Color(0.16, 0.2, 0.28, 0.75)
	_runes.text = "%d/%d" % [runes, rune_total]


## A line of help low on the screen for a while.
func show_hint(text: String, seconds: float) -> void:
	_hint.text = text
	_hint.visible = true
	_hint.modulate.a = 1.0
	var tween := create_tween()
	tween.tween_interval(seconds)
	tween.tween_property(_hint, "modulate:a", 0.0, 0.5)
	tween.tween_callback(func() -> void: _hint.visible = false)


## The name of a 2D section, shown big for a moment as you enter it (and
## what you got as you leave).
func show_title(text: String, size := 56) -> void:
	_room.add_theme_font_size_override("font_size", size)
	_room.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_room.text = text
	_room.visible = true
	_room.modulate.a = 1.0
	var tween := create_tween()
	tween.tween_interval(1.4)
	tween.tween_property(_room, "modulate:a", 0.0, 0.6)
	tween.tween_callback(func() -> void: _room.visible = false)
