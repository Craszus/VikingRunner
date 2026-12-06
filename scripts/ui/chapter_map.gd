class_name ChapterMap
extends Control
## The chapter select: a painted map that fills the screen (one painting for
## the screen lying, one for it upright), with one round mark per chapter
## (Chapters.LIST) joined by a dotted trail. Open chapters are gold and can be
## picked, the chosen one glows; locked ones are grey with a padlock, and
## those not made yet say so. TILBAKE and START lie at the bottom.

signal chosen(id: String)
signal closed

const MAP_WIDE := "res://textures/ui/ui_map_wide.jpg"
const MAP_TALL := "res://textures/ui/ui_map_tall.jpg"
## Where each chapter lies on the two paintings, as shares of the picture.
const AT_WIDE := {
	"fjord": Vector2(0.172, 0.36), "forest": Vector2(0.344, 0.69), "snow": Vector2(0.448, 0.24),
	"heath": Vector2(0.693, 0.39), "valhall": Vector2(0.672, 0.67)}
const AT_TALL := {
	"fjord": Vector2(0.27, 0.40), "forest": Vector2(0.69, 0.33), "snow": Vector2(0.47, 0.15),
	"heath": Vector2(0.40, 0.60), "valhall": Vector2(0.60, 0.79)}

var selected := Chapters.FIRST
var _marks := {} ## chapter id -> centre of its mark, in this control
var _mark_size := 66.0
var _tall := -1 ## which painting is loaded: 1 upright, 0 lying
var _picture: Texture2D


func _init() -> void:
	set_anchors_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP


## Lays the screen out for the size and turn of the screen as it is now.
func build() -> void:
	for child in get_children():
		remove_child(child)
		child.queue_free()
	_marks.clear()
	if not Chapters.is_open(selected):
		selected = Chapters.FIRST
	var view := get_viewport_rect().size
	var inset := UiTheme.safe_insets(get_viewport())
	var upright := view.y > view.x
	if _tall != int(upright):
		_tall = int(upright)
		_picture = load(MAP_TALL if upright else MAP_WIDE)

	var back := TextureRect.new()
	back.texture = _picture
	back.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	back.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	back.set_anchors_preset(Control.PRESET_FULL_RECT)
	back.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(back)

	# The painting covers the screen: where its points come to lie on it.
	var picture := Vector2(_picture.get_size())
	var k := maxf(view.x / picture.x, view.y / picture.y)
	var origin := (view - picture * k) * 0.5
	var places: Dictionary = AT_TALL if upright else AT_WIDE
	_mark_size = 66.0 if not upright else 72.0
	for chapter in Chapters.LIST:
		var at: Vector2 = places.get(chapter.id, chapter.at)
		var p := origin + at * picture * k
		# (Never under a notch or off the side of an odd screen.)
		_marks[chapter.id] = Vector2(clampf(p.x, inset.x + 90.0, view.x - inset.z - 90.0),
			clampf(p.y, inset.y + 130.0, view.y - inset.w - 190.0))
	var path := _Path.new()
	path.map = self
	path.set_anchors_preset(Control.PRESET_FULL_RECT)
	path.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(path)

	# The name of the screen, on a glass pill at the top.
	var heading := UiTheme.title("KAPITTELVALG", 40)
	var plate := PanelContainer.new()
	var pill := UiTheme.glass(35, 0.74, UiTheme.RIM, 12)
	pill.content_margin_left = 40.0
	pill.content_margin_right = 40.0
	pill.content_margin_top = 4.0
	pill.content_margin_bottom = 6.0
	plate.add_theme_stylebox_override("panel", pill)
	plate.mouse_filter = Control.MOUSE_FILTER_IGNORE
	plate.add_child(heading)
	add_child(plate)
	plate.reset_size()
	plate.position = Vector2((view.x - plate.size.x) * 0.5, inset.y + 20.0)

	var number := 0
	for chapter in Chapters.LIST:
		number += 1
		var id: String = chapter.id
		var open := Chapters.is_open(id)
		var centre: Vector2 = _marks[id]
		var r := _mark_size * (0.62 if id == selected else 0.5)
		if open:
			var digit := UiTheme.label(str(number), int(r * 1.05), UiTheme.TEXT, true)
			digit.add_theme_color_override("font_outline_color", Color(0.43, 0.2, 0.0))
			digit.add_theme_constant_override("outline_size", 6)
			digit.add_theme_constant_override("shadow_offset_y", 0)
			digit.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
			digit.size = Vector2.ONE * r * 2.0
			digit.position = centre - Vector2.ONE * r
			digit.mouse_filter = Control.MOUSE_FILTER_IGNORE
			add_child(digit)
		else:
			var lock := UiTheme.icon("lock", Vector2.ONE * r * 1.15)
			lock.size = lock.custom_minimum_size
			lock.position = centre - lock.size * 0.5
			add_child(lock)
		# Its name on a glass plate under the mark; only what is true about it.
		var words := VBoxContainer.new()
		words.add_theme_constant_override("separation", -5)
		words.add_child(UiTheme.label(chapter.name, 23, UiTheme.TEXT, true))
		if not open:
			var soon := not Chapters.built(id)
			words.add_child(UiTheme.label("KOMMER" if soon else "LÅST", 16, Color(1.0, 0.77, 0.43) if soon else UiTheme.DIM))
		var tag := PanelContainer.new()
		var glass := UiTheme.glass(19, 0.76, Color(1.0, 0.84, 0.43, 0.9) if id == selected else UiTheme.RIM, 8)
		glass.content_margin_left = 18.0
		glass.content_margin_right = 18.0
		glass.content_margin_top = 3.0
		glass.content_margin_bottom = 5.0
		tag.add_theme_stylebox_override("panel", glass)
		tag.mouse_filter = Control.MOUSE_FILTER_IGNORE
		tag.add_child(words)
		add_child(tag)
		tag.reset_size()
		tag.position = Vector2(clampf(centre.x - tag.size.x * 0.5, inset.x + 8.0, view.x - inset.z - tag.size.x - 8.0), centre.y + r + 9.0)
		if open:
			# The mark and its name can both be touched.
			var touch := Button.new()
			touch.flat = true
			touch.focus_mode = Control.FOCUS_NONE
			for state: String in ["normal", "hover", "pressed", "focus", "disabled"]:
				touch.add_theme_stylebox_override(state, StyleBoxEmpty.new())
			touch.position = Vector2(minf(centre.x - r - 8.0, tag.position.x), centre.y - r - 8.0)
			touch.size = Vector2(maxf(centre.x + r + 8.0, tag.position.x + tag.size.x) - touch.position.x,
				tag.position.y + tag.size.y - touch.position.y)
			touch.pressed.connect(func() -> void:
				Sound.play("click")
				selected = id
				build())
			add_child(touch)

	# TILBAKE to the left and START to the right, at the bottom.
	var low := view.y - inset.w - (40.0 if not upright else 46.0)
	var leave := UiTheme.button("TILBAKE", func() -> void: closed.emit(), "g_back", "glass")
	var start := UiTheme.button("START", func() -> void: chosen.emit(selected), "g_play", "primary")
	UiTheme.dress(leave, "g_back", "glass", 72.0)
	UiTheme.dress(start, "g_play", "primary", 86.0)
	var side := 40.0 if not upright else 30.0
	var wide_each := minf(300.0, (view.x - inset.x - inset.z - side * 2.0 - 20.0) * 0.5)
	leave.size = Vector2(minf(253.0, wide_each), 72.0)
	leave.position = Vector2(inset.x + side, low - 72.0)
	start.size = Vector2(wide_each, 86.0)
	start.position = Vector2(view.x - inset.z - side - start.size.x, low - 86.0)
	add_child(leave)
	add_child(start)


