class_name ChapterMap
extends Control
## The chapter select (docs/references/ui_chapters.jpg): a parchment scroll
## over a painted map, with one round mark per chapter (Chapters.LIST) joined
## by a dotted golden path. Open chapters glow and can be picked; the
## longship stands by the one a run will start in. Locked ones show a
## padlock, and those not made yet say so.

signal chosen(id: String)
signal closed

const MAP := "res://textures/ui/ui_map.png"
const SCROLL := "res://textures/ui/ui_scroll.png"

var selected := Chapters.FIRST
var _marks := {} ## chapter id -> centre of its mark, in this control
var _mark_size := 80.0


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

	var back := TextureRect.new()
	back.texture = load(MAP)
	back.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	back.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	back.set_anchors_preset(Control.PRESET_FULL_RECT)
	back.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(back)

	# The scroll: as large as fits above the two arrows.
	var buttons := 104.0
	var room := Rect2(inset.x + 10.0, inset.y + 8.0, view.x - inset.x - inset.z - 20.0,
		view.y - inset.y - inset.w - 16.0 - buttons)
	var paper: Texture2D = load(SCROLL)
	var aspect := float(paper.get_width()) / paper.get_height()
	var size := Vector2(minf(room.size.x, room.size.y * aspect), 0.0)
	size.y = size.x / aspect
	var at := room.position + (room.size - size) * Vector2(0.5, 0.42 if upright else 0.5)
	var scroll := TextureRect.new()
	scroll.texture = paper
	scroll.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	scroll.position = at
	scroll.size = size
	scroll.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(scroll)

	# The name of the screen, cut into the roller at the top.
	var heading := "KAPITTELVALG"
	var title := UiTheme.carved(heading, UiTheme.fit_size(heading, size.x * 0.56, int(size.y * 0.115)))
	title.position = at + Vector2(size.x * 0.14, size.y * 0.035)
	title.size = Vector2(size.x * 0.72, size.y * 0.155)
	add_child(title)

	_mark_size = clampf(size.x * 0.088, 58.0, 92.0)
	for chapter in Chapters.LIST:
		_marks[chapter.id] = at + (chapter.at as Vector2) * size
	var path := _Path.new()
	path.map = self
	path.set_anchors_preset(Control.PRESET_FULL_RECT)
	path.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(path)

	var name_size := clampi(int(size.x * 0.026), 15, 24)
	for chapter in Chapters.LIST:
		var id: String = chapter.id
		var open := Chapters.is_open(id)
		var centre: Vector2 = _marks[id]
		var mark := TextureButton.new()
		mark.texture_normal = UiTheme.piece("m_rune" if open else "m_lock")
		mark.ignore_texture_size = true
		mark.stretch_mode = TextureButton.STRETCH_KEEP_ASPECT_CENTERED
		mark.size = Vector2.ONE * _mark_size
		mark.position = centre - mark.size * 0.5
		mark.focus_mode = Control.FOCUS_NONE
		if open:
			mark.pressed.connect(func() -> void:
				Sound.play("click")
				selected = id
				build())
		else:
			mark.modulate = Color(0.9, 0.88, 0.86)
			mark.mouse_filter = Control.MOUSE_FILTER_IGNORE
		add_child(mark)
		var label := UiTheme.label((chapter.name as String).to_upper(), name_size, UiTheme.INK if open else UiTheme.INK.darkened(0.1))
		label.add_theme_color_override("font_shadow_color", Color(1.0, 0.93, 0.75, 0.5))
		label.add_theme_constant_override("shadow_offset_y", 1)
		label.size = Vector2(size.x * 0.3, name_size * 1.3)
		label.position = centre + Vector2(-label.size.x * 0.5, _mark_size * 0.5 + 1.0)
		label.mouse_filter = Control.MOUSE_FILTER_IGNORE
		add_child(label)
		if not open:
			# Only what is true: not made yet, or not reached yet.
			var note := UiTheme.label("KOMMER" if not Chapters.built(id) else "LÅST", maxi(12, name_size - 5), UiTheme.INK.lightened(0.15))
			note.add_theme_color_override("font_shadow_color", Color.TRANSPARENT)
			note.size = Vector2(size.x * 0.3, name_size)
			note.position = label.position + Vector2(0.0, name_size * 1.18)
			note.mouse_filter = Control.MOUSE_FILTER_IGNORE
			add_child(note)
		if id == selected:
			# The longship: here the run starts.
			var ship := UiTheme.icon("ship", Vector2.ONE * _mark_size * 0.95)
			ship.size = ship.custom_minimum_size
			ship.position = centre + Vector2(-_mark_size * 1.12, -_mark_size * 0.98)
			add_child(ship)

	var rose := _mark_size * 1.5
	var compass := UiTheme.icon("compass", Vector2.ONE * rose)
	compass.size = compass.custom_minimum_size
	compass.modulate = Color(1, 1, 1, 0.85)
	compass.position = Vector2(view.x - inset.z - rose - 14.0,
		(at.y + size.y + 6.0) if upright else (view.y - inset.w - rose - 14.0))
	add_child(compass)

	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 36 if not upright else 16)
	row.alignment = BoxContainer.ALIGNMENT_CENTER
	row.add_child(_arrow("TILBAKE", true, func() -> void: closed.emit()))
	row.add_child(_arrow("START", false, func() -> void: chosen.emit(selected)))
	row.position = Vector2(0.0, view.y - inset.w - buttons - 2.0)
	row.size = Vector2(view.x, buttons)
	add_child(row)


