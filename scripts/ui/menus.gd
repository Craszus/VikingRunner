class_name Menus
extends CanvasLayer
## Start menu, chapter map, shop, settings, controls, pause and game over, in
## the look of docs/references/ui_*.jpg (see UiTheme): one wooden panel under
## a carved header board, rebuilt for each screen. Works held upright and on
## its side (wide screens lay their content out in two columns), stays
## inside the safe area, and scrolls if a screen is ever too tall.
##
## Behind the panel: a warm blurred longhouse on the start menu and the
## screens opened from it, the game itself blurred and dimmed in a run.

signal chapter_chosen(id: String) ## START on the chapter map
signal resume_pressed
signal menu_pressed
signal again_pressed
signal continue_pressed
signal graphics_changed ## the GRAFIKK setting was moved

const HEADER := 104.0 ## height of the header board
const OVERLAP := 36.0 ## how far the board lies over the top of the panel
const SIDE := 26.0 ## how far the board reaches out past the panel on each side
const BLUR := "
shader_type canvas_item;
// The game behind the panel, out of focus and dimmed: a few taps of a small
// copy of the screen (its mipmaps), so it costs little and only on a menu.
uniform sampler2D screen : hint_screen_texture, filter_linear_mipmap, repeat_disable;
uniform float dim = 0.5;
void fragment() {
	vec2 px = SCREEN_PIXEL_SIZE * 7.0;
	vec3 c = textureLod(screen, SCREEN_UV, 3.5).rgb * 0.28;
	c += textureLod(screen, SCREEN_UV + vec2(px.x, px.y), 3.0).rgb * 0.18;
	c += textureLod(screen, SCREEN_UV + vec2(-px.x, px.y), 3.0).rgb * 0.18;
	c += textureLod(screen, SCREEN_UV + vec2(px.x, -px.y), 3.0).rgb * 0.18;
	c += textureLod(screen, SCREEN_UV + vec2(-px.x, -px.y), 3.0).rgb * 0.18;
	float edge = 1.0 - 0.45 * smoothstep(0.25, 0.85, length(SCREEN_UV - 0.5));
	COLOR = vec4(c * dim * edge * vec3(1.0, 0.95, 0.88), 1.0);
}
"

var tuning: GameTuning ## for resetting the camera from the settings
var screen := "" ## "", "start", "chapters", "shop", "settings", "controls", "pause", "over"
var update_button: Button ## the updater's offer, shown inside the start and game-over panels

var _root := Control.new()
var _warm := TextureRect.new() ## the longhouse behind the start menu
var _blur := ColorRect.new() ## the game, blurred
var _map := ChapterMap.new()
var _margin := MarginContainer.new()
var _frame := VBoxContainer.new()
var _header := Panel.new()
var _title: Label
var _ravens: Array[TextureRect] = []
var _hammer: TextureRect
var _panel := PanelContainer.new()
var _scroll := ScrollContainer.new()
var _list := VBoxContainer.new()
var _back := Callable() ## where a screen opened from another returns to
var _again := Callable() ## shows the screen that is up once more (the screen was turned)
var _in_game := false ## behind the panel: the run (blurred), not the longhouse
var _wide := true ## the screen lies on its side
var _width := 440.0 ## of the content of the screen that is up
var _view := Vector2.ZERO


