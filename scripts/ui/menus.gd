class_name Menus
extends CanvasLayer
## Start menu, chapter map, shop, settings, controls, pause and game over, in
## the glass look (see UiTheme). The start menu lies on painted key art: on
## its side as a column on the right, upright with the buttons at the thumb.
## The other screens are one glass panel, rebuilt for each. Everything works
## held upright and on its side, stays inside the safe area, and scrolls if a
## screen is ever too tall.
##
## Behind a panel: the key art, darkened, on the screens opened from the
## start menu; the game itself blurred and dimmed in a run. While the key art
## or the map covers the whole screen the 3D world is not drawn.

signal chapter_chosen(id: String) ## START on the chapter map
signal resume_pressed
signal menu_pressed
signal again_pressed
signal continue_pressed
signal graphics_changed ## the GRAFIKK setting was moved

const KEY_WIDE := "res://textures/ui/ui_key_wide.jpg"
const KEY_TALL := "res://textures/ui/ui_key_tall.jpg"
const LOGO := "res://textures/ui/ui_logo.png"
const SPLASH := "res://textures/ui/ui_splash.png" ## the boot splash (project.godot shows the same picture)
const WARM_FRAMES := 12 ## the 3D world is drawn this long first, so its shaders are ready
const BLUR := "
shader_type canvas_item;
// The game behind the panel, out of focus and dimmed: a few taps of a small
// copy of the screen (its mipmaps), so it costs little and only on a menu.
uniform sampler2D screen : hint_screen_texture, filter_linear_mipmap, repeat_disable;
uniform float dim = 0.42;
void fragment() {
	vec2 px = SCREEN_PIXEL_SIZE * 7.0;
	vec3 c = textureLod(screen, SCREEN_UV, 3.5).rgb * 0.28;
	c += textureLod(screen, SCREEN_UV + vec2(px.x, px.y), 3.0).rgb * 0.18;
	c += textureLod(screen, SCREEN_UV + vec2(-px.x, px.y), 3.0).rgb * 0.18;
	c += textureLod(screen, SCREEN_UV + vec2(px.x, -px.y), 3.0).rgb * 0.18;
	c += textureLod(screen, SCREEN_UV + vec2(-px.x, -px.y), 3.0).rgb * 0.18;
	COLOR = vec4(mix(c, vec3(0.03, 0.07, 0.14), dim), 1.0);
}
"
const ART := "
shader_type canvas_item;
// The key art: what is near (low in the picture) drifts a little more than
// what is far, and it is shaded where the menu lies (to the right when the
// screen lies on its side, at the bottom when upright) or all over (dim).
uniform float wide = 1.0;
uniform float dim = 0.0;
void fragment() {
	vec2 uv = UV;
	uv.x += sin(TIME * 0.4) * 0.006 * pow(uv.y, 1.6);
	uv.y += sin(TIME * 0.27 + 1.0) * 0.002 * uv.y;
	vec3 c = texture(TEXTURE, uv).rgb;
	float side = clamp((SCREEN_UV.x - 0.43) * 1.05, 0.0, 0.6);
	float low = clamp((SCREEN_UV.y - 0.59) * 2.0, 0.0, 0.82);
	float shade = max(mix(low, side, wide), dim);
	COLOR = vec4(mix(c, vec3(0.03, 0.08, 0.16), shade), 1.0);
}
"

var tuning: GameTuning ## for resetting the camera from the settings
var screen := "" ## "", "start", "chapters", "shop", "settings", "controls", "pause", "over"
var update_button: Button ## the updater's offer, shown on the start menu and at game over

var _root := Control.new()
var _art := TextureRect.new() ## the key art behind the start menu
var _blur := ColorRect.new() ## the game, blurred
var _map := ChapterMap.new()
var _start := MarginContainer.new() ## the start menu
var _margin := MarginContainer.new() ## the glass panel of the other screens
var _panel := PanelContainer.new()
var _title: Label
var _scroll := ScrollContainer.new()
var _panel_list := VBoxContainer.new()
var _list: Container ## what holds the content of the screen that is up
var _back := Callable() ## where a screen opened from another returns to
var _again := Callable() ## shows the screen that is up once more (the screen was turned)
var _in_game := false ## behind the panel: the run (blurred), not the key art
var _wide := true ## the screen lies on its side
var _width := 440.0 ## of the content of the screen that is up
var _view := Vector2.ZERO
var _frames := 0 ## drawn since the menus were made
var _art_wide := -1 ## which key art is loaded: 1 lying, 0 upright
static var _booted := false ## the start menu has been shown since the app started


