class_name TouchPad
extends CanvasLayer
## On-screen controls for the 2D sections: a joystick on the left (walk,
## climb, drop) and jump, axe and shield on the right. They drive the input
## actions pf_*, which the keyboard drives too, and show only on touch screens.
## The stick floats: it centres where the thumb lands on the left side of the
## screen, and follows the thumb if it is pulled past its edge.

const ACTIONS := {
	"pf_left": [KEY_LEFT, KEY_A], "pf_right": [KEY_RIGHT, KEY_D],
	"pf_up": [KEY_UP, KEY_W], "pf_down": [KEY_DOWN, KEY_S],
	"pf_jump": [KEY_SPACE, KEY_K], "pf_action": [KEY_E, KEY_J, KEY_ENTER],
	"pf_block": [KEY_L, KEY_SHIFT],
}
const STICK_RADIUS := 105.0 ## how far the knob travels from the centre
const KNOB_RADIUS := 50.0
const DEAD_X := 0.3 ## share of the radius before the stick walks
const DEAD_Y := 0.55 ## up and down need a firmer push, and more up than sideways

var _buttons := {} ## action -> TouchScreenButton
var _stick: Control
var _home := Vector2.ZERO ## where the stick rests when no thumb is on it
var _centre := Vector2.ZERO
var _finger := -1
var vector := Vector2.ZERO ## the stick, each axis -1..1 (y down)


## Adds the pf_* actions with their keys, once.
static func ensure_actions() -> void:
	for action: String in ACTIONS:
		if InputMap.has_action(action):
			continue
		InputMap.add_action(action)
		for key: Key in ACTIONS[action]:
			var event := InputEventKey.new()
			event.physical_keycode = key
			InputMap.action_add_event(action, event)


## The pad as the game reads it: what is held, and what was pressed this tick.
static func read() -> Dictionary:
	return {
		"left": Input.is_action_pressed("pf_left"), "right": Input.is_action_pressed("pf_right"),
		"up": Input.is_action_pressed("pf_up"), "down": Input.is_action_pressed("pf_down"),
		"jump": Input.is_action_pressed("pf_jump"),
		"jump_pressed": Input.is_action_just_pressed("pf_jump"),
		"action_pressed": Input.is_action_just_pressed("pf_action"),
		"block": Input.is_action_pressed("pf_block"),
	}


## Which directions a stick position holds: {left, right, up, down}.
## Down holds on a slant too (down and to a side together), so you can
## crouch-walk with the stick; up needs a straighter push (ladders).
static func directions(v: Vector2) -> Dictionary:
	var vertical := absf(v.y) > absf(v.x) * 0.8
	return {"left": v.x < -DEAD_X, "right": v.x > DEAD_X,
		"up": v.y < -DEAD_Y and vertical, "down": v.y > DEAD_Y and absf(v.y) > absf(v.x) * 0.45}


func _ready() -> void:
	ensure_actions()
	layer = 5
	visible = false
	visibility_changed.connect(_release)
	_stick = Control.new()
	_stick.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_stick.draw.connect(_draw_stick)
	_stick.visible = DisplayServer.is_touchscreen_available()
	add_child(_stick)
	var small := 140
	var big := 168
	for spec: Array in [["pf_jump", big, "jump"], ["pf_action", small, "axe"], ["pf_block", small, "shield"]]:
		var button := TouchScreenButton.new()
		button.action = spec[0]
		button.texture_normal = _icon(spec[1], spec[2], false)
		button.texture_pressed = _icon(spec[1], spec[2], true)
		var shape := CircleShape2D.new()
		shape.radius = spec[1] * 0.58 # a little past the drawn circle, easier to hit
		button.shape = shape
		button.visibility_mode = TouchScreenButton.VISIBILITY_TOUCHSCREEN_ONLY
		add_child(button)
		_buttons[spec[0]] = button
	get_viewport().size_changed.connect(_layout)
	_layout()


## Places the controls in the corners of the screen (the HUD's 1280 x 720 or
## 720 x 1280 layout, whichever way the phone is held).
func _layout() -> void:
	var size := get_viewport().get_visible_rect().size
	# On a phone, keep inside the safe area (notches, rounded corners).
	var inset := Vector4.ZERO ## left, right, bottom, in HUD pixels
	if OS.has_feature("mobile"):
		var safe := DisplayServer.get_display_safe_area()
		var window := Vector2(DisplayServer.window_get_size())
		if safe.size.x > 0 and window.x > 0.0:
			var k := size / window
			inset = Vector4(safe.position.x * k.x, (window.x - safe.end.x) * k.x, (window.y - safe.end.y) * k.y, 0.0)
	size.y -= inset.z
	# Clear of the bottom edge (the phone's own gesture area).
	_home = Vector2(200.0 + inset.x, size.y - 230.0)
	if _finger < 0:
		_centre = _home
	var right := size.x - inset.y
	_put("pf_jump", Vector2(right - 140.0, size.y - 210.0))
	if size.y > size.x:
		# Upright the screen is narrow: axe above jump, shield to its left.
		_put("pf_action", Vector2(right - 140.0, size.y - 410.0))
		_put("pf_block", Vector2(right - 330.0, size.y - 170.0))
	else:
		_put("pf_action", Vector2(right - 330.0, size.y - 150.0))
		_put("pf_block", Vector2(right - 300.0, size.y - 330.0))
	_stick.queue_redraw()


