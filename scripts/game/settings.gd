class_name Settings
## Player settings and records, kept on the device (user://settings.cfg).

const FILE := "user://settings.cfg"

static var volume := 0.8 ## 0..1, sound effects
static var music := 0.6 ## 0..1, music
static var vibration := true ## a short buzz when you are hit
static var swipe := 1.0 ## swipe length needed, 0.5 (short) .. 1.5 (long)
static var show_fps := false
static var best_distance := 0
static var total_coins := 0
static var total_runes := 0 ## runes found in the 2D sections, all runs
static var skip_menu := false ## "Spill igjen" goes straight into a new run
static var _loaded := false
static var persist := true ## tests turn this off, so they never touch the saved file


static func load_all() -> void:
	if _loaded or not persist:
		return
	_loaded = true
	var file := ConfigFile.new()
	if file.load(FILE) == OK:
		volume = file.get_value("settings", "volume", volume)
		music = file.get_value("settings", "music", music)
		vibration = file.get_value("settings", "vibration", vibration)
		swipe = file.get_value("settings", "swipe", swipe)
		show_fps = file.get_value("settings", "show_fps", show_fps)
		best_distance = file.get_value("records", "best_distance", best_distance)
		total_coins = file.get_value("records", "total_coins", total_coins)
		total_runes = file.get_value("records", "total_runes", total_runes)
	apply()


static func save() -> void:
	if not persist:
		apply()
		return
	var file := ConfigFile.new()
	file.set_value("settings", "volume", volume)
	file.set_value("settings", "music", music)
	file.set_value("settings", "vibration", vibration)
	file.set_value("settings", "swipe", swipe)
	file.set_value("settings", "show_fps", show_fps)
	file.set_value("records", "best_distance", best_distance)
	file.set_value("records", "total_coins", total_coins)
	file.set_value("records", "total_runes", total_runes)
	file.save(FILE)
	apply()


static func apply() -> void:
	Sound.ensure_buses()
	for pair: Array in [["Sfx", volume], ["Music", music]]:
		var bus := AudioServer.get_bus_index(pair[0])
		AudioServer.set_bus_mute(bus, pair[1] <= 0.0)
		AudioServer.set_bus_volume_db(bus, linear_to_db(maxf(pair[1], 0.001)))


## Pays from the saved coins. False (and nothing paid) if there are too few.
static func spend(price: int) -> bool:
	if total_coins < price:
		return false
	total_coins -= price
	save()
	return true


## Adds a finished run (coins not added before). Returns true for a new best distance.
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
