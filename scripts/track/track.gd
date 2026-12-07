class_name Track
extends Node3D
## Endless chain of pooled chunks, filled with obstacle rows from a seeded RNG.

var tuning: GameTuning
var chunks: Array[Chunk] = []
var rng := RandomNumberGenerator.new()
const GROUND := "|ground" ## pool key of a chunk drawn as a path on the land
const SPECIAL := ["bridge", "split", "merge", "fork", "gap_left", "gap_right"]
## Picked with equal chance; "gap" becomes gap_left or gap_right.
const SPECIAL_PICKS := ["bridge", "split", "merge", "fork", "gap"]
## Looks are built and put in the tree a little per tick (Chunk.work), the
## nearest chunk first: for at most this many microseconds a tick while what
## is being built is far off, more as the player gets nearer to it (WORK_AT,
## metres ahead), and all of it at once inside MUST_BE_BUILT.
const WORK_USEC := [3000, 2000, 1200]
const WORK_AT := [60.0, 120.0]
const MUST_BE_BUILT := 30.0
## And the content of chunks left behind is freed for this long a tick.
const TRASH_USEC := 400
## Chunks of each kind built before the run starts (as a deck, where there
## is something to build), so none is built while running: as many as can be
## on the road at once.
const POOLED := {"straight": 5, "left": 3, "right": 3, "ramp_up": 3, "ramp_down": 3}
## The village road: how far out it runs, and where its gate stands.
const DETOUR_DRIFT := 9.0
## The big coin at the end of a side lane counts as this many coins.
const TREASURE_VALUE := 10
## Metres between the runes (coins) of a line, and how many a line has.
const COIN_STEP := 2.3
const COIN_LINE := Vector2i(3, 6)
const DETOUR_GATE := 52.0
const DETOUR_OUT_TO := 34.0 ## a gentle turn off, fully out here
const NARROWING := ["bridge", "merge"]
## Plain road with room beside it for side streets.
const SIDE_STREETS := ["straight", "left", "right", "ramp_up", "ramp_down"]
const PLAN_AHEAD := 3
const LAYOUT_DIR := "res://config/chunk_layouts/"
## Seconds before a bridge or merge at which the player is moved over.
const MOVE_LEAD := 0.4
const LEAD_IN := 40.0 ## m of road built behind the start (one straight)

var forced_obstacle := "" ## debug: only place this obstacle
var forced_kind := "" ## debug: spawn this kind (with straights between)
var forced_env := "" ## debug: draw every chunk in this environment (see Envs)
## Looks only: the stretches of country the run passes through. It has its
## own random numbers, so the track itself is the same whatever is drawn.
var plan: Envs.Plan
var _art_seed := 0
var _spawn_h := 0.0 ## height of the next chunk above the start of the run
var _last_ground := false
var _last_sides: Array = []
var _water_floor := INF ## the level the water is measured from, see water_drop()
var _water_s := 0.0
var side_entry_chance := 0.6 ## barrels and carts that come out of a side street
var director: DifficultyDirector
var layouts := {} ## chunk kind -> Array of ChunkLayout
var run_time := 0.0 ## set by the game every tick, to time layouts and gates
var next_gate_time := 0.0
var gate_s := -INF ## s of the latest gate
var gates_built := 0
var _player_s := 0.0
var _last_row_s := -INF
var _pool := {}
var _plan: Array[String] = []
var _last_kind := "straight"
var _speed := 10.0 ## latest base speed, to time planned chunks
var _detours := {} ## start s (rounded) of planned gap chunks that lead to a gate
var _next_s := 0.0
var _next_transform := Transform3D.IDENTITY
var _next_row_s := 0.0
var _heading := 0.0
var _lane_last := {-1: -INF, 0: -INF, 1: -INF} ## s of the latest obstacle per lane
var _height := 0.0
var _since_fork := 99 ## chunks spawned since the latest fork
var _starting := false ## building the road the run starts on: nothing fades in
## To find hitches (tests, the debug panel): microseconds the latest tick
## spent on making a chunk and its content, and on building looks.
var spawn_usec := 0
var work_usec := 0


## start_envs: the environments the run may start in (a chapter's, see
## Chapters); empty for any.
func setup(game_tuning: GameTuning, seed_value: int, start_envs: Array = []) -> void:
	tuning = game_tuning
	rng.seed = seed_value
	director = DifficultyDirector.new(tuning, seed_value + 1)
	plan = Envs.Plan.new(seed_value)
	plan.first = start_envs
	_art_seed = seed_value
	side_entry_chance = tuning.side_entry_chance
	next_gate_time = tuning.gate_first
	_next_row_s = tuning.safe_start_distance
	for kind: String in Chunk.KINDS:
		_pool[kind] = []
		_pool[kind + GROUND] = []
		layouts[kind] = []
	for layout in load_layouts():
		for kind in layout.chunk_kinds:
			layouts[kind].append(layout)
	_prebuild()
	if layouts.straight.is_empty():
		push_error("No chunk layouts in " + LAYOUT_DIR)
	# A stretch of road behind where the run starts, so the camera behind the
	# player never looks past its end into nothing.
	_next_s = -LEAD_IN
	_next_transform = Transform3D(Basis.IDENTITY, Vector3(0.0, 0.0, LEAD_IN))
	_starting = true
	update(0.0, tuning.start_speed)
	_starting = false
	# The road the run starts on is whole and in place from the first picture.
	for chunk in chunks:
		chunk.attach_all()


