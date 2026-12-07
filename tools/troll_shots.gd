extends SceneTree
## Pictures of the troll at work (needs a window, so not --headless):
##
##   godot --path . --fixed-fps 60 --disable-vsync --resolution 540x1170 \
##       -s res://tools/troll_shots.gd -- <out dir> <what> [env] [seconds] [every] [seed]
##
## what:  chase        a stumble, and the troll behind you for its eight seconds
##        sign | bonk | trip   the same with that gag of the small trolls (TrollGags)
##        banner       banners over every lane, so the big troll meets one with its head
##        caught       a second stumble: the lunge and the game-over
##        perf         three gags one after another; prints frame times and draw calls with and without
## env:   draw every chunk in that environment (Envs.DATA; "-": as the run has it)
## Saves <out dir>/<what>_NN.png every `every` seconds (default 0.25) for
## `seconds` seconds (default 7) from the stumble on.

var _game: Node
var _out := "user://"


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var args := OS.get_cmdline_user_args()
	_out = args[0] if args.size() > 0 else "user://"
	var what: String = args[1] if args.size() > 1 else "chase"
	var seconds := float(args[3]) if args.size() > 3 else 7.0
	var every := float(args[4]) if args.size() > 4 else 0.25
	Settings.persist = false
	Settings.chapter = "fjord"
	Settings.seen_platform = true
	seed(int(args[5]) if args.size() > 5 else 7)
	var game: Node = load("res://scenes/main.tscn").instantiate()
	_game = game
	if args.size() > 2 and args[2] != "-":
		game.track.forced_env = args[2]
	game.track.forced_kind = "straight"
	if what == "banner":
		game.track.forced_obstacle = "rope"
	root.add_child(game)
	game.run.invincible = true
	game.track.side_entry_chance = 0.0
	game.track.next_gate_time = 99999.0
	for i in 20:
		await physics_frame
	game._start_chapter(Settings.chapter)
	game.menus.hide_all()
	# Into the run a little, so the road ahead is built and the speed is up.
	for i in 60 * 4:
		await physics_frame
		_keep_running()
	if what == "perf":
		await _perf()
		quit()
		return
	if what in TrollGags.KINDS:
		game.gags.always = true
		game.gags.forced_kind = what
	game.run.troll_left = game.tuning.troll_window
	var n := 0
	var ticks := 0
	var step := maxi(1, roundi(every * 60.0))
	while ticks < seconds * 60.0:
		await physics_frame
		ticks += 1
		if what == "caught" and ticks == 150:
			game.run.invincible = false
			game.run.grace_left = 0.0
			game.run.hit(false)
		if what == "banner" and game.run.troll_left < 1.0 and ticks < seconds * 60.0 - 120:
			game.run.troll_left = 4.0
		if what != "caught":
			_keep_running()
		elif game.state == "over":
			game.menus.hide_all()
		if ticks % step == 0:
			await _shot("%s_%02d" % [what, n])
			n += 1
	quit()


func _keep_running() -> void:
	if _game.state != "running":
		_game.menus.hide_all()
		_game.state = "running"


## Frame time and draw calls over two seconds of a plain chase, then of a chase with the small trolls.
func _perf() -> void:
	for kind: String in ["", "sign", "bonk", "trip"]:
		_game.gags.always = kind != ""
		_game.gags.forced_kind = kind
		_game.gags.clear()
		_game._hit_before = false
		_game.run.troll_left = 0.0
		for i in 30:
			await physics_frame
		_game.run.troll_left = _game.tuning.troll_window
		for i in 80:
			await physics_frame
			_keep_running()
		var draws := 0
		var prims := 0
		var most := 0
		var began := Time.get_ticks_usec()
		var script_usec := 0
		for i in 150:
			await physics_frame
			_keep_running()
			var t0 := Time.get_ticks_usec()
			_game.gags.step(0.0)
			script_usec += Time.get_ticks_usec() - t0
			draws += int(Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME))
			prims += int(Performance.get_monitor(Performance.RENDER_TOTAL_PRIMITIVES_IN_FRAME))
			most = maxi(most, _game.gags.minions.size())
		print("%-6s %d small trolls: %.2f ms a frame, %d draw calls, %d k triangles, dust %d" % [
			kind if kind != "" else "plain", most, (Time.get_ticks_usec() - began) / 150.0 / 1000.0, draws / 150, prims / 150 / 1000,
			_game.gags.dust.alive])


func _shot(name: String) -> void:
	await RenderingServer.frame_post_draw
	root.get_viewport().get_texture().get_image().save_png("%s/%s.png" % [_out, name])
