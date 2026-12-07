extends SceneTree
## godot --headless --path . -s res://tests/smoke_test.gd

const DT := 1.0 / 60.0
var _failed := 0


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	# Nothing here reads or writes the player's saved settings.
	Settings.persist = false
	var game: Node = _new_game()
	game.run.invincible = true
	var worst_pos := 0.0
	var seen := {}
	for i in 60 * 60 * 10:
		game.step(DT)
		# 2D sections: a look round, then straight to the way out.
		if game._room != null and game._room_phase == "play" and game._room_t > 2.0:
			game._room.pos = Vector2(game._room.exit_cell.x + 0.5, game._room.exit_cell.y)
		worst_pos = maxf(worst_pos, game.player.position.length())
		for chunk: Chunk in game.track.chunks:
			seen["gap" if chunk.kind.begins_with("gap") else chunk.kind] = true
		if i % 600 == 0:
			_check_track(game)
			await process_frame
	_check(game.run.distance > 6000.0, "10 min run, %d m" % game.run.distance)
	_check(seen.size() == Chunk.KINDS.size() - 1, "all %d track types appear" % seen.size())
	_check(worst_pos < 540.0, "floating origin, max %.0f m from origin" % worst_pos)
	_check(game.track.chunks.size() <= 9, "chunk count stays bounded")
	var times: Array[float] = game.gate_times
	_check(times.size() >= 4 and times[0] > 50.0 and times[0] < 80.0, "first gate at about 1 min (%s)" % [times])
	for i in range(1, times.size()):
		var between := times[i] - times[i - 1]
		_check(between > 80.0 and between < 170.0, "gates 1.5-2.5 min apart (%.0f s)" % between)
	game.free()

	game = _new_game()
	var p: Player = game.player
	p.try_action("jump")
	var apex := 0.0
	for i in 40:
		p.step(DT)
		apex = maxf(apex, p.height)
	_check(absf(apex - 1.6) < 0.05 and p.height == 0.0, "jump apex %.2f and lands" % apex)
	p.try_action("slide")
	_check(p.body_height() < 1.1, "slide fits under the rope")
	var run: RunState = game.run
	run.hit(false)
	_check(not run.over and run.troll_left > 0.0, "first hit brings the troll")
	run.hit(false)
	_check(not run.over, "no double hit from one stumble")
	for i in 40:
		run.step(DT)
	run.hit(false)
	_check(run.over, "second hit within 8 s ends the run")
	game.free()

	game = _new_game()
	for i in 30:
		game.step(DT)
	game.pause()
	var paused_at: float = game.run.distance
	for i in 60:
		game.step(DT)
	_check(game.state == "paused" and game.run.distance == paused_at and game.menus.screen == "pause",
		"pause stops the run and shows the pause menu")
	var pause_buttons: Array = game.menus._list.find_children("*", "Button", true, false).map(
		func(b: Button) -> String: return b.text)
	_check(pause_buttons == ["FORTSETT", "KONTROLLER", "INNSTILLINGER", "TIL HOVEDMENY"],
		"the pause menu has its four buttons (%s)" % [pause_buttons])
	game.menus.show_controls(game.menus.show_pause)
	_check(game.menus.screen == "controls", "the controls screen opens from pause")
	game.menus.go_back()
	_check(game.menus.screen == "pause", "and goes back to it")
	game.resume()
	game.step(DT)
	_check(game.state == "countdown" and game.run.distance == paused_at, "resume counts down 3-2-1 first")
	for i in int(60 * (game.tuning.continue_countdown + 0.5)):
		game.step(DT)
	_check(game.state == "running" and game.run.distance > paused_at and game.menus.screen == "",
		"then the run carries on")
	game.free()

	# Caught, then paying to run on.
	Settings.persist = false
	game = _new_game()
	for i in 30:
		game.step(DT)
	game.run.hit(true)
	game.step(DT)
	_check(game.state == "over" and game.menus.screen == "over", "caught shows the game-over screen")
	Settings.total_coins = 150
	var price: int = game.run.continue_price()
	game._continue()
	_check(game.state == "countdown" and Settings.total_coins == 150 - price and not game.run.over,
		"continue costs %d coins and starts the countdown" % price)
	var at: float = game.run.distance
	for i in int(game.tuning.continue_countdown * 60.0) - 2:
		game.step(DT)
	var waited: bool = game.state == "countdown" and game.run.distance == at
	for i in 4:
		game.step(DT)
	_check(waited and game.state == "running", "the run waits through 3-2-1, then goes on")
	game.run.hit(true)
	game.run.fall()
	_check(not game.run.over and game.run.shield_left > 0.0, "the shield after continuing stops hits and falls")
	_check(game.run.continue_price() == price * 2, "the next continue costs twice as much")
	for i in 240:
		game.step(DT)
	game.run.hit(true)
	game.step(DT)
	game._continue()
	_check(game.state == "over" and Settings.total_coins == 150 - price,
		"no continue without enough coins (%d of %d)" % [Settings.total_coins, game.run.continue_price()])
	game.free()

	game = _new_game()
	game.run.hit(true)
	_check(game.run.over and game.run.crashed, "big obstacle head-on is a crash")
	game.free()

	# Once the roads part, a fork is six lanes side by side: each press moves
	# one lane, and the inner lane steps over to the other branch.
	game = _run_to("fork", Chunk.FORK_STEM + 1.0, -1)
	var late: Chunk = game.track.chunk_at(game.run.distance)
	_check(not late.chosen and late.side == -1, "fork still open where the roads part")
	var biggest := 0.0
	var steps: Array[float] = []
	var camera_jump := 0.0
	for press in 3:
		var start: Vector3 = game.player.global_transform * Vector3(game.player.lateral, 0, 0)
		game.player.try_action("right")
		for i in 15:
			var before: Vector3 = game.player.global_transform * Vector3(game.player.lateral, 0, 0)
			var camera_before: Vector3 = game.camera.global_position
			game.step(DT)
			var after: Vector3 = game.player.global_transform * Vector3(game.player.lateral, 0, 0)
			biggest = maxf(biggest, before.distance_to(after))
			camera_jump = maxf(camera_jump, camera_before.distance_to(game.camera.global_position))
		var end: Vector3 = game.player.global_transform * Vector3(game.player.lateral, 0, 0)
		# Sideways only: the stem runs straight down -z.
		var across: Vector3 = late.global_transform.basis.x
		steps.append(snappedf((end - start).dot(across), 0.1))
	_check(late.side == 1 and not late.chosen,
		"third press steps over to the other branch (side %d, lane %d)" % [late.side, game.player.lane])
	_check(steps[0] > 2.0 and steps[1] > 2.0 and steps.all(func(d: float) -> bool: return d > 0.0 and d < 3.2),
		"each press moves one lane, also across (%s m)" % [steps])
	var presses := 0
	while late.side == 1 and presses < 4:
		game.player.try_action("left")
		presses += 1
		for i in 12:
			game.step(DT)
	_check(late.side == -1 and presses >= 2,
		"and back again, lane by lane (%d presses, side %d, lane %d, at %.0f m)" % [presses, late.side, game.player.lane, game.run.distance - late.start_s])
	_check(biggest < 0.8 and camera_jump < 0.8,
		"no jump when crossing (player %.2f, camera %.2f m per tick)" % [biggest, camera_jump])
	while game.run.distance < late.start_s + 80.0:
		game.step(DT)
	var next: Chunk = game.track.chunks[game.track.chunks.find(late) + 1]
	_check(next.position.distance_to(late.end_transform().origin) < 0.01, "track continues after a swap")
	game.free()

	var after := {}
	for i in 6:
		game = _run_to("fork", 1.0)
		var fork: Chunk = game.track.chunk_at(game.run.distance)
		after[game.track.chunks[game.track.chunks.find(fork) + 1].kind if fork.chosen else str(fork.rise_after)] = true
		game.free()
	_check(after.keys().all(func(k: String) -> bool: return k == "straight" or k == "0.0"),
		"a fork is followed by a plain straight, no road crossing over (%s)" % [after.keys()])

	_test_track_types()
	_test_cart()
	_test_wall_cart()
	_test_side_cart()
	_test_rolling(false)
	_test_rolling(true)
	_test_layouts()
	_test_director()
	_test_gate(true)
	_test_gate(false)
	_test_middle_high_route()
	_test_side_entry("cart")
	_test_side_entry("barrel")
	_test_chapters()
	_test_graphics()
	_test_menus()
	_test_troll_gags()
	print("FAILED: %d" % _failed if _failed else "ALL PASSED")
	quit(1 if _failed else 0)


## Starts a game on a forced track type and runs until `offset` metres into it.
func _run_to(kind: String, offset: float, lane := 0) -> Node:
	# Low hurdles only, so nothing changes the floor height under the player.
	var game: Node = _new_game(kind, "hurdle")
	game.run.invincible = true
	var target: Chunk = null
	while target == null:
		game.step(DT)
		var here: Chunk = game.track.chunk_at(game.run.distance)
		if here.kind == kind:
			target = here
		elif game.player.lane != lane and game.player.layout == "full":
			game.player.try_action("left" if lane < game.player.lane else "right")
	while game.run.distance < target.start_s + offset:
		game.step(DT)
	return game


## The outer lane splits off with holes: jump them, or be caught.
## Each use varies how far out and how high it goes, its length and holes.
func _test_gap() -> void:
	var drifts := {}
	var heights := {}
	var counts := {}
	for attempt in 8:
		var jump := attempt > 0
		var game: Node = _run_to("gap_left", 1.0, -1)
		var chunk: Chunk = game.track.chunk_at(game.run.distance)
		drifts[snappedf(chunk.gap_drift, 1.0)] = true
		heights[chunk.gap_height > 0.0] = true
		counts[chunk.holes.size()] = true
		var side_obstacles := chunk.obstacles.filter(func(o: Dictionary) -> bool: return o.lane == -1)
		var side_coins := chunk.coins.filter(func(c: Dictionary) -> bool: return c.x < -2.5 - 1.2)
		var treasure := chunk.coins.filter(func(c: Dictionary) -> bool: return c.get("value", 1) > 1)
		_check(chunk.holes.size() >= 2 and side_coins.size() >= 10 and treasure.size() == 1,
			"side lane: harder (%d holes, %d obstacles) and richer (%d coins, treasure %d)" % [
			chunk.holes.size(), side_obstacles.size(), side_coins.size(), treasure.size()])
		var coins_before: int = game.run.coins
		while game.run.distance < chunk.start_s + Chunk.GAP_OUT_TO:
			game.step(DT)
		var x: float = game.player.lateral
		_check(x < -2.5 - 1.2 and game.player.height < 0.05,
			"the outer lane has split off, still level (x %.2f, height %.2f)" % [x, game.player.height])
		game.run.invincible = false
		var end: float = chunk.start_s + chunk.gap_in_from
		while game.run.distance < end and not game.run.over:
			var p: Player = game.player
			var ahead: float = game.run.distance - chunk.start_s
			var reach: float = game.run.speed() * 0.3
			if jump and p.jump_time < 0.0 and p.height <= p.floor_y + 0.01:
				for hole: Vector2 in chunk.holes:
					if ahead < hole.x and ahead > hole.x - 1.0:
						p.try_action("jump")
				for o in side_obstacles:
					var to_go: float = o.s - game.run.distance
					if to_go > 0.0 and to_go < reach:
						p.try_action("slide" if o.kind == "rope" else "jump")
			game.step(DT)
		if jump and not game.run.over:
			_check(game.run.coins - coins_before >= 10 + 10, "side lane pays: %d coins with the treasure" % (game.run.coins - coins_before))
		if jump:
			_check(not game.run.over, "jumping %d holes past %d obstacles (at %.1f, crashed %s, troll %.1f, h %.2f floor %.2f, holes %s, obstacles %s)" % [
				chunk.holes.size(), side_obstacles.size(), game.run.distance - chunk.start_s, game.run.crashed,
				game.run.troll_left, game.player.height, game.player.floor_y, chunk.holes,
				side_obstacles.map(func(o: Dictionary) -> String: return "%s@%.1f" % [o.kind, o.s - chunk.start_s])])
		else:
			_check(game.run.over, "running into a hole is a catch")
		game.free()
	_check(drifts.size() > 2 and heights.size() == 2 and counts.size() > 1,
		"side lanes vary: %d distances, raised and flat, %d hole counts" % [drifts.size(), counts.size()])
	var game: Node = _run_to("gap_left", Chunk.GAP_OUT_TO + 2.0, -1)
	game.run.invincible = false
	game.player.try_action("right")
	for i in 20:
		game.step(DT)
	_check(not game.run.over and game.player.lane == -1, "no steering across the open air, and no fall")
	game.free()
	# Stepping into the lane before it splits off, and out again where it is back.
	game = _run_to("gap_left", 2.0, 0)
	game.run.invincible = false
	game.player.try_action("left")
	for i in 20:
		game.step(DT)
	var split_chunk: Chunk = game.track.chunk_at(game.run.distance)
	_check(game.player.lane == -1 and game.run.troll_left == 0.0, "steps into the side lane at its start")
	game.run.invincible = true # holes and obstacles are tested above
	while game.run.distance < split_chunk.start_s + split_chunk.gap_in_from + Chunk.GAP_BLEND + 1.0:
		if split_chunk.in_hole(game.run.distance - split_chunk.start_s + 2.0, -1):
			game.player.try_action("jump")
		game.step(DT)
	# Tries again if an obstacle in the middle lane bounces it back.
	var out := false
	for i in 60:
		if game.player.lane == -1 and not game.player.is_changing_lane():
			game.player.try_action("right")
		game.step(DT)
		out = out or (game.player.lane == 0 and not game.player.is_changing_lane())
	_check(out, "steps out of the side lane once it is back")
	game.free()


