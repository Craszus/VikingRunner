class_name InputLayer
extends Node
## Keyboard and swipes become the same buffered actions.

signal restart_requested
signal debug_requested
signal pause_requested

const SWIPE_MIN := 40.0
const SWIPE_EARLY := 60.0
const KEYS := {
	KEY_A: "left", KEY_LEFT: "left", KEY_D: "right", KEY_RIGHT: "right",
	KEY_W: "jump", KEY_UP: "jump", KEY_SPACE: "jump", KEY_S: "slide", KEY_DOWN: "slide",
}

var debug_touch := true ## three fingers open the debug panel (off in the 2D sections, where you use three)
var buffer_time := 0.15
var _queue: Array[Dictionary] = []
var _touch_start := Vector2.ZERO
var _touch_active := false
var _fingers := {}


func clear() -> void:
	_queue.clear()
	_touch_active = false


func press(action: String) -> void:
	_queue.append({"action": action, "left": buffer_time})


## Offers each buffered action to the consumer until it is accepted or expires.
func process_buffer(delta: float, consumer: Callable) -> void:
	var keep: Array[Dictionary] = []
	for entry in _queue:
		if consumer.call(entry.action):
			continue
		entry.left -= delta
		if entry.left > 0.0:
			keep.append(entry)
	_queue = keep


func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventKey and event.pressed and not event.echo:
		if event.physical_keycode == KEY_R:
			restart_requested.emit()
		elif event.physical_keycode == KEY_F1:
			debug_requested.emit()
		elif event.physical_keycode == KEY_ESCAPE or event.physical_keycode == KEY_P:
			pause_requested.emit()
		elif KEYS.has(event.physical_keycode):
			press(KEYS[event.physical_keycode])
	elif event is InputEventScreenTouch:
		if event.pressed:
			_fingers[event.index] = true
			if _fingers.size() == 3 and debug_touch:
				debug_requested.emit()
		else:
			_fingers.erase(event.index)
		if event.index != 0:
			return
		if event.pressed:
			_touch_start = event.position
			_touch_active = true
		else:
			_swipe(event.position, SWIPE_MIN)
			_touch_active = false
	elif event is InputEventScreenDrag and event.index == 0:
		_swipe(event.position, SWIPE_EARLY)


func _swipe(position: Vector2, minimum: float) -> void:
	var d := position - _touch_start
	if not _touch_active or d.length() < minimum * Settings.swipe:
		return
	_touch_active = false
	if absf(d.x) > absf(d.y):
		press("right" if d.x > 0.0 else "left")
	else:
		press("slide" if d.y > 0.0 else "jump")