## The clock everything fades in and out by (TrackArt: fading) runs on
## whatever the game does: also on the start screen and while paused.
func _physics_process(delta: float) -> void:
	TrackArt.tick_clock(delta)


## Builds one chunk of every kind (and every road a fork can show) before
## the run starts, so none has to be built while running.
func _prebuild() -> void:
	# Everything the environments draw is loaded now, not when the run first
	# reaches a stretch of them.
	GroundArt.material()
	for piece: String in ["trestle", "trestle_far", "trestle_narrow", "trestle_top", "trestle_crane", "pier_bent",
			"pier_narrow", "banner_post", "gallows", "rock", "rock_b", "cairn", "cliff", "pine", "pine_far", "big_pine", "log",
			"stump", "bush", "bush_b", "grass", "house", "frame", "cross_beam", "pine_small", "fern", "stage_arms", "stage_goods",
			"stage_farm", "wheelbarrow", "pots", "brazier"]:
		TrackArt.mesh(piece)
	Fauna.mesh()
	# Runes (coins) enough for the road ahead, so none is made while running.
	var runes: Array[MeshInstance3D] = []
	for i in 220:
		runes.append(Shapes.coin())
	for rune in runes:
		Shapes.return_coin(rune)
	# Both versions of the materials that have two (TrackArt.set_solid).
	GroundArt.material(true)
	TrackArt.material(false, true)
	TrackArt.stone_material(true)
	# Two of each, since two of a kind can be on the road at once (more of
	# plain road: POOLED). And of each as a plank deck and as a path on the
	# land (little is built for those: the ground is made as the chunk is used).
	for copy in 5:
		for kind: String in Chunk.KINDS:
			for on_ground: bool in [false, true]:
				if copy >= (POOLED.get(kind, 2) if not on_ground else 2):
					continue
				var chunk := Chunk.new()
				chunk.setup(kind, tuning.lane_width, on_ground)
				chunk.pool_key = kind + (GROUND if on_ground else "")
				if kind == "fork" and not on_ground:
					chunk.set_ramp(0.0)
				_pool[chunk.pool_key].append(chunk)


## Every layout in config/chunk_layouts.
static func load_layouts() -> Array[ChunkLayout]:
	var result: Array[ChunkLayout] = []
	for file in ResourceLoader.list_directory(LAYOUT_DIR):
		file = file.trim_suffix(".remap")
		if file.ends_with(".tres"):
			result.append(load(LAYOUT_DIR + file))
	return result


## Keeps the configured number of chunks around the player.
func update(player_s: float, speed: float) -> void:
	_player_s = player_s
	_speed = speed
	while chunks.size() > 0 and _index_of(player_s) > tuning.chunks_behind:
		var old: Chunk = chunks.pop_front()
		old.clear_content()
		remove_child(old)
		_pool[old.pool_key].append(old)
	# Nothing can be built past a fork until the player has picked a branch.
	# One chunk per tick at most, so the work never piles up into one frame,
	# unless the road ahead is about to run out.
	var spawned := 0
	var spawn_began := Time.get_ticks_usec()
	while not _fork_pending() and (
			chunks.is_empty() or chunks.size() - 1 - _index_of(player_s) < tuning.chunks_ahead):
		if spawned > 0 and chunks.size() - 1 - _index_of(player_s) >= 1:
			break
		_spawn(speed)
		spawned += 1
	# Looks are built and content goes into the tree a little at a time,
	# nearest chunk first, for a set time per tick (see WORK_USEC); a chunk
	# the player is about to reach gets all of its at once.
	var began := Time.get_ticks_usec()
	spawn_usec = began - spawn_began
	var deadline := -1
	for i in range(_index_of(player_s), chunks.size()):
		var chunk := chunks[i]
		if not chunk.is_built():
			var ahead := chunk.start_s - player_s
			if ahead < MUST_BE_BUILT:
				chunk.attach_all()
			elif deadline < 0 or Time.get_ticks_usec() < deadline:
				if deadline < 0:
					deadline = began + WORK_USEC[0 if ahead < WORK_AT[0] else (1 if ahead < WORK_AT[1] else 2)]
				chunk.work(deadline)
		chunk.look_after(player_s)
	Chunk.empty_trash(Time.get_ticks_usec() + TRASH_USEC)
	work_usec = Time.get_ticks_usec() - began


func frame_at(s: float) -> Transform3D:
	var chunk := chunks[_index_of(s)]
	return chunk.frame_at(clampf(s - chunk.start_s, 0.0, chunk.length))


