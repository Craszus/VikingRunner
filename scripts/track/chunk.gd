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
var _streets: Array[Vector2] = [] ## side streets: (offset, side), rails are open there
## Looks only (see Envs): the environment this chunk is drawn in, whether it
## is a path on the land instead of a plank deck, and how high above the
## start of the run it begins. The game logic never reads these.
var env := "trestle"
var ground := false
var base_h := 0.0
var pool_key := ""
var art := {} ## from the track: sides_from, sides_to, seed, cap_start, cap_end
var _supports := {} ## "trestle"/"pier" -> nodes under the deck, shown in that environment
## Looks still to be built, a little per tick (work()): each is called with
## the time to stop at (Time.get_ticks_usec) and returns true once it is done.
var _jobs: Array[Callable] = []
## Looks only: the chunk is close by, so its wood and land are drawn without
## the fading (TrackArt: fading), which they no longer need there.
var near := false
var _solid_own: Array[GeometryInstance3D] = [] ## what set_near() switches: of the deck, kept with the chunk
var _solid: Array[GeometryInstance3D] = [] ## and of the content
var _born := TrackArt.NEVER ## the fade clock when the chunk was put on the road
var _settled_at := 0.0 ## and when the last of it has faded in
var _stubs_gone_at := -1.0 ## fork: when the roads drawn past the branches have dissolved
var _previews: Array[Node] = [] ## fork: what stands along those roads this time (_preview)
## Fully inside this distance a settled chunk counts as close by.
const NEAR_WITHIN := 108.0
## Set while the whole track dissolves into a 2D section or out of one
## (Track.set_dissolving): no chunk is drawn without the fading then.
static var all_fading := false
## Content of chunks that left the road, taken apart a few nodes per tick
## (empty_trash): freeing a chunk's worth at once is a hitch.
static var trash: Array[Node] = []
## Plain road, where side streets can come in.
const STREETS := ["straight", "left", "right", "ramp_up", "ramp_down"]
## Landings beside a deck (models/track/stage_*.glb), and where a raven
## can perch on each.
const STAGES := [["stage_arms", Vector3(1.75, 1.55, -0.1)], ["stage_goods", Vector3(1.72, 1.42, -0.9)],
	["stage_farm", Vector3(2.05, 1.25, 1.45)]]


func setup(chunk_kind: String, lane_width: float, on_ground := false) -> void:
	_lane_width = lane_width
	ground = on_ground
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


## Like local_frame, but tilted with the slope of the road, so things stood
## on a ramp sit flat on the planks instead of floating or sinking at one end.
func deck_frame(offset: float, lane := 0) -> Transform3D:
	var f := local_frame(offset)
	var a := minf(offset + 0.3, length)
	var b := maxf(offset - 0.3, 0.0)
	var tangent := local_frame(a).origin - local_frame(b).origin
	if lane != 0 and lane == gap_side():
		tangent.y += floor_height(a, lane) - floor_height(b, lane)
	if is_zero_approx(tangent.y):
		return f
	var across := f.basis.x
	var back := -(tangent - across * tangent.dot(across)).normalized()
	return Transform3D(Basis(across, back.cross(across), back), f.origin)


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
	var rng := _art_rng(int(drift_amount * 100.0) + holes.size())
	var deck := TrackArt.Batch.new("plank")
	var beams := TrackArt.Batch.new("stringer")
	var edges := TrackArt.Batch.new("cross_beam")
	var trestles := TrackArt.Batch.new("trestle_narrow" if Envs.DATA[env].supports == "trestle" else "pier_narrow")
	var posts := TrackArt.Batch.new("rail_post")
	var ropes := TrackArt.Batch.new("rope")
	var start := 0.0
	var solid: Array[Vector2] = []
	var open: Array = [] # no rail posts here
	for hole in holes:
		solid.append(Vector2(start, hole.x))
		open.append(Vector2(hole.x - 0.2, hole.y + 0.2))
		start = hole.y
	solid.append(Vector2(start, end))
	# What it looks like is built later, a part per job (work()): the planks
	# a stretch at a time, then beams and trestles, the rails, and the nodes.
	for part in solid:
		var pieces := maxi(1, ceili((part.y - part.x) / 25.0))
		for k in pieces:
			var a := lerpf(part.x, part.y, float(k) / pieces)
			var b := lerpf(part.x, part.y, float(k + 1) / pieces)
			later(func() -> void: TrackArt.planks(deck, rng, local_frame, outer, width, lift, a, b, out))
	later(func() -> void:
		for hole in holes:
			# A dark beam on each edge makes the hole easy to read.
			for edge: float in [hole.x + 0.03, hole.y - 0.03]:
				edges.add(TrackArt.surface(local_frame, outer, lift, edge))
		for part in solid:
			for side_x: float in [-0.8, 0.8]:
				TrackArt.stringers(beams, local_frame, func(o: float) -> float: return outer.call(o) + side_x,
						lift, part.x, part.y)
		# Its own trestles all the way, also where it is raised.
		var bent_at := 5.0
		while bent_at < end - 1.0:
			if not open.any(func(h: Vector2) -> bool: return bent_at > h.x - 0.3 and bent_at < h.y + 0.3):
				trestles.add(Transform3D(local_frame(bent_at).basis, TrackArt.point(local_frame, outer, lift, bent_at)))
			bent_at += 12.5)
	later(func() -> void:
		# Rope rails: along the outside, and on the inside where it runs alone.
		TrackArt.rail(posts, ropes, local_frame, func(o: float) -> float: return outer.call(o) + out * _lane_width * 0.5,
				lift, out, 2.0, end - 2.0 if road_end > 0.0 else end - 2.0, open)
		var joined := open.duplicate()
		var from_o := 0.0
		var o := 0.0
		while o <= end:
			var alone := drift(o) > 1.3
			if alone and from_o >= 0.0:
				joined.append(Vector2(from_o - 0.1, o))
				from_o = -1.0
			elif not alone and from_o < 0.0:
				from_o = o
			o += 1.0
		if from_o >= 0.0:
			joined.append(Vector2(from_o - 0.1, end + 1.0))
		TrackArt.rail(posts, ropes, local_frame, func(o2: float) -> float: return outer.call(o2) - out * _lane_width * 0.5,
				lift, -out, 2.0, end - 2.0, joined))
	later(func() -> void:
		for batch: TrackArt.Batch in [deck, beams, edges, trestles, posts, ropes]:
			var node := batch.node()
			if node != null:
				_attach(node))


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
	var x := _const(lane_x(lane, _lane_width))
	var lift := func(o: float) -> float: return floor_height(o, lane)
	var rng := _art_rng(lane + 7)
	var deck := TrackArt.Batch.new("plank")
	var beams := TrackArt.Batch.new("stringer")
	var legs := TrackArt.Batch.new("frame")
	# What it looks like is built later, in two halves and then the rest (work()).
	# A plank walk on legs; it starts just clear of the road it rises from.
	var middle := (HIGH_FROM + HIGH_TO) * 0.5
	later(func() -> void:
		TrackArt.planks(deck, rng, local_frame, x, _const(2.3 + TrackArt.SEAM), lift, HIGH_FROM + 0.3, middle, 2))
	later(func() -> void:
		TrackArt.planks(deck, rng, local_frame, x, _const(2.3 + TrackArt.SEAM), lift, middle, HIGH_TO - 0.3, 2))
	later(func() -> void:
		for side_x: float in [-0.85, 0.85]:
			TrackArt.stringers(beams, local_frame, _const(lane_x(lane, _lane_width) + side_x), lift,
					HIGH_FROM + 0.6, HIGH_TO - 0.6)
		var at := HIGH_FROM + 3.0
		while at < HIGH_TO - 2.0:
			var h := floor_height(at, lane) - 0.4
			if h > 0.3:
				var top := TrackArt.point(local_frame, x, lift, at) - Vector3(0.0, 0.4, 0.0)
				legs.add(Transform3D(local_frame(at).basis * Basis.from_scale(Vector3(1.0, h, 1.0)), top))
			at += 3.5
		for batch: TrackArt.Batch in [deck, beams, legs]:
			_attach(batch.node()))


