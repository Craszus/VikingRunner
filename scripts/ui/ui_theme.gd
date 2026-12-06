class_name UiTheme
## One look for every menu and the HUD ("Fjordglass"): painted key art, dark
## glass panels with a light rim, large rounded buttons with a darker lip
## (gold for the way on, blue for the rest, clear glass for the way out),
## painted icons and bold round letters.
##
## The letters are Nunito (fonts/, SIL Open Font License), drawn at the
## size of the screen (not as a distance field: these font files have
## overlapping outlines, which a distance field shows as holes). The
## icons and the button faces lie in one atlas (textures/ui/ui_atlas.png,
## made by tools/make_ui_textures.py; UiAtlas says where each piece lies).
## Everything is laid out in units of 1/720 of the screen's short side.

const TEXT := Color(1.0, 1.0, 1.0)
const DIM := Color(0.69, 0.77, 0.87)
const GOLD := Color(1.0, 0.784, 0.25)
const GOOD := Color(0.47, 0.92, 0.63)
const TEAL := Color(0.38, 0.94, 1.0)
const DANGER := Color(1.0, 0.47, 0.35)
const NAVY := Color(0.047, 0.094, 0.172)
const INK := Color(0.04, 0.08, 0.14) ## shadows and outlines of letters
const RIM := Color(1.0, 1.0, 1.0, 0.24) ## the light edge of glass

const BUTTON_HEIGHT := 70.0
const PRIMARY_HEIGHT := 86.0
const DROP := 5.0 ## how far a button's face goes down when pressed

## kind of button: [face, face when pressed, outline of its letters]
const KINDS := {
	"primary": ["b_primary", "b_primary_down", Color(0.43, 0.2, 0.0)],
	"secondary": ["b_secondary", "b_secondary_down", Color(0.055, 0.17, 0.39)],
	"glass": ["b_glass", "b_glass_down", Color(0.04, 0.08, 0.14, 0.0)],
}
const SHINE := "
shader_type canvas_item;
// A band of light that crosses the face of a button every few seconds.
uniform vec2 size = vec2(400.0, 100.0);
uniform float radius = 27.0;
void fragment() {
	vec2 p = UV * size;
	vec2 half_size = size * 0.5;
	vec2 q = abs(p - half_size) - half_size + radius;
	float inside = smoothstep(0.5, -0.5, length(max(q, 0.0)) - radius);
	float along = (p.x + p.y * 0.6) / (size.x + size.y * 0.6);
	float at = fract(TIME / 3.4) * 2.6 - 0.3;
	float band = smoothstep(0.11, 0.0, abs(along - at));
	COLOR = vec4(1.0, 1.0, 0.92, band * 0.42 * inside);
}
"

static var _theme: Theme
static var _atlas: Texture2D
static var _font: Font
static var _black: Font
static var _wide_black: FontVariation
static var _pieces := {}
static var _boxes := {}
static var _shine: Shader


static func atlas() -> Texture2D:
	if _atlas == null:
		_atlas = load("res://textures/ui/ui_atlas.png")
	return _atlas


## A piece of the atlas as a texture of its own.
static func piece(name: String) -> AtlasTexture:
	if not _pieces.has(name):
		var t := AtlasTexture.new()
		t.atlas = atlas()
		t.region = UiAtlas.REGIONS[name]
		_pieces[name] = t
	return _pieces[name]


## The letters of running text.
static func font() -> Font:
	if _font == null:
		_font = load("res://fonts/Nunito-ExtraBold.ttf")
	return _font


## The heaviest letters: headings, buttons and numbers.
static func black() -> Font:
	if _black == null:
		_black = load("res://fonts/Nunito-Black.ttf")
	return _black


## Headings in capitals: the heavy letters with a little air between them.
static func heading_font() -> Font:
	if _wide_black == null:
		_wide_black = FontVariation.new()
		_wide_black.base_font = black()
		_wide_black.spacing_glyph = 2
	return _wide_black


## The largest size up to `size` at which `text` is no wider than `width`.
static func fit_size(text: String, width: float, size: int, with: Font = null) -> int:
	var f := with if with != null else black()
	var wide := f.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, size).x
	return size if wide <= width else maxi(12, floori(size * width / wide))


