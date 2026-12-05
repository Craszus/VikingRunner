class_name Hud
extends CanvasLayer

signal restart_pressed

var _info := Label.new()
var _warning := Label.new()
var _over := VBoxContainer.new()
var _result := Label.new()
var _fade := ColorRect.new()
var _room := Label.new()


func _ready() -> void:
	_info.position = Vector2(24, 16)
	_info.add_theme_font_size_override("font_size", 28)
	add_child(_info)

	_warning.text = "TROLLET ER RETT BAK DEG!"
	_warning.set_anchors_and_offsets_preset(Control.PRESET_CENTER_TOP, Control.PRESET_MODE_MINSIZE, 24)
	_warning.grow_horizontal = Control.GROW_DIRECTION_BOTH
	_warning.add_theme_font_size_override("font_size", 32)
	_warning.add_theme_color_override("font_color", Color(0.6, 1.0, 0.5))
	_warning.visible = false
	add_child(_warning)

	_fade.color = Color.BLACK
	_fade.set_anchors_preset(Control.PRESET_FULL_RECT)
	_fade.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_fade.visible = false
	add_child(_fade)
	_room.text = "2D-ROM – 20–40 s"
	_room.set_anchors_and_offsets_preset(Control.PRESET_CENTER)
	_room.grow_horizontal = Control.GROW_DIRECTION_BOTH
	_room.grow_vertical = Control.GROW_DIRECTION_BOTH
	_room.add_theme_font_size_override("font_size", 56)
	_room.add_theme_color_override("font_color", Shapes.GATE)
	_room.visible = false
	add_child(_room)

	_over.set_anchors_preset(Control.PRESET_CENTER)
	_over.grow_horizontal = Control.GROW_DIRECTION_BOTH
	_over.grow_vertical = Control.GROW_DIRECTION_BOTH
	_over.visible = false
	add_child(_over)
	_result.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_result.add_theme_font_size_override("font_size", 40)
	_over.add_child(_result)
	var button := Button.new()
	button.text = "Restart (R)"
	button.custom_minimum_size = Vector2(280, 80)
	button.add_theme_font_size_override("font_size", 32)
	button.pressed.connect(func() -> void: restart_pressed.emit())
	_over.add_child(button)


func refresh(run: RunState) -> void:
	_info.text = "%d m\nMynter: %d\n%.1f m/s" % [run.distance, run.coins, run.speed()]
	_warning.visible = run.troll_left > 0.0 and not run.over
	if run.over and not _over.visible:
		var title := "KRASJ!" if run.crashed else "TATT!"
		_result.text = "%s\n%d m   %d mynter" % [title, run.distance, run.coins]
		_over.visible = true


## The placeholder 2D room: black screen with its name while fully faded.
func show_room(darkness: float) -> void:
	_fade.visible = darkness > 0.0
	_fade.color.a = darkness
	_room.visible = darkness >= 1.0