func _test_track_types() -> void:
	var game := _run_to("bridge", 12.0)
	var p: Player = game.player
	_check(p.layout == "narrow" and absf(absf(p.lateral) - 1.25) < 0.05, "bridge moves middle player to 1.25 m")
	game.run.invincible = false
	game.run.troll_left = 0.0
	p.try_action("left" if p.lane < 0 else "right")
	game.step(DT)
	_check(game.run.over, "steering off the bridge ends the run")
	game.free()

	# Where the road widens again, steering in reaches the middle lane.
	game = _run_to("bridge", 12.0)
	var bridge: Chunk = game.track.chunk_at(game.run.distance)
	var outer: int = game.player.lane
	while game.run.distance < bridge.start_s + bridge.length - Chunk.TAPER + 0.5:
		game.step(DT)
	game.player.try_action("right" if outer < 0 else "left")
	for i in 20:
		game.step(DT)
	_check(game.player.lane == 0, "steering in at the bridge end reaches the middle (lane %d)" % game.player.lane)
	game.free()

	game = _run_to("merge", 15.0, 1)
	_check(game.player.layout == "single" and absf(game.player.lateral) < 0.05, "merge forces the middle")
	game.player.try_action("left")
	_check(game.player.lane == 0, "no steering in the single lane")
	game.free()

	var high_lanes := {}
	for attempt in 12:
		game = _run_to("split", 1.0)
		var split: Chunk = game.track.chunk_at(game.run.distance)
		var high := split.high_lane
		high_lanes[high] = true
		while game.player.lane != high:
			game.player.try_action("left" if high < game.player.lane else "right")
			for i in 12:
				game.step(DT)
		while game.run.distance < split.start_s + 30.0:
			game.step(DT)
		_check(absf(game.player.height - Chunk.HIGH) < 0.05, "lane %d climbs to %.1f m" % [high, game.player.height])
		var coins: int = game.run.coins
		for i in 60:
			game.step(DT)
		_check(game.run.coins > coins, "coins on the high route")
		var away := "left" if high > -1 else "right"
		game.player.try_action(away)
		for i in 40:
			game.step(DT)
		_check(game.player.height < 0.05 and game.player.lane != high, "drops down from the high route")
		var troll: float = game.run.troll_left
		game.player.try_action("right" if away == "left" else "left")
		game.step(DT)
		_check(game.player.lane != high and game.run.troll_left <= troll,
			"stopped by the side of the high route, without a hit")
		game.free()
		if high_lanes.size() == 3:
			break
	_check(high_lanes.size() == 3, "high route in every lane")

	_test_gap()
	_test_platformer()
	_test_swipes()
	_check(Updater.is_newer("v0.6.10", "0.6.9") and not Updater.is_newer("v0.6.8", "0.6.8")
		and not Updater.is_newer("v0.5.20", "0.6.1") and Updater.is_newer("v1.0", "0.9.9"),
		"update check compares versions as numbers")

	for way: int in [-1, 1]:
		game = _run_to("fork", 80.0, way)
		var fork: Chunk = game.track.chunk_at(game.run.distance)
		var moved: float = (fork.transform.affine_inverse() * game.player.position).x
		_check(fork.chosen and signf(moved) == way, "lane %d takes that branch (%.1f m)" % [way, moved])
		var after: Chunk = game.track.chunks[game.track.chunks.find(fork) + 1]
		_check(after.position.distance_to(fork.end_transform().origin) < 0.01, "track continues from the branch")
		game.free()

	game = _run_to("ramp_up", 29.0)
	var chunk: Chunk = game.track.chunk_at(game.run.distance)
	_check(absf(chunk.end_transform().origin.y - chunk.position.y - 4.0) < 0.01, "ramp rises 4 m")
	game.free()


## Straight track full of one obstacle. Returns the game and the first such
## obstacle that `accept` likes, with the player already in lane `lane_of(o)`.
func _obstacle_game(kind: String, accept := func(_c: Chunk, _o: Dictionary) -> bool: return true,
		lane_of := func(o: Dictionary) -> int: return o.lane) -> Array:
	var game: Node = _new_game("straight", kind)
	game.run.invincible = true
	var best: Dictionary = {}
	# Run on until a matching obstacle at least 40 m ahead has been built.
	for attempt in 200:
		for chunk: Chunk in game.track.chunks:
			for o in chunk.obstacles:
				if o.kind == kind and o.s > game.run.distance + 40.0 and accept.call(chunk, o) \
						and (best.is_empty() or o.s < best.s):
					best = o
		if not best.is_empty():
			break
		for i in 30:
			game.step(DT)
	var lane: int = lane_of.call(best)
	while game.player.lane != lane:
		game.player.try_action("left" if lane < game.player.lane else "right")
		for i in 12:
			game.step(DT)
	return [game, best]


func _test_cart() -> void:
	var along := func(_c: Chunk, o: Dictionary) -> bool: return o.enter == 0
	var found := _obstacle_game("cart", along)
	var game: Node = found[0]
	var cart: Dictionary = found[1]
	while game.run.distance < cart.s - 8.0:
		game.step(DT)
	game.run.invincible = false
	var top := 0.0
	while game.run.distance < cart.s + 1.0:
		game.step(DT)
		top = maxf(top, game.player.height)
	_check(absf(top - 1.8) < 0.05 and game.run.troll_left == 0.0, "runs up the ramp onto the cart (%.2f m)" % top)
	for i in 30:
		game.step(DT)
	_check(game.player.height < 1.8, "drops off the front of the cart")
	game.free()

	# Steering into the side of a cart from the next lane is a stumble.
	# Needs a cart with nothing in the lane beside it.
	var free_beside := func(chunk: Chunk, o: Dictionary) -> bool:
		if o.enter != 0:
			return false
		var next: int = 1 if o.lane < 1 else -1
		for other in chunk.obstacles:
			if other.lane == o.lane + next and absf(other.s - o.s) < 12.0:
				return false
		return true
	var beside_of := func(o: Dictionary) -> int: return o.lane + (1 if o.lane < 1 else -1)
	found = _obstacle_game("cart", free_beside, beside_of)
	game = found[0]
	cart = found[1]
	var beside: int = 1 if cart.lane < 1 else -1
	while game.run.distance < cart.s:
		game.step(DT)
	game.run.invincible = false
	game.player.try_action("left" if beside > 0 else "right")
	game.step(DT)
	_check(game.run.troll_left > 0.0 and not game.run.over and game.player.lane == cart.lane + beside,
		"side of a cart: stumble and bounce back (troll %.1f, lane %d, cart lane %d, h %.2f)" % [
			game.run.troll_left, game.player.lane, cart.lane, game.player.height])
	_check(game.player.stagger_left > 1.0, "staggers after the side bump")
	# On its own (running on could bump into the next thing).
	for i in int(60 * game.tuning.stagger_time) + 20:
		game.player.step(DT, game.player.floor_y)
	_check(game.player.stagger_left == 0.0 and absf(game.player.lateral - game.player.lane_x(game.player.lane)) < 0.01,
		"stops staggering after %.1f s" % game.tuning.stagger_time)
	game.free()


## A cart that rolled out of a side street is a long wagon across two lanes,
## without a ramp: head-on in either lane is a crash.
## A cart out of a side street is a wagon that stops sideways in one lane.
func _test_side_cart() -> void:
	var entering := func(_c: Chunk, o: Dictionary) -> bool: return o.enter != 0
	var found := _obstacle_game("cart", entering)
	var game: Node = found[0]
	var cart: Dictionary = found[1]
	var here: Chunk = game.track.chunk_at(cart.s)
	while game.run.distance < cart.s - 6.0:
		game.step(DT)
	_check(absf(cart.x - here.lane_x(cart.lane, game.tuning.lane_width)) < 0.01 and not cart.has("lanes"),
		"wagon stands in one lane (lane %d, x %.2f)" % [cart.lane, cart.x])
	game.run.invincible = false
	while not game.run.over and game.run.distance < cart.s + 2.0:
		game.step(DT)
	_check(game.run.crashed, "head-on into a wagon is a crash")
	game.free()


func _test_wall_cart() -> void:
	var found := _obstacle_game("wall_cart")
	var game: Node = found[0]
	var cart: Dictionary = found[1]
	while game.run.distance < cart.s - 6.0:
		game.step(DT)
	game.run.invincible = false
	while not game.run.over and game.run.distance < cart.s + 2.0:
		game.step(DT)
	_check(game.run.crashed, "head-on into a wall cart is a crash")
	game.free()


func _test_rolling(jump: bool) -> void:
	var found := _obstacle_game("rolling")
	var game: Node = found[0]
	var barrel: Dictionary = found[1]
	var start_s: float = barrel.s
	var warned_at := -1.0
	var jumped := false
	while barrel.s > game.run.distance - 1.0:
		var before: int = game.warnings
		game.step(DT)
		if game.warnings > before and warned_at < 0.0:
			warned_at = game.run.time
		var meet: float = (barrel.s - game.run.distance) / (game.run.speed() + 4.0)
		if barrel.rolling and meet < 0.6:
			game.run.invincible = false
		if jump and not jumped and meet < 0.3:
			game.player.try_action("jump")
			jumped = true
	var lead: float = game.run.time - warned_at
	if jump:
		_check(game.run.troll_left == 0.0, "jumping over a rolling barrel (lane %d, barrel %d)" % [game.player.lane, barrel.lane])
	else:
		_check(start_s - barrel.s > 5.0, "barrel rolled %.1f m towards the player" % (start_s - barrel.s))
		_check(absf(lead - 1.5) < 0.2, "warning %.2f s before it arrives" % lead)
		_check(game.run.troll_left > 0.0, "standing still: the rolling barrel hits")
	game.free()


func _test_layouts() -> void:
	var all := Track.load_layouts()
	var per_kind := {}
	for layout in all:
		var problem := layout.problems()
		if problem != "":
			_check(false, "layout %s: %s" % [layout.resource_path, problem])
		for kind in layout.chunk_kinds:
			per_kind[kind] = per_kind.get(kind, 0) + 1
	for kind: String in Chunk.KINDS:
		if kind != "merge":
			_check(per_kind.get(kind, 0) >= 3 and per_kind.get(kind, 0) <= 6,
				"%s has %d layouts" % [kind, per_kind.get(kind, 0)])
	var levels := {}
	for layout in all:
		levels[layout.difficulty] = true
	_check(levels.size() == 5, "layouts cover difficulty 1-5")


func _test_director() -> void:
	var tuning: GameTuning = load("res://config/game_tuning.tres")
	var d := DifficultyDirector.new(tuning, 1)
	_check(d.range_at(10.0) == Vector2i(1, 1), "first 30 s: difficulty 1")
	_check(d.phase_at(35.0) == "read" and d.range_at(35.0).y <= 2, "then a read segment")
	_check(d.phase_at(50.0) == "pressure", "then pressure")
	var phases := {}
	var t := 0.0
	while t < 600.0:
		phases[d.phase_at(t)] = true
		t += 1.0
	_check(phases.has("breather") and d.max_at(600.0) == 5 and d.max_at(2000.0) == 5,
		"breathers come, max difficulty reaches and stays at 5")
	var tu: GameTuning = d.tuning
	_check(absf(tu.speed_at(60.0) - 14.7) < 0.3 and absf(tu.speed_at(180.0) - 20.7) < 0.3
		and tu.speed_at(3000.0) <= tu.max_speed and tu.speed_at(3000.0) > tu.max_speed - 0.1,
		"speed rises fast and levels out (%.1f, %.1f m/s at 1 and 3 min)" % [tu.speed_at(60.0), tu.speed_at(180.0)])
	var rising := true
	for s in range(0, 900, 10):
		rising = rising and d.max_at(s + 10.0) >= d.max_at(s) and tu.speed_at(s + 10.0) > tu.speed_at(s)
	_check(rising and d.max_at(60.0) == 2 and d.max_at(180.0) == 3 and d.max_at(360.0) == 5,
		"difficulty climbs with the speed (2 at 1 min, 3 at 3 min, 5 at 6 min)")


## What a tick may change in the picture while the runner turns into a 2D
## section and back: the camera's place as seen from the player (m), its
## direction (degrees), the opening of its view (share), where the player is
## in the picture (m, in the camera's own space) and how he is turned (degrees).
const CAM_STEP := 0.6
const CAM_TURN := 4.0
const VIEW_STEP := 0.05
const PLAYER_STEP := 0.7
const PLAYER_TURN := 16.0


## Where the player's feet are in the world, whoever moves him.
func _feet(game: Node) -> Vector3:
	var room: PlatformSection = game._room
	if room != null and room.driving:
		return room.global_transform * Vector3(room.pos.x, room.pos.y, 0.0)
	return game.player.global_transform * Vector3(game.player.lateral, game.player.height, 0.0)


## The picture now, for _steps(): the camera from the player's feet, its
## turn and view, the feet in the camera's space, and the model's turn.
func _picture(game: Node) -> Dictionary:
	var cam: Transform3D = game.camera.global_transform
	var feet := _feet(game)
	var model: Node3D = game.player._model if game.player._model != null else game.player
	return {"from": cam.origin - feet, "turn": cam.basis.get_rotation_quaternion(), "size": game.camera.size,
		"seen": cam.affine_inverse() * feet, "facing": model.global_transform.basis.get_rotation_quaternion()}