## The dotted trail between the marks, and the marks themselves.
class _Path:
	extends Control
	var map: ChapterMap

	func _draw() -> void:
		var list := Chapters.LIST
		var size := map._mark_size
		var dot := UiTheme.piece("dot")
		for i in list.size() - 1:
			var a: Vector2 = map._marks[list[i].id]
			var b: Vector2 = map._marks[list[i + 1].id]
			var lit := Chapters.is_open(list[i].id) and Chapters.is_open(list[i + 1].id)
			var across := (b - a).orthogonal() * (0.12 if i % 2 == 0 else -0.12)
			var bend := (a + b) * 0.5 + across
			var steps := maxi(6, int(a.distance_to(b) / 23.0))
			for n in range(1, steps):
				var t := float(n) / steps
				var p := a.lerp(bend, t).lerp(bend.lerp(b, t), t)
				if p.distance_to(a) < size * 0.72 or p.distance_to(b) < size * 0.72:
					continue
				# (One small picture of a white dot with its shadow: all the dots are one draw call.)
				draw_texture_rect(dot, Rect2(p - Vector2(8.0, 7.5), Vector2(16, 16)), false,
					Color(1, 1, 1, 0.97) if lit else Color(0.86, 0.9, 0.95, 0.78))
		for chapter in list:
			var open := Chapters.is_open(chapter.id)
			var picked: bool = chapter.id == map.selected
			var centre: Vector2 = map._marks[chapter.id]
			var r := size * (0.62 if picked else 0.5)
			if picked:
				var g := r * 4.4
				draw_texture_rect(UiWidgets.glow(), Rect2(centre - Vector2.ONE * g * 0.5, Vector2.ONE * g), false, Color(1.0, 0.92, 0.6, 0.95))
			draw_circle(centre + Vector2(0, 5), r + 1.0, Color(0, 0, 0, 0.32), true, -1.0, true)
			draw_circle(centre, r, Color(1, 1, 1) if open else Color(0.84, 0.87, 0.92), true, -1.0, true)
			draw_circle(centre, r - 5.0, Color(1.0, 0.72, 0.2) if open else Color(0.39, 0.44, 0.52), true, -1.0, true)
			# (A lighter upper half, as on the buttons.)
			draw_circle(centre - Vector2(0, r * 0.14), r * 0.76, Color(1.0, 0.84, 0.36) if open else Color(0.46, 0.51, 0.59), true, -1.0, true)