func _ready() -> void:
	layer = 4
	_root.theme = UiTheme.get_theme()
	_root.set_anchors_preset(Control.PRESET_FULL_RECT)
	_root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_root)

	_warm.texture = load("res://textures/ui/ui_backdrop.png")
	_warm.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_warm.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	_warm.set_anchors_preset(Control.PRESET_FULL_RECT)
	_root.add_child(_warm)
	var blur := ShaderMaterial.new()
	blur.shader = Shader.new()
	blur.shader.code = BLUR
	_blur.material = blur
	_blur.set_anchors_preset(Control.PRESET_FULL_RECT)
	_root.add_child(_blur)

	_map.visible = false
	_map.chosen.connect(func(id: String) -> void: chapter_chosen.emit(id))
	_map.closed.connect(show_start)
	_root.add_child(_map)

	_margin.set_anchors_preset(Control.PRESET_FULL_RECT)
	_margin.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_root.add_child(_margin)
	var center := CenterContainer.new()
	center.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_margin.add_child(center)
	_frame.add_theme_constant_override("separation", -int(OVERLAP))
	center.add_child(_frame)

	# The header board lies over the top of the panel, a little wider than it.
	_header.add_theme_stylebox_override("panel", UiTheme.header_box())
	_header.custom_minimum_size = Vector2(0, HEADER)
	_header.z_index = 1
	_header.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_frame.add_child(_header)
	_title = UiTheme.carved("", 64)
	_title.set_anchors_preset(Control.PRESET_FULL_RECT)
	_title.offset_top = -4.0
	_title.offset_bottom = -8.0
	_header.add_child(_title)
	for side in 2:
		var raven := UiTheme.icon("raven_l" if side == 0 else "raven_r", Vector2(64, 60))
		raven.set_anchors_preset(Control.PRESET_CENTER_LEFT if side == 0 else Control.PRESET_CENTER_RIGHT)
		raven.offset_left = 112.0 if side == 0 else -176.0
		raven.offset_right = raven.offset_left + 64.0
		raven.offset_top = -36.0
		raven.offset_bottom = 24.0
		_header.add_child(raven)
		_ravens.append(raven)
	_hammer = UiTheme.icon("hammer", Vector2(70, 92))
	_hammer.set_anchors_preset(Control.PRESET_CENTER_BOTTOM)
	_hammer.offset_left = -35.0
	_hammer.offset_right = 35.0
	_hammer.offset_top = -24.0
	_hammer.offset_bottom = 68.0
	_header.add_child(_hammer)

	var body := MarginContainer.new()
	body.add_theme_constant_override("margin_left", int(SIDE))
	body.add_theme_constant_override("margin_right", int(SIDE))
	_frame.add_child(body)
	body.add_child(_panel)
	_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	_scroll.vertical_scroll_mode = ScrollContainer.SCROLL_MODE_SHOW_NEVER
	_panel.add_child(_scroll)
	_list.add_theme_constant_override("separation", 12)
	_list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_scroll.add_child(_list)
	get_viewport().size_changed.connect(_on_resized)
	hide_all()


func hide_all() -> void:
	screen = ""
	_again = Callable()
	_root.visible = false


## The screen was turned or resized: what is up is laid out again.
func _on_resized() -> void:
	if screen != "" and _again.is_valid() and get_viewport().get_visible_rect().size != _view:
		_again.call()


## Back out of a screen opened from another (Android's back gesture, Esc).
func go_back() -> void:
	if screen == "chapters":
		show_start()
	elif screen in ["shop", "settings", "controls"] and _back.is_valid():
		Settings.save()
		_back.call()


## Clears the panel for a new screen. `width`: of its content, if the screen
## has room; `wide_width`: when the screen lies on its side (two columns).
func _open(name: String, heading: String, width: float, wide_width := 0.0, ravens := false, hammer := false) -> void:
	screen = name
	_root.visible = true
	_view = get_viewport().get_visible_rect().size
	_wide = _view.x > _view.y
	var inset := UiTheme.safe_insets(get_viewport())
	for pair: Array in [["margin_left", inset.x], ["margin_top", inset.y], ["margin_right", inset.z], ["margin_bottom", inset.w]]:
		_margin.add_theme_constant_override(pair[0], int(pair[1]) + 6)
	_warm.visible = not _in_game
	_blur.visible = _in_game
	_map.visible = false
	_margin.visible = true
	if update_button != null and update_button.get_parent() != null:
		update_button.get_parent().remove_child(update_button)
	for child in _list.get_children():
		_list.remove_child(child)
		child.queue_free()
	var box := UiTheme.panel_box()
	var room := _view.x - inset.x - inset.z - 12.0 - SIDE * 2.0 - box.content_margin_left - box.content_margin_right
	_width = minf(wide_width if _wide and wide_width > 0.0 else width, room)
	_list.custom_minimum_size = Vector2(_width, 0)
	_list.add_theme_constant_override("separation", 12)
	for raven in _ravens:
		raven.visible = ravens
	_hammer.visible = hammer
	_title.text = heading
	var free := _width + box.content_margin_left + box.content_margin_right + SIDE * 2.0 - 250.0 - (150.0 if ravens else 0.0)
	_title.add_theme_font_size_override("font_size", UiTheme.fit_size(heading, free, 66))
	if hammer:
		_gap(40)
	_scroll.scroll_vertical = 0