## The largest steps between two pictures, added to `worst` (see the limits above).
func _steps(worst: Dictionary, a: Dictionary, b: Dictionary) -> void:
	worst["cam"] = maxf(worst.get("cam", 0.0), (b.from as Vector3).distance_to(a.from))
	worst["turn"] = maxf(worst.get("turn", 0.0), rad_to_deg((b.turn as Quaternion).angle_to(a.turn)))
	worst["view"] = maxf(worst.get("view", 0.0), absf(b.size - a.size) / a.size)
	worst["player"] = maxf(worst.get("player", 0.0), (b.seen as Vector3).distance_to(a.seen))
	worst["facing"] = maxf(worst.get("facing", 0.0), rad_to_deg((b.facing as Quaternion).angle_to(a.facing)))


func _smooth(worst: Dictionary) -> bool:
	return worst.cam < CAM_STEP and worst.turn < CAM_TURN and worst.view < VIEW_STEP \
			and worst.player < PLAYER_STEP and worst.facing < PLAYER_TURN


func _steps_text(worst: Dictionary) -> String:
	return "camera %.2f m, %.1f deg, view %.3f; player %.2f m, %.1f deg a tick" % [
		worst.cam, worst.turn, worst.view, worst.player, worst.facing]


## True if anything of the HUD lies over the whole picture: there is no
## fade to black (or to anything) between the runner and a 2D section.
func _covered(node: Node, screen: Vector2) -> bool:
	if node is CanvasItem and not (node as CanvasItem).visible:
		return false
	if node is ColorRect or node is TextureRect or node is Panel:
		var c := node as Control
		if c.size.x >= screen.x * 0.9 and c.size.y >= screen.y * 0.9 and c.modulate.a * c.self_modulate.a > 0.0 \
				and (not node is ColorRect or (node as ColorRect).color.a > 0.0):
			return true
	for child in node.get_children():
		if _covered(child, screen):
			return true
	return false


## The gate stands on its own road off an outer lane. Taking that road: the
## road turns into the 2D section with no cut and nothing over the picture,
## and back again; then on in the middle lane at 60% speed. Staying on:
## nothing happens.
func _test_gate(enter: bool) -> void:
	var game: Node = _new_game("straight")
	game.run.invincible = true
	for i in 120:
		game.step(DT)
	_check(game.track.spawn_gate_now(game.run.distance, game.run.speed()), "debug spawns a gate")
	var gate: Dictionary = {}
	var road: Chunk = null
	for i in 60 * 90:
		for chunk: Chunk in game.track.chunks:
			if not chunk.gate.is_empty() and not chunk.gate.used:
				gate = chunk.gate
				road = chunk
		if road != null:
			break
		game.step(DT)
	if road == null:
		_check(false, "a gate road comes after the debug button")
		game.free()
		return
	_check(road.gap_side() == gate.lane and gate.lane != 0 and absf(gate.x) > 10.0,
		"the gate stands on its own road off an outer lane (x %.1f)" % gate.x)
	var lane: int = gate.lane if enter else -gate.lane
	var cleared := true
	for chunk: Chunk in game.track.chunks:
		for o in chunk.obstacles:
			var on_road: bool = chunk == road and o.lane == gate.lane
			if on_road or (o.s > gate.s - 2.0 and o.s < gate.s + game.tuning.gate_clear * game.run.speed() - 0.1):
				cleared = false
	_check(cleared, "no obstacles on the gate road, or where you come back")
	var was_in := false
	var visible_all_along := true
	var room_time := 0.0
	var side_view := false
	var track_hidden := true
	var track_s := -1.0
	var level := -1
	var covered := false
	var built_ahead := false
	var phases: Array[String] = []
	var way_in := {} ## the largest steps from before the gate until the level is all there
	var way_out := {} ## and from the way out until the road is back
	var before := {}
	var jumped := false ## the test moved the player itself this tick
	var back_on_road := INF
	var screen := root.get_visible_rect().size
	var after := 0
	while not gate.used or game.in_room() or after < 30:
		if not game.in_room() and not gate.used and game.player.lane != lane and not game.player.is_changing_lane():
			game.player.try_action("left" if lane < game.player.lane else "right")
		if gate.s - game.run.distance < 20.0 and not gate.used:
			built_ahead = built_ahead or (game._room_next != null and game._room_next.is_built())
		var phase_before: String = game._room_phase
		game.step(DT)
		visible_all_along = visible_all_along and (gate.used or gate.node.visible)
		was_in = was_in or game.in_room()
		covered = covered or _covered(game.hud, screen)
		if phases.is_empty() or phases[-1] != game._room_phase:
			phases.append(game._room_phase)
		if gate.used and not game.in_room():
			after += 1
		var now := _picture(game)
		if not before.is_empty() and not jumped and gate.s - game.run.distance < 20.0:
			if game._room_phase == "leave" or phase_before == "leave" or (gate.used and not game.in_room()):
				_steps(way_out, before, now)
			elif room_time <= 2.0:
				_steps(way_in, before, now)
		before = now
		jumped = false
		if game._room_phase == "leave" and phase_before == "play":
			# Moved to the road: the middle lane, where the run is.
			back_on_road = _feet(game).distance_to(game.track.frame_at(game.run.distance).origin)
		if game._room != null:
			level = game._room_level
		if game._room_phase == "play":
			room_time += DT
			if track_s < 0.0:
				track_s = game.run.distance
			if game._room_side >= 1.0:
				track_hidden = track_hidden and not game.track.visible and game.run.distance == track_s
				# Looking straight at the level from the side.
				var look: Vector3 = -game.camera.global_transform.basis.z
				side_view = side_view or look.dot(-game._room.global_transform.basis.z) > 0.999
			# After a look round, to just before the way out, and out through it.
			var out: Vector2i = game._room.exit_cell
			if room_time > 3.0 and game._room.pos.x < out.x - 2.5:
				game._room.pos = Vector2(out.x - 2.0, out.y)
				game._room.vel = Vector2.ZERO
				game._room_focus = game._focus_in_level(game._room.focus(), 0.0)
				jumped = true
			elif room_time > 3.5:
				game._room.vel.x = game.tuning.pf_run_speed
				game._room.facing = 1
	_check(visible_all_along, "the gate is in sight all along its road")
	if enter:
		var slow: float = game.run.speed() / game.run.base_speed()
		_check(was_in and game.run.gates_entered == 1, "through the gate: the 2D section, and out again")
		_check(phases == ["", "enter", "play", "leave", ""], "the gate, the level, the way out, the road (%s)" % [phases])
		_check(built_ahead, "the section is built before the gate is reached")
		_check(not covered, "nothing covers the picture on the way in or out")
		_check(_smooth(way_in), "in: one motion (%s)" % _steps_text(way_in))
		_check(_smooth(way_out), "out: one motion (%s)" % _steps_text(way_out))
		_check(back_on_road < 0.01 and game.player.lane == 0 and absf(game.player.lateral) < 0.01
			and _feet(game).distance_to(game.track.frame_at(game.run.distance).origin) < 0.01,
			"the way out lands on the road, in the middle lane (lane %d, %.2f m off)" % [game.player.lane, back_on_road])
		_check(level == gate.level and game.run.extra_distance >= game.tuning.pf_exit_distance,
			"the gate leads to its level (%s)" % Levels.at(level).name)
		_check(side_view and track_hidden and game.track.visible and not game.pad.visible and game._room == null,
			"the camera swings round to the side in the 2D section; the track waits, hidden")
		# 60% as the road is back (half a second ago), then up to full over 3 s.
		_check(absf(slow - (0.6 + 0.4 * 0.5 / 3.0)) < 0.05, "back on the road at 60%% speed (%.0f%% half a second on)" % (slow * 100.0))
		for i in int(60 * 2.6):
			game.step(DT)
		_check(is_equal_approx(game.run.speed(), game.run.base_speed()), "back to full speed after 3 s")
	else:
		_check(not was_in and game.run.gates_entered == 0, "the other lane skips the gate")
		_check(game._room_next == null and game._room == null, "the section built for the gate is let go")
	game.free()


## The 2D platformer: jump, crates, levers, enemies, falling, and every
## hand-made level can be finished with all its runes in reach.
func _test_platformer() -> void:
	var game: Node = _new_game("straight")
	var tu: GameTuning = game.tuning
	var flat := """
		#..........................#
		#..........................#
		#..........................#
		#..........................#
		#.S...C.......e.....p.G..X.#
		############################
	"""
	var make := func(map: String, data := {}) -> PlatformSection:
		var section := PlatformSection.new()
		game.add_child(section)
		section.setup(data if not data.is_empty() else {"name": "test", "theme": "longhouse", "map": map}, tu, game.player)
		return section
	var held := {"jump": true, "jump_pressed": true}
	var pf: PlatformSection = make.call(flat)
	var apex := 0.0
	pf.step(DT, held)
	for i in 90:
		pf.step(DT, {"jump": true})
		apex = maxf(apex, pf.pos.y - 1.0)
	_check(absf(apex - tu.pf_jump_height) < 0.15 and pf.on_floor, "platformer jump apex %.2f m, and lands" % apex)
	pf.step(DT, held)
	var short := 0.0
	for i in 90:
		pf.step(DT, {})
		short = maxf(short, pf.pos.y - 1.0)
	_check(short < apex * 0.5, "a tap gives a short jump (%.2f m)" % short)
	var crate_x: float = pf.crates[0].pos.x
	for i in 100:
		pf.step(DT, {"right": true})
	_check(pf.crates[0].pos.x > crate_x + 1.0 and pf.pos.x < pf.crates[0].pos.x, "walking into a crate pushes it")
	# Stomping the enemy: dropped onto it from above.
	var enemy: PlatformEnemy = pf.enemies[0]
	pf.pos = Vector2(enemy.pos.x, enemy.pos.y + 1.5)
	pf.vel = Vector2.ZERO
	var hearts := pf.hearts
	for i in 30:
		pf.step(DT, {})
	_check(not enemy.alive and pf.hearts == hearts, "jumping on an enemy beats it")
	# The lever opens the gate; the way out ends the section.
	var lever: Dictionary = pf.levers[0]
	pf.pos = Vector2(lever.cell.x + 0.5, 1.0)
	_check(pf.level.solid(lever.cell.x + 2, 1), "the gate is shut")
	pf.step(DT, {"action_pressed": true})
	_check(lever.pulled and not pf.level.solid(lever.cell.x + 2, 1), "the lever opens the gate")
	var result := ""
	for i in 120:
		result = pf.step(DT, {"right": true})
		if result != "":
			break
	_check(result == "exit", "through the gate to the way out")
	pf.queue_free()

	pf = make.call(flat)
	var e: PlatformEnemy = pf.enemies[0]
	pf.pos = Vector2(e.pos.x - 0.6, 1.0)
	pf.step(DT, {})
	_check(pf.hearts == tu.pf_hearts - 1, "walking into an enemy costs a heart")
	pf.pos = Vector2(e.pos.x - 1.2, 1.0)
	pf.vel = Vector2.ZERO
	pf.facing = 1
	pf._hurt = 0.0
	pf._stun = 0.0
	pf.step(DT, {"action_pressed": true})
	for i in 16: # the hit that cost the heart froze the game a few frames first (hit-stop)
		pf.step(DT, {})
	_check(not e.alive, "the axe beats an enemy in front")
	pf.queue_free()

	var pit := """
		...........
		.S.F.......
		####...####
	"""
	pf = make.call(pit)
	for i in 30:
		pf.step(DT, {"right": true})
	var fell := false
	for i in 200:
		pf.step(DT, {"right": true})
		if pf.hearts < tu.pf_hearts:
			fell = true
			break
	_check(fell and absf(pf.pos.x - 3.5) < 0.01, "falling in a pit costs a heart, back at the checkpoint")
	pf.queue_free()

	var ladder := """
		..H====..
		..H......
		..H......
		.SH......
		#########
	"""
	pf = make.call(ladder)
	pf.pos = Vector2(2.5, 1.0)
	for i in 120:
		pf.step(DT, {"up": true})
	pf.step(DT, {})
	_check(pf.pos.y > 4.9 and not pf.climbing and pf.on_floor, "climbs a ladder up onto the loft (%.1f m)" % pf.pos.y)
	pf.queue_free()

	# Jumping off a ladder is a small hop, not a full jump.
	pf = make.call(ladder)
	pf.pos = Vector2(2.5, 1.0)
	for i in 30:
		pf.step(DT, {"up": true})
	var hold_y := pf.pos.y
	pf.step(DT, {"right": true, "jump": true, "jump_pressed": true})
	var top := hold_y
	for i in 60:
		pf.step(DT, {"right": true, "jump": true})
		top = maxf(top, pf.pos.y)
	_check(top - hold_y < 1.6, "jumping off a ladder is a small hop (%.2f m)" % (top - hold_y))
	pf.queue_free()

	# A rope: hanging on it holds steady, and you cannot climb past its top.
	var rope := """
		..#....
		...|...
		...|...
		...|...
		.S.|...
		...|...
		#######
	"""
	pf = make.call(rope)
	pf.pos = Vector2(3.5, 1.0)
	pf.climbing = true
	var flips := 0
	var was := true
	for i in 150:
		pf.step(DT, {"up": true})
		if pf.climbing != was:
			flips += 1
		was = pf.climbing
	_check(flips == 0 and pf.pos.y + 1.2 < 6.0 and pf.pos.y > 3.5, "climbs a rope to its top and hangs there (%.1f m)" % pf.pos.y)
	pf.queue_free()

	_test_enemies(make, tu)
	_test_combat(make, tu)
	_test_moves(make, tu)

	for data: Dictionary in Levels.ALL:
		var level := PlatformLevel.parse(data)
		var problem := _unreachable(level)
		_check(problem == "" and level.find("r").size() == 3 and level.find("S").size() == 1,
			"%s can be finished, 3 runes in reach %s" % [level.name, problem])
		make.call("", data).queue_free()

	# In the game: losing the last heart ends the run; paying on revives you.
	game.enter_room(0)
	for i in 90:
		game.step(DT)
	_check(game._room != null and game.pad.visible and not game.track.visible, "into the 2D section")
	_check(game._room.global_position.length() < 0.01 and game.player.position.length() < 20.0,
		"the level is the middle of the world while the road is out of sight")
	var level_before := Settings.next_level
	game._room.hearts = 1
	game._room.pos.y = -10.0
	for i in 12:
		game.step(DT)
	_check(game._room_phase == "leave" and game.run.troll_left > 0.0 and game.troll.visible,
		"out of hearts: the troll comes as you are thrown back to the road")
	for i in 90:
		game.step(DT)
	_check(not game.in_room() and not game.run.over and game.run.troll_left > 0.0 and Settings.next_level == level_before
		and game.player.lane == 0 and game.troll.visible,
		"out of hearts: thrown back to the road with the troll behind you")
	game.free()

	_test_gate_held()

	# Finishing a section pays for its runes and moves on to the next level.
	game = _new_game("straight")
	var time_before: float = game.run.time
	game.enter_room(0)
	for i in 90:
		game.step(DT)
	var room: PlatformSection = game._room
	room.runes = 3
	var coins_before: int = game.run.coins
	room.pos = Vector2(room.exit_cell.x + 0.5, room.exit_cell.y)
	for i in 90:
		game.step(DT)
	var paid: int = game.run.coins - coins_before
	_check(paid == 3 * tu.pf_rune_coins + tu.pf_all_runes_bonus and game.run.extra_distance == tu.pf_exit_distance
		and Settings.next_level == level_before + 1, "all three runes: %d coins, +%d m, next level" % [paid, game.run.extra_distance])
	_check(game.run.time - time_before < 0.6, "the run's clock waits in the section (%.1f s)" % (game.run.time - time_before))
	game.free()
	Settings.next_level = 0