func _ready() -> void:
	layer = 4
	_root.theme = UiTheme.get_theme()
	_root.set_anchors_preset(Control.PRESET_FULL_RECT)
	_root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_root)

	_art.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_art.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	_art.set_anchors_preset(Control.PRESET_FULL_RECT)
	_art.material = _material(ART)
	_root.add_child(_art)
	_blur.material = _material(BLUR)
	_blur.set_anchors_preset(Control.PRESET_FULL_RECT)
	_root.add_child(_blur)

	_map.visible = false
	_map.chosen.connect(func(id: String) -> void: chapter_chosen.emit(id))
	_map.closed.connect(show_start)
	_root.add_child(_map)

	_start.set_anchors_preset(Control.PRESET_FULL_RECT)
	_start.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_root.add_child(_start)

	_margin.set_anchors_preset(Control.PRESET_FULL_RECT)
	_margin.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_root.add_child(_margin)
	var center := CenterContainer.new()
	center.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_margin.add_child(center)
	var glass: StyleBoxFlat = UiTheme.get_theme().get_stylebox("panel", "PanelContainer").duplicate()
	glass.content_margin_left = 43.0
	glass.content_margin_right = 43.0
	glass.content_margin_top = 26.0
	glass.content_margin_bottom = 38.0
	_panel.add_theme_stylebox_override("panel", glass)
	center.add_child(_panel)
	var column := VBoxContainer.new()
	column.add_theme_constant_override("separation", 6)
	_panel.add_child(column)
	_title = UiTheme.title("")
	column.add_child(_title)
	column.add_child(UiWidgets.Rule.new())
	_gap(8, column)
	_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	_scroll.vertical_scroll_mode = ScrollContainer.SCROLL_MODE_SHOW_NEVER
	column.add_child(_scroll)
	_panel_list.add_theme_constant_override("separation", 12)
	_panel_list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_scroll.add_child(_panel_list)
	_list = _panel_list
	get_viewport().size_changed.connect(_on_resized)
	hide_all()


func _material(code: String) -> ShaderMaterial:
	var m := ShaderMaterial.new()
	m.shader = Shader.new()
	m.shader.code = code
	return m


func _exit_tree() -> void:
	# (The next game draws its world again.)
	get_viewport().disable_3d = false


func _process(_delta: float) -> void:
	_frames += 1
	if _frames >= WARM_FRAMES:
		set_process(false)
		_show_world()


## The 3D world is not drawn while the key art or the map covers it.
func _show_world() -> void:
	var covered := screen != "" and not _in_game and _frames >= WARM_FRAMES
	var viewport := get_viewport()
	if viewport != null and viewport.disable_3d != covered:
		viewport.disable_3d = covered


func hide_all() -> void:
	screen = ""
	_again = Callable()
	_root.visible = false
	_show_world()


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


## What every screen starts with: the size of the screen, and what lies behind.
func _begin(name: String, art_dim: float) -> Vector4:
	screen = name
	_root.visible = true
	_view = get_viewport().get_visible_rect().size
	_wide = _view.x > _view.y
	_art.visible = not _in_game and name != "chapters"
	_blur.visible = _in_game
	_map.visible = name == "chapters"
	_start.visible = name == "start"
	_margin.visible = not (name in ["start", "chapters"])
	if _art.visible:
		if _art_wide != int(_wide):
			_art_wide = int(_wide)
			_art.texture = load(KEY_WIDE if _wide else KEY_TALL)
		var art := _art.material as ShaderMaterial
		art.set_shader_parameter("wide", 1.0 if _wide else 0.0)
		art.set_shader_parameter("dim", art_dim)
	if update_button != null and update_button.get_parent() != null:
		update_button.get_parent().remove_child(update_button)
	_show_world()
	return UiTheme.safe_insets(get_viewport())


static func _clear(node: Node) -> void:
	for child in node.get_children():
		node.remove_child(child)
		child.queue_free()


