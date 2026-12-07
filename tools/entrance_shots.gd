extends SceneTree
## Pictures of the way into a 2D section as the runner comes up to it (needs
## a window, so not --headless):
##
##   godot --path . --fixed-fps 60 --disable-vsync --resolution 540x1170 \
##       -s res://tools/entrance_shots.gd -- <level index> <out dir> [tag] [env]
##
## Saves <out dir>/<tag>_NN.png at set distances before the gate (see AT),
## the runner in the gate's lane. Levels.at(index).entrance says which
## entrance it is (longhouse, mound, portal). env: Track.forced_env.

const AT: Array[float] = [70.0, 45.0, 30.0, 20.0, 13.0, 8.0, 4.0]

var _game: Node


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var args := OS.get_cmdline_user_args()
	var index := int(args[0]) if args.size() > 0 else 0
	var out: String = args[1] if args.size() > 1 else "user://"
	var tag: String = args[2] if args.size() > 2 else "e"
	Settings.persist = false
	Settings.skip_menu = true
	Settings.seen_platform = true
	Settings.next_level = index
	seed(7)
	var game: Node = load("res://scenes/main.tscn").instantiate()
	_game = game
	game.track.forced_kind = "straight"
	if args.size() > 3:
		game.track.forced_env = args[3]
	root.add_child(game)
	game.run.invincible = true
	game.state = "running"
	game.run.time = 60.0
	for i in 60:
		await _tick()
	game.track.spawn_gate_now(game.run.distance, game.run.speed())
	var gate := {}
	var next := 0
	while next < AT.size():
		await _tick()
		if gate.is_empty():
			for chunk: Chunk in game.track.chunks:
				if not chunk.gate.is_empty() and not chunk.gate.used:
					gate = chunk.gate
					break
			continue
		if gate.used:
			break
		if game.player.lane != gate.lane and not game.player.is_changing_lane():
			game.player.try_action("left" if gate.lane < game.player.lane else "right")
		if gate.s - game.run.distance <= AT[next]:
			await RenderingServer.frame_post_draw
			root.get_viewport().get_texture().get_image().save_png("%s/%s_%02d.png" % [out, tag, next])
			next += 1
	quit()


func _tick() -> void:
	await physics_frame
	if _game.state != "running":
		_game.menus.hide_all()
		_game.state = "running"