## Commits a fork to its current side and drops everything on the other one.
func choose() -> void:
	chosen = true
	path.curve = _make_curve()
	# The roads drawn past the branches dissolve while the real track (built
	# from now on) and the road not taken appear in their place, pixel by
	# pixel (TrackArt: fading); look_after() takes them away afterwards.
	var now := TrackArt.clock
	for way: int in [-1, 1]:
		TrackArt.fade_tree(_stubs[way], now, true)
	_stubs_gone_at = now + TrackArt.FADE_TIME
	_others[-side].visible = true
	TrackArt.fade_tree(_others[-side], now)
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
		if ground:
			stub_key = "land %d" % way
			if not _road_cache.has(stub_key):
				# (The land past both branches is made anew each time: _ground_preview.)
				_road_cache[stub_key] = _empty_road()
			if not _road_cache.has(exit_key):
				_road_cache[exit_key] = _ground_exit(way)
		if not _road_cache.has(stub_key):
			lean = way
			_road_cache[stub_key] = _make_road(_slope(local_frame(length).origin, rise), _lane_width)
		if not _road_cache.has(exit_key):
			_road_cache[exit_key] = _make_exit(exit_points(way), _lane_width)
		_stubs[way] = _road_cache[stub_key]
		_others[way] = _road_cache[exit_key]
		_stubs[way].visible = true
		_others[way].visible = false
		# They appear with the chunk (they may have dissolved the last time).
		TrackArt.fade_tree(_stubs[way], _born)
	_stubs_gone_at = -1.0
	lean = -1.0
	# What is seen along them is made for each use (not for a chunk in the pool).
	if is_inside_tree():
		for k in 4:
			if ground:
				_ground_preview(k, rise)
			elif rise == 0.0:
				later(_preview.bind(k))


## Fork on a deck: rails and what stands along the roads drawn past both
## branches, so that little changes when a branch is taken and the real
## track takes their place. It is what plain road there will get (the chunk
## after a fork is always plain road; further on it is a guess): the same
## code places it, so where the guess is right the two are the same, and
## one turns into the other unseen. Freed with the content.
func _preview(k: int) -> void:
	var ghost := Chunk.new()
	ghost.kind = "straight"
	ghost.length = KINDS.straight.length
	ghost._lane_width = _lane_width
	ghost.env = env
	ghost.start_s = start_s + length + ghost.length * k
	ghost.add_rails()
	ghost._dress_deck()
	var at := TrackArt.clock if _born != TrackArt.NEVER else TrackArt.NEVER
	for way: int in [-1, 1]:
		var holder := Node3D.new()
		holder.position = Vector3(way * FORK_OFFSET, 0.0, -length - ghost.length * k)
		for node: GeometryInstance3D in ghost._pending:
			var copy: GeometryInstance3D = node if way > 0 else node.duplicate()
			copy.set_instance_shader_parameter(&"fade_set", node.get_instance_shader_parameter(&"fade_set"))
			TrackArt.set_fade(copy, at)
			holder.add_child(copy)
		_stubs[way].add_child(holder)
		holder.reset_physics_interpolation()
		_previews.append(holder)
	ghost.path.free()
	ghost._content.free()
	ghost.free()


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


func _empty_road() -> Node3D:
	var road := Node3D.new()
	add_child(road)
	return road


## Fork on the land: the path not taken ends in a rockfall among firs.
func _ground_exit(way: int) -> Node3D:
	var road := _empty_road()
	var rng := _art_rng(way + 5)
	var rocks := TrackArt.Batch.new("rock")
	var pines := TrackArt.Batch.new("pine")
	var end := Vector3(way * FORK_OFFSET, 0.0, -length)
	for i in 9:
		var at := end + Vector3(rng.randf_range(-4.2, 4.2), -0.2, rng.randf_range(-5.0, 1.5))
		rocks.add(Transform3D(Basis(Vector3.UP, rng.randf() * TAU) * Basis.from_scale(Vector3.ONE * rng.randf_range(0.9, 1.9)), at))
	for i in 4:
		var at := end + Vector3(rng.randf_range(-4.0, 4.0), -0.3, rng.randf_range(-9.0, -3.0))
		pines.add(Transform3D(Basis(Vector3.UP, rng.randf() * TAU) * Basis.from_scale(Vector3.ONE * rng.randf_range(0.8, 1.3)), at))
	road.add_child(rocks.node())
	road.add_child(pines.node())
	return road


## Fork on the land: the ground past the end of both branches, with the two
## paths running on (and up or down the ramp that follows), until the real
## track is built there: stretch `k` of four, each as long as plain road,
## built a little per tick (work()) and freed with the content.
##
## It is shaped and planted by the same code, from the same numbers, as the
## plain road that will follow the branch taken (the chunk after a fork
## always is; further on it is a guess). So the land and trees on the outer
## side of either path are the very ones the real track gets there, and stay
## as they are when it takes the stub's place; only what lies between the
## two paths changes.
func _ground_preview(k: int, rise: float) -> void:
	var span: float = KINDS.straight.length
	var far := length + span * k
	var spec := _spec()
	spec.from = 0.0
	spec.to = span
	spec.s0 = start_s + far
	spec.cap_start = false
	spec.cap_end = false
	spec.sides_from = spec.sides_to
	spec.frame = func(o: float) -> Transform3D:
		return Transform3D(Basis.IDENTITY,
				Vector3(0.0, rise * smoothstep(0.0, 1.0, (far - length + o) / FORK_SLOPE_LENGTH), -far - o))
	spec.apart = _const(FORK_OFFSET)
	var holder := Node3D.new()
	_stubs[-1].add_child(holder)
	_previews.append(holder)
	var put := func(node: Node3D) -> void:
		TrackArt.fade_tree(node, TrackArt.clock if _born != TrackArt.NEVER else TrackArt.NEVER)
		holder.add_child(node)
		node.reset_physics_interpolation()
	var land := GroundArt.TerrainJob.new(spec)
	var dresser := GroundArt.DressJob.new(spec, func(_o: float, _side: int, _d: float) -> bool: return true)
	_jobs.append(func(deadline: int) -> bool:
		if not land.run(deadline):
			return false
		put.call(land.node)
		return true)
	_jobs.append(func(deadline: int) -> bool:
		var done := dresser.run(deadline)
		for node in dresser.nodes:
			put.call(node)
		dresser.nodes.clear()
		return done)


