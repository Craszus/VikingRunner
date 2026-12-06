class_name Settings
## Player settings and records, kept on the device (user://settings.cfg).

const FILE := "user://settings.cfg"

static var volume := 0.8 ## 0..1, the whole game
static var vibration := true ## a short buzz when you are hit
static var swipe := 1.0 ## swipe length needed, 0.5 (short) .. 1.5 (long)
static var show_fps := false
static var best_distance := 0
static var total_coins := 0
static var skip_menu := false ## "Spill igjen" goes straight into a new run
static var _loaded := false


static func load_all() -> void:
	if _loaded:
		return
	_loaded = true
	var file := ConfigFile.new()
	if file.load(FILE) == OK:
		volume = file.get_value("settings", "volume", volume)
		vibration = file.get_value("settings", "vibration", vibration)
		swipe = file.get_value("settings", "swipe", swipe)
		show_fps = file.get_value("settings", "show_fps", show_fps)
		best_distance = file.get_value("records", "best_distance", best_distance)
		total_coins = file.get_value("records", "total_coins", total_coins)
	apply()


static func save() -> void:
	var file := ConfigFile.new()
	file.set_value("settings", "volume", volume)
	file.set_value("settings", "vibration", vibration)
	file.set_value("settings", "swipe", swipe)
	file.set_value("settings", "show_fps", show_fps)
	file.set_value("records", "best_distance", best_distance)
	file.set_value("records", "total_coins", total_coins)
	file.save(FILE)
	apply()


static func apply() -> void:
	AudioServer.set_bus_mute(0, volume <= 0.0)
	AudioServer.set_bus_volume_db(0, linear_to_db(maxf(volume, 0.001)))


## Adds a finished run. Returns true for a new best distance.
static func record(distance: int, coins: int) -> bool:
	total_coins += coins
	var best := distance > best_distance
	if best:
		best_distance = distance
	save()
	return best


static func buzz(ms: int) -> void:
	if vibration:
		Input.vibrate_handheld(ms)
