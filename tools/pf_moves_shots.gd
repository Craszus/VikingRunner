extends SceneTree
## Screenshots of the 2D sections' moves, played with scripted input in the
## real game (needs a window, so not --headless):
##
##   godot --path . --resolution 960x540 -s res://tools/pf_moves_shots.gd -- <out dir> [tag] [scene,scene]
##
## Each scene opens its level, stands the player somewhere, plays a few
## seconds of input and saves <tag><scene>.png at the moment that shows the
## move: double_jump, crouch, wall_slide, plate_bridge, shove, duck_bolt,
## push, climb, stomp.

const DT := 1.0 / 60.0

## name: [level index, start x, start y, [[ticks, input], ...] (the shot is
## taken after the last step)]
const SCENES := {
	"double_jump": [0, 43.5, 1.0, [[4, {"right": true}], [1, {"right": true, "jump": true, "jump_pressed": true}],
		[22, {"right": true, "jump": true}], [1, {"right": true, "jump": true, "jump_pressed": true}],
		[8, {"right": true, "jump": true}]]],
	"crouch": [0, 77.5, 1.0, [[10, {"down": true}], [40, {"down": true, "right": true}]]],
	"wall_slide": [1, 109.5, 4.0, [[1, {"left": true, "jump": true, "jump_pressed": true}],
		[40, {"left": true, "jump": true}]]],
	"plate_bridge": [2, 85.5, 5.0, [[200, {"right": true}], [1, {"jump": true, "jump_pressed": true}],
		[30, {"right": true, "jump": true}]]],
	"shove": [2, 26.5, 4.0, [[30, {"block": true}], [1, {"block": true, "action_pressed": true}], [12, {"block": true}]]],
	"duck_bolt": [3, 57.5, 5.0, [[150, {"down": true}]]],
	"push": [4, 18.6, 3.0, [[50, {"right": true}]]],
	"climb": [4, 15.5, 3.0, [[50, {"up": true}]]],
	"stomp": [1, 13.0, 8.0, [[1, {}], [24, {"jump": true}]]],
	# Standing still, to see the background's life move (a pair, 1.5 s apart).
	"life_roofs": [1, 34.5, 12.0, [[60, {}]]],
	"life_roofs_b": [1, 34.5, 12.0, [[150, {}]]],
	"life_fjord": [2, 60.5, 12.0, [[60, {}]]],
	"life_fjord_b": [2, 60.5, 12.0, [[150, {}]]],
	"life_ship": [4, 28.5, 12.0, [[60, {}]]],
	"life_ship_b": [4, 28.5, 12.0, [[150, {}]]],
	"life_barrow": [3, 56.5, 12.0, [[60, {}]]],
	"life_barrow_b": [3, 56.5, 12.0, [[150, {}]]],
	"life_longhouse": [0, 32.5, 12.0, [[60, {}]]],
	"life_longhouse_b": [0, 32.5, 12.0, [[150, {}]]],
}


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var args := OS.get_cmdline_user_args()
	var out := args[0] if args.size() > 0 else "user://"
	var tag := args[1] if args.size() > 1 else ""
	var only: PackedStringArray = args[2].split(",") if args.size() > 2 and args[2] != "" else PackedStringArray()
	Settings.skip_menu = true
	Settings.seen_platform = true
	seed(7)
	for name: String in SCENES:
		if not only.is_empty() and not only.has(name):
			continue
		var spec: Array = SCENES[name]
		Settings.skip_menu = true
		var game: Node = load("res://scenes/main.tscn").instantiate()
		root.add_child(game)
		game.set_physics_process(false)
		game.run.invincible = true
		game.state = "running"
		for i in 30:
			game.step(DT)
		await process_frame
		game.enter_room(spec[0])
		while game._room_phase != "play" or game._room_side < 1.0:
			game.step(DT)
		var room: PlatformSection = game._room
		room.max_hearts = 99
		room.hearts = 99
		room.pos = Vector2(spec[1], spec[2])
		room.vel = Vector2.ZERO
		room.on_floor = true
		game._room_focus = room.focus()
		# Let the camera settle where the scene starts.
		for i in 90:
			game._turn_room(DT, 1.0)
			game._play_room(DT, {})
			if i % 4 == 0:
				await process_frame
		if name == "stomp":
			# A vette right under you, you falling onto it.
			for e in room.enemies:
				if e.kind == "vette":
					room.pos = e.pos + Vector2(0.0, 2.2)
					room.on_floor = false
					room.vel = Vector2(0.0, -4.0)
					break
		for part: Array in spec[3]:
			for i in int(part[0]):
				game._turn_room(DT, 1.0)
				game._play_room(DT, part[1])
				game.hud._room.visible = false
				await process_frame
		await RenderingServer.frame_post_draw
		var image := root.get_viewport().get_texture().get_image()
		image.save_png("%s/%s%s.png" % [out, tag, name])
		print("SHOT %s: state %s at %s" % [name, room._anim_state(), room.pos])
		game.queue_free()
		await process_frame
	quit()
