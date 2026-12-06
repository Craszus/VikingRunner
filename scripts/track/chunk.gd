class_name Chunk
extends Node3D
## One piece of track: a Path3D centre line, ground mesh, obstacles and coins.
## Positions along the chunk are metres from its start; lanes are -1, 0, 1.

const KINDS := {
	"straight": {"length": 40.0, "turn": 0.0, "rise": 0.0},
	"left": {"length": 40.0, "turn": 45.0, "rise": 0.0},
	"right": {"length": 40.0, "turn": -45.0, "rise": 0.0},
	"bridge": {"length": 50.0, "turn": 0.0, "rise": 0.0},
	"ramp_up": {"length": 30.0, "turn": 0.0, "rise": 4.0},
	"ramp_down": {"length": 30.0, "turn": 0.0, "rise": -4.0},
	"split": {"length": 60.0, "turn": 0.0, "rise": 0.0},
	"merge": {"length": 30.0, "turn": 0.0, "rise": 0.0},
	"fork": {"length": 94.0, "turn": 0.0, "rise": 0.0},
	"gap_left": {"length": 90.0, "turn": 0.0, "rise": 0.0},
	"gap_right": {"length": 90.0, "turn": 0.0, "rise": 0.0},
}
## Merge: one lane between these offsets (8 m, under 1 s of running).
const SINGLE_FROM := 11.0
const SINGLE_TO := 19.0
## Bridge: the road funnels 3 -> 2 lanes and back over this distance.
const TAPER := 10.0
## Fork: a shared stem where the player can still choose, then each branch swings this far sideways, then runs straight again.
const FORK_OFFSET := 11.0
const FORK_STEM := 24.0
const FORK_BEND := 50.0
## The branches can be swapped until here, where the two roads come apart.
const FORK_COMMIT := 42.0
## The road not taken turns off to the side.
## It narrows to nothing at the end.
const EXIT_LENGTH := 130.0
const EXIT_SIDE_DEGREES := 75.0
const FORK_SLOPE_LENGTH := 30.0
const FORK_STUB := 160.0
## Gap: an outer lane swings out (and maybe up), runs on its own with holes
## to jump over, then joins the road again. set_gap() picks how far, how high,
## how long and where the holes are, each time the chunk is used.
const GAP_OUT_FROM := 6.0
const GAP_BLEND := 12.0 ## metres to swing out, and to swing back in
const GAP_OUT_TO := GAP_OUT_FROM + GAP_BLEND
## Split: the high route, in one of the lanes.
const HIGH := 2.5
const HIGH_FROM := 6.0
const HIGH_TOP := 16.0
const HIGH_END := 44.0
const HIGH_TO := 54.0

var kind := "straight"
var length := 40.0
var start_s := 0.0 ## run distance at the start of this chunk
var path := Path3D.new()
var obstacles: Array[Dictionary] = []
var coins: Array[Dictionary] = []
var gate := {}
var side := -1 ## fork: the branch the centre line follows (-1 left, 1 right)
var lean := -1.0 ## fork: the branch the track frame follows (side, except while building)
var rise_after := 4.0 ## fork: height change of the ramp that follows
var chosen := false ## fork: the player has taken a branch
var _stubs := {} ## fork: road drawn past each branch until the real track exists
var _others := {} ## fork: the road shown past the branch not taken
var _road_cache := {} ## fork: every stub and exit road built so far
var high_lane := 0 ## split: the lane with the high route
var gap_drift := 2.0 ## gap: extra sideways distance of the lane that splits off
var gap_height := 0.0 ## gap: and its height above the road
var gap_in_from := 50.0 ## gap: where it starts to swing back in
var gap_out_to := GAP_OUT_TO ## gap: where it is fully out (later on the village road)
var holes: Array[Vector2] = [] ## gap: from/to offsets of the holes
var _lane_width := 2.5
var _content := Node3D.new()
var _pending: Array = [] ## may hold nodes freed meanwhile, so untyped


func setup(chunk_kind: String, lane_width: float) -> void:
	_lane_width = lane_width
	kind = chunk_kind
	length = KINDS[kind].length
	add_child(path)
	if kind == "fork":
		_build_fork(lane_width)
	else:
		_build_ground(lane_width)
	path.curve = _make_curve()
	add_child(_content)