## Clears the panel for a new screen. `width`: of its content, if the screen
## has room; `wide_width`: when the screen lies on its side (two columns).
func _open(name: String, heading: String, width: float, wide_width := 0.0, danger := false) -> void:
	var inset := _begin(name, 0.62)
	for pair: Array in [["margin_left", inset.x], ["margin_top", inset.y], ["margin_right", inset.z], ["margin_bottom", inset.w]]:
		_margin.add_theme_constant_override(pair[0], int(pair[1]) + 6)
	_clear(_start)
	_clear(_panel_list)
	_list = _panel_list
	var box := _panel.get_theme_stylebox("panel")
	var room := _view.x - inset.x - inset.z - 12.0 - box.content_margin_left - box.content_margin_right
	_width = minf(wide_width if _wide and wide_width > 0.0 else width, room)
	_panel_list.custom_minimum_size = Vector2(_width, 0)
	_panel_list.add_theme_constant_override("separation", 12)
	_title.text = heading
	_title.add_theme_color_override("font_color", UiTheme.DANGER if danger else UiTheme.TEXT)
	_title.add_theme_font_size_override("font_size", UiTheme.fit_size(heading, _width, 45, UiTheme.heading_font()))
	_scroll.scroll_vertical = 0


## Once a screen's content is in: the panel takes its height, or as much of
## it as the screen has room for (the rest scrolls).
func _fit() -> void:
	var box := _panel.get_theme_stylebox("panel")
	var inset := UiTheme.safe_insets(get_viewport())
	var head := _title.get_combined_minimum_size().y + 16.0 + 8.0 + 18.0
	var room := _view.y - inset.y - inset.w - 12.0 - head - box.content_margin_top - box.content_margin_bottom
	var need := _panel_list.get_combined_minimum_size().y
	_scroll.custom_minimum_size = Vector2(_width, minf(need, room))


func _gap(height: float, to: Node = null) -> void:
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


func _left(l: Label) -> Label:
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
	return l


# ---- the start menu -----------------------------------------------------------

func show_start() -> void:
	_in_game = false
	_again = show_start
	var inset := _begin("start", 0.0)
	_clear(_panel_list)
	_clear(_start)
	var side := 40.0 if _wide else 46.0
	_start.add_theme_constant_override("margin_left", int(inset.x + side))
	_start.add_theme_constant_override("margin_right", int(inset.z + (60.0 if _wide else side)))
	_start.add_theme_constant_override("margin_top", int(inset.y + (14.0 if _wide else 30.0)))
	_start.add_theme_constant_override("margin_bottom", int(inset.w + (14.0 if _wide else 40.0)))
	var column := VBoxContainer.new()
	column.add_theme_constant_override("separation", 14 if _wide else 16)
	column.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_width = 467.0 if _wide else minf(627.0, _view.x - inset.x - inset.z - side * 2.0)
	column.custom_minimum_size = Vector2(_width, 0)
	column.size_flags_horizontal = Control.SIZE_SHRINK_END if _wide else Control.SIZE_SHRINK_CENTER
	column.alignment = BoxContainer.ALIGNMENT_CENTER
	_start.add_child(column)
	_list = column

	column.add_child(_logo(347.0 if _wide else 427.0))
	column.add_child(_stats())
	if not _wide:
		# Upright the viking has the middle of the screen; the buttons lie at the thumb.
		var free := Control.new()
		free.size_flags_vertical = Control.SIZE_EXPAND_FILL
		free.mouse_filter = Control.MOUSE_FILTER_IGNORE
		column.add_child(free)
	var play := UiTheme.button("SPILL", show_chapters, "g_play", "primary")
	play.custom_minimum_size.y = 112.0 if _wide else 127.0
	play.set_meta("base_size", 61 if _wide else 69)
	UiTheme.dress(play, "g_play", "primary", play.custom_minimum_size.y)
	UiTheme.shine(play)
	column.add_child(play)
	var tiles := HBoxContainer.new()
	tiles.add_theme_constant_override("separation", 15)
	tiles.add_child(_tile("Oppgraderinger", "shop", func() -> void: show_shop(show_start)))
	tiles.add_child(_tile("Kontroller", "controls", func() -> void: show_controls(show_start)))
	tiles.add_child(_tile("Innstillinger", "gear", func() -> void: show_settings(show_start)))
	column.add_child(tiles)
	_offer_update()
	if not _booted:
		_booted = true
		_leave_splash()