## Half way into a 2D section: pausing holds it all where it is, turning the
## phone goes on working, and the road can be moved under it (floating origin).
func _test_gate_held() -> void:
	var game: Node = _new_game("straight")
	var level_before := Settings.next_level
	game.run.invincible = true
	for i in 60:
		game.step(DT)
	game.enter_room(0)
	for i in 30:
		game.step(DT)
	var side: float = game._room_side
	_check(game._room_phase == "enter" and side > 0.3 and side < 0.6, "half way in (%.2f)" % side)
	# Paused: nothing moves on, and the picture stays as it is (the camera
	# only settles, as it does when the runner is paused).
	game.pause()
	var held := _picture(game)
	var distance: float = game.run.distance
	var worst := {}
	var settled := {}
	var last := held
	for i in 45:
		game.step(DT)
		var now := _picture(game)
		_steps(worst, last, now)
		last = now
	_steps(settled, held, last)
	_check(game.state == "paused" and game._room_side == side and game.run.distance == distance and _smooth(worst)
		and settled.cam < 1.0 and settled.turn < 0.5 and settled.player < 1.0,
		"paused half way in: it all waits (%s; settles %.2f m)" % [_steps_text(worst), settled.cam])
	# On again after the 3-2-1.
	game.resume()
	var before := _picture(game)
	worst = {}
	for i in int(60 * game.tuning.continue_countdown) + 4:
		game.step(DT)
		var now := _picture(game)
		_steps(worst, before, now)
		before = now
	_check(game.state == "running" and game._room_side > side and _smooth(worst), "and goes on after the countdown (%s)" % _steps_text(worst))
	# The world moved under it (as the floating origin does): the same picture.
	held = _picture(game)
	var room_at: Vector3 = game._room.global_position
	game._move_world(Vector3(120.0, 3.0, -75.0))
	worst = {}
	_steps(worst, held, _picture(game))
	_check(game._room.global_position.distance_to(room_at - Vector3(120.0, 3.0, -75.0)) < 0.001 and worst.cam < 0.001
		and worst.player < 0.001, "the world can be moved under it (%s)" % _steps_text(worst))
	# The phone turned upright while the camera swings: both go on, smoothly.
	var size := root.size
	root.size = Vector2i(720, 1280)
	before = _picture(game)
	worst = {}
	var upright := 0.0
	for i in 90:
		game.step(DT)
		var now := _picture(game)
		_steps(worst, before, now)
		before = now
		upright = maxf(upright, game._upright)
	# (The view is measured across the other side of the screen from the
	# tick it turns, so its number changes there; the picture does not.)
	_check(upright >= 1.0 and worst.cam < CAM_STEP and worst.turn < CAM_TURN and worst.player < PLAYER_STEP,
		"the phone turned half way in: the camera goes on in one motion (%s)" % _steps_text(worst))
	var look: Vector3 = -game.camera.global_transform.basis.z
	_check(game._room_phase == "play" and game._room_side >= 1.0 and look.dot(-game._room.global_transform.basis.z) > 0.999
		and not game.track.visible, "and it ends in the level, seen from the side")
	# Paused on the way out too.
	game._room.pos = Vector2(game._room.exit_cell.x + 0.5, game._room.exit_cell.y)
	for i in 30:
		game.step(DT)
	side = game._room_side
	game.pause()
	for i in 30:
		game.step(DT)
	_check(game._room_phase == "leave" and game._room_side == side and side > 0.4 and side < 0.7, "paused half way out (%.2f)" % side)
	game.menus.hide_all()
	game.state = "running"
	for i in 90:
		game.step(DT)
	_check(not game.in_room() and game._room == null and game.track.visible and game.player.lane == 0, "and out on the road")
	for i in 5:
		game.step(DT)
	game.free()
	root.size = size
	Settings.next_level = level_before


## Swipes from any finger, and a swipe that keeps going counts again.
func _test_swipes() -> void:
	var layer := InputLayer.new()
	root.add_child(layer)
	var got: Array[String] = []
	var touch := func(finger: int, at: Vector2, down: bool) -> void:
		var e := InputEventScreenTouch.new()
		e.index = finger
		e.position = at
		e.pressed = down
		layer._unhandled_input(e)
	var drag := func(finger: int, at: Vector2) -> void:
		var e := InputEventScreenDrag.new()
		e.index = finger
		e.position = at
		layer._unhandled_input(e)
	touch.call(0, Vector2(100, 600), true) # a thumb resting on the screen
	touch.call(1, Vector2(900, 400), true)
	drag.call(1, Vector2(1000, 400))
	drag.call(1, Vector2(1000, 300))
	layer.process_buffer(DT, func(action: String) -> bool:
		got.append(action)
		return true)
	_check(got == ["right", "jump"], "a second finger swipes, and swipes chain (%s)" % [got])
	# One long sideways swipe, with a little drag back at the end: one lane.
	got.clear()
	touch.call(2, Vector2(300, 400), true)
	for x in [380, 460, 540, 620, 700, 640, 580]:
		drag.call(2, Vector2(x, 405))
	touch.call(2, Vector2(580, 405), false)
	layer.process_buffer(DT, func(action: String) -> bool:
		got.append(action)
		return true)
	_check(got == ["right"], "a long swipe is one lane change (%s)" % [got])
	# Quick swipes one after another with the same finger: each one counts.
	got.clear()
	for dir: float in [1.0, 1.0, -1.0, -1.0]:
		touch.call(0, Vector2(600, 400), true)
		drag.call(0, Vector2(600 + dir * 120, 402))
		touch.call(0, Vector2(600 + dir * 120, 402), false)
	layer.process_buffer(DT, func(action: String) -> bool:
		got.append(action)
		return true)
	_check(got == ["right", "right", "left", "left"], "every new swipe changes lane (%s)" % [got])
	layer.free()


## Each enemy kind behaves its own way.
func _test_enemies(make: Callable, tu: GameTuning) -> void:
	var arena := """
		#....................#
		#....................#
		#....................#
		#.S..........X.......#
		######################
	"""
	var put := func(kind: String, x: float, dir: int) -> Array:
		var pf: PlatformSection = make.call(arena)
		var e := PlatformEnemy.new(kind, Vector2(x, 1.0), dir, EnemyArt.build(kind))
		pf.add_child(e.node)
		pf.enemies.append(e)
		pf.exit_cell = Vector2i(-50, -50)
		return [pf, e]
	# Wolf: sees you ahead, crouches, then lunges much faster than it walks.
	var pair: Array = put.call("wolf", 12.5, -1)
	var pf: PlatformSection = pair[0]
	var wolf: PlatformEnemy = pair[1]
	pf.pos = Vector2(8.5, 1.0)
	var states := {}
	var fastest := 0.0
	for i in 60:
		pf.step(DT, {})
		states[wolf.state] = true
		fastest = maxf(fastest, absf(wolf.vel.x))
	_check(states.has("crouch") and states.has("lunge") and fastest > 6.0, "the wolf crouches, then lunges (%.1f m/s)" % fastest)
	pf.queue_free()
	# Vette: hops.
	pair = put.call("vette", 12.5, 1)
	pf = pair[0]
	var vette: PlatformEnemy = pair[1]
	var high := 0.0
	for i in 120:
		pf.step(DT, {})
		high = maxf(high, vette.pos.y - 1.0)
	_check(high > 0.5 and vette.alive, "the vette hops about (%.1f m up)" % high)
	pf.queue_free()
	# Viking: the shield blocks an axe from the front; open after his swing.
	pair = put.call("viking", 10.5, -1)
	pf = pair[0]
	var viking: PlatformEnemy = pair[1]
	pf.pos = Vector2(7.0, 1.0)
	pf.facing = 1
	pf.step(DT, {})
	_check(viking.state == "chase", "the viking comes for you")
	pf.pos = Vector2(viking.pos.x - 1.48, 1.0)
	pf.step(DT, {"action_pressed": true})
	for i in 6:
		pf.pos = Vector2(viking.pos.x - 1.48, 1.0)
		pf.step(DT, {})
	_check(viking.hp == 2, "his shield blocks the axe from the front")
	var swung := false
	var hearts := pf.hearts
	for i in 90:
		pf.pos = Vector2(viking.pos.x - 1.3, 1.0)
		pf.step(DT, {})
		swung = swung or viking.state == "swing"
		if viking.state == "rest":
			break
	_check(swung and pf.hearts < hearts, "he raises his axe and swings: it hurts")
	pf._cool = 0.0
	pf._attack = 0.0
	pf._stun = 0.0
	pf.step(DT, {"action_pressed": true})
	for i in 8:
		pf.step(DT, {})
	_check(viking.hp == 1 and viking.alive, "after his swing he is open: one hit, one to go")
	pf.queue_free()
	# Volve: her staff glows, she casts a bolt that hurts; close by she blinks away.
	pair = put.call("volve", 14.5, -1)
	pf = pair[0]
	var volve: PlatformEnemy = pair[1]
	pf.pos = Vector2(8.5, 1.0)
	var charged := false
	var cast := false
	hearts = pf.hearts
	for i in 150:
		pf.step(DT, {})
		charged = charged or volve.state == "charge"
		cast = cast or not pf.bolts.is_empty()
	_check(charged and cast and pf.hearts < hearts, "the volve charges her staff and casts a bolt that hurts")
	var from: float = volve.pos.x
	pf.pos = Vector2(volve.pos.x - 1.5, 1.0)
	volve._blink_wait = 0.0
	pf.step(DT, {})
	_check(absf(volve.pos.x - from) > 3.0, "come close and she blinks away (%.1f m)" % absf(volve.pos.x - from))
	pf.queue_free()
	# Draug: two hits make a heap of bones, and it gets up again.
	pair = put.call("draug", 10.5, 1)
	pf = pair[0]
	var draug: PlatformEnemy = pair[1]
	draug.take_hit(0.0, false)
	draug.take_hit(0.0, false)
	_check(draug.state == "bones" and not draug.harmful(), "the draug falls to a heap of bones")
	for i in int(60 * (PlatformEnemy.BONES_TIME + 1.2)):
		pf.step(DT, {})
	_check(draug.harmful() and draug.hp == 2, "and gets up again")
	pf.queue_free()
	# Shield: the viking's swing rings off it from the front, and he is spent.
	pair = put.call("viking", 10.5, -1)
	pf = pair[0]
	viking = pair[1]
	pf.facing = 1
	hearts = pf.hearts
	swung = false
	var spent := false
	for i in 120:
		pf.pos = Vector2(viking.pos.x - 1.3, 1.0)
		pf.step(DT, {"block": true})
		swung = swung or viking.state == "windup"
		spent = spent or (swung and viking.state == "rest")
	_check(swung and spent and pf.hearts == hearts, "the shield takes the viking's swing (hearts %d of %d)" % [pf.hearts, hearts])
	pf.queue_free()
	# A wolf's lunge: blocked from the front, but it gets you from behind.
	for behind: bool in [false, true]:
		pair = put.call("wolf", 11.5, -1)
		pf = pair[0]
		pf.pos = Vector2(8.5, 1.0)
		pf.facing = -1 if behind else 1
		hearts = pf.hearts
		var rang := false
		for i in 240:
			pf.step(DT, {"block": true})
			rang = rang or pf._clang > 0.0
		var kept := pf.hearts == hearts and rang
		_check(kept != behind, "a wolf's lunge %s (hearts %d of %d)" % ["gets you from behind" if behind else "bounces off the shield", pf.hearts, hearts])
		pf.queue_free()
	# A rune bolt is caught on the shield.
	pair = put.call("volve", 14.5, -1)
	pf = pair[0]
	pf.pos = Vector2(8.5, 1.0)
	pf.facing = 1
	hearts = pf.hearts
	cast = false
	for i in 200:
		pf.step(DT, {"block": true})
		cast = cast or not pf.bolts.is_empty()
	_check(cast and pf.hearts == hearts, "the shield catches the volve's bolt")
	# Shield up: no axe, slower walk, and you keep facing the danger.
	pf.pos = Vector2(5.5, 1.0)
	pf.vel = Vector2.ZERO
	var swings := pf._swing
	pf.step(DT, {"block": true, "action_pressed": true})
	for i in 30:
		pf.step(DT, {"block": true, "left": true})
	_check(pf._swing == swings and pf.facing == 1 and absf(pf.vel.x) < pf.tuning.pf_run_speed * 0.5,
		"with the shield up: no swing, backs off slowly (%.1f m/s), still facing forward" % absf(pf.vel.x))
	pf.queue_free()
	# The stick: sideways walks, up and down only with a firm, mostly upright push.
	var d := TouchPad.directions(Vector2(0.6, -0.2))
	var u := TouchPad.directions(Vector2(0.1, -0.9))
	var diag := TouchPad.directions(Vector2(0.8, 0.5))
	var rest := TouchPad.directions(Vector2(0.1, 0.1))
	_check(d.right and not d.up and u.up and not u.right and diag.right and not diag.down
		and not (rest.left or rest.right or rest.up or rest.down), "the stick walks, climbs and drops as meant")


