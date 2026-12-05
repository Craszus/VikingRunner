class_name DebugPanel
extends CanvasLayer
## F1 or three-finger tap: FPS, draw calls, invincibility, locked speed,
## forced chunk type / obstacle / difficulty, gate now, and the track seed.
## Choices are kept across restarts.

static var saved := {}

var game: Node
var run: RunState
var track: Track
var _stats := Label.new()


## Applies kept choices to a new game, before its track is built.
static func apply_saved(run_state: RunState, track_node: Track) -> void:
	run_state.invincible = saved.get("invincible", run_state.invincible)
	track_node.forced_kind = saved.get("kind", track_node.forced_kind)
	track_node.forced_obstacle = saved.get("obstacle", track_node.forced_obstacle)


func setup(main: Node) -> void:
	game = main
	run = main.run
	track = main.track
	track.director.forced = saved.get("difficulty", 0)
	layer = 2
	visible = saved.get("open", false)
	var box := VBoxContainer.new()
	box.set_anchors_and_offsets_preset(Control.PRESET_TOP_RIGHT, Control.PRESET_MODE_MINSIZE, 16)
	box.grow_horizontal = Control.GROW_DIRECTION_BEGIN
	box.custom_minimum_size.x = 320
	add_child(box)
	box.add_child(_stats)

	var invincible := _check(box, "Udødelig", run.invincible)
	invincible.toggled.connect(func(on: bool) -> void:
		run.invincible = on
		saved.invincible = on)
	var lock := _check(box, "Lås fart", false)
	var slider := HSlider.new()
	slider.focus_mode = Control.FOCUS_NONE
	slider.min_value = run.tuning.start_speed
	slider.max_value = run.tuning.max_speed
	box.add_child(slider)
	var apply := func(_v: Variant) -> void:
		run.locked_speed = slider.value if lock.button_pressed else -1.0
	lock.toggled.connect(apply)
	slider.value_changed.connect(apply)

	_choice(box, "Tilfeldig bane", Chunk.KINDS.keys(), track.forced_kind, func(value: String) -> void:
		track.forced_kind = value
		saved.kind = value)
	_choice(box, "Tilfeldig hinder", ObstacleTypes.DATA.keys(), track.forced_obstacle, func(value: String) -> void:
		track.forced_obstacle = value
		saved.obstacle = value)
	var current := str(track.director.forced) if track.director.forced > 0 else ""
	_choice(box, "Vanskelighet: auto", ["1", "2", "3", "4", "5"], current, func(value: String) -> void:
		track.director.forced = value.to_int()
		saved.difficulty = value.to_int())

	var gate := _button(box, "Port nå")
	gate.pressed.connect(func() -> void: track.spawn_gate_now(run.distance, run.speed()))

	var seed_row := HBoxContainer.new()
	box.add_child(seed_row)
	var seed_field := LineEdit.new()
	seed_field.text = str(game.seed_value)
	seed_field.placeholder_text = "Frø"
	seed_field.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	seed_field.virtual_keyboard_type = LineEdit.KEYBOARD_TYPE_NUMBER
	seed_row.add_child(seed_field)
	var same := _button(seed_row, "Kjør frø")
	same.pressed.connect(func() -> void:
		saved.seed = seed_field.text.to_int()
		_restart())
	var fresh := _button(seed_row, "Nytt")
	fresh.pressed.connect(func() -> void:
		saved.erase("seed")
		_restart())


func _restart() -> void:
	saved.open = visible
	game.restart()


func _check(box: Control, text: String, on: bool) -> CheckButton:
	var button := CheckButton.new()
	button.text = text
	button.focus_mode = Control.FOCUS_NONE
	button.button_pressed = on
	box.add_child(button)
	return button


func _button(box: Control, text: String) -> Button:
	var button := Button.new()
	button.text = text
	button.focus_mode = Control.FOCUS_NONE
	box.add_child(button)
	return button


## Dropdown whose first item means "none"; calls pick with "" or the item text.
func _choice(box: Control, none: String, items: Array, current: String, pick: Callable) -> void:
	var options := OptionButton.new()
	options.focus_mode = Control.FOCUS_NONE
	options.add_item(none)
	for item in items:
		options.add_item(str(item))
		if str(item) == current:
			options.select(options.item_count - 1)
	options.item_selected.connect(func(i: int) -> void:
		pick.call("" if i == 0 else options.get_item_text(i)))
	box.add_child(options)


func _process(_delta: float) -> void:
	if not visible:
		return
	var time: float = run.time
	_stats.text = "FPS %d\nDraw calls %d\nFart %.1f m/s\nFase %s, vanskelighet %d-%d\nNeste port om %.0f s\nFrø %d" % [
		Engine.get_frames_per_second(),
		Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME),
		run.speed(),
		track.director.phase_at(time), track.director.range_at(time).x, track.director.range_at(time).y,
		maxf(game.next_gate_in, 0.0),
		game.seed_value]
