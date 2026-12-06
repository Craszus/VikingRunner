extends SceneTree
## The fights of the 2D sections, recorded from the real game (needs a
## window, so not --headless):
##
##   godot --path . --resolution 1280x720 -s res://tools/combat_shots.gd -- <out dir> <what> [level index] [only]
##
## <what>:
##   moves  every enemy alone on a stage, put through its moves one by one
##          (walk, each attack, a hit, its death): frames cropped to the
##          figure, <out>/frames/<kind>_<move>/f_000.jpg ...
##   fight  scripted duels and a brawl against a simple bot that blocks,
##          parries and combos: whole frames, <out>/frames/fight_<name>/...
##   perf   a busy brawl without recording: the cost of a tick and of a frame
## [only] narrows moves to one kind, or fight to one scenario.
## Frames are 30 a second (every second tick). tools/combat_sheet.py turns
## them into contact sheets and MP4s.

const DT := 1.0 / 60.0
## kind: [[name, seconds, how it is started], ...]
const MOVES := {
	"vette": [["hops", 2.0, "patrol"], ["pounce", 1.6, "pounce"], ["flee", 1.6, "flee"], ["hit_death", 1.5, "kill"]],
	"viking": [["walk", 1.6, "patrol"], ["chop", 1.9, "chop"], ["jab", 1.2, "jab"], ["bash", 1.8, "bash"], ["block", 1.0, "block"],
		["stagger", 1.6, "stagger"], ["hit", 1.0, "hit"], ["death", 1.6, "kill"]],
	"draug": [["walk", 2.6, "patrol"], ["swing", 2.3, "swing"], ["grab", 1.9, "grab"], ["bones_rise", 6.4, "kill"], ["rage_walk", 1.6, "rage"],
		["death", 1.0, "final"]],
	"volve": [["glide", 2.4, "patrol"], ["bolt", 1.8, "bolt"], ["triple", 2.1, "triple"], ["trap", 2.2, "trap"], ["hit", 1.0, "hit"],
		["death", 1.3, "kill"]],
	"wolf": [["trot", 1.4, "patrol"], ["stalk", 1.8, "stalk"], ["lunge", 1.9, "lunge"], ["snap", 1.6, "snap"], ["backhop", 1.2, "backhop"],
		["death", 1.4, "kill"]],
}
## name: [[kind, metres from the player, ...], bot style, seconds]
const FIGHTS := {
	"viking_block": [["viking", 4.5], "block", 9.0],
	"viking_parry": [["viking", 4.5], "parry", 11.0],
	"viking_guardbreak": [["viking", 3.0], "rush", 7.0],
	"wolf": [["wolf", 6.0], "parry", 8.0],
	"draug": [["draug", 3.5], "parry", 16.0],
	"volve": [["volve", 7.0], "parry", 14.0],
	"vette": [["vette", 4.0], "victim", 9.0],
	"brawl": [["wolf", 5.0, "viking", -4.5, "draug", 7.5, "vette", -6.5], "parry", 14.0],
}

var game: Node
var room: PlatformSection
var camera: Camera3D
var out := ""
var stage := Vector2.ZERO ## the middle of a flat, empty stretch of floor
var _mixers: Array[AnimationPlayer] = []
var _frame := 0
var _dir := ""
var _crop := Rect2()
var _zoom := 0.0 ## > 0: the middle of the picture, this share of it (follows the camera)


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var args := OS.get_cmdline_user_args()
	out = args[0] if args.size() > 0 else "user://"
	var what := args[1] if args.size() > 1 else "moves"
	var index := int(args[2]) if args.size() > 2 else 2
	var only := args[3] if args.size() > 3 else ""
	Settings.skip_menu = true
	Settings.seen_platform = true
	seed(7)
	game = load("res://scenes/main.tscn").instantiate()
	root.add_child(game)
	game.set_physics_process(false)
	game.run.invincible = true
	game.state = "running"
	for i in 30:
		game.step(DT)
	await process_frame
	game.enter_room(index)
	while game._room_phase != "play" or game._room_side < 1.0:
		game.step(DT)
	room = game._room
	room.max_hearts = 99
	room.hearts = 99
	stage = _find_stage(room.level)
	for e in room.enemies:
		e.gone = true
		e.alive = false
		e.node.visible = false
	room.enemies.clear()
	_manual(game.player)
	_stand(stage)
	for i in 50:
		game.step(DT)
		if i % 5 == 0:
			await process_frame
	camera = root.get_viewport().get_camera_3d()
	game.hud.visible = false
	if game.get("pad") != null:
		game.pad.visible = false
	print("COMBAT level %s, stage at %.1f, %.1f" % [room.level.theme, stage.x, stage.y])
	if what == "moves":
		await _moves(only)
	elif what == "fight":
		await _fights(only)
	elif what == "perf":
		await _perf()
	game.queue_free()
	await process_frame
	quit()