## The feel of the fights: the axe's combo, the parry, hit-stop that never
## freezes the game, guard breaks, deaths that cannot hurt, and the enemies'
## special moves.
func _test_combat(make: Callable, tu: GameTuning) -> void:
	var arena := """
		#....................#
		#....................#
		#....................#
		#.S..........X.......#
		######################
	"""
	var put := func(kind: String, x: float, dir: int) -> Array:
		var pf: PlatformSection = make.call(arena)
		pf.exit_cell = Vector2i(-50, -50)
		pf.pos = Vector2(8.5, 1.0)
		pf.facing = 1
		if kind == "":
			return [pf, null]
		var e := PlatformEnemy.new(kind, Vector2(x, 1.0), dir, EnemyArt.build(kind))
		pf.add_child(e.node)
		pf.enemies.append(e)
		return [pf, e]
	# The combo: three swings chained on timing, the third the heavy one; it starts over if you wait.
	var pair: Array = put.call("", 0.0, 1)
	var pf: PlatformSection = pair[0]
	var seen: Array[int] = []
	var powers: Array[int] = []
	var last := -1
	for i in 120:
		var c := pf.combat
		var press: bool = i == 0 or (c.active and c.index < 2 and tu.pf_attack_time - pf._attack > tu.pf_axe_windup + 0.05 and not c.queued)
		pf.step(DT, {"action_pressed": press})
		if c.active and pf._swing != last:
			last = pf._swing
			seen.append(c.index)
			powers.append(c.power)
	_check(seen == [0, 1, 2] and powers == [1, 1, 2] and not pf.combat.active,
		"the axe's combo: three different swings chained on timing, the last one heavy (%s)" % [seen])
	pf.step(DT, {"action_pressed": true})
	_check(pf.combat.active and pf.combat.index == 0, "after the combo (or a pause) the next swing starts it again")
	for i in 30:
		pf.step(DT, {})
	pf.step(DT, {"action_pressed": true}) # 0.2 s after the swing ended: still in time
	for i in 12:
		pf.step(DT, {})
	_check(pf.combat.index == 1, "a press just after a swing still continues the combo")
	for i in 60:
		pf.step(DT, {})
	pf.step(DT, {"action_pressed": true})
	_check(pf.combat.index == 0, "too late, and it starts over")
	pf.queue_free()
	# Hit-stop: a landed hit holds everything for a few frames, never longer, and presses are kept.
	pair = put.call("draug", 9.6, -1)
	pf = pair[0]
	var draug: PlatformEnemy = pair[1]
	pf.step(DT, {"action_pressed": true})
	var frozen := 0
	var longest := 0
	var held_at := Vector2.ZERO
	var moved_while_frozen := false
	for i in 40:
		var before := draug.pos
		var was := pf.combat.freeze > 0.0
		pf.step(DT, {})
		if was:
			frozen += 1
			moved_while_frozen = moved_while_frozen or draug.pos != before
		longest = maxi(longest, int(ceil(pf.combat.freeze / DT)))
	_check(draug.hp == 1 and frozen >= 2 and frozen <= 9 and not moved_while_frozen and pf.combat.freeze <= 0.0,
		"a hit stops the fight for a few frames (%d) and it goes on" % frozen)
	var x0 := pf.pos.x
	pf.combat.hit_stop(5.0) # however long is asked for, it is capped
	_check(pf.combat.freeze <= 0.15, "hit-stop is capped (%.2f s)" % pf.combat.freeze)
	pf.step(DT, {"action_pressed": true, "jump_pressed": true, "jump": true})
	var jumped := false
	for i in 30:
		pf.step(DT, {"left": true, "jump": true})
		jumped = jumped or not pf.on_floor
	_check(pf.pos.x < x0 - 1.0 and jumped and pf._swing >= 2, "after it the game runs on, and what was pressed meanwhile counts")
	pf.queue_free()
	# The shield: raised early it blocks (pushed back, the attacker shoved); raised just in time it parries.
	for parry: bool in [false, true]:
		pair = put.call("viking", 9.8, -1)
		pf = pair[0]
		var viking: PlatformEnemy = pair[1]
		var hearts := pf.hearts
		var pushed := 0.0
		var open := 0
		var reeled := false
		for i in 300:
			var up: bool = viking.attacking() and (not parry or viking.state == "swing" or viking.timer <= 0.03)
			if viking.state == "walk" or viking.state == "chase" or viking.state == "retreat":
				pf.pos = Vector2(viking.pos.x - 1.3, 1.0)
				pf.vel = Vector2.ZERO
			pf.step(DT, {"block": true} if up else {})
			pushed = maxf(pushed, absf(pf.vel.x))
			reeled = reeled or viking.state == "stagger"
			if viking.state == "stagger" or (viking.state == "rest" and viking.move == ""):
				open += 1
			if open > 0 and viking.guarded():
				break
		if parry:
			_check(reeled and pf.hearts == hearts and pf.combat.parries == 1 and open * DT > 1.0 and pushed < 1.0,
				"a block just as the blow lands is a parry: he reels, wide open, for %.1f s" % (open * DT))
		else:
			_check(not reeled and pf.hearts == hearts and pf.combat.parries == 0 and pushed > 2.0 and open * DT < 1.0,
				"a blow on the raised shield pushes you back (%.1f m/s) and leaves him open %.1f s" % [pushed, open * DT])
		pf.queue_free()
	# The combo's last blow breaks the viking's guard; a hit then lands.
	pair = put.call("viking", 9.7, -1)
	pf = pair[0]
	var viking: PlatformEnemy = pair[1]
	viking._wait = 9.0 # (he would answer; this is about the shield)
	var broke := false
	for i in 90:
		var c := pf.combat
		pf.pos.x = minf(pf.pos.x, viking.pos.x - 1.2)
		pf.step(DT, {"action_pressed": i == 0 or (c.active and c.index < 2 and tu.pf_attack_time - pf._attack > tu.pf_axe_windup + 0.05 and not c.queued)})
		broke = broke or viking.state == "stagger"
		if broke:
			break
	_check(broke and viking.hp == 2, "the third swing of the combo breaks the viking's guard")
	pf.queue_free()
	# A dying enemy cannot hurt, falls its own way and is gone within 1.5 s; no flattening.
	for kind: String in ["wolf", "vette", "viking", "volve", "draug"]:
		pair = put.call(kind, 9.3, -1)
		pf = pair[0]
		var e: PlatformEnemy = pair[1]
		var hearts := pf.hearts
		e.state = "rest"
		e.timer = 1.0
		e.rage = kind == "draug" # (its first fall is the heap of bones)
		e.hp = 1
		e.take_hit(pf.pos.x, false)
		var flat := false
		var ticks := 0
		while not e.gone and ticks < 200:
			pf.pos = Vector2(e.pos.x - 0.2, 1.0) # right on top of it
			pf.step(DT, {})
			ticks += 1
			flat = flat or absf(e.node.basis.y.length() - 1.0) > 0.01
		_check(not e.alive and e.gone and pf.hearts == hearts and not flat and ticks * DT > 0.4 and ticks * DT <= 1.6,
			"the %s dies in %.1f s without hurting or flattening" % [kind, ticks * DT])
		pf.queue_free()
	# The draug rises angrier and faster, once.
	pair = put.call("draug", 14.5, -1)
	pf = pair[0]
	draug = pair[1]
	draug.take_hit(0.0, false)
	draug.take_hit(0.0, false)
	for i in int(60 * (PlatformEnemy.BONES_TIME + PlatformEnemy.RISE_TIME + 0.5)):
		pf.step(DT, {})
	var fast := absf(draug.vel.x)
	draug.take_hit(0.0, false)
	draug.take_hit(0.0, false)
	_check(draug.rage and fast > PlatformEnemy.WALK.draug + 0.3 and not draug.alive, "the draug rises angrier (%.1f m/s), and its second fall is the last" % fast)
	pf.queue_free()
	# The wolf's lunge parried: it reels instead of you.
	pair = put.call("wolf", 12.5, -1)
	pf = pair[0]
	var wolf: PlatformEnemy = pair[1]
	var hearts := pf.hearts
	var dazed := false
	for i in 120:
		var up: bool = wolf.state == "lunge" and absf(wolf.pos.x - pf.pos.x) < 1.9
		pf.step(DT, {"block": true} if up else {})
		dazed = dazed or wolf.state == "stagger"
	_check(dazed and pf.hearts == hearts, "a parried wolf reels")
	pf.queue_free()
	# The volve: a parried bolt flies back at her; her trap is not stopped by the shield.
	pair = put.call("volve", 14.5, -1)
	pf = pair[0]
	var volve: PlatformEnemy = pair[1]
	for i in 200:
		var near := false
		for b in pf.bolts:
			near = near or (not b.mine and absf(b.pos.x - pf.pos.x) < 0.9)
		pf.step(DT, {"block": true} if near else {})
		if volve.hp < 2:
			break
	_check(volve.hp == 1, "a parried bolt flies back and hurts her")
	hearts = pf.hearts
	pf._hurt = 0.0
	pf.lay_trap(pf.pos)
	var warned := 0
	while pf.hearts == hearts and warned < 200:
		pf.pos.x = 8.5
		pf.step(DT, {"block": true})
		warned += 1
	_check(pf.hearts == hearts - 1 and warned * DT >= tu.pf_trap_fuse - 0.05, "a rune trap warns for %.1f s, then burns through the shield" % (warned * DT))
	pf.queue_free()
	# The vette robs you of coins you found here instead of a heart; beating it gives them back.
	pair = put.call("vette", 12.5, -1)
	pf = pair[0]
	var vette: PlatformEnemy = pair[1]
	for i in 3:
		pf.items.append({"pos": Vector2(-9.0, -9.0), "kind": "coin", "node": Node3D.new(), "taken": true})
	hearts = pf.hearts
	pf.coins = 3
	vette.pos = Vector2(pf.pos.x + 0.3, 1.0)
	pf.step(DT, {})
	_check(vette.loot == 3 and vette.state == "flee" and pf.coins == 0 and pf.hearts == hearts, "the vette steals coins and runs off")
	vette.take_hit(pf.pos.x, false)
	pf.pos = Vector2(vette.pos.x - 0.8, 1.0)
	vette.alive = true
	vette.hp = 1
	vette.dying = -1.0
	vette.state = "rest"
	vette.timer = 1.0
	vette.vel = Vector2.ZERO
	pf._hurt = 0.0
	pf._stun = 0.0
	pf.step(DT, {"action_pressed": true})
	for i in 14:
		pf.step(DT, {})
	_check(not vette.alive and pf.coins == 3, "beating it gets them back")
	for item in pf.items:
		item.node.free()
	pf.queue_free()
	# They take turns: with one in its windup the other holds off.
	pair = put.call("viking", 9.8, -1)
	pf = pair[0]
	var other := PlatformEnemy.new("draug", Vector2(7.2, 1.0), 1, EnemyArt.build("draug"))
	pf.add_child(other.node)
	pf.enemies.append(other)
	var both := false
	var each := {}
	for i in 600:
		pf.hearts = 9
		pf.pos = Vector2(8.5, 1.0)
		pf.step(DT, {})
		var a: PlatformEnemy = pf.enemies[0]
		both = both or (a.attacking() and other.attacking())
		if a.attacking():
			each["viking"] = true
		if other.attacking():
			each["draug"] = true
	_check(not both and each.size() == 2, "two enemies take turns attacking")
	pf.queue_free()


