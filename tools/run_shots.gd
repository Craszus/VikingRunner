extends SceneTree
## Pictures of the start of a run and of the road further on (needs a window,
## so not --headless):
##
##   godot --path . --fixed-fps 60 --disable-vsync --resolution 540x1170 \
##       -s res://tools/run_shots.gd -- <out dir> [chapter] [seconds] [every] [env] [kind]
##
## Saves <out dir>/start_NN.png of the start screen and the first second of
## the run, then road_NNN.png every `every` seconds (default 3) for `seconds`
## seconds of running (default 60). env: draw every chunk in that environment;
## kind: that chunk kind with straights between (Track.forced_env, forced_kind).

var _game: Node
var _out := "user://"


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var args := OS.get_cmdline_user_args()
	_out = args[0] if args.size() > 0 else "user://"
	var chapter: String = args[1] if args.size() > 1 else "fjord"
	var seconds := float(args[2]) if args.size() > 2 else 60.0
	var every := float(args[3]) if args.size() > 3 else 3.0
	Settings.persist = false
	Settings.chapter = chapter
	if chapter not in Settings.chapters_open:
		Settings.chapters_open.append(chapter)
	Settings.seen_platform = true
	seed(7)
	var game: Node = load("res://scenes/main.tscn").instantiate()
	_game = game
	if args.size() > 4 and args[4] != "-":
		game.track.forced_env = args[4]
	if args.size() > 5:
		game.track.forced_kind = args[5]
	root.add_child(game)
	game.run.invincible = true
	game.track.side_entry_chance = 0.0
	game.track.next_gate_time = 99999.0
	for i in 20:
		await physics_frame
	await _shot("start_00")
	# Straight into the run, as the menu's chapter button does.
	game._start_chapter(Settings.chapter)
	for i in 6:
		for t in 10:
			await physics_frame
		await _shot("start_%02d" % (i + 1))
	game.menus.hide_all()
	var n := 0
	var ticks := 0
	while ticks < seconds * 60.0:
		await physics_frame
		ticks += 1
		if game.state != "running":
			game.menus.hide_all()
			game.state = "running"
		if ticks % int(every * 60.0) == 0:
			await _shot("road_%03d" % n)
			n += 1
	quit()


func _shot(name: String) -> void:
	await RenderingServer.frame_post_draw
	root.get_viewport().get_texture().get_image().save_png("%s/%s.png" % [_out, name])