## Transform on the centre line, in chunk space. -Z of the basis points forward.
func local_frame(offset: float) -> Transform3D:
	var turn := deg_to_rad(KINDS[kind].turn)
	var u := offset / length
	var heading := turn * u
	var pos := Vector3(0.0, 0.0, -offset)
	if not is_zero_approx(turn):
		var radius := length / turn
		pos = Vector3(-radius * (1.0 - cos(heading)), 0.0, -radius * sin(heading))
	pos.y = KINDS[kind].rise * smoothstep(0.0, 1.0, u)
	if kind == "fork":
		var t := clampf((offset - FORK_STEM) / FORK_BEND, 0.0, 1.0)
		pos.x = lean * FORK_OFFSET * smoothstep(0.0, 1.0, t)
		heading = -atan(lean * FORK_OFFSET * 6.0 * t * (1.0 - t) / FORK_BEND)
	return Transform3D(Basis(Vector3.UP, heading), pos)


## Height of the walkable surface above the centre line.
func floor_height(offset: float, lane: int) -> float:
	if lane != 0 and lane == gap_side():
		# Rises only once fully out on its own, and is down again before it
		# swings back, so stepping in and out is always on the level.
		return gap_height * (smoothstep(GAP_OUT_TO, GAP_OUT_TO + 10.0, offset)
			- smoothstep(gap_in_from - 10.0, gap_in_from, offset))
	if kind != "split" or lane != high_lane or offset < HIGH_FROM or offset > HIGH_TO:
		return 0.0
	if offset < HIGH_TOP:
		return HIGH * inverse_lerp(HIGH_FROM, HIGH_TOP, offset)
	if offset > HIGH_END:
		return HIGH * inverse_lerp(HIGH_TO, HIGH_END, offset)
	return HIGH


## Sideways position of a lane. A bridge has two lanes at half the spacing.
func lane_x(lane: int, lane_width: float) -> float:
	return lane * lane_width * (0.5 if kind == "bridge" else 1.0)


## Like lane_x, but follows the lane that splits off on a gap chunk.
func lane_x_at(lane: int, lane_width: float, offset: float) -> float:
	var x := lane_x(lane, lane_width)
	if lane != 0 and lane == gap_side():
		x += lane * drift(offset)
	return x


## Gap chunk: -1 or 1 for the lane that splits off, 0 on other chunks.
func gap_side() -> int:
	return {"gap_left": -1, "gap_right": 1}.get(kind, 0)


## Extra sideways distance of the lane that splits off.
func drift(offset: float) -> float:
	if gap_side() == 0:
		return 0.0
	return gap_drift * _gap_blend(offset)


## 0 where the lane runs with the road, 1 where it is fully out on its own.
func _gap_blend(offset: float) -> float:
	return smoothstep(GAP_OUT_FROM, gap_out_to, offset) - smoothstep(gap_in_from, gap_in_from + GAP_BLEND, offset)


## The lane that split off has open air on both sides here.
func separated(offset: float) -> bool:
	return drift(offset) > 0.6


func in_hole(offset: float, lane: int) -> bool:
	if lane == 0 or lane != gap_side():
		return false
	for hole in holes:
		if offset > hole.x and offset < hole.y:
			return true
	return false


## Gap: shapes the lane that splits off and builds it, with its holes, posts
## under it when it is raised, and dark edges that make the holes easy to read.
func set_gap(drift_amount: float, height: float, in_from: float, hole_list: Array[Vector2],
		road_end := -1.0, out_to := GAP_OUT_TO) -> void:
	var end := road_end if road_end > 0.0 else length
	gap_out_to = out_to
	gap_drift = drift_amount
	gap_height = height
	gap_in_from = in_from
	holes = hole_list
	var out := gap_side()
	var outer := func(o: float) -> float: return out * (_lane_width + drift(o))
	var width := func(_o: float) -> float: return _lane_width
	var lift := func(o: float) -> float: return floor_height(o, out)
	var start := 0.0
	for hole in holes:
		_add_strip(outer, width, 0.0, Shapes.GROUND, start, hole.x, lift, _content, 2.0)
		for edge: float in [hole.x - 0.3, hole.y]:
			_add_strip(outer, width, 0.012, Shapes.HOLE_EDGE, edge, edge + 0.3, lift, _content)
		start = hole.y
	_add_strip(outer, width, 0.0, Shapes.GROUND, start, end, lift, _content, 2.0)
	var post_at := GAP_OUT_FROM
	while post_at < end:
		var h := floor_height(post_at, out)
		if h > 0.4 and not in_hole(post_at, out):
			var post := Shapes.sized_box(Vector3(0.35, h, 0.35), Shapes.HOLE_EDGE.lightened(0.25),
					local_frame(post_at).translated_local(Vector3(outer.call(post_at), h * 0.5 - 0.02, 0.0)))
			_attach(post)
		post_at += 6.0


