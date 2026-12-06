class_name Menus
extends CanvasLayer
## Start menu, settings, pause and game over: one panel in the middle of the
## screen, rebuilt for each screen. Works held upright and on its side.

signal play_pressed
signal resume_pressed
signal menu_pressed
signal again_pressed
signal continue_pressed

var tuning: GameTuning ## for resetting the camera from the settings
var _root := Control.new()
var _dim := ColorRect.new()
var _panel := PanelContainer.new()
var _list := VBoxContainer.new()
var _back := Callable() ## where the settings screen returns to
var screen := "" ## "", "start", "settings", "pause", "over"
var update_button: Button ## the updater's offer, shown inside the start and game-over panels


func _ready() -> void:
	layer = 4
	_root.theme = UiTheme.get_theme()
	_root.set_anchors_preset(Control.PRESET_FULL_RECT)
	_root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_root)
	_dim.set_anchors_preset(Control.PRESET_FULL_RECT)
	_root.add_child(_dim)
	var center := CenterContainer.new()
	center.set_anchors_preset(Control.PRESET_FULL_RECT)
	center.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_root.add_child(center)
	center.add_child(_panel)
	_list.custom_minimum_size = Vector2(520, 0)
	_list.add_theme_constant_override("separation", 18)
	_panel.add_child(_list)
	hide_all()


func hide_all() -> void:
	screen = ""
	_root.visible = false


func _open(name: String, dim: float) -> void:
	screen = name
	_root.visible = true
	_dim.color = Color(0, 0, 0, dim)
	if update_button != null and update_button.get_parent() == _list:
		_list.remove_child(update_button)
	for child in _list.get_children():
		_list.remove_child(child)
		child.queue_free()


func _gap(height: float) -> void:
	var c := Control.new()
	c.custom_minimum_size = Vector2(0, height)
	_list.add_child(c)


func show_start() -> void:
	_open("start", 0.25)
	_list.add_child(UiTheme.title("VIKING RUNNER", 76))
	_list.add_child(UiTheme.label("Løp fra trollet", 28, UiTheme.DIM))
	_gap(10)
	var best := UiTheme.label("Rekord: %d m     Mynter: %d" % [Settings.best_distance, Settings.total_coins], 28)
	_list.add_child(best)
	_list.add_child(UiTheme.label(_rune_text(), 24, Color(0.35, 0.95, 1.0)))
	_gap(10)
	_list.add_child(UiTheme.button("SPILL", func() -> void: play_pressed.emit(), true))
	_list.add_child(UiTheme.button("Oppgraderinger", func() -> void: show_shop(show_start)))
	_list.add_child(UiTheme.button("Innstillinger", func() -> void: show_settings(show_start)))
	_offer_update()
	_gap(4)
	_list.add_child(UiTheme.label("Sveip for å bytte fil, hoppe og skli", 22, UiTheme.DIM))


## Runes found, and what they give: a heart more in the 2D sections per 9.
static func _rune_text() -> String:
	var text := "Runer: %d" % Settings.total_runes
	if Settings.bonus_hearts() < 2:
		var next := (Settings.bonus_hearts() + 1) * Settings.RUNES_PER_HEART
		text += "  (%d gir et ekstra hjerte)" % next
	else:
		text += "  (+2 hjerter)"
	return text


## Upgrades bought with saved coins.
func show_shop(back: Callable) -> void:
	_open("shop", 0.5)
	_list.add_child(UiTheme.title("OPPGRADERINGER", 52))
	_list.add_child(UiTheme.label("Mynter: %d" % Settings.total_coins, 30, UiTheme.GOLD))
	_gap(6)
	_upgrade("Startskjold", "Skjold de første %d s av hvert løp",
		Settings.shield_level, Settings.SHIELD_PRICES,
		func(level: int) -> String: return "%d" % Settings.SHIELD_SECONDS[level],
		func() -> void: Settings.shield_level += 1, back)
	_upgrade("Billigere fortsett", "Fortsett koster %s mindre",
		Settings.discount_level, Settings.DISCOUNT_PRICES,
		func(level: int) -> String: return "%d %%" % roundi(Settings.DISCOUNT_SHARE[level] * 100.0),
		func() -> void: Settings.discount_level += 1, back)
	_gap(6)
	_list.add_child(UiTheme.button("TILBAKE", func() -> void: back.call(), true))


func _upgrade(name: String, what: String, level: int, prices: Array, amount: Callable, buy: Callable, back: Callable) -> void:
	var maxed := level >= prices.size()
	var shown := level if maxed else level + 1
	_list.add_child(UiTheme.label("%s  (%d/%d)" % [name, level, prices.size()], 30))
	_list.add_child(UiTheme.label(what % amount.call(shown), 22, UiTheme.DIM))
	if maxed:
		_list.add_child(UiTheme.label("Fullt oppgradert", 24, UiTheme.GOLD))
		return
	var price: int = prices[level]
	var b := UiTheme.button("Kjøp for %d mynter" % price, func() -> void:
		if Settings.spend(price):
			buy.call()
			Settings.save()
			show_shop(back))
	b.disabled = Settings.total_coins < price
	_list.add_child(b)