## The first start menu after the app starts: the boot splash stays up over
## it (the same picture, covering the screen the same way) and fades away, so
## the splash turns into the menu without a flash between them.
func _leave_splash() -> void:
	var splash := TextureRect.new()
	splash.texture = load(SPLASH)
	splash.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	splash.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	splash.set_anchors_preset(Control.PRESET_FULL_RECT)
	splash.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_root.add_child(splash)
	var fade := splash.create_tween()
	fade.tween_interval(0.25)
	fade.tween_property(splash, "modulate:a", 0.0, 0.55).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	fade.tween_callback(splash.queue_free)


## The logo, bobbing gently.
func _logo(width: float) -> Control:
	var picture: Texture2D = load(LOGO)
	var size := Vector2(width, width * picture.get_height() / picture.get_width())
	var holder := Control.new()
	holder.custom_minimum_size = Vector2(0, size.y + 6.0)
	holder.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var logo := UiTheme.icon(picture, size)
	logo.set_anchors_preset(Control.PRESET_CENTER_TOP)
	logo.offset_left = -size.x * 0.5
	logo.offset_right = size.x * 0.5
	logo.offset_top = 0.0
	logo.offset_bottom = size.y
	holder.add_child(logo)
	var bob := logo.create_tween().set_loops()
	bob.tween_property(logo, "position:y", 6.0, 1.5).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	bob.tween_property(logo, "position:y", 0.0, 1.5).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	return holder


## Record and coins side by side; under them the runes and what they give.
func _stats() -> Control:
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 9)
	box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 9)
	box.add_child(row)
	row.add_child(_chip("record", "REKORD", "%d m" % Settings.best_distance))
	row.add_child(_chip("coin", "MYNTER", str(Settings.total_coins)))
	var runes := _chip("rune", "RUNER", str(Settings.total_runes))
	var line: HBoxContainer = runes.get_child(0)
	# A heart more in the 2D sections for every 9 runes (two at most).
	var towards := VBoxContainer.new()
	towards.add_theme_constant_override("separation", 3)
	towards.alignment = BoxContainer.ALIGNMENT_CENTER
	towards.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var per := Settings.RUNES_PER_HEART
	var full := Settings.bonus_hearts() >= 2
	towards.add_child(_left(UiTheme.label(_rune_hint(), 17)))
	var bar := UiWidgets.Progress.new()
	bar.share = 1.0 if full else float(Settings.total_runes - Settings.bonus_hearts() * per) / per
	towards.add_child(bar)
	line.add_child(towards)
	line.add_child(UiTheme.icon("heart", Vector2(31, 31)))
	box.add_child(runes)
	return box


## What the runes give, in few words.
static func _rune_hint() -> String:
	if Settings.bonus_hearts() < 2:
		return "%d gir et ekstra hjerte" % ((Settings.bonus_hearts() + 1) * Settings.RUNES_PER_HEART)
	return "+2 hjerter"


## A small glass plate: a picture, a name in small letters and its number.
func _chip(picture: String, name: String, value: String) -> PanelContainer:
	var chip := PanelContainer.new()
	var glass := UiTheme.glass(20, 0.64, UiTheme.RIM, 10)
	glass.content_margin_left = 14.0
	glass.content_margin_right = 14.0
	glass.content_margin_top = 4.0
	glass.content_margin_bottom = 4.0
	chip.add_theme_stylebox_override("panel", glass)
	chip.custom_minimum_size = Vector2(0, 59)
	chip.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	chip.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var line := HBoxContainer.new()
	line.add_theme_constant_override("separation", 10)
	chip.add_child(line)
	line.add_child(UiTheme.icon(picture, Vector2(39, 39)))
	var words := VBoxContainer.new()
	words.add_theme_constant_override("separation", -7)
	words.alignment = BoxContainer.ALIGNMENT_CENTER
	words.add_child(_left(UiTheme.label(name, 15, UiTheme.DIM)))
	words.add_child(_left(UiTheme.label(value, 30, UiTheme.TEXT, true)))
	line.add_child(words)
	return chip


