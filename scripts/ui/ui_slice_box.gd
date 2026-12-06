class_name UiSliceBox
extends StyleBox
## A nine-slice of a piece of the menu atlas that can be drawn at any size:
## the corners keep their shape at `scale` (or at whatever fits the height of
## the box, for bars), the middle stretches or repeats. Used for the wooden
## panel, the header board, the button bars and the slider groove.

var texture: Texture2D
var region := Rect2()
## Source pixels kept whole at each side: left, top, right, bottom.
var margins := Vector4.ZERO
var scale := 1.0
## Bars: the whole height of the piece is fitted to the box, so its ends keep their shape.
var fit_height := false
## The middle repeats instead of stretching once it is this many times its own size.
var tile_v := false
var tile_h := false
var modulate := Color.WHITE
## The piece is drawn this much smaller than the box, top and bottom (a bar
## lower than the medallion that stands on it).
var shrink := 0.0


static func make(piece: String, slice_margins: Vector4, piece_scale := 1.0) -> UiSliceBox:
	var box := UiSliceBox.new()
	box.texture = UiTheme.atlas()
	box.region = UiAtlas.REGIONS[piece]
	box.margins = slice_margins
	box.scale = piece_scale
	return box


func pad(left: float, top: float, right: float, bottom: float) -> UiSliceBox:
	content_margin_left = left
	content_margin_top = top
	content_margin_right = right
	content_margin_bottom = bottom
	return self


func tinted(colour: Color) -> UiSliceBox:
	var box: UiSliceBox = duplicate()
	box.texture = texture
	box.region = region
	box.margins = margins
	box.scale = scale
	box.fit_height = fit_height
	box.tile_v = tile_v
	box.tile_h = tile_h
	box.shrink = shrink
	box.modulate = colour
	return box


func _draw(to_canvas_item: RID, rect: Rect2) -> void:
	if texture == null or rect.size.x <= 0.0 or rect.size.y <= 0.0:
		return
	rect = rect.grow_individual(0.0, -shrink, 0.0, -shrink)
	var k := rect.size.y / region.size.y if fit_height else scale
	# [where in the box, how long, where in the piece, how long] for each run.
	var columns := _runs(rect.position.x, rect.size.x, region.position.x, region.size.x, margins.x, margins.z, k, tile_h)
	var rows := _runs(rect.position.y, rect.size.y, region.position.y, region.size.y, margins.y, margins.w, k, tile_v)
	var rid := texture.get_rid()
	for row: Array in rows:
		for column: Array in columns:
			RenderingServer.canvas_item_add_texture_rect_region(to_canvas_item,
				Rect2(column[0], row[0], column[1], row[1]), rid, Rect2(column[2], row[2], column[3], row[3]), modulate)


## One axis cut in three: the start, the middle (once, or repeated) and the end.
static func _runs(at: float, length: float, from: float, source: float, first: float, last: float, k: float,
		tile: bool) -> Array:
	var a := first * k
	var b := last * k
	if a + b > length:
		# Too small for both ends: they share what there is.
		var shrink := length / maxf(a + b, 0.001)
		a *= shrink
		b *= shrink
	var runs := []
	if first > 0.0:
		runs.append([at, a, from, first])
	var middle := length - a - b
	var middle_source := source - first - last
	if middle > 0.01 and middle_source > 0.0:
		var count := maxi(1, roundi(middle / (middle_source * k))) if tile else 1
		for i in count:
			runs.append([at + a + middle * i / count, middle / count, from + first, middle_source])
	if last > 0.0:
		runs.append([at + length - b, b, from + source - last, last])
	return runs
