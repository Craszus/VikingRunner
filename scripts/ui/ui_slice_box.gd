class_name UiSliceBox
extends StyleBox
## A nine-slice of a piece of the menu atlas, drawn at `scale` (the atlas is
## painted at twice the menus' units): the corners keep their shape, the
## middle stretches. `pad` atlas pixels around the piece hold its shadow and
## are drawn outside the box. Used for the button faces.

var texture: Texture2D
var region := Rect2()
## Source pixels kept whole at each side: left, top, right, bottom.
var margins := Vector4.ZERO
var scale := 0.5
var pad := 0.0
var modulate := Color.WHITE


static func make(piece: String, slice_margins: Vector4, shadow_pad := 0.0) -> UiSliceBox:
	var box := UiSliceBox.new()
	box.texture = UiTheme.atlas()
	box.region = UiAtlas.REGIONS[piece]
	box.margins = slice_margins
	box.scale = UiAtlas.SCALE
	box.pad = shadow_pad
	return box


func padded(left: float, top: float, right: float, bottom: float) -> UiSliceBox:
	content_margin_left = left
	content_margin_top = top
	content_margin_right = right
	content_margin_bottom = bottom
	return self


## A copy with content margins of its own (the picture is shared).
func copy() -> UiSliceBox:
	var box := UiSliceBox.new()
	box.texture = texture
	box.region = region
	box.margins = margins
	box.scale = scale
	box.pad = pad
	box.modulate = modulate
	return box.padded(content_margin_left, content_margin_top, content_margin_right, content_margin_bottom)


func _draw(to_canvas_item: RID, rect: Rect2) -> void:
	if texture == null or rect.size.x <= 0.0 or rect.size.y <= 0.0:
		return
	rect = rect.grow(pad * scale)
	# [where in the box, how long, where in the piece, how long] for each run.
	var columns := _runs(rect.position.x, rect.size.x, region.position.x, region.size.x, margins.x, margins.z, scale)
	var rows := _runs(rect.position.y, rect.size.y, region.position.y, region.size.y, margins.y, margins.w, scale)
	var rid := texture.get_rid()
	for row: Array in rows:
		for column: Array in columns:
			RenderingServer.canvas_item_add_texture_rect_region(to_canvas_item,
				Rect2(column[0], row[0], column[1], row[1]), rid, Rect2(column[2], row[2], column[3], row[3]), modulate)


## One axis cut in three: the start, the middle and the end.
static func _runs(at: float, length: float, from: float, source: float, first: float, last: float, k: float) -> Array:
	var a := first * k
	var b := last * k
	if a + b > length:
		# Too small for both ends: they share what there is.
		var shrink := length / maxf(a + b, 0.001)
		a *= shrink
		b *= shrink
	var runs := [[at, a, from, first]]
	var middle := length - a - b
	var middle_source := source - first - last
	if middle > 0.01 and middle_source > 0.0:
		runs.append([at + a, middle, from + first, middle_source])
	runs.append([at + length - b, b, from + source - last, last])
	return runs
