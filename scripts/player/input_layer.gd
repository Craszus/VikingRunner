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
var _fingers := {} ## finger index -> where its swipe started (null once used up)
var _used_axis := {} ## finger index -> "x" or "y": the axis it has already swiped along


func clear() -> void:
	_queue.clear()
	_used_axis.clear()
	for f in _fingers:
		_fingers[f] = null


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
		# Every finger swipes on its own; a swipe that keeps going (left,
		# then up) counts again from where the last one was recognised.
		# A new touch starts fresh: only one swipe along each axis per touch.
		if event.pressed:
			_fingers[event.index] = event.position
			_used_axis.erase(event.index)
			if _fingers.size() == 3 and debug_touch:
				debug_requested.emit()
		else:
			_swipe(event.index, event.position, SWIPE_MIN)
			_fingers.erase(event.index)
			_used_axis.erase(event.index)
	elif event is InputEventScreenDrag:
		_swipe(event.index, event.position, SWIPE_EARLY)


func _swipe(finger: int, position: Vector2, minimum: float) -> void:
	var start: Variant = _fingers.get(finger)
	if start == null:
		return
	var d: Vector2 = position - start
	if d.length() < minimum * Settings.swipe:
		return
	var axis := "x" if absf(d.x) > absf(d.y) else "y"
	if _used_axis.get(finger, "") == axis:
		_fingers[finger] = position # keep following, so a later turn is measured from here
		return
	_fingers[finger] = position
	_used_axis[finger] = axis
	if axis == "x":
		press("right" if d.x > 0.0 else "left")
	else:
		press("slide" if d.y > 0.0 else "jump")