## A square glass button: a picture over a word.
func _tile(text: String, picture: String, action: Callable) -> Button:
	var b := UiTheme.button(text, action, "", "glass")
	var tall := 127.0 if _wide else 140.0
	b.custom_minimum_size = Vector2(0, tall)
	b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	b.set_meta("base_size", 20 if _wide else 24)
	for state: String in ["normal", "hover", "pressed", "disabled"]:
		var glass := UiTheme.glass(22, 0.66, Color(1, 1, 1, 0.32), 10)
		if state == "pressed":
			glass.bg_color = Color(0.16, 0.26, 0.42, 0.8)
		glass.content_margin_left = 8.0
		glass.content_margin_right = 8.0
		glass.content_margin_top = tall * 0.6
		glass.content_margin_bottom = 4.0
		b.add_theme_stylebox_override(state, glass)
	var p := UiTheme.icon(picture, Vector2.ONE * tall * 0.5)
	p.set_anchors_preset(Control.PRESET_CENTER_TOP)
	p.offset_left = -tall * 0.25
	p.offset_right = tall * 0.25
	p.offset_top = tall * 0.13
	p.offset_bottom = tall * 0.63
	b.add_child(p)
	return b


## The map of chapters: pick where the run starts, then START.
func show_chapters() -> void:
	_in_game = false
	_again = show_chapters
	_begin("chapters", 0.0)
	_map.selected = Chapters.start()
	_map.build()


# ---- the shop -------------------------------------------------------------------

## Upgrades bought with saved coins.
func show_shop(back: Callable) -> void:
	_back = back
	_again = show_shop.bind(back)
	_open("shop", "OPPGRADERINGER", 560.0, 900.0)
	_list.add_child(_stat("coin", "%d mynter" % Settings.total_coins, 30))
	var row := _columns(24)
	_upgrade(row, "shield", "Startskjold", "Skjold de første %s s av hvert løp",
		Settings.shield_level, Settings.SHIELD_PRICES,
		func(level: int) -> String: return "%d" % Settings.SHIELD_SECONDS[level],
		func() -> void: Settings.shield_level += 1, back)
	_upgrade(row, "coin", "Billigere fortsett", "Fortsett koster %s mindre",
		Settings.discount_level, Settings.DISCOUNT_PRICES,
		func(level: int) -> String: return "%d %%" % roundi(Settings.DISCOUNT_SHARE[level] * 100.0),
		func() -> void: Settings.discount_level += 1, back)
	_gap(2)
	_list.add_child(_narrow(UiTheme.button("TILBAKE", func() -> void: back.call(), "g_back")))
	_fit()


## A picture and a number in gold, side by side in the middle.
func _stat(picture: String, text: String, size: int) -> Control:
	var line := HBoxContainer.new()
	line.add_theme_constant_override("separation", 10)
	line.alignment = BoxContainer.ALIGNMENT_CENTER
	line.add_child(UiTheme.icon(picture, Vector2.ONE * size * 1.3))
	line.add_child(UiTheme.label(text, size, UiTheme.GOLD, true))
	return line


## One upgrade on a plate of its own: its picture, name and level, what the
## next level gives, and its price.
func _upgrade(to: BoxContainer, picture: String, name: String, what: String, level: int, prices: Array,
		amount: Callable, buy: Callable, back: Callable) -> void:
	var card := PanelContainer.new()
	var glass := UiTheme.glass(22, 0.42, Color(1, 1, 1, 0.16), 0, 18.0)
	card.add_theme_stylebox_override("panel", glass)
	card.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	to.add_child(card)
	var column := VBoxContainer.new()
	column.add_theme_constant_override("separation", 8)
	card.add_child(column)
	var maxed := level >= prices.size()
	var shown := level if maxed else level + 1
	var head := HBoxContainer.new()
	head.add_theme_constant_override("separation", 14)
	head.add_child(UiTheme.icon(picture, Vector2(58, 58)))
	var words := VBoxContainer.new()
	words.add_theme_constant_override("separation", -4)
	words.alignment = BoxContainer.ALIGNMENT_CENTER
	var room := (_width if not _wide else (_width - 24.0) * 0.5) - 36.0
	words.add_child(_left(UiTheme.label(name, UiTheme.fit_size(name, room - 72.0, 29), UiTheme.TEXT, true)))
	words.add_child(_left(UiTheme.label("Nivå %d av %d" % [level, prices.size()], 19, UiTheme.DIM)))
	head.add_child(words)
	column.add_child(head)
	var effect := what % amount.call(shown)
	column.add_child(_left(UiTheme.label(effect, UiTheme.fit_size(effect, room, 21, UiTheme.font()))))
	if maxed:
		var done := UiTheme.label("Fullt oppgradert", 26, UiTheme.GOOD, true)
		done.custom_minimum_size = Vector2(0, UiTheme.BUTTON_HEIGHT)
		done.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		column.add_child(done)
		return
	var price: int = prices[level]
	var b := UiTheme.button("Kjøp: %d mynter" % price, func() -> void:
		if Settings.spend(price):
			buy.call()
			Settings.save()
			show_shop(back), "coin", "primary")
	UiTheme.dress(b, "coin", "primary", UiTheme.BUTTON_HEIGHT)
	_enable(b, Settings.total_coins >= price)
	column.add_child(b)


