extends SceneTree
## Pictures of the runner out on a side lane (gap chunks only), to see the
## body turn with it (needs a window):
##   godot --path . --fixed-fps 60 --disable-vsync --resolution 540x1170 \
##       -s res://tools/side_lane_shots.gd -- <out dir> [seconds]

func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var args := OS.get_cmdline_user_args()
	var out: String = args[0] if args.size() > 0 else "user://"
	var seconds := float(args[1]) if args.size() > 1 else 20.0
	Settings.persist = false
	Settings.skip_menu = true
	Settings.seen_platform = true
	seed(3)
	var game: Node = load("res://scenes/main.tscn").instantiate()
	game.track.forced_kind = "gap_left"
	root.add_child(game)
	game.run.invincible = true
	game.track.next_gate_time = 99999.0
	game.state = "running"
	var n := 0
	for tick in int(seconds * 60.0):
		await physics_frame
		if game.state != "running":
			game.menus.hide_all()
			game.state = "running"
		var p: Player = game.player
		if p.drift_lane != 0 and p.lane != p.drift_lane and not p.is_changing_lane():
			p.try_action("left" if p.drift_lane < p.lane else "right")
		if p.drift_lane != 0 and p.lane == p.drift_lane and tick % 12 == 0 and n < 40:
			await RenderingServer.frame_post_draw
			root.get_viewport().get_texture().get_image().save_png("%s/side_%03d.png" % [out, n])
			n += 1
	quit()