## Checks a level can be played through, roughly: places you can stand,
## walked, jumped (3 across, 2 up) or climbed between, gates opening once
## their lever is in reach, crates as steps along their floor. Returns "" or
## what cannot be reached.
## The moves of the 2D sections beyond walking and jumping: the double jump,
## the hang at the top, the fast fall, wall slides and wall jumps, crouching
## (under low gaps and bolts), heavy crates, pressure plates and drawbridges,
## stomps and the shield shove, smooth ladder grabs and the levels' hints.
func _test_moves(make: Callable, tu: GameTuning) -> void:
	var open := """
		#..........................#
		#..........................#
		#..........................#
		#..........................#
		#..........................#
		#..........................#
		#.S........................#
		############################
	"""
	# The double jump: higher than one jump, and only once in the air.
	var pf: PlatformSection = make.call(open)
	pf.step(DT, {"jump": true, "jump_pressed": true})
	var top := 0.0
	var pressed := 0
	for i in 120:
		var press := pf.vel.y < 1.0 and pressed < 3 and not pf.on_floor
		if press:
			pressed += 1
		pf.step(DT, {"jump": true, "jump_pressed": press})
		top = maxf(top, pf.pos.y - 1.0)
	_check(top > tu.pf_jump_height + tu.pf_double_jump_height * 0.8 and pf.double_jumps == 1 and pf.on_floor,
		"the double jump goes higher (%.2f m) and only once in the air (%d)" % [top, pf.double_jumps])
	# The hang at the top: holding jump keeps you near the apex for longer.
	var hang := func(hold: bool) -> int:
		var q: PlatformSection = make.call(open)
		q.step(DT, {"jump": true, "jump_pressed": true})
		var near := 0
		for i in 90:
			q.step(DT, {"jump": hold or q.vel.y > 0.0})
			if absf(q.vel.y) < tu.pf_apex_band and not q.on_floor:
				near += 1
		q.queue_free()
		return near
	_check(hang.call(true) > hang.call(false), "holding jump hangs a moment at the top")
	# The fast fall: holding down falls faster.
	var fall := func(down: bool) -> float:
		var q: PlatformSection = make.call(open)
		q.pos.y = 6.5
		q.on_floor = false
		var fastest := 0.0
		for i in 30:
			q.step(DT, {"down": down})
			fastest = minf(fastest, q.vel.y)
		q.queue_free()
		return fastest
	_check(fall.call(true) < fall.call(false) - 2.0, "holding down in the air falls faster")
	pf.queue_free()

	# Wall slide and wall jump: up a shaft by kicking from wall to wall.
	var shaft := """
		.........#.....
		.........#.....
		.....#...#.....
		.....#...#.....
		.....#...#.....
		.....#...#.....
		.....#...#.....
		.....#...#.....
		.....#...#.....
		.....#...#.....
		.....#...#####.
		......S........
		###############
	"""
	pf = make.call(shaft)
	pf.pos = Vector2(6.5, 1.0)
	pf.step(DT, {"right": true, "jump": true, "jump_pressed": true})
	var slid := false
	var slowest := -99.0
	for i in 60:
		pf.step(DT, {"right": true, "jump": true})
		if pf.wall_dir == 1:
			slid = true
			slowest = maxf(slowest, -pf.vel.y) if pf.vel.y < 0.0 else slowest
	_check(slid and slowest <= tu.pf_wall_slide_speed + 0.01, "pressing into a wall in the air slides down it slowly")
	# Up the shaft: hold towards a wall, jump when on it, then the other way.
	pf.pos = Vector2(7.5, 1.0)
	pf.vel = Vector2.ZERO
	var hold := 1
	var best := 0.0
	for i in 600:
		var jump_now := pf.wall_dir != 0 and pf.vel.y < 0.0
		if jump_now:
			hold = -pf.wall_dir
		pf.step(DT, {"right": hold > 0, "left": hold < 0, "jump": true, "jump_pressed": jump_now or (pf.on_floor and i % 20 == 0)})
		best = maxf(best, pf.pos.y)
	_check(pf.wall_jumps >= 3 and best > 9.0, "wall jumps climb a shaft (%d jumps, up to %.1f m)" % [pf.wall_jumps, best])
	pf.queue_free()

	# Crouching: lower, slower, through a crawl space, and not up under its roof.
	var tunnel := """
		...........
		...........
		......###..
		.S.........
		###########
	"""
	pf = make.call(tunnel)
	for i in 60:
		pf.step(DT, {"right": true})
	_check(pf.pos.x < 6.0, "standing, you cannot walk into a crawl space")
	var speed := 0.0
	for i in 60:
		pf.step(DT, {"right": true, "down": true})
		speed = maxf(speed, absf(pf.vel.x))
	_check(pf.crouching and pf._box().size.y < 1.0 and speed <= tu.pf_crouch_speed + 0.01 and pf.pos.x > 6.2,
		"down crouches: lower and slower, into the crawl space")
	pf.step(DT, {})
	_check(pf.crouching, "no standing up under a low roof")
	for i in 90:
		pf.step(DT, {"right": true})
	pf.step(DT, {})
	_check(not pf.crouching and pf.pos.x > 9.0, "out of it, up again")
	pf.queue_free()
	# A rune bolt at chest height flies over a crouching player.
	var bolt := func(crouch: bool) -> int:
		var q: PlatformSection = make.call(open)
		for i in 3:
			q.step(DT, {"down": crouch})
		q.cast_bolt(q.pos + Vector2(4.0, 1.25), Vector2(-4.5, 0.0))
		for i in 90:
			q.step(DT, {"down": crouch})
		var h := q.hearts
		q.queue_free()
		return h
	_check(bolt.call(true) == tu.pf_hearts and bolt.call(false) == tu.pf_hearts - 1, "duck under a rune bolt")

	# A crate is heavy: it gets going slowly.
	var crate_map := """
		...............
		.S.C...........
		###############
	"""
	pf = make.call(crate_map)
	pf.pos = Vector2(2.6, 1.0)
	var start: float = pf.crates[0].pos.x
	for i in 6:
		pf.step(DT, {"right": true})
	var early: float = pf.crates[0].pos.x - start
	for i in 60:
		pf.step(DT, {"right": true})
	_check(pf.pushing and early < 0.1 and pf.crates[0].pos.x - start > 1.0 and pf._anim_state() == "push",
		"crates get going slowly (%.2f m at first), with a push pose" % early)
	pf.queue_free()

	# Pressure plates: a crate on one holds its gate open; with nothing on it
	# the gate comes down again (but not on someone standing in it).
	var plate_map := """
		#...........#....#
		#...........#....#
		#.S.C.._....G..X.#
		##################
	"""
	pf = make.call(plate_map)
	_check(pf.level.solid(12, 1), "a plate's gate starts shut")
	pf.pos = Vector2(7.5, 1.0)
	pf.step(DT, {})
	_check(not pf.level.solid(12, 1) and pf.plates[0].down, "standing on the plate opens the gate")
	pf.pos = Vector2(9.5, 1.0)
	pf.step(DT, {})
	_check(pf.level.solid(12, 1), "off the plate, the gate shuts")
	pf.pos = Vector2(7.5, 1.0)
	pf.step(DT, {})
	pf.pos = Vector2(12.5, 1.0)
	pf.step(DT, {})
	_check(not pf.level.solid(12, 1), "the gate does not come down on you")
	pf.pos = Vector2(3.0, 1.0)
	for i in 150:
		pf.step(DT, {"right": true})
		if pf.plates[0].down:
			break
	_check(pf.plates[0].down and not pf.level.solid(12, 1), "a crate pushed onto the plate holds the gate open")
	pf.queue_free()
	# A drawbridge: there to stand on only while its plate is held.
	var bridge_map := """
		...............
		.S.C..~.....X..
		#######EEEE####
		#######....####
	"""
	pf = make.call(bridge_map)
	_check(not pf.level.one_way(8, 1), "a drawbridge starts up")
	var result := ""
	pf.pos = Vector2(2.6, 2.0)
	for i in 200:
		pf.step(DT, {"right": true})
		if pf.plates[0].down:
			break
	# (Pushed on past the plate, it would fall with the bridge: over it instead.)
	pf.step(DT, {"jump": true, "jump_pressed": true})
	for i in 400:
		result = pf.step(DT, {"right": true, "jump": true})
		if result != "":
			break
	_check(result == "exit" and pf.level.one_way(8, 1) and pf.hearts == tu.pf_hearts,
		"the crate on the plate lowers the bridge, and over it")
	pf.queue_free()

	# Stomping: onto a reeling wolf too, bouncing higher with jump held.
	var arena := """
		.............................
		.............................
		.............................
		.............................
		.S.........w.................
		#############################
	"""
	var bounce := func(held: bool) -> float:
		var q: PlatformSection = make.call(arena)
		var e: PlatformEnemy = q.enemies[0]
		e.hp = 5
		e.stagger(2.0)
		q.pos = Vector2(e.pos.x, e.pos.y + 1.4)
		q.on_floor = false
		q.vel = Vector2(0.0, -2.0)
		var hp := e.hp
		var high := 0.0
		for i in 60:
			q.step(DT, {"jump": held})
			high = maxf(high, q.pos.y)
		var ok := e.hp < hp and e.state == "stagger"
		q.queue_free()
		return high if ok else -1.0
	var low_bounce: float = bounce.call(false)
	var high_bounce: float = bounce.call(true)
	_check(low_bounce > 0.0 and high_bounce > low_bounce + 0.8,
		"stomping a reeling wolf hurts and stuns it; holding jump bounces higher (%.1f / %.1f m)" % [low_bounce, high_bounce])

	# The shield shove throws an enemy back, over an edge into the deep.
	var ledge := """
		................
		................
		.S.....w........
		#########.......
		#########.......
	"""
	pf = make.call(ledge)
	var wolf: PlatformEnemy = pf.enemies[0]
	pf.pos = Vector2(wolf.pos.x - 1.0, 2.0)
	pf.facing = 1
	wolf.dir = -1
	pf.step(DT, {"block": true})
	pf.step(DT, {"block": true, "action_pressed": true})
	for i in 150:
		pf.step(DT, {"block": true})
	_check(pf.shoves == 1 and (wolf.gone or wolf.pos.y < 0.0) and pf.hearts == tu.pf_hearts,
		"a shield shove throws a wolf over the edge")
	pf.queue_free()

	# Ladders: grabbed off the middle, you slide onto it rather than snap.
	var ladder := """
		..H......
		..H......
		..H......
		.SH......
		#########
	"""
	pf = make.call(ladder)
	pf.pos = Vector2(2.85, 1.0)
	pf.step(DT, {"up": true})
	pf.step(DT, {"up": true})
	var first := pf.pos.x
	for i in 20:
		pf.step(DT, {"up": true})
	_check(pf.climbing and first > 2.55 and absf(pf.pos.x - 2.5) < 0.01, "a ladder grabbed off its middle: onto it smoothly")
	pf.queue_free()

	# Hints: shown (once) when you come by.
	pf = make.call("", {"name": "hint", "theme": "longhouse", "hints": ["Hei"], "map": """
		..........
		.S...1..X.
		##########
	"""})
	var hints := 0
	for i in 120:
		pf.step(DT, {"right": true})
		if pf.hint != "":
			hints += 1
			pf.hint = ""
	_check(hints == 1, "a level's hint shows once as you come by")
	pf.queue_free()
	# Every hint marked in a level has its text.
	for data: Dictionary in Levels.ALL:
		var level := PlatformLevel.parse(data)
		var marks := 0
		for n in range(1, 10):
			marks = maxi(marks, n if not level.find(str(n)).is_empty() else 0)
		_check(marks == level.hints.size(), "%s: every hint has its text (%d)" % [level.name, marks])


