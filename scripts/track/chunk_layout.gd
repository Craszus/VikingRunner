class_name ChunkLayout
extends Resource
## A hand-made obstacle pattern for one or more chunk kinds, tagged 1-5.
## One string per row, one character per lane from left to right. Bridges and
## splits have two lanes (the split's middle lane is the high route).
## A number after a space spaces that row further from the next one
## (1.0 = one row gap of running, the default is 1.25).
##   .  empty                 $  empty, with a line of coins
##   b  barrel   h  hurdle    j  barrel or hurdle
##   r  rope     c  crates    k  cart     x  crates or cart
##   o  rolling barrel (a barrel where it cannot roll)
##   ?  any obstacle

const CELLS := {
	"b": ["barrel"], "h": ["hurdle"], "j": ["barrel", "hurdle"], "r": ["rope"],
	"c": ["crates"], "k": ["cart"], "x": ["crates", "cart"], "o": ["rolling"],
	"?": ["barrel", "hurdle", "rope", "crates", "cart", "rolling"],
}
const OPEN := ".$"
const DEFAULT_SPACING := 1.25
## Same-lane obstacles must be at least this many row gaps apart (0.8 s).
const MIN_SPACING := 0.8

@export var chunk_kinds := PackedStringArray()
@export_range(1, 5) var difficulty := 1
@export var rows := PackedStringArray()


static func lane_count(kind: String) -> int:
	return 2 if kind == "bridge" or kind == "split" else 3


static func lanes_for(kind: String) -> Array[int]:
	if lane_count(kind) == 2:
		return [-1, 1]
	return [-1, 0, 1]


static func cells_of(row: String) -> String:
	return row.get_slice(" ", 0)


static func spacing_of(row: String) -> float:
	var parts := row.split(" ", false)
	return parts[1].to_float() if parts.size() > 1 else DEFAULT_SPACING


## Empty when the layout keeps the hard rules, otherwise what is wrong.
func problems() -> String:
	if chunk_kinds.is_empty() or rows.is_empty():
		return "no chunk kinds or rows"
	var count := lane_count(chunk_kinds[0])
	for kind in chunk_kinds:
		if lane_count(kind) != count:
			return "chunk kinds with different lane counts"
	for row in rows:
		var cells := cells_of(row)
		if cells.length() != count:
			return "row '%s' needs %d lanes" % [row, count]
		var open := 0
		for ch in cells:
			if OPEN.contains(ch):
				open += 1
			elif not CELLS.has(ch):
				return "row '%s' has unknown '%s'" % [row, ch]
		if open == 0:
			return "row '%s' blocks every lane" % row
		if spacing_of(row) < MIN_SPACING:
			return "row '%s' is too close to the next" % row
	return ""