## Lanes that layout rows use: not the high route or the lane that splits off.
func layout_lanes() -> Array[int]:
	var lanes: Array[int] = [-1, 0, 1]
	if kind == "bridge":
		lanes.erase(0)
	if kind == "split":
		lanes.erase(high_lane)
	if gap_side() != 0:
		lanes.erase(gap_side())
	return lanes


## Split: puts the high route in a lane. Built with the content, since the lane
## changes every time the chunk is used.
func set_high_lane(lane: int) -> void:
	high_lane = lane
	var points: Array[float] = [HIGH_FROM, HIGH_TOP, HIGH_END, HIGH_TO]
	var x := lane_x(lane, _lane_width)
	for i in 3:
		var a := Vector3(x, floor_height(points[i], lane), -points[i])
		var b := Vector3(x, floor_height(points[i + 1], lane), -points[i + 1])
		var slab := Shapes.sized_box(Vector3(2.3, 0.3, a.distance_to(b)), Shapes.LINE,
				Transform3D(Basis.looking_at(b - a), (a + b) * 0.5 - Vector3(0.0, 0.15, 0.0)))
		_attach(slab)


## Commits a fork to its current side and drops everything on the other one.
func choose() -> void:
	chosen = true
	path.curve = _make_curve()
	_stubs[side].visible = false
	_stubs[-side].visible = false
	_others[-side].visible = true
	# Branch 0 is the shared stem before the roads part.
	var mine := func(item: Dictionary) -> bool: return item.branch == side or item.branch == 0
	obstacles.assign(obstacles.filter(mine))
	coins.assign(coins.filter(mine))


## Draws the roads past the branches to match the ramp that comes next.
## Each variant is built once and kept with the pooled chunk, so reusing a
## fork never builds road in the middle of a run.
func set_ramp(rise: float) -> void:
	rise_after = rise
	for road: Node3D in _road_cache.values():
		road.visible = false
	for way: int in [-1, 1]:
		var stub_key := "stub %d %d" % [rise, way]
		var exit_key := "exit %d" % way
		if not _road_cache.has(stub_key):
			lean = way
			_road_cache[stub_key] = _make_road(_slope(local_frame(length).origin, rise), _lane_width)
		if not _road_cache.has(exit_key):
			_road_cache[exit_key] = _make_exit(exit_points(way), _lane_width)
		_stubs[way] = _road_cache[stub_key]
		_others[way] = _road_cache[exit_key]
		_stubs[way].visible = true
		_others[way].visible = false
	lean = -1.0


## Centre line of the road not taken, from the end of branch `way`.
func exit_points(way: int) -> Array[Vector3]:
	var kept := lean
	lean = way
	var point := local_frame(length).origin
	lean = kept
	var points: Array[Vector3] = [point]
	var step_length := 2.0
	for i in int(EXIT_LENGTH / step_length):
		var d := (i + 1) * step_length
		var turn := smoothstep(0.0, 1.0, d / 60.0)
		# Positive x is to the right.
		var angle := deg_to_rad(EXIT_SIDE_DEGREES * way) * turn
		point += Vector3(sin(angle), 0.0, -cos(angle)) * step_length
		points.append(point)
	return points