## A carved wooden arrow sign with a word cut into it.
func _arrow(text: String, left: bool, action: Callable) -> Button:
	var b := Button.new()
	b.text = text
	b.focus_mode = Control.FOCUS_NONE
	b.custom_minimum_size = Vector2(228, 100)
	var sign := TextureRect.new()
	sign.texture = UiTheme.piece("arrow")
	sign.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	sign.flip_h = left
	sign.show_behind_parent = true
	sign.mouse_filter = Control.MOUSE_FILTER_IGNORE
	sign.set_anchors_preset(Control.PRESET_FULL_RECT)
	b.add_child(sign)
	for state in ["normal", "hover", "pressed", "focus", "disabled"]:
		var s := StyleBoxEmpty.new()
		# The word stands on the shaft, clear of the arrow's head.
		s.content_margin_left = 62.0 if left else 14.0
		s.content_margin_right = 14.0 if left else 62.0
		b.add_theme_stylebox_override(state, s)
	for state in ["font_color", "font_hover_color", "font_focus_color"]:
		b.add_theme_color_override(state, UiTheme.CARVED)
	b.add_theme_color_override("font_pressed_color", UiTheme.CARVED.darkened(0.3))
	b.add_theme_font_size_override("font_size", UiTheme.fit_size(text, 140.0, 34))
	b.pressed.connect(func() -> void: Sound.play("click"))
	b.pressed.connect(action)
	return b


## The dotted golden path between the marks, and the light under those that are open.
class _Path:
	extends Control
	var map: ChapterMap

	func _draw() -> void:
		var list := Chapters.LIST
		for i in list.size() - 1:
			var a: Vector2 = map._marks[list[i].id]
			var b: Vector2 = map._marks[list[i + 1].id]
			var lit := Chapters.is_open(list[i].id) and Chapters.is_open(list[i + 1].id)
			var across := (b - a).orthogonal() * (0.2 if i % 2 == 0 else -0.2)
			var bend := (a + b) * 0.5 + across
			var steps := maxi(6, int(a.distance_to(b) / (map._mark_size * 0.27)))
			for n in range(1, steps):
				var t := float(n) / steps
				var p := a.lerp(bend, t).lerp(bend.lerp(b, t), t)
				if p.distance_to(a) < map._mark_size * 0.6 or p.distance_to(b) < map._mark_size * 0.6:
					continue
				var r := map._mark_size * 0.062
				draw_circle(p, r + 1.5, Color(0.35, 0.2, 0.08, 0.55 if lit else 0.3))
				draw_circle(p, r, Color(1.0, 0.84, 0.4) if lit else Color(0.72, 0.58, 0.36, 0.7))
		for chapter in list:
			if not Chapters.is_open(chapter.id):
				continue
			var chosen: bool = chapter.id == map.selected
			var g := map._mark_size * (2.3 if chosen else 1.7)
			draw_texture_rect(UiWidgets.glow(), Rect2(map._marks[chapter.id] - Vector2.ONE * g * 0.5, Vector2.ONE * g),
				false, Color(1.0, 0.8, 0.3, 0.95 if chosen else 0.6))