## The middle of the widest flat stretch of floor with air above it and nothing on it.
func _find_stage(level: PlatformLevel) -> Vector2:
	var best := Vector2(8.5, 1.0)
	var widest := 0
	for y in range(1, level.height - 4):
		var run := 0
		for x in range(2, level.width - 2):
			var free := level.solid(x, y - 1)
			for h in 4:
				free = free and level.at(x, y + h) == "."
			run = run + 1 if free else 0
			if run > widest:
				widest = run
				best = Vector2(x - run * 0.5 + 0.5, y)
	return best


func _stand(at: Vector2) -> void:
	room.pos = at
	room.vel = Vector2.ZERO
	room.facing = 1
	room.climbing = false
	room._hurt = 0.0
	room._stun = 0.0
	room.checkpoint = at


func _manual(node: Node) -> void:
	for anim: AnimationPlayer in node.find_children("*", "AnimationPlayer", true, false):
		anim.callback_mode_process = AnimationMixer.ANIMATION_CALLBACK_MODE_PROCESS_MANUAL
		if not _mixers.has(anim):
			_mixers.append(anim)


func _spawn(kind: String, x: float, facing: int) -> PlatformEnemy:
	var node := EnemyArt.build(kind)
	node.add_child(PlatformArt.shadow(1.5 if kind == "wolf" else 1.0))
	room._things.add_child(node)
	_manual(node)
	var e := PlatformEnemy.new(kind, Vector2(x, stage.y), facing, node)
	room.enemies.append(e)
	return e


func _clear() -> void:
	for e in room.enemies:
		e.node.queue_free()
		for anim: AnimationPlayer in e.node.find_children("*", "AnimationPlayer", true, false):
			_mixers.erase(anim)
	room.enemies.clear()
	for b in room.bolts:
		b.node.visible = false
	room.bolts.clear()


func _advance() -> void:
	for anim in _mixers:
		if is_instance_valid(anim):
			anim.advance(DT)


func _begin(dir: String, crop := Rect2()) -> void:
	_dir = "%s/frames/%s" % [out, dir]
	DirAccess.make_dir_recursive_absolute(_dir)
	_frame = 0
	_crop = crop
	_zoom = 0.0


func _shoot() -> void:
	await process_frame
	await RenderingServer.frame_post_draw
	var image := root.get_viewport().get_texture().get_image()
	if _crop.size.x > 0.0:
		var zoom := float(image.get_width()) / root.get_viewport().get_visible_rect().size.x
		var a := camera.unproject_position(room.global_transform * Vector3(_crop.position.x, _crop.end.y, 0.0)) * zoom
		var b := camera.unproject_position(room.global_transform * Vector3(_crop.end.x, _crop.position.y, 0.0)) * zoom
		var box := Rect2i(int(a.x), int(a.y), int(b.x - a.x) / 2 * 2, int(b.y - a.y) / 2 * 2).intersection(Rect2i(Vector2i.ZERO, image.get_size()))
		image = image.get_region(box)
	if _zoom > 0.0:
		var w := int(image.get_width() * _zoom) / 2 * 2
		var h := int(image.get_height() * _zoom) / 2 * 2
		image = image.get_region(Rect2i((image.get_width() - w) / 2, int((image.get_height() - h) * 0.42), w, h))
	image.save_jpg("%s/f_%03d.jpg" % [_dir, _frame], 0.9)
	_frame += 1