func _make_exit(points: Array[Vector3], lane_width: float) -> Node3D:
	var road := Node3D.new()
	var count := points.size() - 1
	for part: Array in [[0.0, lane_width * 3.0, 0.0, Shapes.GROUND],
			[-lane_width * 0.5, 0.08, 0.01, Shapes.LINE], [lane_width * 0.5, 0.08, 0.01, Shapes.LINE]]:
		var st := SurfaceTool.new()
		st.begin(Mesh.PRIMITIVE_TRIANGLES)
		st.set_normal(Vector3.UP)
		var edges: Array = []
		for i in count + 1:
			var ahead := points[mini(i + 1, count)] - points[maxi(i - 1, 0)]
			var right := ahead.cross(Vector3.UP).normalized()
			var narrow := clampf((count - i) / (count * 0.35), 0.0, 1.0)
			var centre: Vector3 = points[i] + right * float(part[0]) * narrow + Vector3(0.0, float(part[2]), 0.0)
			var half: Vector3 = right * float(part[1]) * 0.5 * narrow
			edges.append([centre - half, centre + half])
		for i in count:
			var a: Array = edges[i]
			var b: Array = edges[i + 1]
			for v: Vector3 in [a[0], b[0], b[1], a[0], b[1], a[1]]:
				st.add_vertex(v)
		var node := MeshInstance3D.new()
		node.mesh = st.commit()
		node.material_override = Shapes.two_sided(part[3]) # seen from below too
		road.add_child(node)
	add_child(road)
	return road


func _slope(from: Vector3, rise: float) -> Array[Vector3]:
	var points: Array[Vector3] = []
	for k in 9:
		var u := k / 8.0
		points.append(from + Vector3(0.0, rise * smoothstep(0.0, 1.0, u), -FORK_SLOPE_LENGTH * u))
	points.append(from + Vector3(0.0, rise, -FORK_STUB))
	return points


func frame_at(offset: float) -> Transform3D:
	return transform * local_frame(offset)


func end_transform() -> Transform3D:
	return frame_at(length)


## Rolls a barrel `distance` metres towards the player.
func roll(o: Dictionary, distance: float) -> void:
	o.s -= distance
	var node: Node3D = o.node
	node.transform = local_frame(o.s - start_s).translated_local(Vector3(o.x, 0.0, 0.0))
	node.get_child(0).rotation.x += distance / ObstacleTypes.ROLL_RADIUS


## The way into a 2D section in one lane: {s, lane, x, node, used, level}.
## Its look (longhouse, burial mound, rune portal) fits the level behind it.
func add_gate(offset: float, lane: int, lane_width: float, level := 0) -> void:
	var x := lane_x_at(lane, lane_width, offset)
	var node := PlatformArt.entrance(Levels.at(level).entrance)
	node.transform = local_frame(offset).translated_local(Vector3(x, 0.0, 0.0))
	node.visible = false
	_attach(node)
	gate = {"s": start_s + offset, "lane": lane, "x": x, "node": node, "used": false, "level": level}


## Houses around the end of the village road, a sign where it turns off,
## and the name over the gate.
func add_village(gate_at: float, lane_width: float, title := "LANDSBY") -> void:
	var side := gap_side()
	var road_x := side * (lane_width + gap_drift)
	for i in 6:
		var at := gate_at + 4.0 + i * 5.0
		for z_side: float in [-1.0, 1.0]:
			var x := road_x + z_side * 5.5 + side * (2.0 if i > 2 else 0.0)
			if absf(x) < lane_width * 2.5:
				continue # never on the main road
			var height := 3.0 + fmod(at * 1.7 + z_side, 2.5)
			var frame := local_frame(at)
			_attach(Shapes.sized_box(Vector3(4.0, height, 4.0), Shapes.HOUSE,
					frame.translated_local(Vector3(x, height * 0.5, 0.0))))
			_attach(Shapes.sized_box(Vector3(4.6, 0.5, 4.6), Shapes.ROOF,
					frame.translated_local(Vector3(x, height + 0.25, 0.0))))
	var sign_x := side * (lane_width * 1.5 + 1.7)
	var sign_frame := local_frame(1.0)
	_attach(Shapes.sized_box(Vector3(0.15, 2.4, 0.15), Shapes.ROOF,
			sign_frame.translated_local(Vector3(sign_x, 1.2, 0.0))))
	_attach(Shapes.sized_box(Vector3(2.6, 0.8, 0.1), Shapes.HOUSE.lightened(0.3),
			sign_frame.translated_local(Vector3(sign_x, 2.5, 0.0))))
	_attach(_label(title + " " + ("←" if side < 0 else "→"),
			sign_frame.translated_local(Vector3(sign_x, 2.5, 0.06))))
	_attach(_label(title, local_frame(gate_at).translated_local(
			Vector3(lane_x_at(side, lane_width, gate_at), 5.2, 0.0))))


