class_name Settings
## Player settings and records, kept on the device (user://settings.cfg).

static var file_path := "user://settings.cfg" ## tests save to a file of their own

static var volume := 0.8 ## 0..1, sound effects
static var music := 0.6 ## 0..1, music
static var vibration := true ## a short buzz when you are hit
static var swipe := 1.0 ## swipe length needed, 0.5 (short) .. 1.5 (long)
static var show_fps := false
static var graphics := 1 ## Graphics.LOW, MEDIUM or HIGH (the GRAFIKK setting)
static var best_distance := 0
static var total_coins := 0
static var total_runes := 0 ## runes found in the 2D sections, all runs
static var next_level := 0 ## the 2D level the next gate leads to; on to the next once finished
static var chapters_open: Array = [] ## chapters a run has reached (Chapters); the first is always open
static var chapter := "fjord" ## the chapter runs start in
static var seen_platform := false ## the controls hint shows the first time only
static var shield_level := 0 ## upgrade: a shield at the start of every run
static var discount_level := 0 ## upgrade: continuing costs less
const SHIELD_PRICES := [300, 900, 2000]
const SHIELD_SECONDS := [0.0, 4.0, 8.0, 12.0]
const DISCOUNT_PRICES := [500, 1500]
const DISCOUNT_SHARE := [0.0, 0.25, 0.5]
const RUNES_PER_HEART := 9 ## every 9 runes found: one more heart in the 2D sections (2 at most)
static var skip_menu := false ## "Spill igjen" goes straight into a new run
static var _loaded := false
static var persist := true ## tests turn this off, so they never touch the saved file


static func load_all() -> void:
	if _loaded or not persist:
		return
	_loaded = true
	var file := ConfigFile.new()
	if file.load(file_path) == OK:
		volume = file.get_value("settings", "volume", volume)
		music = file.get_value("settings", "music", music)
		vibration = file.get_value("settings", "vibration", vibration)
		swipe = file.get_value("settings", "swipe", swipe)
		show_fps = file.get_value("settings", "show_fps", show_fps)
		graphics = clampi(file.get_value("settings", "graphics", graphics), 0, 2)
		best_distance = file.get_value("records", "best_distance", best_distance)
		total_coins = file.get_value("records", "total_coins", total_coins)
		total_runes = file.get_value("records", "total_runes", total_runes)
		next_level = file.get_value("records", "next_level", next_level)
		seen_platform = file.get_value("records", "seen_platform", seen_platform)
		chapters_open = Array(file.get_value("records", "chapters_open", chapters_open))
		chapter = str(file.get_value("records", "chapter", chapter))
		shield_level = file.get_value("upgrades", "shield", shield_level)
		discount_level = file.get_value("upgrades", "discount", discount_level)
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
	file.set_value("settings", "graphics", graphics)
	file.set_value("records", "best_distance", best_distance)
	file.set_value("records", "total_coins", total_coins)
	file.set_value("records", "total_runes", total_runes)
	file.set_value("records", "next_level", next_level)
	file.set_value("records", "seen_platform", seen_platform)
	file.set_value("records", "chapters_open", chapters_open)
	file.set_value("records", "chapter", chapter)
	file.set_value("upgrades", "shield", shield_level)
	file.set_value("upgrades", "discount", discount_level)
	file.save(file_path)
	apply()


static func apply() -> void:
	Sound.ensure_buses()
	for pair: Array in [["Sfx", volume], ["Music", music]]:
		var bus := AudioServer.get_bus_index(pair[0])
		AudioServer.set_bus_mute(bus, pair[1] <= 0.0)
		AudioServer.set_bus_volume_db(bus, linear_to_db(maxf(pair[1], 0.001)))


static func start_shield() -> float:
	return SHIELD_SECONDS[clampi(shield_level, 0, 3)]


static func discount() -> float:
	return DISCOUNT_SHARE[clampi(discount_level, 0, 2)]


static func bonus_hearts() -> int:
	return mini(2, total_runes / RUNES_PER_HEART)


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
