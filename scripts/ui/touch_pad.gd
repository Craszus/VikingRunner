class_name TouchPad
extends CanvasLayer
## On-screen buttons for the 2D sections: a cross of arrows on the left
## (walk, climb, drop) and jump and axe on the right. They drive the input
## actions pf_*, which the keyboard drives too, and show only on touch screens.

const ACTIONS := {
	"pf_left": [KEY_LEFT, KEY_A], "pf_right": [KEY_RIGHT, KEY_D],
	"pf_up": [KEY_UP, KEY_W], "pf_down": [KEY_DOWN, KEY_S],
	"pf_jump": [KEY_SPACE, KEY_K], "pf_action": [KEY_E, KEY_J, KEY_ENTER],
}

var _buttons := {} ## action -> TouchScreenButton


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
	}


func _ready() -> void:
	ensure_actions()
	layer = 5
	visible = false
	var small := 124
	var big := 168
	for spec: Array in [["pf_left", small, "left"], ["pf_right", small, "right"], ["pf_up", small, "up"],
			["pf_down", small, "down"], ["pf_jump", big, "jump"], ["pf_action", small + 16, "axe"]]:
		var button := TouchScreenButton.new()
		button.action = spec[0]
		button.texture_normal = _icon(spec[1], spec[2], false)
		button.texture_pressed = _icon(spec[1], spec[2], true)
		var shape := CircleShape2D.new()
		# A little past the drawn circle, easier to hit; left and right nearly
		# meet, so the thumb can roll from one to the other.
		shape.radius = 92.0 if spec[0] in ["pf_left", "pf_right"] else spec[1] * 0.58
		button.shape = shape
		button.passby_press = spec[0] in ["pf_left", "pf_right", "pf_up", "pf_down"]
		button.visibility_mode = TouchScreenButton.VISIBILITY_TOUCHSCREEN_ONLY
		add_child(button)
		_buttons[spec[0]] = button
	get_viewport().size_changed.connect(_layout)
	_layout()


## Places the buttons in the corners of the screen (the HUD's 1280 x 720 or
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
	var cross := Vector2(210.0 + inset.x, size.y - 250.0)
	_put("pf_left", cross + Vector2(-100.0, 0.0))
	_put("pf_right", cross + Vector2(100.0, 0.0))
	_put("pf_up", cross + Vector2(0.0, -125.0))
	_put("pf_down", cross + Vector2(0.0, 120.0))
	var right := size.x - inset.y
	_put("pf_jump", Vector2(right - 140.0, size.y - 210.0))
	# Upright the screen is narrow: the axe goes above jump, away from the arrows.
	if size.y > size.x:
		_put("pf_action", Vector2(right - 140.0, size.y - 420.0))
	else:
		_put("pf_action", Vector2(right - 330.0, size.y - 150.0))


func _put(action: String, centre: Vector2) -> void:
	var button: TouchScreenButton = _buttons[action]
	button.position = centre - button.texture_normal.get_size() * 0.5


## A round button with a symbol, drawn into a texture.
static func _icon(size: int, kind: String, pressed: bool) -> ImageTexture:
	var img := Image.create(size, size, false, Image.FORMAT_RGBA8)
	var r := size * 0.5
	var fill := Color(1.0, 0.95, 0.85, 0.55 if pressed else 0.28)
	var ring := Color(0.12, 0.07, 0.04, 0.7)
	var mark := Color(1.0, 1.0, 1.0, 0.95)
	var tri: Array[Vector2] = []
	match kind:
		"left":
			tri = [Vector2(0.3, 0.5), Vector2(0.62, 0.28), Vector2(0.62, 0.72)]
		"right":
			tri = [Vector2(0.7, 0.5), Vector2(0.38, 0.28), Vector2(0.38, 0.72)]
		"up", "jump":
			tri = [Vector2(0.5, 0.28), Vector2(0.28, 0.62), Vector2(0.72, 0.62)]
		"down":
			tri = [Vector2(0.5, 0.72), Vector2(0.28, 0.38), Vector2(0.72, 0.38)]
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