func _unreachable(level: PlatformLevel) -> String:
	# Where the player can get to, roughly: walking, jumps (with the double
	# jump: up to 3 cells up, 4 to 5 across), ladders and ropes, crawl spaces
	# (crouched, 1 cell high), wall-jump shafts (a wall to slide on and another
	# within 4 cells to kick off to), crates as steps, levers, and pressure
	# plates held down by a crate (or right beside their gate), which open
	# gates and lower drawbridges.
	var lever_gate := {"p": "G", "q": "K"}
	var climb := func(x: int, y: int) -> bool: return level.ladder(x, y) or level.rope(x, y)
	var free := func(x: int, y: int) -> bool: return not level.solid(x, y) and x >= 0 and x < level.width
	var floor_at := func(x: int, y: int) -> bool: return level.solid(x, y - 1) or level.one_way(x, y - 1)
	var shaft := func(x: int, y: int) -> bool:
		if not free.call(x, y) or not free.call(x, y + 1):
			return false
		for side: int in [-1, 1]:
			if level.solid(x + side, y) and level.solid(x + side, y + 1):
				for k in range(2, 6):
					if level.solid(x - side * k, y):
						return true
		return false
	var reached := {}
	while true:
		# Where the crates can be pushed along their floors (and stood on).
		var crate_at := {}
		for c in level.find("C"):
			for dir: int in [-1, 1]:
				var x := c.x
				while free.call(x, c.y) and floor_at.call(x, c.y):
					crate_at[Vector2i(x, c.y)] = true
					x += dir
		var stand := func(x: int, y: int) -> bool:
			return free.call(x, y) and free.call(x, y + 1) and (crate_at.has(Vector2i(x, y - 1)) or floor_at.call(x, y))
		var low := func(x: int, y: int) -> bool: return free.call(x, y) and floor_at.call(x, y)
		reached = {}
		var todo: Array[Vector2i] = [level.first("S")]
		reached[todo[0]] = true
		while not todo.is_empty():
			var at: Vector2i = todo.pop_back()
			var next: Array[Vector2i] = []
			if climb.call(at.x, at.y) or shaft.call(at.x, at.y):
				next.append(at + Vector2i(0, -1))
				next.append(at + Vector2i(0, 1))
			if climb.call(at.x, at.y - 1):
				next.append(at + Vector2i(0, -1))
			if low.call(at.x, at.y):
				next.append(at + Vector2i(-1, 0))
				next.append(at + Vector2i(1, 0))
			var on_rope := level.rope(at.x, at.y)
			if free.call(at.x, at.y + 1):
				for dx in range(-5, 6):
					for dy in range(-12, 4):
						var to := at + Vector2i(dx, dy)
						var ok: bool = stand.call(to.x, to.y)
						var grab: bool = (climb.call(to.x, to.y) or shaft.call(to.x, to.y)) and absi(dx) <= 4 and dy <= 3
						if not ok and not grab:
							continue
						if ok and (absi(dx) > (5 if dy <= 0 else 4) or dy > (2 if on_rope else 3)):
							continue
						# A clear way at the top of the arc.
						var high := maxi(at.y, to.y)
						var clear := true
						for x in range(mini(at.x, to.x), maxi(at.x, to.x) + 1):
							if not free.call(x, high) or not free.call(x, high + 1):
								clear = false
						if clear:
							next.append(to)
			for n in next:
				if not reached.has(n) and n.y >= 0 and n.y < level.height and free.call(n.x, n.y) 						and (stand.call(n.x, n.y) or low.call(n.x, n.y) or climb.call(n.x, n.y) or shaft.call(n.x, n.y)):
					reached[n] = true
					todo.append(n)
		var opened := false
		for c: String in lever_gate:
			for l in level.find(c):
				if reached.has(l) and not level.open_gates.get(lever_gate[c], false):
					level.open_gates[lever_gate[c]] = true
					opened = true
		for pair: Array in [["_", "G"], ["~", "K"]]:
			for p in level.find(pair[0]):
				if level.open_gates.get(pair[1], false):
					continue
				var beside := false
				for g in level.find(pair[1]):
					beside = beside or (absi(g.x - p.x) <= 1 and g.y == p.y)
				if crate_at.has(p) or (reached.has(p) and beside):
					level.open_gates[pair[1]] = true
					opened = true
		if not opened:
			break
	var missing: Array[String] = []
	if not reached.has(level.first("X")):
		missing.append("exit")
	for r in level.find("r"):
		var got := false
		for dy in 4:
			for dx in range(-1, 2):
				got = got or reached.has(r + Vector2i(dx, -dy))
		if not got:
			missing.append("rune %s" % r)
	level.open_gates = {}
	return "" if missing.is_empty() else str(missing)


## Waits in the side street, comes out, and is in its lane in good time.
func _test_side_entry(kind: String) -> void:
	var entering := func(_c: Chunk, o: Dictionary) -> bool: return o.enter != 0
	var found := _obstacle_game(kind, entering)
	var game: Node = found[0]
	var o: Dictionary = found[1]
	_check(not o.is_empty(), "some %ss come from a side street" % kind)
	if o.is_empty():
		game.free()
		return
	var off_road := absf(o.x) > 3.75 * 1.5
	var still_waiting := true
	var settled_at := -1.0
	var fastest := 0.0
	var last_step := 0.0
	while game.run.distance < o.s:
		var before: float = o.x
		game.step(DT)
		var seconds: float = (o.s - game.run.distance) / game.run.speed()
		if seconds > 3.5 and o.x != o.from_x:
			still_waiting = false
		var moved := absf(o.x - before)
		fastest = maxf(fastest, moved)
		if settled_at < 0.0 and moved > 0.0:
			last_step = moved
		if settled_at < 0.0 and o.x == o.target_x:
			settled_at = seconds
	_check(off_road and still_waiting, "%s waits in the side street (x %.1f)" % [kind, o.from_x])
	_check(settled_at >= ObstacleTypes.ENTER_DONE - 0.05,
		"%s is in its lane %.2f s before the player" % [kind, settled_at])
	_check(fastest > 0.0 and last_step < fastest * 0.35,
		"%s slows down before it stops (last step %.3f m, fastest %.3f m)" % [kind, last_step, fastest])
	game.free()


var _seed := 0


## Every game in the test gets its own fixed seed, so a failure can be repeated.
## A high route in the middle lane walls the outer lanes off from each other,
## so nothing beside it may need a lane change (no crates or wall carts).
func _test_middle_high_route() -> void:
	var game: Node = _new_game("split")
	game.run.invincible = true
	var splits := 0
	var bad: Array[String] = []
	var seen := {}
	for i in 60 * 120:
		game.step(DT)
		for chunk: Chunk in game.track.chunks:
			var key := "%d" % chunk.start_s
			if chunk.kind != "split" or chunk.high_lane != 0 or seen.has(key):
				continue
			seen[key] = true
			splits += 1
			for o in chunk.obstacles:
				var offset: float = o.s - chunk.start_s
				if ["crates", "wall_cart"].has(o.kind) and offset > Chunk.HIGH_FROM - 4.0 and offset < Chunk.HIGH_TO + 2.0:
					bad.append("%s@%.0f" % [o.kind, offset])
	_check(splits > 0 and bad.is_empty(),
		"beside a middle high route only jump, slide or climb obstacles (%d routes, %s)" % [splits, bad])
	game.free()


## The chapter map: where a run starts, what opens a chapter, and that it is kept.
func _test_chapters() -> void:
	Settings.persist = false
	Settings.chapters_open = []
	Settings.chapter = "fjord"
	var fjord := Chapters.envs("fjord")
	var starts := {}
	for i in 6:
		var game: Node = _new_game()
		starts[game.track.env_at(0.0)] = true
		game.free()
	_check(starts.keys().all(func(env: String) -> bool: return env in fjord),
		"runs start in Fjordlandet by default (%s)" % [starts.keys()])
	_check(Chapters.is_open("fjord") and not Chapters.is_open("forest"), "only the first chapter is open at first")
	Settings.chapter = "forest"
	_check(Chapters.start() == "fjord", "a locked chapter cannot be started in")
	for id: String in ["snow", "heath", "valhall"]:
		Settings.chapters_open.append(id)
		_check(not Chapters.built(id) and not Chapters.is_open(id), "%s is not made yet: it stays locked" % id)
	Settings.chapters_open = []
	Settings.chapter = "fjord"

	# Reaching the forest in a run opens its chapter.
	var game: Node = _new_game()
	var s := 0.0
	while game.track.env_at(s) != "forest" and s < 20000.0:
		s += 20.0
	_check(game.track.env_at(s) == "forest", "the forest comes up in the run (at %d m)" % s)
	game._note_env()
	_check(not Chapters.is_open("forest"), "the forest is not open before the run gets there")
	game.run.distance = s
	game._note_env()
	_check(Chapters.is_open("forest"), "reaching the forest opens its chapter")
	game.free()

	# What is open, and the chapter chosen, are kept on the device.
	var real := Settings.file_path
	Settings.file_path = "user://test_settings.cfg"
	Settings.persist = true
	Settings.chapter = "forest"
	Settings.graphics = Graphics.LOW
	Settings.save()
	Settings.chapters_open = []
	Settings.chapter = "fjord"
	Settings.graphics = Graphics.MEDIUM
	Settings._loaded = false
	Settings.load_all()
	_check(Chapters.is_open("forest") and Settings.chapter == "forest", "open chapters and the chosen one are saved and loaded")
	_check(Settings.graphics == Graphics.LOW, "the graphics level is saved and loaded")
	Settings.persist = false
	DirAccess.remove_absolute(ProjectSettings.globalize_path(Settings.file_path))
	Settings.file_path = real
	Settings.graphics = Graphics.MEDIUM

	# A run started in the forest: the forest first, everything else as usual.
	for i in 3:
		game = _new_game()
		_check(game.track.env_at(0.0) == "forest" and game.run.distance == 0.0
			and is_equal_approx(game.run.speed(), game.tuning.start_speed),
			"a run chosen to start in the forest starts there, at the usual speed")
		var next := 0.0
		while game.track.env_at(next) == "forest":
			next += 20.0
		_check(next < 400.0, "and goes on into the usual run after it (%s at %d m)" % [game.track.env_at(next), next])
		for step in 120:
			game.step(DT)
		_check(game.run.distance > 5.0 and not game.run.over, "and runs")
		game.free()
	Settings.chapters_open = []
	Settings.chapter = "fjord"

	# From the start menu: SPILL opens the map, START there begins the run.
	game = _new_game()
	game.state = "menu"
	game.menus.show_start()
	var start_buttons: Array = game.menus._list.find_children("*", "Button", true, false)
	start_buttons[0].pressed.emit()
	_check(start_buttons[0].text == "SPILL" and game.menus.screen == "chapters", "SPILL opens the chapter map")
	game.menus._map.chosen.emit("forest")
	_check(game.state == "menu", "a locked chapter does not start a run")
	game.menus._map.chosen.emit(Chapters.FIRST)
	_check(game.state == "running" and game.menus.screen == "", "START on the map begins the run")
	game.free()


## The GRAFIKK setting changes what is drawn, and what stands beside the path.
func _test_graphics() -> void:
	var game: Node = _new_game()
	var view: Viewport = game.get_viewport()
	var sun: DirectionalLight3D = game._sun
	Settings.graphics = Graphics.LOW
	game.menus.graphics_changed.emit()
	_check(view.msaa_3d == Viewport.MSAA_DISABLED and is_equal_approx(view.scaling_3d_scale, 0.75)
		and not sun.shadow_enabled and Graphics.clutter < 0.6 and Graphics.fauna < 1.0 and not game._env.glow_enabled,
		"Lav: no MSAA, no shadows, smaller picture, less beside the path")
	Settings.graphics = Graphics.HIGH
	game.menus.graphics_changed.emit()
	_check(view.msaa_3d == Viewport.MSAA_4X and view.scaling_3d_scale == 1.0 and sun.shadow_enabled
		and sun.directional_shadow_max_distance > 50.0, "Høy: MSAA 4x, long shadows, full size")
	Settings.graphics = Graphics.MEDIUM
	game.menus.graphics_changed.emit()
	_check(view.msaa_3d == Viewport.MSAA_2X and view.scaling_3d_scale == 1.0 and sun.shadow_enabled
		and is_equal_approx(sun.directional_shadow_max_distance, 35.0) and Graphics.clutter == 1.0,
		"Middels: MSAA 2x, shadows to 35 m, full size, everything beside the path")
	# Lav still builds a road to run on.
	Settings.graphics = Graphics.LOW
	game.free()
	game = _new_game()
	game.run.invincible = true
	for i in 60 * 20:
		game.step(DT)
	_check(game.run.distance > 150.0, "a run on Lav goes on (%d m)" % game.run.distance)
	game.free()
	Settings.graphics = Graphics.MEDIUM
	Graphics.apply(root)
	_test_background_life()


## The 2D sections' backgrounds have life in them (things that move by
## themselves, in the bands drawn anyway: no more meshes), and none on Lav.
func _test_background_life() -> void:
	for index in Levels.ALL.size():
		var level := PlatformLevel.parse(Levels.ALL[index])
		var counts := []
		for life: bool in [true, false]:
			Graphics.life = life
			var root3 := Node3D.new()
			PlatformArt.build_level(root3, level)
			var meshes := 0
			var moving := 0
			var quads := 0
			for node in root3.get_children():
				if node is MeshInstance3D and node.name.begins_with("Paint"):
					meshes += 1
					var arrays: Array = node.mesh.surface_get_arrays(0)
					quads += arrays[Mesh.ARRAY_VERTEX].size() / 6
					var one = arrays[Mesh.ARRAY_CUSTOM1]
					if one is PackedFloat32Array:
						for i in range(0, one.size(), 24):
							if one[i + 2] > 0.0 or arrays[Mesh.ARRAY_CUSTOM2][i] != 0.0 or arrays[Mesh.ARRAY_CUSTOM2][i + 3] > 1.0:
								moving += 1
			counts.append([meshes, moving, quads])
			root3.free()
		_check(counts[0][1] >= 20, "%s: things move in the background (%d quads)" % [level.name, counts[0][1]])
		_check(counts[1][1] == 0 and counts[1][2] < counts[0][2], "%s: none of it on Lav (%d of %d quads)" % [
			level.name, counts[1][2], counts[0][2]])
		_check(counts[0][0] == counts[1][0] and counts[0][0] <= 8, "%s: life costs no draw calls (%d meshes)" % [
			level.name, counts[0][0]])
	Graphics.life = true