func _offer_update() -> void:
	if update_button == null:
		return
	if update_button.get_parent() != null:
		update_button.get_parent().remove_child(update_button)
	_list.add_child(update_button)


func show_pause() -> void:
	_open("pause", 0.5)
	_list.add_child(UiTheme.title("PAUSE"))
	_gap(10)
	_list.add_child(UiTheme.button("FORTSETT", func() -> void: resume_pressed.emit(), true))
	_list.add_child(UiTheme.button("Innstillinger", func() -> void: show_settings(show_pause)))
	_list.add_child(UiTheme.button("Til menyen", func() -> void: menu_pressed.emit()))


## price: coins to continue; wallet: coins saved.
func show_over(crashed: bool, distance: int, coins: int, new_best: bool, price: int, wallet: int) -> void:
	_open("over", 0.45)
	var head := UiTheme.title("KRASJ!" if crashed else "TATT AV TROLLET!", 64)
	head.add_theme_color_override("font_color", UiTheme.DANGER.lightened(0.15))
	_list.add_child(head)
	_list.add_child(UiTheme.label("%d m" % distance, 72))
	_list.add_child(UiTheme.label("%d mynter" % coins, 32, UiTheme.GOLD))
	if new_best:
		_list.add_child(UiTheme.label("Ny rekord!", 36, UiTheme.GOLD))
	else:
		_list.add_child(UiTheme.label("Rekord: %d m" % Settings.best_distance, 28, UiTheme.DIM))
	_gap(10)
	var afford := wallet >= price
	var go_on := UiTheme.button("FORTSETT  –  %d mynter" % price, func() -> void: continue_pressed.emit(), afford)
	if not afford:
		go_on.text = "Fortsett: %d mynter (du har %d)" % [price, wallet]
		go_on.disabled = true
		go_on.add_theme_font_size_override("font_size", 26)
	_list.add_child(go_on)
	# Side by side, so the panel still fits lying down with an update offer too.
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 14)
	var again := UiTheme.button("SPILL IGJEN" if not afford else "Spill igjen",
		func() -> void: again_pressed.emit(), not afford)
	var menu := UiTheme.button("Menyen", func() -> void: menu_pressed.emit())
	again.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	again.size_flags_stretch_ratio = 1.5
	menu.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(again)
	row.add_child(menu)
	_list.add_child(row)
	_offer_update()


func show_settings(back: Callable) -> void:
	_back = back
	_open("settings", 0.5)
	_list.add_child(UiTheme.title("INNSTILLINGER", 52))
	_slider("Lyd", 0.0, 1.0, 0.05, Settings.volume,
		func(v: float) -> String: return "%d %%" % roundi(v * 100.0),
		func(v: float) -> void:
			Settings.volume = v
			Settings.apply())
	_slider("Musikk", 0.0, 1.0, 0.05, Settings.music,
		func(v: float) -> String: return "%d %%" % roundi(v * 100.0),
		func(v: float) -> void:
			Settings.music = v
			Settings.apply())
	_slider("Sveip", 0.5, 1.5, 0.1, Settings.swipe,
		func(v: float) -> String: return "kort" if v < 0.8 else ("lang" if v > 1.2 else "normal"),
		func(v: float) -> void: Settings.swipe = v)
	_check("Vibrasjon når du blir truffet", Settings.vibration,
		func(on: bool) -> void:
			Settings.vibration = on
			if on:
				Settings.buzz(60))
	_check("Vis FPS", Settings.show_fps, func(on: bool) -> void: Settings.show_fps = on)
	var camera := UiTheme.button("Tilbakestill kamera", func() -> void:
		if tuning != null:
			DebugPanel.reset_camera(tuning))
	camera.tooltip_text = "Stående kamera tilbake til standard"
	_list.add_child(camera)
	_list.add_child(UiTheme.button("TILBAKE", func() -> void:
		Settings.save()
		_back.call(), true))


func _slider(text: String, low: float, high: float, step: float, value: float,
		shown: Callable, changed: Callable) -> void:
	# Name, slider and value on one row, so the screen fits lying down too.
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 16)
	var name_label := Label.new()
	name_label.text = text
	name_label.custom_minimum_size = Vector2(90, 0)
	row.add_child(name_label)
	var slider := HSlider.new()
	slider.min_value = low
	slider.max_value = high
	slider.step = step
	slider.value = value
	slider.custom_minimum_size = Vector2(0, 52)
	slider.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	slider.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	row.add_child(slider)
	var value_label := Label.new()
	value_label.text = shown.call(value)
	value_label.custom_minimum_size = Vector2(110, 0)
	value_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	value_label.add_theme_color_override("font_color", UiTheme.GOLD)
	row.add_child(value_label)
	slider.value_changed.connect(func(v: float) -> void:
		value_label.text = shown.call(v)
		changed.call(v))
	_list.add_child(row)


func _check(text: String, on: bool, changed: Callable) -> void:
	var check := CheckButton.new()
	check.text = text
	check.button_pressed = on
	check.custom_minimum_size = Vector2(0, 52)
	check.toggled.connect(changed)
	_list.add_child(check)
