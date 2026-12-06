class_name Hud
extends CanvasLayer
## In-run display: distance and coins top left, pause top right, the troll
## warning in the middle, and the fade for the placeholder 2D room.

signal pause_pressed

var _root := Control.new()
var _stats := PanelContainer.new()
var _distance := Label.new()
var _coins := Label.new()
var _fps := Label.new()
var _pause := Button.new()
var _warning := PanelContainer.new()
var _fade := ColorRect.new()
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

	var stats := _stats
	stats.add_theme_stylebox_override("panel", UiTheme.box(Color(0.11, 0.09, 0.08, 0.6), 16, Color.TRANSPARENT, 20))
	stats.position = Vector2(20, 20)
	stats.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_root.add_child(stats)
	var column := VBoxContainer.new()
	column.add_theme_constant_override("separation", 0)
	stats.add_child(column)
	_distance.add_theme_font_size_override("font_size", 46)
	column.add_child(_distance)
	var coin_row := HBoxContainer.new()
	coin_row.add_theme_constant_override("separation", 10)
	var coin := TextureRect.new()
	# The runner's coins are gold runes.
	coin.texture = Shapes.rune_icon()
	coin.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	coin.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	coin.custom_minimum_size = Vector2(34, 38)
	coin_row.add_child(coin)
	_coins.add_theme_font_size_override("font_size", 32)
	_coins.add_theme_color_override("font_color", UiTheme.GOLD)
	coin_row.add_child(_coins)
	column.add_child(coin_row)
	_platform.add_theme_constant_override("separation", 6)
	_platform.visible = false
	for i in 5:
		var heart := TextureRect.new()
		heart.texture = UiTheme._dot(Color(0.9, 0.2, 0.18), 30)
		heart.stretch_mode = TextureRect.STRETCH_KEEP_CENTERED
		_platform.add_child(heart)
		_hearts.append(heart)
	var rune := TextureRect.new()
	rune.texture = UiTheme._dot(Color(0.35, 0.95, 1.0), 30)
	rune.stretch_mode = TextureRect.STRETCH_KEEP_CENTERED
	rune.custom_minimum_size.x = 44
	_platform.add_child(rune)
	_runes.add_theme_font_size_override("font_size", 32)
	_runes.add_theme_color_override("font_color", Color(0.35, 0.95, 1.0))
	_platform.add_child(_runes)
	column.add_child(_platform)

	# A bronze ring round blue enamel, as in the menu references.
	_pause.icon = UiTheme.piece("pause")
	_pause.expand_icon = true
	_pause.custom_minimum_size = Vector2(88, 88)
	for state in ["normal", "hover", "pressed", "disabled", "focus"]:
		_pause.add_theme_stylebox_override(state, StyleBoxEmpty.new())
	_pause.add_theme_color_override("icon_pressed_color", Color(0.75, 0.75, 0.8))
	_pause.add_theme_color_override("icon_hover_color", Color(1.1, 1.1, 1.1))
	_pause.focus_mode = Control.FOCUS_NONE
	_pause.set_anchors_and_offsets_preset(Control.PRESET_TOP_RIGHT, Control.PRESET_MODE_MINSIZE, 20)
	_pause.grow_horizontal = Control.GROW_DIRECTION_BEGIN
	_pause.pressed.connect(func() -> void: pause_pressed.emit())
	_root.add_child(_pause)

	_fps.add_theme_font_size_override("font_size", 20)
	_fps.set_anchors_and_offsets_preset(Control.PRESET_TOP_RIGHT, Control.PRESET_MODE_MINSIZE, 20)
	_fps.grow_horizontal = Control.GROW_DIRECTION_BEGIN
	_fps.position.y += 110
	_root.add_child(_fps)

	_warning.add_theme_stylebox_override("panel", UiTheme.box(Color(UiTheme.DANGER, 0.85), 16, Color.TRANSPARENT, 26))
	_warning.set_anchors_and_offsets_preset(Control.PRESET_CENTER_TOP, Control.PRESET_MODE_MINSIZE, 170)
	_warning.grow_horizontal = Control.GROW_DIRECTION_BOTH
	_warning.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_warning.visible = false
	var warning_text := Label.new()
	warning_text.text = "TROLLET ER RETT BAK DEG!"
	warning_text.add_theme_font_size_override("font_size", 32)
	_warning.add_child(warning_text)
	_root.add_child(_warning)

	_fade.color = Color.BLACK
	_fade.set_anchors_preset(Control.PRESET_FULL_RECT)
	_fade.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_fade.visible = false
	_root.add_child(_fade)
	_room.text = ""
	_room.add_theme_constant_override("outline_size", 16)
	_room.set_anchors_and_offsets_preset(Control.PRESET_CENTER)
	_room.grow_horizontal = Control.GROW_DIRECTION_BOTH
	_room.grow_vertical = Control.GROW_DIRECTION_BOTH
	_room.add_theme_font_size_override("font_size", 56)
	_room.add_theme_color_override("font_color", Shapes.GATE)
	_room.visible = false
	_root.add_child(_room)

	_hint.set_anchors_and_offsets_preset(Control.PRESET_CENTER_TOP, Control.PRESET_MODE_MINSIZE, 150)
	_hint.grow_horizontal = Control.GROW_DIRECTION_BOTH
	_hint.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_hint.add_theme_font_size_override("font_size", 28)
	_hint.add_theme_constant_override("outline_size", 12)
	_hint.visible = false
	_root.add_child(_hint)

	_countdown.set_anchors_and_offsets_preset(Control.PRESET_CENTER)
	_countdown.grow_horizontal = Control.GROW_DIRECTION_BOTH
	_countdown.grow_vertical = Control.GROW_DIRECTION_BOTH
	_countdown.add_theme_font_size_override("font_size", 160)
	_countdown.add_theme_color_override("font_color", UiTheme.GOLD)
	_countdown.add_theme_constant_override("outline_size", 20)
	_countdown.visible = false
	_root.add_child(_countdown)
	get_viewport().size_changed.connect(_layout)
	_layout()


## Keeps the corners clear of notches and rounded corners.
func _layout() -> void:
	var inset := UiTheme.safe_insets(get_viewport())
	_stats.position = Vector2(20 + inset.x, 20 + inset.y)
	_pause.set_anchors_and_offsets_preset(Control.PRESET_TOP_RIGHT, Control.PRESET_MODE_MINSIZE, 20)
	_pause.position += Vector2(-inset.z, inset.y)
	_fps.set_anchors_and_offsets_preset(Control.PRESET_TOP_RIGHT, Control.PRESET_MODE_MINSIZE, 20)
	_fps.position += Vector2(-inset.z, inset.y + 110.0)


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


## The fade into and out of a 2D section.
func show_room(darkness: float) -> void:
	_fade.visible = darkness > 0.0
	_fade.color.a = darkness


## Hearts left and runes found in a 2D section; hearts < 0 hides them.
func show_platform(hearts: int, max_hearts: int, runes: int, rune_total: int) -> void:
	_platform.visible = hearts >= 0
	for i in _hearts.size():
		_hearts[i].visible = i < max_hearts
		_hearts[i].modulate = Color.WHITE if i < hearts else Color(0.3, 0.3, 0.3, 0.6)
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
