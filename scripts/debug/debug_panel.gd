class_name DebugPanel
extends CanvasLayer
## F1 or three-finger tap: FPS, draw calls, invincibility, locked speed,
## forced chunk type / obstacle / difficulty, gate now, and the track seed.
## Choices are kept across restarts. The upright camera can be tuned here too;
## those values are saved on the device and kept until reset.

static var saved := {}
const CAMERA_FILE := "user://camera.cfg"
## Upright camera settings: tuning property, label, min, max, step.
const CAMERA := [
	["portrait_fov", "Synsvinkel (°)", 40.0, 110.0, 1.0],
	["portrait_up", "Høyde (m)", 1.0, 12.0, 0.1],
	["portrait_back", "Avstand bak (m)", 0.5, 12.0, 0.1],
	["portrait_look_ahead", "Ser fram til (m)", 0.0, 15.0, 0.1],
	["portrait_shift", "Bildet ned", 0.0, 0.8, 0.01],
	["portrait_side", "Følger sideveis", 0.0, 1.0, 0.01],
]
static var _camera_defaults := {}

var game: Node
var run: RunState
var track: Track
var _stats := Label.new()
var _camera_section: Control


## Applies kept choices to a new game, before its track is built.
static func apply_saved(run_state: RunState, track_node: Track) -> void:
	run_state.invincible = saved.get("invincible", run_state.invincible)
	track_node.forced_kind = saved.get("kind", track_node.forced_kind)
	track_node.forced_obstacle = saved.get("obstacle", track_node.forced_obstacle)
	track_node.forced_env = saved.get("env", track_node.forced_env)


## Puts saved upright camera values over the tuning file's.
static func load_camera(tuning: GameTuning) -> void:
	if _camera_defaults.is_empty():
		for c: Array in CAMERA:
			_camera_defaults[c[0]] = tuning.get(c[0])
	var file := ConfigFile.new()
	if file.load(CAMERA_FILE) != OK:
		return
	for c: Array in CAMERA:
		tuning.set(c[0], file.get_value("camera", c[0], tuning.get(c[0])))


## Back to the tuning file's upright camera (from the settings screen).
static func reset_camera(tuning: GameTuning) -> void:
	for key: String in _camera_defaults:
		tuning.set(key, _camera_defaults[key])
	DirAccess.remove_absolute(ProjectSettings.globalize_path(CAMERA_FILE))


static func _save_camera(tuning: GameTuning) -> void:
	var file := ConfigFile.new()
	for c: Array in CAMERA:
		file.set_value("camera", c[0], tuning.get(c[0]))
	file.save(CAMERA_FILE)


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
	_choice(box, "Miljø: fra frø", Envs.DATA.keys(), track.forced_env, func(value: String) -> void:
		track.forced_env = value
		saved.env = value)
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

	_camera_controls(box)


## A folding section with a slider for each upright camera value.
func _camera_controls(box: Control) -> void:
	var tuning: GameTuning = game.tuning
	var toggle := _button(box, "Kamera stående ▸")
	var section := VBoxContainer.new()
	_camera_section = section
	section.visible = saved.get("camera_open", false)
	var paused := Label.new()
	paused.text = "Spillet står stille mens dette er åpent."
	paused.autowrap_mode = TextServer.AUTOWRAP_WORD
	section.add_child(paused)
	box.add_child(section)
	toggle.text = "Kamera stående ▾" if section.visible else "Kamera stående ▸"
	toggle.pressed.connect(func() -> void:
		section.visible = not section.visible
		saved.camera_open = section.visible
		toggle.text = "Kamera stående ▾" if section.visible else "Kamera stående ▸")
	var sliders := {}
	for c: Array in CAMERA:
		var label := Label.new()
		section.add_child(label)
		var slider := HSlider.new()
		slider.focus_mode = Control.FOCUS_NONE
		slider.min_value = c[2]
		slider.max_value = c[3]
		slider.step = c[4]
		slider.custom_minimum_size.y = 40
		slider.value = tuning.get(c[0])
		section.add_child(slider)
		var show_value := func(value: float) -> void:
			label.text = "%s: %s" % [c[1], snappedf(value, c[4])]
		show_value.call(slider.value)
		slider.value_changed.connect(func(value: float) -> void:
			tuning.set(c[0], value)
			show_value.call(value)
			_save_camera(tuning))
		sliders[c[0]] = slider
	var reset := _button(section, "Tilbakestill kamera")
	reset.pressed.connect(func() -> void:
		for key: String in _camera_defaults:
			sliders[key].value = _camera_defaults[key]
		DirAccess.remove_absolute(ProjectSettings.globalize_path(CAMERA_FILE)))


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
	game.camera_preview = visible and _camera_section != null and _camera_section.visible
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