## While the track dissolves into a 2D section or back out of one (the
## shaders' world_gone, set by the game), all of it is drawn with the
## materials that can fade; afterwards the chunks close by go back to theirs.
func set_dissolving(on: bool) -> void:
	Chunk.all_fading = on
	if on:
		for chunk in chunks:
			chunk.set_near(false)


## Moves the whole world so the player is near the origin again.
func shift(offset: Vector3) -> void:
	for chunk in chunks:
		chunk.position -= offset
	_next_transform.origin -= offset


func nearby_chunks(s: float) -> Array[Chunk]:
	var result: Array[Chunk] = []
	for chunk in chunks:
		if s > chunk.start_s - 5.0 and s < chunk.start_s + chunk.length + 5.0:
			result.append(chunk)
	return result


## Called every tick on a fork. While it is still one road, the lane (or,
## from the middle, the last steering direction) picks the branch: nothing
## has moved apart yet, so the switch cannot be seen. Once the roads part you
## stay on your branch, and only cross_fork() takes you over, one lane at a time.
func steer_fork(s: float, lane: int, last_steer: int) -> void:
	var chunk := chunk_at(s)
	if chunk.kind != "fork" or chunk.chosen:
		return
	if s < chunk.start_s + Chunk.FORK_STEM:
		var way := lane if lane != 0 else last_steer
		if way != 0:
			chunk.side = way
			chunk.lean = way
	elif s >= chunk.start_s + Chunk.FORK_COMMIT:
		chunk.choose()
		_next_transform = chunk.transform * chunk.local_frame(chunk.length)


## Steps from the inner lane of one branch to the next lane of the other,
## while the roads still touch (they do up to FORK_COMMIT: then they are
## 2 * FORK_OFFSET * smoothstep apart, under three lanes). Returns the lane to
## move to, or 2 when there is no crossing here. The track frame jumps to the
## other branch; the caller keeps everything where it was on screen.
func cross_fork(s: float, from_x: float, direction: int) -> int:
	var chunk := chunk_at(s)
	if chunk.kind != "fork" or chunk.chosen or direction != -chunk.side \
			or s < chunk.start_s + Chunk.FORK_STEM:
		return 2
	var before := frame_at(s)
	chunk.side = direction
	chunk.lean = direction
	var x := (frame_at(s).affine_inverse() * (before * Vector3(from_x, 0.0, 0.0))).x
	var order := [-1, 0, 1] if direction > 0 else [1, 0, -1]
	for lane: int in order:
		# The nearest lane at or past where you are; while the roads still
		# overlap, that is the outer lane of the other road, close by.
		if (lane * tuning.lane_width - x) * direction > -0.05:
			return lane
	chunk.side = -direction
	chunk.lean = -direction
	return 2


func _fork_pending() -> bool:
	return not chunks.is_empty() and chunks[-1].kind == "fork" and not chunks[-1].chosen


func chunk_at(s: float) -> Chunk:
	return chunks[_index_of(s)]


func floor_at(s: float, lane: int, with_carts := true) -> float:
	var chunk := chunk_at(s)
	var result := chunk.floor_height(s - chunk.start_s, lane)
	if not with_carts:
		return result
	for near in nearby_chunks(s):
		for o in near.obstacles:
			# Only a cart that stands along the lane can be climbed by its ramp.
			if o.kind == "cart" and o.enter == 0 and absf(o.x - near.lane_x(lane, tuning.lane_width)) < 0.3:
				result = maxf(result, ObstacleTypes.cart_surface(s - o.s))
	return result


## Distance covered after t s: `pace` at first, then slowing evenly to rest
## over the last `brake` metres of `whole`.
static func _braked(t: float, whole: float, brake: float, pace: float) -> float:
	var cruise := (whole - brake) / pace
	if t <= cruise:
		return maxf(t, 0.0) * pace
	var tau := minf(t - cruise, 2.0 * brake / pace)
	var slowing := pace * pace / (2.0 * brake)
	return minf(whole - brake + pace * tau - 0.5 * slowing * tau * tau, whole)


## Starts and moves rolling barrels. Returns true when one should be heard.
func update_moving(player_s: float, speed: float, delta: float) -> bool:
	var warn := false
	var closing := speed + ObstacleTypes.ROLL_SPEED
	for chunk in chunks:
		for o in chunk.obstacles:
			var gap: float = o.s - player_s
			if o.enter != 0 and o.x != o.target_x:
				# Out of the side street, timed to be in the lane ENTER_DONE s early:
				# it rolls out at its own pace and brakes to a stop over the last
				# metres. Its time runs with the player's, so it lands on time.
				var time_left := gap / maxf(speed, 1.0) - ObstacleTypes.ENTER_DONE
				var whole: float = absf(o.from_x - o.target_x)
				var pace: float = ObstacleTypes.ENTER_SPEED[o.kind]
				var brake := minf(ObstacleTypes.ENTER_BRAKE, whole * 0.5)
				var needs := (whole + brake) / pace # s for the whole way, braking included
				if not o.has("enter_t") and needs >= time_left:
					o.enter_t = maxf(time_left, delta)
				if o.has("enter_t"):
					var start: float = o.enter_t
					var t := (start - time_left) * needs / start
					# Never back: if the player slows, it just waits where it is.
					var done := maxf(_braked(t, whole, brake, pace), absf(o.x - o.from_x))
					chunk.slide_to(o, o.from_x + signf(o.target_x - o.from_x) * done)
			if o.kind != "rolling":
				continue
			if not o.rolling and gap > 0.0 and gap / closing <= ObstacleTypes.ROLL_START:
				o.rolling = true
			# Stops once well behind the player, before it reaches older obstacles.
			if o.rolling and gap > -8.0:
				chunk.roll(o, ObstacleTypes.ROLL_SPEED * delta)
			if o.rolling and not o.warned and gap > 0.0 and gap / closing <= ObstacleTypes.ROLL_WARNING:
				o.warned = true
				warn = true
	return warn