## A button that cannot be used is grey all through, its picture too.
static func _enable(b: Button, on: bool) -> void:
	b.disabled = not on
	var picture := b.get_node_or_null("Picture") as Control
	if picture != null:
		picture.modulate = Color.WHITE if on else Color(0.62, 0.64, 0.68, 0.9)


## A button no wider than a single column, in the middle of a wide panel.
func _narrow(b: Button) -> Control:
	if not _wide:
		return b
	b.custom_minimum_size.x = 360.0
	var center := CenterContainer.new()
	center.add_child(b)
	return center


## The updater's offer: a small green glass pill under the buttons.
func _offer_update() -> void:
	if update_button == null:
		return
	if update_button.get_parent() != null:
		update_button.get_parent().remove_child(update_button)
	if not update_button.has_meta("dressed"):
		update_button.set_meta("dressed", true)
		update_button.focus_mode = Control.FOCUS_NONE
		update_button.custom_minimum_size = Vector2(0, 46)
		update_button.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
		for state: String in ["normal", "hover", "pressed", "disabled"]:
			var pill := UiTheme.box(Color(0.06, 0.24, 0.17, 0.82) if state != "pressed" else Color(0.1, 0.36, 0.26, 0.9),
				23, Color(UiTheme.GOOD, 0.8), 0.0)
			pill.content_margin_left = 50.0
			pill.content_margin_right = 26.0
			update_button.add_theme_stylebox_override(state, pill)
		update_button.add_theme_stylebox_override("focus", StyleBoxEmpty.new())
		update_button.add_theme_font_override("font", UiTheme.font())
		update_button.add_theme_font_size_override("font_size", 19)
		var arrow := UiTheme.icon("g_update", Vector2(20, 20))
		arrow.modulate = UiTheme.GOOD
		arrow.set_anchors_preset(Control.PRESET_CENTER_LEFT)
		arrow.offset_left = 20.0
		arrow.offset_right = 40.0
		arrow.offset_top = -10.0
		arrow.offset_bottom = 10.0
		update_button.add_child(arrow)
	_list.add_child(update_button)


# ---- pause and game over ----------------------------------------------------------

func show_pause() -> void:
	_in_game = true
	_again = show_pause
	_open("pause", "PAUSE", 394.0)
	_list.add_theme_constant_override("separation", 15)
	_list.add_child(UiTheme.button("FORTSETT", func() -> void: resume_pressed.emit(), "g_play", "primary"))
	_list.add_child(UiTheme.button("KONTROLLER", func() -> void: show_controls(show_pause), "controls"))
	_list.add_child(UiTheme.button("INNSTILLINGER", func() -> void: show_settings(show_pause), "gear"))
	_list.add_child(UiTheme.button("TIL HOVEDMENY", func() -> void: menu_pressed.emit(), "ship", "glass"))
	_fit()


