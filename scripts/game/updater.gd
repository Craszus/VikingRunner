class_name Updater
extends CanvasLayer
## Looks for a newer release on GitHub at start. If there is one, a button
## opens the new APK in the browser: it downloads, and one tap installs it.
## Offered at the start of a run and when it is over, so it never sits in
## the way of a swipe. Shows the running version in a corner.

const LATEST := "https://api.github.com/repos/Craszus/VikingRunner/releases/latest"

var _request := HTTPRequest.new()
var _button := Button.new()
var _version := Label.new()
var _apk_url := ""
var game: Node ## its run says when the offer may show


static func current() -> String:
	return str(ProjectSettings.get_setting("application/config/version", "0.0.0"))


## "v0.6.10" -> [0, 6, 10], for comparing.
static func parts(version: String) -> Array[int]:
	var result: Array[int] = []
	for piece in version.trim_prefix("v").split("."):
		result.append(piece.to_int())
	return result


static func is_newer(latest: String, running: String) -> bool:
	var a := parts(latest)
	var b := parts(running)
	for i in maxi(a.size(), b.size()):
		var x := a[i] if i < a.size() else 0
		var y := b[i] if i < b.size() else 0
		if x != y:
			return x > y
	return false


func _ready() -> void:
	layer = 5
	_version.text = "v" + current()
	_version.add_theme_font_size_override("font_size", 18)
	_version.modulate = Color(1, 1, 1, 0.6)
	_version.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_LEFT, Control.PRESET_MODE_MINSIZE, 12)
	add_child(_version)

	_button.visible = false
	_button.custom_minimum_size = Vector2(420, 80)
	_button.add_theme_font_size_override("font_size", 28)
	_button.set_anchors_and_offsets_preset(Control.PRESET_CENTER_BOTTOM, Control.PRESET_MODE_MINSIZE, 40)
	_button.grow_horizontal = Control.GROW_DIRECTION_BOTH
	_button.grow_vertical = Control.GROW_DIRECTION_BEGIN
	_button.pressed.connect(func() -> void: OS.shell_open(_apk_url))
	add_child(_button)

	add_child(_request)
	_request.timeout = 10.0
	_request.request_completed.connect(_on_answer)
	_request.request(LATEST, ["Accept: application/vnd.github+json", "User-Agent: VikingRunner"])


func _on_answer(result: int, code: int, _headers: PackedStringArray, body: PackedByteArray) -> void:
	if result != HTTPRequest.RESULT_SUCCESS or code != 200:
		return
	var data: Variant = JSON.parse_string(body.get_string_from_utf8())
	if not data is Dictionary:
		return
	var tag := str(data.get("tag_name", ""))
	if not is_newer(tag, current()):
		return
	for asset: Dictionary in data.get("assets", []):
		if str(asset.get("name", "")).ends_with(".apk"):
			_apk_url = str(asset.get("browser_download_url", ""))
	if _apk_url.is_empty():
		_apk_url = str(data.get("html_url", ""))
	_button.text = "Ny versjon %s – oppdater" % tag


func _process(_delta: float) -> void:
	var run: RunState = game.run if game != null else null
	_button.visible = not _apk_url.is_empty() and (run == null or run.over or run.time < 6.0)