## "full" (3 lanes), "narrow" (bridge, 2 lanes) or "single" (merge).
func layout_at(s: float, speed: float) -> String:
	var lead := speed * MOVE_LEAD
	for chunk in nearby_chunks(s + lead):
		var offset := s - chunk.start_s
		# Three lanes again where the road starts to widen at the far end, so
		# steering to the middle there reaches the middle lane.
		if chunk.kind == "bridge" and offset >= -lead and offset < chunk.length - Chunk.TAPER:
			return "narrow"
		if chunk.kind == "merge" and offset >= Chunk.SINGLE_FROM - lead and offset < Chunk.SINGLE_TO:
			return "single"
	return "full"


func _index_of(s: float) -> int:
	for i in chunks.size():
		if s < chunks[i].start_s + chunks[i].length:
			return i
	return chunks.size() - 1


func _spawn(speed: float) -> void:
	while _plan.size() < PLAN_AHEAD:
		_plan.append(_pick_kind())
	var kind: String = _plan.pop_front()
	# The environment this chunk is drawn in: looks only.
	plan.forced = forced_env
	var stretch := plan.at(_next_s)
	var env: String = stretch.env
	var on_ground := Envs.is_ground(env)
	var key := kind + (GROUND if on_ground else "")
	var chunk: Chunk
	if _pool[key].is_empty():
		chunk = Chunk.new()
		chunk.setup(kind, tuning.lane_width, on_ground)
		chunk.pool_key = key
	else:
		chunk = _pool[key].pop_back()
	chunk.start_s = _next_s
	chunk.base_h = _spawn_h
	_spawn_h += Chunk.KINDS[kind].rise
	chunk.set_env(env)
	var sides: Array = []
	if on_ground:
		sides = Envs.DATA[env].sides.duplicate()
		if stretch.water_side > 0:
			sides.reverse()
	# Where its planks meet land (looks only, Chunk._dress_joins): the land's
	# environment, or "" where the chunk before or after is a deck or a plank
	# crossing too.
	var env_after: String = plan.env_at(_next_s + chunk.length)
	var land_before := ""
	if _last_ground and not chunks.is_empty() and chunks[-1].kind != "bridge" and chunks[-1].kind != "fork":
		land_before = chunks[-1].env
	var land_after := ""
	if Envs.is_ground(env_after) and (_plan.is_empty() or _plan[0] != "bridge"):
		land_after = env_after
	chunk.art = {"seed": _art_seed, "sides_to": sides, "sides_from": _last_sides if _last_ground else sides,
		"land_before": land_before, "land_after": land_after,
		# A rock face closes the land where a deck begins, and where the land
		# of a fork (two paths wide) meets the narrower land after it.
		"cap_start": on_ground and not chunks.is_empty() and (not _last_ground or chunks[-1].kind == "fork"),
		"cap_end": on_ground and (kind == "fork" or not Envs.is_ground(plan.env_at(_next_s + chunk.length))),
		# Deep in a foggy stretch nothing shows from further off than the fog reaches.
		"far": Envs.DATA[env].look.fog_end + 45.0 if _next_s - stretch.from > 160.0 and Envs.DATA[env].look.fog_end < 200.0 else 0.0}
	_last_ground = on_ground
	_last_sides = sides
	chunk.transform = _next_transform
	add_child(chunk)
	chunk.reset_physics_interpolation()
	# It fades in (TrackArt: fading); its content does as it is put in.
	chunk.appear(TrackArt.NEVER if _starting else TrackArt.clock)
	chunks.append(chunk)
	_next_s += chunk.length
	_next_transform = chunk.end_transform()
	_fill(chunk, speed)
	# What it looks like beyond its content is built later, a little per tick
	# (Chunk.work): rails, crags, and what the environment adds.
	chunk.later(chunk.add_rails)
	# No crags where the road not taken at a fork sweeps off to the side.
	_since_fork = 0 if kind == "fork" else _since_fork + 1
	if _since_fork > 4:
		chunk.later(chunk.add_scenery.bind(roundi(chunk.start_s)))
	chunk.dress()


