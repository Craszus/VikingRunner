class_name Updater
extends CanvasLayer
## Looks for a newer release on GitHub at start. If there is one, a button
## downloads the new APK inside the game (with progress) and then opens
## Android's installer for it: one tap there installs it over this one.
## (Godot opens a local file through its own FileProvider; Android asks once
## to allow installing apps from Viking Runner.) Elsewhere it opens the page.
## Offered on the start menu and at game over, so it never sits in the
## way of a swipe. Shows the running version in a corner.

const LATEST := "https://api.github.com/repos/Craszus/VikingRunner/releases/latest"
const APK := "user://update.apk"

var _request := HTTPRequest.new()
var _button := Button.new()
var _version := Label.new()
var _bar := ProgressBar.new() ## download progress, above the button; never takes touches
var _apk_url := ""
var _tag := ""
var _download := HTTPRequest.new()
var _state := "" ## "", "loading", "ready"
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
	_button.pressed.connect(_on_pressed)
	add_child(_button)

	_bar.visible = false
	_bar.custom_minimum_size = Vector2(420, 28)
	_bar.max_value = 1.0
	_bar.add_theme_font_size_override("font_size", 18)
	_bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_bar.set_anchors_and_offsets_preset(Control.PRESET_CENTER_TOP, Control.PRESET_MODE_MINSIZE, 20)
	_bar.grow_horizontal = Control.GROW_DIRECTION_BOTH
	var fill := StyleBoxFlat.new()
	fill.bg_color = Color(0.3, 0.8, 0.4)
	_bar.add_theme_stylebox_override("fill", fill)
	add_child(_bar)

	add_child(_request)
	_request.timeout = 10.0
	_request.request_completed.connect(_on_answer)
	_request.request(LATEST, ["Accept: application/vnd.github+json", "User-Agent: VikingRunner"])
	add_child(_download)
	_download.download_file = APK
	_download.request_completed.connect(_on_downloaded)
	# The last update is installed by now (or out of date): free the space.
	DirAccess.remove_absolute(ProjectSettings.globalize_path(APK))


## The offer button, for the menus to show inside their panel. It keeps its
## own text and visibility (only when there is an update, on a menu).
func offer_button() -> Button:
	return _button


func _on_pressed() -> void:
	if OS.get_name() != "Android" or not _apk_url.ends_with(".apk"):
		OS.shell_open(_apk_url)
	elif _state == "ready":
		_install()
	elif _state == "":
		_state = "loading"
		if _download.request(_apk_url, ["User-Agent: VikingRunner"]) != OK:
			_state = ""


func _on_downloaded(result: int, code: int, _headers: PackedStringArray, _body: PackedByteArray) -> void:
	if result == HTTPRequest.RESULT_SUCCESS and code == 200:
		_state = "ready"
		_install()
	else:
		_state = ""
		_button.text = "Nedlasting feilet – prøv igjen"


func _install() -> void:
	OS.shell_open(ProjectSettings.globalize_path(APK))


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
	_tag = tag
	_button.text = "Ny versjon %s – oppdater" % tag


func _process(_delta: float) -> void:
	# Only on the start menu and game over, never in the way of a run.
	var menu: bool = game == null or game.state == "menu" or game.state == "over"
	_button.visible = not _apk_url.is_empty() and menu
	# The bar stays up while it loads, also once the run is going.
	_bar.visible = _state == "loading"
	if _state == "loading":
		var size := _download.get_body_size()
		_bar.value = float(_download.get_downloaded_bytes()) / size if size > 0 else 0.0
		_button.text = "Laster ned %s …" % _tag
	elif _state == "ready":
		_button.text = "Installer %s" % _tag