## How far in from each edge the screen is free of notches and rounded
## corners, in the units the menus are laid out in: left, top, right, bottom.
static func safe_insets(viewport: Viewport) -> Vector4:
	if viewport == null or not OS.has_feature("mobile"):
		return Vector4.ZERO
	var safe := DisplayServer.get_display_safe_area()
	var window := Vector2(DisplayServer.window_get_size())
	if safe.size.x <= 0 or window.x <= 0.0 or window.y <= 0.0:
		return Vector4.ZERO
	var k := viewport.get_visible_rect().size / window
	return Vector4(maxf(safe.position.x, 0.0) * k.x, maxf(safe.position.y, 0.0) * k.y,
		maxf(window.x - safe.end.x, 0.0) * k.x, maxf(window.y - safe.end.y, 0.0) * k.y)


## Dark glass: a see-through navy plate with a light rim and a soft shadow.
static func glass(radius := 30, alpha := 0.7, rim := RIM, shadow := 18, pad := 0.0) -> StyleBoxFlat:
	var s := StyleBoxFlat.new()
	s.bg_color = Color(NAVY, alpha)
	s.set_corner_radius_all(radius)
	s.corner_detail = 10
	s.anti_aliasing_size = 0.8
	if rim.a > 0.0:
		s.border_color = rim
		s.set_border_width_all(2)
	if shadow > 0:
		s.shadow_color = Color(0, 0, 0, 0.3)
		s.shadow_size = shadow
		s.shadow_offset = Vector2(0, shadow * 0.4)
	s.set_content_margin_all(pad)
	return s


## A plain rounded box of one colour.
static func box(color: Color, radius := 14, border := Color.TRANSPARENT, pad := 18.0) -> StyleBoxFlat:
	var s := StyleBoxFlat.new()
	s.bg_color = color
	s.set_corner_radius_all(radius)
	s.corner_detail = 10
	s.anti_aliasing_size = 0.8
	if border.a > 0.0:
		s.border_color = border
		s.set_border_width_all(2)
	s.content_margin_left = pad
	s.content_margin_right = pad
	s.content_margin_top = pad * 0.5
	s.content_margin_bottom = pad * 0.5
	return s


## The face of a button of a kind (KINDS, or "disabled"), up or down.
static func face(name: String) -> UiSliceBox:
	if not _boxes.has(name):
		var lip := 0.0 if name.begins_with("b_glass") else float(UiAtlas.LIP)
		var edge := UiAtlas.PAD + UiAtlas.RADIUS + 2.0
		_boxes[name] = UiSliceBox.make(name, Vector4(edge, edge, edge, edge + lip), UiAtlas.PAD)
	return _boxes[name]


static func get_theme() -> Theme:
	if _theme != null:
		return _theme
	var t := Theme.new()
	t.default_font = font()
	t.default_font_size = 24
	t.set_color("font_color", "Label", TEXT)
	t.set_color("font_shadow_color", "Label", Color(INK, 0.5))
	t.set_color("font_outline_color", "Label", INK)
	t.set_constant("shadow_offset_x", "Label", 0)
	t.set_constant("shadow_offset_y", "Label", 2)
	t.set_font("font", "Button", black())
	t.set_font_size("font_size", "Button", 30)
	t.set_stylebox("focus", "Button", StyleBoxEmpty.new())
	t.set_stylebox("panel", "PanelContainer", glass(30, 0.72, RIM, 22))
	t.set_stylebox("panel", "ScrollContainer", StyleBoxEmpty.new())
	_theme = t
	return t


static func label(text: String, size := 24, color := TEXT, heavy := false) -> Label:
	var l := Label.new()
	l.text = text
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	l.add_theme_font_size_override("font_size", size)
	l.add_theme_color_override("font_color", color)
	if heavy:
		l.add_theme_font_override("font", black())
	return l


## A heading in the heavy letters.
static func title(text: String, size := 45, color := TEXT) -> Label:
	var l := label(text, size, color)
	l.add_theme_font_override("font", heading_font())
	l.add_theme_constant_override("shadow_offset_y", 3)
	return l


## A picture from the atlas (or any texture) at a size of its own.
static func icon(name: Variant, size: Vector2) -> TextureRect:
	var r := TextureRect.new()
	r.texture = piece(name) if name is String else name
	r.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	r.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	r.custom_minimum_size = size
	r.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return r


## A button of a kind (KINDS) with a picture from the atlas on its left
## (`picture`; "" for none).
static func button(text: String, action: Callable, picture := "", kind := "secondary") -> Button:
	var b := Button.new()
	b.text = text
	b.pressed.connect(func() -> void: Sound.play("click"))
	b.pressed.connect(action)
	dress(b, picture, kind)
	return b


static func _fit_text(b: Button) -> void:
	var s := b.get_theme_stylebox("normal")
	var size := fit_size(b.text, b.size.x - s.content_margin_left - s.content_margin_right - 4.0, b.get_meta("base_size", 30))
	if b.get_theme_font_size("font_size") != size:
		b.add_theme_font_size_override("font_size", size)
	b.pivot_offset = b.size * 0.5