## The menus in the glass look: what they hold, upright and lying, and that
## the world is not drawn behind the start menu.
func _test_menus() -> void:
	for f: Font in [UiTheme.font(), UiTheme.black()]:
		var all := true
		for c in "æøåÆØÅ–…%":
			all = all and f.has_char(c.unicode_at(0))
		_check(all, "the menu font has æ, ø, å and the signs the menus use")
	_check(FileAccess.file_exists("res://fonts/Nunito-OFL.txt"), "the font's licence lies beside it")
	var game: Node = _new_game()
	var menus: Menus = game.menus
	var texts := func() -> Array:
		return menus._list.find_children("*", "Button", true, false).map(func(b: Button) -> String: return b.text)
	Settings.total_coins = 60
	for size: Vector2i in [Vector2i(1280, 720), Vector2i(720, 1280)]:
		root.content_scale_size = size
		root.size = size
		game.state = "menu"
		menus.show_start()
		_check(menus.screen == "start" and texts.call() == ["SPILL", "Oppgraderinger", "Kontroller", "Innstillinger"],
			"the start menu has SPILL and its three tiles at %s (%s)" % [size, texts.call()])
		_check(menus._art.visible and not menus._blur.visible, "and lies on the key art")
		menus.show_shop(menus.show_start)
		_check(menus.screen == "shop" and texts.call() == ["Kjøp: 300 mynter", "Kjøp: 500 mynter", "TILBAKE"],
			"the shop offers both upgrades (%s)" % [texts.call()])
		var buys: Array = menus._list.find_children("*", "Button", true, false)
		_check(buys[0].disabled and buys[1].disabled, "and what costs too much cannot be bought")
		menus.go_back()
		_check(menus.screen == "start", "back from the shop is the start menu")
		menus.show_settings(menus.show_start)
		_check(menus._list.find_children("*", "Range", true, false).size() == 3
			and menus._list.find_children("*", "BaseButton", true, false).size() == 4,
			"the settings have three sliders, two switches and two buttons")
		menus.show_chapters()
		var marks: Dictionary = menus._map._marks
		var inside := true
		for id: String in marks:
			var at: Vector2 = marks[id]
			inside = inside and Rect2(Vector2.ZERO, menus._map.get_viewport_rect().size).grow(-40.0).has_point(at)
		_check(marks.size() == Chapters.LIST.size() and inside, "every chapter has its mark on the map, on the screen")
		menus.show_over(false, 2210, 31, true, 400, 60)
		var over: Array = menus._list.find_children("*", "Button", true, false)
		_check(over[0].disabled and over[0].text == "Fortsett: 400 mynter (du har 60)" and over[1].text == "Spill igjen",
			"game over without the coins: continue is grey (%s)" % [texts.call()])
		menus.show_over(true, 1234, 87, false, 100, 760)
		over = menus._list.find_children("*", "Button", true, false)
		_check(not over[0].disabled and over[0].text == "Fortsett: 100 mynter", "and can be paid when there are coins")
	# The world behind the key art is not drawn, once its shaders have had their frames.
	game.state = "menu"
	menus._frames = Menus.WARM_FRAMES
	menus.show_start()
	_check(root.disable_3d, "the 3D world is not drawn behind the start menu")
	menus.show_settings(menus.show_start)
	_check(root.disable_3d, "nor behind a screen opened from it")
	menus.show_pause()
	_check(not root.disable_3d, "but it is drawn behind the pause menu")
	menus.show_start()
	menus.hide_all()
	_check(not root.disable_3d, "and when the menus are gone")
	menus.show_start()
	game.free()
	_check(not root.disable_3d, "and for the next game")
	root.content_scale_size = Vector2i(1280, 720)
	Settings.total_coins = 0


## The small trolls' gags (TrollGags) and the trolls' dust are looks only:
## the same run with a gag in every chase and with none is the same run, tick
## for tick (distance, runes, the player, the troll's timer, every chunk and
## obstacle); the small trolls keep to the edges of the road, are gone in the
## 2D sections and stand still while the game is paused.
func _test_troll_gags() -> void:
	var at := _seed * 7919 + int(OS.get_environment("TEST_SEED")) + 31
	var games: Array[Node] = []
	for with_gags: bool in [true, false]:
		seed(at)
		var game: Node = load("res://scenes/main.tscn").instantiate()
		# Plain road (bends, ramps, obstacles of every kind), where a gag finds room.
		game.track.forced_kind = "straight"
		root.add_child(game)
		game.set_physics_process(false)
		game.run.invincible = true
		game.gags.always = with_gags
		game.gags.chance = 0.0
		games.append(game)
	var a: Node = games[0]
	var b: Node = games[1]
	_check(not a.gags.active() and a.gags.minions.is_empty(), "troll gags: no small trolls before a chase")
	var differ := ""
	var most := 0
	var dusty := 0
	var too_near := ""
	var hidden_for := {}
	var in_room := ""
	var kinds := {}
	var paused_ok := true
	var paused_tested := false
	var roomed := false
	for i in 60 * 150:
		var t := i / 60.0
		for game: Node in games:
			# A stumble every 14 s (the troll's timer, as a hit sets it), a lane change every 2.3 s.
			if i % 840 == 300:
				game.run.troll_left = game.tuning.troll_window
				game.gags.forced_kind = TrollGags.KINDS[(i / 840) % TrollGags.KINDS.size()]
			if i % 138 == 0:
				game.player.try_action("left" if (i / 138) % 4 < 2 else "right")
			game.step(DT)
			if game._room != null and game._room_phase == "play" and game._room_t > 2.0:
				game._room.pos = Vector2(game._room.exit_cell.x + 0.5, game._room.exit_cell.y)
		if a.gags.kind != "":
			kinds[a.gags.kind] = true
		most = maxi(most, a.gags.minions.size())
		dusty = maxi(dusty, a.gags.dust.alive)
		for m: TrollGags.Minion in a.gags.minions:
			if absf(m.x) < TrollGags.SHOULDER - 0.01 and too_near == "":
				too_near = "%.2f m from the middle at %.1f s" % [m.x, t]
			# (Hidden: behind the same small troll for a third of a second or more, not a glimpse as it runs past.)
			var hides := _hides_lane(a, m)
			var key := "%d %s" % [m.get_instance_id(), hides.get_slice(" hides ", 1)]
			hidden_for[key] = hidden_for.get(key, 0) + 1 if hides != "" else 0
			if hides != "" and hidden_for[key] >= 20 and too_near == "":
				too_near = "%s for %d ticks at %.1f s (seed %d)" % [hides, hidden_for[key], t, at]
		roomed = roomed or a.in_room()
		# (While the camera turns in and out, the big troll's dust may still be settling on the road.)
		if a.in_room() and (a.gags.active() or a.gags._sign != null or a._room_phase == "play" and a.gags.dust.alive > 0) and in_room == "":
			in_room = "at %.1f s" % t
		var sa := _run_snapshot(a)
		var sb := _run_snapshot(b)
		if sa != sb and differ == "":
			differ = "at %.1f s: %s / %s" % [t, str(sa).left(300), str(sb).left(300)]
		# Into a 2D section in the middle of a gag (both runs).
		if paused_tested and not roomed and a.gags.minions.size() >= 2 and a.state == "running" and not a.in_room():
			for game: Node in games:
				game.enter_room(0)
		# Paused in the middle of a gag: nothing of it moves.
		if a.gags.minions.size() >= 2 and not paused_tested and i % 97 == 0 and not a.in_room() and a.state == "running":
			var m: TrollGags.Minion = a.gags.minions[0]
			paused_tested = true
			var before := [m.actor.transform, m.state, m.t, a.gags.dust.alive]
			# (b the same way, so the two runs stay in step.)
			for game: Node in games:
				game.pause()
				for k in 20:
					game.step(DT)
			paused_ok = [m.actor.transform, m.state, m.t, a.gags.dust.alive] == before
			for game: Node in games:
				game.resume()
				while game.state == "countdown":
					game.step(DT)
	_check(paused_tested and paused_ok, "troll gags: a pause stops the small trolls and the dust")
	_check(differ == "", "troll gags change nothing in the run %s" % differ)
	_check(a.gags.played >= 2 and most >= 2 and kinds.size() >= 2,
		"troll gags play in the chases (%d gags, kinds %s, up to %d small trolls)" % [a.gags.played, kinds.keys(), most])
	_check(b.gags.played == 0 and b.gags.minions.is_empty(), "no gags when they are not drawn")
	_check(dusty > 0 and dusty <= TrollDust.COUNT, "the trolls kick up dust (up to %d bits)" % dusty)
	_check(too_near == "", "the small trolls keep to the edge of the road %s" % too_near)
	_check(roomed and in_room == "", "nothing of the gags shows in a 2D section %s" % in_room)
	for game: Node in games:
		game.free()
	# Left to chance, a gag is a surprise: never in the first chase, and not in every one.
	var gags := TrollGags.new()
	var wanted := 0
	var first := false
	for n in 200:
		gags._want = 0.0
		gags.chase_started()
		if gags._want > 0.0:
			wanted += 1
			first = first or n == 0
	gags.free()
	_check(not first and wanted > 20 and wanted < 140, "gags come now and then (%d of 200 chases)" % wanted)
	# Caught in the middle of a gag: the big troll has you, the small ones make off.
	var game: Node = _new_game("straight")
	game.gags.always = true
	game.run.invincible = true
	for i in 60 * 3:
		game.step(DT)
	game.run.troll_left = game.tuning.troll_window
	var ticks := 0
	while game.gags.minions.size() < 2 and ticks < 60 * 20:
		game.step(DT)
		ticks += 1
	game.run.invincible = false
	game.run.grace_left = 0.0
	game.run.troll_left = maxf(game.run.troll_left, 1.0)
	game.run.hit(false)
	for i in 60 * 3:
		game.step(DT)
	var running: Array = game.gags.minions.filter(func(m: TrollGags.Minion) -> bool: return m.state == "run" and m.role != "flee" and m.role != "quit")
	_check(game.state == "over" and game.run.over and game._troll_mood == "caught" and running.is_empty(),
		"caught in a gag: game over, the troll grabs you, the small trolls run off (%s, %s, %d still on)" % [game.state, game._troll_mood, running.size()])
	game.free()


## What of the player's lane ahead small troll `m` stands in front of, as the camera sees it ("" for nothing).
func _hides_lane(game: Node, m: TrollGags.Minion) -> String:
	if not m.actor.visible or not m.actor.is_inside_tree():
		return ""
	var cam: Camera3D = game.camera
	var eye := cam.global_position
	# The small troll's outline on the screen: a box round its feet and its head.
	var basis: Basis = m.actor.global_basis.orthonormalized()
	var size: float = m.size * 2.5
	var rect := Rect2()
	var first := true
	for corner: Vector3 in [Vector3(-0.22, 0, -0.2), Vector3(0.22, 0, 0.2), Vector3(-0.22, 0.95, 0.2), Vector3(0.22, 0.95, -0.2)]:
		var p: Vector3 = m.actor.global_position + basis * (corner * size)
		if cam.is_position_behind(p):
			return ""
		var q := cam.unproject_position(p)
		rect = Rect2(q, Vector2.ZERO) if first else rect.expand(q)
		first = false
	var near: float = eye.distance_to(m.actor.global_position)
	# (Right by the camera it is at the edge of the picture, or out of it.)
	if (m.actor.global_position - eye).dot(-cam.global_basis.z) < 2.0:
		return ""
	for chunk: Chunk in game.track.nearby_chunks(game.run.distance + 20.0):
		for o: Dictionary in chunk.obstacles:
			var ahead: float = o.s - game.run.distance
			if ahead < 2.0 or ahead > 45.0 or absf(o.x - game.player.lateral) > 0.6 or not is_instance_valid(o.node):
				continue
			var at: Vector3 = (o.node as Node3D).global_transform * Vector3(0.0, 0.4, 0.0)
			if cam.is_position_behind(at) or eye.distance_to(at) < near:
				continue
			if rect.has_point(cam.unproject_position(at)):
				return "a small troll (%s, %s, x %.2f, %.1f m ahead) hides the %s %.0f m ahead in the player's lane (x %.2f, player %.2f)" % [
					m.role, m.state, m.x, m.s - game.run.distance, o.kind, ahead, o.x, game.player.lateral]
	return ""


## What the run is, to compare two of them.
func _run_snapshot(game: Node) -> Array:
	var out: Array = [snappedf(game.run.distance, 0.0001), game.run.coins, game.run.over, snappedf(game.run.troll_left, 0.0001),
		game.state, game.player.lane, snappedf(game.player.lateral, 0.0001), snappedf(game.player.height, 0.0001),
		game.in_room(), game.track.chunks.size()]
	for chunk: Chunk in game.track.chunks:
		out.append([chunk.kind, snappedf(chunk.start_s, 0.001), chunk.obstacles.size()])
		for o: Dictionary in chunk.obstacles:
			var where: Variant = (o.node as Node3D).position.snapped(Vector3.ONE * 0.001) if is_instance_valid(o.node) else null
			out.append([o.kind, snappedf(o.s, 0.001), snappedf(o.x, 0.001), where])
	return out


func _new_game(kind := "", obstacle := "") -> Node:
	_seed += 1
	seed(_seed * 7919 + int(OS.get_environment("TEST_SEED")))
	var game: Node = load("res://scenes/main.tscn").instantiate()
	# Set before the track is built, so it applies from the first chunk.
	game.track.forced_kind = kind
	game.track.forced_obstacle = obstacle
	root.add_child(game)
	game.set_physics_process(false)
	return game


func _check_track(game: Node) -> void:
	for chunk: Chunk in game.track.chunks:
		var rows := {}
		for o in chunk.obstacles:
			var key := Vector2(o.s, o.branch)
			rows[key] = rows.get(key, 0) + 1
		for s: Vector2 in rows:
			if rows[s] > (1 if chunk.kind == "bridge" else 2):
				_check(false, "row at %.1f blocks every lane" % s.x)


func _check(ok: bool, text: String) -> void:
	print(("ok   " if ok else "FAIL ") + text)
	if not ok:
		_failed += 1
