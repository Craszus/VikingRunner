extends SceneTree
## Draw calls and frame time of the start menu (with and without the 3D world
## behind it) and of a run with the HUD (needs a window, so not --headless):
##
##   godot --path . -s res://tools/ui_perf.gd
##
## Nothing is saved to the player's settings.


func _initialize() -> void:
	_run.call_deferred()


func _measure(name: String, frames := 240) -> void:
	for i in 30:
		await process_frame
	var calls := 0
	var objects := 0
	var started := Time.get_ticks_usec()
	for i in frames:
		await process_frame
		calls += RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_DRAW_CALLS_IN_FRAME)
		objects += RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_OBJECTS_IN_FRAME)
	var ms := (Time.get_ticks_usec() - started) / 1000.0 / frames
	print("%-34s %5d draw calls  %5d objects  %6.2f ms/frame (%d fps)" % [name, calls / frames, objects / frames, ms, int(1000.0 / ms)])


func _run() -> void:
	Settings.persist = false
	Menus._booted = true # (no boot splash fading over the first start menu)
	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
	Engine.max_fps = 0
	DisplayServer.window_set_size(Vector2i(1280, 720))
	var game: Node = load("res://scenes/main.tscn").instantiate()
	root.add_child(game)
	for i in 60:
		await process_frame
	print("texture memory: %.1f MB" % (RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TEXTURE_MEM_USED) / 1048576.0))
	await _measure("start menu (world not drawn)")
	await _measure("start menu (world not drawn)")
	root.disable_3d = false
	await _measure("start menu (world drawn behind)")
	game.menus.show_chapters()
	await _measure("chapter map")
	game.menus.chapter_chosen.emit(Chapters.start())
	for i in 120:
		await process_frame
	# (The run stands still, so both are measured on the same picture.)
	game.set_physics_process(false)
	game.hud.show_platform(3, 5, 1, 3)
	await _measure("run with the HUD")
	game.hud.visible = false
	await _measure("run without the HUD")
	game.hud.visible = true
	game.set_physics_process(true)
	game.pause()
	await _measure("pause menu over the run")
	quit()