func _make_exit(points: Array[Vector3], lane_width: float) -> Node3D:
	var total := (points.size() - 1) * 2.0
	# It narrows to nothing over the last third.
	var width := func(o: float) -> float: return lane_width * 3.0 * clampf((total - o) / (total * 0.35), 0.0, 1.0)
	return _far_road(points, width, total)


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
	node.transform = deck_frame(o.s - start_s).translated_local(Vector3(o.x, 0.0, 0.0))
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
	var rng := _art_rng(3)
	var houses := TrackArt.Batch.new("house")
	var pines := TrackArt.Batch.new("pine")
	var rocks := TrackArt.Batch.new("rock")
	# The village stands on a crag of its own beside the road.
	var inner := lane_width * 1.5 + 0.9
	var outer := absf(road_x) + 14.0
	var middle := local_frame(gate_at + 12.0)
	_attach(TrackArt.piece("cliff", middle * Transform3D(Basis.from_scale(Vector3((outer - inner) * 0.5, 1.0, 25.0)),
			Vector3(side * (inner + outer) * 0.5, -TrackArt.DECK - 0.02, 0.0))))
	# What the gate is (a hall, a mound) takes up ground of its own.
	var entrance: String = Levels.at(gate.get("level", 0)).entrance
	var taken := PlatformArt.entrance_reach(entrance)
	for i in 6:
		var at := gate_at + 4.0 + i * 5.0
		for z_side: float in [-1.0, 1.0]:
			var x := road_x + z_side * 5.5 + side * (2.0 if i > 2 else 0.0)
			if absf(x) < lane_width * 2.5:
				continue # never on the main road
			if at - gate_at - 3.1 < taken.y and absf(x - road_x) - 2.6 < taken.x:
				continue # nor in the gate's own building
			var size := 0.7 + fmod(at * 1.7 + z_side, 2.5) * 0.08
			var frame := local_frame(at)
			# The door faces the village road.
			houses.add(frame.translated_local(Vector3(x, -0.1, 0.0))
					* Transform3D(Basis(Vector3.UP, z_side * -PI * 0.5 + rng.randf_range(-0.15, 0.15))
					* Basis.from_scale(Vector3(size * 0.95, size * 1.1, size)), Vector3.ZERO),
					Color.WHITE.darkened(rng.randf() * 0.15))
	for i in 9:
		var at := gate_at - 8.0 + i * 5.0 + rng.randf_range(-1.5, 1.5)
		var x := side * (outer - rng.randf_range(1.5, 3.5))
		var tall := rng.randf_range(0.7, 1.25)
		pines.add(local_frame(at).translated_local(Vector3(x, -0.2, 0.0))
				* Transform3D(Basis(Vector3.UP, rng.randf() * TAU) * Basis.from_scale(Vector3.ONE * tall), Vector3.ZERO))
		if i % 2 == 0:
			rocks.add(local_frame(at + 2.0).translated_local(Vector3(side * (inner + rng.randf_range(0.8, 2.0)), -0.2, 0.0))
					* Transform3D(Basis(Vector3.UP, rng.randf() * TAU) * Basis.from_scale(Vector3.ONE * rng.randf_range(0.5, 1.1)),
					Vector3.ZERO))
	for batch: TrackArt.Batch in [houses, pines, rocks]:
		_attach(batch.node())
	# A signpost where the road turns off, pointing the way, turned a little
	# towards the runner so it reads from afar.
	var sign_x := side * (lane_width * 1.5 + 1.9)
	var post := local_frame(1.0).translated_local(Vector3(sign_x, 0.0, 0.0)) \
			* Transform3D(Basis(Vector3.UP, -side * 0.25), Vector3.ZERO)
	var pole := Shapes.sized_box(Vector3(0.18, 3.0, 0.18), SIGN_POST, post.translated_local(Vector3(0.0, 1.5, 0.0)))
	Shapes.make_fading(pole)
	_attach(pole)
	_add_sign(title, post.translated_local(Vector3(side * 0.35, 2.55, 0.0)), side)
	# The name on a board over the gate's doorway.
	_add_sign(title, local_frame(gate_at).translated_local(
			Vector3(lane_x_at(side, lane_width, gate_at), 0.0, 0.0) + PlatformArt.entrance_sign(entrance)), 0)


const SIGN_BOARD := Color(0.42, 0.27, 0.15)
const SIGN_EDGE := Color(0.24, 0.14, 0.07)
const SIGN_POST := Color(0.3, 0.19, 0.1)
const SIGN_TEXT := Color(1.0, 0.84, 0.42)


## A wooden board sized to its text, the text in gold on its face. `point`
## -1 or 1 gives it an arrow tip on that side (the board then sits off
## the post on that side); 0 a plain board centred on `at`.
func _add_sign(text: String, at: Transform3D, point: int) -> void:
	var label := Label3D.new()
	label.text = text
	label.font_size = 64
	label.pixel_size = 0.008
	label.outline_size = 14
	label.modulate = SIGN_TEXT
	label.outline_modulate = SIGN_EDGE
	label.double_sided = false
	var font: Font = label.font if label.font != null else ThemeDB.fallback_font
	var text_width := font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, label.font_size).x * label.pixel_size
	var height := 0.62
	var width := text_width + 0.5
	# The board, a darker frame behind it, and the tip.
	var centre := at.translated_local(Vector3(point * width * 0.5, 0.0, 0.0))
	var boards: Array[MeshInstance3D] = [
		Shapes.sized_box(Vector3(width + 0.08, height + 0.08, 0.08), SIGN_EDGE, centre.translated_local(Vector3(0.0, 0.0, -0.02))),
		Shapes.sized_box(Vector3(width, height, 0.1), SIGN_BOARD, centre)]
	if point != 0:
		var tip := height / sqrt(2.0)
		boards.append(Shapes.sized_box(Vector3(tip, tip, 0.1), SIGN_BOARD, centre.translated_local(Vector3(point * width * 0.5, 0.0, 0.0))
				* Transform3D(Basis(Vector3.BACK, PI * 0.25), Vector3.ZERO)))
	for board in boards:
		Shapes.make_fading(board) # so they dissolve with the track
		_attach(board)
	label.transform = centre.translated_local(Vector3(0.0, 0.0, 0.065))
	label.add_to_group(&"track_text") # faded by the game as the track dissolves (main.gd)
	_attach(label)


func remove_obstacles(matching: Callable) -> void:
	for o in obstacles.filter(matching):
		o.node.queue_free()
		obstacles.erase(o)


func clear_content() -> void:
	gate = {}
	high_lane = 0
	holes = []
	_streets.clear()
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
	_jobs.clear()
	chosen = false
	side = -1
	lean = -1.0
	_solid.clear()
	for holder in _previews:
		holder.get_parent().remove_child(holder)
		trash.append(holder)
	_previews.clear()
	# The rest is taken apart a few nodes per tick (empty_trash).
	if _content.get_child_count() > 0:
		remove_child(_content)
		trash.append(_content)
		_content = Node3D.new()
		add_child(_content)


## Frees what chunks left behind until the time (Time.get_ticks_usec) is up,
## or all of it with `deadline` under 0.
static func empty_trash(deadline: int) -> void:
	while not trash.is_empty():
		var heap := trash[-1]
		var count := heap.get_child_count()
		if count == 0:
			heap.free()
			trash.pop_back()
		elif deadline < 0:
			heap.free()
			trash.pop_back()
		else:
			for i in mini(count, 4):
				heap.get_child(count - 1 - i).free()
		if deadline >= 0 and Time.get_ticks_usec() >= deadline:
			return