## Once a screen's content is in: the panel takes its height, or as much of
## it as the screen has room for (the rest scrolls).
func _fit() -> void:
	var box := UiTheme.panel_box()
	var inset := UiTheme.safe_insets(get_viewport())
	var room := _view.y - inset.y - inset.w - 12.0 - HEADER + OVERLAP - box.content_margin_top - box.content_margin_bottom
	var need := _list.get_combined_minimum_size().y
	_scroll.custom_minimum_size = Vector2(_width, minf(need, room))


func _gap(height: float, to: Control = null) -> void:
	var c := Control.new()
	c.custom_minimum_size = Vector2(0, height)
	c.mouse_filter = Control.MOUSE_FILTER_IGNORE
	(to if to != null else _list).add_child(c)


## Side by side when the screen lies on its side, else under each other.
func _columns(separation := 28) -> BoxContainer:
	var box: BoxContainer = HBoxContainer.new() if _wide else VBoxContainer.new()
	box.add_theme_constant_override("separation", separation if _wide else 12)
	_list.add_child(box)
	return box


func _column(parent: BoxContainer, separation := 12) -> VBoxContainer:
	var column := VBoxContainer.new()
	column.add_theme_constant_override("separation", separation)
	column.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	parent.add_child(column)
	return column


func show_start() -> void:
	_in_game = false
	_again = show_start
	_open("start", "VIKING RUNNER", 470.0, 860.0)
	_list.add_child(UiTheme.label("Løp fra trollet", 28, UiTheme.DIM))
	_list.add_child(UiTheme.label("Rekord: %d m     Mynter: %d" % [Settings.best_distance, Settings.total_coins], 34))
	_list.add_child(UiTheme.label(_rune_text(), 26, UiTheme.DIM))
	_gap(2)
	var play := UiTheme.button("SPILL", show_chapters, "m_play", true)
	var buttons: Array[Button] = [
		UiTheme.button("Oppgraderinger", func() -> void: show_shop(show_start), "m_shop"),
		UiTheme.button("Kontroller", func() -> void: show_controls(show_start), "m_controls"),
		UiTheme.button("Innstillinger", func() -> void: show_settings(show_start), "m_settings")]
	if _wide:
		# Two columns: the way into the game on the left.
		var row := _columns()
		var left := _column(row)
		left.add_child(play)
		left.add_child(buttons[0])
		var right := _column(row)
		_gap(UiTheme.PRIMARY_HEIGHT - UiTheme.BUTTON_HEIGHT - 12.0, right)
		right.add_child(buttons[1])
		right.add_child(buttons[2])
	else:
		_list.add_child(play)
		for b in buttons:
			_list.add_child(b)
	_offer_update()
	_fit()


## Runes found, and what they give: a heart more in the 2D sections per 9.
static func _rune_text() -> String:
	var text := "Runer: %d" % Settings.total_runes
	if Settings.bonus_hearts() < 2:
		var next := (Settings.bonus_hearts() + 1) * Settings.RUNES_PER_HEART
		text += "  (%d gir et ekstra hjerte)" % next
	else:
		text += "  (+2 hjerter)"
	return text


## The map of chapters: pick where the run starts, then START.
func show_chapters() -> void:
	_in_game = false
	_again = show_chapters
	screen = "chapters"
	_root.visible = true
	_view = get_viewport().get_visible_rect().size
	_warm.visible = false
	_blur.visible = false
	_margin.visible = false
	_map.visible = true
	_map.selected = Chapters.start()
	_map.build()