## How far under the road at s the water lies, for the scenery. Each
## environment has its own depth (Envs.Plan.drop_at); ramps then lift the
## road above that or bring it back. The level it is measured from follows
## the lowest road built ahead, slowly, so the road never dips under water.
func water_drop(s: float) -> float:
	var here := chunk_at(s)
	var h := here.base_h + here.local_frame(clampf(s - here.start_s, 0.0, here.length)).origin.y
	var low := h
	for i in range(_index_of(s), chunks.size()):
		low = minf(low, chunks[i].base_h + minf(Chunk.KINDS[chunks[i].kind].rise, 0.0))
	if _water_floor == INF:
		_water_floor = low
	else:
		_water_floor = minf(move_toward(_water_floor, low, absf(s - _water_s) * 0.03), h)
	_water_s = s
	return h - _water_floor + plan.drop_at(s)


## The environment at s.
func env_at(s: float) -> String:
	plan.forced = forced_env
	return plan.env_at(s)


## Sky, fog and light where the player is (see Envs.DATA.look).
func look_at_s(s: float) -> Dictionary:
	plan.forced = forced_env
	return plan.look_at(s)


## Plans kinds ahead of spawning so a chunk knows what comes after it.
func _pick_kind() -> String:
	var previous := _last_kind
	var kind := "straight"
	var planned_s := _next_s
	for planned in _plan:
		planned_s += Chunk.KINDS[planned].length
	if planned_s >= tuning.safe_start_distance:
		var roll := rng.randf()
		if forced_kind != "":
			kind = "straight" if previous == forced_kind else forced_kind
		elif roll < 0.4:
			kind = "straight"
		elif roll < 0.6:
			kind = "left" if rng.randf() < 0.5 else "right"
		elif roll < 0.7:
			kind = "ramp_up" if rng.randf() < 0.5 else "ramp_down"
		else:
			kind = SPECIAL_PICKS[rng.randi_range(0, SPECIAL_PICKS.size() - 1)]
			if kind == "gap":
				kind = "gap_left" if rng.randf() < 0.5 else "gap_right"
		if SPECIAL.has(kind) and SPECIAL.has(previous):
			kind = "straight"
		# After a fork a plain straight, which the road drawn past the
		# branches leads into.
		if previous == "fork":
			kind = "straight"
		# When a gate is due, an outer lane turns off as a road of its own to
		# the village gate: taking it is a choice made before the roads part.
		elif not SPECIAL.has(previous) and _time_at(planned_s, _speed) >= next_gate_time:
			kind = "gap_left" if rng.randf() < 0.5 else "gap_right"
			_detours[roundi(planned_s)] = true
			next_gate_time = _time_at(planned_s, _speed) \
					+ rng.randf_range(tuning.gate_interval_min, tuning.gate_interval_max)
	# Never turn more than 90 degrees from the start heading, so no loops.
	var turn: float = Chunk.KINDS[kind].turn
	if absf(_heading + turn) > 90.0:
		kind = "right" if turn > 0.0 else "left"
	# Stay within one ramp of the start height.
	var rise: float = Chunk.KINDS[kind].rise
	if absf(_height + rise) > 4.0:
		kind = "ramp_down" if rise > 0.0 else "ramp_up"
	_heading += Chunk.KINDS[kind].turn
	_height += Chunk.KINDS[kind].rise
	_last_kind = kind
	return kind