## Put on the road: all of it fades in from `at` on the fade clock
## (TrackArt.NEVER: it is there at once).
func appear(at: float) -> void:
	_born = at
	_settled_at = at + TrackArt.FADE_TIME
	_stubs_gone_at = -1.0
	near = true
	set_near(false)
	for child in get_children():
		if child != _content and child != path:
			TrackArt.fade_tree(child, at)


## Looks only, every tick: the chunk is drawn without the fading once all of
## it is there and close by, and a fork's stub roads go when they have dissolved.
func look_after(player_s: float) -> void:
	if _stubs_gone_at >= 0.0 and TrackArt.clock >= _stubs_gone_at:
		_stubs_gone_at = -1.0
		for way: int in _stubs:
			_stubs[way].visible = false
	if not near and not all_fading and start_s + length - player_s < NEAR_WITHIN 			and TrackArt.clock >= _settled_at and is_built():
		set_near(true)


func set_near(on: bool) -> void:
	if near == on:
		return
	near = on
	for list: Array in [_solid_own, _solid]:
		for node: GeometryInstance3D in list:
			node.material_override = node.get_meta(&"solid")[1 if on else 0]


## Nothing of it is still to be built or put in the tree.
func is_built() -> bool:
	return _jobs.is_empty() and _pending.is_empty()


## Queues looks to be built later (work()).
func later(job: Callable) -> void:
	_jobs.append(func(_deadline: int) -> bool:
		job.call()
		return true)


## Content nodes are queued and put in the tree a little per tick by
## work(), so building a chunk never lands in one frame.
func _attach(node: Node3D) -> void:
	_pending.append(node)


## Builds queued looks and puts queued nodes in the tree until the time
## (Time.get_ticks_usec) is `deadline`. Returns true when nothing is left.
## Each node fades in from the moment it is put in (TrackArt: fading).
func work(deadline: int) -> bool:
	var at := TrackArt.NEVER if _born == TrackArt.NEVER or near else TrackArt.clock
	while true:
		var put := 0
		for node: Variant in _pending:
			put += 1
			if is_instance_valid(node) and node.get_parent() == null and not node.is_queued_for_deletion():
				TrackArt.fade_tree(node, at)
				if node.has_meta(&"solid"):
					_solid.append(node)
					if near and not all_fading:
						node.material_override = node.get_meta(&"solid")[1]
				_content.add_child(node)
				node.reset_physics_interpolation()
				_settled_at = maxf(_settled_at, at + TrackArt.FADE_TIME)
				if put % 6 == 0 and Time.get_ticks_usec() >= deadline:
					break
		if put == _pending.size():
			_pending.clear()
		else:
			_pending = _pending.slice(put)
			return false
		if _jobs.is_empty():
			return true
		if Time.get_ticks_usec() >= deadline:
			return false
		if (_jobs[0] as Callable).call(deadline):
			_jobs.pop_front()
	return true


## Everything queued is built and goes in now (tests, the start, and a
## chunk the player is about to reach).
func attach_all() -> void:
	work(1 << 62)


func add_obstacle(obstacle_kind: String, offset: float, lane: int, lane_width: float) -> Dictionary:
	var node := ObstacleTypes.build(obstacle_kind)
	var x := lane_x_at(lane, lane_width, offset)
	var base := floor_height(offset, lane) if lane == gap_side() and lane != 0 else 0.0
	node.transform = deck_frame(offset, lane).translated_local(Vector3(x, base, 0.0))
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
	slide_to(o, move_toward(o.x, o.target_x, distance))


## Puts an obstacle coming out of a side street at x (snapped onto its lane
## when within a millimetre); a barrel turns as far as it rolled.
func slide_to(o: Dictionary, x: float) -> void:
	var before: float = o.x
	o.x = o.target_x if absf(x - o.target_x) < 0.001 else x
	if o.kind == "barrel":
		o.node.get_child(0).rotation.z -= (o.x - before) / ObstacleTypes.ROLL_RADIUS
	_place_entering(o)


func _place_entering(o: Dictionary) -> void:
	var node: Node3D = o.node
	node.transform = deck_frame(o.s - start_s).translated_local(Vector3(o.x, 0.0, 0.0))


## A short street off the side of the road, with a house on each corner.
func _add_street(offset: float, from: int, lane_width: float) -> void:
	_streets.append(Vector2(offset, from))
	later(_build_street.bind(offset, from, lane_width))


func _build_street(offset: float, from: int, lane_width: float) -> void:
	var frame := local_frame(offset)
	var edge := lane_width * 1.5
	var street_width := 4.5
	var street_length := 18.0
	var rng := _art_rng(int(offset * 10.0) + from)
	if not ground:
		# A crag beside the road carries the street and its houses. (On the
		# land the street is a flat strip of the ground itself: see dress().)
		_attach(TrackArt.piece("cliff", frame * Transform3D(Basis.from_scale(Vector3(10.5, 1.0, 10.5)),
				Vector3(from * (edge + 0.8 + 10.5), -TrackArt.DECK - 0.02, 0.0))))
		var along := frame * Transform3D(Basis(Vector3.UP, -from * PI * 0.5), Vector3(from * edge, 0.0, 0.0))
		var deck := TrackArt.Batch.new("plank")
		TrackArt.planks(deck, rng, func(o: float) -> Transform3D: return along.translated_local(Vector3(0.0, 0.0, -o)),
				_const(0.0), _const(street_width), Callable(), 0.25, street_length, 2)
		_attach(deck.node())
	var houses := TrackArt.Batch.new("house")
	for z: float in [-1.0, 1.0]:
		var size := 1.0 + fmod(absf(offset * 7.3 + z * 3.1), 3.0) * 0.1
		var at := Vector3(from * (edge + 2.6 + 3.2), -0.1, z * (street_width * 0.5 + 2.7))
		# The door faces the street.
		houses.add(frame.translated_local(at) * Transform3D(Basis(Vector3.UP, PI if z > 0.0 else 0.0)
				* Basis.from_scale(Vector3(1.0, size * 0.9, 0.95)), Vector3.ZERO), Color.WHITE.darkened(rng.randf() * 0.15))
	_attach(houses.node())
	var pines := TrackArt.Batch.new("pine")
	for z: float in [-1.0, 1.0]:
		pines.add(frame.translated_local(Vector3(from * (edge + 15.0 + rng.randf() * 3.0), -0.2, z * rng.randf_range(5.0, 8.0)))
				* Transform3D(Basis.from_scale(Vector3.ONE * rng.randf_range(0.8, 1.3)), Vector3.ZERO))
	_attach(pines.node())


func add_coin(offset: float, lane: int, lane_width: float, lift := 0.0) -> void:
	var node := Shapes.coin()
	var x := lane_x_at(lane, lane_width, offset)
	var y := floor_height(offset, lane) + lift
	# A rune on a card that faces the camera by itself: only where it is and
	# how big matter (the pool hands back cards of any size).
	node.transform = Transform3D(Basis.from_scale(node.scale), local_frame(offset) * Vector3(x, y + 0.85, 0.0))
	_attach(node)
	coins.append({"s": start_s + offset, "x": x, "y": y, "node": node, "taken": false, "branch": side})


