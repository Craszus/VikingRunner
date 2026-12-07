class_name PlatformLevel
extends RefCounted
## A hand-made 2D level, parsed from a text map (see Levels). One character
## per 1 m cell; the first map line is the top. Cell (cx, cy) covers
## x cx..cx+1 and y cy..cy+1, with y up and row 0 at the bottom.
##
##   #  solid ground or wall (looks like the theme: wood, turf, rock)
##   B  solid wooden beam
##   =  plank: jump up through it, stand on it, down + jump drops through
##   H  ladder (its top can be stood on)     |  hanging rope
##   ^  spikes                               C  crate you can push
##   w  wolf (e works too)   v  vette   V  rival viking   d  draug   m  volve (see PlatformEnemy)
##   r  rune    o  coin    +  heart
##   F  checkpoint                           S  start   X  way out
##   p  lever that opens every G gate        q  lever that opens every K gate
##   G K  gates: solid until their lever is pulled (or a plate is held down)
##   _  pressure plate: holds every G gate open while you, a crate or an
##      enemy stands on it                 ~  the same for the K gates
##   D  drawbridge: a deck that is only there while the G gates are open
##   E  the same for the K gates
##   1-9  a hint: shown the first time you come by (the level's "hints")
##   h  hearth   s  shield on the wall   t  torch     (decoration only)
##   . or space: empty

var name := ""
var theme := "longhouse"
var entrance := "longhouse"
var width := 0
var height := 0
var rows: Array[String] = [] ## bottom row first
var open_gates := {} ## "G" / "K": true once their lever is pulled, or while a plate is held
var hints: Array = [] ## the texts of the hints 1-9, in order


static func parse(data: Dictionary) -> PlatformLevel:
	var level := PlatformLevel.new()
	level.name = data.get("name", "")
	level.theme = data.get("theme", "longhouse")
	level.entrance = data.get("entrance", "longhouse")
	level.hints = data.get("hints", [])
	var lines: PackedStringArray = str(data.map).split("\n")
	var kept: Array[String] = []
	for line in lines:
		if line.strip_edges() != "":
			kept.append(line.strip_edges()) # maps are indented in code: use "." for empty
	kept.reverse()
	for line in kept:
		level.width = maxi(level.width, line.length())
	for line in kept:
		level.rows.append(line.rpad(level.width, "."))
	level.height = level.rows.size()
	return level


## The character in a cell. Outside the map: walls at the sides, open above
## and below (falling out of the bottom is a fall).
func at(cx: int, cy: int) -> String:
	if cy < 0 or cy >= height:
		return "."
	if cx < 0 or cx >= width:
		return "#"
	return rows[cy][cx]


func solid(cx: int, cy: int) -> bool:
	var c := at(cx, cy)
	if c == "#" or c == "B":
		return true
	if c == "G" or c == "K":
		return not open_gates.get(c, false)
	return false


func ladder(cx: int, cy: int) -> bool:
	return at(cx, cy) == "H"


func rope(cx: int, cy: int) -> bool:
	return at(cx, cy) == "|"


## Stood on from above only: planks, the top of a ladder, and a drawbridge
## that is down.
func one_way(cx: int, cy: int) -> bool:
	var c := at(cx, cy)
	return c == "=" or (c == "H" and at(cx, cy + 1) != "H") or bridge(cx, cy)


## A drawbridge cell whose deck is down.
func bridge(cx: int, cy: int) -> bool:
	var c := at(cx, cy)
	return (c == "D" and open_gates.get("G", false)) or (c == "E" and open_gates.get("K", false))


## The gates ("G" / "K") a pressure plate holds open, or "" if the cell is
## not a plate.
func plate(cx: int, cy: int) -> String:
	var c := at(cx, cy)
	return "G" if c == "_" else ("K" if c == "~" else "")


## Every cell with this character, as Vector2i.
func find(c: String) -> Array[Vector2i]:
	var result: Array[Vector2i] = []
	for cy in height:
		var row := rows[cy]
		for cx in width:
			if row[cx] == c:
				result.append(Vector2i(cx, cy))
	return result


func first(c: String) -> Vector2i:
	var all := find(c)
	return all[0] if not all.is_empty() else Vector2i(1, 1)


## Moves an axis-aligned box (pos = bottom centre, size) through the map by
## vel * dt, stopping at solid cells and the given extra solid rects.
## One-way cells stop it only when falling onto them from above, unless
## drop is true. Returns {pos, vel, floor, wall, ceiling}.
func move(pos: Vector2, size: Vector2, vel: Vector2, dt: float, extra: Array[Rect2] = [],
		drop := false, ladders_stand := true) -> Dictionary:
	var result := {"pos": pos, "vel": vel, "floor": false, "wall": 0, "ceiling": false}
	var half := size.x * 0.5
	# Sideways: stop at the nearest solid cell or rect in the way.
	var nx := pos.x + vel.x * dt
	if vel.x != 0.0:
		var dir := signf(vel.x)
		var limit := nx
		var cx := floori(nx + half * dir)
		for cy in range(floori(pos.y + 0.001), floori(pos.y + size.y - 0.001) + 1):
			if solid(cx, cy):
				limit = cx - half - 0.0005 if dir > 0.0 else cx + 1 + half + 0.0005
		var before := Rect2(pos.x - half, pos.y + 0.001, size.x, size.y - 0.002)
		var after := Rect2(nx - half, pos.y + 0.001, size.x, size.y - 0.002)
		for r in extra:
			if after.intersects(r) and not before.intersects(r):
				var stop := r.position.x - half - 0.0005 if dir > 0.0 else r.end.x + half + 0.0005
				limit = minf(limit, stop) if dir > 0.0 else maxf(limit, stop)
		if limit != nx:
			nx = limit
			result.wall = int(dir)
			result.vel.x = 0.0
	# Up and down.
	var ny := pos.y + vel.y * dt
	var left := floori(nx - half + 0.001)
	var right := floori(nx + half - 0.001)
	if vel.y < 0.0:
		var cy := floori(ny)
		for cx in range(left, right + 1):
			var top := float(cy + 1)
			var lands := solid(cx, cy)
			if not lands and not drop and pos.y >= top - 0.05:
				lands = one_way(cx, cy) and (ladders_stand or at(cx, cy) != "H")
			if lands and ny < top:
				ny = top
				result.floor = true
				result.vel.y = 0.0
		var feet := Rect2(nx - half + 0.001, ny, size.x - 0.002, 0.001)
		for r in extra:
			if pos.y >= r.end.y - 0.05 and ny < r.end.y and feet.position.x < r.end.x and feet.end.x > r.position.x:
				ny = r.end.y
				result.floor = true
				result.vel.y = 0.0
	elif vel.y > 0.0:
		var head := ny + size.y
		var cy := floori(head)
		for cx in range(left, right + 1):
			if solid(cx, cy) and head > cy:
				ny = cy - size.y
				result.ceiling = true
				result.vel.y = 0.0
		for r in extra:
			var was_below := pos.y + size.y <= r.position.y + 0.05
			if was_below and ny + size.y > r.position.y and nx + half > r.position.x and nx - half < r.end.x:
				ny = r.position.y - size.y
				result.ceiling = true
				result.vel.y = 0.0
	result.pos = Vector2(nx, ny)
	return result


## True if the box stands on something (checked a hair below its feet).
func grounded(pos: Vector2, size: Vector2, extra: Array[Rect2] = []) -> bool:
	return move(pos, size, Vector2(0.0, -1.0), 0.02, extra).floor