# --- Each enemy's moves, alone ---------------------------------------------------------------

func _moves(only: String) -> void:
	game.player.visible = false
	room._shadow.visible = false
	var real := stage
	for kind: String in MOVES:
		if only != "" and only != kind:
			continue
		for spec: Array in MOVES[kind]:
			_clear()
			var how: String = spec[2]
			var e := _spawn(kind, stage.x - (1.6 if how in ["patrol", "stalk", "rage", "lunge", "flee", "bash", "grab"] else 0.3), 1)
			# The player stands in for a target out of the picture (far off for a patrol).
			var target := Vector2(stage.x + 60.0, stage.y + 30.0)
			match how:
				"stalk":
					e.state = "chase"
					target = Vector2(e.pos.x + 9.0, stage.y)
					e._wait = 9.0
				"rage":
					e.rage = true
				"flee":
					target = Vector2(e.pos.x - 2.0, stage.y)
					e.steal(3, target.x)
				"lunge":
					target = Vector2(e.pos.x + 3.6, stage.y)
					e.state = "chase"
				"snap", "chop", "jab", "bash", "swing", "grab":
					target = Vector2(e.pos.x + (1.2 if how != "grab" else 2.2), stage.y + 20.0)
				"pounce":
					target = Vector2(e.pos.x + 2.6, stage.y)
					e._n = 1
				"bolt", "triple", "trap":
					target = Vector2(e.pos.x + 6.0, stage.y)
					e._n = ["bolt", "triple", "trap"].find(how)
					if how == "trap":
						target = Vector2(e.pos.x + 2.7, stage.y)
				"block":
					e.state = "block"
					e.timer = 0.9
				"hit", "kill", "final", "stagger":
					e.state = "chase"
			for i in 120:
				room.fx.step(DT) # (the last sequence's sparks die out)
			_begin("%s_%s" % [kind, spec[0]], Rect2(stage.x - 2.4, stage.y - 0.2, 4.8, 2.7))
			var ticks := int(spec[1] / DT)
			for t in ticks:
				room.pos = target
				room.on_floor = true
				if t == 12:
					if how in ["hit", "kill", "final"]:
						e.state = "rest" # open (a viking on guard would block it)
						e.timer = 0.5
					match how:
						"chop", "jab", "bash", "swing", "grab", "snap":
							e._begin(how, room)
						"hit":
							e.take_hit(e.pos.x + e.dir * 2.0, false)
						"kill":
							e.hp = 1
							e.take_hit(e.pos.x + e.dir * 2.0, false)
						"final":
							e.rage = true
							e.hp = 1
							e.take_hit(e.pos.x + e.dir * 2.0, false)
						"stagger":
							e.stagger(1.2)
						"backhop":
							e._backhop(room)
				if how == "block" and t == 30:
					e.take_hit(e.pos.x + e.dir * 2.0, false)
				if how in ["chop", "jab", "bash", "swing", "grab", "snap", "block", "hit", "stagger"] and e.state in ["walk", "chase", "retreat"] and t > 14:
					e._want = 0.0
					e.state = "block" if how == "block" else e.state
				e.crowd = 0.0
				room.combat.attack_gap = 0.0
				e.step(DT, room)
				room.combat.step_bolts(DT, Rect2(target.x, target.y, 0.1, 0.1))
				room.combat.step_traps(DT, Rect2(target.x, target.y + 30.0, 0.1, 0.1))
				room.fx.step(DT)
				_advance()
				if t % 2 == 1:
					await _shoot()
			print("MOVES %s %s: %d frames, ends in state %s" % [kind, spec[0], _frame, e.state])
	_clear()
	_stand(real)
	game.player.visible = true


# --- Duels against a bot -----------------------------------------------------------------------

