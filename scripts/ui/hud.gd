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
	coin.texture = UiTheme._dot(UiTheme.GOLD, 30)
	coin.stretch_mode = TextureRect.STRETCH_KEEP_CENTERED
	coin_row.add_child(coin)
	_coins.add_theme_font_size_override("font_size", 32)
	_coins.add_theme_color_override("font_color", UiTheme.GOLD)
	coin_row.add_child(_coins)
	column.add_child(coin_row)

	_pause.text = "II"
	_pause.custom_minimum_size = Vector2(84, 84)
	_pause.add_theme_font_size_override("font_size", 34)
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
	_room.text = "2D-ROM – 20–40 s"
	_room.set_anchors_and_offsets_preset(Control.PRESET_CENTER)
	_room.grow_horizontal = Control.GROW_DIRECTION_BOTH
	_room.grow_vertical = Control.GROW_DIRECTION_BOTH
	_room.add_theme_font_size_override("font_size", 56)
	_room.add_theme_color_override("font_color", Shapes.GATE)
	_room.visible = false
	_root.add_child(_room)

	_countdown.set_anchors_and_offsets_preset(Control.PRESET_CENTER)
	_countdown.grow_horizontal = Control.GROW_DIRECTION_BOTH
	_countdown.grow_vertical = Control.GROW_DIRECTION_BOTH
	_countdown.add_theme_font_size_override("font_size", 160)
	_countdown.add_theme_color_override("font_color", UiTheme.GOLD)
	_countdown.add_theme_constant_override("outline_size", 20)
	_countdown.visible = false
	_root.add_child(_countdown)


## running: false on the menus, which hides the pause button and warning.
func refresh(run: RunState, running := true) -> void:
	_distance.text = "%d m" % run.distance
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


## The placeholder 2D room: black screen with its name while fully faded.
func show_room(darkness: float) -> void:
	_fade.visible = darkness > 0.0
	_fade.color.a = darkness
	_room.visible = darkness >= 1.0