func _fill(chunk: Chunk, speed: float) -> void:
	var end_s := chunk.start_s + chunk.length
	var gap := maxf(speed * tuning.row_gap_seconds, tuning.min_row_gap)
	# Keep clear: lanes are about to disappear here.
	var limit := end_s - 1.0
	var ahead := end_s
	for planned in _plan:
		if NARROWING.has(planned):
			limit = minf(limit, ahead - speed * 1.2)
			break
		ahead += Chunk.KINDS[planned].length
	if chunk.kind == "merge":
		_fill_merge(chunk, speed)
		return
	if chunk.kind == "fork":
		_fill_fork(chunk, gap, speed)
		_next_row_s = end_s + gap
		return
	if chunk.kind == "left" or chunk.kind == "right":
		# A moment without obstacles as a curve starts.
		_next_row_s = maxf(_next_row_s, chunk.start_s + speed * tuning.curve_clear)
	elif chunk.kind == "bridge":
		# Nothing where the deck widens at either end: the lanes drawn there
		# are no longer where the two bridge lanes are.
		_next_row_s = maxf(_next_row_s, chunk.start_s + maxf(speed, Chunk.TAPER))
		limit = minf(limit, end_s - Chunk.TAPER)
	elif chunk.kind == "split":
		chunk.set_high_lane(rng.randi_range(-1, 1))
		_add_high_coins(chunk)
	elif chunk.kind.begins_with("gap"):
		if _detours.erase(roundi(chunk.start_s)):
			_shape_detour(chunk)
		else:
			_shape_gap(chunk, speed)
	_next_row_s = maxf(_next_row_s, chunk.start_s + 1.0)
	var layout: ChunkLayout = director.pick(layouts[chunk.kind], _time_at(chunk.start_s, speed))
	# Any order of the lane columns keeps a layout's rules, and varies it.
	var lanes := chunk.layout_lanes()
	_shuffle(lanes)
	var row_index := 0
	var clear := tuning.gate_clear * speed
	while _next_row_s < limit:
		# Empty road where you come back from the village (lane 0 onwards).
		if _next_row_s > gate_s - 2.0 and _next_row_s < gate_s + clear:
			_next_row_s = gate_s + clear + 0.01 # past it, despite rounding
			continue
		var offset := _next_row_s - chunk.start_s
		var spacing := ChunkLayout.DEFAULT_SPACING
		if layout == null:
			# Breather: coins, and every other row one easy jump or slide
			# obstacle in another lane, so it is calmer but never empty.
			var coin_lane: int = lanes[rng.randi_range(0, lanes.size() - 1)]
			_coin_line(chunk, offset, coin_lane, gap * spacing)
			if row_index % 2 == 1 and _time_at(chunk.start_s + offset, speed) > tuning.warmup_time * 0.5:
				var others: Array = lanes.filter(func(l: int) -> bool: return l != coin_lane)
				_place(chunk, ["barrel", "hurdle", "rope"][rng.randi_range(0, 2)], offset,
						others[rng.randi_range(0, others.size() - 1)])
			row_index += 1
		else:
			var row: String = layout.rows[row_index % layout.rows.size()]
			var cells := ChunkLayout.cells_of(row)
			spacing = ChunkLayout.spacing_of(row)
			_add_row(chunk, offset, cells, lanes, gap * spacing)
			row_index += 1
		_next_row_s += gap * spacing
	# Up to a merge only the middle lane goes on: single jump or slide
	# obstacles there keep the run-in busy without trapping anyone.
	if not _plan.is_empty() and _plan[0] == "merge" and ChunkLayout.lane_count(chunk.kind) == 3:
		while _next_row_s < end_s - 2.0:
			if _next_row_s <= gate_s - 2.0 or _next_row_s >= gate_s + clear:
				_place(chunk, ["barrel", "hurdle", "rope"][rng.randi_range(0, 2)], _next_row_s - chunk.start_s, 0)
			_next_row_s += gap


## A merge: jump or slide obstacles in the single lane, and outer-lane rows
## once it opens up again.
func _fill_merge(chunk: Chunk, speed: float) -> void:
	if director.range_at(_time_at(chunk.start_s, speed)).x <= 0:
		return
	_place(chunk, ["barrel", "hurdle", "rope"][rng.randi_range(0, 2)], (Chunk.SINGLE_FROM + Chunk.SINGLE_TO) * 0.5, 0)
	_next_row_s = chunk.start_s + chunk.length + 1.0


## Run time when the player is expected to reach s.
func _time_at(s: float, speed: float) -> float:
	return run_time + maxf(s - _player_s, 0.0) / maxf(speed, 1.0)


## Risk and reward: one branch is harder and has the coins.
func _fill_fork(chunk: Chunk, gap: float, speed: float) -> void:
	chunk.set_ramp(Chunk.KINDS[_plan[0]].rise)
	var rich := -1 if rng.randf() < 0.5 else 1
	var time := _time_at(chunk.start_s, speed)
	# The shared stem: single jump or slide obstacles, so no lane (and no
	# branch) is ever forced. Branch 0 stays whichever branch is taken.
	if director.range_at(time).x > 0:
		chunk.side = 0
		chunk.lean = 0.0
		var stem := 8.0
		while stem < Chunk.FORK_STEM - 2.0:
			var lane := rng.randi_range(-1, 1)
			_place(chunk, ["barrel", "hurdle", "rope"][rng.randi_range(0, 2)], stem, lane)
			stem += maxf(gap, 10.0)
	for branch: int in [-1, 1]:
		chunk.side = branch
		chunk.lean = branch
		var layout: ChunkLayout = director.pick(layouts.fork, time)
		if branch != rich and layout != null:
			# The safe branch is one step easier.
			var easier: Array = layouts.fork.filter(func(l: ChunkLayout) -> bool: return l.difficulty < layout.difficulty)
			layout = easier.pick_random() if not easier.is_empty() else layout
		var offset := Chunk.FORK_COMMIT + 8.0
		var row_index := 0
		var lanes: Array[int] = [-1, 0, 1]
		_shuffle(lanes)
		while offset < chunk.length - 4.0:
			if layout != null:
				var row: String = layout.rows[row_index % layout.rows.size()]
				var cells := ChunkLayout.cells_of(row)
				_add_row(chunk, offset, cells, lanes, gap, branch == rich)
				row_index += 1
			elif branch == rich:
				_coin_line(chunk, offset, rng.randi_range(-1, 1), gap)
			offset += gap * 1.2
	chunk.side = -1
	chunk.lean = -1.0


