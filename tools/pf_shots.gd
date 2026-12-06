extends SceneTree
## Screenshots and frame cost of the 2D sections, for comparing with the
## references in docs/references (needs a window, so not --headless):
##
##   godot --path . -s res://tools/pf_shots.gd -- <level index> <out dir> [x,x,x] [tag]
##
## Opens the level in the real game, stands the player at each x (on the
## lowest free floor there, or at "x:y") and saves <tag><theme>_<n>.png.
## Prints the draw calls, primitives and render times measured at each stop.

const DT := 1.0 / 60.0


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var args := OS.get_cmdline_user_args()
	var index := int(args[0]) if args.size() > 0 else 0
	var out := args[1] if args.size() > 1 else "user://"
	var tag := args[3] if args.size() > 3 else ""
	Settings.skip_menu = true
	Settings.seen_platform = true
	seed(7)
	var game: Node = load("res://scenes/main.tscn").instantiate()
	root.add_child(game)
	game.set_physics_process(false)
	game.run.invincible = true
	game.state = "running"
	for i in 30:
		game.step(DT)
	await process_frame
	game._room_level = index
	game._room_phase = "fade_in"
	game._room_t = 0.0
	var began := Time.get_ticks_usec()
	while game._room == null:
		game.step(DT)
	var build_ms := (Time.get_ticks_usec() - began) / 1000.0
	var room: PlatformSection = game._room
	var level := room.level
	room.max_hearts = 99
	room.hearts = 99
	var stops: Array[Vector2] = []
	if args.size() > 2 and args[2] != "":
		for part in args[2].split(","):
			var xy := part.split(":")
			var x := int(xy[0])
			stops.append(Vector2(x + 0.5, float(xy[1]) if xy.size() > 1 else _floor(level, x)))
	else:
		for i in 5:
			var x := int(lerpf(8.0, level.width - 9.0, i / 4.0))
			stops.append(Vector2(x + 0.5, _floor(level, x)))
	var vp := root.get_viewport().get_viewport_rid()
	RenderingServer.viewport_set_measure_render_time(vp, true)
	print("PERF %s build %.1f ms, %d nodes under the section" % [level.theme, build_ms, _count(room)])
	var n := 0
	for stop in stops:
		room.pos = stop
		room.vel = Vector2.ZERO
		room.climbing = false
		room._hurt = 0.0
		room.hearts = 99
		game._room_focus = room.focus()
		game._room_side = 1.0
		for i in 40:
			game.step(DT)
			if i % 4 == 0:
				await process_frame
		room.pos = stop
		room.vel = Vector2.ZERO
		room._hurt = 0.0
		room._stun = 0.0
		for i in 12:
			game.step(DT)
			await process_frame
		game.hud.show_room(0.0)
		game.hud._room.visible = false # the level's name
		game.player.visible = true
		# Frame cost, averaged over some frames standing here.
		var cpu := 0.0
		var gpu := 0.0
		var frame := 0.0
		for i in 30:
			var t0 := Time.get_ticks_usec()
			await process_frame
			frame += (Time.get_ticks_usec() - t0) / 1000.0
			cpu += RenderingServer.viewport_get_measured_render_time_cpu(vp)
			gpu += RenderingServer.viewport_get_measured_render_time_gpu(vp)
		print("PERF %s stop %d x=%.0f: %d draw calls, %d objects, %d primitives, cpu %.2f ms, gpu %.2f ms, frame %.2f ms" % [
			level.theme, n, stop.x,
			RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_DRAW_CALLS_IN_FRAME),
			RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_OBJECTS_IN_FRAME),
			RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_PRIMITIVES_IN_FRAME),
			cpu / 30.0, gpu / 30.0, frame / 30.0])
		if OS.get_environment("PF_SOAK") != "":
			# Standing still for a while: does the frame cost creep?
			for round in 8:
				gpu = 0.0
				for i in 120:
					game.step(DT)
					await process_frame
					gpu += RenderingServer.viewport_get_measured_render_time_gpu(vp)
				print("SOAK %d: gpu %.2f ms, %d draw calls, %d primitives, %d nodes" % [round, gpu / 120.0,
					RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_DRAW_CALLS_IN_FRAME),
					RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_PRIMITIVES_IN_FRAME),
					_count(root)])
		await RenderingServer.frame_post_draw
		var image := root.get_viewport().get_texture().get_image()
		image.save_png("%s/%s%s_%d.png" % [out, tag, level.theme, n])
		n += 1
	game.queue_free()
	await process_frame
	quit()


## The lowest place to stand in column x.
func _floor(level: PlatformLevel, x: int) -> float:
	for y in range(1, level.height):
		var under := level.at(x, y - 1)
		if (under == "#" or under == "B" or under == "=") and not level.solid(x, y) and not level.solid(x, y + 1) \
				and level.at(x, y) != "^":
			return float(y)
	return 1.0


func _count(node: Node) -> int:
	var total := 1
	for child in node.get_children():
		total += _count(child)
	return total