func _label(text: String, at: Transform3D) -> Label3D:
	var label := Label3D.new()
	label.text = text
	label.font_size = 64
	label.pixel_size = 0.009
	label.outline_size = 12
	label.transform = at
	return label


func remove_obstacles(matching: Callable) -> void:
	for o in obstacles.filter(matching):
		o.node.queue_free()
		obstacles.erase(o)


func clear_content() -> void:
	gate = {}
	high_lane = 0
	holes = []
	gap_height = 0.0
	obstacles.clear()
	# Coins go back to the pool; everything else is freed.
	var pooled := {}
	for c in coins:
		if c.has("value"):
			continue # a treasure: freed with the rest
		if c.node.get_parent() == _content:
			_content.remove_child(c.node)
		Shapes.return_coin(c.node)
		pooled[c.node] = true
	coins.clear()
	for node in _pending:
		if is_instance_valid(node) and node.get_parent() == null and not pooled.has(node) 				and not node.is_queued_for_deletion():
			node.free()
	_pending.clear()
	chosen = false
	side = -1
	lean = -1.0
	for child in _content.get_children():
		_content.remove_child(child)
		child.queue_free()


## Content nodes are queued and put in the tree a few per tick by
## attach_some(), so building a chunk never lands in one frame.
func _attach(node: Node3D) -> void:
	_pending.append(node)


## Puts up to `budget` queued nodes in the tree; returns what is left of it.
func attach_some(budget: int) -> int:
	while budget > 0 and not _pending.is_empty():
		var node: Variant = _pending.pop_front()
		if is_instance_valid(node) and node.get_parent() == null and not node.is_queued_for_deletion():
			_content.add_child(node)
			node.reset_physics_interpolation()
			budget -= 1
	return budget


## Everything queued goes in now (tests, and a chunk the player is about to reach).
func attach_all() -> void:
	attach_some(1 << 30)


func add_obstacle(obstacle_kind: String, offset: float, lane: int, lane_width: float) -> Dictionary:
	var node := ObstacleTypes.build(obstacle_kind)
	var x := lane_x_at(lane, lane_width, offset)
	var base := floor_height(offset, lane) if lane == gap_side() and lane != 0 else 0.0
	node.transform = local_frame(offset).translated_local(Vector3(x, base, 0.0))
	_attach(node)
	var o := {"base": base, "kind": obstacle_kind, "s": start_s + offset, "lane": lane, "x": x, "hit": false, "branch": side,
		"node": node, "rolling": false, "warned": false, "enter": 0, "target_x": x, "from_x": x}
	obstacles.append(o)
	return o


## Moves an obstacle into a side street on side `from` (-1 left, 1 right).
## slide_in() later brings it out into its lane.
## A cart becomes a wagon that stops sideways in its lane.
func enter_from_side(o: Dictionary, from: int, lane_width: float) -> void:
	var offset: float = o.s - start_s
	o.enter = from
	o.from_x = from * (lane_width * 1.5 + 4.0)
	o.x = o.from_x
	o.node.queue_free()
	if o.kind == "barrel":
		o.node = ObstacleTypes.build("barrel_lying")
	else:
		o.node = ObstacleTypes.build("wagon")
		o.depth = 2.2
	_attach(o.node)
	_place_entering(o)
	_add_street(offset, from, lane_width)


func slide_in(o: Dictionary, distance: float) -> void:
	var before: float = o.x
	o.x = move_toward(o.x, o.target_x, distance)
	if o.kind == "barrel":
		o.node.get_child(0).rotation.z -= (o.x - before) / ObstacleTypes.ROLL_RADIUS
	_place_entering(o)


func _place_entering(o: Dictionary) -> void:
	var node: Node3D = o.node
	node.transform = local_frame(o.s - start_s).translated_local(Vector3(o.x, 0.0, 0.0))