func _add_high_coins(chunk: Chunk) -> void:
	for i in 10:
		chunk.add_coin(Chunk.HIGH_TOP + 1.0 + i * 2.7, chunk.high_lane, tuning.lane_width)


## The lane that splits off: how far out, how high, how long, its holes
## (2-3, 2-4 m long, shorter when slow), and jump or slide obstacles between
## them, more and closer than on the road. The reward: coins all along it,
## arcs over holes and jumps, and a treasure worth TREASURE_VALUE at the end.
func _shape_gap(chunk: Chunk, speed: float) -> void:
	var drift_amount := rng.randf_range(1.5, 6.0)
	var height := 0.0 if rng.randf() < 0.35 else rng.randf_range(1.0, 3.0)
	var in_from := rng.randf_range(60.0, chunk.length - Chunk.GAP_BLEND - 10.0)
	var first := Chunk.GAP_OUT_TO + 4.0
	var last := in_from - 4.0
	var count := mini(rng.randi_range(2, 3), int((last - first) / 11.0))
	var holes: Array[Vector2] = []
	var part := (last - first) / maxi(count, 1)
	for i in count:
		# Always at least 2.5 m of jump to spare at the current speed.
		var hole_length := rng.randf_range(2.0, minf(4.0, speed * tuning.jump_airtime - 2.5))
		var from := first + part * i + rng.randf_range(3.0, maxf(3.0, part - hole_length - 3.0))
		holes.append(Vector2(from, from + hole_length))
	chunk.set_gap(drift_amount, height, in_from, holes)
	var side := chunk.gap_side()
	# Obstacles 6 m before a hole and a whole jump plus 2 m after it, so there
	# is room to land and act, and 0.8 s apart like everywhere else.
	var landing := speed * tuning.jump_airtime + 2.0
	var placed: Array[Dictionary] = []
	# Only where a raised lane is level, not on its slopes up and down.
	var spot := first if height == 0.0 else Chunk.GAP_OUT_TO + 11.0
	var stop := last if height == 0.0 else in_from - 11.0
	while spot < stop:
		var clear := holes.all(func(h: Vector2) -> bool: return spot < h.x - 6.0 or spot > h.y + landing)
		if clear and rng.randf() < 0.8:
			var kinds := ["barrel", "hurdle", "rope"]
			placed.append(chunk.add_obstacle(kinds[rng.randi_range(0, 2)], spot, side, tuning.lane_width))
			spot += maxf(speed * 0.8, 8.0)
		else:
			spot += 2.0
	# Coins all the way: an arc over each hole and each jump, low under ropes.
	var arcs: Array[float] = []
	for hole in holes:
		arcs.append((hole.x + hole.y) * 0.5)
	for o in placed:
		if o.kind != "rope":
			arcs.append(o.s - chunk.start_s)
	var at := first - 6.0
	while at < last + 2.0:
		var lift := 0.0
		var in_arc := false
		for middle in arcs:
			var d := at - middle
			if absf(d) <= 3.0:
				lift = 1.2 * (1.0 - pow(d / 4.0, 2.0))
				in_arc = true
		if in_arc or not chunk.in_hole(at, side):
			chunk.add_coin(at, side, tuning.lane_width, lift)
		at += COIN_STEP
	chunk.add_treasure(in_from - 1.0, side, tuning.lane_width, TREASURE_VALUE)


## The road to the village: the outer lane turns off for good, coins lead
## along it to the gate, and houses stand beyond. No obstacles on it.
func _shape_detour(chunk: Chunk) -> void:
	chunk.set_gap(DETOUR_DRIFT, 0.0, INF, [], DETOUR_GATE + 12.0, DETOUR_OUT_TO)
	var side := chunk.gap_side()
	for i in 8:
		chunk.add_coin(DETOUR_OUT_TO - 8.0 + i * COIN_STEP, side, tuning.lane_width)
	# Every gate leads to the level you are up to, until it is finished.
	var level := Settings.next_level
	chunk.add_gate(DETOUR_GATE, side, tuning.lane_width, level)
	chunk.later(chunk.add_village.bind(DETOUR_GATE, tuning.lane_width, Levels.at(level).name.to_upper()))
	gates_built += 1
	gate_s = chunk.start_s + DETOUR_GATE


## Shuffles in place with the seeded RNG, so a seed always gives the same track.
func _shuffle(items: Array) -> void:
	for i in range(items.size() - 1, 0, -1):
		var j := rng.randi_range(0, i)
		var kept: Variant = items[i]
		items[i] = items[j]
		items[j] = kept