## A rune stone worth `value` coins (not pooled).
func add_treasure(offset: float, lane: int, lane_width: float, value: int) -> void:
	var node := Shapes.treasure()
	var x := lane_x_at(lane, lane_width, offset)
	var y := floor_height(offset, lane)
	node.transform = Transform3D(Basis.from_scale(node.scale), local_frame(offset) * Vector3(x, y + 1.15, 0.0))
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


func _const(value: float) -> Callable:
	return func(_o: float) -> float: return value


## Random numbers for looks only: never the track's own generator.
func _art_rng(salt := 0) -> RandomNumberGenerator:
	var rng := RandomNumberGenerator.new()
	rng.seed = hash(kind) + salt * 7919
	return rng


## The deck and what carries it: planks across each lane (the seams between
## them are the lane lines), beams under them, trestles down to the fjord and
## rope rails on the open edges. Built once per chunk and kept in the pool.
func _build_ground(lane_width: float) -> void:
	# On the land only a plank crossing is built of timber; the rest is the
	# ground itself, made each time the chunk is used (dress()).
	if ground and kind != "bridge":
		return
	var lw := lane_width
	var rng := _art_rng(roundi(lean))
	var deck := TrackArt.Batch.new("plank")
	var beams := TrackArt.Batch.new("stringer")
	var trestles: Array[Transform3D] = []
	var posts := TrackArt.Batch.new("rail_post")
	var ropes := TrackArt.Batch.new("rope")
	var none := Callable()
	var out := gap_side()
	var full := func(o: float) -> float: return _width_at(o, lw)
	var edge := func(o: float) -> float: return _width_at(o, lw) * 0.5
	var bands: Array = [] # [centre x, width, ragged side, long boards across lanes]
	var lines: Array = [] # x of each beam under the deck
	var centre := 0.0 # of the trestles
	var carried := full # width the trestles carry
	if out != 0:
		# The two lanes that stay; set_gap() builds the one that splits off.
		bands = [[_const(-out * lw * 0.5), _const(lw * 2.0), -out, true]]
		lines = [_const(-out * lw * 0.5), _const(-out * (lw * 1.5 - 0.45)), _const(out * (lw * 0.5 - 0.35))]
		centre = -out * lw * 0.5
		carried = _const(lw * 2.0)
	elif kind == "bridge":
		# The lane lines run together into one: the middle lane closes.
		var seam := func(o: float) -> float:
			var half := lw * 0.5 * (1.0 - _bridge_blend(o))
			return half if half >= 0.35 else 0.0
		bands.append([_const(0.0), func(o: float) -> float: return 2.0 * seam.call(o), 0])
		for way: float in [-1.0, 1.0]:
			bands.append([func(o: float) -> float: return way * (edge.call(o) + seam.call(o)) * 0.5,
				func(o: float) -> float: return edge.call(o) - seam.call(o), int(way)])
			lines.append(func(o: float) -> float: return way * maxf(seam.call(o), 0.2))
			lines.append(func(o: float) -> float: return way * (edge.call(o) - 0.45))
	elif kind == "merge":
		bands.append([_const(0.0), _const(lw), 0])
		for way: float in [-1.0, 1.0]:
			bands.append([func(o: float) -> float: return way * (edge.call(o) + lw * 0.5) * 0.5,
				func(o: float) -> float: return edge.call(o) - lw * 0.5, int(way)])
			lines.append(_const(way * (lw * 0.5 - 0.35)))
			lines.append(func(o: float) -> float: return way * maxf(edge.call(o) - 0.45, lw * 0.5 - 0.1))
	else:
		bands.append([_const(0.0), _const(lw * 3.0), 2, true])
		lines = [_const(-lw * 0.5), _const(lw * 0.5), _const(-lw * 1.5 + 0.45), _const(lw * 1.5 - 0.45)]
	if kind == "fork":
		_fork_bands(bands, lines, lw)
	var far := TrackArt.far_begin()
	for band: Array in bands:
		TrackArt.planks(deck, rng, local_frame, band[0], band[1], none, 0.0, length, band[2], band.size() > 3 and band[3])
		TrackArt.far_strip(far, rng, local_frame, band[0], band[1], none, 0.0, length)
	add_child(TrackArt.far_deck(far))
	deck.range_end = TrackArt.LOD_AT
	beams.range_end = TrackArt.LOD_AT
	posts.range_end = TrackArt.LOD_AT + 30.0
	ropes.range_end = TrackArt.LOD_AT + 30.0
	for line: Callable in lines:
		TrackArt.stringers(beams, local_frame, line, none, 0.0, length)
	if kind != "fork":
		var step := length / roundf(length / 13.0)
		var at := step * 0.5
		while at < length:
			var wide: float = maxf(carried.call(at), 4.0) / TrackArt.TRESTLE_WIDTH
			trestles.append(local_frame(at).translated_local(Vector3(centre, 0.0, 0.0))
					* Transform3D(Basis.from_scale(Vector3(wide, 1.0, 1.0)), Vector3.ZERO))
			at += step
		# Rails that never change. Plain road gets its rails with its content
		# (add_rails), since side streets open them.
		if out != 0:
			TrackArt.rail(posts, ropes, local_frame, _const(-out * lw * 1.5), none, -out, 2.0, length - 2.0)
		elif not STREETS.has(kind):
			for way: float in [-1.0, 1.0]:
				TrackArt.rail(posts, ropes, local_frame, func(o: float) -> float: return way * edge.call(o),
						none, way, 2.0, length - 2.0)
	else:
		_fork_supports(trestles, posts, ropes, lw)
	for batch: TrackArt.Batch in [deck, beams, posts, ropes]:
		var node := batch.node()
		if node != null:
			add_child(node)
			if node.has_meta(&"solid"):
				_solid_own.append(node)
	_add_supports(self, trestles)


## Where the bents stand under plain road: offsets along the chunk.
func _bent_offsets() -> Array[float]:
	var result: Array[float] = []
	var step := length / roundf(length / 13.0)
	var at := step * 0.5
	while at < length:
		result.append(at)
		at += step
	return result


## What carries the deck, at each of `places`: a timber tower for the
## trestle bridge (a plain frame from afar) and piles for the pier. Both are
## built, and set_env() shows the one that fits.
func _add_supports(parent: Node3D, places: Array[Transform3D], far_only := false) -> void:
	var kinds: Array = [["pier", "pier_bent", 0.0, 0.0]]
	if not ground:
		kinds.append(["trestle", "trestle_far", 0.0 if far_only else TrackArt.TRESTLE_LOD, 0.0])
		if not far_only:
			kinds.append(["trestle", "trestle", 0.0, TrackArt.TRESTLE_LOD])
	for entry: Array in kinds:
		var batch := TrackArt.Batch.new(entry[1])
		for place in places:
			batch.add(place)
		var node := batch.node()
		if node == null:
			continue
		if entry[2] > 0.0 or entry[3] > 0.0:
			# The tower turns into the plain frame pixel by pixel (TrackArt: fading).
			TrackArt.set_range(node, entry[2], entry[3], node.multimesh.get_aabb().size.length() * 0.5)
		node.visible = Envs.DATA[env].supports == entry[0]
		parent.add_child(node)
		if not _supports.has(entry[0]):
			_supports[entry[0]] = []
		_supports[entry[0]].append(node)