## price: coins to continue; wallet: coins saved.
func show_over(crashed: bool, distance: int, coins: int, new_best: bool, price: int, wallet: int) -> void:
	_in_game = true
	_again = show_over.bind(crashed, distance, coins, new_best, price, wallet)
	_open("over", "KRASJ!" if crashed else "TATT AV TROLLET!", 560.0, 850.0, true)
	var afford := wallet >= price
	var go_on := UiTheme.button("Fortsett: %d mynter" % price, func() -> void: continue_pressed.emit(), "coin", "primary")
	if not afford:
		go_on.text = "Fortsett: %d mynter (du har %d)" % [price, wallet]
		UiTheme.dress(go_on, "coin", "primary", UiTheme.BUTTON_HEIGHT)
		_enable(go_on, false)
	var again := UiTheme.button("Spill igjen", func() -> void: again_pressed.emit(), "g_again", "secondary" if afford else "primary")
	var menu := UiTheme.button("Menyen", func() -> void: menu_pressed.emit(), "ship", "glass")
	var score := VBoxContainer.new()
	score.add_theme_constant_override("separation", 2)
	score.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	score.alignment = BoxContainer.ALIGNMENT_CENTER
	var metres := UiTheme.label("%d m" % distance, 91 if _wide else 84, UiTheme.GOLD, true)
	metres.add_theme_color_override("font_outline_color", Color(0.35, 0.17, 0.0))
	metres.add_theme_constant_override("outline_size", 8)
	metres.add_theme_constant_override("shadow_offset_y", 5)
	metres.add_theme_constant_override("shadow_outline_size", 8)
	score.add_child(metres)
	score.add_child(_stat("coin", "%d mynter" % coins, 31))
	if new_best:
		score.add_child(UiTheme.label("Ny rekord!", 29, UiTheme.GOOD, true))
	else:
		score.add_child(UiTheme.label("Rekord: %d m" % Settings.best_distance, 25, UiTheme.DIM))
	if _wide:
		# The result on the left, what to do next on the right.
		var row := _columns(40)
		row.add_child(score)
		var right := _column(row, 16)
		right.size_flags_stretch_ratio = 1.3
		right.add_child(go_on)
		right.add_child(again)
		right.add_child(menu)
	else:
		_list.add_child(score)
		_gap(6)
		_list.add_child(go_on)
		_list.add_child(again)
		_list.add_child(menu)
	_offer_update()
	_fit()


# ---- settings -----------------------------------------------------------------------

func show_settings(back: Callable) -> void:
	_back = back
	_again = show_settings.bind(back)
	_open("settings", "INNSTILLINGER", 560.0, 955.0)
	var row := _columns(60)
	var left := _column(row, 8)
	_slider(left, "Lydstyrke", 0.0, 1.0, 0.05, Settings.volume,
		func(v: float) -> String: return "%d %%" % roundi(v * 100.0),
		func(v: float) -> void:
			Settings.volume = v
			Settings.apply())
	_slider(left, "Musikk", 0.0, 1.0, 0.05, Settings.music,
		func(v: float) -> String: return "%d %%" % roundi(v * 100.0),
		func(v: float) -> void:
			Settings.music = v
			Settings.apply())
	_slider(left, "Sveip", 0.5, 1.5, 0.1, Settings.swipe,
		func(v: float) -> String: return "kort" if v < 0.8 else ("lang" if v > 1.2 else "normal"),
		func(v: float) -> void: Settings.swipe = v)
	var right := _column(row, 8)
	right.add_child(_left(UiTheme.label("Grafikk", 29)))
	var graphics := UiWidgets.Pick.new()
	graphics.options = Graphics.NAMES
	graphics.selected = Settings.graphics
	graphics.chosen.connect(func(index: int) -> void:
		Settings.graphics = index
		graphics_changed.emit())
	right.add_child(graphics)
	_gap(10, right)
	_switch(right, "Vibrasjon ved treff", Settings.vibration,
		func(on: bool) -> void:
			Settings.vibration = on
			if on:
				Settings.buzz(60))
	_switch(right, "Vis FPS", Settings.show_fps, func(on: bool) -> void: Settings.show_fps = on)
	_gap(4)
	var buttons := _columns(60)
	var camera := UiTheme.button("Tilbakestill kamera", func() -> void:
		if tuning != null:
			DebugPanel.reset_camera(tuning))
	camera.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	buttons.add_child(camera)
	var done := UiTheme.button("TILBAKE", func() -> void:
		Settings.save()
		_back.call(), "g_back", "primary")
	UiTheme.dress(done, "g_back", "primary", UiTheme.BUTTON_HEIGHT)
	done.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	buttons.add_child(done)
	_fit()