func _fights(only: String) -> void:
	for name: String in FIGHTS:
		if only != "" and only != name:
			continue
		var spec: Array = FIGHTS[name]
		_clear()
		_stand(stage - Vector2(1.0, 0.0))
		room.hearts = 99
		room.combat.stolen = -6 if name == "vette" else 0 # a purse for the vette to rob
		var foes: Array = spec[0]
		for i in range(0, foes.size(), 2):
			_spawn(foes[i], room.pos.x + float(foes[i + 1]), -1 if foes[i + 1] > 0.0 else 1)
		for i in 20:
			game.step(DT)
			_advance()
		_begin("fight_" + name)
		_zoom = 0.6
		var bot := {"style": spec[1], "press": 0, "blocks": 0, "t": 0}
		var ticks := int(spec[2] / DT)
		var done := 0
		for t in ticks:
			room.hearts = 99
			_tick(_bot(bot))
			if t % 2 == 1:
				await _shoot()
			var left := 0
			for e in room.enemies:
				left += 0 if e.gone else 1
			done = done + 1 if left == 0 else 0
			if done > 50:
				break
		print("FIGHT %s: %d frames, parries %d, hearts lost %d" % [name, _frame, room.combat.parries, 0])
	_clear()


## One tick of the game with the bot's input (as main.gd's _play_room does it).
func _tick(input: Dictionary) -> void:
	room.step(DT, input)
	room.coins = 0
	game._show(DT)
	_advance()


## A simple fighter: faces the nearest danger, raises the shield at the last
## moment (a parry) or early (style "block"), and swings combos at whoever is
## open. "rush" just attacks; "victim" stands still until robbed, then chases.
func _bot(bot: Dictionary) -> Dictionary:
	bot.t += 1
	var input := {}
	var foe: PlatformEnemy
	var best := 99.0
	var danger: PlatformEnemy
	for e in room.enemies:
		if not e.alive:
			continue
		var d := absf(e.pos.x - room.pos.x)
		if d < best:
			best = d
			foe = e
		if e.attacking() and d < 5.0 and (danger == null or d < absf(danger.pos.x - room.pos.x)):
			danger = e
	if foe == null:
		return input
	var style: String = bot.style
	if style == "victim":
		if foe.loot == 0 and foe.state != "stagger":
			return input
		style = "rush"
	# A bolt about to arrive: shield up.
	for b in room.bolts:
		var gap: float = b.pos.x - room.pos.x
		if not b.mine and signf(gap) == -signf(b.vel.x) and absf(gap) < 0.95 and absf(b.pos.y - room.pos.y - 1.0) < 1.2:
			if signf(gap) != room.facing:
				input["right" if gap > 0.0 else "left"] = true
			else:
				input["block"] = true
			return input
	# A rune trap under the feet: walk out of it.
	for t in room.combat.traps:
		if t.fuse > 0.0 and absf(t.at.x - room.pos.x) < 1.0:
			input["right" if foe.pos.x > room.pos.x else "left"] = true
			return input
	if danger != null and style != "rush":
		var gap := danger.pos.x - room.pos.x
		if signf(gap) != room.facing and absf(gap) > 0.3:
			input["right" if gap > 0.0 else "left"] = true # turn to it
			return input
		if danger.move == "grab":
			input["left" if gap > 0.0 else "right"] = true # no blocking a grab: back off
			input["jump"] = true
			input["jump_pressed"] = danger.timer < 0.2 and room.on_floor
			return input
		var first: bool = bot.blocks == 0 and style == "block"
		var now := false
		if danger.state == "windup" or danger.state == "crouch":
			now = danger.timer <= (0.5 if first else 0.02)
		elif danger.state == "lunge" or danger.state == "pounce":
			now = absf(gap) < 1.9
		else:
			now = true
		if now:
			input["block"] = true
			bot.held = true
		return input
	if bot.get("held", false):
		bot.held = false
		bot.blocks += 1
	# Nobody is striking: close in on whoever is nearest and open, and swing.
	var gap := foe.pos.x - room.pos.x
	var open := foe.state in ["rest", "stagger", "cast", "charge", "wait", "hop", "flee"] or style == "rush" or foe.kind == "volve"
	if signf(gap) != room.facing and absf(gap) > 0.3:
		input["right" if gap > 0.0 else "left"] = true
	elif open and absf(gap) > 1.15:
		input["right" if gap > 0.0 else "left"] = true
	elif not open and absf(gap) > 2.6:
		input["right" if gap > 0.0 else "left"] = true
	if open and absf(gap) < 1.6:
		var c := room.combat
		if (not c.active and room._cool <= 0.0) or (not c.active and c.chain > 0.0) or (c.active and not c.queued and c.length - room._attack > c.from + 0.04):
			input["action_pressed"] = true
	return input