func _put(action: String, centre: Vector2) -> void:
	var button: TouchScreenButton = _buttons[action]
	button.position = centre - button.texture_normal.get_size() * 0.5


func _input(event: InputEvent) -> void:
	if not visible:
		return
	var size := get_viewport().get_visible_rect().size
	if event is InputEventScreenTouch:
		if event.pressed and _finger < 0 and event.position.x < size.x * 0.5 and event.position.y > size.y * 0.3:
			_finger = event.index
			_centre = event.position
			_move_to(event.position)
		elif not event.pressed and event.index == _finger:
			_release()
	elif event is InputEventScreenDrag and event.index == _finger:
		_move_to(event.position)


func _move_to(at: Vector2) -> void:
	var d := at - _centre
	# Pulled past the edge: the centre follows, so turning back is quick.
	if d.length() > STICK_RADIUS:
		_centre = at - d.normalized() * STICK_RADIUS
		d = at - _centre
	vector = d / STICK_RADIUS
	_apply()


func _release() -> void:
	_finger = -1
	_centre = _home
	vector = Vector2.ZERO
	_apply()


## Holds or lets go of the pf_* actions to match the stick.
func _apply() -> void:
	var held := directions(vector)
	for way: String in held:
		var action := "pf_" + way
		if held[way] and not Input.is_action_pressed(action):
			Input.action_press(action)
		elif not held[way] and Input.is_action_pressed(action):
			Input.action_release(action)
	_stick.queue_redraw()


func _draw_stick() -> void:
	var active := _finger >= 0
	_stick.draw_circle(_centre, STICK_RADIUS + 12.0, Color(1.0, 0.95, 0.85, 0.16 if active else 0.1))
	_stick.draw_arc(_centre, STICK_RADIUS + 12.0, 0.0, TAU, 64, Color(0.12, 0.07, 0.04, 0.6), 5.0, true)
	var knob := _centre + vector * STICK_RADIUS
	_stick.draw_circle(knob, KNOB_RADIUS, Color(1.0, 0.95, 0.85, 0.6 if active else 0.35))
	_stick.draw_arc(knob, KNOB_RADIUS, 0.0, TAU, 48, Color(0.12, 0.07, 0.04, 0.7), 4.0, true)


## A round button with a symbol, drawn into a texture.
static func _icon(size: int, kind: String, pressed: bool) -> ImageTexture:
	var img := Image.create(size, size, false, Image.FORMAT_RGBA8)
	var r := size * 0.5
	var fill := Color(1.0, 0.95, 0.85, 0.55 if pressed else 0.28)
	var ring := Color(0.12, 0.07, 0.04, 0.7)
	var mark := Color(1.0, 1.0, 1.0, 0.95)
	var tri: Array[Vector2] = []
	if kind == "jump":
		tri = [Vector2(0.5, 0.28), Vector2(0.28, 0.62), Vector2(0.72, 0.62)]
	for y in size:
		for x in size:
			var p := Vector2(x + 0.5, y + 0.5)
			var d := p.distance_to(Vector2(r, r))
			if d > r:
				continue
			var c := ring if d > r - 5.0 else fill
			var u := p / size
			if not tri.is_empty() and Geometry2D.point_is_inside_triangle(u, tri[0], tri[1], tri[2]):
				c = mark
			elif kind == "axe" and _axe_at(u):
				c = mark
			elif kind == "shield" and _shield_at(u):
				c = mark
			# A soft edge, so the circle is not jagged.
			c.a *= clampf(r - d, 0.0, 1.0)
			img.set_pixel(x, y, c)
	return ImageTexture.create_from_image(img)


## The axe symbol: a handle on a slant and a rounded blade at its top.
static func _axe_at(u: Vector2) -> bool:
	var a := Vector2(0.36, 0.76)
	var b := Vector2(0.62, 0.26)
	var t := clampf((u - a).dot(b - a) / (b - a).length_squared(), 0.0, 1.0)
	if u.distance_to(a.lerp(b, t)) < 0.045:
		return true
	var blade := Vector2(0.6, 0.33)
	return u.distance_to(blade) < 0.19 and u.x > 0.6 and u.y < 0.5 and u.y > 0.16


## The shield symbol: a round shield with a rim and a boss in the middle.
static func _shield_at(u: Vector2) -> bool:
	var d := u.distance_to(Vector2(0.5, 0.5))
	return (d > 0.24 and d < 0.3) or d < 0.08