## Draws the chunk for an environment: what carries the deck changes with it.
func set_env(new_env: String) -> void:
	env = new_env
	for name: String in _supports:
		for node: Node3D in _supports[name]:
			node.visible = Envs.DATA[env].supports == name


## Fork: the second branch only where it is clear of the first, so no plank
## lies in another.
func _fork_bands(bands: Array, lines: Array, lw: float) -> void:
	if lean < 0.0:
		return
	var clip := func(o: float) -> float:
		var t := clampf((o - FORK_STEM) / FORK_BEND, 0.0, 1.0)
		return lw * 1.5 - 2.0 * FORK_OFFSET * smoothstep(0.0, 1.0, t)
	bands.clear()
	var left := func(o: float) -> float: return maxf(-lw * 1.5, clip.call(o))
	bands.append([func(o: float) -> float: return (left.call(o) + lw * 1.5) * 0.5,
		func(o: float) -> float: return lw * 1.5 - left.call(o), 2, true])
	var kept: Array = []
	for line: Callable in lines:
		# Out of sight under the first branch until it is clear of it.
		kept.append(func(o: float) -> float:
			var x: float = line.call(o)
			return x if x > clip.call(o) + 0.2 else clip.call(o) - 2.0)
	lines.assign(kept)


## Fork: one wide trestle while the branches touch, then one each; rails on
## the outside all the way and on the inside once the roads have parted.
func _fork_supports(trestles: Array[Transform3D], posts: TrackArt.Batch, ropes: TrackArt.Batch, lw: float) -> void:
	var way := signf(lean)
	var none := Callable()
	var at := 6.7
	while at < length:
		var t := clampf((at - FORK_STEM) / FORK_BEND, 0.0, 1.0)
		var apart := 2.0 * FORK_OFFSET * smoothstep(0.0, 1.0, t)
		if apart > 9.0:
			trestles.append(local_frame(at))
		elif way < 0.0:
			trestles.append(Transform3D(Basis.from_scale(Vector3((apart + lw * 3.0) / TrackArt.TRESTLE_WIDTH, 1.0, 1.0)),
					Vector3(0.0, 0.0, -at)))
		at += 13.4
	TrackArt.rail(posts, ropes, local_frame, _const(way * lw * 1.5), none, way, 2.0, length - 2.0)
	TrackArt.rail(posts, ropes, local_frame, _const(-way * lw * 1.5), none, -way, 50.0, length - 2.0)


## Draws both branches. set_ramp() adds the road past them.
func _build_fork(lane_width: float) -> void:
	_lane_width = lane_width
	if ground:
		return
	for branch: int in [-1, 1]:
		lean = branch
		_build_ground(lane_width)
	lean = -1.0


## Rope rails on plain road, open where a side street comes in. Called when
## the chunk has its content, each time it is used.
func add_rails() -> void:
	if not STREETS.has(kind) or ground:
		return
	var posts := TrackArt.Batch.new("rail_post")
	var ropes := TrackArt.Batch.new("rope")
	for way: float in [-1.0, 1.0]:
		var open: Array = []
		for street: Vector2 in _streets:
			if street.y == way:
				open.append(Vector2(street.x - 3.6, street.x + 3.6))
		TrackArt.rail(posts, ropes, local_frame, _const(way * _lane_width * 1.5), Callable(), way,
				2.0, length - 2.0, open)
	posts.range_end = TrackArt.LOD_AT + 30.0
	ropes.range_end = TrackArt.LOD_AT + 30.0
	_attach(posts.node())
	_attach(ropes.node())


## Crags off to the sides, with firs and now and then a house: something
## near to run past. Only beside plain road, where nothing else is built.
func add_scenery(salt: int) -> void:
	if (not STREETS.has(kind) and kind != "bridge") or ground:
		return
	var rng := _art_rng(salt)
	var low: bool = Envs.DATA[env].drop < 10.0
	var crags := TrackArt.Batch.new("cliff")
	var pines := TrackArt.Batch.new("pine")
	var houses := TrackArt.Batch.new("house")
	for way: float in [-1.0, 1.0]:
		if rng.randf() < (0.3 if low else 0.08):
			continue
		var at := rng.randf_range(6.0, length - 14.0)
		var half := Vector2(rng.randf_range(7.0, 13.0), rng.randf_range(7.0, 14.0))
		# The walls of the gorge stand nearer than the skerries by a pier.
		var x := way * ((23.0 if low else 17.0) + half.x + rng.randf_range(0.0, 14.0 if low else 9.0))
		var top := rng.randf_range(-12.0, 8.0)
		if low:
			# Skerries and low headlands in the fjord beside a pier.
			top = rng.randf_range(-1.6, 4.0)
		else:
			top = rng.randf_range(-9.0, 13.0)
		var place := local_frame(at).translated_local(Vector3(x, top, 0.0)) \
				* Transform3D(Basis(Vector3.UP, rng.randf_range(-0.4, 0.4)), Vector3.ZERO)
		crags.add(place * Transform3D(Basis.from_scale(Vector3(half.x, 1.0, half.y)), Vector3.ZERO),
				Color.WHITE.darkened(rng.randf() * 0.12))
		var house_at := Vector3.INF
		if rng.randf() < 0.45:
			house_at = Vector3(rng.randf_range(-0.2, 0.2) * half.x, -0.1, rng.randf_range(-0.2, 0.2) * half.y)
			houses.add(place.translated_local(house_at) * Transform3D(Basis(Vector3.UP, rng.randf() * TAU)
					* Basis.from_scale(Vector3.ONE * rng.randf_range(0.9, 1.25)), Vector3.ZERO),
					Color.WHITE.darkened(rng.randf() * 0.15))
		for i in rng.randi_range(2, 5):
			var spot := Vector3(rng.randf_range(-0.75, 0.75) * half.x, -0.3, rng.randf_range(-0.75, 0.75) * half.y)
			if house_at != Vector3.INF and spot.distance_to(house_at) < 5.5:
				continue
			pines.add(place.translated_local(spot) * Transform3D(Basis(Vector3.UP, rng.randf() * TAU)
					* Basis.from_scale(Vector3.ONE * rng.randf_range(0.7, 1.5)), Vector3.ZERO),
					Color.WHITE.darkened(rng.randf() * 0.15))
	for batch: TrackArt.Batch in [crags, pines, houses]:
		_attach(batch.node())


## Plain road (no gameplay) through the points, far ahead.
func _make_road(points: Array, lane_width: float) -> Node3D:
	var total := 0.0
	for i in points.size() - 1:
		total += (points[i] as Vector3).distance_to(points[i + 1])
	return _far_road(points, _const(lane_width * 3.0), total)