## Upgrades bought with saved coins.
func show_shop(back: Callable) -> void:
	_back = back
	_again = show_shop.bind(back)
	_open("shop", "OPPGRADERINGER", 470.0, 900.0)
	_list.add_child(UiTheme.label("Mynter: %d" % Settings.total_coins, 32))
	var row := _columns()
	_upgrade(_column(row, 8), "m_shield", "Startskjold", "Skjold de første %s s av hvert løp",
		Settings.shield_level, Settings.SHIELD_PRICES,
		func(level: int) -> String: return "%d" % Settings.SHIELD_SECONDS[level],
		func() -> void: Settings.shield_level += 1, back)
	_upgrade(_column(row, 8), "m_buy", "Billigere fortsett", "Fortsett koster %s mindre",
		Settings.discount_level, Settings.DISCOUNT_PRICES,
		func(level: int) -> String: return "%d %%" % roundi(Settings.DISCOUNT_SHARE[level] * 100.0),
		func() -> void: Settings.discount_level += 1, back)
	_gap(2)
	_list.add_child(_narrow(UiTheme.button("TILBAKE", func() -> void: back.call(), "m_back")))
	_fit()


## One upgrade: its medallion, name and level, what the next level gives, and its price.
func _upgrade(to: VBoxContainer, medal: String, name: String, what: String, level: int, prices: Array,
		amount: Callable, buy: Callable, back: Callable) -> void:
	var maxed := level >= prices.size()
	var shown := level if maxed else level + 1
	var head := HBoxContainer.new()
	head.add_theme_constant_override("separation", 12)
	head.alignment = BoxContainer.ALIGNMENT_CENTER
	head.add_child(UiTheme.icon(medal, Vector2(64, 64)))
	var words := VBoxContainer.new()
	words.add_theme_constant_override("separation", 0)
	var title := UiTheme.label(name, 34)
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
	words.add_child(title)
	var steps := UiTheme.label("Nivå %d av %d" % [level, prices.size()], 24, UiTheme.DIM)
	steps.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
	words.add_child(steps)
	head.add_child(words)
	to.add_child(head)
	var effect := what % amount.call(shown)
	to.add_child(UiTheme.label(effect, UiTheme.fit_size(effect, _width if not _wide else _width * 0.5 - 14.0, 25), UiTheme.DIM))
	if maxed:
		var done := UiTheme.label("Fullt oppgradert", 28)
		done.custom_minimum_size = Vector2(0, UiTheme.BUTTON_HEIGHT)
		done.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		to.add_child(done)
		return
	var price: int = prices[level]
	var b := UiTheme.button("Kjøp: %d mynter" % price, func() -> void:
		if Settings.spend(price):
			buy.call()
			Settings.save()
			show_shop(back), "m_buy")
	b.set_meta("base_size", 36)
	_enable(b, Settings.total_coins >= price)
	to.add_child(b)


## A button that cannot be used is grey all through, its medallion too.
static func _enable(b: Button, on: bool) -> void:
	b.disabled = not on
	b.modulate = Color.WHITE if on else Color(0.8, 0.8, 0.83)


## A button no wider than a single column, in the middle of a wide panel.
func _narrow(b: Button) -> Control:
	if not _wide:
		return b
	b.custom_minimum_size.x = 420.0
	var center := CenterContainer.new()
	center.add_child(b)
	return center


func _offer_update() -> void:
	if update_button == null:
		return
	if update_button.get_parent() != null:
		update_button.get_parent().remove_child(update_button)
	if not update_button.has_meta("dressed"):
		UiTheme.dress(update_button, "m_update")
		update_button.set_meta("base_size", 32)
		update_button.set_meta("dressed", true)
	_list.add_child(update_button)


func show_pause() -> void:
	_in_game = true
	_again = show_pause
	_open("pause", "PAUSE", 390.0, 0.0, true, true)
	_list.add_theme_constant_override("separation", 16)
	(_blur.material as ShaderMaterial).set_shader_parameter("dim", 0.5)
	_list.add_child(UiTheme.button("FORTSETT", func() -> void: resume_pressed.emit(), "m_rune", true))
	_list.add_child(UiTheme.button("KONTROLLER", func() -> void: show_controls(show_pause), "m_controls"))
	_list.add_child(UiTheme.button("INNSTILLINGER", func() -> void: show_settings(show_pause), "m_settings"))
	_list.add_child(UiTheme.button("TIL HOVEDMENY", func() -> void: menu_pressed.emit(), "m_ship"))
	_fit()