# --- Cost --------------------------------------------------------------------------------------

func _perf() -> void:
	_clear()
	_stand(stage)
	for spec: Array in [["wolf", 4.0], ["wolf", -5.0], ["viking", 3.0], ["viking", -3.5], ["draug", 6.0], ["vette", -6.0], ["vette", 7.0], ["volve", 9.0]]:
		_spawn(spec[0], stage.x + float(spec[1]), -1 if spec[1] > 0.0 else 1)
	for anim in _mixers:
		anim.callback_mode_process = AnimationMixer.ANIMATION_CALLBACK_MODE_PROCESS_IDLE
	var bot := {"style": "parry", "press": 0, "blocks": 0, "t": 0}
	var vp := root.get_viewport().get_viewport_rid()
	RenderingServer.viewport_set_measure_render_time(vp, true)
	var tick_us := 0
	var worst_us := 0
	var cpu := 0.0
	var gpu := 0.0
	var calls := 0
	var prims := 0
	var live := 0
	var frames := 0
	var ticks := 0
	var idle_calls := 0
	for t in 900:
		room.hearts = 99
		for e in room.enemies:
			# Kept alive and busy: a fight that does not end.
			if not e.alive and e.gone:
				e.gone = false
				e.alive = true
				e.dying = -1.0
				e.hp = 2
				e.state = "chase" if e.kind != "vette" else "wait"
				e.node.visible = true
				e._dissolve = 0.0
				if e._mesh != null:
					e._mesh.set_instance_shader_parameter("dissolve", 0.0)
		# Sparks all the time on top of the fight's own.
		if t % 6 == 0:
			room.fx.sparks(room.pos + Vector2(0.6, 1.1), Vector2.RIGHT, 8)
			room.fx.chips(room.pos + Vector2(0.6, 1.1), Vector2.RIGHT, 5)
			room.fx.dust(room.pos, 4)
		var input := _bot(bot)
		var began := Time.get_ticks_usec()
		room.step(DT, input)
		var took := Time.get_ticks_usec() - began
		tick_us += took
		worst_us = maxi(worst_us, took)
		ticks += 1
		room.coins = 0
		game._show(DT)
		live = maxi(live, room.fx.live_count())
		await process_frame
		if t > 60:
			await RenderingServer.frame_post_draw
			cpu += RenderingServer.viewport_get_measured_render_time_cpu(vp) + RenderingServer.get_frame_setup_time_cpu()
			gpu += RenderingServer.viewport_get_measured_render_time_gpu(vp)
			calls = maxi(calls, RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_DRAW_CALLS_IN_FRAME))
			prims = maxi(prims, RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_PRIMITIVES_IN_FRAME))
			frames += 1
	# The same view with the fight hidden: what the enemies and effects add.
	for e in room.enemies:
		e.node.visible = false
	room.fx.visible = false
	for i in 4:
		await process_frame
	await RenderingServer.frame_post_draw
	idle_calls = RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_DRAW_CALLS_IN_FRAME)
	var idle_prims := RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_PRIMITIVES_IN_FRAME)
	print("PERF brawl of %d enemies: tick %.3f ms mean, %.3f ms worst; render cpu %.2f ms, gpu %.2f ms a frame" % [
		room.enemies.size(), tick_us / 1000.0 / ticks, worst_us / 1000.0, cpu / frames, gpu / frames])
	print("PERF draw calls %d at most (%d without the fight: the fight adds %d), primitives %d (%d without), particles live at most %d of %d" % [
		calls, idle_calls, calls - idle_calls, prims, idle_prims, live, CombatFx.COUNT])