## One layout row. '$' (or, with coins_everywhere, any open lane) gets coins.
func _add_row(chunk: Chunk, offset: float, cells: String, lanes: Array, room: float,
		coins_everywhere := false) -> void:
	var placed: Array[Dictionary] = []
	var coin_lanes: Array[int] = []
	for i in cells.length():
		var ch := cells[i]
		var lane: int = lanes[i]
		if ch == "$" or (ch == "." and coins_everywhere and coin_lanes.is_empty()):
			coin_lanes.append(lane)
		if ChunkLayout.OPEN.contains(ch):
			continue
		placed.append(_place(chunk, _cell_kind(ch, chunk, offset, lane), offset, lane))
	_last_row_s = maxf(_last_row_s, chunk.start_s + offset)
	var used: Array = placed.map(func(o: Dictionary) -> int: return o.lane)
	for o in placed:
		if _comes_from_side(chunk, o, used):
			continue
		if o.kind == "cart" and rng.randf() < 0.5:
			for d: float in [-1.1, 1.1]:
				chunk.add_coin(offset + d, o.lane, tuning.lane_width, ObstacleTypes.CART_HEIGHT)
	for lane in coin_lanes:
		_coin_line(chunk, offset, lane, room)


## COIN_LINE coins in a lane, COIN_STEP apart, starting a little before
## offset and ending before the next row.
func _coin_line(chunk: Chunk, offset: float, lane: int, room: float) -> void:
	for i in rng.randi_range(COIN_LINE.x, COIN_LINE.y):
		var coin_offset := offset + i * COIN_STEP - 3.0
		if coin_offset > 0.0 and coin_offset < chunk.length and coin_offset < offset + room - 3.0:
			chunk.add_coin(coin_offset, lane, tuning.lane_width)


func _place(chunk: Chunk, kind: String, offset: float, lane: int) -> Dictionary:
	_lane_last[lane] = chunk.start_s + offset
	return chunk.add_obstacle(kind, offset, lane, tuning.lane_width)


## Often lets a barrel or cart come out of a side street instead of standing
## there. Only on plain road, and never through a lane taken in the same row.
func _comes_from_side(chunk: Chunk, o: Dictionary, used: Array) -> bool:
	if not SIDE_STREETS.has(chunk.kind) or not ObstacleTypes.CAN_ENTER.has(o.kind):
		return false
	if rng.randf() > side_entry_chance:
		return false
	var from: int = o.lane
	# Sometimes from the far side, rolling across the other lanes first.
	if from != 0 and not used.has(0) and not used.has(-from) and rng.randf() < 0.4:
		from = -from
		for crossed: int in [0, from]:
			_lane_last[crossed] = maxf(_lane_last[crossed], o.s)
	elif from == 0:
		var free: Array = [-1, 1].filter(func(l: int) -> bool: return not used.has(l))
		if free.is_empty():
			return false
		from = free[rng.randi_range(0, free.size() - 1)]
		# It crosses that lane, so no rolling barrel may come down it here.
		_lane_last[from] = maxf(_lane_last[from], o.s)
	chunk.enter_from_side(o, from, tuning.lane_width)
	return true


## The obstacle for a layout character. Rolling barrels need a chunk that does
## not bend, an empty lane behind them (so they never roll through another
## obstacle) and no gate just behind them.
func _cell_kind(ch: String, chunk: Chunk, offset: float, lane: int) -> String:
	var s := chunk.start_s + offset
	var room: float = s - _lane_last[lane]
	var can_roll := offset > 14.0 and room > 18.0 and not ["left", "right", "fork"].has(chunk.kind) \
			and (s < gate_s or s - gate_s > tuning.gate_clear * 2.0 * tuning.max_speed)
	if forced_obstacle != "" and (forced_obstacle != "rolling" or can_roll):
		return forced_obstacle
	var kinds: Array = ChunkLayout.CELLS[ch].duplicate()
	if not can_roll:
		kinds.erase("rolling")
	# A high route in the middle lane walls the outer lanes off from each
	# other: nothing there may need a lane change, or a lane is a dead end.
	if chunk.kind == "split" and chunk.high_lane == 0 			and offset > Chunk.HIGH_FROM - 4.0 and offset < Chunk.HIGH_TO + 2.0:
		kinds = kinds.filter(func(k: String) -> bool: return not ["crates", "wall_cart"].has(k))
		if kinds.is_empty():
			kinds = ["barrel", "hurdle", "rope", "cart"]
	if kinds.is_empty():
		return "barrel"
	return kinds[rng.randi_range(0, kinds.size() - 1)]


## Debug: the next planned chunk turns off to a gate. It shows up once the
## chunks already built ahead are passed.
func spawn_gate_now(_player_s: float, _speed_now: float) -> bool:
	next_gate_time = run_time
	return true


## Gates stand at the end of their own road and are always shown.
## Returns seconds to the next gate, from a placed gate or the plan.
func update_gates(player_s: float, speed: float) -> float:
	var next := INF
	for chunk in chunks:
		if chunk.gate.is_empty() or chunk.gate.used:
			continue
		var seconds: float = (chunk.gate.s - player_s) / maxf(speed, 1.0)
		chunk.gate.node.visible = true
		next = minf(next, seconds)
	return next if next < INF else next_gate_time - run_time


## Pooled chunks are outside the tree, so they must be freed by hand.
func _notification(what: int) -> void:
	if what == NOTIFICATION_PREDELETE:
		for list: Array in _pool.values():
			for chunk: Chunk in list:
				chunk.free()
		Chunk.empty_trash(-1)