## Road seen from afar: one plank across all lanes, and trestles.
func _far_road(points: Array, width: Callable, total: float) -> Node3D:
	var frame := func(o: float) -> Transform3D:
		var left := clampf(o, 0.0, total)
		for i in points.size() - 1:
			var a: Vector3 = points[i]
			var b: Vector3 = points[i + 1]
			var d := a.distance_to(b)
			if left <= d or i == points.size() - 2:
				var flat := Vector3(b.x - a.x, 0.0, b.z - a.z)
				return Transform3D(Basis.looking_at(flat), a.lerp(b, left / d))
			left -= d
		return Transform3D.IDENTITY
	var road := Node3D.new()
	var deck := TrackArt.Batch.new("plank")
	var trestles: Array[Transform3D] = []
	TrackArt.planks(deck, _art_rng(points.size()), frame, _const(0.0), width, Callable(), 0.0, total, 2)
	var at := 5.0
	while at < total:
		var wide: float = width.call(at) / TrackArt.TRESTLE_WIDTH
		if wide > 0.3:
			trestles.append((frame.call(at) as Transform3D) * Transform3D(Basis.from_scale(Vector3(wide, 1.0, 1.0)), Vector3.ZERO))
		at += 20.0
	road.add_child(deck.node())
	_add_supports(road, trestles, true)
	add_child(road)
	return road


## 0 at the bridge ends (3 lanes wide), 1 on the narrow part.
func _bridge_blend(offset: float) -> float:
	return clampf(minf(offset, length - offset) / TAPER, 0.0, 1.0)


## ---- Environments: looks only -------------------------------------------

## What the environment adds each time the chunk is used: on a deck, what
## rises above it (portals and hoists on a trestle bridge, rune banners on a
## pier); on the land, the ground itself and what grows beside the path.
## Called after the chunk has its content, so side streets are known.
func dress() -> void:
	if ground:
		_dress_ground()
	else:
		later(_dress_deck)
	_dress_joins()


## Where planks meet the land (art.land_before, art.land_after: the
## environment of the land this chunk begins and ends on, "" where it meets
## a deck): the end of a deck, a plank crossing, a plank walk in a lane.
func _dress_joins() -> void:
	if kind == "fork":
		return
	var lw := _lane_width
	var before: String = art.get("land_before", "")
	var after: String = art.get("land_after", "")
	var all: Array = [[-lw * 1.5, lw], [-lw * 0.5, lw], [lw * 0.5, lw]]
	if not ground or kind == "bridge":
		if before != "":
			later(_plank_join.bind(0.0, 1, all, before))
		if after != "":
			later(_plank_join.bind(length, -1, all, after))
		return
	var out := gap_side()
	if out != 0:
		var lane: Array = [[out * lw - lw * 0.5, lw]]
		if before != "":
			later(_plank_join.bind(0.0, 1, lane, env))
		if after != "" and gate.is_empty() and gap_in_from < length:
			later(_plank_join.bind(length, -1, lane, env))
	elif kind == "split":
		var walk: Array = [[lane_x(high_lane, lw) - 1.15, 2.3]]
		later(_plank_join.bind(HIGH_FROM + 0.3, 1, walk, env, high_lane))
		later(_plank_join.bind(HIGH_TO - 0.3, -1, walk, env, high_lane))


## One end of a run of planks on the land of environment `land`, at offset
## `at`; the planks lie on from there (`way` 1) or back (-1). `bands`: [left
## edge, width] of each strip of planks. Not a straight cut: a few more
## boards lie beyond the end, a different number in each strip, old, askew
## and sinking into the ground, and the dirt of the path lies over the last
## boards (GroundArt.spill). Looks only: nothing is taken away, and the
## loose boards lie no higher than the path they are on.
func _plank_join(at: float, way: int, bands: Array, land: String, lane := 0) -> void:
	var rng := _art_rng(roundi(start_s + at) * 3 + way)
	var boards := TrackArt.Batch.new("plank")
	boards.range_end = TrackArt.LOD_AT
	var lift := (func(o: float) -> float: return floor_height(o, lane)) if lane != 0 or kind == "split" else Callable()
	var strips: Array = []
	var last := -1
	for band: Array in bands:
		var count := rng.randi_range(0, 3)
		if count == last:
			count = (count + 1 + rng.randi() % 2) % 4
		last = count
		var x: float = band[0] + band[1] * 0.5
		var d := 0.0
		for i in count:
			var pitch := rng.randf_range(0.5, 0.78)
			var open := rng.randf_range(0.02, 0.05) * (i + 1)
			var o := at - way * (d + open + pitch * 0.5)
			d += open + pitch
			var half: float = band[1] * 0.5 - TrackArt.SEAM * 0.5
			# Shorter and more askew the further out; the last one tips into the dirt.
			var left := -half + rng.randf() * 0.22 * (i + 1)
			var right := half - rng.randf() * 0.22 * (i + 1)
			var end := i == count - 1
			TrackArt.loose_plank(boards, rng, TrackArt.surface(local_frame, _const(x), lift, o), left, right,
					pitch / TrackArt.PLANK_WIDTH, rng.randf_range(-0.035, 0.035) * (i + 1),
					way * (rng.randf_range(0.07, 0.12) if end else rng.randf_range(0.0, 0.03)),
					rng.randf_range(0.004, 0.014) + 0.006 * i)
		var k := bands.find(band)
		strips.append([band[0], band[0] + band[1], d,
				2 if bands.size() == 1 else (-1 if k == 0 else (1 if k == bands.size() - 1 else 0))])
	_attach(boards.node())
	_attach(GroundArt.spill(local_frame, lift, start_s, Envs.DATA[land], art.get("seed", 0), at, way, strips,
			rng.randf_range(3.6, 6.0)))


