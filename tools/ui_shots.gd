extends SceneTree
## Screenshots of every menu, lying and upright, for comparing with the
## references in docs/references/ui_*.jpg (needs a window, so not --headless):
##
##   godot --path . -s res://tools/ui_shots.gd -- <out dir> [screen ...]
##
## Saves <screen>_wide.png (1280 x 720) and <screen>_tall.png (720 x 1280).
## Nothing is saved to the player's settings.

const SCREENS := ["start", "chapters", "shop", "settings", "controls", "pause", "over", "over_poor", "hud"]


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var args := OS.get_cmdline_user_args()
	var out := args[0] if args.size() > 0 else "user://"
	var wanted: Array = args.slice(1) if args.size() > 1 else SCREENS
	Settings.persist = false
	Settings.best_distance = 1840
	Settings.total_coins = 760
	Settings.total_runes = 5
	Settings.chapters_open = ["forest"]
	seed(7)
	for tall: bool in [false, true]:
		DisplayServer.window_set_size(Vector2i(720, 1280) if tall else Vector2i(1280, 720))
		for i in 3:
			await process_frame
		var game: Node = load("res://scenes/main.tscn").instantiate()
		root.add_child(game)
		game.set_physics_process(false)
		for i in 20:
			game.step(1.0 / 60.0)
			await process_frame
		for name: String in wanted:
			var menus: Menus = game.menus
			game.state = "paused"
			match name:
				"start": menus.show_start()
				"chapters": menus.show_chapters()
				"shop": menus.show_shop(menus.show_start)
				"settings": menus.show_settings(menus.show_pause)
				"controls": menus.show_controls(menus.show_pause)
				"pause": menus.show_pause()
				"over": menus.show_over(true, 1234, 87, false, 100, 760)
				"over_poor": menus.show_over(false, 2210, 31, true, 400, 60)
				"hud":
					menus.hide_all()
					game.state = "running"
					game.hud.refresh(game.run)
			for i in 6:
				await process_frame
			var image := root.get_viewport().get_texture().get_image()
			image.save_png(out.path_join("%s_%s.png" % [name, "tall" if tall else "wide"]))
		game.queue_free()
		await process_frame
	quit()
