extends SceneTree
## Pictures and frame times of the change from the runner to a 2D section
## and back (needs a window, so not --headless). The game runs by itself at a
## fixed 60 ticks a second, one picture per tick, through a gate made at once:
##
##   godot --path . --fixed-fps 60 --disable-vsync --resolution 960x540 \
##       -s res://tools/transition_shots.gd -- <level index> <out dir> [tag] [every] [dead]
##
## Saves <out dir>/<tag>_in_NNN.png from just before the gate until the level
## is all there, and <tag>_out_NNN.png from the way out until the road is
## back: every `every` ticks (default 2; 0: no pictures, only the times,
## which the saving would spoil). `dead`: knocked out instead of the way out.
## Prints the longest and the mean frame of each stretch, and the largest
## move and turn of the camera between two ticks.

var _game: Node
var _out := "user://"
var _tag := "t"
var _every := 2
var _dead := false
var _ticks := 0
var _where := ""


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var args := OS.get_cmdline_user_args()
	var index := int(args[0]) if args.size() > 0 else 0
	_out = args[1] if args.size() > 1 else "user://"
	_tag = args[2] if args.size() > 2 else "t"
	_every = int(args[3]) if args.size() > 3 else 2
	_dead = args.size() > 4 and args[4] == "dead"
	Settings.persist = false
	Settings.skip_menu = true
	Settings.seen_platform = true
	Settings.next_level = index
	seed(7)
	var game: Node = load("res://scenes/main.tscn").instantiate()
	_game = game
	game.track.forced_kind = "straight"
	root.add_child(game)
	game.run.invincible = true
	game.state = "running"
	game.run.time = float(OS.get_environment("SHOT_RUN_TIME")) if OS.get_environment("SHOT_RUN_TIME") != "" else 60.0
	for i in 60:
		await _tick()
	game.track.spawn_gate_now(game.run.distance, game.run.speed())
	# To the gate's road, and into its lane.
	var gate := {}
	var build := _Span.new("the road up to the gate (its section is built meanwhile)")
	while gate.is_empty() or not gate.used:
		await _tick()
		build.frame()
		if gate.is_empty():
			for chunk: Chunk in game.track.chunks:
				if not chunk.gate.is_empty() and not chunk.gate.used:
					gate = chunk.gate
					break
		if not gate.is_empty():
			if game.player.lane != gate.lane and not game.player.is_changing_lane():
				game.player.try_action("left" if gate.lane < game.player.lane else "right")
			var left: float = (gate.s - game.run.distance) / game.run.speed()
			if left < 0.5:
				break
	_where = "in"
	build.report()
	# Through the gate, until the level is all there and a little longer.
	var span := _Span.new("in (level %d, %s)" % [index, Levels.at(index).theme])
	var n := 0
	var after := 0
	while after < 30:
		await _tick()
		span.frame(game)
		if game._room_phase == "play" and game._room_side >= 1.0:
			after += 1
		await _shot("in", n)
		n += 1
	span.report()
	game.hud._room.visible = false
	# A look round, then to the way out (or out of hearts).
	var room: PlatformSection = game._room
	for i in 60:
		Input.action_press("pf_right")
		await _tick()
	Input.action_release("pf_right")
	if _dead:
		game.run.invincible = false # so that the troll comes
		room.hearts = 1
		room._hurt = 0.0
		room._hurt_by(-1.0)
	else:
		room.pos = Vector2(room.exit_cell.x - 3.0, room.exit_cell.y)
		room.vel = Vector2.ZERO
		game._room_focus = game._focus_in_level(room.focus(), 0.0 if root.size.x > root.size.y else 1.0)
		for i in 30:
			await _tick()
		Input.action_press("pf_right")
	span = _Span.new("out (%s)" % ("knocked out" if _dead else "the way out"))
	n = 0
	after = 0
	var before := 18
	while after < 60:
		await _tick()
		if game._room_phase == "leave":
			Input.action_release("pf_right")
		if before > 0:
			before -= 1
		if game._room_phase == "leave" or before == 0:
			span.frame(game)
		if game._room_phase == "":
			after += 1
		await _shot("out", n)
		n += 1
	span.report()
	print("SHOT back on the road: lane %d, lateral %.2f, speed %.0f%% of full" % [game.player.lane, game.player.lateral,
		100.0 * game.run.speed() / game.run.base_speed()])
	quit()


## The next tick. (A window that is not in front pauses the game: not here.)
func _tick() -> void:
	await physics_frame
	_ticks += 1
	if OS.get_environment("SHOT_DEBUG") != "" and _ticks % 60 == 0:
		print("tick %d state %s s %.0f phase '%s' side %.2f %s" % [_ticks, _game.state, _game.run.distance, _game._room_phase, _game._room_side, _where])
	if _game.state != "running":
		_game.menus.hide_all()
		_game.state = "running"


func _shot(part: String, n: int) -> void:
	if _every <= 0 or n % _every != 0:
		return
	await RenderingServer.frame_post_draw
	root.get_viewport().get_texture().get_image().save_png("%s/%s_%s_%03d.png" % [_out, _tag, part, n / _every])


## Frame times and the camera's steps over a stretch of ticks.
class _Span:
	var name := ""
	var last := 0
	var worst := 0.0
	var total := 0.0
	var count := 0
	var cam := Transform3D.IDENTITY
	var have_cam := false
	var move := 0.0
	var turn := 0.0

	func _init(text: String) -> void:
		name = text

	func frame(game: Node = null) -> void:
		var now := Time.get_ticks_usec()
		if last > 0:
			var ms := (now - last) / 1000.0
			worst = maxf(worst, ms)
			total += ms
			count += 1
		last = now
		if game != null:
			# The camera as seen from the player's feet (the world itself is
			# moved under them now and then, which changes nothing in the picture).
			var room: PlatformSection = game._room
			var feet: Vector3 = game.player.global_transform * Vector3(game.player.lateral, game.player.height, 0.0)
			if room != null and room.driving:
				feet = room.global_transform * Vector3(room.pos.x, room.pos.y, 0.0)
			var at: Transform3D = game.camera.global_transform
			at.origin -= feet
			if have_cam:
				move = maxf(move, at.origin.distance_to(cam.origin))
				turn = maxf(turn, rad_to_deg(at.basis.get_rotation_quaternion().angle_to(cam.basis.get_rotation_quaternion())))
			cam = at
			have_cam = true

	func report() -> void:
		print("SHOT %s: %d frames, worst %.2f ms, mean %.2f ms; camera at most %.2f m (from the player) and %.2f degrees a tick" % [
			name, count, worst, total / maxf(count, 1.0), move, turn])