## A short street off the side of the road, with a house on each corner.
func _add_street(offset: float, from: int, lane_width: float) -> void:
	var frame := local_frame(offset)
	var edge := lane_width * 1.5
	var street_width := 4.5
	var street_length := 18.0
	var road := Shapes.box(Vector3(street_length, 0.02, street_width), Shapes.GROUND)
	road.transform = frame.translated_local(Vector3(from * (edge + street_length * 0.5), -0.011, 0.0))
	_attach(road)
	for z: float in [-1.0, 1.0]:
		var height := 4.0 + fmod(absf(offset * 7.3 + z * 3.1), 3.0)
		var at := Vector3(from * (edge + 1.0 + 3.5), height * 0.5, z * (street_width * 0.5 + 2.2))
		var house := Shapes.sized_box(Vector3(7.0, height, 4.0), Shapes.HOUSE, frame.translated_local(at))
		_attach(house)
		var roof := Shapes.box(Vector3(7.4, 0.4, 4.4), Shapes.ROOF)
		roof.transform = frame.translated_local(at + Vector3(0.0, height * 0.5 + 0.2, 0.0))
		_attach(roof)


func add_coin(offset: float, lane: int, lane_width: float, lift := 0.0) -> void:
	var node := Shapes.coin()
	var x := lane_x_at(lane, lane_width, offset)
	var y := floor_height(offset, lane) + lift
	node.transform = local_frame(offset).translated_local(Vector3(x, y + 0.8, 0.0))
	node.rotate_object_local(Vector3.RIGHT, PI / 2.0)
	_attach(node)
	coins.append({"s": start_s + offset, "x": x, "y": y, "node": node, "taken": false, "branch": side})


## A big coin worth `value` coins (not pooled).
func add_treasure(offset: float, lane: int, lane_width: float, value: int) -> void:
	var node := Shapes.cylinder(0.65, 0.16, Shapes.COIN.lightened(0.15))
	var x := lane_x_at(lane, lane_width, offset)
	var y := floor_height(offset, lane)
	node.transform = local_frame(offset).translated_local(Vector3(x, y + 1.0, 0.0))
	node.rotate_object_local(Vector3.RIGHT, PI / 2.0)
	_attach(node)
	coins.append({"s": start_s + offset, "x": x, "y": y, "node": node, "taken": false, "branch": side, "value": value})


func _make_curve() -> Curve3D:
	var curve := Curve3D.new()
	for i in 21:
		curve.add_point(local_frame(length * i / 20).origin)
	return curve


func _width_at(offset: float, lane_width: float) -> float:
	if kind == "bridge":
		return lerpf(lane_width * 3.0, lane_width * 2.0, _bridge_blend(offset))
	if kind == "merge":
		var open := maxf(SINGLE_FROM - offset, offset - SINGLE_TO) / 6.0
		return lerpf(lane_width, lane_width * 3.0, clampf(open, 0.0, 1.0))
	return lane_width * 3.0


func _build_ground(lane_width: float) -> void:
	if gap_side() != 0:
		_build_gap_ground(lane_width)
		return
	var full := func(o: float) -> float: return _width_at(o, lane_width)
	_add_strip(func(_o: float) -> float: return 0.0, full, 0.0, Shapes.GROUND)
	var line := func(_o: float) -> float: return 0.08
	if kind != "merge":
		for side: float in [-1.0, 1.0]:
			# On a bridge the two lane lines run together into one.
			var x := func(o: float) -> float:
				var blend := _bridge_blend(o) if kind == "bridge" else 0.0
				return side * lane_width * 0.5 * (1.0 - blend)
			_add_strip(x, line, 0.01, Shapes.LINE)
	# A cross bar at every chunk start makes speed readable on flat colours.
	var bar := Shapes.box(Vector3(_width_at(0.0, lane_width), 0.02, 0.4), Shapes.LINE)
	bar.position = Vector3(0.0, 0.01, -0.2)
	add_child(bar)