## price: coins to continue; wallet: coins saved.
func show_over(crashed: bool, distance: int, coins: int, new_best: bool, price: int, wallet: int) -> void:
	_in_game = true
	_again = show_over.bind(crashed, distance, coins, new_best, price, wallet)
	_open("over", "KRASJ!" if crashed else "TATT AV TROLLET!", 470.0, 760.0)
	(_blur.material as ShaderMaterial).set_shader_parameter("dim", 0.45)
	var afford := wallet >= price
	var go_on := UiTheme.button("FORTSETT: %d mynter" % price, func() -> void: continue_pressed.emit(), "m_rune", afford)
	if not afford:
		go_on.text = "Fortsett: %d mynter (du har %d)" % [price, wallet]
		go_on.set_meta("base_size", 30)
		_enable(go_on, false)
	var again := UiTheme.button("Spill igjen", func() -> void: again_pressed.emit(), "m_again", not afford)
	var menu := UiTheme.button("Menyen", func() -> void: menu_pressed.emit(), "m_ship")
	var score := VBoxContainer.new()
	score.add_theme_constant_override("separation", 0)
	score.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	score.alignment = BoxContainer.ALIGNMENT_CENTER
	score.add_child(UiTheme.title("%d m" % distance, 78))
	score.add_child(UiTheme.label("%d mynter" % coins, 32))
	if new_best:
		score.add_child(UiTheme.label("Ny rekord!", 36))
	else:
		score.add_child(UiTheme.label("Rekord: %d m" % Settings.best_distance, 26, UiTheme.DIM))
	if _wide:
		# The result on the left, what to do next on the right.
		var row := _columns()
		row.add_child(score)
		var right := _column(row)
		right.size_flags_stretch_ratio = 1.25
		right.add_child(go_on)
		right.add_child(again)
		right.add_child(menu)
	else:
		_list.add_child(score)
		_gap(4)
		_list.add_child(go_on)
		_list.add_child(again)
		_list.add_child(menu)
	_offer_update()
	_fit()


func show_settings(back: Callable) -> void:
	_back = back
	_again = show_settings.bind(back)
	_open("settings", "INNSTILLINGER", 470.0, 920.0)
	var row := _columns(40)
	var left := _column(row, 6)
	_slider(left, "Lydstyrke", "horn", "speaker", 0.0, 1.0, 0.05, Settings.volume,
		func(v: float) -> String: return "%d %%" % roundi(v * 100.0),
		func(v: float) -> void:
			Settings.volume = v
			Settings.apply())
	_slider(left, "Musikk", "harp", "lute", 0.0, 1.0, 0.05, Settings.music,
		func(v: float) -> String: return "%d %%" % roundi(v * 100.0),
		func(v: float) -> void:
			Settings.music = v
			Settings.apply())
	_slider(left, "Sveip", "", "", 0.5, 1.5, 0.1, Settings.swipe,
		func(v: float) -> String: return "kort" if v < 0.8 else ("lang" if v > 1.2 else "normal"),
		func(v: float) -> void: Settings.swipe = v)
	var right := _column(row, 6)
	right.add_child(UiTheme.label("Grafikk", 34))
	var graphics := UiWidgets.Pick.new()
	graphics.options = Graphics.NAMES
	graphics.selected = Settings.graphics
	graphics.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	graphics.custom_minimum_size.x = minf(UiWidgets.Pick.WIDTH, _width)
	graphics.chosen.connect(func(index: int) -> void:
		Settings.graphics = index
		graphics_changed.emit())
	right.add_child(graphics)
	_gap(4, right)
	_switch(right, "Vibrasjon ved treff", Settings.vibration,
		func(on: bool) -> void:
			Settings.vibration = on
			if on:
				Settings.buzz(60))
	_switch(right, "Vis FPS", Settings.show_fps, func(on: bool) -> void: Settings.show_fps = on)
	_gap(2)
	var buttons := _columns(20)
	var camera := UiTheme.button("Tilbakestill kamera", func() -> void:
		if tuning != null:
			DebugPanel.reset_camera(tuning), "m_camera")
	camera.set_meta("base_size", 36)
	camera.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	buttons.add_child(camera)
	var done := UiTheme.button("TILBAKE", func() -> void:
		Settings.save()
		_back.call(), "m_back")
	done.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	buttons.add_child(done)
	_fit()