func _dress_deck() -> void:
	if kind == "fork":
		return
	var supports: String = Envs.DATA[env].supports
	var rng := _art_rng(roundi(start_s) + 11)
	var out := gap_side()
	var batches := {}
	var add := func(name: String, at: Transform3D, colour := Color.WHITE) -> void:
		if not batches.has(name):
			batches[name] = TrackArt.Batch.new(name)
			batches[name].range_end = TrackArt.LOD_AT + 40.0
		batches[name].add(at, colour)
	var street_near := func(o: float, side: int, room: float) -> bool:
		return _streets.any(func(st: Vector2) -> bool: return absf(st.x - o) < room and (side == 0 or int(st.y) == side))
	var offsets := _bent_offsets()
	# Small landings outside the rail with what people left there: weapon
	# racks, a fire basket, rope, crates, barrels, shields, hay, a
	# wheelbarrow (runner_fjord_pier.jpg), and now and then a raven
	# perched on them. Never in a lane: beyond the edge of the deck.
	var ravens := Fauna.Herd.new()
	var stage := func(o: float, side: int) -> void:
		var at := deck_frame(o).translated_local(Vector3(side * _lane_width * 1.5, 0.0, 0.0))
		if side < 0:
			at = at * Transform3D(Basis(Vector3.UP, PI), Vector3.ZERO)
		var pick := rng.randi() % STAGES.size()
		add.call(STAGES[pick][0], at, Color.WHITE.darkened(rng.randf() * 0.1))
		if rng.randf() < 0.45:
			ravens.rest(Fauna.RAVEN_PERCH, at * (STAGES[pick][1] as Vector3), rng.randf_range(0.85, 1.1), rng.randf())
	if supports == "trestle":
		# Only over plain road at its full width: nothing else stands there.
		if not STREETS.has(kind) and kind != "bridge":
			return
		for i in offsets.size():
			var o := offsets[i]
			var wide := maxf(_width_at(o, _lane_width), 4.0) / TrackArt.TRESTLE_WIDTH
			var place := local_frame(o) * Transform3D(Basis.from_scale(Vector3(wide, 1.0, 1.0)), Vector3.ZERO)
			if (i + roundi(start_s / 10.0)) % 2 == 0:
				if not street_near.call(o, 0, 6.0):
					add.call("trestle_top", place)
			else:
				var side := -1 if rng.randf() < 0.5 else 1
				if street_near.call(o, side, 6.0):
					side = -side
				if not street_near.call(o, side, 6.0):
					add.call("trestle_crane", place if side > 0 else place * Transform3D(Basis(Vector3.UP, PI), Vector3.ZERO))
				# A landing across the road from the hoist.
				if STREETS.has(kind) and rng.randf() < 0.8 and not street_near.call(o, -side, 7.5):
					stage.call(o, -side)
	else:
		# Landings at the piles (their heads stand up through the planks).
		if STREETS.has(kind) or out != 0:
			for i in offsets.size():
				var side := -out if out != 0 else (1 if (i + roundi(start_s / 10.0)) % 2 == 0 else -1)
				if rng.randf() < 0.8 and not street_near.call(offsets[i], side, 7.5) and offsets[i] < length - 3.0:
					stage.call(offsets[i], side)
		# Tall posts with rune banners, and now and then a gallows with ropes,
		# between the piles on alternate sides.
		var step := length / maxf(offsets.size(), 1.0)
		for i in offsets.size() * 2:
			var o := offsets[i / 2] + step * 0.5 + rng.randf_range(-1.5, 1.5)
			if o > length - 2.0:
				continue
			var side := -1 if i % 2 == 0 else 1
			if out != 0:
				side = -out
				if i % 2 == 1:
					continue
			if street_near.call(o, side, 5.0) or rng.randf() < 0.15:
				continue
			var edge := _lane_width * 1.5 if out != 0 else _width_at(o, _lane_width) * 0.5
			var at := local_frame(o).translated_local(Vector3(side * (edge + 0.95), 0.0, 0.0))
			if side < 0:
				at = at * Transform3D(Basis(Vector3.UP, PI), Vector3.ZERO)
			at = at * Transform3D(Basis(Vector3.UP, rng.randf_range(-0.12, 0.12)), Vector3.ZERO)
			if rng.randf() < 0.28:
				add.call("gallows", at)
				if rng.randf() < 0.3:
					ravens.rest(Fauna.RAVEN_PERCH, at * Vector3(-1.2, 5.6, 0.0), rng.randf_range(0.85, 1.1), rng.randf())
			else:
				add.call("banner_post", at, [Color.WHITE, Color(1.0, 0.9, 0.85), Color(0.9, 0.9, 0.95)][rng.randi() % 3])
				if rng.randf() < 0.22:
					ravens.rest(Fauna.RAVEN_PERCH, at * Vector3(0.06, 5.3, 0.0), rng.randf_range(0.85, 1.1), rng.randf())
	for batch: TrackArt.Batch in batches.values():
		_attach(batch.node())
	var perched := ravens.node(TrackArt.LOD_AT)
	if perched != null:
		_attach(perched)


## How the land of this chunk is shaped (see GroundArt.Spec).
func _spec() -> GroundArt.Spec:
	var spec := GroundArt.Spec.new()
	var lw := _lane_width
	spec.frame = local_frame
	spec.to = length
	spec.s0 = start_s
	spec.data = Envs.DATA[env]
	spec.sides_to = art.get("sides_to", spec.data.sides)
	spec.sides_from = art.get("sides_from", spec.sides_to)
	spec.seed = art.get("seed", 0)
	spec.cap_start = art.get("cap_start", false)
	spec.cap_end = art.get("cap_end", false)
	spec.far = art.get("far", 0.0)
	spec.streets = _streets.duplicate()
	var out := gap_side()
	if kind == "bridge":
		# A plank crossing over a stream bed (an inlet of the fjord by the shore).
		spec.half = func(o: float, _side: int) -> float: return _width_at(o, lw) * 0.5
		spec.dip = func(o: float) -> float:
			return smoothstep(TAPER - 6.0, TAPER + 1.0, o) * smoothstep(TAPER - 6.0, TAPER + 1.0, length - o)
	elif kind == "merge":
		spec.half = func(o: float, _side: int) -> float: return _width_at(o, lw) * 0.5
	elif out != 0:
		# The lane that splits off is a plank walk over a gully beside the path.
		var blend := func(o: float) -> float: return smoothstep(0.0, 6.0, o) * smoothstep(0.0, 6.0, length - o)
		spec.half = func(o: float, side: int) -> float: return lerpf(lw * 1.5, lw * 0.5, blend.call(o)) if side == out else lw * 1.5
		spec.gully = func(o: float, side: int) -> float: return blend.call(o) if side == out else 0.0
	elif kind == "fork":
		spec.frame = func(o: float) -> Transform3D: return Transform3D(Basis.IDENTITY, Vector3(0.0, 0.0, -o))
		spec.apart = func(o: float) -> float:
			return FORK_OFFSET * smoothstep(0.0, 1.0, clampf((o - FORK_STEM) / FORK_BEND, 0.0, 1.0))
	return spec


func _dress_ground() -> void:
	var spec := _spec()
	# The land first, before what the content queued (a side lane's planks,
	# houses); a few rows at a time.
	var land := GroundArt.TerrainJob.new(spec)
	_jobs.push_front(func(deadline: int) -> bool:
		if not land.run(deadline):
			return false
		_attach(land.node)
		return true)
	var out := gap_side()
	var village := not gate.is_empty()
	var clear := func(o: float, side: int, d: float) -> bool:
		for street: Vector2 in _streets:
			if int(street.y) == side and absf(street.x - o) < 9.0 and d < 19.0:
				return false
		if side == out and out != 0 and d < (40.0 if village else 24.0):
			return false
		if spec.dip.is_valid() and spec.dip.call(o) > 0.03:
			return false
		# Nothing grows through the boards of a plank crossing.
		if kind == "bridge" and d < 0.5:
			return false
		# Nor through a plank walk that rises from an outer lane.
		if kind == "split" and high_lane == side and d < 0.4:
			return false
		return true
	var dresser := GroundArt.DressJob.new(spec, clear)
	_jobs.append(func(deadline: int) -> bool:
		var done := dresser.run(deadline)
		for node in dresser.nodes:
			_attach(node)
		dresser.nodes.clear()
		return done)
	later(func() -> void:
		var animals := GroundArt.fauna(spec, clear)
		if animals != null:
			_attach(animals)
		if spec.sides_to.has("forest"):
			_attach(GroundArt.shafts(spec, Color(0.30, 0.30, 0.20))))
	if kind == "merge":
		later(_merge_rocks)


## Boulders pinch the path down to one lane (a merge on the land).
func _merge_rocks() -> void:
	var rocks := TrackArt.Batch.new("rock")
	var rng := _art_rng(roundi(start_s))
	var o := 5.0
	while o < length - 4.0:
		for side: float in [-1.0, 1.0]:
			var x := side * (_width_at(o, _lane_width) * 0.5 + rng.randf_range(0.9, 1.5))
			if absf(x) < _lane_width * 1.5 + 1.0:
				rocks.add(local_frame(o).translated_local(Vector3(x, -0.15, 0.0)) * Transform3D(
						Basis(Vector3.UP, rng.randf() * TAU) * Basis.from_scale(Vector3.ONE * rng.randf_range(0.7, 1.2)), Vector3.ZERO))
		o += rng.randf_range(2.2, 3.4)
	_attach(rocks.node())