## The name and its value in gold over a groove with a knob to drag.
func _slider(to: VBoxContainer, text: String, low: float, high: float, step: float, value: float,
		shown: Callable, changed: Callable) -> void:
	var head := HBoxContainer.new()
	var name_label := _left(UiTheme.label(text, 29))
	name_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	head.add_child(name_label)
	var value_label := UiTheme.label(shown.call(value), 29, UiTheme.GOLD, true)
	head.add_child(value_label)
	to.add_child(head)
	var slider := UiWidgets.Slide.new()
	slider.min_value = low
	slider.max_value = high
	slider.step = step
	slider.value = value
	slider.value_changed.connect(func(v: float) -> void:
		value_label.text = shown.call(v)
		changed.call(v))
	to.add_child(slider)
	_gap(6, to)


func _switch(to: VBoxContainer, text: String, on: bool, changed: Callable) -> void:
	var switch := UiWidgets.Toggle.new()
	switch.text = text
	switch.button_pressed = on
	switch.toggled.connect(changed)
	to.add_child(switch)


# ---- controls -----------------------------------------------------------------------

## How the game is played: the run and the 2D sections, on a phone and with keys.
func show_controls(back: Callable) -> void:
	_back = back
	_again = show_controls.bind(back)
	_open("controls", "KONTROLLER", 580.0, 940.0)
	var row := _columns(36)
	var run := _column(row, 8)
	run.add_child(_left(UiTheme.label("Løpet", 29, UiTheme.GOLD, true)))
	_control(run, "g_swipe", "Sveip til siden", "Bytt fil")
	_control(run, "g_up", "Sveip opp", "Hopp")
	_control(run, "g_down", "Sveip ned", "Skli")
	run.add_child(_keys("PC: piltaster eller WASD, mellomrom hopper"))
	run.add_child(_keys("Esc eller P: pause"))
	var room := _column(row, 8)
	room.add_child(_left(UiTheme.label("2D-delene", 29, UiTheme.GOLD, true)))
	_control(room, "stick", "Spak", "Gå og klatre, ned + hopp: gjennom planker")
	_control(room, "g_up", "Hopp", "Hold for å hoppe høyere")
	_control(room, "axe", "Øks", "Hugg og trekk i spaker")
	_control(room, "shield", "Skjold", "Hold for å stoppe angrep forfra")
	room.add_child(_keys("PC: piltaster/WASD, mellomrom: hopp,"))
	room.add_child(_keys("E eller J: øks, Shift eller L: skjold"))
	_gap(2)
	_list.add_child(_narrow(UiTheme.button("TILBAKE", func() -> void: back.call(), "g_back")))
	_fit()


## One control: its picture, what you do and what it does.
func _control(to: VBoxContainer, picture: String, what: String, does: String) -> void:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 14)
	# (Lying down the screen is low: a little smaller, so nothing has to scroll.)
	var mark := 46.0 if _wide else 54.0
	if picture.begins_with("g_"):
		# A drawn symbol stands in gold on a round glass plate.
		var plate := PanelContainer.new()
		plate.add_theme_stylebox_override("panel", UiTheme.glass(int(mark * 0.5), 0.5, Color(1, 1, 1, 0.3), 0, mark * 0.22))
		plate.custom_minimum_size = Vector2(mark, mark)
		var symbol := UiTheme.icon(picture, Vector2.ZERO)
		symbol.modulate = UiTheme.GOLD
		plate.add_child(symbol)
		row.add_child(plate)
	else:
		row.add_child(UiTheme.icon(picture, Vector2(mark, mark)))
	var words := VBoxContainer.new()
	words.add_theme_constant_override("separation", -5)
	words.alignment = BoxContainer.ALIGNMENT_CENTER
	var room := (_width if not _wide else (_width - 36.0) * 0.5) - mark - 14.0
	var small := 2 if _wide else 0
	words.add_child(_left(UiTheme.label(what, UiTheme.fit_size(what, room, 26 - small), UiTheme.TEXT, true)))
	words.add_child(_left(UiTheme.label(does, UiTheme.fit_size(does, room, 20 - small, UiTheme.font()), UiTheme.DIM)))
	row.add_child(words)
	to.add_child(row)


## The keys, in a smaller line.
func _keys(text: String) -> Label:
	var room := _width if not _wide else (_width - 36.0) * 0.5
	return _left(UiTheme.label(text, UiTheme.fit_size(text, room, 17 if _wide else 19, UiTheme.font()), Color(0.6, 0.68, 0.79)))