## The two lanes that stay; set_gap() builds the one that splits off.
func _build_gap_ground(lane_width: float) -> void:
	var out := gap_side()
	_add_strip(func(_o: float) -> float: return -out * lane_width * 0.5,
		func(_o: float) -> float: return lane_width * 2.0, 0.0, Shapes.GROUND)
	var line := func(_o: float) -> float: return 0.08
	for x: float in [-0.5, 0.5]:
		_add_strip(func(_o: float) -> float: return x * lane_width, line, 0.01, Shapes.LINE)
	var bar := Shapes.box(Vector3(lane_width * 3.0, 0.02, 0.4), Shapes.LINE)
	bar.position = Vector3(0.0, 0.01, -0.2)
	add_child(bar)


## Draws both branches. set_ramp() adds the road past them.
func _build_fork(lane_width: float) -> void:
	_lane_width = lane_width
	for branch: int in [-1, 1]:
		lean = branch
		_build_ground(lane_width)
	lean = -1.0


## Plain road (ground and lane lines) through the points, without gameplay.
func _make_road(points: Array, lane_width: float) -> Node3D:
	var road := Node3D.new()
	for i in points.size() - 1:
		var a: Vector3 = points[i]
		var b: Vector3 = points[i + 1]
		var basis := Basis.looking_at(b - a)
		for part: Array in [[0.0, lane_width * 3.0, 0.0, Shapes.GROUND],
				[-lane_width * 0.5, 0.08, 0.01, Shapes.LINE], [lane_width * 0.5, 0.08, 0.01, Shapes.LINE]]:
			var offset := Vector3(part[0], part[2] - 0.011, 0.0)
			var strip := Shapes.sized_box(Vector3(part[1], 0.02, a.distance_to(b)), part[3],
					Transform3D(basis, (a + b) * 0.5 + offset))
			road.add_child(strip)
	add_child(road)
	return road


## 0 at the bridge ends (3 lanes wide), 1 on the narrow part.
func _bridge_blend(offset: float) -> float:
	return clampf(minf(offset, length - offset) / TAPER, 0.0, 1.0)


func _add_strip(center_x: Callable, width: Callable, y: float, color: Color,
		from := 0.0, to := -1.0, lift := Callable(), parent: Node = null, step := 1.0) -> void:
	if to < 0.0:
		to = length
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	st.set_normal(Vector3.UP)
	var steps := maxi(1, int((to - from) / step))
	for i in steps:
		var oa := lerpf(from, to, float(i) / steps)
		var ob := lerpf(from, to, float(i + 1) / steps)
		var a := local_frame(oa)
		var b := local_frame(ob)
		var wa: float = width.call(oa)
		var wb: float = width.call(ob)
		var ca: float = center_x.call(oa)
		var cb: float = center_x.call(ob)
		var ya := y + (float(lift.call(oa)) if lift.is_valid() else 0.0)
		var yb := y + (float(lift.call(ob)) if lift.is_valid() else 0.0)
		var al := a * Vector3(ca - wa * 0.5, ya, 0.0)
		var ar := a * Vector3(ca + wa * 0.5, ya, 0.0)
		var bl := b * Vector3(cb - wb * 0.5, yb, 0.0)
		var br := b * Vector3(cb + wb * 0.5, yb, 0.0)
		# Planks: the texture covers 3 m across and 2 m along the road.
		var ua := (ca - wa * 0.5) / 3.0 + 0.5
		var ub := (cb - wb * 0.5) / 3.0 + 0.5
		var uvs := [Vector2(ua, oa * 0.5), Vector2(ub, ob * 0.5), Vector2(ub + wb / 3.0, ob * 0.5),
			Vector2(ua, oa * 0.5), Vector2(ub + wb / 3.0, ob * 0.5), Vector2(ua + wa / 3.0, oa * 0.5)]
		# Clockwise seen from above = front face in Godot.
		var corners: Array[Vector3] = [al, bl, br, al, br, ar]
		for k in 6:
			st.set_uv(uvs[k])
			st.add_vertex(corners[k])
	var node := MeshInstance3D.new()
	node.mesh = st.commit()
	# Raised road is seen from below and the side too.
	node.material_override = Shapes.two_sided(color) if lift.is_valid() else Shapes.material(color)
	if color == Shapes.GROUND:
		node.material_override = Props.road(lift.is_valid())
	if parent == _content:
		_attach(node)
	else:
		(parent if parent != null else self).add_child(node)