## The name with its value over a groove with a shield to drag; a small
## picture at each end where there is one (a piece of the atlas).
func _slider(to: VBoxContainer, text: String, low_icon: String, high_icon: String, low: float, high: float,
		step: float, value: float, shown: Callable, changed: Callable) -> void:
	var name_label := UiTheme.label("%s: %s" % [text, shown.call(value)], 34)
	to.add_child(name_label)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 10)
	# (An empty place where there is no picture, so every groove is as long.)
	row.add_child(UiTheme.icon(low_icon, Vector2(46, 46)) if low_icon != "" else _space(46))
	var slider := UiWidgets.Slide.new()
	slider.min_value = low
	slider.max_value = high
	slider.step = step
	slider.value = value
	slider.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(slider)
	row.add_child(UiTheme.icon(high_icon, Vector2(46, 46)) if high_icon != "" else _space(46))
	slider.value_changed.connect(func(v: float) -> void:
		name_label.text = "%s: %s" % [text, shown.call(v)]
		changed.call(v))
	to.add_child(row)


func _space(width: float) -> Control:
	var c := Control.new()
	c.custom_minimum_size = Vector2(width, 0)
	c.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return c


func _switch(to: VBoxContainer, text: String, on: bool, changed: Callable) -> void:
	var switch := UiWidgets.Toggle.new()
	switch.text = text
	switch.button_pressed = on
	switch.toggled.connect(changed)
	to.add_child(switch)


## How the game is played: the run and the 2D sections, on a phone and with keys.
func show_controls(back: Callable) -> void:
	_back = back
	_again = show_controls.bind(back)
	_open("controls", "KONTROLLER", 480.0, 940.0)
	var row := _columns(36)
	var run := _column(row, 6)
	run.add_child(UiTheme.label("Løpet", 34))
	_control(run, "m_swipe", "Sveip til siden", "Bytt fil")
	_control(run, "m_jump", "Sveip opp", "Hopp")
	_control(run, "m_slide", "Sveip ned", "Skli")
	run.add_child(_keys("PC: piltaster eller WASD, mellomrom hopper"))
	run.add_child(_keys("Esc eller P: pause"))
	var room := _column(row, 6)
	room.add_child(UiTheme.label("2D-delene", 34))
	_control(room, "m_stick", "Spak", "Gå og klatre, ned + hopp: gjennom planker")
	_control(room, "m_jump", "Hopp", "Hold for å hoppe høyere")
	_control(room, "m_axe", "Øks", "Hugg og trekk i spaker")
	_control(room, "m_shield", "Skjold", "Hold for å stoppe angrep forfra")
	room.add_child(_keys("PC: piltaster/WASD, mellomrom: hopp,"))
	room.add_child(_keys("E eller J: øks, Shift eller L: skjold"))
	_gap(2)
	_list.add_child(_narrow(UiTheme.button("TILBAKE", func() -> void: back.call(), "m_back")))
	_fit()


## One control: its medallion, what you do and what it does.
func _control(to: VBoxContainer, medal: String, what: String, does: String) -> void:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 12)
	row.add_child(UiTheme.icon(medal, Vector2(60, 60)))
	var words := VBoxContainer.new()
	words.add_theme_constant_override("separation", -2)
	words.alignment = BoxContainer.ALIGNMENT_CENTER
	var room := (_width if not _wide else (_width - 36.0) * 0.5) - 74.0
	# (Lying down the screen is low: a little smaller, so nothing has to scroll.)
	var small := 2 if _wide else 0
	for pair: Array in [[what, 30 - small, UiTheme.TEXT], [does, 23 - small, UiTheme.DIM]]:
		var l := UiTheme.label(pair[0], UiTheme.fit_size(pair[0], room, pair[1]), pair[2])
		l.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
		words.add_child(l)
	row.add_child(words)
	to.add_child(row)


## The keys, in a smaller line.
func _keys(text: String) -> Label:
	var room := _width if not _wide else (_width - 36.0) * 0.5
	return UiTheme.label(text, UiTheme.fit_size(text, room, 19 if _wide else 21), Color(0.74, 0.7, 0.66))