## Pressing: the button gets a little smaller and its face goes down on the lip.
static func _press(b: Button, down: bool) -> void:
	if not b.is_inside_tree() or b.disabled:
		return
	if b.has_meta("tween"):
		var old: Tween = b.get_meta("tween")
		if old != null and old.is_valid():
			old.kill()
	var tween := b.create_tween()
	b.set_meta("tween", tween)
	if down:
		tween.tween_property(b, "scale", Vector2.ONE * 0.96, 0.06)
	else:
		tween.tween_property(b, "scale", Vector2.ONE, 0.22).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	var picture := b.get_node_or_null("Picture") as Control
	if picture != null:
		var rest: float = picture.get_meta("rest")
		picture.offset_top = rest + (DROP if down else 0.0)
		picture.offset_bottom = picture.offset_top + picture.get_meta("tall")


## Gives a button (also one made elsewhere, as the updater's) the look.
static func dress(b: Button, picture := "", kind := "secondary", height := 0.0) -> void:
	if height <= 0.0:
		height = PRIMARY_HEIGHT if kind == "primary" else BUTTON_HEIGHT
	b.custom_minimum_size = Vector2(0, height)
	b.focus_mode = Control.FOCUS_NONE
	b.clip_text = true
	b.set_meta("kind", kind)
	if not b.has_meta("base_size"):
		b.set_meta("base_size", int(height * 0.44))
	if not b.has_meta("fits"):
		# The words are made smaller if they would not fit on the button.
		b.set_meta("fits", true)
		b.resized.connect(_fit_text.bind(b))
		b.tree_entered.connect(_fit_text.bind(b))
		b.button_down.connect(_press.bind(b, true))
		b.button_up.connect(_press.bind(b, false))
	var lip := 0.0 if kind == "glass" else UiAtlas.LIP * UiAtlas.SCALE
	var left := 18.0
	var old := b.get_node_or_null("Picture")
	if old != null:
		old.free()
	if picture != "":
		var tall := (height - lip) * (0.46 if picture.begins_with("g_") else 0.66)
		var p := icon(picture, Vector2(tall, tall))
		p.name = "Picture"
		p.set_anchors_preset(Control.PRESET_CENTER_LEFT)
		p.offset_left = 18.0 + (height - lip) * 0.33 - tall * 0.5
		p.offset_right = p.offset_left + tall
		p.offset_top = -tall * 0.5 - lip * 0.5
		p.offset_bottom = p.offset_top + tall
		p.set_meta("rest", p.offset_top)
		p.set_meta("tall", tall)
		b.add_child(p)
		left = 18.0 + (height - lip) * 0.66 + 6.0
	var names: Array = KINDS[kind]
	for state: String in ["normal", "hover", "pressed", "disabled"]:
		var down := state == "pressed"
		var own := face("b_disabled" if state == "disabled" else (names[1] if down else names[0])).copy()
		if state == "hover":
			own.modulate = Color(1.06, 1.06, 1.06)
		own.padded(left, DROP if down and lip > 0.0 else 0.0, 18.0, lip - (DROP if down and lip > 0.0 else 0.0))
		b.add_theme_stylebox_override(state, own)
	b.add_theme_font_override("font", black())
	for state: String in ["font_color", "font_hover_color", "font_focus_color", "font_pressed_color", "font_hover_pressed_color"]:
		b.add_theme_color_override(state, TEXT)
	b.add_theme_color_override("font_disabled_color", Color(0.87, 0.89, 0.91))
	b.add_theme_color_override("font_outline_color", names[2])
	b.add_theme_constant_override("outline_size", 0 if kind == "glass" else maxi(4, int(height * 0.07)))


## A band of light that crosses the face of a button now and then (SPILL).
static func shine(b: Button) -> void:
	if _shine == null:
		_shine = Shader.new()
		_shine.code = SHINE
	var lip := UiAtlas.LIP * UiAtlas.SCALE
	var light := ColorRect.new()
	light.name = "Shine"
	light.mouse_filter = Control.MOUSE_FILTER_IGNORE
	light.set_anchors_preset(Control.PRESET_FULL_RECT)
	light.offset_bottom = -lip
	var material := ShaderMaterial.new()
	material.shader = _shine
	material.set_shader_parameter("radius", UiAtlas.RADIUS * UiAtlas.SCALE)
	light.material = material
	light.resized.connect(func() -> void: material.set_shader_parameter("size", light.size))
	b.add_child(light)
